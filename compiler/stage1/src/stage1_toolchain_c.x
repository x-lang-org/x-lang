// X stage1 self-hosting compiler: pure-X C toolchain drivers
// (module stage1_toolchain_c)
//
// Pure-X mirror of compiler/lib/xcli_toolchain_c.ml:
//   x cc       C compiler driver (forwards to the host C compiler)
//   x ar       static library archive tool (native, ar format + symbol index)
//   x nm       symbol table reader (native, COFF x86_64 / ELF64)
//   x objdump  headers / symbols / disassembly (native)
//   x strip    debug-section stripper (native)
// Only stdlib modules plus stage1_toolchain_util / stage1_toolchain_obj are
// imported, so the module compiles independently of the compiler frontend.

module stage1_toolchain_c

import bytes
import filesystem
import io
import os
import path
import sort
import strings
import stage1_toolchain_obj
import stage1_toolchain_util

// ---------------------------------------------------------------- x cc

function stage1_toolchain_c_cc_help() -> string {
    return `
Usage:
  x cc [options] <file...>

C compiler driver.  Forwards to the host C compiler (default: X_CC, else
"zig cc" on Windows and "cc" on Unix) with the common development flags
validated and normalized.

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
                          Common driver flags forwarded verbatim
  --cc <command>          Override the C compiler command
  -n, --dry-run           Print the command line without executing it
  -v, --verbose           Print the command line before executing it
  --json                  Print {{"ok":true,"command":"...","exit_code":N}}
  --version               Print the host C compiler version
  -h, --help              Show this help

Environment:
  X_CC      C compiler command (default: "zig cc" on Windows, cc on Unix)
  X_CFLAGS  extra flags appended to every x cc invocation
`
}

function stage1_toolchain_c_cc_fail(message: string) {
    stage1_toolchain_util_write_stderr("x cc: " + message + "\n" + stage1_toolchain_c_cc_help() + "\n")
    os.exit(2)
}

function stage1_toolchain_c_cc_default() -> string {
    when os.environment("X_CC") is {
        Option.some(value: raw) => {
            if strings.trim(raw) != "" then {
                return raw
            }
        }
        Option.none => { }
    }
    if os.is_windows() then {
        return "zig cc"
    }
    return "cc"
}

function stage1_toolchain_c_cc_env_flags() -> [string] {
    when os.environment("X_CFLAGS") is {
        Option.some(value: raw) => {
            return strings.fields(raw)
        }
        Option.none => { }
    }
    return []
}

