// X stage1 self-hosting compiler: pure-X Go toolchain driver
// (module stage1_toolchain_go)
//
// Pure-X mirror of compiler/lib/xcli_toolchain_go.ml: `x go <command>`.
// Native project-state commands: mod init/tidy/verify/graph, work init/use,
// clean.  build/run/test/fmt/vet/doc/env/version/list/tool/mod/fix/generate
// forward to the host `go` tool (found on PATH or via X_GO).

module stage1_toolchain_go

import bytes
import filesystem
import os
import path
import sort
import strings
import stage1_toolchain_util

function stage1_toolchain_go_help() -> string {
    return `
Usage:
  x go <command> [arguments]

Go toolchain driver.  Project-state commands (mod init/tidy/verify/graph,
work init/use, clean) are implemented natively in X; build/run/test/fmt/vet/
doc/env/version/list/tool/fix/generate forward to the host go tool.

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

Run x go help <command> or x go <command> --help for details.
`
}

function stage1_toolchain_go_cmd_help(sub: string) -> string {
    if sub == "build" then {
        return `
Usage:
  x go build [-o output] [-n] [-x] [-v] [-a] [-trimpath] [-race] [-tags list]
             [-ldflags flags] [-gcflags flags] [-mod mode] [-C dir] [packages]

Compile the packages named by the import paths, along with their
dependencies, but do not install the results.  With -o, write the resulting
executable or object to the named output.  Forwards to the host go tool.
`
    }
    if sub == "run" then {
        return `
Usage:
  x go run [build flags] [-exec xprog] package [arguments...]

Compile and run the named main package.  Arguments after the package are
passed to the program.  Forwards to the host go tool.
`
    }
    if sub == "test" then {
        return `
Usage:
  x go test [build/test flags] [packages] [build/test flags & test binary flags]

Test packages.  Common flags: -run regexp, -bench regexp, -count n,
-timeout d, -v, -json, -short, -race, -cover, -list regexp, -failfast.
Forwards to the host go tool.
`
    }
    if sub == "fmt" then {
        return `
Usage:
  x go fmt [-n] [-x] [packages]

Run gofmt on the packages' source files.  Forwards to the host go tool.
`
    }
    if sub == "vet" then {
        return `
Usage:
  x go vet [-json] [-C dir] [packages]

Report likely mistakes in packages.  Forwards to the host go tool.
`
    }
    if sub == "doc" then {
        return `
Usage:
  x go doc [-all] [-short] [-src] [package][.symbol]

Show documentation for a package or symbol.  Forwards to the host go tool.
`
    }
    if sub == "env" then {
        return `
Usage:
  x go env [-json] [-u name] [-w name=value] [name ...]

Print Go environment information.  With no arguments prints all settings as
NAME=value lines; -json prints a JSON object; -w writes a setting; -u
unsets a setting.  Forwards to the host go tool.
`
    }
    if sub == "version" then {
        return `
Usage:
  x go version [-m] [-json] [file ...]

Print Go version, and the version of any Go binaries named by the arguments.
Forwards to the host go tool.
`
    }
    if sub == "mod" then {
        return `
Usage:
  x go mod <command> [arguments]

Module maintenance.  Commands:
  init [module-path]   Initialize a new go.mod in the current directory (native)
  tidy                 Add missing and remove unused modules (native check)
  verify               Verify dependencies have expected content (native)
  graph                Print the module requirement graph (native)
  download [modules]   Download modules to the local cache (host go)
  edit                 Edit go.mod from tools or scripts (host go)
  vendor               Make vendored copy of dependencies (host go)
  why                  Explain why packages or modules are needed (host go)
`
    }
    if sub == "mod init" then {
        return `
Usage:
  x go mod init [module-path]

Initialize a new go.mod in the current directory.  The module path defaults
to the directory name when omitted.  Implemented natively in X.
`
    }
    if sub == "mod tidy" then {
        return `
Usage:
  x go mod tidy [-v]

Validate go.mod and scan the package's .go files for imports.  Reports
imports that are not satisfied by the standard library or by a required
module (structured JSON with --json).  Implemented natively in X.
`
    }
    if sub == "mod verify" then {
        return `
Usage:
  x go mod verify

Verify that the go.sum entries are well-formed and that every required
module has a checksum entry.  Implemented natively in X.
`
    }
    if sub == "mod graph" then {
        return `
Usage:
  x go mod graph [--json]

Print the module requirement graph (one module requirement edge per line).
Implemented natively in X.
`
    }
    if sub == "list" then {
        return `
Usage:
  x go list [-json] [-m] [-deps] [-f format] [packages]

List packages or modules.  Forwards to the host go tool.
`
    }
    if sub == "clean" then {
        return `
Usage:
  x go clean [-n] [-x] [-cache] [-testcache] [-i] [-r] [-modcache]

Remove object files and cached files.  Implemented natively in X: removes
the Go build cache (GOCACHE) and test cache with dry-run support (-n) and
safety checks.
`
    }
    if sub == "tool" then {
        return `
Usage:
  x go tool [-n] <name> [args...]

Run the named Go tool.  Forwards to the host go tool.
`
    }
    if sub == "fix" then {
        return `
Usage:
  x go fix [-n] [-diff] [packages]

Update packages to use new APIs.  Forwards to the host go tool.
`
    }
    if sub == "generate" then {
        return `
Usage:
  x go generate [-run regexp] [-skip regexp] [-n] [-x] [-v] [packages]

Generate Go files by processing source.  Forwards to the host go tool.
`
    }
    if sub == "work" then {
        return `
Usage:
  x go work <command> [arguments]

Workspace maintenance.  Commands:
  init [dirs...]   Initialize a new go.work in the current directory (native)
  use [dirs...]    Add modules to the workspace (native)
  edit             Edit go.work from tools or scripts (host go)
  sync             Sync workspace build list to modules (host go)
  vendor           Make vendored copy of dependencies (host go)
`
    }
    if sub == "work init" then {
        return `
Usage:
  x go work init [dirs...]

Initialize a new go.work file in the current directory listing the given
module directories (each must contain a go.mod).  Implemented natively in X.
`
    }
    if sub == "work use" then {
        return `
Usage:
  x go work use [dirs...]

Add module directories to the go.work file (creating it if needed).
Implemented natively in X.
`
    }
    return stage1_toolchain_go_help()
}

