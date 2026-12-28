#!/sbin/sh
# X9 only. Store the recovery snapshot on mounted /data.
umask 077
OUT=$2
ZIP=$3
MODE=@MODE@
BASE=@BASE@
TEST=@TEST@
REC=@REC@
PROP=@PROP@
MODS="@MODS@"
VSIZE=@VSIZE@
BSIZE=33554432
STORE=/data/x9-k49-v2-@ID@
KNOWN=/data/x9-k49-known
[ "@PROFILE@" != rom-zip ] || KNOWN=$KNOWN-@BASE@
PREV=
ORIG=$STORE/original
BUSY=$STORE/writing
RETRY=$STORE/rollback.img
WORK=
RAM=
LOOP=
MOUNTED=0
DIRTY=0
OLDRO=
say() { echo "ui_print $*" > "/proc/self/fd/$OUT"; echo ui_print > "/proc/self/fd/$OUT"; }
fail() { say "ERROR: $*"; exit 1; }
x9_sha256() {
    value=$(sha256sum "$1") || return 1
    echo "${value%% *}"
}
matches() { [ -n "$2" ] && [ "$(x9_sha256 "$1")" = "$2" ]; }
sized() { [ "$(stat -c %s "$1")" = "$2" ]; }
modsum() {
    if [ "$1" = base ] && [ -n "$PREV" ]; then
        awk -v key="$2" '$2==key {print $1}' "$PREV"
        return
    fi
    case "$1/$2" in
@SUMS@
        *) return 1 ;;
    esac
}
legacy_set() {
    case "$1" in
        21779933d346a1720ffff53a7569e6ef14d73417bc9bfc64b53033e4afc3a82a) echo "21779933d346a1720ffff53a7569e6ef14d73417bc9bfc64b53033e4afc3a82a c2f8cbd0104b8aa7b5c98517c94d1da7c7a2c8b73aaf773a9d9f8a279312021b 4fa1f9f5e062b3cb2fe2a1939cef858ccf67fae1c99eb23370d7821839098b1a d2f9597c248e9131e066ead87bdd416441502ad1800ed07411d995c2e4681e36 e962af78cba40b54e1ed5b4f149c96c7370aeb39b18eaa42200d8eff8bb8e5ef 34b9cb5404843e2ee3dce513bc604099ab4b5605bb140d112cc1ab619bc92a15 51a6f540033948c7dd194976bacc9ed079e3decc0ce4e6fa203e4d242fbb8947 1f33b64f5a0bf7f2547d2f9813cffc77f17bce9ce76c46bbbb4449f844c53a78 a857d01e269729b8c1fd69a9d90acc0a4c7a6bb98c5da9b4141fad7bd9ded9eb" ;;
        a9e96eca12503b13598596c6a993b14c1326b87b6c9a2b02fa06f942e63384d1) echo "a9e96eca12503b13598596c6a993b14c1326b87b6c9a2b02fa06f942e63384d1 c2f8cbd0104b8aa7b5c98517c94d1da7c7a2c8b73aaf773a9d9f8a279312021b b5d945643a5cc83c690132c76cd3204f56b97225118f6aa8b4bdaf540a50c48d c45377a5251185ec4abfb8193db50556355cf18da6dca23d9dd1060c2d6ba357 e962af78cba40b54e1ed5b4f149c96c7370aeb39b18eaa42200d8eff8bb8e5ef 34b9cb5404843e2ee3dce513bc604099ab4b5605bb140d112cc1ab619bc92a15 51a6f540033948c7dd194976bacc9ed079e3decc0ce4e6fa203e4d242fbb8947 1f33b64f5a0bf7f2547d2f9813cffc77f17bce9ce76c46bbbb4449f844c53a78 a857d01e269729b8c1fd69a9d90acc0a4c7a6bb98c5da9b4141fad7bd9ded9eb" ;;
        *) return 1 ;;
    esac
}
select_previous() {
    [ "$1" != "$BASE" ] || return 0
    PREV=$RAM/previous
    if [ "@PROFILE@" = eng ] && legacy_set "$1" > "$RAM/digests"; then
        awk -v names="boot.img $MODS" '{split(names,n); for(i=1;i<=NF;i++) print $i,n[i]}' "$RAM/digests" > "$PREV" || return 1
    else
        [ -f "$KNOWN/$1" ] && [ ! -L "$KNOWN/$1" ] &&
            cp "$KNOWN/$1" "$PREV" || return 1
    fi
    [ "$(modsum base boot.img)" = "$1" ] || return 1
    BASE=$1
}
stage_rollback() {
    if [ -n "$PREV" ]; then
        matches "$ORIG/boot.img" "$BASE" && modules_ok "$ORIG/modules" base || return 1
        mkdir "$RAM/payload" && cp "$ORIG/boot.img" "$RAM/payload/" || return 1
        for m in $MODS; do cp "$ORIG/modules/$m" "$RAM/payload/" || return 1; done
    else
        unzip -o -d "$RAM" "$ZIP" 'payload/*' >/dev/null || return 1
    fi
}
modules_ok() {
    for file in $MODS; do
        [ -f "$1/$file" ] && [ ! -L "$1/$file" ] &&
            matches "$1/$file" "$(modsum "$2" "$file")" || return 1
    done
}
mounted() { grep -q " $1 " /proc/mounts; }
source_at() { awk -v dst="$1" '$2==dst {print $1}' /proc/mounts; }
vendor_idle() {
    devno=$(cat "$SYS/dev") || return 1
    [ -n "$devno" ] && awk -v dev="$devno" '$3==dev {seen=1} END {exit (NR==0 || seen)}' /proc/self/mountinfo
}
fscheck() { e2fsck -fn "$1" > /tmp/x9-k49-e2fsck.log 2>&1; }
detach() {
    if [ "$MOUNTED" = 1 ]; then
        umount "$WORK/fs" || return 1
        MOUNTED=0
    fi
    if [ -n "$LOOP" ]; then
        if [ -e "/sys/block/${LOOP##*/}/loop/backing_file" ]; then
            losetup -d "$LOOP" || return 1
        fi
        LOOP=
    fi
}
# Only the two guarded devices can be write targets. Never open recovery for writing.
write_checked() {
    case "$2" in
        "$VENDOR") vendor_idle && sized "$1" "$VSIZE" || return 1 ;;
        "$BOOT") sized "$1" "$BSIZE" || return 1 ;;
        *) return 1 ;;
    esac
    [ "$2" != "$RECOVERY" ] && matches "$1" "$3" || return 1
    dd if="$1" of="$2" bs=1048576 2>/tmp/x9-k49-dd.log || return 1
    sync && blockdev --flushbufs "$2" && matches "$2" "$3" || return 1
    if [ "$2" = "$VENDOR" ]; then fscheck "$2" || return 1; fi
    return 0
}
restore_original() {
    [ -f "$ORIG/vendor.sha" ] || return 1
    saved=$(cat "$ORIG/vendor.sha") || return 1
    matches "$ORIG/boot.img" "$BASE" && modules_ok "$ORIG/modules" base &&
        matches "$ORIG/vendor.img" "$saved" &&
        fscheck "$ORIG/vendor.img" || return 1
    write_checked "$ORIG/vendor.img" "$VENDOR" "$saved" &&
        write_checked "$ORIG/boot.img" "$BOOT" "$BASE" &&
        matches "$RECOVERY" "$REC"
}
finish() {
    result=$?
    trap - EXIT HUP INT TERM
    if [ "$DIRTY" = 1 ]; then
        if [ "$MODE" = test ]; then
            say "Write failed. Attempting to restore the saved Android partitions."
            if restore_original; then
                rm -f "$BUSY"
                say "Original vendor and boot verified."
            else
                say "Restore failed. Stay in TWRP. Keep /data and run ROLLBACK."
            fi
        else
            say "Stay in TWRP. Keep /data and retry ROLLBACK."
        fi
        result=1
    fi
    case "$RAM" in /tmp/x9payload.??????) rm -rf "$RAM" ;; esac
    if [ "$OLDRO" = 1 ]; then blockdev --setro "$VENDOR" || say "Could not restore read-only flag"; fi
    if [ -n "$WORK" ] && detach; then
        case "$WORK" in
            /tmp/x9stage.??????) rm -rf "$WORK" ;;
        esac
    fi
    sync
    exit "$result"
}
attach_copy() {
    # Explicit free device selection also works where toybox losetup -f fails.
    for node in /dev/block/loop[0-9]*; do
        [ -b "$node" ] || continue
        [ ! -e "/sys/block/${node##*/}/loop/backing_file" ] || continue
        if losetup "$node" "$WORK/vendor.img" 2>/dev/null; then
            LOOP=$node
            return 0
        fi
    done
    return 1
}
prepare_vendor() {
    # Only modify a private scratch image. No room to duplicate Mali on live vendor.
    dd if="$VENDOR" of="$WORK/vendor.img" bs=1048576 || fail "Cannot stage vendor"
    sized "$WORK/vendor.img" "$VSIZE" && matches "$WORK/vendor.img" "$BEFORE" || fail "Vendor copy mismatch"
    attach_copy || fail "Cannot attach scratch image. No partitions written."
    [ "$(blockdev --getsize64 "$LOOP")" = "$VSIZE" ] || fail "Scratch loop size"
    mount -t ext4 -o rw,noatime "$LOOP" "$WORK/fs" || fail "Cannot mount scratch image"
    MOUNTED=1
    # X9 kernel reserves 2% of ext4 at mount, more than vendor has free.
    # Limit the in-memory reserve only on this private loop, never on live vendor.
    loopname=${LOOP##*/}
    [ "$(cat "/sys/block/$loopname/loop/backing_file")" = "$WORK/vendor.img" ] ||
        fail "Unexpected scratch loop backing"
    reserve=/sys/fs/ext4/$loopname/reserved_clusters
    if [ -e "$reserve" ]; then
        echo 16 > "$reserve" && [ "$(cat "$reserve")" = 16 ] || fail "Scratch reserve"
    fi
    D=$WORK/fs/modules
    [ -d "$D" ] && [ ! -L "$D" ] && matches "$WORK/fs/build.prop" "$PROP" || fail "Wrong vendor build"
    if [ "$MODE" = rollback ] && modules_ok "$D" base; then
        if [ "$CURRENT" = "$BASE" ]; then
        say "Working boot and modules are already installed. TWRP unchanged."
        exit 0
        fi
    fi
    modules_ok "$D" "$FROM" || fail "Unexpected module set"
    if [ "$MODE" = test ]; then
        mkdir "$WORK/backup" "$WORK/backup/modules" || fail "Backup directory"
        dd if="$BOOT" of="$WORK/backup/boot.img" bs=1048576 || fail "Boot backup"
        matches "$WORK/backup/boot.img" "$BASE" || fail "Boot backup checksum"
        echo "$BASE" > "$WORK/backup/boot.sha" || fail "Boot digest"
        for file in $MODS; do
            cp "$D/$file" "$WORK/backup/modules/$file" || fail "Module backup"
        done
        modules_ok "$WORK/backup/modules" base || fail "Backup module checksum"
        dd if="$VENDOR" of="$WORK/backup/vendor.img" bs=1048576 || fail "Vendor backup"
        matches "$WORK/backup/vendor.img" "$BEFORE" || fail "Vendor backup checksum"
        echo "$BEFORE" > "$WORK/backup/vendor.sha" || fail "Backup checksum file"
        sync
    fi
    # Free space ONLY on the disposable loop filesystem.
    for file in $MODS; do
        rm "$D/$file" || fail "Scratch space for $file"
    done
    for file in $MODS; do
        tmp="$D/.$file.x9tmp"
        [ ! -e "$tmp" ] && [ ! -L "$tmp" ] || fail "Scratch collision"
        dd if="$RAM/payload/$file" of="$tmp" bs=65536 && [ -s "$tmp" ] &&
            chown 0:0 "$tmp" && chmod 0644 "$tmp" && chcon u:object_r:vendor_file:s0 "$tmp" &&
            matches "$tmp" "$(modsum "$TO" "$file")" && mv "$tmp" "$D/$file" ||
            fail "Staging $file"
    done
    sync
    modules_ok "$D" "$TO" || fail "Scratch module verification"
    detach && fscheck "$WORK/vendor.img" || fail "Scratch ext4 check failed"
    AFTER=$(x9_sha256 "$WORK/vendor.img") || fail "Cannot hash staged vendor"
    if [ "$MODE" = test ]; then
        echo "$AFTER" > "$WORK/backup/test.sha" || fail "Cannot record test checksum"
        if [ -e "$ORIG" ]; then
            [ ! -e "$STORE/previous" ] || fail "Archive old backups in $STORE first"
            mv "$ORIG" "$STORE/previous" || fail "Cannot preserve old backup"
        fi
        cp -a "$WORK/backup" "$ORIG" || fail "Cannot finalize backup"
        [ "$(cat "$ORIG/boot.sha")" = "$BASE" ] || fail "Snapshot digest readback"
        sync
        matches "$ORIG/vendor.img" "$BEFORE" && matches "$ORIG/boot.img" "$BASE" && modules_ok "$ORIG/modules" base || fail "Snapshot readback"
    fi
}
say "X9 / 4.9.170 / @VARIANT@ / $MODE / @ID@"
[ "$(getprop ro.build.product)" = eros-p1 ] && [ -f /system/etc/twrp.fstab ] ||
    fail "Requires X9 TWRP"
for tool in awk blockdev cat chcon chmod chown cp dd df e2fsck getprop grep losetup mkdir mktemp mount mv readlink rm sha256sum stat sync umount unzip; do
    command -v "$tool" >/dev/null || fail "Missing $tool"
done
BOOT=$(readlink -f /dev/block/by-name/boot)
RECOVERY=$(readlink -f /dev/block/by-name/recovery)
CACHE=$(readlink -f /dev/block/by-name/cache)
VENDOR=$(readlink -f /dev/block/mapper/vendor)
[ "$BOOT" = /dev/block/mmcblk0p3 ] && [ "$RECOVERY" = /dev/block/mmcblk0p6 ] &&
    [ "$CACHE" = /dev/block/mmcblk0p7 ] && [ "$BOOT" != "$RECOVERY" ] || fail "Partition layout mismatch"
case "$VENDOR" in /dev/block/dm-[0-9]*) ;; *) fail "Vendor not mapped" ;; esac
SYS=/sys/block/${VENDOR##*/}
[ "$(cat "$SYS/dm/name")" = vendor ] && [ -e "$SYS/slaves/mmcblk0p4" ] &&
    [ "$(blockdev --getsize64 "$VENDOR")" = "$VSIZE" ] &&
    [ "$(blockdev --getsize64 "$BOOT")" = "$BSIZE" ] &&
    [ "$(blockdev --getsize64 "$CACHE")" = 1073741824 ] &&
    matches "$RECOVERY" "$REC" || fail "X9 partition or TWRP fingerprint mismatch"
mounted /data && [ "$(readlink -f "$(source_at /data)")" = /dev/block/mmcblk0p17 ] || fail "Mount X9 data first"
if ! mounted /cache; then mount -t ext4 "$CACHE" /cache || fail "Cannot mount cache"; fi
[ "$(readlink -f "$(source_at /cache)")" = "$CACHE" ] || fail "Wrong cache mount"
[ ! -L "$STORE" ] && mkdir -p "$STORE" && [ ! -L "$ORIG" ] || fail "Invalid cache directory"
if mounted /vendor; then
    [ "$(readlink -f "$(source_at /vendor)")" = "$VENDOR" ] || fail "Wrong vendor mount"
    umount /vendor || fail "Unmount vendor in TWRP first"
fi
vendor_idle || fail "Vendor still in use"
OLDRO=$(blockdev --getro "$VENDOR") || fail "Cannot read vendor flags"
trap finish EXIT
trap 'exit 1' HUP INT TERM
RAM=$(mktemp -d /tmp/x9payload.XXXXXX) || fail "Cannot stage payload"
CURRENT=$(x9_sha256 "$BOOT") || fail "Cannot hash Android boot"
[ ! -L "$KNOWN" ] && mkdir -p "$KNOWN" || fail "Cannot open kernel records"
if [ "$MODE" = test ]; then
    [ "$CURRENT" != "$TEST" ] || fail "This kernel is already installed"
    for marker in /data/x9-k49-*/writing; do
        [ ! -e "$marker" ] || fail "Interrupted install. Use the matching rollback first."
    done
    select_previous "$CURRENT" || fail "Unrecognized X9 boot image"
    FROM=base
    TO=test
    TARGET=$TEST
    NEED=635000
else
    if [ -d "$ORIG" ]; then
        prior=$(cat "$ORIG/boot.sha") || fail "Missing previous boot digest"
        [ "${#prior}" = 64 ] || fail "Invalid previous digest"
        case "$prior" in *[!a-f0-9]*) fail "Invalid previous digest" ;; esac
        select_previous "$prior" || fail "Unknown saved build"
    else
        say "No saved snapshot. Using packaged X9 baseline."
    fi
    FROM=test
    TO=base
    TARGET=$BASE
    NEED=295000
