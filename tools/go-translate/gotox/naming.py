"""Go 标识符 → X 标识符。

命名规则（用户指定）：
  - 变量（含结构体字段、参数、局部变量）：小写 + 下划线   StartLine → start_line
  - 常量：大写 + 下划线                                   TypeReg   → TYPE_REG
  - 函数 / 方法：小写 + 下划线                            Encode    → encode
  - 类型：驼峰                                            reader    → Reader

包名不编进符号名 —— X 的模块系统已经是命名空间：
  import std.crypto.sha256 后写  sha256::sum256(...)
只有模块末段重名时才用全路径拼别名（std.math/rand → math_rand）。
"""

from __future__ import annotations

import re

# X 的关键字（与 x-lexer 的关键字表一致，外加本方案新增的）
X_KEYWORDS = {
    "let", "mut", "mutable", "val", "var", "const", "constant",
    "function", "async", "await", "return", "yield",
    "if", "then", "else", "when", "is", "as", "for", "each", "in", "while",
    "loop", "break", "continue", "match", "eq", "ne",
    "type", "class", "struct", "trait", "interface", "implement", "implements",
    "abstract", "virtual", "override", "final", "enum", "record",
    "effect", "module", "internal", "import", "export", "public", "private",
    "protected", "static",
    "try", "catch", "finally", "throw", "throws", "defer", "with", "perform",
    "handle", "operation", "given", "needs", "concurrently", "together",
    "race", "atomic", "retry", "timeout", "wait", "use",
    "and", "or", "not", "extends", "super", "where", "true", "false",
    "self", "Self", "constructor", "unsafe",
    # 本方案新增（短语关键字：只在 `jump to` / `memory size of` 等短语里生效，
    # 不作为普通标识符的保留字，避免 Size()、file 变量被迫改名）
    "yields",
    "new", "null", "extern", "external", "foreign",
}

# 短语关键字：单独出现时可以是标识符
PHRASE_WORDS = {"jump", "to", "label", "platform", "architecture", "embed",
                "file", "directory", "bytes", "memory", "size", "offset",
                "alignment", "unit"}

# 与 X 关键字冲突时改用同义的自然语言词
SYNONYMS = {
    "new": "create",
    "delete": "remove",
    "match": "matching",
    "null": "null_value",
    "type": "kind",
    "class": "class_of",
    "module": "module_info",
    "import": "import_",
    "export": "export_",
    "record": "record_",
    "loop": "loop_",
    "self": "self_value",
    # Go 里合法、X 里是关键字的小写标识符（多由 CamelCase 降为小写后撞上）
    "val": "value",
    "var": "variable",
    "mut": "mutator",
    "eq": "equal",
    "ne": "not_equal",
    "implements": "does_implement",
    "protected": "is_protected",
    "struct": "structure",
    "final": "final_value",
    "virtual": "virtual_server",
}

# Go 允许在包里声明与预声明类型同名的类型（`math/big.Float`、`net.Error`、
# `internal/poll.String`），这些名字在 X 里和语言自带的 `Float`（包装浮点）、
# `String`（包装字符串）、`Error`（错误特质）撞名：同一个模块里一个裸名只能
# 指一个东西，翻译出来就会有歧义。给包内声明加 `Value` 后缀，读作“这个包的
# 错误值/浮点值类型”，预声明名字保持原义。
RESERVED_TYPE_NAMES = {
    "Error": "ErrorValue",
    "Float": "FloatValue",
    "String": "StringValue",
    "Integer": "IntegerValue",
    "Boolean": "BooleanValue",
    "Character": "CharacterValue",
    "Unit": "UnitType",
    "Any": "AnyType",
    "Never": "NeverType",
    "Dynamic": "DynamicType",
}

