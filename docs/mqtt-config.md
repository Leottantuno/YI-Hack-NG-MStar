# mqtt-config rebuild

`mqtt-config` applies MQTT `/cmnd` writes to camera conf files. The H2 hardening (no shell, payload copied by `payloadlen`) lives in this tree’s sources. The packed firmware overlays `src/mqtt-config/_install/bin/mqtt-config` when that binary exists.

The binary is **not** committed (`src/mqtt-config/.gitignore` ignores `_install/`). `scripts/pack_release.sh` rebuilds it in the yi-hack Docker image if it is missing, and **fails** if the overlay binary still cannot be produced. Shipping the base 0.5.8 `mqtt-config` would drop the patched sources.

## Dependencies

| Piece | Needed for this tree’s build? | Where |
| :--- | :--- | :--- |
| mosquitto 1.5.8 sources | **Yes** (`USE_MOSQUITTO=1`) | git submodule `src/mosquitto/mosquitto` |
| `libmosquitto` headers + `.so` | **Yes** | produced by `src/mosquitto/compile.mosquitto` → `_install/` |
| wolfSSL (`src/libwolf_01_ssl`) | No for the current Makefile (`USE_MOSQUITTO=1`) | not in this repo |
| wolfMQTT (`src/libwolf_02_mqtt`) | No for the current Makefile | not in this repo |

`compile.mqtt-config` still passes `-I`/`-L` paths for the wolf trees. With `USE_MOSQUITTO=1` those headers are not included and the link line uses `-lmosquitto` only.

The Docker image `borodiliz/yi-hack` (pinned digest in `pack_release.sh`) has the ARM toolchain. It does **not** ship a preinstalled mosquitto/wolf sysroot for this project.

## Build

```bash
git submodule update --init src/mosquitto/mosquitto

docker run --rm --platform linux/amd64 \
  --entrypoint bash \
  -v "$PWD:/yi-hack-src" \
  -w /yi-hack-src \
  borodiliz/yi-hack@sha256:3af230b23f26b0e5ddee942cd6b2a78da5eb7c8c6e8c615e453cd8b806a1b339 \
  -lc 'set -e
       export PATH="/opt/yi/arm-linux-gnueabihf-4.8.3-201404/bin:$PATH"
       cd src/mosquitto && ./compile.mosquitto
       cd ../mqtt-config && ./compile.mqtt-config
       file src/mqtt-config/_install/bin/mqtt-config'
```

Then pack as usual. The pack log should print:

`overlaid bin/mqtt-config from src/mqtt-config/_install`

GitHub Actions checks out submodules, builds mosquitto + mqtt-config, then packs. Tag releases therefore pick up the overlay without committing the ARM binary.
