from face import *;from anim import *;from mesh import *;import cloth,sys
r=Rig();an=Anim(r);o,T,F,FT,G,W,_=make(r,FACE)
def grab(g):
    i=np.where(G==g)[0];Q=np.array([F[k] for k in i]);return Q
bodyQ=grab('body');bt=tri(bodyQ)
tQ=grab('helper-tights')
q,tv,tw=compact(tQ,o,W.astype(float))
q,tv,tw=subdiv(q,tv,tw);print(len(tv))
t=tri(q);N=normals(relax(t,tv,6),t)
ix=r.idx
arm=sum(tw[:,ix['DEF-%s.%s'%(n,s)]] for n in('upper_arm','forearm','hand') for s in'LR')
# поза симуляции: Idle с чуть отведёнными руками
Midle=an.pose('Idle_Loop',0)
def simpose(k=.82):
    j=r.j;N_=j['nodes'];a=an;M=an.pose('Idle_Loop',0);tr={}
    for i,n in enumerate(N_):tr[i]=[np.array(n.get('translation',[0,0,0]),float),np.array(n.get('rotation',[0,0,0,1]),float),n.get('scale',[1,1,1])]
    for n,p,ti,out in an.cache['Idle_Loop']:
        v=out[0].astype(float);nm=N_[n]['name'];kk=k if ('upper_arm' in nm or 'shoulder' in nm) else (.6 if 'forearm' in nm or 'thigh' in nm or 'shin' in nm else 1)
        if p=='rotation':
            b=tr[n][1];v=-v if v@b<0 else v;v=b*(1-kk)+v*kk;tr[n][1]=v/np.linalg.norm(v)
        elif p=='translation':tr[n][0]=v
    return an.solve(tr)
MS=simpose()
np.save('simpose.npy',MS);bodyP=skin(o,W,MS)
from scipy.spatial import ConvexHull
from scipy.ndimage import gaussian_filter,map_coordinates
q,tv,tw=subdiv(q,tv,tw);t=tri(q);N=normals(relax(t,tv,12),t)
arm=sum(tw[:,ix['DEF-%s.%s'%(n,s)]] for n in('upper_arm','forearm','hand') for s in'LR')
x,y,z=tv.T;ax=np.abs(x)
# сглаженная выпуклая оболочка торса: ткань висит, а не облегает
YY=np.linspace(.80,1.46,67);TH=np.linspace(-np.pi,np.pi,181)
core=(arm<.25)&(ax<.20)
ZC=np.interp(y,[.8,1.0,1.2,1.45],[-.005,-.005,0,-.01])
def hullgrid(extra=None):
    Rg=np.zeros((len(YY),len(TH)))
    for i,yy in enumerate(YY):
        m=core&(np.abs(y-max(yy,.86))<.012);p=np.stack([x[m],z[m]-np.interp(yy,[.8,1.0,1.2,1.45],[-.005,-.005,0,-.01])],1)
        h=ConvexHull(p);eq=h.equations
        d=np.stack([np.sin(TH),np.cos(TH)],1);den=d@eq[:,:2].T;rr=np.where(den>1e-6,-eq[:,2]/np.where(den>1e-6,den,1),9);Rg[i]=rr.min(1)
    return gaussian_filter(Rg,(1.5,3),mode=('nearest','wrap'))
HG=hullgrid()
def drape(slope):
    D=HG.copy()
    for i in range(len(YY)-2,-1,-1):D[i]=np.maximum(D[i],D[i+1]-slope*(YY[1]-YY[0]))
    return gaussian_filter(D,(2,3),mode=('nearest','wrap'))
def hang(D,off):
    """позиции торса по оболочке D + отступ off(y)"""
    th=np.arctan2(x,z-ZC);R_=map_coordinates(D,[np.clip((y-YY[0])/(YY[1]-YY[0]),0,len(YY)-1),(th+np.pi)/(2*np.pi)*180],order=1)+off
    return np.stack([np.sin(th)*R_,y,np.cos(th)*R_+ZC],1)
