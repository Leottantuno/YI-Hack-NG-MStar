# YI-Hack-NG-MStar

<p align="center">
  <img height="140" src="assets/logo.svg" alt="YI-Hack-NG-MStar logo">
</p>

<p align="center">
  <a href="https://github.com/Leottantuno/YI-Hack-NG-MStar/actions/workflows/build-rrtspserver.yml">
    <img src="https://github.com/Leottantuno/YI-Hack-NG-MStar/actions/workflows/build-rrtspserver.yml/badge.svg" alt="Build Status">
  </a>
  <a href="https://github.com/Leottantuno/YI-Hack-NG-MStar/releases">
    <img src="https://img.shields.io/github/v/release/Leottantuno/YI-Hack-NG-MStar?include_prereleases&label=Release" alt="Latest Release">
  </a>
  <a href="https://www.gnu.org/licenses/gpl-3.0">
    <img src="https://img.shields.io/badge/License-GPLv3-blue.svg" alt="GPLv3 License">
  </a>
</p>

**YI-Hack-NG-MStar** (Next Generation for MStar platform) is an open-source custom firmware distribution for Yi security cameras based on the **MStar Infinity** SoC platform. Part of the **YI-Hack-NG** family, it introduces non-blocking RTSP streaming pipelines, deadlock prevention between video capture and streaming daemons, resilient watchdog process management, automated GitHub Actions container builds, and streamlined deployment tools. Starting from version **0.1.0**, it operates as an independent continuation with dedicated updates and releases.

---

## Key Highlights & Improvements

- **Reliable RTSP Streaming**:
  - `h264grabber`: Captures H.264 streams directly from kernel memory and writes to named FIFO pipes using non-blocking I/O (`O_RDWR | O_NONBLOCK`) with strict buffer pacing and safety guards to eliminate thread freezes and `SIGPIPE` aborts.
  - `rRTSPServer`: Powered by a custom Live555 `ByteStreamFifoSource` designed specifically for non-blocking asynchronous FIFO reads, preventing server thread lockups when players (VLC, Home Assistant, go2rtc, WebRTC) disconnect or reconnect.
- **Robust Service Lifecycle & Watchdog**:
  - `wd.sh`: Fully patched against infinite restart loops and monitoring race conditions. Services are sequenced gracefully without causing sporadic device reboots.
- **Cloud-Free & Local First**:
  - Complete control over camera telemetry: disable proprietary cloud features, access local web interface, RTSP, ONVIF, MQTT, SSH, FTP, and snapshot endpoints.
- **Modern CI & Cross-Compilation**:
  - Automated GitHub Actions builds compiling ARM binaries in Docker (`borodiliz/yi-hack`), resolving legacy Debian archive and DNS resolution issues.
- **Developer & Deployment Helpers**:
  - `scripts/cam_ssh.sh` / `cam_deploy_www.sh` for SSH + legacy SCP and web UI pushes. Canonical lab workflow: [docs/camera-ops.md](docs/camera-ops.md).

---

## Table of Contents

