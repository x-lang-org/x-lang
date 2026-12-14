"""//go:build 表达式 → X 的 `when platform is ...` 条件树。

Go 的 build 表达式语法（go/build/constraint）：
    expr   := or_expr
    or_expr := and_expr { '||' and_expr }
    and_expr := unary { '&&' unary }
    unary  := '!' unary | '(' expr ')' | tag

X 输出：when platform is windows and architecture is amd64
       when platform is linux or platform is darwin
       when not pure_go
"""

from __future__ import annotations

import re
from dataclasses import dataclass


@dataclass
class Tag:
    name: str


@dataclass
class Not:
    inner: object


@dataclass
class And:
    left: object
    right: object


@dataclass
class Or:
    left: object
    right: object


GOOS = {
    "windows", "linux", "darwin", "freebsd", "netbsd", "openbsd", "solaris",
    "illumos", "dragonfly", "aix", "plan9", "js", "wasip1", "android", "ios",
    "unix",
}
GOARCH = {
    "amd64", "arm64", "386", "arm", "riscv64", "loong64", "ppc64", "ppc64le",
    "s390x", "mips", "mipsle", "mips64", "mips64le", "wasm",
}

TOKEN = re.compile(r"\s*(\(|\)|&&|\|\||!|[A-Za-z0-9_.]+)")


class ParseError(ValueError):
    pass


def _tokenize(expr: str) -> list[str]:
    out, pos = [], 0
    while pos < len(expr):
        m = TOKEN.match(expr, pos)
        if not m:
            if expr[pos:].strip():
                raise ParseError(f"bad build expression near {expr[pos:]!r}")
            break
        out.append(m.group(1))
        pos = m.end()
    return out


class _P:
    def __init__(self, toks):
        self.toks = toks
        self.i = 0

    def peek(self):
        return self.toks[self.i] if self.i < len(self.toks) else None

    def take(self):
        tok = self.peek()
        self.i += 1
        return tok

    def parse(self):
        node = self.parse_or()
        if self.peek() is not None:
            raise ParseError(f"trailing tokens: {self.toks[self.i:]}")
        return node

    def parse_or(self):
        node = self.parse_and()
        while self.peek() == "||":
            self.take()
            node = Or(node, self.parse_and())
        return node

    def parse_and(self):
        node = self.parse_unary()
        while self.peek() == "&&":
            self.take()
            node = And(node, self.parse_unary())
        return node

    def parse_unary(self):
        tok = self.take()
        if tok == "!":
            return Not(self.parse_unary())
        if tok == "(":
            node = self.parse_or()
            if self.take() != ")":
                raise ParseError("missing ')'")
            return node
        if tok is None:
            raise ParseError("unexpected end")
        return Tag(tok)


def parse(expr: str):
    return _P(_tokenize(expr)).parse()


def to_x(node, negated: bool = False) -> str:
    """把条件树转成 X 的 when 条件文本。

    `and` / `or` 的优先级与 Go 不同（Go 里 `&&` 绑得更紧），所以只要子节点是
    另一种连接词，就加括号，保证 `A || B && C` 不会读成 `(A || B) && C`。
    """
    if isinstance(node, Tag):
        n = node.name
        if n in GOOS or n == "unix":
            return f"{'not ' if negated else ''}platform is {n}"
        if n in GOARCH:
            return f"{'not ' if negated else ''}architecture is {n}"
        return f"{'not ' if negated else ''}{n}"
    if isinstance(node, Not):
        return to_x(node.inner, not negated)
    if isinstance(node, And):
        if negated:            # !(a && b) == !a || !b
            return f"{_join(node, negated=True, op='or')}"
        return _join(node, negated=False, op="and")
    if isinstance(node, Or):
        if negated:            # !(a || b) == !a && !b
            return f"{_join(node, negated=True, op='and')}"
        return _join(node, negated=False, op="or")
    raise TypeError(node)


def _join(node, negated: bool, op: str) -> str:
    """用 op 连接左右子树，必要时给子表达式加括号。"""
    other = "or" if op == "and" else "and"
    parts = []
    for child in (node.left, node.right):
        text = to_x(child, negated)
        # 子节点是「另一种连接词」组成的复合表达式，或本节点取反后组合方式变了
        inner_kind = _kind(child, negated)
        if inner_kind is not None and inner_kind != op:
            text = f"({text})"
        parts.append(text)
    return f" {op} ".join(parts)


def _kind(node, negated: bool):
    """子表达式顶层用的是哪种连接词（取反会德摩根翻转）。"""
    if isinstance(node, (Tag, Not)) and not isinstance(node, Not):
        return None
    if isinstance(node, Not):
        return _kind(node.inner, not negated)
    if isinstance(node, And):
        return "or" if negated else "and"
    if isinstance(node, Or):
        return "and" if negated else "or"
    return None


def x_condition(expr: str) -> str | None:
    """build 表达式 → when 条件；'ignore' 返回 None。"""
    expr = expr.strip()
    if not expr or expr == "ignore":
        return None
    return to_x(parse(expr))
