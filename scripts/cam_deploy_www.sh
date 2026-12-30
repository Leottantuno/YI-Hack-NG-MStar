#!/bin/sh
# Compile slim web UI and push to a camera via legacy SCP.
# Canonical www deploy path — see docs/camera-ops.md.
#
# Usage:
#   scripts/cam_deploy_www.sh [--host IP] [--full-pages]
#
# Default host: CAM_HOST from .env
# Default PACK_PROFILE: slim (plain assets; removes stale .gz on cam)

set -e
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
# shellcheck disable=SC1091
. "$ROOT/scripts/cam_env.sh"

HOST="$CAM_HOST"
FULL_PAGES=0
while [ $# -gt 0 ]; do
    case "$1" in
        --host) HOST="$2"; shift 2 ;;
        --full-pages) FULL_PAGES=1; shift ;;
        -h|--help)
            echo "usage: $0 [--host IP] [--full-pages]" >&2
            exit 0
            ;;
        -*) echo "Unknown option: $1" >&2; exit 2 ;;
        *) echo "usage: $0 [--host IP] [--full-pages]" >&2; exit 2 ;;
    esac
done

WWW_SRC="$ROOT/src/www"
WWW_OUT="$WWW_SRC/_install/www"
PACK_PROFILE="${PACK_PROFILE:-slim}"

echo "==> Compiling www (PACK_PROFILE=$PACK_PROFILE)…"
(cd "$WWW_SRC" && PACK_PROFILE="$PACK_PROFILE" ./compile.www)

scp_one() {
    "$ROOT/scripts/cam_ssh.sh" --host "$HOST" --scp "$1" "$2"
}

echo "==> Pushing core assets to $HOST…"
scp_one "$WWW_OUT/css/all.css" /home/yi-hack/www/css/all.css
scp_one "$WWW_OUT/js/all.js" /home/yi-hack/www/js/all.js
scp_one "$WWW_OUT/index.html" /home/yi-hack/www/index.html

echo "==> Pushing CGI scripts…"
for f in "$WWW_OUT"/cgi-bin/*; do
    [ -f "$f" ] || continue
    base=$(basename "$f")
    scp_one "$f" "/home/yi-hack/www/cgi-bin/$base"
done
"$ROOT/scripts/cam_ssh.sh" --host "$HOST" 'chmod 755 /home/yi-hack/www/cgi-bin/*'

# Always refresh events UI pages (high churn during UX work)
scp_one "$WWW_OUT/pages/eventsdir.html" /home/yi-hack/www/pages/eventsdir.html
scp_one "$WWW_OUT/pages/eventsfile.html" /home/yi-hack/www/pages/eventsfile.html

if [ "$FULL_PAGES" = "1" ]; then
    echo "==> Pushing all pages…"
    for f in "$WWW_OUT"/pages/*.html; do
        base=$(basename "$f")
        scp_one "$f" "/home/yi-hack/www/pages/$base"
    done
fi

echo "==> Dropping stale .gz twins (httpd may prefer them)…"
"$ROOT/scripts/cam_ssh.sh" --host "$HOST" \
    'rm -f /home/yi-hack/www/css/all.css.gz /home/yi-hack/www/js/all.js.gz /home/yi-hack/www/index.html.gz /home/yi-hack/www/pages/*.html.gz; sync; ls -la /home/yi-hack/www/css/all.css /home/yi-hack/www/js/all.js /home/yi-hack/www/pages/eventsdir.html; echo DEPLOY_WWW_OK'

echo "Done. Hard-refresh the browser on http://$HOST/"
