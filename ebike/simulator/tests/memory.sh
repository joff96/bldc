H=/tmp/simt; cd /home/claude/bldc/lispBM/lispBM/repl
for f in $1; do for c in "clean 0.8" "gravel 0"; do set -- $c
 M=$([ $1 = clean ] && echo '(pset 4 0.8)' || echo '(pset 4 (if (= (mod (to-i (* tm 3)) 2) 0) 0.5 0.15))')
 for hp in 2750 2650 2550 2450 2350 2250; do
  O=$(HP=$((hp+620)) bash $H/runh.sh mm $H/c/$f.lisp "(def tend 14.0)(pset 6 6.0)(pset 7 2.0)(pset 9 12.0)(pset 0 9.0)(defun scenario () {(setq bin (if (and (> tm 0.5) (< tm 11.0)) 1.0 0.0)) $M (if (> tm 11.5) (if (< h-time 5.0) (setq h-time 9.0)))})" 2>&1)
  if echo "$O" | grep -q '("END"'; then R="$R $hp:ok"; else R="$R $hp:DIES($(echo "$O"|grep -oE 'out_of_memory|[a-z_]+_error'|head -1))"; fi
 done; echo "$f $1:$R"; R=; done; done
