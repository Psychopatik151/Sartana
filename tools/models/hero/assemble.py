import sys;from parts import *;from anim import *;import tex,hair,os
from tex import mask
OUT='hero/';os.makedirs(OUT,exist_ok=True)
r=Rig();an=Anim(r);o,T,F,FT,G,W,_=make(r,FACE);W=W.astype(float);NB=len(r.names);ix=r.idx
S={}  # материал -> список (t,V,W,uv)
def add(m,t,V,w,uv=None):S.setdefault(m,[]).append((t,V,w,np.zeros((len(V),2)) if uv is None else uv))
def onehot(n,k):w=np.zeros((n,NB+1));w[:,k]=1;return w
def pad(w):return np.concatenate([w,np.zeros((len(w),NB+1-w.shape[1]))],1)
# ---------- кожа
def hairline(v):
    """>0 там, где растут волосы"""
    a=np.degrees(np.abs(np.arctan2(v[:,0],v[:,2]+.01)));return v[:,1]-np.interp(a,[0,20,38,50,62,80,95,120,150,180],[1.766,1.768,1.764,1.742,1.705,1.672,1.690,1.660,1.625,1.612])
lips,sc,lid=[mask(n,F,len(o)) for n in('lips','scalp','eyelids')]
b=np.where(G=='body')[0];Q=np.array([F[i] for i in b]);QT=np.array([FT[i] for i in b]);ce=o[Q].mean(1)
at=np.concatenate([W,np.stack([lips,sc,lid],1)],1)
hm=(ce[:,1]>1.40)&((np.hypot(ce[:,0]/.100,(ce[:,1]-1.545)/.135)<1)&(ce[:,2]>-.06)|(ce[:,1]>1.53)|(np.hypot(ce[:,0]/.085,(ce[:,1]-1.545)/.09)<1));qh,vh,wh=compact(Q[hm],o,at);qh,vh,wh=subdiv(qh,vh,wh);th=tri(qh)
al=np.arctan2(vh[:,0],vh[:,2]+.01)
def uofa(a):
    u=.5+.5*np.sign(a)*(np.minimum(np.abs(a)/np.pi,1))**.7;return u+np.maximum(np.abs(a)-np.pi,0)*.12*np.sign(a)
tc=al[th].copy();mx=(tc.max(1)-tc.min(1))>np.pi;tc[mx]=np.where(tc[mx]<0,tc[mx]+2*np.pi,tc[mx])
uvc=np.stack([uofa(tc),.25+.75*np.clip((vh[th][:,:,1]-1.40)/.44,0,1)],-1).reshape(-1,2)
uq,iv=np.unique(np.concatenate([th.reshape(-1,1),np.round(uvc,5)],1),axis=0,return_inverse=True);iv=iv.reshape(-1);vi=uq[:,0].astype(int)
Nh=normals(vh,th);sk=[(iv.reshape(-1,3),vh[vi],wh[vi],uq[:,1:],Nh[vi])]
bm=(np.abs(ce[:,0])>.69)|((ce[:,1]<.70)&(ce[:,1]>.125));tb=np.concatenate([Q[bm][:,[0,1,2]],Q[bm][:,[0,2,3]]]);tu=np.concatenate([QT[bm][:,[0,1,2]],QT[bm][:,[0,2,3]]])
uq,iv=np.unique(np.stack([tb.ravel(),tu.ravel()],1),axis=0,return_inverse=True);iv=iv.reshape(-1);Nb=normals(o,tri(Q));sk.append((iv.reshape(-1,3),o[uq[:,0]],at[uq[:,0]],T[uq[:,1]]*.245,Nb[uq[:,0]]))
hd_=ix['DEF-head'];n0=len(sk[0][1]);st=np.concatenate([sk[0][0],sk[1][0]+n0]);sv,sa,su,sn=[np.concatenate([a[k] for a in sk]) for k in(1,2,3,4)]
if 'tex' in sys.argv or not os.path.exists(OUT+'hero_skin.png'):tex.skin_tex(sv,st,su,sn,sa[:,-3],np.where(sa[:,hd_]>.5,np.clip(hairline(sv)/.012+.5,0,1)*(sa[:,-2]>.01),0),sa[:,-1],sa[:,:NB],r,OUT+'hero_skin.png')
S['skin']=[(st,sv,pad(sa[:,:NB]),su,sn)]
# ---------- глаза, ресницы, волосы
hd=ix['DEF-head']
for sd in'lr':
    k=np.unique(np.concatenate([F[i] for i in np.where(G=='helper-%s-eye'%sd)[0]]));c=(o[k].min(0)+o[k].max(0))/2;R=.0158;c[2]=o[k].max(0)[2]-R
    a,bb=np.meshgrid(np.linspace(0,np.pi*.55,13),np.linspace(0,2*np.pi,25),indexing='ij');d=np.stack([np.sin(a)*np.cos(bb),np.sin(a)*np.sin(bb),np.cos(a)],-1).reshape(-1,3)
    i=np.arange(13*25).reshape(13,25);A,B,C_,D=i[:-1,:-1].ravel(),i[1:,:-1].ravel(),i[1:,1:].ravel(),i[:-1,1:].ravel();t=np.concatenate([np.stack([A,B,C_],1),np.stack([A,C_,D],1)])
    toe=.02*(1 if sd=='r' else -1);uv=d[:,:2]*.5+.5;uv[:,0]-=toe;add('eye',t,c+d*R,onehot(len(d),hd),uv)
    ql=np.array([F[i] for i in np.where(G=='helper-%s-eyelashes-2'%sd)[0]]);q,v=compact(ql,o);add('lash',tri(q),v,onehot(len(v),hd))
