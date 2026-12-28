# stock firmware: the three custom words do not exist
cd /home/claude/bldc/lispBM/lispBM/repl
for f in $*; do sed 's/get-rpm-hall/no-such-a/g;s/get-hall-steps/no-such-b/g;s/log-speeds/no-such-c/g' /tmp/simt/c/$f.lisp > /tmp/simt/c/stk.lisp; echo "== $f"
bash /tmp/simt/run7.sh stk /tmp/simt/c/stk.lisp "(def tend 14.0)(pset 6 6.0)(pset 7 2.0)(pset 0 8.0)(defun scenario () {(pset 4 (if (< tm 1.5) 0.2 0.8)) (setq bin (if (and (> tm 0.6) (< tm 8.0)) 1.0 0.0))})" | cut -c1-200 | grep -v Image | tail -14; done
