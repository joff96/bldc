; ebike_v19.lisp - throttle, coasting, braking to a stop, odometer save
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
(def drive-fall-s 0.1)   ; Seconds from full current to nothing
(def thr-min-v 0.4)      ; Throttle voltage outside these = no drive
(def thr-max-v 3.0)

; Coasting. A small current hides most of the magnetic drag. Keep it below
; the motor current you measure with the wheel spinning freely.
(def coast-on t)
(def coast-a 0.6)        ; Amps at low speed
(def coast-a-k 0.15)     ; Extra amps per 1000 ERPM (1000 is 5.6 km/h)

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
(def est-speed 2.5)      ; Hill estimate speed. Lower = smoother, slower
(def smooth-s 0.05)      ; Smooths the brake current below low-erpm
(def erpm-per-as 14.0)   ; ERPM per second lost per amp, for bike and rider

; Rear wheel slip. The brake lets go while the wheel is sliding, for
; slip-max-s at most. It returns at a share of the force that slipped, then
; builds back to full by itself. It never waits for the lever.
(def abs-on t)           ; nil turns slip release off, for comparing
; t = spot slip with the corrected Hall speed (needs ebike firmware 2),
; nil = with the averaged speed, like v8 to v15.
(def use-hall t)
(def hall-share 0.16)    ; Like slip-share and slip-erpm, for the corrected speed
(def hall-erpm 110.0)
(def hall-scatter 10.0)   ; Degrees. Magnets less even than this: stay with v8
(def slip-max-s 0.3)     ; Longest cut for one slip
(def slip-share 0.15)    ; Wheel this much slower than the bike = sliding
(def slip-erpm 250.0)    ; Plus this margin. Raise both if it cuts on dry road
(def regrip-share 0.45)   ; Come back at this share of the force that slipped
(def small-share 0.6)    ; Same, after a small slip: the wheel slowed by less than
(def small-slip 0.25)    ; this part. Deeper slips come back at regrip-share
(def grip-min 0.25)      ; Never limit the brake below this share of full
(def grip-build-s 2.5)   ; Seconds to build from nothing to full again
; After a slip the brake first climbs quickly to this share of the force that
; slipped, then carries on at grip-build-s to feel for more grip.
(def near-share 0.7)
(def near-s 0.8)         ; Seconds from nothing to full for that first climb
(def near-gap-s 1.0)     ; Only if the slip before was longer ago, so not on slick ground
; Steep hills: while braking, the slowing is compared with what the motor
; current should give. The missing part is the pull of the hill, in amps.
(def hill-a 40.0)        ; More than this = hill, less than half = flat again
(def hill-share 0.75)    ; On a hill, instead of regrip-share
(def hill-build-s 1.0)   ; On a hill, instead of grip-build-s
(def grip-hold-s 0.8)    ; Same, once nearly stopped, so it holds on a hill
(def grip-memory-s 6.0)  ; Same, between brake pulls, so it remembers slick ground
(def max-decel 5000.0)   ; ERPM per second. A bike cannot slow faster
(def slide-decel 1500.0) ; Same, used while the wheel is sliding

