# Art Direction Bible — Modern Cozy RPG (`A01`)

- **Parent Issue:** `#8` (under Control `#7`, WP0 `#6`) | **Decisions:** `D04, D04.1, D10, D10.1, D30, D31`
- **Status:** `SPEC_DRAFT` (Design specification only — **0 binary assets delivered yet**; runtime integration gated after `G0`).

## 1. Visual Identity & Tone
- **Theme:** **Modern Cozy RPG** — grounded, warm, dignified Indonesian everyday financial life. Mature financial clarity first, gentle tabletop/isometric diorama warmth second.
- **Anti-Patterns:** Zero childish cartoon proportions, zero gambling/casino/loot-box glows, zero red-shaming distress UI, zero copied franchise IP, zero wealth-tiered body/skin/clothing stereotyping (`D04`, `D10`).
- **Dual Layer Clarity:**
  - `My Avatar Today` shows current readiness badges (Shield aura, steady lantern, fatigue/recovery posture) cleanly decoupled from character dignity/level.
  - `Real-Life Inventory` (owned motorbike, laptop, savings) stays visually distinct from decorative `Cosmetic Entitlements`.

## 2. Candidate Palette & WCAG 2.1 AA Contrast Targets (`D10`, `FND-22`)
All text/UI tokens MUST pass `>= 4.5:1` contrast (normal text) and `>= 3.0:1` (large text / state icons) across Light, Dark, and High-Contrast themes:

| Role | Token Candidate | Hex (Light / Surface) | Usage & Accessibility Pairing |
|---|---|---|---|
| Primary Emerald | `forest-emerald-700` | `#165B44` | Primary CTA, active Shield highlights (paired with `#FFFFFF` text >= `7.8:1`) |
| Deep Canopy | `forest-canopy-900` | `#0F382B` | Dark theme base & header ink |
| Warm Sage | `sage-meadow-400` | `#5E8C75` | Living World foliage, secondary indicators, path borders |
| Warm Parchment | `parchment-100` | `#F7F3E9` | Light card background (paired with Obsidian `#1B2420` ink >= `14:1`) |
| Cozy Timber | `wood-oak-600` | `#7A5234` | Architectural props, workbench, home warmth |
| Earned Gold | `milestone-gold-500` | `#C78D20` | Completed quests & permanent badges (never clickable wealth gating; use `#6E4B07` ink on light) |
| Caution Amber | `recovery-amber-700` | `#9A5B00` | Overtime / deficit / stale valuation notice (always paired with icon + text, never color alone) |
| Obsidian Ink | `obsidian-950` | `#161E1B` | Primary readable text & tabular IDR figures (`tnum`) |

## 3. Lighting, Camera & 2:1 Orthographic Isometric Specification (`A06`)
To guarantee zero tile seams, zero sub-pixel jitter, and deterministic painter's depth sorting across `128x64` / `256x128` ground tiles and `256px` / `512px` object sprites:
- **Projection:** Pure **Orthographic Camera** (`perspective = false`), **`2:1` pixel dimetric ("game isometric")**:
  - Blender camera Euler rotation (`XYZ`): **`X = 60.000°, Y = 0.000°, Z = 45.000°`**.
  - Mathematical proof: Rotating the `XY` ground plane by `Z = 45°` places left-right diamond diagonals along `x_screen` (`width = sqrt(2)`). Pitching `30°` below the horizontal plane (`90° - 30° = 60°` from `-Z`) projects depth onto `y_screen` by `sin(30°) = 0.5`, giving exact `height / width = 0.5` (`2:1` diamond ratio, e.g., `256 x 128 px` or `128 x 64 px`).
  - Orthographic scale (`ortho_scale`): Lock `1.0 Blender unit = 1 grid tile` (`128 px` projected screen width per grid unit -> shared `128 px/unit` texel density across all terrain tiles and structures). Because a `1x1` diamond tile projects across screen width `sqrt(2)` Blender units, set `ortho_scale = sqrt(2) = 1.414214` for a `256 x 128 px` (`1x1`) tile canvas (width `256px` / `sqrt(2)` -> exact `256 x 128 px` tile footprint), and `ortho_scale = 2 * sqrt(2) = 2.828427` for a `512 x 512 px` (`2x2`) zone landmark canvas (base `2x2` diamond fills `512 x 256 px` with `256px` vertical wall headroom).
