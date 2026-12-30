(* Help and usage text for the x command-line interface. *)

let usage = {|
X language compiler (XIR -> Native x86-64 / LLVM (debug & release, AOT & JIT, default GC: LXR))

Usage:
  x build <file.x> [options]
  x build <pattern> [options]
  x run <file.x> [options] [-- args...]
  x bench <file.x> [options]
  x profile <file.x> [options]
  x diff-opt <file.x> [options] [-- args...]
  x xir <file.x>
  x check <file.x>... [options]
  x env [NAME...] [--json]
  x test [paths...] [options]
  x list [path] [--json]
  x list -m [--json]
  x clean [--dry-run]
  x init [dir] [--force]
  x new <dir> [--force]
  x vet [-C <dir>] <file.x>... [--json]
  x doc <file.x> [-o out.md] [--all]
  x fmt [options] [file.x ...]
  x mod <subcommand> [options]
  x work <subcommand> [options]
  x cc [options] <file...>
  x ar [options] <operation> <archive> [members...]
  x nm [options] <file...>
  x objdump [options] <file...>
  x strip [options] <file...>
  x go <command> [arguments]
  x zig <command> [options]
  x cargo <command> [options]
  x rustc [options] <file.rs>
  x rustfmt [options] [file.rs ...]
  x clippy [options] [-- args...]
  x rustdoc [options] <file.rs>
  x version [--short]
  x help [command]

Commands:
  build     Compile an X source file or package pattern to exe/XIR
  run       Compile and run an X source file
  bench     Time repeated runs of a compiled X program (whole-program timing)
  profile   Report compile/run phase timing breakdown for an X program
  diff-opt  Compare -O0 and -O3 execution results for an X program
  xir       Print the XIR for an X source file
  check     Run the frontend only (parse, imports, interfaces, lower)
  env       Print resolved toolchain environment values
  test      Compile and run X test programs (*_test.x)
  list      List standard library modules, .x files, or the x.mod module
  clean     Remove the resolved XCACHE directory
  init      Create a minimal main.x and x.mod project in a directory
  new       Create a new directory containing main.x and x.mod
  vet       Run conservative static checks on X source files
  doc       Generate Markdown API documentation from an X source file
  fmt       Format X source code in the canonical style (xfmt)
  mod       Manage x.mod module manifests (init, tidy)
  work      Manage x.work workspace manifests (init, use)
  cc        C compiler driver (pure-X internal C frontend)
  ar        Create/list/extract static libraries (native ar)
  nm        List object-file symbols (native nm)
  objdump   Display object-file headers, symbols and disassembly (native)
  strip     Remove debug sections from object files (native)
  go        Go toolchain driver (build/run/test/fmt/vet/doc/env/mod/work/...)
  zig       Zig toolchain driver (build/test/fmt/init/targets/env/cc/ar/...)
  cargo     Rust toolchain driver (new/build/check/run/test/fmt/clippy/pkg/...)
  rustc     Rust compiler driver (pure-X internal engine)
  rustfmt   Rust formatter (pure-X internal engine)
  clippy    Rust linter (alias of cargo clippy)
  rustdoc   Rust documentation generator (pure-X internal engine)
  version   Print compiler version
  help      Show general or command-specific help

Global options:
  -h, --help              Show help (also: x <command> --help)
  -V, --version           Print compiler version (alias of x version)
  -v, --verbose           Verbose mode
  -q, --quiet             Quiet mode
  --color=auto|always|never
                          Color output mode

Environment:
  X_CC      accepted for compatibility (ignored by pure-X engines)
  X_CFLAGS  extra C compiler flags appended to the default -std=c23 -O3
  X_STDLIB  standard library root (default: <XROOT>/stdlib)
  X_CACHE   cache directory reported by `x env XCACHE` (default: <XROOT>/.xcache)

Run `x help <command>` for command-specific options.
|}

