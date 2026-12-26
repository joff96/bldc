import pandas as pd,numpy as np,glob
f=glob.glob('/mnt/user-data/uploads/3fa8ce11*')[0]
d=pd.read_csv(f,sep=';');t=d.ms_today/1000;d['t']=t-t.iloc[0];d['k']=d.erpm/177.526;d['g']=d.gnss_gVel*3.6;d['q']=d.q_axis_current
pd.set_option('display.width',220);pd.set_option('display.max_rows',400)
print(len(d),"dur",d.t.iloc[-1],"dt",d.t.diff().median(),d.t.diff().max(),"faults",d.fault_code.unique(),"V",d.input_voltage.min(),d.input_voltage.max(),"iin",d.current_in.min(),d.current_in.max(),"kmh max",d.k.max(),"gps max",d.g.max(),"fet",d.temp_mos_max.min(),d.temp_mos_max.max(),"km",(d.tacho_abs_meters.iloc[-1]-d.tacho_abs_meters.iloc[0])/1000, "Wh",d.watt_hours_used.iloc[-1]-d.watt_hours_used.iloc[0],d.watt_hours_charged.iloc[-1]-d.watt_hours_charged.iloc[0])
R,l=.070566,.0256558;w=d.erpm.abs()*.10472
vf=d.input_voltage.rolling(24,min_periods=1).mean()
d['av']=((np.sqrt((l*w)**2+4*R*vf*23.5/1.5)-l*w)/(2*R)).clip(upper=75)
d['fr']=d.q/d.av
full=(d.fr>.93)&(d.k>3)
b=(d.k//5)*5
print("FULL TWIST");print(d[full].groupby(b[full]).agg(n=('k','size'),q=('q','mean'),av=('av','mean'),iin=('current_in','mean'),iinmax=('current_in','max'),V=('input_voltage','mean')).round(1))
print("iin>24.5 rows",(d.current_in>24.5).sum())
co=(d.q>0.3)&(d.q<2.2)&(d.k>4);exp=0.6+.15*d.erpm/1000
print("COAST rows",co.sum(),"err",(d.q-exp)[co&(d.k>9)].describe()[['mean','std']].round(2).to_dict());print(d[co].groupby(b[co]).agg(n=('k','size'),q=('q','mean'),iin=('current_in','mean')).round(2))
br=d.q<-3;print("BRAKE");print(d[br].groupby(b[br]).agg(n=('k','size'),q=('q','mean'),qmin=('q','min'),iin=('current_in','min'),duty=('duty_cycle','mean')).round(1))
# braking episodes
g=(br!=br.shift()).cumsum();i=0
print("EPISODES t0 dur k0 k1 qmin min|q| mid")
for _,x in d[br].groupby(g[br]):
  if x.t.iloc[-1]-x.t.iloc[0]>1: print(round(x.t.iloc[0],1),round(x.t.iloc[-1]-x.t.iloc[0],1),x.k.iloc[0].round(1),x.k.iloc[-1].round(1),x.q.min().round(0))
acc=d.erpm.diff()/d.t.diff();s=d[(acc<-3500)&(d.k.shift()>4)&((d.q<-3)|(d.q.shift()<-3))]
print("SLIP candidates",len(s));print(s.assign(acc=acc)[['t','k','g','acc','q']].round(1).to_string())
print("neg rpm",d[d.erpm<-150][['t','k','q','g']].round(1).to_string())
d.to_pickle('/tmp/simt/v5.pkl')
