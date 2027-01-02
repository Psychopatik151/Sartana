"""Добавляет в готовый hero.glb формы тела Fat (жир, пузо) и Muscle (мышцы).

Запуск из корня проекта: python tools/models/hero/body_shapes.py assets/models/hero/hero.glb
Повторный запуск заменяет старые формы. Лицо, волосы, кисти, обувь и сумка не меняются, сумку
двигает scripts/hero_bag.gd: для него в конце печатается сдвиг кости Bag.
"""
import sys
from face import *
from mesh import normals
from scipy.spatial import cKDTree
PATH=sys.argv[1]
SIDES=lambda n,w:{'armslegs/l-'+n:w,'armslegs/r-'+n:w}
U='macrodetails/universal-male-young-'
# разница с обычным телом героя: цели MakeHuman и их сила
SHAPES={
'Fat':{U+'averagemuscle-maxweight':.75,U+'averagemuscle-averageweight':-.45,U+'averagemuscle-minweight':-.3,
  'stomach/stomach-tone-decr':.6},
'Muscle':{U+'maxmuscle-averageweight':.95,U+'averagemuscle-averageweight':-.55,U+'averagemuscle-minweight':-.4,
  'torso/torso-vshape-incr':.5,'torso/torso-muscle-dorsi-incr':.6,
  **SIDES('upperarm-muscle-incr',.9),**SIDES('upperarm-shoulder-muscle-incr',.8),**SIDES('lowerarm-muscle-incr',.6),
  **SIDES('upperleg-muscle-incr',.5),**SIDES('lowerleg-muscle-incr',.5)}}
GAIN={'Fat':(1.15,1.15),'Muscle':(2.9,1.25)}  # во сколько раз усилить цели MakeHuman: торс с руками, ноги
BELLY=.225  # м, насколько вперёд растёт пузо сверх целей MakeHuman
BAG={'Fat':.155,'Muscle':0.}  # м, сдвиг сумки вперёд, то же число в belly у scripts/hero_bag.gd
TUCK=.014
SLOPE=1.3  # насколько круто футболка и кофта сходятся под животом и грудью
ONE_BONE={'hero_eye','hero_lash','hero_hair','hero_shoe','hero_shoe_trim','hero_sole','hero_lace','hero_sock','hero_bag'}
LAYERS={'hero_shirt','hero_shirt_rib','hero_jacket','hero_jacket_rib','hero_zip','hero_metal','hero_metal_dark','hero_strap'}

r=Rig();base,_,F,_,G,W,_=make(r,FACE)
use=np.unique(np.concatenate([np.array(F[i]) for i in np.where((G=='body')|(G=='helper-tights'))[0]]))
body=np.unique(np.concatenate([np.array(F[i]) for i in np.where(G=='body')[0]]))
tights=np.unique(np.concatenate([np.array(F[i]) for i in np.where(G=='helper-tights')[0]]))
ix=r.idx;torso_w=sum(W[:,ix[n]] for n in('DEF-hips','DEF-spine.001','DEF-spine.002','DEF-spine.003'))

ZC=lambda y:np.interp(y,[.8,1.0,1.2,1.45],[-.005,-.005,0,-.01])
def belly(V):
    """круглое пузо: больше всего у пупка, снизу круче, чем сверху, с боков складки"""
    y,z=V[:,1],V[:,2]-ZC(V[:,1]);a=np.arctan2(V[:,0],z);v=np.maximum(1-np.abs((y-1.06)/np.where(y<1.06,.20,.32))**2.4,0)**.75
    f=((1+np.cos(a))/2)**.75;side=.035*np.exp(-((y-1.03)/.09)**2)*np.sin(a)**2
    return np.stack([np.sin(a)*(f*v*BELLY*.55+side),-.10*f*v*BELLY,f*v*BELLY*(.45+.55*np.cos(a))+side*np.cos(a)],1)*(torso_w*smooth(.80,.92,y))[:,None]
def spread(P,D,Q,sigma,k):
    """плавно переносит сдвиги D точек P на точки Q"""
    d,i=cKDTree(P).query(Q,k=k);d=d-d[:,:1]*.999;w=np.exp(-(d/sigma)**2);w/=w.sum(1,keepdims=True);return (D[i]*w[...,None]).sum(1)
