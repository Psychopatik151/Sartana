"""Текстуры рисуются процедурно, фотографии не используются."""
from face import *;from PIL import Image,ImageFilter
from scipy.ndimage import gaussian_filter
import os
def fbm(n,o,seed):
    r=np.random.default_rng(seed);a=np.zeros((n,n))
    for k in range(o):
        m=4*2**k;g=r.normal(size=(m,m));a+=np.array(Image.fromarray(g.astype('f4')).resize((n,n),Image.BICUBIC))/1.8**k
    return a/a.std()
def raster(T,ft,P,n):
    """позиция в позе покоя для каждого пикселя развёртки"""
    M=np.full((n,n,P.shape[1]),np.nan,'f4');uv=T*[n,n];uv[:,1]=n-uv[:,1]
    for t,p in ft:
        U=uv[t];x0,y0=np.floor(U.min(0)-1).astype(int);x1,y1=np.ceil(U.max(0)+1).astype(int);x0,y0=max(x0,0),max(y0,0);x1,y1=min(x1,n),min(y1,n)
        if x1<=x0 or y1<=y0:continue
        gx,gy=np.meshgrid(np.arange(x0,x1)+.5,np.arange(y0,y1)+.5);a,b,c=U;D=(b[0]-a[0])*(c[1]-a[1])-(c[0]-a[0])*(b[1]-a[1])
        if abs(D)<1e-12:continue
        l1=((gx-a[0])*(c[1]-a[1])-(c[0]-a[0])*(gy-a[1]))/D;l2=((b[0]-a[0])*(gy-a[1])-(gx-a[0])*(b[1]-a[1]))/D;l0=1-l1-l2;m=(l0>-.02)&(l1>-.02)&(l2>-.02)
        M[y0:y1,x0:x1][m]=(l0[...,None]*P[p[0]]+l1[...,None]*P[p[1]]+l2[...,None]*P[p[2]])[m]
    return M
def nmap(h,s):
    gx=(np.roll(h,-1,1)-np.roll(h,1,1))*s;gy=(np.roll(h,-1,0)-np.roll(h,1,0))*s;n=np.stack([-gx,gy,np.ones_like(h)],-1);n/=np.linalg.norm(n,axis=-1,keepdims=True);return ((n*.5+.5)*255).astype('u1')
def save(a,p,**k):Image.fromarray(a if a.dtype==np.uint8 else (np.clip(a,0,1)*255).astype('u1')).save(p,**k)
import gzip
from PIL import ImageDraw
def fset(n):
    return sorted(int(k) for k in json.load(gzip.open(MPFB+'uv_layers/%s_solid.json.gz'%n)))
def mask(n,F,nv,it=0):
    m=np.zeros(nv);c=np.zeros(nv);S=set(fset(n))
    for i,f in enumerate(F):
        for v in f:
            c[v]+=1;m[v]+=i in S
    return m/np.maximum(c,1)
def front(n=1024,x0=-.08,y0=1.56,s=.16,seed=3):
    """брови и лёгкие усы штрихами во фронтальной проекции (своя отрисовка, обобщённая)"""
    r=np.random.default_rng(seed);k=3;L=[Image.new('L',(n*k,n*k)) for _ in range(2)];D=[ImageDraw.Draw(a) for a in L]
    px=lambda x,y:((x-x0)/s*n*k,(1-(y-y0)/s)*n*k)
    def st(d,x,y,a,l,w,bend,v):
        P=[];
        for t in np.linspace(0,1,7):P.append(px(x+np.cos(a+bend*t)*l*t,y+np.sin(a+bend*t)*l*t))
        for i in range(6):d.line([P[i],P[i+1]],fill=int(v),width=max(1,int(w*n*k/s*(1-i/7))))
    for sd in(-1,1):
        for i in range(430):
            u=r.uniform()**.9;x=.0125+.0435*u;yc=1.6815+.0075*np.sin(np.pi*min(u*.78+.12,1))-.0050*max(u-.62,0)/.38
            h=.0054*(1-.75*max(u-.45,0)/.55)*(.72+.28*min(u/.15,1));y=yc+r.uniform(-1,1)*h*.75
            a=np.radians(68-62*min(u*1.7,1)-18*max(u-.6,0)+r.uniform(-12,12));a=a if sd>0 else np.pi-a
            st(D[0],sd*x,y,a,.0062,.00062,(-.25)*sd,r.uniform(150,255))
        for i in range(330):
            u=r.uniform();x=.002+.0225*u;y=1.6055-.0055*u**1.5+r.uniform(-1,1)*.0034*(1-.55*u);a=np.radians(-62+r.uniform(-14,14)+34*u);a=a if sd>0 else np.pi-a
            st(D[1],sd*x,y,a,.0034,.00034,.0,r.uniform(60,190))
    return [np.asarray(a.resize((n,n),Image.LANCZOS))/255. for a in L]
