# Character asset provenance

The indexed character mesh, morph deltas and original vertex weights are derived from MakeHuman Community's CC0 graphical assets:

- Repository: https://github.com/makehumancommunity/makehuman
- License: https://github.com/makehumancommunity/makehuman/blob/master/LICENSE.md
- Source mesh: makehuman/data/3dobjs/base.obj (blob d26635e9326e3cca30778fd7b9c00062b03cce09)
- Targets: macrodetails/caucasian-male-young.target, macrodetails/universal-male-young-minmuscle-minweight.target, macrodetails/universal-male-young-maxmuscle-averageweight.target
- Rig: makehuman/data/rigs/default.mhskel and default_weights.mhw

Original graphical asset copyright holders at the CC0 release in September 2020: Data Collection AB, Joel Palmius and Jonas Hauquier. CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/

Project adaptation: extracted visible body polygons, triangulation, metric normalization, four-weight conversion to a 14-bone simplified rig, quantization, clothing material assignment, local muscle masks and additional athletic sculpt. The game code is independent of MakeHuman application source; no MakeHuman program code was copied. The SVG preview was rendered offline from the adapted mesh and morph calculations, not captured from Godot.
