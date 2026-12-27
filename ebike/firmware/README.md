# Firmware files
| File | Built from | Board |
|---|---|---|
| ebike_fw1_7.00_75_100_V2.bin | 19bd0e00 | 75_100_V2, default current shunt (0.0005/3 ohm) |
| ebike_fw2_7.00_75_100_V2.bin | 81213a11 | 75_100_V2, default current shunt (0.0005/3 ohm) |
| ebike_fw3_7.00_75_100_V2.bin | f61ac578 | 75_100_V2, default current shunt (0.0005/3 ohm) |

SHA-256 fw1: e09c981c71272c0b1579faa26a0d47e3048c9468efeec8049f8970a5ce15f772

SHA-256 fw2: 6d9bf00549e008e862a685faaba3fcb30978de96110b5db8489c43a00f9d7420

SHA-256 fw3: 3df09c536e64064f180cc34e0e83d80d701b6bfb4abbdaa88f877eff26b0a0e2

WARNING: the 75_100_V2, 75_100_V2_0005ohm and 75_100_V2_005ohm builds use different current sensor values but report
the same hardware name. This bike uses the default one. Confirmed from a sampled data capture (current step 0.25 A).
Do not use this file on another controller without checking.
