import pickle,sys,copy;from parts import *;from anim import *;import trimesh
from trimesh.ray.ray_pyembree import RayMeshIntersector
OUT=sys.argv[1] if len(sys.argv)>1 else 'hero/hero.glb'
RS=pickle.load(open('parts.pkl','rb'));r=Rig();an=Anim(r);NB=len(r.names)
# материал: цвет sRGB, шероховатость, текстура, нормали, сила, размер плитки в метрах, металл
MAT={'skin':((1,1,1),.55,'hero_skin.png',None,1,None,0),'eye':((1,1,1),.12,'hero_eye.png',None,1,None,0),'lash':((.12,.08,.06),.8,None,None,1,None,0),
'hair':((1,1,1),.72,'hero_hair.png','hero_hair_n.png',.25,None,0),'shirt':((.70,.035,.055),.85,None,'hero_knit_n.png',.28,.06,0),'shirt_rib':((.64,.03,.05),.85,None,'hero_rib_n.png',.6,.04,0),
'shorts':((.125,.13,.155),.9,None,'hero_weave_n.png',.35,.05,0),'jacket':((.86,.86,.85),.9,None,'hero_knit_n.png',.28,.07,0),'jacket_rib':((.075,.08,.105),.9,None,'hero_rib_n.png',1.,.045,0),
'zip':((.09,.095,.12),.85,None,'hero_weave_n.png',.4,.02,0),'metal':((.72,.72,.74),.3,None,None,1,None,.9),'metal_dark':((.10,.10,.11),.4,None,None,1,None,.3),'sock':((.05,.05,.06),.95,None,'hero_rib_n.png',.6,.05,0),
'shoe':((.80,.785,.745),.8,None,'hero_weave_n.png',.35,.04,0),'shoe_trim':((.70,.685,.64),.85,None,None,1,None,0),'sole':((.84,.83,.79),.7,None,None,1,None,0),'lace':((.60,.59,.57),.9,None,None,1,None,0),
'bag':((.085,.088,.10),.75,None,'hero_weave_n.png',.7,.035,0),'strap':((.06,.062,.07),.8,None,'hero_rib_n.png',.5,.03,0)}
lin=lambda c:[round(float(((x+.055)/1.055)**2.4 if x>.04045 else x/12.92),5) for x in c]
names=list(RS)
# затенение в складках, считается в позе стоя
P0=an.pose('Idle_Loop',0);MS=np.concatenate([P0,P0[[r.idx['DEF-hips']]]])
Vp={m:skin(RS[m][1],RS[m][2],MS) for m in names};n=0;Ts=[];
for m in names:Ts.append(RS[m][0]+n);n+=len(Vp[m])
tm=trimesh.Trimesh(np.concatenate([Vp[m] for m in names]),np.concatenate(Ts),process=False);RI=RayMeshIntersector(tm)
rng=np.random.default_rng(0);K=48;d=rng.normal(size=(K,3));d/=np.linalg.norm(d,axis=1,keepdims=True)
AO={}
for m in names:
    N=normals(Vp[m],RS[m][0]);acc_=np.zeros(len(N));wt=np.zeros(len(N))
    for k in range(K):
        q=d[k]+N;q/=np.linalg.norm(q,axis=1,keepdims=True)+1e-9;o=Vp[m]+N*.0025
        h,i,_=RI.intersects_location(o,q,multiple_hits=False);o2=np.full(len(N),9.);o2[i]=np.linalg.norm(h-o[i],axis=1);acc_+=np.clip(o2/.16,0,1)**.6
    a=acc_/K;a=relax(RS[m][0],a[:,None],2)[:,0];lo={'skin':.62,'eye':.55,'hair':.6}.get(m,.45);AO[m]=np.clip(lo+(1-lo)*np.clip(a*1.15,0,1),0,1)
# GLB: скелет и анимации байт в байт из манекена, меняется только сетка
j=copy.deepcopy(r.j);keep=sorted({j['skins'][0]['inverseBindMatrices']}|{s[k] for a in j['animations'] for s in a['samplers'] for k in('input','output')})
buf=bytearray();BV=[];AC=[];mp={}
def view(b,target=None):
    while len(buf)%4:buf.append(0)
    v={'buffer':0,'byteOffset':len(buf),'byteLength':len(b)}
    if target:v['target']=target
    buf.extend(b);BV.append(v);return len(BV)-1
def put(a,ct,ty,target=None,mm=False,norm=False):
    A={'bufferView':view(a.tobytes(),target),'componentType':ct,'count':len(a),'type':ty}
    if mm:A['min']=[float(x) for x in np.atleast_1d(a.min(0))];A['max']=[float(x) for x in np.atleast_1d(a.max(0))]
    if norm:A['normalized']=True
    AC.append(A);return len(AC)-1
