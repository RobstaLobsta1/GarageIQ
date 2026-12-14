#!/bin/sh
set -eu
garageiq_repo_root="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
garageiq_build_dir="$(mktemp -d "${TMPDIR:-/tmp}/garageiq-network-tests.XXXXXX")"
garageiq_sdk="$(xcrun --sdk macosx --show-sdk-path)"
xcrun --sdk macosx swiftc -sdk "$garageiq_sdk" -target "$(uname -m)-apple-macosx14.0" \
    -module-cache-path "$garageiq_build_dir/modules" \
    "$garageiq_repo_root/GarageIQ/Services/AIService.swift" \
    "$garageiq_repo_root/Tests/Networking/main.swift" -o "$garageiq_build_dir/tests"
"$garageiq_build_dir/tests"
