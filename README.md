# Unhinj downloads

Release artifacts for Unhinj — installers and appliance images, hosted as GitHub Releases. Source code: private.

## Raspberry Pi appliance

- **Pi 4 / Pi 5**: flash the `pi-v0.1.5` image to a USB thumb drive (16 GB+) and boot — it self-installs to the SD card. See the release notes.
- **Pi 3 B+**: it boots the same 64-bit image, but has no USB boot. Run the internet installer from the Pi's existing Raspberry Pi OS:

  ```sh
  sudo bash unhinj-pi3-install.sh
  ```

  It downloads the verified `pi-v0.1.5` image, overwrites the SD card, trims the stack for the Pi 3's 1 GB of RAM (LiveKit off, swap on), and reboots into Unhinj. The card being overwritten is the one the installer runs from, so the image is streamed straight from the network — expect ~5–10 minutes, then wait a few minutes after the reboot for first-boot provisioning.
