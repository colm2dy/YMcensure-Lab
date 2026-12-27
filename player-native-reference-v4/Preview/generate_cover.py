"""Original synthetic artwork for the isolated visual fixture; no external media."""
from PIL import Image, ImageFilter
import numpy as np
from pathlib import Path
n=1000
rng=np.random.default_rng(128)
y,x=np.mgrid[0:1:complex(n),0:1:complex(n)]
# A layered dusk landscape, soft atmospherics and ridged dune textures.
def color(c): return np.array(c,dtype=float)
def blend(a,b,t): return a*(1-t[...,None])+b*t[...,None]
def smooth(a,b,z):
    z=np.clip((z-a)/(b-a),0,1);return z*z*(3-2*z)
base=blend(color((38,39,76)),color((192,90,90)),smooth(0,.64,y))
glow=np.exp(-((x-.59)**2/.10+(y-.39)**2/.075))*.64
base=blend(base,color((224,143,112)),glow)
shade=np.exp(-((x-.06)**2/.08+(y-.03)**2/.05))*.37
base=blend(base,color((31,37,77)),shade)
# Sun disc is diffused into mist; not a flat vector shape.
r=np.sqrt((x-.64)**2+(y-.33)**2)
sun=1-smooth(.142,.147,r)
suncol=blend(color((243,174,124)),color((181,72,91)),smooth(.20,.48,y))
base=blend(base,suncol,sun*.96)
halo=np.exp(-((r-.145)/.064)**2)*.08
base=blend(base,color((244,165,127)),halo)
# Long, sculptural folds. Each layer has original ridges and directional shading.
hills=[(.58,.095,.15,(116,62,85),(49,39,72)),(.69,.105,-.14,(177,84,86),(63,37,70)),(.77,.105,.18,(98,67,103),(36,40,74)),(.87,.133,-.15,(109,53,85),(28,33,60))]
for i,(level,amp,tilt,lit,shadow) in enumerate(hills):
    curve=level+amp*np.sin((x*1.1+i*.36)*np.pi)+tilt*(x-.5)
    d=y-curve
    mask=smooth(-.0008,.0018,d)
    ridge=np.exp(-np.maximum(d,0)/(0.032+.005*i))
    s=(.38+.48*ridge)*(.75+.25*np.sin(x*5+i))
    # Layered streaks follow the curve, with very soft highlights.
    streak=np.sin((d*170+x*20+7*np.sin(x*3+i))*np.pi)*.012
    t=np.clip(s+streak,0,1)
    hill=blend(color(shadow),color(lit),t)
    base=blend(base,hill,mask)
# Subtle photographic grain; sky and folds remain clean.
noise=rng.normal(0,1.10,(n,n,1));base+=noise
v=(x-.5)**2+(y-.5)**2;base*=np.clip(1-.15*v,0,1)[...,None]
image=Image.fromarray(np.uint8(np.clip(base,0,255)),mode='RGB')
out=Path(__file__).resolve().parents[1]/'Fixture'/'cover.png'
image.save(out,optimize=True)
