# Park daylight material sources and transforms

All shipped material pixels are either original for DVOR or derived from the following CC0 assets. No imagery from the owner's commercial visual reference is used.

* Poly Haven, [Bark Brown 01](https://polyhaven.com/a/bark_brown_01), [Leafy Grass](https://polyhaven.com/a/leafy_grass), [Pavement 02](https://polyhaven.com/a/pavement_02), [Asphalt 01](https://polyhaven.com/a/asphalt_01): [Poly Haven CC0 terms](https://polyhaven.com/license). Downloaded the official 1K diffuse, OpenGL normal and ARM maps. Full color detail retained to 1024 px; linear normal XY plus source roughness are packed into a 512px RGB map. Ground detail is in world metres. Wet weather, cold, snow and contact occlusion remain dynamic, not baked in.
* ambientCG by Lennart Demes, [Leaf Set 005](https://ambientcg.com/view?id=LeafSet005), [CC0](https://docs.ambientcg.com/license/). The broadleaf spray is a newly composed branch silhouette using a cut-out individual leaf, not a reskinned tree. Original procedural conifer needle spray and the three-dimensional arrangement of branch cards are authored for this project.

Download provenance (source files, not paths required by runtime):


{
  "Diffuse": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_01/asphalt_01_diff_1k.jpg",
    "sha256": "99b6f6bdfbd09279f3f550ac9593336df541aa2319537566eeb3e737d8512010",
    "local": "asphalt_01-Diffuse.jpg"
  },
  "nor_gl": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_01/asphalt_01_nor_gl_1k.jpg",
    "sha256": "b745fd20cfb775ae907786ff0ffe200cedf73f3a6ef4e60c637b85b08e0a4f9a",
    "local": "asphalt_01-nor_gl.jpg"
  },
  "arm": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_01/asphalt_01_arm_1k.jpg",
    "sha256": "932de16bf05f7c9058b333d57600fec8584d3129c04d42e39da2539eee749ae3",
    "local": "asphalt_01-arm.jpg"
  }
}

{
  "Diffuse": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/bark_brown_01/bark_brown_01_diff_1k.jpg",
    "sha256": "4213441aebcb72b9911f5a860e9ce74a61a8f6ce3b9c23d1f204173e7e7f6066",
    "local": "bark_brown_01-Diffuse.jpg"
  },
  "nor_gl": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/bark_brown_01/bark_brown_01_nor_gl_1k.jpg",
    "sha256": "9d1537b3429579436a62890bb7c5050a0172a15ce768787eacde81c5ccefc9cc",
    "local": "bark_brown_01-nor_gl.jpg"
  },
  "arm": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/bark_brown_01/bark_brown_01_arm_1k.jpg",
    "sha256": "950282c0297c38161b4db28e1156692054ec1dc4a45a018d9ce90995e21510a0",
    "local": "bark_brown_01-arm.jpg"
  }
}

{
  "Diffuse": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/leafy_grass/leafy_grass_diff_1k.jpg",
    "sha256": "cfa40bc9d9417d1852db8753a8d5917f110c40101179f63543c382e39bc05e4a",
    "local": "leafy_grass-Diffuse.jpg"
  },
  "nor_gl": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/leafy_grass/leafy_grass_nor_gl_1k.jpg",
    "sha256": "832328216adc0a7e1f70a31d5ee48c9ab7f2152d83816122736cf42ac4b2ebd6",
    "local": "leafy_grass-nor_gl.jpg"
  },
  "arm": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/leafy_grass/leafy_grass_arm_1k.jpg",
    "sha256": "95432451cb2693794459fe7ea339ea9ffdb5959c40373740f80a4aa1703f089d",
    "local": "leafy_grass-arm.jpg"
  }
}

{
  "Diffuse": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/pavement_02/pavement_02_diff_1k.jpg",
    "sha256": "791d39aadbd48b483468d2ed68d21efce5be197c1d91cf7f3fad7e561c8e7675",
    "local": "pavement_02-Diffuse.jpg"
  },
  "nor_gl": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/pavement_02/pavement_02_nor_gl_1k.jpg",
    "sha256": "a7c962384c155498d1878cda1dca7a4ad738cb15fdb06e3c3ec11238be355b37",
    "local": "pavement_02-nor_gl.jpg"
  },
  "arm": {
    "url": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/pavement_02/pavement_02_arm_1k.jpg",
    "sha256": "3788c9299f45167a8438af0975004a81bc7d350a770d295be3d9f4a666283ccf",
    "local": "pavement_02-arm.jpg"
  }
}

{
  "asset": "https://ambientcg.com/get?file=LeafSet005_1K-PNG.zip",
  "sha256": "2fd4437ff0d04676df9d708944d87e10699c3e9d5717f388f901295774ac94e0",
  "files": [
    "LeafSet005_1K-PNG.usdc",
    "LeafSet005_1K-PNG_Color.png",
    "LeafSet005_1K-PNG_Displacement.png",
    "LeafSet005_1K-PNG_NormalDX.png",
    "LeafSet005_1K-PNG_NormalGL.png",
    "LeafSet005_1K-PNG_Opacity.png",
    "LeafSet005_1K-PNG_Roughness.png",
    "LeafSet005_1K-PNG.blend",
    "LeafSet005_1K-PNG.mtlx",
    "LeafSet005_1K-PNG.tres",
    "LeafSet005.png"
  ]
}
