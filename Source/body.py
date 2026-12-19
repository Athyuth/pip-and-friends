"""A single smooth surface for the standing torso, shoulders, hips and feet."""
import numpy as np
def torso():
    h=.032
    x,y,z=np.mgrid[-1.15:1.16:h,-.12:2.46:h,-1.63:1.29:h]
    def union(a,b,k):
        return np.minimum(a,b)-np.maximum(0,k-abs(a-b))**2/(4*k)
    body=(np.sqrt((x/.79)**2+((y-1.31)/.88)**2+((z+.21)/1.14)**2)-1)*.82
    for hip in [-.83,.47]:
        # Muscle over each leg blends through the shoulder into the back.
        radius=.309+.047*np.exp(-((y-.12)/.21)**2)+.099*np.exp(-((y-1.06)/.42)**2)
        radial=np.sqrt((abs(x)-.44)**2+((z-hip)/1.082)**2)
        leg=np.sqrt(radial**2+np.maximum(y-1.16,0)**2)-radius
        leg=-union(-leg,y,.102)
        body=union(body,leg,.19)
    return mesh(body,h,[-1.15,-.12,-1.63])

def mesh(body,h,origin):
    # Surface nets: put one vertex at the mean crossing of each active cell.
    cell=np.zeros(tuple(k-1 for k in body.shape)+(4,))
    faces=[]
    for axis in range(3):
        d=np.eye(3,dtype=int)[axis]
        a=np.roll(d,1);b=np.roll(d,2)
        p=np.stack(np.where((body<0)!=(np.roll(body,-1,axis)<0)),1)
        v=body[tuple(p.T)]
        point=p+d*(v/(v-body[tuple((p+d).T)]))[:,None]
        q=np.stack([p,p-a,p-a-b,p-b],1)
        q[v>0]=q[v>0,::-1]
        for i in range(4):
            cell[tuple(q[:,i].T)]+=np.c_[point,np.ones(len(v))]
        faces.append(q)
    mask=cell[...,3]>0
    idx=np.cumsum(mask).reshape(mask.shape)-1
    quads=idx[tuple(np.concatenate(faces).transpose(2,0,1))]
    faces=quads[:,[0,1,2,2,3,0]].reshape(-1,3)
    verts=cell[mask][:,:3]/cell[mask][:,3:]*h+origin
    return verts,faces