(def save-dist-m 100.0)  ; Save if at least this far since the last save
(def save-wait-s 3.0)    ; Must be still for this long first
(def still-erpm 50.0)    ; Counts as still below this
(def beep-on-save t)     ; Beep when the odometer is stored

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
; Needs ebike firmware 2. Earlier ones read false dips under hard braking.
(def has-log (eq (first (trap (log-speeds 0.0 0.0))) 'exit-ok)) ; Firmware 3
(def has-hall (and (eq (first (trap (get-rpm-hall))) 'exit-ok)
        (> (length (get-hall-steps)) 9)))
(def dip 0.0)            ; Closest to a release in this 0.5 s, 1 = releases
(def dip-max 0.0)        ; Same for all braking without a slip
(def dip-t (systime))
(def hall-fit nil)       ; Steps learned and even enough, checked at each brake pull
(def hall-on nil)        ; Corrected speed in use right now
(def h-ref 0.0)          ; Check: bike speed as the corrected speed sees it
(def h-time 0.0)         ; Check: seconds measured while not braking
(def h-shown 0.0)
(def wheel-v 0.0)        ; Fast wheel speed, signed
; Wheel speed averaged over one full Hall cycle. The Hall sensors are not
; spaced evenly, so the fast reading ripples and looks like slip without this.
(def hist (bufcreate 256)) ; Last 64 readings
(def hist-i 0)
(def cyc-avg 0.0)
(def cyc-v 0.0)          ; Wheel speed used to spot slip
(def slip-g 1.0)         ; Brake share in use when the slip began
(def near-g 0.0)         ; Brake share the quick climb ends at
(def slip-low 1.0)       ; Lowest wheel speed in this slip, as a share of the bike
(def spin 0.0)           ; Smoothed wheel acceleration, ERPM per second
(def ra-last 0.0)
(def grip 1.0)           ; Brake limit after a slip, climbs back to 1
(def t-slip (systime))
(def slips 0)            ; Count, for the log
(def t-last (systime))
(def loop-dt loop-s)     ; Measured loop time
(def saved-dist 0.0)
(def still-since (systime))
(def still-dist (get-dist-abs))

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

; Motor current that draws the target battery current at this speed
(defun available-a () {
        (var bemf (emf rpm-f))
        (var p (/ (* vin-f drive-batt-a) 1.5))
        (var i (/ (- (sqrt (+ (* bemf bemf) (* 4.0 motor-r p))) bemf)
                (* 2.0 motor-r)))
        (clamp i 0.0 (drive-top))
})

(defun drive-top () {
        (var m (conf-get 'l-current-max))
        (if (< m drive-max-a) m drive-max-a)
})

; Resistance that explains the battery power now being used. Takes seconds to
; change, so it cannot make a feedback loop.
(defun learn-r (dt) {
        (var i (get-current))
        (if (and (> i 25.0) (> drive-a 25.0) (> rpm-f 1000.0)) {
                (var r (/ (- (/ (* (get-current-in) (get-vin)) (* 1.5 i))
                        (emf rpm-f)) i))
                (setq motor-r (near motor-r (clamp r motor-r0 (* 2.5 motor-r0)) (/ dt 3.0)))
        })
})

; Fades in from 4 to 8 km/h, forwards only, off if the brake is touched
(defun coast-current (brk)
    (if (and coast-on (> rpm-s 700.0) (< brk 0.05))
        (* (clamp (/ (- rpm-s 700.0) 700.0) 0.0 1.0)
            (+ coast-a (* coast-a-k (/ rpm-s 1000.0))))
        0.0))

(defun drive-step (net thr brk dt) {
        (var top (drive-top))
        (learn-r dt)
        (var volts (get-adc 0))
        (var ok (and (> volts thr-min-v) (< volts thr-max-v)))
        (if (and ok (< thr drive-dead)) (setq armed t))
        (var want 0.0)
        (if (and ok armed (> net 0.0))
            (setq want (* (available-a)
                    (+ (* net (- 1.0 drive-soft)) (* drive-soft net net)))))
        (var idle (coast-current brk))
        (setq drive-a (clamp (if (< want idle) idle want)
            (- drive-a (* top (/ dt drive-fall-s)))
            (+ drive-a (* top (/ dt drive-ramp-s)))))
        (app-disable-output 200)
        (if (> drive-a 0.0)
            (set-current drive-a 0.1)
            (set-current 0.0))
})

; ---------------- Brake ----------------

(defun brake-top () {
        (var m (abs (conf-get 'l-current-min)))
        (if (> m brake-max-a) (setq m brake-max-a))
        ; Motor current that charges the battery with brake-batt-a at this
        ; speed. Only matters at high speed, lower down it never gets there.
        (var bemf (emf (abs rpm-s)))
        (var d (- (* bemf bemf) (* 4.0 motor-r (/ (* vin-f brake-batt-a) 1.5))))
        (if (> d 0.0) {
                (var i (/ (- bemf (sqrt d)) (* 2.0 motor-r)))
                (if (< i m) (setq m i))
        })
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
                    (if (> (if (< pull 80.0) pull hill-p) hill-a) {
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
        (setq hall-fit (and has-hall (get-rpm-hall)
                (< (ix (get-hall-steps) 6) hall-scatter)))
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
                        (* 2.0 est-speed e)))))
        (setq load-a (clamp
                (+ load-a (* dt (/ (* est-speed est-speed e) erpm-per-as)))
                (- top) top))
})

; Brake limit climbs back, s = seconds from nothing to full
(defun regrow (dt s) (setq grip (clamp (+ grip (/ dt s)) grip-min 1.0)))

(defun start-slip () {
        (setq slip-g (clamp env 0.0 grip))
        (setq near-g (if (> (secs-since t-slip) near-gap-s) (* near-share slip-g) 0.0))
        (setq slip-low 1.0)
        (setq grip (* slip-g regrip-share)) ; Kept if the lever is let go mid-slip
        (setq slipping t)
        (setq slips (+ slips 1))
        (setq t-slip (systime))
})

; Spots a sliding wheel and always ends the cut by itself
(defun hall-average (dt) {
        (setq hist-i (mod (+ hist-i 1) 64))
        (bufset-f32 hist (* hist-i 4) (abs (get-rpm-fast)))
        ; One Hall cycle lasts 60 / ERPM seconds
        (var n (clamp (/ 60.0 (* dt (if (> cyc-avg 300.0) cyc-avg 300.0))) 1.0 40.0))
        (var whole (to-i n))
        (var sum 0.0)
        (looprange i 0 whole
            (setq sum (+ sum (bufget-f32 hist (* 4 (mod (+ (- hist-i i) 64) 64))))))
        (setq sum (+ sum (* (- n whole)
                    (bufget-f32 hist (* 4 (mod (+ (- hist-i whole) 64) 64))))))
        (setq cyc-avg (/ sum n))
        (setq cyc-v cyc-avg)
})

; Reads the corrected speed. It is nil until the firmware has learned the Hall
; steps, about 11 m of steady riding after each start. Until then v8 is used.
(defun hall-speed (dt) {
        (var h (if has-hall (get-rpm-hall) nil))
        (setq hall-on (and use-hall hall-fit h))
        (if h (hall-check (abs h) dt))
        (if has-log (log-speeds (if h (abs h) 0.0) cyc-avg)) ; For the ride log
        (if hall-on { (setq cyc-v (abs h)) h } (get-rpm-fast))
})

; How close the corrected speed comes to a release while the wheel grips
(defun hall-check (v dt) {
        (setq h-ref (- h-ref (* max-decel dt)))
        (if (< h-ref v) (setq h-ref v))
        (var d (if (> h-ref 700.0)
                (/ (- h-ref v) (+ (* hall-share h-ref) hall-erpm)) 0.0))
        (if (and braking (> d dip)) (setq dip d))
        (if (> (secs-since dip-t) 0.5) {
                (if (and (> (secs-since t-slip) 1.0) (> dip dip-max)) (setq dip-max dip))
                (setq dip 0.0)
                (setq dip-t (systime))
        })
        (if (> d 1.0) (setq h-ref v))
        (if (and (not braking) (> v 700.0)) (setq h-time (+ h-time dt)))
})

; Totals since power-on, printed at each stop
(defun hall-report () {
        (setq h-shown h-time)
        (print (list "brake releases" slips "hills" hills "used" (if (and use-hall hall-fit) "hall" "normal")))
        (print (list "hall closest to release %" (* 100.0 dip-max)))
        (print (list "hall steps" (get-hall-steps)))
})

(defun check-slip (r slow dt) {
        (var ra (abs r))
        (setq spin (near spin (/ (- ra ra-last) dt) 0.5))
        (setq ra-last ra)
        (setq v-ref (- v-ref (* (if slipping slide-decel max-decel) dt)))
        (if (< v-ref cyc-v) (setq v-ref cyc-v))

        (if (not slipping) (regrow dt
                (if (< (abs slow) 300.0) grip-hold-s
                    (if (< grip near-g) near-s
                        (if hill hill-build-s grip-build-s)))))

        (if slipping {
            (var q (/ cyc-v (+ v-ref 1.0)))
            (if (< q slip-low) (setq slip-low q))
            (if (or (> (secs-since t-slip) slip-max-s)
                    ; Rolling again: it has stopped speeding up
                    (and (> (secs-since t-slip) 0.03)
                         (> ra (* 0.5 v-ref))
                         (< spin 9000.0))) {
                    (setq slipping nil)
                    (setq grip (* slip-g (if hill hill-share
                        (if (> slip-low (- 1.0 small-slip)) small-share regrip-share))))
                    (setq v-ref cyc-v)
                    (setq v-est r)
            })}
            (if (or (and abs-on (> v-ref 700.0)
                         (< cyc-v (- (* (- 1.0 (if hall-on hall-share slip-share)) v-ref)
                             (if hall-on hall-erpm slip-erpm))))
                    ; Brake is spinning the wheel the wrong way
                    (and (> ra 400.0) (< (* r brake-a) 0.0)
                         (> (abs slow) 250.0) (< (* slow brake-a) 0.0)))
                (start-slip)))
})

(defun brake-step (net dt) {
        (if (not braking) (start-braking))
        (var r (get-rpm))
        (check-slip wheel-v r dt) ; The normal reading lags by 60 ms
        (check-hill (abs r) dt)
        (if (not slipping) (estimate dt))
        (setq env (clamp (+ env (/ dt brake-ramp-s)) 0.0 (- net)))
        (var lim (* (clamp env 0.0 grip) (brake-top)))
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
                    (setq brake-a (clamp (near brake-a want
                        (clamp (/ dt smooth-s) 0.0 1.0)) (- lim) lim))
                }))
        (app-disable-output 200)
        (set-current (- brake-a) 0.1)
})

; ---------------- Odometer ----------------

(defun odo-step (thr brk) {
        (var dist (get-dist-abs))
        (if (< dist saved-dist) (setq saved-dist 0.0)) ; Trip was reset

        ; Any movement, throttle or brake restarts the wait
        (if (or braking
                (> brk 0.05)
                (> thr 0.05)
                (> (abs rpm-s) still-erpm)
                (> (abs (- dist still-dist)) 0.2)) {
                (setq still-since (systime))
                (setq still-dist dist)
        })

        (if (and (> (- h-time h-shown) 2.0) (> (secs-since still-since) 1.0))
            (hall-report))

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
(print "ebike_v19 running")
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
        (setq loop-dt (near loop-dt dt 0.05))
        (hall-average loop-dt)
        (setq wheel-v (hall-speed dt))
        (var net (net-lever thr brk))
        (if (< net 0.0)
            (brake-step net dt)
            {
                (setq braking nil)
                (regrow dt grip-memory-s)
                (drive-step net thr brk dt)
        })
        (odo-step thr brk)
        (sleep loop-s)
})