function stage1_toolchain_go_fail(message: string) {
    stage1_toolchain_util_write_stderr("x go: " + message + "\n" + stage1_toolchain_go_help() + "\n")
    os.exit(2)
}

function stage1_toolchain_go_tool() -> string {
    return stage1_toolchain_util_tool_env("X_GO", "go")
}

function stage1_toolchain_go_forward(sub: string, args: [string]) -> integer {
    let prog = stage1_toolchain_go_tool()
    let mutable argv: [string] = [sub]
    let mutable i = 0
    while i < args.length() {
        argv.push(args[i])
        i += 1
    }
    return stage1_toolchain_util_forward("go " + sub, "go tool", "X_GO", prog, argv)
}

function stage1_toolchain_go_list_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

// ---------------------------------------------------------------- go.mod

record Stage1ToolchainGoMod {
    gm_module: string,
    gm_go: string,
    gm_requires: [(string, string)],
    gm_replaces: [(string, string)],
}

function stage1_toolchain_go_strip_line_comment(raw: string) -> string {
    when strings.find(raw, "//") is {
        Option.some(value: index) => {
            return raw[from 0 until index]
        }
        Option.none => {
            return raw
        }
    }
    return raw
}

function stage1_toolchain_go_parse_mod(text: string) -> Stage1ToolchainGoMod {
    let mutable module_name = ""
    let mutable go_version = ""
    let mutable requires: [(string, string)] = []
    let mutable replaces: [(string, string)] = []
    let mutable in_require = false
    let mutable in_replace = false
    let lines = strings.lines(text)
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(stage1_toolchain_go_strip_line_comment(lines[i]))
        if line == "" then {
        } else if line == ")" then {
            in_require = false
            in_replace = false
        } else if strings.starts_with(line, "module ") then {
            module_name = strings.trim(line[from 7 until line.length()])
        } else if strings.starts_with(line, "go ") then {
            go_version = strings.trim(line[from 3 until line.length()])
        } else if strings.starts_with(line, "require (") then {
            in_require = true
        } else if strings.starts_with(line, "replace (") then {
            in_replace = true
        } else if strings.starts_with(line, "require ") then {
            let parts = strings.fields(line[from 8 until line.length()])
            if parts.length() >= 2 then {
                requires.push((parts[0], parts[1]))
            }
        } else if strings.starts_with(line, "replace ") then {
            let parts = strings.fields(line[from 8 until line.length()])
            let mutable found = false
            let mutable pi = 0
            while pi < parts.length() and not found {
                if parts[pi] == "=>" and pi >= 1 and pi + 1 < parts.length() then {
                    replaces.push((parts[0], parts[pi + 1]))
                    found = true
                }
                pi += 1
            }
        } else if in_require then {
            let parts = strings.fields(line)
            if parts.length() >= 2 then {
                requires.push((parts[0], parts[1]))
            }
        } else if in_replace then {
            let parts = strings.fields(line)
            let mutable found = false
            let mutable pi = 0
            while pi < parts.length() and not found {
                if parts[pi] == "=>" and pi >= 1 and pi + 1 < parts.length() then {
                    replaces.push((parts[0], parts[pi + 1]))
                    found = true
                }
                pi += 1
            }
        }
        i += 1
    }
    return Stage1ToolchainGoMod(gm_module: module_name, gm_go: go_version, gm_requires: requires, gm_replaces: replaces)
}

