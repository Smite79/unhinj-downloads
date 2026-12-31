# Unhinj downloads

Release artifacts for Unhinj — installers and appliance images, hosted as GitHub Releases. Source code: private.

## Raspberry Pi (3 / 4 / 5) — install

**One path for every board.** Flash a plain **64-bit Raspberry Pi OS (Lite)** to SD or USB, boot it with internet access, then from the Pi's console or SSH:

```sh
curl -fsSL https://raw.githubusercontent.com/Smite79/unhinj-downloads/main/install.sh -o install.sh
sudo bash install.sh
```

The installer detects your board (Pi 3/4/5) and installs the sha256-verified payload. What happens (one shot, idempotent):

1. Detects your board (Pi 3/4/5) and its RAM.
2. Installs OS dependencies (PostgreSQL, Caddy, tooling).
3. Downloads the sha256-verified payload and unpacks it to `/opt/unhinj`.
4. Creates the `unhinj` console account with a random password (printed once) and **locks out** the account you ran the install with.
5. Seeds federated login against your Unhinj account (hub relay; the installer holds no secret).
6. Runs provisioning: secrets, database, internal CA TLS, stack start. Low-RAM boards (Pi 3-class) skip LiveKit and get a 1 GB swapfile automatically.

Afterwards, open `https://<pi-LAN-IP>` (internal CA — browser warning expected) and sign in with your Unhinj account; MFA enrollment happens on first sign-in, and the box renames itself to `<username>-pi`.

## Artifacts

| Asset | Purpose |
|---|---|
| `unhinj-pi-payload.tar.xz` (+ `.sha256`) | payload for the installer (`pi-install-v0.1.0`) |