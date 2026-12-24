#!/usr/bin/env python3
"""Coverage mapping for the C toolchain inventory.

``MAPPING`` maps ``common.item_key(item)`` (``group/name``) to a tuple
``(status, x, note)`` where ``status`` is ``covered``, ``gap`` or
``non_goal`` and ``x`` holds ``" / "``-separated X CLI catalog tokens for
covered entries.  Mapping is computed at import time from
``data/c_inventory.json``; every unmapped item defaults to a gap.

Policy: coverage is deliberately conservative.  A checked item needs a real
X CLI token in ``x_cli_catalog.CATALOG`` with the same capability.  X build
and run explicitly forward two validated clang pass-through batches to the
external C compiler argv: (1) -D/-U/-isystem/-nostdinc/-pthread/-pipe/-w/-Wa,/
-Wp,/-L/-Xlinker/-Wl,, and (2) -include/-imacros/-iquote/-idirafter/
-isystem-after/-isysroot/-march=/-mtune=/-mcpu=/-fvisibility= plus the
verbatim boolean flags (-ffreestanding, -fno-builtin, -fcommon, -fno-common,
-fomit-frame-pointer, -fstack-protector*, -fno-stack-protector,
-nostdlibinc, -nobuiltininc, -ffunction-sections, -fdata-sections, -fno-plt,
-pedantic, -Qunused-arguments).  Most other clang driver options
(preprocessing, linking, diagnostics, optimization, targets, code generation)
remain gaps for later implementation waves.  The clang baseline
(zig cc --help) does not list common driver/link flags such as -nostdlib,
-static, -shared, -fPIC/-fPIE, -pie/-no-pie or -rdynamic, so they have no
inventory rows; -E (preprocess only) is intentionally not forwarded and stays
a gap.
Companion binutils groups (ar/ranlib/nm/objdump/strip) are marked
``non_goal`` per doc/x-toolchain-coverage.md sections 2-3 (X is not a
binutils replacement).  ``non_goal`` is otherwise reserved for options that
are clearly outside X's language/dialect scope (C++/Objective-C/Swift,
OpenCL, HLSL/DXC/SPIR-V, CUDA/HIP/SYCL and OpenMP/OpenACC extensions) and
always carries an explicit reason note.
"""

from __future__ import annotations

import pathlib
import sys