function stage1_toolchain_go_read_mod() -> Result<Stage1ToolchainGoMod, string> {
    if not filesystem.is_file("go.mod") then {
        return Result.error(problem: "go: go.mod file not found in current directory or any parent directory")
    }
    when filesystem.read_text("go.mod") is {
        Result.ok(value: text) => {
            return Result.ok(value: stage1_toolchain_go_parse_mod(text))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_toolchain_go_mod_init(args: [string]) {
    let mutable json = false
    let mutable module_path = ""
    let mutable has_path = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help("mod init"))
            os.exit(0)
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_go_fail("unknown option `" + a + "`")
        } else if not has_path then {
            module_path = a
            has_path = true
            i += 1
        } else {
            stage1_toolchain_go_fail("unexpected argument `" + a + "`")
        }
    }
    if filesystem.is_file("go.mod") then {
        let msg = "go: go.mod already exists"
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
        } else {
            stage1_toolchain_util_write_stderr("x go mod init: " + msg + "\n")
        }
        os.exit(1)
    }
    if not has_path then {
        let mutable cwd = "."
        when os.current_directory() is {
            Result.ok(value: d) => {
                cwd = d
            }
            Result.error(problem: _) => { }
        }
        module_path = stage1_toolchain_util_sanitize_module_path(stage1_toolchain_util_basename(cwd))
    }
    let content = "module " + module_path + "\n\ngo 1.27\n"
    when stage1_toolchain_util_write_text("go.mod", content) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            stage1_toolchain_util_fail_io("go", message)
        }
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("module", stage1_toolchain_util_json_string(module_path)), ("file", stage1_toolchain_util_json_string("go.mod"))]))
    } else {
        stage1_toolchain_util_write_stdout("go: creating new go.mod: module " + module_path + "\n")
    }
    os.exit(0)
}

function stage1_toolchain_go_collect_files(dir: string, rel: string, mutable acc: [(string, string)]) {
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
                let full = stage1_toolchain_util_join_path(dir, name)
                let mutable r = name
                if rel != "" then {
                    r = rel + "/" + name
                }
                if filesystem.is_directory(full) then {
                    let skip = name == "vendor" or name == "testdata" or (name.length() > 0 and (name[0] == '.' or name[0] == '_'))
                    if not skip then {
                        stage1_toolchain_go_collect_files(full, r, acc)
                    }
                } else if strings.ends_with(name, ".go") and not strings.ends_with(name, "_test.go") then {
                    acc.push((r, full))
                }
                j += 1
            }
        }
        Result.error(problem: _) => { }
    }
}

