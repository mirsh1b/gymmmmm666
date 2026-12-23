from PIL import Image,ImageFilter
import numpy as np
def skin_finish(path,out):
 # Actual CC0 skin atlas: preserve landmarks and original UVs. Reintroduce
 # photographic spatial frequencies in linear luminance; avoid baked muscle shadows.
 im=Image.open(path).convert('RGB');a=np.asarray(im,dtype=np.float32)/255
 l=a@np.array([.2126,.7152,.0722],dtype='f');u=Image.fromarray(np.uint8(np.clip(l*255,0,255)))
 f4=np.asarray(u.filter(ImageFilter.GaussianBlur(radius=3)),dtype=np.float32)/255
 f14=np.asarray(u.filter(ImageFilter.GaussianBlur(radius=11)),dtype=np.float32)/255
 hi=.42*(l-f4)+.24*(f4-f14)
 rng=np.random.default_rng(13290);grain=rng.normal(0,.0016,l.shape).astype('f')
 a=np.clip((a-.42)*1.045+.42 + (hi+grain)[:,:,None],0,1)
 p=out/'skin-stage.png';Image.fromarray((a*255+.5).astype('uint8')).save(p);return p
