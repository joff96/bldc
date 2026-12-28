# E-bike VESC project
Read this first. It is written so a new person or AI agent can pick the work up.

## Hardware
- Flipsky 75100 VESC, firmware 7.00. Hardware 75_100_V2 with the default current shunt value, see firmware/README.md.
- Direct-drive rear hub, 23 pole pairs, Hall sensors, 0.687 m wheel (1 km/h = 177.5 ERPM), 14s battery.
- Twist throttle on ADC1. Hydraulic pressure sensor on the brake lever on ADC2. Rear brake is the motor only. Front is a disc.
- Motor R 0.0706 ohm, L 137 uH, flux 0.02566 Wb. No motor temperature sensor.
- Hall table 27,57,91,126,163,197 (of 200): steps about 54,58,62,65,64,58 degrees.
- VESC settings changed: speed source Corrected, Hall extra samples 3, max duty 0.95, sensorless start/end 3500/4500 ERPM.
  Later settings may differ: read them from the VESC.

## Last script for stock firmware: scripts/ebike_v8.lisp
Ride feedback on v8 not recorded yet. v7 has been ridden in the wet and is the fallback.

## Lessons
- v3 lost all braking after a skid until the lever was released. Every brake cut must end by itself.
- v6 used get-rpm-fast directly. Hall ripple (about 5-6 degrees extra error) looked like slip below about 18 km/h.
- get-rpm-faster is far too noisy. get-rpm lags about 60 ms.
- Firmware assumes 60 degrees per Hall step when working out speed (foc_correct_hall in motor/foc_math.c).
- store-backup stops the motor, so only save when still.

## Firmware patch (written, not yet flashed or ridden)
- motor/hall_speed.c measures speed from Hall steps using the learned size of each step.
  It is measurement only. Nothing in the motor control reads it.
- Lisp: (get-rpm-hall) is nil until learned (about 11 m of steady riding after each boot). (get-hall-steps) shows
  the six sizes, scatter, samples and missed steps.
- Tests: make -C tests/hall_speed run
- Configuration layout is the same as stock 7.00.

## scripts/ebike_v9.lisp
- Same as v8 until use-hall is set to t. Also runs on stock 7.00, where it stays the same as v8.
- With use-hall nil it counts false slips and prints totals at each stop. Want: false = 0 on smooth road.
- Falls back to v8 by itself until the steps are learned, or if scatter is over 3 degrees.
- Simulated with use-hall t: near-lock time drops, stopping distance is about the same.

## scripts/ebike_v21.lisp (v21.1, ridden 28 Dec, current) and ui/ebike_ui.qml. Needs firmware 2 or 3 for the Hall slip sensor
- ABS off is now a real lock. Before, the current faded below 4.5 km/h, so a locked wheel was dragged round again. Now, when the
  wheel all but stops while the bike rolls on, its position is held: more current the further it is dragged, up to 90 A. Brake
  builds in 0.2 s instead of 0.4. Simulated on slick ground: wheel under half of bike speed 81-86 % of the stop (v20 15-30 %).
  90 A is the limit: on good dry road the motor cannot lock the wheel at all. Always on again after a power cycle.
- Wheel in the air: the coasting current made it run up to top speed. A hill speeds the bike up just the same, so speed alone does not
  tell. While the speed is not falling, the current is cut for 0.6 s, up to three times. Only a light, free wheel then loses speed.
  Simulated: found after 4 s at under 10 km/h, never on hills. Ride logs: 2 of 599 stretches of coasting would have been taken for
  air. That costs the coasting current until the next throttle or brake, nothing else. No log of a real lifted wheel yet.
- Slip: the bike speed may rise at most 10000 ERPM/s, and from 8.5 to 15 km/h a slip above 60 % wheel speed must last 15 ms. For the
  single release at 11 km/h of 28 Dec, cause not known.
- v21.0 waited 15 ms at every speed below 15 km/h. On the bike the wheel skidded and turned backwards at 5 km/h (894 ERPM) when it was
  unloaded at a steep to flat edge. Simulated the same: 5.7 km/h backwards, v20 and v21.1 2.6. Test: simulator/tests/edge.sh.
- Brake at half force first for a single slip was simulated and dropped: better after one bump, worse after another.
- Backup speed is a plain filter (was the average of the last 64 readings). Hall diagnostics of v14-v20 are gone. Both to save memory.
- Words the script file does not contain give a read_error in the REPL after a power cycle, until the next upload. The words the app
  page needs are therefore listed in the script. Seen on the bike 28 Dec. The page also waits for "> t" and repeats lost commands.
- Runs on standard 7.00 too, with the backup speed (simulator/tests/stock_firmware.sh). The first copy sent on 28 Dec did not: it stopped
  at the first report. The page shows which firmware was found.
- Settings saved from the app page: custom EEPROM 40 = 21 (marker), 41-51 = values. A later script must use another marker if the
  order changes. The page has all commands for finding faults under Debug.
