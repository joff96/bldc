import pandas as pd,numpy as np,glob
f=glob.glob('/mnt/user-data/uploads/db440620*')[0]
d=pd.read_csv(f,sep=';');t=d.ms_today/1000;d['t']=t-t.iloc[0];d['k']=d.erpm/177.526;d['g']=d.gnss_gVel*3.6;d['q']=d.q_axis_current
pd.set_option('display.width',200);pd.set_option('display.max_rows',900)
print(len(d),"dur",d.t.iloc[-1].round(1),"dt",d.t.diff().median(),"faults",d.fault_code.unique(),"V",d.input_voltage.min(),d.input_voltage.max(),"iin",d.current_in.min(),d.current_in.max(),"kmax",d.k.max().round(1),"q",d.q.min(),d.q.max())
br=d.q<-3
e=(br|br.shift(1,fill_value=False)|br.shift(-1,fill_value=False)|br.shift(2,fill_value=False)|br.shift(-2,fill_value=False))
g=(e!=e.shift()).cumsum()
for _,x in d[e].groupby(g[e]):
  T=x.t.iloc[-1]-x.t.iloc[0]
  if T<0.8: continue
  q=x.q;rel=((q>-12)&(q.shift()<-20)).sum()
  print("EP",round(x.t.iloc[0],1),"dur",round(T,1),"k",x.k.iloc[0].round(1),"->",x.k.iloc[-1].round(1),"qmean",q.mean().round(0),"qmin",q.min().round(0),"releases",rel,"share |q|<15",(q.abs()<15).mean().round(2),"max rpm drop/s",(x.erpm.diff()/x.t.diff()).min().round(0))
print(d[e][['t','k','q','id' if 'id' in d else 'd_axis_current','duty_cycle','g']].round(1).to_string(index=False)[:26000])
