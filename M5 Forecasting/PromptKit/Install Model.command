#!/bin/bash
set -euo pipefail
folder="$HOME/Library/Application Support/PromptKit/Model"
umask 077
mkdir -p "$folder"
cd "$folder"
hash=3605803b982cb64aead44f6c1b2ae36e3acdb41d8e46c8a94c6533bc4c67e597
if [ -f Qwen3.gguf ]; then
    echo "$hash  Qwen3.gguf" | shasum -a 256 -c -
    echo "The verified model is already installed."
    exit
fi
echo "Downloading Qwen3-4B-Instruct-2507 Q4_K_M from Hugging Face (2.5 GB)."
curl --proto '=https' --proto-redir '=https' -fL --retry 2 -C - -o Qwen3.gguf.part \
  https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/a06e946bb6b655725eafa393f4a9745d460374c9/Qwen3-4B-Instruct-2507-Q4_K_M.gguf
echo "$hash  Qwen3.gguf.part" | shasum -a 256 -c -
mv -n Qwen3.gguf.part Qwen3.gguf
echo "PromptKit can now use the local model."
