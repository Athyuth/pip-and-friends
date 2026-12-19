"""Sculpt Pip from implicit ellipsoids and a tapered curved trunk."""
from pathlib import Path
import numpy as np
from body import mesh,torso
base=Path(__file__).resolve().parent
def smooth(t):
    t=np.clip(t,0,1)
    return t*t*(3-2*t)
def union(a,b,k):
    return np.minimum(a,b)-np.maximum(0,k-abs(a-b))**2/(4*k)
def head_mesh():
    h=.024
    x,y,z=np.ogrid[-2:2:h,1:3.8:h,-1.5:2:h]
    a=np.abs(x)
    def oval(cx,cy,cz,u,v,w):
        return (np.sqrt(((a-cx)/u)**2+((y-cy)/v)**2+((z-cz)/w)**2)-1)*min(u,v,w)
    d=oval(0,2.55,-.32,.97,1.01,.96)
    d=union(d,oval(.43,2.17,-.06,.59,.54,.62),.18)
    ear=oval(1.12,2.64,-.47,.69,.83,.25)
    ear=np.maximum(ear,-oval(1.19,2.57,-.16,.49,.63,.22))
    d=union(d,ear,.14)
    d=union(d,oval(.46,2.54,.52,.171,.208,.14),.035)
    for t in np.linspace(0,1,26):
        r=.325-.187*t
        curve=(x-.115*t**3)**2+(y-(2.29-1.19*t+.84*t**4))**2+(z-(.41+1.32*t))**2
        d=union(d,np.sqrt(curve)-r,.085 if t<.3 else .04)
    return mesh(d,h,[-2,1,-1.5])
p,f=head_mesh()
x,y,z=p.T
a=np.abs(x)
norm=np.zeros_like(p)
fn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]])
for i in range(3): np.add.at(norm,f[:,i],fn)
norm/=np.maximum(1e-10,np.linalg.norm(norm,axis=1,keepdims=True))
ear=smooth((a-.82)/.42)
eyeDist=((a-.46)/.165)**2+((y-2.54)/.20)**2
eye=smooth((1.8-eyeDist)/.7)*smooth((z-.39)/.1)
trunk=smooth((z-.49)/.46)*smooth((.41-a)/.16)
mid=smooth((z-.69)/.54)
end=smooth((z-1.24)/.43)
w=np.zeros((len(p),13))
for side,mask in enumerate((x<0,x>=0)):
    w[:,2+side]=mask*ear
    w[:,11+side]=mask*eye
w[:,8]=trunk*(1-mid)
w[:,9]=trunk*mid*(1-end)
w[:,10]=trunk*mid*end
w[:,1]=np.maximum(0,1-ear-trunk-eye)
ids=np.argsort(-w,axis=1)[:,:4]
wt=np.take_along_axis(w,ids,axis=1)
wt/=wt.sum(axis=1,keepdims=True)
color=np.tile([.69,.84,1.02],(len(p),1))
def paint(c,k):
    color[:]+=(np.array(c)-color)*k[:,None]
paint([1,.48,.51],smooth((1-((a-1.19)/.49)**2-((y-2.57)/.63)**2)/.38)*smooth((z+.49)/.13))
paint([1,.46,.47],np.exp(-((a-.65)/.18)**2-((y-2.21)/.11)**2)*smooth((z-.3)/.12))
paint([.022,.018,.031],smooth((1-eyeDist)/.17)*smooth((z-.505)/.07))
paint([2,2,2],smooth((.045-np.hypot(x-.46*np.sign(x)+.045,y-2.61))/.018)*smooth((z-.49)/.07))
q,tri=torso()
x,y,z=q.T
norm2=np.zeros_like(q)
fn=np.cross(q[tri[:,1]]-q[tri[:,0]],q[tri[:,2]]-q[tri[:,0]])
for i in range(3):np.add.at(norm2,tri[:,i],fn)
norm2/=np.maximum(1e-10,np.linalg.norm(norm2,axis=1,keepdims=True))
side=smooth((x+.21)/.42)
front=smooth((z+.53)/.66)
leg=smooth((1.57-y)/.83)*smooth((np.abs(x)-.015)/.34+(1-smooth((y-.4)/.27)))
ankle=1-smooth((y-.28)/.65)
weights=np.zeros((len(q),17))
for j in range(4):
    m=leg*(side if j>=2 else 1-side)*(front if j%2 else 1-front)
    weights[:,4+j]=m*(1-ankle)
    weights[:,13+j]=m*ankle
weights[:,0]=1-leg
bones=np.argsort(-weights,axis=1)[:,:4]
weights=np.take_along_axis(weights,bones,axis=1)
weights/=weights.sum(1,keepdims=True)
tint=(.81+.19*smooth(y/1.6))[:,None]*np.array([.69,.84,1.02])
verts=np.vstack([p,q])
faces=np.vstack([f,tri+len(p)])
with (base/'Baby.mesh').open('wb') as o:
    np.array([len(verts),len(faces)],'<u4').tofile(o)
    np.column_stack((verts,np.vstack([norm,norm2]),np.vstack([color,tint]),np.ones(len(verts)),np.vstack([wt,weights]))).astype('<f4').tofile(o)
    np.vstack([ids,bones]).astype('<u2').tofile(o)
    faces.astype('<u4').tofile(o)
