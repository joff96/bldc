cd /home/claude/bldc/lispBM/lispBM/repl; N=${1:-/tmp/simt/c/v9on.lisp}
r(){ bash /tmp/simt/run6.sh "$1" $N "$2" 2>&1 | grep -v Image | sed 's/f32//g;s/0000 / /g'; }
P='(if (= (mod (to-i (+ 0.5 (* tm 100))) 10) 0) (print (list tm "bike" (* 3.6 (pget 0)) "wheel" (* 3.6 (pget 4)) "A" icmd slips)))'
r slip "(def tend 3.2)(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 0 6.0)(defun scenario () {(if (> tm 0.5) (setq bin 1.0)) (pset 4 (if (and (> tm 1.0) (< tm 1.4)) 0.12 0.8)) (if (> tm 0.9) $P)})"
# worst no-brake time while grip is good, wheel >5km/h, lever full
W='(def zt 0.0)(def zmax 0.0)(defun watch () {(if (and (> tm 1.0) (> (pget 0) 1.5) (> icmd -20.0)) (setq zt (+ zt loop-s)) (setq zt 0.0)) (if (> zt zmax) (setq zmax zt)) (if (> tm (- tend 0.012)) (print (list "longest cut s" zmax "slips" slips "bike kmh" (* 3.6 (pget 0)))))})'
r twig "(def tend 5.0)$W(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 0 6.0)(defun scenario () {(if (> tm 0.5) (setq bin 1.0)) (pset 4 (if (and (> tm 1.5) (< tm 1.55)) 0.05 0.8)) (watch)})"
r dirt_descent "(def tend 12.0)$W(pset 2 1.6)(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 0 6.0)(defun scenario () {(if (> tm 0.5) (setq bin 1.0)) (pset 4 (if (= (mod (to-i (* tm 2)) 2) 0) 0.45 0.15)) (watch)})"
r loose_steady "(def tend 10.0)$W(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 0 8.0)(defun scenario () {(if (> tm 0.5) (setq bin 1.0)) (pset 4 0.2) (watch)})"
L='(def lo 99.0)(def hi -99.0)(def il 999.0)(def ih -999.0)(def pk2 0)(defun rec (t0) {(if (> tm t0) {(var k (* 3.6 (pget 0))) (if (< k lo) (setq lo k)) (if (> k hi) (setq hi k)) (if (< icmd il) (setq il icmd)) (if (> icmd ih) (setq ih icmd))}) (if (> tm (- tend 0.012)) (print (list "settled kmh" lo hi "A" il ih "shake N" (pget 5) "slips" slips)))})'
r flat "(def tend 8.0)$L(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 0 5.0)(defun scenario () {(if (> tm 0.5) (setq bin 1.0)) (rec 6.0)})"
r half "(def tend 9.0)$L(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 0 3.0)(defun scenario () {(if (> tm 0.5) (setq bin 0.55)) (rec 7.0)})"
r hill "(def tend 14.0)$L(pset 2 1.12)(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 0 3.0)(defun scenario () {(if (> tm 0.5) (setq bin 1.0)) (rec 9.0)})"
r hill_heavy "(def tend 14.0)$L(pset 1 140.0)(pset 2 0.9)(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 0 3.0)(defun scenario () {(if (> tm 0.5) (setq bin 1.0)) (rec 9.0)})"
r stallroll "(def tend 9.0)$L(pset 2 -1.0)(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 0 0.4)(defun scenario () {(if (> tm 1.2) (setq bin 1.0)) (rec 6.0)})"