def fade(Q):
    """голова, кисти и стопы остаются прежними"""
    return (1-smooth(1.46,1.55,Q[:,1]))*(1-smooth(.62,.70,np.abs(Q[:,0])))*smooth(.13,.24,Q[:,1])
def draped(P,D,slope):
    """ткань свисает с живота, а не повторяет его снизу: сетка сдвигов по высоте и углу"""
    Y=np.linspace(.82,1.46,65);TH=np.linspace(-np.pi,np.pi,73);yy,th=np.meshgrid(Y,TH,indexing='ij')
    yy,th=yy.ravel(),th.ravel();m=torso_w[tights]>.5;T=P[m]
    a=np.arctan2(T[:,0],T[:,2]-ZC(T[:,1]));rad=np.hypot(T[:,0],T[:,2]-ZC(T[:,1]))
    S=np.stack([np.sin(a)*.14,T[:,1],np.cos(a)*.14],1);Q=np.stack([np.sin(th)*.14,np.maximum(yy,.90),np.cos(th)*.14],1)
    from scipy.ndimage import gaussian_filter
    R0=spread(S,rad[:,None],Q,.02,8).reshape(65,73);out=D[m]
    rd=out[:,0]*np.sin(a)+out[:,2]*np.cos(a);Rd=np.maximum(spread(S,rd[:,None],Q,.025,12),-.02).reshape(65,73)
    def hull(R):
        R=R.copy()
        for i in range(63,-1,-1):R[i]=np.maximum(R[i],R[i+1]-slope*(Y[1]-Y[0]))
        return R
    return gaussian_filter(hull(R0+Rd)-hull(R0),(2.5,2),mode=('nearest','wrap'))
def on_grid(E,Q):
    from scipy.ndimage import map_coordinates
    a=np.arctan2(Q[:,0],Q[:,2]-ZC(Q[:,1]));v=map_coordinates(E,[np.clip((Q[:,1]-.82)/.01,0,64),(a+np.pi)/(2*np.pi)*72],order=1,mode='nearest')
    return np.stack([np.sin(a)*v,0*v,np.cos(a)*v],1)

moves={};hang={}
for name,add in SHAPES.items():
    new,*_=make(r,{**FACE,**add});moves[name]=(new-base)*np.interp(base[:,1],[.75,.95],GAIN[name][::-1])[:,None]+(belly(base) if name=='Fat' else 0)
    hang[name]=draped(base[tights],moves[name][tights],SLOPE)
    d=np.linalg.norm(moves[name][use],axis=1);print(name,'наибольший сдвиг тела %.3f м'%d.max())
def shift(name,mat,Q,w):
    D=moves[name]
    if mat=='hero_skin':
        d=spread(base[body],D[body],Q,.006,6);k=smooth(1.30,1.35,Q[:,1])[:,None]  # грудь под футболкой не должна её проткнуть
        d=d*(1-k)+.85*spread(base[tights],D[tights],Q,.028,24)*k
    else:
        d=spread(base[tights],D[tights],Q,.028,24)
        if mat in LAYERS:
            arm=sum(w[:,ix['DEF-%s.%s'%(n,s)]] for n in('upper_arm','forearm','hand') for s in'LR')
            k=(smooth(1.40,1.28,Q[:,1])*(1-smooth(.02,.30,arm))*1.)[:,None];d=d*(1-k)+on_grid(hang[name],Q)*k
    d=d*fade(Q)[:,None]
    if mat in('hero_shorts','hero_skin'):  # ноги не заходят друг в друга
        low=Q[:,1]<.84;s=np.sign(Q[:,0]);x=Q[:,0]*s;nx=x+d[:,0]*s;lim=np.minimum(x,.006);d[low,0]=((np.maximum(nx,lim)-x)*s)[low]
    if mat in('hero_strap','hero_metal_dark'):return lay(Q,d,w[:,-1:],w*(np.arange(w.shape[1])<w.shape[1]-1),name)
    if mat=='hero_shirt':  # край футболки под кофтой уходит глубже, чтобы не вылезать на бегу
        op=np.interp(Q[:,1],[.85,1.0,1.2,1.38,1.47,1.52],[.088,.084,.078,.072,.068,.068]);n=Q*[1,0,1]-np.stack([0*op,0*op,ZC(Q[:,1])],1);n/=np.linalg.norm(n,axis=1,keepdims=True)
        d=d-n*(TUCK*smooth(0,.03,np.abs(Q[:,0])-op)*smooth(1.47,1.40,Q[:,1]))[:,None]
    if mat=='hero_shorts':  # пояс прячется под футболку
        n=Q*[1,0,1];n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;d=d-n*(.03*smooth(.86,.95,Q[:,1]))[:,None]
    return d*(1-w[:,-1:])  # то, что висит на кости сумки, двигает сама кость

