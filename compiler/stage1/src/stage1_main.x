// X stage1 self-hosting compiler: command-line entry (module stage1_main)
//
// A minimal CLI over stage1_driver (the X port of compiler/lib/driver.ml).
// It mirrors the stage0 CLI surface of compiler/bin/x.ml:
//
//   stage1_main build <file.x> [options]
//   stage1_main run <file.x> [options] [-- args...]
//   stage1_main emit-c <file.x> [-o output.c]
//   stage1_main xir <file.x> [-o output.xir]
//   stage1_main check <file.x>... [--json|--message-format=json]
//   stage1_main env [NAME...]
//   stage1_main version [--short]
//   stage1_main list [path] [--json]
//   stage1_main list -m [--json]
//   stage1_main clean [--dry-run]
//   stage1_main init [dir] [--force]
//   stage1_main new <dir> [--force]
//   stage1_main help [command]
//
// Global options -v/--verbose, -q/--quiet and --color=auto|always|never are
// accepted before or after the command.  All commands accept -h/--help and
// the aliases --help/-h and --version/-V work at the top level.
//
// `build` and `run` emit C through the stage1 driver, invoke the C compiler
// selected by --cc / X_CC with the exact Xcli_env.compile_argv recipe, and
// clean up temporary files afterwards.  `emit-c` and `xir` write to stdout
// when `-o` is omitted (legacy stage1 behaviour); diagnostics are written to
// stderr in stage0 `report_error` format and driver failures exit with
// status 2.  `check` follows stage0: human diagnostics exit 1, missing files
// exit 2, JSON goes to stdout.  `list`, `clean`, `init` and `new` mirror
// stage0 Wave 2 CLI semantics (compiler/lib/xcli_{list,clean,init,mod,util}.ml).
//
// Build with the stage0 compiler from the repository root:
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe build \
//       compiler/stage1/src/stage1_main.x -o <out>/stage1_main
//
// Runtime environment:
//   - compiling fixtures needs the repository `stdlib/` above the working
//     directory (or X_STDLIB);
//   - compiling the stage1 sources themselves needs
//     `X_STDLIB=compiler/stage1/src` (so `stage1_*` imports resolve), while
//     stdlib imports resolve through the ordinary `stdlib/` search.

module stage1_main

import bytes
import errors
import filesystem
import io
import os
import osx
import path
import process
import stage1_cache
import stage1_cli_hooks
import stage1_driver
import stage1_native_obj
import stage1_toolchain_c
import stage1_toolchain_go
import stage1_toolchain_help
import stage1_toolchain_rust
import stage1_toolchain_zig
import stage1_xir
import strings
import time

// ---------------------------------------------------------------- help text

function stage1_main_usage_text() -> string {
    return "\n" +
        "X language compiler (XIR -> Native x86-64 / LLVM (debug & release, AOT & JIT, default GC: LXR))\n" +
        "\n" +
        "Usage:\n" +
        "  x build <file.x> [options]\n" +
        "  x build <pattern> [options]\n" +
        "  x run <file.x> [options] [-- args...]\n" +
        "  x bench <file.x> [options]\n" +
        "  x profile <file.x> [options]\n" +
        "  x diff-opt <file.x> [options] [-- args...]\n" +
        "  x xir <file.x>\n" +
        "  x check <file.x>... [options]\n" +
        "  x env [NAME...] [--json]\n" +
        "  x test [paths...] [options]\n" +
        "  x list [path] [--json]\n" +
        "  x list -m [--json]\n" +
        "  x clean [--dry-run]\n" +
        "  x init [dir] [--force]\n" +
        "  x new <dir> [--force]\n" +
        "  x vet [-C <dir>] <file.x>... [--json]\n" +
        "  x doc <file.x> [-o out.md] [--all]\n" +
        "  x fmt [options] [file.x ...]\n" +
        "  x mod <subcommand> [options]\n" +
        "  x work <subcommand> [options]\n" +
        "  x cc [options] <file...>\n" +
        "  x ar [options] <operation> <archive> [members...]\n" +
        "  x nm [options] <file...>\n" +
        "  x objdump [options] <file...>\n" +
        "  x strip [options] <file...>\n" +
        "  x go <command> [arguments]\n" +
        "  x zig <command> [options]\n" +
        "  x cargo <command> [options]\n" +
        "  x rustc [options] <file.rs>\n" +
        "  x rustfmt [options] [file.rs ...]\n" +
        "  x clippy [options] [-- args...]\n" +
        "  x rustdoc [options] <file.rs>\n" +
        "  x version [--short]\n" +
        "  x help [command]\n" +
        "\n" +
        "Commands:\n" +
        "  build     Compile an X source file or package pattern to exe/XIR\n" +
        "  run       Compile and run an X source file\n" +
        "  bench     Time repeated runs of a compiled X program (whole-program timing)\n" +
        "  profile   Report compile/run phase timing breakdown for an X program\n" +
        "  diff-opt  Compare -O0 and -O3 execution results for an X program\n" +
        "  xir       Print the XIR for an X source file\n" +
        "  check     Run the frontend only (parse, imports, interfaces, lower)\n" +
        "  env       Print resolved toolchain environment values\n" +
        "  test      Compile and run X test programs (*_test.x)\n" +
        "  list      List standard library modules, .x files, or the x.mod module\n" +
        "  clean     Remove the resolved XCACHE directory\n" +
        "  init      Create a minimal main.x and x.mod project in a directory\n" +
        "  new       Create a new directory containing main.x and x.mod\n" +
        "  vet       Run conservative static checks on X source files\n" +
        "  doc       Generate Markdown API documentation from an X source file\n" +
        "  fmt       Format X source code in the canonical style (xfmt)\n" +
        "  mod       Manage x.mod module manifests (init, tidy)\n" +
        "  work      Manage x.work workspace manifests (init, use)\n" +
        "  cc        C compiler driver (pure-X internal C frontend)\n" +
        "  ar        Create/list/extract static libraries (native ar)\n" +
        "  nm        List object-file symbols (native nm)\n" +
        "  objdump   Display object-file headers, symbols and disassembly (native)\n" +
        "  strip     Remove debug sections from object files (native)\n" +
        "  go        Go toolchain driver (build/run/test/fmt/vet/doc/env/mod/work/...)\n" +
        "  zig       Zig toolchain driver (build/test/fmt/init/targets/env/cc/ar/...)\n" +
        "  cargo     Rust toolchain driver (new/build/check/run/test/fmt/clippy/pkg/...)\n" +
        "  rustc     Rust compiler driver (pure-X internal engine)\n" +
        "  rustfmt   Rust formatter (pure-X internal engine)\n" +
        "  clippy    Rust linter (alias of cargo clippy)\n" +
        "  rustdoc   Rust documentation generator (pure-X internal engine)\n" +
        "  version   Print compiler version\n" +
        "  help      Show general or command-specific help\n" +
        "\n" +
        "Global options:\n" +
        "  -h, --help              Show help (also: x <command> --help)\n" +
        "  -V, --version           Print compiler version (alias of x version)\n" +
        "  -v, --verbose           Verbose mode\n" +
        "  -q, --quiet             Quiet mode\n" +
        "  --color=auto|always|never\n" +
        "                          Color output mode\n" +
        "\n" +
        "Environment:\n" +
        "  X_CC      accepted for compatibility (ignored by pure-X engines)\n" +
        "  X_CFLAGS  extra C compiler flags appended to the default -std=c23 -O3\n" +
        "  X_STDLIB  standard library root (default: <XROOT>/stdlib)\n" +
        "  X_CACHE   cache directory reported by `x env XCACHE` (default: <XROOT>/.xcache)\n" +
        "\n" +
        "Run `x help <command>` for command-specific options.\n"
}

function stage1_main_build_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x build <file.x> [options]\n" +
        "\n" +
        "Compile an X source file through XIR to Native x86-64 / LLVM (debug & release, AOT & JIT, default GC: LXR).\n" +
        "\n" +
        "A package pattern may also be given instead of a single file: `.`, `./dir`,\n" +
        "`dir`, `./dir/...`, `dir/...`, `./...` or `...`.  Patterns expand through\n" +
        "the nearest x.mod module root (or all workspace modules from an x.work for\n" +
        "`./...`/`...`), skip directories starting with `.` or `_`, and ignore\n" +
        "`*_test.x` files.  Files are processed in sorted order and processing stops\n" +
        "at the first error.  Default outputs go to the current directory, or into\n" +
        "`-o` when `-o` names a directory; with multiple inputs `-o` must be a\n" +
        "directory.  Pattern errors and patterns matching no source files exit 2.\n" +
        "\n" +
        "Options:\n" +
        "  -o <path>               Output file, or directory (existing directory or\n" +
        "                          path ending in / or \\) to write <basename> inside\n" +
        "  --emit <c|xir|exe>      Produce only C source, XIR text, or an executable\n" +
        "                          (c/xir go to -o or <base>.c/<base>.xir; default exe)\n" +
        "  --emit-c <file.c>       Also write generated C source to <file.c> and build\n" +
        "  --emit-xir <file.xir>   Also write XIR text to <file.xir> and build\n" +
        "  -O <level>, --opt <level>\n" +
        "                          Optimization level: 0, 1, 2, 3, or s (default: 3)\n" +
        "  -g, --debug             Add -g to the C compiler command\n" +
        "  --release               Use the default release optimization level (3)\n" +
        "  --native                Select the in-process x86_64 native backend\n" +
        "                          (default for debug builds)\n" +
        "  --backend <name>        Select the backend: native, llvm, c, jit, or\n" +
        "                          interp (default: native for debug, llvm for\n" +
        "                          release; also --backend=<name>)\n" +
        "  --legacy-c              Select the legacy C backend (explicit\n" +
        "                          compatibility switch)\n" +
        "  --emit-llvm <file.ll>   Emit LLVM IR text for the program (also\n" +
        "                          --emit-llvm=<file.ll>)\n" +
        "  --jit                   Run the program through the JIT backend\n" +
        "  --interp                Run the program through the pure-X interpreter\n" +
        "  --gc <name>             Select the GC: lxr (default), zgc, greentea, or\n" +
        "                          datas (also --gc=<name>)\n" +
        "  --cache                 Enable the content-addressed build cache under\n" +
        "                          <X_CACHE>/stage1 (also X_BUILD_CACHE=1)\n" +
        "  --no-cache              Disable build cache lookup/store (overrides env)\n" +
        "  --pipeline <spec>       XIR pass pipeline: legacy/none (default),\n" +
        "                          xir-opt/default/gated/release/all, or a comma-\n" +
        "                          separated pass list (nop_elim,unreachable_elim,\n" +
        "                          fallthrough_jump,local_const_fold,\n" +
        "                          simplify_branches,dead_pure)\n" +
        "  --facts <file.json>     Write per-function pipeline facts JSON (single\n" +
        "                          input; also --facts=<file.json>)\n" +
        "  -j, --jobs <n>          Pipeline worker limit (positive integer)\n" +
        "  -c, --compile-only      Compile the generated C to an object file with the\n" +
        "                          C compiler -c (no linking); default output <base>.o\n" +
        "  -S, --emit-asm          Emit assembly (.s) from the generated C with the\n" +
        "                          C compiler -S (no linking); default output <base>.s\n" +
        "  -n, --dry-run           Run frontend and codegen, print the C compiler\n" +
        "                          command(s), and do not execute them or write outputs\n" +
        "  -x                      Print each C compiler command as it is executed\n" +
        "  -a                      Force rebuild (bypass cache lookup, recompile and\n" +
        "                          refresh the cached artifact)\n" +
        "  -I <dir>                Add <dir> to the X module import search path\n" +
        "                          (searched before the standard library roots;\n" +
        "                          repeatable)\n" +
        "  -C <dir>                Change to <dir> before resolving the input file,\n" +
        "                          package pattern, -o and other relative paths; must\n" +
        "                          be the first command option (global -v/-q/--color\n" +
        "                          may precede it); missing/non-directory exits 2\n" +
        "  -D <macro>              Forward -D <macro> to the C compiler (non-empty\n" +
        "                          macro; also -D<macro>)\n" +
        "  -U <macro>              Forward -U <macro> to the C compiler (non-empty\n" +
        "                          macro; also -U<macro>)\n" +
        "  -isystem <dir>          Forward -isystem <dir> to the C compiler (existing\n" +
        "                          system include directory; -I stays the X module\n" +
        "                          search path, other C include options use --cflags\n" +
        "                          or -isystem)\n" +
        "  -include <file>         Forward -include <file> to the C compiler (existing\n" +
        "                          file)\n" +
        "  -imacros <file>         Forward -imacros <file> to the C compiler (existing\n" +
        "                          file)\n" +
        "  -iquote <dir>           Forward -iquote <dir> to the C compiler (existing\n" +
        "                          quote include directory)\n" +
        "  -idirafter <dir>        Forward -idirafter <dir> to the C compiler (existing\n" +
        "                          after include directory)\n" +
        "  -isystem-after <dir>    Forward -isystem-after <dir> to the C compiler\n" +
        "                          (existing directory)\n" +
        "  -isysroot <dir>         Forward -isysroot <dir> to the C compiler (existing\n" +
        "                          sysroot directory)\n" +
        "  -march=<value>          Forward -march=<value> to the C compiler (non-empty\n" +
        "                          value)\n" +
        "  -mtune=<value>          Forward -mtune=<value> to the C compiler (non-empty\n" +
        "                          value)\n" +
        "  -mcpu=<value>           Forward -mcpu=<value> to the C compiler (non-empty\n" +
        "                          value)\n" +
        "  -fvisibility=<value>    Forward -fvisibility=<value> to the C compiler\n" +
        "                          (non-empty value)\n" +
        "  -ffreestanding, -fno-builtin, -fcommon, -fno-common,\n" +
        "  -fomit-frame-pointer, -fstack-protector, -fstack-protector-strong,\n" +
        "  -fstack-protector-all, -fno-stack-protector, -nostdlibinc, -nobuiltininc,\n" +
        "  -ffunction-sections, -fdata-sections, -fno-plt, -pedantic,\n" +
        "  -Qunused-arguments\n" +
        "                          Forward these C compiler flags verbatim\n" +
        "  -L <dir>                Forward -L <dir> to the C compiler (existing library\n" +
        "                          search directory; also -L<dir>)\n" +
        "  -Xlinker <arg>          Forward -Xlinker <arg> to the C linker\n" +
        "  -Wl,<arg>               Forward -Wl,<arg> to the C linker\n" +
        "  -Wa,<arg>               Forward -Wa,<arg> to the C assembler\n" +
        "  -Wp,<arg>               Forward -Wp,<arg> to the C preprocessor\n" +
        "  -nostdinc               Forward -nostdinc to the C compiler\n" +
        "  -pthread                Forward -pthread to the C compiler\n" +
        "  -pipe                   Forward -pipe to the C compiler\n" +
        "  -w                      Forward -w to the C compiler (suppress C warnings)\n" +
        "  -v, --verbose           Also print `compile <file>: <command>` as a build\n" +
        "                          runs (global -v/--verbose has the same effect)\n" +
        "  --target <triple>       Target triple: host, x86_64-windows-gnu,\n" +
        "                          x86_64-linux-gnu, aarch64-linux-gnu, aarch64-macos,\n" +
        "                          x86_64-macos\n" +
        "  --cc <command>          C compiler command (default: X_CC, else \"zig cc\"/cc)\n" +
        "  --cflags <flags>        Extra C compiler flags (default: X_CFLAGS)\n" +
        "  --json, --message-format=json\n" +
        "                          Print diagnostics as JSON on stdout; with -n, -x,\n" +
        "                          or verbose build also prints\n" +
        "                          {{\"ok\":true,\"commands\":[...]}}\n" +
        "  -h, --help              Show this help\n" +
        "\n" +
        "With -c/-S, -o names the object/assembly file or (if an existing directory or\n" +
        "ending in / or \\) a directory; with multiple inputs -o must be a directory.\n" +
        "-n/--dry-run cannot be combined with --emit c|xir, and neither -c nor -S can\n" +
        "be combined with --emit c|xir.  C pass-through options are validated and\n" +
        "inserted into the external C compiler argv: -D/-U/-isystem/-include/-imacros/\n" +
        "-iquote/-idirafter/-isystem-after/-isysroot/-march=/-mtune=/-mcpu=/\n" +
        "-fvisibility= and the verbatim flag options before the generated C input, and\n" +
        "-L/-Xlinker/-Wl, after -o <out> and before the default link libraries\n" +
        "(forwarded in all modes; the C compiler receives link flags as given with\n" +
        "-c/-S too).\n" +
        "\n" +
        "Environment:\n" +
        "  X_CC      C compiler command\n" +
        "  X_CFLAGS  extra C compiler flags\n" +
        "  X_STDLIB  standard library root\n" +
        "  X_CACHE   cache directory\n"
}

function stage1_main_run_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x run <file.x> [options] [-- args...]\n" +
        "\n" +
        "Compile an X source file to a temporary executable and run it.\n" +
        "\n" +
        "Options (accepted before --):\n" +
        "  --cc <command>          C compiler command (default: X_CC, else \"zig cc\"/cc)\n" +
        "  --cflags <flags>        Extra C compiler flags (default: X_CFLAGS)\n" +
        "  -O <level>, --opt <level>\n" +
        "                          Optimization level: 0, 1, 2, 3, or s (default: 3)\n" +
        "  -g, --debug             Add -g to the C compiler command\n" +
        "  --release               Use the default release optimization level (3)\n" +
        "  --native                Run the program through the in-process native backend\n" +
        "                          (default for debug builds)\n" +
        "  --backend <name>        Select the backend: native, llvm, c, jit, or\n" +
        "                          interp (default: native for debug, llvm for\n" +
        "                          release; also --backend=<name>)\n" +
        "  --legacy-c              Run the program through the legacy C backend\n" +
        "                          (explicit compatibility switch)\n" +
        "  --jit                   Run the program through the JIT backend\n" +
        "  --interp                Run the program through the pure-X interpreter\n" +
        "  --gc <name>             Select the GC: lxr (default), zgc, greentea, or\n" +
        "                          datas (also --gc=<name>)\n" +
        "  --cache                 Reuse cached compiled artifacts under <X_CACHE>/stage1\n" +
        "  --no-cache              Disable cache lookup/store\n" +
        "  --pipeline <spec>       XIR pass pipeline (legacy default or xir-opt)\n" +
        "  --facts <file.json>     Write per-function pipeline facts JSON\n" +
        "  -I <dir>                Add <dir> to the X module import search path\n" +
        "                          (searched before the standard library roots)\n" +
        "  -C <dir>                Change to <dir> before resolving the input file and\n" +
        "                          running the program; must be the first command\n" +
        "                          option (global -v/-q/--color may precede it);\n" +
        "                          missing/non-directory exits 2\n" +
        "  -D <macro>              Forward -D <macro> to the C compiler (non-empty\n" +
        "                          macro; also -D<macro>)\n" +
        "  -U <macro>              Forward -U <macro> to the C compiler (non-empty\n" +
        "                          macro; also -U<macro>)\n" +
        "  -isystem <dir>          Forward -isystem <dir> to the C compiler (existing\n" +
        "                          system include directory; -I stays the X module\n" +
        "                          search path)\n" +
        "  -include <file>         Forward -include <file> to the C compiler (existing\n" +
        "                          file)\n" +
        "  -imacros <file>         Forward -imacros <file> to the C compiler (existing\n" +
        "                          file)\n" +
        "  -iquote <dir>           Forward -iquote <dir> to the C compiler (existing\n" +
        "                          quote include directory)\n" +
        "  -idirafter <dir>        Forward -idirafter <dir> to the C compiler (existing\n" +
        "                          after include directory)\n" +
        "  -isystem-after <dir>    Forward -isystem-after <dir> to the C compiler\n" +
        "                          (existing directory)\n" +
        "  -isysroot <dir>         Forward -isysroot <dir> to the C compiler (existing\n" +
        "                          sysroot directory)\n" +
        "  -march=<value>          Forward -march=<value> to the C compiler (non-empty\n" +
        "                          value)\n" +
        "  -mtune=<value>          Forward -mtune=<value> to the C compiler (non-empty\n" +
        "                          value)\n" +
        "  -mcpu=<value>           Forward -mcpu=<value> to the C compiler (non-empty\n" +
        "                          value)\n" +
        "  -fvisibility=<value>    Forward -fvisibility=<value> to the C compiler\n" +
        "                          (non-empty value)\n" +
        "  -ffreestanding, -fno-builtin, -fcommon, -fno-common,\n" +
        "  -fomit-frame-pointer, -fstack-protector, -fstack-protector-strong,\n" +
        "  -fstack-protector-all, -fno-stack-protector, -nostdlibinc, -nobuiltininc,\n" +
        "  -ffunction-sections, -fdata-sections, -fno-plt, -pedantic,\n" +
        "  -Qunused-arguments\n" +
        "                          Forward these C compiler flags verbatim\n" +
        "  -L <dir>                Forward -L <dir> to the C compiler (existing library\n" +
        "                          search directory; also -L<dir>)\n" +
        "  -Xlinker <arg>          Forward -Xlinker <arg> to the C linker\n" +
        "  -Wl,<arg>               Forward -Wl,<arg> to the C linker\n" +
        "  -Wa,<arg>               Forward -Wa,<arg> to the C assembler\n" +
        "  -Wp,<arg>               Forward -Wp,<arg> to the C preprocessor\n" +
        "  -nostdinc               Forward -nostdinc to the C compiler\n" +
        "  -pthread                Forward -pthread to the C compiler\n" +
        "  -pipe                   Forward -pipe to the C compiler\n" +
        "  -w                      Forward -w to the C compiler (suppress C warnings)\n" +
        "  -x                      Print the C compiler command before compiling\n" +
        "  -v, --verbose           Print `compile <file>: <command>` before compiling\n" +
        "  -h, --help              Show this help\n" +
        "\n" +
        "Everything after `--` is passed to the compiled program as arguments.\n" +
        "C pass-through options are inserted before the generated C input (-D/-U/\n" +
        "-isystem/-include/-imacros/-iquote/-idirafter/-isystem-after/-isysroot/\n" +
        "-march=/-mtune=/-mcpu=/-fvisibility= and the verbatim flag options) or after\n" +
        "-o <out> and before the default link libraries (-L/-Xlinker/-Wl,).\n"
}

function stage1_main_interp_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x interp <file.x> [options] [-- args...]\n" +
        "\n" +
        "Run an X source file directly through the pure-X XIR interpreter\n" +
        "(stage1_interp) without emitting C or a native executable.\n" +
        "\n" +
        "Options (accepted before --):\n" +
        "  --gc <name>             Select the GC: lxr (default), zgc, greentea, or\n" +
        "                          datas (also --gc=<name>); X_GC is used when no\n" +
        "                          --gc flag is given\n" +
        "  --pipeline <spec>       XIR pass pipeline (legacy default or xir-opt)\n" +
        "  --facts <file.json>     Write per-function pipeline facts JSON\n" +
        "  -I <dir>                Add <dir> to the X module import search path\n" +
        "                          (searched before the standard library roots)\n" +
        "  -C <dir>                Change to <dir> before resolving the input file;\n" +
        "                          must be the first command option\n" +
        "  -v, --verbose           Verbose mode\n" +
        "  -h, --help              Show this help\n" +
        "\n" +
        "Everything after `--` is passed to the interpreted program as arguments.\n"
}

