(* Help texts for the C/Go/Zig/Rust toolchain drivers (x cc/ar/nm/objdump/
   strip, x go, x zig, x cargo/rustc/rustfmt/clippy/rustdoc).  Kept in a
   leaf module so xcli_help and the toolchain drivers can both reference
   them without a dependency cycle. *)

let cc_help = {|
Usage:
  x cc [options] <file...>

C compiler driver.  Pure-X internal C frontend (documented C subset -> XIR ->
native x86-64); common development flags are validated and normalized.  No
host C compiler is invoked.

Options:
  -c                      Compile and assemble, but do not link
  -S                      Compile only; output assembly (.s)
  -E                      Preprocess only; output preprocessed source
  -o <file>               Place the output into <file>
  -O0, -O1, -O2, -O3, -Os, -Oz
                          Optimization level
  -g                      Generate debug information
  -I <dir>                Add <dir> to the include search path (also -I<dir>)
  -D <macro>[=<value>]    Define a preprocessor macro (also -D<macro>)
  -U <macro>              Undefine a preprocessor macro (also -U<macro>)
  -L <dir>                Add <dir> to the library search path (also -L<dir>)
  -l <lib>                Link against library <lib> (also -l<lib>)
  -Wall, -Wextra, -Werror Enable warnings / treat warnings as errors
  -std=<standard>         Language standard (e.g. c23, c17, gnu17)
  --target <triple>       Target triple (also --target=<triple>)
  -x <language>           Treat input files as <language> (c, assembler, ...)
  -pthread, -static, -shared, -fPIC, -fPIE, -pie, -nostdlib, -rdynamic
                          Common driver flags accepted for compatibility
  --cc <command>          Accepted for compatibility (ignored by the pure-X engine)
  -n, --dry-run           Print the command line without executing it
  -v, --verbose           Print the command line before executing it
  --json                  Print {"ok":true,"command":"...","exit_code":N}
  --version               Print the pure-X C frontend version
  -h, --help              Show this help

Environment:
  X_CC      accepted for compatibility (ignored by the pure-X engine)
  X_CFLAGS  extra flags appended to every x cc invocation
|}

let ar_help = {|
Usage:
  x ar [options] <operation> <archive> [members...]

Create, inspect and extract static libraries (ar archives, GNU format with
symbol index).  Implemented natively: no external ar/ranlib is invoked.

Operations (first non-option argument, optionally with modifiers):
  rcs, rc, r        Create/replace members (with s: write symbol index)
  t                 List member names
  x                 Extract members into the current directory (or -o <dir>)
  p                 Print member contents to stdout
  d                 Delete members
  s                 Rebuild the symbol index (ranlib)
  q                 Append members (quick)
  V, --version      Print version
  -h, --help        Show this help

Options:
  -o <dir>          Extraction directory for `x`
  --json            Machine-readable output (t/x/s)
  -v, --verbose     Verbose output
  --thin            Rejected: thin archives are not supported
  --deterministic   Deterministic archive (zero timestamps/owners; default)
|}

let nm_help = {|
Usage:
  x nm [options] <file...>

List the symbols of COFF (x86_64) and ELF64 object files, static archives
and executables.  Implemented natively in X (no external nm).

Options:
  -a, --debug-syms       Include debugger-only symbols
  -g, --extern-only      Display only external (global) symbols
  -u, --undefined-only   Display only undefined symbols
  --defined-only         Display only defined symbols
  -n, --numeric-sort     Sort symbols numerically by address
  -p, --no-sort          Do not sort symbols
  -S, --print-size       Print symbol sizes (ELF)
  --size-sort            Sort by symbol size
  -C, --demangle         Demangle C++ symbol names
  -D, --dynamic          Display dynamic symbols (ELF .dynsym)
  -j, --just-symbols     Print just the symbol names
  -A, -o, --print-file-name
                         Prepend the file name to each symbol
  --quiet                Suppress the file header line
  --json                 Machine-readable output
  -h, --help             Show this help
  -V, --version          Print version
|}