let build_help = {|
Usage:
  x build <file.x> [options]

Compile an X source file through XIR to Native x86-64 / LLVM (debug & release, AOT & JIT, default GC: LXR).

A package pattern may also be given instead of a single file: `.`, `./dir`,
`dir`, `./dir/...`, `dir/...`, `./...` or `...`.  Patterns expand through
the nearest x.mod module root (or all workspace modules from an x.work for
`./...`/`...`), skip directories starting with `.` or `_`, and ignore
`*_test.x` files.  Files are processed in sorted order and processing stops
at the first error.  Default outputs go to the current directory, or into
`-o` when `-o` names a directory; with multiple inputs `-o` must be a
directory.  Pattern errors and patterns matching no source files exit 2.

Options:
  -o <path>               Output file, or directory (existing directory or
                          path ending in / or \) to write <basename> inside
  --emit <c|xir|exe>      Produce only C source, XIR text, or an executable
                          (c/xir go to -o or <base>.c/<base>.xir; default exe)
  --emit-c <file.c>       Also write generated C source to <file.c> and build
  --emit-xir <file.xir>   Also write XIR text to <file.xir> and build
  -O <level>, --opt <level>
                          Optimization level: 0, 1, 2, 3, or s (default: 3)
  -g, --debug             Add -g to the C compiler command
  --release               Use the default release optimization level (3)
  -c, --compile-only      Compile the generated C to an object file with the
                          C compiler -c (no linking); default output <base>.o
  -S, --emit-asm          Emit assembly (.s) from the generated C with the
                          C compiler -S (no linking); default output <base>.s
  -n, --dry-run           Run frontend and codegen, print the C compiler
                          command(s), and do not execute them or write outputs
  -x                      Print each C compiler command as it is executed
  -a                      Force rebuild (bypass cache lookup, recompile and
                          refresh the cached artifact)
  --cache                 Enable the content-addressed build cache under
                          <X_CACHE>/stage0 (also X_BUILD_CACHE=1)
  --no-cache              Disable build cache lookup/store (overrides env)
  --pipeline <spec>       XIR pass pipeline: legacy/none (default),
                          xir-opt/default/gated/release/all, or a comma-separated
                          pass list (nop_elim,unreachable_elim,fallthrough_jump,
                          local_const_fold,simplify_branches,dead_pure)
  --facts <file.json>     Write per-function pipeline facts JSON (single input;
                          also --facts=<file.json>)
  -j, --jobs <n>          Pipeline worker limit (positive integer; overrides
                          X_JOBS; also --jobs=<n>)
  --native                Select the in-process x86_64 native backend (default
                          for debug builds)
  --legacy-c              Select the legacy C backend (explicit compatibility
                          switch)
  --emit-llvm <file.ll>   Emit LLVM IR text for the program (also
                          --emit-llvm=<file.ll>)
  --jit                   Run the program through the JIT backend
  --interp                Run the program through the pure-X interpreter
  --gc <name>             Select the GC: lxr (default), zgc, greentea, or
                          datas (also --gc=<name>)
  -I <dir>                Add <dir> to the X module import search path
                          (searched before the standard library roots;
                          repeatable)
  -C <dir>                Change to <dir> before resolving the input file,
                          package pattern, -o and other relative paths; must
                          be the first command option (global -v/-q/--color
                          may precede it); missing/non-directory exits 2
  -D <macro>              Forward -D <macro> to the C compiler (non-empty
                          macro; also -D<macro>)
  -U <macro>              Forward -U <macro> to the C compiler (non-empty
                          macro; also -U<macro>)
  -isystem <dir>          Forward -isystem <dir> to the C compiler (existing
                          system include directory; -I stays the X module
                          search path, other C include options use --cflags
                          or -isystem)
  -include <file>         Forward -include <file> to the C compiler (existing
                          file)
  -imacros <file>         Forward -imacros <file> to the C compiler (existing
                          file)
  -iquote <dir>           Forward -iquote <dir> to the C compiler (existing
                          quote include directory)
  -idirafter <dir>        Forward -idirafter <dir> to the C compiler (existing
                          after include directory)
  -isystem-after <dir>    Forward -isystem-after <dir> to the C compiler
                          (existing directory)
  -isysroot <dir>         Forward -isysroot <dir> to the C compiler (existing
                          sysroot directory)
  -march=<value>          Forward -march=<value> to the C compiler (non-empty
                          value)
  -mtune=<value>          Forward -mtune=<value> to the C compiler (non-empty
                          value)
  -mcpu=<value>           Forward -mcpu=<value> to the C compiler (non-empty
                          value)
  -fvisibility=<value>    Forward -fvisibility=<value> to the C compiler
                          (non-empty value)
  -ffreestanding, -fno-builtin, -fcommon, -fno-common,
  -fomit-frame-pointer, -fstack-protector, -fstack-protector-strong,
  -fstack-protector-all, -fno-stack-protector, -nostdlibinc, -nobuiltininc,
  -ffunction-sections, -fdata-sections, -fno-plt, -pedantic,
  -Qunused-arguments
                          Forward these C compiler flags verbatim
  -L <dir>                Forward -L <dir> to the C compiler (existing library
                          search directory; also -L<dir>)
  -Xlinker <arg>          Forward -Xlinker <arg> to the C linker
  -Wl,<arg>               Forward -Wl,<arg> to the C linker
  -Wa,<arg>               Forward -Wa,<arg> to the C assembler
  -Wp,<arg>               Forward -Wp,<arg> to the C preprocessor
  -nostdinc               Forward -nostdinc to the C compiler
  -pthread                Forward -pthread to the C compiler
  -pipe                   Forward -pipe to the C compiler
  -w                      Forward -w to the C compiler (suppress C warnings)
  -v, --verbose           Also print `compile <file>: <command>` as a build
                          runs (global -v/--verbose has the same effect)
  --target <triple>       Target triple: host, x86_64-windows-gnu,
                          x86_64-linux-gnu, aarch64-linux-gnu, aarch64-macos,
                          x86_64-macos
  --cc <command>          C compiler command (default: X_CC, else "zig cc"/cc)
  --cflags <flags>        Extra C compiler flags (default: X_CFLAGS)
  --json, --message-format=json
                          Print diagnostics as JSON on stdout; with -n, -x,
                          or verbose build also prints
                          {"ok":true,"commands":[...]}
  -h, --help              Show this help

With -c/-S, -o names the object/assembly file or (if an existing directory or
ending in / or \) a directory; with multiple inputs -o must be a directory.
-n/--dry-run cannot be combined with --emit c|xir, and neither -c nor -S can
be combined with --emit c|xir.  C pass-through options are validated and
inserted into the external C compiler argv: -D/-U/-isystem/-include/-imacros/
-iquote/-idirafter/-isystem-after/-isysroot/-march=/-mtune=/-mcpu=/
-fvisibility= and the verbatim flag options before the generated C input, and
-L/-Xlinker/-Wl, after -o <out> and before the default link libraries
(forwarded in all modes; the C compiler receives link flags as given with
-c/-S too).

XIR pipeline passes are feature-gated per function.  A skipped pass is
checked to leave the function unchanged and a pass that declares a required
change must actually change it; a self-check failure exits 4.  The default
legacy pipeline applies no passes and preserves byte-for-byte legacy output.
The cache stores artifacts under <X_CACHE>/stage0 with multi-candidate
manifests, dependency-recomputed result keys, SHA-256 artifact seals,
CACHEDIR.TAG and LRU eviction (2 GiB default, X_CACHE_MAX_BYTES override).

Environment:
  X_CC      C compiler command
  X_CFLAGS  extra C compiler flags
  X_STDLIB  standard library root
  X_CACHE   cache directory
  X_BUILD_CACHE  set to 1/on/true to enable --cache by default
  X_CACHE_MAX_BYTES  cache byte budget (default 2147483648)
|}

