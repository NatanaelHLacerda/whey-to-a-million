import v21,json,sys
from concurrent.futures import ProcessPoolExecutor
def g(a):
    v21.C.update(json.load(open(a[1])));return a,v21.med(a[0],int(sys.argv[1]))
if __name__=='__main__':
    with ProcessPoolExecutor(4) as e:
        for a,x in e.map(g,[(p,c) for c in sys.argv[2:] for p in v21.PF]): print(a[1],'%-10s'%a[0],v21.f(x['t']),'melhor',v21.f(x['b']),'ocup',x['oc'],'compras',x['nb'],'maior espera meio %.0f'%x['gap'],'fat',[round(y) for y in x['rt']],'metade %d%%'%x['ult'],'posto %.0f'%x['posto'],flush=True)
