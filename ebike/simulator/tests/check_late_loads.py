"""Lists words the firmware loads on first use. They fail after a power cycle unless
the script already used them in its very first pass after upload.
Usage: check_late_loads.py script.lisp   (run from the repo root)"""
import re, sys
SAFE = {'abs', 'defun', 'looprange', 'loopwhile'}  # used on every start
src = open('lispBM/lispBM/src/extensions/lbm_dyn_lib.c').read() + open('lispBM/lispif_vesc_extensions.c').read()
names = set(re.findall(r'"\((?:define|defun|defmacro)\s+\(?([^\s()"]+)', src))
code = re.sub(r';.*', '', open(sys.argv[1]).read())
bad = (set(re.findall(r'[^\s()\'"{}]+', code)) & names) - SAFE
print('FAIL ' + ' '.join(sorted(bad)) if bad else 'OK')
sys.exit(bool(bad))
