#!/usr/bin/env bash
# =============================================================================
# Unhinj Pi installer — Pi 3 / 4 / 5 (self-hosted, no baked image).
#
# Prereq: a freshly flashed 64-bit Raspberry Pi OS (Lite) on SD or USB,
# booted, with internet access. From the Pi's console/SSH:
#
#   curl -fsSL https://raw.githubusercontent.com/Smite79/unhinj-downloads/main/install.sh -o install.sh
#   sudo bash install.sh
#
# What it does (idempotent, one shot):
#   1. detects the board (Pi 3/4/5; RAM decides LiveKit/swap at provisioning)
#   2. installs OS deps (PostgreSQL, Caddy, tooling)
#   3. downloads the sha256-verified payload and unpacks it to /opt/unhinj
#   4. creates the `unhinj` console account (random password, printed once)
#      and LOCKS OUT the original account (pi / whoever ran the install)
#   5. seeds federated login against the hub relay (id.unhinj.com, Unhinj ID)
#   6. runs provisioning (secrets, schema, TLS, stack start)
#
# Afterwards: sign in on the web (https://<pi-LAN-IP>, internal-CA warning is
# expected) with your Unhinj account. The box renames itself to <username>-pi
# on that first sign-in. Low-RAM boards (Pi 3-class) skip LiveKit and get a
# 1 GB swapfile automatically.
# =============================================================================
set -euo pipefail

PAYLOAD_URL="https://github.com/Smite79/unhinj-downloads/releases/download/pi-install-v0.1.0/unhinj-pi-payload.tar.xz"
PAYLOAD_SHA="603a5d08bc8446e4f607364fe0f78b29e132f4522a2464a308b1bf60068f2f0a"
IDENTITY_HUB_URL="https://id.unhinj.com"
# Placeholder only — the hub's edge injects the real credential for the
# federated-login call; the installer never holds a secret.
IDENTITY_TOKEN="pi-online"

[ "$(id -u)" = 0 ] || { echo "run as root: sudo bash install.sh"; exit 1; }
[ "$(uname -m)" = "aarch64" ] || {
    echo "this installer needs a 64-bit Raspberry Pi OS (uname -m = aarch64)."
    echo "Re-flash the 64-bit Lite image and run again."
    exit 1
}

# One payload fits every Pi (3/4/5, arm64); the board's RAM decides what the
# stack runs: <2 GB boards skip LiveKit and get a 1 GB swapfile (handled by
# first-boot provisioning). Detect and report the model so the log says what
# this box actually is.
echo "== detecting board"
model="$(tr -d '\0' </proc/device-tree/model 2>/dev/null || echo unknown)"
case "$model" in
    *Raspberry*Pi*) echo "board: $model" ;;
    *) echo "WARNING: '$model' is not a Raspberry Pi — continuing anyway" ;;
esac
mem_mb=$(( $(awk '/MemTotal/{print $2}' /proc/meminfo) / 1024 ))
echo "RAM: ${mem_mb} MB"
if [ "$mem_mb" -lt 2000 ]; then
    echo "low-RAM board: LiveKit will be disabled and a 1 GB swapfile added during provisioning"
fi

echo "== installing OS dependencies"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
    postgresql caddy curl xz-utils openssl cloud-guest-utils e2fsprogs
# Caddy is managed by unhinj-caddy (rendered config), not the distro unit.
systemctl disable --now caddy 2>/dev/null || true

echo "== downloading payload (sha256-verified)"
TMP="/tmp/unhinj-payload.tar.xz"
curl -fL --retry 3 -o "$TMP" "$PAYLOAD_URL"
printf '%s  %s\n' "$PAYLOAD_SHA" "$TMP" | sha256sum -c - || {
    echo "payload checksum mismatch — aborting"; exit 1; }
tar -xJf "$TMP" -C /
rm -f "$TMP"

echo "== creating the unhinj console account"
if ! id -u unhinj >/dev/null 2>&1; then
    useradd -m -s /bin/bash unhinj
fi
PW="$(openssl rand -base64 12 | tr -d '/+=')"
echo "unhinj:$PW" | chpasswd
echo "CONSOLE PASSWORD (shown once): $PW"

echo "== locking out the original account"
for u in "${SUDO_USER:-}" pi; do
    [ -n "$u" ] || continue
    [ "$u" = "unhinj" ] && continue
    id -u "$u" >/dev/null 2>&1 && passwd -l "$u" >/dev/null 2>&1 || true
done

echo "== provisioning (secrets, database, TLS, stack start)"
systemctl enable postgresql ssh unhinj-provision.service
systemctl start unhinj-provision.service

# Seed federated login (provision generates .env first; append if absent).
ENV_FILE=/opt/unhinj/.env
grep -q '^IDENTITY_HUB_URL=' "$ENV_FILE" \
    || printf 'IDENTITY_HUB_URL=%s\n' "$IDENTITY_HUB_URL" >> "$ENV_FILE"
grep -q '^IDENTITY_TOKEN=' "$ENV_FILE" \
    || printf 'IDENTITY_TOKEN=%s\n' "$IDENTITY_TOKEN" >> "$ENV_FILE"
systemctl --no-block restart unhinj-api.service

IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
cat <<EOF

== Unhinj is installed ================================================
  Web:      https://${IP:-localhost}   (internal CA — browser warning expected)
  Console:  user "unhinj", password: $PW   (shown once, above)
  Sign in:  your Unhinj account (federated); MFA enrollment on first sign-in
  Rename:   the box renames itself to <username>-pi after first sign-in
  Logs:     journalctl -u unhinj-api -u unhinj-web -u unhinj-caddy
=======================================================================
EOF