def piece(f,V,smooth_w=0):
    a=clip(t,f,V,tw,tv)
    w=a[2]
    M=lap(a[0],len(a[1]))
    for _ in range(smooth_w):w=.5*w+.5*(M@w)
    kt=(smooth(1.05,1.15,a[3][:,1])*smooth(1.46,1.40,a[3][:,1])*(np.abs(a[3][:,0])<.19))[:,None]*.5*(a[3][:,1].max()>1.2);P_=a[1]
    for _ in range(40):P_=P_+kt*(M@P_-P_)
    a=(a[0],P_)+a[2:]
    d=np.minimum(*[np.linalg.norm(a[3]-(r.pos('DEF-upper_arm.'+c)+[0,.0,0]),axis=1) for c in'LR']);k=(smooth(.17,.09,d)*.9)[:,None]
    if a[3][:,1].max()>1.2:
        for _ in range(170):w=w+k*(M@w-w)
    return (a[0],a[1],w/w.sum(1,keepdims=True),a[3])
res={}
tk=(smooth(1.36,1.24,y)*(1-smooth(.05,.35,arm))*smooth(.24,.19,ax))[:,None]
# торс без паха: ниже 0.93 м трубка достраивается рядами
full=(t,tv,tw,N,x,y,z,ax,arm,ZC,tk)
def tube(y0=.93,y1=.845,n=17):
    global t,tv,tw,N,x,y,z,ax,arm,ZC,tk
    t,tv,tw,N=clip(t,tv[:,1]-y0,tv,tw,N)
    L=[l for l in border(t) if abs(tv[l,1].mean()-y0)<.01];l=max(L,key=len);l=l[:-1] if l[0]==l[-1] else l
    print('bottom',len(l),[len(k) for k in L]);V0,W0=full[1],full[2];tr=cKDTree(V0);rows=[l];m=len(l);NV=[tv];NW=[tw];NN=[N];c=len(tv);T_=[t]
    for i in range(1,n+1):
        p=tv[l].copy();p[:,1]=y0+(y1-y0)*i/n;_,k=tr.query(p,k=12);rows.append(np.arange(c,c+m));c+=m;NV.append(p);NW.append(W0[k].mean(1));NN.append(N[l])
        a,b=rows[-2],rows[-1];a1,b1=np.roll(a,-1),np.roll(b,-1);T_+=[np.stack([a1,a,b],1),np.stack([a1,b,b1],1)]
    t=np.concatenate(T_);tv=np.concatenate(NV);tw=np.concatenate(NW);N=np.concatenate(NN)
    M=lap(t,len(tv));k=smooth(1.0,.94,tv[:,1])[:,None]*.6
    for _ in range(40):tw=tw+k*(M@tw-tw)
    x,y,z=tv.T;ax=np.abs(x);arm=sum(tw[:,ix['DEF-%s.%s'%(n,s)]] for n in('upper_arm','forearm','hand') for s in'LR')
    ZC=np.interp(y,[.8,1.0,1.2,1.45],[-.005,-.005,0,-.01]);tk=(smooth(1.36,1.24,y)*(1-smooth(.05,.35,arm))*smooth(.24,.19,ax))[:,None]
tube()
# футболка
f=np.minimum.reduce([y-.888,.165-ax,1.53-y])
neck=np.hypot(x/.082,(y-1.545)/.105)
f=np.minimum(f,np.where(y>1.38,(neck-1)*.08,1))
ts=piece(f,(tv+N*.008)*(1-tk)+hang(drape(.12),.010+.010*smooth(1.2,.95,y))*tk,8)
# шорты
torso_=(t,tv,tw,N,x,y,z,ax,arm,ZC,tk);t,tv,tw,N,x,y,z,ax,arm,ZC,tk=full
sd=np.sign(x);cx=sd*.089
f=np.minimum.reduce([y-.60,1.005-y,.26-ax])
leg=smooth(.90,.62,y);hip=smooth(1.0,.9,y)
D=N*(.005+.010*hip)[:,None];rad=np.stack([x-cx,0*x,z],1);rad/=np.linalg.norm(rad,axis=1,keepdims=True)+1e-9
D+=rad*(.030*leg)[:,None]
sh=piece(f,tv+D,10)
v=sh[1];s=np.sign(sh[3][:,0]);low=sh[3][:,1]<.825;v[low,0]=s[low]*np.maximum(v[low,0]*s[low],.005)
# кофта
t,tv,tw,N,x,y,z,ax,arm,ZC,tk=torso_
fx=np.interp(y,[.85,1.0,1.2,1.38,1.47,1.52],[.088,.084,.078,.072,.068,.068]);front=(z>ZC)&(N[:,2]>-.3)
f=np.minimum.reduce([y-.858,.745-ax,1.515-y]);f=np.minimum(f,np.where(front&(ax<.16),ax-fx,1))
oa=.013+.012*smooth(.27,.42,ax)-.014*smooth(.66,.70,ax)
ja=piece(f,(tv+N*oa[:,None])*(1-tk)+hang(drape(.10),.028+.012*smooth(1.2,1.0,y)-.007*smooth(.915,.885,y))*tk,10)
print('ts',len(ts[1]),'sh',len(sh[1]),'ja',len(ja[1]))
def tidy(a,P):
    """ровные края: сглаживание вдоль контура"""
    for l in border(a[0]):
        if len(l)<8:continue
        p=P[l].copy()
        for _ in range(25):p=p+.5*((np.roll(p,1,0)+np.roll(p,-1,0))/2-p)
        P[l]=p
    return P
