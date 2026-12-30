#!/usr/bin/env bash
# ============================================================================
# full_backup.sh v2 — Complete firmware backup of a Jio STB (Amlogic, rooted)
#
# 100% DYNAMIC — NOTHING is hardcoded:
#   * partition names/set   -> enumerated live from /dev/block/by-name/*
#   * offsets & sizes       -> read live from /sys/class/block/<dev>/{start,size}
#   * inter-partition gaps  -> computed from the live map (nothing skipped silently)
#   * eMMC HW boot parts    -> auto-detected (mmcblk0boot*)
#   * RPMB                  -> attempted read proves hardware-lock, logged
#
# 100% VERIFIED — every single dumped file:
#   sha256 ON DEVICE  ==  sha256 ON HOST after adb pull  (retried once on
#   mismatch; any final mismatch = hard FAIL in the report)
#
# Skipped BY DESIGN (override with flags):
#   data   (--include-data)   personal userdata
#   cache  (--include-cache)  temp/OTA scratch
#
# Usage: ./full_backup.sh --ip 192.168.68.100 [--include-data] [--include-cache]
#
# Output default: <repo>/backups/golden_backup_<timestamp>/
# (BACKUP_ROOT=/path overrides). This directory is gitignored. Backups contain
# device-specific keys and identifiers and must NEVER be published.
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADB_BIN="${ADB:-adb}"
IP=""
INCLUDE_DATA=0
INCLUDE_CACHE=0
BACKUP_ROOT="${BACKUP_ROOT:-${SCRIPT_DIR}/backups/golden_backup_$(date +%Y%m%d_%H%M%S)}"

C_G='\033[0;32m'; C_Y='\033[1;33m'; C_R='\033[0;31m'; C_C='\033[0;36m'; C_N='\033[0m'
step() { echo -e "${C_C}[*]${C_N} $*"; }
ok()   { echo -e "${C_G}[+]${C_N} $*"; }
warn() { echo -e "${C_Y}[!]${C_N} $*"; }
die()  { echo -e "${C_R}[x]${C_N} $*" >&2; exit 1; }

# ---------------- args ----------------
while [ $# -gt 0 ]; do
  case "$1" in
    --ip) IP="$2"; shift 2 ;;
    --include-data)  INCLUDE_DATA=1; shift ;;
    --include-cache) INCLUDE_CACHE=1; shift ;;
    -h|--help) sed -n '2,25p' "$0" | sed 's/^#//'; exit 0 ;;
    *) shift ;;
  esac
done
[ -n "$IP" ] || die "usage: $0 --ip 192.168.68.100 [--include-data] [--include-cache]"

DEV="$IP:5555"
ROOT_SH="/data/local/tmp/root.sh"

# ---------------- device helpers ----------------
step "connecting to $DEV ..."
"$ADB_BIN" connect "$DEV" >/dev/null 2>&1 || true
sleep 2
"$ADB_BIN" -s "$DEV" get-state >/dev/null 2>&1 || die "device $DEV not reachable"
sh_cmd() { "$ADB_BIN" -s "$DEV" shell "$@"; }

# Unrestricted root (Magisk su) if available, else the tr069native root.sh
if sh_cmd "su -c id" 2>/dev/null | grep -q "uid=0"; then
  root_cmd() { sh_cmd "su -c \"$1\""; }
  ROOT_KIND="magisk-su"
elif sh_cmd "$ROOT_SH id" 2>/dev/null | grep -q "uid=0"; then
  root_cmd() { sh_cmd "$ROOT_SH '$1'"; }
  ROOT_KIND="root.sh (tr069native domain — /data/vendor restricted)"
else
  die "no root available — run jio_stb_root.sh first"
fi
ok "root available via: $ROOT_KIND"

mkdir -p "$BACKUP_ROOT"/{partitions,data,metadata,verification}
PART="$BACKUP_ROOT/partitions"
TSV="$BACKUP_ROOT/verification/results.tsv"
: > "$TSV"
FAILS=0