for i in keep:
    a=dict(r.j['accessors'][i]);v=r.j['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);sz=a['count']*NC[a['type']]*np.dtype(CT[a['componentType']]).itemsize
    b=r.b[o:o+sz]
    if i==j['skins'][0]['inverseBindMatrices']:
        piv=np.load('bag.npy');m=np.eye(4);m[:3,3]=-piv;b=b+m.T.astype('<f4').tobytes();a['count']+=1
    a.pop('byteOffset',None);a['bufferView']=view(b);AC.append(a);mp[i]=len(AC)-1
for a in j['animations']:
    for s in a['samplers']:s['input'],s['output']=mp[s['input']],mp[s['output']]
sk=j['skins'][0];sk['inverseBindMatrices']=mp[sk['inverseBindMatrices']]
hips=next(i for i,n_ in enumerate(j['nodes']) if n_['name']=='DEF-hips');loc=np.linalg.inv(r.rest[r.idx['DEF-hips']]);M=loc@np.array([[1,0,0,piv[0]],[0,1,0,piv[1]],[0,0,1,piv[2]],[0,0,0,1.]])
q=Ro.from_matrix(M[:3,:3]/np.linalg.norm(M[:3,:3],axis=0)).as_quat();j['nodes'].append({'name':'Bag','translation':M[:3,3].tolist(),'rotation':q.tolist()});bi=len(j['nodes'])-1;j['nodes'][hips]['children'].append(bi);sk['joints'].append(bi)
imgs=sorted({x for m in names for x in MAT[m][2:4] if x});j['images']=[{'uri':x,'name':x[:-4]} for x in imgs];j['samplers']=[{'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497}];j['textures']=[{'source':i,'sampler':0} for i in range(len(imgs))]
j['materials']=[];pr=[]
for k,m in enumerate(names):
    c,ro,tx,nt,ns,tile,me=MAT[m];t,V,w,uv,N=RS[m];uv=uv.copy()
    if tile:uv=uv/tile
    if m in('skin','eye','hair'):uv=uv*[1,-1]+[0,1]
    if m=='hair':uv[:,1]=1-uv[:,1]
    if m=='hair' :N=N
    mt={'name':'hero_'+m,'pbrMetallicRoughness':{'baseColorFactor':lin(c)+[1],'metallicFactor':me,'roughnessFactor':ro}}
    if tx:mt['pbrMetallicRoughness']['baseColorTexture']={'index':imgs.index(tx)}
    if nt:mt['normalTexture']={'index':imgs.index(nt),'scale':ns}
    if m in('shirt','jacket','jacket_rib','shorts','strap','sock','shoe','lash','hair'):mt['doubleSided']=True
    j['materials'].append(mt)
    o=np.argsort(-w,axis=1)[:,:4];ww=np.take_along_axis(w,o,1);ww[ww<1e-4]=0;ww/=ww.sum(1,keepdims=True);o[ww==0]=0
    col=np.ones((len(V),4));col[:,:3]=AO[m][:,None]
    at={'POSITION':put(V.astype('<f4'),5126,'VEC3',34962,True),'NORMAL':put(unit(N).astype('<f4'),5126,'VEC3',34962),'TEXCOORD_0':put(uv.astype('<f4'),5126,'VEC2',34962),'COLOR_0':put((col*65535).round().astype('<u2'),5123,'VEC4',34962,False,True),'JOINTS_0':put(o.astype('u1'),5121,'VEC4',34962),'WEIGHTS_0':put(ww.astype('<f4'),5126,'VEC4',34962)}
    big=len(V)>65535;pr.append({'attributes':at,'indices':put(t.ravel().astype('<u4' if big else '<u2'),5125 if big else 5123,'SCALAR',34963),'material':k})
j['meshes']=[{'name':'Hero','primitives':pr}]
next(n_ for n_ in j['nodes'] if 'mesh' in n_)['name']='Hero'
j['bufferViews']=BV;j['accessors']=AC;j['buffers']=[{'byteLength':len(buf)}];j['asset']['generator']='tools/models/hero'
js=json.dumps(j,separators=(',',':'),ensure_ascii=False).encode();js+=b' '*(-len(js)%4)
while len(buf)%4:buf.append(0)
open(OUT,'wb').write(struct.pack('<III',0x46546C67,2,28+len(js)+len(buf))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(buf),0x004E4942)+bytes(buf));print(OUT,(28+len(js)+len(buf))/1e6,'MB')
