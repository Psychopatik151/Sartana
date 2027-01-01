from common import *
from scipy.spatial.transform import Rotation as Ro,Slerp
class Anim:
    def __init__(s,rig):
        s.r=rig;j=rig.j;s.par={}
        for i,n in enumerate(j['nodes']):
            for c in n.get('children',[]):s.par[c]=i
        s.an={a['name']:a for a in j['animations']};s.cache={}
    def dur(s,n):
        a=s.an[n];return max(s.r.j['accessors'][x['input']]['max'][0] for x in a['samplers'])
    def pose(s,name,t):
        """матрицы скиннинга (global*ibm) в момент t"""
        j,b=s.r.j,s.r.b;N=j['nodes'];tr={i:[n.get('translation',[0,0,0]),n.get('rotation',[0,0,0,1]),n.get('scale',[1,1,1])] for i,n in enumerate(N)}
        if name:
            a=s.an[name]
            if name not in s.cache:s.cache[name]=[(c['target']['node'],c['target']['path'],acc(j,b,a['samplers'][c['sampler']]['input']),acc(j,b,a['samplers'][c['sampler']]['output'])) for c in a['channels']]
            for n,p,ti,o in s.cache[name]:
                k=np.clip(np.searchsorted(ti,t)-1,0,max(len(ti)-2,0))
                if len(ti)==1:v=o[0]
                else:
                    f=np.clip((t-ti[k])/(ti[k+1]-ti[k]),0,1);u,w=o[k].astype(float),o[k+1].astype(float)
                    if p=='rotation' and u@w<0:w=-w
                    v=u*(1-f)+w*f
                    if p=='rotation':v/=np.linalg.norm(v)
                tr[n][['translation','rotation','scale'].index(p)]=v
        return s.solve(tr)
    def solve(s,tr):
        g={}
        def G(i):
            if i not in g:
                m=np.eye(4);m[:3,:3]=Ro.from_quat(tr[i][1]).as_matrix()*np.array(tr[i][2]);m[:3,3]=tr[i][0]
                g[i]=G(s.par[i])@m if i in s.par else m
            return g[i]
        return np.stack([G(i) for i in s.r.joints])@s.r.ibm
def skin(V,W,M):
    A=np.tensordot(W,M,1);return np.einsum('nij,nj->ni',A[:,:3,:3],V)+A[:,:3,3]
def unskin(P,W,M):
    A=np.tensordot(W,M,1);return np.linalg.solve(A[:,:3,:3],(P-A[:,:3,3])[...,None])[...,0]
