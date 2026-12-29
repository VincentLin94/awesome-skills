---
name: roadtrip
description: >-
  Build a research-backed, interactive HTML travel atlas for road trips, trekking,
  public-transit, or hybrid itineraries. Use this whenever the user asks to plan,
  research, compare, or deep-dive a trip / road trip / 旅行路线 / 自驾路线 / 徒步攻略 /
  旅游攻略 / travel itinerary — especially when they care about real traveler
  experiences, recent policy/road checks, honest budget breakdowns, and a
  shareable visual deliverable. Adapts logistics to the trip's real travel mode
  (self-drive, trekking, public-transit, or hybrid), ships a reusable render
  engine (assets/engine/index.html + data.js + local assets/), and pairs cleanly
  with netlify-deploy when an online shareable URL is requested.
---

# Roadtrip — Interactive Travel Atlas

This skill turns a travel-planning request into a research-backed, **interactive
HTML travel atlas**. Good trip plans fail in two predictable ways: relying on
SEO/ad copy instead of real traveler & official-notice checks, and being vague
about money, transit, or safety boundaries. The workflow below bakes both in.

The job has three phases. Do them in order — don't jump to building the page
before parameters are locked and research is gathered, or the deliverable will
be "粗糙" (rough) and need a remake.

```
Phase 1  Lock parameters  →  Phase 2  Research (subskill)  →  Phase 3  Build deliverable
         (ask if missing)     (social sources first)           (frontend-design HTML map)
```

---

## Phase 1 — Lock the required parameters

A route plan is only as good as its constraints. Before any research, make sure
you have the parameters below. **If a required one is missing and can't be
inferred from context, ask the user — do not guess and barrel ahead.** Guessing
budget or dates wastes a full research+build cycle.

### Required (must have before proceeding)

| Param | Why it's required | If missing |
|-------|-------------------|------------|
| **Dates / duration** | Drives season (秋景? 雪季?), daylight hours, route length | Ask: which month, how many days |
| **Budget** | Determines feasible destinations; every route is graded against it | Ask: total or per-person, and what it includes/excludes (餐饮? 购物?) |
| **Travelers** | Per-person vs total cost; car size; pace | Ask: how many people |
| **Origin** | Long-haul flight cost & routing is a big budget line | Ask: departure city |
| **Region / hemisphere preference** | Narrows candidate routes | Ask, or offer N/S hemisphere split |
| **Travel mode (`mode`)** | Determines whether to plan rental-car driving vs. shuttle/transit/trekking logistics | Infer from request/destination (`self-drive`, `trekking`, `public-transit`, `hybrid`); never force a rental car onto car-restricted destinations |

### Strong defaults (apply unless the user overrides)

- **Match `mode` to the trip, not habit.** Use `self-drive` when the user asks
  for road trips/自驾 or when the region genuinely favors driving; switch to
  `trekking`, `public-transit`, or `hybrid` when private vehicles are restricted
  (e.g. car-free valleys/parks), high-altitude fatigue makes driving unwise, or
  shuttle/rail is strictly cheaper and cleaner. Never force a parked rental car
  onto a trekking itinerary just to fill a drive card.
- **Budget excludes dining** unless stated otherwise — confirm what's in/out.
- **Real-traveler sourcing over ads** — see Phase 2.
- **"At least 5 mature routes"** when the user asks for options, unless they
  specify a count. Prefer routes with strong, consistent positive traveler
  reviews over obscure ones.

### Capture preferences (carry them through every phase)

Note and respect stated **route preferences and expectations**: scenery type
(自然风景/秋景/雪山/海岸), pace (紧凑/休闲), exclusions (已去过的地区, 不考虑的
大洲), and any "feel" cues (避开人多/小众/经典). Re-state your understanding back
to the user in one line before building, so a wrong assumption is caught early.

When in doubt about scope, ask **one tight batch of questions**, then proceed.
Don't drip-feed questions across turns.

---

## Phase 2 — Research via the source-retrieval subskill

The differentiator of this skill is **where the data comes from**. Web search
results are SEO-bid and ad-polluted; they distort toward whoever paid. Authentic
social sources (real travelers posting photos, gripes, GPS tracks, receipts) are
the primary source. Web search is the *fallback / cross-check*, not the lead.