function stage1_main_test_help() -> string {
    return "" +
        "\n" +
        "Usage:\n" +
        "  x test [paths...] [options]\n" +
        "\n" +
        "Compile and run X test programs.  With no paths, discovers *_test.x files\n" +
        "recursively under the current directory (sorted), skipping _build, .xcache\n" +
        "and .git.  An explicit path may be a .x file or a directory (recursive).\n" +
        "An argument containing `...` is a package pattern (`./...`, `...`,\n" +
        "`./dir/...`, `dir/...`): it expands through the nearest x.mod module root\n" +
        "(or all workspace modules for `./...`/`...`) selecting *_test.x files and\n" +
        "skipping directories starting with `.` or `_`.\n" +
        "\n" +
        "Each test is compiled with the same pipeline and C compiler settings as\n" +
        "`x run`, run with the current working directory, and its stdout is compared\n" +
        "with the sibling <name>.out file when present (as in test/language); without\n" +
        "an .out file the test must exit with status 0.\n" +
        "\n" +
        "Options:\n" +
        "  -v, --verbose           Show compile/run commands and captured output\n" +
        "  -run <pattern>          Only run tests whose file basename, stem, or module\n" +
        "  -k <pattern>            name contains <pattern> (-k is an alias of -run)\n" +
        "  -skip <pattern>         Do not run tests whose file basename, stem, or\n" +
        "                          module name contains <pattern> (applied after -run)\n" +
        "  -shuffle off|on|seed    Shuffle the selected test order.  `off` (default)\n" +
        "                          keeps sorted order; `on` picks a random seed; a\n" +
        "                          non-negative integer seed gives a deterministic\n" +
        "                          order.  -list prints paths in the shuffled order.\n" +
        "                          When running without --json, the first stdout line\n" +
        "                          is `-test.shuffle <seed>`; --json adds a\n" +
        "                          \"shuffle_seed\" field for shuffled runs.\n" +
        "  -short                  Set X_TEST_SHORT=1 in each test process's\n" +
        "                          environment (X has no testing package; test\n" +
        "                          programs can read it via os.environment)\n" +
        "  -json, --json           Print a JSON summary on stdout\n" +
        "  --message-format=json   Same as --json\n" +
        "  -timeout <seconds>      Per-test run timeout in seconds (default: 120)\n" +
        "  -count <n>              Run each test n times (default: 1)\n" +
        "  -list                   List matching test file paths without running\n" +
        "  -failfast               Stop after the first failing test (remaining tests\n" +
        "                          are not run and not counted in the summary)\n" +
        "  -fullpath               Report absolute file paths in output lines, -list,\n" +
        "                          verbose/-x commands and JSON \"file\" fields (only\n" +
        "                          display changes; source lookup is unchanged)\n" +
        "  -x                      Print each test's compile/run command before it is\n" +
        "                          executed (same compile <file>: ... and\n" +
        "                          run <file>: ... lines as -v, without captured\n" +
        "                          output blocks); with --json each test entry gains a\n" +
        "                          \"commands\" string array after \"output\"\n" +
        "  -vet <off|list|all>     Run x vet's parse-only rules on each selected test\n" +
        "                          before compiling (also -vet=value; default: off).\n" +
        "                          In X, list and all are synonyms and run the full\n" +
        "                          rule set; off disables.  Any diagnostic fails the\n" +
        "                          test before compiling (exit code -1 in JSON); -list\n" +
        "                          does not run vet.\n" +
        "  -parallel <n>           Run up to n selected tests concurrently by starting\n" +
        "                          their C compiler and test processes together\n" +
        "                          (positive integer, default: 1 = sequential).\n" +
        "                          Result lines and JSON entries stay in selection\n" +
        "                          order; -x command lines are printed as each command\n" +
        "                          starts.  Works with -c and -failfast (a completed\n" +
        "                          failure stops starting new tests; already-running\n" +
        "                          tests finish).\n" +
        "  -p <n>                  Alias of -parallel <n> (Go's -p package parallelism\n" +
        "                          adjusted to X test programs; also -parallel=n / -p=n)\n" +
        "  -c                      Compile each selected test to an executable and do\n" +
        "                          not run it (default output <stem>.test in the\n" +
        "                          current directory, with .exe appended on Windows)\n" +
        "  -o <path>               With -c, write the test executable to <path>; the\n" +
        "                          selected test count must be 1 (Windows appends .exe\n" +
        "                          when missing); cannot be combined with -outputdir\n" +
        "  -outputdir <dir>        Write default -c test executables under <dir>\n" +
        "                          instead of the current directory (also\n" +
        "                          -outputdir=<dir>); the directory is created when\n" +
        "                          missing, and an existing non-directory is an error.\n" +
        "                          When selected tests share a stem, each affected\n" +
        "                          output uses its sanitized relative path stem\n" +
        "                          (a/same_test.x -> a_same_test.test); collisions that\n" +
        "                          remain after qualification exit 2.  Without -c the\n" +
        "                          directory is validated/created but run-mode test\n" +
        "                          binaries stay temporary and are removed.\n" +
        "  -args [args...]         Stop option parsing; pass all remaining arguments\n" +
        "                          verbatim to each test program as argv\n" +
        "  -exec \"<prog> [args...]\"\n" +
        "                          Run each test executable through <prog> (the\n" +
        "                          command is split on spaces, like --cc):\n" +
        "                          <prog> [args...] <test-exe> [test-args...]\n" +
        "  -I <dir>                Add <dir> to the X module import search path\n" +
        "                          (searched before the standard library roots)\n" +
        "  -h, --help              Show this help\n" +
        "\n" +
        "-c compiles each selected test without executing it or comparing .out files;\n" +
        "successful human lines are `ok   <file> -> <output> (Nms)` and --json test\n" +
        "entries include an \"output\" field.  With -c, -o requires exactly one selected\n" +
        "test and must name a file path; -c and -list cannot be combined, and -o\n" +
        "cannot be combined with -outputdir.  -outputdir <dir> (or -outputdir=<dir>)\n" +
        "places default -c outputs at <dir>/<stem>.test (Windows adds .exe); when\n" +
        "several selected tests share <stem>, each affected output is named from its\n" +
        "sanitized path stem relative to the working directory (a/same_test.x ->\n" +
        "a_same_test.test); if qualified names still collide, exit 2.  Human output\n" +
        "lines and JSON \"output\" fields report the resolved path under <dir>.  In run\n" +
        "mode (without -c) -outputdir is validated and created when missing, but X\n" +
        "test compiles to temporary binaries removed afterwards, so nothing\n" +
        "persistent is written there.  -short is implemented by passing\n" +
        "X_TEST_SHORT=1 to the test process (it does not affect -c output binaries);\n" +
        "-args and -exec apply when tests are executed.\n" +
        "\n" +
        "The JSON summary is {{\"ok\":bool,\"total\":n,\"passed\":n,\"failed\":n,\"tests\":[...]}}\n" +
        "where each test entry has name, file, passed, exit_code, duration_ms and\n" +
        "message (exit_code is -1 when compilation or vet failed or the run timed\n" +
        "out).  Shuffled runs also include \"shuffle_seed\":<n> before \"tests\";\n" +
        "compile-only entries also include an \"output\" path; with -x each entry also\n" +
        "includes a \"commands\" array of the printed compile/run command lines.\n" +
        "\n" +
        "Exit status: 0 if every test passes, 1 if any test fails, 2 for usage errors,\n" +
        "missing paths, or when no tests are found or matched.\n"
}

function stage1_main_vet_help() -> string {
    return "" +
        "\n" +
        "Usage:\n" +
        "  x vet [-C <dir>] <file.x>... [--json]\n" +
        "\n" +
        "Run conservative static checks over the parsed AST and print warnings to\n" +
        "stderr as `file:line:col: warning: message`.  Parse errors use the normal\n" +
        "error format.  Vet only parses files; imports and types are not checked.\n" +
        "Each input may be a .x file or a package pattern (`.`, `./dir`, `./dir/...`,\n" +
        "`dir/...`, `./...`, `...`) expanded like `x check`; patterns with no\n" +
        "matching .x files exit 2.\n" +
        "\n" +
        "Rules:\n" +
        "  * mixed `<<`/`>>` with `+`/`-` without parentheses;\n" +
        "  * mixed bitwise `&`/`^`/`|` with shifts `<<`/`>>` without parentheses;\n" +
        "  * mixed comparison with bitwise `&`/`^`/`|` without parentheses;\n" +
        "  * mixed `and`/`or` without parentheses;\n" +
        "  * nested comparison expressions such as `a < (b < c)`;\n" +
        "  * statements after `return`, `throw`, `break`, or `continue` in a block.\n" +
        "Parenthesized subexpressions are detected from source positions.\n" +
        "\n" +
        "Options:\n" +
        "  -C <dir>              Change to <dir> before resolving input files and\n" +
        "                        package patterns; must be the first command option\n" +
        "                        (global -v/-q/--color may precede it);\n" +
        "                        missing/non-directory exits 2\n" +
        "  --json, --message-format=json\n" +
        "                        Print diagnostics as JSON on stdout\n" +
        "  -h, --help            Show this help\n" +
        "\n" +
        "Exit status: 0 when clean, 1 when any warning or error is reported, 2 for\n" +
        "usage or missing-file errors.  JSON output is {{\"ok\":...,\"diagnostics\":[...]}}\n" +
        "with severity \"warning\" or \"error\".\n"
}

function stage1_main_doc_help() -> string {
    return "" +
        "\n" +
        "Usage:\n" +
        "  x doc <file.x> [-o out.md] [--all]\n" +
        "\n" +
        "Generate Markdown API documentation from an X source file (parse only; no\n" +
        "imports, type checking, or lowering).  Prints `# module <name>`, a summary\n" +
        "count line, and one section per top-level exported declaration with its\n" +
        "signature in an `x` code block.  Doc text is taken from contiguous `///` or\n" +
        "`//` comment lines immediately above the declaration; a blank line or any\n" +
        "other source line ends the block.  With an explicit `export` list in the\n" +
        "module, only exported declarations are documented unless --all is given\n" +
        "(legacy modules without `export` are all public).  With `-o`, the document is\n" +
        "written to <out.md> instead of stdout.\n" +
        "\n" +
        "Options:\n" +
        "  -o <path>   Write Markdown to <path> instead of stdout\n" +
        "  --all       Include non-exported declarations\n" +
        "  -h, --help  Show this help\n" +
        "\n" +
        "Exit status: 0 on success, 1 on parse errors (normal error format),\n" +
        "2 for usage or missing-file errors.\n"
}

function stage1_main_fmt_help() -> string {
    return `
Usage:
  x fmt [options] [file.x ...]

Format X source code in the canonical style.  With no files, read stdin and
write the formatted source to stdout.  Comments, literal spellings, and X
syntax are preserved; formatting is idempotent.

Options:
  -w, --write       Write formatted source back to each file in place
  -l, --list        List files whose formatting differs (exit 1 if any)
      --check       Alias of -l
  -d, --diff        Print a unified-style line diff for changed files
      --ast-check   Parse-check only; print no formatted source
  -h, --help        Show this help

Exit status: 0 success, 1 syntax error or -l/--check changes, 2 usage or
missing-file error.
`
}

function stage1_main_emit_c_help() -> string {
    return `
Usage:
  x emit-c <file.x> [-o out.c]

Emit the C23 translation unit for an X source file.

Options:
  -o <path>               Write generated C23 source to <path> instead of stdout
  -h, --help              Show this help

Environment:
  X_STDLIB  standard library root (default: <XROOT>/stdlib)
`
}

function stage1_main_xir_help() -> string {
    return `
Usage:
  x xir <file.x> [-o out.xir]

Print the XIR text for an X source file to stdout, or write it to a file.

Options:
  -o <path>               Write XIR text to <path> instead of stdout
  -h, --help              Show this help
`
}

function stage1_main_check_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x check <file.x>... [options]\n" +
        "\n" +
        "Run the frontend pipeline only (parse, stdlib imports, interface check,\n" +
        "lower to XIR).  Does not emit C and does not invoke a C compiler.\n" +
        "On success nothing is printed and the exit status is 0.\n" +
        "\n" +
        "Each input may be a .x file or a package pattern (`.`, `./dir`, `./dir/...`,\n" +
        "`dir/...`, `./...`, `...`) expanded through the nearest x.mod module root\n" +
        "(or workspace modules for `./...`/`...`).  All .x files including tests are\n" +
        "checked; patterns matching no files exit 2.\n" +
        "\n" +
        "Options:\n" +
        "  -I <dir>                Add <dir> to the X module import search path\n" +
        "                          (searched before the standard library roots)\n" +
        "  --json, --message-format=json\n" +
        "                          Print diagnostics as JSON on stdout\n" +
        "  -h, --help              Show this help\n"
}

function stage1_main_env_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x env [NAME...] [--json]\n" +
        "  x env -json [NAME...]\n" +
        "\n" +
        "Print resolved toolchain environment values.\n" +
        "With no NAME, prints every known NAME=value line in fixed order.\n" +
        "With NAME(s), prints only the value(s), one per line.\n" +
        "With --json (or -json), prints one JSON object with keys sorted by name\n" +
        "containing all values, or only the named values when NAME(s) are given.\n" +
        "\n" +
        "Names:\n" +
        "  XROOT     repository root (ancestor containing stdlib, else cwd)\n" +
        "  XVERSION  compiler version number\n" +
        "  XSTDLIB   X_STDLIB if set, else <XROOT>/stdlib\n" +
        "  XCACHE    X_CACHE if set, else <XROOT>/.xcache\n" +
        "  XCC       X_CC if set, else \"zig cc\" on Windows / cc on Unix\n" +
        "  XCFLAGS   X_CFLAGS (else empty)\n" +
        "  XOS       windows, linux, macos, or unix\n" +
        "  XARCH     amd64, arm64, etc. (else unknown)\n" +
        "  XTARGET   XARCH-XOS\n" +
        "\n" +
        "Options:\n" +
        "  --json, -json           Print a JSON object (sorted keys) instead of lines\n" +
        "  -h, --help              Show this help\n"
}

function stage1_main_bench_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x bench <file.x> [options]\n" +
        "\n" +
        "Compile an X source file once (same frontend pipeline and default C compiler\n" +
        "settings as `x run`, -O 3 by default) and run the produced executable N times,\n" +
        "measuring wall-clock duration in milliseconds for each run.  This is a\n" +
        "whole-program timing tool for one X program, not a Go/Rust benchmark\n" +
        "framework: it does not run per-function benchmarks or compute statistical\n" +
        "confidence intervals.\n" +
        "\n" +
        "The program is always run with no arguments; its stdout/stderr are captured\n" +
        "and not printed.  Warmup runs execute the program untimed before timed runs.\n" +
        "When any run exits non-zero or times out, benchmarking stops and reports the\n" +
        "error.\n" +
        "\n" +
        "Options:\n" +
        "  -n <count>, --count <count>, --count=<count>\n" +
        "                          Number of timed runs (positive integer, default: 5)\n" +
        "  --warmup <count>        Untimed warmup runs before timing (non-negative\n" +
        "                          integer, default: 0)\n" +
        "  -timeout <seconds>      Per-run timeout in seconds (positive number,\n" +
        "                          default: 60)\n" +
        "  --cc <command>          C compiler command (default: X_CC, else \"zig cc\"/cc)\n" +
        "  --cflags <flags>        Extra C compiler flags (default: X_CFLAGS)\n" +
        "  -O <level>, --opt <level>\n" +
        "                          Optimization level: 0, 1, 2, 3, or s (default: 3)\n" +
        "  -g, --debug             Add -g to the C compiler command\n" +
        "  --release               Use the default release optimization level (3)\n" +
        "  --json                  Print one JSON object on stdout instead of lines\n" +
        "  --                      End of options (no program arguments are accepted)\n" +
        "  -h, --help              Show this help\n" +
        "\n" +
        "Output:\n" +
        "  Human (stdout): first line\n" +
        "    bench <file> n=<count> min=<x>ms mean=<x>ms median=<x>ms\n" +
        "  with one-decimal milliseconds.  With -v, one `run <i>: <x>ms` line per\n" +
        "  timed run follows (i is 1-based).  Program output is never printed.\n" +
        "  JSON (stdout, one line, keys in this order):\n" +
        "    {{\"ok\":true,\"file\":\"<file>\",\"runs\":<count>,\"durations_ms\":[...],\n" +
        "     \"min_ms\":<x>,\"mean_ms\":<x>,\"median_ms\":<x>}}\n" +
        "  On a program failure or timeout with --json:\n" +
        "    {{\"ok\":false,\"file\":\"<file>\",\"error\":\"<message>\"}}\n" +
        "\n" +
        "Errors:\n" +
        "  A program that exits non-zero prints `error: program exited with status N`\n" +
        "  on stderr and exits with status N; a timeout prints\n" +
        "  `error: timed out after <seconds>s` and exits 1.\n" +
        "  Frontend errors use the normal `file:line:col: error: message` format with\n" +
        "  a source snippet and exit 1; C compiler failures report the captured\n" +
        "  compiler diagnostic and exit 1.  With --json these are reported as the\n" +
        "  failure object above.\n" +
        "  Usage errors (unknown options, invalid counts, unexpected arguments) print\n" +
        "  `x bench: ...` plus this help on stderr and exit 2.  A missing or unreadable\n" +
        "  input file prints `x bench: <message>` on stderr and exits 2 even with\n" +
        "  --json (no JSON object is printed).\n" +
        "\n" +
        "Exit status: 0 when all runs exit 0; the program's exit status when it fails;\n" +
        "1 on timeout or compile errors; 2 for usage errors or missing input files.\n"
}

function stage1_main_profile_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x profile <file.x> [options]\n" +
        "\n" +
        "Compile an X source file and run it once, reporting wall-clock timings for\n" +
        "each phase: frontend lowering (lower), XIR to C code generation (codegen),\n" +
        "C compiler invocation (cc), and the program run (run); total is the sum of\n" +
        "the four phases.  This is a compile/run phase timing breakdown, not a\n" +
        "sampling CPU profiler and not a pprof generator: it reports phase totals for\n" +
        "the whole command, not call stacks or per-function samples.\n" +
        "\n" +
        "Program stdout/stderr is captured and not printed unless -v is given.  The C\n" +
        "compiler output is captured and shown only on failure (or with -v).  The\n" +
        "compiled program is run with no arguments and a fixed 120 second timeout.\n" +
        "\n" +
        "Options:\n" +
        "  --cc <command>          C compiler command (default: X_CC, else \"zig cc\"/cc)\n" +
        "  --cflags <flags>        Extra C compiler flags (default: X_CFLAGS)\n" +
        "  -O <level>, --opt <level>\n" +
        "                          Optimization level: 0, 1, 2, 3, or s (default: 3)\n" +
        "  -g, --debug             Add -g to the C compiler command\n" +
        "  --release               Use the default release optimization level (3)\n" +
        "  --json                  Print one JSON object on stdout instead of lines\n" +
        "  --                      End of options (no program arguments are accepted)\n" +
        "  -h, --help              Show this help\n" +
        "\n" +
        "Output:\n" +
        "  Human (stdout), fixed order, one-decimal milliseconds:\n" +
        "    lower: <x>ms\n" +
        "    codegen: <x>ms\n" +
        "    cc: <x>ms\n" +
        "    run: <x>ms\n" +
        "    total: <x>ms\n" +
        "  JSON (stdout, one line, keys in this order):\n" +
        "    {{\"ok\":true,\"file\":\"<file>\",\"lower_ms\":<x>,\"codegen_ms\":<x>,\n" +
        "     \"cc_ms\":<x>,\"run_ms\":<x>,\"total_ms\":<x>}}\n" +
        "  On a program failure or timeout with --json:\n" +
        "    {{\"ok\":false,\"file\":\"<file>\",\"error\":\"<message>\"}}\n" +
        "\n" +
        "Errors:\n" +
        "  A program that exits non-zero prints `error: program exited with status N`\n" +
        "  on stderr and exits with status N; a timeout prints\n" +
        "  `error: timed out after 120s` and exits 1.\n" +
        "  Frontend errors use the normal `file:line:col: error: message` format with\n" +
        "  a source snippet and exit 1; C compiler failures print the captured\n" +
        "  compiler diagnostic on stderr and exit 1.  With --json these are reported\n" +
        "  as the failure object above.\n" +
        "  Usage errors (unknown options, unexpected arguments) print `x profile: ...`\n" +
        "  plus this help on stderr and exit 2.  A missing or unreadable input file\n" +
        "  prints `x profile: <message>` on stderr and exits 2 even with --json (no\n" +
        "  JSON object is printed).\n" +
        "\n" +
        "Exit status: 0 on success; the program's exit status when it fails; 1 on\n" +
        "timeout or compile errors; 2 for usage errors or missing input files.\n"
}

function stage1_main_mod_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x mod <subcommand> [options]\n" +
        "\n" +
        "Manage the module manifest x.mod in the current directory.  x.mod is\n" +
        "line-oriented text with `module <path>`, an optional `x <version>`\n" +
        "compatibility line, and `require <module-path>` lines.\n" +
        "\n" +
        "Subcommands:\n" +
        "  init [path]   Create x.mod with `module <path>` and `x 0.1.0`; without\n" +
        "                path the module path is derived from the directory name\n" +
        "  tidy          Validate requires and run the frontend check over every\n" +
        "                non-test .x file in the current module.  X has no network\n" +
        "                or package registry: tidy never edits x.mod or downloads\n" +
        "                anything.\n" +
        "\n" +
        "Options:\n" +
        "  -h, --help    Show this help\n" +
        "\n" +
        "Run `x mod <subcommand> --help` for subcommand details.\n"
}

function stage1_main_mod_init_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x mod init [path]\n" +
        "\n" +
        "Create x.mod in the current directory containing `module <path>` and\n" +
        "`x 0.1.0`.  When path is omitted it is derived from the current directory\n" +
        "basename (invalid characters are replaced with `_`, an empty name becomes\n" +
        "`module`).  The path is validated with the x.mod rules: non-empty, only\n" +
        "letters, digits, `_ - . /`, no leading or trailing `/`, no `//`, and no\n" +
        "`.` or `..` segments.  Prints `created x.mod (module <path>)`.\n" +
        "\n" +
        "Options:\n" +
        "  -h, --help    Show this help\n" +
        "\n" +
        "Exit status: 0 on success, 2 on errors (including when x.mod already\n" +
        "exists).\n"
}

function stage1_main_mod_tidy_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x mod tidy\n" +
        "\n" +
        "Validate x.mod in the current directory and run the frontend check (parse,\n" +
        "stdlib imports, interface check, lower to XIR) over every non-test .x file\n" +
        "under the current module root; directories starting with `.` or `_` are\n" +
        "skipped.\n" +
        "\n" +
        "Every `require <module-path>` must resolve either to a module path declared\n" +
        "by a workspace module (each x.work `use` directory's x.mod, searching\n" +
        "upward from the current directory) or to a standard library module whose\n" +
        "file basename matches the last segment of the requirement.  X has no\n" +
        "network or package registry: tidy never modifies x.mod and never downloads\n" +
        "anything.\n" +
        "\n" +
        "On success prints `tidy ok (<N> packages, <M> files)`.\n" +
        "Exit status: 0 when tidy, 1 on unresolved requires or frontend errors,\n" +
        "2 when x.mod is missing or malformed, or for usage errors.\n"
}

function stage1_main_work_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x work <subcommand> [options]\n" +
        "\n" +
        "Manage the workspace manifest x.work in the current directory.  x.work is\n" +
        "line-oriented text with `use <dir>` directives.\n" +
        "\n" +
        "Subcommands:\n" +
        "  init [dirs...]  Create x.work (fails if it already exists).  With no dirs,\n" +
        "                  adds `use .` when x.mod exists here, else writes an empty\n" +
        "                  workspace.  Each dir must contain x.mod.\n" +
        "  use [dirs...]   Add dirs to x.work, creating it when missing.  Each dir\n" +
        "                  must contain x.mod.  With no dirs, print the existing\n" +
        "                  `use <dir>` lines.\n" +
        "\n" +
        "Options:\n" +
        "  -h, --help      Show this help\n" +
        "\n" +
        "Run `x work <subcommand> --help` for subcommand details.\n"
}

