"""The burnt mark under a burst (fx_scorch.png) and the dust ring of its shock front (fx_shock.png). Run from native/godot."""
import numpy as np
from PIL import Image, ImageFilter
N=512; r=np.random.default_rng(5)
y,x=np.mgrid[0:N,0:N]; dx=(x-N/2+.5)/(N/2); dy=(y-N/2+.5)/(N/2)
d=np.hypot(dx,dy); a=np.arctan2(dy,dx)
def noise(n,oct=4):
    out=np.zeros((N,N)); amp=1; tot=0
    for o in range(oct):
        g=(r.random((n,n))*255).astype('uint8'); out+=amp*np.asarray(Image.fromarray(g).resize((N,N),3),float)/255; tot+=amp; amp*=.55; n*=2
    return out/tot
rays=np.zeros_like(a)
for k in (7,13,23,41): rays+=np.sin(a*k+r.random()*6.28)*(1/k**.35)*r.uniform(.6,1.2)
rays/=2
n=noise(8)
edge=.55+.13*rays+.28*(n-.5)*2
core=1-np.clip((d-edge*.45)/(edge*1.0),0,1)
core=core**1.5
al=np.clip(core*(.75+.5*noise(24)),0,1)*np.clip((1-d)/.12,0,1)
spl=(noise(60,2)>.74)*np.clip(1.0-d,0,1)*.6
al=np.clip(np.maximum(al*.95,spl*(d<.95)),0,1)
g=.035+.09*np.clip(d,0,1)
img=np.stack([g*1.15,g,g*.85,al],-1)
Image.fromarray((img*255).astype('uint8')).save('assets/art/fx/fx_scorch.png')
# The shock front: dust whipped off the ground in a thin broken ring, streaked outwards.
n2=noise(6,5); st=np.zeros_like(a)
for k in (17,31,53): st+=np.sin(a*k+r.random()*6.28+16*n2)
st=np.clip(.5+.22*st,0,1)
band=np.exp(-((d-.84)/.05)**2)+.45*np.exp(-((d-.72)/.11)**2)
al=np.clip(band*(.6+.4*st)*np.clip(2.6*n2-.75,0,1),0,1)*np.clip((1-d)/.06,0,1)
img=np.stack([np.full_like(d,.62),np.full_like(d,.56),np.full_like(d,.47),al*.62],-1)
Image.fromarray((np.clip(img,0,1)*255).astype('uint8')).save('assets/art/fx/fx_shock.png')
