"""Compares the two wheel speeds that firmware 3 + script v18 put in the ride log.
temp_mos_1 = Hall method, temp_mos_2 = averaged method, temp_mos_3 = largest (averaged - Hall)
since the row before. Value x 10 = ERPM.  Usage: compare_speeds.py ride.csv"""
import sys
import pandas as pd
d = pd.read_csv(sys.argv[1], sep=';', index_col=False)
K = 177.526                         # ERPM per km/h
h, a, g, s = (d.temp_mos_1 * 10 / K, d.temp_mos_2 * 10 / K, d.temp_mos_3 * 10 / K, d.erpm.abs() / K)
ok = h > 0
if not ok.any():
    sys.exit('No speeds in this log: needs firmware 3, v18 and about 11 m of riding')
brk = d.q_axis_current < -20
for name, m in (('driving', ~brk), ('braking', brk)):
    for lo, hi in ((4, 10), (10, 20), (20, 50)):
        x = ok & m & a.between(lo, hi)
        if x.sum() > 5:
            print(f'{name} {lo}-{hi} km/h: {x.sum()} rows, Hall - averaged {(h - a)[x].mean():+.2f} km/h, '
                  f'spread {(h - a)[x].std():.2f}, Hall - VESC {(h - s)[x].mean():+.2f}')
big = ok & (g.abs() > 0.12 * a.clip(lower=5))
print('Moments where they differ by over 12 %:')
for i in d.index[big]:
    print(f'  row {i}: averaged {a[i]:.1f} Hall {h[i]:.1f} largest gap {g[i]:+.1f} km/h, {d.q_axis_current[i]:.0f} A')
