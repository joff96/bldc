H=/tmp/simt; cd /home/claude/bldc/lispBM/lispBM/repl
G='(def gl 1.0)(defun get-rpm-fast () (* gl (pget 6)))(def imp 0.0)(def cut 0.0)(defun trk () {(if (and (> tm 0.9) (> (pget 0) 1.5)) {(setq imp (+ imp (* loop-s (- icmd)))) (if (> icmd -75.0) (setq cut (+ cut loop-s)))}) (if (> tm (- tend 0.012)) (print (list "C" "s below 75A" cut "slips" slips "m" (- (pget 2) 0.0) "kmh" (* 3.6 (pget 0)))))})'
c(){ echo -n "$1 $3: "; bash $H/run7.sh cc$3 $H/c/$3.lisp "(def tend 7.0)$G(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 0 $2)(defun scenario () {(if (> tm 0.5) (setq bin 1.0)) $4 (trk)})" 2>&1 | grep -E '^\("C"|rror'|head -1; }
for f in v11off v12off; do
c glitch20 9.0 $f '(setq gl (if (< (mod tm 0.9) 0.02) 0.3 1.0))'
c glitch40 9.0 $f '(setq gl (if (< (mod tm 0.9) 0.04) 0.5 1.0))'
c hop15 9.0 $f '(pset 4 (if (< (mod tm 0.9) 0.015) 0.02 0.8))'
c gravel 8.0 $f '(pset 4 (if (= (mod (to-i (* tm 2)) 2) 0) 0.5 0.2))'
c gravelfast 8.0 $f '(pset 4 (if (= (mod (to-i (* tm 5)) 2) 0) 0.5 0.25))'
c loose 7.0 $f '(pset 4 0.25)'
c dry 9.0 $f '(pset 4 0.8)'
done