hv=sv[:n0];hmask=(sa[:n0,hd]>.9)
hV,hT,hU,H=hair.build(hv[hmask],None);hU=hU*[1,1];add('hair',hT,hV,onehot(len(hV),hd),np.stack([hU[:,0]*.9,hU[:,1]],1))
# подложка под волосами
capf=clip(th,np.where(wh[:,-2]>.05,hairline(vh)-.004,-.01),vh+Nh*.0035,al[:,None]);add('hair',capf[0],capf[1],onehot(len(capf[1]),hd),np.stack([capf[2][:,0]*1.5,np.full(len(capf[1]),.08)],1))
# ---------- одежда
L=lambda n:np.load(n+'.npz')
MS_=None
def fixw(z,hemfix=False):
    """веса торса по высоте точки: слои одежды гнутся одинаково и не протыкают друг друга"""
    global MS_
    if MS_ is None:MS_=np.load('simpose.npy')
    t,P,w,O=z['t'],z['P'].copy(),z['W'].copy(),z['O']
    if hemfix:
        big=max(border(t),key=len);l=big[:-1] if big[0]==big[-1] else big;p=P[l].copy()
        for _ in range(50):p=p+.5*((np.roll(p,1,0)+np.roll(p,-1,0))/2-p)
        P[l]=p;kp=np.zeros(len(P));kp[l]=1;P=relax(t,P,8,.4,keep=np.maximum(kp,smooth(.97,1.0,O[:,1])*(1-.35*kp)));dl=cKDTree(P[l]).query(P)[0];P=relax(t,P,6,.5,keep=np.maximum(kp,smooth(.015,.03,dl)))
    ch=[ix[n] for n in('DEF-hips','DEF-spine.001','DEF-spine.002','DEF-spine.003')];R=z['R']
    for _ in range(3):
        y=R[:,1];tot=w[:,ch].sum(1);q=.065;e=[smooth(a-q,a+q,y) for a in(1.03,1.16,1.30)];w[:,ch]=np.stack([1-e[0],e[0]-e[1],e[1]-e[2],e[2]],1)*tot[:,None];R=unskin(P,w,MS_)
    return t,R,w,O
def cyl(O,R):
    """развёртка ткани в метрах: рукава и торс цилиндрами"""
    a=np.abs(O[:,0])>.21;u=np.where(a,np.arctan2(O[:,1]-1.44,O[:,2]+.065)*.065,np.arctan2(O[:,0],O[:,2])*.15);v=np.where(a,O[:,0],O[:,1]);return np.stack([u,v],1)