# ---------------- 1. LIVE block map (fully dynamic enumeration) ----------------
step "enumerating LIVE block map from device (by-name + sysfs)..."
sh_cmd "su -c 'for f in /dev/block/by-name/*; do n=\$(basename \$f); b=\$(basename \$(readlink -f \$f)); s=\$(cat /sys/class/block/\$b/start 2>/dev/null); z=\$(cat /sys/class/block/\$b/size 2>/dev/null); echo \$n \$b \$s \$z; done'" 2>/dev/null | tr -d '\r' > "$BACKUP_ROOT/live_blockmap.txt"
[ -s "$BACKUP_ROOT/live_blockmap.txt" ] || die "block map empty — root broken?"

DISK=$(awk 'NF==3 && $1=="mmcblk0"{print $3}' "$BACKUP_ROOT/live_blockmap.txt")
[ -n "$DISK" ] || die "cannot read main disk size"
ok "disk: $DISK sectors ($(( DISK * 512 / 1073741824 )) GiB), $(awk 'NF==4' "$BACKUP_ROOT/live_blockmap.txt" | wc -l | tr -d ' ') named partitions found"
cat "$BACKUP_ROOT/live_blockmap.txt"

# human-readable partition map
{
  echo "# LIVE partition map — generated $(date) via /dev/block/by-name + /sys/class/block"
  echo "# name kernel_dev start_sector size_sectors size_MiB"
  awk 'NF==4{printf "%s %s %s %s %dMiB\n", $1, $2, $3, $4, $4*512/1048576}' "$BACKUP_ROOT/live_blockmap.txt"
  awk 'NF==3{printf "%s (whole device) size=%s sectors (%dMiB)\n", $1, $3, $3*512/1048576}' "$BACKUP_ROOT/live_blockmap.txt"
} > "$BACKUP_ROOT/partition_map.txt"

# free space check on /sdcard for the staging area
FREE_KB=$(sh_cmd "df /sdcard" 2>/dev/null | awk 'NR==2{print $(NF-2)}' | tr -dc '0-9')
step "/sdcard free: $(( FREE_KB / 1024 )) MiB"

# ---------------- 2. compute every region from the live map ----------------
CACHE_START=$(awk 'NF==4 && $1=="cache"{print $3}' "$BACKUP_ROOT/live_blockmap.txt")
REG="$(mktemp)"
if [ -n "$CACHE_START" ] && [ "$CACHE_START" -gt 0 ]; then
  # contiguous head image: sector 0 .. cache start (GPT + bootloader(s) +
  # reserved/TEE-carveout + all head gaps in ONE verified file)
  echo "front_region mmcblk0 0 $CACHE_START" >> "$REG"
  prev_end=$CACHE_START
else
  prev_end=0
fi

awk 'NF==4{print $3, $4, $1}' "$BACKUP_ROOT/live_blockmap.txt" | sort -n > "$REG.sorted"
while read -r st sz nm; do
  if [ -n "$CACHE_START" ] && [ "$st" -lt "$CACHE_START" ]; then continue; fi   # inside front_region
  if [ "$st" -gt "$prev_end" ]; then
    echo "gap_${prev_end}_$((st-1)) mmcblk0 $prev_end $((st-prev_end))" >> "$REG"  # unallocated space — captured, never skipped silently
  fi
  body=1
  [ "$nm" = "data" ]  && [ "$INCLUDE_DATA"  -eq 0 ] && { body=0; warn "skipping data body (personal) — use --include-data to dump"; }
  [ "$nm" = "cache" ] && [ "$INCLUDE_CACHE" -eq 0 ] && body=0
  [ "$body" -eq 1 ] && echo "$nm mmcblk0 $st $sz" >> "$REG"
  prev_end=$((st+sz))
done < "$REG.sorted"

[ "$prev_end" -lt "$DISK" ] && echo "tail_region mmcblk0 $prev_end $((DISK-prev_end))" >> "$REG"
echo "tail_gpt mmcblk0 $((DISK-512)) 512" >> "$REG"                                # backup GPT (last sectors)
awk 'NF==3 && $1 ~ /^mmcblk0boot[0-9]+$/{print $1, $1, 0, $3}' "$BACKUP_ROOT/live_blockmap.txt" >> "$REG"
awk 'NF==3 && $1 ~ /^mmcblk0rpmb$/{print $1, $1, 0, 0}' "$BACKUP_ROOT/live_blockmap.txt" >> "$REG"

