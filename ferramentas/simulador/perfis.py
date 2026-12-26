import v19,json,sys
from concurrent.futures import ProcessPoolExecutor
def g(a):
    v19.C.update(json.load(open(a[1])));return a,v19.med(a[0],int(sys.argv[1]))
if __name__=='__main__':
    with ProcessPoolExecutor(4) as e:
        for a,x in e.map(g,[(p,c) for c in sys.argv[2:] for p in v19.PF]): print(a[1],'%-10s'%a[0],v19.f(x['t']),'melhor',v19.f(x['b']),'ocup',x['oc'],'compras',x['nb'],'maior espera meio %.0f'%x['gap'],'fat',[round(y) for y in x['rt']],'metade %d%%'%x['ult'],'posto %.0f'%x['posto'],flush=True)
