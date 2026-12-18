#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/environment.sh"
swift_package test --package-path "$native" "$@"