function stage1_main_work_init_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x work init [dirs...]\n" +
        "\n" +
        "Create x.work in the current directory.  Fails with exit status 2 when\n" +
        "x.work already exists.\n" +
        "\n" +
        "With no directory arguments: if x.mod exists in the current directory the\n" +
        "workspace contains `use .`; otherwise an empty x.work (header comment only)\n" +
        "is created.\n" +
        "\n" +
        "Each directory argument must be a directory containing x.mod.  Paths are\n" +
        "stored as given with `/` separators (a trailing `/` is stripped, `.` stays\n" +
        "`.`); whitespace in paths is rejected because x.work is single-token per\n" +
        "line.  All arguments are validated before anything is written.  The file is\n" +
        "written canonically: header comment, then one `use <dir>` line per entry in\n" +
        "argument order with duplicates removed, LF line endings.  Prints\n" +
        "`created x.work`.\n" +
        "\n" +
        "Options:\n" +
        "  -h, --help    Show this help\n" +
        "\n" +
        "Exit status: 0 on success, 2 on errors.\n"
}

function stage1_main_work_use_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x work use [dirs...]\n" +
        "\n" +
        "Add workspace module directories to x.work in the current directory,\n" +
        "creating x.work when it does not exist.  Each dir must be a directory\n" +
        "containing x.mod and must not contain whitespace; all arguments are\n" +
        "validated before anything is written.\n" +
        "\n" +
        "Existing `use` lines are kept in order.  A dir that resolves to a directory\n" +
        "already listed (including equivalent `./` spellings) is not added again.\n" +
        "The file is rewritten in canonical form: header comment, then one\n" +
        "`use <dir>` line per entry, LF line endings.\n" +
        "\n" +
        "For each newly added dir prints `use <dir>`; for each already-listed dir\n" +
        "prints `already used <dir>`.  With no arguments, creates an empty x.work if\n" +
        "missing and prints the existing `use <dir>` lines (nothing else).\n" +
        "\n" +
        "Options:\n" +
        "  -h, --help    Show this help\n" +
        "\n" +
        "Exit status: 0 on success, 2 on errors.\n"
}

function stage1_main_list_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x list [path] [--json]\n" +
        "  x list -m [--json]\n" +
        "\n" +
        "With no path, recursively scans X_STDLIB (default: <XROOT>/stdlib) for *.x\n" +
        "files and prints their module names (paths relative to X_STDLIB without .x),\n" +
        "sorted, one per line.\n" +
        "\n" +
        "With a directory path, lists *.x files relative to that directory (one per\n" +
        "line, extension kept).  With a file path, prints its module name (basename\n" +
        "without .x).  --json prints a JSON array of strings instead of lines.\n" +
        "\n" +
        "With -m, finds the nearest x.mod walking up from the current directory and\n" +
        "prints its module path (one line).  With --json prints a single object\n" +
        "{{\"path\":...,\"dir\":...,\"version\":...}} where version is empty when absent.\n" +
        "-m does not scan the standard library.\n" +
        "\n" +
        "Options:\n" +
        "  -m          Print the nearest x.mod module manifest\n" +
        "  --json      Print JSON instead of lines\n" +
        "  -h, --help  Show this help\n" +
        "\n" +
        "Exit status: 0 on success, 2 on usage errors, a missing path, or (with -m)\n" +
        "a missing or malformed x.mod.\n"
}

function stage1_main_clean_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x clean [--dry-run]\n" +
        "\n" +
        "Remove the resolved XCACHE directory (X_CACHE, else <XROOT>/.xcache).  Prints\n" +
        "`removed <path>` on success or `nothing to clean` when it does not exist.\n" +
        "\n" +
        "For safety only the resolved cache directory is removed (symlinks are not\n" +
        "followed); paths that are empty, `.`, `/` (or a drive root), the repository\n" +
        "root, the standard library root, the current directory, or any ancestor of\n" +
        "those are refused with exit status 2.\n" +
        "\n" +
        "Options:\n" +
        "  -n, --dry-run   Print what would be removed without deleting anything\n" +
        "  -h, --help      Show this help\n" +
        "\n" +
        "Exit status: 0 when cleaned or nothing to clean, 1 on removal failure,\n" +
        "2 for usage errors or unsafe paths.\n"
}

function stage1_main_init_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x init [dir] [--force]\n" +
        "\n" +
        "Scaffold a minimal X project by creating main.x (a hello program) and\n" +
        "x.mod (`module <dirname>` with `x 0.1.0`).  The target directory defaults\n" +
        "to the current directory and is created if needed.  A non-empty directory\n" +
        "is refused unless --force is given; existing files other than main.x and\n" +
        "x.mod are left untouched (--force overwrites main.x and x.mod).  Prints one\n" +
        "`created <path>` line for each written file.\n" +
        "\n" +
        "Options:\n" +
        "  --force     Allow writing main.x and x.mod into a non-empty directory\n" +
        "  -h, --help  Show this help\n" +
        "\n" +
        "Exit status: 0 on success, 2 on errors.\n"
}

function stage1_main_new_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x new <dir> [--force]\n" +
        "\n" +
        "Create a new directory containing main.x (a hello program) and x.mod\n" +
        "(`module <dirname>` with `x 0.1.0`).  Requires a directory argument; the\n" +
        "directory may not exist yet or must be empty.  A non-empty directory is\n" +
        "refused unless --force is given; existing files other than main.x and x.mod\n" +
        "are left untouched (--force overwrites main.x and x.mod).  Prints one\n" +
        "`created <path>` line for each written file.\n" +
        "\n" +
        "Options:\n" +
        "  --force     Allow writing main.x and x.mod into a non-empty directory\n" +
        "  -h, --help  Show this help\n" +
        "\n" +
        "Exit status: 0 on success, 2 on errors.\n"
}

function stage1_main_version_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x version [--short]\n" +
        "\n" +
        "Print the compiler version.\n" +
        "\n" +
        "Options:\n" +
        "  --short                 Print only the version number (e.g. 0.1.0)\n" +
        "  -h, --help              Show this help\n"
}

function stage1_main_help_help() -> string {
    return "\n" +
        "Usage:\n" +
        "  x help [command]\n" +
        "\n" +
        "Show general help, or help for one command.\n" +
        "\n" +
        "Commands:\n" +
        "  build, run, bench, profile, diff-opt, xir, check, env, test, list, clean,\n" +
        "  init, new, vet, doc, fmt, mod, work, cc, ar, nm, objdump, strip, go, zig,\n" +
        "  cargo, rustc, rustfmt, clippy, rustdoc, version, help\n"
}

function stage1_main_help_for(command: string) -> Option<string> {
    if command == "build" then {
        return Option.some(value: stage1_main_build_help())
    }
    if command == "run" then {
        return Option.some(value: stage1_main_run_help())
    }
    if command == "interp" then {
        return Option.some(value: stage1_main_interp_help())
    }
    if command == "test" then {
        return Option.some(value: stage1_main_test_help())
    }
    if command == "vet" then {
        return Option.some(value: stage1_main_vet_help())
    }
    if command == "doc" then {
        return Option.some(value: stage1_main_doc_help())
    }
    if command == "fmt" then {
        return Option.some(value: stage1_main_fmt_help())
    }
    if command == "bench" then {
        return Option.some(value: stage1_main_bench_help())
    }
    if command == "profile" then {
        return Option.some(value: stage1_main_profile_help())
    }
    if command == "mod" then {
        return Option.some(value: stage1_main_mod_help())
    }
    if command == "work" then {
        return Option.some(value: stage1_main_work_help())
    }
    if command == "emit-c" then {
        return Option.some(value: stage1_main_emit_c_help())
    }
    if command == "xir" then {
        return Option.some(value: stage1_main_xir_help())
    }
    if command == "check" then {
        return Option.some(value: stage1_main_check_help())
    }
    if command == "env" then {
        return Option.some(value: stage1_main_env_help())
    }
    if command == "diff-opt" then {
        return Option.some(value: stage1_driver_diff_opt_help())
    }
    if command == "list" then {
        return Option.some(value: stage1_main_list_help())
    }
    if command == "clean" then {
        return Option.some(value: stage1_main_clean_help())
    }
    if command == "init" then {
        return Option.some(value: stage1_main_init_help())
    }
    if command == "new" then {
        return Option.some(value: stage1_main_new_help())
    }
    if command == "version" then {
        return Option.some(value: stage1_main_version_help())
    }
    if command == "help" then {
        return Option.some(value: stage1_main_help_help())
    }
    when stage1_toolchain_help.for(command) is {
        Option.some(value: text) => {
            return Option.some(value: text)
        }
        Option.none => { }
    }
    return Option.none
}

function stage1_main_help_or_usage(command: string) -> string {
    when stage1_main_help_for(command) is {
        Option.some(value: text) => { return text }
        Option.none => { return stage1_main_usage_text() }
    }
    return stage1_main_usage_text()
}

// ---------------------------------------------------------------- output helpers

function stage1_main_write_stderr(text: string) {
    when io.write_text(io.stderr(), text) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
}

function stage1_main_write_stdout(text: string) {
    when io.write_text(io.stdout(), text) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            stage1_main_write_stderr("x: cannot write stdout: " + e.message + "\n")
            os.exit(2)
        }
    }
}

function stage1_main_fail(message: string) {
    stage1_main_write_stderr("x: " + message + "\n")
    os.exit(2)
}

// Mirrors compiler/bin/x.ml `fail_cmd`: error line plus the command's help
// (or general usage), written to stderr with exit status 2.
function stage1_main_fail_cmd(command: string, message: string) {
    let mutable prefix = "x"
    if command != "" then {
        prefix = "x " + command
    }
    stage1_main_write_stderr(prefix + ": " + message + "\n" + stage1_main_help_or_usage(command) + "\n")
    os.exit(2)
}

// Mirrors stage0 Xcli_* `fail_io`: one-line message with command prefix and
// exit status 2 without printing command help.
function stage1_main_fail_io(command: string, message: string) {
    let mutable prefix = "x"
    if command != "" then {
        prefix = "x " + command
    }
    stage1_main_write_stderr(prefix + ": " + message + "\n")
    os.exit(2)
}

// ---------------------------------------------------------------- clean lstat/removal

choice Stage1MainCacheKind {
    cache_missing,
    cache_dir,
    cache_link,
    cache_other,
}

// Classifies a path like compiler/lib/xcli_util.ml `lstat_kind` without
// following symlinks.  osx.lstat exposes lstat metadata; a link is reported
// as neither file nor directory and is checked against `metadata` (stat) to
// separate links from other special files.
function stage1_main_cache_kind(path: string) -> Stage1MainCacheKind {
    when osx.lstat(path) is {
        Result.ok(value: info) => {
            if info.is_directory then {
                return Stage1MainCacheKind.cache_dir
            }
            if info.is_file then {
                return Stage1MainCacheKind.cache_other
            }
            when filesystem.metadata(path) is {
                Result.ok(value: target) => {
                    if target.is_file or target.is_directory then {
                        return Stage1MainCacheKind.cache_link
                    }
                    return Stage1MainCacheKind.cache_other
                }
                Result.error(problem: _e) => {
                    return Stage1MainCacheKind.cache_link
                }
            }
        }
        Result.error(problem: _e) => {
            if filesystem.exists(path) then {
                if filesystem.is_directory(path) then {
                    return Stage1MainCacheKind.cache_dir
                }
                return Stage1MainCacheKind.cache_other
            }
            return Stage1MainCacheKind.cache_missing
        }
    }
    return Stage1MainCacheKind.cache_missing
}

// Recursively removes a path like xcli_util.ml `remove_tree` (lstat semantics:
// symlinks are unlinked, never followed).
function stage1_main_remove_tree(path: string) -> Result<unit, string> {
    when stage1_main_cache_kind(path) is {
        Stage1MainCacheKind.cache_missing => {
            return Result.ok(value: ())
        }
        Stage1MainCacheKind.cache_dir => {
            when filesystem.list_directory(path) is {
                Result.error(problem: e) => {
                    return Result.error(problem: e.message)
                }
                Result.ok(value: entries) => {
                    let mutable i = 0
                    while i < entries.length() {
                        let child = stage1_main_join_path(path, entries[i].name)
                        when stage1_main_remove_tree(child) is {
                            Result.ok(value: _) => { }
                            Result.error(problem: message) => {
                                return Result.error(problem: message)
                            }
                        }
                        i += 1
                    }
                    when filesystem.remove_directory(path) is {
                        Result.ok(value: _) => {
                            return Result.ok(value: ())
                        }
                        Result.error(problem: e) => {
                            return Result.error(problem: e.message)
                        }
                    }
                }
            }
            return Result.error(problem: "unreachable")
        }
        Stage1MainCacheKind.cache_link => {
            when filesystem.remove_file(path) is {
                Result.ok(value: _) => {
                    return Result.ok(value: ())
                }
                Result.error(problem: _e) => {
                    when filesystem.remove_directory(path) is {
                        Result.ok(value: _) => {
                            return Result.ok(value: ())
                        }
                        Result.error(problem: second) => {
                            return Result.error(problem: second.message)
                        }
                    }
                }
            }
            return Result.error(problem: "unreachable")
        }
        Stage1MainCacheKind.cache_other => {
            when filesystem.remove_file(path) is {
                Result.ok(value: _) => {
                    return Result.ok(value: ())
                }
                Result.error(problem: e) => {
                    return Result.error(problem: e.message)
                }
            }
            return Result.error(problem: "unreachable")
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_main_join_path(dir: string, name: string) -> string {
    let length = dir.length()
    if length > 0 and (dir[length - 1] == '/' or dir[length - 1] == '\\') then {
        return dir + name
    }
    return path.join([dir, name])
}

function stage1_main_read_source(path: string) -> string {
    when filesystem.read_text(path) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => {
            stage1_main_fail("cannot read `" + path + "`: " + e.message)
        }
    }
    return ""
}

function stage1_main_write_file(path: string, content: string) {
    when filesystem.write_text(path, content) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            stage1_main_fail("cannot write `" + path + "`: " + e.message)
        }
    }
}

// ---------------------------------------------------------------- commands

function stage1_main_handle_help(rest: [string]) {
    let parsed = stage1_driver.parse_help_args(rest)
    if parsed.error != "" then {
        if parsed.global_error then {
            stage1_main_fail_cmd("help", parsed.error)
        }
        stage1_main_write_stderr("x help: " + parsed.error + "\n" + stage1_main_usage_text() + "\n")
        os.exit(2)
    }
    if parsed.wants_usage then {
        stage1_main_write_stdout(stage1_main_usage_text())
        return
    }
    if parsed.has_topic then {
        when stage1_main_help_for(parsed.topic) is {
            Option.some(value: text) => {
                stage1_main_write_stdout(text)
                return
            }
            Option.none => {
                stage1_main_write_stderr("x help: unknown command `" + parsed.topic + "`\n" + stage1_main_usage_text() + "\n")
                os.exit(2)
            }
        }
    }
}

function stage1_main_handle_version(rest: [string]) {
    let parsed = stage1_driver.parse_version_args(rest)
    if parsed.error != "" then {
        stage1_main_fail_cmd("version", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_version_help())
        return
    }
    if parsed.short then {
        stage1_main_write_stdout(stage1_driver.version_short() + "\n")
    } else {
        stage1_main_write_stdout(stage1_driver.version_text() + "\n")
    }
}

function stage1_main_handle_env(rest: [string]) {
    let parsed = stage1_driver.parse_env_args(rest)
    if parsed.error != "" then {
        stage1_main_fail_cmd("env", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_env_help())
        return
    }
    let entries = stage1_driver.env_values()
    if parsed.names.length() == 0 then {
        if parsed.json then {
            stage1_main_write_stdout(stage1_driver.env_format_json(entries))
        } else {
            stage1_main_write_stdout(stage1_driver.env_format_all(entries))
        }
        return
    }
    let mutable values: [string] = []
    let mutable selected: [Stage1DriverEnvVar] = []
    let mutable i = 0
    while i < parsed.names.length() {
        let name = parsed.names[i]
        when stage1_driver.env_find(entries, name) is {
            Option.some(value: value) => {
                values.push(value)
                selected.push(Stage1DriverEnvVar(name: name, value: value))
            }
            Option.none => {
                stage1_main_fail_cmd("env", "unknown variable `" + name + "`")
            }
        }
        i += 1
    }
    if parsed.json then {
        stage1_main_write_stdout(stage1_driver.env_format_json(selected))
    } else {
        stage1_main_write_stdout(stage1_driver.env_format_values(values))
    }
}

// Applies a parsed `--jobs N` / `-j N` limit to the pipeline scheduler by
// overriding the `X_JOBS` environment variable (stage1_parallel.default_policy
// reads X_JOBS), so `--jobs 1` yields a single-worker non-parallel schedule
// and `--jobs 8` yields up to eight parallel workers.
function stage1_main_apply_jobs_override(jobs: integer) {
    if jobs > 0 then {
        when os.set_environment("X_JOBS", string(jobs)) is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => { }
        }
        // The FTLC scheduler gives the explicit override priority over both
        // the ambient X_JOBS and any ambient X_JOBS_EXPLICIT value.
        when os.set_environment("X_JOBS_EXPLICIT", string(jobs)) is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => { }
        }
    }
}

function stage1_main_args_have_force_rebuild(args: [string]) -> boolean {
    let mutable i = 0
    while i < args.length() {
        if args[i] == "-a" then {
            return true
        }
        i += 1
    }
    return false
}

// Strips `-j`/`--jobs <n>` / `--jobs=<n>` from xir/emit-c arguments (the
// stage1 pipeline is single-threaded, the limit is accepted for stage0 CLI
// parity and validated as a positive integer).
function stage1_main_extract_jobs(command: string, args: [string]) -> Result<[string], string> {
    let mutable out: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-j" or a == "--jobs" then {
            if i + 1 >= args.length() then {
                return Result.error(problem: "option `-j`/`--jobs` requires a value")
            }
            when stage1_driver_parse_positive_int(args[i + 1]) is {
                Option.some(value: n) => { stage1_main_apply_jobs_override(n) }
                Option.none => {
                    return Result.error(problem: "invalid job count `" + args[i + 1] + "` (expected a positive integer)")
                }
            }
            i += 2
        } else if strings.starts_with(a, "--jobs=") then {
            let v = a[from 7 until a.length()]
            when stage1_driver_parse_positive_int(v) is {
                Option.some(value: n) => { stage1_main_apply_jobs_override(n) }
                Option.none => {
                    return Result.error(problem: "invalid job count `" + v + "` (expected a positive integer)")
                }
            }
            i += 1
        } else {
            out.push(a)
            i += 1
        }
    }
    return Result.ok(value: out)
}

function stage1_main_handle_emit(command: string, rest: [string]) {
    let hooks = stage1_cli_hooks.parse_args(rest)
    if hooks.error != "" then {
        stage1_main_fail_cmd(command, hooks.error)
    }
    let no_jobs = stage1_main_extract_jobs(command, hooks.remaining)
    let mutable emit_args: [string] = []
    when no_jobs is {
        Result.ok(value: vals) => { emit_args = vals }
        Result.error(problem: message) => { stage1_main_fail_cmd(command, message) }
    }
    let parsed = stage1_driver.parse_emit_args(emit_args)
    if parsed.error != "" then {
        stage1_main_fail_cmd(command, parsed.error)
    }
    if parsed.help then {
        if command == "emit-c" then {
            stage1_main_write_stdout(stage1_main_emit_c_help())
        } else {
            stage1_main_write_stdout(stage1_main_xir_help())
        }
        return
    }
    let pipeline_error = stage1_cli_hooks.pipeline_validate(hooks.pipeline)
    if pipeline_error != "" then {
        stage1_main_fail_cmd(command, pipeline_error)
    }
    if not parsed.has_input then {
        stage1_main_fail_cmd(command, "missing input file")
    }
    let source = stage1_main_read_source(parsed.input)
    when stage1_cli_hooks.pipeline_lower(source, [], hooks.pipeline, "") is {
        Result.ok(value: xir) => {
            if hooks.has_facts then {
                when stage1_cli_hooks.facts_write(source, parsed.input, [], hooks.facts, hooks.pipeline, "") is {
                    Result.ok(value: _) => { }
                    Result.error(problem: message) => {
                        stage1_main_write_stderr("x: " + message + "\n")
                        os.exit(2)
                    }
                }
            }
            if command == "emit-c" then {
                when stage1_driver.codegen(xir) is {
                    Result.ok(value: c) => {
                        if parsed.has_output then {
                            stage1_main_write_file(parsed.output, c)
                        } else {
                            stage1_main_write_stdout(c)
                        }
                    }
                    Result.error(problem: e) => {
                        stage1_main_write_stderr(stage1_driver.format_error(parsed.input, source, e))
                        os.exit(2)
                    }
                }
            } else {
                let text = stage1_xir.dump_program(xir)
                if parsed.has_output then {
                    stage1_main_write_file(parsed.output, text)
                } else {
                    stage1_main_write_stdout(text)
                }
            }
        }
        Result.error(problem: e) => {
            stage1_main_write_stderr(stage1_driver.format_error(parsed.input, source, e))
            os.exit(2)
        }
    }
}

function stage1_main_check_fail_pattern(arg: string, message: string, json: boolean) {
    if json then {
        let mutable diags: [Stage1DriverJsonDiagnostic] = []
        diags.push(stage1_driver.json_error_diag_phase(arg, 0, 0, message, "cli"))
        stage1_main_write_stdout(stage1_driver.json_render(false, diags))
    } else {
        stage1_main_write_stderr("x check: " + message + "\n")
    }
    os.exit(2)
}

function stage1_main_handle_check(rest: [string]) {
    let parsed = stage1_driver.parse_check_args(rest)
    if parsed.error != "" then {
        stage1_main_fail_cmd("check", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_check_help())
        return
    }
    if parsed.files.length() == 0 then {
        stage1_main_fail_cmd("check", "missing input file")
    }
    let cwd = stage1_driver.env_current_directory()
    let mutable files: [string] = []
    let mutable arg_index = 0
    while arg_index < parsed.files.length() {
        let arg = parsed.files[arg_index]
        if stage1_driver.pkg_is_pattern_arg(arg) then {
            when stage1_driver.pkg_expand_files(arg, cwd) is {
                Result.ok(value: expanded) => {
                    if expanded.length() == 0 then {
                        stage1_main_check_fail_pattern(arg,
                            "no X source files matched `" + arg + "`", parsed.json)
                    }
                    let mutable expand_index = 0
                    while expand_index < expanded.length() {
                        files.push(expanded[expand_index])
                        expand_index += 1
                    }
                }
                Result.error(problem: message) => {
                    stage1_main_check_fail_pattern(arg, message, parsed.json)
                }
            }
        } else {
            files.push(arg)
        }
        arg_index += 1
    }
    let mutable diagnostics: [Stage1DriverJsonDiagnostic] = []
    let mutable had_error = false
    let mutable had_missing = false
    let mutable i = 0
    while i < files.length() {
        let file = files[i]
        when filesystem.read_text(file) is {
            Result.ok(value: source) => {
                when stage1_driver.lower_source_with_dirs(source, parsed.includes) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => {
                        had_error = true
                        if parsed.json then {
                            let mutable line = e.line
                            let mutable column = e.column
                            if line < 1 then {
                                line = 0
                                column = 0
                            }
                            diagnostics.push(stage1_driver.json_error_diag_phase(file, line, column, e.message, e.phase))
                        } else {
                            stage1_main_write_stderr(stage1_driver.format_error(file, source, e))
                        }
                    }
                }
            }
            Result.error(problem: e) => {
                had_missing = true
                let message = file + ": " + e.message
                if parsed.json then {
                    diagnostics.push(stage1_driver.json_error_diag_phase(file, 0, 0, message, "io"))
                } else {
                    stage1_main_write_stderr("x: " + message + "\n")
                }
            }
        }
        i += 1
    }
    if parsed.json then {
        let ok = not had_error and not had_missing
        stage1_main_write_stdout(stage1_driver.json_render(ok, diagnostics))
    }
    if had_missing then {
        os.exit(2)
    }
    if had_error then {
        os.exit(1)
    }
}

