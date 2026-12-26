; brake_odo_v3.lisp - blended levers, brake to a stop and hold, odometer save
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

; Near zero, brake current = hill load + stop-gain * speed. The hill load
; is estimated live, so it settles at zero on the flat and holds on a hill.
(def stop-gain 0.20)     ; Amps per ERPM. Higher = firmer stop, may judder
(def est-speed 3.0)      ; Hill estimate speed. Lower = smoother, slower
(def erpm-per-as 14.0)   ; ERPM per second lost per amp, for bike and rider

(def save-dist-m 100.0)  ; Save if at least this far since the last save
(def save-wait-s 3.0)    ; Must be still for this long first
(def still-erpm 50.0)    ; Counts as still below this
(def beep-on-save t)     ; Beep when the odometer is stored

; ---------------- State ----------------

(def loop-s 0.01)
(def mode 0)             ; 0 stock app, 1 braking, 2 back to drive
(def env 0.0)            ; Net brake after the ramp
(def drv 0.0)            ; Drive ramp for the hand-back
(def rpm-s 0.0)          ; Lightly smoothed speed
(def v-est 0.0)          ; Estimated speed, smooth even at a crawl
(def load-a 0.0)         ; Estimated hill load, in motor amps
(def brake-a 0.0)        ; Brake current, positive opposes forward motion
(def authority 1.0)      ; Cut back if the wheel swings, e.g. off the ground
(def side 0)             ; Last clear direction of rotation
(def t-side (systime))
(def t-last (systime))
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
        (setq v-est rpm-s)
        (setq load-a 0.0)
        (setq brake-a 0.0)
        (setq authority 1.0)
        (setq side 0)
})

; Tracks speed and hill load together from the current being applied
(defun estimate (dt) {
        (var top (conf-get 'l-current-max))
        (var e (- (get-rpm) v-est))
        (var applied (clamp brake-a (- top) top))
        (setq v-est (+ v-est (* dt (+ (* erpm-per-as (- load-a applied))
                        (* 2.0 est-speed e)))))
        (setq load-a (clamp
                (+ load-a (* dt (/ (* est-speed est-speed e) erpm-per-as)))
                (- top) top))
})

; A bike cannot swing from 150 ERPM one way to 150 the other in 0.12 s.
; Only a wheel off the ground can, so then cut the brake right back.
(defun check-swing () {
        (var r (get-rpm))
        (var now (if (> r 150.0) 1 (if (< r -150.0) -1 0)))
        (if (not (= now 0)) {
                (if (and (= now (- side)) (< (secs-since t-side) 0.12)) {
                        (setq authority (* authority 0.3))
                        (setq v-est r)
                        (setq load-a 0.0)
                })
                (setq side now)
                (setq t-side (systime))
        })
})

(defun brake-step (net dt) {
        (if (and (= mode 0) (< net 0.0)) (start-braking))

        ; Sum is back to zero or drive
        (if (and (= mode 1) (>= net 0.0)) {
                (setq mode 2)
                (setq drv 0.0)
        })

        (if (= mode 1) {
                (estimate dt)
                (check-swing)
                (setq env (+ env (/ dt brake-ramp-s)))
                (if (> env (- net)) (setq env (- net)))
                (var lim (* env authority brake-scale
                        (abs (conf-get 'l-current-min))))
                (setq brake-a (clamp (+ load-a (* stop-gain v-est)) (- lim) lim))
                (app-disable-output 200)
                (set-current (- brake-a) 0.1)
        })

        ; Ramp up to the lever sum, then give control back to the stock app
        (if (= mode 2)
            (if (< net 0.0)
                (start-braking)
                {
                    (setq drv (+ drv (/ dt drive-ramp-s)))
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
(print "brake_odo_v3 running")

(loopwhile t {
        (var thr (get-adc-decoded 0))
        (var brk (get-adc-decoded 1))
        (setq rpm-s (+ rpm-s (* 0.2 (- (get-rpm) rpm-s))))
        (var dt (clamp (secs-since t-last) 0.002 0.05))
        (setq t-last (systime))
        (brake-step (net-lever thr brk) dt)
        (odo-step thr brk)
        (sleep loop-s)
})