def run(name,a,pin,col,**k):
    P0=skin(a[1],a[2],MS)
    if name!='sh':
        M=lap(a[0],len(P0));d=np.minimum(*[np.linalg.norm(a[3]-(r.pos('DEF-upper_arm.'+c)+[0,.01,0]),axis=1) for c in'LR']);kk=(smooth(.15,.08,d)*.6)[:,None]
        for _ in range(6):P0=P0+kk*(M@P0-P0)
        n_=normals(P0,a[0]);P0=P0+n_*(kk/.6*.003)
    P0=push(P0,a[0],col,.005 if name=='ja' else .0045);P0=relax(a[0],P0,5,.5)
    P=cloth.sim(P0,a[0],pin,col,**k);P=relax(a[0],P,3,.5);P=push(P,a[0],col,.004,4);P=tidy(a,relax(a[0],P,1,.4))
    print(name,'move',np.abs(P-P0).max());return P
def push(P,t_,cols,d,it=8):
    """выталкивает ткань из тел: не ближе d к поверхности"""
    M=lap(t_,len(P));CC=[(c,normals(c,ct),cKDTree(c)) for c,ct in cols]
    for _ in range(it):
        for c,cn,tr_ in CC:
            dd,i=tr_.query(P,k=4);s_=((P[:,None]-c[i])*cn[i]).sum(2).mean(1);nd=np.where(dd[:,0]<.07,np.maximum(d-s_,0),0);nd=np.maximum(nd,.8*(M@nd));P=P+cn[i].mean(1)*nd[:,None]
    return P
# плечо тела сглажено: это форма под тканью, в игре её не видно
bq=bt;bM=lap(bq,len(bodyP));d=np.minimum(*[np.linalg.norm(o-(r.pos('DEF-upper_arm.'+c)+[0,.01,0]),axis=1) for c in'LR']);kk=(smooth(.17,.09,d)*.6)[:,None]
bW=W.astype(float).copy()
for _ in range(30):bW=bW+kk*1.4*(bM@bW-bW)
bP=skin(o,bW,MS)
for _ in range(22):bP=bP+kk*(bM@bP-bP)
bP-=normals(bP,bq)*(kk/.6*.010)
bcol=(bP,bt);bc2=bcol
v=sh[1];pin=smooth(.955,.97,v[:,1])
Ps=run('sh',sh,pin,[bcol],grow=.05,bend=1.)
v=ts[1];pin=np.clip(smooth(1.40,1.44,v[:,1]),0,1)
Pt=run('ts',ts,pin,[bc2,(Ps,sh[0])],grow=.03)
v=ja[1]
top=smooth(1.47,1.50,v[:,1])*(np.abs(v[:,0])<.14);cuff=smooth(.683,.69,np.abs(v[:,0]));hem=.9*smooth(.905,.895,v[:,1])
pin=np.maximum.reduce([top,cuff,hem])
Pj=run('ja',ja,pin,[bc2,(Ps,sh[0]),(Pt,ts[0])],grow=.065,bend=.5,frames=42)
for n,a,P in(('ts',ts,Pt),('sh',sh,Ps),('ja',ja,Pj)):
    R=unskin(P,a[2],MS);np.savez(n+'.npz',t=a[0],V0=a[1],W=a[2],P=P,R=R,O=a[3]);res[n]=(a[0],R,a[2],P)
