"""Simulador de balanceamento da versão 0.7 do jogo (GDD v0.21).

Mudou da v19: sem balde e sem encaixotadora, posto já montado, saldo inicial de $ 4.000, tubo em cada plataforma
de ordenha e a skill Manutenção cortando as quebras pela metade.
"""
import random,sys,json,math
from concurrent.futures import ProcessPoolExecutor
D={}
C=dict(start=6000,LV=5,VACA=[1000,2500,5500,6000,7500],MOD=3000,ALI=2000,EQ=[4000,8000,6000,6000],CAP=[10,10,15,20],MET=100,RAP=250,TR=15000,r=1.02,quebra=5e4,
 MARCOS=[5e3,2e4,5e4,1e5,1.75e5,2.75e5,4e5,5.5e5],
 SK=dict(F=[('leite',1.2),('gado',.75),('curral',.6),('leite',1.2)],M=[('cap',1.25),('equip',.7),('log',.5),('cap',1.25)],O=[('sal',.2),('queda',.5),('trava',2),('rend',.8)]))
C.update(D)
# suposicoes por perfil: segundos por peca, s por metro de esteira, conserto de quebra, metros por equipamento
MAN=dict(perfeito=(10,4,12),medio=(14,6,8),lento=(18,8,6),aprendendo=(25,12,4))
PF=dict(perfeito=dict(vaca=8,eq=10,mod=5,pm=.3,cons=10,dec=0,desp=2,loss=.02,par=0,noise=0,met=4),
 medio=dict(vaca=12,eq=20,mod=10,pm=.6,cons=45,dec=15,desp=10,loss=.08,par=.05,noise=1.,met=6),
 lento=dict(vaca=20,eq=40,mod=20,pm=1,cons=90,dec=45,desp=25,loss=.15,par=.12,noise=1.5,met=8),
 aprendendo=dict(vaca=30,eq=90,mod=40,pm=2,cons=180,dec=120,desp=45,loss=.30,par=.25,noise=2.,met=12))