**Run the bundled research workflow** in `references/source-retrieval.md`. It
provides `scripts/sensight_fetch.py`, which wraps the Sensight skill
(小红书/微博/微信公众号/Twitter) with automatic authentication and empty-result
degradation, plus the web fallback chain — one repeatable per-route procedure
that works across agent environments. Read that file and follow it for **each
candidate route**.

What you must come out of Phase 2 with, **per route**:

1. **Authentic experience signal** — what real travelers actually say (highlights,
   complaints, "避坑" warnings). Keep 1–3 short real quotes per route with platform
   attribution (小红书/微博/etc.) for the deliverable.
2. **Mode-matched logistics & latest notices** —
   - For `self-drive` / `hybrid`: total drive distance, suggested vehicle, road
     difficulty, 左舵/右舵, parking/fuel/charging notes, permits.
   - For `trekking` / `public-transit` / `hybrid`: intercity + local shuttle
     connections, elevation gain/altitude hazards, current open/closed or
     restricted zones, daily reservation/entry caps, and bailout/retreat rules.
   - Always verify the **latest official announcements** (road openings, closures,
     entry reservation caps, restricted/forbidden areas) dated up to the current
     season — never rely solely on outdated blog posts.
3. **Cost breakdown** — airfare, rental car, fuel, lodging, tickets, visa/insurance.
   Enough to total a **per-route, all-travelers estimate** and grade it against
   the budget (达成 / 偏紧 / 超预算 + how to cut cost).
4. **Day-level skeleton** — the ordered stops with a one-line "why" each, so the
   swipeable day-cards have real content.
5. **Per-spot field notes** — for **every named 景点/spot** on the itinerary,
   search and capture enough to fill its click-to-expand modal: **由来** (origin /
   history / how it formed + its name story), **看点价值** (signature views, best
   season/time, why it beats nearby alternatives), and **游客评价** (1–3
   attributed real quotes incl. honest gripes/避坑). Optionally 门票/缆车/停车/
   适游时长 and a source link. This is per-spot, not per-route — the modals must be
   real and specific, so search each spot (parallelize across spots/routes).

Parallelize research across routes (one agent per route) when you have many — it
keeps bulky intermediate output out of the main thread. See the subskill file.

---

## Phase 3 — Build the interactive deliverable

### Start from the bundled render engine, then customize only when needed

Copy **`assets/engine/index.html`** from this skill into `<work_dir>/index.html`
and author **`<work_dir>/data.js`** (`TRIP` meta + `ROUTES` array) against the
field contract in `references/output-spec.md`. Do **not** waste time rewriting
1,500 lines of HTML/CSS/JS from scratch unless the user asks for a bespoke visual
redesign (in which case pair with `awesome-design` or `frontend-design` while
preserving the `data.js` contract).

When the trip content is ready, run the bundled build to optimize and verify the
deploy directory:

```bash
python3 scripts/build_standalone.py <work_dir>
```

It (1) converts `assets/*.jpeg|*.jpg` to downscaled **WebP** using Pillow (or
automatically falling back to `magick` / `cwebp`) and rewrites refs in `data.js`
+ `index.html`; (2) **verifies** every referenced asset exists on disk and that
zero forbidden/expiring URLs remain (hard-fails otherwise); and (3) reports the
directory deploy-ready. **The deploy artifact is the whole working directory**
(`index.html` + `data.js` + `assets/`); use `--inline` only when a single-file
hand-off is strictly required.

Follow `references/output-spec.md` for the exact structure, the interactive
components that are mandatory, and the design tokens
(parchment/topographic field-journal aesthetic, north=秋色 ochre vs
south=spring teal). Key requirements to honor:

- **Write from the traveler's perspective — no filler, no meta-commentary.** Every
  line of copy must give the traveler something to act on or feel. Cut any sentence
  that narrates the obvious or describes the artifact instead of the trip:
  "图上那条虚线就是全程自驾轨迹", "逐日细节见下方行程卡片", "本图展示了……",
  "如图所示", "以下是……的介绍" — all forbidden. **Also forbidden: addressing the
  person who commissioned the page or narrating the making-of** — the page is a
  finished guide the traveler reads, not a task hand-off. Never write "这版是按你
  锁定的节点重排的", "按你的要求调整了……", "根据你锁定的节点", or reference
  "版本 / 这一版 / 需求 / 调整". Say the plan directly in a stable present-tense guide
  voice ("这条线的节奏:D2 从喀什直接顶到木吉乡看大地之眼"). The user reads a plan,
  not a description of a plan. A caption/intro either carries real substance (season
  window, why this order, a concrete tip) or it does not exist — when in doubt,
  delete the line rather than pad it. This applies to ALL prose: section intros,
  captions, modal text, verdicts. It is a hard quality-bar item, not a nice-to-have.