def front_z(S,P):
    F=S[S[:,2]>-.02];d,i=cKDTree(F[:,:2]).query(P[:,:2],k=5);g=np.exp(-(d/.012)**2)+1e-9;return np.where(d[:,0]<.04,(F[i][...,2]*g).sum(1)/g.sum(1),-1)
def lay(Q,d,wb,w,name):
    """ремень лежит на футболке и почти не расходится в стороны, а его конец едет вместе с сумкой"""
    bag=np.array([0,0,BAG[name]]);X=Q+d;low=(smooth(1.42,1.34,Q[:,1])*(Q[:,2]>-.03))[:,None]
    if name=='Fat':  # ищет на футболке место, которое вместе с пузом приедет под ремень
        goal=Q[:,0]+d[:,0]*np.where(Q[:,0]>0,np.maximum(smooth(1.03,1.16,Q[:,1]),.3),.3);m=Q.copy();up=Q[:,2]-front_z(shirt[None],Q)
        for _ in range(12):
            m[:,0]-=.7*(m[:,0]+shift(name,'hero_zip',m,w)[:,0]-goal);z=front_z(shirt[None],m);m[:,2]=np.where(z>-1,z+up,m[:,2])
        X=X*(1-low)+(m+shift(name,'hero_zip',m,w)+np.stack([0*up,0*up,.013*np.where(Q[:,0]>0,smooth(1.14,1.08,Q[:,1]),1)],1))*low
    X=X*(1-wb)+(Q+bag)*wb
    if name=='Fat':X[:,2]+=.07*(wb*(1-wb))[:,0]  # на бегу пузо провисает к сумке
    X[:,2]=np.where(low[:,0]>.5,np.maximum(X[:,2],front_z(shirt[name],X)+.006),X[:,2]);return X-Q-wb*bag
shirt={}
j,b=load_glb(PATH);out=bytearray();views=[];mesh=j['meshes'][0]
old=[p for m in j['meshes'] for p in m['primitives']];drop=set()
for p in old:
    for t in p.pop('targets',[]):drop|=set(t.values())
keep=[i for i in range(len(j['accessors'])) if i not in drop];remap={i:n for n,i in enumerate(keep)}
def view(raw,target=None):
    while len(out)%4:out.append(0)
    views.append({'buffer':0,'byteOffset':len(out),'byteLength':len(raw),**({'target':target} if target else {})});out.extend(raw);return len(views)-1
