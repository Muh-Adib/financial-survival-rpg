# Per-Asset Craft & Geometry Specification — Issue `#8` (`FSR-Q04` Remediation)

- **Parent Issue:** `#8` | **Audit Reference:** [`VISUAL-ASSET-AUDIT.md`](../audit/VISUAL-ASSET-AUDIT.md) | **Art Bible:** [`ART-DIRECTION-BIBLE.md`](./ART-DIRECTION-BIBLE.md)
- **Target Milestones:** `v0.0.5` (UI Shell & Icons), `v0.0.8` (Crafted Avatar, States & Core Living World), `v0.4.x` (Full 2.5D Interactive Diorama)
- **Disclaimer (`G0 REVIEW_ONLY`):** **0 binary `.png`/`.blend`/`.svg` assets are produced or claimed delivered in this specification.** This blueprint defines the exact post-`G0` craft requirements so `FSR-Q04` defects from prototype PR `#13` never recur.

---

## 1. Non-Negotiable Quality Rejections (Enforced Before `v0.0.8` Signoff)

Every asset candidate MUST fail visual review immediately if ANY of the following occur:
1. Shared/identical container silhouettes across distinct icons or state illustrations (e.g., PR `#13` rounded-rect+circle blobs).
2. Disconnected `.svg` stubs (`<rect>` / `<circle>` stubs) where runtime `.png` assets are generated separately via PIL scripts instead of rasterizing directly (`rsvg-convert` / `cairosvg`) from authoritative multi-path `.svg` sources.
3. Un-denoised Cycles renders (`samples < 48` or `use_denoising = False`), raw un-beveled primitive cubes/cylinders, or `.blend1` autosave backups committed to Git.
4. `living_world_zones.blend` containing fewer than all `7` named zone collections (`Home`, `Workshop`, `Learning`, `Shield`, `Achievement`, `Mobility`, `Growth`).
5. Atlas PNGs lacking `atlasRect: { x, y, w, h }` and `extrudePx >= 1` entries in `asset_manifest.v1.json`, or `Today`/`Journey` rendering `CircleAvatar(Icon(Icons.person))` / standalone `ChoiceChip` placeholders instead of composited layers.

---

## 2. P0 UI & Financial Icons (`A05` — True Multi-Path SVG Spec)

- **Canvas & Grid:** `viewBox="0 0 24 24"`, live icon bounds `20x20` (`2px` padding), uniform `stroke-width="2.0"`, `stroke-linecap="round"`, `stroke-linejoin="round"`, explicit two-tone fill accent (`fill-opacity="0.18"`).
- **Raster Outputs:** Direct rasterization from `.svg` at `@1x (24x24)`, `@2x (48x48)`, `@3x (72x72)` straight RGBA PNGs with exact per-file SHA-256 entries in `asset_manifest.v1.json`.

| Asset ID | Filename (`assets/source/svg/`) | Recognizable Silhouette & Multi-Path Geometry | Token Palette (Light / Dark Accent) |
|---|---|---|---|
| `ICO-FIN-01` | `ico_fin_wallet.svg` | Folded bifold pocket contour (`rx=3`) + notched magnetic flap clasp on right + single stitch accent + inner card peek edge | `obsidian-950` (`#161E1B`) stroke + `forest-emerald-700` (`#165B44`, `fill-opacity="0.18"`) clasp fill |
| `ICO-FIN-02` | `ico_fin_shield.svg` | Heraldic heater shield silhouette (`M12 2 L20 5.5 V11.5 C20 16.8 16.5 20.6 12 22 C7.5 20.6 4 16.8 4 11.5 V5.5 Z`) + inner chevron water-drop / liquid wave signifying `Liquid Shield` | `obsidian-950` stroke + `forest-emerald-700` (`#165B44`, `fill-opacity="0.22"`) translucent core |
| `ICO-FIN-03` | `ico_fin_vault.svg` | Beveled safe door frame + heavy circular locking wheel with 3 radial spokes + 2 left-edge hinge barrels (distinct from Shield) | `obsidian-950` stroke + `wood-oak-600` (`#7A5234`) & `milestone-gold-500` (`#C78D20`) dial |
| `ICO-FIN-04` | `ico_fin_bills.svg` | Scalloped-bottom receipt/invoice sheet + top calendar binder notches + 3 unequal horizontal commitment lines + corner check/clock badge | `obsidian-950` stroke + `recovery-amber-700` (`#9A5B00`) due-badge highlight |
| `ICO-SKILL-01` | `ico_skill_badge.svg` | Faceted hexagonal botanical emblem + ascending triple-leaf sprout / compass needle inside | `obsidian-950` stroke + `sage-meadow-400` (`#5E8C75`) leaf fill |
| `ICO-QUEST-01` | `ico_quest_complete.svg` | Ribboned wax-seal medallion (8-point scalloped seal + twin bottom ribbon tails + centered checkmark stroke) | `obsidian-950` stroke + `milestone-gold-500` (`#C78D20`) seal fill |