- **A hand-drawn full-route overview map is a CORE component of every guide** —
  right after the hero, before the day-card deck. It is one complete illustrated map
  of the whole route (all stops & POIs labelled, directional tracks distinguishing
  transit/hiking/forbidden zones, compass rose), in a warm parchment hand-drawn
  style — NOT a text list of legs. Generate via the host's image generator when
  available, OR author a crisp local hand-drawn SVG at `assets/roadmap.svg` when
  no image generator is available (often sharper and more accurate for Chinese POI
  labels). Store as `mapImage` in `data.js`.
- **Itinerary as a swipeable day-card deck**, NOT a connected node/dot map. Each
  day is a horizontally swipeable card that fuses 路线 / 路况 / 预估距离 / 驾车时间
  plus a generated destination scenery image. The old clickable SVG node map is
  deprecated — do not use it. **One card = exactly ONE day, and one swipe / one
  prev-next click = exactly one card** (full-deck-width cards that snap, so a card
  can never be truncated at the viewport edge). Split a 13-day trip into 13
  single-day cards (`DAY 1` … `DAY 13`), never a `DAY 6–7` range.
- **Load fast and never render blank blocks.** Keep images as external `assets/`
  refs, preload `assets/hero.webp` statically in `<head>` when a hero image is
  used, lazy-load off-screen images (`loading="lazy"`), and **never hide sections
  behind `opacity: 0` scroll-reveal or delay-draw the budget donut only on scroll**
  (causes blank boxes and grey rings in screenshots, fast scrolling, and PDF print).
- **Multi-plan output gets a sticky top route-nav.** When the deliverable carries
  ≥2 routes (the usual "give me options" case), pin a fixed/sticky top menu of the
  route titles so the user can jump between routes on a long page; it auto-hides
  for a single-route page. See §1b in `references/output-spec.md`.
- **Single-plan deep-dive is a separate page.** If the user later asks to 细化 /
  深入 ONE chosen route, do NOT re-emit the 5-route compare page — generate a
  standalone page for just that route (`ROUTES` has one element, so the route-nav,
  compare strip, and the bottom "🏁 最终推荐 / final verdict" ranking all auto-hide),
  going materially deeper across 交通 / 驾驶路线 / 景区环境 / 美食 / 人文 / 预算. A
  single-route guide must NOT carry a final recommendation/No.1 ranking at its foot:
  the traveler has already picked this route, so a ranking is redundant filler.
  See "Single-plan detailed page" (§single-plan) in `references/output-spec.md`.
- **Honest visual policy — no mismatched stock photos, ever.**
  - When an image generator (`imagegen` / `nanodraw` / host native tool) is
    available, generate unique per-day scenery (`<route>_d<n>.jpeg`) and authentic
    dish photos (`<route>_food<n>.jpeg`).
  - When no image generator is available, **do NOT scrape generic or mismatched
    stock photos** (e.g. substituting Cantonese hotpot for Tibetan yak hotpot or
    raw muddy mushrooms for soup) just to fill a slot. Omit `d.img` / `f.file` and
    let `assets/engine/index.html` render clean typographic day & dish cards — or
    use strictly verified local photos/SVGs that genuinely match the subject.
- **Every named spot is click-to-expand**: each 景点 on a day-card opens a modal
  ("field note") organized as 由来 → 看点价值 → 游客评价 (+ optional practical
  line), filled with real, sourced Phase-2 research. Don't crowd the card — depth
  lives in the modal.
- **Hero top header / eyebrow** rendered verbatim as `Vincent's Roadtrip`. The
  **title must be romantic & poetic**, and the premise/description prose carries a
  tasteful lyrical touch — this is the Vincent voice. Romance the framing, never
  the data (sources & budget verdicts stay honest). Do not introduce any other
  branding line (e.g. an "Atlas Field Notes / 探险地图手记" eyebrow) — that naming
  is retired; `Vincent's Roadtrip` is the only overline.
- **Destination overview is a THREE-card cluster — 人文 / 美食 / 预算明细 — with
  the budget donut as the 预算 card.** Do NOT add a 风景/scenery card here. The 美食
  card enumerates ~4–6 signature dishes with location/price/why; show verified or
  generated dish photos when available, or clean typographic dish tiles when no
  authentic photo/generator is available.