function stage1_toolchain_c_list_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_toolchain_c_cc_main(args: [string]) {
    let mutable cc = stage1_toolchain_c_cc_default()
    let mutable out = ""
    let mutable has_out = false
    let mutable mode = ""
    let mutable opt = ""
    let mutable debug = false
    let mutable std = ""
    let mutable target = ""
    let mutable lang = ""
    let mutable includes: [string] = []
    let mutable defines: [string] = []
    let mutable undefs: [string] = []
    let mutable libdirs: [string] = []
    let mutable libs: [string] = []
    let mutable warnings: [string] = []
    let mutable passthrough: [string] = []
    let mutable inputs: [string] = []
    let mutable dry_run = false
    let mutable verbose = false
    let mutable json = false
    let mutable want_version = false
    let bool_flags = ["-pthread", "-static", "-shared", "-fPIC", "-fPIE", "-pie", "-no-pie", "-nostdlib", "-rdynamic", "-ffreestanding", "-fno-builtin", "-fno-common", "-fomit-frame-pointer", "-ffunction-sections", "-fdata-sections", "-pipe", "-w", "-pedantic", "-nostdinc", "-fstack-protector", "-fstack-protector-strong", "-fno-stack-protector", "-fno-plt", "-m64", "-m32"]
    let opt_flags = ["-O0", "-O1", "-O2", "-O3", "-Os", "-Oz"]
    let debug_flags = ["-g", "-g0", "-g1", "-g2", "-g3", "-ggdb", "-gdwarf"]
    let warn_flags = ["-Wall", "-Wextra", "-Werror", "-Wpedantic", "-Wno-unused", "-Wno-unused-variable", "-Wno-unused-parameter", "-Wshadow", "-Wconversion", "-Wsign-conversion", "-Wno-sign-conversion"]
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_c_cc_help())
            os.exit(0)
        } else if a == "--version" then {
            want_version = true
            i += 1
        } else if a == "-c" then {
            mode = "-c"
            i += 1
        } else if a == "-S" then {
            mode = "-S"
            i += 1
        } else if a == "-E" then {
            mode = "-E"
            i += 1
        } else if a == "-o" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_cc_fail("option `-o` requires a value")
            }
            out = args[i + 1]
            has_out = true
            i += 2
        } else if stage1_toolchain_c_list_contains(opt_flags, a) then {
            opt = a
            i += 1
        } else if a == "-O" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_cc_fail("option `-O` requires a value")
            }
            let v = args[i + 1]
            if v == "0" or v == "1" or v == "2" or v == "3" or v == "s" or v == "z" then {
                opt = "-O" + v
                i += 2
            } else {
                stage1_toolchain_c_cc_fail("invalid optimization level `" + v + "` (expected 0, 1, 2, 3, s, or z)")
            }
        } else if stage1_toolchain_c_list_contains(debug_flags, a) then {
            if a != "-g0" then {
                debug = true
            }
            passthrough.push(a)
            i += 1
        } else if a == "-I" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_cc_fail("option `-I` requires a value")
            }
            includes.push("-I")
            includes.push(args[i + 1])
            i += 2
        } else if a == "-D" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_cc_fail("option `-D` requires a value")
            }
            defines.push("-D")
            defines.push(args[i + 1])
            i += 2
        } else if a == "-U" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_cc_fail("option `-U` requires a value")
            }
            undefs.push("-U")
            undefs.push(args[i + 1])
            i += 2
        } else if a == "-L" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_cc_fail("option `-L` requires a value")
            }
            libdirs.push("-L")
            libdirs.push(args[i + 1])
            i += 2
        } else if a == "-l" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_cc_fail("option `-l` requires a value")
            }
            libs.push("-l")
            libs.push(args[i + 1])
            i += 2
        } else if stage1_toolchain_c_list_contains(warn_flags, a) then {
            warnings.push(a)
            i += 1
        } else if a == "-std" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_cc_fail("option `-std` requires a value")
            }
            std = "-std=" + args[i + 1]
            i += 2
        } else if a == "--target" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_cc_fail("option `--target` requires a value")
            }
            target = args[i + 1]
            i += 2
        } else if a == "-x" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_cc_fail("option `-x` requires a value")
            }
            lang = args[i + 1]
            i += 2
        } else if a == "--cc" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_cc_fail("option `--cc` requires a value")
            }
            cc = args[i + 1]
            i += 2
        } else if a == "-n" or a == "--dry-run" then {
            dry_run = true
            i += 1
        } else if a == "-v" or a == "--verbose" then {
            verbose = true
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if stage1_toolchain_c_list_contains(bool_flags, a) then {
            passthrough.push(a)
            i += 1
        } else if strings.starts_with(a, "-std=") then {
            std = a
            i += 1
        } else if strings.starts_with(a, "--target=") then {
            target = a[from 9 until a.length()]
            i += 1
        } else if strings.starts_with(a, "-I") and a.length() > 2 then {
            includes.push("-I")
            includes.push(a[from 2 until a.length()])
            i += 1
        } else if strings.starts_with(a, "-D") and a.length() > 2 then {
            defines.push("-D")
            defines.push(a[from 2 until a.length()])
            i += 1
        } else if strings.starts_with(a, "-U") and a.length() > 2 then {
            undefs.push("-U")
            undefs.push(a[from 2 until a.length()])
            i += 1
        } else if strings.starts_with(a, "-L") and a.length() > 2 then {
            libdirs.push("-L")
            libdirs.push(a[from 2 until a.length()])
            i += 1
        } else if strings.starts_with(a, "-l") and a.length() > 2 then {
            libs.push("-l")
            libs.push(a[from 2 until a.length()])
            i += 1
        } else if strings.starts_with(a, "-march=") or strings.starts_with(a, "-mtune=") or strings.starts_with(a, "-mcpu=") or strings.starts_with(a, "-fvisibility=") then {
            passthrough.push(a)
            i += 1
        } else if strings.starts_with(a, "-W") then {
            warnings.push(a)
            i += 1
        } else if strings.starts_with(a, "-f") then {
            passthrough.push(a)
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_c_cc_fail("unknown option `" + a + "`")
        } else {
            inputs.push(a)
            i += 1
        }
    }
    let tokens = strings.fields(cc)
    let mutable prog = "cc"
    let mutable pre: [string] = []
    if tokens.length() > 0 then {
        prog = tokens[0]
        let mutable ti = 1
        while ti < tokens.length() {
            pre.push(tokens[ti])
            ti += 1
        }
    }
    if want_version then {
        let mutable argv: [string] = []
        let mutable ai = 0
        while ai < pre.length() {
            argv.push(pre[ai])
            ai += 1
        }
        argv.push("--version")
        let code = stage1_toolchain_util_forward("cc", "C compiler version", "X_CC", prog, argv)
        os.exit(code)
    }
    if inputs.length() == 0 then {
        stage1_toolchain_c_cc_fail("missing input file")
    }
    let mutable argv: [string] = []
    let mutable ai = 0
    while ai < pre.length() {
        argv.push(pre[ai])
        ai += 1
    }
    if target != "" then {
        argv.push("--target")
        argv.push(target)
    }
    if std != "" then {
        argv.push(std)
    }
    if opt != "" then {
        argv.push(opt)
    }
    if debug then {
        argv.push("-g")
    }
    let mutable wi = 0
    while wi < warnings.length() {
        argv.push(warnings[wi])
        wi += 1
    }
    let env_flags = stage1_toolchain_c_cc_env_flags()
    let mutable ei = 0
    while ei < env_flags.length() {
        argv.push(env_flags[ei])
        ei += 1
    }
    let mutable ii = 0
    while ii < includes.length() {
        argv.push(includes[ii])
        ii += 1
    }
    let mutable di = 0
    while di < defines.length() {
        argv.push(defines[di])
        di += 1
    }
    let mutable ui = 0
    while ui < undefs.length() {
        argv.push(undefs[ui])
        ui += 1
    }
    if lang != "" then {
        argv.push("-x")
        argv.push(lang)
    }
    let mutable pi = 0
    while pi < passthrough.length() {
        argv.push(passthrough[pi])
        pi += 1
    }
    if mode != "" then {
        argv.push(mode)
    }
    let mutable in_i = 0
    while in_i < inputs.length() {
        argv.push(inputs[in_i])
        in_i += 1
    }
    if has_out then {
        argv.push("-o")
        argv.push(out)
    }
    let mutable li = 0
    while li < libdirs.length() {
        argv.push(libdirs[li])
        li += 1
    }
    let mutable lj = 0
    while lj < libs.length() {
        argv.push(libs[lj])
        lj += 1
    }
    let line = stage1_toolchain_util_command_line(prog, argv)
    if json then {
        if dry_run then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("command", stage1_toolchain_util_json_string(line))]))
            os.exit(0)
        }
        let code = stage1_toolchain_util_forward("cc", "C compiler", "X_CC", prog, argv)
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(code == 0)), ("command", stage1_toolchain_util_json_string(line)), ("exit_code", stage1_toolchain_util_json_int(code))]))
        os.exit(code)
    }
    if dry_run or verbose then {
        stage1_toolchain_util_write_stdout(line + "\n")
    }
    if dry_run then {
        os.exit(0)
    }
    let code = stage1_toolchain_util_forward("cc", "C compiler", "X_CC", prog, argv)
    os.exit(code)
}

