import numpy as np
from scipy.spatial import cKDTree
import scipy.sparse as sp
def normals(V,t):
    N=np.zeros_like(V);f=np.cross(V[t[:,1]]-V[t[:,0]],V[t[:,2]]-V[t[:,0]])
    for k in range(3):np.add.at(N,t[:,k],f)
    return N/(np.linalg.norm(N,axis=1,keepdims=True)+1e-12)
def compact(t,*A):
    u,i=np.unique(t,return_inverse=True);return (i.reshape(t.shape),)+tuple(a[u] for a in A)
def subdiv(Q,V,*A):
    """Catmull-Clark по квадам; прочие атрибуты линейно"""
    n=len(V);E=np.sort(np.stack([Q,np.roll(Q,-1,1)],2).reshape(-1,2),1);e,inv,cnt=np.unique(E,axis=0,return_inverse=True,return_counts=True);inv=inv.reshape(-1)
    fp=V[Q].mean(1);fe=np.zeros((len(e),3));np.add.at(fe,inv,np.repeat(fp,4,0))
    bd=cnt==1;mid=V[e].mean(1);ep=np.where(bd[:,None],mid,(V[e].sum(1)+fe)/4)
    val=np.zeros(n);np.add.at(val,e.ravel(),1);Fs=np.zeros((n,3));nf=np.zeros(n);np.add.at(Fs,Q.ravel(),np.repeat(fp,4,0));np.add.at(nf,Q.ravel(),1)
    R=np.zeros((n,3));np.add.at(R,e.ravel(),np.repeat(mid,2,0))
    k=np.maximum(val,1)[:,None];vp=(Fs/np.maximum(nf,1)[:,None]+2*R/k+(k-3)*V)/k
    be=e[bd];bs=np.zeros((n,3));bc=np.zeros(n);np.add.at(bs,be.ravel(),np.repeat(V[be].mean(1),2,0));np.add.at(bc,be.ravel(),1);m=bc>0
    vp[m]=V[m]/2+bs[m]/bc[m,None]/2
    i=np.arange(len(Q)*4).reshape(-1,4);ei=inv[i]+n;fi=np.arange(len(Q))+n+len(e)
    q=np.concatenate([np.stack([Q[:,c],ei[:,c],fi,ei[:,c-1]],1) for c in range(4)])
    return (q,np.concatenate([vp,ep,fp]))+tuple(np.concatenate([a,a[e].mean(1),a[Q].mean(1)]) for a in A)
def tri(Q):return np.concatenate([Q[:,[0,1,2]],Q[:,[0,2,3]]])
def clip(t,f,*A,snap=.18):
    """оставляет f>0, режет треугольники точно по линии f=0"""
    f=f.copy();A=[a.copy() for a in A]
    E=np.unique(np.sort(np.concatenate([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]]),1),axis=0)
    c=E[(f[E[:,0]]>0)!=(f[E[:,1]]>0)];u=f[c[:,0]]/(f[c[:,0]]-f[c[:,1]])
    mv={}
    for (a,b),k in zip(c,u):
        if k<snap:mv.setdefault(a,(b,k))
        elif k>1-snap:mv.setdefault(b,(a,1-k))
    O=[a.copy() for a in A]
    for a,(b,k) in mv.items():
        for o,x in zip(O,A):o[a]=x[a]*(1-k)+x[b]*k
        f[a]=0
    A=[list(o) for o in O];cut={};out=[]
    def mid(a,b):
        k=(min(a,b),max(a,b))
        if k not in cut:
            w=f[a]/(f[a]-f[b]);cut[k]=len(A[0])
            for x in A:x.append(x[a]*(1-w)+x[b]*w)
        return cut[k]
    for T in t:
        s=f[T];
        if (s>=0).all():
            if (s>0).any():out.append(T)
            continue
        if not(s>0).any():continue
        P=[]
        for i in range(3):
            a,b=T[i],T[(i+1)%3]
            if f[a]>=0:P.append(a)
            if f[a]*f[b]<0:P.append(mid(a,b))
        for i in range(1,len(P)-1):out.append([P[0],P[i],P[i+1]])
    return compact(np.array(out),*[np.array(x) for x in A])
def lap(t,n):
    i=np.concatenate([t[:,[0,1,2]].ravel(),t[:,[1,2,0]].ravel()]);j=np.concatenate([t[:,[1,2,0]].ravel(),t[:,[0,1,2]].ravel()])
    M=sp.csr_matrix((np.ones(len(i)),(i,j)),(n,n));M.data[:]=1;return sp.diags(1/np.maximum(np.asarray(M.sum(1)).ravel(),1))@M
def relax(t,V,it,l=.5,keep=None):
    M=lap(t,len(V));X=V.copy()
    for _ in range(it):
        d=(M@X-X)*l
        if keep is not None:d*=(1-keep)[:,None]
        X=X+d
    return X
def border(t):
    """упорядоченные контуры края"""
    E=np.concatenate([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]]);S=set(map(tuple,E));nx={a:b for a,b in S if (b,a) not in S};L=[]
    while nx:
        a,b=nx.popitem();l=[a]
        while b in nx and b!=a:l.append(b);b=nx.pop(b)
        L.append(np.array(l))
    return L