- **Fixed footer signature**, rendered verbatim: `Powered by Vincent's Roadtrip`.
- **Size type for a 1080p (1920×1080) desktop viewport** — generous, readable
  fonts (root ≥17px, body ≈19px, no visible text below 15px). Earlier outputs
  were too small; do not shrink text to fit.

**Every resource in the HTML must be non-expiring and globally reachable.** Image
generators and internal tools return *signed, expiring, region-locked* URLs
(`x-orig-expires`, `-img-sign-`, `lk3s=`, corp hosts) that 403 once they expire or
when opened from another region — that is a broken deliverable. The build script
`scripts/build_standalone.py` keeps everything local for you (optimizes images to
WebP under `assets/`, references them by relative path) and runs the **pre-delivery
resource audit** as a hard gate. If you instead authored a single hand-written
HTML with remote image URLs, `scripts/localize_assets.py` downloads + rewrites +
audits that. See "Render-engine pipeline", "Resource portability" and
"Pre-delivery resource audit" in `references/output-spec.md`.

After passing `scripts/build_standalone.py <work_dir>`, **deliver the directory**
(`index.html` + `data.js` + `assets/`). When the user wants a shareable online URL
(especially reachable in mainland China), chain directly with **`netlify-deploy`**
on the whole `<work_dir>` directory (or use `--inline` only when a single offline
HTML file is explicitly requested). For a **multi-route** compare page, also give a concise
verdict table (route → budget → feasibility → recommendation rank). For a
**single-route** deep-dive, skip the ranking — deliver only that one route's
honest budget verdict inline. Conclusions come *after* the file is built and
uploaded, not interleaved with tool calls.

---

## Quality bar (what "not 粗糙" means)

- Every route is graded honestly against the budget, including ones the user
  asked for that bust it (keep them, label "超预算", give cost-cut advice).
- **All copy is written from the traveler's perspective — zero filler or
  meta-commentary.** No sentence narrates the obvious or describes the artifact
  ("图上那条虚线就是全程自驾轨迹", "逐日细节见下方行程卡片", "如图所示", "本图展示……").
  Every caption/intro/verdict either carries actionable substance or is cut.
- **A hand-drawn full-route overview map is present** — one complete illustrated
  map of the whole route in the medieval & rustic 羊皮纸 style, placed right after
  the hero, with every stop labelled and a directional track. Not a text list of
  legs (that duplicates the day cards).
- Logistics match the trip's real `mode`: `self-drive`/`hybrid` shows a full drive
  card; `trekking`/`public-transit` shows real intercity/shuttle connections,
  open/closed or forbidden-zone fact checks, and safety/retreat boundaries — never
  forcing an unnecessary rental car.
- Real social quotes are present and attributed — not paraphrased marketing.
- The itinerary is a **swipeable day-card deck** (each card carries 路线/路况/
  距离爬升/耗时 + unique per-day photo when generated/verified, never duplicated) and the
  destination overview tail is a **three-card cluster — 人文 / 美食 / 预算明细**
  (no redundant 风景 card), with an immediately visible SVG budget donut and
  authentic dish cards (real/generated photos or clean typographic tiles — zero
  mismatched stock photos).
- Type is sized for a 1080p desktop viewport — comfortably readable, nothing tiny.
- The footer carries the verbatim signature `Powered by Vincent's Roadtrip` and no
  retired "Atlas Field Notes / 探险地图手记" branding line anywhere on the page.
- No blank sections, unrendered grey donuts, or broken/mismatched images on first
  load, scroll, screenshot, or print.
- **Every resource is non-expiring and globally reachable** — built via
  `scripts/build_standalone.py`, which optimizes images to local WebP `assets/` refs
  and fails unless zero signed/expiring/region-locked URLs remain. The directory is
  deployed whole so `assets/` travels with the page. A page that 403s after a
  signature expires or is blocked in another region is not done.
- **Loads fast** — images stay external + lazy-loaded, the hero is preloaded, and
  the build downscales/WebP-converts them, so first paint is ~1s, not >10s.
- A clear recommendation ranking closes a **multi-route** report; a **single-route**
  deep-dive omits it entirely (the traveler already chose — a No.1 ranking is
  redundant filler and must not appear).

If any of these is missing, the deliverable isn't done.