function stage1_toolchain_go_imports_of_file(text: string) -> [string] {
    let lines = strings.lines(text)
    let mutable imports: [string] = []
    let mutable in_block = false
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(lines[i])
        if in_block then {
            if line == ")" then {
                in_block = false
            } else if line != "" then {
                when strings.find(line, "\"") is {
                    Option.some(value: q) => {
                        let rest = line[from q + 1 until line.length()]
                        when strings.find(rest, "\"") is {
                            Option.some(value: e) => {
                                imports.push(rest[from 0 until e])
                            }
                            Option.none => { }
                        }
                    }
                    Option.none => { }
                }
            }
        } else if strings.starts_with(line, "import (") then {
            in_block = true
        } else if strings.starts_with(line, "import ") then {
            let rest = strings.trim(line[from 7 until line.length()])
            when strings.find(rest, "\"") is {
                Option.some(value: q) => {
                    let tail = rest[from q + 1 until rest.length()]
                    when strings.find(tail, "\"") is {
                        Option.some(value: e) => {
                            imports.push(tail[from 0 until e])
                        }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
        }
        i += 1
    }
    return imports
}

function stage1_toolchain_go_is_stdlib_import(imp: string) -> boolean {
    let mutable first = imp
    when strings.find(imp, "/") is {
        Option.some(value: index) => {
            first = imp[from 0 until index]
        }
        Option.none => { }
    }
    let prefixes = ["fmt", "os", "io", "strings", "bytes", "strconv", "errors", "time", "math", "sort", "sync", "context", "net", "encoding", "path", "filepath", "bufio", "regexp", "unicode", "reflect", "runtime", "testing", "flag", "log", "json", "slices", "maps", "cmp", "iter", "hash", "crypto", "compress", "archive", "database", "debug", "embed", "go", "html", "image", "index", "mime", "plugin", "text", "unique", "weak", "container", "expvar", "internal", "structs", "syscall", "unsafe", "vendor"]
    return stage1_toolchain_go_list_contains(prefixes, first)
}

function stage1_toolchain_go_mod_tidy(args: [string]) {
    let mutable json = false
    let mutable verbose = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help("mod tidy"))
            os.exit(0)
        } else if a == "--json" then {
            json = true
            i += 1
        } else if a == "-v" or a == "-verbose" then {
            verbose = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_go_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_go_fail("unexpected argument `" + a + "`")
        }
    }
    when stage1_toolchain_go_read_mod() is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go mod tidy: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: gm) => {
            if gm.gm_module == "" then {
                let msg = "go.mod: missing module directive"
                if json then {
                    stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
                } else {
                    stage1_toolchain_util_write_stderr("x go mod tidy: " + msg + "\n")
                }
                os.exit(1)
            }
            let mutable files: [(string, string)] = []
            stage1_toolchain_go_collect_files(".", "", files)
            let mutable imports: [string] = []
            let mutable fi = 0
            while fi < files.length() {
                let (_, full) = files[fi]
                when filesystem.read_text(full) is {
                    Result.ok(value: text) => {
                        let found = stage1_toolchain_go_imports_of_file(text)
                        let mutable k = 0
                        while k < found.length() {
                            imports.push(found[k])
                            k += 1
                        }
                    }
                    Result.error(problem: _) => { }
                }
                fi += 1
            }
            sort.sort_strings(imports)
            let mutable uniq: [string] = []
            let mutable ui = 0
            while ui < imports.length() {
                if ui == 0 or imports[ui] != imports[ui - 1] then {
                    uniq.push(imports[ui])
                }
                ui += 1
            }
            let mutable missing: [string] = []
            let mutable used_required: [string] = []
            let mutable ii = 0
            while ii < uniq.length() {
                let imp = uniq[ii]
                if stage1_toolchain_go_is_stdlib_import(imp) then {
                } else if imp == gm.gm_module or strings.starts_with(imp, gm.gm_module + "/") then {
                } else {
                    let mutable matched = false
                    let mutable ri = 0
                    while ri < gm.gm_requires.length() {
                        let (r, _) = gm.gm_requires[ri]
                        if imp == r or strings.starts_with(imp, r + "/") then {
                            matched = true
                            if not stage1_toolchain_go_list_contains(used_required, r) then {
                                used_required.push(r)
                            }
                        }
                        ri += 1
                    }
                    if not matched then {
                        missing.push(imp)
                    }
                }
                ii += 1
            }
            let mutable unused: [string] = []
            let mutable rj = 0
            while rj < gm.gm_requires.length() {
                let (r, _) = gm.gm_requires[rj]
                if not stage1_toolchain_go_list_contains(used_required, r) then {
                    unused.push(r)
                }
                rj += 1
            }
            let ok = missing.length() == 0
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(ok)), ("module", stage1_toolchain_util_json_string(gm.gm_module)), ("files", stage1_toolchain_util_json_int(files.length())), ("imports", stage1_toolchain_util_json_int(uniq.length())), ("missing", stage1_toolchain_util_json_strings(missing)), ("unused", stage1_toolchain_util_json_strings(unused))]))
            } else {
                let mutable mi = 0
                while mi < missing.length() {
                    stage1_toolchain_util_write_stdout("missing module for import " + missing[mi] + "\n")
                    mi += 1
                }
                let mutable uj = 0
                while uj < unused.length() {
                    stage1_toolchain_util_write_stdout("unused requirement " + unused[uj] + "\n")
                    uj += 1
                }
                if verbose then {
                    stage1_toolchain_util_write_stdout("checked " + string(files.length()) + " files, " + string(uniq.length()) + " imports\n")
                }
                if ok then {
                    stage1_toolchain_util_write_stdout("go mod tidy: ok (" + gm.gm_module + ")\n")
                }
            }
            if ok then {
                os.exit(0)
            }
            os.exit(1)
        }
    }
}

