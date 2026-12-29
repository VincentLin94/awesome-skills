#!/usr/bin/env bash
# netlify-deploy: 把静态目录 / 单个 HTML 部署到 Netlify 生产环境，输出可分享的公网 URL。
# 用法:
#   bash deploy.sh [--verify-cn] <目录或 .html 文件> [站点名]
# 设计目标:
#   - 优先使用 NETLIFY_AUTH_TOKEN，缺失时自动尝试复用本机已有 netlify CLI 登录态
#   - 不改写全局 ~/.npmrc，缺失 CLI 时安装到独立缓存目录
#   - 通过 Netlify REST API / --json 幂等查站、建站与部署，严格校验退出码，绝不假成功
#   - 自动从原文件名/目录名推导合法 slug（单文件保留原名，纯非 ASCII 名称生成唯一后缀）
#   - 部署后带短退避健康校验，可选 --verify-cn 附带阿里云 DoH 国内 DNS 解析旁证
set -uo pipefail

VERIFY_CN=0
POSITIONAL=()
while [ $# -gt 0 ]; do
  case "$1" in
    --verify-cn)
      VERIFY_CN=1
      shift
      ;;
    -h|--help)
      echo "用法: bash deploy.sh [--verify-cn] <目录或 .html 文件> [站点名]"
      exit 0
      ;;
    *)
      POSITIONAL+=("$1")
      shift
      ;;
  esac
done

TARGET="${POSITIONAL[0]:-}"
SITE_NAME="${POSITIONAL[1]:-}"

if [ -z "$TARGET" ]; then
  echo "ERROR: 需要传入部署目标（目录或 .html 文件）。用法: bash deploy.sh [--verify-cn] <目录或文件> [站点名]" >&2
  exit 1
fi

if [ ! -e "$TARGET" ]; then
  echo "ERROR: 目标不存在: $TARGET" >&2
  exit 1
fi

# ===== 临时文件统一清理 =====
CLEANUP=""
DEPLOY_ERR_FILE=""
cleanup() {
  [ -n "$DEPLOY_ERR_FILE" ] && [ -f "$DEPLOY_ERR_FILE" ] && rm -f "$DEPLOY_ERR_FILE"
  [ -n "$CLEANUP" ] && [ -d "$CLEANUP" ] && rm -rf "$CLEANUP"
}
trap cleanup EXIT INT TERM

# ===== 凭证检测：优先 NETLIFY_AUTH_TOKEN，否则检测本机已有 CLI 登录态 =====
NF_TOKEN="${NETLIFY_AUTH_TOKEN:-}"
CLI_CACHE_DIR="${NETLIFY_CLI_CACHE_DIR:-$HOME/.cache/netlify-deploy-cli}"
export PATH="$PATH:$CLI_CACHE_DIR/node_modules/.bin:$HOME/.npm-global/bin"

AUTH_MODE=""
ACCT_EMAIL=""

print_auth_guide() {
  cat >&2 <<'EOF'
ERROR: 未检测到可用 Netlify 凭证（NETLIFY_AUTH_TOKEN 未设置，且本机无可用 netlify CLI 登录态）。
请任选其一完成配置后重试：
  1. 生成 Personal Access Token：打开 https://app.netlify.com/user/applications#personal-access-tokens
     在运行环境执行：export NETLIFY_AUTH_TOKEN="<你的Token>"
  2. 或在本机交互登录 CLI：npx netlify-cli login
EOF
}

if [ -n "$NF_TOKEN" ]; then
  export NETLIFY_AUTH_TOKEN="$NF_TOKEN"
  ACCT_EMAIL="$(curl -sS -m 20 -H "Authorization: Bearer $NF_TOKEN" \
    "https://api.netlify.com/api/v1/user" 2>/dev/null \
    | python3 -c 'import sys, json
try:
    d = json.load(sys.stdin)
    print(d.get("email") or d.get("slug") or "")
except Exception:
    pass' 2>/dev/null)"
  if [ -z "$ACCT_EMAIL" ]; then
    echo "ERROR: NETLIFY_AUTH_TOKEN 校验失败（可能已过期、被撤销或网络不可达）。请更新环境变量后重试。" >&2
    exit 1
  fi
  AUTH_MODE="token"
else
  if command -v netlify >/dev/null 2>&1; then
    ACCT_EMAIL="$(netlify api getCurrentUser 2>/dev/null \
      | python3 -c 'import sys, json
try:
    d = json.load(sys.stdin)
    print(d.get("email") or d.get("slug") or "")
except Exception:
    pass' 2>/dev/null)"
    if [ -n "$ACCT_EMAIL" ]; then
      AUTH_MODE="cli-session"
    fi
  fi
  if [ -z "$AUTH_MODE" ]; then
    print_auth_guide
    exit 1
  fi
fi

