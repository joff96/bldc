import pandas as pd,numpy as np,glob
f=glob.glob('/mnt/user-data/uploads/f11e8e20*')[0]
d=pd.read_csv(f,sep=';');t=d.ms_today/1000;d['t']=t-t.iloc[0];d['k']=d.erpm/177.526;d['g']=d.gnss_gVel*3.6;d['q']=d.q_axis_current;d['dt']=d.t.diff()
print(len(d),"dur",d.t.iloc[-1].round(0),"dt",d.dt.median().round(3),d.dt.max().round(2),"faults",d.fault_code.unique(),"V",d.input_voltage.min(),d.input_voltage.max(),"iin",d.current_in.min(),d.current_in.max(),"kmax",d.k.max().round(1),"q",d.q.min(),d.q.max(),"FET",d.temp_mos_max.max(),"km",((d.tacho_abs_meters.iloc[-1]-d.tacho_abs_meters.iloc[0])/1000).round(2),"min rpm",d.erpm.min(),"id max",d.d_axis_current.abs().max())
br=d.q<-3;e=br.copy()
for s in(1,2,3,-1,-2,-3): e|=br.shift(s,fill_value=False)
g=(e!=e.shift()).cumsum();d['acc']=d.erpm.diff()/d.dt;R=[]
for _,x in d[e].groupby(g[e]):
  T=x.t.iloc[-1]-x.t.iloc[0]
  if T<0.6 or x.q.min()>-15: continue
  q=x.q;k=x.k;env=np.interp(x.t,[x.t.iloc[0],x.t.iloc[-1]],[k.iloc[0],k.iloc[-1]])
  # upper envelope of wheel speed: rolling max .5 s
  up=k.rolling(9,center=True,min_periods=1).max()
  dip=(k<0.7*up)&(up>4)
  rel=((q>-12)&(q.shift()<-20)&(k>3)).sum();re=(x.acc>2500).sum();dr=(x.acc<-3500).sum()
  R.append(dict(t0=x.t.iloc[0],T=T,k0=k.iloc[0],k1=k.iloc[-1],gmax=x.g.max(),qmin=q.min(),qmean=q[k>4].mean() if (k>4).any() else 0,rel=rel,fastdrop=dr,respin=re,dips=dip.sum(),back=(x.erpm<-150).sum()))
r=pd.DataFrame(R).round(1);pd.set_option('display.width',200);pd.set_option('display.max_rows',500);print(r.to_string());print("episodes",len(r),"with slip",((r.fastdrop>0)|(r.dips>0)).sum())
m=e&(d.k>5);b=pd.cut(d.k,[5,8,11,14,17,20,25,30,45])
z=d[m&(d.q<-3)];print(z.groupby(pd.cut(z.k,[5,8,11,14,17,20,25,30,45]),observed=True).agg(n=('k','size'),q=('q','mean'),q10=('q',lambda v:v.quantile(.1)),q90=('q',lambda v:v.quantile(.9))).round(1))
# weak-with-strong around -> cuts, clean or slip
c=(d.q>-0.55*(-d.q.rolling(13,center=True).min()).clip(lower=0)*1)&(d.q.rolling(13,center=True).min()<-55)&(d.k>5)
d.to_pickle('/tmp/simt/w.pkl')
