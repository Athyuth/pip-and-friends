"""Sculpt two baby animals. Units match the desktop scene."""
from body import mesh
from pathlib import Path
import numpy as np

def smooth(v):
    t=np.clip(v,0,1)
    return t*t*(3-2*t)
def merge(a,b,r):
    return np.minimum(a,b)-np.maximum(0,r-abs(a-b))**2/(4*r)
def rgb(c):
    return (np.array([c>>16,c>>8&255,c&255])/255)**2.2
def paint(c,other,w):
    return c+(rgb(other)-c)*w[:,None]
def create(cat,part):
    h=.027
    origin=[-1.31,-1.25,-1.29]
    x,y,z=np.mgrid[-1.31:1.31:h,-1.25:1.31:h,-1.29:1.56:h]
    a=abs(x)
    def oval(x,y,z,w,t,d):
        return (np.sqrt((x/w)**2+(y/t)**2+(z/d)**2)-1)*min(w,t,d)
    if part=='Head':
        field=oval(x,y-.03,z,1.123,1,.963)
        cheeks=oval(a-.64,y+.29,z-.25,.49,.47,.59)
        field=merge(field,cheeks,.145)
        maw=oval(a-.173,y+.373,z-(.86 if cat else .927),.326,.263,.276 if cat else .373)
        field=merge(field,maw,.194)
        field=merge(field,oval(x,y+.569,z-.833,.377,.187,.255),.1)
        field+=.063*np.exp(-((a-.49)/.23)**2-((y+.09)/.26)**2)*smooth((z-.45)/.3)
    elif part=='Body':
        field=oval(x,y,z,.712,.806,1.052)
        field=merge(field,oval(x,y-.16,z-.52,.622,.836,.54),.24)
    else:
        radius=.22+.118*np.exp(-((y-.02)/.38)**2)
        field=np.sqrt(x*x+z*z+np.maximum(0,y-.01)**2+np.minimum(0,y+.73)**2)-radius
        field=merge(field,oval(x,y+.824,z-.096,.275,.19,.333),.084)
        for offset in [-.136,0,.136]:
            field=merge(field,oval(x-offset,y+.87,z-.283,.118,.123,.16),.048)
        field=-merge(-field,y+1,.044)
    p,f=mesh(field,h,origin)
    n=np.zeros_like(p)
    fn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]])
    for i in range(3):np.add.at(n,f[:,i],fn)
    n/=np.maximum(1e-9,np.linalg.norm(n,axis=1,keepdims=True))
    x,y,z=p.T;a=abs(x)
    cream=0xfff0da
    c=np.tile(rgb(0x99877e if cat else 0xe7aa59),(len(x),1))
    if part=='Head':
        if cat:
            for i in range(3):
                dy=y-(.20+.129*i)
                c=paint(c,0x514449,smooth(dy/.23)*smooth((.087-abs(a-.287*i-.088*dy))/.046)*smooth(z/.44))
            for i in range(2):
                c=paint(c,0x524447,smooth((a-.79)/.26)*smooth((.071-abs(y+.22*i+.07+z*.23))/.055))
        blaze=.129+.69*smooth((.14-y)/.73)
        c=paint(c,cream,smooth((blaze-a)/.12)*smooth((.64-y)/.65)*smooth(z/.36))
        c=paint(c,cream,smooth((z-.86)/.12)*smooth((-y-.1)/.20))
        c=paint(c,0xef9386,.59*np.exp(-((a-.752)/.177)**2-((y+.337)/.10)**2)*smooth(z/.41))
    elif part=='Body':
        if cat:c=paint(c,0x59484a,.77*smooth((np.cos(z*15+2*y)-.34)/.45)*smooth((y+.35)/.65))
        c=paint(c,cream,smooth((z-.53-y*.28)/.21))
    else:
        c=paint(c,cream,smooth((-y-.626+.065*np.cos(x*11))/.14))
    c*=.88+.12*smooth((y+.91)/1.48)[:,None]
    with (Path(__file__).parent/'Pets'/(('Cat' if cat else 'Dog')+part+'.mesh')).open('wb') as file:
        np.array([len(p),len(f)],'<u4').tofile(file)
        np.c_[p,n,c,np.ones(len(p))].astype('<f4').tofile(file)
        f.astype('<u4').tofile(file)
for cat in [True,False]:
    for part in ['Head','Body','Leg']:create(cat,part)