let objdump_help = {|
Usage:
  x objdump [options] <file...>

Display information about COFF (x86_64) and ELF64 object files, archives
and executables.  Implemented natively in X (no external objdump).

Options:
  -h, --section-headers, --headers   Display section headers
  -t, --syms, --symbols              Display the symbol table
  -d, --disassemble                  Disassemble executable sections
  -D, --disassemble-all              Disassemble all sections
  -f, --file-headers                 Display the file header summary
  -x, --all-headers                  Display all headers (f, h, t)
  -j, --section=<name>               Restrict -d/-t to section <name>
  --json                             Machine-readable output
  -h, --help                         Show this help (use -h with a file)
  -V, --version                      Print version

Note: `-h` alone prints this help; `-h <file>` prints section headers.
|}

let strip_help = {|
Usage:
  x strip [options] <file...>

Remove debug sections from COFF (x86_64) and ELF64 object files.  Implemented
natively in X (no external strip).  Without -o the input file is rewritten
in place.

Options:
  -g, -S, --strip-debug     Remove debug sections only (default)
  -s, --strip-all           Remove all symbols and debug sections
  -o <file>                 Write the result to <file> (single input only)
  --keep-section=<name>     Keep a section even if it looks like debug info
  --json                    Machine-readable output
  -h, --help                Show this help
  -V, --version             Print version
|}

let go_help = {|
Usage:
  x go <command> [arguments]

Go toolchain driver.  All commands (build/run/test/fmt/vet/doc/env/version/
list/clean/mod/work/tool/fix/generate) are implemented by the pure-X internal
Go engine; no host go process is invoked.

Commands:
  build       Compile packages and dependencies
  run         Compile and run a Go program
  test        Test packages
  fmt         Reformat package source files (gofmt)
  vet         Report likely mistakes in packages
  doc         Show documentation for a package or symbol
  env         Print Go environment information
  version     Print Go version
  mod         Module maintenance (init, tidy, verify, graph, download)
  list        List packages or modules
  clean       Remove object files and cached files
  tool        Run specified go tool
  fix         Update packages to use new APIs
  generate    Generate Go files by processing source
  work        Workspace maintenance (init, use, sync, edit)
  help        Show help for a command

Run `x go help <command>` or `x go <command> --help` for details.
|}

let zig_help = {|
Usage:
  x zig <command> [options]

Zig toolchain driver.  All commands (build/build-exe/build-lib/build-obj/
test/test-obj/run/fmt/init/targets/env/zen/cc/ar/objdump/objcopy/ranlib/
ast-check/translate-c/version) are implemented by the pure-X internal Zig
engine; no host zig process is invoked.

Commands:
  build        Build project from build.zig
  build-exe    Create executable from source or object files
  build-lib    Create library from source or object files
  build-obj    Create object from source or object files
  test         Perform build steps and run unit tests
  test-obj     Create test object from source or object files
  run          Create executable and run it
  fmt          Reformat Zig source files
  init         Initialize a Zig project (build.zig, build.zig.zon, src/)
  targets      List supported targets and CPUs
  env          Print Zig environment information
  zen          Print a random Zig zen line
  cc           C compiler driver (pure-X C compiler driver)
  ar           Archive tool (pure-X archive tool)
  objdump      Object inspector (pure-X object inspector)
  objcopy      Object copy/transform tool (pure-X object copy tool)
  ranlib       Archive index tool (pure-X archive index tool)
  ast-check    Parse and validate Zig source syntax
  translate-c  Convert C code to Zig code
  version      Print the Zig version
  help         Show help for a command

Run `x zig help <command>` or `x zig <command> --help` for details.
|}