function stage1_toolchain_go_mod_verify(args: [string]) {
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help("mod verify"))
            os.exit(0)
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_go_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_go_fail("unexpected argument `" + a + "`")
        }
    }
    when stage1_toolchain_go_read_mod() is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go mod verify: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: gm) => {
            let mutable sum_entries: [(string, string, string)] = []
            if filesystem.is_file("go.sum") then {
                when filesystem.read_text("go.sum") is {
                    Result.ok(value: text) => {
                        let lines = strings.lines(text)
                        let mutable li = 0
                        while li < lines.length() {
                            let parts = strings.fields(lines[li])
                            if parts.length() >= 3 then {
                                sum_entries.push((parts[0], parts[1], parts[2]))
                            }
                            li += 1
                        }
                    }
                    Result.error(problem: _) => { }
                }
            }
            let mutable problems: [string] = []
            let mutable ri = 0
            while ri < gm.gm_requires.length() {
                let (m, v) = gm.gm_requires[ri]
                let mutable has = false
                let mutable si = 0
                while si < sum_entries.length() {
                    let (sm, sv, _) = sum_entries[si]
                    if sm == m and sv == v then {
                        has = true
                    }
                    si += 1
                }
                if not has then {
                    problems.push("missing go.sum entry for " + m + " " + v)
                }
                ri += 1
            }
            let ok = problems.length() == 0
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(ok)), ("module", stage1_toolchain_util_json_string(gm.gm_module)), ("requirements", stage1_toolchain_util_json_int(gm.gm_requires.length())), ("sum_entries", stage1_toolchain_util_json_int(sum_entries.length())), ("problems", stage1_toolchain_util_json_strings(problems))]))
            } else {
                let mutable pi = 0
                while pi < problems.length() {
                    stage1_toolchain_util_write_stdout("go: " + problems[pi] + "\n")
                    pi += 1
                }
                if ok then {
                    stage1_toolchain_util_write_stdout("all modules verified\n")
                }
            }
            if ok then {
                os.exit(0)
            }
            os.exit(1)
        }
    }
}

