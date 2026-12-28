// X stage1 self-hosting compiler: pure-X Rust toolchain driver
// (module stage1_toolchain_rust)
//
// Pure-X mirror of compiler/lib/xcli_toolchain_rust.ml:
//   x cargo new|init|clean|tree|metadata|pkg add|remove|update|search|publish
//           (native manifest + lockfile workflow)
//   x cargo build|check|run|test|bench|doc|fmt|clippy|version (host cargo)
//   x rustc / x rustfmt / x clippy / x rustdoc (host tools)
// Host tools are found on PATH or via X_CARGO / X_RUSTC / X_RUSTFMT /
// X_CLIPPY / X_RUSTDOC.

module stage1_toolchain_rust

import bytes
import filesystem
import os
import path
import sha256
import sort
import strings
import stage1_toolchain_util

function stage1_toolchain_rust_cargo_help() -> string {
    return `
Usage:
  x cargo <command> [options]

Rust toolchain driver.  Project-state commands (new, init, clean, tree,
metadata, pkg add/remove/update/search/publish) are implemented natively in
X; build/check/run/test/bench/doc/fmt/clippy forward to the host Cargo.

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
  --no-default-features    Do not activate the default feature
  --message-format <fmt>   Output format: human or json (also =json)
  --json                   Machine-readable output for native commands
  -q, --quiet              Do not print cargo log messages
  -v, --verbose            Use verbose output
  --offline, --locked, --frozen
                           Network/lockfile policy flags
  -j, --jobs <n>           Number of parallel jobs
  -h, --help               Show help
  -V, --version            Print version
`
}

function stage1_toolchain_rust_cargo_cmd_help(sub: string) -> string {
    if sub == "new" then {
        return `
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
`
    }
    if sub == "init" then {
        return `
Usage:
  x cargo init [options] [path]

Create a new Cargo package in an existing directory (default: current
directory).  Implemented natively in X.  Options are the same as cargo new.
`
    }
    if sub == "build" then {
        return `
Usage:
  x cargo build [options]

Compile the current package.  Options: --release, --profile <name>,
--target <triple>, --features <list>, --all-features, --no-default-features,
--manifest-path <path>, --message-format=json, -j <n>, --offline, --locked,
--frozen, -q, -v.  Forwards to the host cargo tool.
`
    }
    if sub == "check" then {
        return `
Usage:
  x cargo check [options]

Analyze the current package and report errors without producing binaries.
Accepts the same options as cargo build.  Forwards to the host cargo tool.
`
    }
    if sub == "run" then {
        return `
Usage:
  x cargo run [options] [-- args...]

Run a binary of the local package.  Arguments after -- are passed to the
program.  Forwards to the host cargo tool.
`
    }
    if sub == "test" then {
        return `
Usage:
  x cargo test [options] [-- args...]

Execute unit and integration tests.  Forwards to the host cargo tool.
`
    }
    if sub == "bench" then {
        return `
Usage:
  x cargo bench [options] [-- args...]

Execute benchmarks.  Forwards to the host cargo tool.
`
    }
    if sub == "doc" then {
        return `
Usage:
  x cargo doc [options]

Build this package's documentation.  Forwards to the host cargo tool.
`
    }
    if sub == "clean" then {
        return `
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
`
    }
    if sub == "fmt" then {
        return `
Usage:
  x cargo fmt [options] [-- args...]

Format Rust source files using rustfmt.  Options: --check, --all,
--manifest-path <path>, --message-format <fmt>.  Forwards to the host
cargo fmt (or rustfmt).
`
    }
    if sub == "clippy" then {
        return `
Usage:
  x cargo clippy [options] [-- args...]

Run the Clippy linter on the current package.  Forwards to the host
cargo clippy tool.  x clippy is an alias for x cargo clippy.
`
    }
    if sub == "tree" then {
        return `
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
`
    }
    if sub == "metadata" then {
        return `
Usage:
  x cargo metadata [options]

Output the package metadata as JSON.  Implemented natively in X from
Cargo.toml and Cargo.lock.

Options:
  --format-version <n>     Metadata format version (1 supported)
  --no-deps                Do not include dependency packages
  --manifest-path <path>   Path to Cargo.toml
  -h, --help               Show this help
`
    }
    if sub == "pkg" then {
        return `
Usage:
  x cargo pkg <subcommand> [options]

Local manifest and lockfile workflow (no network):

  add <name>[@<version>]   Add a dependency to Cargo.toml and Cargo.lock
  remove <name>            Remove a dependency from Cargo.toml and Cargo.lock
  update [name]            Refresh Cargo.lock versions from Cargo.toml
  search <query>           Search local manifest and lockfile entries
  publish [--dry-run]      Validate and package the crate into target/package

Run x cargo pkg <subcommand> --help for details.
`
    }
    if sub == "pkg add" then {
        return `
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
`
    }
    if sub == "pkg remove" then {
        return `
Usage:
  x cargo pkg remove <name> [options]

Remove a dependency from Cargo.toml and Cargo.lock.
Options: --manifest-path <path>, --json, -h/--help.
`
    }
    if sub == "pkg update" then {
        return `
Usage:
  x cargo pkg update [name] [options]

Refresh Cargo.lock package versions from Cargo.toml requirements (or update
one named package).  Options: --manifest-path <path>, --json, -h/--help.
`
    }
    if sub == "pkg search" then {
        return `
Usage:
  x cargo pkg search <query> [options]

Search local Cargo.toml and Cargo.lock entries for packages matching <query>.
Options: --manifest-path <path>, --json, -h/--help.
`
    }
    if sub == "pkg publish" then {
        return `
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
`
    }
    if sub == "version" then {
        return `
Usage:
  x cargo version

Print the Cargo version (host cargo --version when available, else the X
toolchain's recorded baseline).
`
    }
    return stage1_toolchain_rust_cargo_help()
}

function stage1_toolchain_rust_fail(message: string) {
    stage1_toolchain_util_write_stderr("x cargo: " + message + "\n" + stage1_toolchain_rust_cargo_help() + "\n")
    os.exit(2)
}

function stage1_toolchain_rust_list_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_toolchain_rust_cargo_tool() -> string {
    return stage1_toolchain_util_tool_env("X_CARGO", "cargo")
}

function stage1_toolchain_rust_forward(command: string, tool_label: string, env_name: string, program: string, args: [string]) -> integer {
    return stage1_toolchain_util_forward(command, tool_label, env_name, program, args)
}

// ---------------------------------------------------------------- TOML helpers

