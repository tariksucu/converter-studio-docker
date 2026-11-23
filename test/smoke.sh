#!/usr/bin/env bash
# Offline checks of a built image: no network inside the container and no API key. CI runs them
# on every build; the conversions themselves are tested against a local Converter Studio API.
#
#   test/smoke.sh IMAGE                  # with Docker
#   ENGINE=podman test/smoke.sh IMAGE    # with Podman (rootless works)
#
# `a && b || fail` is meant: fail when any check before it fails.
# shellcheck disable=SC2015
set -euo pipefail

IMAGE="${1:?usage: test/smoke.sh IMAGE}"
ENGINE="${ENGINE:-docker}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WANT="$(sed -n 's/^ *"converter-studio": "\([^"]*\)".*/\1/p' "$ROOT/package.json")"
[ -n "$WANT" ] || { echo "no converter-studio version in package.json" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
chmod 755 "$TMP"
printf 'hello\n' >"$TMP/hello.txt"
chmod 644 "$TMP/hello.txt"

passed=0
ok() {
  passed=$((passed + 1))
  echo "ok $passed - $*"
}
fail() {
  echo "not ok - $*" >&2
  exit 1
}
run() { "$ENGINE" run --rm --network none "$@"; }
# Runs the image and sets $code, $out (stdout) and $err (stderr).
capture() {
  set +e
  out="$(run "$@" 2>"$TMP/stderr")"
  code=$?
  set -e
  err="$(cat "$TMP/stderr")"
}

capture "$IMAGE" --version
[ "$code" = 0 ] && [ "$out" = "converter-studio $WANT" ] || fail "--version: $code $out (want $WANT)"
ok "--version prints converter-studio $WANT"

capture "$IMAGE"
[ "$code" = 0 ] && grep -q '^Usage: converter-studio <command>' <<<"$out" || fail "no arguments: $code"
ok "no arguments print the help and exit 0"

capture "$IMAGE" convert
[ "$code" = 2 ] && grep -q 'convert needs --to FORMAT' <<<"$err" || fail "wrong usage: $code $err"
ok "wrong usage exits 2"

[ "$("$ENGINE" image inspect --format '{{.Config.User}}' "$IMAGE")" = "1000:1000" ] ||
  fail "the image's user is not 1000:1000"
[ "$(run --entrypoint id "$IMAGE" -u)" = 1000 ] || fail "the container does not run as uid 1000"
ok "runs as uid 1000 (node), not root"

[ "$(run --entrypoint pwd "$IMAGE")" = /work ] || fail "the working directory is not /work"
ok "the working directory is /work"

for label in title description url documentation source licenses vendor; do
  value="$("$ENGINE" image inspect --format "{{index .Config.Labels \"org.opencontainers.image.$label\"}}" "$IMAGE")"
  [ -n "$value" ] && [ "$value" != "<no value>" ] || fail "label org.opencontainers.image.$label is missing"
done
[ "$("$ENGINE" image inspect --format '{{index .Config.Labels "org.opencontainers.image.url"}}' "$IMAGE")" = https://converter.studio ] ||
  fail "org.opencontainers.image.url is not https://converter.studio"
ok "OCI labels are set"

# No key: the command stops before any request (the container has no network anyway).
capture -v "$TMP:/work:ro" "$IMAGE" convert hello.txt --to pdf
[ "$code" = 3 ] && grep -q 'No API key' <<<"$err" && grep -q CONVERTER_STUDIO_API_KEY <<<"$err" ||
  fail "no key: $code $err"
ok "no API key exits 3 and names CONVERTER_STUDIO_API_KEY"

# A key that cannot reach the API (a closed port): the request fails, and the key is printed
# nowhere.
key="cvs_live_smoke_$(date +%s)_not_a_real_key"
capture -e CONVERTER_STUDIO_API_KEY="$key" -v "$TMP:/work:ro" "$IMAGE" convert hello.txt --to pdf \
  --base-url http://127.0.0.1:9/api
[ "$code" = 1 ] || fail "no network: exit $code ($err)"
grep -qF "$key" <<<"$out$err" && fail "the API key was printed"
ok "a failed request exits 1 without printing the key"

# Results belong to the caller with --user (rootless Podman maps the caller's uid with keep-id).
userns=()
if [ "$ENGINE" = podman ] && [ "$(podman info --format '{{.Host.Security.Rootless}}')" = true ]; then
  userns=(--userns=keep-id)
fi
mkdir "$TMP/out"
run "${userns[@]}" --user "$(id -u):$(id -g)" -v "$TMP/out:/work" --entrypoint sh "$IMAGE" \
  -c 'echo written > result.txt'
[ "$(stat -c %u "$TMP/out/result.txt")" = "$(id -u)" ] || fail "--user: the file is not the caller's"
ok "with --user, files in /work belong to the caller"

capture --read-only --cap-drop ALL --security-opt no-new-privileges -v "$TMP:/work:ro" "$IMAGE" \
  convert hello.txt --to pdf
[ "$code" = 3 ] || fail "read-only: exit $code ($err)"
ok "runs with a read-only root filesystem and no capabilities"

echo "all $passed passed"