# ===== 确保 netlify CLI 可用（隔离安装，绝不改全局 ~/.npmrc）=====
ensure_cli() {
  if command -v netlify >/dev/null 2>&1; then return 0; fi
  if ! command -v npm >/dev/null 2>&1; then
    echo "ERROR: 未检测到 netlify CLI 且系统缺少 npm，请先安装 Node.js/npm。" >&2
    return 1
  fi
  echo ">> 未检测到 netlify CLI，正在安装到独立缓存 $CLI_CACHE_DIR ..." >&2
  mkdir -p "$CLI_CACHE_DIR"
  for attempt in 1 2; do
    if npm install --prefix "$CLI_CACHE_DIR" --no-audit --no-fund netlify-cli >/dev/null 2>&1; then
      break
    fi
    echo ">> 安装第 ${attempt} 次未成功，重试..." >&2
  done
  export PATH="$PATH:$CLI_CACHE_DIR/node_modules/.bin"
  command -v netlify >/dev/null 2>&1
}

if ! ensure_cli; then
  echo "ERROR: netlify CLI 安装失败，请检查网络或手动安装 netlify-cli 后重试。" >&2
  exit 1
fi

# ===== 归一化部署目录（先保留原文件/目录名再建临时目录）=====
DEPLOY_DIR=""
RAW_NAME=""
if [ -d "$TARGET" ]; then
  DEPLOY_DIR="$(cd "$TARGET" && pwd)"
  RAW_NAME="$(basename "$DEPLOY_DIR")"
elif [ -f "$TARGET" ]; then
  case "$TARGET" in
    *.html|*.htm)
      RAW_NAME="$(basename "$TARGET")"
      RAW_NAME="${RAW_NAME%.html}"
      RAW_NAME="${RAW_NAME%.htm}"
      TMPD="$(mktemp -d)"
      cp "$TARGET" "$TMPD/index.html"
      DEPLOY_DIR="$TMPD"
      CLEANUP="$TMPD"
      ;;
    *)
      echo "ERROR: 单文件部署仅支持 .html/.htm；目录部署请传目录路径。" >&2
      exit 1
      ;;
  esac
else
  echo "ERROR: 不支持的部署目标类型: $TARGET" >&2
  exit 1
fi

sanitize_slug() {
  python3 -c 'import re, sys
s = sys.argv[1].lower()
s = re.sub(r"[^a-z0-9-]+", "-", s)
s = re.sub(r"-{2,}", "-", s).strip("-")
print(s[:63].strip("-"))' "$1"
}

if [ -n "$SITE_NAME" ]; then
  SITE_NAME="$(sanitize_slug "$SITE_NAME")"
else
  SITE_NAME="$(sanitize_slug "$RAW_NAME")"
fi

if [ -z "$SITE_NAME" ]; then
  RAND_SUFFIX="$(python3 -c 'import secrets, datetime; print(datetime.date.today().strftime("%Y%m%d") + "-" + secrets.token_hex(2))')"
  SITE_NAME="site-${RAND_SUFFIX}"
fi

echo ">> 账号: $ACCT_EMAIL (凭证方式: $AUTH_MODE)" >&2
echo ">> 部署目录: $DEPLOY_DIR (目标站点名: $SITE_NAME)" >&2

# ===== 幂等查站与建站（纯 JSON 接口，不解析人类终端文本）=====
lookup_site_id() {
  local name="$1"
  local payload=""
  if [ "$AUTH_MODE" = "token" ]; then
    payload="$(curl -sS -m 30 -G -H "Authorization: Bearer $NF_TOKEN" \
      --data-urlencode "name=$name" --data-urlencode "per_page=100" \
      "https://api.netlify.com/api/v1/sites" 2>/dev/null)"
  else
    payload="$(netlify api listSites --data "$(python3 -c 'import json,sys; print(json.dumps({"name": sys.argv[1], "per_page": 100}))' "$name")" 2>/dev/null)"
  fi
  printf '%s' "$payload" | python3 -c 'import json, sys
target = sys.argv[1]
try:
    items = json.load(sys.stdin)
    if isinstance(items, list):
        for s in items:
            if isinstance(s, dict) and s.get("name") == target and s.get("id"):
                print(s["id"])
                break
except Exception:
    pass' "$name"
}

create_site_api() {
  local name="${1:-}"
  local body="{}"
  if [ -n "$name" ]; then
    body="$(python3 -c 'import json,sys; print(json.dumps({"name": sys.argv[1]}))' "$name")"
  fi
  local resp=""
  if [ "$AUTH_MODE" = "token" ]; then
    resp="$(curl -sS -m 30 -X POST \
      -H "Authorization: Bearer $NF_TOKEN" \
      -H "Content-Type: application/json" \
      -d "$body" \
      "https://api.netlify.com/api/v1/sites" 2>/dev/null)"
  else
    resp="$(netlify api createSite --data "$body" 2>/dev/null)"
  fi
  printf '%s' "$resp" | python3 -c 'import json, sys
try:
    d = json.load(sys.stdin)
    if isinstance(d, dict) and d.get("id"):
        print(d["id"])
except Exception:
    pass'
}

