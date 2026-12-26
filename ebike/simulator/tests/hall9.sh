# file HA HB : dry road, full brake from 38 km/h; steady drag at ~13 km/h downhill
cd /home/claude/bldc/lispBM/lispBM/repl
M='(def ia 0.0)(def in 0)(def ih 0.0)(def inh 0)(def mnr 9999.0)(def mxr 0.0)(defun acc () (if (> tm 0.9) {(var k (* 3.6 (pget 0))) (if (> k 20.0) {(setq ih (- ih icmd)) (setq inh (+ inh 1))}) (if (and (< k 17.0) (> k 6.0)) {(setq ia (- ia icmd)) (setq in (+ in 1))})}))'
bash /tmp/simt/run6.sh h $1 "(def tend 11.0)$M(pset 6 $2)(pset 7 $3)(pset 9 12.0)(pset 0 9.0)(defun scenario () {(if (> tm 0.5) (setq bin 1.0)) (acc) (if (> tm 10.996) (print (list \"H\" \"A above20\" (/ ih inh) \"A 6-17kmh\" (/ ia in) \"slips\" slips \"kmh\" (* 3.6 (pget 0)))))})" 2>&1 | grep -E '^\("(H"|stop)|rror' | sort -u | tr '\n' ' ' | sed 's/f32//g'; echo
