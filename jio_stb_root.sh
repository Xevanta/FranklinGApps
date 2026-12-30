#!/usr/bin/env bash
# ============================================================================
# jio_stb_root_fixed.sh — root + bootloader unlock + Magisk for Jio JHS B200/C200/D200
#                         ("franklin", JioOS 2.0 / Android 11, Amlogic S905X2)
#
# Fixed for Windows Git Bash (MSYS2) + macOS/Linux:
#   - Proper Windows host path conversion (win_path) alongside MSYS_NO_PATHCONV=1
#   - Detects real Python 3 (skips Windows Store python3.exe stub)
#   - Re-connects TCP ADB across reboots; fast 512B-block + head -c SHA256 readback
#   - Supports both JHSC200 and JHSD200 ("franklin")
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LIB="$SCRIPT_DIR/lib"
ADB="${ADB:-adb}"
IP=""
PORT=5555
APK=""
MAGISK_VER="v31.1"
BACKUP_DIR="$SCRIPT_DIR/backups/$(date +%Y%m%d_%H%M%S)"
DRY=false

C_G='\033[0;32m'; C_Y='\033[1;33m'; C_R='\033[0;31m'; C_C='\033[0;36m'; C_N='\033[0m'
C_B='\033[1;34m'; C_U='\033[1;36m'
step() { echo -e "${C_C}[*]${C_N} $*"; }
ok()   { echo -e "${C_G}[+]${C_N} $*"; }
warn() { echo -e "${C_Y}[!]${C_N} $*"; }
die()  { echo -e "${C_R}[x]${C_N} $*" >&2; exit 1; }
phase() { echo; echo -e "${C_B}=======================================================${C_N}"; echo -e "${C_U}  $*${C_N}"; echo -e "${C_B}=======================================================${C_N}"; echo; }

usage() { sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

# ---------------- cross-platform helpers (Git Bash / MSYS2 safe) ----------------
IS_WINDOWS=false
case "$(uname -s 2>/dev/null || echo)" in
  MINGW*|MSYS*|CYGWIN*) IS_WINDOWS=true ;;
esac

win_path() {
  if $IS_WINDOWS && command -v cygpath >/dev/null 2>&1; then
    cygpath -w "$1"
  else
    printf '%s\n' "$1"
  fi
}

adb_cmd() {
  if $IS_WINDOWS; then
    MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL="*" "$ADB" "$@" </dev/null
  else
    "$ADB" "$@" </dev/null
  fi
}

adb_pull() {
  local src="$1" dst="$2" attempt
  for attempt in 1 2 3; do
    if adb_cmd -s "$DEV" pull "$src" "$dst" >/dev/null; then
      return 0
    fi
    warn "adb pull $src attempt $attempt failed — reconnecting..."
    [[ "$DEV" == *:* ]] && adb_cmd connect "$DEV" >/dev/null 2>&1 || true
    sleep 2
  done
  return 1
}

adb_push() {
  local src="$1" dst="$2" attempt
  for attempt in 1 2 3; do
    if adb_cmd -s "$DEV" push "$src" "$dst" >/dev/null; then
      return 0
    fi
    warn "adb push $src attempt $attempt failed — reconnecting..."
    [[ "$DEV" == *:* ]] && adb_cmd connect "$DEV" >/dev/null 2>&1 || true
    sleep 2
  done
  return 1
}

find_python() {
  local cand
  for cand in "${PYTHON:-}" python3 python \
    "/c/Users/${USERNAME:-}/AppData/Local/Programs/Python/Python312/python.exe" \
    "/c/Users/${USERNAME:-}/AppData/Local/Programs/Python/Python311/python.exe"; do
    [ -n "$cand" ] || continue
    if "$cand" -c "import sys; assert sys.version_info[0] >= 3" >/dev/null 2>&1; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  return 1
}

PY=""
ensure_python() {
  [ -n "$PY" ] && return 0
  PY="$(find_python || true)"
  [ -n "$PY" ] || die "Python 3 not found (Windows Store python3 stub skipped; install Python 3 or set PYTHON=...)"
}

