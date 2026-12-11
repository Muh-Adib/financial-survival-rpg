# Visual & 2.5D Asset Quality Audit (`FSR-Q04`, Issue `#8`)

- **Audit Date:** `2026-12-11` | **Reviewed Candidate SHA:** `5b6f0c36dfc1ba4ada9ca4eb2b67dfd544292174` (PR `#13`, read-only audit)
- **Visual Inspection Method:** Generated labeled checkerboard contact sheets covering all **29 runtime PNGs** (`mobile/assets/{world,avatar,icons,illustrations}/*.png`) + atlas (`mobile/assets/atlases/p0_living_world_atlas.png`), visually inspected every sprite pixel-for-pixel via image view, and cross-checked `tools/blender/package_assets.py`, `tools/blender/render_isometric_assets.py`, and `mobile/lib/main.dart`.
- **Gate Status:** **`REVIEW_ONLY / WITHHOLD`** — Zero binary/PNG/Blender edits performed during `G0`. Replace after `G0` Engineering GO as part of `FSR-Q04` remediation.

---

## 1. Visual Craft Audit Findings (`29` Assets + Sources)

| Asset Group | Count | Observed Visual Reality | Severity | Root Cause in Candidate Pipeline |
|---|---|---|---|---|
| **UI & Financial Icons (`mobile/assets/icons/*.png`)** | `6` | **Unusable placeholder shapes:** All 6 PNGs (`ico_fin_wallet`, `ico_fin_shield`, `ico_fin_vault`, `ico_fin_bills`, `ico_skill_badge`, `ico_quest_complete`) have **identical silhouette geometry** — a plain rounded square containing a blank white/parchment circle, differing only in fill hue. Impossible to tell a shield from bills without text. `assets/source/svg/ico-*.svg` also contains bare `<rect>` tags with no path glyphs. | **HIGH** | `tools/blender/package_assets.py:119,124-125` |
| **State Illustrations (`mobile/assets/illustrations/*.png`)** | `4` | **Generic card-and-dot placeholders:** All 4 PNGs (`ill_loading_cozy`, `ill_empty_calm`, `ill_recovery_gentle`, `ill_error_offline`) are a rounded border rectangle around a solid circle. Not Modern Cozy RPG storytelling scenes; violates `antislop-ui` & `ART-DIRECTION-BIBLE.md`. | **HIGH** | `tools/blender/package_assets.py:147,152-153` |
| **Modular 2D Avatar Layers (`mobile/assets/avatar/*.png`)** | `8` | **Primitive geometric shapes + unused in UI:** Skin circle stacked over emerald rounded rectangle, semicircle hair cap, two-dot smiley arcs, orange outline rectangle notebook. Worse, editable `avt-*.svg` files are just single `<circle>` stubs (`package_assets.py:57`), completely disconnected from the PIL drawings, and `mobile/lib/main.dart:172-176` renders a generic Material `CircleAvatar(Icon(Icons.person))` instead of compositing the layered PNGs! | **HIGH** | `tools/blender/package_assets.py:55-83`; `mobile/lib/main.dart:172-176` |
| **Terrain Tiles & 7 Living World Zones (`mobile/assets/world/*.png`)** | `11` | **Good orthographic 2:1 direction & emerald/parchment/gold palette, but immature craft:** (1) `tile_grass_01` and `tile_path_01` are paper-thin triangles with no beveled soil/edge depth or botanical surface detail; (2) `zone_work_01`, `zone_learn_01`, `zone_mobility_01`, `zone_growth_01` are raw un-beveled cubes/cylinders/cones lacking windows, warm lanterns, mullions, or crafted silhouettes (scooter is one green box + one wheel); (3) Visible `Samples=12` Cycles grain (`use_denoising = False`); (4) `living_world_zones.blend` saved **only `zone_home_01`** (`if idx == 0`), discarding editable `.blend` scenes for Zones 2–7; (5) Redundant `.blend1` autosave backups (`isometric_props.blend1`, `living_world_zones.blend1`) committed in `assets/source/blender/`. | **HIGH** | `tools/blender/render_isometric_assets.py:30-31,79-101,123-219`; `assets/source/blender/*.blend1` |
| **Atlas & Runtime UI Integration (`p0_living_world_atlas.png` + `main.dart`)** | `1` + UI | `Journey` (`mobile/lib/main.dart:383-405`) displays a single isolated `192x192` PNG plus plain `Zona 1..7` Material `ChoiceChip`s — not a tiled isometric map or interactive 2.5D world progression. `asset_manifest.v1.json` lacks atlas frame UVs (`x, y, w, h`) so the sprite atlas itself is unused dead weight. | **HIGH** | `tools/blender/package_assets.py:184-219`; `mobile/lib/main.dart:383-405` |

---

## 2. Post-`G0` Mandatory Remediation Plan (`FSR-Q04`)

Before claiming Issue `#8` or `W5-03`–`W5-04` complete:

1. **Remove `.blend1` Backup Files:** Delete `assets/source/blender/*.blend1` and add `*.blend1` to `.gitignore`.
2. **Fix Editable Sources (`assets/source/blender/` & `assets/source/svg/`):**
   - Save **all 7 zones + terrain/props** inside organized collections/scenes in `.blend` files (`living_world_zones.blend` must contain all 7 zones!).
   - Author genuine beveled isometric geometry (windows, warm emissive lanterns, glass conservatory frames, beveled tile skirts, architectural trim), raise Cycles samples (`>=48` + OpenImageDenoise `use_denoising = True`), and tune shading so zero muddy shadow noise appears.
   - Author **true multi-path vector SVG files** (distinct recognizable metaphors for Wallet, Liquid Shield, Protected Vault, Bills/Commitments, Skill Tree, Quest Seal; expressive multi-layer character silhouette/hair/outfits/props; calm non-shaming isometric vignette SVGs for loading/empty/recovery/offline states) and rasterize **directly** from those SVGs (`rsvg-convert` / `cairosvg` / Flutter vector compiler) so SVG source and PNG output stay 100% 1:1 editable!
3. **Atlas UV Coordinates & Live Flutter Scene Rendering:**
   - Record exact `atlasRect: {x, y, w, h}` metadata in `asset_manifest.v1.json`.
   - Wire `Today` (`main.dart`) to composite the 6-layer modular PNG avatar (`00_aura`..`50_prop`) reacting deterministically to shield readiness/recovery state + semantic accessibility label.
   - Wire `Journey` (`main.dart`) to render an actual interactive 2.5D Living World composition (layered terrain grid + props + zoom/pan or accessible tile map + reduced-motion static canvas + synchronized Semantic List toggle).
4. **Honest Acceptance Gate:** Generate fresh contact sheets AND **real rendered Flutter app screenshots** across Light, Dark, High-Contrast, `200%` text scaling, and phone (`360x800`) + tablet widths, and pass independent visual review using `art-isometric-pipeline` + `antislop-ui` + `antislop-human`.
