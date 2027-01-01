"""Тело MakeHuman (CC0), подогнанное под скелет манекена в позе покоя."""
from common import *
def frame(d,u):
    d=d/np.linalg.norm(d);z=np.cross(d,u);z/=np.linalg.norm(z);return np.stack([np.cross(z,d),d,z],1)
def rotmin(a,b):
    a=a/np.linalg.norm(a);b=b/np.linalg.norm(b);v=np.cross(a,b);c=a@b
    K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]);return np.eye(3)+K+K@K/(1+c)
def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
S=0.103
def make(rig,face_targets):
    V,T,F,FT,G=load_base()
    u='macrodetails/universal-male-young-averagemuscle-averageweight';mn='macrodetails/universal-male-young-averagemuscle-minweight'
    target(V,'macrodetails/caucasian-male-young',1);target(V,u,.6);target(V,mn,.4)
    target(V,'macrodetails/proportions/male-young-averagemuscle-averageweight-idealproportions',.5)
    for n,w in face_targets.items():
        for m in ([n] if '#' not in n else [n.replace('#','l'),n.replace('#','r')]):target(V,m,w)
    J,B=mh_joints(V)
    wj=json.load(open(MH+'rigs/default_weights.mhw'))['weights']
    R=rig;P=R.pos;nb=len(R.names)
    hd=1.07*S/0.103*0.103
    xf=[];W_to=[]  # (A,o,O) per mh bone: x-> O + A(x-o)
    bones=list(wj);Wm=np.zeros((len(V),len(bones)),np.float32)
    for k,b in enumerate(bones):
        for i,w in wj[b]:Wm[int(i),k]+=w
    # хелперы без весов берут веса ближайшей точки тела
    from scipy.spatial import cKDTree
    s=Wm.sum(1);ok=s>1e-4;q=cKDTree(V[ok]);_,ii=q.query(V[~ok],k=4);Wm[~ok]=Wm[ok][ii].mean(1);Wm/=Wm.sum(1,keepdims=True)
    # торс: кусочно по высоте
    ys=[-9,.486,J['upperarm01.L'][0][1],J['neck01'][0][1],J['head'][0][1]]
    yt=[0.932-(.486+9)*S,.932,1.441,1.488,1.604]
    zs=[.123,J['upperarm01.L'][0][2],J['neck01'][0][2],J['head'][0][2]];zt=[.001,-.052,-.018,.005]
    def torso(p):
        o=p*S;o[:,1]=np.interp(p[:,1],ys,yt);o[:,1]+=np.maximum(p[:,1]-ys[-1],0)*S
        zc=np.interp(p[:,1],ys[1:],zs);o[:,2]=(p[:,2]-zc)*S+np.interp(p[:,1],ys[1:],zt);return o
    res={};tgt={}
    X=V
    out=np.zeros_like(V)
    def seg(h,t,Hh,Tt,A0,cs,M=None):
        d=t-h;D=Tt-Hh;M=rotmin(A0@d,D)@A0 if M is None else M
        n=D/np.linalg.norm(D);k=np.linalg.norm(D)/np.linalg.norm(d)
        L=cs*np.eye(3)+(k-cs)*np.outer(n,n);return lambda p:Hh+(p-h)@(L@M).T
    lim={}
    for sd in 'LR':
        u1,u2=J['upperarm01.'+sd][0],J['lowerarm01.'+sd][0];w1=J['wrist.'+sd][0]
        U,Fo,Ha=P('DEF-upper_arm.'+sd),P('DEF-forearm.'+sd),P('DEF-hand.'+sd)
        Ru=rotmin(u2-u1,Fo-U);ua=seg(u1,u2,U,Fo,np.eye(3),S)
        # кисть: рамка по костяшкам
        kn=[J['finger%d-1.%s'%(i,sd)][0] for i in(2,3,4,5)];KN=[P('DEF-f_%s.01.%s'%(n,sd)) for n in('index','middle','ring','pinky')]
        fh=frame(kn[1]-w1,kn[0]-kn[3]);FH=frame(KN[1]-Ha,KN[0]-KN[3]);Rh=FH@fh.T
        hs=S*1.02
        hand=seg(w1,kn[1],Ha,KN[1],None,hs,Rh)
        R1=rotmin(Ru@(w1-u2),Ha-Fo)@Ru
        from scipy.spatial.transform import Rotation as Ro
        tw=Ro.from_matrix(Rh@R1.T).as_rotvec();print(sd,'forearm twist',np.degrees(tw))
        ax=(Ha-Fo)/np.linalg.norm(Ha-Fo);ang=tw@ax
        f1=seg(u2,w1,Fo,Ha,None,S,Ro.from_rotvec(ax*ang*.3).as_matrix()@R1)
        f2=seg(u2,w1,Fo,Ha,None,S,Ro.from_rotvec(ax*ang*.75).as_matrix()@R1)
        lim.update({'upperarm01.'+sd:ua,'upperarm02.'+sd:ua,'lowerarm01.'+sd:f1,'lowerarm02.'+sd:f2,'wrist.'+sd:hand})
        for i in range(1,5):lim['metacarpal%d.%s'%(i,sd)]=hand
        for i,n in((1,'thumb'),(2,'f_index'),(3,'f_middle'),(4,'f_ring'),(5,'f_pinky')):
            Rp=Rh
            for k in(1,2,3):
                h,t=J['finger%d-%d.%s'%(i,k,sd)];bn='DEF-%s.0%d.%s'%(n,k,sd);H=P(bn);d=R.rest[R.idx[bn]][:3,1]
                TT=P('DEF-%s.0%d.%s'%(n,k+1,sd)) if k<3 else H+d*np.linalg.norm(t-h)*S*1.0
                f=seg(h,t,H,TT,Rp,S*.98);Rp=rotmin(Rp@(t-h),TT-H)@Rp;lim['finger%d-%d.%s'%(i,k,sd)]=f
        # ключица: едет к плечу
        def clav(p,sd=sd):
            o=torso(p);e=U-torso(u1[None])[0];return o+e
        lim['shoulder01.'+sd]=clav;lim['clavicle.'+sd]=lambda p,c=clav:(c(p)+torso(p))/2
        h1,k1,a1=J['upperleg01.'+sd][0],J['lowerleg01.'+sd][0],J['foot.'+sd][0]
        Th,Sh,Ft,To=[P('DEF-%s.%s'%(n,sd)) for n in('thigh','shin','foot','toe')]
        th=seg(h1,k1,Th,Sh,np.eye(3),S);sh=seg(k1,a1,Sh,Ft,np.eye(3),S)
        for b in('upperleg01','upperleg02'):lim[b+'.'+sd]=th
        for b in('lowerleg01','lowerleg02'):lim[b+'.'+sd]=sh
        kz=.99*S;sole=-np.inf
        fy=V[:13380,1].min()
        def foot(p,Ft=Ft,a1=a1):
            o=(p-a1)*S*.98+Ft;y0=.024  # подошва кроссовка
            o[:,1]=np.interp(p[:,1],[fy,a1[1]],[y0,Ft[1]])+np.maximum(p[:,1]-a1[1],0)*S;return o
        for b in bones:
            if b.endswith('.'+sd) and (b.startswith('foot') or b.startswith('toe')):lim[b]=foot
    hp=J['head'][0]
    headf=lambda p:P('DEF-head')+(p-hp)*hd+np.array([0,.052,-.004])
    for k,b in enumerate(bones):
        w=Wm[:,k];i=np.nonzero(w)[0]
        if not len(i):continue
        if b in lim:f=lim[b]
        elif b.startswith(('spine','root','pelvis','breast')):f=torso
        elif b.startswith('neck'):
            a={'neck01':.15,'neck02':.5,'neck03':.85}[b];f=lambda p,a=a:(1-a)*torso(p)+a*headf(p)
        else:f=headf
        out[i]+=w[i,None]*f(X[i])
    # веса на кости манекена
    W=np.zeros((len(V),nb),np.float32);tors=np.zeros(len(V));neck=np.zeros(len(V))
    for k,b in enumerate(bones):
        w=Wm[:,k];sd=b[-2:]
        if b.startswith(('spine','root','pelvis','breast')):tors+=w
        elif b.startswith('neck'):neck+=w
        else:
            n=b.split('.')[0]
            m={'clavicle':'shoulder','shoulder01':'shoulder','upperarm01':'upper_arm','upperarm02':'upper_arm','lowerarm01':'forearm','lowerarm02':'forearm','wrist':'hand','upperleg01':'thigh','upperleg02':'thigh','lowerleg01':'shin','lowerleg02':'shin','foot':'foot'}.get(n)
            if n.startswith('metacarpal'):m='hand'
            if n.startswith('toe'):m='toe'
            if n.startswith('finger'):m=['thumb','f_index','f_middle','f_ring','f_pinky'][int(n[6])-1]+'.0'+n[8]
            W[:,R.idx['DEF-'+m+sd if m else 'DEF-head']]+=w
    y=out[:,1]
    tn=tors+neck*(1-smooth(1.47,1.50,y))
    c=[1.03,1.16,1.30];r=.05;e=[smooth(a-r,a+r,y) for a in c]
    W[:,R.idx['DEF-hips']]+=tn*(1-e[0])
    W[:,R.idx['DEF-spine.001']]+=tn*(e[0]-e[1]);W[:,R.idx['DEF-spine.002']]+=tn*(e[1]-e[2]);W[:,R.idx['DEF-spine.003']]+=tn*e[2]
    nk=neck*smooth(1.47,1.50,y);h=smooth(1.53,1.60,y)
    W[:,R.idx['DEF-neck']]+=nk*(1-h);W[:,R.idx['DEF-head']]+=nk*h
    return out,T,F,FT,G,W,V
FACE={'eyes/#-eye-scale-incr':.55,'eyes/#-eye-height2-incr':.3,'head/head-oval':.5,'chin/chin-width-decr':.15,'nose/nose-scale-horiz-decr':.3,
 'cheek/#-cheek-volume-incr':.2,'mouth/mouth-lowerlip-volume-incr':.2,'mouth/mouth-scale-horiz-decr':.1,'neck/neck-scale-horiz-incr':.1}
