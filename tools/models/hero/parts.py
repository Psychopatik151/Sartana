"""Обувь, сумка, капюшон, рибана, молния: всё в позе покоя скелета."""
from face import *;from mesh import *
from scipy.spatial import cKDTree
def tube(P,S,U,prof,closed=True,caps=False):
    """протяжка: P центры, S/U оси, prof (n,k,2)"""
    n,k=len(P),prof.shape[1];V=(P[:,None]+S[:,None]*prof[:,:,:1]+U[:,None]*prof[:,:,1:]).reshape(-1,3)
    i=np.arange(n-1)[:,None]*k;j=np.arange(k if closed else k-1);q=(j+1)%k
    A,B,C,D=i+j,i+q,i+k+q,i+k+j;t=np.concatenate([np.stack([A,B,C],-1).reshape(-1,3),np.stack([A,C,D],-1).reshape(-1,3)])
    d=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))])
    pr=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(prof[n//2],axis=0),axis=1))]);uv=np.stack([np.tile(pr,n),np.repeat(d,k)],1)
    if caps:
        c=len(V);V=np.concatenate([V,P[[0]],P[[-1]]]);uv=np.concatenate([uv,uv[[0,-1]]])
        t=np.concatenate([t,np.stack([j*0+c,q,j],1),np.stack([j*0+c+1,(n-1)*k+j,(n-1)*k+q],1)])
    return V,t,uv
def resample(P,n,closed=False):
    if closed:P=np.concatenate([P,P[:1]])
    d=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))]);u=np.linspace(0,d[-1],n,endpoint=not closed)
    return np.stack([np.interp(u,d,P[:,i]) for i in range(3)],1)
def smoothline(P,it,closed=False):
    for _ in range(it):
        Q=P+.5*((np.roll(P,1,0)+np.roll(P,-1,0))/2-P)
        if not closed:Q[0],Q[-1]=P[0],P[-1]
        P=Q
    return P
def near(ref,Wr,P,k=6):
    if k==1:return Wr[cKDTree(ref).query(P)[1]]
    d,i=cKDTree(ref).query(P,k=k);w=1/(d+1e-3);w/=w.sum(1,keepdims=True);return (Wr[i]*w[...,None]).sum(1)
def unit(a):return a/(np.linalg.norm(a,axis=-1,keepdims=True)+1e-12)
def outward(V,t,c):
    N=normals(V,t);return t if ((V-c)*N).sum()>0 else t[:,::-1]
def frames(P,U):
    T=unit(np.gradient(P,axis=0));S=unit(np.cross(T,U));return T,S,unit(np.cross(S,T))
def ell(n,k,a,b,p=2.):
    th=np.linspace(0,2*np.pi,k,endpoint=False);c,s=np.cos(th),np.sin(th);e=2/p
    return np.broadcast_to(np.stack([np.sign(c)*np.abs(c)**e*a,np.sign(s)*np.abs(s)**e*b],1),(n,k,2)).copy()