def skin_tex(o,t,uv,from_,lips,sc,lid,W,rig,path,n=2048):
    """o,t,uv: готовая сетка кожи; рисуем по координатам точек"""
    k=np.argsort(np.hypot(o[t].mean(1)[:,0],o[t].mean(1)[:,2]+.01));ft=[(f,f) for f in t[k]];T=uv
    tip=np.zeros(len(o))
    for sd in'LR':
        for f in('thumb','f_index','f_middle','f_ring','f_pinky'):tip+=W[:,rig.idx['DEF-%s.03.%s'%(f,sd)]]+.35*W[:,rig.idx['DEF-%s.02.%s'%(f,sd)]]
    hd=W[:,rig.idx['DEF-head']]
    M=raster(T,ft,np.concatenate([o,from_,np.stack([lips,sc,lid,tip,hd],1)],1),n);M[:int(n*.75)]=M[:int(n*.75)];ok=~np.isnan(M[...,0])
    from scipy.ndimage import distance_transform_edt as edt
    i=edt(~ok,return_distances=False,return_indices=True);M=M[i[0],i[1]]
    x,y,z,nx,ny,nz,lp,sc,lid,tip,hd=np.moveaxis(M.astype(float),-1,0);ax=np.abs(x)
    C=np.ones((n,n,3))*[.800,.585,.470]
    def mix(m,c,a=1.):
        nonlocal C;m=np.clip(m*a,0,1)[...,None];C=C*(1-m)+np.array(c)*m
    g=lambda cx,cy,rx,ry:np.exp(-((ax-cx)/rx)**2-((y-cy)/ry)**2)*(hd>.5)*(z>.03)
    mix(g(.045,1.640,.020,.017),[.80,.46,.38],.50)      # щёки
    mix(g(0,1.624,.014,.014),[.80,.47,.39],.50)          # нос
    mix(g(.030,1.655,.022,.008),[.66,.43,.37],.32)       # под глазами
    mix(lid,[.72,.48,.40],.45)
    mix(g(0,1.588,.030,.030)*(z>.06),[.70,.53,.45],.16) # лёгкая тень щетины
    ear=(hd>.8)*(ax>.070)*(y>1.62)*(y<1.69)*(z<.03);mix(gaussian_filter(ear*1.,6),[.80,.46,.38],.45)
    mix(tip,[.80,.47,.40],.45)
    mix(smooth(.45,.85,lp),[.69,.42,.375],.75)
    nz_=fbm(n,7,1);C*=(1+.018*nz_)[...,None];fr=fbm(n,9,2);C*=(1+.012*fr)[...,None]
    B,Mu=front();u=(x+.08)/.16*1024;v=(1-(y-1.56)/.16)*1024
    from scipy.ndimage import map_coordinates as mc
    fa=(nz>.05)&(hd>.5)&(z>.03)
    br=mc(B,[v,u],order=1)*fa;mu=mc(Mu,[v,u],order=1)*fa
    mix(gaussian_filter(br,7),[.42,.28,.20],.35);mix(br,[.235,.150,.100],.93);mix(gaussian_filter(mu,8),[.50,.35,.28],.38);mix(mu,[.33,.22,.155],.62)
    mix(smooth(.3,.8,sc),[.27,.175,.115],.9)
    save(C,path);return C
def eye_tex(path,n=512):
    yy,xx=np.mgrid[0:n,0:n]/(n-1)*2-1;r_=np.hypot(xx,yy);a=np.arctan2(yy,xx);C=np.ones((n,n,3))*[.90,.88,.86]
    rn=np.random.default_rng(1);C=C*(1-.18*smooth(.5,1.,r_)[...,None]*[.2,.8,.8])
    R=.43;st=gaussian_filter(rn.normal(size=720),2,mode='wrap');st/=st.std();s_=st[((a+np.pi)/(2*np.pi)*719).astype(int)]
    ir=np.array([.36,.47,.53])*(1+.16*s_[...,None])*(1.15-.35*smooth(.25,.43,r_)[...,None]);ir=ir*(1-.55*smooth(.36,.43,r_)[...,None])
    m=(1-smooth(R-.02,R+.015,r_))[...,None];C=C*(1-m)+ir*m;m=(1-smooth(.17,.195,r_))[...,None];C=C*(1-m)+.02*m;save(C,path)
def hair_tex(path,pn,w=256,h=512):
    r=np.random.default_rng(4);g=r.normal(size=(1,w));H=np.zeros((h,w))
    for s,k in((.7,1),(2,1.6),(6,2)):
        q=gaussian_filter(r.normal(size=(h,w)),(70,s),mode='wrap');H+=q/q.std()*k
    H/=H.std();v=np.linspace(0,1,h)[::1][:,None];root=np.array([.345,.230,.145]);tip=np.array([.61,.440,.290])
    C=root+(tip-root)*np.clip(.18+.72*v+.10*H,0,1)[...,None];C*=(1+.085*H)[...,None];save(C,path);save(nmap(H,.55),pn)
def knit_tex(path,n=512,per=32):
    yy,xx=np.mgrid[0:n,0:n]/n*per;c=xx%1-.5;s=np.sign(c);h=np.abs(np.sin(np.pi*(xx%1)*2))*(.6+.4*np.sin(2*np.pi*(yy+.35*np.abs(c)*2)));save(nmap(gaussian_filter(h,1,mode='wrap'),.8),path)
def rib_tex(path,n=256,per=16):
    yy,xx=np.mgrid[0:n,0:n]/n;h=np.sqrt(np.abs(np.sin(np.pi*xx*per)))+.08*np.sin(2*np.pi*yy*64);save(nmap(gaussian_filter(h,1,mode='wrap'),2.2),path)
def weave_tex(path,n=256,per=32):
    yy,xx=np.mgrid[0:n,0:n]/n*per;h=np.where((np.floor(xx)+np.floor(yy))%2==0,np.sin(np.pi*(xx%1)),np.sin(np.pi*(yy%1)));save(nmap(gaussian_filter(h,.7,mode='wrap'),1.),path)
from mesh import tri,normals
if __name__=='__main__':
    os.makedirs('hero',exist_ok=True);r=Rig();o,T,F,FT,G,W,_=make(r,FACE)
    eye_tex('hero/hero_eye.png');hair_tex('hero/hero_hair.png','hero/hero_hair_n.png')
    knit_tex('hero/hero_knit_n.png');rib_tex('hero/hero_rib_n.png');weave_tex('hero/hero_weave_n.png')
