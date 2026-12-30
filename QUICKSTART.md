# Quick Start — Jio JHS D200 v3 Root

> [!WARNING]
> **Confirmed working only on the Jio JHS D200 v3 (`JHSD200` / `franklin`). No other devices have been tested.** Raw partition writes can brick the STB. Read the [full safety warnings](README.md#read-before-flashing--do-not-skip), use stable power/networking, and keep every backup. Backups contain private device data—never upload them.

## 1. Get ADB access to your box

If network ADB is already on, skip to step 2. Otherwise, follow the JHS instructions in **[ilikechocopies/sideload-jiostb](https://github.com/ilikechocopies/sideload-jiostb)**, the original ADB-setup repository maintained by **Vishal Beniwal**:

```bash
git clone https://github.com/ilikechocopies/sideload-jiostb
cd sideload-jiostb
./jhs/run_acs.sh
```

Use that repository's full guide for DNS, Docker, and proxy setup. Then return to this repository and verify ADB:

```bash
adb connect 192.168.1.100:5555   # replace with your box's IP
adb devices                       # status must be "device"
```

## 2. Inspect, then run the root script

From this repository's directory:

```bash
chmod +x jio_stb_root.sh full_backup.sh restore_backup.sh

# Confirm the detected model/fingerprint and current state
./jio_stb_root.sh --ip 192.168.1.100 status

# Preview the unlock operation without writing to flash
./jio_stb_root.sh --ip 192.168.1.100 unlock --dry-run

# Full chain (root + unlock + Magisk) — env/boot backups are automatic
./jio_stb_root.sh --ip 192.168.1.100 full
```

Type `YES` only after checking the displayed device and backup path. The script will:

1. Deploy the `tr069native` root toolchain.
2. Back up and unlock the bootloader, then reboot.
3. Back up and flash Magisk-patched boot, then reboot.

For a slower, stage-by-stage workflow, run `root`, `unlock`, and `magisk` separately as shown in the [main README](README.md#quick-start).

## 3. Approve Shell in Magisk (once)

On the TV, open **Magisk** → **Superuser** → enable **Shell**.

Verify from your computer:

```bash
adb shell "su -c id"
# uid=0(root) ... context=u:r:magisk:s0
```

## 4. Keep backups and know how to revert

Automatic backups are in `backups/<timestamp>/`. Keep at least one private offline copy.

```bash
# Restore stock boot (remove Magisk)
./jio_stb_root.sh --ip 192.168.1.100 restore-boot backups/<timestamp>/boot_stock.img

# Restore the original environment (only after restoring matching stock images)
./jio_stb_root.sh --ip 192.168.1.100 restore-env backups/<timestamp>/env_part.bin
```

For the optional full partition backup and its restore helper, see [Backups](README.md#backups) and [Restore](README.md#restore) in the main README.
