; brake_odo.lisp - smooth brake to zero + odometer save
; Target: VESC firmware 7.00, FOC, Hall sensors, ADC app running,
;         throttle on ADC1, brake on ADC2.

; ---------------- Settings ----------------

; Share of your configured motor brake current used at full lever.
; Start at 0.3. Go to 1.0 only after stand and slow-ride tests.
(def brake-scale 0.3)

; Below this ERPM brake current fades in proportion to speed.
; Higher = smoother, softer final stop. Raise it if it judders or rocks back.
; Too low will judder, as Hall sensors are coarse at a crawl.
(def fade-erpm 500.0)

(def brake-ramp-s 0.25)  ; Seconds from no brake to full brake
(def lever-on 0.05)      ; Brake starts above this (0 to 1)
(def lever-off 0.03)     ; Brake ends below this
(def throttle-off 0.05)  ; Throttle counts as released below this

(def save-dist-m 100.0)  ; Save if at least this far since the last save
(def save-wait-s 3.0)    ; Must be still for this long first
(def still-erpm 50.0)    ; Counts as still below this
(def beep-on-save t)     ; Beep when the odometer is stored

; ---------------- State ----------------

(def loop-s 0.01)
(def braking nil)
(def env 0.0)              ; Lever amount after the ramp
(def cmd-a 0.0)            ; Last commanded current, for logging
(def saved-dist 0.0)       ; Trip distance at the last save
(def still-since (systime))
(def still-dist (get-dist-abs))

(defun clamp (x lo hi)
    (if (< x lo) lo (if (> x hi) hi x)))

; Full-lever current. Read each time so profile changes are followed.
(defun max-brake-a ()
    (* (abs (conf-get 'l-current-min)) (clamp brake-scale 0.0 1.0)))

; ---------------- Brake ----------------

(defun brake-step (brk thr) {
        (if (> brk lever-on) (setq braking t))

        (if (and braking (< brk lever-off)) {
                (setq env 0.0)
                (setq cmd-a 0.0)
                (app-disable-output 200)
                (set-current 0.0)
                ; Only give control back once the throttle is released. The
                ; ADC app skips its ramp after being disabled, so a held
                ; throttle would come back as a jolt.
                (if (< thr throttle-off) {
                        (setq braking nil)
                        (app-disable-output 0)
                })
        })

        (if (and braking (>= brk lever-off)) {
                ; Expires by itself, so the ADC app resumes if this script stops
                (app-disable-output 200)

                ; Ramp the lever up, but follow it down at once
                (setq env (+ env (/ loop-s brake-ramp-s)))
                (if (> env brk) (setq env brk))

                ; Always opposes motion, and is zero at zero speed
                (setq cmd-a (* -1.0 env (max-brake-a)
                        (clamp (/ (get-rpm) fade-erpm) -1.0 1.0)))
                (set-current cmd-a 0.1)
        })
})

; ---------------- Odometer ----------------

(defun odo-step (brk thr) {
        (var dist (get-dist-abs))

        ; The trip counter was reset
        (if (< dist saved-dist) (setq saved-dist 0.0))

        ; Any movement, throttle or brake restarts the wait
        (if (or braking
                (> brk lever-off)
                (> thr throttle-off)
                (> (abs (get-rpm)) still-erpm)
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
(print "brake_odo running")

(loopwhile t {
        (var brk (get-adc-decoded 1))
        (var thr (get-adc-decoded 0))
        (brake-step brk thr)
        (odo-step brk thr)
        (sleep loop-s)
})