def shoe(tv,tq,tw,sgn):
    """кроссовок вокруг стопы: верх из гладкой стопы, подошва по контуру"""
    from scipy.spatial import ConvexHull
    m=(tv[tq,0]*sgn).min(1)>0;m&=tv[tq,1].max(1)<.24
    q,v,w=compact(tq[m],tv,tw);q,v,w=subdiv(q,v,w);q,v,w=subdiv(q,v,w);t=tri(q);N=normals(relax(t,v,10),t);c=sgn*.089
    v=relax(t,v,14,.5,keep=smooth(.10,.16,v[:,1]))
    out={}
    sock=clip(t,np.minimum(v[:,1]-.07,.150-v[:,1]),v+N*.0025,w);out['sock']=sock
    o=v+N*.0065;fr=smooth(.06,.15,v[:,2]);o[:,1]+=.006*fr;o[:,1]=np.maximum(o[:,1],.020)
    zf=(v[:,2]+.10)
    top=.088-.10*smooth(-.02,.06,v[:,2])*0+.016*smooth(-.03,.03,v[:,2])+.012*smooth(-.07,-.10,v[:,2])
    up=clip(t,top-v[:,1],o,w);t2,v2,w2=up
    L=max([l for l in border(t2)],key=len);p=v2[L]
    for _ in range(12):p=p+.5*((np.roll(p,1,0)+np.roll(p,-1,0))/2-p)
    v2[L]=p;out['upper']=(t2,v2,w2)
    # мягкий кант проёма
    pc=resample(p,48,True);pc=np.concatenate([pc,pc[:1]]);ctr=pc.mean(0);T=unit(np.roll(pc[:-1],-1,0)-np.roll(pc[:-1],1,0));T=np.concatenate([T,T[:1]]);U=np.broadcast_to([0,1.,0],T.shape);S=unit(np.cross(T,U));U=unit(np.cross(S,T))
    V,tt,_=tube(pc,S,U,ell(49,8,.0042,.0042));out['collar']=(outward(V,tt,ctr*[1,1,1]) if 0 else tt,V,near(v2,w2,V))
    # подошва
    lo=v2[v2[:,1]<.05];h=ConvexHull(lo[:,[0,2]]);pl=lo[h.vertices][:,[0,2]];pl=np.stack([pl[:,0],0*pl[:,0],pl[:,1]],1);pl=smoothline(resample(pl,72,True),3,True)
    c2=pl.mean(0);d=unit(pl-c2);inst=np.exp(-((pl[:,2]-.005)/.035)**2)*((pl[:,0]-c2[0])*sgn<0)*.010
    rows=[]
    for y,e in((.0015,-.006),(.000,-.002),(.004,.0035),(.016,.0045),(.026,.0035),(.029,.0005),(.028,-.008)):
        r_=pl+d*(e-inst)[:,None];spring=.012*smooth(.07,.16,pl[:,2])**1.5;r_[:,1]=y+spring*(1 if y<.02 else .7);rows.append(r_)
    k=72;V=np.concatenate(rows+[[c2+[0,.001,0]]]);T_=[]
    for a in range(len(rows)-1):
        i=np.arange(k);j=(i+1)%k;T_+=[np.stack([a*k+i,a*k+j,(a+1)*k+j],1),np.stack([a*k+i,(a+1)*k+j,(a+1)*k+i],1)]
    i=np.arange(k);T_.append(np.stack([i*0+len(V)-1,(i+1)%k,i],1));tt=np.concatenate(T_);tt=outward(V,tt,V.mean(0));out['sole']=(tt,V,near(v2,w2,V,8))
    # язычок и шнурки по подъёму
    nv=normals(v2,t2);tr=cKDTree(v2[:,[0,2]]);hi=v2[:,1]>.045
    vs=v2[hi];ns=nv[hi];tr=cKDTree(vs[:,[0,2]])
    def surf(x,z,h):
        _,i=tr.query(np.stack([x,z],1),k=10);cand=vs[i];best=cand[...,1].argmax(1);r=np.arange(len(x));return cand.mean(1)*[0,0,0]+np.stack([x,np.quantile(cand[...,1],.7,axis=1),z],1)+unit(ns[i].mean(1))*h
    ls=[];cx=np.median(vs[(vs[:,2]>.02)&(vs[:,2]<.06),0])
    for n,z in enumerate(np.linspace(.030,.084,5)):
        wd=.019-.0008*n;s=np.linspace(-1,1,13);P=smoothline(surf(cx+s*wd,z+.004*s*(1 if n%2 else -1),.0022),4);T,S,U=frames(P,np.broadcast_to([0,1.,.3],P.shape));V,tt,_=tube(P,S,U,ell(13,6,.0030,.0016),caps=True);ls.append((tt,V,near(v2,w2,V)))
    for s_ in(-1,1): # бантик
        a=np.linspace(0,2*np.pi,22);P=np.stack([cx+s_*(.014*(1-np.cos(a))),0*a,.028+.007*np.sin(a)+.006*(1-np.cos(a))],1);b=surf(P[:,0],P[:,2],.0045);b[:,1]+=.002;P=smoothline(b,3);T,S,U=frames(P,np.broadcast_to([0,1.,.3],P.shape));V,tt,_=tube(P,S,U,ell(22,6,.0021,.0014),caps=True);ls.append((tt,V,near(v2,w2,V)))
        s=np.linspace(0,1,10);P=surf(cx+s_*.020*s,.030+.030*s,.004);P=smoothline(P,3);T,S,U=frames(P,np.broadcast_to([0,1.,.3],P.shape));V,tt,_=tube(P,S,U,ell(10,6,.0021,.0014),caps=True);ls.append((tt,V,near(v2,w2,V)))
    out['lace']=join(ls);return out
def join(L):
    n=0;T_,V_,W_=[],[],[]
    for t,v,w in L:T_.append(t+n);V_.append(v);W_.append(w);n+=len(v)
    return np.concatenate(T_),np.concatenate(V_),np.concatenate(W_)
def rbox(a,b,c,r,n=5):
    """скруглённая коробка (полуразмеры a,b,c)"""
    from itertools import product
    g=np.linspace(-1,1,13);V=[];T_=[];k=len(g);o=0
    for ax in range(3):
        for s in(-1,1):
            u,v=np.meshgrid(g,g,indexing='ij');p=np.zeros((k*k,3));p[:,ax]=s;p[:,(ax+1)%3]=u.ravel();p[:,(ax+2)%3]=v.ravel()
            h=np.array([a,b,c]);q=p*h;q=np.sign(p)*np.where(np.abs(p)<1,(h-r)*np.minimum(np.abs(p)*1.0/.83,1)+r*np.clip((np.abs(p)-.83)/.17,0,1),h);i=np.clip(q,-(h-r),h-r);e=q-i;q=i+unit(e)*r*(np.linalg.norm(e,axis=1,keepdims=True)>1e-9);V.append(q)
            i=np.arange(k*k).reshape(k,k);A,B,C,D=i[:-1,:-1].ravel(),i[1:,:-1].ravel(),i[1:,1:].ravel(),i[:-1,1:].ravel();t=np.concatenate([np.stack([A,B,C],1),np.stack([A,C,D],1)])
            T_.append((t if s>0 else t[:,::-1])+o);o+=k*k
    V=np.concatenate(V);t=np.concatenate(T_);u,iv=np.unique(np.round(V,6),axis=0,return_inverse=True);t=iv.reshape(-1)[t];t=t[(t[:,0]!=t[:,1])&(t[:,1]!=t[:,2])&(t[:,0]!=t[:,2])]
    return t,u
