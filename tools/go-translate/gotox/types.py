"""Go 类型表达式 → X 类型表达式。

X 类型拼写见 docs/src/x-types.md：用完整英文短语，不用缩写。
"""

from __future__ import annotations

from tree_sitter import Node

GOOS = {
    "windows", "linux", "darwin", "freebsd", "netbsd", "openbsd", "solaris",
    "illumos", "dragonfly", "aix", "plan9", "js", "wasip1", "android", "ios",
}

GOARCH = {
    "amd64", "arm64", "386", "arm", "riscv64", "loong64", "ppc64", "ppc64le",
    "s390x", "mips", "mipsle", "mips64", "mips64le", "wasm",
}

# Go 预声明类型 → X
PRIMITIVE = {
    "bool": "boolean",
    "string": "string",
    "byte": "`unsigned 8-bit integer`",
    "uint8": "`unsigned 8-bit integer`",
    "uint16": "`unsigned 16-bit integer`",
    "uint32": "`unsigned 32-bit integer`",
    "uint64": "`unsigned 64-bit integer`",
    "uintptr": "`unsigned 64-bit integer`",
    "int8": "`signed 8-bit integer`",
    "int16": "`signed 16-bit integer`",
    "int32": "`signed 32-bit integer`",
    "int64": "integer",
    "int": "integer",
    # Go 的 uint 是「至少 32 位的无符号整数」，X 的 `unsigned integer` 是
    # 平台相关的无符号整数（parser.rs 的 short form `unsigned integer`），语义一致。
    "uint": "`unsigned integer`",
    "rune": "character",
    "float32": "`32-bit float`",
    "float64": "float",
    "complex64": "`complex 32-bit float`",
    "complex128": "`complex float`",
    "any": "any",           # Go 的任意类型：X 用顶层类型 any
    "error": "Error",       # 标准库 trait
}


def text(node: Node, src: bytes) -> str:
    return src[node.start_byte:node.end_byte].decode("utf-8", "replace")


def type_of(node: Node, src: bytes, namer, imports: dict[str, str]) -> str:
    """把 Go 类型节点翻译成 X 类型文本。

    imports: Go 包别名 → Go 包路径，用于把 fmt.Stringer 变成 FmtStringer。
    """
    t = node.type
    if t == "type_identifier" or t == "identifier":
        name = text(node, src)
        if name in PRIMITIVE:
            return PRIMITIVE[name]
        if name == "error":
            return "Error"
        return namer.type_name(name)

    if t == "qualified_type":
        pkg = text(node.child_by_field_name("package"), src)
        name = text(node.child_by_field_name("name"), src)
        path = imports.get(pkg, pkg)
        from .naming import upper_camel
        return upper_camel(path) + name

    if t == "pointer_type":
        inner = node.child_by_field_name("type") or node.named_children[0]
        # unsafe.Pointer → *mutable ()
        t_inner = text(inner, src)
        if t_inner == "unsafe.Pointer":
            return "*mutable ()"
        return "&" + type_of(inner, src, namer, imports)

    if t == "array_type":
        elem = node.child_by_field_name("element")
        length = node.child_by_field_name("length")
        elem_x = type_of(elem, src, namer, imports)
        if length is None:
            return f"[{elem_x}]"
        return f"[{elem_x}; {text(length, src)}]"

    if t == "slice_type":
        elem = node.child_by_field_name("element")
        return f"[{type_of(elem, src, namer, imports)}]"

    if t == "map_type":
        key = type_of(node.child_by_field_name("key"), src, namer, imports)
        val = type_of(node.child_by_field_name("value"), src, namer, imports)
        return f"{{{key}: {val}}}"

    if t == "channel_type":
        inner = node.child_by_field_name("value") or node.named_children[-1]
        return f"channel {type_of(inner, src, namer, imports)}"

    if t == "function_type":
        params = node.child_by_field_name("parameters")
        result = node.child_by_field_name("result")
        ps = ", ".join(type_of(p, src, namer, imports) for p in params.named_children
                       if p.type not in ("parameter_list",)) if params else ""
        ret = type_of(result, src, namer, imports) if result else "unit"
        return f"({ps}) -> {ret}"

    if t == "generic_type":
        base = text(node.child_by_field_name("type") or node.named_children[0], src)
        args = [type_of(a, src, namer, imports) for a in node.named_children[1:]]
        return f"{namer.type_name(base)}<{', '.join(args)}>"

    if t == "interface_type":
        return "Error"      # 空接口；具体接口另行处理

    if t == "struct_type":
        return "()"         # 匿名结构体，按需展开

    return text(node, src)