BM=[1,1.5,2,2.5,3];COME=[1,.5,1,1,1.5];G=1e6;P=130
f=lambda t:'%d:%02d'%(t//3600,t%3600//60)
PLAT=dict(perfeito=3,medio=4,lento=5,aprendendo=6)      # metros de tubo por plataforma de ordenha
def run(p='perfeito',seed=0,noise=None,order=None,snap=None):
    q=dict(PF[p]);noise=q['noise'] if noise is None else noise;R=random.Random(seed);r=C['r']
    order=list(order) if order is not None else R.sample(list('FFFFMMMMOOOO'),12)
    LV=C['LV'];V=list(C['VACA']);MOD=C['MOD'];EQ=list(C['EQ']);CAP=[c/60 for c in C['CAP']];MET=C['MET'];TR=C['TR'];sal=5.;LP=150.;prox=C['quebra'];passo=C['quebra']
    cows=[1,0,0,0,0];mod=1;ali=0;eq=list(C.get('EQ0',[0,1,1,0,1]));e0=[max(x,0) for x in eq];ba,ca,so=MAN[p];OC=[];pos=enc=0;tr=1;cash=float(C['start']);rev=0.;pot=0.;tk=[0.];t=0;pts=0;lv=dict(F=0,M=0,O=0);fer=0;last=0;nb=0;mn=cash;WK=[];WK2=[];ESP=[];brk=0;nq=1;first=0;neg=0;H=[];waits=[]
    pr=lambda p0,k,d:0 if d<=0 else p0*r**k*(d if r==1 else (r**d-1)/(r-1))
    ml=lambda c:sum(n*BM[b] for b,n in enumerate(c))*LV/LP
    ra=lambda c:2*sum(n*BM[b]*COME[b] for b,n in enumerate(c))/sum(n*BM[b] for b,n in enumerate(c))
    nm=lambda c:math.ceil(sum(c)-c[2]+c[2]/2);na=lambda c:max(0,math.ceil((sum(c)-3)/6))
    cT=lambda n:n*100/30
    mao=1/(C.get('NV',3)*ba*LP/150+ca)
    thr=lambda c,e,n:min(ml(c),CAP[0]*e[0] if e[0] else mao,CAP[1]*e[1],CAP[2]*e[2],CAP[3]*e[3] if e[3] else so/60,CAP[4]*e[4],cT(n))
    def choose():
        y=thr(cows,eq,tr);nr=y*(1-q['par'])*((1-q['loss'])*P-(sal+ra(cows))*LP/50);best=None;left=G-rev
        ts=[max(y*m,y+LV/LP) for m in (1.15,1.3,1.5,1.75,2,3)]
        if not eq[0] or not eq[3]: ts+=[min(ml(cows),CAP[1]*eq[1],CAP[2]*eq[2])]
        for T in ts:
            if T<=y*1.0001: continue
            base=0;e=[];n=0;x=0
            for j in range(5):
                k=max(eq[j],math.ceil(T/CAP[j]-1e-9));k=0 if j==3 and eq[3]==0 and T*60<=so else k;e.append(k);d=k-eq[j];base+=pr(EQ[j],eq[j]-e0[j],d);n+=d
                if d: x=max(x,EQ[j]*r**(k-2))
            k=max(tr,math.ceil(T/cT(1)-1e-9));base+=pr(TR,tr-1,k-tr)
            if k>tr: x=max(x,TR*r**(k-2))
            # acima de 120 potes/min parte da esteira vira rapida ou dupla
            fx=1+(.5 if T*60>120 else 0)+(.5 if T*60>240 else 0);mt=n*q['met'];base+=mt*MET*fx
            for b in range(5):
                a=max(0,math.ceil((T-ml(cows))/(LV*BM[b]/LP)-1e-9));c2=list(cows);c2[b]+=a
                mo=max(mod,nm(c2));al=max(ali,na(c2));c=base+pr(V[b],cows[b]-(b==0),a)+pr(MOD,mod-1,mo-mod)+(mo-mod)*PLAT[p]*MET+pr(C['ALI'],ali,al-ali)
                w_=q['dec']+a*q['vaca']*(.5 if fer else 1)+n*q['eq']+(mo-mod)*(q['mod']+PLAT[p]*q['pm'])+mt*fx*q['pm']+(al-ali)*q['eq'];y2=thr(c2,e,k)
                if y2<=y*1.0001: continue
                nr2=y2*(1-q['par'])*((1-q['loss'])*P-(sal+ra(c2))*LP/50)
                w=max(0,(c-cash)/nr,w_)
                if w+max(0,left-y*P*w)/(y2*P)>=left/(y*P): continue
                sc=w+c/(nr2-nr)
                if noise: sc*=R.lognormvariate(0,noise)
                X=max(x,V[b]*r**(c2[b]) if a else 0,MOD*r**mo if mo>mod else 0)
                if best is None or sc<best[0]: best=(sc,c,c2,mo,e,k,w_,X,al)
        return best
    fila=None
    def lista(pl):
        c2,mo,e,k,al=pl[2],pl[3],pl[4],pl[5],pl[8];L=[]
        A=[(MOD*r**(mod-1+i)+PLAT[p]*MET,'m',0,q['mod']+PLAT[p]*q['pm']) for i in range(mo-mod)];B=[]
        for b in range(5):
            for i in range(c2[b]-cows[b]): B.append((V[b]*r**(cows[b]-(b==0)+i),'v',b,q['vaca']*(.5 if fer else 1)))
        while A or B:   # cercado, depois vaca
            if A:L.append(A.pop(0))
            if B:L.append(B.pop(0))
        for i in range(al-ali): L.append((C['ALI']*r**(ali+i),'a',0,q['eq']))
        E=[]
        fx=1+(.5 if thr(c2,e,k)*60>120 else 0)+(.5 if thr(c2,e,k)*60>240 else 0)
        for j in range(5):
            for i in range(e[j]-eq[j]): E.append((EQ[j]*r**(eq[j]-e0[j]+i)+q['met']*MET*fx,'e',j,q['eq']+q['met']*fx*q['pm']))
        for i in range(k-tr): E.append((TR*r**(tr-1+i),'t',0,10))
        cap=min(CAP[j]*eq[j] if eq[j] else 9 for j in range(5))
        return L+E if ml(cows)<cap else E+L
    pl=choose();rd=q['dec']
    while rev<G and t<60000:
        if snap and t==snap: return dict(t=t,rev=rev,cash=cash,cows=cows,mod=mod,ali=ali,eq=eq,tr=tr,ppm=thr(cows,eq,tr)*60,LV=LV,LP=LP,cap=[CAP[j]*60 for j in range(5)],pts=pts,order=order[:pts],seed=seed)
        t+=1;y=thr(cows,eq,tr)*(1-q['par'])
        if brk>0: brk-=1;y*=1-1/max(1,min(x for x in eq[:3] if x))
        pot+=y*(1-q['loss']);cash-=y*((sal if eq[0] else 0)+ra(cows))*LP/50;OC.append(1. if not eq[0] else (min(1,y*ca) if not eq[3] else 0));pos=pos or (t if eq[0] else 0);enc=enc or (t if eq[3] else 0);mn=min(mn,cash);neg+=cash<0
        for i in range(tr):
            if tk[i]<=t:
                k=0
                if not eq[3]:
                    if pot>=10 or (pot>=3 and t>=tk[i]+60+q['desp']): k=min(20,int(pot))
                elif pot>=100: k=100
                elif pot>=20 and t>=tk[i]+(30+q['desp'] if rev<50000 and not C.get('SAI0') else C.get('SAI',1e9)): k=int(pot)
                elif rev+pot*P>=G: k=int(pot)
                if k: pot-=k;tk[i]=t+30;rev+=k*P;cash+=k*P-(C.get('FM',100) if not eq[3] else 100);first=first or t;H.append((t,rev))
        if rev>=prox: prox+=passo;brk=q['cons'];WK2.append((t,q['cons']))
        if t%1200==0: WK2.append((t,max(0,sum(cows)-6*ali)*q['vaca']*.6))
        while pts<8 and pts<len(order) and rev>=C['MARCOS'][pts]:
            o=order[pts];pts+=1;n,v=C['SK'][o][lv[o]];lv[o]+=1
            if n=='leite':LV*=v
            elif n=='gado':V=[x*v for x in V]
            elif n=='curral':MOD*=v
            elif n=='cap':CAP=[x*v for x in CAP]
            elif n=='equip':EQ=[x*v for x in EQ]
            elif n=='log':MET*=v;TR*=v
            elif n=='sal':sal*=v
            elif n=='queda':q['loss']*=v
            elif n=='trava':passo=C['quebra']*v
            elif n=='rend':LP*=v
            pl=choose();fila=None
        if not fer and rev>=20000 and cash>=3700: cash-=3500;fer=1;pl=choose();fila=None
        if pl and t>=rd:
            if fila is None: fila=lista(pl)
            if fila and cash>=fila[0][0]:
                c,k,j,seg=fila.pop(0);cash-=c;ESP.append((t,t-last,k+str(j),c,cash));rd=t+seg;nb+=1;WK.append((t,seg));waits.append(t-last);last=t
                if k=='v':cows=list(cows);cows[j]+=1
                elif k=='m':mod+=1
                elif k=='a':ali+=1
                elif k=='e':eq=list(eq);eq[j]+=1
                elif k=='t':tr+=1;tk.append(t)
            if not fila: pl=choose();fila=None;rd=max(rd,t+q['dec'] if pl else 0);WK.append((t,q['dec']*.5))
        elif pl is None and t%30==0: pl=choose();fila=None
    r30=max([b for a,b in H if a<=t-1800] or [0])
    oc=[(sum(OC[int(t*k/3):int(t*(k+1)/3)])+sum(b for a,b in WK+WK2 if t*k/3<=a<t*(k+1)/3))/(t/3) for k in range(3)]
    BU=[a for a,b in zip([x for x,_ in WK],[y for _,y in WK]) if b!=q['dec']*.5 or q['dec']==0]
    ev=[0]+BU+[t]
    nbt=[sum(t*k/3<=a<t*(k+1)/3 for a in BU) for k in range(3)];gm=max((b-a for a,b in zip(ev,ev[1:]) if b>t/3 and a<2*t/3),default=0)
    rt=[max([b for a,b in H if a<=t*k/3] or [0]) for k in (1,2)]
    return dict(ESP=ESP,H=H,nbt=nbt,gm=gm,rt=rt,pos=pos,enc=enc,oc=oc,m100=next(a for a,b in H if b>=1e5),t=t,cows=cows,mod=mod,ali=ali,eq=eq,tr=tr,big=max(waits or [0]),nb=nb,mn=mn,neg=neg,ppm=thr(cows,eq,tr)*60,first=first,ult=next(a for a,b in H if b>=G/2)/t,order=''.join(order[:8]))
def J(a): return run(**a)
def final(p,e,n):
    r0=random.Random(1);pf=p=='perfeito';N=n*2 if pf else n
    R=sorted(e.map(J,[dict(p=p,seed=i,order=r0.sample(list('FFFFMMMMOOOO'),12)) for i in range(N)],chunksize=6),key=lambda x:x['t']);z=R[0 if pf else N//2]
    S=sorted(x['t'] for x in e.map(J,[dict(p=p,seed=i,order='') for i in range(1 if pf else n)],chunksize=6));m=lambda k:sorted(x[k] for x in R)[N//2]
    print('%-10s com %s [%s-%s] sem %s 1a venda %.1f posto %.0f encaix %.0f min $100k %s ocup %s metade_em %.0f%% espera1 %.0f min max vacas %d eq %d | %s cer %d ali %d eq %s cam %d ppm %.0f min %.0f neg %ds %s'%(p,f(z['t']),f(R[N//10]['t']),f(R[N*9//10]['t']),f(S[len(S)//2]),z['first']/60,m('pos')/60,m('enc')/60,f(m('m100')),[round(100*sorted(x['oc'][k] for x in R)[N//2]) for k in range(3)],100*m('ult'),m('big')/60,max(sum(x['cows']) for x in R),max(sum(x['eq']) for x in R),z['cows'],z['mod'],z['ali'],z['eq'],z['tr'],z['ppm'],z['mn'],z['neg'],z['order']),flush=True)
def med(p,n):
    r0=random.Random(1);R=[run(p,i,order=r0.sample(list('FFFFMMMMOOOO'),12)) for i in range(n)]
    m=lambda g:sorted(g(x) for x in R)[n//2]
    return dict(t=m(lambda x:x['t']),b=min(x['t'] for x in R),oc=[round(100*m(lambda x:x['oc'][k])) for k in range(3)],nb=[m(lambda x:x['nbt'][k]) for k in range(3)],gap=m(lambda x:x['gm'])/60,rt=[m(lambda x:x['rt'][k])/1e3 for k in (0,1)],ult=round(100*m(lambda x:x['ult'])),posto=m(lambda x:x['pos'])/60)
if __name__=='__main__' and len(sys.argv)>5:pass
elif __name__=='__main__':
    class E: map=staticmethod(lambda f_,a,chunksize=1:map(f_,a))
    final(sys.argv[3],E,int(sys.argv[2]))
    if len(sys.argv)>4:
        p=sys.argv[3];pf=p=='perfeito'
        def q(o,n=21):
            r=sorted(run(p,i,order=o,noise=(0 if i==0 else .25) if pf else None)['t'] for i in range(n));return f(r[0 if pf else n//2])
        print('  ramos',{k:q(o) for k,o in {'Faz>Fab':'FFFFMMMM','Faz>Op':'FFFFOOOO','Fab>Faz':'MMMMFFFF','Fab>Op':'MMMMOOOO','Op>Faz':'OOOOFFFF','Op>Fab':'OOOOMMMM','misto':'FMOFMOFM'}.items()})