fi
if [ "$MODE" = rollback ] && [ -f "$BUSY" ]; then
    say "Interrupted write detected. Restoring the verified cache snapshot."
    case "$(cat "$BUSY")" in
        test)
            blockdev --setrw "$VENDOR" || fail "Vendor read-only"
            restore_original || fail "Snapshot restore failed. Stay in TWRP."
            ;;
        rollback)
            saved=$(cat "$RETRY.sha") || fail "No rollback digest"
            matches "$RETRY" "$saved" && fscheck "$RETRY" || fail "Invalid rollback snapshot"
            WORK=$(mktemp -d "/tmp/x9stage.XXXXXX") || fail "Cannot stage rollback boot"
            stage_rollback &&
                matches "$RAM/payload/boot.img" "$BASE" || fail "Rollback boot verification"
            blockdev --setrw "$VENDOR" && write_checked "$RETRY" "$VENDOR" "$saved" &&
                write_checked "$RAM/payload/boot.img" "$BOOT" "$BASE" &&
                matches "$RECOVERY" "$REC" || fail "Stay in TWRP. Rollback retry failed."
            ;;
        *) fail "Unrecognized cache marker. Stay in TWRP." ;;
    esac
    rm -f "$BUSY" || fail "Cannot clear marker"
    sync
    rm -f "$RETRY" "$RETRY.sha"
    say "Rollback verified. TWRP unchanged."
    exit 0