def roll(t,V,w,uv,N,loops,thk=.003,wd=.012):
    """толщина края: кромка загибается внутрь"""
    T_,V_,W_,U_=[t],[V],[w],[uv];n=len(V)
    M=lap(t,len(V));X=V.copy()
    for l in loops:
        cl=l[0]==l[-1];k=l[:-1] if cl else l;m=len(k)
        nb=relax(t,V,10)[k]-V[k];T=unit(np.roll(V[k],-1,0)-np.roll(V[k],1,0));nb=unit(nb-(nb*T).sum(1)[:,None]*T);nb=unit(smoothline(nb,6,cl));nn=unit(smoothline(N[k],3,cl))
        rows=[V[k],V[k]-nb*thk*.5-nn*thk*.5,V[k]-nn*thk,V[k]+nb*wd-nn*thk*1.05]
        base=[k];
        for x in rows[1:]:base.append(np.arange(n,n+m));V_.append(x);W_.append(w[k]);U_.append(uv[k]);n+=m
        for a,c in zip(base[:-1],base[1:]):
            i=np.arange(m if cl else m-1);j=(i+1)%m;T_+=[np.stack([a[j],a[i],c[i]],1),np.stack([a[j],c[i],c[j]],1)]
    return np.concatenate(T_),np.concatenate(V_),np.concatenate(W_),np.concatenate(U_)
# футболка: только видимая часть под расстёгнутой кофтой
z=L('ts');t,V,w,O=fixw(z);shirt=(t,V,w);N=normals(V,t);uv=cyl(O,V)
f=np.where((O[:,2]>-.01)|(O[:,1]>1.47),.155-np.abs(O[:,0]),-1);f=np.where((O[:,1]>1.46),.12-np.abs(O[:,0]),f)
zf=np.interp(O[:,1],[.8,1.2,1.45,1.55],[0,0,-.02,-.12]);f=np.minimum.reduce([np.interp(O[:,1],[.85,1.0,1.2,1.38,1.47,1.52],[.128,.124,.110,.102,.100,.11])-np.abs(O[:,0]),(O[:,2]-zf)*1.,np.ones(len(O))])
op=np.interp(O[:,1],[.85,1.0,1.2,1.38,1.47,1.52],[.088,.084,.078,.072,.068,.068]);V=V-relax(t,N,20)*(.009*smooth(-.002,.018,np.abs(O[:,0])-op)*smooth(1.47,1.43,O[:,1]))[:,None];shirt=(t,V,w)
t2,V2,w2,uv2,N2,O2=clip(t,f,V,w,uv,N,O)
lo=[l for l in border(t2) if len(l)>10]
def seg_of(l,cond):
    """части контура, где cond верно"""
    c=cond[l];
    if c.all():return [l if l[0]==l[-1] else np.append(l,l[0])]
    l=l[:-1] if l[0]==l[-1] else l;c=cond[l];s=np.nonzero(~c)[0][0];l=np.roll(l,-s);c=np.roll(c,-s);out=[];cur=[]
    for a,b_ in zip(l,c):
        if b_:cur.append(a)
        elif cur:out.append(np.array(cur));cur=[]
    if cur:out.append(np.array(cur))
    return [x for x in out if len(x)>6]
hem=[s for l in lo for s in seg_of(l,O2[:,1]<.892)];neckl=[s for l in lo for s in seg_of(l,(np.hypot(O2[:,0]/.082,(O2[:,1]-1.545)/.105)<1.04))]
add('shirt',*[x for x in roll(t2,V2,pad(w2),uv2,N2,hem)])
for l in neckl:  # воротник-резинка
    P=smoothline(resample(V2[l],90),8);NN=near(V2,N2,P);T_,S_,U_=frames(P,NN);inn=unit(np.cross(T_,NN));c0=np.array([0,1.56,-.01]);inn*=np.sign(((c0-P)*inn).sum(1).mean())
    pr=np.array([[-.004,.0005],[-.003,.0028],[.004,.0032],[.011,.0026],[.0125,.0008],[.011,-.0012],[.0,-.0018]]);v,tt,u=tube(P,inn,unit(NN),np.broadcast_to(pr,(90,7,2)));add('shirt_rib',tt,v,pad(near(V2,w2,v)),u[:,::-1])
