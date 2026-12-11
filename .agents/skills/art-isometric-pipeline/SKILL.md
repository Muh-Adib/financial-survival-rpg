---
name: art-isometric-pipeline
description: Modern Cozy RPG art direction, 2:1 orthographic 2.5D pipeline, versioned asset manifest, licensing provenance, and mobile performance budgets.
---
# 2D Avatar & 2.5D Isometric Asset Pipeline (`Issue #8` / `D10.1` / `D31`)
- **Trigger:** Tasks `W5-03`, `W5-04`, `W7-04`, and Issue `#8` asset production slices.
- **Inputs:** `docs/assets/ART-DIRECTION-BIBLE.md`, `ASSET-PRODUCTION-BACKLOG.md`, `ASSET-MANIFEST-SCHEMA.md`, `GAME-UX-COMPANION.md`.
- **Mandatory Rules:**
  1. **Orthographic Consistency:** 2:1 isometric diamond tiles (`128x64` / `256x128` ground; `256`/`512` object sprites), fixed upper-left warm directional light, bottom-center diamond pivot, transparent RGBA PNGs, atlas packing, painter's depth-sort order.
  2. **Provenance & Ethics:** Every asset registered in `asset_manifest.v1.json` with source file (`.blend`/vector), exact license (e.g., original or verified Kenney CC0), SHA-256, accessibility IDs, and reduced-motion static variant. Zero wealth-stereotyped body/skin mapping or unverified/copied IP.
  3. **Runtime Safety & Performance:** Core P0 bundle works 100% offline; bounded LRU atlas cache; pause offscreen animations; parallel Flutter `Semantics` + accessible list summary for 2.5D scenes; never claim asset completion without actual binary + source files committed and measured on low-end target (`3GB RAM` Android).
- **Evidence & Stop Condition:** Manifest schema validation, visual seam/pivot regression captures, low-end frame jank & RSS tests. Stop at `ENV-BLENDER-01` or `B04` if source tools/rights lack approval.
