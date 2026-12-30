# Camera ops runbook

Operational memory for interacting with physical Yi MStar cameras during development.
Follow this doc instead of reinventing transfer/upgrade paths each session.

Related: [resource-profile.md](resource-profile.md) (RAM/flash), [README.md](../README.md) (user install).

---

## Lab inventory (update when it changes)

| Host | Role | Notes |
| :--- | :--- | :--- |
| `192.168.2.62` | Primary lab cam | Often on slim/`PACK_PROFILE=slim` builds |
| `192.168.2.63` | Secondary lab cam | |

Credentials live in repo-root `.env` (gitignored). Template: [`.env.example`](../.env.example).

| Variable | Meaning |
| :--- | :--- |
| `CAM_UN` / `CAM_PW` | HTTP / web UI auth |
| `CAM_HOST` | Default camera IP for helpers |
| `CAM_SSH_USER` | SSH login (default `root`; Dropbear is root, not `CAM_UN`) |

---

## Decision table — how to move bytes

| Goal | Canonical method | Do **not** use |
| :--- | :--- | :--- |
| Shell command on cam | `./scripts/cam_ssh.sh --host <IP> '…'` | Ad-hoc `ssh` without `cam_env` / PATH bootstrap |
| Copy **small** files (binaries, scripts, www) | `./scripts/cam_ssh.sh --host <IP> --scp <local> <remote>` | Plain `scp` without `-O`; SFTP clients |
| Deploy web UI after HTML/JS/CSS edits | `./scripts/cam_deploy_www.sh --host <IP>` | Hand-picking transfer protocols |
| Push **large** firmware `.tgz` to SD | Camera `wget` from a short-lived LAN HTTP server **or** physical SD copy | Default OpenSSH `scp` (SFTP subsystem) — Dropbear has no `sftp-server`; large SCP often stalls |
| Apply packed firmware already on SD | Rename/place as `/tmp/sd/<model>_x.x.x.tgz`, then trigger upgrade CGI | Guessing flash paths by hand unless recovering a brick |

**Why `scp -O`:** modern OpenSSH `scp` speaks SFTP. Yi Dropbear expects the legacy SCP protocol and typically has **no** `/…/sftp-server`. `cam_ssh.sh --scp` always passes `-O`.

**Why wget for big archives:** when SCP of multi‑MB images stalls on the LAN, serve `out/` with `python3 -m http.server` on the Mac and `wget` from the camera onto `/tmp/sd/`.

---

## Everyday helpers

```bash
# Prerequisites once
cp .env.example .env   # then edit CAM_* 

# Remote shell (PATH + LD_LIBRARY_PATH injected for yi-hack bins)
./scripts/cam_ssh.sh --host 192.168.2.62 'cat /home/yi-hack/version; df -h /home /tmp/sd'

# Copy one file (legacy SCP)
./scripts/cam_ssh.sh --host 192.168.2.62 --scp path/local.bin /home/yi-hack/bin/local.bin
```

Hot-reload example (RTSP stack):

```bash
H=192.168.2.62
./scripts/cam_ssh.sh --host $H --scp src/rRTSPServer/_install/bin/rRTSPServer /home/yi-hack/bin/rRTSPServer
./scripts/cam_ssh.sh --host $H --scp src/h264grabber/_install/bin/h264grabber /home/yi-hack/bin/h264grabber
./scripts/cam_ssh.sh --host $H 'chmod 755 /home/yi-hack/bin/rRTSPServer /home/yi-hack/bin/h264grabber; killall -9 rRTSPServer h264grabber; sleep 1; /home/yi-hack/script/wd.sh &'
```

Prefer **`/home/yi-hack/...`** for persistent hotfixes. `/tmp/sd/yi-hack/...` is useful when NAND is full or for SD-overlay experiments — know which tree the running unit actually loads.

BusyBox `reboot` without `-f` does **not** restart these lab cameras (`uptime` stays put). After hot-deploying boot scripts use `reboot -f`, then wait for ping/HTTP. Confirm the reboot with `cat /proc/uptime` (should be tens of seconds, not days).

---

## Web UI deploy (canonical)

Edits under `src/www/httpd/htdocs/` are **not** live until compiled and copied.

```bash
# Builds slim www (plain assets, no .gz twins) and SCPs to the cam
./scripts/cam_deploy_www.sh --host 192.168.2.62

# Or compile only
(cd src/www && PACK_PROFILE=slim ./compile.www)
```

What gets pushed:

- `/home/yi-hack/www/pages/*.html` (at least events + any listed by the script)
- `/home/yi-hack/www/css/all.css`
- `/home/yi-hack/www/js/all.js`
- `/home/yi-hack/www/cgi-bin/*` (compiled CGI; previously skipped, so script-only CGI fixes never landed via this helper)

The deploy script **deletes matching `*.gz`** on the camera so busybox httpd cannot keep serving a stale gzipped bundle after a slim push.

After deploy: hard-refresh the browser (`Cmd+Shift+R`).

---

## Firmware pack → upgrade

### 1. Pack

```bash
# Lab / headroom builds
PACK_PROFILE=slim ./scripts/pack_release.sh y203c 0.3.2

# Public / full feature set
./scripts/pack_release.sh y203c 0.3.2

./scripts/check_home_headroom.sh report y203c 0.3.2 slim
./scripts/check_home_headroom.sh cam 192.168.2.62
```