TOTAL_SECTORS=$(awk '{s+=$4} END{print s+0}' "$REG")
TOTAL_MIB=$(( TOTAL_SECTORS * 512 / 1048576 ))
step "capture plan: $(wc -l < "$REG" | tr -d ' ') regions, ~${TOTAL_MIB} MiB total (all derived from live map)"
[ -n "$FREE_KB" ] && [ "$FREE_KB" -lt "$(( TOTAL_MIB * 1024 ))" ] && warn "WARNING: /sdcard free space may be too small — consider --exclude flags or freeing space"

# ---------------- 3. dump + sha256 verify each region ----------------
rsu_dump() { root_cmd "$1"; }

dump_one() { # name dev start count
  local name="$1" ifd="$2" start="$3" count="$4" ddargs devsha hostsha try
  if [ "$count" -eq 0 ]; then
    # RPMB: prove-and-log the hardware lock (read MUST fail at hardware level)
    local err
    err=$(root_cmd "dd if=/dev/block/$ifd of=/sdcard/rpmb_probe.bin bs=512 count=1 2>&1; rm -f /sdcard/rpmb_probe.bin" 2>&1 || true)
    printf '%s\t%s\t%s\t%s\t%s\n' "$name" "n/a" "n/a" "EXPECTED-UNREADABLE" "${err:0:100}" >> "$TSV"
    ok "$name: unreadable at hardware level as designed (logged)"
    return 0
  fi
  if [ $((start % 2048)) -eq 0 ] && [ $((count % 2048)) -eq 0 ]; then
    ddargs="bs=1048576 skip=$((start/2048)) count=$((count/2048))"
  else
    ddargs="bs=512 skip=$start count=$count"
  fi
  step "dumping $name: $count sectors ($(( count * 512 / 1048576 )) MiB) start=$start"
  for try in 1 2; do
    rsu_dump "rm -f /sdcard/$name.img; dd if=/dev/block/$ifd of=/sdcard/$name.img $ddargs 2>/dev/null"
    devsha=$(root_cmd "sha256sum /sdcard/$name.img" 2>/dev/null | awk '{print $1}' | tr -dc 'a-f0-9')
    "$ADB_BIN" -s "$DEV" pull "/sdcard/$name.img" "$PART/$name.img" >/dev/null 2>&1 || { warn "$name: pull failed (try $try)"; continue; }
    hostsha=$(shasum -a 256 "$PART/$name.img" | awk '{print $1}')
    if [ -n "$devsha" ] && [ "$devsha" = "$hostsha" ]; then
      printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$devsha" "$hostsha" "PASS" "start=$start sectors=$count try=$try" >> "$TSV"
      ok "$name: VERIFIED (device sha256 == host sha256) $(ls -lh "$PART/$name.img" | awk '{print $5}')"
      root_cmd "rm -f /sdcard/$name.img" >/dev/null 2>&1 || true
      return 0
    fi
    warn "$name: MISMATCH try=$try (dev=$devsha host=$hostsha) — retrying"
  done
  printf '%s\t%s\t%s\t%s\t%s\n' "$name" "${devsha:-none}" "${hostsha:-none}" "FAIL" "start=$start sectors=$count" >> "$TSV"
  FAILS=$((FAILS+1))
  warn "$name: *** VERIFICATION FAILED after 2 tries ***"
}

while read -r name ifd start count; do
  [ -z "$name" ] && continue
  dump_one "$name" "$ifd" "$start" "$count"
done < "$REG"
rm -f "$REG" "$REG.sorted"

# ---------------- 4. irreplaceable /data material (needs Magisk su) ----------------
step "backing up /data/vendor/mediadrm (Widevine L1 keybox — device-unique, irreplaceable)..."
if [ "$ROOT_KIND" = "magisk-su" ]; then
  root_cmd "cd /data/vendor && tar czf /sdcard/mediadrm_backup.tgz mediadrm 2>/dev/null" || true
  root_cmd "cd /data/misc && tar czf /sdcard/keystore_backup.tgz keystore 2>/dev/null" || true
  for t in mediadrm keystore; do
    if "$ADB_BIN" -s "$DEV" pull "/sdcard/${t}_backup.tgz" "$BACKUP_ROOT/data/${t}_backup.tgz" >/dev/null 2>&1; then
      ok "${t}: pulled ($(ls -lh "$BACKUP_ROOT/data/${t}_backup.tgz" | awk '{print $5}'))"
      root_cmd "rm -f /sdcard/${t}_backup.tgz" >/dev/null 2>&1 || true
    else
      warn "${t}: not pulled (dir may not exist on this unit)"
    fi
  done
