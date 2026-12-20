#!/bin/bash
set -euo pipefail
# Resolve relative to the wrapper, not the desktop launcher's working directory.
exec "$(dirname -- "${BASH_SOURCE[0]}")/xrandr_setup.sh" 1