let cargo_help = {|
Usage:
  x cargo <command> [options]

Rust toolchain driver.  All commands are implemented by the pure-X internal
Rust engine; no host cargo/rustc/rustfmt/clippy/rustdoc process is invoked.

Commands:
  new          Create a new Cargo package (native)
  init         Create a new Cargo package in an existing directory (native)
  build        Compile the current package
  check        Analyze the current package and report errors without building
  run          Run a binary or example of the local package
  test         Execute unit and integration tests
  bench        Execute benchmarks
  doc          Build this package's documentation
  clean        Remove the target directory (native)
  fmt          Format Rust source files (cargo fmt)
  clippy       Run the Clippy linter (alias: lint)
  tree         Display a tree visualization of dependencies (native)
  metadata     Output the resolved package metadata as JSON (native)
  pkg          Local manifest and lockfile workflow (add, remove, update,
               search, publish)
  version      Print the Cargo version
  help         Show help for a command

Global options:
  --manifest-path <path>   Path to Cargo.toml (also --manifest-path=<path>)
  --release                Build artifacts in release mode
  --profile <name>         Build with the given profile
  --target <triple>        Build for the target triple
  --features <list>        Space or comma separated list of features
  --all-features           Activate all available features
  --no-default-features    Do not activate the `default` feature
  --message-format <fmt>   Output format: human or json (also =json)
  --json                   Machine-readable output for native commands
  -q, --quiet              Do not print cargo log messages
  -v, --verbose            Use verbose output
  --offline, --locked, --frozen
                           Network/lockfile policy flags
  -j, --jobs <n>           Number of parallel jobs
  -h, --help               Show help
  -V, --version            Print version
|}

let rustc_help = {|
Usage:
  x rustc [options] <file.rs>

Rust compiler driver.  Validates common options and compiles through the
pure-X internal Rust engine (no host `rustc`).

Options:
  -o <file>                Write output to <file>
  --edition <year>         Rust edition (2015, 2018, 2021, 2024)
  --crate-type <kind>      bin, lib, rlib, dylib, cdylib, staticlib, proc-macro
  --crate-name <name>      Crate name
  -O                       Optimize (opt-level=2)
  -g                       Include debug info
  --emit <kinds>           Output kinds: link, dep-info, metadata, mir, llvm-ir, asm
  -C <flag>                Codegen option (e.g. -C opt-level=3, -C target-cpu=native)
  --target <triple>        Target triple
  -L <dir>                 Add a library search path
  --extern <name>=<path>   Link against an external crate
  --cfg <spec>             Configure the compilation environment
  --test                   Build a test harness
  -A/-W/-D/-F <lint>       Adjust lint levels
  --json                   Print {"ok":true,"command":"...","exit_code":N}
  -V, --version            Print the rustc version
  -h, --help               Show this help
|}

let rustfmt_help = {|
Usage:
  x rustfmt [options] [file.rs ...]

Format Rust source files with rustfmt.  Implemented by the pure-X internal
Rust engine.  With no files, reads stdin.

Options:
  --check                  Run in check mode (exit 1 if formatting differs)
  --edition <year>         Rust edition (2015, 2018, 2021, 2024)
  --config <key=value>     Configure a rustfmt option
  --emit <mode>            files, stdout, checkstyle
  --backup                 Backup original files
  --version                Print the rustfmt version
  -h, --help               Show this help
|}

let clippy_help = {|
Usage:
  x clippy [options] [-- args...]

Run the Clippy linter on the current Cargo package.  Equivalent to
`x cargo clippy` (implemented by the pure-X internal Rust engine).

Options:
  --fix                    Automatically apply lint suggestions
  -- -W <lint>             Pass lint flags to the linter after `--`
  --all-targets            Lint all targets
  --all-features           Activate all features
  --manifest-path <path>   Path to Cargo.toml
  --message-format <fmt>   human or json
  -h, --help               Show this help
|}

let rustdoc_help = {|
Usage:
  x rustdoc [options] <file.rs>

Generate documentation for a Rust crate.  Implemented by the pure-X internal
Rust engine (no host `rustdoc`).

Options:
  -o <dir>                 Write output to <dir>
  --crate-name <name>      Crate name
  --edition <year>         Rust edition
  --document-private-items Document private items
  --test                   Run documentation tests
  --json                   Print {"ok":true,"command":"...","exit_code":N}
  -V, --version            Print the rustdoc version
  -h, --help               Show this help
|}