accs=[]
for i in keep:
    a=dict(j['accessors'][i]);v=j['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.pop('byteOffset',0);size=a['count']*NC[a['type']]*np.dtype(CT[a['componentType']]).itemsize
    a['bufferView']=view(b[o:o+size],v.get('target'));accs.append(a)
for p in old:
    p['attributes']={k:remap[i] for k,i in p['attributes'].items()};p['indices']=remap[p['indices']]
for a in j['animations']:
    for s in a['samplers']:s['input'],s['output']=remap[s['input']],remap[s['output']]
j['skins'][0]['inverseBindMatrices']=remap[j['skins'][0]['inverseBindMatrices']]
def read(i):
    a=accs[i];v=views[a['bufferView']];return np.frombuffer(bytes(out[v['byteOffset']:v['byteOffset']+v['byteLength']]),CT[a['componentType']]).reshape(a['count'],-1)
def put(a):
    a=a.astype('<f4');accs.append({'bufferView':view(a.tobytes(),34962),'componentType':5126,'count':len(a),'type':'VEC3','min':a.min(0).tolist(),'max':a.max(0).tolist()});return len(accs)-1
p=next(p for p in old if j['materials'][p['material']]['name']=='hero_shirt');V=read(p['attributes']['POSITION']).astype(float);t=read(p['indices']).reshape(-1,3).astype(int)
shirt[None]=V
for name in SHAPES:
    X=V+shift(name,'hero_shirt',V,np.zeros((len(V),len(r.names)+1)));shirt[name]=X
a=p['attributes'];shirt['w']=np.zeros((len(V),len(r.names)+1));np.add.at(shirt['w'],(np.arange(len(V))[:,None],read(a['JOINTS_0'])),read(a['WEIGHTS_0']))
def raw(x,ct):accs.append({'bufferView':view(x.tobytes(),34962),'componentType':ct,'count':len(x),'type':'VEC4'});return len(accs)-1
soft=[];hard=[];front={n:[] for n in SHAPES}
for p in old:
    mat=j['materials'][p['material']]['name']
    if mat in ONE_BONE:hard.append(p);continue
    at=p['attributes'];V=read(at['POSITION']).astype(float);N0=read(at['NORMAL']).astype(float);t=read(p['indices']).reshape(-1,3).astype(int)
    J,ww=read(at['JOINTS_0']),read(at['WEIGHTS_0']);w=np.zeros((len(V),len(j['skins'][0]['joints'])));np.add.at(w,(np.arange(len(V))[:,None],J),ww)
    _,weld=np.unique(np.round(V,6),axis=0,return_inverse=True);weld=weld.reshape(-1);first=np.zeros(weld.max()+1,int);first[weld]=np.arange(len(V));tw=weld[t]
    N=lambda X:normals(X[first],tw)[weld]
    n0=N(V);p['targets']=[]
    for name in SHAPES:
        d=shift(name,mat,V,w);n=N0+(N(V+d)-n0);n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-12
        p['targets'].append({'POSITION':put(d),'NORMAL':put(n-N0)})
        if mat in('hero_shirt','hero_jacket','hero_zip'):
            m=(np.abs(V[:,0])<.11)&(V[:,1]>.84)&(V[:,1]<1.04)&(V[:,2]>0);front[name].append(np.stack([V[m,2],d[m,2]],1))
    if mat in('hero_strap','hero_metal_dark'):  # гнётся вместе с тем местом футболки, на котором лежит при большом пузе
        wb=w[:,-1:];_,i=cKDTree(shirt['Fat']).query(V+shift('Fat',mat,V,w),k=4);nw=shirt['w'][i].mean(1)*(1-wb);nw[:,-1:]+=wb
        o=np.argsort(-nw,axis=1)[:,:4];x=np.take_along_axis(nw,o,1);x/=x.sum(1,keepdims=True)
        at['JOINTS_0']=raw(o.astype('u1'),5121);at['WEIGHTS_0']=raw(x.astype('<f4'),5126)
    soft.append(p)
mesh['primitives']=soft;mesh['name']='Hero';mesh['weights']=[0]*len(SHAPES);mesh['extras']={'targetNames':list(SHAPES)}
# всё неизменное лежит отдельной сеткой: видеокарта не пересчитывает его вместе с животом
node=next(n for n in j['nodes'] if n.get('mesh')==0)
if len(j['meshes'])<2:
    j['meshes'].append({});j['nodes'].append({'name':'HeroFixed','mesh':1,'skin':0});next(n for n in j['nodes'] if n['name']=='Rig')['children'].append(len(j['nodes'])-1)
j['meshes'][1]={'name':'HeroFixed','primitives':hard}
j['accessors'],j['bufferViews']=accs,views
while len(out)%4:out.append(0)
j['buffers']=[{'byteLength':len(out)}]
js=json.dumps(j,separators=(',',':'),ensure_ascii=False).encode();js+=b' '*(-len(js)%4)
open(PATH,'wb').write(struct.pack('<III',0x46546C67,2,28+len(js)+len(out))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(out),0x004E4942)+bytes(out))
print('%.1f МБ'%((28+len(js)+len(out))/1e6))
for name,f in front.items():
    f=np.concatenate(f);print(name,'сумка вперёд на %.3f м'%((f[:,0]+f[:,1]).max()-f[:,0].max()))