fi
[ "$CURRENT" = "$BASE" ] || [ "$CURRENT" = "$TEST" ] || fail "Unknown boot image"
free=$(df -k /data | awk 'END {print $4}')
[ "$free" -ge "$NEED" ] || fail "Need $NEED KiB free on data"
WORK=$(mktemp -d "/tmp/x9stage.XXXXXX") || fail "Cannot stage files"
mkdir "$WORK/fs" || fail "Cannot create staging directory"
say "Verifying boot and eight modules..."
if [ "$MODE" = rollback ]; then
    stage_rollback || fail "Cannot load previous kernel"
else
    unzip -o -d "$RAM" "$ZIP" 'payload/*' >/dev/null || fail "ZIP extraction failed"
fi
sized "$RAM/payload/boot.img" "$BSIZE" && matches "$RAM/payload/boot.img" "$TARGET" &&
    modules_ok "$RAM/payload" "$TO" || fail "Bad installer payload"
fscheck "$VENDOR" || fail "Original vendor ext4 check failed. See /tmp/x9-k49-e2fsck.log"
BEFORE=$(x9_sha256 "$VENDOR") || fail "Cannot hash vendor"
if [ "$MODE" = rollback ] && [ -f "$ORIG/test.sha" ] &&
   [ "$BEFORE" = "$(cat "$ORIG/test.sha")" ] &&
   matches "$ORIG/vendor.img" "$(cat "$ORIG/vendor.sha")" &&
   matches "$ORIG/boot.img" "$BASE" && modules_ok "$ORIG/modules" base &&
   fscheck "$ORIG/vendor.img"; then
    say "Exact test vendor detected. Restoring original partition bytes."
    IMAGE="$ORIG/vendor.img"
    AFTER=$(cat "$ORIG/vendor.sha") || fail "Backup digest"