# шорты
z=L('sh');t,V,w,O=z['t'],z['R'],z['W'],z['O'];short=(t,V,w);N=normals(V,t);uv=np.stack([np.arctan2(O[:,0]-np.sign(O[:,0])*.089,O[:,2])*.1,O[:,1]],1)
hem=[l for l in border(t) if O[l,1].mean()<.65];a=roll(t,V,pad(w),uv,N,hem,wd=.02);add('shorts',*a)
# кофта
z=L('ja');t,V,w,O=fixw(z,True);jack=(t,V,w);N=normals(V,t);uv=cyl(O,V);lps=[l for l in border(t) if len(l)>10];print('jacket loops',[len(l) for l in lps])
rib=np.maximum(.900-O[:,1],np.abs(O[:,0])-.682)
pk=np.minimum.reduce([.999+0*O[:,0]])
T1,V1,W1,U1=roll(t,V,pad(w),uv,N,lps);Oe=near(V,O,V1,1)
ribe=near(V,rib[:,None],V1,1)[:,0];ribe[:len(V)]=rib
for m,s_ in(('jacket',-1),('jacket_rib',1)):
    tt,vv,ww,uu,oo=clip(T1,s_*ribe+1e-7,V1,W1,U1,Oe,snap=0);
    if m=='jacket_rib':
        a=np.abs(oo[:,0])>.5;uu=np.where(a[:,None],uu,uu)
    add(m,tt,vv,ww,uu)
# молния вдоль переднего края
big=max(lps,key=lambda l:np.ptp(O[l,1]));fe=seg_of(big,(np.abs(O[:,0])<.115)&(O[:,1]>.861)&(O[:,1]<1.513)&(O[:,2]>-.03));print('front edges',[(len(l),O[l,1].min(),O[l,1].max()) for l in fe])
nj=relax(t,V,10)
for l in fe:
    P=smoothline(resample(V[l],150),4);NN=unit(smoothline(near(V,N,P),6));nb=near(V,nj-V,P);T_=unit(np.gradient(P,axis=0));nb=unit(smoothline(unit(nb-(nb*T_).sum(1)[:,None]*T_),10))
    pr=np.array([[-.0035,-.0035],[-.0035,-.001],[.000,.0012],[.008,.0012],[.008,-.0035]]);v,tt,u=tube(P,nb,NN,np.broadcast_to(pr,(150,5,2)));ww=pad(near(V,w,v));add('zip',tt,v,ww,u)
    q=smoothline(resample(V[l],230),4);Nq=unit(near(P,NN,q));Bq=unit(near(P,nb,q));Tq=unit(np.gradient(q,axis=0))
    c=q-Bq*.0048;cube=np.array([[x,y_,z_] for x in(-1,1) for y_ in(-1,1) for z_ in(-1,1)])*[.0019,.0010,.0011];ct=np.array([[0,1,3],[0,3,2],[4,6,7],[4,7,5],[0,4,5],[0,5,1],[2,3,7],[2,7,6],[0,2,6],[0,6,4],[1,5,7],[1,7,3]])
    vv=(c[:,None]+Bq[:,None]*cube[None,:,:1]+Tq[:,None]*cube[None,:,1:2]+Nq[:,None]*cube[None,:,2:]).reshape(-1,3);tt=(np.arange(230)[:,None,None]*8+ct[None]).reshape(-1,3);add('metal',tt,vv,np.repeat(pad(near(V,w,q)),8,0))
