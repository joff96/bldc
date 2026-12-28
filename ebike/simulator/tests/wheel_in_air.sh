# wheel in the air: bike mass set to 0 grip, wheel only, with magnetic drag; v = start km/h
cd /home/claude/bldc/lispBM/lispBM/repl
f=$1
for p in "2.5 0.3" "4.0 0.3" "6.0 0.3" "2.5 0.6"; do set -- $p; echo -n "air wheel $1 kg, drag $2 A: "
bash /tmp/simt/run7.sh air /tmp/simt/c/$f.lisp "(def tend 16.0)(def hi 0.0)(def ta nil)(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 4 0.0)(pset 11 $1)(pset 12 $2)(pset 0 2.0)(defun scenario () {(var w (pget 4)) (if (> w hi) (setq hi w)) (if (and air (not ta)) (setq ta tm)) (if (> tm 15.99) (print (list \"C\" \"max kmh\" (* 3.6 hi) \"end\" (* 3.6 w) \"found at\" ta airs)))})" 2>&1 | grep -E '^\("C"|rror' | head -1; done
for sl in 0.0 0.3 0.6 1.0 1.5; do echo -n "road slope $sl m/s2: "
bash /tmp/simt/run7.sh air /tmp/simt/c/$f.lisp "(def tend 16.0)(def ta nil)(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 2 $sl)(pset 0 2.0)(defun scenario () {(if (and air (not ta)) (setq ta tm)) (if (> tm 15.99) (print (list \"C\" \"end kmh\" (* 3.6 (pget 0)) \"found\" ta airs)))})" 2>&1 | grep -E '^\("C"|rror' | head -1; done