// ---------------------------------------------------------------- Wave 2 commands

function stage1_main_handle_list(rest: [string]) {
    let filtered = stage1_driver_filter_globals(rest)
    if filtered.error != "" then {
        stage1_main_fail_cmd("list", filtered.error)
    }
    let parsed = stage1_driver_parse_list_args(filtered.args)
    if parsed.error != "" then {
        stage1_main_fail_cmd("list", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_list_help())
        return
    }
    if parsed.module_manifest then {
        if parsed.has_path then {
            stage1_main_fail_cmd("list", "option `-m` does not accept a path argument")
        }
        let cwd = stage1_driver_env_current_directory()
        when stage1_driver_find_nearest_manifest_from(cwd, cwd) is {
            Result.ok(value: manifest) => {
                stage1_main_write_stdout(stage1_driver_mod_manifest_output(manifest, parsed.json))
                return
            }
            Result.error(problem: message) => {
                stage1_main_fail_io("list", message)
                return
            }
        }
        return
    }
    if parsed.has_path then {
        when stage1_driver_list_path_items(parsed.path) is {
            Result.ok(value: items) => {
                stage1_main_write_stdout(stage1_driver_list_output(items, parsed.json))
                return
            }
            Result.error(problem: message) => {
                stage1_main_fail_io("list", message)
                return
            }
        }
        return
    }
    let root = stage1_driver_env_find_root()
    let stdlib = stage1_driver_env_stdlib(root)
    when stage1_driver_list_stdlib_items(stdlib) is {
        Result.ok(value: items) => {
            stage1_main_write_stdout(stage1_driver_list_output(items, parsed.json))
        }
        Result.error(problem: message) => {
            stage1_main_fail_io("list", message)
        }
    }
}

function stage1_main_handle_clean(rest: [string]) {
    let filtered = stage1_driver_filter_globals(rest)
    if filtered.error != "" then {
        stage1_main_fail_cmd("clean", filtered.error)
    }
    let parsed = stage1_driver_parse_clean_args(filtered.args)
    if parsed.error != "" then {
        stage1_main_fail_cmd("clean", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_clean_help())
        return
    }
    let cwd = stage1_driver_env_current_directory()
    let root = stage1_driver_env_find_root()
    let stdlib = stage1_driver_env_stdlib(root)
    let cache = stage1_driver_env_cache(root)
    let norm = stage1_driver_normalize_for_compare_at(cache, cwd)
    if stage1_driver_clean_is_unsafe(cache, norm, cwd, root, stdlib) then {
        let mutable shown = cache
        if strings.trim(cache) == "" then {
            shown = "(empty)"
        }
        stage1_main_write_stderr("x clean: refusing to remove unsafe cache path `" + shown + "`\n")
        os.exit(2)
    }
    let actual = stage1_driver_absolute_native_at(cache, cwd)
    when stage1_main_cache_kind(actual) is {
        Stage1MainCacheKind.cache_missing => {
            stage1_main_write_stdout("nothing to clean\n")
        }
        Stage1MainCacheKind.cache_dir => {
            if parsed.dry_run then {
                stage1_main_write_stdout("would remove " + actual + "\n")
                return
            }
            when stage1_main_remove_tree(actual) is {
                Result.ok(value: _) => {
                    stage1_main_write_stdout("removed " + actual + "\n")
                }
                Result.error(problem: message) => {
                    stage1_main_write_stderr("x clean: failed to remove `" + actual + "`: " + message + "\n")
                    os.exit(1)
                }
            }
        }
        Stage1MainCacheKind.cache_link => {
            stage1_main_write_stderr("x clean: cache path `" + actual + "` is a symbolic link; refusing to remove it\n")
            os.exit(2)
        }
        Stage1MainCacheKind.cache_other => {
            stage1_main_write_stderr("x clean: cache path `" + actual + "` is not a directory\n")
            os.exit(2)
        }
    }
}

function stage1_main_handle_scaffold(command: string, is_new: boolean, rest: [string]) {
    let filtered = stage1_driver_filter_globals(rest)
    if filtered.error != "" then {
        stage1_main_fail_cmd(command, filtered.error)
    }
    let parsed = stage1_driver_parse_init_args(filtered.args)
    if parsed.error != "" then {
        stage1_main_fail_cmd(command, parsed.error)
    }
    if parsed.help then {
        if is_new then {
            stage1_main_write_stdout(stage1_main_new_help())
        } else {
            stage1_main_write_stdout(stage1_main_init_help())
        }
        return
    }
    if is_new and not parsed.has_target then {
        stage1_main_fail_cmd("new", "missing directory")
    }
    let mutable dir = "."
    if parsed.has_target then {
        dir = parsed.target
    }
    when stage1_driver_scaffold(dir, parsed.force) is {
        Result.ok(value: output) => {
            stage1_main_write_stdout(output)
        }
        Result.error(problem: message) => {
            stage1_main_fail_io(command, message)
        }
    }
}

// ---------------------------------------------------------------- mod / work

function stage1_main_tail_from(args: [string], start: integer) -> [string] {
    let mutable out: [string] = []
    let mutable i = start
    while i < args.length() {
        out.push(args[i])
        i += 1
    }
    return out
}

function stage1_main_handle_mod_init(rest: [string]) {
    let parsed = stage1_driver.parse_mod_init_args(rest)
    if parsed.error != "" then {
        stage1_main_write_stderr("x mod init: " + parsed.error + "\n" + stage1_main_mod_init_help() + "\n")
        os.exit(2)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_mod_init_help())
        return
    }
    let mutable module_path = ""
    if parsed.has_target then {
        module_path = parsed.target
    } else {
        module_path = stage1_driver.mod_default_module_name(".")
    }
    when stage1_driver.mod_validate_path(module_path) is {
        Result.ok(value: _) => { }
        Result.error(problem: reason) => {
            stage1_main_write_stderr("x mod init: invalid module path `" + module_path + "`: " + reason + "\n")
            os.exit(2)
        }
    }
    let cwd = stage1_driver.env_current_directory()
    let file = path.join([cwd, "x.mod"])
    if filesystem.exists(file) then {
        stage1_main_write_stderr("x mod init: x.mod already exists\n")
        os.exit(2)
    }
    let content = stage1_driver.mod_render(
        module_path,
        Option.some(value: stage1_driver.version_short()),
        [])
    when filesystem.write_text(file, content) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            stage1_main_write_stderr("x mod init: cannot write x.mod: " + file + ": " + e.message + "\n")
            os.exit(2)
        }
    }
    stage1_main_write_stdout("created x.mod (module " + module_path + ")\n")
}

function stage1_main_mod_tidy_with_manifest(cwd: string, manifest: Stage1DriverManifest) {
    let root = stage1_driver.env_find_root()
    let stdlib_root = stage1_driver.env_stdlib(root)
    let workspace_paths = stage1_driver.mod_workspace_paths(cwd)
    let stdlib_stems = stage1_driver.mod_stdlib_stems(stdlib_root)
    let bad = stage1_driver.mod_unresolved_requires(manifest, workspace_paths, stdlib_stems)
    if bad.length() > 0 then {
        let mutable bi = 0
        while bi < bad.length() {
            stage1_main_write_stderr("x mod tidy: unresolved require `" + bad[bi] + "` (not a workspace module or stdlib module)\n")
            bi += 1
        }
        os.exit(1)
    }
    let all_files = stage1_driver.pkg_walk_x_files(cwd)
    let mutable files: [string] = []
    let mutable fi = 0
    while fi < all_files.length() {
        if not stage1_driver.pkg_is_test_file(all_files[fi]) then {
            files.push(all_files[fi])
        }
        fi += 1
    }
    let n_pkgs = stage1_driver.mod_package_count(files)
    let n_files = files.length()
    let mutable had_error = false
    let mutable i = 0
    while i < files.length() {
        let rel = files[i]
        when filesystem.read_text(rel) is {
            Result.error(problem: e) => {
                stage1_main_write_stderr("x mod tidy: " + rel + ": " + e.message + "\n")
                os.exit(2)
            }
            Result.ok(value: source) => {
                when stage1_driver.lower_source(source) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => {
                        had_error = true
                        stage1_main_write_stderr(stage1_driver.format_error(rel, source, e))
                    }
                }
            }
        }
        i += 1
    }
    if had_error then {
        os.exit(1)
    }
    let mutable ps = "packages"
    if n_pkgs == 1 then {
        ps = "package"
    }
    let mutable fs = "files"
    if n_files == 1 then {
        fs = "file"
    }
    stage1_main_write_stdout("tidy ok (" + string(n_pkgs) + " " + ps + ", " + string(n_files) + " " + fs + ")\n")
}

function stage1_main_handle_mod_tidy(rest: [string]) {
    let parsed = stage1_driver.parse_mod_tidy_args(rest)
    if parsed.error != "" then {
        stage1_main_write_stderr("x mod tidy: " + parsed.error + "\n" + stage1_main_mod_tidy_help() + "\n")
        os.exit(2)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_mod_tidy_help())
        return
    }
    let cwd = stage1_driver.env_current_directory()
    let manifest_file = path.join([cwd, "x.mod"])
    if not filesystem.exists(manifest_file) then {
        stage1_main_write_stderr("x mod tidy: no x.mod found\n")
        os.exit(2)
    }
    when stage1_driver.mod_load_file(cwd) is {
        Result.error(problem: message) => {
            stage1_main_write_stderr("x mod tidy: " + message + "\n")
            os.exit(2)
        }
        Result.ok(value: manifest) => {
            stage1_main_mod_tidy_with_manifest(cwd, manifest)
        }
    }
}

function stage1_main_handle_mod(rest: [string]) {
    let filtered = stage1_driver_filter_globals(rest)
    if filtered.error != "" then {
        stage1_main_fail_cmd("mod", filtered.error)
    }
    let args = filtered.args
    if args.length() == 0 then {
        stage1_main_write_stderr("x mod: missing command\n" + stage1_main_mod_help() + "\n")
        os.exit(2)
    }
    let first = args[0]
    if first == "-h" or first == "--help" then {
        stage1_main_write_stdout(stage1_main_mod_help())
        return
    }
    if stage1_driver.cli_is_option(first) then {
        stage1_main_write_stderr("x mod: unknown option `" + first + "`\n" + stage1_main_mod_help() + "\n")
        os.exit(2)
    }
    if first == "init" then {
        stage1_main_handle_mod_init(stage1_main_tail_from(args, 1))
        return
    }
    if first == "tidy" then {
        stage1_main_handle_mod_tidy(stage1_main_tail_from(args, 1))
        return
    }
    stage1_main_write_stderr("x mod: unknown command `" + first + "`\n" + stage1_main_mod_help() + "\n")
    os.exit(2)
}

function stage1_main_work_write_file(sub: string, work_file: string, content: string) {
    when filesystem.write_text(work_file, content) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            stage1_main_write_stderr("x work " + sub + ": cannot write x.work: " + work_file + ": " + e.message + "\n")
            os.exit(2)
        }
    }
}

function stage1_main_work_normalize_dir(sub: string, raw: string) -> string {
    if raw == "" then {
        stage1_main_write_stderr("x work " + sub + ": empty directory path\n")
        os.exit(2)
    }
    if stage1_driver.work_contains_whitespace(raw) then {
        stage1_main_write_stderr("x work " + sub + ": directory path `" + raw + "` must not contain whitespace\n")
        os.exit(2)
    }
    return stage1_driver_strip_trailing_seps(stage1_driver.normalize_slashes(raw))
}

function stage1_main_work_validate_dirs(sub: string, root: string, tokens: [string]) {
    let mutable i = 0
    while i < tokens.length() {
        when stage1_driver.work_check_module_dir(root, tokens[i]) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                stage1_main_write_stderr("x work " + sub + ": " + message + "\n")
                os.exit(2)
            }
        }
        i += 1
    }
}

function stage1_main_handle_work_init(rest: [string]) {
    let parsed = stage1_driver.parse_work_dirs_args(rest)
    if parsed.error != "" then {
        stage1_main_write_stderr("x work init: " + parsed.error + "\n" + stage1_main_work_init_help() + "\n")
        os.exit(2)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_work_init_help())
        return
    }
    let root = stage1_driver.absolute_posix(".")
    let work_file = stage1_driver.join_posix(root, "x.work")
    if filesystem.exists(work_file) then {
        stage1_main_write_stderr("x work init: x.work already exists\n")
        os.exit(2)
    }
    let mutable dirs: [string] = []
    if parsed.dirs.length() == 0 then {
        if filesystem.is_file(stage1_driver.join_posix(root, "x.mod")) then {
            dirs.push(".")
        }
    } else {
        let mutable tokens: [string] = []
        let mutable i = 0
        while i < parsed.dirs.length() {
            tokens.push(stage1_main_work_normalize_dir("init", parsed.dirs[i]))
            i += 1
        }
        stage1_main_work_validate_dirs("init", root, tokens)
        let deduped = stage1_driver.work_dedupe(root, tokens)
        let mutable j = 0
        while j < deduped.length() {
            dirs.push(deduped[j])
            j += 1
        }
    }
    stage1_main_work_write_file("init", work_file, stage1_driver.work_render(dirs))
    stage1_main_write_stdout("created x.work\n")
}

function stage1_main_handle_work_use(rest: [string]) {
    let parsed = stage1_driver.parse_work_dirs_args(rest)
    if parsed.error != "" then {
        stage1_main_write_stderr("x work use: " + parsed.error + "\n" + stage1_main_work_use_help() + "\n")
        os.exit(2)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_work_use_help())
        return
    }
    let root = stage1_driver.absolute_posix(".")
    let work_file = stage1_driver.join_posix(root, "x.work")
    let existed = filesystem.exists(work_file)
    let mutable existing_raw: [string] = []
    if existed then {
        if not filesystem.is_file(work_file) then {
            stage1_main_write_stderr("x work use: `x.work` is not a file\n")
            os.exit(2)
        }
        when stage1_driver.work_load_file(work_file) is {
            Result.error(problem: message) => {
                stage1_main_write_stderr("x work use: " + message + "\n")
                os.exit(2)
            }
            Result.ok(value: loaded) => {
                existing_raw = loaded
            }
        }
    }
    let mutable tokens: [string] = []
    let mutable i = 0
    while i < parsed.dirs.length() {
        tokens.push(stage1_main_work_normalize_dir("use", parsed.dirs[i]))
        i += 1
    }
    stage1_main_work_validate_dirs("use", root, tokens)
    if tokens.length() == 0 then {
        if not existed then {
            stage1_main_work_write_file("use", work_file, stage1_driver.work_render([]))
        }
        let mutable k = 0
        while k < existing_raw.length() {
            stage1_main_write_stdout("use " + existing_raw[k] + "\n")
            k += 1
        }
        return
    }
    let existing = stage1_driver.work_dedupe(root, existing_raw)
    let mutable seen: [string] = []
    let mutable current: [string] = []
    let mutable ei = 0
    while ei < existing.length() {
        current.push(existing[ei])
        let resolved = stage1_driver.work_resolve_dir(root, existing[ei])
        let mutable key = resolved
        if os.is_windows() then {
            key = strings.to_ascii_lower(resolved)
        }
        seen.push(key)
        ei += 1
    }
    let mutable messages: [string] = []
    let mutable ti = 0
    while ti < tokens.length() {
        let dir = tokens[ti]
        let resolved = stage1_driver.work_resolve_dir(root, dir)
        let mutable key = resolved
        if os.is_windows() then {
            key = strings.to_ascii_lower(resolved)
        }
        if stage1_driver.string_list_contains(seen, key) then {
            messages.push("already used " + dir)
        } else {
            seen.push(key)
            current.push(dir)
            messages.push("use " + dir)
        }
        ti += 1
    }
    stage1_main_work_write_file("use", work_file, stage1_driver.work_render(current))
    let mutable mi = 0
    while mi < messages.length() {
        stage1_main_write_stdout(messages[mi] + "\n")
        mi += 1
    }
}

function stage1_main_handle_work(rest: [string]) {
    let filtered = stage1_driver_filter_globals(rest)
    if filtered.error != "" then {
        stage1_main_fail_cmd("work", filtered.error)
    }
    let args = filtered.args
    if args.length() == 0 then {
        stage1_main_write_stderr("x work: missing command\n" + stage1_main_work_help() + "\n")
        os.exit(2)
    }
    let first = args[0]
    if first == "-h" or first == "--help" then {
        stage1_main_write_stdout(stage1_main_work_help())
        return
    }
    if stage1_driver.cli_is_option(first) then {
        stage1_main_write_stderr("x work: unknown option `" + first + "`\n" + stage1_main_work_help() + "\n")
        os.exit(2)
    }
    if first == "init" then {
        stage1_main_handle_work_init(stage1_main_tail_from(args, 1))
        return
    }
    if first == "use" then {
        stage1_main_handle_work_use(stage1_main_tail_from(args, 1))
        return
    }
    stage1_main_write_stderr("x work: unknown command `" + first + "`\n" + stage1_main_work_help() + "\n")
    os.exit(2)
}

// ---------------------------------------------------------------- build / run

function stage1_main_json_fail_phase(file: string, line: integer, column: integer, message: string, phase: string) {
    let mutable diags: [Stage1DriverJsonDiagnostic] = []
    diags.push(stage1_driver_json_error_diag_phase(file, line, column, message, phase))
    stage1_main_write_stdout(stage1_driver_json_render(false, diags))
}

function stage1_main_json_fail(file: string, line: integer, column: integer, message: string) {
    stage1_main_json_fail_phase(file, line, column, message, "lower")
}

function stage1_main_build_fail_io(file: string, message: string, json: boolean) {
    if json then {
        stage1_main_json_fail_phase(file, 0, 0, message, "io")
    } else {
        stage1_main_write_stderr("x: " + message + "\n")
    }
    os.exit(2)
}

function stage1_main_build_fail_pattern(pattern: string, message: string, json: boolean) {
    if json then {
        stage1_main_json_fail_phase(pattern, 0, 0, message, "cli")
    } else {
        stage1_main_write_stderr("x build: " + message + "\n")
    }
    os.exit(2)
}

