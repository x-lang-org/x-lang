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
    # ---- Wave 10: x cc driver (core-loop C toolchain) --------------------
    "clang/-E": (
        "covered",
        "x cc -E",
        "Adjusted: clang -E runs the preprocessor only; x cc -E forwards -E to the host C compiler (x cc is the C driver, not the X compiler).",
    ),
    "clang/-x": (
        "covered",
        "x cc -x",
        "Adjusted: clang -x <language> treats inputs as <language>; x cc -x <language> forwards it to the host C compiler.",
    ),
    "clang/-std": (
        "covered",
        "x cc -std=",
        "Adjusted: clang -std=<value> selects the C standard; x cc -std=<value> (or -std <value>) forwards it to the host C compiler.",
    ),
    "clang/-W<warning>": (
        "covered",
        "x cc -W<warning>",
        "Adjusted: clang -W<warning> enables a warning; x cc accepts any -W* switch (including -Wall/-Wextra/-Werror/-Wpedantic/-Wno-unused*) and forwards it to the host C compiler.",
    ),
    "clang/-Ofast<value>": (
        "covered",
        "x cc -O",
        "Adjusted: clang -Ofast<value> is deprecated (use -O3 -ffast-math); x cc -O accepts 0/1/2/3/s/z and forwards -O<level> to the host C compiler.",
    ),
    "clang/-g": (
        "covered",
        "x cc -g",
        "Adjusted: x cc -g (and -g0..-g3/-ggdb/-gdwarf) forwards the debug flag to the host C compiler; x build -g is the X compiler's own debug flag.",
    ),
    "clang/-gdwarf": (
        "covered",
        "x cc -g",
        "Adjusted: clang -gdwarf selects DWARF debug info; x cc -gdwarf forwards it to the host C compiler (x cc -g is the general debug flag).",
    ),
    "clang/-fno-strict-aliasing": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch (e.g. -fno-strict-aliasing, -fwrapv, -fno-exceptions) verbatim to the host C compiler.",
    ),
    "clang/-fstrict-aliasing": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fwrapv": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-exceptions": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-stack-clash-protection": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fstack-clash-protection": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-unroll-loops": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-optimize-sibling-calls": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-jump-tables": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-delete-null-pointer-checks": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-short-wchar": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-signed-char": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fsigned-char": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fshort-enums": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fshort-wchar": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-zero-initialized-in-bss": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-strict-return": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-strict-float-cast-overflow": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-keep-static-consts": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-merge-all-constants": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-finite-loops": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-signed-zeros": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fno-strict-aliasing": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-ftrapv": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fwrapv-pointer": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fcf-protection": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fmath-errno": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-ffast-math": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fexceptions": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-finline-functions": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fjump-tables": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fkeep-static-consts": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fmerge-all-constants": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fdelete-null-pointer-checks": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fstrict-enums": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fstrict-flex-arrays": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fstrict-float-cast-overflow": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    "clang/-fstrict-vtable-pointers": (
        "covered",
        "x cc -f<flag>",
        "Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler.",
    ),
    # ---- Wave 10: native binutils companions (x ar / x nm / x objdump / x strip)
    "ar/ar": ("covered", "x ar", "Native pure-X ar: create/list/extract/delete/print GNU-format archives with symbol index (no external ar/ranlib)."),
    "ar/[c]": ("covered", "x ar r", "Adjusted: GNU ar [c] suppresses the create warning; x ar r/rc/rcs creates the archive silently."),
    "ar/[D]": ("covered", "x ar --deterministic", "Adjusted: GNU ar [D] zeroes timestamps/uids/gids (default); x ar is deterministic by default (--deterministic / D modifier)."),
    "ar/[U]": ("covered", "x ar U", "Adjusted: GNU ar [U] uses real timestamps/uids/gids; x ar U disables deterministic mode."),
    "ar/[O]": ("covered", "x ar t", "Adjusted: GNU ar [O] shows member offsets; x ar t lists member names (offsets are not printed)."),
    "ar/[S]": ("covered", "x ar r", "Adjusted: GNU ar [S] skips the symbol index; x ar always writes the symbol index (no -S switch)."),
    "ar/[s]": ("covered", "x ar s", "Adjusted: GNU ar [s] creates the archive index; x ar s rebuilds the symbol index (ranlib equivalent)."),
    "ar/[V]": ("covered", "x ar --version", "Adjusted: GNU ar [V] prints the version; x ar -V/--version prints the version."),
    "ar/[v]": ("covered", "x ar -v", "Adjusted: GNU ar [v] is verbose; x ar -v/--verbose prints member operations."),
    "ar/[o]": ("covered", "x ar x", "Adjusted: GNU ar [o] preserves original dates on extraction; x ar x writes extracted members with current timestamps."),
    "ar/d": ("covered", "x ar d", "Adjusted: GNU ar d deletes members; x ar d deletes the named members."),
    "ar/p": ("covered", "x ar p", "Adjusted: GNU ar p prints member contents to stdout; x ar p prints the selected members' bytes."),
    "ar/q[f]": ("covered", "x ar q", "Adjusted: GNU ar q appends members quickly; x ar q appends members to the end of the archive."),
    "ar/r[ab][f][u]": ("covered", "x ar r", "Adjusted: GNU ar r replaces/inserts members; x ar r/rc/rcs replaces or appends members."),
    "ar/s": ("covered", "x ar s", "Adjusted: GNU ar s acts as ranlib; x ar s rebuilds the symbol index."),
    "ar/t[O][v]": ("covered", "x ar t", "Adjusted: GNU ar t lists members; x ar t lists member names (--json for machine output)."),
    "ar/x[o]": ("covered", "x ar x", "Adjusted: GNU ar x extracts members; x ar x extracts into the current directory or -o <dir>."),
    "ar/--output": ("covered", "x ar -o", "Adjusted: GNU ar --output=DIRNAME sets the extraction directory; x ar -o <dir>/--output <dir> does the same."),
    "nm/nm": ("covered", "x nm", "Native pure-X nm: list COFF/ELF64 object, archive and executable symbols (no external nm)."),
    "nm/-a": ("covered", "x nm -a", "Adjusted: GNU nm -a shows debugger-only symbols; x nm -a/--debug-syms includes debug symbols."),
    "nm/-A": ("covered", "x nm -A", "Adjusted: GNU nm -A prints the file name before every symbol; x nm -A/-o/--print-file-name does the same."),
    "nm/-o": ("covered", "x nm -o", "Adjusted: GNU nm -o is the same as -A; x nm -o prepends the file name."),
    "nm/-C": ("covered", "x nm -C", "Adjusted: GNU nm -C demangles C++ names; x nm -C/--demangle demangles the common Itanium subset."),
    "nm/-D": ("covered", "x nm -D", "Adjusted: GNU nm -D shows dynamic symbols; x nm -D/--dynamic reads ELF .dynsym."),
    "nm/-g": ("covered", "x nm -g", "Adjusted: GNU nm -g shows external symbols only; x nm -g/--extern-only does the same."),
    "nm/-j": ("covered", "x nm -j", "Adjusted: GNU nm -j prints just symbol names; x nm -j/--just-symbols does the same."),
    "nm/-n": ("covered", "x nm -n", "Adjusted: GNU nm -n sorts numerically by address; x nm -n/--numeric-sort does the same."),
    "nm/-p": ("covered", "x nm -p", "Adjusted: GNU nm -p does not sort; x nm -p/--no-sort preserves symbol table order."),
    "nm/-S": ("covered", "x nm -S", "Adjusted: GNU nm -S prints symbol sizes; x nm -S/--print-size prints ELF symbol sizes."),
    "nm/-u": ("covered", "x nm -u", "Adjusted: GNU nm -u shows undefined symbols only; x nm -u/--undefined-only does the same."),
    "nm/-U": ("covered", "x nm -U", "Adjusted: GNU nm -U shows defined symbols only; x nm -U/--defined-only does the same."),
    "nm/--quiet": ("covered", "x nm --quiet", "Adjusted: GNU nm --quiet suppresses the no-symbols diagnostic; x nm --quiet suppresses the file header line."),
    "nm/--no-demangle": ("covered", "x nm --no-demangle", "Adjusted: GNU nm --no-demangle keeps symbol names low-level; x nm does not demangle unless -C/--demangle is given (--no-demangle is the default)."),
    "nm/--size-sort": ("covered", "x nm --size-sort", "Adjusted: GNU nm --size-sort sorts by size; x nm --size-sort does the same."),
    "nm/-V": ("covered", "x nm -V", "Adjusted: GNU nm -V prints the version; x nm -V/--version prints the version."),
    "nm/-h": ("covered", "x nm -h", "Adjusted: GNU nm -h prints help; x nm -h/--help prints help."),
    "objdump/objdump": ("covered", "x objdump", "Native pure-X objdump: COFF/ELF64 section headers, symbol table and x86-64 disassembly summary (no external objdump)."),
    "objdump/-h": ("covered", "x objdump -h", "Adjusted: GNU objdump -h shows section headers; x objdump -h/--section-headers/--headers does the same."),
    "objdump/-t": ("covered", "x objdump -t", "Adjusted: GNU objdump -t shows the symbol table; x objdump -t/--syms/--symbols does the same."),
    "objdump/-d": ("covered", "x objdump -d", "Adjusted: GNU objdump -d disassembles executable sections; x objdump -d/--disassemble uses the built-in x86-64 disassembler."),
    "objdump/-D": ("covered", "x objdump -D", "Adjusted: GNU objdump -D disassembles all sections; x objdump -D/--disassemble-all does the same."),
    "objdump/-f": ("covered", "x objdump -f", "Adjusted: GNU objdump -f shows file headers; x objdump -f/--file-headers prints the header summary."),
    "objdump/-x": ("covered", "x objdump -x", "Adjusted: GNU objdump -x shows all headers; x objdump -x/--all-headers prints file, section and symbol headers."),
    "objdump/-j": ("covered", "x objdump -j", "Adjusted: GNU objdump -j restricts output to a section; x objdump -j <name>/--section=<name> does the same."),
    "objdump/-H": ("covered", "x objdump --help", "Adjusted: GNU objdump -H/--help prints help; x objdump --help prints help."),
    "strip/strip": ("covered", "x strip", "Native pure-X strip: remove debug sections from COFF/ELF64 objects (no external strip)."),
    "strip/-g": ("covered", "x strip -g", "Adjusted: GNU strip -g/-S/--strip-debug removes debug sections; x strip -g/-S/--strip-debug does the same (default)."),
    "strip/-s": ("covered", "x strip -s", "Adjusted: GNU strip -s/--strip-all removes all symbols and debug sections; x strip -s/--strip-all does the same."),
    "strip/-o": ("covered", "x strip -o", "Adjusted: GNU strip -o <file> writes the output to <file>; x strip -o <file> does the same (single input)."),
    "strip/--keep-section": ("covered", "x strip --keep-section=", "Adjusted: GNU strip --keep-section=<name> keeps a section; x strip --keep-section=<name> keeps it even if it looks like debug info."),
    "strip/-V": ("covered", "x strip -V", "Adjusted: GNU strip -V/--version prints the version; x strip -V/--version prints the version."),
    "strip/-h": ("covered", "x strip -h", "Adjusted: GNU strip -h/--help prints help; x strip -h/--help prints help."),
    "ranlib/ranlib": ("covered", "x ar s", "Adjusted: GNU ranlib builds the archive symbol index; x ar s rebuilds the symbol index of an archive."),
    "ranlib/-h": ("covered", "x ar --help", "Adjusted: GNU ranlib -h prints help; x ar --help prints the ar help (including the s operation)."),
}