// ---------------------------------------------------------------- x ar

function stage1_toolchain_c_ar_help() -> string {
    return `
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
  -o <dir>          Extraction directory for x
  --json            Machine-readable output (t/x/s)
  -v, --verbose     Verbose output
  --thin            Rejected: thin archives are not supported
  --deterministic   Deterministic archive (zero timestamps/owners; default)
`
}

function stage1_toolchain_c_ar_fail(message: string) {
    stage1_toolchain_util_write_stderr("x ar: " + message + "\n" + stage1_toolchain_c_ar_help() + "\n")
    os.exit(2)
}

function stage1_toolchain_c_ar_is_modifier(ch: character) -> boolean {
    let code = ch as integer
    return code == 114 or code == 99 or code == 115 or code == 116 or code == 120 or code == 112 or code == 100 or code == 113 or code == 117 or code == 118 or code == 68 or code == 85 or code == 111 or code == 102 or code == 97 or code == 98 or code == 105 or code == 78 or code == 80 or code == 84 or code == 108 or code == 109 or code == 83
}

function stage1_toolchain_c_ar_all_modifiers(text: string) -> boolean {
    let mutable i = 0
    while i < text.length() {
        if not stage1_toolchain_c_ar_is_modifier(text[i]) then {
            return false
        }
        i += 1
    }
    return text.length() > 0
}

function stage1_toolchain_c_ar_read_archive(archive: string) -> [Stage1ToolchainObjArMember] {
    if not filesystem.is_file(archive) then {
        stage1_toolchain_util_fail_io("ar", archive + ": No such file or directory")
    }
    when stage1_toolchain_util_read_bytes(archive) is {
        Result.ok(value: data) => {
            when stage1_toolchain_obj.parse_archive(data) is {
                Option.some(value: ms) => {
                    return ms
                }
                Option.none => {
                    stage1_toolchain_util_fail_io("ar", archive + ": file format not recognized")
                }
            }
        }
        Result.error(problem: message) => {
            stage1_toolchain_util_fail_io("ar", message)
        }
    }
    return []
}

function stage1_toolchain_c_ar_write_archive(archive: string, ms: [Stage1ToolchainObjArMember], deterministic: boolean) {
    let data = stage1_toolchain_obj.build_archive(ms, deterministic, true)
    when stage1_toolchain_util_write_bytes(archive, data) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            stage1_toolchain_util_fail_io("ar", message)
        }
    }
}