function stage1_main_read_file_checked(path_text: string) -> Result<string, string> {
    when filesystem.read_text(path_text) is {
        Result.ok(value: text) => {
            return Result.ok(value: text)
        }
        Result.error(problem: e) => {
            return Result.error(problem: path_text + ": " + e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_main_write_file_checked(path_text: string, content: string) -> Result<unit, string> {
    when filesystem.write_text(path_text, content) is {
        Result.ok(value: _) => {
            return Result.ok(value: ())
        }
        Result.error(problem: e) => {
            return Result.error(problem: path_text + ": " + e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_main_process_status_code(output: ProcessOutput) -> integer {
    when output.status is {
        ProcessStatus.exited(code: code) => {
            return code
        }
        ProcessStatus.signaled(signal: signal) => {
            return 128 + signal
        }
    }
    return 1
}

// Runs a child process with captured output and forwards its stdout/stderr to
// our own streams (stage0 inherits the streams directly; process.run in the
// X stdlib captures them, so they are replayed here).  Returns the child exit
// code, or the spawn error message.
function stage1_main_run_and_forward(program: string, args: [string]) -> Result<integer, string> {
    when process.run(program, args) is {
        Result.ok(value: output) => {
            when io.write_all(io.stdout(), output.stdout) is {
                Result.ok(value: _) => { }
                Result.error(problem: _) => { }
            }
            when io.write_all(io.stderr(), output.stderr) is {
                Result.ok(value: _) => { }
                Result.error(problem: _) => { }
            }
            return Result.ok(value: stage1_main_process_status_code(output))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_main_remove_temp_dir(dir: string) {
    when stage1_main_remove_tree(dir) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
}

function stage1_main_compile_command_line(argv: Stage1DriverCompileArgv) -> string {
    let mutable out = new_string_builder()
    out.append(argv.program)
    let mutable i = 0
    while i < argv.arguments.length() {
        out.append(" ")
        out.append(argv.arguments[i])
        i += 1
    }
    return out.to_string()
}

function stage1_main_build_commands_json(commands: [string]) -> string {
    let mutable out = new_string_builder()
    out.append("{{\"ok\":true,\"commands\":[")
    let mutable i = 0
    while i < commands.length() {
        if i > 0 then {
            out.append(",")
        }
        out.append("\"")
        out.append(stage1_driver_json_escape(commands[i]))
        out.append("\"")
        i += 1
    }
    out.append("]}}\n")
    return out.to_string()
}

function stage1_main_prepend_verbose(initial: boolean, rest: [string]) -> [string] {
    if not initial then {
        return rest
    }
    let mutable out: [string] = ["-v"]
    let mutable i = 0
    while i < rest.length() {
        out.push(rest[i])
        i += 1
    }
    return out
}

function stage1_main_build_emit_c(file: string, base: string, out_opt: Option<string>, parsed: Stage1DriverBuildArgs, c_text: string) {
    when stage1_driver_resolve_output(out_opt, base, ".c") is {
        Result.ok(value: p) => {
            when stage1_main_write_file_checked(p, c_text) is {
                Result.ok(value: _) => {
                    if parsed.has_emit_c and parsed.emit_c != p then {
                        when stage1_main_write_file_checked(parsed.emit_c, c_text) is {
                            Result.ok(value: _) => { }
                            Result.error(problem: message) => {
                                stage1_main_build_fail_io(file, message, parsed.json)
                            }
                        }
                    }
                }
                Result.error(problem: message) => {
                    stage1_main_build_fail_io(file, message, parsed.json)
                }
            }
        }
        Result.error(problem: message) => {
            stage1_main_fail_cmd("build", message)
        }
    }
}

function stage1_main_build_emit_exe(file: string, base: string, out_opt: Option<string>, parsed: Stage1DriverBuildArgs, c_text: string) -> string {
    let mutable c_file = ""
    let mutable temp_c = false
    let mutable temp_dir = ""
    if parsed.has_emit_c then {
        c_file = parsed.emit_c
        if not parsed.dry_run then {
            when stage1_main_write_file_checked(c_file, c_text) is {
                Result.ok(value: _) => { }
                Result.error(problem: message) => {
                    stage1_main_build_fail_io(file, message, parsed.json)
                }
            }
        }
    } else {
        when filesystem.temporary_directory() is {
            Result.ok(value: dir) => {
                temp_dir = dir
                temp_c = true
                c_file = path.join([dir, "xcc.c"])
                if not parsed.dry_run then {
                    when stage1_main_write_file_checked(c_file, c_text) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: message) => {
                            stage1_main_remove_temp_dir(temp_dir)
                            stage1_main_build_fail_io(file, message, parsed.json)
                        }
                    }
                }
            }
            Result.error(problem: e) => {
                stage1_main_build_fail_io(file,
                    "cannot create temporary directory: " + e.message, parsed.json)
                return ""
            }
        }
    }
    let mutable output_ext = ""
    if parsed.mode == "compile" then {
        output_ext = ".o"
    } else if parsed.mode == "asm" then {
        output_ext = ".s"
    }
    let mutable out_path = ""
    when stage1_driver_resolve_output_create(not parsed.dry_run, out_opt, base, output_ext) is {
        Result.ok(value: p) => {
            out_path = p
        }
        Result.error(problem: message) => {
            if temp_c then {
                stage1_main_remove_temp_dir(temp_dir)
            }
            stage1_main_fail_cmd("build", message)
        }
    }
    let mutable out_file = out_path
    if parsed.mode == "link" then {
        out_file = stage1_driver_actual_executable(out_path)
    }
    let argv = stage1_driver_compile_argv_mode_passthrough(parsed.cc, parsed.cflags, parsed.opt, parsed.debug, parsed.target, parsed.mode, c_file, out_file, parsed.c_compile_args, parsed.c_link_args)
    let cmdline = stage1_main_compile_command_line(argv)
    if not parsed.json then {
        if parsed.verbose then {
            stage1_main_write_stdout("compile " + file + ": " + cmdline + "\n")
        } else if parsed.xflag or parsed.dry_run then {
            stage1_main_write_stdout(cmdline + "\n")
        }
    }
    let mutable rc = 0
    if not parsed.dry_run then {
        when stage1_main_run_and_forward(argv.program, argv.arguments) is {
            Result.ok(value: code) => {
                rc = code
            }
            Result.error(problem: message) => {
                if temp_c then {
                    stage1_main_remove_temp_dir(temp_dir)
                }
                stage1_main_write_stderr("x: " + message + "\n")
                os.exit(2)
            }
        }
    }
    if temp_c then {
        stage1_main_remove_temp_dir(temp_dir)
    }
    if rc != 0 then {
        let message_text = "C compiler exited with status " + string(rc)
        if parsed.json then {
            stage1_main_json_fail_phase(file, 0, 0, message_text, "build")
            os.exit(rc)
        }
        stage1_main_write_stderr("x: " + message_text + "\n")
        os.exit(rc)
    }
    return cmdline
}

// XIR pipeline profile.  Stage0 parity: --debug/--release tune the C compiler
// or backend codegen mode but never force the XIR pipeline; only --pipeline
// selects passes.  Passing "" makes stage1_driver_pipeline_compile follow
// the canonical pipeline spec (canonical "release"/"xir-opt" optimizes,
// "legacy"/"debug" does not).
function stage1_main_pipeline_profile(parsed: Stage1DriverBuildArgs) -> string {
    return ""
}

function stage1_main_run_profile(parsed: Stage1DriverRunArgs) -> string {
    return ""
}

// Backend is_release option (compile_xir_to_llvm / compile_xir_to_native /
// jit_run_xir): true for --release (or an explicit release profile), false
// for --debug/default.
function stage1_main_build_is_release(parsed: Stage1DriverBuildArgs) -> boolean {
    return parsed.release or parsed.profile == "release"
}

function stage1_main_run_is_release(parsed: Stage1DriverRunArgs) -> boolean {
    return parsed.release or parsed.profile == "release"
}

// Emits the driver error for a failed build/run frontend or pipeline and
// exits 1 (human formatted diagnostic or JSON diagnostic).
function stage1_main_backend_report_error(file: string, source: string, e: Stage1DriverError, json: boolean) {
    if json then {
        let mutable line = e.line
        let mutable column = e.column
        if line < 1 then {
            line = 0
            column = 0
        }
        stage1_main_json_fail_phase(file, line, column, e.message, e.phase)
    } else {
        stage1_main_write_stderr(stage1_driver_format_error(file, source, e))
    }
    os.exit(1)
}

function stage1_main_key_prefix(key: string) -> string {
    if key.length() > 16 then {
        return key[from 0 until 16]
    }
    return key
}

// Cache enablement mirrors stage0 bin/x.ml default_cache_enabled: --cache /
// --no-cache (hooks.has_cache) win; otherwise X_BUILD_CACHE=1/on/true/yes.
function stage1_main_cache_enabled(hooks: Stage1CliHooksOpts) -> boolean {
    if hooks.has_cache then {
        return hooks.cache
    }
    when os.environment("X_BUILD_CACHE") is {
        Option.some(value: raw) => {
            let lower = strings.to_ascii_lower(strings.trim(raw))
            if lower == "1" or lower == "on" or lower == "true" or lower == "yes" then {
                return true
            }
            return false
        }
        Option.none => { return false }
    }
    return false
}

function stage1_main_build_compile_one(file: string, parsed: Stage1DriverBuildArgs, hooks: Stage1CliHooksOpts) -> string {
    let mutable source = ""
    when stage1_main_read_file_checked(file) is {
        Result.ok(value: text) => {
            source = text
        }
        Result.error(problem: message) => {
            stage1_main_build_fail_io(file, message, parsed.json)
            return ""
        }
    }
    let base = stage1_driver_source_base(file)
    let out_opt = stage1_driver_output_arg(parsed.has_output, parsed.output)
    let profile = stage1_main_pipeline_profile(parsed)
    let mutable cmdline = ""
    let mutable c_text = ""
    let mutable have_c = false
    let need_xir = parsed.has_emit_xir or parsed.emit_kind == "xir"
    let use_cache = stage1_main_cache_enabled(hooks) and not parsed.dry_run and not need_xir
    if use_cache then {
        let cache_root = stage1_driver_env_cache(stage1_driver_env_find_root())
        when stage1_cli_hooks.cache_compile(source, parsed.includes, hooks.pipeline, profile, cache_root, "stage1", true) is {
            Result.ok(value: res) => {
                c_text = res.c_text
                have_c = true
                if parsed.verbose then {
                    let key_prefix = stage1_main_key_prefix(res.key)
                    if res.status == "hit" then {
                        stage1_main_write_stdout("cache: hit " + key_prefix + "\n")
                    } else {
                        stage1_main_write_stdout("cache: miss " + key_prefix + "\n")
                        if res.status == "stored" or res.status == "stored-after-corrupt" or res.status == "miss (forced)" then {
                            stage1_main_write_stdout("cache: store " + key_prefix + "\n")
                        }
                    }
                }
            }
            Result.error(problem: e) => {
                stage1_main_backend_report_error(file, source, e, parsed.json)
            }
        }
    }
    if not have_c then {
        when stage1_cli_hooks.pipeline_lower(source, parsed.includes, hooks.pipeline, profile) is {
            Result.ok(value: xir) => {
                if hooks.has_facts then {
                    when stage1_cli_hooks.facts_write(source, file, parsed.includes, hooks.facts, hooks.pipeline, profile) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: message) => {
                            stage1_main_build_fail_io(file, message, parsed.json)
                        }
                    }
                }
                let mutable xir_text = ""
                if parsed.has_emit_xir or parsed.emit_kind == "xir" then {
                    xir_text = stage1_xir.dump_program(xir)
                }
                if parsed.has_emit_xir and not parsed.dry_run then {
                    when stage1_main_write_file_checked(parsed.emit_xir, xir_text) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: message) => {
                            stage1_main_build_fail_io(file, message, parsed.json)
                            return ""
                        }
                    }
                }
                if parsed.emit_kind == "xir" then {
                    when stage1_driver_resolve_output(out_opt, base, ".xir") is {
                        Result.ok(value: p) => {
                            when stage1_main_write_file_checked(p, xir_text) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: message) => {
                                    stage1_main_build_fail_io(file, message, parsed.json)
                                }
                            }
                        }
                        Result.error(problem: message) => {
                            stage1_main_fail_cmd("build", message)
                        }
                    }
                    return ""
                }
                when stage1_driver.codegen(xir) is {
                    Result.ok(value: c) => {
                        c_text = c
                        have_c = true
                    }
                    Result.error(problem: e) => {
                        stage1_main_backend_report_error(file, source, e, parsed.json)
                    }
                }
            }
            Result.error(problem: e) => {
                stage1_main_backend_report_error(file, source, e, parsed.json)
            }
        }
    } else if hooks.has_facts then {
        when stage1_cli_hooks.facts_write(source, file, parsed.includes, hooks.facts, hooks.pipeline, profile) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                stage1_main_build_fail_io(file, message, parsed.json)
            }
        }
    }
    if have_c then {
        if parsed.emit_kind == "c" then {
            stage1_main_build_emit_c(file, base, out_opt, parsed, c_text)
        } else {
            cmdline = stage1_main_build_emit_exe(file, base, out_opt, parsed, c_text)
        }
    }
    return cmdline
}

function stage1_main_handle_build(rest: [string], initial_verbose: boolean) {
    let build_args = stage1_main_prepend_verbose(initial_verbose, rest)
    let hooks = stage1_cli_hooks.parse_args(build_args)
    if hooks.error != "" then {
        stage1_main_fail_cmd("build", hooks.error)
    }
    let parsed = stage1_driver_parse_build_args(hooks.remaining)
    if parsed.error != "" then {
        stage1_main_fail_cmd("build", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_build_help())
        return
    }
    stage1_main_apply_jobs_override(parsed.jobs)
    let force_rebuild = stage1_main_args_have_force_rebuild(hooks.remaining)
    let pipeline_error = stage1_cli_hooks.pipeline_validate(hooks.pipeline)
    if pipeline_error != "" then {
        stage1_main_fail_cmd("build", pipeline_error)
    }
    if hooks.has_emit_llvm and hooks.jit then {
        stage1_main_fail_cmd("build", "cannot combine --emit-llvm with --jit")
    }
    if hooks.has_emit_llvm and hooks.interp then {
        stage1_main_fail_cmd("build", "cannot combine --emit-llvm with --interp")
    }
    if hooks.jit and hooks.interp then {
        stage1_main_fail_cmd("build", "cannot combine --jit with --interp")
    }
    if not parsed.has_input then {
        stage1_main_fail_cmd("build", "missing input file")
    }
    let input = parsed.input
    let mutable files: [string] = []
    if stage1_driver_pkg_is_pattern_arg(input) then {
        let cwd = stage1_driver_env_current_directory()
        when stage1_driver_pkg_expand_files(input, cwd) is {
            Result.ok(value: expanded) => {
                let mutable i = 0
                while i < expanded.length() {
                    if not stage1_driver_pkg_is_test_file(expanded[i]) then {
                        files.push(expanded[i])
                    }
                    i += 1
                }
            }
            Result.error(problem: message) => {
                stage1_main_build_fail_pattern(input, message, parsed.json)
                return
            }
        }
        if files.length() == 0 then {
            stage1_main_build_fail_pattern(input,
                "no X source files matched `" + input + "`", parsed.json)
        }
    } else {
        files.push(input)
    }
    if files.length() > 1 then {
        if parsed.has_output then {
            let raw = parsed.output
            if not stage1_driver_ends_with_sep(raw) and not filesystem.is_directory(raw) then {
                stage1_main_fail_cmd("build", "-o must be a directory when building multiple files")
            }
        }
        if parsed.has_emit_c or parsed.has_emit_xir then {
            stage1_main_fail_cmd("build", "--emit-c and --emit-xir require a single input file")
        }
    }
    let emit_only = parsed.emit_kind == "c" or parsed.emit_kind == "xir"
    if parsed.mode != "link" and emit_only then {
        stage1_main_fail_cmd("build",
            "cannot combine -c/--compile-only or -S/--emit-asm with --emit c|xir")
    }
    if parsed.dry_run and emit_only then {
        stage1_main_fail_cmd("build",
            "option `-n`/`--dry-run` requires building an executable, object, or assembly")
    }
    let build_is_release = stage1_main_build_is_release(parsed)
    let build_backend = stage1_cli_hooks.resolve_backend_name(hooks, build_is_release)
    if not emit_only and (hooks.has_emit_llvm or hooks.jit or hooks.interp or build_backend == "native" or build_backend == "llvm") then {
        if (build_backend == "native" or build_backend == "llvm") and not hooks.has_emit_llvm and not hooks.jit and not hooks.interp then {
            let mutable bi = 0
            while bi < files.length() {
                stage1_main_build_backend_hook(files[bi], parsed, hooks, force_rebuild)
                bi += 1
            }
            return
        }
        stage1_main_build_backend_hook(files[0], parsed, hooks, force_rebuild)
        return
    }
    let mutable commands: [string] = []
    let mutable index = 0
    while index < files.length() {
        let cmdline = stage1_main_build_compile_one(files[index], parsed, hooks)
        if cmdline != "" then {
            commands.push(cmdline)
        }
        index += 1
    }
    if parsed.json and (parsed.verbose or parsed.xflag or parsed.dry_run) then {
        stage1_main_write_stdout(stage1_main_build_commands_json(commands))
    }
}

// Locate the LLVM IR compiler used by the zero-C LLVM backend.  Honours
// X_CLANG / X_LLVM_CC, then the default LLVM install on Windows, then clang
// on PATH.
function stage1_main_llvm_cc() -> string {
    when os.environment("X_CLANG") is {
        Option.some(value: raw) => {
            let t = strings.trim(raw)
            if t != "" then { return t }
        }
        Option.none => { }
    }
    when os.environment("X_LLVM_CC") is {
        Option.some(value: raw) => {
            let t = strings.trim(raw)
            if t != "" then { return t }
        }
        Option.none => { }
    }
    if os.is_windows() then {
        if filesystem.is_file("C:/Program Files/LLVM/bin/clang.exe") then {
            return "C:/Program Files/LLVM/bin/clang.exe"
        }
    }
    return "clang"
}

// clang -x ir arguments: release -> -O3; debug -> -O0 [-g].
function stage1_main_llvm_args(ir_file: string, out_path: string, is_release: boolean, debug: boolean) -> [string] {
    let mutable args: [string] = []
    args.push("-x")
    args.push("ir")
    if is_release then {
        args.push("-O3")
    } else {
        args.push("-O0")
        if debug then {
            args.push("-g")
        }
    }
    args.push("-Wno-override-module")
    args.push(ir_file)
    args.push("-o")
    args.push(out_path)
    if os.is_windows() then {
        args.push("-lws2_32")
        args.push("-luser32")
        args.push("-lbcrypt")
        args.push("-lcrypt32")
        args.push("-ldbghelp")
        args.push("-liphlpapi")
        args.push("-ldnsapi")
        args.push("-ladvapi32")
    }
    return args
}

function stage1_main_llvm_compile_ir(temp_dir: string, ir_text: string, out_path: string, is_release: boolean, debug: boolean, file: string, parsed_json: boolean, verbose: boolean) -> Result<unit, string> {
    let ir_file = path.join([temp_dir, "xrun_llvm.ll"])
    when stage1_main_write_file_checked(ir_file, ir_text) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            return Result.error(problem: message)
        }
    }
    let cc = stage1_main_llvm_cc()
    let args = stage1_main_llvm_args(ir_file, out_path, is_release, debug)
    let mutable rc = 0
    when stage1_main_run_and_forward(cc, args) is {
        Result.ok(value: code) => { rc = code }
        Result.error(problem: message) => {
            return Result.error(problem: message)
        }
    }
    if rc != 0 then {
        return Result.error(problem: "LLVM compiler exited with status " + string(rc))
    }
    if verbose then {
        stage1_main_write_stdout("llvm " + file + " -> " + out_path + "\n")
    }
    return Result.ok(value: ())
}

// Content-addressed artifact cache for the zero-C Native and LLVM backend
// paths.  The cache key covers the source content, backend, release mode,
// GC kind, target, pipeline/profile, debug flag and include directories; the
// stored artifact is the real Native PE/ELF image (native) or the LLVM IR
// text (llvm) - never C23 source.  A cache hit skips lowering and codegen;
// `-a` bypasses the lookup and refreshes the entry on rebuild.
function stage1_main_bool_text(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

function stage1_main_target_is_elf(target: Option<string>) -> boolean {
    when target is {
        Option.some(value: t) => {
            let lower = strings.to_lower(t)
            if strings.contains(lower, "linux") or strings.contains(lower, "elf") or strings.contains(lower, "unix") then {
                return true
            }
            return false
        }
        Option.none => { return not os.is_windows() }
    }
    return false
}

function stage1_main_backend_cache_key(source: string, backend: string, is_release: boolean, gc_kind: string, parsed: Stage1DriverBuildArgs, hooks: Stage1CliHooksOpts, profile: string) -> string {
    let source_hash = stage1_cache.hash_string(source)
    let target = stage1_driver_host_triple()
    let mutable fields: [string] = []
    fields.push("source=" + source_hash)
    fields.push("backend=" + backend)
    fields.push("release=" + stage1_main_bool_text(is_release))
    fields.push("gc=" + gc_kind)
    fields.push("target=" + target)
    fields.push("pipeline=" + hooks.pipeline)
    fields.push("profile=" + profile)
    fields.push("debug=" + stage1_main_bool_text(parsed.debug))
    fields.push("includes=" + strings.join(parsed.includes, ","))
    return stage1_cache.key_from_fields("stage1-backend-artifact-v1", fields)
}

function stage1_main_llvm_asm_args(ir_file: string, out_path: string, is_release: boolean, debug: boolean) -> [string] {
    let mutable args: [string] = []
    args.push("-x")
    args.push("ir")
    args.push("-S")
    if is_release then {
        args.push("-O3")
    } else {
        args.push("-O0")
        if debug then {
            args.push("-g")
        }
    }
    args.push("-Wno-override-module")
    args.push(ir_file)
    args.push("-o")
    args.push(out_path)
    return args
}

function stage1_main_llvm_compile_ir_to_asm(temp_dir: string, ir_text: string, out_path: string, is_release: boolean, debug: boolean, file: string, verbose: boolean) -> Result<unit, string> {
    let ir_file = path.join([temp_dir, "xasm_llvm.ll"])
    when stage1_main_write_file_checked(ir_file, ir_text) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            return Result.error(problem: message)
        }
    }
    let cc = stage1_main_llvm_cc()
    let args = stage1_main_llvm_asm_args(ir_file, out_path, is_release, debug)
    let mutable rc = 0
    when stage1_main_run_and_forward(cc, args) is {
        Result.ok(value: code) => { rc = code }
        Result.error(problem: message) => {
            return Result.error(problem: message)
        }
    }
    if rc != 0 then {
        return Result.error(problem: "LLVM compiler exited with status " + string(rc))
    }
    if verbose then {
        stage1_main_write_stdout("asm " + file + " -> " + out_path + "\n")
    }
    return Result.ok(value: ())
}

function stage1_main_build_emit_asm(file: string, xir: Stage1XirProgram, parsed: Stage1DriverBuildArgs, is_release: boolean, gc_kind: string, out_path: string) {
    when stage1_cli_hooks.emit_llvm_mode(xir, is_release, gc_kind) is {
        Result.ok(value: ir_text) => {
            if parsed.dry_run then {
                if parsed.verbose then {
                    stage1_main_write_stdout("asm " + file + " -> " + out_path + "\n")
                }
                return
            }
            let mutable temp_dir = ""
            when filesystem.temporary_directory() is {
                Result.ok(value: dir) => { temp_dir = dir }
                Result.error(problem: e) => {
                    let message = "cannot create temporary directory: " + e.message
                    if parsed.json then {
                        stage1_main_json_fail_phase(file, 0, 0, message, "native")
                    } else {
                        stage1_main_write_stderr(file + ": error: " + message + "\n")
                    }
                    os.exit(1)
                }
            }
            when stage1_main_llvm_compile_ir_to_asm(temp_dir, ir_text, out_path, is_release, parsed.debug, file, parsed.verbose) is {
                Result.ok(value: _) => {
                    stage1_main_remove_temp_dir(temp_dir)
                }
                Result.error(problem: message) => {
                    stage1_main_remove_temp_dir(temp_dir)
                    if parsed.json then {
                        stage1_main_json_fail_phase(file, 0, 0, message, "native")
                    } else {
                        stage1_main_write_stderr(file + ": error: " + message + "\n")
                    }
                    os.exit(1)
                }
            }
        }
        Result.error(problem: message) => {
            if parsed.json then {
                stage1_main_json_fail_phase(file, 0, 0, message, "native")
            } else {
                stage1_main_write_stderr(file + ": error: " + message + "\n")
            }
            os.exit(1)
        }
    }
}

function stage1_main_build_emit_object(file: string, xir: Stage1XirProgram, parsed: Stage1DriverBuildArgs, out_path: string) {
    if parsed.dry_run then {
        if parsed.verbose then {
            stage1_main_write_stdout("object " + file + " -> " + out_path + " (zero-C)\n")
        }
        return
    }
    let mutable obj_target = Stage1NativeObjTarget.not_coff
    if stage1_main_target_is_elf(parsed.target) then {
        obj_target = Stage1NativeObjTarget.not_elf
    }
    when stage1_native_obj.compile_program_bytes(xir, obj_target) is {
        Result.ok(value: obj_bytes) => {
            when filesystem.write_bytes(out_path, obj_bytes) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => {
                    stage1_main_build_fail_io(file, out_path + ": " + e.message, parsed.json)
                }
            }
            if parsed.verbose then {
                stage1_main_write_stdout("object " + file + " -> " + out_path + " (zero-C)\n")
            }
        }
        Result.error(problem: e) => {
            let message = "native object lowering: " + stage1_native_obj.error_text(e)
            if parsed.json then {
                stage1_main_json_fail_phase(file, 0, 0, message, "native")
            } else {
                stage1_main_write_stderr(file + ": error: " + message + "\n")
            }
            os.exit(1)
        }
    }
}

function stage1_main_llvm_link_from_ir(file: string, ir_text: string, parsed: Stage1DriverBuildArgs, is_release: boolean) {
    let base = stage1_driver_source_base(file)
    let out_opt = stage1_driver_output_arg(parsed.has_output, parsed.output)
    let mutable out_path = ""
    when stage1_driver_resolve_output_create(not parsed.dry_run, out_opt, base, "") is {
        Result.ok(value: p) => {
            out_path = stage1_driver_actual_executable(p)
        }
        Result.error(problem: message) => {
            stage1_main_fail_cmd("build", message)
        }
    }
    if parsed.dry_run then {
        if parsed.verbose then {
            stage1_main_write_stdout("llvm " + file + " -> " + out_path + "\n")
        }
        return
    }
    let mutable temp_dir = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: dir) => { temp_dir = dir }
        Result.error(problem: e) => {
            let message = "cannot create temporary directory: " + e.message
            if parsed.json then {
                stage1_main_json_fail_phase(file, 0, 0, message, "native")
            } else {
                stage1_main_write_stderr(file + ": error: " + message + "\n")
            }
            os.exit(1)
        }
    }
    when stage1_main_llvm_compile_ir(temp_dir, ir_text, out_path, is_release, parsed.debug, file, parsed.json, parsed.verbose) is {
        Result.ok(value: _) => {
            stage1_main_remove_temp_dir(temp_dir)
        }
        Result.error(problem: message) => {
            stage1_main_remove_temp_dir(temp_dir)
            if parsed.json then {
                stage1_main_json_fail_phase(file, 0, 0, message, "native")
            } else {
                stage1_main_write_stderr(file + ": error: " + message + "\n")
            }
            os.exit(1)
        }
    }
}

