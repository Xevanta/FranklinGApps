# FranklinGApps — Package Notes

**Project:** FranklinGApps  
**Target:** Jio JHS Series Android TV Set-Top Boxes  
**Android:** 11 (SDK 30)  
**Architecture:** ARMv7 (`armeabi-v7a`)  
**Repository:** https://github.com/Xevanta/FranklinGApps

> [!WARNING]
> This project and its installation guide are intended **exclusively for Jio JHS Series STBs**. Do not use them on other Jio STB series. Rooting, bootloader modification and partition operations carry a risk of data loss or permanent device damage.

## 1. Package Contents

| File / Directory | Description |
| --- | --- |
| `jio_stb_root.sh` | Main toolkit entry point: `status`, `root`, `unlock`, `magisk`, `full`, `restore-env` and `restore-boot` |
| `full_backup.sh` | Dynamic partition backup with per-file checksum verification |
| `restore_backup.sh` | Restore helper for full-backup images |
| `lib/Tr069Exec.jar` | DEX Binder client for the stock `tr069native` daemon |
| `lib/envpatch.py` | U-Boot environment inspection, lock patching and CRC verification |
| `src/` | Java sources and rebuild notes |
| `README.md` / `QUICKSTART.md` | Full installation guide and quick-start instructions |
| `EXAMPLE_OUTPUT.md` | Example toolkit command output |
| `LICENSE` | MIT license for this project's original code |

**Magisk APK:** Not tracked in Git. The main script downloads the verified release when required or accepts a custom APK through `--apk`.

## 2. Compatibility & Testing

### FranklinGApps Module

The Android 11 ARMv7 GApps package has been tested on the following Jio JHS Series devices:

| Device | Model / Variant | GApps Testing |
| --- | --- | --- |
| Jio B200 V5 | B200 V5 | Tested |
| Jio C200 V3 | C200 V3 | Tested |
| Jio C200 V5 | C200 V5 | Tested |
| Jio D200 V3 | `JHSD200` | Tested |

**Target configuration:** Android 11, SDK 30, 32-bit ARMv7 userspace (`armeabi-v7a`).

Compatibility may vary depending on firmware versions and device configurations. Testing on one firmware does not guarantee compatibility with every firmware release.

### Rooting Toolkit

The rooting toolkit has also been tested on the Jio JHS devices listed above:

| Device | Rooting Toolkit Testing |
| --- | --- |
| Jio B200 V5 | Tested |
| Jio C200 V3 | Tested |
| Jio C200 V5 | Tested |
| Jio D200 V3 (`JHSD200`, `franklin`) | Tested |

Testing applies to the device and firmware configurations used during verification. It does not guarantee identical behavior on every firmware release or hardware revision.

## 3. Verified D200 V3 Configuration

The following detailed configuration was recorded for the Jio JHS D200 V3 test device:

| Component | Verified Configuration |
| --- | --- |
| Device | Jio JHS D200 V3 |
| Model | `JHSD200` |
| Codename | `franklin` |
| Build fingerprint | `Jio/UHDHybridSTB/franklin:11/11.3.46/20260917:user/release-keys` |
| SoC | Amlogic S905X2-class (G12A) |
| Userspace | 32-bit `armeabi-v7a` |
| Kernel | 4.9.269 (64-bit) |
| GPU | Mali-G31 / Bifrost |
| Verification date | 2026-11-02 |

## 4. Verified Toolkit Operations

The toolkit workflow has been tested on the JHS models listed in the compatibility section. Verified operations include:

1. **Root access:** UID 0 command execution through the stock `tr069native` Binder service.
2. **Bootloader unlocking:** Environment-partition modification with CRC-valid readback.
3. **Magisk installation:** Headless boot patching using Magisk's official scripts and SHA-256-verified flashing.
4. **Automatic backups:** Environment and boot backups created before modification.
5. **Safety checks:** Device model, encryption state, user confirmation and readback validation.

Device-specific firmware differences may affect results. Review the detected model, build information and backup paths before confirming any operation.

## 5. Build & Validation

- `lib/Tr069Exec.jar` rebuild instructions: `src/tr069exec/README.md`.
- `lib/envpatch.py` has been checked against a real U-Boot environment dump.
- Validate shell scripts using `bash -n`.
- Validate Python sources using `py_compile`.
- The required runtime JAR is `lib/Tr069Exec.jar`.
- Generated classes, DEX output, duplicate JARs, APKs, caches and backup files are excluded through `.gitignore`.

## 6. Safety & Recovery

- Create and verify a full backup before performing root or bootloader operations.
- Never restore partition images from another STB model or incompatible firmware.
- Incorrect partition writes can permanently brick the device.
- Follow the device-specific backup and recovery instructions in `README.md`.
- Do not use this project on non-JHS Series STBs.

## 7. Distribution Guidelines

This repository contains the standalone public project package. Keep private research and device-specific data out of public releases.

**Never publish:**

- Firmware dumps or extracted vendor partitions.
- DRM-related proprietary material.
- Personal backup directories or partition images.
- Local debugging logs containing sensitive information.
- Private research files or unrelated development artifacts.

Before every release, inspect the staged Git changes (`git diff --cached --stat` and `git status`) rather than reviewing only the working directory.

---

**FranklinGApps** is an independent community project and is not affiliated with, endorsed by or supported by Jio.