Artifact: `out/<model>_<ver>-<profile>.tgz` (and headroom report alongside).

Pack overlays static `etc/*.conf` + `etc/passwd` (and `bin/cloudAPI*` when present) so the image ships `TELNETD=no`, empty web credentials, and locked root. It also overlays `bin/mqtt-config` from `src/mqtt-config/_install` (rebuilds via Docker if missing; see [mqtt-config.md](mqtt-config.md)). Upgrades restore the camera’s previous conf from SD. Fresh flash leaves httpd/RTSP/ONVIF off until both `USERNAME` and `PASSWORD` are set — see the README bootstrap steps. Lab upgrades keep existing credentials.

`/onvif` remains an HTTP Basic Auth exception (ONVIF clients use WS-UsernameToken). `system.sh` documents that residual; do not require Basic Auth on `/onvif` unless those clients are known to send it.

If `/tmp/sd/yi-hack/startup.sh` exists, boot runs it as root and logs the overlay. There is no extra flag file — lab SD hooks and fresh-flash bootstrap depend on that path. Treat the SD as trusted media.

### 2. Stage on camera SD (local upgrade path)

The on-cam upgrader looks for a **fixed name** on the SD root:

`/tmp/sd/<model_suffix>_x.x.x.tgz`

Example for y203c:

```bash
H=192.168.2.62
TGZ=out/y203c_0.3.2-slim.tgz   # or whatever you packed

# Preferred for large files: HTTP + wget
HOST_IP=$(ipconfig getifaddr en0 || ipconfig getifaddr en1)
python3 -m http.server 8765 --directory out &
HTTP_PID=$!
./scripts/cam_ssh.sh --host $H "rm -f /tmp/sd/y203c_x.x.x.tgz; wget -T 120 -O /tmp/sd/y203c_x.x.x.tgz http://$HOST_IP:8765/$(basename $TGZ); ls -l /tmp/sd/y203c_x.x.x.tgz; tar -ztf /tmp/sd/y203c_x.x.x.tgz | head"
kill $HTTP_PID
```

Smaller trees can use `cam_ssh.sh --scp` if it completes reliably on your LAN.

### 3. Trigger upgrade

Authenticated HTTP (uses `CAM_UN`/`CAM_PW`):

```bash
. scripts/cam_env.sh
curl -sS -u "$CAM_UN:$CAM_PW" -m 60 "http://$H/cgi-bin/fw_upgrade.sh?get=upgrade"
```

Or Maintenance → firmware upgrade in the web UI when `local_fw` is detected.

Flow on device: move archive under `/tmp/sd/.fw_upgrade/`, verify/stage `sys_<model>` + `home_<model>`, reboot into flash path. Config under `/home/yi-hack/etc/` is restored after upgrade by `system.sh`.

### 4. Recovery / manual stage (only if CGI path is broken)

```bash
./scripts/cam_ssh.sh --host $H 'set -e
FW=/tmp/sd/.fw_upgrade
# assume sys_* / home_* already extracted under $FW
cp -f $FW/sys_y203c /tmp/sd/sys_y203c
cp -f $FW/home_y203c /tmp/sd/home_y203c
touch /home/yi-hack/.fw_upgrade_in_progress
sync; sync; sync
reboot -f'
```

Use this only when the normal `fw_upgrade.sh` staging failed; wrong partition names brick risk is real.

---

## Useful remote checks

```bash
./scripts/cam_ssh.sh --host $H 'cat /home/yi-hack/version; cat /home/yi-hack/model_suffix; cat /home/yi-hack/pack_profile 2>/dev/null; df -h /home /tmp/sd; free'
./scripts/check_home_headroom.sh cam $H
```

Verify a www deploy over HTTP:

```bash
. scripts/cam_env.sh
curl -sS -u "$CAM_UN:$CAM_PW" "http://$H/js/all.js" | grep -c events-hour-card
```

---

## Anti-patterns (learned the hard way)

1. **Retrying default `scp` / SFTP** after `sftp-server: not found` — switch to `cam_ssh.sh --scp` (`-O`) immediately.
2. **Leaving old `all.js.gz` / `all.css.gz`** after a slim www push — browser/httpd may keep the gzip body.
3. **Editing `src/www/...` and expecting the cam to change** — always `compile.www` (or `cam_deploy_www.sh`).
4. **Uploading a release tgz under its long name only** — local upgrade CGI wants `<model>_x.x.x.tgz` on `/tmp/sd/`.
5. **SSH without PATH/LD_LIBRARY_PATH** — yi-hack binaries and libs may be “missing”; `cam_ssh.sh` sets them.
6. **Mixing `/home/yi-hack` and `/tmp/sd/yi-hack`** without checking which copy `wd.sh`/services actually exec.

---

## Script index

| Script | Purpose |
| :--- | :--- |
| `scripts/cam_env.sh` | Load `.env` |
| `scripts/cam_ssh.sh` | SSH + legacy SCP (`-O`) |
| `scripts/cam_deploy_www.sh` | Compile slim www + push + drop stale `.gz` |
| `scripts/pack_release.sh` | Build flashable tgz (`PACK_PROFILE=full\|slim`) |
| `scripts/check_home_headroom.sh` | Estimate / measure `/home` free space |
| `src/www/compile.www` | Bundle `all.css` / `all.js` + pages |

When this runbook disagrees with habit, **update this file** in the same change — it is the project memory for camera interaction.