---

## 3. P0 Non-Shaming State Illustrations (`A05` — `512x384` Cozy Vignettes)

- **Canvas & Style:** `viewBox="0 0 512 384"` layered isometric/storybook vector vignettes using `parchment-100` (`#F7F3E9`) ambient backdrop, warm soft grounding shadow (`#D9D1BF`), crisp `#161E1B` linework (`2.5px`), and `>= 4.5:1` foreground separation; direct `.svg -> .png` export (`512x384`).

| Asset ID | Illustration | Scene Composition & Visual Storytelling | Paired Bahasa Indonesia UX Intent |
|---|---|---|---|
| `ILL-LOADING-01` | `ill_loading_cozy` | Warm timber desk corner with open journal ledger, steaming ceramic mug, small brass lantern casting soft radial glow, floating subtle leaf | *"Menyiapkan catatan bertahanmu..."* (Reduced-motion variant hides floating leaf & glow pulse) |
| `ILL-EMPTY-01` | `ill_empty_calm` | Sunlit morning window framing a clear wooden table, tidy notebook with bookmark ribbon, and small potted fern ready for first entry | *"Belum ada catatan di siklus ini — mulai langkah kecil pertamamu."* |
| `ILL-RECOVERY-01` | `ill_recovery_gentle` | Warm wooden bridge across calm amber stream toward a lantern-lit shelter outpost, compass resting safely at shore (zero red alarm/shame cues) | *"Selisih alokasi terdeteksi — pilih langkah pemulihan yang paling realistis."* |
| `ILL-ERROR-01` | `ill_error_offline` | Sealed brass-clasp travel satchel resting beside a calm trail milestone stone under soft twilight cloud; padlock badge signals local safety | *"Kamu sedang offline — perubahanmu aman tersimpan terenkripsi di perangkat."* |

---

## 4. P0 Modular 2D Avatar (`A02` — `512x512` Layered Composite Contract)

- **Authoritative Source:** Multi-path `.svg` layers (`assets/source/svg/avt_*.svg`) directly rasterized to `512x512` straight RGBA PNGs (`mobile/assets/avatar/`) plus bundled `avatar_default_steady.png` fallback.
- **Exact Anchor & Clipping Box (`512x512`):**
  - `00_backdrop_aura`: Centered circle `cx=256, cy=256, r=228`; subtle readiness halo (`alpha <= 0.22`) — static ring in `reducedMotionVariant`.
  - `10_body_base`: Shoulders span `x=[120..392], y=[308..496]`; neck `x=[222..290], y=[248..320]`; head oval centered `(256, 200)`, `rx=74, ry=84`. Zero wealth/tier bias across body variants.
  - `20_outfit`: Clipped cleanly below collar curve `y >= 298`, covering torso `x=[116..396], y=[298..496]` (starter casual tee, workshop apron/jacket, field vest).
  - `30_face_expression`: Eyes centered `y=194` (`x=224, 288`), brow zone `y=[170..182]`, warm non-shaming mouth curve `y=[228..248]` (`steady`, `focused`, `celebrating`, `recovering` — supportive breath/determination, never weeping).
  - `40_hair`: Back-hair silhouette + front fringe anchored around cranial crown `y=[96..230]`; inner cutout preserves `30_face_expression` unobstructed (`y=[168..260]`).
  - `50_accessory_prop`: Anchored exclusively outside face zone — left shoulder/chest pin `(182, 344)` for Shield Emblem OR lower-right foreground `(346, 360)` for Field Notebook / Toolkit.
- **`Today` Screen Runtime Integration (`mobile/lib/`):** Replaces `CircleAvatar(Icon(Icons.person))` with deterministic `Stack` compositing `00..50` PNGs (`64x64` logical px on `Today`, `128x128` on `Journey`), wrapped in explicit `Semantics(label: ...)`, degrading cleanly to `avatar_default_steady.png`.

---

## 5. Living World 2.5D Isometric Blender Spec (`A03` & `A04` — All 7 Zones + Terrain)