function stage1_toolchain_c_ar_main(args: [string]) {
    let mutable op = ""
    let mutable archive = ""
    let mutable has_archive = false
    let mutable members: [string] = []
    let mutable outdir = ""
    let mutable has_outdir = false
    let mutable json = false
    let mutable verbose = false
    let mutable deterministic = true
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_c_ar_help())
            os.exit(0)
        } else if a == "-V" or a == "--version" then {
            stage1_toolchain_util_write_stdout("x ar 0.1.0 (X native archive tool)\n")
            os.exit(0)
        } else if a == "--json" then {
            json = true
            i += 1
        } else if a == "-v" or a == "--verbose" then {
            verbose = true
            i += 1
        } else if a == "--deterministic" then {
            deterministic = true
            i += 1
        } else if a == "--thin" then {
            stage1_toolchain_c_ar_fail("thin archives are not supported")
        } else if a == "--output" or a == "-o" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_ar_fail("option `" + a + "` requires a value")
            }
            outdir = args[i + 1]
            has_outdir = true
            i += 2
        } else if strings.starts_with(a, "--output=") then {
            outdir = a[from 9 until a.length()]
            has_outdir = true
            i += 1
        } else if strings.starts_with(a, "--") then {
            stage1_toolchain_c_ar_fail("unknown option `" + a + "`")
        } else if op == "" and (strings.starts_with(a, "-") or (not filesystem.is_file(a) and not filesystem.is_directory(a) and stage1_toolchain_c_ar_all_modifiers(a))) then {
            let mutable body = a
            if strings.starts_with(a, "-") then {
                body = a[from 1 until a.length()]
            }
            let mutable bi = 0
            while bi < body.length() {
                let ch = body[bi]
                if not stage1_toolchain_c_ar_is_modifier(ch) then {
                    stage1_toolchain_c_ar_fail("invalid ar modifier `" + string(ch) + "`")
                }
                let code = ch as integer
                if code == 118 then {
                    verbose = true
                } else if code == 68 then {
                    deterministic = true
                } else if code == 85 then {
                    deterministic = false
                } else if code == 114 or code == 99 or code == 115 or code == 116 or code == 120 or code == 112 or code == 100 or code == 113 then {
                    if op == "" then {
                        op = string(ch)
                    }
                }
                bi += 1
            }
            i += 1
        } else if not has_archive then {
            archive = a
            has_archive = true
            i += 1
        } else {
            members.push(a)
            i += 1
        }
    }
    if op == "" then {
        stage1_toolchain_c_ar_fail("missing operation (expected rcs, t, x, p, d, s, or q)")
    }
    if not has_archive then {
        stage1_toolchain_c_ar_fail("missing archive file")
    }
    if op == "r" or op == "q" then {
        if members.length() == 0 then {
            stage1_toolchain_c_ar_fail("no members specified")
        }
        let mutable ms: [Stage1ToolchainObjArMember] = []
        if filesystem.is_file(archive) then {
            when stage1_toolchain_util_read_bytes(archive) is {
                Result.ok(value: data) => {
                    when stage1_toolchain_obj.parse_archive(data) is {
                        Option.some(value: existing) => {
                            ms = existing
                        }
                        Option.none => { }
                    }
                }
                Result.error(problem: _) => { }
            }
        }
        let mutable mi = 0
        while mi < members.length() {
            let p = members[mi]
            if not filesystem.is_file(p) then {
                stage1_toolchain_util_fail_io("ar", p + ": No such file or directory")
            }
            when stage1_toolchain_util_read_bytes(p) is {
                Result.ok(value: data) => {
                    let name = stage1_toolchain_util_basename(p)
                    let m = Stage1ToolchainObjArMember(am_name: name, am_data: data, am_mtime: 0, am_mode: 0o644, am_uid: 0, am_gid: 0)
                    if op == "q" then {
                        ms.push(m)
                    } else {
                        let mutable replaced = false
                        let mutable k = 0
                        while k < ms.length() {
                            if ms[k].am_name == name then {
                                ms[k] = m
                                replaced = true
                            }
                            k += 1
                        }
                        if not replaced then {
                            ms.push(m)
                        }
                    }
                    if verbose then {
                        stage1_toolchain_util_write_stdout("a - " + name + "\n")
                    }
                }
                Result.error(problem: message) => {
                    stage1_toolchain_util_fail_io("ar", message)
                }
            }
            mi += 1
        }
        stage1_toolchain_c_ar_write_archive(archive, ms, deterministic)
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("archive", stage1_toolchain_util_json_string(archive)), ("members", stage1_toolchain_util_json_int(ms.length()))]))
        }
        os.exit(0)
    } else if op == "t" then {
        let ms = stage1_toolchain_c_ar_read_archive(archive)
        if json then {
            let mutable names: [string] = []
            let mutable k = 0
            while k < ms.length() {
                names.push(ms[k].am_name)
                k += 1
            }
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("archive", stage1_toolchain_util_json_string(archive)), ("members", stage1_toolchain_util_json_strings(names))]))
        } else {
            let mutable k = 0
            while k < ms.length() {
                stage1_toolchain_util_write_stdout(ms[k].am_name + "\n")
                k += 1
            }
        }
        os.exit(0)
    } else if op == "s" then {
        let ms = stage1_toolchain_c_ar_read_archive(archive)
        stage1_toolchain_c_ar_write_archive(archive, ms, deterministic)
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("archive", stage1_toolchain_util_json_string(archive)), ("members", stage1_toolchain_util_json_int(ms.length()))]))
        }
        os.exit(0)
    } else if op == "x" then {
        let ms = stage1_toolchain_c_ar_read_archive(archive)
        let mutable dir = "."
        if has_outdir then {
            dir = outdir
            if not filesystem.is_directory(dir) then {
                when filesystem.create_directories(dir) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: _) => { }
                }
            }
        }
        let mutable extracted: [string] = []
        let mutable k = 0
        while k < ms.length() {
            let m = ms[k]
            let mutable selected = members.length() == 0
            let mutable mi = 0
            while mi < members.length() {
                if members[mi] == m.am_name then {
                    selected = true
                }
                mi += 1
            }
            if selected then {
                let target = stage1_toolchain_util_join_path(dir, m.am_name)
                when stage1_toolchain_util_write_bytes(target, m.am_data) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: message) => {
                        stage1_toolchain_util_fail_io("ar", message)
                    }
                }
                extracted.push(m.am_name)
                if verbose then {
                    stage1_toolchain_util_write_stdout("x - " + m.am_name + "\n")
                }
            }
            k += 1
        }
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("extracted", stage1_toolchain_util_json_strings(extracted))]))
        }
        os.exit(0)
    } else if op == "p" then {
        let ms = stage1_toolchain_c_ar_read_archive(archive)
        let mutable k = 0
        while k < ms.length() {
            let m = ms[k]
            let mutable selected = members.length() == 0
            let mutable mi = 0
            while mi < members.length() {
                if members[mi] == m.am_name then {
                    selected = true
                }
                mi += 1
            }
            if selected then {
                when io.write_all(io.stdout(), m.am_data) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: _) => { }
                }
            }
            k += 1
        }
        os.exit(0)
    } else if op == "d" then {
        if members.length() == 0 then {
            stage1_toolchain_c_ar_fail("no members specified")
        }
        let ms = stage1_toolchain_c_ar_read_archive(archive)
        let mutable kept: [Stage1ToolchainObjArMember] = []
        let mutable k = 0
        while k < ms.length() {
            let m = ms[k]
            let mutable drop = false
            let mutable mi = 0
            while mi < members.length() {
                if members[mi] == m.am_name then {
                    drop = true
                }
                mi += 1
            }
            if not drop then {
                kept.push(m)
            }
            k += 1
        }
        stage1_toolchain_c_ar_write_archive(archive, kept, deterministic)
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("members", stage1_toolchain_util_json_int(kept.length()))]))
        }
        os.exit(0)
    } else {
        stage1_toolchain_c_ar_fail("unsupported operation `" + op + "`")
    }
}

// ---------------------------------------------------------------- x nm

function stage1_toolchain_c_nm_help() -> string {
    return `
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
`
}

function stage1_toolchain_c_nm_fail(message: string) {
    stage1_toolchain_util_write_stderr("x nm: " + message + "\n" + stage1_toolchain_c_nm_help() + "\n")
    os.exit(2)
}

function stage1_toolchain_c_nm_less_name(a: Stage1ToolchainObjNmEntry, b: Stage1ToolchainObjNmEntry) -> boolean {
    return a.n_name < b.n_name
}

function stage1_toolchain_c_nm_less_addr(a: Stage1ToolchainObjNmEntry, b: Stage1ToolchainObjNmEntry) -> boolean {
    return a.n_address < b.n_address
}

function stage1_toolchain_c_nm_less_size(a: Stage1ToolchainObjNmEntry, b: Stage1ToolchainObjNmEntry) -> boolean {
    return a.n_size > b.n_size
}

