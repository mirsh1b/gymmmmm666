"""Rebuild the original periodic half-metre rubber material pack, no downloaded art.
Usage: python hall_rubber_grain.py path/to/rubber_micro.png (NumPy, SciPy, Pillow).
R,G: +/-0.38 local slope; B: sparse mineral/EPDM blend; A: compound density.
"""
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
def bake():
    n=512
    rng=np.random.default_rng(864311)
    # A periodic Poisson-like scatter; irregular grains do not line up at repeat edges.
    seeds=rng.random((17200,2),dtype=np.float64)
    yy,xx=np.mgrid[0:n,0:n]/n
    warp=rng.normal(size=(2,n,n))
    for k in range(2):
        warp[k]=gaussian_filter(warp[k],1.25,mode='wrap')*.0017
    query=np.stack(((xx+warp[0])%1,(yy+warp[1])%1),axis=2).reshape(-1,2)
    d,idx=cKDTree(seeds,boxsize=1.).query(query,k=2,workers=1)
    ident=idx[:,0].reshape(n,n)
    # 3-4mm grains, about 7% warmer or lighter; leave most of the sheet graphite.
    edge=np.clip((d[:,1]-d[:,0]).reshape(n,n)/.0019,0,1)
    pale=np.clip((rng.random(len(seeds))[ident]-.929)/.047,0,1)*edge
    pale=gaussian_filter(pale,.43,mode='wrap')
    tone=rng.beta(2.4,2.4,len(seeds))[ident]
    micro=rng.normal(0,.028,(n,n))
    density=np.clip((.14+.72*tone+micro)*(.90+.10*edge),0,1)
    h_mm=gaussian_filter(.13*tone+.22*edge+.055*pale+micro,.48,mode='wrap')
    px_mm=500/n
    dx=(np.roll(h_mm,-1,1)-np.roll(h_mm,1,1))/(2*px_mm)
    dy=(np.roll(h_mm,-1,0)-np.roll(h_mm,1,0))/(2*px_mm)
    fields=[np.clip(.5+v/.76,0,1) for v in (dx,dy)]+[pale,density]
    return np.rint(np.stack(fields,axis=2)*255).astype('uint8')
if __name__=='__main__': Image.fromarray(bake(),'RGBA').save(sys.argv[1],compress_level=7)