function stage1_toolchain_rust_strip_toml_comment(line: string) -> string {
    let mutable in_str = false
    let mutable out = new_string_builder()
    let mutable i = 0
    let mutable stop = false
    while i < line.length() and not stop {
        let ch = line[i]
        if ch == '"' then {
            in_str = not in_str
            out.append_char(ch)
        } else if ch == '#' and not in_str then {
            stop = true
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function stage1_toolchain_rust_unquote(text: string) -> string {
    let t = strings.trim(text)
    let n = t.length()
    if n >= 2 and t[0] == '"' and t[n - 1] == '"' then {
        return t[from 1 until n - 1]
    }
    if n >= 2 and t[0] == '\'' and t[n - 1] == '\'' then {
        return t[from 1 until n - 1]
    }
    return t
}

function stage1_toolchain_rust_split_top_level_commas(text: string) -> [string] {
    let n = text.length()
    let mutable out: [string] = []
    let mutable buf = new_string_builder()
    let mutable depth = 0
    let mutable in_str = false
    let mutable i = 0
    while i < n {
        let ch = text[i]
        if ch == '"' then {
            in_str = not in_str
            buf.append_char(ch)
        } else if not in_str and (ch == '[' or ch == '{') then {
            depth += 1
            buf.append_char(ch)
        } else if not in_str and (ch == ']' or ch == '}') then {
            depth -= 1
            buf.append_char(ch)
        } else if ch == ',' and not in_str and depth == 0 then {
            out.push(buf.to_string())
            buf = new_string_builder()
        } else {
            buf.append_char(ch)
        }
        i += 1
    }
    out.push(buf.to_string())
    return out
}

function stage1_toolchain_rust_parse_toml_array(text: string) -> [string] {
    let t = strings.trim(text)
    let n = t.length()
    let mutable inner = t
    if n >= 2 and t[0] == '[' and t[n - 1] == ']' then {
        inner = t[from 1 until n - 1]
    }
    let parts = stage1_toolchain_rust_split_top_level_commas(inner)
    let mutable out: [string] = []
    let mutable i = 0
    while i < parts.length() {
        let item = stage1_toolchain_rust_unquote(strings.trim(parts[i]))
        if item != "" then {
            out.push(item)
        }
        i += 1
    }
    return out
}

record Stage1ToolchainRustDep {
    d_name: string,
    d_version: string,
    d_features: [string],
    d_optional: boolean,
    d_path: string,
    d_git: string,
    d_kind: string,
}

record Stage1ToolchainRustManifest {
    ct_name: string,
    ct_version: string,
    ct_edition: string,
    ct_description: string,
    ct_license: string,
    ct_deps: [Stage1ToolchainRustDep],
    ct_has_lib: boolean,
    ct_has_bin: boolean,
}

function stage1_toolchain_rust_parse_cargo_toml(text: string) -> Stage1ToolchainRustManifest {
    let lines = strings.lines(text)
    let mutable section = ""
    let mutable name = ""
    let mutable version = "0.1.0"
    let mutable edition = "2024"
    let mutable description = ""
    let mutable license = ""
    let mutable deps: [Stage1ToolchainRustDep] = []
    let mutable has_lib = false
    let mutable has_bin = false
    let mutable pending_name = ""
    let mutable has_pending = false
    let mutable pending_version = "*"
    let mutable pending_features: [string] = []
    let mutable pending_optional = false
    let mutable pending_path = ""
    let mutable pending_git = ""
    let mutable pending_kind = "normal"
    let flush_pending = function () {
        if has_pending then {
            deps.push(Stage1ToolchainRustDep(d_name: pending_name, d_version: pending_version, d_features: pending_features, d_optional: pending_optional, d_path: pending_path, d_git: pending_git, d_kind: pending_kind))
            has_pending = false
            pending_name = ""
            pending_version = "*"
            pending_features = []
            pending_optional = false
            pending_path = ""
            pending_git = ""
            pending_kind = "normal"
        }
    }
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(stage1_toolchain_rust_strip_toml_comment(lines[i]))
        if line == "" then {
        } else if line[0] == '[' then {
            flush_pending()
            section = line
        } else {
            when strings.find(line, "=") is {
                Option.some(value: eq) => {
                    let key = strings.trim(line[from 0 until eq])
                    let value = strings.trim(line[from eq + 1 until line.length()])
                    if section == "[package]" then {
                        if key == "name" then {
                            name = stage1_toolchain_rust_unquote(value)
                        } else if key == "version" then {
                            version = stage1_toolchain_rust_unquote(value)
                        } else if key == "edition" then {
                            edition = stage1_toolchain_rust_unquote(value)
                        } else if key == "description" then {
                            description = stage1_toolchain_rust_unquote(value)
                        } else if key == "license" then {
                            license = stage1_toolchain_rust_unquote(value)
                        }
                    } else if section == "[lib]" then {
                        has_lib = true
                    } else if section == "[[bin]]" then {
                        has_bin = true
                    } else if section == "[dependencies]" or section == "[dev-dependencies]" or section == "[build-dependencies]" then {
                        let mutable kind = "normal"
                        if section == "[dev-dependencies]" then {
                            kind = "dev"
                        } else if section == "[build-dependencies]" then {
                            kind = "build"
                        }
                        flush_pending()
                        if value == "" then {
                            pending_name = key
                            pending_kind = kind
                            has_pending = true
                        } else if value[0] == '{' then {
                            let inner = value[from 1 until value.length() - 1]
                            let parts = stage1_toolchain_rust_split_top_level_commas(inner)
                            let mutable ver = "*"
                            let mutable pth = ""
                            let mutable git = ""
                            let mutable feats: [string] = []
                            let mutable pi = 0
                            while pi < parts.length() {
                                when strings.find(parts[pi], "=") is {
                                    Option.some(value: peq) => {
                                        let k = strings.trim(parts[pi][from 0 until peq])
                                        let v = strings.trim(parts[pi][from peq + 1 until parts[pi].length()])
                                        if k == "version" then {
                                            ver = stage1_toolchain_rust_unquote(v)
                                        } else if k == "path" then {
                                            pth = stage1_toolchain_rust_unquote(v)
                                        } else if k == "git" then {
                                            git = stage1_toolchain_rust_unquote(v)
                                        } else if k == "features" then {
                                            feats = stage1_toolchain_rust_parse_toml_array(v)
                                        }
                                    }
                                    Option.none => { }
                                }
                                pi += 1
                            }
                            deps.push(Stage1ToolchainRustDep(d_name: key, d_version: ver, d_features: feats, d_optional: false, d_path: pth, d_git: git, d_kind: kind))
                        } else {
                            deps.push(Stage1ToolchainRustDep(d_name: key, d_version: stage1_toolchain_rust_unquote(value), d_features: [], d_optional: false, d_path: "", d_git: "", d_kind: kind))
                        }
                    } else if section == "[dependencies." + key + "]" then {
                        flush_pending()
                        pending_name = key
                        pending_kind = "normal"
                        has_pending = true
                    } else if has_pending then {
                        if key == "version" then {
                            pending_version = stage1_toolchain_rust_unquote(value)
                        } else if key == "path" then {
                            pending_path = stage1_toolchain_rust_unquote(value)
                        } else if key == "git" then {
                            pending_git = stage1_toolchain_rust_unquote(value)
                        } else if key == "features" then {
                            pending_features = stage1_toolchain_rust_parse_toml_array(value)
                        } else if key == "optional" then {
                            pending_optional = value == "true"
                        }
                    }
                }
                Option.none => { }
            }
        }
        i += 1
    }
    flush_pending()
    return Stage1ToolchainRustManifest(ct_name: name, ct_version: version, ct_edition: edition, ct_description: description, ct_license: license, ct_deps: deps, ct_has_lib: has_lib, ct_has_bin: has_bin)
}

function stage1_toolchain_rust_read_manifest(path_text: string) -> Result<Stage1ToolchainRustManifest, string> {
    if not filesystem.is_file(path_text) then {
        return Result.error(problem: "could not find `Cargo.toml` in `" + stage1_toolchain_util_dirname(path_text) + "`")
    }
    when filesystem.read_text(path_text) is {
        Result.ok(value: text) => {
            return Result.ok(value: stage1_toolchain_rust_parse_cargo_toml(text))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_toolchain_rust_toml_escape(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '"' then {
            out.append("\\\"")
        } else if ch == '\\' then {
            out.append("\\\\")
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function stage1_toolchain_rust_render_cargo_toml(ct: Stage1ToolchainRustManifest) -> string {
    let mutable out = new_string_builder()
    out.append("[package]\n")
    out.append("name = \"" + stage1_toolchain_rust_toml_escape(ct.ct_name) + "\"\n")
    out.append("version = \"" + stage1_toolchain_rust_toml_escape(ct.ct_version) + "\"\n")
    out.append("edition = \"" + stage1_toolchain_rust_toml_escape(ct.ct_edition) + "\"\n")
    if ct.ct_description != "" then {
        out.append("description = \"" + stage1_toolchain_rust_toml_escape(ct.ct_description) + "\"\n")
    }
    if ct.ct_license != "" then {
        out.append("license = \"" + stage1_toolchain_rust_toml_escape(ct.ct_license) + "\"\n")
    }
    let mutable any_section = false
    let emit_section = function (header: string, kind: string) {
        let mutable ds: [Stage1ToolchainRustDep] = []
        let mutable di = 0
        while di < ct.ct_deps.length() {
            if ct.ct_deps[di].d_kind == kind then {
                ds.push(ct.ct_deps[di])
            }
            di += 1
        }
        if ds.length() > 0 then {
            any_section = true
            out.append("\n" + header + "\n")
            let mutable k = 0
            while k < ds.length() {
                let d = ds[k]
                let mutable parts: [string] = []
                if d.d_path != "" then {
                    parts.push("path = \"" + stage1_toolchain_rust_toml_escape(d.d_path) + "\"")
                } else if d.d_git != "" then {
                    parts.push("git = \"" + stage1_toolchain_rust_toml_escape(d.d_git) + "\"")
                } else {
                    parts.push("version = \"" + stage1_toolchain_rust_toml_escape(d.d_version) + "\"")
                }
                if d.d_features.length() > 0 then {
                    let mutable feats: [string] = []
                    let mutable fi = 0
                    while fi < d.d_features.length() {
                        feats.push("\"" + stage1_toolchain_rust_toml_escape(d.d_features[fi]) + "\"")
                        fi += 1
                    }
                    parts.push("features = [" + strings.join(feats, ", ") + "]")
                }
                if d.d_optional then {
                    parts.push("optional = true")
                }
                if parts.length() == 1 and d.d_path == "" and d.d_git == "" and d.d_features.length() == 0 and not d.d_optional then {
                    out.append(d.d_name + " = \"" + stage1_toolchain_rust_toml_escape(d.d_version) + "\"\n")
                } else {
                    out.append(d.d_name + " = {{ " + strings.join(parts, ", ") + " }}\n")
                }
                k += 1
            }
        }
    }
    emit_section("[dependencies]", "normal")
    emit_section("[dev-dependencies]", "dev")
    emit_section("[build-dependencies]", "build")
    if not any_section then {
        out.append("\n[dependencies]\n")
    }
    return out.to_string()
}

// ---------------------------------------------------------------- Cargo.lock

record Stage1ToolchainRustLockPkg {
    lp_name: string,
    lp_version: string,
    lp_source: string,
    lp_checksum: string,
    lp_deps: [string],
}

function stage1_toolchain_rust_parse_cargo_lock(text: string) -> [Stage1ToolchainRustLockPkg] {
    let lines = strings.lines(text)
    let mutable pkgs: [Stage1ToolchainRustLockPkg] = []
    let mutable has_cur = false
    let mutable cur_name = ""
    let mutable cur_version = ""
    let mutable cur_source = ""
    let mutable cur_checksum = ""
    let mutable cur_deps: [string] = []
    let mutable in_deps = false
    let flush = function () {
        if has_cur then {
            pkgs.push(Stage1ToolchainRustLockPkg(lp_name: cur_name, lp_version: cur_version, lp_source: cur_source, lp_checksum: cur_checksum, lp_deps: cur_deps))
            has_cur = false
            cur_name = ""
            cur_version = ""
            cur_source = ""
            cur_checksum = ""
            cur_deps = []
        }
    }
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(lines[i])
        if line == "[[package]]" then {
            flush()
            has_cur = true
        } else if line == "" then {
        } else if in_deps then {
            if line == "]" then {
                in_deps = false
            } else {
                let mutable item = line
                if strings.ends_with(item, ",") then {
                    item = item[from 0 until item.length() - 1]
                }
                let d = stage1_toolchain_rust_unquote(strings.trim(item))
                if d != "" then {
                    cur_deps.push(d)
                }
            }
        } else if line[0] == '[' then {
        } else {
            when strings.find(line, "=") is {
                Option.some(value: eq) => {
                    let key = strings.trim(line[from 0 until eq])
                    let value = strings.trim(line[from eq + 1 until line.length()])
                    if has_cur then {
                        if key == "name" then {
                            cur_name = stage1_toolchain_rust_unquote(value)
                        } else if key == "version" then {
                            cur_version = stage1_toolchain_rust_unquote(value)
                        } else if key == "source" then {
                            cur_source = stage1_toolchain_rust_unquote(value)
                        } else if key == "checksum" then {
                            cur_checksum = stage1_toolchain_rust_unquote(value)
                        } else if key == "dependencies" then {
                            if value == "[" then {
                                in_deps = true
                            } else if value.length() > 0 and value[0] == '[' then {
                                let ds = stage1_toolchain_rust_parse_toml_array(value)
                                let mutable di = 0
                                while di < ds.length() {
                                    cur_deps.push(ds[di])
                                    di += 1
                                }
                            }
                        }
                    }
                }
                Option.none => { }
            }
        }
        i += 1
    }
    flush()
    return pkgs
}

function stage1_toolchain_rust_render_cargo_lock(pkgs: [Stage1ToolchainRustLockPkg]) -> string {
    let mutable out = new_string_builder()
    out.append("# This file is automatically @generated by Cargo.\n")
    out.append("# It is not intended for manual editing.\n")
    out.append("version = 4\n")
    let mutable i = 0
    while i < pkgs.length() {
        let p = pkgs[i]
        out.append("\n[[package]]\n")
        out.append("name = \"" + p.lp_name + "\"\n")
        out.append("version = \"" + p.lp_version + "\"\n")
        if p.lp_source != "" then {
            out.append("source = \"" + p.lp_source + "\"\n")
        }
        if p.lp_checksum != "" then {
            out.append("checksum = \"" + p.lp_checksum + "\"\n")
        }
        if p.lp_deps.length() > 0 then {
            out.append("dependencies = [\n")
            let mutable k = 0
            while k < p.lp_deps.length() {
                out.append(" \"" + p.lp_deps[k] + "\",\n")
                k += 1
            }
            out.append("]\n")
        }
        i += 1
    }
    return out.to_string()
}

function stage1_toolchain_rust_lock_path_for(manifest: string) -> string {
    return stage1_toolchain_util_join_path(stage1_toolchain_util_dirname(manifest), "Cargo.lock")
}

function stage1_toolchain_rust_read_lock(manifest: string) -> [Stage1ToolchainRustLockPkg] {
    let p = stage1_toolchain_rust_lock_path_for(manifest)
    if filesystem.is_file(p) then {
        when filesystem.read_text(p) is {
            Result.ok(value: text) => {
                return stage1_toolchain_rust_parse_cargo_lock(text)
            }
            Result.error(problem: _) => { }
        }
    }
    return []
}

function stage1_toolchain_rust_write_lock(manifest: string, pkgs: [Stage1ToolchainRustLockPkg]) {
    when stage1_toolchain_util_write_text(stage1_toolchain_rust_lock_path_for(manifest), stage1_toolchain_rust_render_cargo_lock(pkgs)) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            stage1_toolchain_util_fail_io("cargo", message)
        }
    }
}

function stage1_toolchain_rust_lock_source() -> string {
    return "registry+https://github.com/rust-lang/crates.io-index"
}

function stage1_toolchain_rust_lock_checksum(name: string, version: string) -> string {
    return sha256.hex(bytes.from_string(name + " " + version + " (registry+https://github.com/rust-lang/crates.io-index)"))
}

function stage1_toolchain_rust_semver_part(text: string) -> integer {
    when stage1_toolchain_util_parse_int_opt(strings.trim(text)) is {
        Option.some(value: n) => {
            return n
        }
        Option.none => {
            return 0
        }
    }
    return 0
}

function stage1_toolchain_rust_semver_resolve(req: string) -> string {
    let mutable v = strings.trim(req)
    if v.length() > 0 and (v[0] == '^' or v[0] == '~' or v[0] == '=') then {
        v = v[from 1 until v.length()]
    }
    when strings.find(v, " ") is {
        Option.some(value: i) => {
            v = v[from 0 until i]
        }
        Option.none => { }
    }
    when strings.find(v, ",") is {
        Option.some(value: i) => {
            v = v[from 0 until i]
        }
        Option.none => { }
    }
    let parts = strings.split(v, ".")
    let mutable a = 0
    let mutable b = 0
    let mutable c = 0
    if parts.length() >= 1 then {
        a = stage1_toolchain_rust_semver_part(parts[0])
    }
    if parts.length() >= 2 then {
        b = stage1_toolchain_rust_semver_part(parts[1])
    }
    if parts.length() >= 3 then {
        c = stage1_toolchain_rust_semver_part(parts[2])
    }
    return string(a) + "." + string(b) + "." + string(c)
}

function stage1_toolchain_rust_split_name_version(spec: string) -> (string, string) {
    when strings.find(spec, "@") is {
        Option.some(value: i) => {
            return (spec[from 0 until i], spec[from i + 1 until spec.length()])
        }
        Option.none => {
            return (spec, "*")
        }
    }
    return (spec, "*")
}

function stage1_toolchain_rust_manifest_path_of(has_manifest: boolean, manifest: string) -> string {
    if has_manifest then {
        return manifest
    }
    return "Cargo.toml"
}

// ---------------------------------------------------------------- cargo new / init

function stage1_toolchain_rust_cargo_new(is_init: boolean, args: [string]) {
    let mutable sub = "new"
    if is_init then {
        sub = "init"
    }
    let mutable name = ""
    let mutable has_name = false
    let mutable lib = false
    let mutable bin = false
    let mutable vcs = "git"
    let mutable edition = "2024"
    let mutable registry = ""
    let mutable json = false
    let mutable target_dir = ""
    let mutable has_dir = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help(sub))
            os.exit(0)
        } else if a == "--lib" then {
            lib = true
            i += 1
        } else if a == "--bin" then {
            bin = true
            i += 1
        } else if a == "--name" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--name` requires a value")
            }
            name = args[i + 1]
            has_name = true
            i += 2
        } else if strings.starts_with(a, "--name=") then {
            name = a[from 7 until a.length()]
            has_name = true
            i += 1
        } else if a == "--vcs" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--vcs` requires a value")
            }
            vcs = args[i + 1]
            i += 2
        } else if strings.starts_with(a, "--vcs=") then {
            vcs = a[from 6 until a.length()]
            i += 1
        } else if a == "--edition" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--edition` requires a value")
            }
            edition = args[i + 1]
            i += 2
        } else if strings.starts_with(a, "--edition=") then {
            edition = a[from 10 until a.length()]
            i += 1
        } else if a == "--registry" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--registry` requires a value")
            }
            registry = args[i + 1]
            i += 2
        } else if strings.starts_with(a, "--registry=") then {
            registry = a[from 11 until a.length()]
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_rust_fail("unknown option `" + a + "`")
        } else if not has_dir then {
            target_dir = a
            has_dir = true
            i += 1
        } else {
            stage1_toolchain_rust_fail("unexpected argument `" + a + "`")
        }
    }
    if lib and bin then {
        stage1_toolchain_rust_fail("cannot specify both --lib and --bin")
    }
    if not has_dir then {
        if is_init then {
            target_dir = "."
        } else {
            stage1_toolchain_rust_fail("missing package path")
        }
    }
    if vcs != "git" and vcs != "none" then {
        stage1_toolchain_rust_fail("invalid --vcs value `" + vcs + "` (expected git or none)")
    }
    if is_init then {
        if not filesystem.is_directory(target_dir) then {
            stage1_toolchain_rust_fail("`" + target_dir + "` is not a directory")
        }
    } else {
        if filesystem.exists(target_dir) then {
            let msg = "destination `" + target_dir + "` already exists"
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x cargo " + sub + ": " + msg + "\n")
            }
            os.exit(1)
        }
    }
    if not has_name then {
        let mutable base_src = target_dir
        if target_dir == "." then {
            when os.current_directory() is {
                Result.ok(value: d) => {
                    base_src = d
                }
                Result.error(problem: _) => { }
            }
        }
        name = stage1_toolchain_util_sanitize_module_path(stage1_toolchain_util_basename(base_src))
    }
    let manifest = stage1_toolchain_util_join_path(target_dir, "Cargo.toml")
    if filesystem.is_file(manifest) then {
        let msg = "`" + target_dir + "` already contains a Cargo.toml"
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
        } else {
            stage1_toolchain_util_write_stderr("x cargo " + sub + ": " + msg + "\n")
        }
        os.exit(1)
    }
    let mutable toml = "[package]\nname = \"" + name + "\"\nversion = \"0.1.0\"\nedition = \"" + edition + "\"\n"
    if registry != "" then {
        toml = toml + "publish = [\"" + registry + "\"]\n"
    }
    toml = toml + "\n[dependencies]\n"
    let mutable src_file = "src/main.rs"
    let mutable src_text = "fn main() {{\n    println!(\"Hello, world!\");\n}}\n"
    if lib then {
        src_file = "src/lib.rs"
        src_text = "pub fn add(left: u64, right: u64) -> u64 {{\n    left + right\n}}\n\n#[cfg(test)]\nmod tests {{\n    use super::*;\n\n    #[test]\n    fn it_works() {{\n        let result = add(2, 2);\n        assert_eq!(result, 4);\n    }}\n}}\n"
    }
    if not is_init then {
        when filesystem.create_directory(target_dir) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => {
                stage1_toolchain_util_fail_io("cargo", "cannot create package: " + e.message)
            }
        }
    }
    let src_dir = stage1_toolchain_util_join_path(target_dir, "src")
    if not filesystem.is_directory(src_dir) then {
        when filesystem.create_directory(src_dir) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => {
                stage1_toolchain_util_fail_io("cargo", "cannot create package: " + e.message)
            }
        }
    }
    when stage1_toolchain_util_write_text(manifest, toml) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            stage1_toolchain_util_fail_io("cargo", "cannot create package: " + message)
        }
    }
    when stage1_toolchain_util_write_text(stage1_toolchain_util_join_path(target_dir, src_file), src_text) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            stage1_toolchain_util_fail_io("cargo", "cannot create package: " + message)
        }
    }
    let gitignore = stage1_toolchain_util_join_path(target_dir, ".gitignore")
    if not filesystem.is_file(gitignore) then {
        when stage1_toolchain_util_write_text(gitignore, "/target\n") is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => { }
        }
    }
    if vcs == "git" and not filesystem.exists(stage1_toolchain_util_join_path(target_dir, ".git")) then {
        when filesystem.create_directory(stage1_toolchain_util_join_path(target_dir, ".git")) is {
            Result.ok(value: _) => {
                when stage1_toolchain_util_write_text(stage1_toolchain_util_join_path(target_dir, ".git/HEAD"), "ref: refs/heads/main\n") is {
                    Result.ok(value: _) => { }
                    Result.error(problem: _) => { }
                }
            }
            Result.error(problem: _) => { }
        }
    }
    let files = ["Cargo.toml", src_file, ".gitignore"]
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("name", stage1_toolchain_util_json_string(name)), ("path", stage1_toolchain_util_json_string(target_dir)), ("files", stage1_toolchain_util_json_strings(files)), ("lib", stage1_toolchain_util_json_bool(lib))]))
    } else {
        let mutable kind = "binary"
        if lib then {
            kind = "library"
        }
        stage1_toolchain_util_write_stdout("     Created " + kind + " package `" + name + "`\n")
        stage1_toolchain_util_write_stdout("   Created " + manifest + "\n")
        stage1_toolchain_util_write_stdout("   Created " + stage1_toolchain_util_join_path(target_dir, src_file) + "\n")
        if vcs == "git" then {
            stage1_toolchain_util_write_stdout("   Created .git/HEAD\n")
        }
    }
    os.exit(0)
}

