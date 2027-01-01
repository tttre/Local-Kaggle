#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
swiftc -O -target arm64-apple-macosx13.3 -module-cache-path .build/cache Sources/{Engine,LocalEngine}.swift Evaluation/Inference.swift -o .build/inference
.build/inference
.build/inference --extra