let go_cmd_help = function
  | "build" -> {|
Usage:
  x go build [-o output] [-n] [-x] [-v] [-a] [-trimpath] [-race] [-tags list]
             [-ldflags flags] [-gcflags flags] [-mod mode] [-C dir] [packages]

Compile the packages named by the import paths, along with their
dependencies, but do not install the results.  With -o, write the resulting
executable or object to the named output.  Implemented by the pure-X internal engine.
|}
  | "run" -> {|
Usage:
  x go run [build flags] [-exec xprog] package [arguments...]

Compile and run the named main package.  Arguments after the package are
passed to the program.  Implemented by the pure-X internal engine.
|}
  | "test" -> {|
Usage:
  x go test [build/test flags] [packages] [build/test flags & test binary flags]

Test packages.  Common flags: -run regexp, -bench regexp, -count n,
-timeout d, -v, -json, -short, -race, -cover, -list regexp, -failfast.
Implemented by the pure-X internal engine.
|}
  | "fmt" -> {|
Usage:
  x go fmt [-n] [-x] [packages]

Run gofmt on the packages' source files.  Implemented by the pure-X internal engine.
|}
  | "vet" -> {|
Usage:
  x go vet [-json] [-C dir] [packages]

Report likely mistakes in packages.  Implemented by the pure-X internal engine.
|}
  | "doc" -> {|
Usage:
  x go doc [-all] [-short] [-src] [package][.symbol]

Show documentation for a package or symbol.  Implemented by the pure-X internal engine.
|}
  | "env" -> {|
Usage:
  x go env [-json] [-u name] [-w name=value] [name ...]

Print Go environment information.  With no arguments prints all settings as
NAME=value lines; -json prints a JSON object; -w writes a setting; -u
unsets a setting.  Implemented by the pure-X internal engine.
|}
  | "version" -> {|
Usage:
  x go version [-m] [-json] [file ...]

Print Go version, and the version of any Go binaries named by the arguments.
Implemented by the pure-X internal engine.
|}
  | "mod" -> {|
Usage:
  x go mod <command> [arguments]

Module maintenance.  Commands:
  init [module-path]   Initialize a new go.mod in the current directory (native)
  tidy                 Add missing and remove unused modules (native check)
  verify               Verify dependencies have expected content (native)
  graph                Print the module requirement graph (native)
  download [modules]   Download modules to the local cache (pure-X)
  edit                 Edit go.mod from tools or scripts (pure-X)
  vendor               Make vendored copy of dependencies (pure-X)
  why                  Explain why packages or modules are needed (pure-X)
|}
  | "mod init" -> {|
Usage:
  x go mod init [module-path]

Initialize a new go.mod in the current directory.  The module path defaults
to the directory name when omitted.  Implemented natively in X.
|}
  | "mod tidy" -> {|
Usage:
  x go mod tidy [-v]

Validate go.mod and scan the package's .go files for imports.  Reports
imports that are not satisfied by the standard library or by a required
module (structured JSON with --json).  Implemented natively in X.
|}
  | "mod verify" -> {|
Usage:
  x go mod verify

Verify that the go.sum entries are well-formed and that every required
module has a checksum entry.  Implemented natively in X.
|}
  | "mod graph" -> {|
Usage:
  x go mod graph [--json]

Print the module requirement graph (one `module requirement` edge per line).
Implemented natively in X.
|}
  | "list" -> {|
Usage:
  x go list [-json] [-m] [-deps] [-f format] [packages]

List packages or modules.  Implemented by the pure-X internal engine.
|}
  | "clean" -> {|
Usage:
  x go clean [-n] [-x] [-cache] [-testcache] [-i] [-r] [-modcache]

Remove object files and cached files.  Implemented natively in X: removes
the Go build cache (GOCACHE) and test cache with dry-run support (-n) and
safety checks.
|}
  | "tool" -> {|
Usage:
  x go tool [-n] <name> [args...]

Run the named Go tool.  Implemented by the pure-X internal engine.
|}
  | "fix" -> {|
Usage:
  x go fix [-n] [-diff] [packages]

Update packages to use new APIs.  Implemented by the pure-X internal engine.
|}
  | "generate" -> {|
Usage:
  x go generate [-run regexp] [-skip regexp] [-n] [-x] [-v] [packages]

Generate Go files by processing source.  Implemented by the pure-X internal engine.
|}
  | "work" -> {|
Usage:
  x go work <command> [arguments]

Workspace maintenance.  Commands:
  init [dirs...]   Initialize a new go.work in the current directory (native)
  use [dirs...]    Add modules to the workspace (native)
  edit             Edit go.work from tools or scripts (pure-X)
  sync             Sync workspace build list to modules (pure-X)
  vendor           Make vendored copy of dependencies (pure-X)
|}
  | "work init" -> {|
Usage:
  x go work init [dirs...]

Initialize a new go.work file in the current directory listing the given
module directories (each must contain a go.mod).  Implemented natively in X.
|}
  | "work use" -> {|
Usage:
  x go work use [dirs...]

Add module directories to the go.work file (creating it if needed).
Implemented natively in X.
|}
  | _ -> go_help