// ---------------------------------------------------------------- cargo clean

function stage1_toolchain_rust_cargo_clean(args: [string]) {
    let mutable target_dir = ""
    let mutable has_target_dir = false
    let mutable manifest = ""
    let mutable has_manifest = false
    let mutable release = false
    let mutable profile = ""
    let mutable has_profile = false
    let mutable doc = false
    let mutable dry_run = false
    let mutable json = false
    let mutable workspace = false
    let mutable target_triple = ""
    let mutable package = ""
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("clean"))
            os.exit(0)
        } else if a == "--target-dir" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--target-dir` requires a value")
            }
            target_dir = args[i + 1]
            has_target_dir = true
            i += 2
        } else if strings.starts_with(a, "--target-dir=") then {
            target_dir = a[from 13 until a.length()]
            has_target_dir = true
            i += 1
        } else if a == "--manifest-path" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--manifest-path` requires a value")
            }
            manifest = args[i + 1]
            has_manifest = true
            i += 2
        } else if strings.starts_with(a, "--manifest-path=") then {
            manifest = a[from 16 until a.length()]
            has_manifest = true
            i += 1
        } else if a == "--release" or a == "-r" then {
            release = true
            i += 1
        } else if a == "--profile" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--profile` requires a value")
            }
            profile = args[i + 1]
            has_profile = true
            i += 2
        } else if a == "--doc" then {
            doc = true
            i += 1
        } else if a == "--dry-run" or a == "-n" then {
            dry_run = true
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if a == "--workspace" then {
            workspace = true
            i += 1
        } else if a == "--target" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--target` requires a value")
            }
            target_triple = args[i + 1]
            i += 2
        } else if strings.starts_with(a, "--target=") then {
            target_triple = a[from 9 until a.length()]
            i += 1
        } else if a == "-p" or a == "--package" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `-p`/`--package` requires a value")
            }
            package = args[i + 1]
            i += 2
        } else if strings.starts_with(a, "--package=") then {
            package = a[from 10 until a.length()]
            i += 1
        } else if a == "-q" or a == "--quiet" or a == "-v" or a == "--verbose" or a == "--offline" or a == "--locked" or a == "--frozen" then {
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_rust_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_rust_fail("unexpected argument `" + a + "`")
        }
    }
    let mutable base_dir = "."
    if has_manifest then {
        base_dir = stage1_toolchain_util_dirname(manifest)
    }
    let mutable target = stage1_toolchain_util_join_path(base_dir, "target")
    if has_target_dir then {
        target = target_dir
    }
    if target_triple != "" then {
        target = stage1_toolchain_util_join_path(target, target_triple)
    }
    if package != "" then {
        target = stage1_toolchain_util_join_path(target, package)
    }
    let mutable targets: [string] = []
    if doc then {
        targets.push(stage1_toolchain_util_join_path(target, "doc"))
    } else if release then {
        targets.push(stage1_toolchain_util_join_path(target, "release"))
    } else if has_profile then {
        targets.push(stage1_toolchain_util_join_path(target, profile))
    } else {
        targets.push(target)
    }
    let mutable removed: [string] = []
    let mutable ti = 0
    while ti < targets.length() {
        let t = targets[ti]
        if filesystem.exists(t) then {
            if not dry_run then {
                when filesystem.remove_all(t) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: _) => { }
                }
            }
            removed.push(t)
        }
        ti += 1
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("dry_run", stage1_toolchain_util_json_bool(dry_run)), ("removed", stage1_toolchain_util_json_strings(removed))]))
    } else if dry_run then {
        let mutable ri = 0
        while ri < removed.length() {
            stage1_toolchain_util_write_stdout("would remove " + removed[ri] + "\n")
            ri += 1
        }
    } else {
        let mutable ri = 0
        while ri < removed.length() {
            stage1_toolchain_util_write_stdout("Removed " + removed[ri] + "\n")
            ri += 1
        }
    }
    os.exit(0)
}

