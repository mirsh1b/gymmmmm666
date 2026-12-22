"""Bake original head-specific material data onto the neutral mesh's metre grid.

Offline art tooling only (numpy, scipy, Pillow). These are relative, linear
material maps, not a photograph, a baked light direction or a second skin tone.
Deterministic seed; 448px resolves submillimetre detail over the 184mm grid.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

OUT = Path(__file__).resolve().parents[1] / "assets/body/portrait"
W,H = 448,560
DX,DY=.184/W,.23/H
rng=np.random.default_rng(692713)
x=(np.arange(W)[None,:]+.5)*DX-.092
y=1.768-(np.arange(H)[:,None]+.5)*DY
ax=np.abs(x)
def bell(x,c,w): return np.exp(-((x-c)/w)**2)
def ellipse(x0,y0,wx,wy):return bell(ax,x0,wx)*bell(y,y0,wy)
def field(s):
    f=gaussian_filter(rng.normal(size=(H,W)),s,mode="reflect")
    return f/max(f.std(),1e-8)
def local(v, percent=4):
    return np.clip(v,-percent,percent)
def save(name,vals):
    packed=np.uint8(np.rint(np.clip(np.stack(vals,-1),0,1)*255))
    Image.fromarray(packed).save(OUT/name,optimize=True)

broad=local(field(31),2.5); mid=local(field(8),2.6); tiny=local(field(1.7),2.7)
asym=.0013*np.sin(x*103+2.7)
cheek=ellipse(.048,1.644,.027,.023)
nose=ellipse(.006,1.644,.013,.028)
temple=ellipse(.072,1.683,.018,.036)
trough=bell(ax,.033,.020)*bell(y,1.658-.070*(ax-.030)+asym,.0056)
browbone=ellipse(.032,1.690,.027,.007)
eyelid=ellipse(.031,1.674,.021,.005)
philtrum=bell(ax,.002,.0038)*bell(y,1.615,.007)
ala=ellipse(.012,1.628,.0045,.0031)
# The real source mesh opens at 1.597–1.599 m, not at the top of the lip.
border=1.5988+0.0016*bell(ax,0,.009)-.0018*(ax/.030)**1.55
upper=bell(ax,0,.022)*bell(y,border+.0033+.0017*bell(ax,.006,.0034),.0040)
lower=bell(ax,0,.021)*bell(y,border-.0030,.0041)
lip=np.clip(upper+lower,0,1)
corners=ellipse(.023,1.597,.0037,.003)
crease=bell(y,border,.00093)*bell(ax,0,.024)
fold=bell(ax,.020+(1.625-y)*.57,.0020)*bell(y,1.613,.012)*.38
chin=ellipse(.007,1.580,.022,.005)
# Finest red/blue variation fades below a pixel through the mip chain.
var=.040*broad+.031*mid+.011*tiny
r=1.01+var*.56+.042*cheek+.038*nose-.043*temple-.075*trough+.055*browbone
g=1.0+var*1.07-.105*cheek-.118*nose-.050*temple-.119*trough+.023*browbone
b=1.0+var*1.37-.13*cheek-.15*nose+.015*temple-.067*trough+.011*browbone
r-=.040*upper+.12*crease+.086*corners
g-=.31*upper+.23*lower+.20*crease+.105*corners
b-=.23*upper+.13*lower+.16*crease+.085*corners
# Sparse melanin / follicles, soft and nonuniform instead of a repeating grid.
seeds=rng.random((H,W))
freckles=gaussian_filter((seeds>.997).astype(float),1.25)*8.0
grain=freckles*(.12*cheek+.095*nose+.025*temple)
r-=grain;g-=grain*1.12;b-=grain*.96
# No directional light is encoded in the pigments.
occlusion=np.clip(1.-.24*trough-.21*eyelid-.36*ala-.48*crease-.25*corners-.13*philtrum-.10*fold-.08*chin,.30,1.)
save("face_pigment_ao.png",[r*.5,g*.5,b*.5,occlusion])
# Pore bowls, small creases, and authored lip striae: height in metres.
pore = gaussian_filter((rng.random((H,W))>.944).astype(float),.80)
height=-(pore-.054)*.00044*(.73+.72*nose+.38*cheek)
height+=tiny*.000010+mid*.000022
lipgrooves=np.cos(x*2800+tiny*.55+mid*1.4+(y-border)*190)
height-=lip*np.power(.5+.5*lipgrooves,3)*.00010
height-=.00015*fold+.00011*crease
# Two very soft brow creases; not deep grooves drawn over every forehead.
for cy in (1.703,1.712):
    height-=.000065*bell(y,cy+.0017*np.sin(x*76)+mid*.00065,.00066)*bell(ax,.019,.027)
sy,sx=np.gradient(height,DY,DX)
# Atlas v points down, anatomical y up.
slope_x=np.clip(sx,-.44,.44);slope_y=np.clip(-sy,-.44,.44)
rough=np.clip(.655+.018*mid+.022*tiny-.135*nose-.065*ellipse(.010,1.706,.031,.028)-.115*lower+.03*trough,.34,.86)
# Artist-directed follicle flow. Random, antialiased individual shafts, not
# analytic sine waves (which looked like crochet on light-colored beards).
scale=4
fibres=Image.new("L",(W*scale,H*scale),0); draw=ImageDraw.Draw(fibres)
for _ in range(19600):
    xx=rng.uniform(-.094,.094); yy=rng.uniform(1.539,1.682)
    a=abs(xx); sign=-1. if xx<0 else 1.
    # Moustache grows out from philtrum; cheek hair angles toward the chin.
    moustache=np.exp(-((yy-1.611)/.012)**2-(a/.038)**4)
    theta=sign*(1.12*moustache-.41*(1.-moustache)*min(a/.065,1.))+rng.normal(0.,.29)
    ux,uy=np.sin(theta),np.cos(theta); length=rng.uniform(.0010,.0036)
    offset=rng.uniform(-.23,.23)*length
    px=(xx+.092)/DX*scale; py=(1.768-yy)/DY*scale
    length=length/DX*scale; offset=offset/DX*scale
    width=rng.uniform(.00012,.00031)/DX*scale; m=rng.uniform(.32,.68)
    stroke=int(rng.uniform(115,255))
    qx=px+ux*length*m+uy*offset; qy=py+uy*length*m-ux*offset
    draw.polygon([(px-uy*width*.35,py+ux*width*.35),(qx-uy*width*.53,qy+ux*width*.53),
                  (px+ux*length,py+uy*length),(qx+uy*width*.53,qy-ux*width*.53),
                  (px+uy*width*.35,py-ux*width*.35)],fill=stroke)
fiber=np.asarray(fibres.resize((W,H),Image.Resampling.LANCZOS)).astype(float)/255.
save("face_slope_rough.png",[.5+slope_x,.5+slope_y,rough,fiber])