// Handles the wired Round 4 backend hooks (--emit-llvm, --native, --llvm,
// --jit and --interp) for `x build`.  The hooks live in
// stage1_cli_hooks.x and dispatch to stage1_backend_api.x with the shared
// backend options is_release and gc_kind (default GC = lxr).  `-c` emits a
// real COFF/ELF object and `-S` emits real textual assembly, both zero-C.
function stage1_main_build_backend_hook(file: string, parsed: Stage1DriverBuildArgs, hooks: Stage1CliHooksOpts, force_rebuild: boolean) {
    let mutable source = ""
    when stage1_main_read_file_checked(file) is {
        Result.ok(value: text) => {
            source = text
        }
        Result.error(problem: message) => {
            stage1_main_build_fail_io(file, message, parsed.json)
        }
    }
    let profile = stage1_main_pipeline_profile(parsed)
    let is_release = stage1_main_build_is_release(parsed)
    let backend = stage1_cli_hooks.resolve_backend_name(hooks, is_release)
    let gc_kind = hooks.gc_name
    let cache_ok = stage1_main_cache_enabled(hooks) and not parsed.dry_run and not hooks.has_emit_llvm and not hooks.jit and not hooks.interp and not parsed.has_emit_c and not hooks.has_facts and parsed.mode == "link" and (backend == "native" or backend == "llvm")
    let cache_root = stage1_driver_env_cache(stage1_driver_env_find_root())
    let cache_kind = "stage1-" + backend + "-artifact"
    let cache_key = stage1_main_backend_cache_key(source, backend, is_release, gc_kind, parsed, hooks, profile)
    if cache_ok and not force_rebuild then {
        if backend == "native" then {
            when stage1_cache.read_bytes(cache_root, cache_kind, cache_key) is {
                Result.ok(value: image) => {
                    let base = stage1_driver_source_base(file)
                    let out_opt = stage1_driver_output_arg(parsed.has_output, parsed.output)
                    let mutable out_path = ""
                    when stage1_driver_resolve_output_create(not parsed.dry_run, out_opt, base, "") is {
                        Result.ok(value: p) => {
                            out_path = stage1_driver_actual_executable(p)
                        }
                        Result.error(problem: message) => {
                            stage1_main_fail_cmd("build", message)
                        }
                    }
                    when filesystem.write_bytes(out_path, image) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => {
                            stage1_main_build_fail_io(file, out_path + ": " + e.message, parsed.json)
                        }
                    }
                    if parsed.verbose then {
                        stage1_main_write_stdout("cache: hit " + stage1_main_key_prefix(cache_key) + "\n")
                        stage1_main_write_stdout("native " + file + " -> " + out_path + "\n")
                    }
                    return
                }
                Result.error(problem: _) => { }
            }
        } else {
            when stage1_cache.read_text(cache_root, cache_kind, cache_key) is {
                Result.ok(value: ir_text) => {
                    if parsed.verbose then {
                        stage1_main_write_stdout("cache: hit " + stage1_main_key_prefix(cache_key) + "\n")
                    }
                    stage1_main_llvm_link_from_ir(file, ir_text, parsed, is_release)
                    return
                }
                Result.error(problem: _) => { }
            }
        }
    }
    if cache_ok and parsed.verbose then {
        stage1_main_write_stdout("cache: miss " + stage1_main_key_prefix(cache_key) + "\n")
    }
    let mutable xir = Stage1XirProgram(functions: [], globals: [], global_kinds: [], init_slots: 0, init_body: [], records: [], choices: [], global_asm: [], main_name: "")
    when stage1_cli_hooks.pipeline_lower(source, parsed.includes, hooks.pipeline, profile) is {
        Result.ok(value: lowered) => {
            xir = lowered
        }
        Result.error(problem: e) => {
            stage1_main_backend_report_error(file, source, e, parsed.json)
        }
    }
    if hooks.has_facts then {
        when stage1_cli_hooks.facts_write(source, file, parsed.includes, hooks.facts, hooks.pipeline, profile) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                stage1_main_build_fail_io(file, message, parsed.json)
            }
        }
    }
    if hooks.has_emit_llvm then {
        when stage1_cli_hooks.emit_llvm_mode(xir, is_release, gc_kind) is {
            Result.ok(value: text) => {
                if not parsed.dry_run then {
                    when stage1_main_write_file_checked(hooks.emit_llvm, text) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: message) => {
                            stage1_main_build_fail_io(file, message, parsed.json)
                        }
                    }
                }
                return
            }
            Result.error(problem: message) => {
                if parsed.json then {
                    stage1_main_json_fail_phase(file, 0, 0, message, "native")
                } else {
                    stage1_main_write_stderr(file + ": error: " + message + "\n")
                }
                os.exit(1)
            }
        }
    }
    if backend == "native" then {
        let base = stage1_driver_source_base(file)
        let out_opt = stage1_driver_output_arg(parsed.has_output, parsed.output)
        let mutable output_ext = ""
        if parsed.mode == "compile" then {
            output_ext = ".o"
        } else if parsed.mode == "asm" then {
            output_ext = ".s"
        }
        let mutable out_path = ""
        when stage1_driver_resolve_output_create(not parsed.dry_run, out_opt, base, output_ext) is {
            Result.ok(value: p) => {
                out_path = p
                if parsed.mode == "link" then {
                    out_path = stage1_driver_actual_executable(p)
                }
            }
            Result.error(problem: message) => {
                stage1_main_fail_cmd("build", message)
            }
        }
        if parsed.has_emit_c and not parsed.dry_run then {
            when stage1_driver.codegen(xir) is {
                Result.ok(value: c_text) => {
                    when stage1_main_write_file_checked(parsed.emit_c, c_text) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: message) => {
                            stage1_main_build_fail_io(file, message, parsed.json)
                        }
                    }
                }
                Result.error(problem: _) => { }
            }
        }
        if parsed.mode == "compile" then {
            stage1_main_build_emit_object(file, xir, parsed, out_path)
            return
        }
        if parsed.mode == "asm" then {
            stage1_main_build_emit_asm(file, xir, parsed, is_release, gc_kind, out_path)
            return
        }
        when stage1_cli_hooks.native_image(xir, is_release, gc_kind) is {
            Result.ok(value: image) => {
                if not parsed.dry_run then {
                    when filesystem.write_bytes(out_path, image) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => {
                            stage1_main_build_fail_io(file, out_path + ": " + e.message, parsed.json)
                        }
                    }
                    if cache_ok then {
                        when stage1_cache.write_bytes(cache_root, cache_kind, cache_key, image) is {
                            Result.ok(value: _) => {
                                if parsed.verbose then {
                                    stage1_main_write_stdout("cache: store " + stage1_main_key_prefix(cache_key) + "\n")
                                }
                            }
                            Result.error(problem: _) => { }
                        }
                    }
                    if parsed.verbose then {
                        stage1_main_write_stdout("native " + file + " -> " + out_path + "\n")
                    }
                }
                return
            }
            Result.error(problem: message) => {
                if parsed.json then {
                    stage1_main_json_fail_phase(file, 0, 0, message, "native")
                } else {
                    stage1_main_write_stderr(file + ": error: " + message + "\n")
                }
                os.exit(1)
            }
        }
    }
    if backend == "llvm" then {
        let base = stage1_driver_source_base(file)
        let out_opt = stage1_driver_output_arg(parsed.has_output, parsed.output)
        let mutable output_ext = ""
        if parsed.mode == "compile" then {
            output_ext = ".o"
        } else if parsed.mode == "asm" then {
            output_ext = ".s"
        }
        let mutable out_path = ""
        when stage1_driver_resolve_output_create(not parsed.dry_run, out_opt, base, output_ext) is {
            Result.ok(value: p) => {
                out_path = p
                if parsed.mode == "link" then {
                    out_path = stage1_driver_actual_executable(p)
                }
            }
            Result.error(problem: message) => {
                stage1_main_fail_cmd("build", message)
            }
        }
        if parsed.has_emit_c and not parsed.dry_run then {
            when stage1_driver.codegen(xir) is {
                Result.ok(value: c_text) => {
                    when stage1_main_write_file_checked(parsed.emit_c, c_text) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: message) => {
                            stage1_main_build_fail_io(file, message, parsed.json)
                        }
                    }
                }
                Result.error(problem: _) => { }
            }
        }
        if parsed.mode == "compile" then {
            stage1_main_build_emit_object(file, xir, parsed, out_path)
            return
        }
        if parsed.mode == "asm" then {
            stage1_main_build_emit_asm(file, xir, parsed, is_release, gc_kind, out_path)
            return
        }
        when stage1_cli_hooks.emit_llvm_mode(xir, is_release, gc_kind) is {
            Result.ok(value: ir_text) => {
                if cache_ok and not parsed.dry_run then {
                    when stage1_cache.write_text(cache_root, cache_kind, cache_key, ir_text) is {
                        Result.ok(value: _) => {
                            if parsed.verbose then {
                                stage1_main_write_stdout("cache: store " + stage1_main_key_prefix(cache_key) + "\n")
                            }
                        }
                        Result.error(problem: _) => { }
                    }
                }
                stage1_main_llvm_link_from_ir(file, ir_text, parsed, is_release)
                return
            }
            Result.error(problem: message) => {
                if parsed.json then {
                    stage1_main_json_fail_phase(file, 0, 0, message, "native")
                } else {
                    stage1_main_write_stderr(file + ": error: " + message + "\n")
                }
                os.exit(1)
            }
        }
    }
    if hooks.jit then {
        when stage1_cli_hooks.jit_run_mode(xir, [], is_release, gc_kind) is {
            Result.ok(value: code) => {
                os.exit(code)
            }
            Result.error(problem: message) => {
                if parsed.json then {
                    stage1_main_json_fail_phase(file, 0, 0, message, "native")
                } else {
                    stage1_main_write_stderr(file + ": error: " + message + "\n")
                }
                os.exit(1)
            }
        }
    }
    when stage1_cli_hooks.interp_run_gc(xir, gc_kind, []) is {
        Result.ok(value: code) => {
            os.exit(code)
        }
        Result.error(problem: message) => {
            if parsed.json then {
                stage1_main_json_fail_phase(file, 0, 0, message, "native")
            } else {
                stage1_main_write_stderr(file + ": error: " + message + "\n")
            }
            os.exit(1)
        }
    }
}

function stage1_main_handle_run(rest: [string], initial_verbose: boolean) {
    let run_args = stage1_main_prepend_verbose(initial_verbose, rest)
    let hooks = stage1_cli_hooks.parse_args(run_args)
    if hooks.error != "" then {
        stage1_main_fail_cmd("run", hooks.error)
    }
    let parsed = stage1_driver_parse_run_args(hooks.remaining)
    if parsed.error != "" then {
        stage1_main_fail_cmd("run", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_run_help())
        return
    }
    stage1_main_apply_jobs_override(parsed.jobs)
    let pipeline_error = stage1_cli_hooks.pipeline_validate(hooks.pipeline)
    if pipeline_error != "" then {
        stage1_main_fail_cmd("run", pipeline_error)
    }
    if hooks.jit and hooks.interp then {
        stage1_main_fail_cmd("run", "cannot combine --jit with --interp")
    }
    if hooks.native and (hooks.jit or hooks.interp) then {
        stage1_main_fail_cmd("run", "cannot combine --native with --jit or --interp")
    }
    if not parsed.has_input then {
        stage1_main_fail_cmd("run", "missing input file")
    }
    let file = parsed.input
    let mutable source = ""
    when stage1_main_read_file_checked(file) is {
        Result.ok(value: text) => {
            source = text
        }
        Result.error(problem: message) => {
            stage1_main_write_stderr("x: " + message + "\n")
            os.exit(2)
        }
    }
    let mutable c_text = ""
    let profile = stage1_main_run_profile(parsed)
    let is_release = stage1_main_run_is_release(parsed)
    let backend = stage1_cli_hooks.resolve_backend_name(hooks, is_release)
    let gc_kind = hooks.gc_name
    let mutable xir = Stage1XirProgram(functions: [], globals: [], global_kinds: [], init_slots: 0, init_body: [], records: [], choices: [], global_asm: [], main_name: "")
    let mutable have_xir = false
    when stage1_cli_hooks.pipeline_lower(source, parsed.includes, hooks.pipeline, profile) is {
        Result.ok(value: lowered) => {
            xir = lowered
            have_xir = true
        }
        Result.error(problem: e) => {
            stage1_main_backend_report_error(file, source, e, false)
        }
    }
    if hooks.has_facts then {
        when stage1_cli_hooks.facts_write(source, file, parsed.includes, hooks.facts, hooks.pipeline, profile) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                stage1_main_write_stderr("x: " + message + "\n")
                os.exit(2)
            }
        }
    }
    if hooks.jit then {
        when stage1_cli_hooks.jit_run_mode(xir, parsed.extra, is_release, gc_kind) is {
            Result.ok(value: code) => {
                os.exit(code)
            }
            Result.error(problem: message) => {
                stage1_main_write_stderr(file + ": error: " + message + "\n")
                os.exit(1)
            }
        }
    }
    if hooks.interp then {
        when stage1_cli_hooks.interp_run_gc(xir, gc_kind, parsed.extra) is {
            Result.ok(value: code) => {
                os.exit(code)
            }
            Result.error(problem: message) => {
                stage1_main_write_stderr(file + ": error: " + message + "\n")
                os.exit(1)
            }
        }
    }
    if backend == "llvm" and have_xir then {
        let mutable temp_dir = ""
        when filesystem.temporary_directory() is {
            Result.ok(value: dir) => {
                temp_dir = dir
            }
            Result.error(problem: e) => {
                stage1_main_write_stderr("x: cannot create temporary directory: " + e.message + "\n")
                os.exit(2)
            }
        }
        let mutable exe_name = "xrun_llvm"
        if os.is_windows() then {
            exe_name = "xrun_llvm.exe"
        }
        let exe = path.join([temp_dir, exe_name])
        when stage1_cli_hooks.emit_llvm_mode(xir, is_release, gc_kind) is {
            Result.ok(value: ir_text) => {
                when stage1_main_llvm_compile_ir(temp_dir, ir_text, exe, is_release, parsed.debug, file, false, false) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: message) => {
                        stage1_main_remove_temp_dir(temp_dir)
                        stage1_main_write_stderr(file + ": error: " + message + "\n")
                        os.exit(1)
                    }
                }
            }
            Result.error(problem: message) => {
                stage1_main_remove_temp_dir(temp_dir)
                stage1_main_write_stderr(file + ": error: " + message + "\n")
                os.exit(1)
            }
        }
        let mutable program_rc = 0
        when stage1_main_run_and_forward(exe, parsed.extra) is {
            Result.ok(value: code) => {
                program_rc = code
            }
            Result.error(problem: message) => {
                stage1_main_remove_temp_dir(temp_dir)
                stage1_main_write_stderr("x: " + message + "\n")
                os.exit(2)
            }
        }
        stage1_main_remove_temp_dir(temp_dir)
        os.exit(program_rc)
    }
    if backend == "native" and have_xir then {
        let mutable temp_dir = ""
        when filesystem.temporary_directory() is {
            Result.ok(value: dir) => {
                temp_dir = dir
            }
            Result.error(problem: e) => {
                stage1_main_write_stderr("x: cannot create temporary directory: " + e.message + "\n")
                os.exit(2)
            }
        }
        let mutable exe_name = "xrun_native"
        if os.is_windows() then {
            exe_name = "xrun_native.exe"
        }
        let exe = path.join([temp_dir, exe_name])
        when stage1_cli_hooks.native_build_mode(xir, exe, is_release, gc_kind) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                stage1_main_remove_temp_dir(temp_dir)
                stage1_main_write_stderr(file + ": error: " + message + "\n")
                os.exit(1)
            }
        }
        let mutable program_rc = 0
        when stage1_main_run_and_forward(exe, parsed.extra) is {
            Result.ok(value: code) => {
                program_rc = code
            }
            Result.error(problem: message) => {
                stage1_main_remove_temp_dir(temp_dir)
                stage1_main_write_stderr("x: " + message + "\n")
                os.exit(2)
            }
        }
        stage1_main_remove_temp_dir(temp_dir)
        os.exit(program_rc)
    }
    when stage1_driver.codegen(xir) is {
        Result.ok(value: c) => {
            c_text = c
        }
        Result.error(problem: e) => {
            stage1_main_write_stderr(stage1_driver_format_error(file, source, e))
            os.exit(1)
        }
    }
    let mutable temp_dir = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: dir) => {
            temp_dir = dir
        }
        Result.error(problem: e) => {
            stage1_main_write_stderr("x: cannot create temporary directory: " + e.message + "\n")
            os.exit(2)
        }
    }
    let c_file = path.join([temp_dir, "xrun.c"])
    when stage1_main_write_file_checked(c_file, c_text) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            stage1_main_remove_temp_dir(temp_dir)
            stage1_main_write_stderr("x: " + message + "\n")
            os.exit(2)
        }
    }
    let mutable exe_name = "xrun"
    if os.is_windows() then {
        exe_name = "xrun.exe"
    }
    let exe = path.join([temp_dir, exe_name])
    let argv = stage1_driver_compile_argv_passthrough(parsed.cc, parsed.cflags, parsed.opt, parsed.debug, Option.none, c_file, exe, parsed.c_compile_args, parsed.c_link_args)
    let cmdline = stage1_main_compile_command_line(argv)
    if parsed.verbose then {
        if hooks.has_cache or parsed.cache then {
            stage1_main_write_stderr("compile " + file + ": " + cmdline + "\n")
        } else {
            stage1_main_write_stdout("compile " + file + ": " + cmdline + "\n")
        }
    } else if parsed.xflag then {
        stage1_main_write_stdout(cmdline + "\n")
    }
    let mutable rc = 1
    when stage1_main_run_and_forward(argv.program, argv.arguments) is {
        Result.ok(value: code) => {
            rc = code
        }
        Result.error(problem: message) => {
            stage1_main_remove_temp_dir(temp_dir)
            stage1_main_write_stderr("x: " + message + "\n")
            os.exit(2)
        }
    }
    if rc != 0 then {
        stage1_main_remove_temp_dir(temp_dir)
        os.exit(rc)
    }
    let mutable program_rc = 0
    when stage1_main_run_and_forward(exe, parsed.extra) is {
        Result.ok(value: code) => {
            program_rc = code
        }
        Result.error(problem: message) => {
            stage1_main_remove_temp_dir(temp_dir)
            stage1_main_write_stderr("x: " + message + "\n")
            os.exit(2)
        }
    }
    stage1_main_remove_temp_dir(temp_dir)
    os.exit(program_rc)
}

function stage1_main_handle_interp(rest: [string], initial_verbose: boolean) {
    let interp_args = stage1_main_prepend_verbose(initial_verbose, rest)
    let hooks = stage1_cli_hooks.parse_args(interp_args)
    if hooks.error != "" then {
        stage1_main_fail_cmd("interp", hooks.error)
    }
    let parsed = stage1_driver_parse_run_args(hooks.remaining)
    if parsed.error != "" then {
        stage1_main_fail_cmd("interp", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_interp_help())
        return
    }
    stage1_main_apply_jobs_override(parsed.jobs)
    let pipeline_error = stage1_cli_hooks.pipeline_validate(hooks.pipeline)
    if pipeline_error != "" then {
        stage1_main_fail_cmd("interp", pipeline_error)
    }
    if not parsed.has_input then {
        stage1_main_fail_cmd("interp", "missing input file")
    }
    let file = parsed.input
    let mutable source = ""
    when stage1_main_read_file_checked(file) is {
        Result.ok(value: text) => {
            source = text
        }
        Result.error(problem: message) => {
            stage1_main_write_stderr("x: " + message + "\n")
            os.exit(2)
        }
    }
    let profile = stage1_main_run_profile(parsed)
    let gc_kind = hooks.gc_name
    let mutable xir = Stage1XirProgram(functions: [], globals: [], global_kinds: [], init_slots: 0, init_body: [], records: [], choices: [], global_asm: [], main_name: "")
    when stage1_cli_hooks.pipeline_lower(source, parsed.includes, hooks.pipeline, profile) is {
        Result.ok(value: lowered) => {
            xir = lowered
        }
        Result.error(problem: e) => {
            stage1_main_backend_report_error(file, source, e, false)
        }
    }
    if hooks.has_facts then {
        when stage1_cli_hooks.facts_write(source, file, parsed.includes, hooks.facts, hooks.pipeline, profile) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                stage1_main_write_stderr("x: " + message + "\n")
                os.exit(2)
            }
        }
    }
    when stage1_cli_hooks.interp_run_gc(xir, gc_kind, parsed.extra) is {
        Result.ok(value: code) => {
            os.exit(code)
        }
        Result.error(problem: message) => {
            stage1_main_write_stderr(file + ": error: " + message + "\n")
            os.exit(1)
        }
    }
}

// ---------------------------------------------------------------- bench / profile

function stage1_main_timing_fail_compile(prefix: string, file: string, json: boolean, message: string, detail: string) -> integer {
    if json then {
        let mutable full = message
        if detail != "" then {
            full = message + ": " + detail
        }
        stage1_main_write_stdout(stage1_driver.json_failure(file, full))
    } else {
        if detail != "" then {
            stage1_main_write_stderr(detail + "\n")
        }
        stage1_main_write_stderr("x " + prefix + ": " + message + "\n")
    }
    return 1
}

function stage1_main_timing_fail_runtime(file: string, json: boolean, code: integer, message: string) -> integer {
    if json then {
        stage1_main_write_stdout(stage1_driver.json_failure(file, message))
    } else {
        stage1_main_write_stderr("error: " + message + "\n")
    }
    return code
}

function stage1_main_bench_frontend_failure(file: string, source: string, json: boolean, e: Stage1DriverError) -> integer {
    if json then {
        stage1_main_write_stdout(stage1_driver.json_failure(file, e.message))
    } else {
        stage1_main_write_stderr(stage1_driver.format_error(file, source, e))
    }
    return 1
}

function stage1_main_execute_bench(opts: Stage1DriverBenchArgs, file: string, source: string, verbose: boolean, tmp: string) -> integer {
    let json = opts.json
    let mutable exe_name = "bench"
    if os.is_windows() then {
        exe_name = "bench.exe"
    }
    let c_file = path.join([tmp, "bench.c"])
    let exe = path.join([tmp, exe_name])
    let mutable c_text = ""
    when stage1_driver.compile_source(source) is {
        Result.ok(value: c) => {
            c_text = c
        }
        Result.error(problem: e) => {
            return stage1_main_bench_frontend_failure(file, source, json, e)
        }
    }
    when filesystem.write_text(c_file, c_text) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            stage1_main_write_stderr("x bench: " + c_file + ": " + e.message + "\n")
            return 2
        }
    }
    let argv = stage1_driver.compile_argv(opts.cc, opts.cflags, opts.opt, opts.debug, Option.none, c_file, exe)
    when stage1_main_run_capture(argv.program, argv.arguments, 300.0) is {
        Result.error(problem: message) => {
            let full = "cannot invoke C compiler `" + argv.program + "`: " + message
            return stage1_main_timing_fail_compile("bench", file, json, full, "")
        }
        Result.ok(value: cres) => {
            if cres.timed_out then {
                return stage1_main_timing_fail_compile("bench", file, json,
                    "C compiler timed out", "")
            }
            if cres.exit_code != 0 then {
                let err_text = strings.trim(cres.stderr)
                let out_text = strings.trim(cres.stdout)
                let mutable detail = ""
                if err_text != "" then {
                    detail = err_text
                } else if out_text != "" then {
                    detail = out_text
                }
                let message = "C compiler exited with status " + string(cres.exit_code)
                return stage1_main_timing_fail_compile("bench", file, json, message, detail)
            }
        }
    }
    let total_runs = opts.warmup + opts.count
    let mutable iteration = 0
    let mutable durations_tenths: [integer] = []
    while iteration < total_runs {
        let t0 = time.monotonic().nanoseconds
        when stage1_main_run_capture(exe, [], opts.timeout_seconds) is {
            Result.error(problem: message) => {
                let full = "cannot execute program `" + exe + "`: " + message
                return stage1_main_timing_fail_compile("bench", file, json, full, "")
            }
            Result.ok(value: rr) => {
                let t1 = time.monotonic().nanoseconds
                if rr.timed_out then {
                    return stage1_main_timing_fail_runtime(file, json, 1,
                        "timed out after " + opts.timeout_text + "s")
                }
                if rr.exit_code != 0 then {
                    return stage1_main_timing_fail_runtime(file, json, rr.exit_code,
                        "program exited with status " + string(rr.exit_code))
                }
                if iteration >= opts.warmup then {
                    durations_tenths.push(stage1_driver.tenths_from_ns(t1 - t0))
                }
            }
        }
        iteration += 1
    }
    let mutable values: [float] = []
    let mutable vi = 0
    while vi < durations_tenths.length() {
        values.push((durations_tenths[vi] as float) / 10.0)
        vi += 1
    }
    let (min_v, mean_v, median_v) = stage1_driver.bench_stats(values)
    if json then {
        stage1_main_write_stdout(stage1_driver.bench_render_json(
            file, opts.count, values, min_v, mean_v, median_v))
    } else {
        stage1_main_write_stdout(stage1_driver.bench_render_human(
            file, opts.count, values, min_v, mean_v, median_v, verbose))
    }
    return 0
}

