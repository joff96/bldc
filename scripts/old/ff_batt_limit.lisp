; ff_batt_limit.lisp - feed-forward battery current limit (test script)
; Target: VESC firmware 7.00, FOC.
; Works out the motor current that should draw target-in-a from the battery
; at the present speed, and caps motor current there. It never reads the
; measured battery current, so there is no fast loop to oscillate.
; The normal battery limit stays on as the backstop.

; ---------------- Settings ----------------
(def target-in-a 22.0)   ; Keep below Battery Current Max (yours is 25)
(def motor-r 0.070566)   ; Ohm, from your motor config
(def motor-flux 0.0256558) ; Wb, from your motor config
(def min-scale 0.2)      ; Never cut motor current below this share

; ---------------- State ----------------
(def loop-s 0.005)
(def max-a (conf-get 'l-current-max))
(def rpm-f 0.0)
(def vin-f (get-vin))
(def ff-a max-a)
(def n 0)

; Solves 1.5 * (R * i^2 + flux * w * i) = vin * target-in-a for i
(defun ff-current (erpm vin) {
        (var bemf (* motor-flux erpm 0.10472)) ; ERPM to electrical rad/s
        (var p (/ (* vin target-in-a) 1.5))
        (/ (- (sqrt (+ (* bemf bemf) (* 4.0 motor-r p))) bemf)
           (* 2.0 motor-r))
})

(defun ff-step () {
        (var r (get-rpm))
        (if (< r 0.0) (setq r (- r)))
        (setq rpm-f (+ rpm-f (* 0.1 (- r rpm-f))))
        ; Very slow, so battery sag cannot form a loop
        (setq vin-f (+ vin-f (* 0.005 (- (get-vin) vin-f))))
        (setq ff-a (ff-current rpm-f vin-f))
        (var s (/ ff-a max-a))
        (if (> s 1.0) (setq s 1.0))
        (if (< s min-scale) (setq s min-scale))
        (conf-set 'l-current-max-scale s)
})

(print "ff_batt_limit running")
(loopwhile t {
        (ff-step)
        (setq n (+ n 1))
        (if (>= n 200) {
                (setq n 0)
                (print (list "erpm" rpm-f "cap A" ff-a "battery A" (get-current-in)))
        })
        (sleep loop-s)
})
