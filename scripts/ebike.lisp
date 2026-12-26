; brake_odo_v4.lisp - blended levers, brake to a stop and hold, odometer save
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

; Above low-erpm a pulled lever always gives full brake for that lever
; position. Below it, current = hill load + stop-gain * speed.
(def low-erpm 800.0)
(def stop-gain 0.15)     ; Amps per ERPM. Higher = firmer stop, may judder
(def est-speed 2.5)      ; Hill estimate speed. Lower = smoother, slower
(def smooth-s 0.05)      ; Smooths the brake current below low-erpm
(def erpm-per-as 14.0)   ; ERPM per second lost per amp, for bike and rider

; Rear wheel slip. Brake is let go only while the wheel is sliding, never
; for longer than slip-max-s, then comes back by itself.
(def slip-max-s 0.3)     ; Longest cut for one slip
(def regrip-share 0.5)   ; Brake returns at this share, then ramps up
(def max-decel 5000.0)   ; ERPM per second. A bike cannot slow faster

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
(def v-ref 0.0)          ; Estimated bike speed, ignoring wheel slip
(def slipping nil)
(def t-slip (systime))
(def slips 0)            ; Count, for the log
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
        (setq slipping nil)
        (setq v-ref (abs rpm-s))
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

(defun start-slip () {
        (setq slipping t)
        (setq slips (+ slips 1))
        (setq t-slip (systime))
})

; Spots a sliding wheel and always ends the cut by itself
(defun check-slip (r dt) {
        (var ra (abs r))
        (setq v-ref (- v-ref (* max-decel dt)))
        (if (< v-ref ra) (setq v-ref ra))

        (if slipping
            (if (or (> (secs-since t-slip) slip-max-s)
                    (and (> v-ref 400.0) (> ra (* 0.8 v-ref)))) {
                    (setq slipping nil)
                    (setq v-ref ra)
                    (setq v-est r)
                    (setq env (* env regrip-share))
            })
            (if (or (and (> v-ref 700.0)
                         (< ra (- (* 0.85 v-ref) 300.0)))
                    ; Brake is spinning the wheel the wrong way
                    (and (> ra 400.0) (< (* r brake-a) 0.0)))
                (start-slip)))
})

(defun brake-step (net dt) {
        (if (and (= mode 0) (< net 0.0)) (start-braking))

        ; Sum is back to zero or drive
        (if (and (= mode 1) (>= net 0.0)) {
                (setq mode 2)
                (setq drv 0.0)
        })

        (if (= mode 1) {
                (var r (get-rpm))
                (check-slip r dt)
                (if (not slipping) (estimate dt))
                (setq env (+ env (/ dt brake-ramp-s)))
                (if (> env (- net)) (setq env (- net)))
                (var lim (* env brake-scale (abs (conf-get 'l-current-min))))
                (if slipping
                    (setq brake-a 0.0)
                    (if (> (abs r) low-erpm)
                        {
                            (setq brake-a (if (> r 0.0) lim (- lim)))
                            (setq load-a 0.0)
                            (setq v-est r)
                        }
                        {
                            (var want (clamp (+ load-a (* stop-gain v-est))
                                (- lim) lim))
                            (setq brake-a (clamp (+ brake-a
                                (* (clamp (/ dt smooth-s) 0.0 1.0) (- want brake-a)))
                                (- lim) lim))
                        }))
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
(print "brake_odo_v4 running")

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
