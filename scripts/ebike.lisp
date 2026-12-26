; brake_odo_v2.lisp - blended levers, brake to a stop, odometer save
; Target: VESC firmware 7.00, FOC, Hall sensors, ADC app running,
;         throttle on ADC1, brake on ADC2.
;
; The levers sum like the stock ADC app (throttle minus brake). The stock
; app does all the driving. This script only takes over while the sum is
; a net brake.

; ---------------- Settings ----------------

(def brake-scale 1.0)    ; Share of your configured brake current at full lever
(def deadband 0.15)      ; Same as the deadband (hyst) in your ADC app
(def brake-ramp-s 0.25)  ; Seconds from no brake to full brake
(def drive-ramp-s 0.3)   ; Same as the positive ramp time in your ADC app

; Brake force is full down to ease-erpm, then eases to end-share of the
; lever at stop-erpm, then ramps out and stays out. 178 ERPM is 1 km/h.
(def ease-erpm 450.0)
(def stop-erpm 100.0)    ; Lower = brakes later, more risk of rocking back
(def end-share 0.5)      ; Higher = stronger at the end, with a firmer stop
(def out-ramp-s 0.12)    ; Seconds to ramp out at the stop
(def rearm-erpm 600.0)   ; Powered braking returns if it rolls off this fast

(def save-dist-m 100.0)  ; Save if at least this far since the last save
(def save-wait-s 3.0)    ; Must be still for this long first
(def still-erpm 50.0)    ; Counts as still below this
(def beep-on-save t)     ; Beep when the odometer is stored

; ---------------- State ----------------

(def loop-s 0.01)
(def mode 0)             ; 0 stock app, 1 braking, 2 stopped, 3 back to drive
(def env 0.0)            ; Net brake after the ramp
(def share 0.0)          ; Commanded share of full brake current
(def drv 0.0)            ; Drive ramp for the hand-back
(def dir 1.0)            ; Direction of travel when braking began
(def rpm-s 0.0)          ; Smoothed speed
(def rpm-low 0.0)        ; Lowest smoothed speed in this stop
(def far 0.0)            ; Furthest point reached in this stop
(def saved-dist 0.0)
(def still-since (systime))
(def still-dist (get-dist-abs))

(defun clamp (x lo hi)
    (if (< x lo) lo (if (> x hi) hi x)))

; Throttle minus brake, with the stock app's deadband
(defun net-lever (thr brk) {
        (var p (- thr brk))
        (if (< (abs p) deadband)
            0.0
            (if (> p 0.0)
                (/ (- p deadband) (- 1.0 deadband))
                (/ (+ p deadband) (- 1.0 deadband))))
})

(defun start-braking () {
        (setq mode 1)
        (setq env 0.0)
        (setq share 0.0)
        (setq dir (if (< rpm-s 0.0) -1.0 1.0))
        (setq rpm-low (abs rpm-s))
        (setq far (* dir (get-dist)))
        ; Already standing still, so there is nothing to brake
        (if (< rpm-low stop-erpm) (setq mode 2))
})

(defun brake-step (net) {
        (if (and (= mode 0) (< net 0.0)) (start-braking))

        ; Sum is back to zero or drive
        (if (and (or (= mode 1) (= mode 2)) (>= net 0.0)) {
                (setq mode 3)
                (setq drv 0.0)
        })

        (if (= mode 1) {
                (var v (* dir rpm-s))
                (var pos (* dir (get-dist)))

                ; Only ever follow the speed down. Hall speed is jumpy at a
                ; crawl, and following it both ways makes the brake pulse.
                (if (or (< v rpm-low) (> v (+ rpm-low 300.0)))
                    (setq rpm-low v))
                (if (> pos far) (setq far pos))

                ; Stopped: slow enough, or the wheel has begun to roll back
                (if (or (< rpm-low stop-erpm)
                        (< (* dir (get-rpm)) -50.0)
                        (< pos (- far 0.02)))
                    (setq mode 2))
        })

        (if (= mode 1) {
                (setq env (+ env (/ loop-s brake-ramp-s)))
                (if (> env (- net)) (setq env (- net)))
                (var x (clamp (/ (- rpm-low stop-erpm) (- ease-erpm stop-erpm)) 0.0 1.0))
                (setq share (* env (+ end-share (* x (- 1.0 end-share)))))
        })

        (if (= mode 2) {
                (setq share (- share (/ loop-s out-ramp-s)))
                ; Drop out at once if the wheel has started to turn back
                (if (or (< share 0.0)
                        (< (* dir (get-rpm)) 0.0)
                        (< (* dir (get-dist)) (- far 0.02)))
                    (setq share 0.0))
                (if (> (abs rpm-s) rearm-erpm) (start-braking))
        })

        (if (or (= mode 1) (= mode 2)) {
                (app-disable-output 200)
                (if (and (= mode 2) (= share 0.0))
                    (set-duty 0.0) ; Short the motor: a smooth, passive drag
                    (set-current (* -1.0 dir share brake-scale
                            (abs (conf-get 'l-current-min))) 0.1))
        })

        ; Ramp up to the lever sum, then give control back to the stock app
        (if (= mode 3)
            (if (< net 0.0)
                (start-braking)
                {
                    (setq drv (+ drv (/ loop-s drive-ramp-s)))
                    (if (>= drv net)
                        {
                            (setq mode 0)
                            (app-disable-output 0)
                        }
                        {
                            (app-disable-output 200)
                            (set-current-rel drv 0.1)
                        })
                }))
})

; ---------------- Odometer ----------------

(defun odo-step (thr brk) {
        (var dist (get-dist-abs))
        (if (< dist saved-dist) (setq saved-dist 0.0)) ; Trip was reset

        ; Any movement, throttle or brake restarts the wait
        (if (or (> mode 0)
                (> brk 0.05)
                (> thr 0.05)
                (> (abs rpm-s) still-erpm)
                (> (abs (- dist still-dist)) 0.2)) {
                (setq still-since (systime))
                (setq still-dist dist)
        })

        (if (and (>= (- dist saved-dist) save-dist-m)
                 (>= (secs-since still-since) save-wait-s)) {
                (if (store-backup) {
                        (setq saved-dist dist)
                        (print (str-from-n (sysinfo 'odometer) "Odometer saved: %d m"))
                        (if beep-on-save (foc-beep 1500 0.1 1.0))
                    }
                    (print "Odometer save failed, will retry"))
                (setq still-since (systime))
        })
})

; ---------------- Main loop ----------------

(sleep 1.0) ; Let the ADC app start
(print "brake_odo_v2 running")

(loopwhile t {
        (var thr (get-adc-decoded 0))
        (var brk (get-adc-decoded 1))
        (setq rpm-s (+ rpm-s (* 0.2 (- (get-rpm) rpm-s))))
        (brake-step (net-lever thr brk))
        (odo-step thr brk)
        (sleep loop-s)
})