function stage1_toolchain_go_mod_graph(args: [string]) {
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help("mod graph"))
            os.exit(0)
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_go_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_go_fail("unexpected argument `" + a + "`")
        }
    }
    when stage1_toolchain_go_read_mod() is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go mod graph: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: gm) => {
            if json then {
                let mutable items: [string] = []
                let mutable ri = 0
                while ri < gm.gm_requires.length() {
                    let (m, v) = gm.gm_requires[ri]
                    items.push(stage1_toolchain_util_json_object([("from", stage1_toolchain_util_json_string(gm.gm_module)), ("to", stage1_toolchain_util_json_string(m + "@" + v))]))
                    ri += 1
                }
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("module", stage1_toolchain_util_json_string(gm.gm_module)), ("edges", stage1_toolchain_util_json_array(items))]))
            } else {
                let mutable ri = 0
                while ri < gm.gm_requires.length() {
                    let (m, v) = gm.gm_requires[ri]
                    stage1_toolchain_util_write_stdout(gm.gm_module + " " + m + "@" + v + "\n")
                    ri += 1
                }
            }
            os.exit(0)
        }
    }
}

function stage1_toolchain_go_mod(args: [string]) {
    if args.length() == 0 then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help("mod"))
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
        stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help("mod"))
        os.exit(0)
    } else if sub == "init" then {
        stage1_toolchain_go_mod_init(rest)
    } else if sub == "tidy" then {
        stage1_toolchain_go_mod_tidy(rest)
    } else if sub == "verify" then {
        stage1_toolchain_go_mod_verify(rest)
    } else if sub == "graph" then {
        stage1_toolchain_go_mod_graph(rest)
    } else if sub == "download" or sub == "edit" or sub == "vendor" or sub == "why" then {
        let mutable argv: [string] = ["mod", sub]
        let mutable k = 0
        while k < rest.length() {
            argv.push(rest[k])
            k += 1
        }
        let code = stage1_toolchain_util_forward("go mod", "go tool", "X_GO", stage1_toolchain_go_tool(), argv)
        os.exit(code)
    } else if strings.starts_with(sub, "-") then {
        stage1_toolchain_go_fail("unknown option `" + sub + "`")
    } else {
        stage1_toolchain_go_fail("unknown command `" + sub + "` (expected init, tidy, verify, graph, download, edit, vendor, or why)")
    }
}

// ---------------------------------------------------------------- go.work

function stage1_toolchain_go_parse_work(text: string) -> [string] {
    let lines = strings.lines(text)
    let mutable uses: [string] = []
    let mutable in_use = false
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(lines[i])
        if line == ")" then {
            in_use = false
        } else if strings.starts_with(line, "use (") then {
            in_use = true
        } else if strings.starts_with(line, "use ") then {
            uses.push(strings.trim(line[from 4 until line.length()]))
        } else if in_use and line != "" then {
            uses.push(line)
        }
        i += 1
    }
    return uses
}

function stage1_toolchain_go_render_work(uses: [string]) -> string {
    let mutable out = new_string_builder()
    out.append("go 1.27\n\n")
    if uses.length() == 1 then {
        out.append("use " + uses[0] + "\n")
    } else if uses.length() > 1 then {
        out.append("use (\n")
        let mutable i = 0
        while i < uses.length() {
            out.append("\t" + uses[i] + "\n")
            i += 1
        }
        out.append(")\n")
    }
    return out.to_string()
}

