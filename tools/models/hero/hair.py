import numpy as np
from mesh import normals
from scipy.ndimage import gaussian_filter
class Head:
    def __init__(s,V,t,c):
        """радиус черепа по направлениям, без ушей"""
        s.c=np.array(c);p=V-s.c;rr=np.linalg.norm(p,axis=1);th=np.arccos(np.clip(p[:,1]/rr,-1,1));ph=np.arctan2(p[:,0],p[:,2])
        s.nt,s.np=61,121;s.R=np.zeros((s.nt,s.np))
        d=p/rr[:,None];T=np.linspace(0,np.pi*.75,s.nt);P=np.linspace(-np.pi,np.pi,s.np)
        D=np.stack([np.sin(T)[:,None]*np.sin(P),np.cos(T)[:,None]*np.ones_like(P),np.sin(T)[:,None]*np.cos(P)],-1)
        ear=(np.abs(np.degrees(ph))>70)&(np.abs(np.degrees(ph))<125)&(np.degrees(th)>75)&(rr>.088)
        ok=~ear
        from scipy.spatial import cKDTree
        k=cKDTree(d[ok]);dist,i=k.query(D.reshape(-1,3),k=8);w=1/(dist+.01);s.R=((rr[ok][i]*w).sum(1)/w.sum(1)).reshape(s.nt,s.np)
        s.R=gaussian_filter(s.R,1.5,mode=('nearest','wrap'))
    def r(s,th,ph):
        from scipy.ndimage import map_coordinates
        ph=(ph+np.pi)%(2*np.pi)-np.pi
        return map_coordinates(s.R,[np.clip(th/(np.pi*.75)*(s.nt-1),0,s.nt-1),(ph+np.pi)/(2*np.pi)*(s.np-1)],order=1)
    def pt(s,th,ph,h):
        T0=np.radians(92);ex=np.maximum(th-T0,0);tc=np.minimum(th,T0);r=s.r(tc,ph)+h
        back=smooth(1.9,2.9,np.abs(ph));r=r-ex*.100*(.10+.20*back)
        return s.c+np.stack([np.sin(tc)*np.sin(ph),np.cos(tc),np.sin(tc)*np.cos(ph)],-1)*r[:,None]-np.stack([0*ex,ex*.105,0*ex],-1)
def lock(P,up,w,thk,shade,seg=6):
    """прядь: линзовидное сечение вдоль кривой P"""
    n=len(P);T=np.gradient(P,axis=0);T/=np.linalg.norm(T,axis=1,keepdims=True)
    S=np.cross(T,up);S/=np.linalg.norm(S,axis=1,keepdims=True)+1e-9;U=np.cross(S,T)
    a=np.linspace(0,2*np.pi,seg,endpoint=False);ca,sa=np.cos(a),np.sin(a)
    V=(P[:,None]+S[:,None]*(ca[None,:,None]*w[:,None,None])+U[:,None]*((sa+.25*np.cos(2*a))[None,:,None]*thk[:,None,None])).reshape(-1,3)
    i=np.arange(n-1)[:,None]*seg;j=np.arange(seg);k=(j+1)%seg
    A,B,C_,D=i+j,i+k,i+seg+k,i+seg+j
    t=np.concatenate([np.stack([A,B,C_],-1).reshape(-1,3),np.stack([A,C_,D],-1).reshape(-1,3)])
    uv=np.stack([np.tile(np.abs(np.arange(seg)/seg*2-1)*.5,n)+shade,np.repeat(np.linspace(0,1,n),seg)],1)
    return V,t,uv