function stage1_main_handle_bench(rest: [string], initial_verbose: boolean) {
    let filtered = stage1_driver_filter_globals(rest)
    if filtered.error != "" then {
        stage1_main_fail_cmd("bench", filtered.error)
    }
    let parsed = stage1_driver.parse_bench_args(filtered.args)
    if parsed.error != "" then {
        stage1_main_fail_cmd("bench", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_bench_help())
        return
    }
    if not parsed.has_input then {
        stage1_main_fail_cmd("bench", "missing input file")
    }
    let file = parsed.input
    let mutable source = ""
    when filesystem.read_text(file) is {
        Result.ok(value: text) => {
            source = text
        }
        Result.error(problem: e) => {
            stage1_main_write_stderr("x bench: " + file + ": " + e.message + "\n")
            os.exit(2)
        }
    }
    let verbose = initial_verbose or filtered.verbose
    let mutable tmp = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: dir) => {
            tmp = dir
        }
        Result.error(problem: e) => {
            stage1_main_write_stderr("x bench: cannot create temporary directory: " + e.message + "\n")
            os.exit(2)
        }
    }
    let code = stage1_main_execute_bench(parsed, file, source, verbose, tmp)
    stage1_main_remove_temp_dir(tmp)
    if code != 0 then {
        os.exit(code)
    }
}

function stage1_main_execute_profile(opts: Stage1DriverProfileArgs, file: string, source: string, verbose: boolean, tmp: string) -> integer {
    let json = opts.json
    let mutable exe_name = "profile"
    if os.is_windows() then {
        exe_name = "profile.exe"
    }
    let c_file = path.join([tmp, "profile.c"])
    let exe = path.join([tmp, exe_name])
    let t0 = time.monotonic().nanoseconds
    when stage1_driver.lower_source(source) is {
        Result.error(problem: e) => {
            if json then {
                stage1_main_write_stdout(stage1_driver.json_failure(file, e.message))
            } else {
                stage1_main_write_stderr(stage1_driver.format_error(file, source, e))
            }
            return 1
        }
        Result.ok(value: xir) => {
            let t1 = time.monotonic().nanoseconds
            let lower_t = stage1_driver.tenths_from_ns(t1 - t0)
            let cg0 = time.monotonic().nanoseconds
            let mutable c_text = ""
            when stage1_driver.codegen(xir) is {
                Result.error(problem: e) => {
                    if json then {
                        stage1_main_write_stdout(stage1_driver.json_failure(file, e.message))
                    } else {
                        stage1_main_write_stderr(stage1_driver.format_error(file, source, e))
                    }
                    return 1
                }
                Result.ok(value: c) => {
                    c_text = c
                }
            }
            let cg1 = time.monotonic().nanoseconds
            let codegen_t = stage1_driver.tenths_from_ns(cg1 - cg0)
            when filesystem.write_text(c_file, c_text) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => {
                    stage1_main_write_stderr("x profile: " + c_file + ": " + e.message + "\n")
                    return 2
                }
            }
            let argv = stage1_driver.compile_argv(opts.cc, opts.cflags, opts.opt, opts.debug, Option.none, c_file, exe)
            let cc0 = time.monotonic().nanoseconds
            when stage1_main_run_capture(argv.program, argv.arguments, 300.0) is {
                Result.error(problem: message) => {
                    let full = "cannot invoke C compiler `" + argv.program + "`: " + message
                    return stage1_main_timing_fail_compile("profile", file, json, full, "")
                }
                Result.ok(value: cres) => {
                    let cc1 = time.monotonic().nanoseconds
                    let cc_t = stage1_driver.tenths_from_ns(cc1 - cc0)
                    if cres.timed_out then {
                        return stage1_main_timing_fail_compile("profile", file, json,
                            "C compiler timed out", "")
                    }
                    if cres.exit_code != 0 then {
                        let err_text = strings.trim(cres.stderr)
                        let out_text = strings.trim(cres.stdout)
                        let mutable detail = ""
                        if err_text != "" then {
                            detail = err_text
                        } else if out_text != "" then {
                            detail = out_text
                        }
                        let message = "C compiler exited with status " + string(cres.exit_code)
                        return stage1_main_timing_fail_compile("profile", file, json, message, detail)
                    }
                    if verbose and not json then {
                        if cres.stdout != "" then {
                            stage1_main_write_stdout(cres.stdout)
                        }
                        if cres.stderr != "" then {
                            stage1_main_write_stderr(cres.stderr)
                        }
                    }
                    let run0 = time.monotonic().nanoseconds
                    when stage1_main_run_capture(exe, [], 120.0) is {
                        Result.error(problem: message) => {
                            let full = "cannot execute program `" + exe + "`: " + message
                            return stage1_main_timing_fail_compile("profile", file, json, full, "")
                        }
                        Result.ok(value: rr) => {
                            let run1 = time.monotonic().nanoseconds
                            let run_t = stage1_driver.tenths_from_ns(run1 - run0)
                            if rr.timed_out then {
                                return stage1_main_timing_fail_runtime(file, json, 1,
                                    "timed out after 120s")
                            }
                            if rr.exit_code != 0 then {
                                return stage1_main_timing_fail_runtime(file, json, rr.exit_code,
                                    "program exited with status " + string(rr.exit_code))
                            }
                            if verbose and not json then {
                                if rr.stdout != "" then {
                                    stage1_main_write_stdout(rr.stdout)
                                }
                                if rr.stderr != "" then {
                                    stage1_main_write_stderr(rr.stderr)
                                }
                            }
                            let total_t = lower_t + codegen_t + cc_t + run_t
                            if json then {
                                stage1_main_write_stdout(stage1_driver.profile_render_json(
                                    file, lower_t, codegen_t, cc_t, run_t, total_t))
                            } else {
                                stage1_main_write_stdout(stage1_driver.profile_render_human(
                                    lower_t, codegen_t, cc_t, run_t, total_t))
                            }
                            return 0
                        }
                    }
                }
            }
        }
    }
    return 0
}

function stage1_main_handle_profile(rest: [string], initial_verbose: boolean) {
    let filtered = stage1_driver_filter_globals(rest)
    if filtered.error != "" then {
        stage1_main_fail_cmd("profile", filtered.error)
    }
    let parsed = stage1_driver.parse_profile_args(filtered.args)
    if parsed.error != "" then {
        stage1_main_fail_cmd("profile", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_profile_help())
        return
    }
    if not parsed.has_input then {
        stage1_main_fail_cmd("profile", "missing input file")
    }
    let file = parsed.input
    let mutable source = ""
    when filesystem.read_text(file) is {
        Result.ok(value: text) => {
            source = text
        }
        Result.error(problem: e) => {
            stage1_main_write_stderr("x profile: " + file + ": " + e.message + "\n")
            os.exit(2)
        }
    }
    let verbose = initial_verbose or filtered.verbose
    let mutable tmp = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: dir) => {
            tmp = dir
        }
        Result.error(problem: e) => {
            stage1_main_write_stderr("x profile: cannot create temporary directory: " + e.message + "\n")
            os.exit(2)
        }
    }
    let code = stage1_main_execute_profile(parsed, file, source, verbose, tmp)
    stage1_main_remove_temp_dir(tmp)
    if code != 0 then {
        os.exit(code)
    }
}

// ---------------------------------------------------------------- test

record Stage1MainExecResult {
    exit_code: integer,
    stdout: string,
    stderr: string,
    timed_out: boolean,
    duration_ms: integer,
}

// Reads one pipe of a spawned process until EOF.  Runs inside a `concurrently`
// task so stdout and stderr are drained while the parent polls the child.
function stage1_main_test_read_stream_text(handle: integer, is_stderr: boolean) -> string {
    let data = bytes.new()
    let mutable running = true
    while running {
        if is_stderr then {
            let (status, payload) = _runtime_process_read_stderr(handle, 65536)
            if status != 0 then {
                running = false
            } else {
                let chunk = payload
                if bytes.length(chunk) == 0 then {
                    running = false
                } else {
                    bytes.append_bytes(data, chunk)
                }
            }
        } else {
            let (status, payload) = _runtime_process_read_stdout(handle, 65536)
            if status != 0 then {
                running = false
            } else {
                let chunk = payload
                if bytes.length(chunk) == 0 then {
                    running = false
                } else {
                    bytes.append_bytes(data, chunk)
                }
            }
        }
    }
    when bytes.to_string(data) is {
        Result.ok(value: text) => {
            return text
        }
        Result.error(problem: _) => {
            return ""
        }
    }
    return ""
}

// Runs a child with captured stdout/stderr and a timeout.  The child is
// started in its own process group / job object so a timeout kills its whole
// process tree.  Mirrors Xcli_util.run_capture semantics (stdin is closed,
// timed_out set on kill).
function stage1_main_run_capture(program: string, args: [string], timeout_seconds: float) -> Result<Stage1MainExecResult, string> {
    let (spawn_status, spawn_payload) = _runtime_process_spawn_ex(program, args, "", 15)
    if spawn_status != 0 then {
        let problem = errors.from_runtime(spawn_status, spawn_payload)
        return Result.error(problem: problem.message)
    }
    let handle = spawn_payload
    let (close_status, close_payload) = _runtime_process_close_stdin(handle)
    let start = time.monotonic()
    let out_channel = Channel<string>()
    let err_channel = Channel<string>()
    concurrently {
        let text = stage1_main_test_read_stream_text(handle, false)
        out_channel.send(text)
    }
    concurrently {
        let text = stage1_main_test_read_stream_text(handle, true)
        err_channel.send(text)
    }
    let timeout_ns = timeout_seconds * 1000000000.0
    let mutable finished = false
    let mutable exit_kind = 0
    let mutable exit_code = 0
    let mutable timed_out = false
    let mutable poll_error = ""
    let mutable polling = true
    while polling {
        let (try_status, try_payload) = _runtime_process_try_wait(handle)
        if try_status != 0 then {
            let problem = errors.from_runtime(try_status, try_payload)
            poll_error = problem.message
            polling = false
        } else {
            let (done_flag, kind, code) = try_payload
            if done_flag then {
                finished = true
                exit_kind = kind
                exit_code = code
                polling = false
            } else {
                let elapsed_ns = time.monotonic().nanoseconds - start.nanoseconds
                if (elapsed_ns as float) >= timeout_ns then {
                    timed_out = true
                    polling = false
                } else {
                    time.sleep(time.milliseconds(10))
                }
            }
        }
    }
    if timed_out then {
        let (kill_status, kill_payload) = _runtime_process_kill_tree(handle)
        let (wait_status, wait_payload) = _runtime_process_wait(handle)
        if wait_status == 0 then {
            let (kind, code) = wait_payload
            exit_kind = kind
            exit_code = code
            finished = true
        }
    }
    let duration_ns = time.monotonic().nanoseconds - start.nanoseconds
    let mutable duration_ms = duration_ns / 1000000
    if duration_ms < 0 then {
        duration_ms = 0
    }
    let stdout_text = out_channel.receive()
    let stderr_text = err_channel.receive()
    let (destroy_status, destroy_payload) = _runtime_process_destroy(handle)
    if poll_error != "" then {
        return Result.error(problem: poll_error)
    }
    if timed_out then {
        return Result.ok(value: Stage1MainExecResult(
            exit_code: 137,
            stdout: stdout_text,
            stderr: stderr_text,
            timed_out: true,
            duration_ms: duration_ms))
    }
    let mutable final_code = exit_code
    if not finished then {
        final_code = 1
    }
    if exit_kind != 0 then {
        final_code = 128 + exit_code
    }
    return Result.ok(value: Stage1MainExecResult(
        exit_code: final_code,
        stdout: stdout_text,
        stderr: stderr_text,
        timed_out: false,
        duration_ms: duration_ms))
}

function stage1_main_test_argv_command_line(program: string, args: [string]) -> string {
    let mutable out = new_string_builder()
    out.append(program)
    let mutable i = 0
    while i < args.length() {
        out.append(" ")
        out.append(args[i])
        i += 1
    }
    return out.to_string()
}

function stage1_main_test_command_line(argv: Stage1DriverCompileArgv) -> string {
    return stage1_main_test_argv_command_line(argv.program, argv.arguments)
}

function stage1_main_test_compile_message(result: Stage1MainExecResult) -> string {
    if result.timed_out then {
        return "C compiler timed out"
    }
    let err = strings.trim(result.stderr)
    let out = strings.trim(result.stdout)
    let mutable detail = ""
    if err != "" then {
        detail = err
    } else if out != "" then {
        detail = out
    }
    let base = "C compiler exited with status " + string(result.exit_code)
    if detail == "" then {
        return base
    }
    return base + ": " + detail
}

function stage1_main_test_print_output_block(display: string, label: string, text: string) {
    if text != "" then {
        stage1_main_write_stdout(label + " " + display + ":\n")
        let lines = stage1_driver_split_lines(text)
        let mutable i = 0
        while i < lines.length() {
            stage1_main_write_stdout("  " + lines[i] + "\n")
            i += 1
        }
    }
}

function stage1_main_test_record_command(args: Stage1DriverTestArgs, mutable commands: [string], line: string) {
    commands.push(line)
    if (args.verbose or args.print_commands) and not args.json then {
        stage1_main_write_stdout(line + "\n")
    }
}

// Runs a test program through `-exec` and `-args`, optionally overriding
// X_TEST_SHORT=1 in the inherited environment (`-short`).  The runtime spawn
// primitive inherits the parent environment, so the override is applied
// around the spawn and the previous value restored afterwards.
function stage1_main_run_test_child(program: string, args: [string], timeout_seconds: float, short: boolean) -> Result<Stage1MainExecResult, string> {
    if not short then {
        return stage1_main_run_capture(program, args, timeout_seconds)
    }
    let saved = os.environment("X_TEST_SHORT")
    when os.set_environment("X_TEST_SHORT", "1") is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
    let result = stage1_main_run_capture(program, args, timeout_seconds)
    when saved is {
        Option.some(value: previous) => {
            when os.set_environment("X_TEST_SHORT", previous) is {
                Result.ok(value: _) => { }
                Result.error(problem: _) => { }
            }
        }
        Option.none => {
            when os.remove_environment("X_TEST_SHORT") is {
                Result.ok(value: _) => { }
                Result.error(problem: _) => { }
            }
        }
    }
    return result
}

// Compiles `test_case` into `out_exe`, writing test.c into `temp_dir`.
// Returns "" on success or the failure message (mirrors compile_test_exe in
// xcli_test.ml).  Records/prints the compile command line.
function stage1_main_test_compile(args: Stage1DriverTestArgs, test_case: Stage1DriverTestCase, temp_dir: string, out_exe: string, mutable commands: [string]) -> string {
    let display = test_case.display
    let mutable source = ""
    when filesystem.read_text(test_case.fs_path) is {
        Result.ok(value: text) => {
            source = text
        }
        Result.error(problem: e) => {
            return "cannot read source: " + test_case.fs_path + ": " + e.message
        }
    }
    let c_file = path.join([temp_dir, "test.c"])
    let mutable c_text = ""
    let mutable have_c = false
    when stage1_driver.lower_source_with_dirs(source, args.includes) is {
        Result.ok(value: xir) => {
            when stage1_driver.codegen(xir) is {
                Result.ok(value: c) => {
                    c_text = c
                    have_c = true
                }
                Result.error(problem: e) => {
                    if e.line >= 1 then {
                        return "compile error: " + display + ":" + string(e.line) + ":" + string(e.column) + ": " + e.message
                    }
                    return "compile error: " + e.message
                }
            }
        }
        Result.error(problem: e) => {
            if e.line >= 1 then {
                return "compile error: " + display + ":" + string(e.line) + ":" + string(e.column) + ": " + e.message
            }
            return "compile error: " + e.message
        }
    }
    if not have_c then {
        return "compile error: code generation failed"
    }
    when filesystem.write_text(c_file, c_text) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            return "error: " + c_file + ": " + e.message
        }
    }
    let cc = stage1_driver_env_cc()
    let cflags = stage1_driver_env_raw("X_CFLAGS")
    let argv = stage1_driver_compile_argv(cc, cflags, "3", false, Option.none, c_file, out_exe)
    stage1_main_test_record_command(args, commands, "compile " + display + ": " + stage1_main_test_command_line(argv))
    when stage1_main_run_capture(argv.program, argv.arguments, 120.0) is {
        Result.ok(value: cres) => {
            if cres.timed_out or cres.exit_code != 0 then {
                return stage1_main_test_compile_message(cres)
            }
        }
        Result.error(problem: msg) => {
            return "error: " + msg
        }
    }
    return ""
}

function stage1_main_test_elapsed_ms(start_ns: integer) -> integer {
    let duration_ns = time.monotonic().nanoseconds - start_ns
    let mutable duration_ms = duration_ns / 1000000
    if duration_ms < 0 then {
        duration_ms = 0
    }
    return duration_ms
}

function stage1_main_test_vet_failure(args: Stage1DriverTestArgs, test_case: Stage1DriverTestCase) -> string {
    if not stage1_driver_test_vet_enabled(args.vet_mode) then {
        return ""
    }
    when filesystem.read_text(test_case.fs_path) is {
        Result.error(problem: e) => {
            return "vet: error: " + e.message
        }
        Result.ok(value: source) => {
            when stage1_driver_test_vet_check(test_case.display, source) is {
                Option.some(value: message) => {
                    return message
                }
                Option.none => { }
            }
        }
    }
    return ""
}

function stage1_main_execute_test(args: Stage1DriverTestArgs, test_case: Stage1DriverTestCase) -> Stage1DriverTestOutcome {
    let name = test_case.name
    let display = test_case.display
    let start_ns = time.monotonic().nanoseconds
    let mutable passed = false
    let mutable exit_code = -1
    let mutable message = ""
    let mutable commands: [string] = []
    let vet_message = stage1_main_test_vet_failure(args, test_case)
    if vet_message != "" then {
        return Stage1DriverTestOutcome(
            name: name,
            file: display,
            passed: false,
            exit_code: -1,
            duration_ms: stage1_main_test_elapsed_ms(start_ns),
            message: vet_message,
            has_output: false,
            output: "",
            commands: commands)
    }
    let mutable temp_dir = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: dir) => {
            temp_dir = dir
        }
        Result.error(problem: e) => {
            stage1_main_fail_io("test", "cannot create temporary directory: " + e.message)
            return Stage1DriverTestOutcome(
                name: name,
                file: display,
                passed: false,
                exit_code: -1,
                duration_ms: 0,
                message: "",
                has_output: false,
                output: "",
                commands: commands)
        }
    }
    let mutable exe_name = "test"
    if os.is_windows() then {
        exe_name = "test.exe"
    }
    let exe = path.join([temp_dir, exe_name])
    let compile_error = stage1_main_test_compile(args, test_case, temp_dir, exe, commands)
    if compile_error != "" then {
        exit_code = -1
        message = compile_error
    } else {
        let out_path = stage1_driver_test_out_path(test_case.fs_path)
        let mutable has_expected = false
        let mutable expected_text = ""
        let mutable expected_ok = true
        if filesystem.is_file(out_path) then {
            when filesystem.read_text(out_path) is {
                Result.ok(value: text) => {
                    has_expected = true
                    expected_text = text
                }
                Result.error(problem: e) => {
                    expected_ok = false
                    exit_code = 0
                    message = "cannot read expected output `" + out_path + "`: " + out_path + ": " + e.message
                }
            }
        }
        if expected_ok then {
            let mutable run_prog = exe
            let mutable run_args: [string] = []
            if args.has_exec_wrapper then {
                if args.exec_wrapper.length() > 0 then {
                    run_prog = args.exec_wrapper[0]
                    let mutable wi = 1
                    while wi < args.exec_wrapper.length() {
                        run_args.push(args.exec_wrapper[wi])
                        wi += 1
                    }
                    run_args.push(exe)
                }
            }
            let mutable pi = 0
            while pi < args.program_args.length() {
                run_args.push(args.program_args[pi])
                pi += 1
            }
            let mutable first_failure = false
            let mutable fail_code = 0
            let mutable fail_message = ""
            let mutable iteration = 1
            while iteration <= args.count {
                stage1_main_test_record_command(args, commands, "run " + display + ": " + stage1_main_test_argv_command_line(run_prog, run_args))
                when stage1_main_run_test_child(run_prog, run_args, args.timeout_seconds, args.short) is {
                    Result.error(problem: run_error) => {
                        if not first_failure then {
                            first_failure = true
                            fail_code = -1
                            fail_message = "error: " + run_error
                        }
                    }
                    Result.ok(value: rr) => {
                        if args.verbose and not args.json then {
                            stage1_main_test_print_output_block(display, "stdout", rr.stdout)
                            stage1_main_test_print_output_block(display, "stderr", rr.stderr)
                        }
                        let mutable run_failed = false
                        let mutable run_code = 0
                        let mutable run_message = ""
                        if rr.timed_out then {
                            run_failed = true
                            run_code = -1
                            run_message = "timed out after " + args.timeout_text + "s"
                        } else if has_expected then {
                            let actual_norm = stage1_driver_normalize_newlines(rr.stdout)
                            let expected_norm = stage1_driver_normalize_newlines(expected_text)
                            let mismatch = actual_norm != expected_norm
                            if rr.exit_code == 0 and not mismatch then {
                                run_failed = false
                            } else {
                                run_failed = true
                                run_code = rr.exit_code
                                let mutable parts = ""
                                if rr.exit_code != 0 then {
                                    parts = "exit status " + string(rr.exit_code)
                                }
                                if mismatch then {
                                    let mm = stage1_driver_test_stdout_mismatch(expected_norm, actual_norm)
                                    if parts == "" then {
                                        parts = mm
                                    } else {
                                        parts = parts + "\n" + mm
                                    }
                                }
                                run_message = parts
                            }
                        } else {
                            if rr.exit_code == 0 then {
                                run_failed = false
                            } else {
                                run_failed = true
                                run_code = rr.exit_code
                                let detail = strings.trim(rr.stderr)
                                if detail == "" then {
                                    run_message = "exit status " + string(rr.exit_code)
                                } else {
                                    run_message = "exit status " + string(rr.exit_code) + ": " + detail
                                }
                            }
                        }
                        if run_failed and not first_failure then {
                            first_failure = true
                            fail_code = run_code
                            if args.count > 1 then {
                                fail_message = "run " + string(iteration) + "/" + string(args.count) + ": " + run_message
                            } else {
                                fail_message = run_message
                            }
                        }
                    }
                }
                iteration += 1
            }
            if first_failure then {
                passed = false
                exit_code = fail_code
                message = fail_message
            } else {
                passed = true
                exit_code = 0
                message = ""
            }
        }
    }
    stage1_main_remove_temp_dir(temp_dir)
    return Stage1DriverTestOutcome(
        name: name,
        file: display,
        passed: passed,
        exit_code: exit_code,
        duration_ms: stage1_main_test_elapsed_ms(start_ns),
        message: message,
        has_output: false,
        output: "",
        commands: commands)
}