- Do not move code to flash (@const-start): each REPL command stores the flash position, so the next start writes a second copy.
- Gravel patch 28 Dec, from about 28-31 km/h: ABS on 15-18 m, off (v20) 13-14 m. Front brake use not known.
- Ridden 28 Dec, loose gravel, scaled to 34 km/h: Normal 21-23 m (4 stops), Aggressive 16-22 m (4), faster still 18-21 m (3, not added),
  ABS off 13-17 m (2). Aggressive is preferred in the dry. Wet not tested, start on Normal.
- The single release at 11 km/h was most likely a pothole at that spot. The lifted wheel sensor worked on the bike.
- Partial release (brake to 20-40 % instead of 0) was simulated: up to 2 m shorter on gravel, but the wheel locked 59-72 % of the time on slick
  ground (19 % with a full release). Not used.
- ABS off on grass: 90 A for 85 % of the stop, wheel still rolling most of it. The motor is out of torque there. 105-120 A would lock it
  more but not stop sooner in simulation. Kept at 90 A.
- Dragging the braked bike jitters: at standstill the position is only known in 15.65 mm steps. Normal stops are smooth. Left alone.
- Memory on the bike: 2368 of 2750 cells in use after clean-up. Trim before adding anything.

## scripts/ebike_v20.lisp (ridden 28 Dec, fallback for v21). Needs firmware 2 or 3
- One change: after a single slip (none in the second before) the brake returns to 90 % of the force that slipped at once. v19 came
  back at 45-60 % and took about 0.9 s after a small bump on good road. It replaces the quick climb of v19.
- Simulated bump at 46 km/h: 0.7 m extra to stop (v19 2.1). Slick ground: lock 0-11 % (same range as v19), side grip up to 4 points
  lower. Slick hill: 0-1.5 m longer. One case on medium grip: 2 m longer, as the wheel slipped once more.
- Using the hill settings everywhere was tried: time locked on slick ground doubled or tripled, side grip halved. Not used.
- Ride logs of 26-27 Dec, 316 single slips: in 115 the road took 90 % again within 1.5 s, in 44 the wheel slipped again before that,
  the rest cannot be judged. Estimate only, as a log cannot show what the wheel would have done.

## scripts/ebike_v19.lisp (ridden 27 Dec, 10 km, good. Fallback for v20). Needs firmware 2 or 3
- Hill mode rewritten. v18 compared two speeds once after a slip and missed a real 10-13 % descent. v19 measures the pull of the
  hill in motor amps every 0.3 s of braking: current used, minus what the slowing accounts for. Over 40 A = hill, under 20 A = flat
  again. A reading above 80 A must come twice, as a wheel that regrips looks the same.
- Checked on ride logs (27 Dec): 65-69 A on that descent, under 25 A on three flat stops from 46-48 km/h.
- After a slip with no other in the second before, the brake climbs quickly (0.8 s from nothing to full) to 70 % of the force that
  slipped, then at the usual rate. Without the one second rule, wheel lock on slick ground doubled.
- Simulated descent, 12 % for 32 m from 37 km/h with two short slips: stops in 51.0 m (v18 54.8), 32.0 km/h at the bottom (35.1).
  Flat: 30.8 m (32.1). Slick ground: same as v18. Slick hill: no gain, 1-2 m longer.
- hall-report: first line now has "hills", the times a hill was found. The "would release" and "not braking" counts are gone, to
  save memory.

## Firmware 3 and scripts/ebike_v18.lisp (ridden 27 Dec: three stops from 46-48 km/h at 90 A with no release. Fallback for v19)
- Firmware 3: Hall steps are not learned while braking or for 0.5 s after, so a skid cannot spoil them. One missed step no longer
  restarts the measurement (longest false dip 14 ms -> 3.5 ms in tests/hall_speed). New (log-speeds a b): shows two speeds and
  their largest gap in the realtime log as temp_mos_1, 2 and 3 (x 10 = ERPM). Read it with analysis/compare_speeds.py.
- v18 also runs on firmware 2, without the logging. It feeds the Hall speed and the averaged speed to the log every 5 ms.
- Release point now 16 % + 110 ERPM (was 12 % + 150): 18 % at 30 km/h (was 15), 26 % at 6 (was 27). Simulated: sliding unchanged.
- Small slip (wheel slowed less than 25 %): brake returns at 60 % instead of 45 %. 0.7 stopped shorter but slid more, not used.
- Hill mode stays on until the lever is released.
- Easing the brake below 10 km/h was tried and dropped: near-lock time doubled in two of seven simulated surfaces.
- Simulated accuracy, Hall against averaged: Hall sees a lock-up 10-20 ms sooner at every speed and is as accurate or better below
  about 18 km/h. Above about 25 km/h it is noisier (4-5 % against 0.4-2 %). Both use the same three sensors, and neither knows the
  speed of the bike.
- Unknown: what caused 0, 1, 3 and 2 Hall triggers while not braking on the A/B rides of 27 Dec. They leave no mark in the 11 Hz
  log. Look for them in temp_mos_3.
- 27 Dec A/B, v17: wheel slowed by about 14 % (Hall) against 20 % (averaged), 4 skids each, too few to prove anything.