// ---------------------------------------------------------------- cargo tree

function stage1_toolchain_rust_find_lock(lock: [Stage1ToolchainRustLockPkg], name: string) -> Option<Stage1ToolchainRustLockPkg> {
    let mutable i = 0
    while i < lock.length() {
        if lock[i].lp_name == name then {
            return Option.some(value: lock[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_toolchain_rust_cargo_tree(args: [string]) {
    let mutable depth = -1
    let mutable manifest = ""
    let mutable has_manifest = false
    let mutable no_deps = false
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("tree"))
            os.exit(0)
        } else if a == "--depth" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--depth` requires a value")
            }
            when stage1_toolchain_util_parse_int_opt(args[i + 1]) is {
                Option.some(value: n) => {
                    if n >= 0 then {
                        depth = n
                    } else {
                        stage1_toolchain_rust_fail("invalid --depth value `" + args[i + 1] + "`")
                    }
                }
                Option.none => {
                    stage1_toolchain_rust_fail("invalid --depth value `" + args[i + 1] + "`")
                }
            }
            i += 2
        } else if strings.starts_with(a, "--depth=") then {
            let v = a[from 8 until a.length()]
            when stage1_toolchain_util_parse_int_opt(v) is {
                Option.some(value: n) => {
                    if n >= 0 then {
                        depth = n
                    } else {
                        stage1_toolchain_rust_fail("invalid --depth value `" + v + "`")
                    }
                }
                Option.none => {
                    stage1_toolchain_rust_fail("invalid --depth value `" + v + "`")
                }
            }
            i += 1
        } else if a == "--manifest-path" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--manifest-path` requires a value")
            }
            manifest = args[i + 1]
            has_manifest = true
            i += 2
        } else if strings.starts_with(a, "--manifest-path=") then {
            manifest = a[from 16 until a.length()]
            has_manifest = true
            i += 1
        } else if a == "--no-deps" then {
            no_deps = true
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if a == "--charset" or a == "--prefix" or a == "--format" or a == "-f" or a == "--edges" or a == "-e" or a == "--invert" or a == "-i" or a == "--prune" or a == "--target" or a == "--package" or a == "-p" or a == "--exclude" or a == "--features" or a == "-F" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `" + a + "` requires a value")
            }
            i += 2
        } else if strings.starts_with(a, "--charset=") or strings.starts_with(a, "--prefix=") or strings.starts_with(a, "--format=") or strings.starts_with(a, "--edges=") or strings.starts_with(a, "--invert=") or strings.starts_with(a, "--prune=") or strings.starts_with(a, "--target=") or strings.starts_with(a, "--package=") or strings.starts_with(a, "--exclude=") or strings.starts_with(a, "--features=") then {
            i += 1
        } else if a == "--workspace" or a == "--no-dedupe" or a == "--all-features" or a == "--no-default-features" or a == "-d" or a == "--duplicates" then {
            i += 1
        } else if a == "-q" or a == "--quiet" or a == "-v" or a == "--verbose" or a == "--offline" or a == "--locked" or a == "--frozen" or a == "--color" then {
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_rust_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_rust_fail("unexpected argument `" + a + "`")
        }
    }
    let mpath = stage1_toolchain_rust_manifest_path_of(has_manifest, manifest)
    when stage1_toolchain_rust_read_manifest(mpath) is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x cargo tree: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: ct) => {
            let lock = stage1_toolchain_rust_read_lock(mpath)
            let root_label = ct.ct_name + " v" + ct.ct_version
            let mutable lines: [string] = [root_label]
            let mutable tree_json: [string] = [stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(ct.ct_name)), ("version", stage1_toolchain_util_json_string(ct.ct_version)), ("depth", stage1_toolchain_util_json_int(0))])]
            let mutable deps: [Stage1ToolchainRustDep] = []
            if not no_deps then {
                deps = ct.ct_deps
            }
            if depth != 0 then {
                let mutable di = 0
                while di < deps.length() {
                    let d = deps[di]
                    let mutable last = false
                    if di == deps.length() - 1 then {
                        last = true
                    }
                    let mutable branch = "├── "
                    if last then {
                        branch = "└── "
                    }
                    let mutable ver = d.d_version
                    if ver == "*" then {
                        ver = ""
                    } else {
                        ver = stage1_toolchain_rust_semver_resolve(d.d_version)
                    }
                    when stage1_toolchain_rust_find_lock(lock, d.d_name) is {
                        Option.some(value: lp) => {
                            ver = lp.lp_version
                        }
                        Option.none => { }
                    }
                    let mutable label = d.d_name
                    if ver != "" then {
                        label = d.d_name + " v" + ver
                    }
                    lines.push(branch + label)
                    tree_json.push(stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(d.d_name)), ("version", stage1_toolchain_util_json_string(ver)), ("depth", stage1_toolchain_util_json_int(1))]))
                    di += 1
                }
            }
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("root", stage1_toolchain_util_json_string(root_label)), ("packages", stage1_toolchain_util_json_array(tree_json))]))
            } else {
                let mutable li = 0
                while li < lines.length() {
                    stage1_toolchain_util_write_stdout(lines[li] + "\n")
                    li += 1
                }
            }
            os.exit(0)
        }
    }
}

// ---------------------------------------------------------------- cargo metadata

