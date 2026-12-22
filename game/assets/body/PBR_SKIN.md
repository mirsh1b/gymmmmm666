# Skin material
Original generated seamless PBR tiles (512 × 512 RGB, mipmapped on load).
- skin_pigment.png: linear relative reflectance; neutral is 0.5. Existing vertex pigmentation and individual skin tone are preserved.
- skin_normal.png: tangent-space micro normals derived from irregular pore and fine crease height fields; positive Z; linear data.
- skin_surface.png: R roughness, G micro ambient occlusion, B relative thickness modulation. Thickness by anatomical zone is evaluated in rest space in the shader.
- skin_microdetail.tres: shared 4096 × 4096 seamless noise used at two tri-planar scales for fine pigment, pore roughness and sub-millimetre normal height at detail levels 2–3. Tri-planar rest-space sampling avoids visible seams at joints.
Regenerate using `node game/tools/generate_skin_pbr.mjs`. The body maps listed above are original procedural approximations, not measured skin scans. The separate [portrait material](portrait/README.md) uses the base mesh’s original CC0 face/iris imagery for pigmentation, along with independently generated slope, roughness and cavity fields; see [provenance](LICENSE.md).
Forward+ uses Godot's skin SSS and transmittance. Compatibility uses the dielectric PBR maps without SSS. Maps and mipmaps are shared across athletes. No gameplay, save, rig or network changes.