let run_help = {|
Usage:
  x run <file.x> [options] [-- args...]

Compile an X source file to a temporary executable and run it.

Options (accepted before --):
  --cc <command>          C compiler command (default: X_CC, else "zig cc"/cc)
  --cflags <flags>        Extra C compiler flags (default: X_CFLAGS)
  -O <level>, --opt <level>
                          Optimization level: 0, 1, 2, 3, or s (default: 3)
  -g, --debug             Add -g to the C compiler command
  --release               Use the default release optimization level (3)
  --native                Run the program through the in-process native backend
                          (default for debug builds)
  --legacy-c              Run the program through the legacy C backend
                          (explicit compatibility switch)
  --jit                   Run the program through the JIT backend
  --interp                Run the program through the pure-X interpreter
  --gc <name>             Select the GC: lxr (default), zgc, greentea, or
                          datas (also --gc=<name>)
  -a                      Force rebuild (bypass cache lookup)
  --cache                 Reuse cached compiled artifacts under <X_CACHE>/stage0
  --no-cache              Disable cache lookup/store
  --pipeline <spec>       XIR pass pipeline (legacy default or xir-opt; also
                          comma-separated pass names)
  --facts <file.json>     Write per-function pipeline facts JSON
  -j, --jobs <n>          Pipeline worker limit (overrides X_JOBS)
  -I <dir>                Add <dir> to the X module import search path
                          (searched before the standard library roots)
  -C <dir>                Change to <dir> before resolving the input file and
                          running the program; must be the first command
                          option (global -v/-q/--color may precede it);
                          missing/non-directory exits 2
  -D <macro>              Forward -D <macro> to the C compiler (non-empty
                          macro; also -D<macro>)
  -U <macro>              Forward -U <macro> to the C compiler (non-empty
                          macro; also -U<macro>)
  -isystem <dir>          Forward -isystem <dir> to the C compiler (existing
                          system include directory; -I stays the X module
                          search path)
  -include <file>         Forward -include <file> to the C compiler (existing
                          file)
  -imacros <file>         Forward -imacros <file> to the C compiler (existing
                          file)
  -iquote <dir>           Forward -iquote <dir> to the C compiler (existing
                          quote include directory)
  -idirafter <dir>        Forward -idirafter <dir> to the C compiler (existing
                          after include directory)
  -isystem-after <dir>    Forward -isystem-after <dir> to the C compiler
                          (existing directory)
  -isysroot <dir>         Forward -isysroot <dir> to the C compiler (existing
                          sysroot directory)
  -march=<value>          Forward -march=<value> to the C compiler (non-empty
                          value)
  -mtune=<value>          Forward -mtune=<value> to the C compiler (non-empty
                          value)
  -mcpu=<value>           Forward -mcpu=<value> to the C compiler (non-empty
                          value)
  -fvisibility=<value>    Forward -fvisibility=<value> to the C compiler
                          (non-empty value)
  -ffreestanding, -fno-builtin, -fcommon, -fno-common,
  -fomit-frame-pointer, -fstack-protector, -fstack-protector-strong,
  -fstack-protector-all, -fno-stack-protector, -nostdlibinc, -nobuiltininc,
  -ffunction-sections, -fdata-sections, -fno-plt, -pedantic,
  -Qunused-arguments
                          Forward these C compiler flags verbatim
  -L <dir>                Forward -L <dir> to the C compiler (existing library
                          search directory; also -L<dir>)
  -Xlinker <arg>          Forward -Xlinker <arg> to the C linker
  -Wl,<arg>               Forward -Wl,<arg> to the C linker
  -Wa,<arg>               Forward -Wa,<arg> to the C assembler
  -Wp,<arg>               Forward -Wp,<arg> to the C preprocessor
  -nostdinc               Forward -nostdinc to the C compiler
  -pthread                Forward -pthread to the C compiler
  -pipe                   Forward -pipe to the C compiler
  -w                      Forward -w to the C compiler (suppress C warnings)
  -x                      Print the C compiler command before compiling
  -v, --verbose           Print `compile <file>: <command>` before compiling
  -h, --help              Show this help

Everything after `--` is passed to the compiled program as arguments.
C pass-through options are inserted before the generated C input (-D/-U/
-isystem/-include/-imacros/-iquote/-idirafter/-isystem-after/-isysroot/
-march=/-mtune=/-mcpu=/-fvisibility= and the verbatim flag options) or after
-o <out> and before the default link libraries (-L/-Xlinker/-Wl,).
|}

