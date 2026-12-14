"""为 `//go:generate` / cmd/dist 生成的常量写一份 X 侧声明。

Go 源码树里有些包里引用的常量（如 internal/buildcfg 的 defaultGOOS、
defaultGOARCH、version）来自 `cmd/dist` 在构建时生成的 zbootstrap.go，
源码 tar 包中没有这个文件。这里按 Go 的生成逻辑
（cmd/dist/buildruntime.go + build.go 的默认值）把它们补成 X 声明。
"""

from __future__ import annotations

import re

# (包路径, Go 名字) → (X 类型, X 值)
# 值取 cmd/dist 在无环境变量时的默认值；GOOS/GOARCH 由编译期条件决定。
GENERATED: dict[tuple[str, str], tuple[str, str]] = {
    ("internal/buildcfg", "DefaultGO386"): ("string", '"sse2"'),
    ("internal/buildcfg", "DefaultGOAMD64"): ("string", '"v1"'),
    ("internal/buildcfg", "DefaultGOARM"): ("string", '"7"'),
    ("internal/buildcfg", "DefaultGOARM64"): ("string", '"v8.0"'),
    ("internal/buildcfg", "DefaultGOMIPS"): ("string", '"hardfloat"'),
    ("internal/buildcfg", "DefaultGOMIPS64"): ("string", '"hardfloat"'),
    ("internal/buildcfg", "DefaultGOPPC64"): ("string", '"power8"'),
    ("internal/buildcfg", "DefaultGORISCV64"): ("string", '"rva20u64"'),
    ("internal/buildcfg", "defaultGOEXPERIMENT"): ("string", '""'),
    ("internal/buildcfg", "defaultGO_EXTLINK_ENABLED"): ("string", '""'),
    ("internal/buildcfg", "defaultGO_LDSO"): ("string", '""'),
    ("internal/buildcfg", "version"): ("string", '"go1.27.5"'),
    ("internal/buildcfg", "DefaultGOFIPS140"): ("string", '"off"'),
    ("internal/buildcfg", "DefaultCGO_ENABLED"): ("string", '""'),
    # runtime.GOOS / runtime.GOARCH 在构建时取值，导入 runtime 会造成环：
    # 平台名改用编译期条件，与 build tag 的语义一致。
    ("internal/buildcfg", "defaultGOOS"): ("string", "_default_goos()"),
    ("internal/buildcfg", "defaultGOARCH"): ("string", "_default_goarch()"),
}

_PLATFORMS = [
    "aix", "android", "darwin", "dragonfly", "freebsd", "illumos", "ios",
    "js", "linux", "netbsd", "openbsd", "plan9", "solaris", "wasip1", "windows",
]
_ARCHES = [
    "386", "amd64", "arm", "arm64", "loong64", "mips", "mips64", "mips64le",
    "mipsle", "ppc64", "ppc64le", "riscv64", "s390x", "wasm",
]


def declarations(pkg: str, present: set[str], const_name) -> str:
    """返回该包缺失的生成常量声明（已存在的跳过）。

    const_name 是包自己的 Namer.const_name，保证生成常量和包内其它常量
    用同一套拼写（`defaultGOOS` → `DEFAULT_GOOS`），不会出现声明和引用
    两种写法对不上的情况。
    """
    lines: list[str] = []
    for (p, name), (ty, value) in sorted(GENERATED.items()):
        if p != pkg or name in present:
            continue
        if not lines:
            lines.append("// 来自 cmd/dist 生成的 zbootstrap.go"
                         "（原理：cmd/dist/buildruntime.go）")
        lines.append(f"export const {const_name(name)} = {value}")

    if pkg == "internal/buildcfg":
        if lines:
            lines.append("")
        lines.extend(_host_functions().splitlines())

    return "\n".join(lines).rstrip()


def _pick(fn: str, keyword: str, names: list[str]) -> list[str]:
    out = ["// 编译期平台名；与 when 条件一样由编译目标决定"]
    out.append(f"function {fn}() -> string {{")
    for n in names:
        out.append(f"    when {keyword} is {n} {{")
        out.append(f'        return "{n}"')
        out.append("    }")
    out.append('    return ""')
    out.append("}")
    return out


def _host_functions() -> str:
    """runtime.GOOS / runtime.GOARCH 的编译期等价物。"""
    lines = _pick("_default_goos", "platform", _PLATFORMS)
    lines.append("")
    lines.extend(_pick("_default_goarch", "architecture", _ARCHES))
    return "\n".join(lines)