function stage1_main_compile_only_test(args: Stage1DriverTestArgs, test_case: Stage1DriverTestCase) -> Stage1DriverTestOutcome {
    let name = test_case.name
    let display = test_case.display
    let start_ns = time.monotonic().nanoseconds
    let mutable commands: [string] = []
    let vet_message = stage1_main_test_vet_failure(args, test_case)
    if vet_message != "" then {
        return Stage1DriverTestOutcome(
            name: name,
            file: display,
            passed: false,
            exit_code: -1,
            duration_ms: stage1_main_test_elapsed_ms(start_ns),
            message: vet_message,
            has_output: false,
            output: "",
            commands: commands)
    }
    let mutable out_file = ""
    if args.has_output then {
        out_file = stage1_driver_test_resolve_exe_path(args.output)
    } else {
        out_file = stage1_driver_test_default_compile_output_for(args, test_case)
    }
    let mutable temp_dir = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: dir) => {
            temp_dir = dir
        }
        Result.error(problem: e) => {
            stage1_main_fail_io("test", "cannot create temporary directory: " + e.message)
            return Stage1DriverTestOutcome(
                name: name,
                file: display,
                passed: false,
                exit_code: -1,
                duration_ms: 0,
                message: "",
                has_output: false,
                output: "",
                commands: commands)
        }
    }
    let compile_error = stage1_main_test_compile(args, test_case, temp_dir, out_file, commands)
    stage1_main_remove_temp_dir(temp_dir)
    if compile_error != "" then {
        return Stage1DriverTestOutcome(
            name: name,
            file: display,
            passed: false,
            exit_code: -1,
            duration_ms: stage1_main_test_elapsed_ms(start_ns),
            message: compile_error,
            has_output: false,
            output: "",
            commands: commands)
    }
    return Stage1DriverTestOutcome(
        name: name,
        file: display,
        passed: true,
        exit_code: 0,
        duration_ms: stage1_main_test_elapsed_ms(start_ns),
        message: "",
        has_output: true,
        output: out_file,
        commands: commands)
}

function stage1_main_test_placeholder(name: string, file: string) -> Stage1DriverTestOutcome {
    return Stage1DriverTestOutcome(
        name: name, file: file, passed: false, exit_code: -1, duration_ms: 0,
        message: "", has_output: false, output: "", commands: [])
}

// Runs selected tests with up to `args.parallel` workers.  Each worker pulls
// the next test index from the shared monotonic `next_index` (guarded by the
// runtime lock), so jobs start in selection order and no more than `parallel`
// are in flight; outcomes are stored by index so result order stays selection
// order.  A completed failure sets `stop_now` under -failfast while
// already-running tests finish; their results are still reported.  Mirrors
// xcli_test.ml execute_parallel using X threads/Channel instead of a poll loop.
function stage1_main_execute_parallel(args: Stage1DriverTestArgs, tests: [Stage1DriverTestCase]) -> [Stage1DriverTestOutcome] {
    let total = tests.length()
    let mutable result: [Stage1DriverTestOutcome] = []
    if total == 0 then {
        return result
    }
    let mutable workers = args.parallel
    if workers > total then {
        workers = total
    }
    if workers < 1 then {
        workers = 1
    }
    let mutable outcomes: [Stage1DriverTestOutcome] = []
    let mutable pad = 0
    while pad < total {
        outcomes.push(stage1_main_test_placeholder("", ""))
        pad += 1
    }
    let mutable next_index = 0
    let mutable stop_now = false
    let complete = Channel<integer>()
    let mutable spawned = 0
    while spawned < workers {
        concurrently {
            let mutable working = true
            while working {
                if stop_now or next_index >= total then {
                    working = false
                } else {
                    let idx = next_index
                    next_index = next_index + 1
                    let mutable outcome = stage1_main_test_placeholder("", "")
                    if args.compile_only then {
                        outcome = stage1_main_compile_only_test(args, tests[idx])
                    } else {
                        outcome = stage1_main_execute_test(args, tests[idx])
                    }
                    outcomes[idx] = outcome
                    if args.failfast and not outcome.passed then {
                        stop_now = true
                    }
                    complete.send(idx)
                }
            }
            complete.send(-1)
        }
        spawned += 1
    }
    let mutable done_workers = 0
    while done_workers < workers {
        let message = complete.receive()
        if message < 0 then {
            done_workers += 1
        }
    }
    let started = next_index
    let mutable ri = 0
    while ri < started {
        result.push(outcomes[ri])
        ri += 1
    }
    return result
}

function stage1_main_handle_test(rest: [string], initial_verbose: boolean) {
    let mutable filtered: [string] = []
    let mutable verbose = initial_verbose
    let mutable global_error = ""
    let mutable gi = 0
    while gi < rest.length() and global_error == "" {
        if rest[gi] == "-args" then {
            let mutable k = gi
            while k < rest.length() {
                filtered.push(rest[k])
                k += 1
            }
            gi = rest.length()
        } else {
            let step = stage1_driver_cli_global_step(rest, gi)
            if step.error != "" then {
                global_error = step.error
            } else if step.consumed > 0 then {
                if step.verbose then {
                    verbose = true
                }
                gi += step.consumed
            } else {
                filtered.push(rest[gi])
                gi += 1
            }
        }
    }
    if global_error != "" then {
        stage1_main_fail_cmd("test", global_error)
    }
    let mutable parsed = stage1_driver_parse_test_args(filtered, verbose)
    if parsed.error != "" then {
        stage1_main_fail_cmd("test", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_test_help())
        return
    }
    let cwd = stage1_driver_env_current_directory()
    let mutable raws: [Stage1DriverTestRaw] = []
    when stage1_driver_test_discover(parsed.paths, cwd) is {
        Result.ok(value: found) => {
            raws = found
        }
        Result.error(problem: message) => {
            stage1_main_fail_io("test", message)
        }
    }
    let mutable all: [Stage1DriverTestCase] = []
    let mutable ai = 0
    while ai < raws.length() {
        all.push(stage1_driver_test_make_case(raws[ai]))
        ai += 1
    }
    let mutable after_run: [Stage1DriverTestCase] = []
    let mutable ti = 0
    while ti < all.length() {
        if not parsed.has_run_filter or stage1_driver_test_matches_filter(parsed.run_filter, all[ti]) then {
            after_run.push(all[ti])
        }
        ti += 1
    }
    let mutable selected: [Stage1DriverTestCase] = []
    let mutable si = 0
    while si < after_run.length() {
        if not (parsed.has_skip_filter and stage1_driver_test_matches_filter(parsed.skip_filter, after_run[si])) then {
            selected.push(after_run[si])
        }
        si += 1
    }
    if selected.length() == 0 then {
        if parsed.has_skip_filter and after_run.length() > 0 then {
            stage1_main_fail_io("test", "all tests skipped by pattern `" + parsed.skip_filter + "`")
        }
        if parsed.has_run_filter and all.length() > 0 then {
            stage1_main_fail_io("test", "no tests match pattern `" + parsed.run_filter + "`")
        }
        stage1_main_fail_io("test", "no tests found")
    }
    if parsed.fullpath then {
        let mutable mapped: [Stage1DriverTestCase] = []
        let mutable fi = 0
        while fi < selected.length() {
            let tc = selected[fi]
            mapped.push(Stage1DriverTestCase(
                fs_path: tc.fs_path,
                display: stage1_driver_absolute_posix(tc.fs_path),
                name: tc.name,
                has_module: tc.has_module,
                module_name: tc.module_name))
            fi += 1
        }
        selected = mapped
    }
    if parsed.compile_only then {
        if parsed.has_output then {
            if selected.length() != 1 then {
                stage1_main_fail_cmd("test",
                    "option `-o` requires a single test (selected " + string(selected.length()) + ")")
            }
        } else {
            when stage1_driver_test_resolve_compile_outputs(parsed, selected) is {
                Result.ok(value: outputs) => {
                    parsed.compile_outputs = outputs
                }
                Result.error(problem: message) => {
                    stage1_main_fail_cmd("test", message)
                }
            }
        }
    }
    if parsed.has_output_dir then {
        when stage1_driver_test_ensure_output_dir(parsed.output_dir) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                stage1_main_fail_io("test", message)
            }
        }
    }
    let mutable has_shuffle_seed = false
    let mutable shuffle_seed_value = 0
    when parsed.shuffle_mode is {
        Stage1DriverShuffleMode.shuffle_off => { }
        Stage1DriverShuffleMode.shuffle_on => {
            has_shuffle_seed = true
            let t_ns = time.monotonic().nanoseconds
            let mutable raw_seed = t_ns + os.process_id()
            if raw_seed < 0 then {
                raw_seed = 0 - raw_seed
            }
            shuffle_seed_value = raw_seed % 1000000000
        }
        Stage1DriverShuffleMode.shuffle_seed(value: n) => {
            has_shuffle_seed = true
            shuffle_seed_value = n
        }
    }
    let mutable tests: [Stage1DriverTestCase] = []
    if has_shuffle_seed then {
        tests = stage1_driver_test_shuffle_tests(shuffle_seed_value, selected)
    } else {
        let mutable ci = 0
        while ci < selected.length() {
            tests.push(selected[ci])
            ci += 1
        }
    }
    if parsed.list_only then {
        let mutable out = new_string_builder()
        let mutable li = 0
        while li < tests.length() {
            out.append(tests[li].display)
            out.append("\n")
            li += 1
        }
        stage1_main_write_stdout(out.to_string())
        return
    }
    if has_shuffle_seed and not parsed.json then {
        stage1_main_write_stdout("-test.shuffle " + string(shuffle_seed_value) + "\n")
    }
    let mutable outcomes: [Stage1DriverTestOutcome] = []
    if parsed.parallel > 1 then {
        outcomes = stage1_main_execute_parallel(parsed, tests)
    } else {
        let mutable oi = 0
        while oi < tests.length() {
            let mutable outcome: Stage1DriverTestOutcome = stage1_main_test_placeholder("", "")
            if parsed.compile_only then {
                outcome = stage1_main_compile_only_test(parsed, tests[oi])
            } else {
                outcome = stage1_main_execute_test(parsed, tests[oi])
            }
            outcomes.push(outcome)
            if parsed.failfast and not outcome.passed then {
                break
            }
            oi += 1
        }
    }
    let mutable passed = 0
    let mutable failed = 0
    let mutable ci = 0
    while ci < outcomes.length() {
        if outcomes[ci].passed then {
            passed += 1
        } else {
            failed += 1
        }
        ci += 1
    }
    if parsed.json then {
        stage1_main_write_stdout(stage1_driver_test_render_json_with_seed(outcomes, passed, failed, has_shuffle_seed, shuffle_seed_value, parsed.print_commands))
    } else {
        stage1_main_write_stdout(stage1_driver_test_render_human(outcomes, passed, failed))
    }
    if failed > 0 then {
        os.exit(1)
    }
}

// ---------------------------------------------------------------- vet / doc

function stage1_main_handle_vet(rest: [string]) {
    let filtered = stage1_driver_filter_globals(rest)
    if filtered.error != "" then {
        stage1_main_fail_cmd("vet", filtered.error)
    }
    let parsed = stage1_driver_parse_vet_args(filtered.args)
    if parsed.error != "" then {
        stage1_main_fail_cmd("vet", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_vet_help())
        return
    }
    if parsed.files.length() == 0 then {
        stage1_main_fail_cmd("vet", "missing input file")
    }
    let cwd = stage1_driver_env_current_directory()
    let mutable files: [string] = []
    let mutable ai = 0
    while ai < parsed.files.length() {
        let arg = parsed.files[ai]
        if stage1_driver_pkg_is_pattern_arg(arg) then {
            when stage1_driver_pkg_expand_files(arg, cwd) is {
                Result.ok(value: expanded) => {
                    if expanded.length() == 0 then {
                        stage1_main_fail_io("vet", "no X source files matched `" + arg + "`")
                    }
                    let mutable ei = 0
                    while ei < expanded.length() {
                        files.push(expanded[ei])
                        ei += 1
                    }
                }
                Result.error(problem: message) => {
                    stage1_main_fail_io("vet", message)
                }
            }
        } else {
            files.push(arg)
        }
        ai += 1
    }
    let mutable diagnostics: [Stage1DriverJsonDiagnostic] = []
    let mutable had_missing = false
    let mutable had_problem = false
    let mutable i = 0
    while i < files.length() {
        let file = files[i]
        when filesystem.read_text(file) is {
            Result.error(problem: e) => {
                had_missing = true
                let message = file + ": " + e.message
                diagnostics.push(stage1_driver_json_error_diag_phase(file, 0, 0, message, "io"))
                if not parsed.json then {
                    stage1_main_write_stderr("x: " + message + "\n")
                }
            }
            Result.ok(value: source) => {
                let res = stage1_driver_vet_source(file, source)
                if res.had_problem then {
                    had_problem = true
                }
                let mutable di = 0
                while di < res.diagnostics.length() {
                    diagnostics.push(res.diagnostics[di])
                    di += 1
                }
                if not parsed.json then {
                    if res.has_parse_error then {
                        stage1_main_write_stderr(res.error_text)
                    } else {
                        let mutable wi = 0
                        while wi < res.diagnostics.length() {
                            let d = res.diagnostics[wi]
                            stage1_main_write_stderr(file + ":" + string(d.line) + ":" + string(d.column) + ": " + d.severity + ": " + d.message + "\n")
                            wi += 1
                        }
                    }
                }
            }
        }
        i += 1
    }
    let ok = not had_missing and not had_problem
    if parsed.json then {
        stage1_main_write_stdout(stage1_driver_json_render(ok, diagnostics))
    }
    if had_missing then {
        os.exit(2)
    }
    if had_problem then {
        os.exit(1)
    }
}

function stage1_main_handle_doc(rest: [string]) {
    let filtered = stage1_driver_filter_globals(rest)
    if filtered.error != "" then {
        stage1_main_fail_cmd("doc", filtered.error)
    }
    let parsed = stage1_driver_parse_doc_args(filtered.args)
    if parsed.error != "" then {
        stage1_main_fail_cmd("doc", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_doc_help())
        return
    }
    if not parsed.has_target then {
        stage1_main_fail_cmd("doc", "missing input file")
    }
    let file = parsed.target
    let mutable source = ""
    when filesystem.read_text(file) is {
        Result.ok(value: text) => {
            source = text
        }
        Result.error(problem: e) => {
            stage1_main_write_stderr("x: " + file + ": " + e.message + "\n")
            os.exit(2)
        }
    }
    when stage1_driver_doc_source(file, source, parsed.all) is {
        Stage1DriverDocResult.doc_ok(markdown: markdown) => {
            if parsed.has_output then {
                when filesystem.write_text(parsed.output, markdown) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => {
                        stage1_main_write_stderr("x: " + parsed.output + ": " + e.message + "\n")
                        os.exit(2)
                    }
                }
            } else {
                stage1_main_write_stdout(markdown)
            }
        }
        Stage1DriverDocResult.doc_parse_failed(error_text: text) => {
            stage1_main_write_stderr(text)
            os.exit(1)
        }
    }
}

record Stage1MainFmtRun {
    write: boolean,
    list_changed: boolean,
    diff: boolean,
    ast_check: boolean,
    had_changed: boolean,
    had_syntax_error: boolean,
}

function stage1_main_fmt_process_one(mutable run: Stage1MainFmtRun, path: string, src: string, prefix: string) {
    when stage1_fmt_format_source(src) is {
        Result.ok(value: formatted) => {
            let changed = formatted != src
            if changed then {
                run.had_changed = true
            }
            if run.ast_check then {
            } else if run.list_changed then {
                if changed then {
                    stage1_main_write_stdout(path + "\n")
                }
            } else if run.diff then {
                if changed then {
                    stage1_main_write_stdout(stage1_fmt_diff_text(path, src, formatted))
                }
            }
            if run.write and changed then {
                when filesystem.write_text(path, formatted) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => {
                        stage1_main_write_stderr(prefix + ": " + path + ": " + e.message + "\n")
                        os.exit(2)
                    }
                }
            }
            if not run.ast_check and not run.list_changed and not run.diff and not run.write then {
                stage1_main_write_stdout(formatted)
            }
        }
        Result.error(problem: e) => {
            stage1_main_write_stderr(stage1_driver_format_error(path, src, e))
            run.had_syntax_error = true
        }
    }
}

function stage1_main_handle_fmt(rest: [string]) {
    let filtered = stage1_driver_filter_globals(rest)
    if filtered.error != "" then {
        stage1_main_fail_cmd("fmt", filtered.error)
    }
    let parsed = stage1_driver_parse_fmt_args(filtered.args)
    if parsed.error != "" then {
        stage1_main_fail_cmd("fmt", parsed.error)
    }
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_fmt_help())
        return
    }
    if parsed.write and parsed.files.length() == 0 then {
        stage1_main_fail_cmd("fmt", "option `-w`/`--write` requires at least one file argument")
    }
    let mutable run = Stage1MainFmtRun(
        write: parsed.write, list_changed: parsed.list_changed,
        diff: parsed.diff, ast_check: parsed.ast_check,
        had_changed: false, had_syntax_error: false)
    if parsed.files.length() == 0 then {
        let source = read_stdin_all()
        stage1_main_fmt_process_one(run, "<stdin>", source, "x fmt")
    } else {
        let mutable i = 0
        while i < parsed.files.length() {
            let path = parsed.files[i]
            let mutable source = ""
            when filesystem.read_text(path) is {
                Result.ok(value: text) => {
                    source = text
                }
                Result.error(problem: e) => {
                    stage1_main_write_stderr("x fmt: " + path + ": " + e.message + "\n")
                    os.exit(2)
                }
            }
            stage1_main_fmt_process_one(run, path, source, "x fmt")
            i += 1
        }
    }
    if run.had_syntax_error then {
        os.exit(1)
    } else if parsed.list_changed and run.had_changed then {
        os.exit(1)
    }
}

// ---------------------------------------------------------------- standalone xfmt

function stage1_main_xfmt_usage() -> string {
    return `Usage: xfmt [options] [file.x ...]

Format X source code in the canonical style.  With no files, read stdin and
write the formatted source to stdout.

Options:
  -w, --write       write formatted source back to each file in place
  -l, --list        list files whose formatting differs (exit 1 if any)
      --check       alias of -l
  -d, --diff        print a unified-style line diff for changed files
      --ast-check   parse-check only; print no formatted source
  -h, --help        show this help text

Exit status: 0 success, 1 syntax error or -l/--check changes, 2 usage or
missing-file error.
`
}

function stage1_main_run_xfmt(args: [string]) {
    let parsed = stage1_driver_parse_xfmt_args(args)
    if parsed.help then {
        stage1_main_write_stdout(stage1_main_xfmt_usage())
        return
    }
    if parsed.error != "" then {
        stage1_main_write_stderr("xfmt: " + parsed.error + "\n")
        os.exit(2)
    }
    if parsed.write and parsed.files.length() == 0 then {
        stage1_main_write_stderr("xfmt: -w requires at least one file argument\n")
        os.exit(2)
    }
    let mutable run = Stage1MainFmtRun(
        write: parsed.write, list_changed: parsed.list_changed,
        diff: parsed.diff, ast_check: parsed.ast_check,
        had_changed: false, had_syntax_error: false)
    if parsed.files.length() == 0 then {
        let source = read_stdin_all()
        stage1_main_fmt_process_one(run, "<stdin>", source, "xfmt")
    } else {
        let mutable i = 0
        while i < parsed.files.length() {
            let path_text = parsed.files[i]
            let mutable source = ""
            when filesystem.read_text(path_text) is {
                Result.ok(value: text) => {
                    source = text
                }
                Result.error(problem: e) => {
                    stage1_main_write_stderr("xfmt: " + path_text + ": " + e.message + "\n")
                    os.exit(2)
                }
            }
            stage1_main_fmt_process_one(run, path_text, source, "xfmt")
            i += 1
        }
    }
    if run.had_syntax_error then {
        os.exit(1)
    } else if parsed.list_changed and run.had_changed then {
        os.exit(1)
    }
}

// ---------------------------------------------------------------- entry point

// ---------------------------------------------------------------- diff-opt

// Delegates `x diff-opt` to 王贲's driver entry point
// stage1_driver_diff_opt_run (debug -O0 vs release -O3 comparison; the
// release pipeline defaults to "release" and can be selected with
// --pipeline <spec>).
function stage1_main_handle_diff_opt(rest: [string]) {
    let out = stage1_cli_hooks.diff_opt_run(rest)
    if out.to_stderr then {
        if out.text != "" then {
            stage1_main_write_stderr(out.text)
        }
    } else {
        if out.text != "" then {
            stage1_main_write_stdout(out.text)
        }
    }
    os.exit(out.exit_code)
}

function main() {
    let program_stem = path.file_stem(path.base_name(os.program_name()))
    if program_stem == "xfmt" then {
        stage1_main_run_xfmt(os.arguments())
        return
    }
    let raw_args = os.arguments()
    let prefix = stage1_driver.parse_leading_globals(raw_args)
    if prefix.error != "" then {
        stage1_main_fail_cmd("", prefix.error)
    }
    let args = prefix.remaining
    if args.length() == 0 then {
        stage1_main_write_stdout(stage1_main_usage_text())
        return
    }
    let command = args[0]
    let mutable rest: [string] = []
    let mutable index = 1
    while index < args.length() {
        rest.push(args[index])
        index += 1
    }
    if command == "help" or command == "--help" or command == "-h" then {
        stage1_main_handle_help(rest)
        return
    }
    if command == "version" or command == "--version" or command == "-V" then {
        stage1_main_handle_version(rest)
        return
    }
    if command == "build" then {
        stage1_main_handle_build(rest, prefix.verbose)
        return
    }
    if command == "run" then {
        stage1_main_handle_run(rest, prefix.verbose)
        return
    }
    if command == "interp" then {
        stage1_main_handle_interp(rest, prefix.verbose)
        return
    }
    if command == "bench" then {
        stage1_main_handle_bench(rest, prefix.verbose)
        return
    }
    if command == "profile" then {
        stage1_main_handle_profile(rest, prefix.verbose)
        return
    }
    if command == "mod" then {
        stage1_main_handle_mod(rest)
        return
    }
    if command == "work" then {
        stage1_main_handle_work(rest)
        return
    }
    if command == "emit-c" or command == "xir" then {
        stage1_main_handle_emit(command, rest)
        return
    }
    if command == "check" then {
        stage1_main_handle_check(rest)
        return
    }
    if command == "env" then {
        stage1_main_handle_env(rest)
        return
    }
    if command == "test" then {
        stage1_main_handle_test(rest, prefix.verbose)
        return
    }
    if command == "list" then {
        stage1_main_handle_list(rest)
        return
    }
    if command == "clean" then {
        stage1_main_handle_clean(rest)
        return
    }
    if command == "init" then {
        stage1_main_handle_scaffold("init", false, rest)
        return
    }
    if command == "new" then {
        stage1_main_handle_scaffold("new", true, rest)
        return
    }
    if command == "vet" then {
        stage1_main_handle_vet(rest)
        return
    }
    if command == "doc" then {
        stage1_main_handle_doc(rest)
        return
    }
    if command == "fmt" then {
        stage1_main_handle_fmt(rest)
        return
    }
    if command == "diff-opt" then {
        stage1_main_handle_diff_opt(rest)
        return
    }
    if command == "cc" then {
        stage1_toolchain_c.cc_main(rest)
        return
    }
    if command == "ar" then {
        stage1_toolchain_c.ar_main(rest)
        return
    }
    if command == "nm" then {
        stage1_toolchain_c.nm_main(rest)
        return
    }
    if command == "objdump" then {
        stage1_toolchain_c.objdump_main(rest)
        return
    }
    if command == "strip" then {
        stage1_toolchain_c.strip_main(rest)
        return
    }
    if command == "go" then {
        stage1_toolchain_go.main(rest)
        return
    }
    if command == "zig" then {
        stage1_toolchain_zig.main(rest)
        return
    }
    if command == "cargo" then {
        stage1_toolchain_rust.cargo_main(rest)
        return
    }
    if command == "rustc" then {
        stage1_toolchain_rust.rustc_main(rest)
        return
    }
    if command == "rustfmt" then {
        stage1_toolchain_rust.rustfmt_main(rest)
        return
    }
    if command == "clippy" then {
        stage1_toolchain_rust.clippy_main(rest)
        return
    }
    if command == "rustdoc" then {
        stage1_toolchain_rust.rustdoc_main(rest)
        return
    }
    if stage1_driver.cli_is_option(command) then {
        stage1_main_write_stderr("x: unknown option `" + command + "`\n" + stage1_main_usage_text() + "\n")
        os.exit(2)
    }
    stage1_main_write_stderr("x: unknown command `" + command + "`\n" + stage1_main_usage_text() + "\n")
    os.exit(2)
}
