#!/bin/bash
# Runs the tests. With only the Command Line Tools installed, SwiftPM doesn't hand the
# Swift Testing macro plugin to the test target, so pass its path explicitly.
set -euo pipefail
cd "$(dirname "$0")/.."
PLUGINS="$(dirname "$(xcrun --find swift)")/../lib/swift/host/plugins/testing"
swift test -Xswiftc -plugin-path -Xswiftc "$PLUGINS" "$@"