- [Supported Cameras](#supported-cameras)
- [Architecture & How It Works](#architecture--how-it-works)
- [Features](#features)
- [Installation Guide](#installation-guide)
  - [Option A: Hot Update for Existing yi-hack Cameras (No Re-flash)](#option-a-hot-update-for-existing-yi-hack-cameras-no-re-flash)
  - [Option B: Fresh Installation from SD Card](#option-b-fresh-installation-from-sd-card)
- [Camera ops (lab / deploy)](#camera-ops-lab--deploy)
- [Services & Configuration](#services--configuration)
  - [RTSP Video & Audio Stream URLs](#rtsp-video--audio-stream-urls)
  - [Snapshot API](#snapshot-api)
  - [Home Assistant Integration](#home-assistant-integration)
- [Development & Building](#development--building)
- [Heritage, Credits & License](#heritage-credits--license)
- [Disclaimer](#disclaimer)

---

## Supported Cameras

This firmware supports cameras running the **MStar Infinity** chipset family.

> [!NOTE]  
> If your camera uses a **HiSilicon Hi3518e** chipset, use [TheCrypt0/yi-hack-v4](https://github.com/TheCrypt0/yi-hack-v4).  
> If your camera uses an **Allwinner** chipset, use [roleoroleo/yi-hack-Allwinner-v2](https://github.com/roleoroleo/yi-hack-Allwinner-v2).

| Camera Model | Stock FW Version | File Prefix | Status / Notes |
| :--- | :---: | :---: | :--- |
| **Yi 1080p Home 4FUS** | 4.5.0* | `y203c` | Fully supported |
| **Yi 1080p Home 6FUS** | 4.5.0* | `y203c` | Fully supported |
| **Yi 1080p Home 9FUS** | 4.5.0* | `y203c` | Fully supported |
| **Yi 1080p Home BFUS** | 4.5.0* | `y203c` | Fully supported |
| **Yi 1080p Dome 6FUS** | 4.6.0* | `h201c` | Fully supported |
| **Yi 1080p Dome BFUS** | 4.6.0* | `h201c` | Fully supported |
| **Yi 1080p Dome 4FCN** | 4.6.0* | `h201c` | Fully supported |
| **Yi 1080p Home 4FUS** | 4.2.0* | `y25` | Supported |
| **Yi 1080p Home 9FUS** | 4.2.0* | `y25` | Supported |
| **XiaoYi Camera Y3 9FCN**| 4.2.0* | `y25` | Supported |
| **Yi 1080p Home 6FUS** | 2.1.0* | `y23` | Supported |
| **Yi 1080p Home 6FCN** | unknown | `y203c` | Supported |
| **Yi 1080p Home 4FCN** | unknown | `y23` | Supported |
| **Yi 1080p Home 5FCN** | 2.1.0* | `y23` | Supported |
| **YI Dome Camera X** | 4.0.0* | `y30` | Experimental |
| **YI Home Camera H7** | 4.4.0* | `h307` | Experimental |
| **ieGeek IE80** | 8.0.0* | `h305r` | Experimental |

*To determine if your camera is supported, verify that the first 4 characters of your serial number and the firmware version match an entry in the table above.*

---

## Architecture & How It Works

```
                        +----------------------------+
                        | MStar Kernel Video Driver  |
                        +--------------+-------------+
                                       |
                               (Kernel Memory)
                                       v
                              [ h264grabber ]
                                       |
                     (Non-blocking O_RDWR FIFO pipes)
                      /tmp/mstar_fifo_ch0 (High Res)
                      /tmp/mstar_fifo_ch1 (Low Res)
                                       v
                              [ rRTSPServer ]
                      (ByteStreamFifoSource Live555)
                                       |
                                       +<--- Audio: TinyAlsa wrapper -> /tmp/audio_fifo
                                       |
                                       v
                     RTSP Clients (VLC / go2rtc / HA)
```

1. **Video Streaming Pipeline**:
   - `h264grabber` reads encoded frames directly from MStar kernel device memory and feeds them into named pipes (`/tmp/mstar_fifo_ch0` and `/tmp/mstar_fifo_ch1`).
   - `rRTSPServer` reads from these pipes through an event-driven `ByteStreamFifoSource`.
   - By using non-blocking file descriptors on both sides, reader or writer delays do not lock up the opposing process.
2. **Audio Pipeline**:
   - A replacement `TinyAlsa` library intercepts audio from the kernel sound driver, downmixes 16-bit 16kHz stereo to mono, compresses it to 8-bit $\mu$-law (128 kbps), and pipes it to `rRTSPServer`.
3. **Supervision**:
   - `wd.sh` (watchdog script) oversees `rmm`, `h264grabber`, and `rRTSPServer` health, kicking the hardware watchdog (`/dev/watchdog`) to prevent system crashes while avoiding unnecessary service flapping.

---

## Features

- **RTSP Server**: High resolution, low resolution, and audio-only streaming endpoints.
- **ONVIF Server**: Profile S compliant (stream profiles, snapshots, PTZ controls and presets, WS-Discovery). HTTP Basic Auth is required for the web UI; `/onvif` stays open at the httpd layer because typical ONVIF clients send WS-UsernameToken rather than HTTP Basic. ONVIF still starts only after both `USERNAME` and `PASSWORD` are set.
- **Snapshot Service**: HTTP GET snapshot endpoints with optional resolution selection and watermark removal.
- **Local Web Interface**: Intuitive management panel for configuration, network, and camera controls.
- **MQTT Broker Client**: Real-time event notifications for motion detection and baby crying detection.
- **Remote Access Protocols**:
  - SSH (`dropbear`)
  - Telnet (`busybox`)
  - FTP daemon
  - FTP Push: Automatic upload of motion mp4 recordings to an external FTP server.
- **Privacy & Cloud Isolation**: Complete switch to disable cloud connection, preventing camera video and telemetry from leaving your local network.

---

## Installation Guide

### Option A: Hot Update for Existing yi-hack Cameras (No Re-flash)

If your camera is already running `yi-hack-MStar` (v0.5.8 or similar), you **do not** need to re-flash your SD card. You can apply the new non-blocking RTSP pipeline and watchdog fixes directly:

1. Download the latest compiled binaries (`rRTSPServer`, `h264grabber`) from [GitHub Actions Artifacts or Releases](https://github.com/Leottantuno/YI-Hack-NG-MStar/actions).
2. Transfer the patched files to the camera:
   - Copy `rRTSPServer` and `h264grabber` to `/home/yi-hack/bin/` (or `/tmp/sd/yi-hack/bin/`).
   - Ensure execution permissions: `chmod +x /home/yi-hack/bin/rRTSPServer /home/yi-hack/bin/h264grabber`.
   - Copy `wd.sh` to `/home/yi-hack/script/wd.sh`.
3. Restart services or reboot the camera.

#### Quick deploy using `cam_ssh.sh`:
```bash
cp .env.example .env   # set CAM_UN, CAM_PW, CAM_HOST
./scripts/cam_ssh.sh --host 192.168.2.62 --scp src/rRTSPServer/_install/bin/rRTSPServer /home/yi-hack/bin/rRTSPServer
./scripts/cam_ssh.sh --host 192.168.2.62 --scp src/h264grabber/_install/bin/h264grabber /home/yi-hack/bin/h264grabber
./scripts/cam_ssh.sh --host 192.168.2.62 'chmod 755 /home/yi-hack/bin/rRTSPServer /home/yi-hack/bin/h264grabber; killall -9 rRTSPServer h264grabber; sleep 1; /home/yi-hack/script/wd.sh &'
```

For web UI, firmware packs, and the **scp vs wget** decision table, use the lab runbook: **[docs/camera-ops.md](docs/camera-ops.md)**.

---

### Option B: Fresh Installation from SD Card

1. Check that your camera model and firmware version are listed in [Supported Cameras](#supported-cameras) and note your **File Prefix** (e.g. `y203c`).
2. Format a micro-SD card (FAT32, 32GB or smaller recommended) using the camera's native format option or your computer.
3. Download the firmware release archive corresponding to your file prefix.
4. Extract the contents (e.g. `home_<prefix>` and `sys_<prefix>`) to the root of the SD card.
5. With the camera powered off, insert the SD card and plug in the power.
6. The status LED will illuminate yellow and flash for ~30 seconds while writing.
7. After reboot, the yellow LED will stay on for 1-2 minutes during the final initialization.
8. A steady blue LED indicates a successful Wi-Fi connection.
9. First boot ships with empty `USERNAME`/`PASSWORD`, locked root (`SSH_PASSWORD` empty), and telnet off. The web UI, RTSP, and ONVIF stay down until both web credentials are set. The web UI cannot be used for that first step because `httpd` does not start without them.

   **Firmware upgrade** from an existing yi-hack install restores `etc/*.conf` and `passwd` from the SD backup, so previous credentials keep working.

   **Fresh SD flash** bootstrap (pick one):
   - If SSH already works, edit `/home/yi-hack/etc/system.conf` (`USERNAME`, `PASSWORD`, and `SSH_PASSWORD`), then reboot.
   - Otherwise put a `yi-hack/startup.sh` on the SD card *before* first boot. `system.sh` runs `/tmp/sd/yi-hack/startup.sh` at the end of boot and logs that overlay. There is no extra enable flag: a readable script on the SD is executed as root, so treat the card as trusted media. Example (choose your own values; do not leave them empty):

```sh
#!/bin/sh
CONF=/home/yi-hack/etc/system.conf
sed -i 's/^USERNAME=.*/USERNAME=admin/' "$CONF"
sed -i 's/^PASSWORD=.*/PASSWORD=change-me/' "$CONF"
sed -i 's/^SSH_PASSWORD=.*/SSH_PASSWORD=change-me-too/' "$CONF"
reboot
```

   After reboot, open `http://<IP-OF-CAMERA>` and sign in with the username and password you set. Use `rtsp://<username>:<password>@<IP>/ch0_0.h264` for RTSP.

---

## Camera ops (lab / deploy)

Day-to-day work on physical cameras (SSH, file copy, www push, local firmware upgrade) is documented once and kept authoritative here:

**→ [docs/camera-ops.md](docs/camera-ops.md)**

Short version:

| Task | Command |
| :--- | :--- |
| Shell | `./scripts/cam_ssh.sh --host <IP> '…'` |
| Copy small files | `./scripts/cam_ssh.sh --host <IP> --scp local remote` (legacy SCP `-O`) |
| Deploy web UI | `./scripts/cam_deploy_www.sh --host <IP>` |
| Pack firmware | `PACK_PROFILE=slim ./scripts/pack_release.sh y203c <ver>` |
| Headroom | `./scripts/check_home_headroom.sh cam <IP>` |

Flash size / process map: [docs/resource-profile.md](docs/resource-profile.md).

---

## Services & Configuration

### RTSP Video & Audio Stream URLs

| Stream | URL | Description |
| :--- | :--- | :--- |
| **High Resolution (1080p)** | `rtsp://<CAM-IP>/ch0_0.h264` | Full resolution video + audio |
| **Low Resolution (360p)** | `rtsp://<CAM-IP>/ch0_1.h264` | Lower bandwidth video + audio |
| **Audio Only** | `rtsp://<CAM-IP>/ch0_2.h264` | G.711 $\mu$-law audio stream |

*RTSP requires both `USERNAME` and `PASSWORD`. Use `rtsp://<username>:<password>@<CAM-IP>/ch0_0.h264`.*

### Snapshot API

- **High Resolution**: `http://<CAM-IP>/cgi-bin/snapshot.sh`
- **Low Resolution without watermark**: `http://<CAM-IP>/cgi-bin/snapshot.sh?res=low&watermark=no`

---

### Home Assistant Integration

For zero-latency local streaming into Home Assistant, we recommend **go2rtc** or the **WebRTC Camera** custom component:

```yaml
# go2rtc.yaml configuration
streams:
  yi_camera_high:
    - rtsp://admin:password@192.168.1.100/ch0_0.h264
  yi_camera_low:
    - rtsp://admin:password@192.168.1.100/ch0_1.h264
```

Alternatively, integrate via Home Assistant's native generic camera platform or ONVIF integration.

---

## Development & Building

The binaries are cross-compiled for ARM (`arm-linux-gnueabihf`). You can compile locally using Docker without installing the proprietary toolchain on your host OS:

```bash
# Pull the preconfigured build toolchain container
docker pull borodiliz/yi-hack:latest

# Build h264grabber
cd src/h264grabber
./compile.h264grabber

# Build rRTSPServer
cd src/rRTSPServer
./init.rRTSPServer
./compile.rRTSPServer

# Build patched mqtt-config (needs the mosquitto submodule; see docs/mqtt-config.md)
git submodule update --init src/mosquitto/mosquitto
cd src/mosquitto && ./compile.mosquitto
cd ../mqtt-config && ./compile.mqtt-config
```

Alternatively, push changes to the repository and download the artifacts automatically compiled by the GitHub Actions workflow in `.github/workflows/build-rrtspserver.yml`.

### Packaging a release (`pack_release`)

The pack overlays this tree’s `www`, RTSP binaries, patched `mqtt-config` (rebuilt if needed), boot scripts, `etc/*.conf`, `etc/passwd`, and `bin/cloudAPI*` wrappers onto the upstream 0.5.8 home image. Base-only files under `etc/` are left in place. Packed defaults are `TELNETD=no`, empty web credentials, and a locked root account. After a later firmware upgrade, `system.sh` restores the camera’s previous conf from the SD backup.

```bash
# Full public image (default): ONVIF, alt-RTSP, proxychains, www plain+.gz
./scripts/pack_release.sh y203c 0.3.2

# Slim image: strips optional modules, www plain only — better /home headroom
PACK_PROFILE=slim ./scripts/pack_release.sh y203c 0.3.2

# Optional extra strip (comma-separated basenames)
PACK_PROFILE=slim PACK_STRIP_EXTRA=imggrabber ./scripts/pack_release.sh y203c 0.3.2

# Check estimated free space after pack / on camera
./scripts/check_home_headroom.sh report y203c 0.3.2 slim
./scripts/check_home_headroom.sh cam 192.168.2.62
```

See [docs/resource-profile.md](docs/resource-profile.md) for RAM/CPU process mapping vs flash slimdown, and [docs/camera-ops.md](docs/camera-ops.md) to push the packed image to a lab camera.

---

## Heritage, Credits & License

**YI-Hack-NG-MStar** is built upon the ingenuity and dedication of the open-source reverse engineering community:

- **[@roleoroleo](https://github.com/roleoroleo)**: Original creator and maintainer of [yi-hack-MStar](https://github.com/roleoroleo/yi-hack-MStar), [yi-hack-Allwinner](https://github.com/roleoroleo/yi-hack-Allwinner), and Home Assistant integration.
- **[@TheCrypt0](https://github.com/TheCrypt0)**: Author of [yi-hack-v4](https://github.com/TheCrypt0/yi-hack-v4), pioneering custom firmware on Yi devices.
- **[@PieVo](https://github.com/PieVo)**: Audio subsystem reverse engineering and TinyAlsa mono/$\mu$-law redirection.
- **@andy2301**: RTSP architecture and initial memory capture concepts.
- **[@borodiliz](https://github.com/borodiliz)**: Dockerized cross-compilation toolchain for MStar.

This software is released under the **GNU General Public License v3 (GPLv3)**. See the `LICENSE` file for details.

---

## Disclaimer

**USE AT YOUR OWN RISK.** Modifying camera firmware carries inherent risks of bricking hardware or voiding manufacturer warranties. The authors and contributors accept no responsibility for damages, data loss, or bricked devices. This project is developed purely for educational and local-privacy enhancement purposes.
