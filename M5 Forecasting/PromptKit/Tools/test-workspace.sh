#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -target arm64-apple-macosx13.3 -module-cache-path .build/cache Sources/{LocalEngine,Engine,Cloud,Library,Shortcuts,Views,Workspace,Settings}.swift Tests/WorkspaceTests.swift -o .build/workspace-tests
.build/workspace-tests "$@"