## scripts/ebike_v17.lisp (ridden 27 Dec, no lock-ups. Fallback for v18)
- v16 with hall-scatter 10 instead of 3. Loose ground raised the scatter to 4.0, which made v16 fall back to the averaged
  method without saying so. The report now shows the method really in use at the last brake pull.

## scripts/ebike_v16.lisp (ridden 27 Dec, no false releases on normal road, caught a real skid)
- v15 ride 1 (27 Dec 12:11, firmware 2, use-hall nil): about 16 s of hard braking on the usual street, 0 releases and the
  Hall speed would not have released once. Firmware 1 counted 33 and 32 on similar rides.
- "worst dip" in v15 (13 %) was a poor test: the release point is 12 % plus 150 ERPM, so 15 % at 30 km/h and 27 % at 6.
  v16 reports how close it came to releasing instead, 100 % = release. Simulated: 36 to 65 % on dry road.

## scripts/ebike_v15.lisp (ridden 27 Dec, good. Known good version)
- v11 braking plus the Hall check of v14. v14 stopped with out_of_memory soon after starting: the controller has 2750 LispBM
  cells, v14 needs nearly all of them and v13 has only about 200-300 spare. v15 has at least 500 spare, like v11.
- Run simulator/tests/memory.sh on every new script. It must pass at 2250. The normal simulator has 40000 cells and hides this.
- Is the script alive? (secs-since t-last) in the REPL must stay under about 0.05.

## Firmware 2 and scripts/ebike_v14.lisp (v14: DO NOT USE, see v15)
- Ride of 27 Dec 10:31 was v11 with use-hall t: it released on normal roads. With use-hall nil the same street gave none.
- Likely cause: one Hall sensor's switching point moves with motor current. The learned single steps differ by up to 3.4 deg
  between rides, while half turns stay within 0.6 deg. Firmware 1 used a single step below 3300 ERPM, two above.
- Firmware 2 always measures at least half an electrical turn, where the move cancels. In simulation 13 false releases
  became 0. A lock-up shows a few ms later than firmware 1, still sooner than the averaged method at low speed.
- v14 only uses the Hall speed with firmware 2, whatever use-hall says. (hall-report) shows what it would have done, and
  its worst dip against the averaged speed while the wheel grips.
- v14 brings the brake straight back after a false release only when the Hall speed is in control.

## scripts/ebike_v13.lisp (ridden 27 Dec, but short of memory, use v15)
- Same braking as v12. Fixes v12, which could stop at the first standstill after a power cycle: loopforeach is loaded by
  the firmware on first use, and that fails once the ESC has been restarted. Run simulator/tests/check_late_loads.py on
  every new script.

## scripts/ebike_v12.lisp (DO NOT USE, see v13)
- A dry ride on v11 showed the old slip method letting go with no slide: the wheel did not speed up afterwards.
  v12 checks the slower speed reading 0.12 s after each release. No real drop: the brake comes back in 0.2 s, unless
  another release follows within 0.7 s. The cause of the false readings is not known yet.
- (hall-report) also lists the last 12 slips: km/h before, lowest slow km/h, lowest fast km/h, brake A, 1 = real.

## scripts/ebike_v11.lisp (ridden 27 Dec)
- As v10, with battery current set in the script: drive-batt-a 20 (throttle) and brake-batt-a 30 (most the brake may charge
  the battery with). The motor limits stay 75 A drive and 90 A brake.
- At 50 V the 30 A charge limit holds the brake below 90 A above roughly 40 km/h.
- Keep the VESC battery limits at 30 A or more each way. Slow braking draws from the battery.

## scripts/ebike_v10.lisp (not ridden)
- Fixed 90 A brake and 75 A drive, set in the script. VESC motor max and brake max must both be 90 A or more, because the VESC
  applies the motor max to braking once the applied voltage reverses (below about 17 km/h).
- v5 to v9 drew more battery current than planned: they used the detected 0.071 ohm, but rides fit 0.09 cold to 0.11 warm.
  v10 measures it slowly while driving.
- If the bike speeds up while braking after a slip, the brake returns harder.
- use-hall is still nil by default.

## Plan
1. Confirm hardware name, flash, check with the wheel up. 2. Ride with use-hall nil and read the check.
3. If clean, set use-hall t on a dry road, then wet. Later: front wheel speed sensor, then IMU.

## Open question
Steady-pitch buzz around 30-40 km/h. Not the battery limiter. Suspect current sensor zero error.
Test: warm, parked capture without a power cycle. Each phase should average about 0 A.

## Building
- Source: this branch. Based on vedderb/bldc release_7_00, commit 7d0d5bd.
- Compiler: gcc-arm-none-eabi-7-2018-q2-update. Command: make 75_100_V2 ARM_SDK_PREFIX=arm-none-eabi-
- Simulator: simulator/build.sh, then simulator/run.sh. run.sh and the test scripts still contain the original /tmp and /home paths; edit those first.
- Ride logs are not included because they contain GPS positions.
