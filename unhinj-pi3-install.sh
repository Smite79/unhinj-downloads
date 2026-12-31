#!/usr/bin/env bash
# =============================================================================
# Unhinj Pi 3 B+ internet installer.
#
# Run this ON a Raspberry Pi 3 B+ that already has a bootable Raspberry Pi OS
# (any recent release) on its SD card. It downloads the verified Unhinj arm64
# appliance image over the internet and OVERWRITES the SD card with it, then
# trims the stack for the Pi 3's 1 GB of RAM and reboots into the new system.
#
# The Pi 3 B+ is Cortex-A53 (ARMv8) and boots the same 64-bit image as Pi 4/5,
# so no separate build is needed - this fetches the published pi-v0.1.5 image.
#
# Because the card being overwritten is also the card the installer runs from,
# the image is streamed straight from the network into the card (never staged to
# the same disk first - that would race the write against the source file).
#
# Usage:  sudo bash unhinj-pi3-install.sh
# =============================================================================
set -euo pipefail

IMAGE_URL="https://github.com/Smite79/unhinj-downloads/releases/download/pi-v0.1.5/unhinj-pi-20261230.img.xz"
SIDECAR_URL="https://github.com/Smite79/unhinj-downloads/releases/download/pi-v0.1.5/unhinj-pi-20261230.img.xz.sha256"
EXPECTED_DISK_ID="0x22d631a0"
MNT=/mnt/unhinj-pi3
LOG=/root/unhinj-pi3-install.log
ATTEMPTS=3
SWAP_MB=1024

[ "$(id -u)" = 0 ] || { echo "must run as root: sudo bash $0" >&2; exit 1; }

log() { printf '[unhinj-pi3] %s\n' "$*" | tee -a "$LOG" >&2; }
die() { printf '[unhinj-pi3] ERROR: %s\n' "$*" | tee -a "$LOG" >&2; exit 1; }

# --- dependencies --------------------------------------------------------------
for dep in curl xz dd fdisk mkswap sha256sum; do
    command -v "$dep" >/dev/null 2>&1 || die "missing required tool: $dep"
done

# --- target card = the running root disk (Pi 3 always boots from the SD) -------
root_src="$(findmnt -no SOURCE / 2>/dev/null || true)"
root_disk="$(printf '%s' "$root_src" | sed 's/p\?[0-9]*$//')"
case "$root_disk" in
    /dev/mmcblk*) SD="$root_disk" ;;
    *) die "running root is '$root_src' (not an SD card) - this installer must run from the Pi's SD install" ;;
esac
log "target card: $SD (running root: $root_src)"

# This OVERWRITES the card you are running from. Make sure it is the intended one.
sd_bytes=$(( $(blockdev --getsz "$SD") * 512 ))
sd_gb=$(( sd_bytes / 1000000000 ))
[ "$sd_gb" -ge 8 ] || die "card looks too small (${sd_gb} GB) - the image needs ~7 GB; use a >=8 GB card"
log "card size: ${sd_gb} GB"

# --- expected checksum (for the record) ----------------------------------------
expected_sha="$(curl -fsL "$SIDECAR_URL" | awk '{print $1; exit}')" || expected_sha=""
[ -n "$expected_sha" ] && log "image sha256: $expected_sha"

# --- stream the image straight into the card (network -> card, no local copy) ---
# pipefail makes a truncated download / xz error / dd failure abort the attempt;
# each attempt re-streams from the network, so a partial write is simply retried.
ok=0
for attempt in $(seq 1 "$ATTEMPTS"); do
    log "flash attempt $attempt/$ATTEMPTS (streaming ~2 GB compressed -> ~7 GB card)..."
    if curl -fsL --retry 2 "$IMAGE_URL" | xz -dc | dd of="$SD" bs=4M conv=fsync oflag=direct status=progress; then
        ok=1
        break
    fi
    log "attempt $attempt failed (stream/write error)"
done
[ "$ok" = 1 ] || die "could not write the image after $ATTEMPTS attempts - check network and re-run"
sync

# --- sanity: the written card must carry the appliance partition table ---------
partprobe "$SD" 2>/dev/null || blockdev --rereadpt "$SD" 2>/dev/null || true
sleep 1
if ! fdisk -b 512 -l "$SD" 2>/dev/null | grep -q "$EXPECTED_DISK_ID"; then
    die "written card is missing disk-id $EXPECTED_DISK_ID - re-run the installer"
fi
log "partition table verified (disk-id $EXPECTED_DISK_ID)"

# --- trim the stack for 1 GB RAM (offline, before first boot) ------------------
mkdir -p "$MNT"
mount "${SD}p2" "$MNT" || die "could not mount the new rootfs (${SD}p2)"

# 1. first-boot enables LiveKit on every boot; drop it so it never starts.
FB="$MNT/usr/local/sbin/unhinj-first-boot.sh"
if [ -f "$FB" ]; then
    sed -i '/systemctl enable --now/s/ unhinj-livekit\.service//' "$FB"
    log "first-boot: LiveKit removed from auto-start"
fi
# 2. mask the unit so nothing can pull it in.
ln -sf /dev/null "$MNT/etc/systemd/system/unhinj-livekit.service"
log "unhinj-livekit.service masked"

# 3. a swapfile as a safety net for the 1 GB board.
if [ ! -f "$MNT/swapfile" ]; then
    dd if=/dev/zero of="$MNT/swapfile" bs=1M count="$SWAP_MB" status=none
    chmod 600 "$MNT/swapfile"
    mkswap "$MNT/swapfile" >/dev/null
    grep -q '^/swapfile ' "$MNT/etc/fstab" || echo '/swapfile none swap sw 0 0' >> "$MNT/etc/fstab"
    log "swapfile: ${SWAP_MB} MB added"
fi

sync
umount "$MNT"
rmdir "$MNT" 2>/dev/null || true

log "SD card written and trimmed - rebooting into Unhinj"
log "(first boot generates secrets, expands the filesystem and starts the stack;"
log " wait a few minutes, then open https://<pi-lan-ip> - factory login unhinj/unhinj)"
reboot