; ebike_v21.lisp (v21.1) - throttle, coasting, braking to a stop, odometer save
; Target: VESC firmware 7.00, FOC, Hall sensors, ADC app running,
;         throttle on ADC1, brake on ADC2.
;
; The levers sum (throttle minus brake). While this script runs it does the
; driving and the braking. If it stops, the ADC app takes over in 0.2 s.

; ---------------- Settings ----------------

; Throttle. Full twist always asks for everything the battery limit allows
; at the present speed, so no part of the twist is dead.
(def drive-dead 0.05)    ; Twist ignored at the start
(def drive-soft 0.3)     ; 0 = linear, higher = gentler first part of the twist
(def drive-max-a 75.0)   ; Most motor current for driving
(def drive-batt-a 20.0)  ; Battery current at full throttle. Keep Battery Current
                         ; Max in the VESC at 30, as slow braking uses it too
(def drive-ramp-s 0.3)   ; Seconds from nothing to full current
; Throttle voltage under 0.4 or over 3 V = no drive

; Coasting. A small current hides most of the magnetic drag. Keep it below
; the motor current you measure with the wheel spinning freely.
(def coast-a 0.6)        ; Amps at low speed
(def coast-a-k 0.15)     ; Extra amps per 1000 ERPM (1000 is 5.6 km/h)
; Wheel in the air: the coasting current then speeds the wheel up by itself. A
; hill does the same to the bike, so while the speed is not falling the current
; is cut for 0.6 s, up to three times. Only a wheel in the air notices that.
(def air-drop 50.0)      ; ERPM lost in 0.4 s by the cut. More than this = air.
                         ; 9999 turns this off

; Brake
; Set Motor Current Max AND Motor Current Max Brake in the VESC to at least
; brake-max-a. Below about 17 km/h the VESC uses the first one for braking.
(def brake-max-a 90.0)   ; Motor current at full lever, at every speed
(def brake-batt-a 30.0)  ; Most current the brake may push into the battery
(def brake-full 0.95)    ; Lever reading that counts as full
(def brake-dead 0.15)    ; Lever ignored at the start
(def brake-ramp-s 0.4)   ; Seconds from no brake to full brake

; Above low-erpm a pulled lever always gives full brake for that lever
; position. Below it, current = hill load + stop-gain * speed.
(def low-erpm 800.0)
(def stop-gain 0.15)     ; Amps per ERPM. Higher = firmer stop, may judder
(def erpm-per-as 14.0)   ; ERPM per second lost per amp, for bike and rider

; Rear wheel slip. The brake lets go while the wheel is sliding, for
; 0.3 s at most. It returns at a share of the force that slipped, then
; builds back to full by itself. It never waits for the lever.
(def abs-on t)           ; nil = the wheel may lock, and is held locked
; With abs-on nil the brake builds in 0.2 s instead of brake-ramp-s
(def lock-gain 2900.0)   ; Same: amps per metre the locked wheel is dragged round
(def lock-damp 0.15)     ; Same: amps per ERPM, stops it bouncing
(def lock-erpm 1000.0)   ; Same: hold once the wheel is slower than this
; Slip is spotted with the corrected Hall speed (ebike firmware 2 or 3). With the
; backup speed on other firmware, and until the Hall steps are learned.
(def hall-share 0.16)    ; Wheel this much slower than the bike = sliding
(def hall-erpm 110.0)    ; Plus this margin. Raise both if it cuts on dry road
(def regrip-share 0.45)   ; Come back at this share of the force that slipped
(def small-share 0.6)    ; Same, after a small slip: the wheel slowed by less than
                         ; 25 %. The brake is never limited below 25 % of full