# 同一个 Go 名字在不同种类里需要不同的自然语言词
KIND_SYNONYMS = {
    ("method", "timeout"): "timed_out",
    ("func", "timeout"): "timed_out",
    ("field", "timeout"): "time_limit",
    ("var", "timeout"): "time_limit",
    ("method", "wait"): "wait_for",
    ("func", "wait"): "wait_for",
    ("field", "wait"): "wait_time",
    ("var", "wait"): "wait_time",
    ("method", "use"): "mark_used",
    ("func", "use"): "consume",
    ("field", "use"): "usage",
    ("var", "use"): "usage",
    ("method", "interface"): "as_interface",
    ("func", "interface"): "as_interface",
    ("field", "interface"): "interface_value",
    ("var", "interface"): "interface_value",
}


def snake(name: str) -> str:
    """Encode -> encode, ParseInt -> parse_int, isNaN -> is_nan, URLPath -> url_path.

    非 ASCII 字母（Go 里常见希腊字母，如 `γ2`、`η`）必须原样保留：早先的
    纯 ASCII 正则会把 `γ2` 变成 `2`，生成 `p.2` 这种非法字段。
    """
    if not name:
        return name
    out = []
    for part in re.finditer(
            r"[A-Z]+(?![a-z])|[A-Z][a-z0-9]*|[a-z0-9]+|[^\W\d_][\w]*", name):
        # 缩写词后接小写尾（IOError）：拆成 IO + Error
        out.append(part.group(0))
    # 结尾的孤立大写字母与前一段合并（Na + N → NaN）
    merged: list[str] = []
    for tok in out:
        if merged and len(tok) == 1 and tok.isupper() and merged[-1][-1].islower():
            merged[-1] += tok
        else:
            merged.append(tok)
    joined = "_".join(merged)
    joined = re.sub(r"(?<=[A-Z])(?=_[0-9])_", "", joined)
    text = re.sub(r"_+", "_", joined.lower()).strip("_")
    return text or name.lower()


def shouting(name: str) -> str:
    """TypeReg → TYPE_REG, MaxInt64 → MAX_INT64, ID → ID."""
    return snake(name).upper()


def pascal(name: str) -> str:
    """encoder → Encoder；binaryMarshaler → BinaryMarshaler；_func → Func。"""
    if not name:
        return name
    name = name.lstrip("_")
    if not name:
        return "_"
    return name[0].upper() + name[1:]


def safe_ident(name: str, kind: str | None = None) -> str:
    syn = KIND_SYNONYMS.get((kind, name)) if kind is not None else None
    if syn is not None:
        return syn
    if name in X_KEYWORDS:
        syn = SYNONYMS.get(name)
        if syn is not None:
            return syn
        return name + "_"
    return name


def module_alias(pkg_path: str, all_paths: list[str]) -> str:
    """包路径 → 模块别名：末段；末段重名时用全路径拼下划线。"""
    last = pkg_path.rsplit("/", 1)[-1]
    last = re.sub(r"[^0-9A-Za-z_]", "_", last)
    clashes = [p for p in all_paths
               if p != pkg_path and p.rsplit("/", 1)[-1] == pkg_path.rsplit("/", 1)[-1]]
    if clashes:
        return re.sub(r"[^0-9A-Za-z_]", "_", pkg_path.replace("/", "_"))
    if last in X_KEYWORDS:
        return last + "_module"
    return last


def qualifier_like(name: str) -> bool:
    """名字是否看起来像被误用的包限定符（如 unsafe_module）。"""
    return name.endswith("_module")


