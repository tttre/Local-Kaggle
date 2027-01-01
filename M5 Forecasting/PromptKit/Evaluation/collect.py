#!/usr/bin/env python3
"""Optional local-only downstream inference with the bundled Qwen helper."""

import argparse
import json
import struct
import subprocess
import time
from pathlib import Path

SYSTEM = "Respond directly in at most 90 words."
ROOT = Path(__file__).resolve().parent
DEFAULT_HELPER = ROOT.parent / ".build/PromptKit.app/Contents/MacOS/LocalModel"
DEFAULT_MODEL = Path.home() / "Library/Application Support/PromptKit/Model/Qwen3.gguf"


def generate(process, prompt):
    chat = (f"<|im_start|>system\n{SYSTEM}<|im_end|>\n"
            f"<|im_start|>user\n{prompt}<|im_end|>\n<|im_start|>assistant\n").encode()
    if not process.stdin or not process.stdout:
        raise RuntimeError("Missing pipes")
    start = time.perf_counter()
    process.stdin.write(struct.pack("<i", len(chat)) + chat)
    process.stdin.flush()
    chunks = []
    first = None
    while True:
        size = process.stdout.read(4)
        if len(size) != 4:
            raise RuntimeError("Unexpected end of model stream")
        length = struct.unpack("<i", size)[0]
        if length == 0:
            break
        if not 0 < length < 1_000_000:
            raise RuntimeError(f"Model returned error {length}")
        data = process.stdout.read(length)
        if len(data) != length:
            raise RuntimeError("Truncated token")
        if not chunks:
            first = time.perf_counter() - start
        chunks.append(data)
    elapsed = time.perf_counter() - start
    response = b"".join(chunks).decode().strip()
    if not response:
        raise RuntimeError("Empty answer")
    return response, {"first_seconds": first, "total_seconds": elapsed, "chunks": len(chunks)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--helper", type=Path, default=DEFAULT_HELPER)
    parser.add_argument("--model", type=Path, default=DEFAULT_MODEL)
    args = parser.parse_args()
    timings = args.folder / "timings.json"
    data = json.loads(timings.read_text()) if timings.exists() else {}
    files = sorted((args.folder / "prompts").glob("*.txt"))
    if not files or not args.model.is_file() or not args.helper.is_file():
        raise SystemExit("Check the prepared folder, helper and model paths.")
    with subprocess.Popen([args.helper, args.model], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as p:
        try:
            for source in files:
                target = args.folder / "answers" / source.name
                if target.exists():
                    continue
                response, stats = generate(p, source.read_text(encoding="utf-8"))
                with target.open("x", encoding="utf-8") as f:
                    f.write(response)
                data[source.name] = stats
                timings.write_text(json.dumps(data, indent=2), encoding="utf-8")
                print(f"{source.name} — {stats['total_seconds']:.2f} s", flush=True)
        finally:
            p.stdin.close()
            if p.poll() is None:
                try:
                    p.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    p.terminate()


if __name__ == "__main__":
    main()
