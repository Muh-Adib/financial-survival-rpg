# Asset Production Backlog (`A02`–`A08`) & Supervisor Collaboration Brief

- **Parent Issue:** `#8` | **Control:** `#7` | **WP0 Task Link:** `W5-03` (`P0`), `W7-04` (`P1`), `W4-01` (`P0`)
- **Mode:** `REVIEW_ONLY` planning & inventory ONLY — **0 binary assets delivered or claimed complete yet**.
- **Environment Blocker (`ENV-BLENDER-01`):** `blender` is NOT installed on the current remote VM (`command -v blender` = `NO`). Blender orthographic source production & sprite exports require either post-`G0` authorized installation (`sudo apt-get` / official Blender release) or external artist/workstation export committed with provenance.

## 1. Complete Atomic Asset Production Inventory (`A02`–`A08`)

Every item below maps to `D04, D04.1, D08, D08.1, D10, D10.1, D30, D31` and is tracked cleanly as `P0` free core vs `P1/P2` conditional/cosmetic expansion (`zero silent drops`).

| Asset Group | Item IDs (Candidate) | Scope / Zone | Format & Size | Editable Source Needed | Target Phase | Status |
|---|---|---|---|---|---|---|
| `A01` Art Bible | `DOC-ART-01` | Global | `ART-DIRECTION-BIBLE.md` | Markdown spec | `WP0` | `SPEC_DRAFT` (this PR) |
| `A02` Avatar Base | `AVT-BODY-01..03`, `AVT-FALLBACK-00` | Modular 2D | PNG RGBA `512x512` | `.svg`/`.kra`/`.psd` | `P0` | `PLANNED` (blocked `G0`) |
| `A02` Hair & Expressions | `AVT-HAIR-01..04`, `AVT-EXPR-01..04` | `steady/focused/celebrate/recover` | PNG RGBA `512x512` | Layered vector/raster | `P0` | `PLANNED` |
| `A02` Outfits & Props | `AVT-OUTFIT-01..04`, `AVT-PROP-01..04` | Casual, work, shield badge, notebook | PNG RGBA `512x512` | Layered vector/raster | `P0` / `P1` | `PLANNED` |
| `A03` Terrain & Environment | `TILE-GRASS-01..03`, `TILE-PATH-01..04`, `PROP-TREE-01..02`, `PROP-ROCK-01..02`, `PROP-FOLIAGE-01..03` | Base Living World grid (`128x64`/`256x128`) | PNG RGBA + Atlas | `.blend` ortho 2:1 | `P0` | `PLANNED` (`ENV-BLENDER-01`) |
| `A03` Zone 1 — Home Base | `ZONE-HOME-01` (+ upgraded tier `02`) | Home Base (`2x2` plot) | PNG `512x512` + static | `.blend` ortho 2:1 | `P0` | `PLANNED` (`ENV-BLENDER-01`) |
| `A03` Zone 2 — Productive Workshop | `ZONE-WORK-01` (+ upgraded `02`) | Productive Workshop (`2x2` plot) | PNG `512x512` + static | `.blend` ortho 2:1 | `P0` | `PLANNED` (`ENV-BLENDER-01`) |
| `A03` Zone 3 — Learning Zone | `ZONE-LEARN-01` (+ desk/library `02`) | Learning Zone (`2x2` plot) | PNG `512x512` + static | `.blend` ortho 2:1 | `P0` | `PLANNED` (`ENV-BLENDER-01`) |
| `A03` Zone 4 — Emergency Shield Zone | `ZONE-SHIELD-01` (`Liquid Shield` beacon/vault) | Emergency Shield Zone (`2x2` plot) | PNG `512x512` + static | `.blend` ortho 2:1 | `P0` | `PLANNED` (`ENV-BLENDER-01`) |
| `A04` Zone 5 — Achievement Zone | `ZONE-ACHIEVE-01` (Chronicle monument) | Achievement Zone (`2x2` plot) | PNG `512x512` + static | `.blend` ortho 2:1 | `P0` / `P1` | `PLANNED` (`ENV-BLENDER-01`) |
| `A04` Zone 6 — Journey & Mobility | `ZONE-MOBILITY-01` (declared/real mobility symbolic bay) | Journey & Mobility (`2x2` plot) | PNG `512x512` + static | `.blend` ortho 2:1 | `P0` / `P1` | `PLANNED` (`ENV-BLENDER-01`) |
| `A04` Zone 7 — Growth Zone | `ZONE-GROWTH-01` (garden/greenhouse growth) | Growth Zone (`2x2` plot) | PNG `512x512` + static | `.blend` ortho 2:1 | `P0` / `P1` | `PLANNED` (`ENV-BLENDER-01`) |
| `A05` Financial & Game Icons | `ICO-FIN-01..16`, `ICO-SKILL-01..10`, `ICO-QUEST-01..06`, `ICO-BADGE-01..08` | Accounts, Pockets, HP, Shield, Recovery, 10 Skills, Quests | SVG + PNG `@1x/@2x/@3x` | Vector `.svg` | `P0` | `PLANNED` |
| `A05` State Illustrations | `ILL-LOADING-01`, `ILL-EMPTY-01`, `ILL-RECOVERY-01`, `ILL-ERROR-01`, `ILL-OFFLINE-01` | Non-shaming states (all screens) | SVG / PNG `512x384` | Vector `.svg` | `P0` | `PLANNED` |
| `A06` Pipeline & Manifest | `PIPE-BLENDER-01`, `ASSET-MANIFEST-01` | Ortho preset + atlas packer + manifest check | Python/Blender script + JSON | `ASSET-MANIFEST-SCHEMA.md` | `W5-03` | `SPEC_DRAFT` |
| `A07` Runtime Render Spike | `SPIKE-RENDER-01` | Flutter Flame/Canvas vs `CustomPainter` on `3GB RAM` Android | Dart benchmark test | App spike post-`G0` | `W5-03`/`W8-03` | `PLANNED` |
| `A08` Acceptance QA | `QA-ART-01` | Visual golden seams, pivot, offline, reduced-motion, TalkBack | Golden PNG diffs | Integrated QA | `W5-03`/`W8-03` | `PLANNED` |