let zig_cmd_help = function
  | "build" -> {|
Usage:
  x zig build [steps] [options]

Build project from build.zig.  Options: -Dname[=value] (user options),
--prefix <dir>, --summary <mode>, --verbose, --release=fast|safe|small|tiny,
--debug, --cache-dir <dir>, --global-cache-dir <dir>, -j <n>.  Implemented by the pure-X internal engine; requires build.zig in the current directory.
|}
  | "build-exe" -> {|
Usage:
  x zig build-exe [options] <source...>

Create an executable from Zig source files.  Common options: -o <path>,
--name <name>, -O Debug|ReleaseSafe|ReleaseFast|ReleaseSmall, -target <t>,
--emit-llvm-ir, -femit-bin[=path], -lc, -l<lib>, -L <dir>, -I <dir>,
--main-mod-path <dir>, -M<name>=<path>.  Implemented by the pure-X internal engine.
|}
  | "build-lib" -> {|
Usage:
  x zig build-lib [options] <source...>

Create a library from Zig source files.  Common options: -o <path>,
--name <name>, -O <mode>, -target <t>, -dynamic, -static, --emit-llvm-ir,
-lc, -l<lib>, -L <dir>, -I <dir>.  Implemented by the pure-X internal engine.
|}
  | "build-obj" -> {|
Usage:
  x zig build-obj [options] <source...>

Create an object file from Zig source files.  Common options: -o <path>,
--name <name>, -O <mode>, -target <t>, -femit-asm, -femit-llvm-ir,
-femit-llvm-bc.  Implemented by the pure-X internal engine.
|}
  | "test" -> {|
Usage:
  x zig test [options] <source...>

Perform build steps and run unit tests.  Common options: --test-filter <s>,
--test-no-exec, -O <mode>, -target <t>, --test-cmd <cmd>, -lc.  Implemented by the pure-X internal engine.
|}
  | "test-obj" -> {|
Usage:
  x zig test-obj [options] <source...>

Build a test object file from Zig source files without linking.  Common
options: -o <path>, --name <name>, -O <mode>, -target <t>, -femit-bin[=path].
Implemented by the pure-X internal engine.
|}
  | "run" -> {|
Usage:
  x zig run [options] <source...> [-- args...]

Create an executable and run it.  Arguments after `--` are passed to the
program.  Implemented by the pure-X internal engine.
|}
  | "fmt" -> {|
Usage:
  x zig fmt [options] <file...>

Reformat Zig source files.  Options: --check, --stdin, --ast-check,
--exclude <path>, --color <mode>.  Implemented by the pure-X internal engine.
|}
  | "init" -> {|
Usage:
  x zig init [options]

Initialize a Zig project in the current directory: creates build.zig,
build.zig.zon and src/main.zig.  Implemented natively in X.  Options:
  --name <name>   Project name (default: directory name)
  -h, --help      Show this help
|}
  | "targets" -> {|
Usage:
  x zig targets [--json]

List supported targets (architectures, operating systems, ABIs) and CPU
features.  Implemented natively in X; --json prints a JSON object.
|}
  | "env" -> {|
Usage:
  x zig env

Print Zig environment information (zig_exe, lib_dir, std_dir, version,
target, global_cache_dir).  Implemented natively in X.
|}
  | "zen" -> {|
Usage:
  x zig zen

Print a random Zig zen line.  Implemented natively in X.
|}
  | "cc" -> {|
Usage:
  x zig cc [options] <file...>

C compiler driver (pure-X C compiler driver).  See `x cc --help` for the common
C driver flags supported by `x cc`.
|}
  | "ar" -> {|
Usage:
  x zig ar [options] <operation> <archive> [members...]

Archive tool.  Implemented by the pure-X internal object/archive engine
(equivalent to `x ar`).
|}
  | "objdump" -> {|
Usage:
  x zig objdump [options] <file...>

Object inspector.  Implemented by the pure-X internal object inspector
(equivalent to `x objdump`).
|}
  | "objcopy" -> {|
Usage:
  x zig objcopy [options] <in> <out>

Object copy/transform tool.  Implemented by the pure-X internal object engine.
|}
  | "ranlib" -> {|
Usage:
  x zig ranlib [options] <archive...>

Archive index tool.  Implemented by the pure-X internal archive engine
(equivalent to `x ar s`).
|}
  | "ast-check" -> {|
Usage:
  x zig ast-check [options] <file.zig>

Parse and validate Zig source syntax.  Implemented by the pure-X internal engine.
|}
  | "translate-c" -> {|
Usage:
  x zig translate-c [options] <file.c>

Convert C code to Zig code.  Implemented by the pure-X internal engine.
|}
  | "version" -> {|
Usage:
  x zig version

Print the Zig version (the X toolchain's recorded baseline).
|}
  | _ -> zig_help


let cargo_cmd_help = function
  | "new" -> {|
Usage:
  x cargo new [options] <path>

Create a new Cargo package at <path> (directory is created).  Implemented
natively in X: writes Cargo.toml, src/main.rs (or src/lib.rs with --lib),
.gitignore and .git/HEAD when --vcs git (default).

Options:
  --name <name>     Package name (default: directory name)
  --lib             Create a library package (src/lib.rs)
  --bin             Create a binary package (src/main.rs; default)
  --vcs <none|git>  Version control to initialize (default: git)
  --edition <year>  Rust edition (default: 2024)
  --json            Machine-readable output
  -h, --help        Show this help
|}
  | "init" -> {|
Usage:
  x cargo init [options] [path]

Create a new Cargo package in an existing directory (default: current
directory).  Implemented natively in X.  Options are the same as `cargo new`.
|}
  | "build" -> {|
Usage:
  x cargo build [options]

Compile the current package.  Options: --release, --profile <name>,
--target <triple>, --features <list>, --all-features, --no-default-features,
--manifest-path <path>, --message-format=json, -j <n>, --offline, --locked,
--frozen, -q, -v.  Implemented by the pure-X internal engine.
|}
  | "check" -> {|
Usage:
  x cargo check [options]

Analyze the current package and report errors without producing binaries.
Accepts the same options as `cargo build`.  Implemented by the pure-X internal engine.
|}
  | "run" -> {|
Usage:
  x cargo run [options] [-- args...]

Run a binary of the local package.  Arguments after `--` are passed to the
program.  Implemented by the pure-X internal engine.
|}
  | "test" -> {|
Usage:
  x cargo test [options] [-- args...]

Execute unit and integration tests.  Implemented by the pure-X internal engine.
|}
  | "bench" -> {|
Usage:
  x cargo bench [options] [-- args...]

Execute benchmarks.  Implemented by the pure-X internal engine.
|}
  | "doc" -> {|
Usage:
  x cargo doc [options]

Build this package's documentation.  Implemented by the pure-X internal engine.
|}
  | "clean" -> {|
Usage:
  x cargo clean [options]

Remove the target directory.  Implemented natively in X.

Options:
  --target-dir <dir>       Directory for all generated artifacts (default: target)
  --manifest-path <path>   Path to Cargo.toml
  --release                Remove release artifacts only
  --profile <name>         Remove artifacts for the given profile
  --doc                    Remove only documentation artifacts
  --dry-run                Print what would be removed without deleting
  --json                   Machine-readable output
  -h, --help               Show this help
|}
  | "fmt" -> {|
Usage:
  x cargo fmt [options] [-- args...]

Format Rust source files using the pure-X Rust formatter.  Options: --check,
--all, --manifest-path <path>, --message-format <fmt>.
|}
  | "clippy" -> {|
Usage:
  x cargo clippy [options] [-- args...]

Run the Clippy linter on the current package.  Implemented by the pure-X
internal Rust engine.  `x clippy` is an alias for `x cargo clippy`.
|}
  | "tree" -> {|
Usage:
  x cargo tree [options]

Display a tree visualization of the package's dependencies.  Implemented
natively in X from Cargo.toml and Cargo.lock.

Options:
  --depth <n>              Maximum display depth (default: unlimited)
  --manifest-path <path>   Path to Cargo.toml
  --no-deps                Do not show dependencies (root only)
  --json                   Machine-readable output
  -h, --help               Show this help
|}
  | "metadata" -> {|
Usage:
  x cargo metadata [options]

Output the package metadata as JSON.  Implemented natively in X from
Cargo.toml and Cargo.lock.

Options:
  --format-version <n>     Metadata format version (1 supported)
  --no-deps                Do not include dependency packages
  --manifest-path <path>   Path to Cargo.toml
  -h, --help               Show this help
|}
  | "pkg" -> {|
Usage:
  x cargo pkg <subcommand> [options]

Local manifest and lockfile workflow (no network):

  add <name>[@<version>]   Add a dependency to Cargo.toml and Cargo.lock
  remove <name>            Remove a dependency from Cargo.toml and Cargo.lock
  update [name]            Refresh Cargo.lock versions from Cargo.toml
  search <query>           Search local manifest and lockfile entries
  publish [--dry-run]      Validate and package the crate into target/package

Run `x cargo pkg <subcommand> --help` for details.
|}
  | "pkg add" -> {|
Usage:
  x cargo pkg add <name>[@<version>] [options]

Add a dependency to Cargo.toml and record it in Cargo.lock.

Options:
  --dev                    Add to [dev-dependencies]
  --build                  Add to [build-dependencies]
  --features <a,b>         Enable features (stored as features = [...])
  --path <dir>             Local path dependency
  --git <url>              Git dependency
  --manifest-path <path>   Path to Cargo.toml
  --json                   Machine-readable output
  -h, --help               Show this help
|}
  | "pkg remove" -> {|
Usage:
  x cargo pkg remove <name> [options]

Remove a dependency from Cargo.toml and Cargo.lock.
Options: --manifest-path <path>, --json, -h/--help.
|}
  | "pkg update" -> {|
Usage:
  x cargo pkg update [name] [options]

Refresh Cargo.lock package versions from Cargo.toml requirements (or update
one named package).  Options: --manifest-path <path>, --json, -h/--help.
|}
  | "pkg search" -> {|
Usage:
  x cargo pkg search <query> [options]

Search local Cargo.toml and Cargo.lock entries for packages matching <query>.
Options: --manifest-path <path>, --json, -h/--help.
|}
  | "pkg publish" -> {|
Usage:
  x cargo pkg publish [options]

Validate Cargo.toml (name, version, description, license) and build a
deterministic local package archive target/package/<name>-<version>.crate
(ustar) with a .sha256 file.  No network is used.

Options:
  --dry-run                Validate only; do not write the archive
  --manifest-path <path>   Path to Cargo.toml
  --json                   Machine-readable output
  -h, --help               Show this help
|}
  | "version" -> {|
Usage:
  x cargo version

Print the Cargo version (the X pure-X toolchain baseline).
|}
  | _ -> cargo_help