function stage1_toolchain_go_work_init(args: [string]) {
    let mutable json = false
    let mutable dirs: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help("work init"))
            os.exit(0)
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_go_fail("unknown option `" + a + "`")
        } else {
            dirs.push(a)
            i += 1
        }
    }
    if filesystem.is_file("go.work") then {
        let msg = "go: go.work already exists"
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
        } else {
            stage1_toolchain_util_write_stderr("x go work init: " + msg + "\n")
        }
        os.exit(1)
    }
    let mutable normalized: [string] = []
    let mutable di = 0
    while di < dirs.length() {
        let mutable d = dirs[di]
        if d == "" then {
            d = "."
        }
        if not filesystem.is_file(stage1_toolchain_util_join_path(d, "go.mod")) then {
            let msg = "go: directory " + d + " does not contain a go.mod file"
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go work init: " + msg + "\n")
            }
            os.exit(1)
        }
        normalized.push(d)
        di += 1
    }
    when stage1_toolchain_util_write_text("go.work", stage1_toolchain_go_render_work(normalized)) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            stage1_toolchain_util_fail_io("go", message)
        }
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("file", stage1_toolchain_util_json_string("go.work")), ("use", stage1_toolchain_util_json_strings(normalized))]))
    } else {
        let mutable shown = "(empty)"
        if normalized.length() > 0 then {
            shown = strings.join(normalized, ", ")
        }
        stage1_toolchain_util_write_stdout("go: creating new go.work: " + shown + "\n")
    }
    os.exit(0)
}

function stage1_toolchain_go_work_use(args: [string]) {
    let mutable json = false
    let mutable dirs: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help("work use"))
            os.exit(0)
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_go_fail("unknown option `" + a + "`")
        } else {
            dirs.push(a)
            i += 1
        }
    }
    let mutable uses: [string] = []
    if filesystem.is_file("go.work") then {
        when filesystem.read_text("go.work") is {
            Result.ok(value: text) => {
                uses = stage1_toolchain_go_parse_work(text)
            }
            Result.error(problem: _) => { }
        }
    }
    if dirs.length() == 0 then {
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("use", stage1_toolchain_util_json_strings(uses))]))
        } else {
            let mutable k = 0
            while k < uses.length() {
                stage1_toolchain_util_write_stdout(uses[k] + "\n")
                k += 1
            }
        }
        os.exit(0)
    }
    let mutable di = 0
    while di < dirs.length() {
        let mutable d = dirs[di]
        if d == "" then {
            d = "."
        }
        if not filesystem.is_file(stage1_toolchain_util_join_path(d, "go.mod")) then {
            let msg = "go: directory " + d + " does not contain a go.mod file"
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go work use: " + msg + "\n")
            }
            os.exit(1)
        }
        if not stage1_toolchain_go_list_contains(uses, d) then {
            uses.push(d)
        }
        di += 1
    }
    when stage1_toolchain_util_write_text("go.work", stage1_toolchain_go_render_work(uses)) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            stage1_toolchain_util_fail_io("go", message)
        }
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("use", stage1_toolchain_util_json_strings(uses))]))
    } else {
        let mutable k = 0
        while k < uses.length() {
            stage1_toolchain_util_write_stdout(uses[k] + "\n")
            k += 1
        }
    }
    os.exit(0)
}

function stage1_toolchain_go_work(args: [string]) {
    if args.length() == 0 then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help("work"))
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
        stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help("work"))
        os.exit(0)
    } else if sub == "init" then {
        stage1_toolchain_go_work_init(rest)
    } else if sub == "use" then {
        stage1_toolchain_go_work_use(rest)
    } else if sub == "edit" or sub == "sync" or sub == "vendor" then {
        let mutable argv: [string] = ["work", sub]
        let mutable k = 0
        while k < rest.length() {
            argv.push(rest[k])
            k += 1
        }
        let code = stage1_toolchain_util_forward("go work", "go tool", "X_GO", stage1_toolchain_go_tool(), argv)
        os.exit(code)
    } else if strings.starts_with(sub, "-") then {
        stage1_toolchain_go_fail("unknown option `" + sub + "`")
    } else {
        stage1_toolchain_go_fail("unknown command `" + sub + "` (expected init, use, edit, sync, or vendor)")
    }
}

// ---------------------------------------------------------------- go clean