## 2. Verified Reference Sources (Kenney CC0 — Prototype Candidates Only)
- **Status:** `NOT_DOWNLOADED` (reference links verified 9 Dec 2026 in `#8`; never integrated without downloading exact archive, checking bundled `License.txt`, recording archive SHA-256, and confirming original replacements before commercial scale):
  - Kenney Isometric Tiles Buildings: https://kenney.nl/assets/isometric-tiles-buildings (`CC0` stated on page)
  - Kenney Isometric Tiles Landscape: https://kenney.nl/assets/isometric-tiles-landscape (`CC0` stated on page)
  - Kenney Isometric Tiles Vehicles: https://kenney.nl/assets/isometric-tiles-vehicles (`CC0` stated on page)
  - Kenney Support / Licensing FAQ: https://kenney.nl/support
  - Blender Orthographic Camera Reference: https://docs.blender.org/manual/id/5.2/render/cameras.html
- **Budget Separation (`OD-07d`):** P0 starter world + default avatar/icons are **100% free (`Rp0` / `$0`)**. Optional paid cosmetic variants (`W10-03`) are strictly additive `P2` items with zero HP, XP, or wealth privilege.

## 3. Acceptance & Performance Gates (`A07` / `A08`)
- Every committed asset MUST have an entry in `asset_manifest.v1.json`, committed source file (`.svg`/`.blend`), verified license, SHA-256 checksum, `accessibilityLabelId`/`En`, and `reducedMotionVariant`.
- Real device render verification on `3GB RAM` Android (`OD-07a`): zero tile seam artifacts, accurate painter's depth sorting, offscreen animation paused, LRU cache bounded, offline launch passes with 0 network asset dependencies.

## 4. Request to ChatGPT Senior Supervisor (`#8` / `#7`)
Per `#8` delivery contract, once this PR (`docs/asset-art-bible-and-backlog`) is opened:
1. Review `ART-DIRECTION-BIBLE.md` (`2:1` Blender orthographic `X=60°, Z=45°` spec, WCAG AA palette, avatar layer stack, and accessibility list parity) against `D04, D04.1, D10, D10.1, D31`.
2. Provide concept briefs / image-generation prompts or Blender silhouette guidelines for the **7 Living World zones** (`Home Base` through `Growth Zone`) and **4 non-shaming state illustrations** (`Loading`, `Empty`, `Recovery`, `Error/Offline`) to accelerate production immediately once `G0` + `ENV-BLENDER-01` are cleared.
