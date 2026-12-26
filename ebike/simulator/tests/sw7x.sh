cd /tmp/vescsrc/c_release_7_00/lispBM/lispBM/repl; F=$1
M='(def z0 nil)(def ts 0.0)(def tr 0.0)(def done nil)(defun met () {(if (and (not z0) (> tm 0.5)) (setq z0 (pget 2))) (var v (pget 0))(var w (pget 4)) (if (and z0 (not done) (> v 1.0)) {(setq tr (+ tr loop-s)) (if (< w (* 0.6 v)) (setq ts (+ ts loop-s)))}) (if (and z0 (not done) (< v 0.3)) {(setq done t) (print (list "R" "dist" (- (pget 2) z0) "lock" (/ ts tr)))}) (if (and (not done) (> tm (- tend 0.004))) {(setq done t) (print (list "R" "kmh" (* 3.6 (pget 0)) "lock" (/ ts tr)))})})'
g(){ bash /tmp/simt/run6.sh sw $F "(def tend $1)(pset 6 6.0)(pset 7 2.0)$M(pset 0 $2)(pset 2 $3)(defun scenario () {(if (> tm 0.5) (setq bin 1.0)) $4 (met)})" 2>&1 | grep -E '^\("R"|rror' | head -1 | sed 's/f32//g;s/"R" //'; }
A(){ echo "(pset 4 (if (= (mod (to-i (* tm $3)) 2) 0) $1 $2))"; }
echo " .25 $(g 14.0 7.0 0.0 '(pset 4 0.25)') .18 $(g 14.0 7.0 0.0 '(pset 4 0.18)') alt $(g 14.0 7.0 0.0 "$(A 0.5 0.2 4)")"
echo " steep $(g 12.0 6.0 1.6 "$(A 0.45 0.15 2)") loosehill $(g 10.0 6.0 0.8 "$(A 0.6 0.25 2)") steady-steep $(g 10.0 6.0 1.0 '(pset 4 0.3)')"