let bench_help = {|
Usage:
  x bench <file.x> [options]

Compile an X source file once (same frontend pipeline and default C compiler
settings as `x run`, -O 3 by default) and run the produced executable N times,
measuring wall-clock duration in milliseconds for each run.  This is a
whole-program timing tool for one X program, not a Go/Rust benchmark
framework: it does not run per-function benchmarks or compute statistical
confidence intervals.

The program is always run with no arguments; its stdout/stderr are captured
and not printed.  Warmup runs execute the program untimed before timed runs.
When any run exits non-zero or times out, benchmarking stops and reports the
error.

Options:
  -n <count>, --count <count>, --count=<count>
                          Number of timed runs (positive integer, default: 5)
  --warmup <count>        Untimed warmup runs before timing (non-negative
                          integer, default: 0)
  -timeout <seconds>      Per-run timeout in seconds (positive number,
                          default: 60)
  --cc <command>          C compiler command (default: X_CC, else "zig cc"/cc)
  --cflags <flags>        Extra C compiler flags (default: X_CFLAGS)
  -O <level>, --opt <level>
                          Optimization level: 0, 1, 2, 3, or s (default: 3)
  -g, --debug             Add -g to the C compiler command
  --release               Use the default release optimization level (3)
  --json                  Print one JSON object on stdout instead of lines
  --                      End of options (no program arguments are accepted)
  -h, --help              Show this help

Output:
  Human (stdout): first line
    bench <file> n=<count> min=<x>ms mean=<x>ms median=<x>ms
  with one-decimal milliseconds.  With -v, one `run <i>: <x>ms` line per
  timed run follows (i is 1-based).  Program output is never printed.
  JSON (stdout, one line, keys in this order):
    {"ok":true,"file":"<file>","runs":<count>,"durations_ms":[...],
     "min_ms":<x>,"mean_ms":<x>,"median_ms":<x>}
  On a program failure or timeout with --json:
    {"ok":false,"file":"<file>","error":"<message>"}

Errors:
  A program that exits non-zero prints `error: program exited with status N`
  on stderr and exits with status N; a timeout prints
  `error: timed out after <seconds>s` and exits 1.
  Frontend errors use the normal `file:line:col: error: message` format with
  a source snippet and exit 1; C compiler failures report the captured
  compiler diagnostic and exit 1.  With --json these are reported as the
  failure object above.
  Usage errors (unknown options, invalid counts, unexpected arguments) print
  `x bench: ...` plus this help on stderr and exit 2.  A missing or unreadable
  input file prints `x bench: <message>` on stderr and exits 2 even with
  --json (no JSON object is printed).

Exit status: 0 when all runs exit 0; the program's exit status when it fails;
1 on timeout or compile errors; 2 for usage errors or missing input files.
|}

let profile_help = {|
Usage:
  x profile <file.x> [options]

Compile an X source file and run it once, reporting wall-clock timings for
each phase: frontend lowering (lower), XIR to C code generation (codegen),
C compiler invocation (cc), and the program run (run); total is the sum of
the four phases.  This is a compile/run phase timing breakdown, not a
sampling CPU profiler and not a pprof generator: it reports phase totals for
the whole command, not call stacks or per-function samples.

Program stdout/stderr is captured and not printed unless -v is given.  The C
compiler output is captured and shown only on failure (or with -v).  The
compiled program is run with no arguments and a fixed 120 second timeout.

Options:
  --cc <command>          C compiler command (default: X_CC, else "zig cc"/cc)
  --cflags <flags>        Extra C compiler flags (default: X_CFLAGS)
  -O <level>, --opt <level>
                          Optimization level: 0, 1, 2, 3, or s (default: 3)
  -g, --debug             Add -g to the C compiler command
  --release               Use the default release optimization level (3)
  --json                  Print one JSON object on stdout instead of lines
  --                      End of options (no program arguments are accepted)
  -h, --help              Show this help

Output:
  Human (stdout), fixed order, one-decimal milliseconds:
    lower: <x>ms
    codegen: <x>ms
    cc: <x>ms
    run: <x>ms
    total: <x>ms
  JSON (stdout, one line, keys in this order):
    {"ok":true,"file":"<file>","lower_ms":<x>,"codegen_ms":<x>,
     "cc_ms":<x>,"run_ms":<x>,"total_ms":<x>}
  On a program failure or timeout with --json:
    {"ok":false,"file":"<file>","error":"<message>"}

Errors:
  A program that exits non-zero prints `error: program exited with status N`
  on stderr and exits with status N; a timeout prints
  `error: timed out after 120s` and exits 1.
  Frontend errors use the normal `file:line:col: error: message` format with
  a source snippet and exit 1; C compiler failures print the captured
  compiler diagnostic on stderr and exit 1.  With --json these are reported
  as the failure object above.
  Usage errors (unknown options, unexpected arguments) print `x profile: ...`
  plus this help on stderr and exit 2.  A missing or unreadable input file
  prints `x profile: <message>` on stderr and exits 2 even with --json (no
  JSON object is printed).

Exit status: 0 on success; the program's exit status when it fails; 1 on
timeout or compile errors; 2 for usage errors or missing input files.
|}

