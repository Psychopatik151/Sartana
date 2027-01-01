"""Общие функции сборки героя. Запуск описан в README.md рядом."""
import os
import json,struct,numpy as np
MH=os.environ.get('MAKEHUMAN','raw_data/makehuman')+'/makehuman/data/'
MPFB=os.environ.get('MPFB','raw_data/mpfb2')+'/src/mpfb/data/'
SRC=os.path.dirname(os.path.abspath(__file__))+'/../../../assets/models/mannequin/mannequin.glb'
CT={5126:np.float32,5123:np.uint16,5125:np.uint32,5121:np.uint8}
NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def load_glb(p=SRC):
    b=open(p,'rb').read();n=struct.unpack('<I',b[12:16])[0]
    j=json.loads(b[20:20+n]);o=20+n;m=struct.unpack('<I',b[o:o+4])[0]
    return j,b[o+8:o+8+m]
def acc(j,b,i):
    a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];t=CT[a['componentType']];c=NC[a['type']]
    assert 'byteStride' not in v or v['byteStride']==c*np.dtype(t).itemsize
    o=v.get('byteOffset',0)+a.get('byteOffset',0)
    r=np.frombuffer(b,t,a['count']*c,o).reshape(-1,c) if c>1 else np.frombuffer(b,t,a['count'],o)
    return r
class Rig:
    def __init__(s):
        s.j,s.b=load_glb();sk=s.j['skins'][0];s.joints=sk['joints'];s.names=[s.j['nodes'][i]['name'] for i in s.joints]
        s.ibm=acc(s.j,s.b,sk['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1).astype(float)
        s.rest=np.linalg.inv(s.ibm);s.idx={n:i for i,n in enumerate(s.names)}
    def pos(s,n):return s.rest[s.idx[n]][:3,3]
def load_base():
    V=[];T=[];F=[];FT=[];G=[];g=None
    for l in open(MH+'3dobjs/base.obj'):
        p=l.split()
        if not p:continue
        if p[0]=='v':V.append([float(x) for x in p[1:4]])
        elif p[0]=='vt':T.append([float(x) for x in p[1:3]])
        elif p[0]=='g':g=p[1]
        elif p[0]=='f':
            q=[x.split('/') for x in p[1:]];F.append([int(x[0])-1 for x in q]);FT.append([int(x[1])-1 for x in q]);G.append(g)
    return np.array(V),np.array(T),F,FT,np.array(G)
def target(V,name,w):
    for l in open(MH+'targets/'+name+'.target'):
        if l[0]=='#' or not l.strip():continue
        i,x,y,z=l.split();V[int(i)]+=w*np.array([float(x),float(y),float(z)])
def mh_joints(V):
    s=json.load(open(MH+'rigs/default.mhskel'))
    J={k:V[v].mean(0) for k,v in s['joints'].items()}
    return {b:(J[v['head']],J[v['tail']]) for b,v in s['bones'].items()},s['bones']