- **Blender Scene Files (Zero `.blend1` Committed — Add `*.blend1` to `.gitignore`):**
  1. `assets/source/blender/living_world_zones.blend`: MUST persist **7 named Blender Collections**, one per zone (`Z01_HomeBase`, `Z02_ProductiveWorkshop`, `Z03_LearningZone`, `Z04_EmergencyShield`, `Z05_AchievementZone`, `Z06_JourneyMobility`, `Z07_GrowthZone`), each positioned cleanly at origin `(0, 0, 0)` on its own collection/render layer so every zone stays 100% editable (`512x512`, `ortho_scale = 2*sqrt(2) = 2.828427`).
  2. `assets/source/blender/isometric_props.blend`: Persists beveled ground tiles (`tile_grass_01..03`, `tile_path_01..04`, `256x128`, `ortho_scale = sqrt(2) = 1.414214`, `16px` beveled earthen skirt so neighboring tiles never show paper-thin edges) and environmental props (`prop_tree_01..02`, `prop_rock_01..02`, `prop_lantern_01`).
- **Mandatory Cycles Quality Floor:**
  - Camera: Pure Orthographic, `X = 60.000°, Y = 0.000°, Z = 45.000°`.
  - Render: `CYCLES`, `samples >= 48`, `scene.cycles.use_denoising = True` (`OPENIMAGEDENOISE`), `film_transparent = True`, RGBA 8-bit PNG (`1px` edge bleed/extrude on atlas tiles, `atlasRect` recorded in `asset_manifest.v1.json`).
- **Architectural & Craft Requirements per Zone (`2x2` Plot Landmarks):**

| Zone | Asset ID | Required Architectural Geometry & Craft Details | Reduced Motion & Accessibility |
|---|---|---|---|
| `1. Home Base` | `ZONE-HOME-01` | Beveled stone foundation plinth, warm timber cottage walls, pitched shingle roof with gable trim, multi-pane warm emissive windows (`#FFF0C8`), front porch step, doorway lantern, chimney & tiny herb planter | Static warm window light (`reducedMotionVariant`); *"Markas Utama — Dasar kestabilan harianmu"* |
| `2. Productive Workshop` | `ZONE-WORK-01` | Timber-framed artisan workshop with slanted corrugated/wood canopy, external workbench with tool rack, warm overhead lamp, stacked supply crates with beveled slats & subtle chimney vent | Static lamp glow; *"Bengkel Produktif — Karya dan sumber penghasilanmu"* |
| `3. Learning Zone` | `ZONE-LEARN-01` | Cozy pavilion library with arched glass-mullioned windows, stepped stone reading porch, rooftop skylight lantern, carved bookcase alcove visible inside warm window glow | Static sky/desk glow; *"Zona Belajar — Keterampilan dan penguasaan ilmumu"* |
| `4. Emergency Shield` | `ZONE-SHIELD-01` | Octagonal stone-and-oak lookout bastion (`Liquid Shield` beacon) with embossed shield crest medallion on facade, reinforced timber door, warm emerald-amber brazier/lantern on terrace | Static beacon frame; *"Pos Perisai Darurat — Melambangkan ketahanan dana daruratmu"* |
| `5. Achievement Zone` | `ZONE-ACHIEVE-01` | Terraced courtyard shrine with beveled obsidian-stone chronicle obelisk, inlaid earned-gold crest plaque, twin warm courtyard lanterns, circular stepped dais | Static gold inlay; *"Monumen Pencapaian — Catatan kronik dan lencana bertahanmu"* |
| `6. Journey & Mobility` | `ZONE-MOBILITY-01` | Sheltered wooden transit depot/canopy with tiled cobblestone apron, painted signpost milestone board, detailed bevel-framed commuter scooter/cargo cart (body fairing, handlebars, dual wheels, headlight, rack — never single box+wheel) | Static parked bay; *"Pos Mobilitas & Perjalanan — Kesiapan gerak dan rencana perjalananmu"* |
| `7. Growth Zone` | `ZONE-GROWTH-01` | Timber-and-glass botanical conservatory greenhouse (mullioned roof panels, warm interior grow-lamp glow, raised cedar planter beds, exterior watering can & trellis vines) | Static botanical scene; *"Zona Pertumbuhan — Taman aset, tujuan, dan rencana jangka panjangmu"* |

- **`Journey` Runtime Canvas & Semantic Parity (`v0.0.8` / `v0.4.x`):**
  - Renders tiled `256x128` ground grid sorted strictly back-to-front by `(grid_x - grid_y, layer_z, grid_x)` (`ART-DIRECTION-BIBLE.md §3`), sampling sprites via `atlasRect` from `p0_living_world_atlas.png` (`<= 2048x2048`).
  - Exposes a synchronized **Flutter `Semantics` overlay + Accessible Zone List Toggle** exposing all 7 zones, current status, and unlocked milestones cleanly under `TalkBack` / `VoiceOver` and `200%` text scaling.