else
    say "Preparing private vendor copy in RAM..."
    prepare_vendor
    IMAGE="$WORK/vendor.img"
fi
vendor_idle && matches "$VENDOR" "$BEFORE" && matches "$BOOT" "$CURRENT" &&
    matches "$RECOVERY" "$REC" || fail "Partitions changed during staging"
if [ "$1" = x9check ]; then say "Staging verified. No partition writes."; exit 0; fi
if [ "$MODE" = test ]; then
    record=$(mktemp "$KNOWN/new.XXXXXX") || fail "Cannot stage kernel record"
    echo "$TEST boot.img" > "$record" || fail "Boot record"
    for m in $MODS; do
        echo "$(modsum test "$m") $m" >> "$record" || fail "Module record"
    done
    mv -f "$record" "$KNOWN/$TEST" || fail "Save kernel record"
fi
blockdev --setrw "$VENDOR" && [ "$(blockdev --getro "$VENDOR")" = 0 ] || fail "Cannot unlock vendor for writing"
[ "$(blockdev --getro "$BOOT")" = 0 ] || fail "Boot is read-only"
say "Writing vendor, then Android boot. Keep power connected."
if [ "$MODE" = rollback ] && [ "$IMAGE" = "$WORK/vendor.img" ]; then
    # No exact pre-test snapshot. Preserve the reconstructed rollback across a failed write.
    [ ! -e "$RETRY" ] && [ ! -L "$RETRY" ] && [ ! -L "$RETRY.sha" ] &&
        mv "$IMAGE" "$RETRY" && echo "$AFTER" > "$RETRY.sha" || fail "Cannot save retry image"
    IMAGE=$RETRY
    sync
    echo rollback > "$BUSY" || fail "Cannot record rollback"
else
    echo test > "$BUSY" || fail "Cannot record transaction"
fi
sync || fail "Cannot sync transaction"
DIRTY=1
write_checked "$IMAGE" "$VENDOR" "$AFTER" || fail "Vendor write or ext4 check"
write_checked "$RAM/payload/boot.img" "$BOOT" "$TARGET" || fail "Boot write"
matches "$RECOVERY" "$REC" || fail "Recovery hash changed"
DIRTY=0
rm -f "$BUSY" || fail "Clear transaction marker"
sync
if [ "$IMAGE" = "$RETRY" ]; then rm -f "$RETRY" "$RETRY.sha"; fi
say "Verified Android boot, vendor and unchanged TWRP. Keep /data intact."
exit 0