function stage1_toolchain_rust_cargo_metadata(args: [string]) {
    let mutable manifest = ""
    let mutable has_manifest = false
    let mutable no_deps = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("metadata"))
            os.exit(0)
        } else if a == "--manifest-path" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--manifest-path` requires a value")
            }
            manifest = args[i + 1]
            has_manifest = true
            i += 2
        } else if strings.starts_with(a, "--manifest-path=") then {
            manifest = a[from 16 until a.length()]
            has_manifest = true
            i += 1
        } else if a == "--no-deps" then {
            no_deps = true
            i += 1
        } else if a == "--format-version" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--format-version` requires a value")
            }
            if args[i + 1] != "1" then {
                stage1_toolchain_rust_fail("unsupported --format-version `" + args[i + 1] + "` (expected 1)")
            }
            i += 2
        } else if strings.starts_with(a, "--format-version=") then {
            let v = a[from 17 until a.length()]
            if v != "1" then {
                stage1_toolchain_rust_fail("unsupported --format-version `" + v + "` (expected 1)")
            }
            i += 1
        } else if a == "--features" or a == "-F" or a == "--filter-platform" or a == "--color" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `" + a + "` requires a value")
            }
            i += 2
        } else if strings.starts_with(a, "--features=") or strings.starts_with(a, "--filter-platform=") or strings.starts_with(a, "--color=") then {
            i += 1
        } else if a == "--all-features" or a == "--no-default-features" then {
            i += 1
        } else if a == "-q" or a == "--quiet" or a == "-v" or a == "--verbose" or a == "--offline" or a == "--locked" or a == "--frozen" then {
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_rust_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_rust_fail("unexpected argument `" + a + "`")
        }
    }
    let mpath = stage1_toolchain_rust_manifest_path_of(has_manifest, manifest)
    when stage1_toolchain_rust_read_manifest(mpath) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x cargo metadata: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: ct) => {
            let mutable cwd = "."
            when os.current_directory() is {
                Result.ok(value: d) => {
                    cwd = d
                }
                Result.error(problem: _) => { }
            }
            let mutable abs_manifest = mpath
            if path.is_relative(mpath) then {
                abs_manifest = stage1_toolchain_util_join_path(cwd, mpath)
            }
            let root_dir = stage1_toolchain_util_dirname(abs_manifest)
            let target_dir = stage1_toolchain_util_join_path(root_dir, "target")
            let lock = stage1_toolchain_rust_read_lock(mpath)
            let mutable dep_json: [string] = []
            let mutable dep_pkgs: [string] = []
            let mutable nodes: [string] = []
            let mutable root_dep_ids: [string] = []
            let mutable di = 0
            while di < ct.ct_deps.length() {
                let d = ct.ct_deps[di]
                let mutable kind_json = "null"
                if d.d_kind != "normal" then {
                    kind_json = stage1_toolchain_util_json_string(d.d_kind)
                }
                let mutable path_json = "null"
                if d.d_path != "" then {
                    path_json = stage1_toolchain_util_json_string(d.d_path)
                }
                dep_json.push(stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(d.d_name)), ("req", stage1_toolchain_util_json_string(d.d_version)), ("kind", kind_json), ("features", stage1_toolchain_util_json_strings(d.d_features)), ("path", path_json), ("optional", stage1_toolchain_util_json_bool(d.d_optional))]))
                let mutable ver = "0.0.0"
                if d.d_version != "*" then {
                    ver = stage1_toolchain_rust_semver_resolve(d.d_version)
                }
                when stage1_toolchain_rust_find_lock(lock, d.d_name) is {
                    Option.some(value: lp) => {
                        ver = lp.lp_version
                    }
                    Option.none => { }
                }
                let dep_id = d.d_name + " " + ver + " (registry+https://github.com/rust-lang/crates.io-index)"
                root_dep_ids.push(stage1_toolchain_util_json_string(dep_id))
                if not no_deps then {
                    let mutable source_json = stage1_toolchain_util_json_string(stage1_toolchain_rust_lock_source())
                    let mutable dep_manifest = "null"
                    if d.d_path != "" then {
                        source_json = "null"
                        dep_manifest = stage1_toolchain_util_json_string(stage1_toolchain_util_join_path(root_dir, stage1_toolchain_util_join_path(d.d_path, "Cargo.toml")))
                    }
                    dep_pkgs.push(stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(d.d_name)), ("version", stage1_toolchain_util_json_string(ver)), ("source", source_json), ("manifest_path", dep_manifest)]))
                    nodes.push(stage1_toolchain_util_json_object([("id", stage1_toolchain_util_json_string(dep_id)), ("dependencies", stage1_toolchain_util_json_array([]))]))
                }
                di += 1
            }
            let mutable desc_json = "null"
            if ct.ct_description != "" then {
                desc_json = stage1_toolchain_util_json_string(ct.ct_description)
            }
            let mutable lic_json = "null"
            if ct.ct_license != "" then {
                lic_json = stage1_toolchain_util_json_string(ct.ct_license)
            }
            let root_id = ct.ct_name + " " + ct.ct_version + " (path+file://" + root_dir + ")"
            let root_pkg = stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(ct.ct_name)), ("version", stage1_toolchain_util_json_string(ct.ct_version)), ("edition", stage1_toolchain_util_json_string(ct.ct_edition)), ("manifest_path", stage1_toolchain_util_json_string(abs_manifest)), ("description", desc_json), ("license", lic_json), ("dependencies", stage1_toolchain_util_json_array(dep_json))])
            let mutable pkgs: [string] = [root_pkg]
            let mutable pi = 0
            while pi < dep_pkgs.length() {
                pkgs.push(dep_pkgs[pi])
                pi += 1
            }
            let mutable all_nodes: [string] = [stage1_toolchain_util_json_object([("id", stage1_toolchain_util_json_string(root_id)), ("dependencies", stage1_toolchain_util_json_array(root_dep_ids))])]
            let mutable ni = 0
            while ni < nodes.length() {
                all_nodes.push(nodes[ni])
                ni += 1
            }
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("packages", stage1_toolchain_util_json_array(pkgs)), ("workspace_members", stage1_toolchain_util_json_strings([root_id])), ("workspace_root", stage1_toolchain_util_json_string(root_dir)), ("target_directory", stage1_toolchain_util_json_string(target_dir)), ("version", stage1_toolchain_util_json_int(1)), ("resolve", stage1_toolchain_util_json_object([("nodes", stage1_toolchain_util_json_array(all_nodes))]))]))
            os.exit(0)
        }
    }
}

// ---------------------------------------------------------------- cargo pkg

function stage1_toolchain_rust_pkg_add(args: [string]) {
    let mutable manifest = ""
    let mutable has_manifest = false
    let mutable dev = false
    let mutable build = false
    let mutable features: [string] = []
    let mutable path_dep = ""
    let mutable git_dep = ""
    let mutable json = false
    let mutable spec = ""
    let mutable has_spec = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("pkg add"))
            os.exit(0)
        } else if a == "--dev" then {
            dev = true
            i += 1
        } else if a == "--build" then {
            build = true
            i += 1
        } else if a == "--features" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--features` requires a value")
            }
            features = stage1_toolchain_rust_parse_toml_array("[" + args[i + 1] + "]")
            i += 2
        } else if strings.starts_with(a, "--features=") then {
            features = stage1_toolchain_rust_parse_toml_array("[" + a[from 11 until a.length()] + "]")
            i += 1
        } else if a == "--path" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--path` requires a value")
            }
            path_dep = args[i + 1]
            i += 2
        } else if a == "--git" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--git` requires a value")
            }
            git_dep = args[i + 1]
            i += 2
        } else if a == "--manifest-path" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--manifest-path` requires a value")
            }
            manifest = args[i + 1]
            has_manifest = true
            i += 2
        } else if strings.starts_with(a, "--manifest-path=") then {
            manifest = a[from 16 until a.length()]
            has_manifest = true
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_rust_fail("unknown option `" + a + "`")
        } else if not has_spec then {
            spec = a
            has_spec = true
            i += 1
        } else {
            stage1_toolchain_rust_fail("unexpected argument `" + a + "`")
        }
    }
    if dev and build then {
        stage1_toolchain_rust_fail("cannot specify both --dev and --build")
    }
    if not has_spec then {
        stage1_toolchain_rust_fail("missing dependency name")
    }
    let (name, version) = stage1_toolchain_rust_split_name_version(spec)
    if name == "" then {
        stage1_toolchain_rust_fail("empty dependency name")
    }
    let mpath = stage1_toolchain_rust_manifest_path_of(has_manifest, manifest)
    when stage1_toolchain_rust_read_manifest(mpath) is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x cargo pkg add: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: ct) => {
            let mutable kind = "normal"
            if dev then {
                kind = "dev"
            } else if build then {
                kind = "build"
            }
            let mutable deps: [Stage1ToolchainRustDep] = []
            let mutable di = 0
            while di < ct.ct_deps.length() {
                let d = ct.ct_deps[di]
                if not (d.d_name == name and d.d_kind == kind) then {
                    deps.push(d)
                }
                di += 1
            }
            deps.push(Stage1ToolchainRustDep(d_name: name, d_version: version, d_features: features, d_optional: false, d_path: path_dep, d_git: git_dep, d_kind: kind))
            let ct2 = Stage1ToolchainRustManifest(ct_name: ct.ct_name, ct_version: ct.ct_version, ct_edition: ct.ct_edition, ct_description: ct.ct_description, ct_license: ct.ct_license, ct_deps: deps, ct_has_lib: ct.ct_has_lib, ct_has_bin: ct.ct_has_bin)
            when stage1_toolchain_util_write_text(mpath, stage1_toolchain_rust_render_cargo_toml(ct2)) is {
                Result.ok(value: _) => { }
                Result.error(problem: message) => {
                    stage1_toolchain_util_fail_io("cargo", message)
                }
            }
            let lock = stage1_toolchain_rust_read_lock(mpath)
            let mutable resolved = "0.1.0"
            if version != "*" then {
                resolved = stage1_toolchain_rust_semver_resolve(version)
            }
            let mutable new_lock: [Stage1ToolchainRustLockPkg] = []
            let mutable li = 0
            while li < lock.length() {
                if lock[li].lp_name != name then {
                    new_lock.push(lock[li])
                }
                li += 1
            }
            if path_dep == "" then {
                let mutable source = stage1_toolchain_rust_lock_source()
                let mutable checksum = stage1_toolchain_rust_lock_checksum(name, resolved)
                if git_dep != "" then {
                    source = "git+" + git_dep
                    checksum = ""
                }
                new_lock.push(Stage1ToolchainRustLockPkg(lp_name: name, lp_version: resolved, lp_source: source, lp_checksum: checksum, lp_deps: []))
            }
            stage1_toolchain_rust_write_lock(mpath, new_lock)
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("added", stage1_toolchain_util_json_string(name)), ("version", stage1_toolchain_util_json_string(resolved)), ("kind", stage1_toolchain_util_json_string(kind)), ("manifest", stage1_toolchain_util_json_string(mpath))]))
            } else {
                stage1_toolchain_util_write_stdout("Adding " + name + " v" + resolved + " to " + mpath + " (" + kind + ")\n")
            }
            os.exit(0)
        }
    }
}