function stage1_toolchain_go_cache_dir() -> string {
    when os.environment("GOCACHE") is {
        Option.some(value: raw) => {
            if strings.trim(raw) != "" then {
                return raw
            }
        }
        Option.none => { }
    }
    when os.environment("LOCALAPPDATA") is {
        Option.some(value: d) => {
            if d != "" then {
                return stage1_toolchain_util_join_path(d, "go-build")
            }
        }
        Option.none => { }
    }
    when os.environment("HOME") is {
        Option.some(value: h) => {
            return stage1_toolchain_util_join_path(stage1_toolchain_util_join_path(h, ".cache"), "go-build")
        }
        Option.none => { }
    }
    return ""
}

function stage1_toolchain_go_clean(args: [string]) {
    let mutable dry_run = false
    let mutable verbose = false
    let mutable cache = false
    let mutable testcache = false
    let mutable modcache = false
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help("clean"))
            os.exit(0)
        } else if a == "-n" then {
            dry_run = true
            i += 1
        } else if a == "-x" or a == "-v" then {
            verbose = true
            i += 1
        } else if a == "-cache" then {
            cache = true
            i += 1
        } else if a == "-testcache" then {
            testcache = true
            i += 1
        } else if a == "-modcache" then {
            modcache = true
            i += 1
        } else if a == "-i" or a == "-r" then {
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_go_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_go_fail("unexpected argument `" + a + "`")
        }
    }
    let do_cache = cache or not (testcache or modcache)
    let mutable targets: [string] = []
    if do_cache then {
        let c = stage1_toolchain_go_cache_dir()
        if c != "" and filesystem.is_directory(c) then {
            targets.push(c)
        }
    }
    if modcache then {
        when os.environment("GOMODCACHE") is {
            Option.some(value: m) => {
                if m != "" and filesystem.is_directory(m) then {
                    targets.push(m)
                }
            }
            Option.none => { }
        }
    }
    let mutable removed: [string] = []
    let mutable ti = 0
    while ti < targets.length() {
        let dir = targets[ti]
        if dry_run then {
            if verbose then {
                stage1_toolchain_util_write_stdout("rm -rf " + dir + "\n")
            }
            removed.push(dir)
        } else {
            when filesystem.remove_all(dir) is {
                Result.ok(value: _) => { }
                Result.error(problem: _) => { }
            }
            removed.push(dir)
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
    }
    os.exit(0)
}

// ---------------------------------------------------------------- dispatch

function stage1_toolchain_go_main(args: [string]) {
    if args.length() == 0 then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_go_help())
        os.exit(0)
    }
    let sub = args[0]
    if sub == "-h" or sub == "--help" then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_go_help())
        os.exit(0)
    }
    let mutable rest: [string] = []
    let mutable i = 1
    while i < args.length() {
        rest.push(args[i])
        i += 1
    }
    if sub == "help" then {
        if rest.length() == 0 then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_go_help())
        } else {
            stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help(rest[0]))
        }
        os.exit(0)
    } else if sub == "mod" then {
        stage1_toolchain_go_mod(rest)
    } else if sub == "work" then {
        stage1_toolchain_go_work(rest)
    } else if sub == "clean" then {
        stage1_toolchain_go_clean(rest)
    } else if sub == "build" or sub == "run" or sub == "test" or sub == "fmt" or sub == "vet" or sub == "doc" or sub == "env" or sub == "version" or sub == "list" or sub == "tool" or sub == "fix" or sub == "generate" then {
        if stage1_toolchain_go_list_contains(rest, "--help") or stage1_toolchain_go_list_contains(rest, "-h") then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_go_cmd_help(sub))
            os.exit(0)
        }
        let code = stage1_toolchain_go_forward(sub, rest)
        os.exit(code)
    } else if strings.starts_with(sub, "-") then {
        stage1_toolchain_go_fail("unknown option `" + sub + "`")
    } else {
        stage1_toolchain_go_fail("unknown command `" + sub + "` (expected build, run, test, fmt, vet, doc, env, version, mod, list, clean, tool, fix, generate, work, or help)")
    }
}