py_cmd() {
  ensure_python
  "$PY" "$@"
}

# ---------------- args ----------------
CMD=""
REST_ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --ip)
      [ "$#" -ge 2 ] && [ -n "$2" ] || die "--ip requires an address"
      IP="$2"
      shift 2
      ;;
    --apk)
      [ "$#" -ge 2 ] && [ -n "$2" ] || die "--apk requires a path"
      APK="$2"
      shift 2
      ;;
    --dry-run) DRY=true; shift ;;
    -h|--help) usage ;;
    -*) die "unknown flag: $1" ;;
    *)
      if [ -z "$CMD" ]; then
        CMD="$1"
      else
        REST_ARGS+=("$1")
      fi
      shift
      ;;
  esac
done
[ -n "$CMD" ] || usage

# Resolve working ADB binary (handles ADB=dir like C:\platform-tools on Windows)
if [ -d "$ADB" ]; then
  if [ -f "$ADB/adb.exe" ]; then ADB="$ADB/adb.exe"
  elif [ -f "$ADB/adb" ]; then ADB="$ADB/adb"
  fi
fi
if [ ! -f "$ADB" ] && ! command -v "$ADB" >/dev/null 2>&1; then
  if command -v adb >/dev/null 2>&1; then
    ADB="$(command -v adb)"
  elif [ -f "/c/Users/${USERNAME:-}/.gemini/antigravity/scratch/scrcpy/scrcpy-win64-v5.2/adb.exe" ]; then
    ADB="/c/Users/${USERNAME:-}/.gemini/antigravity/scratch/scrcpy/scrcpy-win64-v5.2/adb.exe"
  else
    die "adb not found (set ADB=/path/to/adb.exe)"
  fi
fi

# ---------------- device helpers ----------------
DEV=""
setup_device() {
  if [ -n "$IP" ]; then
    step "connecting to $IP:$PORT ..."
    adb_cmd connect "$IP:$PORT" >/dev/null 2>&1 || true
    sleep 1
    DEV="$IP:$PORT"
  else
    local n
    n=$(adb_cmd devices | sed 1d | grep -cw "device" || true)
    [ "$n" -ge 1 ] || die "no device. pass --ip <box-ip> (find it on your router)"
    DEV=$(adb_cmd devices | sed 1d | grep -w "device" | head -1 | awk '{print $1}')
  fi
  adb_cmd -s "$DEV" get-state >/dev/null 2>&1 || die "device $DEV not reachable (try --ip)"
}

sh_cmd()   { adb_cmd -s "$DEV" shell "$@"; }
root_cmd() { sh_cmd "/data/local/tmp/root.sh '$1'"; }