let xir_help = {|
Usage:
  x xir <file.x> [options]

Print the XIR text for an X source file to stdout.  With no pipeline option
this prints the legacy lowering output byte-for-byte.

Options:
  --pipeline <spec>       XIR pass pipeline: legacy/none (default), xir-opt/
                          default/gated/release/all, or a comma-separated list
                          of pass names (also --pipeline=<spec>)
  --facts <file.json>     Write per-function pipeline facts JSON (also
                          --facts=<file.json>)
  -j, --jobs <n>          Pipeline worker limit (overrides X_JOBS; also
                          --jobs=<n>)
  -h, --help              Show this help
|}

let check_help = {|
Usage:
  x check <file.x>... [options]

Run the frontend pipeline only (parse, stdlib imports, interface check,
lower to XIR).  Does not emit C and does not invoke a C compiler.
On success nothing is printed and the exit status is 0.

Each input may be a .x file or a package pattern (`.`, `./dir`, `./dir/...`,
`dir/...`, `./...`, `...`) expanded through the nearest x.mod module root
(or workspace modules for `./...`/`...`).  All .x files including tests are
checked; patterns matching no files exit 2.

Options:
  -I <dir>                Add <dir> to the X module import search path
                          (searched before the standard library roots)
  --json, --message-format=json
                          Print diagnostics as JSON on stdout
  -h, --help              Show this help
|}

let env_help = {|
Usage:
  x env [NAME...] [--json]
  x env -json [NAME...]

Print resolved toolchain environment values.
With no NAME, prints every known NAME=value line in fixed order.
With NAME(s), prints only the value(s), one per line.
With --json (or -json), prints one JSON object with keys sorted by name
containing all values, or only the named values when NAME(s) are given.

Names:
  XROOT     repository root (ancestor containing stdlib, else cwd)
  XVERSION  compiler version number
  XSTDLIB   X_STDLIB if set, else <XROOT>/stdlib
  XCACHE    X_CACHE if set, else <XROOT>/.xcache
  XCC       X_CC if set, else "zig cc" on Windows / cc on Unix
  XCFLAGS   X_CFLAGS (else empty)
  XOS       windows, linux, macos, or unix
  XARCH     amd64, arm64, etc. (else unknown)
  XTARGET   XARCH-XOS

Options:
  --json, -json           Print a JSON object (sorted keys) instead of lines
  -h, --help              Show this help
|}