function stage1_toolchain_c_nm_main(args: [string]) {
    let mutable show_debug = false
    let mutable extern_only = false
    let mutable undefined_only = false
    let mutable defined_only = false
    let mutable numeric_sort = false
    let mutable no_sort = false
    let mutable print_size = false
    let mutable size_sort = false
    let mutable demangle = false
    let mutable dynamic = false
    let mutable just_names = false
    let mutable print_file = false
    let mutable quiet = false
    let mutable json = false
    let mutable files: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_c_nm_help())
            os.exit(0)
        } else if a == "-V" or a == "--version" then {
            stage1_toolchain_util_write_stdout("x nm 0.1.0 (X native symbol reader)\n")
            os.exit(0)
        } else if a == "-a" or a == "--debug-syms" then {
            show_debug = true
            i += 1
        } else if a == "-g" or a == "--extern-only" then {
            extern_only = true
            i += 1
        } else if a == "-u" or a == "--undefined-only" then {
            undefined_only = true
            i += 1
        } else if a == "-U" or a == "--defined-only" then {
            defined_only = true
            i += 1
        } else if a == "-n" or a == "--numeric-sort" then {
            numeric_sort = true
            i += 1
        } else if a == "-p" or a == "--no-sort" then {
            no_sort = true
            i += 1
        } else if a == "-S" or a == "--print-size" then {
            print_size = true
            i += 1
        } else if a == "--size-sort" then {
            size_sort = true
            i += 1
        } else if a == "-C" or a == "--demangle" then {
            demangle = true
            i += 1
        } else if a == "--no-demangle" then {
            demangle = false
            i += 1
        } else if a == "-D" or a == "--dynamic" then {
            dynamic = true
            i += 1
        } else if a == "-j" or a == "--just-symbols" then {
            just_names = true
            i += 1
        } else if a == "-A" or a == "-o" or a == "--print-file-name" then {
            print_file = true
            i += 1
        } else if a == "--quiet" then {
            quiet = true
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_c_nm_fail("unknown option `" + a + "`")
        } else {
            files.push(a)
            i += 1
        }
    }
    if files.length() == 0 then {
        stage1_toolchain_c_nm_fail("missing input file")
    }
    let mutable all_json: [string] = []
    let mutable exit_code = 0
    let mutable fi = 0
    while fi < files.length() {
        let file = files[fi]
        let mutable have_data = false
        let mutable data = bytes.new(0)
        when stage1_toolchain_util_read_bytes(file) is {
            Result.ok(value: d) => {
                data = d
                have_data = true
            }
            Result.error(problem: message) => {
                stage1_toolchain_util_write_stderr("x nm: " + message + "\n")
                exit_code = 2
            }
        }
        if have_data then {
            let is_archive = stage1_toolchain_obj.is_archive(data)
            let mutable labels: [string] = []
            let mutable blobs: [Bytes] = []
            if is_archive then {
                when stage1_toolchain_obj.parse_archive(data) is {
                    Option.some(value: ms) => {
                        let mutable mi = 0
                        while mi < ms.length() {
                            labels.push(file + ":" + ms[mi].am_name)
                            blobs.push(ms[mi].am_data)
                            mi += 1
                        }
                    }
                    Option.none => {
                        stage1_toolchain_util_write_stderr("x nm: " + file + ": malformed archive\n")
                        exit_code = 1
                    }
                }
            } else {
                labels.push(file)
                blobs.push(data)
            }
            let mutable bi = 0
            while bi < blobs.length() {
                let label = labels[bi]
                let blob = blobs[bi]
                let res = stage1_toolchain_obj.nm_entries(blob, dynamic)
                when res.nm_format is {
                    Stage1ToolchainObjFormat.tof_unknown => {
                        stage1_toolchain_util_write_stderr("x nm: " + label + ": file format not recognized\n")
                        exit_code = 1
                    }
                    _ => {
                        let mutable entries: [Stage1ToolchainObjNmEntry] = []
                        let mutable ei = 0
                        while ei < res.nm_entries.length() {
                            let e = res.nm_entries[ei]
                            let mutable keep = true
                            if undefined_only and e.n_defined then {
                                keep = false
                            }
                            if defined_only and not e.n_defined then {
                                keep = false
                            }
                            if extern_only and not e.n_global then {
                                keep = false
                            }
                            if not show_debug and e.n_debug then {
                                keep = false
                            }
                            if keep then {
                                entries.push(e)
                            }
                            ei += 1
                        }
                        if not no_sort then {
                            if size_sort then {
                                sort.sort_by(entries, stage1_toolchain_c_nm_less_size)
                            } else if numeric_sort then {
                                sort.sort_by(entries, stage1_toolchain_c_nm_less_addr)
                            } else {
                                sort.sort_by(entries, stage1_toolchain_c_nm_less_name)
                            }
                        }
                        if json then {
                            let mutable items: [string] = []
                            let mutable k = 0
                            while k < entries.length() {
                                let e = entries[k]
                                let mutable display = e.n_name
                                if demangle then {
                                    display = stage1_toolchain_util_demangle_itanium(e.n_name)
                                }
                                items.push(stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(display)), ("type", stage1_toolchain_util_json_string(string(e.n_type))), ("address", stage1_toolchain_util_json_string(stage1_toolchain_util_hex_lower(e.n_address))), ("size", stage1_toolchain_util_json_int(e.n_size)), ("section", stage1_toolchain_util_json_string(e.n_section)), ("defined", stage1_toolchain_util_json_bool(e.n_defined)), ("global", stage1_toolchain_util_json_bool(e.n_global))]))
                                k += 1
                            }
                            all_json.push(stage1_toolchain_util_json_object([("file", stage1_toolchain_util_json_string(label)), ("format", stage1_toolchain_util_json_string(stage1_toolchain_obj_format_name(res.nm_format))), ("symbols", stage1_toolchain_util_json_array(items))]))
                        } else {
                            if not quiet and not just_names then {
                                stage1_toolchain_util_write_stdout("\n" + label + ":\n")
                            }
                            let mutable k = 0
                            while k < entries.length() {
                                let e = entries[k]
                                let mutable display = e.n_name
                                if demangle then {
                                    display = stage1_toolchain_util_demangle_itanium(e.n_name)
                                }
                                if just_names then {
                                    stage1_toolchain_util_write_stdout(display + "\n")
                                } else {
                                    let mutable prefix = ""
                                    if print_file then {
                                        prefix = label + ": "
                                    }
                                    let mutable addr = "                "
                                    if e.n_defined then {
                                        addr = stage1_toolchain_util_hex64(e.n_address)
                                    }
                                    if print_size then {
                                        stage1_toolchain_util_write_stdout(prefix + addr + " " + string(e.n_type) + " " + display + " " + stage1_toolchain_util_hex64(e.n_size) + "\n")
                                    } else {
                                        stage1_toolchain_util_write_stdout(prefix + addr + " " + string(e.n_type) + " " + display + "\n")
                                    }
                                }
                                k += 1
                            }
                        }
                    }
                }
                bi += 1
            }
        }
        fi += 1
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(exit_code == 0)), ("files", stage1_toolchain_util_json_array(all_json))]))
    }
    os.exit(exit_code)
}

