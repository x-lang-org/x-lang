"""冒烟检查：生成结果里不应残留 camelCase 标识符。

字符串、字符字面量、注释和汇编符号声明都不算（汇编符号沿用 Go 的
原始拼写）。正常结果应为 0 个。

用法：
    python tools/go-translate/check_names.py
"""
import collections
import io
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2] / "library" / "stdlib"
CAMEL = re.compile(r"\b[a-z][a-z0-9]*[A-Z][A-Za-z0-9]*\b")


def strip_literals(text: str) -> str:
    """把字符串/字符字面量和注释替换成空白，保留换行以便定位。

    X 的字符串里允许直接写非中文字符；这里按「引号配对」扫描，
    不依赖正则，避免转义态在多字节字符上错位。
    """
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == "/" and i + 1 < n and text[i + 1] == "/":
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i))
            i = j
            continue
        if ch == "/" and i + 1 < n and text[i + 1] == "*":
            j = text.find("*/", i + 2)
            j = n if j < 0 else j + 2
            seg = text[i:j]
            out.append("".join("\n" if c == "\n" else " " for c in seg))
            i = j
            continue
        if ch in "\"'":
            quote = ch
            j = i + 1
            while j < n:
                if text[j] == "\\":
                    j += 2
                    continue
                if text[j] == quote:
                    j += 1
                    break
                j += 1
            seg = text[i:j]
            out.append("".join("\n" if c == "\n" else " " for c in seg))
            i = j
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def main() -> int:
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace")
    counts: collections.Counter[str] = collections.Counter()
    examples: dict[str, tuple[str, str]] = {}
    for f in ROOT.rglob("*.x"):
        raw = f.read_text(encoding="utf-8", errors="replace")
        body = strip_literals(raw)
        for m in CAMEL.finditer(body):
            word = m.group(0)
            start = body.rfind("\n", 0, m.start()) + 1
            line = raw[start:raw.find("\n", m.end())]
            if "external assembly" in line:
                continue
            counts[word] += 1
            examples.setdefault(word, (f.relative_to(ROOT).as_posix(), line.strip()[:120]))
    print(f"{len(counts)} distinct, {sum(counts.values())} total")
    return 0 if not counts else 1
    for word, n in counts.most_common(40):
        print(f"{n:5d} {word:26s} {examples[word][0]:34s} {examples[word][1]}")


if __name__ == "__main__":
    raise SystemExit(main())