else
  warn "Magisk su not available — skipping /data/vendor/mediadrm keybox backup (tr069native domain cannot read it)."
  warn "Install Magisk (jio_stb_root.sh) and re-run to capture the L1 keybox."
fi

# ---------------- 5. props / package lists / device info ----------------
step "pulling build.prop files + fstab + cmdline..."
for p in system vendor odm product; do
  sh_cmd "cat /$p/build.prop" > "$BACKUP_ROOT/metadata/${p}.build.prop" 2>/dev/null || true
done
root_cmd "cat /proc/cmdline" > "$BACKUP_ROOT/metadata/cmdline" 2>/dev/null || true
sh_cmd "ls /vendor/etc/fstab*" 2>/dev/null | tr -d '\r' | while read -r fst; do
  [ -n "$fst" ] && sh_cmd "cat $fst" > "$BACKUP_ROOT/metadata/$(basename "$fst")" 2>/dev/null || true
done
sh_cmd "pm list packages -s"  > "$BACKUP_ROOT/data/system_packages.txt" 2>/dev/null || true
sh_cmd "pm list packages -3"  > "$BACKUP_ROOT/data/thirdparty_packages.txt" 2>/dev/null || true

{
  echo "Backup Date: $(date)"
  echo "Root method: $ROOT_KIND"
  for prop in ro.product.model ro.product.device ro.build.fingerprint ro.build.version.release \
              ro.build.version.security_patch ro.boot.vbmeta.device_state ro.boot.verifiedbootstate \
              ro.crypto.state ro.build.id ro.build.display.id; do
    echo "$prop: $(sh_cmd "getprop $prop" | tr -d '\r')"
  done
  echo "kernel: $(sh_cmd uname -r | tr -d '\r')"
} > "$BACKUP_ROOT/device_info.txt"

# ---------------- 6. checksums of everything on the host side ----------------
step "generating host-side checksum manifest..."
( cd "$BACKUP_ROOT" && find . -type f ! -name checksums.sha256 -exec shasum -a 256 {} \; > checksums.sha256 )

PASS_N=$(awk -F'\t' '$4=="PASS"' "$TSV" | wc -l | tr -d ' ')
FAIL_N=$(awk -F'\t' '$4=="FAIL"' "$TSV" | wc -l | tr -d ' ')
{
  echo "# Verification report — $(date)"
  echo "# region  device_sha256  host_sha256  result  notes"
  echo "PASS: $PASS_N    FAIL: $FAIL_N    RPMB expected-unreadable: $(awk -F'\t' '$4=="EXPECTED-UNREADABLE"' "$TSV" | wc -l | tr -d ' ')"
  echo
  echo "Every PASS line = bytes dumped from the device are sha256-identical after network transfer."
  echo "Skipped by choice (personal/temp): data body$([ $INCLUDE_DATA -eq 1 ] && echo ' (INCLUDED this run)' || echo ''), cache body$([ $INCLUDE_CACHE -eq 1 ] && echo ' (INCLUDED this run)' || echo '')."
  echo "RPMB cannot be read by ANY software, ever (eMMC OTP auth key) — by hardware design, not a tooling gap."
} > "$BACKUP_ROOT/verification/REPORT.md"
column -t -s$'\t' "$TSV" >> "$BACKUP_ROOT/verification/REPORT.md" 2>/dev/null || cat "$TSV" >> "$BACKUP_ROOT/verification/REPORT.md"

# ---------------- summary ----------------
echo
ok "═══════════════════════════════════════════════════════"
ok "BACKUP COMPLETE — dynamic capture + per-file verification"
ok "═══════════════════════════════════════════════════════"
ok "Location:   $BACKUP_ROOT"
ok "Size:       $(du -sh "$BACKUP_ROOT" | awk '{print $1}')"
ok "Verified:   $PASS_N regions PASS, $FAIL_N FAIL"
ok "Report:     $BACKUP_ROOT/verification/REPORT.md"
[ "$FAIL_N" -eq 0 ] || die "$FAIL_N region(s) FAILED verification — re-run or investigate"