let test_help = {|
Usage:
  x test [paths...] [options]

Compile and run X test programs.  With no paths, discovers *_test.x files
recursively under the current directory (sorted), skipping _build, .xcache
and .git.  An explicit path may be a .x file or a directory (recursive).
An argument containing `...` is a package pattern (`./...`, `...`,
`./dir/...`, `dir/...`): it expands through the nearest x.mod module root
(or all workspace modules for `./...`/`...`) selecting *_test.x files and
skipping directories starting with `.` or `_`.

Each test is compiled with the same pipeline and C compiler settings as
`x run` (overridable with -O, -g, --target, --cc, --cflags, -D, -U, and
-isystem), run with the current working directory, and its stdout is compared
with the sibling <name>.out file when present (as in test/language); without
an .out file the test must exit with status 0.

Options:
  -v, --verbose           Show compile/run commands and captured output
  -run <pattern>          Only run tests whose file basename, stem, or module
  -k <pattern>            name contains <pattern> (-k is an alias of -run)
  -skip <pattern>         Do not run tests whose file basename, stem, or
                          module name contains <pattern> (applied after -run)
  -shuffle off|on|seed    Shuffle the selected test order.  `off` (default)
                          keeps sorted order; `on` picks a random seed; a
                          non-negative integer seed gives a deterministic
                          order.  -list prints paths in the shuffled order.
                          When running without --json, the first stdout line
                          is `-test.shuffle <seed>`; --json adds a
                          "shuffle_seed" field for shuffled runs.
  -short                  Set X_TEST_SHORT=1 in each test process's
                          environment (X has no testing package; test
                          programs can read it via os.environment)
  -json, --json           Print a JSON summary on stdout
  --message-format=json   Same as --json
  -timeout <seconds>      Per-test run timeout in seconds (default: 120)
  -count <n>              Run each test n times (default: 1)
  -list                   List matching test file paths without running
  -failfast               Stop after the first failing test (remaining tests
                          are not run and not counted in the summary)
  -fullpath               Report absolute file paths in output lines, -list,
                          verbose/-x commands and JSON "file" fields (only
                          display changes; source lookup is unchanged)
  -x                      Print each test's compile/run command before it is
                          executed (same compile <file>: ... and
                          run <file>: ... lines as -v, without captured
                          output blocks); with --json each test entry gains a
                          "commands" string array after "output"
  -O <level>, --opt <level>
                          Optimization level for the C compiler: 0, 1, 2, 3,
                          or s (default: 3; also -O<level> and --opt=<level>)
  -g, --debug             Add -g to the C compiler command
  --release               Use the default release optimization level (3)
  --target <triple>       Target triple: host, x86_64-windows-gnu,
                          x86_64-linux-gnu, aarch64-linux-gnu, aarch64-macos,
                          x86_64-macos
  --cc <command>          C compiler command (default: X_CC, else "zig cc"/cc)
  --cflags <flags>        Extra C compiler flags (default: X_CFLAGS)
  -D <macro>              Forward -D <macro> to the C compiler (non-empty
                          macro; also -D<macro>)
  -U <macro>              Forward -U <macro> to the C compiler (non-empty
                          macro; also -U<macro>)
  -isystem <dir>          Forward -isystem <dir> to the C compiler (existing
                          system include directory; -I stays the X module
                          search path)
  -vet <off|list|all>     Run x vet's parse-only rules on each selected test
                          before compiling (also -vet=value; default: off).
                          In X, list and all are synonyms and run the full
                          rule set; off disables.  Any diagnostic fails the
                          test before compiling (exit code -1 in JSON); -list
                          does not run vet.
  -parallel <n>           Run up to n selected tests concurrently by starting
                          their C compiler and test processes together
                          (positive integer, default: 1 = sequential).
                          Result lines and JSON entries stay in selection
                          order; -x command lines are printed as each command
                          starts.  Works with -c and -failfast (a completed
                          failure stops starting new tests; already-running
                          tests finish).
  -p <n>                  Alias of -parallel <n> (Go's -p package parallelism
                          adjusted to X test programs; also -parallel=n / -p=n)
  -c                      Compile each selected test to an executable and do
                          not run it (default output <stem>.test in the
                          current directory, with .exe appended on Windows)
  -o <path>               With -c, write the test executable to <path>; the
                          selected test count must be 1 (Windows appends .exe
                          when missing); cannot be combined with -outputdir
  -outputdir <dir>        Write default -c test executables under <dir>
                          instead of the current directory (also
                          -outputdir=<dir>); the directory is created when
                          missing, and an existing non-directory is an error.
                          When selected tests share a stem, each affected
                          output uses its sanitized relative path stem
                          (a/same_test.x -> a_same_test.test); collisions that
                          remain after qualification exit 2.  Without -c the
                          directory is validated/created but run-mode test
                          binaries stay temporary and are removed.
  -args [args...]         Stop option parsing; pass all remaining arguments
                          verbatim to each test program as argv
  -exec "<prog> [args...]"
                          Run each test executable through <prog> (the
                          command is split on spaces, like --cc):
                          <prog> [args...] <test-exe> [test-args...]
  -I <dir>                Add <dir> to the X module import search path
                          (searched before the standard library roots)
  -h, --help              Show this help

-c compiles each selected test without executing it or comparing .out files;
successful human lines are `ok   <file> -> <output> (Nms)` and --json test
entries include an "output" field.  With -c, -o requires exactly one selected
test and must name a file path; -c and -list cannot be combined, and -o
cannot be combined with -outputdir.  -outputdir <dir> (or -outputdir=<dir>)
places default -c outputs at <dir>/<stem>.test (Windows adds .exe); when
several selected tests share <stem>, each affected output is named from its
sanitized path stem relative to the working directory (a/same_test.x ->
a_same_test.test); if qualified names still collide, exit 2.  Human output
lines and JSON "output" fields report the resolved path under <dir>.  In run
mode (without -c) -outputdir is validated and created when missing, but X
test compiles to temporary binaries removed afterwards, so nothing
persistent is written there.  -short is implemented by passing
X_TEST_SHORT=1 to the test process (it does not affect -c output binaries);
-args and -exec apply when tests are executed.

The JSON summary is {"ok":bool,"total":n,"passed":n,"failed":n,"tests":[...]}
where each test entry has name, file, passed, exit_code, duration_ms and
message (exit_code is -1 when compilation or vet failed or the run timed
out).  Shuffled runs also include "shuffle_seed":<n> before "tests";
compile-only entries also include an "output" path; with -x each entry also
includes a "commands" array of the printed compile/run command lines.

Exit status: 0 if every test passes, 1 if any test fails, 2 for usage errors,
missing paths, or when no tests are found or matched.
|}

let list_help = {|
Usage:
  x list [path] [--json]
  x list -m [--json]

With no path, recursively scans X_STDLIB (default: <XROOT>/stdlib) for *.x
files and prints their module names (paths relative to X_STDLIB without .x),
sorted, one per line.

With a directory path, lists *.x files relative to that directory (one per
line, extension kept).  With a file path, prints its module name (basename
without .x).  --json prints a JSON array of strings instead of lines.

With -m, finds the nearest x.mod walking up from the current directory and
prints its module path (one line).  With --json prints a single object
{"path":...,"dir":...,"version":...} where version is empty when absent.
-m does not scan the standard library.

Options:
  -m          Print the nearest x.mod module manifest
  --json      Print JSON instead of lines
  -h, --help  Show this help

Exit status: 0 on success, 2 on usage errors, a missing path, or (with -m)
a missing or malformed x.mod.
|}

let clean_help = {|
Usage:
  x clean [--dry-run]

Remove the resolved XCACHE directory (X_CACHE, else <XROOT>/.xcache).  Prints
`removed <path>` on success or `nothing to clean` when it does not exist.

For safety only the resolved cache directory is removed (symlinks are not
followed); paths that are empty, `.`, `/` (or a drive root), the repository
root, the standard library root, the current directory, or any ancestor of
those are refused with exit status 2.

Options:
  -n, --dry-run   Print what would be removed without deleting anything
  -h, --help      Show this help

Exit status: 0 when cleaned or nothing to clean, 1 on removal failure,
2 for usage errors or unsafe paths.
|}

