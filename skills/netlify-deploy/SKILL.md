---
name: netlify-deploy
description: 把静态 HTML 页面 / 单页应用 / 前端产物部署到 Netlify 线上，返回国内可直连、可公开分发的 URL（形如 https://<name>.netlify.app）。当用户要求“部署到线上 / 上线 / 发布 / 给我一个可分享的公网链接 / deploy 到 Netlify / 把这个 HTML 放到网上 / 国内能打开的链接 / Vercel 国内打不开换一个”时使用。优先读取运行环境的 NETLIFY_AUTH_TOKEN，也支持复用本机已登录的 netlify CLI 会话。适用于纯静态项目（HTML/CSS/JS、单文件页面、海报页、旅行攻略目录、报告页等）；需要 build 的项目先本地构建再部署产物目录。
---

# netlify-deploy

把静态 HTML 或静态产物目录部署到 Netlify，产出**国内通常可直连**的公网 URL。脚本不内置凭证，优先读取 `NETLIFY_AUTH_TOKEN`，未设置时自动检测本机已有的 `netlify` CLI 登录态；两者皆缺失时明确报错并给出配置步骤。

## 为什么用 Netlify

Vercel 的 `*.vercel.app` 在国内网络常被阻断；Netlify 的 `*.netlify.app` 边缘节点在国内通常可直接访问，且适合整目录静态发布（如 `index.html + data.js + assets/`），免费额度宽裕。

## 何时使用

用户表达以下任一意图即触发：
- “部署到线上 / 上线 / 发布 / publish / deploy”
- “给我一个可分享的公网链接 / 分发这个页面”
- “把这个 HTML / 页面 / 应用放到网上”
- “国内能打开的链接 / 换个国内能访问的 / Vercel 国内打不开”
- “部署到 Netlify”

## 快速开始

部署目录（推荐，目录内含 `index.html` 与相对资源目录如 `assets/`）：

```bash
bash "{skill_path}/scripts/deploy.sh" [--verify-cn] <目标目录> [站点名]
```

部署单个 HTML 文件（脚本会用原文件名生成默认站点 slug，并复制到临时目录命名为 `index.html`）：

```bash
bash "{skill_path}/scripts/deploy.sh" [--verify-cn] <某文件.html> [站点名]
```

输出合同：
- `DEPLOY_OK https://<name>.netlify.app`（退出码 `0`）：Netlify 生产发布成功且首页健康校验返回 `200/304`，可直接交付。
- `DEPLOY_UNVERIFIED https://<name>.netlify.app (HTTP <code>)`（退出码 `0`）：Netlify 返回了生产 URL 但首页暂未 200（可能 CDN 传播中），交付时必须如实提示用户复验，不宣称已完全可用。
- 退出码非 `0`：前置认证、建站或生产部署失败，停止交付并向用户汇报真实报错与解除阻塞步骤。

## 工作流

1. **确认产物**：定位要部署的静态目录或 `.html` 文件。若目录含相对资源（如 `data.js`、`assets/`），必须传整个目录而非单个 HTML。
2. **执行部署**：调用 `scripts/deploy.sh`（需附带国内 DNS 旁证时加上 `--verify-cn`）。脚本按顺序完成：校验凭证 → 准备隔离 CLI → REST API 幂等查站/建站 → `netlify deploy --prod --json`（失败重试 1 次）→ 退避健康校验 → 可选阿里云 DoH 探测。
3. **交付与口径**：将最终 URL 返回用户；若做了 `--verify-cn` 且返回 `CN_DNS_OK`，可说明“全球 200 + 国内 DNS 正常解析”，最终以真实国内网络打开为准（完整探测方法见 `references/verify-china-access.md`）。

## 冷启动凭证配置

当脚本提示缺少凭证退出时，直接引导用户任选其一：
1. **推荐（无交互）**：打开 [Netlify Personal Access Tokens](https://app.netlify.com/user/applications#personal-access-tokens) 创建 Token，并在运行环境配置 `export NETLIFY_AUTH_TOKEN="<token>"`。
2. **本机交互登录**：在终端运行 `npx netlify-cli login` 授权一次，脚本后续可自动复用本机 CLI 会话。

严禁将 Token 写入脚本、部署产物或仓库，严禁在日志与回复中回显任何凭证内容。

## 脚本内置保障

- **零全局污染**：缺失 CLI 时安装到 `~/.cache/netlify-deploy-cli`（可用 `NETLIFY_CLI_CACHE_DIR` 覆盖），不改写全局 `~/.npmrc`。
- **API 幂等建站**：通过 Netlify REST API / `netlify api` 返回结构化 JSON 查站与建站，避免 CLI 输出格式或 ANSI 颜色变更导致解析失败；名称被全局占用时自动回退随机名。
- **安全默认命名**：单文件沿用原文件名生成 slug；纯中文等清洗后为空的名称自动生成 `site-YYYYMMDD-<随机4位>`，避免覆盖已有站点。
- **严禁假成功**：显式检查 `netlify deploy --json` 的退出码与返回 URL，部署失败直接非零退出；`trap` 保证临时目录清理。

## 重要约束

- **纯静态优先**：HTML/CSS/JS、单页应用、静态目录直接部署；需要 build 的项目先本地构建再传 `dist`/`build`/`out`。
- **站点名规则**：Netlify 子域仅允许小写字母、数字和连字符（最长 63 字符），脚本会自动清洗。

## 参考

- `scripts/deploy.sh` — 部署主脚本（双凭证支持 + 隔离 CLI + REST API 幂等建站 + JSON 部署校验 + 可选 `--verify-cn`）
- `references/verify-china-access.md` — 国内可达性旁证与多节点复验方法