if __package__ in (None, "") and str(pathlib.Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import common
import x_cli_catalog

# Explicitly verified counterparts.  Only these items are marked covered.
_COVERED: dict[str, tuple[str, str, str]] = {
    "clang/clang": (
        "covered",
        "x build",
        "Compiler-driver role: x build compiles X source files (C compilation is delegated via --cc); not a drop-in clang/C driver.",
    ),
    "clang/-o": (
        "covered",
        "x build -o",
        "Only the linked executable/output path (x build -o output); not arbitrary compile-only output.",
    ),
    "clang/--version": (
        "covered",
        "x version",
        "Prints the compiler version; X exposes x version (also --version alias).",
    ),
    "clang/-help": (
        "covered",
        "x help",
        "Help output; X exposes x help and x --help/-h.",
    ),
    "clang/-g": (
        "covered",
        "x build -g",
        "Debug info: x build -g/--debug forwards -g to the C compiler (adjusted: no per-level debuginfo knobs).",
    ),
    "clang/--target": (
        "covered",
        "x build --target",
        "Target triple: x build --target (adjusted: only host plus the 5 listed triples are accepted; arbitrary clang target/feature syntax is not).",
    ),
    "clang/-fsyntax-only": (
        "covered",
        "x check",
        "Frontend-only check: x check runs parse, imports, interface check and lowering without emitting C or invoking the C compiler (adjusted: x checks X source, not C).",
    ),
    "clang/-c": (
        "covered",
        "x build -c",
        "Adjusted: clang -c stops after preprocessing/compile/assemble; x build -c generates C23 and invokes the external C compiler with -c to produce an object file (no link), default <base>.o (also --compile-only).",
    ),
    "clang/-S": (
        "covered",
        "x build -S",
        "Adjusted: clang -S stops after preprocessing and compilation; x build -S has the external C compiler compile the generated C23 to assembly .s (no link), default <base>.s (also --emit-asm).",
    ),
    "clang/-###": (
        "covered",
        "x build -n",
        "Adjusted: clang -### prints the commands without running them; x build -n/--dry-run runs the frontend and codegen, prints the C compiler command line, and neither executes it nor writes outputs.",
    ),
    "clang/-v": (
        "covered",
        "x build -v",
        "Adjusted: clang -v shows commands to run with verbose output; x build -v/--verbose prints `compile <file>: <C compiler command line>` as each build runs.",
    ),
    "clang/-I": (
        "covered",
        "x build -I / x check -I / x run -I / x test -I",
        "Adjusted: clang -I adds a C header include search directory; X -I adds an X module import search directory (searched before the stdlib roots). C include paths use --cflags or the separate -isystem pass-through; -I is not overloaded for C.",
    ),
    "clang/-D": (
        "covered",
        "x build -D / x run -D",
        "Adjusted: clang -D defines a C preprocessing macro; x build/run -D <macro> (also -D<macro>) validates a non-empty macro and forwards -D <macro> to the external C compiler before the generated C input (X has no preprocessor; the define affects only the generated C compilation).",
    ),
    "clang/-U": (
        "covered",
        "x build -U / x run -U",
        "Adjusted: clang -U undefines a C preprocessing macro; x build/run -U <macro> (also -U<macro>) validates a non-empty macro and forwards -U <macro> to the external C compiler before the generated C input.",
    ),
    "clang/-isystem": (
        "covered",
        "x build -isystem / x run -isystem",
        "Adjusted: x build/run -isystem <dir> validates an existing directory and forwards -isystem <dir> to the external C compiler before the generated C input (system header search path; X's -I remains the X module search path).",
    ),
    "clang/-L": (
        "covered",
        "x build -L / x run -L",
        "Adjusted: x build/run -L <dir> (also -L<dir>) validates an existing directory and forwards -L <dir> to the external C compiler after `-o out_file` and before the default link libraries (forwarded in all modes, including -c/-S).",
    ),
    "clang/-Xlinker": (
        "covered",
        "x build -Xlinker / x run -Xlinker",
        "Adjusted: x build/run -Xlinker <arg> validates a non-empty argument and forwards -Xlinker <arg> to the external C linker arguments after `-o out_file` and before the default link libraries.",
    ),
    "clang/-Wl,<arg>": (
        "covered",
        "x build -Wl,<arg> / x run -Wl,<arg>",
        "Adjusted: x build/run -Wl,<arg> validates a non-empty payload and forwards the token verbatim to the external C compiler after `-o out_file` and before the default link libraries.",
    ),
    "clang/-Wa,<arg>": (
        "covered",
        "x build -Wa,<arg> / x run -Wa,<arg>",
        "Adjusted: x build/run -Wa,<arg> validates a non-empty payload and forwards the token verbatim to the external C compiler before the generated C input (assembler pass-through).",
    ),
    "clang/-Wp,<arg>": (
        "covered",
        "x build -Wp,<arg> / x run -Wp,<arg>",
        "Adjusted: x build/run -Wp,<arg> validates a non-empty payload and forwards the token verbatim to the external C compiler before the generated C input (preprocessor pass-through).",
    ),
    "clang/-nostdinc": (
        "covered",
        "x build -nostdinc / x run -nostdinc",
        "Adjusted: forwards -nostdinc to the external C compiler before the generated C input (disables C standard system/builtin include directories; affects the generated C compilation only).",
    ),
    "clang/-pthread": (
        "covered",
        "x build -pthread / x run -pthread",
        "Adjusted: forwards -pthread to the external C compiler before the generated C input (X's runtime still selects its own platform libraries; the flag is passed through as requested).",
    ),
    "clang/-pipe": (
        "covered",
        "x build -pipe / x run -pipe",
        "Adjusted: forwards -pipe to the external C compiler before the generated C input.",
    ),
    "clang/-w": (
        "covered",
        "x build -w / x run -w",
        "Adjusted: forwards -w to the external C compiler before the generated C input to suppress C compiler warnings (the generated C is not hand-written C source).",
    ),
    "clang/-include": (
        "covered",
        "x build -include / x run -include",
        "Adjusted: x build/run -include <file> validates an existing file and forwards -include <file> to the external C compiler before the generated C input (include file before parsing; X has no preprocessor of its own).",
    ),
    "clang/-imacros": (
        "covered",
        "x build -imacros / x run -imacros",
        "Adjusted: x build/run -imacros <file> validates an existing file and forwards -imacros <file> to the external C compiler before the generated C input (macro-only include before parsing).",
    ),
    "clang/-iquote": (
        "covered",
        "x build -iquote / x run -iquote",
        "Adjusted: x build/run -iquote <dir> validates an existing directory and forwards -iquote <dir> to the external C compiler before the generated C input (quote include search directory).",
    ),
    "clang/-idirafter": (
        "covered",
        "x build -idirafter / x run -idirafter",
        "Adjusted: x build/run -idirafter <dir> validates an existing directory and forwards -idirafter <dir> to the external C compiler before the generated C input (after include search directory).",
    ),
    "clang/-isystem-after": (
        "covered",
        "x build -isystem-after / x run -isystem-after",
        "Adjusted: x build/run -isystem-after <dir> validates an existing directory and forwards -isystem-after <dir> to the external C compiler before the generated C input (end of SYSTEM include search path).",
    ),
    "clang/-isysroot": (
        "covered",
        "x build -isysroot / x run -isysroot",
        "Adjusted: x build/run -isysroot <dir> validates an existing directory and forwards -isysroot <dir> to the external C compiler before the generated C input (system root directory).",
    ),
    "clang/-march": (
        "covered",
        "x build -march=<value> / x run -march=<value>",
        "Adjusted: x build/run -march=<value> validates a non-empty value and forwards the token verbatim to the external C compiler before the generated C input (target architecture selection for the generated C).",
    ),
    "clang/-mtune": (
        "covered",
        "x build -mtune=<value> / x run -mtune=<value>",
        "Adjusted: x build/run -mtune=<value> validates a non-empty value and forwards the token verbatim to the external C compiler before the generated C input (target tuning for the generated C).",
    ),
    "clang/-mcpu": (
        "covered",
        "x build -mcpu=<value> / x run -mcpu=<value>",
        "Adjusted: x build/run -mcpu=<value> validates a non-empty value and forwards the token verbatim to the external C compiler before the generated C input (target CPU selection for the generated C).",
    ),
    "clang/-fvisibility": (
        "covered",
        "x build -fvisibility=<value> / x run -fvisibility=<value>",
        "Adjusted: x build/run -fvisibility=<value> validates a non-empty value and forwards the token verbatim to the external C compiler before the generated C input (default symbol visibility for the generated C).",
    ),
    "clang/-ffreestanding": (
        "covered",
        "x build -ffreestanding / x run -ffreestanding",
        "Adjusted: forwards -ffreestanding to the external C compiler before the generated C input (freestanding-environment flag for the generated C compilation).",
    ),
    "clang/-fno-builtin": (
        "covered",
        "x build -fno-builtin / x run -fno-builtin",
        "Adjusted: forwards -fno-builtin to the external C compiler before the generated C input (disable implicit C builtin handling).",
    ),
    "clang/-fcommon": (
        "covered",
        "x build -fcommon / x run -fcommon",
        "Adjusted: forwards -fcommon to the external C compiler before the generated C input (place uninitialized C globals in a common block).",
    ),
    "clang/-fno-common": (
        "covered",
        "x build -fno-common / x run -fno-common",
        "Adjusted: forwards -fno-common to the external C compiler before the generated C input (compile C globals as normal definitions).",
    ),
    "clang/-fomit-frame-pointer": (
        "covered",
        "x build -fomit-frame-pointer / x run -fomit-frame-pointer",
        "Adjusted: forwards -fomit-frame-pointer to the external C compiler before the generated C input.",
    ),
    "clang/-fstack-protector": (
        "covered",
        "x build -fstack-protector / x run -fstack-protector",
        "Adjusted: forwards -fstack-protector to the external C compiler before the generated C input (stack protector for the generated C).",
    ),
    "clang/-fstack-protector-strong": (
        "covered",
        "x build -fstack-protector-strong / x run -fstack-protector-strong",
        "Adjusted: forwards -fstack-protector-strong to the external C compiler before the generated C input (stack protector for the generated C).",
    ),
    "clang/-fstack-protector-all": (
        "covered",
        "x build -fstack-protector-all / x run -fstack-protector-all",
        "Adjusted: forwards -fstack-protector-all to the external C compiler before the generated C input (stack protector for the generated C).",
    ),
    "clang/-fno-stack-protector": (
        "covered",
        "x build -fno-stack-protector / x run -fno-stack-protector",
        "Adjusted: forwards -fno-stack-protector to the external C compiler before the generated C input (disable stack protectors).",
    ),
    "clang/-nostdlibinc": (
        "covered",
        "x build -nostdlibinc / x run -nostdlibinc",
        "Adjusted: forwards -nostdlibinc to the external C compiler before the generated C input (disable standard system include directories only; builtin include directories remain).",
    ),
    "clang/-nobuiltininc": (
        "covered",
        "x build -nobuiltininc / x run -nobuiltininc",
        "Adjusted: forwards -nobuiltininc to the external C compiler before the generated C input (disable builtin include directories only).",
    ),
    "clang/-ffunction-sections": (
        "covered",
        "x build -ffunction-sections / x run -ffunction-sections",
        "Adjusted: forwards -ffunction-sections to the external C compiler before the generated C input (place each function in its own section).",
    ),
    "clang/-fdata-sections": (
        "covered",
        "x build -fdata-sections / x run -fdata-sections",
        "Adjusted: forwards -fdata-sections to the external C compiler before the generated C input (place each data item in its own section).",
    ),
    "clang/-fno-plt": (
        "covered",
        "x build -fno-plt / x run -fno-plt",
        "Adjusted: forwards -fno-plt to the external C compiler before the generated C input (GOT indirection instead of PLT for external calls).",
    ),
    "clang/-pedantic": (
        "covered",
        "x build -pedantic / x run -pedantic",
        "Adjusted: forwards -pedantic to the external C compiler before the generated C input (warn on C language extensions in generated C).",
    ),
    "clang/-Qunused-arguments": (
        "covered",
        "x build -Qunused-arguments / x run -Qunused-arguments",
        "Adjusted: forwards -Qunused-arguments to the external C compiler before the generated C input (do not warn about unused driver arguments).",
    ),
}

# Companion GNU binutils groups: non-goals per the capability matrix
# (doc/x-toolchain-coverage.md sections 2-3: X is not a binutils replacement;
# the system/external C toolchain provides these tools).
_BINUTILS_GROUPS: dict[str, str] = {
    "ar": "GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal",
    "ranlib": "GNU binutils archive indexer ranlib; X does not implement binutils companion tools, non-goal",
    "nm": "GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal",
    "objdump": "GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal",
    "strip": "GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal",
}

# Language/dialect-specific clang options that are clearly outside X scope.
_CXX_ONLY = frozenset(
    {
        "-cxx-isystem",
        "-faligned-allocation",
        "-fc++-abi",
        "-fc++-static-destructors",
        "-fchar8_t",
        "-fcheck-new",
        "-fcoro-aligned-allocation",
        "-fcoroutines",
        "-fcxx-exceptions",
        "-fcxx-modules",
        "-fexperimental-relative-c++-abi-vtables",
        "-fforce-check-cxx20-modules-input-files",
        "-fmodule-header",
        "-fmodule-output",
        "-fnew-infallible",
        "-fno-access-control",
        "-fno-assume-sane-operator-new",
        "-fno-assumptions",
        "-fno-c++-static-destructors",
        "-fno-char8_t",
        "-fno-cxx-modules",
        "-fno-elide-constructors",
        "-fno-experimental-relative-c++-abi-vtables",
        "-fno-new-infallible",
        "-fno-operator-names",
        "-fsized-deallocation",
        "-fstrict-vtable-pointers",
        "-fvisibility-global-new-delete",
        "-fvisibility-global-new-delete-hidden",
        "-fvisibility-inlines-hidden",
        "-fvisibility-inlines-hidden-static-local-var",
        "-gstructor-decl-linkage-names",
        "-nostdinc++",
        "-print-library-module-manifest-path",
        "-stdlib",
        "-stdlib++-isystem",
    }
)

_OBJC_EXACT = frozenset(
    {
        "-ObjC",
        "-ObjC++",
        "-fgnu-runtime",
        "-print-ivar-layout",
        "-rewrite-legacy-objc",
        "-rewrite-objc",
    }
)

_SWIFT_OPTIONS = frozenset(
    {
        "-fapinotes-swift-version",
        "-fno-swift-version-independent-apinotes",
        "-fswift-async-fp",
        "-fswift-version-independent-apinotes",
    }
)

_GPU_PREFIXES = (
    "--cuda-",
    "--no-cuda-",
    "--hip",
    "--no-hip",
    "--gpu-",
    "--no-gpu-",
    "--offload",
    "--no-offload",
    "--ptxas-path",
    "-fgpu-",
    "-fno-gpu-",
    "-fhip-",
    "-fno-hip-",
    "-foffload-",
    "-fno-offload-",
    "-fsycl",
    "-fno-sycl",
    "-sycl-std",
    "-no-hip-rt",
    "-nohipwrapperinc",
    "-fuse-cuid",
    "-cuid",
)

_OMP_PREFIXES = (
    "-fopenmp",
    "-fno-openmp",
    "-fopenacc",
    "-fexperimental-openacc",
    "-static-openmp",
)


def _non_goal_reason(item: dict[str, str]) -> str:
    if item.get("group") != "clang":
        return ""
    name = item["name"]
    if name.startswith("-cl-") or name == "--libclc-lib":
        return "OpenCL-only clang option; X does not target OpenCL."
    if (
        name.startswith(("/hlsl-", "-hlsl-", "-fhlsl-", "-fdx-", "-fspv-"))
        or name in ("--dxv-path", "--hipspv-pass-plugin")
    ):
        return "HLSL/DXC/SPIR-V shader option; outside X language scope."
    if (
        name in _OBJC_EXACT
        or name.startswith(("-fobjc-", "-fno-objc-", "-fptrauth-objc-"))
    ):
        return "Objective-C/Objective-C++ option; outside X language scope."
    if name in _CXX_ONLY:
        return "C++-only clang option; X does not implement C++."
    if name in _SWIFT_OPTIONS:
        return "Swift-specific clang option; outside X language scope."
    if name.startswith(_GPU_PREFIXES):
        return "CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect."
    if name.startswith(_OMP_PREFIXES):
        return "OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support."
    return ""


def _build_mapping() -> dict[str, tuple[str, str, str]]:
    inventory = common.load_inventory("c")
    mapping: dict[str, tuple[str, str, str]] = {}
    for item in inventory["items"]:
        key = common.item_key(item)
        covered = _COVERED.get(key)
        if covered is not None:
            status, x, note = covered
            if status != "covered":
                raise SystemExit(f"bad covered entry for {key}: {covered!r}")
            alternatives = common.x_alternatives(x)
            if not alternatives:
                raise SystemExit(f"covered item {key} has no X counterpart")
            for alternative in alternatives:
                if alternative not in x_cli_catalog.CATALOG:
                    raise SystemExit(
                        f"covered item {key} references unknown X token {alternative!r}"
                    )
            mapping[key] = (status, x, note)
            continue
        binutils_reason = _BINUTILS_GROUPS.get(item["group"])
        if binutils_reason:
            mapping[key] = ("non_goal", "", binutils_reason)
            continue
        reason = _non_goal_reason(item)
        if reason:
            if not reason.strip():
                raise SystemExit(f"non_goal item {key} lacks a reason")
            mapping[key] = ("non_goal", "", reason)
        else:
            mapping[key] = ("gap", "", "")
    missing = sorted(set(_COVERED) - set(mapping))
    if missing:
        raise SystemExit(f"covered keys missing from C inventory: {missing}")
    return mapping


MAPPING: dict[str, tuple[str, str, str]] = _build_mapping()