def build(V,t,seed=5):
    rng=np.random.default_rng(seed);H=Head(V,t,(0,1.735,-.008));O=[]
    def add(ph0,th0,ph1,th1,h0,h1,w,thk,wave,freq,pw=1.,flick=0.,n=16,drop=0.):
        s=1-(1-np.linspace(0,1,n))**1.25;side=np.sign(ph1) or 1
        ph=ph0+(ph1-ph0)*(1-(1-s)**pw);th=th0+(th1-th0)*s
        g=np.sin(np.pi*np.minimum(s*1.15,1)**.7)
        h=h0+(h1-h0)*smooth(0,.45,s)+.004*np.sin(2*np.pi*s*freq*1.3+rng.uniform(0,6.3))*s
        P=H.pt(th,ph,h);c=P-H.c;c/=np.linalg.norm(c,axis=1,keepdims=True)
        # ниже виска волосы падают вниз, а не сходятся к шее
        T=np.gradient(P,axis=0);T/=np.linalg.norm(T,axis=1,keepdims=True);S=np.cross(T,c)
        ph_=rng.uniform(0,2*np.pi);a=1.45*wave*smooth(.12,.7,s)
        P=P+S*(a*np.sin(2*np.pi*1.25*freq*s+ph_))[:,None]+c*(.55*a*np.cos(2*np.pi*1.25*freq*s+ph_))[:,None]+c*(flick*smooth(.72,1,s))[:,None]
        W=w*(.45+.55*smooth(0,.25,s))*(1-.45*smooth(.45,1,s))*np.sqrt(np.clip(1-s**7,0.0012,1));K=thk*(.5+.5*smooth(0,.2,s))*(1-.4*smooth(.6,1,s))*np.sqrt(np.clip(1-s**7,0.0012,1))
        O.append(lock(P,c,W,K,rng.uniform()))
    D=np.radians
    for sd in(-1,1):
        # чёлка-шторки: от пробора вбок, лицо открыто
        for i in range(12):
            f=i/11;e=D(sd*rng.uniform(40,60));add(D(sd*(2+5*f)),D(67-60*f),e,D(rng.uniform(122,152)),.006,.026+.012*rng.uniform(),.0150,.0075,.0095,1.25,pw=rng.uniform(1.7,2.4),flick=rng.uniform(.002,.020),n=26)
        # верхний слой
        for i in range(19):
            f=i/18;add(D(sd*(8+150*f)),D(3+7*rng.uniform()),D(sd*(62+116*f+rng.uniform(-4,4))),D(rng.uniform(122,150)),.010,.031+.010*rng.uniform(),.0165,.0085,.0105,1.5,pw=1.8,flick=rng.uniform(-.006,.020),n=26)
        # средний слой
        for i in range(18):
            f=i/17;add(D(sd*(50+120*f)),D(32+rng.uniform(-6,6)),D(sd*(64+115*f+rng.uniform(-4,4))),D(rng.uniform(138,166)),.008,.022+.009*rng.uniform(),.0165,.008,.010,1.5,pw=1.5,flick=rng.uniform(-.006,.018),n=26)
        # нижний слой, затылок и виски
        for i in range(17):
            f=i/16;add(D(sd*(62+116*f)),D(64+rng.uniform(-5,5)),D(sd*(68+112*f+rng.uniform(-4,4))),D(rng.uniform(150,172)),.004,.013+.007*rng.uniform(),.0165,.0075,.009,1.3,pw=1.,flick=rng.uniform(-.004,.014),n=26)
    for i in range(44):  # тонкие пряди поверх
            sd=rng.choice([-1,1]);a0=rng.uniform(10,170);e=58+(a0-10)*.75+rng.uniform(-5,5)
            add(D(sd*a0*.9),D(rng.uniform(10,40)),D(sd*e),D(rng.uniform(124,164)),.014,.036+.010*rng.uniform(),.0085,.0055,.010,1.35,pw=1.7,flick=rng.uniform(-.004,.024),n=26)
    vs,ts,us=[],[],[];n=0
    for v,tt,u in O:vs.append(v);ts.append(tt+n);us.append(u);n+=len(v)
    return np.concatenate(vs),np.concatenate(ts),np.concatenate(us),H
def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
