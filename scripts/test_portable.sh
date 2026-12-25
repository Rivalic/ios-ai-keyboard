#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
    echo "Swift compiler required to run portable writing tests." >&2
    exit 1
fi
build_dir="$(mktemp -d)"
trap 'rm -rf "$build_dir"' EXIT
swiftc -swift-version 5 -parse-as-library \
    Shared/GeminiBridge.swift \
    KeyboardExtension/AI/AIEngine.swift \
    KeyboardExtension/AI/WritingService.swift \
    Tests/Portable/WritingTests.swift \
    -o "$build_dir/writing-tests"
"$build_dir/writing-tests"
swiftc -swift-version 5 -parse-as-library \
    KeyboardExtension/DocumentIdentity.swift \
    Tests/Portable/DocumentIdentityTests.swift \
    -o "$build_dir/document-identity-tests"
"$build_dir/document-identity-tests"
