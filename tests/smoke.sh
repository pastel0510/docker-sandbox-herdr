#!/usr/bin/env bash
# Smoke test for a built image: versions match the Dockerfile pins, herdr's
# OpenCode integration is installed, and herdr can spawn an OpenCode agent.
#
# Usage: tests/smoke.sh IMAGE [--quick]
#   --quick  only check versions and the integration (for emulated arches)
set -euo pipefail

image="$1"
mode="${2:-}"
root="$(cd "$(dirname "$0")/.." && pwd)"
arg() { sed -n "s/^ARG $1=//p" "$root/Dockerfile"; }

want_herdr="herdr $(arg HERDR_VERSION)"
want_opencode="$(arg OPENCODE_VERSION)"

run() { docker run --rm --entrypoint bash "$image" -lc "$1"; }

echo "--- versions"
got_herdr="$(run 'herdr --version')"
got_opencode="$(run 'opencode --version')"
echo "herdr:    $got_herdr"
echo "opencode: $got_opencode"
[ "$got_herdr" = "$want_herdr" ] || { echo "expected $want_herdr"; exit 1; }
[ "$got_opencode" = "$want_opencode" ] || { echo "expected opencode $want_opencode"; exit 1; }

echo "--- image config"
user="$(docker image inspect "$image" --format '{{.Config.User}}')"
cmd="$(docker image inspect "$image" --format '{{json .Config.Cmd}}')"
[ "$user" = "agent" ] || { echo "expected user agent, got $user"; exit 1; }
[ "$cmd" = '["herdr"]' ] || { echo "expected CMD [\"herdr\"], got $cmd"; exit 1; }
run 'grep -q "Apache License" /usr/share/doc/herdr/LICENSE' \
  || { echo "herdr license text missing from image"; exit 1; }

echo "--- opencode integration"
run 'herdr integration status' | grep -E '^opencode: current' \
  || { echo "opencode integration not current"; exit 1; }

[ "$mode" = "--quick" ] && { echo "OK (quick)"; exit 0; }

echo "--- herdr spawns opencode"
name="smoke-$$"
trap 'docker rm -f "$name" >/dev/null 2>&1 || true' EXIT
docker run -d --name "$name" --entrypoint tini "$image" -- herdr server >/dev/null

h() { docker exec "$name" herdr "$@"; }
for _ in $(seq 1 30); do h workspace list >/dev/null 2>&1 && break; sleep 1; done

pane="$(h workspace create --cwd /home/agent/workspace --label smoke --no-focus \
  | python3 -c 'import sys,json; print(json.load(sys.stdin)["result"]["root_pane"]["pane_id"])')"
echo "pane: $pane"
h agent start oc --kind opencode --pane "$pane" --timeout 60000 >/dev/null

for _ in $(seq 1 30); do
  agents="$(h agent list)"
  if echo "$agents" | python3 -c '
import sys, json
a = json.load(sys.stdin)["result"]["agents"]
sys.exit(0 if any(x["agent"] == "opencode" and x["name"] == "oc" for x in a) else 1)'; then
    echo "$agents"
    echo "OK"
    exit 0
  fi
  sleep 2
done
echo "opencode agent never showed up:"; echo "$agents"
exit 1
