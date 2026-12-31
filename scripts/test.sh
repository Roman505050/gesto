#!/bin/bash
# Runs the tests with the Testing framework that ships with the Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."

D=/Library/Developer/CommandLineTools/Library/Developer
swift test -Xswiftc -F -Xswiftc "$D/Frameworks" -Xlinker -F -Xlinker "$D/Frameworks" \
  -Xlinker -rpath -Xlinker "$D/Frameworks" -Xlinker -rpath -Xlinker "$D/usr/lib" "$@"
