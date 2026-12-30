# Quick Start — Jio JHS Series Rooting Toolkit

> [!CAUTION]
> **Supported scope: Jio JHS Series STBs only.** The rooting toolkit has been tested on the Jio JHS B200 V5, C200 V3, C200 V5 and D200 V3. Do not use this guide or toolkit on other Jio STB series.
>
> Rooting, bootloader unlocking and raw partition writes can cause data loss or permanently brick your device. Read the [safety instructions](README.md#read-before-flashing--do-not-skip) before proceeding. Keep stable power and network connectivity throughout the process.
>
> Backups may contain private device information. Store them securely and never upload or share them.

## 1. Enable ADB Access

If network ADB is already enabled on your STB, continue to step 2.

Otherwise, follow the JHS-specific setup guide in **[ilikechocopies/sideload-jiostb](https://github.com/ilikechocopies/sideload-jiostb)**, maintained by **Vishal Beniwal**:

```bash
git clone https://github.com/ilikechocopies/sideload-jiostb
cd sideload-jiostb
./jhs/run_acs.sh
```

Follow that repository's instructions for DNS, Docker and proxy configuration.

Once ADB access is available, return to the FranklinGApps repository.

Connect to your STB (replace the example address with your STB's IP):

```bash
adb connect 192.168.1.100:5555
adb devices
```

Make sure your STB appears with the state `device`.

If it shows `unauthorized` or `offline`, resolve that before continuing.

## 2. Verify the Device and Run the Toolkit

Run the following commands from the FranklinGApps repository directory:

```bash
chmod +x jio_stb_root.sh full_backup.sh restore_backup.sh

# Inspect the detected model, build fingerprint and device state
./jio_stb_root.sh --ip 192.168.1.100 status

# Preview the unlock operation without writing to flash
./jio_stb_root.sh --ip 192.168.1.100 unlock --dry-run
```

Replace `192.168.1.100` with your STB's IP address in each command.

**Continue only if the detected device is a supported Jio JHS Series model and the displayed model, fingerprint and device details are correct.** Stop if the information is unexpected. Do not bypass the script's model or safety checks.

After reviewing the status and dry-run output, start the full workflow:

```bash
./jio_stb_root.sh --ip 192.168.1.100 full
```

The full workflow performs these stages:

1. Deploys the `tr069native` root toolchain.
2. Backs up and modifies the bootloader environment, then reboots.
3. Backs up the stock boot image, installs the Magisk-patched boot image, then reboots.

Environment and boot backups are created automatically by the script.

Review the displayed device information and backup location carefully. Confirm the operation only when you are certain the detected STB is one of the supported JHS models and the backup location is correct.

For a stage-by-stage procedure, use the separate `root`, `unlock` and `magisk` commands documented in the [main README](README.md#quick-start).

## 3. Verify Root Access in Magisk

After the STB reboots, open **Magisk → Superuser** on the TV.

Approve the **Shell** request if prompted.

Check root access from your computer:

```bash
adb shell "su -c id"
```

A successful result should contain:

```text
uid=0(root)
```

If the command returns `Permission denied`, open Magisk's Superuser section and check whether Shell access has been denied.

Approve the request and run the verification command again. Do not assume root access is working until the command succeeds.

## 4. Backups and Recovery

Automatic environment and boot backups are saved under:

```text
backups/<timestamp>/
```

Keep at least one verified copy in a secure, offline location.

Never publish or share these files. They may contain device-specific information.

### Restore the Stock Boot Image

To restore the stock boot image and remove the Magisk-patched boot image, use the backup made from this same STB:

```bash
./jio_stb_root.sh --ip 192.168.1.100 restore-boot backups/<timestamp>/boot_stock.img
```

### Restore the Original Environment

To restore the original environment partition, use the matching backup from this same STB and firmware:

```bash
./jio_stb_root.sh --ip 192.168.1.100 restore-env backups/<timestamp>/env_part.bin
```

**Never mix backups between devices or firmware versions.**

Restore only images taken from the same STB and a compatible firmware build. Follow the recovery order and prerequisites in the [main README](README.md#restore). If the README requires matching stock images to be restored first, do not restore the environment partition on its own.

For full partition backups and the separate restore helper, see [Backups](README.md#backups) and [Restore](README.md#restore) in the main README.

---

## Compatibility Notes

The rooting toolkit and FranklinGApps module have been tested on these Jio JHS Series devices:

- Jio B200 V5
- Jio C200 V3
- Jio C200 V5
- Jio D200 V3

Compatibility can still vary with firmware versions and hardware revisions. Check the detected device details and make a verified backup before proceeding.

**FranklinGApps** is an independent community project and is not affiliated with, endorsed by or supported by Jio.
