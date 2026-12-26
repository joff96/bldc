#!/bin/sh
# Usage: build.sh [path to this repository]
set -e
H=$(cd "$(dirname "$0")" && pwd); R=$(cd "${1:-$H/../..}" && pwd); cd "$R/lispBM/lispBM/repl"
cp repl_exts.c /tmp/repl_exts.orig.c
python3 - "$H/plant.inc" <<'P'
import sys
c=open(sys.argv[1]).read();s=open('repl_exts.c').read();k='  lbm_add_extension("rt", ext_rt);'
i=s.index('int init_exts') if 'int init_exts' in s else s.rindex('\n',0,s.rfind('{',0,s.index(k)))
s=s[:i]+'\n'+c+'\n'+s[i:]
s=s.replace(k,'  lbm_add_extension("plant", ext_plant);lbm_add_extension("pget", ext_pget);lbm_add_extension("pset", ext_pset);lbm_add_extension("get-rpm-hall", ext_rpm_hall);lbm_add_extension("get-hall-steps", ext_hall_steps);\n'+k)
open('repl_exts.c','w').write(s)
P
rm -f repl; CPATH="$R/motor" make FEATURES=64 repl || true; cp /tmp/repl_exts.orig.c repl_exts.c
test -x repl
