"""Go 字符字面量 → X 字符字面量。

Go 与 X 的转义写法基本一致，只有 \\xNN / \\uNNNN 需要转成十进制码点。
"""

_ESCAPE_OUT = {
    "n": "\\n",
    "t": "\\t",
    "r": "\\r",
    "\\": "\\\\",
    "'": "\\'",
    '"': '\\"',
    "0": "\\0",
    "a": "\\a",
    "b": "\\b",
    "f": "\\f",
    "v": "\\v",
}


def convert(rune_literal: str) -> str:
    """输入含引号的 Go rune 字面量（如 'a'），返回 X 写法。"""
    inner = rune_literal[1:-1]
    if not inner.startswith("\\"):
        return rune_literal
    body = inner[1:]
    if body.startswith("x") and len(body) >= 3:
        return str(int(body[1:3], 16))
    if body.startswith("u") and len(body) >= 5:
        return str(int(body[1:5], 16))
    if body.startswith("U") and len(body) >= 9:
        return str(int(body[1:9], 16))
    esc = _ESCAPE_OUT.get(body[:1])
    if esc is None:
        return rune_literal
    return "'" + esc + "'"


_GO_SIMPLE = {
    "n": "\\n", "t": "\\t", "r": "\\r", "a": "\\a", "b": "\\b",
    "f": "\\f", "v": "\\v", "\\": "\\\\", '"': '\\"', "'": "\\'",
    "0": "\\0",
}


def _char(value: int) -> str:
    """码点 → X 字符串里的写法。

    `"` 和 `\\` 必须转义（否则引号提前闭合或吞掉下一字符）；其余可打印
    字符直接写，控制字符写成 `\\xNN` 保持可读。
    """
    if value == 0x22:
        return '\\"'
    if value == 0x5C:
        return "\\\\"
    if value == 0x0A:
        return "\\n"
    if value == 0x0D:
        return "\\r"
    if value == 0x09:
        return "\\t"
    if 0x20 <= value <= 0x7E or value > 0x7F:
        return chr(value)
    return f"\\x{value:02x}"


def convert_string(go_literal: str) -> str:
    """输入含引号的 Go 字符串字面量，返回 X 写法。

    `\\xNN` 是**字节**转义（不一定是合法 UTF-8），必须原样保留为 `\\xNN`；
    解码成字符会把一个字节变成两三个字节，破坏二进制常量。
    `\\uNNNN` / `\\UNNNNNNNN` 一定是合法码点，解码成实际字符。
    其余转义原样保留（`\\\\u` 是转义的斜杠加字母 u，不是 Unicode 转义）。
    """
    quote = go_literal[0]
    inner = go_literal[1:-1]
    if quote == "`":
        return '"' + inner.replace("\\", "\\\\").replace('"', '\\"') + '"'

    out: list[str] = []
    i = 0
    while i < len(inner):
        ch = inner[i]
        if ch != "\\" or i + 1 >= len(inner):
            out.append(ch)
            i += 1
            continue
        nxt = inner[i + 1]
        if nxt == "x" and _is_hex(inner[i + 2:i + 4], 2):
            value = int(inner[i + 2:i + 4], 16)
            # 可打印 ASCII 直接写字符；其余（含 >0x7E 的原始字节）保留 \xNN
            if 0x20 <= value <= 0x7E and value not in (0x22, 0x5C):
                out.append(chr(value))
            else:
                out.append(f"\\x{value:02x}")
            i += 4
            continue
        if nxt in "01234567":
            # Go 的八进制字节转义 \NNN：保留为 \xNN
            digits = inner[i + 1:i + 4]
            if len(digits) == 3 and all(d in "01234567" for d in digits):
                value = int(digits, 8)
                if value <= 0xFF:
                    out.append(f"\\x{value:02x}")
                    i += 4
                    continue
        if nxt == "u" and _is_hex(inner[i + 2:i + 6], 4):
            value = int(inner[i + 2:i + 6], 16)
            # `"` 是引号本身：直接写成字符会把字符串提前闭合
            out.append(_char(value))
            i += 6
            continue
        if nxt == "U" and _is_hex(inner[i + 2:i + 10], 8):
            value = int(inner[i + 2:i + 10], 16)
            out.append(_char(value))
            i += 10
            continue
        if nxt in _GO_SIMPLE:
            out.append(_GO_SIMPLE[nxt])
            i += 2
            continue
        out.append("\\")
        i += 1

    body = "".join(out)
    body = body.replace("\n", "\\n").replace("\t", "\\t").replace("\r", "\\r")
    return '"' + body + '"'


def _is_hex(s: str, n: int) -> bool:
    if len(s) != n:
        return False
    try:
        int(s, 16)
    except ValueError:
        return False
    return True
