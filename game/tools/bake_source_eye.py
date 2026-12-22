"""Extract the neutral CC0 source eye without its second globe or atlas swatch."""
import hashlib,sys
from pathlib import Path
import numpy as np
from PIL import Image
src=Path(sys.argv[1])
if hashlib.sha256(src.read_bytes()).hexdigest()!='ecb05613126036a3d017880fabbd570501c5f14032c186462d8f6e2d719f6c4f':
    raise ValueError('Expected the documented MakeHuman grey_eye.png')
im=Image.open(src).convert('RGB');px=np.asarray(im)
# Locate actual dark pupil centre in the upper-right globe. Preserve the
# full sclera and iris texture; no light or catchlight is painted on.
y,x=np.where(px[:512,512:].max(axis=2)<35);cx=(x+512).mean();cy=y.mean()
if not (700<cx<750 and 280<cy<330):raise ValueError((cx,cy))
half=270
im=im.crop((round(cx-half),round(cy-half),round(cx+half),round(cy+half)))
im.resize((320,320),Image.Resampling.LANCZOS).save(Path(__file__).resolve().parents[1]/'assets/body/portrait/eye_optics.png',optimize=True)
