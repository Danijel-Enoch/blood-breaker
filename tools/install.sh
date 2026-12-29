#!/bin/sh
# Builds BloodBreaker and installs it on PATH.
#
#   ./tools/install.sh              -> ~/.local/bin/breaker
#   PREFIX=/opt/homebrew ./tools/install.sh  -> /opt/homebrew/bin/breaker
#
# The binary is self-contained (libSystem only) and takes every path as an argument, so it runs
# from anywhere. The analysers it drives — slither, forge — are looked up on PATH at run time;
# `breaker doctor` reports which are present.
set -eu

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
bindir="${PREFIX:-$HOME/.local}/bin"

command -v blood >/dev/null || {
    echo 'blood not on PATH: export PATH="$HOME/.blood/bin:$PATH"' >&2
    exit 1
}

cd "$root"
blood build -o breaker

mkdir -p "$bindir"
install -m 0755 breaker "$bindir/breaker"

echo "installed $bindir/breaker"
case ":$PATH:" in
    *":$bindir:"*) ;;
    *) echo "warning: $bindir is not on your PATH — add it to your shell profile" >&2 ;;
esac
"$bindir/breaker" doctor >/dev/null && echo "verified: breaker doctor runs"