// ---------------------------------------------------------------- x objdump

function stage1_toolchain_c_objdump_help() -> string {
    return `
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

Note: -h alone prints this help; -h <file> prints section headers.
`
}

function stage1_toolchain_c_objdump_fail(message: string) {
    stage1_toolchain_util_write_stderr("x objdump: " + message + "\n" + stage1_toolchain_c_objdump_help() + "\n")
    os.exit(2)
}

function stage1_toolchain_c_objdump_main(args: [string]) {
    let mutable want_headers = false
    let mutable want_syms = false
    let mutable want_disasm = false
    let mutable want_disasm_all = false
    let mutable want_file_headers = false
    let mutable want_all = false
    let mutable section_filter = ""
    let mutable has_section_filter = false
    let mutable json = false
    let mutable files: [string] = []
    let mutable help = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "--help" then {
            help = true
            i += 1
        } else if a == "-V" or a == "--version" then {
            stage1_toolchain_util_write_stdout("x objdump 0.1.0 (X native object inspector)\n")
            os.exit(0)
        } else if a == "-h" then {
            if i + 1 >= args.length() then {
                help = true
                i += 1
            } else {
                want_headers = true
                i += 1
            }
        } else if a == "--section-headers" or a == "--headers" then {
            want_headers = true
            i += 1
        } else if a == "-t" or a == "--syms" or a == "--symbols" then {
            want_syms = true
            i += 1
        } else if a == "-d" or a == "--disassemble" then {
            want_disasm = true
            i += 1
        } else if a == "-D" or a == "--disassemble-all" then {
            want_disasm_all = true
            i += 1
        } else if a == "-f" or a == "--file-headers" then {
            want_file_headers = true
            i += 1
        } else if a == "-x" or a == "--all-headers" then {
            want_all = true
            i += 1
        } else if a == "-j" or a == "--section" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_objdump_fail("option `-j`/`--section` requires a value")
            }
            section_filter = args[i + 1]
            has_section_filter = true
            i += 2
        } else if strings.starts_with(a, "--section=") then {
            section_filter = a[from 10 until a.length()]
            has_section_filter = true
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_c_objdump_fail("unknown option `" + a + "`")
        } else {
            files.push(a)
            i += 1
        }
    }
    if help or (files.length() == 0 and not want_headers and not want_syms and not want_disasm and not want_disasm_all and not want_file_headers and not want_all) then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_c_objdump_help())
        if help then {
            os.exit(0)
        }
        os.exit(2)
    }
    if files.length() == 0 then {
        stage1_toolchain_c_objdump_fail("missing input file")
    }
    if want_all then {
        want_headers = true
        want_syms = true
        want_file_headers = true
    }
    let mutable exit_code = 0
    let mutable json_files: [string] = []
    let mutable fi = 0
    while fi < files.length() {
        let file = files[fi]
        let mutable have_data = false
        let mutable data = bytes.new(0)
        when stage1_toolchain_util_read_bytes(file) is {
            Result.ok(value: d) => {
                data = d
                have_data = true
            }
            Result.error(problem: message) => {
                stage1_toolchain_util_write_stderr("x objdump: " + message + "\n")
                exit_code = 2
            }
        }
        if have_data then {
            let mutable labels: [string] = []
            let mutable blobs: [Bytes] = []
            if stage1_toolchain_obj.is_archive(data) then {
                when stage1_toolchain_obj.parse_archive(data) is {
                    Option.some(value: ms) => {
                        let mutable mi = 0
                        while mi < ms.length() {
                            labels.push(file + ":" + ms[mi].am_name)
                            blobs.push(ms[mi].am_data)
                            mi += 1
                        }
                    }
                    Option.none => {
                        stage1_toolchain_util_write_stderr("x objdump: " + file + ": malformed archive\n")
                        exit_code = 1
                    }
                }
            } else {
                labels.push(file)
                blobs.push(data)
            }
            let mutable bi = 0
            while bi < blobs.length() {
                let label = labels[bi]
                let blob = blobs[bi]
                let fmt = stage1_toolchain_obj.detect_format(blob)
                when fmt is {
                    Stage1ToolchainObjFormat.tof_unknown => {
                        stage1_toolchain_util_write_stderr("x objdump: " + label + ": file format not recognized\n")
                        exit_code = 1
                    }
                    _ => {
                        let mutable sections_json: [string] = []
                        let mutable symbols_json: [string] = []
                        let mutable disasm_json: [string] = []
                        let mutable text_out = new_string_builder()
                        let mutable fmt_label = "elf64-x86-64"
                        let mutable is_coff = false
                        when fmt is {
                            Stage1ToolchainObjFormat.tof_coff => {
                                fmt_label = "coff-x86-64"
                                is_coff = true
                            }
                            _ => { }
                        }
                        text_out.append("\n" + label + ":     file format " + fmt_label + "\n")
                        let mutable sec_names: [string] = []
                        let mutable sec_sizes: [integer] = []
                        let mutable sec_addrs: [integer] = []
                        let mutable sec_offs: [integer] = []
                        let mutable sec_flags: [integer] = []
                        let mutable sec_exec: [boolean] = []
                        let mutable sec_bss: [boolean] = []
                        let mutable sym_entries: [Stage1ToolchainObjNmEntry] = []
                        if is_coff then {
                            when stage1_toolchain_obj.parse_coff(blob) is {
                                Option.some(value: co) => {
                                    let mutable k = 0
                                    while k < co.co_sections.length() {
                                        let s = co.co_sections[k]
                                        sec_names.push(s.cs_name)
                                        sec_sizes.push(s.cs_rawsize)
                                        sec_addrs.push(s.cs_vaddr)
                                        sec_offs.push(s.cs_rawptr)
                                        sec_flags.push(s.cs_chars)
                                        sec_exec.push((s.cs_chars & 0x20000000) != 0)
                                        sec_bss.push((s.cs_chars & 0x80) != 0)
                                        sections_json.push(stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(s.cs_name)), ("size", stage1_toolchain_util_json_int(s.cs_rawsize)), ("vaddr", stage1_toolchain_util_json_string(stage1_toolchain_util_hex_lower(s.cs_vaddr))), ("flags", stage1_toolchain_util_json_string(stage1_toolchain_util_hex_lower(s.cs_chars)))]))
                                        k += 1
                                    }
                                    sym_entries = stage1_toolchain_obj_coff_nm_entries(co)
                                    if want_file_headers then {
                                        text_out.append("architecture: i386:x86-64, flags 0x00000000:\n")
                                        text_out.append("start address 0x0000000000000000\n")
                                        text_out.append("Sections: " + string(co.co_sections.length()) + ", Symbols: " + string(co.co_symbols.length()) + "\n")
                                    }
                                }
                                Option.none => { }
                            }
                        } else {
                            when stage1_toolchain_obj.parse_elf(blob) is {
                                Option.some(value: eo) => {
                                    let mutable k = 0
                                    while k < eo.eo_sections.length() {
                                        let s = eo.eo_sections[k]
                                        sec_names.push(s.es_name)
                                        sec_sizes.push(s.es_size)
                                        sec_addrs.push(s.es_addr)
                                        sec_offs.push(s.es_offset)
                                        sec_flags.push(s.es_flags)
                                        sec_exec.push((s.es_flags & 4) != 0)
                                        sec_bss.push(s.es_type == 8)
                                        sections_json.push(stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(s.es_name)), ("size", stage1_toolchain_util_json_int(s.es_size)), ("vaddr", stage1_toolchain_util_json_string(stage1_toolchain_util_hex_lower(s.es_addr))), ("flags", stage1_toolchain_util_json_string(stage1_toolchain_util_hex_lower(s.es_flags)))]))
                                        k += 1
                                    }
                                    sym_entries = stage1_toolchain_obj_elf_nm_entries(eo, eo.eo_symbols)
                                    if want_file_headers then {
                                        let mutable kind = "other"
                                        if eo.eo_type == 1 then {
                                            kind = "REL (Relocatable file)"
                                        } else if eo.eo_type == 2 then {
                                            kind = "EXEC (Executable file)"
                                        } else if eo.eo_type == 3 then {
                                            kind = "DYN (Shared object file)"
                                        }
                                        text_out.append("architecture: i386:x86-64, flags 0x00000000:\n")
                                        text_out.append("start address 0x" + stage1_toolchain_util_hex_lower(eo.eo_entry) + "\n")
                                        text_out.append("type: " + kind + ", machine: 0x" + stage1_toolchain_util_hex_lower(eo.eo_machine) + ", sections: " + string(eo.eo_sections.length()) + "\n")
                                    }
                                }
                                Option.none => { }
                            }
                        }
                        let mutable si = 0
                        while si < sym_entries.length() {
                            let e = sym_entries[si]
                            symbols_json.push(stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(e.n_name)), ("type", stage1_toolchain_util_json_string(string(e.n_type))), ("address", stage1_toolchain_util_json_string(stage1_toolchain_util_hex_lower(e.n_address))), ("section", stage1_toolchain_util_json_string(e.n_section))]))
                            si += 1
                        }
                        if want_headers then {
                            text_out.append("\nSections:\nIdx Name          Size      VMA               File off  Algn\n")
                            let mutable k = 0
                            while k < sec_names.length() {
                                let mutable kind = "DATA"
                                if sec_exec[k] then {
                                    kind = "CODE"
                                } else if sec_bss[k] then {
                                    kind = "BSS"
                                }
                                text_out.append(stage1_toolchain_util_pad_left(string(k), 3, " ") + " " + stage1_toolchain_util_pad_right(sec_names[k], 13, " ") + " " + stage1_toolchain_util_hex32(sec_sizes[k]) + "  " + stage1_toolchain_util_hex64(sec_addrs[k]) + "  " + stage1_toolchain_util_hex32(sec_offs[k]) + "  " + kind + "\n")
                                k += 1
                            }
                        }
                        if want_syms then {
                            text_out.append("\nSYMBOL TABLE:\n")
                            let mutable k = 0
                            while k < sym_entries.length() {
                                let e = sym_entries[k]
                                let mutable addr = "                "
                                if e.n_defined then {
                                    addr = stage1_toolchain_util_hex64(e.n_address)
                                }
                                text_out.append(addr + " " + string(e.n_type) + " " + e.n_name + "\n")
                                k += 1
                            }
                        }
                        if want_disasm or want_disasm_all then {
                            let mutable k = 0
                            while k < sec_names.length() {
                                let mutable ok = want_disasm_all
                                if not ok and sec_exec[k] then {
                                    ok = true
                                }
                                if has_section_filter and sec_names[k] != section_filter then {
                                    ok = false
                                }
                                if ok and sec_sizes[k] > 0 and sec_offs[k] + sec_sizes[k] <= bytes.length(blob) then {
                                    let code = bytes.slice(blob, sec_offs[k], sec_offs[k] + sec_sizes[k])
                                    let insns = stage1_toolchain_obj.disassemble_x64(sec_addrs[k], code)
                                    text_out.append("\nDisassembly of section " + sec_names[k] + ":\n\n")
                                    let mutable items: [string] = []
                                    let mutable ii = 0
                                    while ii < insns.length() {
                                        let ins = insns[ii]
                                        text_out.append(stage1_toolchain_util_pad_left(stage1_toolchain_util_hex_lower(sec_addrs[k] + ins.di_offset), 8, " ") + ":\t" + stage1_toolchain_util_pad_right(ins.di_hex, 24, " ") + "\t" + ins.di_text + "\n")
                                        items.push(stage1_toolchain_util_json_object([("offset", stage1_toolchain_util_json_string(stage1_toolchain_util_hex_lower(ins.di_offset))), ("bytes", stage1_toolchain_util_json_string(ins.di_hex)), ("text", stage1_toolchain_util_json_string(ins.di_text))]))
                                        ii += 1
                                    }
                                    disasm_json.push(stage1_toolchain_util_json_object([("section", stage1_toolchain_util_json_string(sec_names[k])), ("instructions", stage1_toolchain_util_json_array(items))]))
                                }
                                k += 1
                            }
                        }
                        if json then {
                            json_files.push(stage1_toolchain_util_json_object([("file", stage1_toolchain_util_json_string(label)), ("format", stage1_toolchain_util_json_string(stage1_toolchain_obj_format_name(fmt))), ("sections", stage1_toolchain_util_json_array(sections_json)), ("symbols", stage1_toolchain_util_json_array(symbols_json)), ("disassembly", stage1_toolchain_util_json_array(disasm_json))]))
                        } else {
                            stage1_toolchain_util_write_stdout(text_out.to_string())
                        }
                    }
                }
                bi += 1
            }
        }
        fi += 1
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(exit_code == 0)), ("files", stage1_toolchain_util_json_array(json_files))]))
    }
    os.exit(exit_code)
}