(def grip-build-s 2.5)   ; Seconds to build from nothing to full again
; A single slip is mostly a bump on a road with good grip: come straight back
; to this share of the force that slipped. Not if there was another slip less
; than 1 s before, as on gravel. Then regrip-share applies.
(def solo-share 0.9)
; Steep hills: while braking, the slowing is compared with what the motor
; current should give. The missing part is the pull of the hill, in amps.
(def hill-a 40.0)        ; More than this = hill, less than half = flat again
(def hill-share 0.75)    ; On a hill, instead of regrip-share
(def hill-build-s 1.0)   ; On a hill, instead of grip-build-s
(def grip-hold-s 0.8)    ; Same, once nearly stopped, so it holds on a hill
(def grip-memory-s 6.0)  ; Same, between brake pulls, so it remembers slick ground

; The odometer is saved, with a beep, after 3 s still if 100 m or more were ridden

; Values saved from the app page replace the ones above. 21 = saved for v21
(if (eq (eeprom-read-i 40) 21) {
        (setq coast-a (eeprom-read-f 41))
        (setq coast-a-k (eeprom-read-f 42))
        (setq drive-soft (eeprom-read-f 43))
        (setq drive-batt-a (eeprom-read-f 44))
        (setq drive-ramp-s (eeprom-read-f 45))
        (setq brake-ramp-s (eeprom-read-f 46))
        (setq stop-gain (eeprom-read-f 47))
        (setq solo-share (eeprom-read-f 48))
        (setq small-share (eeprom-read-f 49))
        (setq regrip-share (eeprom-read-f 50))
        (setq grip-build-s (eeprom-read-f 51))
})

; Words only the app page uses, under Debug. After a power cycle the firmware does
; not accept words it has not seen in the script
'(l-in-current-max l-in-current-min
    l-abs-current-max l-max-duty foc-motor-l foc-sl-erpm foc-sl-erpm-start
    foc-hall-t0 foc-hall-t1 foc-hall-t2 foc-hall-t3 foc-hall-t4 foc-hall-t5
    foc-hall-t6 foc-hall-t7 fw-ver hw-name git-hash)

; ---------------- State ----------------

