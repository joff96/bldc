import sys
cfw=sys.argv[1]
s=open('/home/claude/vesc/ebike_v8.lisp').read()
def R(a,b):
  global s
  assert s.count(a)==1,(s.count(a),a);s=s.replace(a,b)
if cfw=='1':
  R("        (setq cyc-v (/ sum n))","        (setq cyc-v (abs (get-rpm-cfw)))");s=s.replace("(check-slip (get-rpm-fast)","(check-slip (get-rpm-cfw)")
i=s.index("(defun check-slip (r slow dt) {");j=s.index("(defun brake-step")
s=s[:i]+'''(def frn 0.0)(def ftick 0.0)(def fc 1.0)(def fnz 0.0)
(defun check-slip (r slow dt) {
  ; front wheel: 36 teeth, speed held between teeth, 1 percent error
  (setq ftick (+ ftick (* dt (pget 0))))
  (if (> ftick 0.06) {(setq ftick 0.0) (setq fnz (- 1.01 (* 0.02 (mod (to-i (* tm 997)) 2)))) (setq frn (* 638.6 fnz (pget 0)))})
  (if (< (pget 0) 0.1) (setq frn 0.0))
  (var sl (if (> frn 400.0) (/ (- frn cyc-v) frn) 0.0))
  (setq fc (clamp (- 1.0 (/ (- sl 0.05) 0.08)) 0.0 1.0))
  (setq grip (clamp (+ grip (* dt (if (> sl 0.05) -4.0 (if (< (abs slow) 300.0) 1.25 0.4)))) 0.1 1.0))
  (setq v-ref frn)
  (if (and (> (abs r) 400.0) (< (* r brake-a) 0.0) (> (abs slow) 250.0) (< (* slow brake-a) 0.0)) (setq fc 0.0))
})
'''+s[j:]
R("(var lim (* (if (< env grip) env grip) brake-scale","(var lim (* fc (if (< env grip) env grip) brake-scale")
open('/tmp/simt/c/var.lisp','w').write(s)
