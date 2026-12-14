"""Go AST → X 源码。

输入是 tree-sitter-go 的语法树，输出 X 文本。

设计约束（见计划 §3）：
  - 可读性第一，输出要像自然语言
  - 所有 Go 构造都必须有输出，不允许静默丢弃
  - 遇到需要 X 新语言特性的构造，直接按目标语法输出（编译器的事另说）

目标方言以 SPEC.md 与 docs/src/*.md 为准：
  - 记录/结构体   type Name = { field: T }
  - 方法          function Name::method(self: &Name, ...)
  - trait         trait Name { function m(self: &Self) -> T }
  - 模块          module std.a.b
  - 平台条件      when platform is windows { ... }
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass, field as dc_field

from tree_sitter import Node

from . import buildtags, generated, literals
from .naming import Namer, snake
from .types import PRIMITIVE, type_of

INDENT = "    "

# 诊断：记录所有走到「原样输出」兜底的节点类型（应为空）
FALLBACK: dict[str, int] = {}


def note_fallback(kind: str) -> None:
    FALLBACK[kind] = FALLBACK.get(kind, 0) + 1


def txt(node: Node | None, src: bytes) -> str:
    if node is None:
        return ""
    return src[node.start_byte:node.end_byte].decode("utf-8", "replace")


def field(node: Node, name: str) -> Node | None:
    return node.child_by_field_name(name)


def specs(node: Node, kind: str) -> list[Node]:
    """`var ( ... )` / `const ( ... )` 的条目；分组时外层还套了一层 `*_spec_list`。"""
    out: list[Node] = []
    for c in node.named_children:
        if c.type == kind:
            out.append(c)
        elif c.type == kind + "_list":
            out.extend(g for g in c.named_children if g.type == kind)
    return out


def named(node: Node | None) -> list[Node]:
    return list(node.named_children) if node is not None else []


@dataclass
class Writer:
    parts: list[str] = dc_field(default_factory=list)
    depth: int = 0

    def line(self, s: str = "") -> None:
        self.parts.append(INDENT * self.depth + s if s else "")

    def raw(self, s: str) -> None:
        """多行文本原样写入，自动缩进。"""
        for ln in s.splitlines():
            self.line(ln)

    def push(self) -> None:
        self.depth += 1

    def pop(self) -> None:
        self.depth = max(0, self.depth - 1)

    def text(self) -> str:
        return "\n".join(self.parts)


# ————————————————————————————— 全局符号表 —————————————————————————————

KIND_TYPE = "type"
KIND_FUNC = "func"
KIND_VAR = "var"
KIND_CONST = "const"
KIND_METHOD = "method"


@dataclass
class Symbols:
    """(包路径, Go 名字) → 符号种类。用于跨包重命名。"""

    kinds: dict[tuple[str, str], str] = dc_field(default_factory=dict)
    # (包路径, Go 类型名) → 方法名集合
    methods: dict[tuple[str, str], set[str]] = dc_field(default_factory=dict)
    # (包路径, Go 类型名) → 字段名（声明顺序）
    fields: dict[tuple[str, str], list[str]] = dc_field(default_factory=dict)
    # (包路径, Go 类型名) → 底层形状。决定零值怎么写：
    # record / interface / slice / map / channel / function / pointer /
    # array / string / bool / number / alias（别名，继续沿 underlying 找）
    shapes: dict[tuple[str, str], str] = dc_field(default_factory=dict)
    # (包路径, Go 类型名) → 底层类型的 Go 源码文本（别名解析用）
    underlying: dict[tuple[str, str], str] = dc_field(default_factory=dict)
    # Go 包名（package 子句）→ 包路径集合。别名类型 `type T = other.U` 的
    # 右侧写的是包名而不是路径，靠这张表找回路径。
    pkg_names: dict[str, set[str]] = dc_field(default_factory=dict)

    def kind(self, pkg: str, name: str) -> str | None:
        return self.kinds.get((pkg, name))

    def has_method(self, pkg: str, ty: str, name: str) -> bool:
        return name in self.methods.get((pkg, ty), ())

    def field_order(self, pkg: str, ty: str) -> list[str]:
        return self.fields.get((pkg, ty), [])

    def resolve_shape(self, pkg: str, name: str,
                      seen: set[tuple[str, str]] | None = None) -> str | None:
        """沿别名链找出底层形状；普通类型直接返回自己的形状。"""
        key = (pkg, name)
        seen = set() if seen is None else seen
        if key in seen:
            return None
        seen = seen | {key}
        shape = self.shapes.get(key)
        if shape is None:
            return None
        if shape != "alias":
            return shape
        raw = (self.underlying.get(key) or "").strip()
        raw = raw.strip("()").strip()
        m = re.fullmatch(r"([A-Za-z_]\w*)\.([A-Za-z_]\w*)", raw)
        if m is not None:
            qual, other = m.groups()
            for path in sorted(self.pkg_names.get(qual, ())):
                found = self.resolve_shape(path, other, seen)
                if found is not None:
                    return found
            return None
        if re.fullmatch(r"[A-Za-z_]\w*", raw):
            return self.resolve_shape(pkg, raw, seen)
        return None

    def add_file(self, pkg: str, tree, src: bytes) -> None:
        pkg_name = _package_name(tree, src)
        if pkg_name is not None:
            self.pkg_names.setdefault(pkg_name, set()).add(pkg)
        for n in tree.root_node.named_children:
            t = n.type
            if t == "function_declaration":
                self._add(pkg, field(n, "name"), src, KIND_FUNC)
            elif t == "method_declaration":
                ty = recv_type_name(n, src)
                nm = field(n, "name")
                if ty is not None and nm is not None:
                    self.methods.setdefault((pkg, ty), set()).add(txt(nm, src))
            elif t == "type_declaration":
                for spec in named(n):
                    if spec.type in ("type_spec", "type_alias"):
                        name_node = field(spec, "name")
                        self._add(pkg, name_node, src, KIND_TYPE)
                        ty_node = field(spec, "type")
                        if ty_node is not None and name_node is not None:
                            go_name = txt(name_node, src)
                            self.shapes[(pkg, go_name)] = _shape_of(ty_node, src)
                            self.underlying[(pkg, go_name)] = txt(ty_node, src)
                            if ty_node.type == "struct_type":
                                self._fields(pkg, go_name, ty_node, src)
            elif t == "const_declaration":
                for spec in specs(n, "const_spec"):
                    for c in spec.named_children:
                        if c.type == "identifier":
                            self.kinds[(pkg, txt(c, src))] = KIND_CONST
            elif t == "var_declaration":
                for spec in specs(n, "var_spec"):
                    for c in spec.named_children:
                        if c.type == "identifier":
                            self.kinds[(pkg, txt(c, src))] = KIND_VAR

    def _fields(self, pkg: str, ty: str, st: Node, src: bytes) -> None:
        body = st.named_children[0] if st.named_children else None
        out: list[str] = []
        blank = 0
        for f in named(body):
            if f.type != "field_declaration":
                continue
            names = [txt(c, src) for c in f.named_children if c.type == "field_identifier"]
            if not names:
                ty_node = field(f, "type")
                if ty_node is not None:
                    names = [txt(ty_node, src).lstrip("*").split(".")[-1]]
            for raw in names:
                if raw == "_":
                    # 空白字段不能重名（Go 允许同一记录里出现多个 `_`，X 的
                    # 记录字段必须有唯一名字）：按出现顺序编成 unused_1、unused_2。
                    blank += 1
                    out.append(f"unused_{blank}")
                else:
                    out.append(raw)
        self.fields[(pkg, ty)] = out

    def _add(self, pkg: str, node: Node | None, src: bytes, kind: str) -> None:
        if node is not None:
            self.kinds[(pkg, txt(node, src))] = kind


def _package_name(tree, src: bytes) -> str | None:
    for n in tree.root_node.named_children:
        if n.type == "package_clause":
            for c in n.named_children:
                if c.type == "package_identifier":
                    return txt(c, src)
    return None


_GO_NUMBERS = {
    "int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16",
    "uint32", "uint64", "uintptr", "byte", "rune", "float32", "float64",
    "complex64", "complex128",
}

_SHAPE_OF_NODE = {
    "struct_type": "record",
    "interface_type": "interface",
    "slice_type": "slice",
    "map_type": "map",
    "channel_type": "channel",
    "function_type": "function",
    "pointer_type": "pointer",
    "array_type": "array",
    "implicit_length_array_type": "array",
}


def _shape_of(ty_node: Node, src: bytes) -> str:
    """类型声明的底层形状；用于按 Go 零值语义选择 X 写法。"""
    t = ty_node.type
    if t in _SHAPE_OF_NODE:
        return _SHAPE_OF_NODE[t]
    if t == "parenthesized_type" and ty_node.named_children:
        return _shape_of(ty_node.named_children[0], src)
    if t in ("type_identifier", "identifier"):
        raw = txt(ty_node, src)
        if raw == "string":
            return "string"
        if raw == "bool":
            return "bool"
        if raw in _GO_NUMBERS:
            return "number"
        if raw in ("any", "error", "comparable"):
            return "interface"
        return "alias"
    if t in ("qualified_type", "generic_type"):
        return "alias"
    return "unknown"


def recv_type_name(method: Node, src: bytes) -> str | None:
    recv = field(method, "receiver")
    if recv is None:
        return None
    for p in recv.named_children:
        for c in p.named_children:
            if c.type == "type_identifier":
                return txt(c, src)
            if c.type == "pointer_type" and c.named_children:
                inner = c.named_children[0]
                if inner.type == "type_identifier":
                    return txt(inner, src)
            if c.type == "generic_type" and c.named_children:
                first = c.named_children[0]
                if first.type == "type_identifier":
                    return txt(first, src)
    return None


def collect_symbols(go_src, packages, parse) -> Symbols:
    """扫一遍所有包，记录顶层声明与方法集。"""
    sym = Symbols()
    for pkg in packages:
        d = go_src / pkg
        if not d.is_dir():
            # 外部依赖在 vendor 下
            d = go_src / "vendor" / pkg
        if not d.is_dir():
            continue
        for f in sorted(d.glob("*.go")):
            if f.name.endswith("_test.go"):
                continue
            try:
                src = f.read_bytes()
                tree = parse(src)
            except Exception:
                continue
            sym.add_file(pkg, tree, src)
    return sym


# ————————————————————————————— 条件编译 —————————————————————————————

GOOS = [
    "aix", "android", "darwin", "dragonfly", "freebsd", "illumos", "ios", "js",
    "linux", "netbsd", "openbsd", "plan9", "solaris", "wasip1", "windows",
]
GOARCH = [
    "386", "amd64", "arm", "arm64", "loong64", "mips", "mips64", "mips64le",
    "mipsle", "ppc64", "ppc64le", "riscv64", "s390x", "wasm",
]


def filename_condition(filename: str) -> str | None:
    """从 `_windows_amd64.go` 这类后缀推出平台条件。"""
    stem = filename
    for suffix in (".go", ".s", ".S"):
        if stem.endswith(suffix):
            stem = stem[: -len(suffix)]
            break
    parts = stem.split("_")
    goos = next((p for p in reversed(parts) if p in GOOS), None)
    goarch = next((p for p in reversed(parts) if p in GOARCH), None)
    terms = []
    if goos:
        terms.append(f"platform is {goos}")
    if goarch:
        terms.append(f"architecture is {goarch}")
    return " and ".join(terms) if terms else None


def file_condition(src: bytes, filename: str) -> str | None:
    raw = src.decode("utf-8", "replace")
    m = re.search(r"^//go:build\s+(.+)$", raw, re.M)
    if m:
        try:
            return buildtags.x_condition(m.group(1))
        except Exception:
            pass
    return filename_condition(filename)


# ————————————————————————————— 主翻译器 —————————————————————————————

# 跨包引用用的命名表缓存：包路径 → (all_paths 列表, 已预占的 Namer)。
# 每次引用一个包都重新 preseed 会遍历整张符号表，2900 个源文件下不可接受。
_SHARED_NAMERS: dict[str, tuple[list[str], Namer]] = {}


class GoToX:
    def __init__(self, pkg_path: str, src: bytes, filename: str, namer: Namer,
                 imports: dict[str, str], symbols: Symbols, all_paths: list[str],
                 dot_imports: set[str] | None = None):
        self.pkg_path = pkg_path
        self.src = src
        self.filename = filename
        self.namer = namer
        self.imports = imports
        self.symbols = symbols
        self.all_paths = all_paths
        # Go 的 `. "pkg"` 点导入：包内符号在本文件里裸用，需要回指到所属模块
        self.dot_imports = dot_imports or set()
        self.taken = {n for (p, n) in symbols.kinds if p == pkg_path}
        self.locals: set[str] = set()
        # 当前函数的局部变量映射：Go 名 → X 名。`val` 与 `value` 在同一个
        # 函数里并存时（Go 允许），改名后都会落到 `value`，必须按函数去重。
        self.local_map: dict[str, str] = {}
        self.local_out: set[str] = set()
        self.uses_unsafe = False
        self.used_imports: set[str] = set()
        self.named_results: list[tuple[str | None, str, Node | None]] = []
        self.receiver: str | None = None
        self.receiver_fields: set[str] = set()
        self.receiver_type: str | None = None
        # 正在翻译的是测试文件：包级符号来自被测包（而不是当前这个测试包）。
        # "internal"：包内测试，和被测包同模块，裸名直接可用；
        # "external"：外部测试，独立模块，必须写成 `被测包::名字`。
        self.test_mode: bool | str = False
        # 本测试模块自己定义的顶层名字 → 种类。测试文件里的包级声明不属于
        # 生产包的符号表，但同一个模块里必须能裸名解析到它们。
        self.own_kinds: dict[str, str] = {}
        self.own_names: set[str] = set()
        # 被测包「包内测试」文件里的顶层声明。Go 的外部测试包（package
        # foo_test）可以引用 export_test.go 导出的仅测试符号（如 runtime 的
        # ListHeadManual），这些名字不在生产符号表里，但确实存在于被测模块中。
        self.pkg_test_kinds: dict[str, str] = {}
        # 包内测试里需要让外部测试模块引用的名字（export_test.go 的用途）。
        # 只有这些声明加 `export`，测试入口和其它助手仍保持模块内可见。
        self.test_export_names: set[str] = set()

    # ————————————————————————— 名称解析 —————————————————————————

    def qual(self, pkg_path: str, name: str, namer: Namer) -> str:
        """跨包引用：`模块::名字`，名字按符号种类重写。"""
        if name in PRIMITIVE:
            return PRIMITIVE[name]
        kind = self.symbols.kind(pkg_path, name)
        if kind is None and pkg_path == self.pkg_path:
            # 包内测试（export_test.go）导出的仅测试符号，外部测试包会引用
            kind = self.pkg_test_kinds.get(name)
        if kind == KIND_TYPE:
            local = namer.type_name(name)
        elif kind == KIND_CONST:
            local = namer.const_name(name)
        elif kind == KIND_VAR:
            local = namer.var_name(name)
        else:
            local = namer.func_name(name)
        # 路径里有点号段（`crypto/internal/entropy/v1.0.0`）时别名是 `v1_0_0`，
        # 源码里直接写完整模块路径 `std.crypto.internal.entropy.v1.0.0::X`
        base = namer.alias
        if "." in pkg_path.rsplit("/", 1)[-1]:
            base = "std." + pkg_path.replace("/", ".")
        return f"{base}::{local}"

    def _note_type_import(self, node: Node) -> None:
        """类型里引用到的包记入 import 列表。"""
        pk = field(node, "package")
        if pk is not None:
            path = self.resolve_pkg(txt(pk, self.src))
            if path is not None:
                self.used_imports.add(path)

    def resolve_pkg(self, alias: str) -> str | None:
        if alias in self.imports:
            return self.imports[alias]
        return None

    def ident(self, node: Node) -> str:
        name = txt(node, self.src)
        if name == self.receiver:
            return "this"
        if name in self.locals:
            return self.local_name(name)
        if name in self.receiver_fields:
            return f"this.{self.namer.field_name(name, self.receiver_type)}"
        if name == "_":
            return "_"
        if name in ("nil",):
            return "None"
        if name in ("true", "false"):
            return name
        if name == "iota":
            return "iota"
        if name in self.locals:
            return self.local_name(name)
        own = self.own_kinds.get(name)
        if own is not None:
            if own == KIND_TYPE:
                return self.namer.type_name(name)
            if own == KIND_CONST:
                return self.namer.const_name(name)
            if own == KIND_VAR:
                return self.namer.var_name(name)
            return self.namer.func_name(name)
        # 被测包包内测试导出的仅测试符号（export_test.go）
        if self.test_mode == "external" and name in self.pkg_test_kinds \
                and name not in self.own_names:
            self.used_imports.add(self.pkg_path)
            return self.qual(self.pkg_path, name, self.namer)
        kind = self.symbols.kind(self.pkg_path, name)
        if kind is not None:
            if self.test_mode == "external" and name not in self.own_names:
                # 外部测试模块里没有被测包的声明，必须写成 `被测包::名字`
                self.used_imports.add(self.pkg_path)
                return self.qual(self.pkg_path, name, self.namer)
            if kind == KIND_TYPE:
                return self.namer.type_name(name)
            if kind == KIND_CONST:
                return self.namer.const_name(name)
            if kind == KIND_VAR:
                return self.namer.var_name(name)
            if kind == KIND_FUNC:
                return self.namer.func_name(name)
        # 点导入：裸名属于某个被 `.` 导入的包，写成 `模块::名字`
        for path in sorted(self.dot_imports):
            k = self.symbols.kind(path, name)
            if k is not None:
                self.used_imports.add(path)
                return self.qual(path, name, self._namer_for_ref(path))
        # cmd/dist 在构建期生成的常量（源码里没有声明，见 generated.py）
        if (self.pkg_path, name) in generated.GENERATED:
            return self.namer.const_name(name)
        return name

    def local_name(self, raw: str) -> str:
        """当前函数里的 Go 局部名 → X 名；同一个函数内保证唯一。"""
        if raw in self.local_map:
            return self.local_map[raw]
        n = self.namer.local_name(raw, self.taken)
        while n in self.local_out:
            n += "_"
        self.local_map[raw] = n
        self.local_out.add(n)
        return n

    def reset_locals(self) -> None:
        self.local_map = {}
        self.local_out = set()

    def namer_for(self, pkg_path: str) -> Namer:
        """另一个包的命名上下文（跨包引用 `module::name` 用）。

        必须和该包自己翻译时用的命名表完全一致：只用裸 Namer 会漏掉
        「导出优先、撞名加后缀」的预占，`math/big` 里同时有 `Float` 和
        `FloatValue` 时两边的拼法就会分叉。预占一次后按包缓存。
        """
        cached = _SHARED_NAMERS.get(pkg_path)
        if cached is None or cached[0] is not self.all_paths:
            namer = Namer(pkg_path, self.all_paths)
            namer.preseed(self.symbols, pkg_path)
            cached = (self.all_paths, namer)
            _SHARED_NAMERS[pkg_path] = cached
        return cached[1]

    def _namer_for_ref(self, pkg_path: str) -> Namer:
        """引用某包符号时该用哪张命名表。

        外部测试模块引用被测包（包括它包内测试里的仅测试符号）时，必须用
        本次测试翻译的命名表 —— 它预占了这些仅测试名字，拼法才和被测包
        文件里一致。
        """
        if self.test_mode == "external" and pkg_path == self.pkg_path:
            return self.namer
        return self.namer_for(pkg_path)

    # ————————————————————————— 类型 —————————————————————————

    def ty(self, node: Node | None) -> str:
        if node is None:
            return "unit"
        return self.type_text(node)

    def type_text(self, node: Node) -> str:
        t = node.type
        s = self.src

        if t in ("type_identifier", "identifier"):
            name = txt(node, s)
            if name in PRIMITIVE:
                return PRIMITIVE[name]
            return self._type_ref(name)[0]

        if t == "qualified_type":
            pkgn = txt(field(node, "package"), s)
            name = txt(field(node, "name"), s)
            path = self.resolve_pkg(pkgn) or pkgn
            if path == "unsafe":
                # unsafe.Pointer → *mutable unit；其余 unsafe 类型原样
                if name == "Pointer":
                    self.uses_unsafe = True
                    return "`*mutable unit`"
                return name
            if self.resolve_pkg(pkgn) is not None:
                self._note_type_import(node)
            if name in PRIMITIVE:
                return PRIMITIVE[name]
            return self.qual(path, name, self._namer_for_ref(path))

        if t == "pointer_type":
            inner = field(node, "type") or (node.named_children[0] if node.named_children else None)
            if inner is None:
                return "`*mutable unit`"
            raw = txt(inner, s)
            if raw in ("unsafe.Pointer", "Pointer"):
                self.uses_unsafe = True
                return "`*mutable unit`"
            inner_text = self.type_text(inner)
            # 指向接口/匿名结构/另一个指针的指针要加括号：`&(implement M)`，不是 `&implement M`；
            # `*(*T)(x)` 这种双重指针直接写 `&T`，避免 `&&T`
            if inner_text.startswith("&"):
                return inner_text
            if self._needs_paren(inner_text):
                return f"&({inner_text})"
            return "&" + inner_text

        if t == "array_type":
            elem = field(node, "element")
            length = field(node, "length")
            elem_x = self.type_text(elem)
            if length is None:
                return f"[{elem_x}]"
            return f"[{elem_x}; {self._length(length)}]"

        if t == "implicit_length_array_type":
            return f"[{self.type_text(field(node, 'element'))}]"

        if t == "slice_type":
            return f"[{self.type_text(field(node, 'element'))}]"

        if t == "map_type":
            k = self.type_text(field(node, "key"))
            v = self.type_text(field(node, "value"))
            return f"{{{k}: {v}}}"

        if t == "channel_type":
            inner = field(node, "value") or node.named_children[-1]
            return f"channel {self.type_text(inner)}"

        if t == "function_type":
            params = field(node, "parameters")
            result = field(node, "result")
            ps = ", ".join(self.type_text(p) for p in self._type_params(params))
            ret = self.result_type(result) if result is not None else "unit"
            return f"({ps}) -> {ret}"

        if t == "generic_type":
            base = self.type_text(field(node, "type") or node.named_children[0])
            args = []
            for a in node.named_children[1:]:
                if a.type == "type_arguments":
                    args.extend(self.type_text(x) for x in a.named_children)
                else:
                    args.append(self.type_text(a))
            return f"{base}<{', '.join(args)}>"

        if t == "type_instantiation_expression":
            # `x[i][j]` 这种索引链会被 tree-sitter 误标成泛型实例化
            # （形如 `pkg.name[expr]`）。真正的实例化参数是类型，不是取值。
            if self._is_index_chain(node):
                return self._index_text(node)
            return self.type_text(node.named_children[0]) + "".join(
                "<" + ", ".join(self.type_text(a) for a in c.named_children) + ">"
                for c in node.named_children[1:]
                if c.type == "type_arguments"
            )

        if t == "parenthesized_type":
            return self.type_text(node.named_children[0])
        if t == "negated_type":
            return self.type_text(node.named_children[-1])

        if t == "interface_type":
            elems = [c for c in node.named_children
                     if c.type in ("method_elem", "method_spec", "type_elem")]
            if not elems:
                return "any"          # Go 的 interface{}：任意类型
            return "implement " + " + ".join(self._elem_name(e) for e in elems)

        if t == "type_elem":
            inner = node.named_children[0] if node.named_children else None
            if inner is not None and inner.type == "qualified_type":
                pkg_n = field(inner, "package")
                if pkg_n is not None:
                    path = self.resolve_pkg(txt(pkg_n, self.src))
                    if path is not None:
                        self.used_imports.add(path)
            return self.type_text(inner) if inner is not None else "any"

        if t == "struct_type":
            # 匿名结构体在类型位置直接展开成匿名记录类型：{ name: string, ... }
            body = node.named_children[0] if node.named_children else None
            fields = [f for f in named(body)
                      if f.type in ("field_declaration", "comment")]
            if not fields:
                # 空结构体是「无字段的记录」，不是单元类型 `()`：`[1]struct{}`
                # 必须是 `[{ }; 1]`，写成 `[(); 1]` 会读成「unit 的数组」。
                return "{ }"
            if len(fields) == 1 and not [c for c in fields[0].named_children
                                         if c.type == "field_identifier"]:
                inner = field(fields[0], "type")
                return self.type_text(inner) if inner is not None else "any"
            # 匿名结构体在字段/参数/局部变量位置没有名字可引用，就地展开成
            # 匿名记录类型 `{ name: string, ... }`，读起来就是「一个带这些字段的记录」。
            # 字面量处的字段名要和这里一致（同一个 owner 走同一张命名表）。
            return self._inline_record(node)

        if t == "type_parameter_declaration":
            return self.type_text(node.named_children[-1])

        if t in ("type_arguments", "type_parameter_list"):
            return ", ".join(self.type_text(c) for c in node.named_children)

        if t == "selector_expression":
            # 包类型出现在类型位置：`(*time.Duration)(d)` 里的 `time.Duration`
            # 被 tree-sitter 标成 selector_expression（不是 qualified_type），
            # 必须和普通类型引用一样写成 `time::Duration`。cgo 的 `C.xxx`
            # 保持点号，那是 C 的名字，不是 X 模块。
            base = field(node, "operand") or node.named_children[0]
            sel = txt(field(node, "field") or node.named_children[-1], s)
            if base.type == "identifier":
                alias = txt(base, s)
                path = self.resolve_pkg(alias)
                if path is not None and path != "C" and alias not in self.locals:
                    self.used_imports.add(path)
                    kind = self.symbols.kind(path, sel)
                    if kind is None and path == self.pkg_path:
                        kind = self.pkg_test_kinds.get(sel)
                    if kind == KIND_TYPE:
                        return self.qual(path, sel, self._namer_for_ref(path))
            return f"{txt(base, s)}.{sel}"

        if t == "ERROR":
            # tree-sitter 把 `Type32(3)`、`secretType(value)` 这类「带实参的类型」
            # 标成 ERROR（Go 里只有转换，没有构造调用）。这里按转换处理：
            # 名字部分 → 子类型，括号部分 → 实参。
            kids = [c for c in node.named_children if c.type != "comment"]
            base_node = self._type_head(kids[0]) if kids else None
            if base_node is None:
                return txt(node, s)
            base = self.type_text(base_node)
            if len(kids) == 2 and kids[1].type == "parenthesized_type":
                args = ", ".join(self.type_text(c) for c in named(kids[1]))
                return f"({args} as {base})"
            return base

        note_fallback("type:" + t)
        return txt(node, s)

    def _type_ref(self, name: str) -> tuple[str, str]:
        """裸类型名 → (X 引用文本, 声明所在包路径)。

        外部测试模块里没有被测包的声明，类型必须写成 `被测包::类型`；
        点导入的类型也要回指到真正声明它的模块。
        """
        if self.own_kinds.get(name) == KIND_TYPE:
            return self.namer.type_name(name), self.pkg_path
        if self.symbols.kind(self.pkg_path, name) is None:
            if self.test_mode == "external" and \
                    self.pkg_test_kinds.get(name) == KIND_TYPE:
                # export_test.go 里的仅测试类型，外部测试包用 `被测包::类型`
                self.used_imports.add(self.pkg_path)
                return self.qual(self.pkg_path, name, self.namer), self.pkg_path
            for path in sorted(self.dot_imports):
                if self.symbols.kind(path, name) is not None:
                    self.used_imports.add(path)
                    return self.qual(path, name, self._namer_for_ref(path)), path
        elif self.test_mode == "external" and name not in self.own_names:
            self.used_imports.add(self.pkg_path)
            return self.qual(self.pkg_path, name, self.namer), self.pkg_path
        return self.namer.type_name(name), self.pkg_path

    def _type_head(self, node: Node) -> Node | None:
        """ERROR 节点里真正的类型部分（`secretType` 那一段）。"""
        if node.type == "ERROR":
            kids = [c for c in node.named_children if c.type != "comment"]
            return self._type_head(kids[0]) if len(kids) == 1 else None
        return node

    def _is_index_chain(self, node: Node) -> bool:
        """`x[i]` / `x.f[i]` 被 tree-sitter 误标成泛型实例化时返回 True。

        Go 的泛型实例化只出现在类型上（`Name[T]`、`pkg.Name[T]`）；
        下标表达式出现在变量上。所以看名字的种类即可区分：
        变量 → 下标，类型/包 → 实例化。
        """
        if len(node.named_children) < 2:
            return False
        base = node.named_children[0]
        kind = self._head_kind(base)
        return kind == KIND_VAR or kind == "local"

    def _head_kind(self, node: Node) -> str | None:
        """泛型/限定节点的名字部分是什么：局部变量、包级变量、类型，还是包。"""
        if node.type in ("identifier", "type_identifier"):
            name = txt(node, self.src)
            if name in self.locals or name == self.receiver:
                return "local"
            own = self.own_kinds.get(name)
            if own is not None:
                return own
            return self.symbols.kind(self.pkg_path, name)
        if node.type in ("qualified_type", "selector_expression"):
            pk = field(node, "package") or field(node, "operand")
            nm = field(node, "name") or field(node, "field")
            if pk is not None and nm is not None:
                if pk.type == "package_identifier" or self.resolve_pkg(txt(pk, self.src)):
                    path = self.resolve_pkg(txt(pk, self.src))
                    if path is not None:
                        return self.symbols.kind(path, txt(nm, self.src))
                # 局部变量访问（`rc.rows`）
                return "local"
        if node.type == "generic_type" and node.named_children:
            return self._head_kind(node.named_children[0])
        return None

    def _expr_of_type_node(self, node: Node) -> str:
        """把出现在表达式位置的「被误标成类型」的节点还原成表达式。"""
        if node.type == "type_elem" and node.named_children:
            return self._expr_of_type_node(node.named_children[0])
        if node.type == "type_arguments":
            inner = [self._expr_of_type_node(c) for c in node.named_children]
            return "[" + ", ".join(inner) + "]"
        if node.type == "generic_type":
            kids = [c for c in node.named_children if c.type != "comment"]
            if not kids:
                return txt(node, self.src)
            out = self._expr_of_type_node(kids[0])
            for c in kids[1:]:
                out += self._expr_of_type_node(c)
            return out
        if node.type == "type_instantiation_expression":
            return self._index_text(node)
        if node.type == "qualified_type":
            pk = field(node, "package")
            nm = field(node, "name")
            if pk is None or nm is None:
                kids = [c for c in node.named_children if c.type != "comment"]
                if len(kids) == 2:
                    pk, nm = kids
            if pk is not None and nm is not None:
                path = self.resolve_pkg(txt(pk, self.src))                     if pk.type == "package_identifier" else None
                if path is not None:
                    self.used_imports.add(path)
                    return self.qual(path, txt(nm, self.src), self._namer_for_ref(path))
                return f"{self.expr(pk)}.{self.member_quiet(txt(nm, self.src))}"
        if node.type in ("type_identifier", "identifier"):
            return self.ident(node)
        return self.expr(node)

    def _index_text(self, node: Node) -> str:
        """`x[i]` / `x.f[i][j]` 被误标成泛型实例化时的表达式写法。"""
        kids = [c for c in node.named_children if c.type != "comment"]
        if not kids:
            return txt(node, self.src)
        out = self._expr_of_type_node(kids[0])
        for c in kids[1:]:
            if c.type == "type_arguments":
                out += "[" + ", ".join(self._expr_of_type_node(x)
                                       for x in c.named_children) + "]"
            else:
                out += "[" + self._expr_of_type_node(c) + "]"
        return out

    def _elem_name(self, node: Node) -> str:
        if node.type == "type_elem":
            return self.type_text(node.named_children[0]) if node.named_children else "any"
        nm = field(node, "name")
        return self.namer.type_name(txt(nm, self.src)) if nm is not None else "any"

    def _inline_record(self, node: Node) -> str:
        """匿名结构体 → 匿名记录类型 `{ field: T, ... }`。"""
        body = node.named_children[0] if node.named_children else None
        parts: list[str] = []
        owner = self.receiver_type
        blank = 0
        for f in named(body):
            if f.type != "field_declaration":
                continue
            ty_node = field(f, "type")
            if ty_node is None and f.named_children:
                ty_node = f.named_children[-1]
            ty = self.type_text(ty_node) if ty_node is not None else "any"
            names = [c for c in f.named_children if c.type == "field_identifier"]
            if not names:
                fname = self.namer.field_name(
                    txt(ty_node, self.src).lstrip("*").split(".")[-1], owner)
                parts.append(f"{fname}: {ty}")
                continue
            for n in names:
                raw = txt(n, self.src)
                if raw == "_":
                    blank += 1
                    fname = f"unused_{blank}"
                else:
                    fname = self.namer.field_name(raw, owner)
                parts.append(f"{fname}: {ty}")
        return "{ " + ", ".join(parts) + " }" if parts else "{ }"

    def _type_params(self, params: Node | None) -> list[Node]:
        """函数类型 / 接口方法的形参类型，每个名字一项。

        Go 允许 `func(a, b int)`：一个 parameter_declaration 带多个名字。
        这里按名字个数展开，否则 `(a, b int)` 会塌缩成一个参数。
        """
        if params is None:
            return []
        out = []
        for p in params.named_children:
            if p.type not in ("parameter_declaration", "variadic_parameter_declaration"):
                continue
            ty = field(p, "type") or (p.named_children[-1] if p.named_children else None)
            if ty is None:
                continue
            names = [c for c in p.named_children
                     if c.type == "identifier" and c is not ty]
            if not names:
                # 无名字的形参：本身就是一个类型，只占一项
                out.append(ty)
                continue
            out.extend([ty] * len(names))
        return out

    @staticmethod
    def _result_paren(text: str) -> str:
        """返回类型本身是函数类型时加括号：`-> (() -> boolean)`。

        不写括号时 `-> () -> boolean` 容易被读成「先返回 unit，再返回 boolean」；
        括号让函数类型的边界一眼可见。
        """
        return f"({text})" if "->" in text else text

    def result_type(self, result: Node) -> str:
        if result.type == "parameter_list":
            types = []
            for p in result.named_children:
                if p.type == "parameter_declaration":
                    ty = field(p, "type") or (p.named_children[-1] if p.named_children else None)
                    if ty is not None:
                        types.append(self.type_text(ty))
            if not types:
                return "unit"
            if len(types) == 1:
                return self._result_paren(types[0])
            return "(" + ", ".join(self._result_paren(t) for t in types) + ")"
        return self._result_paren(self.type_text(result))

    # ————————————————————————— 表达式 —————————————————————————

    def expr(self, node: Node | None) -> str:
        if node is None:
            return "()"
        t = node.type
        s = self.src

        if t == "identifier":
            return self.ident(node)
        if t == "blank_identifier":
            return "_"
        if t == "package_identifier":
            return txt(node, s)
        if t == "field_identifier":
            return txt(node, s)
        if t == "label_name":
            return txt(node, s)
        if t == "nil":
            return "None"
        if t in ("true", "false"):
            return t
        if t == "iota":
            return "iota"
        if t == "send_statement":
            ch = field(node, "channel") or node.named_children[0]
            val = field(node, "value") or node.named_children[-1]
            return f"{self.expr(ch)}.send({self.expr(val)})"

        if t == "int_literal":
            return self._int_literal(txt(node, s))
        if t == "float_literal":
            return txt(node, s).replace("_", "")
        if t == "imaginary_literal":
            return txt(node, s)
        if t == "rune_literal":
            return literals.convert(txt(node, s))
        if t in ("interpreted_string_literal", "raw_string_literal"):
            return self._string_node(node)

        if t == "parenthesized_expression":
            return "(" + self.expr(node.named_children[0]) + ")"

        if t == "unary_expression":
            return self._unary(node)
        if t == "binary_expression":
            return self._binary(node)
        if t == "selector_expression":
            return self._selector(node)
        if t == "call_expression":
            return self._call(node)
        if t == "type_conversion_expression":
            return self._conversion(node)
        if t == "index_expression":
            return f"{self.expr(node.named_children[0])}[{self.expr(node.named_children[1])}]"
        if t == "slice_expression":
            return self._slice(node)
        if t == "type_assertion_expression":
            return f"{self.expr(node.named_children[0])} as {self.ty(node.named_children[1])}"
        if t == "composite_literal":
            return self._composite(node)
        if t == "func_literal":
            return self._func_literal(node)
        if t == "variadic_argument":
            return self.expr(node.named_children[-1])
        if t == "spread_argument":
            return self.expr(node.named_children[-1])
        if t == "type_instantiation_expression":
            if self._is_index_chain(node):
                return self._index_text(node)
            return self.type_text(node)
        if t == "generic_type":
            return self.type_text(node)
        if t == "pointer_type":
            return self.ty(node)
        if t == "type_identifier":
            return self.namer.type_name(txt(node, s))
        if t == "concatenated_string":
            return " + ".join(self.expr(c) for c in node.named_children)
        if t == "expression_list":
            return ", ".join(self.expr(c) for c in node.named_children)
        if t == "keyed_element":
            return self.expr(node.named_children[-1])
        if t == "literal_element":
            kids = [c for c in node.named_children if c.type != "comment"]
            if not kids:
                return "{}"          # 空复合字面量 {}
            return self.expr(kids[-1])
        if t == "literal_value":
            kids = [c for c in node.named_children if c.type != "comment"]
            if not kids:
                return "{}"          # 空复合字面量
            return ", ".join(self.expr(c) for c in kids)
        if t == "statement_list":
            return "; ".join(self.expr(c) for c in node.named_children)
        if t == "comment":
            return ""
        if t == "dot":
            return "."
        if t == "ERROR":
            return ""

        # 兜底：原样输出，并记一笔以便审计
        note_fallback(t)
        return txt(node, s)

    def _int_literal(self, s: str) -> str:
        text = s.replace("_", "")
        # Go 的 `0666` 是八进制；X 的八进制必须写 `0o666`（SPEC §1.5），
        # 照抄 `0666` 会被读成十进制 666，语义完全不同。
        if re.fullmatch(r"0[0-7]+", text):
            return "0o" + text[1:]
        return text

    def _string_node(self, node: Node) -> str:
        raw = txt(node, self.src)
        if node.type == "raw_string_literal":
            body = raw[1:-1]
            return json.dumps(body, ensure_ascii=False)
        # interpreted：可能带 \x / \u，转成 X 支持的写法
        return literals.convert_string(raw)

    def _unary(self, node: Node) -> str:
        op = ""
        for c in node.children:
            if not c.is_named:
                op = txt(c, self.src)
                break
        operand = self.expr(node.named_children[-1]) if node.named_children else ""
        if op == "&":
            # `&new(T).v` 的 new 已经翻成 `&T { }`：操作数带前缀 & 时必须加括号，
            # 否则会写出 `&&T { }.v`——既难读又改变结合方式。选择器/索引连锁
            # 也一样（`(&T { }).v` 再取址要写成 `&((&T { }).v)`）。
            if operand.startswith("&") or operand.startswith("(&"):
                return f"&({operand})"
            return f"&{operand}"
        if op == "*":
            self.uses_unsafe = True
            # *(*T)(p)：解引用一个指针转换，直接就是 `p as T`；
            # *(*T{...}) 同理，避免 `unsafe { *(&T{...}) }` 这种绕圈写法
            target = node.named_children[-1] if node.named_children else None
            conv = target
            while conv is not None and conv.type == "parenthesized_expression" \
                    and conv.named_children:
                conv = conv.named_children[0]
            if conv is not None and conv.type == "call_expression":
                fn = field(conv, "function")
                inner = fn
                while inner is not None and inner.type == "parenthesized_expression" \
                        and inner.named_children:
                    inner = inner.named_children[0]
                if inner is not None and (inner.type in ("type_identifier", "qualified_type")
                                          or (inner.type == "unary_expression"
                                              and txt(inner, self.src).startswith("*"))) \
                        and conv is target:
                    args = [a for a in named(field(conv, "arguments"))
                            if a.type != "comment"]
                    if len(args) == 1:
                        # *(*T)(p)：先把 p 看成 &T，再解引用，写成 `unsafe { *(p as &T) }`
                        if inner.type == "unary_expression":
                            inner = inner.named_children[-1]
                            while inner.type == "unary_expression" \
                                    and txt(inner, self.src).startswith("*"):
                                inner = inner.named_children[-1]
                        ty = self.type_text(inner)
                        return f"unsafe {{ *({self.expr(args[0])} as &{ty}) }}"
            return f"unsafe {{ *{operand} }}"
        if op == "^":
            return f"~{operand}"
        if op == "<-":
            return f"{operand}.receive()"
        if op == "!":
            return f"not {operand}"
        return f"{op}{operand}"

    _BIN = {
        "&&": "and", "||": "or", "==": "==", "!=": "!=",
        "<": "<", "<=": "<=", ">": ">", ">=": ">=", "+": "+", "-": "-",
        "*": "*", "/": "/", "%": "%", "&": "&", "|": "|", "^": "^",
        "<<": "<<", ">>": ">>",
    }

    def _binary(self, node: Node) -> str:
        raw_op = "+"
        for c in node.children:
            if not c.is_named:
                raw = txt(c, self.src)
                if raw in self._BIN or raw == "&^":
                    raw_op = raw
                    break
        left = self.expr(field(node, "left") or node.named_children[0])
        right = self.expr(field(node, "right") or node.named_children[-1])
        if raw_op == "&^":
            # Go 的 `a &^ b` 是「a 与 b 的反」（逐位与非）：写成 `a & ~b`。
            # 不能写成 `a and not b`——那是逻辑运算，对整数不成立。
            return f"{left} & ~{right}"
        return f"{left} {self._BIN[raw_op]} {right}"

    def _selector(self, node: Node) -> str:
        base_node = field(node, "operand") or node.named_children[0]
        sel_node = field(node, "field") or node.named_children[-1]
        sel = txt(sel_node, self.src)

        if base_node.type == "identifier":
            base_name = txt(base_node, self.src)
            path = self.resolve_pkg(base_name)
            if path is not None and base_name not in self.locals:
                if path == "unsafe":
                    return _UNSAFE_SELECTOR.get(sel, self.qual(path, sel, self._namer_for_ref(path)))
                self.used_imports.add(path)
                return self.qual(path, sel, self._namer_for_ref(path))

        base = self.expr(base_node)
        # `&T { }` / `&T { }.f`：取址表达式作前缀时必须加括号，`&T { }.v`
        # 会被读成 `&(T { }.v)`，语义不对。
        if base.startswith("&"):
            base = f"({base})"
        return f"{base}.{self._member(sel)}"

    def _label(self, go_name: str) -> str:
        """标签名与局部变量同一套拼法：小写加下划线。"""
        return snake(go_name)

    def member_quiet(self, go_name: str) -> str:
        """表达式位置上的字段名：只查已登记拼法，不为未知名字占位。

        表达式里的 `rc.posRow` 在类型位置叫 `posRow`，字面量字段却写成
        `pos_row`；两者不是同一个命名空间，这里按 `snake` 直译。
        """
        found = self.namer.lookup("field", go_name)
        if found is not None:
            return found
        found = self.namer.lookup("method", go_name)
        if found is not None:
            return found
        return snake(go_name)

    def _member(self, go_name: str, call: bool = False) -> str:
        """使用点解析成员名：优先统一拼法，其次按调用/取值区分字段与方法。"""
        first = "method" if call else "field"
        for kind in (first, "field" if call else "method"):
            found = self.namer.lookup(kind, go_name)
            if found is not None:
                return found
        return self.namer.name_of(first, go_name)

    def _slice(self, node: Node) -> str:
        base = self.expr(field(node, "operand") or node.named_children[0])
        lo = self.expr(field(node, "start")) if field(node, "start") is not None else ""
        hi = self.expr(field(node, "end")) if field(node, "end") is not None else ""
        cap = self.expr(field(node, "capacity")) if field(node, "capacity") is not None else None
        if cap is not None:
            return f"{base}[{lo}..{hi}; {cap}]"
        return f"{base}[{lo}..{hi}]"

    def _composite(self, node: Node) -> str:
        ty_node = node.named_children[0]
        body = node.named_children[1] if len(node.named_children) > 1 else None
        return self._literal(ty_node, body)

    def _lit_element(self, el: Node, elem_ty: Node | None) -> str:
        """复合字面量里的一个元素；省略类型的 `{...}` 补上元素类型。"""
        target = elem_ty
        if target is not None and target.type == "pointer_type":
            target = field(target, "type") or (target.named_children[0] if target.named_children else None)
        if el.type == "literal_value" and target is not None:
            return self._literal(target, el)
        if el.type == "literal_element":
            kids = [c for c in el.named_children if c.type != "comment"]
            if not kids:
                return "{}"
            ch = kids[-1]
            if ch.type == "literal_value" and target is not None:
                return self._literal(target, ch)
            return self.expr(ch)
        return self.expr(el)

    def _literal(self, ty_node: Node, body: Node | None) -> str:
        t = ty_node.type

        if t == "struct_type":
            # struct{ a int }{1, 2}：匿名结构体字面量，字段名补在值前面
            items = [c for c in named(body) if c.type != "comment"]
            if not items:
                return "{ }"
            return self._inline_record_literal(ty_node, body)

        if t == "map_type":
            items = []
            val_ty = field(ty_node, "value")
            if not [el for el in named(body) if el.type != "comment"]:
                k = self.type_text(field(ty_node, "key"))
                v = self.type_text(val_ty)
                return self.ctor(ty_node, f"{{{k}: {v}}}", "new")
            for el in named(body):
                if el.type == "comment":
                    continue
                key = None
                val = None
                if el.type == "keyed_element":
                    key, val = el.named_children[0], el.named_children[-1]
                elif el.type == "literal_element":
                    ch = el.named_children[-1] if el.named_children else el
                    if ch.type == "keyed_element":
                        key, val = ch.named_children[0], ch.named_children[-1]
                    else:
                        items.append(self._lit_element(ch, val_ty))
                        continue
                if key is not None:
                    items.append(f"{self.expr(key)}: {self._lit_element(val, val_ty)}")
            return "{ " + ", ".join(items) + " }"

        if t in ("slice_type", "array_type", "implicit_length_array_type"):
            elem_ty = field(ty_node, "element")
            items = [self._lit_element(el, elem_ty)
                     for el in named(body) if el.type != "comment"]
            if items:
                return "[" + ", ".join(items) + "]"
            if t == "slice_type":
                return "[]"
            # 空定长数组字面量是「全零数组」，要带类型才和空列表区分开
            return f"{self.type_text(ty_node)} {{ }}"

        ty_name = self.type_text(ty_node)
        lit_owner = None
        fields = None
        base_ty = ty_node
        if ty_node.type in ("qualified_type", "generic_type"):
            base_ty = field(ty_node, "name") or ty_node.named_children[0]
        if base_ty.type == "type_identifier":
            raw = txt(base_ty, self.src)
            owner = self.pkg_path
            if ty_node.type == "qualified_type":
                pn = txt(field(ty_node, "package"), self.src)
                owner = self.resolve_pkg(pn) or owner
            fields = self.symbols.field_order(owner, raw)
            lit_owner = raw
        # 字段拼法由声明它的包决定（可能带撞名后缀），不能借本包的命名表
        fnamer = self.namer_for(owner) if lit_owner is not None else self.namer
        items = []
        pos = 0
        for el in named(body):
            if el.type == "comment":
                continue
            if el.type == "keyed_element":
                k, v = el.named_children[0], el.named_children[-1]
                items.append(f"{fnamer.field_name(txt(k, self.src), lit_owner)}: "
                             f"{self.expr(v)}")
            elif el.type == "literal_element":
                ch = el.named_children[-1] if el.named_children else el
                if ch.type == "keyed_element":
                    items.append(f"{fnamer.field_name(txt(ch.named_children[0], self.src), lit_owner)}: "
                                 f"{self.expr(ch.named_children[-1])}")
                else:
                    items.append(self._positional(ch, fields, pos, fnamer))
                    pos += 1
            else:
                items.append(self._positional(el, fields, pos, fnamer))
                pos += 1
        if not items:
            return f"{ty_name} {{ }}"
        return f"{ty_name} {{ " + ", ".join(items) + " }"

    def _inline_record_literal(self, ty_node: Node, body: Node) -> str:
        """匿名结构体字面量 `struct{a int}{1}` → `{ a: 1 }`。

        字段名必须和匿名记录类型（`_inline_record`）用同一套命名，否则
        类型写 `want_err`、字面量写 `wantErr`，两边对不上。
        """
        owner = self.receiver_type
        fields = [f for f in named(ty_node.named_children[0]) if f.type == "field_declaration"] \
            if ty_node.named_children else []
        names: list[str] = []
        blank = 0
        for f in fields:
            idents = [c for c in f.named_children if c.type == "field_identifier"]
            if idents:
                for c in idents:
                    raw = txt(c, self.src)
                    if raw == "_":
                        blank += 1
                        names.append(f"unused_{blank}")
                    else:
                        names.append(self.namer.field_name(raw, owner))
            else:
                ty = field(f, "type")
                if ty is not None:
                    names.append(self.namer.field_name(
                        txt(ty, self.src).lstrip("*").split(".")[-1], owner))
        items = []
        pos = 0
        for el in named(body):
            if el.type == "comment":
                continue
            if el.type == "keyed_element":
                k, v = el.named_children[0], el.named_children[-1]
                items.append(f"{self.namer.field_name(txt(k, self.src), owner)}: "
                             f"{self.expr(v)}")
            elif el.type == "literal_element":
                ch = el.named_children[-1] if el.named_children else el
                if ch.type == "keyed_element":
                    items.append(
                        f"{self.namer.field_name(txt(ch.named_children[0], self.src), owner)}: "
                        f"{self.expr(ch.named_children[-1])}")
                else:
                    name = names[pos] if pos < len(names) else None
                    val = self.expr(ch)
                    items.append(f"{name}: {val}" if name else val)
                    pos += 1
            else:
                name = names[pos] if pos < len(names) else None
                val = self.expr(el)
                items.append(f"{name}: {val}" if name else val)
                pos += 1
        return "{ " + ", ".join(items) + " }" if items else "{ }"

    def _positional(self, node: Node, fields: list[str] | None, idx: int,
                    namer: Namer | None = None) -> str:
        val = self.expr(node)
        if fields and idx < len(fields):
            return f"{(namer or self.namer).field_name(fields[idx])}: {val}"
        return val

    def _func_literal(self, node: Node) -> str:
        params = field(node, "parameters")
        result = field(node, "result")
        body = field(node, "body")
        saved = self.locals
        saved_named = self.named_results
        # 命名返回值同样是局部变量：`func() (err error) { err = ... }`
        named = self._named_results(result)
        self.locals = set(saved) | self._param_names(params)             | {raw for raw, _ in self.named_results_raw}
        self.named_results = named
        w = Writer()
        ps = self._params_inline(params)
        ret = f" -> {self.result_type(result)}" if result is not None else ""
        head = f"function({ps}){ret}"
        if _empty_block(body):
            w.line(f"{head} {{ }}")
        else:
            w.line(f"{head} {{")
            w.push()
            for nm, ty, _ in named:
                if nm is not None:
                    w.line(f"let mutable {nm}: {ty}")
            if any(nm is not None for nm, _, _ in named):
                w.line("")
            self._block_into(w, body)
            w.pop()
            w.line("}")
        self.locals = saved
        self.named_results = saved_named
        return w.text()

    def _go_body(self, w: Writer, fn: Node) -> None:
        """goroutine 主体：保留形参与命名返回值的局部绑定。"""
        params = field(fn, "parameters")
        result = field(fn, "result")
        saved = self.locals
        saved_named = self.named_results
        named = self._named_results(result)
        self.locals = set(saved) | self._param_names(params)             | {raw for raw, _ in self.named_results_raw}
        self.named_results = named
        for nm, ty, _ in named:
            if nm is not None:
                w.line(f"let mutable {nm}: {ty}")
        if any(nm is not None for nm, _, _ in named):
            w.line("")
        self._block_into(w, field(fn, "body"))
        self.locals = saved
        self.named_results = saved_named

    def _conversion(self, node: Node) -> str:
        target = node.named_children[0]
        ty = self.type_text(target)
        arg_node = node.named_children[-1]
        arg = self.expr(arg_node)
        # [T; N] ↔ [T]：用列表互转，而不是逐元素 as
        if target.type == "array_type" and node.named_children[-1].type == "slice_type":
            return f"({arg}).to_fixed"
        if target.type == "slice_type" and node.named_children[-1].type == "array_type":
            return f"({arg}).to_list"
        # `as` 绑定比任何二元运算符都紧：只有原子表达式才不用括号，
        # 否则 `uint32(a >> b)` 会读成 `a >> (b as uint32)`。
        if _atomic(arg_node, self.src) or (arg.startswith("(") and _single_group(arg)):
            return f"({arg} as {ty})"
        return f"(({arg}) as {ty})"

    def _is_type_name(self, name: str) -> bool:
        """`name` 是否是本包（或本测试模块）声明的类型名。"""
        if self.own_kinds.get(name) == KIND_TYPE:
            return True
        if name in PRIMITIVE:
            return False
        return self.symbols.kind(self.pkg_path, name) == KIND_TYPE

    def _type_identifier_text(self, name: str) -> str:
        """类型名 → X 类型文本（含外部测试模块的限定名）。"""
        if self.own_kinds.get(name) == KIND_TYPE:
            return self.namer.type_name(name)
        if self.test_mode == "external" and name not in self.own_names:
            self.used_imports.add(self.pkg_path)
            return self.qual(self.pkg_path, name, self.namer)
        return self.namer.type_name(name)

    def _length(self, node: Node) -> str:
        """数组长度表达式：常量名按常量规则重写。"""
        if node.type == "identifier":
            return self.ident(node)
        return self.expr(node)

    # ————————————————————————— 调用 —————————————————————————

    def _call(self, node: Node) -> str:
        fn = field(node, "function")
        args = field(node, "arguments")
        # 实参列表里的注释只占位，不是实参
        arg_nodes = [a for a in named(args) if a.type != "comment"]
        fname = txt(fn, self.src) if fn is not None else ""

        if fn is not None and fn.type == "identifier" and fname not in self.locals \
                and self.symbols.kind(self.pkg_path, fname) is None:
            builtin = self._builtin(fname, arg_nodes)
            if builtin is not None:
                return builtin

        # 基本类型转换写作 T(x)：与 _conversion 用同一套括号规则
        if fn is not None and fname in PRIMITIVE:
            ty = PRIMITIVE[fname]
            if fname == "string" and len(arg_nodes) != 1:
                # `string(ptr, len)` 是 unsafe.String 的前身：不是转换，是构造
                ps = ", ".join(self.expr(a) for a in arg_nodes)
                self.uses_unsafe = True
                return f"unsafe {{ string({ps}) }}"
            if len(arg_nodes) == 1:
                arg = self.expr(arg_nodes[0])
                if _atomic(arg_nodes[0], self.src) or (arg.startswith("(") and _single_group(arg)):
                    return f"({arg} as {ty})"
                return f"(({arg}) as {ty})"
            return f"({', '.join(self.expr(a) for a in arg_nodes)} as {ty})"

        ps = ", ".join(self.expr(a) for a in arg_nodes)

        # 方法调用：base.method(...)，方法名转 snake
        if fn is not None and fn.type == "selector_expression":
            base_node = field(fn, "operand") or fn.named_children[0]
            sel = txt(field(fn, "field") or fn.named_children[-1], self.src)

            # 包名.函数
            if base_node.type == "identifier":
                base_name = txt(base_node, self.src)
                path = self.resolve_pkg(base_name)
                if path is not None and base_name not in self.locals:
                    if path == "unsafe":
                        return _unsafe_call(sel, [self.expr(a) for a in arg_nodes], self)
                    self.used_imports.add(path)
                    return f"{self.qual(path, sel, self._namer_for_ref(path))}({ps})"

            return f"{self.expr(base_node)}.{self._member(sel, call=True)}({ps})"

        # 类型上的构造调用写作 `Type::method(...)`
        if fn is not None and fn.type in ("type_identifier", "qualified_type",
                                          "generic_type", "parenthesized_type"):
            return f"{self.type_text(fn)}::{ps}"
        # 具名类型转换：Go 里 `T(x)` 的 T 是标识符（tree-sitter 标成 call），
        # 但它是本包/本测试模块声明的类型 → 翻成 `(x as T)`，不要当函数调用。
        if fn is not None and fn.type == "identifier" and len(arg_nodes) == 1 \
                and fname not in self.locals and self._is_type_name(fname):
            arg = self.expr(arg_nodes[0])
            ty = self._type_identifier_text(fname)
            if _atomic(arg_nodes[0], self.src) or (arg.startswith("(") and _single_group(arg)):
                return f"({arg} as {ty})"
            return f"(({arg}) as {ty})"

        # 被调用的表达式本身带括号，且实参只有一项：外层括号是冗余的
        if fn is not None and fn.type == "parenthesized_expression" and len(arg_nodes) == 1:
            inner_fn = fn.named_children[0]
            return self._paren_call(inner_fn, self.expr(arg_nodes[0]))
        callee = self.expr(fn)
        # 被调用的是断言/转换/二元表达式，必须先加括号；
        # 函数字面量本身就是 `function(...) {...}`，直接跟实参即可。
        if fn is not None and fn.type in ("type_assertion_expression", "binary_expression",
                                          "unary_expression", "type_conversion_expression"):
            return f"({callee})({ps})"
        return f"{callee}({ps})"

    @staticmethod
    def _needs_paren(type_text: str) -> bool:
        """类型文本后面紧跟后缀（指针 `&`、构造 `::`）时是否需要括号。"""
        if type_text.startswith(("implement ", "{", "&", "*", "channel ")):
            return True
        if type_text.startswith("(") or type_text.startswith("["):
            return True
        return False

    def _paren_call(self, inner_fn: Node, arg_text: str) -> str:
        """`(f)(x)` → `f(x)`；`(T)(x)` → `(x as T)`。去掉冗余括号。"""
        if inner_fn.type in ("type_identifier", "qualified_type", "generic_type",
                             "parenthesized_type"):
            return f"({arg_text} as {self.type_text(inner_fn)})"
        # `(int)(x)` / `(uint64)(x)`：被调者是标识符时，若它是预声明类型，
        # 同样按类型转换处理（Go 允许给类型名加括号再调用）。
        if inner_fn.type == "identifier":
            raw = txt(inner_fn, self.src)
            if raw in PRIMITIVE:
                return f"({arg_text} as {PRIMITIVE[raw]})"
        if inner_fn.type == "unary_expression" and txt(inner_fn, self.src).startswith("*"):
            # (*T)(p)：指针类型转换（连续的 * 折叠成一层，`**T` 也是 `&T`）
            inner = inner_fn
            while inner.type == "unary_expression" and txt(inner, self.src).startswith("*"):
                inner = inner.named_children[-1]
            return f"({arg_text} as &{self.type_text(inner)})"
        if inner_fn.type == "selector_expression":
            base = field(inner_fn, "operand") or inner_fn.named_children[0]
            path = self.resolve_pkg(txt(base, self.src)) if base.type == "identifier" else None
            if path == "unsafe":
                sel = txt(field(inner_fn, "field") or inner_fn.named_children[-1], self.src)
                return _unsafe_call(sel, [arg_text], self)
        callee = self.expr(inner_fn)
        if inner_fn.type in ("type_assertion_expression", "binary_expression",
                             "unary_expression", "type_conversion_expression"):
            return f"({callee})({arg_text})"
        return f"{callee}({arg_text})"

    _SIMPLE_TYPE_NODES = ("type_identifier", "qualified_type", "generic_type",
                          "type_instantiation_expression")

    def ctor(self, ty_node: Node | None, ty_text: str, method: str,
             args: str = "") -> str:
        """类型构造函数：`T::new()` / `T::filled(n)`。

        复合类型必须加括号——`[integer]::filled(0)` 会被读成「空列表 []，
        再取 integer::filled」，`channel ConnRequest::filled(1)` 也说不清是谁的构造。
        写成 `([integer])::filled(0)` / `(channel ConnRequest)::filled(1)` 就没有歧义。
        """
        if ty_node is not None and ty_node.type in self._SIMPLE_TYPE_NODES:
            base = ty_text
        elif ty_node is None:
            base = ty_text
        else:
            base = f"({ty_text})"
        return f"{base}::{method}({args})"

    def _new(self, ty_node: Node) -> str:
        """Go 的 new(T)：在堆上分配一个零值，返回 `&T`。

        零值构造按类型选择最自然的写法：
          new(T)        → `&T { }`（记录）或 `&T::zero()`（具名基础类型）
          new([T; N])   → `&[T; N] { }`
          new([T])      → `&([T])::filled(0)`
          new(int)      → `&integer::zero()`
        """
        t = self.type_text(ty_node)
        kind = ty_node.type
        # `new(*u)` 是「复制 u 指向的值」，不是双层指针：Go 的 *T 就是值本身
        if kind == "pointer_type":
            # `new(*T)`：先按 T 分配，再取一层地址。`*u` 是「u 指向的值」，
            # 所以 `new(*u)` 就是复制一份 `*u` 的零值记录。
            inner = field(ty_node, "type") or (ty_node.named_children[0]
                                               if ty_node.named_children else None)
            if inner is None:
                return f"&{t}"
            recv = self._receiver_of_type_node(inner)
            if recv is not None:
                # `new(*u)` / `new(*u.User)`：复制接收者（或它的字段）指向的值
                return f"&({self.type_text(recv)} {{ }})"
            if inner.type in ("identifier", "type_identifier"):
                inner_ty = self.type_text(inner)
                inner_name = txt(inner, self.src)
                shape = self.symbols.resolve_shape(self.pkg_path, inner_name)
                if inner_name in self.own_kinds or shape == "record":
                    return f"&({inner_ty} {{ }})"
                return f"&({inner_ty}::zero())"
            return "&(" + self._new(inner) + ")"
        if kind == "struct_type":
            return f"&{t} {{ }}"
        if kind == "array_type":
            return f"&{t} {{ }}"
        if kind == "slice_type":
            return f"&{self.ctor(ty_node, t, 'filled', '0')}"
        if kind == "map_type":
            return f"&{self.ctor(ty_node, t, 'new')}"
        if kind in ("function_type", "interface_type"):
            return f"&{t}"
        if kind == "ERROR":
            # `new(secretType(v))` 里 tree-sitter 把「类型+实参」标成 ERROR：
            # 先取类型部分，实参作为初值写进记录
            kids = [c for c in ty_node.named_children if c.type != "comment"]
            if len(kids) == 2 and kids[1].type == "parenthesized_type":
                head = self._type_head(kids[0]) or kids[0]
                inner = self.type_text(head)
                value = ", ".join(self.type_text(c) for c in named(kids[1]))
                return f"&{inner} {{ value }}"
            if kids:
                ty_node = self._type_head(kids[0]) or kids[0]
                t = self.type_text(ty_node)
                kind = ty_node.type
        if kind == "type_identifier":
            name = txt(ty_node, self.src)
            if name in PRIMITIVE:
                expr = PRIMITIVE[name]
                shape = "string" if name == "string" else \
                    "bool" if name == "bool" else \
                    "interface" if name in ("any", "error") else "number"
            else:
                expr, owner = self._type_ref(name)
                shape = "record" if name in self.own_kinds else \
                    self.symbols.resolve_shape(owner, name)
            if shape == "record":
                return f"&{expr} {{ }}"
            if shape == "slice":
                return f"&{self.ctor(ty_node, expr, 'filled', '0')}"
            if shape in ("interface", "function", "pointer"):
                return f"&{expr}"
            return f"&{self.ctor(ty_node, expr, 'zero')}"
        if kind in ("qualified_type", "generic_type", "type_instantiation_expression"):
            base = ty_node if kind == "qualified_type" \
                else (ty_node.named_children[0] if ty_node.named_children else None)
            if base is not None and base.type == "qualified_type":
                path = self.resolve_pkg(txt(field(base, "package"), self.src))
                name = txt(field(base, "name"), self.src)
                if path is not None:
                    shape = self.symbols.resolve_shape(path, name)
                    if shape == "record":
                        return f"&{t} {{ }}"
                    if shape in ("interface", "function", "pointer"):
                        return f"&{t}"
            return f"&{self.ctor(ty_node, t, 'zero')}"
        return f"&{self.ctor(ty_node, t, 'zero')}"

    def _receiver_of_type_node(self, node: Node) -> Node | None:
        """`*u` / `*u.F` 里 `u` 是接收者时，返回 F 的类型节点（u 本身返回其类型名）。"""
        if not self.receiver or self.receiver_type is None:
            return None
        if node.type in ("identifier", "type_identifier") and txt(node, self.src) == self.receiver:
            return node
        if node.type == "qualified_type" and len(node.named_children) == 2:
            pk, nm = node.named_children
            if txt(pk, self.src) == self.receiver:
                return nm
        return None

    def _builtin(self, name: str, a: list[Node]) -> str | None:
        E = self.expr
        if name == "len" and a:
            return f"{E(a[0])}.length()"
        if name == "cap" and a:
            return f"{E(a[0])}.capacity()"
        if name == "append":
            if len(a) < 2:
                return f"{E(a[0])}.push()"
            if a[1].type in ("spread_argument", "variadic_argument"):
                return f"{E(a[0])}.extend({E(a[1])})"
            rest = ", ".join(E(x) for x in a[1:])
            return f"{E(a[0])}.push({rest})"
        if name == "copy" and len(a) >= 2:
            return f"{E(a[0])}.copy_from({E(a[1])})"
        if name == "make" and a:
            ty = self.type_text(a[0])
            if a[0].type == "map_type":
                return self.ctor(a[0], ty, "new")
            cap = f"{E(a[1])}" if len(a) >= 2 else "0"
            return self.ctor(a[0], ty, "filled", cap)
        if name == "new" and a:
            return self._new(a[0])
        if name == "delete" and len(a) >= 2:
            return f"{E(a[0])}.remove({E(a[1])})"
        if name == "close" and a:
            return f"{E(a[0])}.close()"
        if name == "panic":
            return f"panic({', '.join(E(x) for x in a)})"
        if name == "recover":
            return "recover()"
        if name == "print":
            return f"print({', '.join(E(x) for x in a)})"
        if name == "println":
            return f"println({', '.join(E(x) for x in a)})"
        if name == "complex":
            return f"complex({', '.join(E(x) for x in a)})"
        if name == "real" and a:
            return f"{E(a[0])}.real()"
        if name == "imag" and a:
            return f"{E(a[0])}.imag()"
        if name == "clear" and a:
            return f"{E(a[0])}.clear()"
        return None

    # ————————————————————————— 参数 —————————————————————————

    def _param_names(self, params: Node | None) -> set[str]:
        out: set[str] = set()
        for p in named(params):
            if p.type in ("parameter_declaration", "variadic_parameter_declaration"):
                ty = field(p, "type")
                for c in p.named_children:
                    if c is ty:
                        break
                    if c.type == "identifier":
                        out.add(txt(c, self.src))
        return out

    def _params_inline(self, params: Node | None) -> str:
        out: list[str] = []
        for p in named(params):
            if p.type not in ("parameter_declaration", "variadic_parameter_declaration"):
                continue
            variadic = p.type == "variadic_parameter_declaration"
            ty_node = field(p, "type")
            names = []
            for c in p.named_children:
                if c is ty_node:
                    break
                if c.type == "identifier":
                    names.append(txt(c, self.src))
            if ty_node is None and p.named_children:
                ty_node = p.named_children[-1]
            ty = self.type_text(ty_node) if ty_node is not None else "any"
            if variadic:
                ty = f"[{ty}]"
            if not names:
                # 无名字的形参在 Go 里也合法：保留数量，用 `_`
                count = max(1, 1)
                out.append(f"_: {ty}")
            else:
                out.extend(f"{self.local_name(n)}: {ty}" for n in names)
        return ", ".join(out)

    # ————————————————————————— 语句 —————————————————————————

    def _block_into(self, w: Writer, block: Node | None) -> None:
        if block is None:
            return
        stmts = block.named_children
        if len(stmts) == 1 and stmts[0].type == "statement_list":
            stmts = stmts[0].named_children
        for st in stmts:
            self._stmt_into(w, st)

    def _stmt_into(self, w: Writer, node: Node) -> None:
        t = node.type
        s = self.src

        if t == "comment":
            # 块注释原样保留（含被注释掉的代码），单行注释直接输出
            raw = txt(node, s)
            for ln in raw.splitlines():
                w.line(ln)
            return
        if t == "empty_statement":
            return

        if t == "short_var_declaration":
            self._short_var(w, node)
            return
        if t == "var_declaration":
            self._local_var(w, node)
            return
        if t == "const_declaration":
            self._local_const(w, node)
            return

        if t == "assignment_statement":
            self._assign(w, node)
            return
        if t == "inc_statement":
            w.line(f"{self.expr(node.named_children[0])} += 1")
            return
        if t == "dec_statement":
            w.line(f"{self.expr(node.named_children[0])} -= 1")
            return

        if t == "return_statement":
            self._return(w, node)
            return
        if t == "break_statement":
            lbl = field(node, "label") or next(
                (c for c in node.named_children if c.type == "label_name"), None)
            w.line(f"break {self._label(txt(lbl, s))}" if lbl is not None else "break")
            return
        if t == "continue_statement":
            lbl = field(node, "label") or next(
                (c for c in node.named_children if c.type == "label_name"), None)
            w.line(f"continue {self._label(txt(lbl, s))}" if lbl is not None else "continue")
            return
        if t == "goto_statement":
            lbl = field(node, "label") or node.named_children[0]
            w.line(f"jump to {self._label(txt(lbl, s))}")
            return
        if t == "fallthrough_statement":
            w.line("// fallthrough")
            return

        if t == "labeled_statement":
            lbl = field(node, "label") or node.named_children[0]
            rest = node.named_children[1:] if len(node.named_children) > 1 else []
            if rest and rest[0].type in ("for_statement", "expression_switch_statement",
                                         "type_switch_statement", "select_statement"):
                w.line(f"label {self._label(txt(lbl, s))}:")
                self._stmt_into(w, rest[0])
            else:
                w.line(f"label {self._label(txt(lbl, s))}:")
                for r in rest:
                    self._stmt_into(w, r)
            return

        if t == "expression_statement":
            if node.named_children:
                inner = node.named_children[0]
                val = self.expr(inner)
                if not val:
                    return
                self._emit_expr(w, "", val)
            return

        if t == "if_statement":
            self._if(w, node)
            return
        if t == "for_statement":
            self._for(w, node)
            return
        if t in ("expression_switch_statement", "type_switch_statement"):
            self._switch(w, node)
            return
        if t == "select_statement":
            self._select(w, node)
            return
        if t == "go_statement":
            inner = node.named_children[0]
            w.line("thread::spawn(move function() {")
            w.push()
            if inner.type == "call_expression":
                fn = field(inner, "function")
                args = field(inner, "arguments")
                gfn = None
                if fn is not None and fn.type == "func_literal":
                    gfn = fn
                elif fn is not None and fn.type == "parenthesized_expression" \
                        and fn.named_children \
                        and fn.named_children[0].type == "func_literal":
                    gfn = fn.named_children[0]
                if gfn is not None:
                    # go func(){...}()：直接把函数体当 goroutine 主体；
                    # 形参与命名返回值仍要登记，否则裸名解析不到
                    self._go_body(w, gfn)
                else:
                    self._emit_expr(w, "", self.expr(inner))
            else:
                self._stmt_into(w, inner)
            w.pop()
            w.line("})")
            return
        if t == "defer_statement":
            inner = node.named_children[0]
            # `defer f()` 与 `defer function() {...}()` 都由 expr 给出带调用的文本，
            # 多行时按当前层级缩进。
            self._emit_expr(w, "defer ", self.expr(inner))
            return
        if t == "send_statement":
            ch = field(node, "channel") or node.named_children[0]
            val = field(node, "value") or node.named_children[1]
            w.line(f"{self.expr(ch)}.send({self.expr(val)})")
            return
        if t == "receive_statement":
            lhs = field(node, "left")
            rhs = node.named_children[-1]
            targets = [txt(c, s) for c in named(lhs)]
            for x in targets:
                self.locals.add(x)
            value = self.expr(rhs)
            pat = ", ".join("_" if x == "_" else self.local_name(x)
                            for x in targets)
            if len(targets) == 1:
                w.line(f"let mutable {pat} = {value}")
            else:
                w.line(f"let mutable ({pat}) = {value}")
            return

        if t == "type_declaration":
            frag = self._type_decl(node)
            for ln in frag.splitlines():
                w.line(ln)
            for spec in named(node):
                nm = field(spec, "name")
                if nm is not None and spec.type in ("type_spec", "type_alias"):
                    self.locals.add(txt(nm, s))
            return

        if t == "block":
            w.line("{")
            w.push()
            self._block_into(w, node)
            w.pop()
            w.line("}")
            return

        if t == "statement_list":
            for st in node.named_children:
                self._stmt_into(w, st)
            return

        # 兜底
        note_fallback("stmt:" + t)
        val = self.expr(node)
        if val:
            w.line(val)

    def _short_var(self, w: Writer, node: Node) -> None:
        left = field(node, "left")
        right = field(node, "right")
        lhs = [txt(c, self.src) for c in named(left)]
        raw_rhs = named(right)
        # 右侧是单值的多返回值调用：a, b := f()
        destructure = len(raw_rhs) == 1 and len(lhs) > 1 and _returns_tuple(raw_rhs[0])
        rhs = [self.expr(c) for c in raw_rhs]
        for n in lhs:
            self.locals.add(n)
        if len(lhs) == 1:
            self._emit_expr(w, f"let mutable {self.local_name(lhs[0])} = ",
                            rhs[0] if rhs else "None")
        elif destructure:
            pat = ", ".join("_" if n == "_" else self.local_name(n)
                            for n in lhs)
            self._emit_expr(w, f"let mutable ({pat}) = ", rhs[0])
        else:
            pat = ", ".join("_" if n == "_" else self.local_name(n)
                            for n in lhs)
            vals = ", ".join(rhs) if rhs else "None"
            self._emit_expr(w, f"let mutable ({pat}) = ", f"({vals})")

    def _local_var(self, w: Writer, node: Node) -> None:
        for spec in specs(node, "var_spec"):
            names = [c for c in spec.named_children if c.type == "identifier"]
            ty_node = field(spec, "type")
            val = field(spec, "value")
            for n in names:
                raw = txt(n, self.src)
                self.locals.add(raw)
                nm = self.local_name(raw)
                ty = f": {self.type_text(ty_node)}" if ty_node is not None else ""
                if val is not None:
                    # `var x []int = nil`：Go 的 nil 切片/映射就是零值，不写 None
                    if txt(val, self.src).strip() == "nil" and ty_node is not None:
                        z = self.zero_value(ty_node)
                        self._emit_expr(w, f"let mutable {nm}{ty} = ", z)
                    else:
                        self._emit_expr(w, f"let mutable {nm}{ty} = ", self.expr(val))
                elif ty:
                    # 可变绑定可以延迟初始化
                    w.line(f"let mutable {nm}{ty}")
                else:
                    w.line(f"let mutable {nm} = {self.zero_value(ty_node)}")

    @staticmethod
    def result_zero(text: str) -> str:
        """命名返回值（以及其他「先声明后赋值」）的零值。text 是 X 类型文本。"""
        t = text.strip()
        if t in ("string",):
            return '""'
        if t in ("boolean", "bool"):
            return "false"
        if t.startswith("&") or t.startswith("*") or t.startswith("{") or t.startswith("("):
            return "None"
        if t.startswith("["):
            return f"{t} {{ }}" if ";" in t else "[]"
        if t in ("integer", "float", "character") or t.startswith("`") or t.startswith("unsigned")                 or t.startswith("signed") or t.startswith("complex"):
            return "0"
        if t == "Error":
            return "None"
        return "None"

    def zero_value(self, ty_node: Node | None) -> str:
        """Go 的零值：`var x T` 没有初值时用类型对应的零值，不是 None。

        零值的形式由类型的**底层形状**决定，不能只看类型名：`sync.Once`
        是记录（`sync::Once { }`），`context.Context` 是接口（None），
        `net.IP` 是切片（`[]`），`time.Duration` 是标量（`0`）。
        """
        if ty_node is None:
            return "None"
        t = ty_node.type
        if t == "parenthesized_type" and ty_node.named_children:
            return self.zero_value(ty_node.named_children[0])
        if t == "negated_type" and ty_node.named_children:
            return self.zero_value(ty_node.named_children[-1])
        if t == "slice_type":
            return "[]"
        if t == "array_type":
            elem = field(ty_node, "element")
            elem_x = self.type_text(elem)
            n = self._length(field(ty_node, "length")) if field(ty_node, "length") else ""
            if n:
                return f"[{elem_x}; {n}] {{ }}"
            return f"[{elem_x}] {{ }}"
        if t == "map_type":
            k = self.type_text(field(ty_node, "key"))
            v = self.type_text(field(ty_node, "value"))
            return self.ctor(ty_node, f"{{{k}: {v}}}", "new")
        if t == "channel_type":
            return self.ctor(ty_node, self.type_text(ty_node), "new")
        if t in ("pointer_type", "function_type", "interface_type"):
            return "None"
        if t == "struct_type":
            # 匿名记录：`{ }` 就是所有字段取零值的记录字面量。
            return "{ }"
        if t == "type_identifier":
            name = txt(ty_node, self.src)
            if name == "string":
                return '""'
            if name == "bool":
                return "false"
            if name in ("any", "error"):
                return "None"
            if name in PRIMITIVE:
                return "0"
            expr, owner = self._type_ref(name)
            return self._named_zero(owner, name, expr)
        if t == "qualified_type":
            pkgn = txt(field(ty_node, "package"), self.src)
            name = txt(field(ty_node, "name"), self.src)
            path = self.resolve_pkg(pkgn)
            if path is None or path == "unsafe":
                return "None"
            self.used_imports.add(path)
            return self._named_zero(path, name,
                                    self.qual(path, name, self._namer_for_ref(path)))
        if t in ("generic_type", "type_instantiation_expression"):
            if t == "type_instantiation_expression" and self._is_index_chain(ty_node):
                return "None"
            base = ty_node.named_children[0] if ty_node.named_children else None
            expr = self.type_text(ty_node)
            if base is not None:
                if base.type == "qualified_type":
                    path = self.resolve_pkg(txt(field(base, "package"), self.src))
                    name = txt(field(base, "name"), self.src)
                    if path is not None:
                        return self._zero_for_shape(
                            self.symbols.resolve_shape(path, name), expr)
                elif base.type == "type_identifier":
                    name = txt(base, self.src)
                    _, owner = self._type_ref(name)
                    return self._zero_for_shape(
                        self.symbols.resolve_shape(owner, name), expr)
            return "None"
        return "None"

    def _named_zero(self, pkg: str, go_name: str, type_expr: str) -> str:
        """具名类型（本包或跨包）的零值。"""
        return self._zero_for_shape(self.symbols.resolve_shape(pkg, go_name),
                                    type_expr)

    @staticmethod
    def _zero_for_shape(shape: str | None, type_expr: str) -> str:
        if shape == "record":
            return f"{type_expr} {{ }}"
        if shape in ("interface", "pointer", "function"):
            return "None"
        if shape == "slice":
            return "[]"
        if shape == "string":
            return '""'
        if shape == "bool":
            return "false"
        if shape == "number":
            return "0"
        # 数组、映射、通道、泛型以及未知形状：具名类型的 ::zero() 最清楚地
        # 表达了「它的零值」这一意图。
        return f"{type_expr}::zero()"

    def _local_const(self, w: Writer, node: Node) -> None:
        iota = 0
        prev_val: Node | None = None
        prev_ty: Node | None = None
        for spec in specs(node, "const_spec"):
            names = [c for c in spec.named_children if c.type == "identifier"]
            ty_node = field(spec, "type")
            val = field(spec, "value")
            if val is None:
                val = prev_val
            else:
                prev_val = val
            if ty_node is None:
                ty_node = prev_ty
            else:
                prev_ty = ty_node
            for n in names:
                raw = txt(n, self.src)
                self.locals.add(raw)
                nm = self.local_name(raw)
                ty = f": {self.type_text(ty_node)}" if ty_node is not None else ""
                value = self._iota(val, iota) if val is not None else str(iota)
                w.line(f"let {nm}{ty} = {value}")
            iota += 1

    _ASSIGN_OPS = {"=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>=", "&^="}

    def _assign(self, w: Writer, node: Node) -> None:
        op = "="
        for c in node.children:
            if not c.is_named and txt(c, self.src) in self._ASSIGN_OPS:
                op = txt(c, self.src)
                break
        left = field(node, "left")
        right = field(node, "right")
        left_nodes = named(left)
        right_nodes = named(right)
        lhs = [self._target(c) for c in left_nodes]
        rhs = [self.expr(c) for c in right_nodes]
        if op == "&^=":
            # `x &^= y` 是「x 与 y 的反」（逐位与非）：写成 `x = x & ~y`
            if len(lhs) == 1 and rhs:
                self._emit_expr(w, f"{lhs[0]} = {lhs[0]} & ~", rhs[0])
                return
            op = "&="
        if len(lhs) == 1:
            self._emit_expr(w, f"{lhs[0]} {op} ", rhs[0] if rhs else "None")
        elif len(right_nodes) == 1 and len(lhs) > 1:
            # a, b = f() —— 单值解构
            self._emit_expr(w, f"({', '.join(lhs)}) = ", rhs[0])
        else:
            self._emit_expr(w, f"({', '.join(lhs)}) = ", f"({', '.join(rhs)})")

    def _target(self, node: Node) -> str:
        if node.type == "identifier" or node.type == "blank_identifier":
            raw = txt(node, self.src)
            if raw == "_":
                return "_"
            if raw == self.receiver:
                return "this"
            if raw in self.receiver_fields:
                return f"this.{self.namer.field_name(raw, self.receiver_type)}"
            if raw in self.locals:
                return self.local_name(raw)
            if self.symbols.kind(self.pkg_path, raw) is None and raw not in PRIMITIVE:
                # 还没登记过的裸名字：当作局部变量
                self.locals.add(raw)
                return self.local_name(raw)
            return self.ident(node)
        return self.expr(node)

    def _declare(self, name: str) -> None:
        """登记局部变量；方法体内再登记为接收者字段的裸名。"""
        self.locals.add(name)

    def _return(self, w: Writer, node: Node) -> None:
        single_named = len(self.named_results) == 1
        if not node.named_children:
            if self.named_results:
                # 命名返回值：返回那些变量；`_` 名字不能用，按类型的零值返回
                parts = [nm if nm is not None else self.zero_value(ty_node)
                         for nm, _ty, ty_node in self.named_results]
                names = ", ".join(parts)
                w.line(f"return {names}" if single_named else f"return ({names})")
            else:
                w.line("return")
            return
        vals = [self.expr(c) for c in named(node.named_children[0])]
        if len(vals) == 1:
            self._emit_expr(w, "return ", vals[0])
        else:
            self._emit_expr(w, "return (", ", ".join(vals) + ")")

    def _emit_expr(self, w: Writer, prefix: str, text: str, suffix: str = "") -> None:
        """多行表达式（函数字面量等）换行缩进，保证结构一眼可读。

        suffix 贴到最后一行末尾（例如块头 `if <cond> {` 的 ` {`）。
        """
        if chr(10) not in text:
            w.line(prefix + text + suffix)
            return
        lines = text.splitlines()
        pad = INDENT * w.depth
        w.line(prefix + lines[0])
        body = [pad + ln if ln else "" for ln in lines[1:]]
        body[-1] += suffix
        w.parts.extend(body)

    def _if(self, w: Writer, node: Node) -> None:
        init = field(node, "initializer")
        if init is not None:
            self._stmt_into(w, init)
        cond = field(node, "condition")
        cons = field(node, "consequence")
        alt = field(node, "alternative")
        self._emit_expr(w, "if ", self.expr(cond), " {")
        w.push()
        self._block_into(w, cons)
        w.pop()
        while alt is not None:
            if alt.type == "if_statement":
                a_init = field(alt, "initializer")
                if a_init is not None:
                    # `else if init; cond { }`：初始化语句放在 else 块里，
                    # 作用域与 Go 一致，且不用 `else if` 携带初始化语句
                    w.line("} else {")
                    w.push()
                    self.locals = set(self.locals)
                    self._stmt_into(w, a_init)
                    inner = field(alt, "consequence")
                    cond2 = self.expr(field(alt, "condition"))
                    w.line(f"if {cond2} {{")
                    w.push()
                    self._block_into(w, inner)
                    w.pop()
                    alt2 = field(alt, "alternative")
                    if alt2 is not None:
                        if alt2.type == "if_statement":
                            # 继续走同一逻辑：把剩下的 else-if 交给递归
                            w.line("} else {")
                            w.push()
                            self._if(w, alt2)
                            w.pop()
                            w.line("}")
                        else:
                            w.line("} else {")
                            w.push()
                            self._block_into(w, alt2)
                            w.pop()
                            w.line("}")
                    else:
                        w.line("}")
                    w.pop()
                    w.line("}")
                    return
                w.line(f"}} else if {self.expr(field(alt, 'condition'))} {{")
                w.push()
                self._block_into(w, field(alt, "consequence"))
                w.pop()
                alt = field(alt, "alternative")
                continue
            w.line("} else {")
            w.push()
            self._block_into(w, alt)
            w.pop()
            alt = None
        w.line("}")

    # ————————————————————————— 循环 —————————————————————————

    def _for(self, w: Writer, node: Node) -> None:
        body = field(node, "body")
        clause = next((c for c in node.named_children if c.type == "for_clause"), None)
        range_clause = next((c for c in node.named_children if c.type == "range_clause"), None)
        # `for cond { }` 的条件节点没有字段名，只能按「不是 body 的那个命名子节点」取；
        # 条件也可以是多行函数字面量（`for f(func(){...}) {`），必须排除 ERROR/missing。
        cond = field(node, "condition")
        if cond is None:
            cond = next((c for c in node.named_children
                         if c.type not in ("block", "for_clause", "range_clause", "comment")
                         and not c.is_missing and c.type != "ERROR"),
                        None)

        if range_clause is not None:
            self._range(w, range_clause, body)
            return

        if clause is not None:
            init = field(clause, "initializer")
            cond_n = field(clause, "condition")
            update = field(clause, "update")
            saved = self.locals
            self.locals = set(saved)
            if init is not None:
                self._stmt_into(w, init)
            c = self.expr(cond_n) if cond_n is not None else "true"
            self._emit_expr(w, "while ", c, " {")
            w.push()
            self._block_into(w, body)
            if update is not None:
                self._stmt_into(w, update)
            w.pop()
            w.line("}")
            self.locals = saved
            return

        if cond is not None:
            self._emit_expr(w, "while ", self.expr(cond), " {")
            w.push()
            self._block_into(w, body)
            w.pop()
            w.line("}")
            return

        w.line("loop {")
        w.push()
        self._block_into(w, body)
        w.pop()
        w.line("}")

    def _range(self, w: Writer, clause: Node, body: Node) -> None:
        left = field(clause, "left")
        right = field(clause, "right")
        names = [txt(c, self.src) for c in named(left)]
        for n in names:
            self.locals.add(n)
        iterable = self.expr(right)

        if len(names) >= 2:
            idx, val = names[0], names[1]
            vi = self.local_name(idx) if idx != "_" else "_"
            vv = self.local_name(val) if val != "_" else "_"
            if vi == "_":
                self._emit_expr(w, f"for {vv} in ", iterable, " {")
            elif vv == "_":
                self._emit_expr(w, f"for {vi} in ", iterable, " {")
            else:
                # 列表给出 (下标, 元素)，Map 给出 (键, 值)；二元组的含义由类型决定
                self._emit_expr(w, f"for ({vi}, {vv}) in ", iterable, " {")
        elif names:
            if names[0] == "_":
                self._emit_expr(w, "for _ in ", iterable, " {")
            else:
                self._emit_expr(w, f"for {self.local_name(names[0])} in ", iterable, " {")
        else:
            self._emit_expr(w, "for _ in ", iterable, " {")
        w.push()
        self._block_into(w, body)
        w.pop()
        w.line("}")

    # ————————————————————————— switch —————————————————————————

    def _switch(self, w: Writer, node: Node) -> None:
        init = field(node, "initializer")
        if init is not None:
            self._stmt_into(w, init)
        if node.type == "type_switch_statement":
            self._type_switch(w, node)
            return

        value = field(node, "value")
        # `switch true {` 是无主语 switch 的冗余写法，统一成 `when { }`
        if value is not None and value.type == "true":
            value = None
        if value is None:
            # 无主语 switch → `when { 条件 => 分支 }`（SPEC §2.5）
            w.line("when {")
            w.push()
            self._switch_cases(w, node)
            w.pop()
            w.line("}")
            return

        scrutinee = self.expr(value)
        self._emit_expr(w, "when ", scrutinee, " is {")
        w.push()
        self._switch_cases(w, node)
        w.pop()
        w.line("}")

    def _type_switch(self, w: Writer, node: Node) -> None:
        value = field(node, "value")
        # `switch true {` 是无主语 switch 的冗余写法，统一成 `when { }`
        if value is not None and value.type == "true":
            value = None
        if value is None:
            expr_list = named(node)
            value = expr_list[0] if expr_list else None
        alias = field(node, "alias")
        alias_name = txt(alias, self.src) if alias is not None else "_"
        if alias_name != "_":
            self.locals.add(alias_name)
        self._emit_expr(w, "when ", self.expr(value), " is {")
        w.push()
        for clause in named(node):
            if clause.type == "type_case":
                body = clause.named_children[-1] if clause.named_children else None
                types = [self.type_text(c) for c in clause.named_children
                         if c.type not in ("statement_list", "comment")]
                pat = " | ".join(types) if types else "_"
                w.line(f"{pat} => {{")
                w.push()
                if body is not None and body.type == "statement_list":
                    for st in body.named_children:
                        self._stmt_into(w, st)
                w.pop()
                w.line("}")
            elif clause.type == "default_case":
                w.line("_ => {")
                w.push()
                for st in named(clause):
                    self._stmt_into(w, st)
                w.pop()
                w.line("}")
        w.pop()
        w.line("}")

    def _switch_cases(self, w: Writer, node: Node) -> None:
        """Go switch case → when 分支。多个模式用 `|`，fallthrough 并入下个分支。"""
        clauses = [c for c in node.named_children
                   if c.type in ("expression_case", "default_case", "comment")]
        i = 0

        def patterns_of(clause: Node) -> list[Node]:
            out: list[Node] = []
            for c in clause.named_children:
                if c.type == "expression_list":
                    out.extend(c.named_children)
                elif c.type != "statement_list" and c.type != "comment":
                    out.append(c)
            return out

        def body_of(clause: Node) -> Node | None:
            for c in clause.named_children:
                if c.type == "statement_list":
                    return c
            return None

        while i < len(clauses):
            clause = clauses[i]
            i += 1
            if clause.type == "comment":
                w.line(txt(clause, self.src))
                continue

            if clause.type == "default_case":
                w.line("_ => {")
                w.push()
                body = body_of(clause)
                stmts = _stmts(body)
                merged = list(stmts)
                if stmts and stmts[-1].type == "fallthrough_statement":
                    merged.pop()
                    while i < len(clauses) and clauses[i].type == "comment":
                        i += 1
                    if i < len(clauses):
                        nb = body_of(clauses[i])
                        i += 1
                        merged.extend(_stmts(nb))
                for st in merged:
                    self._stmt_into(w, st)
                w.pop()
                w.line("}")
                continue

            pats = [self.expr(p) for p in patterns_of(clause)]
            body = body_of(clause)
            merged = list(_stmts(body))
            while merged and merged[-1].type == "fallthrough_statement":
                merged.pop()
                while i < len(clauses) and clauses[i].type == "comment":
                    i += 1
                if i >= len(clauses) or clauses[i].type == "default_case":
                    break
                nxt = clauses[i]
                i += 1
                pats.extend(self.expr(p) for p in patterns_of(nxt))
                merged.extend(_stmts(body_of(nxt)))

            pat_text = " | ".join(pats) if pats else "_"
            if not merged:
                w.line(f"{pat_text} => {{ }}")
                continue
            w.line(f"{pat_text} => {{")
            w.push()
            for st in merged:
                self._stmt_into(w, st)
            w.pop()
            w.line("}")

    def _case_body(self, w: Writer, clause: Node) -> None:
        body = clause.named_children[-1] if clause.named_children else None
        if body is not None and body.type == "statement_list":
            for st in body.named_children:
                self._stmt_into(w, st)
        else:
            for st in named(clause):
                self._stmt_into(w, st)

    def _select(self, w: Writer, node: Node) -> None:
        w.line("concurrently {")
        w.push()
        for clause in named(node):
            if clause.type == "communication_case":
                comm = clause.named_children[0] if clause.named_children else None
                body = next((c for c in clause.named_children
                             if c.type == "statement_list"), None)
                if comm is not None:
                    self._emit_expr(w, "when ", self._comm(comm), " {")
                    w.push()
                    if body is not None and body.type == "statement_list":
                        for st in body.named_children:
                            self._stmt_into(w, st)
                    w.pop()
                    w.line("}")
            elif clause.type == "default_case":
                w.line("_ => {")
                w.push()
                for st in named(clause):
                    if st.type != "statement_list":
                        continue
                    for s in st.named_children:
                        self._stmt_into(w, s)
                w.pop()
                w.line("}")
        w.pop()
        w.line("}")

    def _comm(self, node: Node) -> str:
        """select 的一个分支：接收 / 发送。"""
        if node.type == "receive_statement":
            lhs = field(node, "left")
            rhs = node.named_children[-1]
            ch = self._channel_of(rhs)
            vals = [txt(c, self.src) for c in named(lhs)]
            if not vals:
                return f"{ch}.receive()"
            if len(vals) == 1:
                nm = self.local_name(vals[0]) if vals[0] != "_" else "_"
                self.locals.add(vals[0])
                # 二值接收 `v, ok := <-ch`
                return f"let mutable ({nm}, _) = {ch}.receive()"
            self.locals.update(vals)
            pat = ", ".join("_" if v == "_" else self.local_name(v)
                            for v in vals)
            return f"let mutable ({pat}) = {ch}.receive()"
        if node.type == "send_statement":
            ch = field(node, "channel") or node.named_children[0]
            val = field(node, "value") or node.named_children[-1]
            return f"{self.expr(ch)}.send({self.expr(val)})"
        return self.expr(node)

    def _channel_of(self, node: Node) -> str:
        """`<-ch` → `ch`（通道接收表达式里的通道部分）。"""
        inner = node
        if inner.type == "unary_expression" and txt(inner, self.src).startswith("<-"):
            inner = inner.named_children[-1]
        return self.expr(inner)

    # ————————————————————————— 顶层声明 —————————————————————————

    def declarations(self, root: Node) -> list[str]:
        """一个文件的所有声明合并成一段；有 build 条件时整体包一个 when 块。"""
        cond = file_condition(self.src, self.filename)
        parts: list[str] = []
        embed: list[str] = []
        for node in root.named_children:
            if node.type == "comment":
                # `//go:embed a b` 是给下一个 var 的指令，不是普通注释
                m = re.match(r"^//go:embed\s+(.+)$", txt(node, self.src).strip())
                if m:
                    embed.extend(_embed_patterns(m.group(1)))
                continue
            frag = self._decl(node, embed)
            embed = []
            if frag is None or not frag.strip():
                continue
            parts.append(frag)
        if not parts:
            return []
        body = "\n\n".join(parts)
        if cond:
            return [f"when {cond} {{\n{indent_block(body)}\n}}"]
        return [body]

    def _decl(self, node: Node, embed: list[str] | None = None) -> str | None:
        t = node.type
        if t == "function_declaration":
            return self._function(node)
        if t == "method_declaration":
            return self._method(node)
        if t == "type_declaration":
            return self._type_decl(node)
        if t == "const_declaration":
            return self._const_decl(node)
        if t == "var_declaration":
            return self._var_decl(node, embed)
        if t in ("import_declaration", "package_clause", "comment"):
            return None
        return None

    def _function(self, node: Node) -> str:
        name_node = field(node, "name") or node.named_children[0]
        go_name = txt(name_node, self.src)
        params_node = field(node, "parameters")
        result = field(node, "result")
        body = field(node, "body")

        if go_name == "_":
            # Go 的 `func _()` 是 stringer 生成的编译期断言（数组下标越界即
            # 表示常量值变了），不会被调用，也不能重名。按源文件名起一个
            # 说明用途的名字：`common_string.go` → `check_common_string`。
            stem = re.sub(r"[^0-9A-Za-z_]", "_", self.filename.rsplit(".", 1)[0])
            n = getattr(self, "_blank_functions", 0) + 1
            self._blank_functions = n
            synth = f"check_{stem}" if n == 1 else f"check_{stem}_{n}"
            name = self.namer.name_of("func", synth)
            prefix = "// 编译期断言：常量值与生成的字符串表一致\n"
        elif go_name == "init":
            # Go 允许一个包里有很多 `func init()`，X 的模块级函数必须唯一。
            # 用文件名区分，并用 `// @init` 标明“模块加载时执行”，顺序就是
            # 声明顺序（Go 按文件名顺序执行，翻译也按文件名排序）。
            stem = re.sub(r"[^0-9A-Za-z_]", "_", self.filename.rsplit(".", 1)[0])
            n = getattr(self, "_module_inits", 0) + 1
            self._module_inits = n
            synth = f"initialize_{stem}" if n == 1 else f"initialize_{stem}_{n}"
            name = self.namer.name_of("func", synth)
            prefix = "// @init\n"
        else:
            name = self.namer.func_name(go_name)
            # 测试入口（TestXxx / BenchmarkXxx / FuzzXxx / ExampleXxx）单独标记，
            # 运行器靠这个标记收集用例；名字仍按普通函数规则小写加下划线。
            prefix = self._test_marker(go_name)

        self.locals = self._param_names(params_node)
        self.reset_locals()
        type_params = self._type_params_decl(field(node, "type_parameters"))
        self.named_results = self._named_results(result)
        # 命名返回值在函数体里是普通局部变量，裸名必须走同一张重命名表
        self.locals.update(raw for raw, _ in self.named_results_raw)

        # 测试文件里的所有声明都不属于包对外 API
        exp = self._export(go_name)
        w = Writer()
        ret = f" -> {self.result_type(result)}" if ret_needed(result) else ""
        head = (f"{prefix}{exp}function {name}{type_params}"
                f"({self._params_inline(params_node)}){ret}")
        if body is None:
            # 只有声明的函数（汇编实现 / 外部符号 / 链接名转发）：
            # 声明成 external，别生成一个空函数体假装有实现
            w.line(f"{head}")
            self.named_results = []
            return w.text()
        if _empty_block(body):
            # `func f() {}`：空函数体写成一行，别留三行空壳
            w.line(f"{head} {{ }}")
            self.named_results = []
            return w.text()
        w.line(f"{head} {{")
        w.push()
        for nm, ty, _ in self.named_results:
            if nm is not None:
                w.line(f"let mutable {nm}: {ty}")
        if any(nm is not None for nm, _, _ in self.named_results):
            w.line("")
        self._block_into(w, body)
        w.pop()
        w.line("}")
        self.named_results = []
        return w.text()

    def _export(self, go_name: str) -> str:
        """Go 大写名 = 公开 → export；测试文件里的声明默认不导出。

        例外：包内测试里被外部测试模块（package foo_test）引用的名字必须
        导出，否则 `foo::HighPrecisionTime` 跨模块不可见。这些名字由
        run.py 扫描外部测试的选择器得到。
        """
        if self.test_mode == "internal":
            return "export " if go_name in self.test_export_names else ""
        if self.test_mode:
            return ""
        return exported(go_name)

    def _test_marker(self, go_name: str) -> str:
        """Go 测试入口 → 源码注释标记。非测试函数返回空串。

        X 的解析器还没有 `test` 关键字（那属于编译器侧），而仓库既有的集成
        测试用 `// @test` 注释标记用例，所以这里沿用同一约定：注释不改变
        语法，运行器可以按行扫描收集。
        """
        if not self.test_mode:
            return ""
        if re.match(r"(Test|Benchmark|Fuzz|Example)[A-Z0-9_]", go_name) \
                or go_name in ("Example", "TestMain"):
            return f"// @test {go_name}\n"
        return ""

    def _named_results(self, result: Node | None) -> list[tuple[str | None, str, Node | None]]:
        """命名返回值 → (X 名字 | None, X 类型, Go 类型节点)。

        Go 允许把返回值名字写成 `_`（`func f() (_ E, _ bool)`），意思是
        “有名字，但不能在函数体里引用”。这种结果不产生局部变量（重复的
        `let mutable _` 没有意义），裸 `return` 时按类型的零值返回。
        """
        self.named_results_raw: list[tuple[str, str]] = []
        if result is None or result.type != "parameter_list":
            return []
        out = []
        for p in result.named_children:
            if p.type != "parameter_declaration":
                continue
            ty = field(p, "type")
            names = [c for c in p.named_children if c.type == "identifier" and c is not ty]
            for n in names:
                raw = txt(n, self.src)
                ty_text = self.type_text(ty) if ty is not None else "any"
                if raw == "_":
                    out.append((None, ty_text, ty))
                    continue
                self.named_results_raw.append((raw, raw))
                out.append((self.local_name(raw), ty_text, ty))
        return out

    def _type_params_decl(self, node: Node | None) -> str:
        if node is None:
            return ""
        parts = []
        for p in named(node):
            if p.type != "type_parameter_declaration":
                continue
            names = [txt(c, self.src) for c in p.named_children
                     if c.type == "identifier" and c is not field(p, "type")]
            ty = field(p, "type")
            for n in names:
                if ty is not None:
                    parts.append(f"{n}: {self._constraint(ty)}")
                else:
                    parts.append(n)
        return "<" + ", ".join(parts) + ">" if parts else ""

    def _constraint(self, node: Node) -> str:
        if node.type == "type_constraint":
            return self._constraint(node.named_children[0]) if node.named_children else "any"
        if node.type == "negated_type":
            return self.type_text(node.named_children[-1])
        if node.type in ("type_identifier", "qualified_type"):
            return self.type_text(node)
        return self.type_text(node)

    def _method(self, node: Node) -> str:
        recv = field(node, "receiver")
        recv_name = None
        recv_type = None
        recv_ptr = False
        recv_blank = False
        if recv is not None:
            for p in recv.named_children:
                for c in p.named_children:
                    if c.type == "identifier" and recv_name is None and not recv_blank:
                        recv_name = txt(c, self.src)
                        if recv_name == "_":
                            # 空白接收者在 Go 里不可引用；当成没有接收者名字，
                            # 否则函数体里的 `_` 会被误写成 `this`。
                            recv_name = None
                            recv_blank = True
                    elif c.type in ("type_identifier",):
                        recv_type = txt(c, self.src)
                    elif c.type == "pointer_type" and c.named_children:
                        recv_ptr = True
                        recv_type = txt(c.named_children[0], self.src)
                    elif c.type == "generic_type":
                        recv_type = txt(c.named_children[0], self.src)

        type_name = self.namer.type_name(recv_type) if recv_type else "any"
        name = self.namer.method_name(txt(field(node, "name"), self.src), recv_type)

        params_node = field(node, "parameters")
        result = field(node, "result")
        body = field(node, "body")

        self.locals = self._param_names(params_node)
        self.reset_locals()
        self.named_results = self._named_results(result)
        # 命名返回值在方法体里也是普通局部变量
        self.locals.update(raw for raw, _ in self.named_results_raw)
        self.receiver = recv_name
        self.receiver_type = recv_type
        self.receiver_fields = set(self.symbols.field_order(self.pkg_path, recv_type))\
            if recv_type else set()

        # Go 方法总能修改接收者的字段，统一用 &mutable Self
        plist = self._params_inline(params_node)
        ret = f" -> {self.result_type(result)}" if ret_needed(result) else ""

        w = Writer()
        head = f"function {type_name}::{name}({plist}){ret}"
        if body is None:
            w.line(head)
            self.named_results = []
            self.receiver = None
            self.receiver_fields = set()
            return w.text()
        if _empty_block(body):
            w.line(f"{head} {{ }}")
            self.named_results = []
            self.receiver = None
            self.receiver_fields = set()
            return w.text()
        w.line(f"{head} {{")
        w.push()
        for nm, ty, _ in self.named_results:
            if nm is not None:
                w.line(f"let mutable {nm}: {ty}")
        if any(nm is not None for nm, _, _ in self.named_results):
            w.line("")
        self._block_into(w, body)
        w.pop()
        w.line("}")
        self.named_results = []
        self.receiver = None
        self.receiver_fields = set()
        return w.text()

    # —— 类型声明 ——

    def _type_decl(self, node: Node) -> str:
        parts = []
        for spec in named(node):
            if spec.type == "type_spec":
                parts.append(self._type_spec(spec))
            elif spec.type == "type_alias":
                parts.append(self._type_spec(spec, alias=True))
        return "\n\n".join(p for p in parts if p)

    def _type_spec(self, spec: Node, alias: bool = False) -> str:
        name_node = field(spec, "name") or spec.named_children[0]
        ty_node = field(spec, "type") or spec.named_children[-1]
        name = self.namer.type_name(txt(name_node, self.src))
        tparams = self._type_params_decl(field(spec, "type_parameters"))

        # `type uint uint`：builtin 包用同名写法做文档；这其实是「预声明类型」，
        # 直接写它的 X 类型，而不是 `type Uint = Uint` 这种自指。
        if ty_node.type in ("type_identifier", "identifier") \
                and txt(ty_node, self.src) == txt(name_node, self.src):
            raw = txt(ty_node, self.src)
            base = PRIMITIVE.get(raw)
            if base is not None:
                return f"type {name} = {base}"
            # `uint` 在 PRIMITIVE 里；自定义包里的 `type T T` 不可能出现，
            # 走到这里时按 X 的同名接口处理（无字段的特质）。
            return f"type {name} = {self.type_text(ty_node)}"

        prefix = self._export(txt(name_node, self.src))
        if ty_node.type == "struct_type":
            return self._record(prefix, name, tparams, ty_node,
                                txt(name_node, self.src))
        if ty_node.type == "interface_type":
            return self._trait(prefix, name, ty_node)
        return f"{prefix}type {name}{tparams} = {self.type_text(ty_node)}"

    def _record(self, prefix: str, name: str, tparams: str, node: Node,
                owner: str | None = None) -> str:
        w = Writer()
        body = node.named_children[0] if node.named_children else None
        fields = [f for f in named(body) if f.type == "field_declaration"]
        if not fields:
            # `type S struct{}` / 只有注释的空结构体：写成空记录，
            # 不塞占位字段。Go 里这类类型是真实类型（常作方法集合的载体）。
            return f"{prefix}type {name}{tparams} = {{ }}"
        w.line(f"{prefix}type {name}{tparams} = {{")
        w.push()
        wrote = False
        blank = 0
        for f in fields:
            ty_node = field(f, "type")
            if ty_node is None and f.named_children:
                ty_node = f.named_children[-1]
            ty = self.type_text(ty_node) if ty_node is not None else "any"
            names = [c for c in f.named_children if c.type == "field_identifier"]
            if not names:
                # 嵌入字段：用类型名作字段名（与字面量处同一套命名）
                fname = self.namer.field_name(
                    txt(ty_node, self.src).lstrip("*").split(".")[-1], owner)
                w.line(f"{fname}: {ty},")
                wrote = True
                continue
            for n in names:
                raw = txt(n, self.src)
                if raw == "_":
                    # 同一记录里的多个空白字段不能都叫 `_`：按出现顺序编号。
                    blank += 1
                    fname = f"unused_{blank}"
                else:
                    fname = self.namer.field_name(raw, owner)
                w.line(f"{fname}: {ty},")
                if n.type == "field_identifier" and n.next_named_sibling is not None \
                        and n.next_named_sibling.type == "comment":
                    w.line("  " + txt(n.next_named_sibling, self.src))
                wrote = True
        if not wrote:
            w.line("_unused: unit,")
        w.pop()
        w.line("}")
        return w.text()

    def _trait(self, prefix: str, name: str, node: Node) -> str:
        w = Writer()
        # interface_type 的成员直接挂在节点上，没有单独的 body 节点
        elems = [m for m in named(node)
                 if m.type in ("method_elem", "method_spec", "type_elem")]
        embeds = [self._elem_name(m) for m in elems if m.type == "type_elem"]
        # `interface{ comparable }` 是 Go 的自我约束写法；翻成
        # `trait Comparable extends Comparable` 会变成自继承，读起来是错的。
        embeds = [e for e in embeds if e != name]
        methods = [m for m in elems if m.type != "type_elem"]
        ext = f" extends {', '.join(embeds)}" if embeds else ""
        if not methods:
            w.line(f"{prefix}trait {name}{ext} {{ }}")
            return w.text()
        w.line(f"{prefix}trait {name}{ext} {{")
        w.push()
        for i, m in enumerate(methods):
            mn = field(m, "name") or m.named_children[0]
            params = self._params_inline(field(m, "parameters"))
            result = field(m, "result")
            if result is None:
                # 接口方法的返回值没有字段名，取参数表之后的第一个命名子节点
                seen = False
                for c in m.named_children:
                    if c is field(m, "parameters"):
                        seen = True
                        continue
                    if seen and c.type != "comment":
                        result = c
                        break
            ret = f" -> {self.result_type(result)}" if ret_needed(result) else ""
            w.line(f"function {self.namer.method_name(txt(mn, self.src), name)}"
                   f"({params}){ret}")
            if i != len(methods) - 1:
                w.line("")
        w.pop()
        w.line("}")
        return w.text()

    # —— 顶层 const / var ——

    def _const_decl(self, node: Node) -> str:
        items = specs(node, "const_spec")
        if len(items) > 1:
            return self._const_group(node, items)
        w = Writer()
        iota = 0
        prev_val: Node | None = None
        prev_ty: Node | None = None
        for spec in specs(node, "const_spec"):
            names = [c for c in spec.named_children if c.type == "identifier"]
            ty_node = field(spec, "type")
            val = field(spec, "value")
            if val is None:
                val = prev_val
            else:
                prev_val = val
            if ty_node is None:
                ty_node = prev_ty
            else:
                prev_ty = ty_node
            for n in names:
                raw = txt(n, self.src)
                if raw == "_":
                    # 空白常量只为跳过 iota 占位；值已展开，声明本身没有意义。
                    continue
                nm = self.namer.const_name(raw)
                ty = f": {self.type_text(ty_node)}" if ty_node is not None else ""
                value = self._iota(val, iota) if val is not None else str(iota)
                w.line(f"{self._export(raw)}const {nm}{ty} = {value}")
            iota += 1
        return w.text()

    def _const_group(self, node: Node, specs: list[Node]) -> str:
        """>1 条常量用 `const ( ... )` 分组，保留 iota 语义。

        分组的 `export` 写在组上（`export const ( ... )`）。Go 允许同一组里
        有的导出、有的不导出，X 的组只有一种可见性，所以混合组拆成两个：
        导出的在前，包内的在后。iota 的值在翻译时已经全部展开成字面量，
        拆组不改变任何常量的值。
        """
        entries: list[tuple[str, str, str, bool]] = []
        iota = 0
        prev_val: Node | None = None
        prev_ty: Node | None = None
        for spec in specs:
            names = [c for c in spec.named_children if c.type == "identifier"]
            ty_node = field(spec, "type")
            val = field(spec, "value")
            if val is None:
                val = prev_val
            else:
                prev_val = val
            if ty_node is None:
                ty_node = prev_ty
            else:
                prev_ty = ty_node
            value = self._iota(val, iota) if val is not None else str(iota)
            ty = f": {self.type_text(ty_node)}" if ty_node is not None else ""
            for n in names:
                raw = txt(n, self.src)
                if raw == "_":
                    continue
                entries.append((raw, self.namer.const_name(raw), ty, value))
            iota += 1

        if not entries:
            return ""
        if len(entries) == 1:
            raw, nm, ty, value = entries[0]
            return f"{self._export(raw)}const {nm}{ty} = {value}"

        exported = [e for e in entries if self._export(e[0])]
        internal = [e for e in entries if not self._export(e[0])]
        blocks: list[str] = []
        for prefix, group in (("export ", exported), ("", internal)):
            if not group:
                continue
            w = Writer()
            w.line(f"{prefix}const (")
            w.push()
            for _, nm, ty, value in group:
                w.line(f"{nm}{ty} = {value}")
            w.pop()
            w.line(")")
            blocks.append(w.text())
        return "\n\n".join(blocks)

    def _iota(self, val: Node | None, iota: int) -> str:
        if val is None:
            return str(iota)
        text = self.expr(val)
        if not re.search(r"\biota\b", text):
            return text
        if text.strip() == "iota":
            return str(iota)
        return re.sub(r"\biota\b", str(iota), text)

    def _var_decl(self, node: Node, embed: list[str] | None = None) -> str:
        w = Writer()
        for spec in specs(node, "var_spec"):
            names = [c for c in spec.named_children if c.type == "identifier"]
            ty_node = field(spec, "type")
            val = field(spec, "value")
            ty = f": {self.type_text(ty_node)}" if ty_node is not None else ""
            if embed:
                # `//go:embed` 指令：整个声明换成 embed 表达式，类型由内容推断
                expr = _embed_expr(embed, ty_node, self.src)
                for n in names:
                    raw = txt(n, self.src)
                    w.line(f"{self._export(raw)}let "
                           f"{self.namer.var_name(raw)} = {expr}")
                embed = []
                continue
            if val is None and ty_node is not None:
                # 顶层 `var x T` 的零值要显式写出，可读性优于悬空声明
                v = self.zero_value(ty_node)
            elif val is not None and txt(val, self.src).strip() == "nil" and ty_node is not None:
                v = self.zero_value(ty_node)
            else:
                v = self.expr(val) if val is not None else "None"
            for n in names:
                raw = txt(n, self.src)
                w.line(f"{self._export(raw)}let {self.namer.var_name(raw)}{ty} = {v}")
        return w.text()


# —————————————————���———————— 工具函数 ——————————————————————————


# unsafe 包在 X 里是语言原生能力，不需要 import
_UNSAFE_SELECTOR = {
    "Pointer": "`*mutable unit`",
    "Sizeof": "memory size of",
    "Alignof": "memory alignment of",
    "Offsetof": "memory offset of",
}


def _unsafe_call(name: str, args: list[str], g: "GoToX") -> str:
    g.uses_unsafe = True
    ps = ", ".join(args)
    if name == "Pointer":
        return f"({ps} as `*mutable unit`)"
    if name == "Add":
        # unsafe.Add(ptr, len)：指针按字节偏移，X 里写成 `ptr + len`
        # （SPEC 设计 §3.5 的指针运算形式）。偏移量不是原子表达式时加括号，
        # 否则 `ptr + a | b` 会被读成 `(ptr + a) | b`。
        if len(args) == 2:
            off = args[1]
            if not re.fullmatch(r"[\w.\[\]`&*()]+", off) or " " in off:
                off = f"({off})"
            return f"({args[0]} + {off})"
        return f"unsafe {{ add({ps}) }}"
    # Sizeof / Alignof / Offsetof：语言原语，不包 unsafe 块
    if name == "Sizeof":
        return f"memory size of {ps}"
    if name == "Alignof":
        return f"memory alignment of {ps}"
    if name == "Offsetof":
        return f"memory offset of {ps}"
    # Slice / SliceData / String / StringData：X 原生能力，小写函数名 + unsafe 块
    return f"unsafe {{ {snake(name)}({ps}) }}"


def _embed_patterns(spec: str) -> list[str]:
    """`//go:embed` 后面的一串模式（带引号的原样保留引号内容）。"""
    out: list[str] = []
    for m in re.finditer(r'"((?:[^"\\]|\\.)*)"|(\S+)', spec):
        if m.group(1) is not None:
            out.append(m.group(1).encode().decode("unicode_escape"))
        else:
            out.append(m.group(2))
    return out


def _embed_expr(patterns: list[str], ty_node: Node | None, src: bytes) -> str:
    """按被嵌入内容的类型选动词：string → file，[]byte → bytes，其余 → files。"""
    raw_ty = txt(ty_node, src) if ty_node is not None else ""
    if not patterns:
        return "None"
    if raw_ty == "string":
        return f'embed file "{_quote(patterns[0])}"'
    if raw_ty in ("[]byte", "[]uint8"):
        return f'embed bytes "{_quote(patterns[0])}"'
    if len(patterns) > 1 or any(ch in patterns[0] for ch in "*?["):
        joined = ", ".join(f'"{_quote(p)}"' for p in patterns)
        return f"embed files ({joined})"
    single = patterns[0]
    if single.endswith("/") or single == ".":
        return f'embed directory "{_quote(single.rstrip("/") or ".")}"'
    return f'embed file "{_quote(single)}"'


def _quote(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"')


def exported(go_name: str) -> str:
    """Go 大写名 = 公开 → export；方法名不可导出，只在顶层用。"""
    return "export " if go_name[:1].isupper() else ""


def exported_var(go_name: str) -> str:
    return "export " if go_name[:1].isupper() else ""


def _returns_tuple(node: Node) -> bool:
    """右侧是否为「单个多返回值」表达式（调用/类型断言/接收/索引）。"""
    if node.type == "parenthesized_expression" and node.named_children:
        return _returns_tuple(node.named_children[0])
    return node.type in ("call_expression", "type_assertion_expression",
                         "index_expression", "unary_expression")


def _stmts(body: Node | None) -> list[Node]:
    if body is None:
        return []
    if body.type == "statement_list":
        return [c for c in body.named_children if c.type != "comment"] or list(body.named_children)
    return [body]


def ret_needed(result: Node | None) -> bool:
    """`func f()` 与 `func f()` 无返回值；`func f() (a int)` 有。"""
    if result is None:
        return False
    if result.type == "parameter_list":
        return any(p.type == "parameter_declaration" for p in result.named_children)
    return True


def lower_first(name: str) -> str:
    return name[0].lower() + name[1:] if name else name


def _empty_block(block: Node | None) -> bool:
    """函数体完全为空（连注释都没有）。带注释的空壳保留原样，注释不能丢。"""
    if block is None:
        return False
    for c in block.named_children:
        if c.type == "statement_list":
            if c.named_children:
                return False
        elif c.type == "comment":
            return False
    return True


_ATOMIC_NODES = {
    "identifier", "int_literal", "float_literal", "imaginary_literal",
    "rune_literal", "interpreted_string_literal", "raw_string_literal",
    "true", "false", "nil", "selector_expression", "index_expression",
    "call_expression", "type_assertion_expression", "parenthesized_expression",
    "slice_expression", "type_instantiation_expression", "signature_expression",
    "iota", "blank_identifier",
}


def _atomic(node: Node, src: bytes) -> bool:
    """表达式在 `as` 左侧不需要加括号（`as` 比二元运算符绑定得紧）。"""
    if node.type in _ATOMIC_NODES:
        return True
    # `&x` 是地址取值：`&x as T` 读作 `&(x as T)`，所以只有整块是取地址时才算原子
    if node.type == "unary_expression":
        return txt(node, src).startswith("&")
    return False


def _single_group(text: str) -> bool:
    if not (text.startswith("(") and text.endswith(")")):
        return False
    depth = 0
    for i, ch in enumerate(text):
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth == 0 and i != len(text) - 1:
                return False
    return depth == 0


def indent_block(text: str, levels: int = 1) -> str:
    pad = INDENT * levels
    return "\n".join(pad + ln if ln else ln for ln in text.splitlines())


def json_quote(s: str) -> str:
    return json.dumps(s, ensure_ascii=False)