let init_help = {|
Usage:
  x init [dir] [--force]

Scaffold a minimal X project by creating main.x (a hello program) and
x.mod (`module <dirname>` with `x 0.1.0`).  The target directory defaults
to the current directory and is created if needed.  A non-empty directory
is refused unless --force is given; existing files other than main.x and
x.mod are left untouched (--force overwrites main.x and x.mod).  Prints one
`created <path>` line for each written file.

Options:
  --force     Allow writing main.x and x.mod into a non-empty directory
  -h, --help  Show this help

Exit status: 0 on success, 2 on errors.
|}

let new_help = {|
Usage:
  x new <dir> [--force]

Create a new directory containing main.x (a hello program) and x.mod
(`module <dirname>` with `x 0.1.0`).  Requires a directory argument; the
directory may not exist yet or must be empty.  A non-empty directory is
refused unless --force is given; existing files other than main.x and x.mod
are left untouched (--force overwrites main.x and x.mod).  Prints one
`created <path>` line for each written file.

Options:
  --force     Allow writing main.x and x.mod into a non-empty directory
  -h, --help  Show this help

Exit status: 0 on success, 2 on errors.
|}

let vet_help = {|
Usage:
  x vet [-C <dir>] <file.x>... [--json]

Run conservative static checks over the parsed AST and print warnings to
stderr as `file:line:col: warning: message`.  Parse errors use the normal
error format.  Vet only parses files; imports and types are not checked.
Each input may be a .x file or a package pattern (`.`, `./dir`, `./dir/...`,
`dir/...`, `./...`, `...`) expanded like `x check`; patterns with no
matching .x files exit 2.

Rules:
  * mixed `<<`/`>>` with `+`/`-` without parentheses;
  * mixed bitwise `&`/`^`/`|` with shifts `<<`/`>>` without parentheses;
  * mixed comparison with bitwise `&`/`^`/`|` without parentheses;
  * mixed `and`/`or` without parentheses;
  * nested comparison expressions such as `a < (b < c)`;
  * statements after `return`, `throw`, `break`, or `continue` in a block.
Parenthesized subexpressions are detected from source positions.

Options:
  -C <dir>              Change to <dir> before resolving input files and
                        package patterns; must be the first command option
                        (global -v/-q/--color may precede it);
                        missing/non-directory exits 2
  --json, --message-format=json
                        Print diagnostics as JSON on stdout
  -h, --help            Show this help

Exit status: 0 when clean, 1 when any warning or error is reported, 2 for
usage or missing-file errors.  JSON output is {"ok":...,"diagnostics":[...]}
with severity "warning" or "error".
|}

let doc_help = {|
Usage:
  x doc <file.x> [-o out.md] [--all]

Generate Markdown API documentation from an X source file (parse only; no
imports, type checking, or lowering).  Prints `# module <name>`, a summary
count line, and one section per top-level exported declaration with its
signature in an `x` code block.  Doc text is taken from contiguous `///` or
`//` comment lines immediately above the declaration; a blank line or any
other source line ends the block.  With an explicit `export` list in the
module, only exported declarations are documented unless --all is given
(legacy modules without `export` are all public).  With `-o`, the document is
written to <out.md> instead of stdout.

Options:
  -o <path>   Write Markdown to <path> instead of stdout
  --all       Include non-exported declarations
  -h, --help  Show this help

Exit status: 0 on success, 1 on parse errors (normal error format),
2 for usage or missing-file errors.
|}

let fmt_help = {|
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
|}

let mod_help = {|
Usage:
  x mod <subcommand> [options]

Manage the module manifest x.mod in the current directory.  x.mod is
line-oriented text with `module <path>`, an optional `x <version>`
compatibility line, and `require <module-path>` lines.

Subcommands:
  init [path]   Create x.mod with `module <path>` and `x 0.1.0`; without
                path the module path is derived from the directory name
  tidy          Validate requires and run the frontend check over every
                non-test .x file in the current module.  X has no network
                or package registry: tidy never edits x.mod or downloads
                anything.

Options:
  -h, --help    Show this help

Run `x mod <subcommand> --help` for subcommand details.
|}

let mod_init_help = {|
Usage:
  x mod init [path]

Create x.mod in the current directory containing `module <path>` and
`x 0.1.0`.  When path is omitted it is derived from the current directory
basename (invalid characters are replaced with `_`, an empty name becomes
`module`).  The path is validated with the x.mod rules: non-empty, only
letters, digits, `_ - . /`, no leading or trailing `/`, no `//`, and no
`.` or `..` segments.  Prints `created x.mod (module <path>)`.

Options:
  -h, --help    Show this help

Exit status: 0 on success, 2 on errors (including when x.mod already
exists).
|}

let mod_tidy_help = {|
Usage:
  x mod tidy

Validate x.mod in the current directory and run the frontend check (parse,
stdlib imports, interface check, lower to XIR) over every non-test .x file
under the current module root; directories starting with `.` or `_` are
skipped.

Every `require <module-path>` must resolve either to a module path declared
by a workspace module (each x.work `use` directory's x.mod, searching
upward from the current directory) or to a standard library module whose
file basename matches the last segment of the requirement.  X has no
network or package registry: tidy never modifies x.mod and never downloads
anything.

On success prints `tidy ok (<N> packages, <M> files)`.
Exit status: 0 when tidy, 1 on unresolved requires or frontend errors,
2 when x.mod is missing or malformed, or for usage errors.
|}

