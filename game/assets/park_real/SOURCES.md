# Park visual material update

Original source material, no commercial game/photo-derived texture use.

- [ambientCG Rubber004](https://ambientcg.com/view?id=Rubber004), CC0 1.0 ([license](https://docs.ambientcg.com/license/)), 0.75 m × 0.75 m, official 1K JPG archive `https://ambientcg.com/get?file=Rubber004_1K-JPG.zip`, SHA256 `d8933e73c3b983892209bb143ca4bc13a48e4d55720ab12f6e6a303c96c84a31`.
  - Color source SHA256 `95f9182e8564db9a8c6510cd0c9e0656beec0e5a0212cc177e2abf8eb03820b9`.
  - NormalGL source SHA256 `a22ee35f51fa7bd971f703e8309b533420f965337c989f5e2cdfe1c822892d47`.
  - Roughness source SHA256 `fd8171577db5a593e981ebd3fe487515aea9d20be28e1a6d2cd1e5475eb13e69`.
- [Poly Haven Brick Wall 02](https://polyhaven.com/a/brick_wall_02) by Dimitrios Savva, CC0 ([license](https://polyhaven.com/license)), 2 m wide. Official 1K JPG from API [brick_wall_02](https://api.polyhaven.com/files/brick_wall_02):
  - Diffuse `https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/brick_wall_02/brick_wall_02_diff_1k.jpg`, SHA256 `e80aad85ff49b70af5e554d28adf1009adca409fe5d89c2647595254f972df9c`.
  - NormalGL `https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/brick_wall_02/brick_wall_02_nor_gl_1k.jpg`, SHA256 `ee1d7b11786a6c26245c02d6041aef0cda03431fc06a7509111575ce12bf422c`.
  - ARM `https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/brick_wall_02/brick_wall_02_arm_1k.jpg`, SHA256 `e93bd9b66d51317ca7016997df7aa345702366ae6c8f2b486677fa9075c88241`.

Both colour maps remain 1024px RGB (WebP, quality 85). Each surface pack retains source OpenGL normal XY in R/G and source linear roughness in B (WebP quality 90). UV scale follows the published metres; shader controls material color and physical roughness only. Existing oak and pavement/grass scans retain their own attribution in `assets/hall_finishes/SOURCES.md` and `assets/park_cc0/SOURCES.md`. Original rails and movement geometry unchanged. The owner photo is a visual direction, not a copied asset.

Current packed maps: rubber-color SHA256 027545738d44e0229ca50edc4bce0931c2600715eae781f66b9adf84f0433c52; rubber-surface 2dd8508f7d4f45d4c9134b7ba2c38442da29c869be718b57a634da81bfa1ec4a; brick-color e750fff4a20e0927303912f2a7b37cb57815c2fa0bea23a252c8576ada408b; brick-surface 0d0652d12bd5023f833c7921fe67219caf90b68585d7a620b27605fcb5a5ea0d.

## Background lawn follow-up (separate candidate)
- [ambientCG Grass004](https://ambientcg.com/view?id=Grass004), CC0 1.0, dense short park lawn (procedural PBR by ambientCG, not a photograph), 1.4 × 1.4 m. Official archive `https://ambientcg.com/get?file=Grass004_1K-JPG.zip`, SHA256 `4b63495f459db8481f4d5144e4e9069345c81cf898cc71f2216f5dd3bb344469`.
  - Color source `9e1c60da44b34a9738b1256ba827541f097dc583521b1d281e61b5f4b4217bc5`
  - NormalGL source `8014a81d896a5c589b60612a769bc39eb1213e48d96f6146f485ea36e9e9610f`
  - Roughness source `706580983860f942e141acdd68c4128dd683be50fcc5d85b7c67a9a3a8c7bac0`
  - 1K color WebP SHA256 `8278a9126e9a9475d9fa06ce1dbc3dbd8c32521f3bd747ffa1610ca00d60fa37`; packed GL XY + roughness WebP SHA256 `2ce25e67bbe940f0d72b07b6c9c645ceeee82c32596230cc53bcf8457057f118`. Material roughness is calibrated to outdoor dry lawn; source normal kept at published scale. Existing grass-blade/foliage geometry, scatter and LODs unchanged.