function stage1_toolchain_rust_pkg_remove(args: [string]) {
    let mutable manifest = ""
    let mutable has_manifest = false
    let mutable json = false
    let mutable name = ""
    let mutable has_name = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("pkg remove"))
            os.exit(0)
        } else if a == "--manifest-path" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--manifest-path` requires a value")
            }
            manifest = args[i + 1]
            has_manifest = true
            i += 2
        } else if strings.starts_with(a, "--manifest-path=") then {
            manifest = a[from 16 until a.length()]
            has_manifest = true
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_rust_fail("unknown option `" + a + "`")
        } else if not has_name then {
            name = a
            has_name = true
            i += 1
        } else {
            stage1_toolchain_rust_fail("unexpected argument `" + a + "`")
        }
    }
    if not has_name then {
        stage1_toolchain_rust_fail("missing dependency name")
    }
    let mpath = stage1_toolchain_rust_manifest_path_of(has_manifest, manifest)
    when stage1_toolchain_rust_read_manifest(mpath) is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x cargo pkg remove: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: ct) => {
            let mutable deps: [Stage1ToolchainRustDep] = []
            let mutable di = 0
            while di < ct.ct_deps.length() {
                if ct.ct_deps[di].d_name != name then {
                    deps.push(ct.ct_deps[di])
                }
                di += 1
            }
            if deps.length() == ct.ct_deps.length() then {
                let msg = "dependency `" + name + "` not found in " + mpath
                if json then {
                    stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
                } else {
                    stage1_toolchain_util_write_stderr("x cargo pkg remove: " + msg + "\n")
                }
                os.exit(1)
            }
            let ct2 = Stage1ToolchainRustManifest(ct_name: ct.ct_name, ct_version: ct.ct_version, ct_edition: ct.ct_edition, ct_description: ct.ct_description, ct_license: ct.ct_license, ct_deps: deps, ct_has_lib: ct.ct_has_lib, ct_has_bin: ct.ct_has_bin)
            when stage1_toolchain_util_write_text(mpath, stage1_toolchain_rust_render_cargo_toml(ct2)) is {
                Result.ok(value: _) => { }
                Result.error(problem: message) => {
                    stage1_toolchain_util_fail_io("cargo", message)
                }
            }
            let lock = stage1_toolchain_rust_read_lock(mpath)
            let mutable new_lock: [Stage1ToolchainRustLockPkg] = []
            let mutable li = 0
            while li < lock.length() {
                if lock[li].lp_name != name then {
                    new_lock.push(lock[li])
                }
                li += 1
            }
            stage1_toolchain_rust_write_lock(mpath, new_lock)
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("removed", stage1_toolchain_util_json_string(name))]))
            } else {
                stage1_toolchain_util_write_stdout("Removing " + name + "\n")
            }
            os.exit(0)
        }
    }
}

function stage1_toolchain_rust_pkg_update(args: [string]) {
    let mutable manifest = ""
    let mutable has_manifest = false
    let mutable json = false
    let mutable name = ""
    let mutable has_name = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("pkg update"))
            os.exit(0)
        } else if a == "--manifest-path" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--manifest-path` requires a value")
            }
            manifest = args[i + 1]
            has_manifest = true
            i += 2
        } else if strings.starts_with(a, "--manifest-path=") then {
            manifest = a[from 16 until a.length()]
            has_manifest = true
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_rust_fail("unknown option `" + a + "`")
        } else if not has_name then {
            name = a
            has_name = true
            i += 1
        } else {
            stage1_toolchain_rust_fail("unexpected argument `" + a + "`")
        }
    }
    let mpath = stage1_toolchain_rust_manifest_path_of(has_manifest, manifest)
    when stage1_toolchain_rust_read_manifest(mpath) is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x cargo pkg update: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: ct) => {
            let lock = stage1_toolchain_rust_read_lock(mpath)
            let mutable updated: [string] = []
            let mutable new_lock: [Stage1ToolchainRustLockPkg] = []
            let mutable li = 0
            while li < lock.length() {
                let p = lock[li]
                let mutable target = ""
                let mutable has_target = false
                let mutable di = 0
                while di < ct.ct_deps.length() {
                    let d = ct.ct_deps[di]
                    if d.d_name == p.lp_name and d.d_path == "" and d.d_git == "" then {
                        target = stage1_toolchain_rust_semver_resolve(d.d_version)
                        has_target = true
                    }
                    di += 1
                }
                let mutable apply = has_target and target != p.lp_version
                if has_name and name != p.lp_name then {
                    apply = false
                }
                if apply then {
                    updated.push(p.lp_name + " " + p.lp_version + " -> " + target)
                    new_lock.push(Stage1ToolchainRustLockPkg(lp_name: p.lp_name, lp_version: target, lp_source: p.lp_source, lp_checksum: stage1_toolchain_rust_lock_checksum(p.lp_name, target), lp_deps: p.lp_deps))
                } else {
                    new_lock.push(p)
                }
                li += 1
            }
            stage1_toolchain_rust_write_lock(mpath, new_lock)
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("updated", stage1_toolchain_util_json_strings(updated)), ("packages", stage1_toolchain_util_json_int(new_lock.length()))]))
            } else if updated.length() == 0 then {
                stage1_toolchain_util_write_stdout("All packages are up to date.\n")
            } else {
                let mutable ui = 0
                while ui < updated.length() {
                    stage1_toolchain_util_write_stdout("Updating " + updated[ui] + "\n")
                    ui += 1
                }
            }
            os.exit(0)
        }
    }
}

