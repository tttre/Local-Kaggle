#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
lib=.build/llama-b13885
bundle=.build/PromptKit.app/Contents
if [ ! -f "$lib/libllama.1.dylib" ]; then
    mkdir -p .build
    curl -fLSs --proto '=https' --proto-redir '=https' https://github.com/ggml-org/llama.cpp/releases/download/b13885/llama-b13885-bin-macos-arm64.tar.gz -o .build/llama.tar.gz
    echo "68406154be80a54068aebdc8ede9e7721384d025fdcd234b34fa7a356ac352dd  .build/llama.tar.gz" | shasum -a 256 -c -
    tar -xzf .build/llama.tar.gz -C .build
fi
mkdir -p "$bundle"/{Frameworks,MacOS,Resources}
for library in llama ggml ggml-{base,cpu,blas,metal,rpc}; do
    cp -L "$lib/lib$library.1.dylib" "$bundle/Frameworks/"
    codesign -f -s - "$bundle/Frameworks/lib$library.1.dylib" 2>/dev/null
done
cp Vendor/LICENSE "$bundle/Resources/llama-LICENSE.txt"
clang -O3 -IVendor -Wno-deprecated-declarations Tools/LocalModel.c -L"$lib" -lllama \
    -Wl,-rpath,@executable_path/../Frameworks -o "$bundle/MacOS/LocalModel"
codesign -f -s - "$bundle/MacOS/LocalModel"
