# Asset Manifest Contract (`asset_manifest.v1.json`)

- **Parent Issue:** `#8` | **WP0 Task:** `W5-03` | **Decisions:** `D08.1, D10.1, D31`
- **Disclaimer:** **0 binary asset files are committed in this planning PR.** This schema defines the mandatory verification contract that every committed SVG/PNG/atlas/source file MUST satisfy during `W5-03` after `G0`.

## 1. JSON Schema Rules
- Every shipped visual asset (`avatar_layer`, `terrain_tile`, `zone_building`, `prop`, `financial_icon`, `skill_badge`, `quest_graphic`, `state_illustration`) MUST have a unique `assetId` and `version`.
- Every entry in `outputFiles` MUST specify `{ "path", "sha256" }`, where each `sha256` matches the actual committed binary file in `assets/` (validated by CI/pre-release gate `W5-03`/`W8-03`).
- `sourceFile` MUST reference the editable source (`.blend`, `.svg`, or `.kra`) or recorded upstream pack provenance (e.g., exact verified Kenney CC0 ZIP + file path).
- `license` MUST be verified (`ORIGINAL-PROPRIETARY`, `CC0-1.0`, etc.); `unverified` or `unknown` blocks release.
- `atlasRect` (`{ "x", "y", "w", "h" }`) and `extrudePx` (`>= 1`) are mandatory for every sprite packed into a texture atlas (`atlasGroup != null`) so Flutter / Flame renders sub-rects without texture bleeding or unused dead-weight atlases (`FSR-Q04`).
- `reducedMotionVariant` is mandatory for animated assets (`null` allowed only when `animated == false`).
- `unlockPolicy` separates free starter items (`FREE_STARTER`), deterministic earned milestones (`EARNED_MILESTONE` linked to `ruleVersion` + `achievementId`), and deferred optional P2 cosmetics (`P2_OPTIONAL_COSMETIC` — never conferring HP, XP, or liquidity).

## 2. Example Record (Synthetic — Not a Delivered Binary)

```json
{
  "schemaVersion": "1.0.0",
  "assets": [
    {
      "assetId": "ZONE-SHIELD-01",
      "version": "1.0.0",
      "category": "zone_building",
      "zone": "emergency_shield",
      "slot": "world_plot_2x2",
      "sourceFile": "assets/source/blender/living_world_zones.blend#Z04_EmergencyShield",
      "outputFiles": [
        {
          "path": "mobile/assets/world/zone_shield_01.png",
          "sha256": "PENDING_BINARY_PRODUCTION_POST_G0"
        }
      ],
      "license": "ORIGINAL-PROPRIETARY",
      "provenance": "Created in-house per ART-DIRECTION-BIBLE.md v1 (Blender 2:1 ortho X=60 Z=45)",
      "authorRights": "Muh-Adib / Financial Survival RPG",
      "dimensionsPx": { "width": 512, "height": 512 },
      "pivotPx": { "x": 256, "y": 448 },
      "gridFootprint": { "tilesX": 2, "tilesY": 2 },
      "atlasGroup": "p0_living_world_atlas",
      "atlasRect": { "x": 1, "y": 1, "w": 512, "h": 512 },
      "extrudePx": 1,
      "animated": false,
      "reducedMotionVariant": "mobile/assets/world/zone_shield_01.png",
      "accessibilityLabelId": "Pos Perisai Darurat — Melambangkan ketahanan dana daruratmu saat ini",
      "accessibilityLabelEn": "Emergency Shield Outpost — Represents your current emergency reserve",
      "unlockPolicy": {
        "type": "FREE_STARTER",
        "paid": false,
        "financialPowerBonus": "NONE"
      },
      "status": "PLANNED"
    }
  ]
}
```
