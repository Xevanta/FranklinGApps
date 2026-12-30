#!/usr/bin/env bash
# ============================================================================
# restore_backup.sh — Restore device from golden backup
#
# Usage:
#   ./restore_backup.sh --backup /path/to/golden_backup_YYYYMMDD_HHMMSS
#   ./restore_backup.sh --backup ... --part boot           # restore single partition
#   ./restore_backup.sh --backup ... --part all            # restore all partitions
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADB="${ADB:-adb}"
BACKUP_DIR=""
IP=""
PARTITION="all"

C_G='\033[0;32m'; C_Y='\033[1;33m'; C_R='\033[0;31m'; C_C='\033[0;36m'; C_N='\033[0m'
step() { echo -e "${C_C}[*]${C_N} $*"; }
ok()   { echo -e "${C_G}[+]${C_N} $*"; }
warn() { echo -e "${C_Y}[!]${C_N} $*"; }
die()  { echo -e "${C_R}[x]${C_N} $*" >&2; exit 1; }
confirm() {
  echo -en "${C_Y}>>> $1 Type YES to continue: ${C_N}"
  read -r ans
  [ "$ans" = "YES" ] || die "aborted by user"
}

# ---------------- args ----------------
while [ $# -gt 0 ]; do
  case "$1" in
    --backup) BACKUP_DIR="$2"; shift 2 ;;
    --ip) IP="$2"; shift 2 ;;
    --part) PARTITION="$2"; shift 2 ;;
    -h|--help) sed -n '1,8p' "$0" | sed 's/^# //'; exit 0 ;;
    *) shift ;;
  esac
done
[ -n "$BACKUP_DIR" ] || die "usage: $0 --backup /path/to/golden_backup ... [--ip 192.168.1.x] [--part boot|all]"
[ -d "$BACKUP_DIR" ] || die "backup directory not found: $BACKUP_DIR"
[ -n "$IP" ] || die "pass --ip 192.168.1.x"

# ---------------- device helpers ----------------
DEV="$IP:5555"
step "connecting to $DEV ..."
"$ADB" connect "$DEV" >/dev/null 2>&1 || true
sleep 2
"$ADB" -s "$DEV" get-state >/dev/null 2>&1 || die "device $DEV not reachable"
sh_cmd() { "$ADB" -s "$DEV" shell "$@"; }
root_cmd() { sh_cmd "/data/local/tmp/root.sh '$1'"; }

# Check root toolchain
if ! root_cmd id 2>/dev/null | grep -q "uid=0"; then
  warn "root toolchain not found — please run jio_stb_root.sh root first"
  die "cannot proceed without root access"
fi

PART="$BACKUP_DIR/partitions"
[ -d "$PART" ] || die "no partitions directory in backup: $BACKUP_DIR"

# ---------------- restore function ----------------
restore_partition() {
  local name="$1"
  local img="$PART/${name}.img"
  
  [ -f "$img" ] || { warn "image not found: $img"; return 1; }
  
  local start size
  start=$(root_cmd "cat /sys/class/block/$name/start" | tr -d '\r;' | tr -dc '0-9')
  [ -z "$start" ] && { warn "partition $name not found on device"; return 1; }
  
  step "restoring $name from $img ..."
  "$ADB" -s "$DEV" push "$img" /sdcard/${name}_restore.img >/dev/null 2>&1
  root_cmd "dd if=/sdcard/${name}_restore.img of=/dev/block/mmcblk0 bs=512 seek=$start conv=notrunc; sync" >/dev/null 2>&1
  sh_cmd "rm -f /sdcard/${name}_restore.img" >/dev/null 2>&1
  
  # Verify
  local local_sha remote_sha
  local_sha=$(sha256sum "$img" | awk '{print $1}')
  local img_size
  img_size=$(stat -f%z "$img" 2>/dev/null || stat -c%s "$img")
  local img_sectors=$(( img_size / 512 ))
  remote_sha=$(root_cmd "dd if=/dev/block/mmcblk0 bs=512 skip=$start count=$img_sectors 2>/dev/null | sha256sum" | awk '{print $1}' | tr -d '\r')
  
  if [ "$local_sha" = "$remote_sha" ]; then
    ok "$name restored & verified"
    return 0
  else
    die "$name restore verification FAILED"
  fi
}

# ---------------- main ----------------
if [ "$PARTITION" = "all" ]; then
  warn "RESTORING ALL PARTITIONS will overwrite:"
  for img in "$PART"/*.img; do
    [ -f "$img" ] && echo "  - $(basename "$img" .img)"
  done
  confirm "Continue?"
  
  for img in "$PART"/*.img; do
    [ -f "$img" ] || continue
    name=$(basename "$img" .img)
    restore_partition "$name" || true
  done
else
  confirm "Restore $PARTITION partition? Type YES:"
  restore_partition "$PARTITION"
fi

ok "Restore complete. Reboot to apply: adb -s $DEV reboot"
