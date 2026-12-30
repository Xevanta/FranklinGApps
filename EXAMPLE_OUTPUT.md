# Example Output — jio_stb_root.sh

## Running `status`

```
$ ./jio_stb_root.sh --ip 192.168.68.100 status
[*] connecting to 192.168.68.100:5555 ...
[*] device: model=JHSD200 fingerprint=Jio/UHDHybridSTB/franklin:11/11.3.46/20260917:user/release-keys

[*] boot state:
unlocked
orange
2024-06-01
[*] root toolchain (tr069native):
[+] present: uid=0(root) gid=0(root) groups=0(root),1000(system) context=u:r:tr069native:s0
[*] magisk:
[+] su available: 31.1:MAGISKSU
  magiskd: running
[*] adb tip: if the box power-cycles it may get a new IP (DHCP).
```

## Running `root` (Step 1)

```
$ ./jio_stb_root.sh --ip 192.168.68.100 root
[*] connecting to 192.168.68.100:5555 ...
[*] device: model=JHSD200 fingerprint=Jio/UHDHybridSTB/franklin:11/11.3.46/20260917:user/release-keys

═══════════════════════════════════════════════════════
  STEP 1: Deploy Root Toolchain (tr069native)
═══════════════════════════════════════════════════════

[*] deploying tr069native root toolchain to /data/local/tmp ...
[+] ROOT SHELL ACTIVE: uid=0(root) gid=0(root) groups=0(root) context=u:r:tr069native:s0
[+] usage: adb -s 192.168.68.100:5555 shell "/data/local/tmp/root.sh '<cmd>'"
═══════════════════════════════════════════════════════
  STEP 1 COMPLETE: Root shell ready via tr069native
═══════════════════════════════════════════════════════
```

## Running `unlock` (Step 2)

```
$ ./jio_stb_root.sh --ip 192.168.68.100 unlock
[*] connecting to 192.168.68.100:5555 ...
[*] device: model=JHSD200 fingerprint=Jio/UHDHybridSTB/franklin:11/11.3.46/20260917:user/release-keys

═══════════════════════════════════════════════════════
  STEP 2: Bootloader Unlock (env partition)
═══════════════════════════════════════════════════════

[*] env partition: start=2531328 sectors, size=16384 sectors
[*] backing up env partition -> backups/20261102_123456/env_part.bin
[*] patching lock bit (10100000 = unlocked) ...
copy0 @0x0: crc=0x2ba46bc4 OK  lock=10001000  EnableSelinux=enforcing
copy1 @0x10000: crc=0xb8b8751f OK  lock=10001000  EnableSelinux=enforcing
lock: 10001000 -> 10100000
wrote backups/20261102_123456/env_unlocked.bin (131072 bytes), both copies lock=10100000, CRCs valid
OK: both copies CRC-valid, lock=10100000 (UNLOCKED)
>>> WRITE the unlocked env to flash? (backup saved in backups/20261102_123456) Type YES to continue: YES
[*] verifying readback ...
OK: both copies CRC-valid, lock=10100000 (UNLOCKED)
[+] env written & verified. Rebooting ...
[*] waiting for device (may take 1-3 min) ...
[+] BOOTLOADER UNLOCKED (device_state=unlocked, verifiedbootstate=orange)
═══════════════════════════════════════════════════════
  STEP 2 COMPLETE: Bootloader is now UNLOCKED
═══════════════════════════════════════════════════════
```

## Running `magisk` (Step 3)

```
$ ./jio_stb_root.sh --ip 192.168.68.100 magisk
[*] connecting to 192.168.68.100:5555 ...
[*] device: model=JHSD200 fingerprint=Jio/UHDHybridSTB/franklin:11/11.3.46/20260917:user/release-keys

═══════════════════════════════════════════════════════
  STEP 3: Magisk Installation (persistent root)
═══════════════════════════════════════════════════════

[*] downloading Magisk v31.1 ...
[+] using APK: Magisk-v31.1.apk
[*] unpacking patch kit ...
[*] boot partition: start=2809856 size=32768 sectors
[*] dumping stock boot -> backups/20261102_123457/boot_stock.img
[*] pushing patch kit ...
[*] patching (headless, BOOTMODE=true) ...
- platform version 30 (requires <= 30) ✓
- boot image: 16777216 bytes (16 MiB)
- kernel: 4.9.269
- dtb: Failed to patch (expected, fstab in dt partition)
- SZ: 16777216
[+] patched image: backups/20261102_123457/boot_magisk.img (16777216 bytes)
>>> FLASH patched boot to the boot partition? (stock backup in backups/20261102_123457) Type YES to continue: YES
[*] verifying flash (sha256 readback) ...
[+] flash verified: a1b2c3d4e5f6...
[*] installing Magisk app ...
[*] rebooting into Magisk ...
[+] booted. su version: 31.1:MAGISKSU

  FIRST-RUN NOTE: grant adb shell root once from the TV:
    open the Magisk app -> Superuser tab -> enable "Shell" (com.android.shell),
    or re-run `su -c id` from adb while the app is open, then approve.
  Verify:  adb shell "su -c id"   ->  uid=0(root) ... u:r:magisk:s0
═══════════════════════════════════════════════════════
  STEP 3 COMPLETE: Magisk installed (approve Shell in Magisk app)
═══════════════════════════════════════════════════════
```

## Running `full` (all 3 steps)

```
$ ./jio_stb_root.sh --ip 192.168.68.100 full
[*] connecting to 192.168.68.100:5555 ...

═══════════════════════════════════════════════════════
  RUNNING FULL CHAIN: Root → Unlock → Magisk
═══════════════════════════════════════════════════════

... (Step 1 output) ...
... (Step 2 output, includes reboot) ...
... (Step 3 output, includes reboot) ...

═══════════════════════════════════════════════════════
  FULL CHAIN COMPLETE: tr069native root + unlocked bootloader + Magisk
═══════════════════════════════════════════════════════
[+] Device is now rooted with Magisk. Approve Shell in Magisk app on the TV.
```

## Dry-run Mode

```
$ ./jio_stb_root.sh --ip 192.168.68.100 unlock --dry-run
[*] connecting to 192.168.68.100:5555 ...

═══════════════════════════════════════════════════════
  STEP 2: Bootloader Unlock (env partition)
═══════════════════════════════════════════════════════

[*] env partition: start=2531328 sectors, size=16384 sectors
[+] dry-run: would patch + write env
```

## Restore Commands

```
# Restore stock env (re-lock bootloader)
./jio_stb_root.sh --ip 192.168.68.100 restore-env backups/20261102_123456/env_part.bin

# Restore stock boot (remove Magisk)
./jio_stb_root.sh --ip 192.168.68.100 restore-boot backups/20261102_123457/boot_stock.img
```

---

**Note:** All writes require typing `YES` for confirmation. Backups are saved automatically in `backups/<timestamp>/`.