SITE_ID="$(lookup_site_id "$SITE_NAME")"

if [ -z "$SITE_ID" ]; then
  echo ">> 站点不存在，正在创建: $SITE_NAME" >&2
  SITE_ID="$(create_site_api "$SITE_NAME")"
  if [ -z "$SITE_ID" ]; then
    echo ">> 指定名称不可用（可能已被全局占用），回退为自动命名创建..." >&2
    SITE_ID="$(create_site_api "")"
  fi
fi

if [ -z "$SITE_ID" ]; then
  echo "ERROR: 无法确定或创建 Netlify 站点，请检查账号配额或网络权限。" >&2
  exit 1
fi

echo ">> 站点 ID: $SITE_ID" >&2

# ===== 生产部署（严格检验退出码与 JSON 返回，带一次重试）=====
DEPLOY_ERR_FILE="$(mktemp)"

parse_deploy_url() {
  python3 -c 'import json, re, sys
raw = sys.stdin.read()
try:
    d = json.loads(raw)
    if isinstance(d, dict):
        for key in ("ssl_url", "url", "deploy_url"):
            val = d.get(key)
            if isinstance(val, str) and val.startswith("https://"):
                print(val.rstrip("/"))
                sys.exit(0)
except Exception:
    pass
m = re.search(r"\{[\s\S]*\}\s*$", raw)
if m:
    try:
        d = json.loads(m.group(0))
        for key in ("ssl_url", "url", "deploy_url"):
            val = d.get(key)
            if isinstance(val, str) and val.startswith("https://"):
                print(val.rstrip("/"))
                sys.exit(0)
    except Exception:
        pass'
}

deploy_once() {
  netlify deploy --dir="$DEPLOY_DIR" --prod --site "$SITE_ID" --json 2>"$DEPLOY_ERR_FILE"
}

DEPLOY_RC=0
OUT="$(deploy_once)" || DEPLOY_RC=$?
URL=""
if [ "$DEPLOY_RC" -eq 0 ]; then
  URL="$(printf '%s' "$OUT" | parse_deploy_url)"
fi

if [ "$DEPLOY_RC" -ne 0 ] || [ -z "$URL" ]; then
  echo ">> 首次部署未确认成功 (rc=$DEPLOY_RC)，重试一次..." >&2
  DEPLOY_RC=0
  OUT="$(deploy_once)" || DEPLOY_RC=$?
  if [ "$DEPLOY_RC" -eq 0 ]; then
    URL="$(printf '%s' "$OUT" | parse_deploy_url)"
  fi
fi

if [ "$DEPLOY_RC" -ne 0 ] || [ -z "$URL" ]; then
  echo "ERROR: Netlify 生产部署失败 (rc=$DEPLOY_RC)。" >&2
  [ -s "$DEPLOY_ERR_FILE" ] && cat "$DEPLOY_ERR_FILE" >&2
  [ -n "$OUT" ] && printf '%s\n' "$OUT" | tail -n 20 >&2
  exit 1
fi

# ===== 部署后健康校验（带短退避）=====
CODE="000"
for wait_sec in 0 3 6; do
  [ "$wait_sec" -gt 0 ] && sleep "$wait_sec"
  CODE="$(curl -s -o /dev/null -m 20 -w '%{http_code}' "$URL" 2>/dev/null || echo 000)"
  if [ "$CODE" = "200" ] || [ "$CODE" = "304" ]; then
    break
  fi
done
echo ">> 健康校验: $URL -> HTTP $CODE" >&2

# ===== 可选：阿里云 DoH 国内 DNS 解析旁证 =====
if [ "$VERIFY_CN" -eq 1 ]; then
  HOST="$(printf '%s' "$URL" | sed -E 's#^https?://([^/]+).*#\1#')"
  CN_IPS="$(curl -sS -m 15 "https://dns.alidns.com/resolve?name=${HOST}&type=A" 2>/dev/null \
    | python3 -c 'import json, sys
try:
    d = json.load(sys.stdin)
    if d.get("Status") == 0:
        ips = [a.get("data") for a in d.get("Answer", []) if a.get("type") == 1 and a.get("data")]
        print(",".join(ips))
except Exception:
    pass')"
  if [ -n "$CN_IPS" ]; then
    echo ">> 国内 DNS 旁证 (AliDNS): CN_DNS_OK $HOST -> $CN_IPS" >&2
  else
    echo ">> 国内 DNS 旁证 (AliDNS): CN_DNS_WARN $HOST 未拿到 A 记录，请人工复验" >&2
  fi
fi

echo ""
if [ "$CODE" = "200" ] || [ "$CODE" = "304" ]; then
  echo "DEPLOY_OK $URL"
else
  echo "DEPLOY_UNVERIFIED $URL (HTTP $CODE)"
  echo ">> 警告: Netlify 已返回部署 URL，但健康校验仍为 HTTP ${CODE}，可能仍在 CDN 传播，请复验后再对外分发。" >&2
fi