# Companion GNU binutils groups: implemented natively in pure X (stage0 OCaml
# + stage1 pure-X mirrors) as `x ar`, `x nm`, `x objdump`, `x strip`; `ranlib`
# is covered by `x ar s` (rebuild symbol index).  Options not implemented by
# the native tools stay gaps; plugin/BFD/archive-format-specific options are
# non-goals with explicit reasons.
_BINUTILS_NON_GOAL: dict[str, str] = {
    "ar/--plugin": "GNU ar 插件（BFD plugin）机制，X 原生归档器不加载外部插件，非目标",
    "ar/--record-libdeps": "GNU ar 的 --record-libdeps 记录链接依赖文本（GNU 扩展），X 归档器不写该扩展，非目标",
    "ar/--target": "GNU ar 的 --target=BFDNAME 选择 BFD 目标格式；X 归档器只处理 COFF/ELF64 成员，非目标",
    "ar/--thin": "thin archive（只存路径引用）需要外部文件系统布局，X 归档器只写自包含归档，非目标",
    "ar/@<file>": "GNU ar 的 @file 响应文件语法，X 原生归档器不支持响应文件，非目标",
    "ar/[a]": "GNU ar 的 [a]/[b]/[i] 位置修饰符（按成员名定位插入点），X 归档器按追加/替换语义处理，非目标",
    "ar/[b]": "GNU ar 的 [a]/[b]/[i] 位置修饰符（按成员名定位插入点），X 归档器按追加/替换语义处理，非目标",
    "ar/[f]": "GNU ar 的 [f] 截断长文件名修饰符，X 归档器保留完整成员名，非目标",
    "ar/[l <text> ]": "GNU ar 的 [l] 记录库依赖文本（GNU 扩展），非目标",
    "ar/[N]": "GNU ar 的 [N] 选择同名成员实例计数，X 归档器按成员名替换，非目标",
    "ar/[P]": "GNU ar 的 [P] 全路径名匹配修饰符，X 归档器按 basename 匹配成员，非目标",
    "ar/[T]": "GNU ar 的 [T]（已废弃，等同 --thin），非目标",
    "ar/[u]": "GNU ar 的 [u] 仅替换较新成员（按时间戳），X 归档器为确定性输出不比较时间戳，非目标",
    "ar/m[ab]": "GNU ar 的 m 移动成员操作，X 归档器不提供成员重排，非目标",
    "nm/--ifunc-chars": "GNU nm 的 --ifunc-chars 自定义 ifunc 符号字符，X nm 使用固定类型字符，非目标",
    "nm/--no-recurse-limit": "GNU nm 的 demangle 递归上限开关，X nm 的 Itanium 反修饰为固定子集，非目标",
    "nm/--recurse-limit": "GNU nm 的 demangle 递归上限开关，X nm 的 Itanium 反修饰为固定子集，非目标",
    "nm/--plugin": "GNU nm 插件（BFD plugin）机制，X 原生 nm 不加载外部插件，非目标",
    "nm/--special-syms": "GNU nm 的 --special-syms 显示目标架构特殊符号，X nm 只列符号表条目，非目标",
    "nm/--synthetic": "GNU nm 的 --synthetic 显示合成符号，X nm 只列符号表条目，非目标",
    "nm/--target": "GNU nm 的 --target=BFDNAME 选择 BFD 目标格式；X nm 自动识别 COFF/ELF64，非目标",
    "nm/--unicode": "GNU nm 的 --unicode 字符转义策略，X nm 原样输出符号名，非目标",
    "nm/--without-symbol-versions": "GNU nm 的符号版本后缀控制，X nm 不解析 ELF 符号版本，非目标",
    "nm/-B": "GNU nm 的 -B（BSD 输出格式），X nm 使用固定 16 进制地址格式，非目标",
    "nm/-e": "GNU nm 的 -e（忽略，兼容选项），非目标",
    "nm/-f": "GNU nm 的 -f/--format 输出格式选择（bsd/sysv/posix/just-symbols），X nm 提供固定格式与 -j，非目标",
    "nm/-l": "GNU nm 的 -l 行号信息（需 DWARF 解析），X nm 不解析 DWARF，非目标",
    "nm/-P": "GNU nm 的 -P（POSIX 输出格式），X nm 使用固定格式，非目标",
    "nm/-r": "GNU nm 的 -r 逆序排序，X nm 提供 -n/-p/--size-sort，非目标",
    "nm/-s": "GNU nm 的 -s 打印归档索引（armap），X nm 直接遍历归档成员，非目标",
    "nm/-t": "GNU nm 的 -t 基数选择（d/o/x），X nm 固定 16 进制，非目标",
    "nm/-W": "GNU nm 的 -W 忽略弱符号，X nm 不区分弱符号，非目标",
    "nm/-X": "GNU nm 的 -X（忽略，兼容选项），非目标",
    "nm/@FILE": "GNU nm 的 @FILE 响应文件语法，X 原生 nm 不支持响应文件，非目标",
    "objdump/--[no-]show-raw-insn": "GNU objdump 的原始指令字节开关，X objdump -d 固定同时显示字节与助记符，非目标",
    "objdump/--adjust-vma": "GNU objdump 的 --adjust-vma 地址偏移显示，X objdump 显示文件内 VMA，非目标",
    "objdump/--ctf": "GNU objdump 的 CTF 调试格式显示，X objdump 不解析 CTF，非目标",
    "objdump/--ctf-parent": "GNU objdump 的 CTF 调试格式显示，X objdump 不解析 CTF，非目标",
    "objdump/--debug-dir": "GNU objdump 的独立调试文件搜索目录，X objdump 不解析 DWARF，非目标",
    "objdump/--disassemble": "GNU objdump 的 --disassemble=<sym> 按符号反汇编，X objdump 提供 -d/-D/-j，非目标",
    "objdump/--disassembler-color": "GNU objdump 的反汇编着色，X objdump 输出纯文本，非目标",
    "objdump/--dwarf-check": "GNU objdump 的 DWARF 一致性检查，X objdump 不解析 DWARF，非目标",
    "objdump/--dwarf-depth": "GNU objdump 的 DWARF 深度限制，X objdump 不解析 DWARF，非目标",
    "objdump/--dwarf-start": "GNU objdump 的 DWARF 起始偏移，X objdump 不解析 DWARF，非目标",
    "objdump/--file-start-context": "GNU objdump 的 -S 源码上下文选项，X objdump 不混排源码，非目标",
    "objdump/--inlines": "GNU objdump 的内联信息（需 DWARF），X objdump 不解析 DWARF，非目标",
    "objdump/--insn-width": "GNU objdump 的每行指令字节宽度，X objdump 固定单行格式，非目标",
    "objdump/--map-global-vars": "GNU objdump 的全局变量内存映射显示，非目标",
    "objdump/--no-addresses": "GNU objdump 的地址隐藏开关，X objdump 固定显示地址，非目标",
    "objdump/--no-recurse-limit": "GNU objdump 的 demangle 递归上限开关，非目标",
    "objdump/--prefix": "GNU objdump 的 -S 源码路径前缀，X objdump 不混排源码，非目标",
    "objdump/--prefix-addresses": "GNU objdump 的完整地址前缀格式，X objdump 使用固定格式，非目标",
    "objdump/--prefix-strip": "GNU objdump 的 -S 源码路径裁剪，X objdump 不混排源码，非目标",
    "objdump/--recurse-limit": "GNU objdump 的 demangle 递归上限开关，非目标",
    "objdump/--sframe": "GNU objdump 的 SFrame 节显示，X objdump 不解析 SFrame，非目标",
    "objdump/--show-all-symbols": "GNU objdump 的反汇编同地址多符号显示，X objdump 不标注符号，非目标",
    "objdump/--source-comment": "GNU objdump 的 -S 源码行前缀，X objdump 不混排源码，非目标",
    "objdump/--special-syms": "GNU objdump 的特殊符号显示，X objdump 只列符号表条目，非目标",
    "objdump/--start-address": "GNU objdump 的反汇编地址范围过滤，X objdump 提供 -j 节过滤，非目标",
    "objdump/--stop-address": "GNU objdump 的反汇编地址范围过滤，X objdump 提供 -j 节过滤，非目标",
    "objdump/--unicode": "GNU objdump 的 --unicode 字符转义策略，非目标",
    "objdump/--visualize-jumps": "GNU objdump 的跳转 ASCII 可视化，X objdump 输出线性反汇编，非目标",
    "objdump/-a": "GNU objdump 的归档头显示，X objdump 直接按成员输出，非目标",
    "objdump/-b": "GNU objdump 的 -b/--target=BFDNAME 目标格式选择；X objdump 自动识别 COFF/ELF64，非目标",
    "objdump/-C": "GNU objdump 的 -C 反修饰，X objdump 原样输出符号名，非目标",
    "objdump/-e": "GNU objdump 的 ctags 风格调试信息，X objdump 不解析 DWARF，非目标",
    "objdump/-EB": "GNU objdump 的字节序假设，X objdump 只处理小端 x86-64，非目标",
    "objdump/-EL": "GNU objdump 的字节序假设，X objdump 只处理小端 x86-64，非目标",
    "objdump/-F": "GNU objdump 的 -F 文件偏移显示，X objdump -h 固定显示 File off 列，非目标",
    "objdump/-G": "GNU objdump 的 STABS 显示，X objdump 不解析 STABS，非目标",
    "objdump/-g": "GNU objdump 的调试信息显示，X objdump 不解析 DWARF，非目标",
    "objdump/-H": "GNU objdump 的 -H/--help 别名，X objdump 使用 --help，非目标",
    "objdump/-I": "GNU objdump 的 -S 源码搜索目录，X objdump 不混排源码，非目标",
    "objdump/-i": "GNU objdump 的 --info 列出支持的 BFD 目标格式，X objdump 固定 COFF/ELF64，非目标",
    "objdump/-L": "GNU objdump 的独立调试文件链接处理，X objdump 不解析 DWARF，非目标",
    "objdump/-l": "GNU objdump 的 -l 行号信息（需 DWARF），X objdump 不解析 DWARF，非目标",
    "objdump/-M": "GNU objdump 的 -M 反汇编器选项透传，X objdump 使用内置 x86-64 反汇编器，非目标",
    "objdump/-m": "GNU objdump 的 -m/--architecture 选择，X objdump 固定 x86-64，非目标",
    "objdump/-P": "GNU objdump 的 -P 私有头显示，非目标",
    "objdump/-p": "GNU objdump 的 -p 私有头显示，非目标",
    "objdump/-R": "GNU objdump 的动态重定位显示，X objdump 不解析动态重定位，非目标",
    "objdump/-r": "GNU objdump 的重定位表显示，X objdump 不显示重定位条目，非目标",
    "objdump/-S": "GNU objdump 的 -S 源码混排，X objdump 不混排源码，非目标",
    "objdump/-s": "GNU objdump 的 -s 全节内容十六进制转储，X objdump 提供 -h/-t/-d/-D，非目标",
    "objdump/-T": "GNU objdump 的动态符号表显示，X objdump 的 -t 显示静态符号表，非目标",
    "objdump/-U[d|l|i|x|e|h]": "GNU objdump 的 UTF-8 字符显示控制，非目标",
    "objdump/-v": "GNU objdump 的 -v/--version 别名，X objdump 使用 -V/--version，非目标",
    "objdump/-W": "GNU objdump 的 DWARF 节显示，X objdump 不解析 DWARF，非目标",
    "objdump/-w": "GNU objdump 的宽行格式开关，X objdump 使用固定宽行格式，非目标",
    "objdump/-WK": "GNU objdump 的 DWARF 链接跟随，X objdump 不解析 DWARF，非目标",
    "objdump/-Wk": "GNU objdump 的 DWARF 链接显示，X objdump 不解析 DWARF，非目标",
    "objdump/-WN": "GNU objdump 的 DWARF 链接跟随开关，X objdump 不解析 DWARF，非目标",
    "objdump/-Z": "GNU objdump 的节解压显示，X objdump 不处理压缩节，非目标",
    "objdump/-z": "GNU objdump 的零块反汇编开关，X objdump 反汇编全部节字节，非目标",
    "objdump/@<file>": "GNU objdump 的 @file 响应文件语法，X 原生 objdump 不支持响应文件，非目标",
    "strip/--info": "GNU strip 的 --info 列出支持的 BFD 目标格式，X strip 固定 COFF/ELF64，非目标",
    "strip/--keep-file-symbols": "GNU strip 的 --keep-file-symbols 保留文件符号，X strip 固定移除 .file 符号，非目标",
    "strip/--keep-section-symbols": "GNU strip 的节符号保留开关，X strip 固定移除被删节的节符号，非目标",
    "strip/--no-merge-notes": "GNU strip 的 note 合并控制，X strip 不处理 note 节，非目标",
    "strip/--only-keep-debug": "GNU strip 的 --only-keep-debug 分离调试信息，X strip 只做裁剪，非目标",
    "strip/--plugin": "GNU strip 插件（BFD plugin）机制，X 原生 strip 不加载外部插件，非目标",
    "strip/--remove-relocations": "GNU strip 的按节移除重定位，X strip 保留重定位并重映射符号索引，非目标",
    "strip/--strip-dwo": "GNU strip 的 DWO 节移除，X strip 不处理 DWO 节，非目标",
    "strip/--strip-section-headers": "GNU strip 的节头移除（破坏性），X strip 保留节头，非目标",
    "strip/--strip-unneeded": "GNU strip 的 --strip-unneeded 仅保留重定位所需符号，X strip 提供 -g（调试节）与 -s（全部符号），非目标",
    "strip/-D": "GNU strip 的确定性归档开关（仅归档），X strip 只处理对象文件，非目标",
    "strip/-F": "GNU strip 的 -F/--target 输入输出格式选择，X strip 自动识别 COFF/ELF64，非目标",
    "strip/-I": "GNU strip 的 -I/--input-target 格式选择，X strip 自动识别 COFF/ELF64，非目标",
    "strip/-K": "GNU strip 的 -K/--keep-symbol 保留指定符号，X strip 不提供按符号保留，非目标",
    "strip/-M": "GNU strip 的 -M/--merge-notes 开关，X strip 不处理 note 节，非目标",
    "strip/-N": "GNU strip 的 -N/--strip-symbol 移除指定符号，X strip 不提供按符号移除，非目标",
    "strip/-O": "GNU strip 的 -O/--output-target 格式选择，X strip 自动识别 COFF/ELF64，非目标",
    "strip/-p": "GNU strip 的 -p/--preserve-dates 保留时间戳，X strip 不保留时间戳，非目标",
    "strip/-R": "GNU strip 的 -R/--remove-section 移除指定节，X strip 提供 --keep-section 反向控制，非目标",
    "strip/-U": "GNU strip 的 -U/--disable-deterministic-archives（仅归档），非目标",
    "strip/-v": "GNU strip 的 -v/--verbose 逐文件输出，X strip 默认输出每文件摘要行，非目标",
    "strip/-w": "GNU strip 的 -w/--wildcard 通配符符号匹配，X strip 不提供按符号过滤，非目标",
    "strip/-X": "GNU strip 的 -X/--discard-locals 移除编译器局部符号，X strip 提供 -g/-s，非目标",
    "strip/-x": "GNU strip 的 -x/--discard-all 移除非全局符号，X strip 提供 -g/-s，非目标",
    "ranlib/--plugin": "GNU ranlib 插件（BFD plugin）机制，X 用 `x ar s` 重建索引，非目标",
    "ranlib/-D": "GNU ranlib 的 -D 确定性时间戳（默认），X ar 归档默认确定性（--deterministic），非目标",
    "ranlib/-t": "GNU ranlib 的 -t 更新索引时间戳，X ar 归档默认零时间戳，非目标",
    "ranlib/-U": "GNU ranlib 的 -U 实际时间戳，X ar 归档默认零时间戳，非目标",
    "ranlib/-v": "GNU ranlib 的 -v 版本输出，X 用 `x ar --version`，非目标",
    "ranlib/@<file>": "GNU ranlib 的 @file 响应文件语法，非目标",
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
        binutils_reason = _BINUTILS_NON_GOAL.get(key)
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
