#!/bin/sh
# Usage: build.sh <path to a vedderb/bldc release_7_00 checkout>
set -e
H=$(cd "$(dirname "$0")" && pwd); cd "$1/lispBM/lispBM/repl"
cp repl_exts.c /tmp/repl_exts.orig.c
python3 - "$H/plant.inc" <<'P'
import sys
c=open(sys.argv[1]).read();s=open('repl_exts.c').read();k='  lbm_add_extension("rt", ext_rt);'
i=s.index('int init_exts') if 'int init_exts' in s else s.rindex('\n',0,s.rfind('{',0,s.index(k)))
s=s[:i]+'\n'+c+'\n'+s[i:]
s=s.replace(k,'  lbm_add_extension("plant", ext_plant);lbm_add_extension("pget", ext_pget);lbm_add_extension("pset", ext_pset);\n'+k)
open('repl_exts.c','w').write(s)
P
make FEATURES=64 repl; cp /tmp/repl_exts.orig.c repl_exts.c
