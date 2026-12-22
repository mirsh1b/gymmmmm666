# Character asset provenance

The indexed character mesh, morph deltas and original vertex weights are derived from MakeHuman Community's CC0 graphical assets:

- Repository: https://github.com/makehumancommunity/makehuman
- License: https://github.com/makehumancommunity/makehuman/blob/master/LICENSE.md
- Source mesh: makehuman/data/3dobjs/base.obj (blob d26635e9326e3cca30778fd7b9c00062b03cce09)
- Targets: macrodetails/caucasian-male-young.target, macrodetails/universal-male-young-minmuscle-minweight.target, macrodetails/universal-male-young-maxmuscle-averageweight.target
- Rig: makehuman/data/rigs/default.mhskel and default_weights.mhw

Original graphical asset copyright holders at the CC0 release in September 2020: Data Collection AB, Joel Palmius and Jonas Hauquier. CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/

Project adaptation: extracted visible body polygons, triangulation, metric normalization, four-weight conversion to a 14-bone simplified rig, quantization, clothing material assignment, local muscle masks and additional athletic sculpt. The game code is independent of MakeHuman application source; no MakeHuman program code was copied. The SVG preview was rendered offline from the adapted mesh and morph calculations, not captured from Godot.

### UV-registered portrait pigment

`portrait/source_face_pigment.png` is a head-only, reprojected relative-reflectance derivative of the MakeHuman project's CC0 system skin. The original source is [the official MakeHuman system assets CC0 pack](https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip), path `skins/young_caucasian_male/young_lightskinned_male_diffuse.png`, SHA-256 `862a26e335e958b70534cb5f0d7c47ef30ab148a56c42b3e9da969cf76f12963`. Its accompanying `young_caucasian_male.mhmat` explicitly places the asset under CC0 (September 2020), names Data Collection AB, Joel Palmius and Jonas Hauquier, and identifies that diffuse file. See [MakeHuman's bundled asset license](https://github.com/makehumancommunity/makehuman/blob/master/LICENSE.ASSETS.md). The matching base OBJ is identified above.

To reproduce, extract only that PNG and run `python game/tools/bake_source_portrait.py base.obj young_lightskinned_male_diffuse.png`. The output is not a new character, generic UV mapping or whole-body texture: original OBJ vertex corners are matched to the game's real neutral head triangles, then the original reference complexion is removed. Existing individual complexion, sculpt, live eyes and rig remain in control. Other portrait material fields are original procedural work.

`portrait/eye_optics.png` is a single-globe crop/resample of the same official CC0 pack's `eyes/materials/grey_eye.png` (SHA-256 `ecb05613126036a3d017880fabbd570501c5f14032c186462d8f6e2d719f6c4f`). This material's own `eyes/materials/grey.mhmat` names the same CC0 release, rights holders and image. Regenerate with `python game/tools/bake_source_eye.py grey_eye.png`. Players and residents still use their selected iris colours.
