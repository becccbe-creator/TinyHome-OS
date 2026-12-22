# Battery, charger and thermal translation review

Offline observations from the selected private stock FDT candidate and pinned
MSM8953 Linux revision 9e921a3c1eeba9c9826824c8aad6b288227c2682. No battery
setting has been applied to hardware.

- All 31 legacy charger interrupt name-to-(SPMI SID, peripheral, bit)
  routes agree with the modern PMI8950 declaration. Legacy 3-cell IRQ
  identities are compared to modern 4-cell specs without claiming trigger
  equivalence.
- The driver lists all 31 names, but only 16 have non-NULL callbacks.
  The temperature shutdown callback requests hardware protection and disables
  charging and USB input. This is source evidence, not proof this executes on
  the tablet; lack of a callback is not proof absence of hardware protection.
- Fuel gauge delta-SOC and memory-available IRQ identities match the modern
  routes; the old name delta-soc is translated to soc-delta. The modern
  driver writes temperature thresholds at probe and looks up a charger
  reference. Do not bind it until battery and gauge identity are established.
- The stock charger and gauge reference the same battery-data container.
  It includes two 7000 mAh battery alternatives (ATL/Celxpert) with different
  resistance IDs. No installed chemistry or profile is inferred. Do not
  copy charge voltage/current, thermal mitigation or profile blobs.
- An additional legacy coulometer is declared at I2C2 address 0x55.
  Exact IC and responsibility for reported capacity remain unknown.
  The board review now explicitly disables I2C2, already disabled upstream,
  and checks its disabled status in the compiled review. No guessed child.
- Both sources declare 16 TSENS sensors and IRQ IDs 184/314. The old
  combined 0x4a8000 region covers the two modern SROT/TM ranges. Old EEPROM
  region and IRQ flags are not translated blindly. Sensor calibration and
  thermal trips remain unverified on hardware.

The quick CI reads pinned public source, compares the normalized observations
and checks deliberately invalid synthetic inputs. Full compile-only CI also
checks I2C2 stays disabled. Neither test runs a real charger or sensor.
No proprietary data or live device logs are committed. The private stock
check is optional using the `--private-stock` flag on `power_review.py`.
