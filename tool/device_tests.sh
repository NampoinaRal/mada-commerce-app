#!/usr/bin/env bash
# Runs the device tests on a running emulator or a connected device.
#
# The tests sign in to a real shop with the account of an Owner, and create
# a category, an attribute and a product there: use a test shop.
#
#   MADACOMMERCE_SITE=http://localhost:8889 \
#   MADACOMMERCE_EMAIL=owner@example.com \
#   MADACOMMERCE_PASSWORD=... \
#   tool/device_tests.sh [device-id]
#
# The app reaches the API at the address WordPress announces, built from the
# address of the site in its settings: give that same address. For a site on
# localhost, the port is forwarded from the device to this computer, so that
# localhost on an emulator or a phone plugged in over USB is this computer.
# Plain http:// is accepted for localhost in debug builds only.
#
# Screenshots are saved in build/device-screenshots/.
set -euo pipefail

: "${MADACOMMERCE_SITE:?Give the address of a test shop.}"
: "${MADACOMMERCE_EMAIL:?Give the email address of an Owner of the test shop.}"
: "${MADACOMMERCE_PASSWORD:?Give the password of this Owner.}"

cd "$(dirname "$0")/.."
rm -rf build/device-screenshots

device=()
adb=(adb)
if [[ $# -gt 0 ]]; then
	device=(-d "$1")
	adb=(adb -s "$1")
fi

if [[ "$MADACOMMERCE_SITE" =~ ^http://(localhost|127\.0\.0\.1):([0-9]+) ]]; then
	port="${BASH_REMATCH[2]}"
	"${adb[@]}" reverse "tcp:$port" "tcp:$port" >/dev/null
	trap '"${adb[@]}" reverse --remove "tcp:$port" >/dev/null 2>&1 || true' EXIT
fi

flutter drive "${device[@]}" \
	--driver=test_driver/integration_test.dart \
	--target=integration_test/smoke_test.dart \
	--dart-define=MADACOMMERCE_SITE="$MADACOMMERCE_SITE" \
	--dart-define=MADACOMMERCE_EMAIL="$MADACOMMERCE_EMAIL" \
	--dart-define=MADACOMMERCE_PASSWORD="$MADACOMMERCE_PASSWORD"