# капюшон
nl=seg_of(big,O[:,1]>1.512);l=max(nl,key=len);P=smoothline(resample(V[l],81),12);
if P[0,0]>P[-1,0]:P=P[::-1]
c=np.array([0,0,-.030]);s=np.linspace(-1,1,81);g=(1-np.abs(s)**2.2);out=unit((P-c)*[1,0,1]);out=unit(smoothline(out,10))
pr=np.array([[.002,-.016],[-.004,.006],[-.005,.020],[.000,.032],[.012,.038],[.026,.034],[.038,.020],[.047,-.002],[.052,-.030],[.050,-.058],[.040,-.080],[.024,-.090],[.008,-.084],[.000,-.060],[.002,-.03]])
k=len(pr);scl=np.stack([.22+1.18*g**1.1,.30+.95*g],1);prof=pr[None]*scl[:,None];rn=np.random.default_rng(2)
v,tt,u=tube(P,out,np.broadcast_to([0,1.,0],P.shape).copy(),prof);v=v.reshape(81,k,3)
fold=.0035*np.sin(s*9+1)[:,None]*np.sin(np.linspace(0,2*np.pi,k))[None]+.003*np.sin(s*17)[:,None]*np.cos(np.linspace(0,3*np.pi,k))[None];v=v+out[:,None]*(fold*g[:,None])[...,None]
v=v.reshape(-1,3);HM=lap(tt,len(v));# не проваливаться в спину
for _ in range(6):
    dd,ii=cKDTree(V).query(v);dn=((v-V[ii])*N[ii]).sum(1);body=(np.tile(np.arange(k),81)>6);need=np.where(body&(dd<.07),np.maximum(.008-dn,0),0);need=np.maximum(need,.9*(HM@need));v=v+unit(np.stack([N[ii][:,0]*.3,np.maximum(N[ii][:,1],0),np.minimum(N[ii][:,2],-.3)],1))*need[:,None]
v=relax(tt,v,4,.5);ww=near(V,w,v,12);kk=ix['DEF-spine.003'];nw=ix['DEF-neck'];ww=ww*.6;ww[:,kk]+=.4
hoodg=(tt,v);add('jacket',tt,v,pad(ww),u)
# ---------- обувь
Qt=np.array([F[i] for i in np.where(G=='helper-tights')[0]])
for s_ in(-1,1):
    for n,(tt,v,ww) in shoe(o,Qt,W,s_).items():add({'upper':'shoe','collar':'shoe_trim','sole':'sole','lace':'lace','sock':'sock'}[n],tt,v,pad(ww),v[:,[2,1]]+v[:,[0,0]]*[0,.5])
# ---------- сумка
sv_,jv=shirt[1],jack[1];cb=np.array([.004,.935,0.]);a,bb,cc=.088,.100,.030
def fz(x,y,rx,ry):
    zz=[-1]
    for q in(sv_,jv,short[1]):
        m=(np.abs(q[:,0]-x)<rx)&(np.abs(q[:,1]-y)<ry);zz.append(q[m,2].max() if m.any() else -1)
    return max(zz)
cb[2]=fz(cb[0],cb[1],a,bb)+cc+.004;print('bag',cb);yaw=.06;Rb=Ro.from_euler('yx',[yaw,-.04]).as_matrix()
wb=onehot(1,NB)
def bagadd(m,t,v):v=v@Rb.T+cb;add(m,t,v,np.repeat(wb,len(v),0),v[:,:2])
t,v=rbox(a,bb,cc,.020);v[:,2]*=1+.12*(1-(v[:,0]/a)**2)*(1-(v[:,1]/bb)**2);bagadd('bag',t,v)
t,v=rbox(a*.86,bb*.60,.008,.007);v+=[0,-.026,cc*1.06];bagadd('bag',t,v)
def line(P,rx,ry,m):
    P=np.array(P,float);_,S_,U_=frames(P,np.broadcast_to([0,0,1.],P.shape));v,tt,_=tube(P,S_,U_,ell(len(P),8,rx,ry),caps=True);bagadd(m,tt,v)
x=np.linspace(-a*.80,a*.80,24);line(np.stack([x,0*x+.046,0*x+cc*1.09],1),.0055,.0022,'zip');line(np.stack([x,0*x+.046,0*x+cc*1.09+.0016],1),.0016,.0014,'metal')
line([[a*.66,.046,cc*1.09+.003],[a*.68,.036,cc*1.09+.006],[a*.68,.022,cc*1.09+.005]],.0032,.0012,'metal')
x=np.linspace(-a*.92,a*.92,24);line(np.stack([x,0*x+bb+.0005,0*x],1),.006,.0022,'zip')
for s_ in(-1,1):line(np.stack([np.full(12,s_*(a+.004)),bb*.80+.011*np.sin(np.linspace(0,2*np.pi,12)),.011*np.cos(np.linspace(0,2*np.pi,12))],1),.0022,.0022,'metal')
# ремень по футболке: от плеча к сумке, второй конец уходит под кофту
def front_z(x,y):
    m=sv_[:,2]>-.06;q=sv_[m];_,i=cKDTree(q[:,:2]).query(np.stack([x,y],1),k=8);return np.quantile(q[i][...,2],.8,axis=1)
