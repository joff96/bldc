# file: hard stop with moving sensor edge LS, magnets HB
H=/tmp/simt; cd /home/claude/bldc/lispBM/lispBM/repl
c(){ echo -n "$1 $2 shift$3 mag$4: "; bash $H/run7.sh ls $H/c/$1.lisp "(def tend 8.0)(def ct 0.0)(pset 6 6.0)(pset 7 $4)(pset 9 12.0)(pset 10 $3)(pset 0 9.0)(defun scenario () {(if (> tm 0.5) (setq bin 1.0)) $5 (if (and (> tm 1.0) (> (pget 0) 1.5) (> icmd -75.0)) (setq ct (+ ct loop-s))) (if (> tm 7.99) (print (list \"C\" \"releases\" slips \"s weak\" ct \"m\" (pget 2) \"hall count\" h-brake $6)))})" 2>&1 | grep -E '^\("C"|rror' | head -1; }
for f in $1; do for a in "0 2" "4 2" "7 2" "7 3"; do set -- $a; c $f dry $1 $2 '' "$X"; done; c $f gravel 7 2 '(pset 4 (if (= (mod (to-i (* tm 2)) 2) 0) 0.5 0.2))' "$X"; c $f loose 7 2 '(pset 4 0.25)' "$X"; done