function stage1_toolchain_rust_pkg_search(args: [string]) {
    let mutable manifest = ""
    let mutable has_manifest = false
    let mutable json = false
    let mutable query = ""
    let mutable has_query = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("pkg search"))
            os.exit(0)
        } else if a == "--manifest-path" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--manifest-path` requires a value")
            }
            manifest = args[i + 1]
            has_manifest = true
            i += 2
        } else if strings.starts_with(a, "--manifest-path=") then {
            manifest = a[from 16 until a.length()]
            has_manifest = true
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_rust_fail("unknown option `" + a + "`")
        } else if not has_query then {
            query = a
            has_query = true
            i += 1
        } else {
            stage1_toolchain_rust_fail("unexpected argument `" + a + "`")
        }
    }
    if not has_query then {
        stage1_toolchain_rust_fail("missing search query")
    }
    let q = strings.to_ascii_lower(query)
    let mpath = stage1_toolchain_rust_manifest_path_of(has_manifest, manifest)
    let mutable deps: [Stage1ToolchainRustDep] = []
    when stage1_toolchain_rust_read_manifest(mpath) is {
        Result.ok(value: ct) => {
            deps = ct.ct_deps
        }
        Result.error(problem: _) => { }
    }
    let lock = stage1_toolchain_rust_read_lock(mpath)
    let mutable hit_names: [string] = []
    let mutable hit_versions: [string] = []
    let mutable hit_sources: [string] = []
    let mutable di = 0
    while di < deps.length() {
        let d = deps[di]
        if strings.contains(strings.to_ascii_lower(d.d_name), q) then {
            let mutable ver = d.d_version
            when stage1_toolchain_rust_find_lock(lock, d.d_name) is {
                Option.some(value: lp) => {
                    ver = lp.lp_version
                }
                Option.none => { }
            }
            hit_names.push(d.d_name)
            hit_versions.push(ver)
            hit_sources.push("Cargo.toml")
        }
        di += 1
    }
    let mutable li = 0
    while li < lock.length() {
        let p = lock[li]
        if strings.contains(strings.to_ascii_lower(p.lp_name), q) and not stage1_toolchain_rust_list_contains(hit_names, p.lp_name) then {
            hit_names.push(p.lp_name)
            hit_versions.push(p.lp_version)
            hit_sources.push("Cargo.lock")
        }
        li += 1
    }
    if json then {
        let mutable results: [string] = []
        let mutable hi = 0
        while hi < hit_names.length() {
            results.push(stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(hit_names[hi])), ("version", stage1_toolchain_util_json_string(hit_versions[hi])), ("source", stage1_toolchain_util_json_string(hit_sources[hi]))]))
            hi += 1
        }
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("query", stage1_toolchain_util_json_string(query)), ("results", stage1_toolchain_util_json_array(results))]))
    } else if hit_names.length() == 0 then {
        stage1_toolchain_util_write_stdout("no packages matching `" + query + "` in local manifest or lockfile\n")
    } else {
        let mutable hi = 0
        while hi < hit_names.length() {
            stage1_toolchain_util_write_stdout(hit_names[hi] + " = \"" + hit_versions[hi] + "\"  (" + hit_sources[hi] + ")\n")
            hi += 1
        }
    }
    os.exit(0)
}

// ---------------------------------------------------------------- cargo pkg publish (ustar)

function stage1_toolchain_rust_tar_header(name: string, size: integer) -> Bytes {
    let hdr = bytes.new(512)
    let mutable i = 0
    while i < 512 {
        bytes.append(hdr, 0)
        i += 1
    }
    let put = function (off: integer, text: string) {
        let mutable k = 0
        while k < text.length() and off + k < 512 {
            bytes.set(hdr, off + k, text[k] as integer)
            k += 1
        }
    }
    let put_octal = function (off: integer, width: integer, value: integer) {
        let mutable digits = ""
        let mutable v = value
        while v > 0 {
            digits = string(v % 8) + digits
            v = v / 8
        }
        if digits == "" then {
            digits = "0"
        }
        while digits.length() < width - 1 {
            digits = "0" + digits
        }
        put(off, digits)
        bytes.set(hdr, off + width - 1, 0)
    }
    let mutable tar_name = name
    if tar_name.length() > 100 then {
        tar_name = tar_name[from 0 until 100]
    }
    put(0, tar_name)
    put_octal(100, 8, 0o644)
    put_octal(108, 8, 0)
    put_octal(116, 8, 0)
    put_octal(124, 12, size)
    put_octal(136, 12, 0)
    bytes.set(hdr, 156, 48)
    put(257, "ustar")
    bytes.set(hdr, 263, 48)
    put(265, "root")
    put(297, "root")
    let mutable sum = 0
    let mutable k = 0
    while k < 512 {
        sum += bytes.at(hdr, k)
        k += 1
    }
    let mutable chk = ""
    let mutable v = sum
    while v > 0 {
        chk = string(v % 8) + chk
        v = v / 8
    }
    while chk.length() < 6 {
        chk = "0" + chk
    }
    put(148, chk)
    bytes.set(hdr, 154, 0)
    bytes.set(hdr, 155, 32)
    return hdr
}

function stage1_toolchain_rust_tar_add(buf: Bytes, name: string, data: Bytes) {
    bytes.append_bytes(buf, stage1_toolchain_rust_tar_header(name, bytes.length(data)))
    bytes.append_bytes(buf, data)
    let pad = (512 - (bytes.length(data) % 512)) % 512
    let mutable i = 0
    while i < pad {
        bytes.append(buf, 0)
        i += 1
    }
}

function stage1_toolchain_rust_collect_files(root: string, rel: string, mutable acc: [string]) {
    let mutable dir = root
    if rel != "" then {
        dir = stage1_toolchain_util_join_path(root, rel)
    }
    when filesystem.list_directory(dir) is {
        Result.ok(value: entries) => {
            let mutable names: [string] = []
            let mutable i = 0
            while i < entries.length() {
                names.push(entries[i].name)
                i += 1
            }
            sort.sort_strings(names)
            let mutable j = 0
            while j < names.length() {
                let name = names[j]
                let mutable r = name
                if rel != "" then {
                    r = rel + "/" + name
                }
                let full = stage1_toolchain_util_join_path(root, r)
                if filesystem.is_directory(full) then {
                    if name != "target" and name != ".git" then {
                        stage1_toolchain_rust_collect_files(root, r, acc)
                    }
                } else {
                    acc.push(r)
                }
                j += 1
            }
        }
        Result.error(problem: _) => { }
    }
}

function stage1_toolchain_rust_pkg_publish(args: [string]) {
    let mutable manifest = ""
    let mutable has_manifest = false
    let mutable dry_run = false
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("pkg publish"))
            os.exit(0)
        } else if a == "--dry-run" then {
            dry_run = true
            i += 1
        } else if a == "--manifest-path" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_rust_fail("option `--manifest-path` requires a value")
            }
            manifest = args[i + 1]
            has_manifest = true
            i += 2
        } else if strings.starts_with(a, "--manifest-path=") then {
            manifest = a[from 16 until a.length()]
            has_manifest = true
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if a == "--allow-dirty" or a == "--no-verify" then {
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_rust_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_rust_fail("unexpected argument `" + a + "`")
        }
    }
    let mpath = stage1_toolchain_rust_manifest_path_of(has_manifest, manifest)
    when stage1_toolchain_rust_read_manifest(mpath) is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x cargo pkg publish: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: ct) => {
            let mutable problems: [string] = []
            if ct.ct_name == "" then {
                problems.push("missing package.name")
            }
            if ct.ct_version == "" then {
                problems.push("missing package.version")
            }
            if ct.ct_description == "" then {
                problems.push("missing package.description")
            }
            if ct.ct_license == "" then {
                problems.push("missing package.license")
            }
            if problems.length() > 0 then {
                let msg = strings.join(problems, "; ")
                if json then {
                    stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg)), ("problems", stage1_toolchain_util_json_strings(problems))]))
                } else {
                    stage1_toolchain_util_write_stderr("x cargo pkg publish: manifest validation failed: " + msg + "\n")
                }
                os.exit(1)
            }
            let root = stage1_toolchain_util_dirname(mpath)
            let mutable files: [string] = []
            stage1_toolchain_rust_collect_files(root, "", files)
            let crate_name = ct.ct_name + "-" + ct.ct_version + ".crate"
            let pkg_dir = stage1_toolchain_util_join_path(stage1_toolchain_util_join_path(root, "target"), "package")
            let crate_path = stage1_toolchain_util_join_path(pkg_dir, crate_name)
            let prefix = ct.ct_name + "-" + ct.ct_version + "/"
            let buf = bytes.new(4096)
            let mutable fi = 0
            while fi < files.length() {
                let rel = files[fi]
                let mutable data = bytes.new(0)
                when stage1_toolchain_util_read_bytes(stage1_toolchain_util_join_path(root, rel)) is {
                    Result.ok(value: d) => {
                        data = d
                    }
                    Result.error(problem: _) => { }
                }
                stage1_toolchain_rust_tar_add(buf, prefix + rel, data)
                fi += 1
            }
            let mutable z = 0
            while z < 1024 {
                bytes.append(buf, 0)
                z += 1
            }
            let digest = sha256.hex(buf)
            if not dry_run then {
                when filesystem.create_directories(pkg_dir) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: message) => {
                        stage1_toolchain_util_fail_io("cargo", message)
                    }
                }
                when stage1_toolchain_util_write_bytes(crate_path, buf) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: message) => {
                        stage1_toolchain_util_fail_io("cargo", message)
                    }
                }
                when stage1_toolchain_util_write_text(crate_path + ".sha256", digest + "  " + crate_name + "\n") is {
                    Result.ok(value: _) => { }
                    Result.error(problem: message) => {
                        stage1_toolchain_util_fail_io("cargo", message)
                    }
                }
            }
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("dry_run", stage1_toolchain_util_json_bool(dry_run)), ("name", stage1_toolchain_util_json_string(ct.ct_name)), ("version", stage1_toolchain_util_json_string(ct.ct_version)), ("files", stage1_toolchain_util_json_int(files.length())), ("crate", stage1_toolchain_util_json_string(crate_path)), ("sha256", stage1_toolchain_util_json_string(digest))]))
            } else {
                stage1_toolchain_util_write_stdout("Packaging " + ct.ct_name + " v" + ct.ct_version + " (" + string(files.length()) + " files)\n")
                if dry_run then {
                    stage1_toolchain_util_write_stdout("Dry run: would write " + crate_path + " (sha256 " + digest + ")\n")
                } else {
                    stage1_toolchain_util_write_stdout("Packaged " + crate_path + " (sha256 " + digest + ")\n")
                }
            }
            os.exit(0)
        }
    }
}

function stage1_toolchain_rust_cargo_pkg(args: [string]) {
    if args.length() == 0 then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("pkg"))
        os.exit(0)
    }
    let sub = args[0]
    let mutable rest: [string] = []
    let mutable i = 1
    while i < args.length() {
        rest.push(args[i])
        i += 1
    }
    if sub == "-h" or sub == "--help" then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("pkg"))
        os.exit(0)
    } else if sub == "add" then {
        stage1_toolchain_rust_pkg_add(rest)
    } else if sub == "remove" or sub == "rm" then {
        stage1_toolchain_rust_pkg_remove(rest)
    } else if sub == "update" then {
        stage1_toolchain_rust_pkg_update(rest)
    } else if sub == "search" then {
        stage1_toolchain_rust_pkg_search(rest)
    } else if sub == "publish" then {
        stage1_toolchain_rust_pkg_publish(rest)
    } else if strings.starts_with(sub, "-") then {
        stage1_toolchain_rust_fail("unknown option `" + sub + "`")
    } else {
        stage1_toolchain_rust_fail("unknown command `" + sub + "` (expected add, remove, update, search, or publish)")
    }
}

// ---------------------------------------------------------------- cargo dispatch

function stage1_toolchain_rust_cargo_version(args: [string]) {
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("version"))
            os.exit(0)
        } else {
            stage1_toolchain_rust_fail("unexpected argument `" + a + "`")
        }
    }
    let prog = stage1_toolchain_rust_cargo_tool()
    when stage1_toolchain_util_which(prog) is {
        Option.some(value: _) => {
            let code = stage1_toolchain_rust_forward("cargo", "cargo", "X_CARGO", prog, ["--version"])
            os.exit(code)
        }
        Option.none => { }
    }
    stage1_toolchain_util_write_stdout("cargo 1.99.1 (X toolchain baseline)\n")
    os.exit(0)
}

function stage1_toolchain_rust_cargo_main(args: [string]) {
    if args.length() == 0 then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_help())
        os.exit(0)
    }
    let sub = args[0]
    if sub == "-h" or sub == "--help" then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_help())
        os.exit(0)
    }
    if sub == "-V" or sub == "--version" then {
        stage1_toolchain_rust_cargo_version([])
    }
    let mutable rest: [string] = []
    let mutable i = 1
    while i < args.length() {
        rest.push(args[i])
        i += 1
    }
    if sub == "help" then {
        if rest.length() == 0 then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_help())
        } else {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help(rest[0]))
        }
        os.exit(0)
    } else if sub == "new" then {
        stage1_toolchain_rust_cargo_new(false, rest)
    } else if sub == "init" then {
        stage1_toolchain_rust_cargo_new(true, rest)
    } else if sub == "clean" then {
        stage1_toolchain_rust_cargo_clean(rest)
    } else if sub == "tree" then {
        stage1_toolchain_rust_cargo_tree(rest)
    } else if sub == "metadata" then {
        stage1_toolchain_rust_cargo_metadata(rest)
    } else if sub == "pkg" then {
        stage1_toolchain_rust_cargo_pkg(rest)
    } else if sub == "version" then {
        stage1_toolchain_rust_cargo_version(rest)
    } else if sub == "fmt" then {
        if stage1_toolchain_rust_list_contains(rest, "--help") or stage1_toolchain_rust_list_contains(rest, "-h") then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("fmt"))
            os.exit(0)
        }
        let prog = stage1_toolchain_rust_cargo_tool()
        when stage1_toolchain_util_which(prog) is {
            Option.some(value: _) => {
                let mutable argv: [string] = ["fmt"]
                let mutable k = 0
                while k < rest.length() {
                    argv.push(rest[k])
                    k += 1
                }
                let code = stage1_toolchain_rust_forward("cargo", "cargo", "X_CARGO", prog, argv)
                os.exit(code)
            }
            Option.none => { }
        }
        let rf = stage1_toolchain_util_tool_env("X_RUSTFMT", "rustfmt")
        let mutable argv2: [string] = []
        let mutable check = false
        let mutable k2 = 0
        while k2 < rest.length() {
            let a = rest[k2]
            if a == "--check" then {
                check = true
            } else if a != "--all" then {
                argv2.push(a)
            }
            k2 += 1
        }
        if check then {
            let mutable with_check: [string] = ["--check"]
            let mutable ci = 0
            while ci < argv2.length() {
                with_check.push(argv2[ci])
                ci += 1
            }
            argv2 = with_check
        }
        let code = stage1_toolchain_rust_forward("cargo", "rustfmt", "X_RUSTFMT", rf, argv2)
        os.exit(code)
    } else if sub == "clippy" or sub == "lint" then {
        if stage1_toolchain_rust_list_contains(rest, "--help") or stage1_toolchain_rust_list_contains(rest, "-h") then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help("clippy"))
            os.exit(0)
        }
        let prog = stage1_toolchain_util_tool_env("X_CLIPPY", "cargo")
        let mutable argv: [string] = ["clippy"]
        let mutable k = 0
        while k < rest.length() {
            argv.push(rest[k])
            k += 1
        }
        let code = stage1_toolchain_rust_forward("cargo", "cargo clippy", "X_CLIPPY", prog, argv)
        os.exit(code)
    } else if sub == "build" or sub == "check" or sub == "run" or sub == "test" or sub == "bench" or sub == "doc" then {
        if stage1_toolchain_rust_list_contains(rest, "--help") or stage1_toolchain_rust_list_contains(rest, "-h") then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_cargo_cmd_help(sub))
            os.exit(0)
        }
        let prog = stage1_toolchain_rust_cargo_tool()
        let mutable argv: [string] = [sub]
        let mutable k = 0
        while k < rest.length() {
            argv.push(rest[k])
            k += 1
        }
        let code = stage1_toolchain_rust_forward("cargo", "cargo", "X_CARGO", prog, argv)
        os.exit(code)
    } else if strings.starts_with(sub, "-") then {
        stage1_toolchain_rust_fail("unknown option `" + sub + "`")
    } else {
        stage1_toolchain_rust_fail("unknown command `" + sub + "` (expected new, init, build, check, run, test, bench, doc, clean, fmt, clippy, tree, metadata, pkg, version, or help)")
    }
}

// ---------------------------------------------------------------- x rustc / rustfmt / clippy / rustdoc

function stage1_toolchain_rust_rustc_help() -> string {
    return `