NS=normals(shirt[1],shirt[0]);ends=[(np.array([s_*(a+.004),bb*.80+.012,0]))@Rb.T+cb for s_ in(-1,1)]
edge=next(V[l] for l in fe if V[l][:,0].mean()>0)
def ed(y):return edge[np.abs(edge[:,1]-y).argmin()]
for e,top in((ends[0],(-.080,1.452)),(ends[1],None)):
    if top is None:  # выходит из-под края кофты и спускается к сумке
        y0=e[1];g=ed(y0+.05);sz=lambda x,y:front_z(np.array([x]),np.array([y]))[0]
        P=smoothline(resample(np.array([e,[g[0]-.016,y0+.030,max(sz(g[0]-.016,y0+.03)+.012,g[2]-.004)],[g[0]-.013,y0+.062,sz(g[0]-.013,y0+.062)+.006],[g[0]+.012,y0+.105,sz(g[0]+.012,y0+.105)+.003],[g[0]+.030,y0+.150,sz(g[0]+.030,y0+.15)+.001]]),44),10)
    else:
        n_=70;s=np.linspace(0,1,n_);x=e[0]+(top[0]-e[0])*s;y=e[1]+(top[1]-e[1])*s;zz=front_z(x,y)+.005;zz=np.maximum(smoothline(np.stack([x,y,zz],1),20)[:,2],zz-.001)
        zz=np.maximum(zz,e[2]+(zz[-1]-e[2])*np.clip(s*3.2,0,1));zz[0]=e[2];P=smoothline(np.stack([x,y,zz],1),6)
        add_=[]
        for X,Y in((-.083,1.475),(-.085,1.492)):
            k_=np.argsort(np.hypot(sv_[:,0]-X,sv_[:,1]-Y)+(sv_[:,2]<-.07)*1)[:6];add_.append(sv_[k_].mean(0)+NS[k_].mean(0)*.005)
        P=resample(np.concatenate([P,add_]),80);P=smoothline(P,6)
    nn=unit(smoothline(unit(near(shirt[1],NS,P,12)),10)) if top else np.broadcast_to(unit(np.array([.05,.1,1.])),P.shape);T_=unit(np.gradient(P,axis=0));S_=unit(np.cross(T_,nn));U_=unit(np.cross(S_,T_));U_*=np.sign((U_*nn).sum(1))[:,None]
    pr=np.array([[-.0150,-.0010],[-.0145,.0010],[.0145,.0010],[.0150,-.0010]]);v,tt,u=tube(P,S_,U_,np.broadcast_to(pr,(len(P),4,2)));ww=pad(near(shirt[1],shirt[2],v));d=np.repeat(np.linalg.norm(P-e,axis=1),4);kb=(1-smooth(.0,.10,d))[:,None];ww=ww*(1-kb)+wb*kb;add('strap',tt,v,ww,u)
    if top:# пряжка-регулятор
        i=58;B=np.stack([S_[i],T_[i],U_[i]]);t,v=rbox(.0185,.011,.0025,.002);v=v@B+P[i]+U_[i]*.0015;add('metal_dark',t,v,np.repeat(ww[[i*4]],len(v),0))
# ---------- сборка и проверка направления граней
RS={}
for m,Ls in S.items():
    n=0;X=[[],[],[],[],[]]
    for p in Ls:
        t_,v_,w_,u_=p[:4];nn=p[4] if len(p)>4 else normals(v_,t_)
        for a_,b_ in zip(X,(t_+n,v_,w_,u_,nn)):a_.append(b_)
        n+=len(v_)
    RS[m]=[np.concatenate(a_) for a_ in X]
import pickle;pickle.dump(RS,open('parts.pkl','wb'));bagpivot=cb+[0,bb*.8,0];np.save('bag.npy',bagpivot)
print({m:(len(a[1]),len(a[0])) for m,a in RS.items()},'tris',sum(len(a[0]) for a in RS.values()))