// ---------------------------------------------------------------- x strip

function stage1_toolchain_c_strip_help() -> string {
    return `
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
`
}

function stage1_toolchain_c_strip_fail(message: string) {
    stage1_toolchain_util_write_stderr("x strip: " + message + "\n" + stage1_toolchain_c_strip_help() + "\n")
    os.exit(2)
}

function stage1_toolchain_c_strip_main(args: [string]) {
    let mutable strip_all = false
    let mutable out = ""
    let mutable has_out = false
    let mutable json = false
    let mutable keep_sections: [string] = []
    let mutable files: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_c_strip_help())
            os.exit(0)
        } else if a == "-V" or a == "--version" then {
            stage1_toolchain_util_write_stdout("x strip 0.1.0 (X native object stripper)\n")
            os.exit(0)
        } else if a == "-g" or a == "-S" or a == "--strip-debug" then {
            strip_all = false
            i += 1
        } else if a == "-s" or a == "--strip-all" then {
            strip_all = true
            i += 1
        } else if a == "-o" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_c_strip_fail("option `-o` requires a value")
            }
            out = args[i + 1]
            has_out = true
            i += 2
        } else if strings.starts_with(a, "--keep-section=") then {
            keep_sections.push(a[from 15 until a.length()])
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_c_strip_fail("unknown option `" + a + "`")
        } else {
            files.push(a)
            i += 1
        }
    }
    if files.length() == 0 then {
        stage1_toolchain_c_strip_fail("missing input file")
    }
    if has_out and files.length() > 1 then {
        stage1_toolchain_c_strip_fail("option `-o` requires a single input file")
    }
    let mutable results: [string] = []
    let mutable exit_code = 0
    let mutable fi = 0
    while fi < files.length() {
        let file = files[fi]
        let mutable have_data = false
        let mutable data = bytes.new(0)
        when stage1_toolchain_util_read_bytes(file) is {
            Result.ok(value: d) => {
                data = d
                have_data = true
            }
            Result.error(problem: message) => {
                stage1_toolchain_util_write_stderr("x strip: " + message + "\n")
                exit_code = 2
            }
        }
        if have_data then {
            let mutable target = file
            if has_out then {
                target = out
            }
            when stage1_toolchain_obj.strip_object(data, strip_all, keep_sections) is {
                Result.error(problem: message) => {
                    stage1_toolchain_util_write_stderr("x strip: " + file + ": " + message + "\n")
                    exit_code = 1
                }
                Result.ok(value: stripped) => {
                    when stage1_toolchain_util_write_bytes(target, stripped) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: message) => {
                            stage1_toolchain_util_write_stderr("x strip: " + message + "\n")
                            exit_code = 2
                        }
                    }
                    if json then {
                        results.push(stage1_toolchain_util_json_object([("file", stage1_toolchain_util_json_string(file)), ("output", stage1_toolchain_util_json_string(target)), ("before", stage1_toolchain_util_json_int(bytes.length(data))), ("after", stage1_toolchain_util_json_int(bytes.length(stripped)))]))
                    } else {
                        stage1_toolchain_util_write_stdout(file + " -> " + target + " (" + string(bytes.length(data)) + " -> " + string(bytes.length(stripped)) + " bytes)\n")
                    }
                }
            }
        }
        fi += 1
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(exit_code == 0)), ("files", stage1_toolchain_util_json_array(results))]))
    }
    os.exit(exit_code)
}