class Namer:
    """一个包的命名上下文。

    同一包里 Go 允许 `Grow` 与 `grow` 共存；小写化后会撞名，所以每个包里
    维护一张 (种类, Go 名) → X 名 的表，撞名时加 `_` 后缀。
    """

    def __init__(self, pkg_path: str, all_paths: list[str],
                 declared: dict[str, set[str]] | None = None):
        self.pkg_path = pkg_path
        self.alias = module_alias(pkg_path, all_paths)
        self.declared = declared or {}
        self.table: dict[tuple, str] = {}
        self.ns: dict[str, dict[str, str]] = {}

    def preseed(self, symbols, pkg_path: str) -> None:
        """先给导出符号占位，避免未导出的小写同名者抢走干净名字。"""
        funcs, types, consts, vars_ = [], [], [], []
        for (p, n), k in symbols.kinds.items():
            if p != pkg_path:
                continue
            ({"func": funcs, "type": types, "const": consts, "var": vars_}[k]).append(n)
        methods = [(ty, m) for (p, ty), ms in symbols.methods.items()
                   if p == pkg_path for m in ms]
        fields = [(ty, f) for (p, ty), fs in symbols.fields.items()
                  if p == pkg_path for f in fs]

        def order(names):
            # 导出优先，其余按字母序，保证确定性
            return sorted(names, key=lambda s: (not s[:1].isupper(), s))

        for n in order(types):
            self.name_of("type", n)
        for n in order(funcs):
            self.name_of("func", n)
        for n in order(consts):
            self.name_of("const", n)
        for n in order(vars_):
            self.name_of("var", n)
        for ty, m in sorted(methods, key=lambda x: (not x[1][:1].isupper(), x)):
            self.name_of("method", m, ty)
        for ty, f in sorted(fields, key=lambda x: (not x[1][:1].isupper(), x)):
            self.name_of("field", f, ty)

    def name_of(self, kind: str, go_name: str, owner: str | None = None) -> str:
        key = (kind, owner, go_name)
        if key in self.table:
            return self.table[key]
        base = {
            "type": safe_ident(pascal(go_name)),
            "func": safe_ident(snake(go_name), "func"),
            "method": safe_ident(snake(go_name), "method"),
            "const": safe_ident(shouting(go_name)),
            "var": safe_ident(snake(go_name), "var"),
            "field": safe_ident(snake(go_name), "field"),
        }[kind]
        # 只有 Go 里大写开头的声明才会和 X 的预声明类型撞名：小写的
        # `error` / `string` / `float` 是 Go 的预声明类型本身（builtin 包），
        # 它们正是要映射成 `Error` / `string` / `float` 的那一批，不能改名。
        if kind == "type" and go_name[:1].isupper():
            base = RESERVED_TYPE_NAMES.get(base, base)
        out = base
        # 字段与方法在 Go 里共用同一命名空间（同一类型内不得重名），
        # 小写化后 `Close` 与 `close` 会撞车，所以按类型合并去重。
        if owner is not None and kind in ("field", "method"):
            ns = f"member:{owner}"
        elif owner is not None:
            ns = f"{kind}:{owner}"
        else:
            ns = "top"
        seen = self.ns.setdefault(ns, {})
        while out in seen and seen[out] != go_name:
            out += "_"
        seen.setdefault(out, go_name)
        self.table[key] = out
        return out

    def lookup(self, kind: str, go_name: str) -> str | None:
        """使用点：包内所有类型对该名字的拼法一致时直接取用。"""
        found = {v for (k, owner, n), v in self.table.items()
                 if k == kind and n == go_name and owner is not None}
        if len(found) == 1:
            return found.pop()
        return None

    # —— 顶层符号 ——
    def type_name(self, go_name: str) -> str:
        return self.name_of("type", go_name)

    def func_name(self, go_name: str) -> str:
        return self.name_of("func", go_name)

    def const_name(self, go_name: str) -> str:
        return self.name_of("const", go_name)

    def var_name(self, go_name: str) -> str:
        return self.name_of("var", go_name)

    # —— 成员 ——
    def field_name(self, go_name: str, owner: str | None = None) -> str:
        return self.name_of("field", go_name, owner)

    def method_name(self, go_name: str, owner: str | None = None) -> str:
        return self.name_of("method", go_name, owner)

    def local_name(self, go_name: str, taken: set[str]) -> str:
        """局部变量：小写加下划线，避开关键字与同包顶层符号。"""
        n = safe_ident(snake(go_name), "var")
        if n in taken:
            return n + "_"
        return n
