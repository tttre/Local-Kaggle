#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build
suite() {
    local name=$1
    shift
    swiftc -O -target arm64-apple-macosx13.3 -module-cache-path .build/cache -module-name "PromptKit${name}Tests" "$@" "Tests/${name}Tests.swift" -o ".build/test-$name"
    ".build/test-$name"
}
suite Local Sources/LocalEngine.swift
suite Engine Sources/{Engine,LocalEngine}.swift
suite Learning Sources/{Engine,LocalEngine}.swift
suite Cloud Sources/{Engine,LocalEngine,Cloud}.swift
suite AX Sources/Accessibility.swift
suite Shortcut Sources/Shortcuts.swift
if [ "${1:-}" = "--gui" ]; then
    Tools/test-workspace.sh
    swiftc -D PROMPTKIT_NATIVE_AX_TEST -target arm64-apple-macosx13.3 -module-cache-path .build/cache Sources/Accessibility.swift Tests/NativeAX.swift -o .build/native-ax
    .build/native-ax
fi
