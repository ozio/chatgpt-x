# Firmware changes and return checks

[Hardware queue](device-matrix.md#run-order) · Evidence checked 2026-12-17.
**No erase is cleared.** No handset was attached. A listed firmware, a
usable ticket, a successful restore and recovery of user data are four
different checks. Returning to the original OS does not guarantee the same
modem, activation, jailbreak, app session or data.

## Routes for this inventory

The [Legacy iOS Kit support table](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki)
lists OTA restore options separately from full IPSW signing. On this bench
only the 4s has the 6.1.3 OTA route. The 4s, 5, mini and iPad 4 have an
8.4.1 OTA route. Recheck actual ticket issuance and target access each time.

| Device and starting OS | Possible destinations for this project | How to return and what is missing |
|---|---|---|
| [4s](https://ipsw.me/iPhone4,1) · 9.3.6 | 8.4.1 and 6.1.3 via OTA tickets. 9.3.5 is a secondary candidate. | 9.3.6 (13G37) listed signed. This exact 4s already went from 8.4.1 to 9.3.6 with modem **1.0.14** retained and activated. Recheck the archive on m2, fresh 9.3.6 backup, access from each target, signing and modem preservation in both directions. No stock modem update. |
| [4 GSM](https://ipsw.me/iPhone3,1) · 6.1.3 | 7.1.2 (11D257) listed signed. | This iPhone3,1 supports [powdersn0w](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Restore-iPhone-4-and-older) with the 7.1.2 base. That is a custom return, not proof of a stock 6.1.3 restore. Save and validate onboard 10B329 SHSH, confirm recovery access and modem policy before leaving 6.1.3. No verified ticket in this audit. |
| [iPad 4 Global](https://ipsw.me/iPad3,6) · 6.1.3 | 10.3.4 (14G61) first. 10.3.3 (14G60) also listed signed. 8.4.1 via OTA if needed. | Return through saved **6.1.3 SHSH + IPSW**. Local validation passed. Match ECID on USB, confirm access back from iOS 10 and cellular modem handling. No completed round trip recorded. Do not use Wi-Fi iPad3,4 firmware. |
| [5](https://ipsw.me/iPhone5,2) · 6.1.4 | **Keep.** 8.4.1 OTA and 10.3.3/10.3.4 exist. | No general OTA return to 6.1.4. A device-specific 10B350 ticket and viable restore route would be needed. No reset or OS change even if a ticket is found. |
| [mini 1 Wi-Fi](https://ipsw.me/iPad2,5) · 6.1.3 | **Keep.** 8.4.1 OTA and 9.3.5 exist. | No general OTA return to 6.1.3 for this mini. Would need its own verified 10B329 ticket and usable restore access. No reset or OS change. |
| [iPad 1](https://ipsw.me/iPad1,1) · 5.1.1 | No supported iOS 6+ destination. | 5.1.1 (9B206) listed signed. Leave as is. A local SHSH2 filename was observed but its contents were not validated. |

Exclude 7.1.2 on 4s and iPad 4, and 9.3.5 on iPad 4 from the working
queue. No verified entry path for those combinations was established.
A signed latest version does not make intermediate versions available.
The [32-bit restore notes](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Restore-32-bit-device)
distinguish access on iOS 9 and iOS 10. Verify the return method before
choosing the destination jailbreak. A test jailbreak may differ from the
one needed to restore.

## Evidence to bring to the bench

- **iPad 4.** In the local Legacy-iOS-Kit checkout, the matching files
  are in `saved/shsh` and `saved/ipsw`. The IPSW BuildManifest reports
  iPad3,6 and 10B329. Its SHA-1 matches the
  [firmware listing](https://api.ipsw.me/v4/ipsw/iPad3,6/10B329)
  (`a7df3c07ec9ff56fc229cddd7bd5c667f83fecc5`). The kit's macOS
  `validate` returned 0 against that manifest. This only verifies the file
  pair. Compare the embedded ticket identity with the connected device
  privately and keep an independent copy.
- **4s.** Previous session records reference the 6.1.3 and 8.4.1 OTA
  tickets under `keep/iphone4s/shsh` and a mobile backup on m2.4tb. The
  disk was offline. Drive did not return usable backup files in this audit.
  Verify the files again. The [previous restore](device-matrix.md#os-transition--4s--936--2026-12-16)
  did not restore application data. The old backup cannot stand in for
  today's 9.3.6 data.
- **Signing.** The table uses the [IPSW.me device API](https://api.ipsw.me/)
  snapshot, not a live Apple authorization for a particular unit. No
  restore request was made. A ticket for another device, even on the
  same iOS build, cannot substitute for the correct one.

## Gate for each trip

Record only pass, fail or unknown and the reason in the run log. Keep
identifiers, tickets, backups and activation information private.

1. Check exact USB model, OS build, modem, activation, power, cable and
   working recovery buttons. Confirm access to activation and backup
   credentials. Stop if the device is protected or the baseline differs.
2. Save a fresh device backup and separate app data, including drafts.
   Check backup completion, readability, compatible restore OS and a second
   copy. Save the current firmware ticket where possible. Validate it
   against the matching manifest and USB identity. Prepare both IPSWs.
3. Verify signing or saved tickets for both legs, recovery access **from
   the destination**, a way to install the app, and modem preservation
   for cellular devices. Check free space. Reject any unapproved irreversible
   change. A data backup cannot authorize a firmware restore.
4. Agree on the exact erase, destination, modem handling and return plan
   before proceeding. If any prerequisite fails, keep the current OS,
   write the blocker and continue the queue on a different device.
5. After each leg check OS build, activation, modem, pairing and USB access.
   On return verify restored data, app, session, draft and original tweak
   state. Record OS return and data recovery independently. If a leg fails,
   stop further trips and prioritize recovering that device.