- **Lighting:** Fixed soft warm directional key light from **upper-left (`azimuth -45°`, elevation `50°`, warm `#FFF4DF`)** + subtle cool sky bounce fill (`#DCEEE5`) so sprites compose cleanly side-by-side without clashing shadows. Soft contact shadow baked on dedicated ground-contact layer (`alpha <= 25%`).
- **Pivot & Depth Sorting:**
  - Ground tiles: `256 x 128 px` (or `128 x 64 px` compact), pivot `(0.5, 0.5)` center of diamond.
  - Upright structures/props/trees (`256 x 256 px` or `512 x 512 px` for `2x2` landmarks): **bottom-center of ground footprint diamond** (`anchor_x = 0.5`, `anchor_y` anchored to logical tile base `y`).
  - Depth sort key: With tiles laid on Blender's `XY` ground plane and the `XYZ (60°, 0°, 45°)` camera positioned at `(+X, -Y, +Z)` looking along `(-X, +Y, -Z)`, moving `+grid_x` OR `-grid_y` moves strictly toward the camera (`dot((grid_x, grid_y, 0), (+1, -1, 0)) = grid_x - grid_y`). Sort back-to-front deterministically by **`(grid_x - grid_y, layer_z, grid_x)`** (validated across corners `(0,1) back < (0,0)/(1,1) mid < (1,0) front`).
- **Transparency & Atlas Rules:** Straight RGBA PNG (`8-bit/channel`, premultiply verified in Flame/Flutter, `1px` edge bleed/extrude on atlas tiles to avoid texture bleeding). Max P0 sprite atlas size `2048 x 2048` per pack.

## 4. Modular 2D Avatar Layer Contract (`A02`)
- **Canvas Size:** `512 x 512 px` portrait/card composite (scalable `64/128/256px` UI sizes), aligned to immutable canonical layer stack (`z-index`):
  1. `00_backdrop_aura` (optional live readiness glow / reduced-motion static ring)
  2. `10_body_base` (inclusive neutral body options; **zero coupling to wealth**)
  3. `20_outfit` (starter workwear, everyday casual, earned thematic outfits)
  4. `30_face_expression` (`steady`, `focused`, `celebrating`, `recovering` — supportive, never weeping/shaming)
  5. `40_hair` (modular masks avoiding clipping with headgear)
  6. `50_accessory_prop` (earned/selected props: notebook, backpack, toolkit, shield emblem)
- **Fallback Rule:** Missing or unloaded layers degrade silently to bundled `avatar_default_steady.png` without ever blocking `Today` or `Quick Log`.

## 5. Accessibility & Reduced-Motion Composition (`D31`, `FND-22`)
- **Reduced Motion Mode:** Every animated sprite sheet (`idle_loop`, `water_ripple`, `campfire_flicker`) MUST declare a paired static `reducedMotionVariant` frame in `asset_manifest.v1.json`. Offscreen animations pause automatically.
- **Parallel Semantics:** The `Journey` 2.5D world widget renders a synchronized Flutter `Semantics` node tree + toggleable **Accessible Zone List View** exposing every zone name, state, and unlocked milestone to `TalkBack`/`VoiceOver`.
- **Today & Journey Sample Composition:**
  - `Today`: Compact top banner (`64px` avatar portrait + `Liquid Shield` emblem + tabular IDR HP readout) — decorative world NEVER pushes obligations or Quick Log below the fold.
  - `Journey`: Modular 2.5D diorama canvas (`60%` upper viewport) paired with zone selector pills (`Home`, `Workshop`, `Learning`, `Shield`, `Achievement`, `Mobility`, `Growth`) + accessible list toggle.
