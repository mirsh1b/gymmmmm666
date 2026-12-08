# Skin material
Original generated seamless PBR tiles (512 × 512 RGB, mipmapped on load).
- skin_pigment.png: linear relative reflectance; neutral is 0.5. Existing vertex pigmentation and individual skin tone are preserved.
- skin_normal.png: tangent-space micro normals derived from irregular pore and fine crease height fields; positive Z; linear data.
- skin_surface.png: R roughness, G micro ambient occlusion, B relative thickness modulation. Thickness by anatomical zone is evaluated in rest space in the shader.
Regenerate using `node game/tools/generate_skin_pbr.mjs`. No external photo scans or third-party assets are used. The maps are not measured skin scans; this is a procedural physically based approximation.
Forward+ uses Godot's skin SSS and transmittance. Compatibility uses the dielectric PBR maps without SSS. Maps and mipmaps are shared across athletes. No gameplay, save, rig or network changes.
