import sys,re
base,cfw=sys.argv[1:3];s=open(f'/home/claude/vesc/ebike_{base}.lisp').read()
for kv in sys.argv[3:]:
  k,v=kv.split('=');s,n=re.subn(r'\(def '+k+r' [0-9.]+\)',f'(def {k} {v})',s);assert n==1,k
if cfw=='1':
  s=s.replace("        (setq cyc-v (/ sum n))","        (setq cyc-v (abs (get-rpm-cfw)))").replace("(check-slip (get-rpm-fast)","(check-slip (get-rpm-cfw)").replace("(def slip-share 0.15)","(def slip-share 0.12)").replace("(def slip-erpm 250.0)","(def slip-erpm 150.0)")
open('/tmp/simt/c/var.lisp','w').write(s)