wait_for_boot() {
  step "waiting for device (may take 1-3 min) ..."
  sleep 4
  for _ in $(seq 1 40); do
    if [[ "$DEV" == *:* ]]; then
      adb_cmd connect "$DEV" >/dev/null 2>&1 || true
    fi
    if [ "$(sh_cmd getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; then
      return 0
    fi
    sleep 5
  done
  die "timed out waiting for device $DEV to boot back up"
}

guard_device() {
  local model fp
  model=$(sh_cmd getprop ro.product.model | tr -d '\r')
  fp=$(sh_cmd getprop ro.build.fingerprint | tr -d '\r')
  step "device: model=$model fingerprint=$fp"
  if { [ "$model" != "JHSD200" ] && [ "$model" != "JHSC200" ] && [ "$model" != "JHSB200" ]; } || [[ "$fp" != *franklin* ]]; then
    warn "THIS SCRIPT IS FOR JHS C200/D200 (franklin) ONLY."
    warn "Your device differs — continuing can brick the box."
    confirm "Continue anyway on $model?"
  fi
  local crypto
  crypto=$(sh_cmd getprop ro.crypto.state | tr -d '\r')
  if [ "$crypto" = "file" ] || [ "$crypto" = "block" ]; then
    warn "/data is ENCRYPTED (ro.crypto.state=$crypto): unlocking the bootloader"
    warn "will very likely FACTORY-RESET the box on next boot."
    confirm "Continue despite encryption wipe risk?"
  fi
}

confirm() {
  echo -en "${C_Y}>>> $1 Type YES to continue: ${C_N}"
  read -r ans
  [ "$ans" = "YES" ] || die "aborted by user"
}

part_start() { root_cmd "cat /sys/class/block/$1/start" | tr -d '\r;' | tr -dc '0-9'; }
part_size()  { root_cmd "cat /sys/class/block/$1/size"  | tr -d '\r;' | tr -dc '0-9'; }

require_root_toolchain() {
  root_cmd id 2>/dev/null | grep -q "uid=0" || {
    warn "root toolchain not deployed yet — running 'root' step first"
    cmd_root
  }
}

# ---------------- subcommands ----------------
cmd_status() {
  setup_device
  guard_device
  echo
  step "boot state:"
  sh_cmd "getprop ro.boot.vbmeta.device_state; getprop ro.boot.verifiedbootstate; getprop ro.build.version.security_patch" | tr -d '\r'
  step "root toolchain (tr069native):"
  if root_cmd id 2>/dev/null | grep -q uid=0; then ok "present: $(root_cmd id | head -1 | tr -d '\r')"; else warn "not deployed (run: root)"; fi
  step "magisk:"
  local mv
  mv=$(sh_cmd "su -v" 2>/dev/null | tr -d '\r' || true)
  if [ -n "$mv" ]; then ok "su available: $mv"; else warn "no su (run: magisk) — or shell not yet approved in Magisk app"; fi
  sh_cmd "getprop init.svc.magiskd" | tr -d '\r' | sed 's/^/  magiskd: /'
  step "adb tip: if the box power-cycles it may get a new IP (DHCP)."
}

cmd_root() {
  setup_device
  guard_device
  phase "STEP 1: Deploy Root Toolchain (tr069native)"
  step "deploying tr069native root toolchain to /data/local/tmp ..."
  [ -f "$LIB/Tr069Exec.jar" ] || die "lib/Tr069Exec.jar missing (see README to build)"
  if $DRY; then ok "dry-run: would push Tr069Exec.jar + root.sh"; return; fi
  adb_cmd -s "$DEV" push "$(win_path "$LIB/Tr069Exec.jar")" /data/local/tmp/Tr069Exec.jar >/dev/null \
    || die "failed to push Tr069Exec.jar"
  sh_cmd "printf '%s\n' '#!/system/bin/sh' 'CLASSPATH=/data/local/tmp/Tr069Exec.jar exec /system/bin/app_process / Tr069Exec exec 14 \"\$1\"' > /data/local/tmp/root.sh; chmod 755 /data/local/tmp/root.sh"
  sleep 1
  root_cmd id | grep -q "uid=0" || die "root exec failed — is the tr069native service running? (service check tr069native)"
  ok "ROOT SHELL ACTIVE: $(root_cmd id | head -1 | tr -d '\r')"
  ok "usage: adb -s $DEV shell \"/data/local/tmp/root.sh '<cmd>'\""
  phase "STEP 1 COMPLETE: Root shell ready via tr069native"
}

cmd_unlock() {
  setup_device
  guard_device
  require_root_toolchain
  ensure_python
  phase "STEP 2: Bootloader Unlock (env partition)"

  mkdir -p "$BACKUP_DIR"

  local start size
  start=$(part_start env); size=$(part_size env)
  [ -n "$start" ] && [ -n "$size" ] || die "cannot read env partition geometry"
  step "env partition: start=$start sectors, size=$size sectors"

  local cur
  cur=$(sh_cmd getprop ro.boot.vbmeta.device_state | tr -d '\r')
  if [ "$cur" = "unlocked" ]; then ok "bootloader already unlocked — nothing to do"; return; fi

  local w_env_py w_part w_unl w_ver
  w_env_py="$(win_path "$LIB/envpatch.py")"
  w_part="$(win_path "$BACKUP_DIR/env_part.bin")"
  w_unl="$(win_path "$BACKUP_DIR/env_unlocked.bin")"
  w_ver="$(win_path "$BACKUP_DIR/env_verify.bin")"

  step "backing up env partition -> $BACKUP_DIR/env_part.bin"
  if ! $DRY; then
    root_cmd "dd if=/dev/block/mmcblk0 of=/sdcard/env_part.bin bs=512 skip=$start count=$size" >/dev/null \
      || die "failed to dump env partition on device"
    adb_cmd -s "$DEV" pull /sdcard/env_part.bin "$w_part" >/dev/null \
      || die "adb pull /sdcard/env_part.bin failed (dest: $w_part)"
    sh_cmd rm -f /sdcard/env_part.bin >/dev/null || true
    [ -s "$BACKUP_DIR/env_part.bin" ] || die "env backup missing or empty: $BACKUP_DIR/env_part.bin"
  fi

  step "patching lock bit (10100000 = unlocked) ..."
  if $DRY; then ok "dry-run: would patch + write env"; return; fi
  py_cmd "$w_env_py" inspect "$w_part"
  py_cmd "$w_env_py" unlock  "$w_part" "$w_unl"
  py_cmd "$w_env_py" verify  "$w_unl"

  confirm "WRITE the unlocked env to flash? (backup saved in $BACKUP_DIR)"
  adb_cmd -s "$DEV" push "$w_unl" /sdcard/env_unlocked.bin >/dev/null \
    || die "adb push env_unlocked.bin failed"
  root_cmd "dd if=/sdcard/env_unlocked.bin of=/dev/block/mmcblk0 bs=512 seek=$start conv=notrunc; sync" >/dev/null \
    || die "dd write env_unlocked.bin failed"
  sh_cmd rm -f /sdcard/env_unlocked.bin >/dev/null || true

  step "verifying readback ..."
  root_cmd "dd if=/dev/block/mmcblk0 of=/sdcard/env_verify.bin bs=512 skip=$start count=256" >/dev/null \
    || die "failed to read back env partition"
  adb_cmd -s "$DEV" pull /sdcard/env_verify.bin "$w_ver" >/dev/null \
    || die "adb pull env_verify.bin failed"
  sh_cmd rm -f /sdcard/env_verify.bin >/dev/null || true
  py_cmd "$w_env_py" verify "$w_ver" || {
    warn "readback mismatch — restoring backup"
    cmd_restore_env "$BACKUP_DIR/env_part.bin"
    die "unlock aborted (restored)"
  }

  ok "env written & verified. Rebooting ..."
  sh_cmd reboot >/dev/null 2>&1 || true
  wait_for_boot

  local st
  st=$(sh_cmd getprop ro.boot.vbmeta.device_state | tr -d '\r')
  [ "$st" = "unlocked" ] && ok "BOOTLOADER UNLOCKED (device_state=$st, verifiedbootstate=$(sh_cmd getprop ro.boot.verifiedbootstate | tr -d '\r'))" \
                        || die "device_state=$st after reboot — investigate before retrying"
  phase "STEP 2 COMPLETE: Bootloader is now UNLOCKED"
}

cmd_restore_env() {
  setup_device
  require_root_toolchain
  ensure_python
  local f="${1:-${REST_ARGS[0]:-$BACKUP_DIR/env_part.bin}}"
  [ -f "$f" ] || die "no env backup found: $f"
  local w_env_py w_f start
  w_env_py="$(win_path "$LIB/envpatch.py")"
  w_f="$(win_path "$f")"
  start=$(part_start env)
  [ -n "$start" ] || die "cannot read env partition start sector"
  py_cmd "$w_env_py" verify "$w_f" || die "backup itself is corrupt: $f"
  confirm "RESTORE env from $f ?"
  adb_cmd -s "$DEV" push "$w_f" /sdcard/env_restore.bin >/dev/null \
    || die "failed to push env backup"
  root_cmd "dd if=/sdcard/env_restore.bin of=/dev/block/mmcblk0 bs=512 seek=$start conv=notrunc; sync" >/dev/null \
    || die "dd restore env failed"
  sh_cmd rm -f /sdcard/env_restore.bin >/dev/null || true
  ok "env restored (stock locked state). Reboot to apply."
}

cmd_magisk() {
  setup_device
  guard_device
  require_root_toolchain
  phase "STEP 3: Magisk Installation (persistent root)"
  mkdir -p "$BACKUP_DIR"
  local work; work="$(mktemp -d)"

  if [ -z "$APK" ]; then
    if ls "$SCRIPT_DIR"/Magisk-*.apk >/dev/null 2>&1; then
      APK=$(ls "$SCRIPT_DIR"/Magisk-*.apk | head -1)
    else
      step "downloading Magisk $MAGISK_VER ..."
      curl -fsSL -o "$(win_path "$SCRIPT_DIR/Magisk-$MAGISK_VER.apk")" \
        "https://github.com/topjohnwu/Magisk/releases/download/$MAGISK_VER/Magisk-$MAGISK_VER.apk" \
        || die "failed to download Magisk $MAGISK_VER"
      APK="$SCRIPT_DIR/Magisk-$MAGISK_VER.apk"
    fi
  fi
  [ -f "$APK" ] || die "Magisk APK not found: $APK"
  ok "using APK: $APK"

  step "unpacking patch kit ..."
  local w_apk w_work
  w_apk="$(win_path "$APK")"
  w_work="$(win_path "$work")"
  if command -v unzip >/dev/null 2>&1; then
    unzip -o -q "$APK" "assets/boot_patch.sh" "assets/util_functions.sh" \
        "lib/armeabi-v7a/libbusybox.so" "lib/armeabi-v7a/libmagiskboot.so" \
        "lib/armeabi-v7a/libmagiskinit.so" "lib/armeabi-v7a/libmagisk.so" \
        "lib/armeabi-v7a/libinit-ld.so" "lib/armeabi-v7a/libmagiskpolicy.so" -d "$work"
  else
    py_cmd -c "import sys, zipfile
files = [
    'assets/boot_patch.sh', 'assets/util_functions.sh',
    'lib/armeabi-v7a/libbusybox.so', 'lib/armeabi-v7a/libmagiskboot.so',
    'lib/armeabi-v7a/libmagiskinit.so', 'lib/armeabi-v7a/libmagisk.so',
    'lib/armeabi-v7a/libinit-ld.so', 'lib/armeabi-v7a/libmagiskpolicy.so',
]
with zipfile.ZipFile(sys.argv[1]) as z:
    for f in files:
        z.extract(f, sys.argv[2])
" "$w_apk" "$w_work"
  fi
  mkdir -p "$work/kit"
  cp "$work/assets/boot_patch.sh" "$work/assets/util_functions.sh" "$work/kit/"
  cp "$work/lib/armeabi-v7a/libbusybox.so"      "$work/kit/busybox"
  cp "$work/lib/armeabi-v7a/libmagiskboot.so"   "$work/kit/magiskboot"
  cp "$work/lib/armeabi-v7a/libmagiskinit.so"   "$work/kit/magiskinit"
  cp "$work/lib/armeabi-v7a/libmagisk.so"       "$work/kit/magisk"
  cp "$work/lib/armeabi-v7a/libinit-ld.so"      "$work/kit/init-ld"
  cp "$work/lib/armeabi-v7a/libmagiskpolicy.so" "$work/kit/magiskpolicy"

  local bstart bsize
  bstart=$(part_start boot); bsize=$(part_size boot)
  [ -n "$bstart" ] && [ -n "$bsize" ] || die "cannot read boot partition geometry"
  step "boot partition: start=$bstart size=$bsize sectors"
  step "dumping stock boot -> $BACKUP_DIR/boot_stock.img"
  local w_boot_stock w_boot_magisk
  w_boot_stock="$(win_path "$BACKUP_DIR/boot_stock.img")"
  w_boot_magisk="$(win_path "$BACKUP_DIR/boot_magisk.img")"

  if ! $DRY; then
    root_cmd "dd if=/dev/block/mmcblk0 of=/sdcard/boot_stock.img bs=512 skip=$bstart count=$bsize" >/dev/null \
      || die "failed to dump stock boot"
    adb_pull /sdcard/boot_stock.img "$w_boot_stock" \
      || die "failed to pull stock boot"
    sh_cmd rm -f /sdcard/boot_stock.img >/dev/null || true
    head -c8 "$BACKUP_DIR/boot_stock.img" | grep -q "ANDROID!" || die "boot dump doesn't look like a boot image"
    shasum -a 256 "$BACKUP_DIR/boot_stock.img" > "$BACKUP_DIR/boot_stock.img.sha256" 2>/dev/null || \
      sha256sum "$BACKUP_DIR/boot_stock.img" > "$BACKUP_DIR/boot_stock.img.sha256"
  else
    ok "dry-run: would dump boot, patch, flash"
    rm -rf "$work"
    return
  fi

  step "pushing patch kit ..."
  sh_cmd "rm -rf /data/local/tmp/magisk; mkdir -p /data/local/tmp/magisk"
  for f in "$work/kit/"*; do
    adb_push "$(win_path "$f")" /data/local/tmp/magisk/ \
      || die "failed to push $(basename "$f")"
  done
  adb_push "$w_boot_stock" /data/local/tmp/magisk/boot_stock.img \
    || die "failed to push boot_stock.img"
  sh_cmd "chmod 755 /data/local/tmp/magisk/*"

  step "patching (headless, BOOTMODE=true) ..."
  local out
  out=$(sh_cmd "cd /data/local/tmp/magisk && BOOTMODE=true sh boot_patch.sh /data/local/tmp/magisk/boot_stock.img" 2>&1) || true
  echo "$out" | grep -E "^(-|SZ|Failed)" | head -12 || true
  sh_cmd "ls -la /data/local/tmp/magisk/new-boot.img" | grep -q new-boot || {
    echo "$out" | tail -20; rm -rf "$work"; die "patching produced no new-boot.img"; }
  adb_pull /data/local/tmp/magisk/new-boot.img "$w_boot_magisk" \
    || die "failed to pull new-boot.img"
  rm -rf "$work"
  ok "patched image: $BACKUP_DIR/boot_magisk.img ($(wc -c < "$BACKUP_DIR/boot_magisk.img" | tr -d '[:space:]') bytes)"

  local patched_bytes partition_bytes
  patched_bytes=$(wc -c < "$BACKUP_DIR/boot_magisk.img" | tr -d '[:space:]')
  partition_bytes=$(( bsize * 512 ))
  [ "$patched_bytes" -le "$partition_bytes" ] || die "patched image is larger than boot partition ($patched_bytes > $partition_bytes bytes)"
  confirm "FLASH patched boot to the boot partition? (stock backup in $BACKUP_DIR)"
  adb_push "$w_boot_magisk" /sdcard/boot_magisk.img || die "failed to push patched boot image"
  root_cmd "dd if=/sdcard/boot_magisk.img of=/dev/block/mmcblk0 bs=512 seek=$bstart conv=notrunc && sync" >/dev/null || die "patched boot write failed"
  sh_cmd rm -f /sdcard/boot_magisk.img >/dev/null 2>&1 || true

  step "verifying flash (SHA256 of exact image bytes) ..."
  local local_sha remote_sha
  local_sha=$( (shasum -a 256 "$BACKUP_DIR/boot_magisk.img" 2>/dev/null || sha256sum "$BACKUP_DIR/boot_magisk.img") | awk '{print $1}')
  remote_sha=$(root_cmd "dd if=/dev/block/mmcblk0 bs=512 skip=$bstart count=$bsize 2>/dev/null | head -c $patched_bytes | sha256sum" | awk '{print $1}' | tr -d '\r')
  if [ -z "$local_sha" ] || [ "$local_sha" != "$remote_sha" ]; then
    warn "READBACK MISMATCH — restoring stock boot"
    cmd_restore_boot "$BACKUP_DIR/boot_stock.img"
    die "flash verification failed (stock restored)"
  fi
  ok "flash verified: $local_sha"

  step "installing Magisk app ..."
  adb_cmd -s "$DEV" install -r "$(win_path "$APK")" >/dev/null 2>&1 || warn "app install failed (install it manually later)"
  step "rebooting into Magisk ..."
  sh_cmd reboot >/dev/null 2>&1 || true
  wait_for_boot
  ok "booted. su version: $(sh_cmd 'su -v' 2>/dev/null | tr -d '\r' || echo 'n/a (see README: approve Shell in Magisk app first)')"
  cat <<'EOF'

  FIRST-RUN NOTE: grant adb shell root once from the TV:
    open the Magisk app -> Superuser tab -> enable "Shell" (com.android.shell),
    or re-run `su -c id` from adb while the app is open, then approve.
  Verify:  adb shell "su -c id"   ->  uid=0(root) ... u:r:magisk:s0
EOF
  phase "STEP 3 COMPLETE: Magisk installed (approve Shell in Magisk app)"
}

cmd_restore_boot() {
  local img="${1:-}"
  [ -n "$img" ] && [ -f "$img" ] || die "usage: restore-boot <stock-boot.img>"
  [ "$(head -c 8 "$img" 2>/dev/null)" = "ANDROID!" ] || die "not an Android boot image: $img"

  local img_bytes bstart bsize partition_bytes local_sha remote_sha
  img_bytes=$(wc -c < "$img" | tr -d '[:space:]')
  [[ "$img_bytes" =~ ^[0-9]+$ ]] && [ "$img_bytes" -gt 0 ] || die "cannot determine image size: $img"

  setup_device
  require_root_toolchain
  bstart=$(part_start boot)
  bsize=$(part_size boot)
  [[ "$bstart" =~ ^[0-9]+$ ]] && [[ "$bsize" =~ ^[0-9]+$ ]] && [ "$bsize" -gt 0 ] || die "cannot read valid boot partition geometry"
  partition_bytes=$(( bsize * 512 ))
  [ "$img_bytes" -le "$partition_bytes" ] || die "image is larger than boot partition ($img_bytes > $partition_bytes bytes)"

  confirm "RESTORE boot partition from $img ($img_bytes bytes)?"
  adb_cmd -s "$DEV" push "$(win_path "$img")" /sdcard/boot_restore.img >/dev/null || die "failed to push boot image"
  root_cmd "dd if=/sdcard/boot_restore.img of=/dev/block/mmcblk0 bs=512 seek=$bstart conv=notrunc && sync" >/dev/null || die "boot write failed; do not reboot until the device state is checked"

  local_sha=$( (shasum -a 256 "$img" 2>/dev/null || sha256sum "$img") | awk '{print $1}')
  remote_sha=$(root_cmd "dd if=/dev/block/mmcblk0 bs=512 skip=$bstart count=$bsize 2>/dev/null | head -c $img_bytes | sha256sum" | awk '{print $1}' | tr -d '\r')
  sh_cmd rm -f /sdcard/boot_restore.img >/dev/null 2>&1 || true

  [ -n "$local_sha" ] && [ "$local_sha" = "$remote_sha" ] || die "restore verification FAILED (local=$local_sha, device=$remote_sha); do not reboot"
  ok "boot restored & verified. Reboot when ready."
}

cmd_full() {
  phase "RUNNING FULL CHAIN: Root -> Unlock -> Magisk"
  cmd_root
  cmd_unlock
  setup_device
  cmd_magisk
  phase "FULL CHAIN COMPLETE: tr069native root + unlocked bootloader + Magisk"
  ok "Device is now rooted with Magisk. Approve Shell in Magisk app on the TV."
}

case "$CMD" in
  status)       cmd_status ;;
  root)         cmd_root ;;
  unlock)       cmd_unlock ;;
  magisk)       cmd_magisk ;;
  full)         cmd_full ;;
  restore-env)  cmd_restore_env "${REST_ARGS[@]}" ;;
  restore-boot) cmd_restore_boot "${REST_ARGS[@]}" ;;
  *)            usage ;;
esac
