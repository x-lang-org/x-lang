#!/usr/bin/env python3
"""Machine-translate API documentation text into Simplified Chinese.

Reads the generated `website/public/api/data/m/*.json` files, translates every
unique English docstring that does not already have a hand-authored `doc_zh`
(built-ins and generic C23 descriptions), and stores the result in
`website/scripts/zh_docs.json` keyed by a short SHA-256 of the source text.

The generator (`generate_api_docs.py`) then attaches `doc_zh` to module and
item records offline, so builds never depend on the network.

Usage:
  python website/scripts/translate_zh_docs.py
"""

from __future__ import annotations

import concurrent.futures
import glob
import hashlib
import json
import re
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DATA_DIR = REPO_ROOT / "website" / "public" / "api" / "data" / "m"
OUT_FILE = Path(__file__).resolve().parent / "zh_docs.json"

ENDPOINT = "https://clients5.google.com/translate_a/t"
BATCH_CHAR_LIMIT = 1800
BATCH_ITEM_LIMIT = 32
MAX_WORKERS = 4
CODE_RE = re.compile(r"`([^`\n]+)`")

lock = threading.Lock()


def text_hash(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()[:16]


def protect_code(text: str) -> tuple[str, list[str]]:
    saved: list[str] = []

    def repl(match: re.Match[str]) -> str:
        saved.append(match.group(1))
        return f"[[[C{len(saved) - 1}]]]"

    return CODE_RE.sub(repl, text), saved


def restore_code(text: str, saved: list[str]) -> str:
    def repl(match: re.Match[str]) -> str:
        idx = int(match.group(1))
        return f"`{saved[idx]}`" if idx < len(saved) else match.group(0)

    return re.sub(r"\[\[\[C(\d+)\]\]\]", repl, text)


def translate_batch(batch: list[str]) -> list[str] | None:
    protected: list[tuple[str, list[str]]] = []
    params: list[tuple[str, str]] = [
        ("client", "dict-chrome-ex"),
        ("sl", "en"),
        ("tl", "zh-CN"),
    ]
    for text in batch:
        p, saved = protect_code(text.replace("\r\n", "\n"))
        protected.append((p, saved))
        params.append(("q", p))

    url = f"{ENDPOINT}?{urllib.parse.urlencode(params)}"

    for attempt in range(6):
        try:
            req = urllib.request.Request(
                url,
                headers={"User-Agent": "Mozilla/5.0 (compatible; xlang-docs-builder/1.0)"},
            )
            with urllib.request.urlopen(req, timeout=45) as resp:
                data = json.loads(resp.read().decode("utf-8"))
            if isinstance(data, str):
                out_list = [data]
            elif isinstance(data, list):
                out_list = data
            else:
                return None
            if len(out_list) != len(batch) or not all(isinstance(x, str) for x in out_list):
                return None
            result: list[str] = []
            for chunk, (_p, saved) in zip(out_list, protected):
                result.append(restore_code(chunk.strip(), saved).strip())
            return result
        except urllib.error.HTTPError as exc:
            if exc.code in (429, 500, 502, 503, 504):
                time.sleep(min(60, 2 ** attempt * 2))
                continue
            raise
        except Exception:
            time.sleep(min(15, 1.5 ** attempt))
    return None


def collect_texts() -> list[str]:
    texts: set[str] = set()
    for path in sorted(glob.glob(str(DATA_DIR / "*.json"))):
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        if data.get("doc") and not data.get("doc_zh"):
            texts.add(data["doc"])
        for item in data.get("items", []):
            if item.get("doc") and not item.get("doc_zh"):
                texts.add(item["doc"])
    return sorted(texts)


def make_batches(texts: list[str]) -> list[list[str]]:
    batches: list[list[str]] = []
    cur: list[str] = []
    cur_chars = 0
    for text in texts:
        # Rough estimate including code-token overhead.
        length = len(text) + 40
        if cur and (cur_chars + length > BATCH_CHAR_LIMIT or len(cur) >= BATCH_ITEM_LIMIT):
            batches.append(cur)
            cur = []
            cur_chars = 0
        cur.append(text)
        cur_chars += length
    if cur:
        batches.append(cur)
    return batches


def main() -> None:
    cache: dict[str, str] = {}
    if OUT_FILE.is_file():
        try:
            cache = json.loads(OUT_FILE.read_text(encoding="utf-8"))
        except Exception:
            cache = {}

    all_texts = collect_texts()
    todo = [t for t in all_texts if not cache.get(text_hash(t), "").strip()]
    print(f"[translate_zh_docs] {len(all_texts)} unique docs, {len(todo)} missing ({sum(len(t) for t in todo):,} chars)")
    if not todo:
        return

    batches = make_batches(todo)
    print(f"[translate_zh_docs] {len(batches)} batches, workers={MAX_WORKERS}")
    done_items = 0
    done_batches = 0
    failed: list[list[str]] = []
    t0 = time.time()

    def run(batch: list[str]) -> tuple[list[str], list[str] | None]:
        return batch, translate_batch(batch)

    with concurrent.futures.ThreadPoolExecutor(max_workers=MAX_WORKERS) as pool:
        futures = [pool.submit(run, b) for b in batches]
        for fut in concurrent.futures.as_completed(futures):
            batch, result = fut.result()
            if result is None:
                failed.append(batch)
            else:
                with lock:
                    for src, dst in zip(batch, result):
                        if dst.strip():
                            cache[text_hash(src)] = dst
                done_items += len(batch)
            done_batches += 1
            if done_batches % 25 == 0 or done_batches == len(batches):
                elapsed = time.time() - t0
                print(
                    f"[translate_zh_docs] {done_batches}/{len(batches)} batches, "
                    f"{done_items}/{len(todo)} docs, failed={len(failed)}, {elapsed:.0f}s",
                    flush=True,
                )
            # Persist incrementally so interrupted runs can resume.
            if done_batches % 50 == 0:
                with lock:
                    OUT_FILE.write_text(
                        json.dumps(cache, ensure_ascii=False, sort_keys=True, separators=(",", ":")),
                        encoding="utf-8",
                    )

    # Retry failed batches one document at a time.
    if failed:
        print(f"[translate_zh_docs] retrying {len(failed)} failed batches individually")
        for batch in failed:
            for src in batch:
                result = translate_batch([src])
                if result and result[0]:
                    cache[text_hash(src)] = result[0]
                else:
                    print(f"[translate_zh_docs] FAILED: {src[:80]!r}", file=sys.stderr)

    OUT_FILE.write_text(
        json.dumps(cache, ensure_ascii=False, sort_keys=True, separators=(",", ":")),
        encoding="utf-8",
    )
    print(f"[translate_zh_docs] wrote {len(cache)} entries to {OUT_FILE}")


if __name__ == "__main__":
    main()
