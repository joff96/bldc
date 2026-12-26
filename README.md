# E-bike VESC project
Read this first. It is written so a new person or AI agent can pick the work up.

## Hardware
- Flipsky 75100 VESC, firmware 7.00. Exact hardware name (75_100 or 75_100_V2): NOT CONFIRMED. Confirm before flashing.
- Direct-drive rear hub, 23 pole pairs, Hall sensors, 0.687 m wheel (1 km/h = 177.5 ERPM), 14s battery.
- Twist throttle on ADC1. Hydraulic pressure sensor on the brake lever on ADC2. Rear brake is the motor only. Front is a disc.
- Motor R 0.0706 ohm, L 137 uH, flux 0.02566 Wb. No motor temperature sensor.
- Hall table 27,57,91,126,163,197 (of 200): steps about 54,58,62,65,64,58 degrees.
- VESC settings changed: speed source Corrected, Hall extra samples 3, max duty 0.95, sensorless start/end 3500/4500 ERPM.
  Later settings may differ: read them from the VESC.

## Current script: scripts/ebike_v8.lisp
Not yet ridden at the time of writing. v7 has been ridden in the wet and is the fallback.

## Lessons
- v3 lost all braking after a skid until the lever was released. Every brake cut must end by itself.
- v6 used get-rpm-fast directly. Hall ripple (about 5-6 degrees extra error) looked like slip below about 18 km/h.
- get-rpm-faster is far too noisy. get-rpm lags about 60 ms.
- Firmware assumes 60 degrees per Hall step when working out speed (foc_correct_hall in motor/foc_math.c).
- store-backup stops the motor, so only save when still.

## Next: firmware patch (not started)
- Add a corrected Hall step speed as a NEW value readable from Lisp. Do not change motor control.
- Learn the size of the six steps while riding steadily. Report "not ready" until learned, and fall back to the v8 method.
- Log old and new speed side by side on a ride before the ABS uses it.
- Reason: ABS. Expected ride smoothness gain is too small to feel (0.5-2% torque).
- Later hardware: front wheel speed sensor first, then IMU.

## Open question
Steady-pitch buzz around 30-40 km/h. Not the battery limiter. Suspect current sensor zero error.
Test: warm, parked capture without a power cycle. Each phase should average about 0 A.

## Building
- Source: github.com/vedderb/bldc, branch release_7_00, commit 7d0d5bd.
- Compiler: gcc-arm-none-eabi-7-2018-q2-update. Command: make 75_100_V2 ARM_SDK_PREFIX=arm-none-eabi-
- Simulator: simulator/build.sh, then simulator/run.sh. Test scripts still contain the original /tmp paths; edit those first.
- Ride logs are not included because they contain GPS positions.