let work_help = {|
Usage:
  x work <subcommand> [options]

Manage the workspace manifest x.work in the current directory.  x.work is
line-oriented text with `use <dir>` directives.

Subcommands:
  init [dirs...]  Create x.work (fails if it already exists).  With no dirs,
                  adds `use .` when x.mod exists here, else writes an empty
                  workspace.  Each dir must contain x.mod.
  use [dirs...]   Add dirs to x.work, creating it when missing.  Each dir
                  must contain x.mod.  With no dirs, print the existing
                  `use <dir>` lines.

Options:
  -h, --help      Show this help

Run `x work <subcommand> --help` for subcommand details.
|}

let work_init_help = {|
Usage:
  x work init [dirs...]

Create x.work in the current directory.  Fails with exit status 2 when
x.work already exists.

With no directory arguments: if x.mod exists in the current directory the
workspace contains `use .`; otherwise an empty x.work (header comment only)
is created.

Each directory argument must be a directory containing x.mod.  Paths are
stored as given with `/` separators (a trailing `/` is stripped, `.` stays
`.`); whitespace in paths is rejected because x.work is single-token per
line.  All arguments are validated before anything is written.  The file is
written canonically: header comment, then one `use <dir>` line per entry in
argument order with duplicates removed, LF line endings.  Prints
`created x.work`.

Options:
  -h, --help    Show this help

Exit status: 0 on success, 2 on errors.
|}

let work_use_help = {|
Usage:
  x work use [dirs...]

Add workspace module directories to x.work in the current directory,
creating x.work when it does not exist.  Each dir must be a directory
containing x.mod and must not contain whitespace; all arguments are
validated before anything is written.

Existing `use` lines are kept in order.  A dir that resolves to a directory
already listed (including equivalent `./` spellings) is not added again.
The file is rewritten in canonical form: header comment, then one
`use <dir>` line per entry, LF line endings.

For each newly added dir prints `use <dir>`; for each already-listed dir
prints `already used <dir>`.  With no arguments, creates an empty x.work if
missing and prints the existing `use <dir>` lines (nothing else).

Options:
  -h, --help    Show this help

Exit status: 0 on success, 2 on errors.
|}

let diffopt_help = {|
Usage:
  x diff-opt <file.x> [options] [-- args...]

Compile the program twice through the C backend, once with -O0 and once
with -O3, then run both executables with the same arguments in isolated
directories.  Exit code, raw stdout bytes and raw stderr bytes must match;
otherwise the differences are reported and the command exits 1

Options:
  --cc <command>          C compiler command (default: X_CC, else "zig cc"/cc)
  --cflags <flags>        Extra C compiler flags (default: X_CFLAGS)
  -I <dir>                Add <dir> to the X module import search path
  --json                  Print a machine-readable comparison object
  -h, --help              Show this help

Everything after `--` is passed to both compiled programs.  A frontend or
build failure exits 1 (usage errors exit 2).
|}

let version_help = {|
Usage:
  x version [--short]

Print the compiler version.

Options:
  --short                 Print only the version number (e.g. 0.1.0)
  -h, --help              Show this help
|}

let help_help = {|
Usage:
  x help [command]

Show general help, or help for one command.

Commands:
  build, run, bench, profile, diff-opt, xir, check, env, test, list, clean,
  init, new, vet, doc, fmt, mod, work, cc, ar, nm, objdump, strip, go, zig,
  cargo, rustc, rustfmt, clippy, rustdoc, version, help
|}

let command_help = function
  | "build" -> Some build_help
  | "run" -> Some run_help
  | "bench" -> Some bench_help
  | "profile" -> Some profile_help
  | "diff-opt" -> Some diffopt_help
  | "xir" -> Some xir_help
  | "check" -> Some check_help
  | "env" -> Some env_help
  | "test" -> Some test_help
  | "list" -> Some list_help
  | "clean" -> Some clean_help
  | "init" -> Some init_help
  | "new" -> Some new_help
  | "vet" -> Some vet_help
  | "doc" -> Some doc_help
  | "fmt" -> Some fmt_help
  | "mod" -> Some mod_help
  | "work" -> Some work_help
  | "cc" -> Some Xcli_toolchain_help.cc_help
  | "ar" -> Some Xcli_toolchain_help.ar_help
  | "nm" -> Some Xcli_toolchain_help.nm_help
  | "objdump" -> Some Xcli_toolchain_help.objdump_help
  | "strip" -> Some Xcli_toolchain_help.strip_help
  | "go" -> Some Xcli_toolchain_help.go_help
  | "zig" -> Some Xcli_toolchain_help.zig_help
  | "cargo" -> Some Xcli_toolchain_help.cargo_help
  | "rustc" -> Some Xcli_toolchain_help.rustc_help
  | "rustfmt" -> Some Xcli_toolchain_help.rustfmt_help
  | "clippy" -> Some Xcli_toolchain_help.clippy_help
  | "rustdoc" -> Some Xcli_toolchain_help.rustdoc_help
  | "version" -> Some version_help
  | "help" -> Some help_help
  | _ -> None

let for_command cmd =
  match command_help cmd with Some text -> text | None -> usage
