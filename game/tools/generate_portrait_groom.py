"""Bake two independent eyebrow fibre mattes and a seamless scalp strand field.
Alpha is geometry coverage, not painted skin. Original deterministic art.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter
D=384; S=3
def brow(seed):
    rng=np.random.default_rng(seed)
    im=Image.new("L",(D*S,D*S),0); d=ImageDraw.Draw(im)
    for _ in range(330):
        u=(rng.beta(1.48,1.67)*.94)+.004
        root=rng.uniform(.10,.74); end=.33+.43*np.sin(np.pi*u)**.65
        length=rng.uniform(.036,.105)*(.70+.30*u)
        # Upright medial shafts sweep outward and meet inward-sloping guard
        # hairs along the brow arch. Roots and both ends stay feathered.
        rise=rng.uniform(.23,.64)*(1.-u*.82)
        if root>.61 and u>.26:rise=-rng.uniform(.10,.33)*u
        if u<.12: length*=.48
        tipx=u+length;tipy=np.clip(root+rise,.08,end+.19)
        if u>.80: root=.49+(root-.49)*(.86-(u-.80)*2.1)
        bend=rng.uniform(-.05,.05)
        # Three-point quadratic, tapered from root through belly to fine end.
        t=np.linspace(0,1,7); xs=u+length*t; ys=root+(tipy-root)*t+bend*4*t*(1-t)
        wd=rng.uniform(.012,.035)*(1-t)**.60
        # Real unit ratio is ~8:1; thickness normal is mostly in atlas V.
        dx,dy=length*8,tipy-root
        norm=max(.12,(dx*dx+dy*dy)**.5)
        nx,ny=-dy/norm/8,dx/norm
        poly=list(zip((xs+nx*wd)*D*S,(ys+ny*wd)*D*S))+list(zip((xs-nx*wd)[::-1]*D*S,(ys-ny*wd)[::-1]*D*S))
        d.polygon(poly,fill=int(rng.uniform(145,252)))
    return np.asarray(im.resize((D,D),Image.Resampling.LANCZOS))
rng=np.random.default_rng(9071)
def field(s):
    f=gaussian_filter(rng.normal(size=(D,D)),s,mode="wrap")
    return f/f.std()
# Filtered random directional hairs of different widths/lengths. No periodic
# sine carrier, to prevent corduroy ridges at portrait distance.
fiber=.50+.117*field((13.0,.76))+.066*field((3.0,.36))+.075*field((22.,3.1))+.023*field((1.1,.5))
pixels=np.dstack([brow(344),brow(345),np.rint(np.clip(fiber,.04,.96)*255).astype('uint8')])
Image.fromarray(pixels).save(Path(__file__).resolve().parents[1]/'assets/body/portrait/groom_field.png',optimize=True)
