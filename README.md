# Unhinj downloads

Release artifacts for Unhinj — installers and appliance images, hosted as GitHub Releases. Source code: private.

## Raspberry Pi (3 / 4 / 5) — internet install

Flash a plain **64-bit Raspberry Pi OS (Lite)** to SD or USB, boot it with internet access, then from the Pi's console or SSH:

```sh
curl -fsSL https://raw.githubusercontent.com/Smite79/unhinj-downloads/main/install.sh -o install.sh
sudo bash install.sh
```

What happens (one shot, idempotent):

1. Installs OS dependencies (PostgreSQL, Caddy, tooling).
2. Downloads the sha256-verified payload and unpacks it to `/opt/unhinj`.
3. Creates the `unhinj` console account with a random password (printed once) and **locks out** the account you ran the install with.
4. Seeds federated login against your Unhinj account (hub relay; the installer holds no secret).
5. Runs provisioning: secrets, database, internal CA TLS, stack start. Low-RAM boards (Pi 3-class) skip LiveKit and get a 1 GB swapfile automatically.

Afterwards, open `https://<pi-LAN-IP>` (internal CA — browser warning expected) and sign in with your Unhinj account; MFA enrollment happens on first sign-in, and the box renames itself to `<username>-pi`.

## Raspberry Pi 4 / Pi 5 — baked appliance image

Alternatively flash the `pi-v0.1.5` image to a USB thumb drive (**16 GB+**) and boot — it self-installs to the SD card unconditionally. Zero setup; see the release notes.

## Artifacts

| Asset | Purpose |
|---|---|
| `unhinj-pi-payload.tar.xz` (+ `.sha256`) | payload for the internet installer (`pi-install-v0.1.0`) |
| `unhinj-pi-20261230.img.xz` | baked Pi appliance image (`pi-v0.1.5`) |