Usage:
  x rustc [options] <file.rs>

Rust compiler driver.  Validates common options and forwards to the host
rustc (found on PATH or via X_RUSTC).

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
  --json                   Print {{"ok":true,"command":"...","exit_code":N}}
  -V, --version            Print the rustc version
  -h, --help               Show this help
`
}

function stage1_toolchain_rust_rustc_main(args: [string]) {
    let mutable json = false
    let mutable files: [string] = []
    let value_opts = ["-o", "--edition", "--crate-type", "--crate-name", "--emit", "-C", "--target", "-L", "--extern", "--cfg", "-A", "-W", "-D", "-F", "--out-dir", "--sysroot", "-l"]
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_rust_rustc_help())
            os.exit(0)
        } else if a == "--json" then {
            json = true
            i += 1
        } else if stage1_toolchain_rust_list_contains(value_opts, a) then {
            if i + 1 >= args.length() then {
                stage1_toolchain_util_write_stderr("x rustc: option `" + a + "` requires a value\n" + stage1_toolchain_rust_rustc_help() + "\n")
                os.exit(2)
            }
            i += 2
        } else if strings.starts_with(a, "-") then {
            i += 1
        } else {
            files.push(a)
            i += 1
        }
    }
    if stage1_toolchain_rust_list_contains(args, "-V") or stage1_toolchain_rust_list_contains(args, "--version") then {
        let prog = stage1_toolchain_util_tool_env("X_RUSTC", "rustc")
        when stage1_toolchain_util_which(prog) is {
            Option.some(value: _) => {
                let code = stage1_toolchain_rust_forward("rustc", "rustc", "X_RUSTC", prog, ["--version"])
                os.exit(code)
            }
            Option.none => { }
        }
        stage1_toolchain_util_write_stdout("rustc 1.99.1 (X toolchain baseline)\n")
        os.exit(0)
    }
    if files.length() == 0 then {
        stage1_toolchain_util_write_stderr("x rustc: missing input file\n" + stage1_toolchain_rust_rustc_help() + "\n")
        os.exit(2)
    }
    let prog = stage1_toolchain_util_tool_env("X_RUSTC", "rustc")
    let mutable clean_args: [string] = []
    let mutable ci = 0
    while ci < args.length() {
        if args[ci] != "--json" then {
            clean_args.push(args[ci])
        }
        ci += 1
    }
    if json then {
        let line = stage1_toolchain_util_command_line(prog, clean_args)
        let code = stage1_toolchain_rust_forward("rustc", "rustc", "X_RUSTC", prog, clean_args)
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(code == 0)), ("command", stage1_toolchain_util_json_string(line)), ("exit_code", stage1_toolchain_util_json_int(code))]))
        os.exit(code)
    }
    let code = stage1_toolchain_rust_forward("rustc", "rustc", "X_RUSTC", prog, clean_args)
    os.exit(code)
}

function stage1_toolchain_rust_rustfmt_help() -> string {
    return `
Usage:
  x rustfmt [options] [file.rs ...]

Format Rust source files with rustfmt.  Forwards to the host rustfmt
(found on PATH or via X_RUSTFMT).  With no files, reads stdin.

Options:
  --check                  Run in check mode (exit 1 if formatting differs)
  --edition <year>         Rust edition (2015, 2018, 2021, 2024)
  --config <key=value>     Configure a rustfmt option
  --emit <mode>            files, stdout, checkstyle
  --backup                 Backup original files
  --version                Print the rustfmt version
  -h, --help               Show this help
`
}

function stage1_toolchain_rust_rustfmt_main(args: [string]) {
    if args.length() > 0 and (args[0] == "-h" or args[0] == "--help") then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_rust_rustfmt_help())
        os.exit(0)
    }
    let prog = stage1_toolchain_util_tool_env("X_RUSTFMT", "rustfmt")
    let code = stage1_toolchain_rust_forward("rustfmt", "rustfmt", "X_RUSTFMT", prog, args)
    os.exit(code)
}

function stage1_toolchain_rust_clippy_help() -> string {
    return `
Usage:
  x clippy [options] [-- args...]

Run the Clippy linter on the current Cargo package.  Equivalent to
x cargo clippy (forwards to cargo clippy; set X_CLIPPY to override the
cargo command).

Options:
  --fix                    Automatically apply lint suggestions
  -- -W <lint>             Pass lint flags to clippy-driver after --
  --all-targets            Lint all targets
  --all-features           Activate all features
  --manifest-path <path>   Path to Cargo.toml
  --message-format <fmt>   human or json
  -h, --help               Show this help
`
}

function stage1_toolchain_rust_clippy_main(args: [string]) {
    if args.length() > 0 and (args[0] == "-h" or args[0] == "--help") then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_rust_clippy_help())
        os.exit(0)
    }
    let prog = stage1_toolchain_util_tool_env("X_CLIPPY", "cargo")
    let mutable argv: [string] = ["clippy"]
    let mutable i = 0
    while i < args.length() {
        argv.push(args[i])
        i += 1
    }
    let code = stage1_toolchain_rust_forward("clippy", "cargo clippy", "X_CLIPPY", prog, argv)
    os.exit(code)
}

function stage1_toolchain_rust_rustdoc_help() -> string {
    return `
Usage:
  x rustdoc [options] <file.rs>

Generate documentation for a Rust crate.  Forwards to the host rustdoc
(found on PATH or via X_RUSTDOC).

Options:
  -o <dir>                 Write output to <dir>
  --crate-name <name>      Crate name
  --edition <year>         Rust edition
  --document-private-items Document private items
  --test                   Run documentation tests
  --json                   Print {{"ok":true,"command":"...","exit_code":N}}
  -V, --version            Print the rustdoc version
  -h, --help               Show this help
`
}

function stage1_toolchain_rust_rustdoc_main(args: [string]) {
    if args.length() == 0 then {
        stage1_toolchain_util_write_stderr("x rustdoc: missing input file\n" + stage1_toolchain_rust_rustdoc_help() + "\n")
        os.exit(2)
    }
    if args[0] == "-h" or args[0] == "--help" then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_rust_rustdoc_help())
        os.exit(0)
    }
    let mutable json = false
    let mutable clean_args: [string] = []
    let mutable i = 0
    while i < args.length() {
        if args[i] == "--json" then {
            json = true
        } else {
            clean_args.push(args[i])
        }
        i += 1
    }
    let prog = stage1_toolchain_util_tool_env("X_RUSTDOC", "rustdoc")
    if json then {
        let line = stage1_toolchain_util_command_line(prog, clean_args)
        let code = stage1_toolchain_rust_forward("rustdoc", "rustdoc", "X_RUSTDOC", prog, clean_args)
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(code == 0)), ("command", stage1_toolchain_util_json_string(line)), ("exit_code", stage1_toolchain_util_json_int(code))]))
        os.exit(code)
    }
    let code = stage1_toolchain_rust_forward("rustdoc", "rustdoc", "X_RUSTDOC", prog, clean_args)
    os.exit(code)
}
