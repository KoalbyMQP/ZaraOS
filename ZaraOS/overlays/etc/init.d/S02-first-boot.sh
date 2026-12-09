#!/bin/sh
# Grow the data partition (p4) and its filesystem to fill the SD card.
# Safe on every boot: does nothing once p4 already reaches the end of the card.
# Works while /data is mounted: partx updates only p4 in the kernel, and
# ext4 can be grown online.

DISK=/dev/mmcblk0
PART=${DISK}p4
SYS=/sys/block/mmcblk0

log() {
    echo "grow-data: $*"
    echo "grow-data: $*" > /dev/kmsg 2>/dev/null
}

case "$1" in
    start)
	# Check to see if data partition exists
	[ -b "$PART" ] || exit 0

	# Check to see if /data is mounted
	if ! mountpoint -q /data; then
            log "/data is not mounted, skipping"
            exit 0
        fi

	START=$(cat $SYS/mmcblk0p4/start)
        SIZE=$(cat $SYS/mmcblk0p4/size)
        DISK_SIZE=$(cat $SYS/size)
        FREE=$((DISK_SIZE - START - SIZE))

        # Less than 1 MB unused after p4: already full size
        [ "$FREE" -lt 2048 ] && exit 0

        log "p4 is $((SIZE / 2048)) MB with $((FREE / 2048)) MB unused, growing"

        if ! echo ",+" | sfdisk --force --no-reread -N 4 "$DISK" >/dev/null 2>&1; then
            log "sfdisk failed"; exit 1
        fi
        if ! partx -u -n 4 "$DISK"; then
            log "partx failed, kernel still sees the old size"; exit 1
        fi
        log "partition is now $(( $(cat $SYS/mmcblk0p4/size) / 2048 )) MB"

        if ! resize2fs "$PART" >/dev/null 2>&1; then
            log "resize2fs failed"; exit 1
        fi
        log "done"
        ;;
    stop) ;;
    *) echo "Usage: $0 {start|stop}"; exit 1 ;;
esac
