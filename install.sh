#!/bin/bash
# Build PeekKit from source, replace the installed copy and register its extensions.
# The existing app is kept until the new one is verified and in place. No sudo.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd -P)"
TARGET=/Applications/PeekKit.app
SOURCE=
REGISTER=1
fail() { echo "$*" >&2; exit 1; }
usage() {
  cat <<'USAGE'
Usage: ./install.sh [/path/to/PeekKit.app] [options]
  --from APP      Install an app you have already built instead of building
  --no-register   Replace the app only; leave Quick Look alone and do not open PeekKit
  --help          Show this help

Installs to /Applications/PeekKit.app by default. Another location must end in
/PeekKit.app, and anything already there must be PeekKit.
USAGE
}
GIVEN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --from) [[ $# -ge 2 && -n "$2" ]] || fail '--from requires a path'; SOURCE="$2"; shift 2 ;;
    --no-register) REGISTER=0; shift ;;
    --help|-h) usage; exit 0 ;;
    -*) fail "Unknown option: $1 (see --help)" ;;
    *) [[ "$GIVEN" == 0 && -n "$1" ]] || fail 'Give one install path (see --help).'; TARGET="$1"; GIVEN=1; shift ;;
  esac
done

# Check the destination before building or changing anything.
[[ "$(basename "$TARGET")" == PeekKit.app ]] || fail "The install path must end in /PeekKit.app: $TARGET"
PARENT="$(dirname "$TARGET")"
[[ -d "$PARENT" ]] || fail "Folder does not exist: $PARENT"
PARENT="$(cd "$PARENT" && pwd -P)"
TARGET="$PARENT/PeekKit.app"
[[ -w "$PARENT" ]] || fail "You cannot write to $PARENT. Choose a folder you own, such as ~/Applications/PeekKit.app."
[[ ! -L "$TARGET" ]] || fail "$TARGET is a symbolic link. Remove it or choose another location."
if [[ -e "$TARGET" ]]; then
  ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$TARGET/Contents/Info.plist" 2>/dev/null || true)"
  [[ "$ID" == com.lukechen.peekkit ]] || fail "$TARGET is not PeekKit, so it will not be replaced."
fi

STAGE=
WORK=
cleanup() {
  STATUS=$?
  trap - EXIT
  if [[ -n "$STAGE" ]]; then
    if [[ -e "$STAGE/previous" && ! -e "$TARGET" ]] && ! /bin/mv "$STAGE/previous" "$TARGET"; then
      echo "Could not restore the previous app. It is safe at: $STAGE/previous" >&2
    else
      /bin/rm -rf "$STAGE"
    fi
  fi
  if [[ -n "$WORK" ]]; then /bin/rm -rf "$WORK"; fi
  exit "$STATUS"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

if [[ -z "$SOURCE" ]]; then
  mkdir -p "$ROOT/.build"
  WORK="$(/usr/bin/mktemp -d "$ROOT/.build/install.XXXXXX")"
  SOURCE="$WORK/PeekKit.app"
  "$ROOT/build.sh" "$SOURCE"
fi
/bin/bash "$ROOT/Tools/verify-app.sh" "$SOURCE"

# Stage beside the destination so that the final swap is two renames on one volume.
STAGE="$(/usr/bin/mktemp -d "$PARENT/.PeekKit-install.XXXXXX")"
/usr/bin/ditto "$SOURCE" "$STAGE/PeekKit.app"
/bin/bash "$ROOT/Tools/verify-app.sh" "$STAGE/PeekKit.app"

# Stop only processes running from the copy being replaced.
while read -r PID COMMAND; do
  case "$COMMAND" in "$TARGET"/Contents/*) kill "$PID" 2>/dev/null || true ;; esac
done < <(/bin/ps -axo pid=,comm=)

if [[ -e "$TARGET" ]]; then /bin/mv "$TARGET" "$STAGE/previous"; fi
/bin/mv "$STAGE/PeekKit.app" "$TARGET"
echo "Installed: $TARGET"

if [[ "$REGISTER" == 1 ]]; then
  /bin/bash "$ROOT/install-app.sh" --app "$TARGET" || fail "PeekKit is installed, but registration did not finish. Try: bash ./install-app.sh --app \"$TARGET\""
  /usr/bin/open "$TARGET"
fi
