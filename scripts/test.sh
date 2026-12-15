#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
swift format lint --strict --recursive Sources Tests Package.swift
if grep -rnE '(^|[^:"])//|/\*' Sources Tests --include='*.swift'; then
  echo "Comments are not allowed." >&2
  exit 1
fi
swift test -Xswiftc -warnings-as-errors "$@"
