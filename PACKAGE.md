# Package Notes — Jio JHS D200 v3 (`franklin`)

Confirmed working only on the Jio JHS D200 v3 as of the date below. No other devices have been tested. User-facing setup, safety warnings, and restore instructions live in [README.md](README.md), including the bricking and device-compatibility warnings. This file records the package's verification status for maintainers.

## Package contents

| Path | Purpose |
|---|---|
| `jio_stb_root.sh` | Main entry point: `status`, `root`, `unlock`, `magisk`, `full`, `restore-env`, and `restore-boot` |
| `full_backup.sh` | Dynamic partition backup with per-file checksum verification |
| `restore_backup.sh` | Restore helper for full-backup images |
| `lib/Tr069Exec.jar` | DEX Binder client for the stock `tr069native` daemon |
| `lib/envpatch.py` | U-Boot environment inspection, lock patching, and CRC verification |
| `src/` | Java sources and rebuild notes |
| `README.md` / `QUICKSTART.md` | Full guide and short first-run guide |
| `EXAMPLE_OUTPUT.md` | Example command output |
| `LICENSE` | MIT license for this project's original code |

The Magisk APK is **not tracked in Git**. The main script downloads the verified release when needed, or accepts `--apk`.

## Verified configuration

- Device: Jio JHS D200 v3 (model `JHSD200`, codename `franklin`)
- Fingerprint: `Jio/UHDHybridSTB/franklin:11/11.3.46/20260917:user/release-keys`
- SoC: Amlogic **S905X2-class (G12A)**
- Userspace: 32-bit `armeabi-v7a`
- Kernel: 4.9.269 (64-bit)
- GPU: Mali-G31 / Bifrost
- Date verified: 2026-11-02

## End-to-end tested behavior

1. UID 0 command execution through the stock `tr069native` Binder service.
2. Bootloader unlock through a raw environment-partition write with CRC-valid readback.
3. Headless boot patching with Magisk's official scripts and SHA-256-verified flashing.
4. Automatic environment and boot backups before modification.
5. Model, encryption-state, confirmation, and readback safety checks.

## Build and validation notes

- Rebuild notes for `lib/Tr069Exec.jar`: [src/tr069exec/README.md](src/tr069exec/README.md).
- `lib/envpatch.py` was checked against a real environment dump.
- Shell sources should pass `bash -n`; Python sources should pass `py_compile` before release.
- The required runtime JAR is `lib/Tr069Exec.jar`; generated classes, DEX output, duplicate JARs, APKs, caches, and backups are excluded by `.gitignore`.

## Distribution warning

This directory is the standalone public package. Do not copy firmware dumps, extracted vendor partitions, DRM material, backup directories, local logs, or research files from any private workspace into it. Always review the staged files—not only the working directory—before publishing.
