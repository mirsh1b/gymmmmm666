"""Lossless originals stay beside each animation. Never interpolate geometry or frames."""
from pathlib import Path
from PIL import Image,ImageStat
import sys
root=Path(sys.argv[1])
dirs=sorted(p for p in root.iterdir() if p.is_dir());assert len(dirs)==6
for d in dirs:
    paths=sorted(d.glob('*.png'));assert len(paths)==23
    frames=[Image.open(p).convert('RGB') for p in paths]
    assert len({im.size for im in frames})==1 and max(ImageStat.Stat(frames[0].resize((40,24))).var)>6
    assert len({im.resize((80,45)).tobytes() for im in frames})>=12
    frames[0].save(root/(d.name+'.webp'),save_all=True,append_images=frames[1:],lossless=True,duration=[33,33,34]*7+[33,33],loop=0)