(def loop-s 0.005)
(def braking nil)
(def env 0.0)            ; Net brake after the ramp
(def drive-a 0.0)        ; Drive current
(def rpm-f 0.0)          ; Speed for the battery sum
(def vin-f (get-vin))    ; Battery voltage, very slow so sag cannot hunt
(def armed nil)          ; Throttle must be seen released once first
; Real resistance is higher than the detected one and rises with heat, so it
; is measured slowly while driving. Starts 30 percent above the detected one.
(def motor-r0 (* 0.001 (conf-get 'foc-motor-r)))          ; Stored in mOhm
(def motor-r (* 1.3 motor-r0))
(def hill nil)
(def hills 0)            ; Times a steep hill was found
(def hill-v 0.0)         ; Speed when this measurement began
(def hill-as 0.0)        ; Amp seconds of braking since then
(def hill-p 0.0)         ; Pull measured last time
(def hill-n -1.0)        ; Seconds measured, negative = waiting
(def motor-flux (* 0.001 (conf-get 'foc-motor-flux-linkage))) ; In mWb
(def rpm-s 0.0)          ; Lightly smoothed speed
(def v-est 0.0)          ; Estimated speed, smooth even at a crawl
(def load-a 0.0)         ; Estimated hill load, in motor amps
(def brake-a 0.0)        ; Brake current, positive opposes forward motion
(def v-ref 0.0)          ; Estimated bike speed, ignoring wheel slip
(def slipping nil)
(def low-n 0)            ; Loops in a row that looked like slip
(def lock-m nil)         ; Where the wheel is held, in metres. nil = not locked
(def locks 0)
(def last-slip nil)      ; Bike ERPM, wheel ERPM and amps when it let go
(def air nil)            ; Wheel in the air: no coasting current
(def airs 0)
(def air-t -0.5)         ; Clock of the check
(def air-n 0)
(def air-v 0.0)
(def air-s 0.0)          ; Speed change with the current on
; Needs ebike firmware 2. Earlier ones read false dips under hard braking.
(def has-log (eq (first (trap (log-speeds 0.0 0.0))) 'exit-ok)) ; Firmware 3
(def has-hall (and (eq (first (trap (get-rpm-hall))) 'exit-ok)
        (> (length (get-hall-steps)) 9)))
(def hall-fit nil)       ; Steps learned and even enough, checked at each brake pull
(def hall-on nil)        ; Corrected speed in use right now
(def told t)             ; Totals printed since the last ride
(def wheel-v 0.0)        ; Fast wheel speed, signed
(def cyc-avg 0.0)        ; Backup speed
(def cyc-v 0.0)          ; Wheel speed used to spot slip
(def slip-g 1.0)         ; Brake share in use when the slip began
(def solo nil)           ; This slip is a single one
(def slip-low 1.0)       ; Lowest wheel speed in this slip, as a share of the bike
(def spin 0.0)           ; Smoothed wheel acceleration, ERPM per second
(def ra-last 0.0)
(def grip 1.0)           ; Brake limit after a slip, climbs back to 1
(def t-slip (systime))
(def slips 0)            ; Count, for the log
(def t-last (systime))
(def saved-dist 0.0)
(def still-since (systime))

(defun clamp (x lo hi)
    (if (< x lo) lo (if (> x hi) hi x)))

(defun near (x to k) (+ x (* k (- to x)))) ; Moves x part of the way

; Throttle minus brake, each side with its own dead start
(defun net-lever (thr brk) {
        (var p (- thr brk))
        (if (> p drive-dead)
            (/ (- p drive-dead) (- 1.0 drive-dead))
            (if (< p (- brake-dead))
                (clamp (/ (+ p brake-dead) (- brake-full brake-dead)) -1.0 0.0)
                0.0))
})

; ---------------- Drive ----------------

(defun emf (erpm) (* motor-flux erpm 0.10472)) ; Motor voltage at this speed

; Motor current that takes amps from the battery at this speed. Negative = puts
; amps in. Then nil if even the strongest braking makes less than that
(defun batt-i (erpm amps) {
        (var bemf (emf erpm))
        (var d (+ (* bemf bemf) (* 2.667 motor-r vin-f amps)))
        (if (> d 0) (/ (- (sqrt d) bemf) (* 2.0 motor-r)) nil)
})

; Resistance that explains the battery power now being used. Takes seconds to
; change, so it cannot make a feedback loop.
(defun learn-r (dt) {
        (var i (get-current))
        (if (and (> i 25) (> drive-a 25) (> rpm-f 1000)) {
                (var r (/ (- (/ (* (get-current-in) (get-vin)) (* 1.5 i))
                        (emf rpm-f)) i))
                (setq motor-r (near motor-r (clamp r motor-r0 (* 2.5 motor-r0)) (/ dt 3.0)))
        })
})

; Fades in from 4 to 8 km/h, forwards only, off if the brake is touched
(defun coast-current (brk)
    (if (and (> rpm-s 700) (< brk 0.05))
        (* (clamp (/ (- rpm-s 700.0) 700.0) 0.0 1.0)
            (+ coast-a (* coast-a-k (/ rpm-s 1000.0))))
        0.0))

; Returns the coasting current to use. Odd air-n = current cut. Each part takes
; 0.6 s, the speed change is taken over the last 0.4 s of it
(defun coast-check (idle dt) {
        (setq air-t (+ air-t dt))
        (if (> air-t 0.6) {
                (var s (- rpm-s air-v))
                (setq air-t 0.0)
                (if (= (mod air-n 2) 0) {
                        (setq air-s s)
                        (setq air-n (if (> s -12) (+ air-n 1) 0))
                    }
                    (if (> (- air-s s) air-drop) (setq air-n (+ air-n 1)) {
                        (setq air-n 0)
                        (setq air-t -4.0) ; On the road: leave it for a while
                    }))
                (if (> air-n 5) {
                        (setq air t)
                        (setq airs (+ airs 1))
                        (setq air-n 0)
                })
        })
        (if (< air-t 0.2) (setq air-v rpm-s))
        (if (or air (= (mod air-n 2) 1)) 0.0 idle)
})

(defun air-reset () {
        (setq air nil)
        (setq air-n 0)
        (setq air-t -0.5)
})

(defun drive-step (net thr brk dt) {
        (var top (conf-get 'l-current-max))
        (if (> top drive-max-a) (setq top drive-max-a))
        (learn-r dt)
        (var volts (get-adc 0))
        (var ok (and (> volts 0.4) (< volts 3)))
        (if (and ok (< thr drive-dead)) (setq armed t))
        (var want 0.0)
        (if (and ok armed (> net 0))
            (setq want (* (clamp (batt-i rpm-f drive-batt-a) 0.0 top)
                    (+ (* net (- 1.0 drive-soft)) (* drive-soft net net)))))
        (var idle (coast-current brk))
        (if (or (> want 0) (> brk 0.05)) (air-reset)
            (if (> idle 0) (setq idle (coast-check idle dt))))
        (setq drive-a (clamp (if (< want idle) idle want)
            (- drive-a (* top (/ dt 0.1)))
            (+ drive-a (* top (/ dt drive-ramp-s)))))
        (app-disable-output 200)
        (if (> drive-a 0)
            (set-current drive-a 0.1)
            (set-current 0.0))
})

; ---------------- Brake ----------------

(defun brake-top () {
        (var m (abs (conf-get 'l-current-min)))
        (if (> m brake-max-a) (setq m brake-max-a))
        ; Only matters at high speed, lower down it never gets there
        (var i (batt-i (abs rpm-s) (- brake-batt-a)))
        (if (and i (< (- i) m)) (setq m (- i)))
        m
})

; Pull of the hill over 0.3 s. Waits 0.25 s after a slip, as the smoothed speed
; needs that long to catch up.
(defun check-hill (r dt) {
        (if (or slipping (< r low-erpm)) (setq hill-n -0.25) (setq hill-n (+ hill-n dt)))
        (if (< hill-n (* 1.5 dt)) {
                (setq hill-v r)
                (setq hill-as 0.0)
        })
        (setq hill-as (+ hill-as (* dt brake-a)))
        (if (> hill-n 0.3) {
                (var pull (/ (- hill-as (/ (- hill-v r) erpm-per-as)) hill-n))
                ; A wheel that regrips also speeds up. Above 80 A: believe it the
                ; second time only
                (if hill
                    (if (< pull (* 0.5 hill-a)) (setq hill nil))
                    (if (> (if (< pull 80) pull hill-p) hill-a) {
                        (setq hill t)
                        (setq hills (+ hills 1))
                    }))
                (setq hill-p pull)
                (setq hill-n 0.0)
        })
})

(defun start-braking () {
        (setq hill nil)
        (setq hill-n 0.0)
        (setq braking t)
        (setq lock-m nil)
        (air-reset)
        (setq hall-fit (and has-hall (get-rpm-hall)
                (< (ix (get-hall-steps) 6) 10)))      ; Degrees. Less even magnets: use the backup
        (setq drive-a 0.0)
        (setq env 0.0)
        (setq v-est rpm-s)
        (setq load-a 0.0)
        (setq brake-a 0.0)
        (setq slipping nil)
        (setq spin 0.0)
        (setq ra-last (abs wheel-v))
        (setq v-ref cyc-v)
})

; Tracks speed and hill load together from the current being applied
(defun estimate (dt) {
        (var top (conf-get 'l-current-max))
        (var e (- (get-rpm) v-est))
        (var applied (clamp brake-a (- top) top))
        (setq v-est (+ v-est (* dt (+ (* erpm-per-as (- load-a applied))
                        (* 5.0 e)))))
        (setq load-a (clamp
                (+ load-a (* dt (/ (* 2.5 2.5 e) erpm-per-as)))
                (- top) top))
})

; Brake limit climbs back, s = seconds from nothing to full
(defun regrow (dt s) (setq grip (clamp (+ grip (/ dt s)) 0.25 1.0)))

(defun start-slip () {
        (setq slip-g (clamp env 0.0 grip))
        (setq solo (> (secs-since t-slip) 1))
        (setq slip-low 1.0)
        (setq grip (* slip-g regrip-share)) ; Kept if the lever is let go mid-slip
        (setq slipping t)
        (setq slips (+ slips 1))
        (setq low-n 0)
        (setq last-slip (list v-ref cyc-v brake-a))
        (setq t-slip (systime))
})

; Backup speed: the fast reading ripples, as the Hall sensors are not spaced
; evenly. Smoothed over one Hall cycle, which lasts 60 / ERPM seconds
(defun backup-speed (dt) {
        (setq cyc-avg (near cyc-avg (abs (get-rpm-fast))
                (clamp (* dt (/ (clamp cyc-avg 300.0 9000.0) 60)) 0.0 1.0)))
        (setq cyc-v cyc-avg)
})

; Reads the corrected speed. It is nil until the firmware has learned the Hall
; steps, about 11 m of steady riding after each start. Until then the backup is used.
(defun hall-speed () {
        (var h (if has-hall (get-rpm-hall) nil))
        (setq hall-on (and hall-fit h))
        (if has-log (log-speeds (if h (abs h) 0.0) cyc-avg)) ; For the ride log
        (if hall-on { (setq cyc-v (abs h)) h } (get-rpm-fast))
})

; Totals since power-on, printed at each stop
(defun hall-report () {
        (setq told t)
        (print (list "brake releases" slips "hills" hills "air" airs "locks" locks "used" (if hall-fit "hall" "normal")))
        (if has-hall (print (list "hall steps" (get-hall-steps))))
})

; Spots a sliding wheel and always ends the cut by itself
(defun check-slip (r slow dt) {
        (var ra (abs r))
        (setq spin (near spin (/ (- ra ra-last) dt) 0.5))
        (setq ra-last ra)
        ; A bike cannot slow faster than 5000 ERPM per second. 1500 while it slides
        (setq v-ref (- v-ref (* (if slipping 1500.0 5000.0) dt)))
        ; A bike cannot speed up this fast either, so one high reading is not believed
        (if (< v-ref cyc-v)
            (setq v-ref (clamp cyc-v 0.0 (+ v-ref (* 10000.0 dt)))))
        (setq low-n (if (and abs-on (> v-ref 700)
                    (> (- v-ref cyc-v) (if hall-on
                            (+ (* hall-share v-ref) hall-erpm)
                            (+ (* 0.15 v-ref) 250))))
                (+ low-n 1) 0))

        (if (not slipping) (regrow dt
                (if (< (abs slow) 300) grip-hold-s
                    (if hill hill-build-s grip-build-s))))

        (if slipping {
            (var q (/ cyc-v (+ v-ref 1.0)))
            (if (< q slip-low) (setq slip-low q))
            (if (or (> (secs-since t-slip) 0.3)
                    ; Rolling again: it has stopped speeding up
                    (and (> (secs-since t-slip) 0.03)
                         (> ra (* 0.5 v-ref))
                         (< spin 9000))) {
                    (setq slipping nil)
                    (setq grip (* slip-g (if solo solo-share (if hill hill-share
                        (if (> slip-low 0.75) small-share regrip-share)))))
                    (setq v-ref cyc-v)
                    (setq v-est r)
            })}
            ; From 8.5 to 15 km/h a slip must last 3 loops (15 ms), unless it is deep
            (if (or (> low-n (if (and (< v-ref 2700) (> v-ref 1500)
                            (> cyc-v (* 0.6 v-ref))) 2 0))
                    ; Brake is spinning the wheel the wrong way
                    (and abs-on (> ra 400) (< (* r brake-a) 0)
                         (> (abs slow) 250) (< (* slow brake-a) 0)))
                (start-slip)))
})

; Without ABS: holds a locked wheel like a disc brake would. The further the
; ground drags it round, the more current, up to lim. Then the hold point is
; dragged along. Starts when the wheel all but stops while the bike rolls on.
(defun lock-step (lim) {
        (var x (get-dist))
        (if (and (not lock-m) (> v-ref (+ cyc-v 600.0)) (< cyc-v lock-erpm)) {
                (setq lock-m x)
                (setq locks (+ locks 1))
        })
        (if (and lock-m (> cyc-v 1800)) (setq lock-m nil)) ; Rolls again
        (if lock-m {
                (var room (/ lim lock-gain))
                (setq lock-m (clamp lock-m (- x room) (+ x room)))
                (setq brake-a (clamp (+ (* lock-gain (- x lock-m))
                            (* lock-damp wheel-v)) (- lim) lim))
                (setq v-est 0.0)
        })
        lock-m
})

(defun brake-step (net dt) {
        (if (not braking) (start-braking))
        (var r (get-rpm))
        (check-slip wheel-v r dt) ; The normal reading lags by 60 ms
        (check-hill (abs r) dt)
        (if (not slipping) (estimate dt))
        (setq env (clamp (+ env (/ dt (if abs-on brake-ramp-s 0.2)))
                0.0 (- net)))
        (var lim (* (clamp env 0.0 (if abs-on grip 1.0)) (brake-top)))
        (if slipping (setq brake-a 0.0)
          (if (or abs-on (not (lock-step lim)))
            (if (> (abs r) low-erpm)
                {
                    (setq brake-a (if (> r 0) lim (- lim)))
                    (setq load-a 0.0)
                    (setq v-est r)
                }
                {
                    (var want (clamp (+ load-a (* stop-gain v-est))
                        (- lim) lim))
                    (setq brake-a (clamp (near brake-a want
                        (clamp (/ dt 0.05) 0.0 1.0)) (- lim) lim))
                })))
        (app-disable-output 200)
        (set-current (- brake-a) 0.1)
})

; ---------------- Odometer ----------------

(defun odo-step (thr brk) {
        (var d (- (get-dist-abs) saved-dist))
        (if (< d 0) (setq saved-dist 0.0)) ; Trip was reset
        (var v (abs rpm-s))
        (if (> v 700) (setq told nil))
        ; Any movement, throttle or brake restarts the wait
        (if (or braking (> brk 0.05) (> thr 0.05) (> v 50))
            (setq still-since (systime)))
        (var still (secs-since still-since))
        (if (and (not told) (> still 1)) (hall-report))
        (if (and (>= d 100) (> still 3)) {
                (if (store-backup) {
                        (setq saved-dist (get-dist-abs))
                        (print (str-from-n (sysinfo 'odometer) "Odometer saved: %d m"))
                        (foc-beep 1500 0.1 1.0)
                })
                (setq still-since (systime))
        })
})

; ---------------- Main loop ----------------

(sleep 1.0) ; Let the ADC app start
(print "ebike_v21.1 running")
(if (or (< (conf-get 'l-current-max) brake-max-a)
        (< (abs (conf-get 'l-current-min)) brake-max-a))
    (print "NOTE: a VESC motor current limit is below brake-max-a"))

(loopwhile t {
        (var thr (get-adc-decoded 0))
        (var brk (get-adc-decoded 1))
        (setq rpm-s (near rpm-s (get-rpm) 0.1))
        (var dt (clamp (secs-since t-last) 0.002 0.05))
        (setq t-last (systime))
        (setq rpm-f (near rpm-f (abs rpm-s) 0.1))
        (setq vin-f (near vin-f (get-vin) 0.0025))
        (backup-speed dt)
        (setq wheel-v (hall-speed))
        (var net (net-lever thr brk))
        (if (< net 0)
            (brake-step net dt)
            {
                (setq braking nil)
                (regrow dt grip-memory-s)
                (drive-step net thr brk dt)
        })
        (odo-step thr brk)
        (sleep loop-s)
})
