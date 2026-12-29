// X stage1 self-hosting compiler: pure-X Zig toolchain driver
// (module stage1_toolchain_zig)
//
// Pure-X mirror of compiler/lib/xcli_toolchain_zig.ml: `x zig <command>`.
// Native commands: init, targets, env (fallback), zen, version (fallback).
// build/build-exe/build-lib/build-obj/test/run/fmt/cc/ar/ast-check/
// translate-c are implemented by the pure-X internal engine.

module stage1_toolchain_zig

import bytes
import filesystem
import os
import path
import strings
import time
import stage1_toolchain_c
import stage1_toolchain_pure
import stage1_toolchain_util

function stage1_toolchain_zig_help() -> string {
    return `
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

Run x zig help <command> or x zig <command> --help for details.
`
}

function stage1_toolchain_zig_cmd_help(sub: string) -> string {
    if sub == "build" then {
        return `
Usage:
  x zig build [steps] [options]

Build project from build.zig.  Options: -Dname[=value] (user options),
--prefix <dir>, --summary <mode>, --verbose, --release=fast|safe|small|tiny,
--debug, --cache-dir <dir>, --global-cache-dir <dir>, -j <n>.  Implemented by the pure-X internal engine; requires build.zig in the current directory.
`
    }
    if sub == "build-exe" then {
        return `
Usage:
  x zig build-exe [options] <source...>

Create an executable from Zig source files.  Common options: -o <path>,
--name <name>, -O Debug|ReleaseSafe|ReleaseFast|ReleaseSmall, -target <t>,
--emit-llvm-ir, -femit-bin[=path], -lc, -l<lib>, -L <dir>, -I <dir>,
--main-mod-path <dir>, -M<name>=<path>.  Implemented by the pure-X internal engine.
`
    }
    if sub == "build-lib" then {
        return `
Usage:
  x zig build-lib [options] <source...>

Create a library from Zig source files.  Common options: -o <path>,
--name <name>, -O <mode>, -target <t>, -dynamic, -static, --emit-llvm-ir,
-lc, -l<lib>, -L <dir>, -I <dir>.  Implemented by the pure-X internal engine.
`
    }
    if sub == "build-obj" then {
        return `
Usage:
  x zig build-obj [options] <source...>

Create an object file from Zig source files.  Common options: -o <path>,
--name <name>, -O <mode>, -target <t>, -femit-asm, -femit-llvm-ir,
-femit-llvm-bc.  Implemented by the pure-X internal engine.
`
    }
    if sub == "test" then {
        return `
Usage:
  x zig test [options] <source...>

Perform build steps and run unit tests.  Common options: --test-filter <s>,
--test-no-exec, -O <mode>, -target <t>, --test-cmd <cmd>, -lc.  Implemented by the pure-X internal engine.
`
    }
    if sub == "test-obj" then {
        return `
Usage:
  x zig test-obj [options] <source...>

Build a test object file from Zig source files without linking.  Common
options: -o <path>, --name <name>, -O <mode>, -target <t>, -femit-bin[=path].
Implemented by the pure-X internal engine.
`
    }
    if sub == "run" then {
        return `
Usage:
  x zig run [options] <source...> [-- args...]

Create an executable and run it.  Arguments after -- are passed to the
program.  Implemented by the pure-X internal engine.
`
    }
    if sub == "fmt" then {
        return `
Usage:
  x zig fmt [options] <file...>

Reformat Zig source files.  Options: --check, --stdin, --ast-check,
--exclude <path>, --color <mode>.  Implemented by the pure-X internal engine.
`
    }
    if sub == "init" then {
        return `
Usage:
  x zig init [options]

Initialize a Zig project in the current directory: creates build.zig,
build.zig.zon and src/main.zig.  Implemented natively in X.  Options:
  --name <name>   Project name (default: directory name)
  -h, --help      Show this help
`
    }
    if sub == "targets" then {
        return `
Usage:
  x zig targets [--json]

List supported targets (architectures, operating systems, ABIs) and CPU
features.  Implemented natively in X; --json prints a JSON object.
`
    }
    if sub == "env" then {
        return `
Usage:
  x zig env

Print Zig environment information (zig_exe, lib_dir, std_dir, version,
target, global_cache_dir).  Implemented natively in X.
`
    }
    if sub == "zen" then {
        return `
Usage:
  x zig zen

Print a random Zig zen line.  Implemented natively in X.
`
    }
    if sub == "cc" then {
        return `
Usage:
  x zig cc [options] <file...>

C compiler driver (pure-X C compiler driver).  See x cc --help for the common
C driver flags supported by x cc.
`
    }
    if sub == "ar" then {
        return `
Usage:
  x zig ar [options] <operation> <archive> [members...]

Archive tool.  Implemented by the pure-X internal object/archive engine
(equivalent to x ar).
`
    }
    if sub == "objdump" then {
        return `
Usage:
  x zig objdump [options] <file...>

Object inspector.  Implemented by the pure-X internal object inspector
(equivalent to x objdump).
`
    }
    if sub == "objcopy" then {
        return `
Usage:
  x zig objcopy [options] <in> <out>

Object copy/transform tool.  Implemented by the pure-X internal object engine.
`
    }
    if sub == "ranlib" then {
        return `
Usage:
  x zig ranlib [options] <archive...>

Archive index tool.  Implemented by the pure-X internal archive engine
(equivalent to x ar s).
`
    }
    if sub == "ast-check" then {
        return `
Usage:
  x zig ast-check [options] <file.zig>

Parse and validate Zig source syntax.  Implemented by the pure-X internal engine.
`
    }
    if sub == "translate-c" then {
        return `
Usage:
  x zig translate-c [options] <file.c>

Convert C code to Zig code.  Implemented by the pure-X internal engine.
`
    }
    if sub == "version" then {
        return `
Usage:
  x zig version

Print the Zig version (the X pure-X toolchain baseline).
`
    }
    return stage1_toolchain_zig_help()
}

function stage1_toolchain_zig_fail(message: string) {
    stage1_toolchain_util_write_stderr("x zig: " + message + "\n" + stage1_toolchain_zig_help() + "\n")
    os.exit(2)
}

function stage1_toolchain_zig_list_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

// ---------------------------------------------------------------- zig init

function stage1_toolchain_zig_fingerprint(name: string) -> string {
    let checksum = stage1_toolchain_util_crc32_string(name)
    let mutable id = (checksum ^ 0x5A5A5A5A) & 0xFFFFFFFF
    if id == 0 or id == 0xFFFFFFFF then {
        id = 1
    }
    return "0x" + stage1_toolchain_util_hex32(checksum) + stage1_toolchain_util_hex32(id)
}

function stage1_toolchain_zig_build_zig(name: string) -> string {
    let mutable out = new_string_builder()
    out.append("const std = @import(\"std\");\n\n")
    out.append("pub fn build(b: *std.Build) void {{\n")
    out.append("    const target = b.standardTargetOptions(.{{}});\n")
    out.append("    const optimize = b.standardOptimizeOption(.{{}});\n\n")
    out.append("    const exe = b.addExecutable(.{{\n")
    out.append("        .name = \"" + name + "\",\n")
    out.append("        .root_module = b.createModule(.{{\n")
    out.append("            .root_source_file = b.path(\"src/main.zig\"),\n")
    out.append("            .target = target,\n")
    out.append("            .optimize = optimize,\n")
    out.append("        }}),\n")
    out.append("    }});\n")
    out.append("    b.installArtifact(exe);\n\n")
    out.append("    const run_cmd = b.addRunArtifact(exe);\n")
    out.append("    run_cmd.step.dependOn(b.getInstallStep());\n")
    out.append("    run_cmd.addPassthruArgs();\n")
    out.append("    const run_step = b.step(\"run\", \"Run the app\");\n")
    out.append("    run_step.dependOn(&run_cmd.step);\n\n")
    out.append("    const unit_tests = b.addTest(.{{\n")
    out.append("        .root_module = b.createModule(.{{\n")
    out.append("            .root_source_file = b.path(\"src/main.zig\"),\n")
    out.append("            .target = target,\n")
    out.append("            .optimize = optimize,\n")
    out.append("        }}),\n")
    out.append("    }});\n")
    out.append("    const run_unit_tests = b.addRunArtifact(unit_tests);\n")
    out.append("    const test_step = b.step(\"test\", \"Run unit tests\");\n")
    out.append("    test_step.dependOn(&run_unit_tests.step);\n")
    out.append("}}\n")
    return out.to_string()
}

function stage1_toolchain_zig_build_zig_zon(name: string) -> string {
    let mutable out = new_string_builder()
    out.append(".{{\n")
    out.append("    .name = ." + name + ",\n")
    out.append("    .version = \"0.0.0\",\n")
    out.append("    .fingerprint = " + stage1_toolchain_zig_fingerprint(name) + ",\n")
    out.append("    .minimum_zig_version = \"0.17.1\",\n")
    out.append("    .dependencies = .{{}},\n")
    out.append("    .paths = .{{\n")
    out.append("        \"build.zig\",\n")
    out.append("        \"build.zig.zon\",\n")
    out.append("        \"src\",\n")
    out.append("    }},\n")
    out.append("}}\n")
    return out.to_string()
}

function stage1_toolchain_zig_main_zig(name: string) -> string {
    let mutable out = new_string_builder()
    out.append("const std = @import(\"std\");\n\n")
    out.append("pub fn main() void {{\n")
    out.append("    std.debug.print(\"hello from " + name + "\\n\", .{{}});\n")
    out.append("}}\n\n")
    out.append("test \"basic\" {{\n")
    out.append("    try std.testing.expect(1 + 1 == 2);\n")
    out.append("}}\n")
    return out.to_string()
}

function stage1_toolchain_zig_init(args: [string]) {
    let mutable name = ""
    let mutable has_name = false
    let mutable json = false
    let mutable minimal = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_zig_cmd_help("init"))
            os.exit(0)
        } else if a == "--json" then {
            json = true
            i += 1
        } else if a == "-m" or a == "--minimal" then {
            minimal = true
            i += 1
        } else if a == "--name" then {
            if i + 1 >= args.length() then {
                stage1_toolchain_zig_fail("option `--name` requires a value")
            }
            name = args[i + 1]
            has_name = true
            i += 2
        } else if strings.starts_with(a, "--name=") then {
            name = a[from 7 until a.length()]
            has_name = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_zig_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_zig_fail("unexpected argument `" + a + "`")
        }
    }
    if not has_name then {
        let mutable cwd = "."
        when os.current_directory() is {
            Result.ok(value: d) => {
                cwd = d
            }
            Result.error(problem: _) => { }
        }
        name = stage1_toolchain_util_sanitize_module_path(stage1_toolchain_util_basename(cwd))
    }
    let mutable exists_conflict = false
    if minimal then {
        if filesystem.is_file("src/main.zig") then {
            exists_conflict = true
        }
    } else {
        if filesystem.is_file("build.zig") or filesystem.is_file("build.zig.zon") or filesystem.is_file("src/main.zig") then {
            exists_conflict = true
        }
    }
    if exists_conflict then {
        let msg = "file already exists: build.zig"
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
        } else {
            stage1_toolchain_util_write_stderr("x zig init: " + msg + "\n")
        }
        os.exit(1)
    }
    if not filesystem.is_directory("src") then {
        when filesystem.create_directory("src") is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => {
                stage1_toolchain_util_fail_io("zig", "cannot create project files: " + e.message)
            }
        }
    }
    if not minimal then {
        when stage1_toolchain_util_write_text("build.zig", stage1_toolchain_zig_build_zig(name)) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                stage1_toolchain_util_fail_io("zig", "cannot create project files: " + message)
            }
        }
    }
    if not minimal then {
        when stage1_toolchain_util_write_text("build.zig.zon", stage1_toolchain_zig_build_zig_zon(name)) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                stage1_toolchain_util_fail_io("zig", "cannot create project files: " + message)
            }
        }
    }
    when stage1_toolchain_util_write_text("src/main.zig", stage1_toolchain_zig_main_zig(name)) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            stage1_toolchain_util_fail_io("zig", "cannot create project files: " + message)
        }
    }
    let mutable files: [string] = ["build.zig", "build.zig.zon", "src/main.zig"]
    if minimal then {
        files = ["src/main.zig"]
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("name", stage1_toolchain_util_json_string(name)), ("files", stage1_toolchain_util_json_strings(files))]))
    } else {
        stage1_toolchain_util_write_stdout("zig init: created " + strings.join(files, ", ") + " for `" + name + "`\n")
    }
    os.exit(0)
}

// ---------------------------------------------------------------- zig targets

constant STAGE1_TOOLCHAIN_ZIG_ARCHS: [string] = ["x86_64", "x86", "aarch64", "arm", "riscv64", "riscv32", "wasm32", "wasm64", "powerpc64", "powerpc", "s390x", "mips64", "mips", "loongarch64", "sparc64", "hexagon", "avr", "msp430", "xtensa", "arc", "csky", "ve", "spirv32", "spirv64"]
constant STAGE1_TOOLCHAIN_ZIG_OSES: [string] = ["windows", "linux", "macos", "freebsd", "netbsd", "openbsd", "dragonfly", "solaris", "illumos", "haiku", "wasi", "emscripten", "freestanding", "uefi", "fuchsia", "serenity", "hermit", "aix", "plan9", "hurd", "rtems", "nto", "visionos", "ios", "tvos", "watchos"]
constant STAGE1_TOOLCHAIN_ZIG_ABIS: [string] = ["gnu", "musl", "msvc", "gnueabi", "gnueabihf", "musleabi", "musleabihf", "eabi", "eabihf", "none", "android", "code16", "gnuabin32", "gnuabi64", "gnux32", "muslabin32", "muslabi64", "ohos", "simulator", "softfloat"]

function stage1_toolchain_zig_targets(args: [string]) {
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "--json" then {
            json = true
            i += 1
        } else if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_zig_cmd_help("targets"))
            os.exit(0)
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_zig_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_zig_fail("unexpected argument `" + a + "`")
        }
    }
    let total = STAGE1_TOOLCHAIN_ZIG_ARCHS.length() * STAGE1_TOOLCHAIN_ZIG_OSES.length() * STAGE1_TOOLCHAIN_ZIG_ABIS.length()
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("archs", stage1_toolchain_util_json_strings(STAGE1_TOOLCHAIN_ZIG_ARCHS)), ("os", stage1_toolchain_util_json_strings(STAGE1_TOOLCHAIN_ZIG_OSES)), ("abis", stage1_toolchain_util_json_strings(STAGE1_TOOLCHAIN_ZIG_ABIS)), ("count", stage1_toolchain_util_json_int(total))]))
    } else {
        stage1_toolchain_util_write_stdout("Targets:\n\n  Architectures: " + strings.join(STAGE1_TOOLCHAIN_ZIG_ARCHS, ", ") + "\n\n  Operating systems: " + strings.join(STAGE1_TOOLCHAIN_ZIG_OSES, ", ") + "\n\n  ABIs: " + strings.join(STAGE1_TOOLCHAIN_ZIG_ABIS, ", ") + "\n\n")
        stage1_toolchain_util_write_stdout("  Total triples: " + string(total) + "\n")
    }
    os.exit(0)
}

// ---------------------------------------------------------------- env / zen / version

function stage1_toolchain_zig_env(args: [string]) {
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_zig_cmd_help("env"))
            os.exit(0)
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_zig_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_zig_fail("unexpected argument `" + a + "`")
        }
    }
    let mutable target = "x86_64-linux-gnu"
    if os.is_windows() then {
        target = "x86_64-windows-gnu"
    }
    stage1_toolchain_util_write_stdout(".{{\n    .zig_exe = null,\n    .lib_dir = null,\n    .std_dir = null,\n    .global_cache_dir = null,\n    .version = \"0.17.1\",\n    .target = \"" + target + "\",\n}}\n")
    os.exit(0)
}

constant STAGE1_TOOLCHAIN_ZIG_ZEN: [string] = ["Keep it simple.", "Simplicity is the ultimate sophistication.", "One step at a time.", "Make it work, make it right, make it fast.", "The best code is no code.", "Measure twice, cut once.", "Small steps, steady progress.", "Clarity beats cleverness.", "Done is better than perfect.", "Read the error message."]

function stage1_toolchain_zig_zen(args: [string]) {
    let mutable list = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_zig_cmd_help("zen"))
            os.exit(0)
        } else if a == "--list" then {
            list = true
            i += 1
        } else if strings.starts_with(a, "-") then {
            stage1_toolchain_zig_fail("unknown option `" + a + "`")
        } else {
            stage1_toolchain_zig_fail("unexpected argument `" + a + "`")
        }
    }
    if list then {
        let mutable zi = 0
        while zi < STAGE1_TOOLCHAIN_ZIG_ZEN.length() {
            stage1_toolchain_util_write_stdout(STAGE1_TOOLCHAIN_ZIG_ZEN[zi] + "\n")
            zi += 1
        }
        os.exit(0)
    }
    let idx = (time.monotonic().nanoseconds / 1000000000) % STAGE1_TOOLCHAIN_ZIG_ZEN.length()
    stage1_toolchain_util_write_stdout(STAGE1_TOOLCHAIN_ZIG_ZEN[idx] + "\n")
    os.exit(0)
}

function stage1_toolchain_zig_version(args: [string]) {
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_zig_cmd_help("version"))
            os.exit(0)
        } else {
            stage1_toolchain_zig_fail("unexpected argument `" + a + "`")
        }
    }
    stage1_toolchain_util_write_stdout("0.17.1\n")
    os.exit(0)
}

// ---------------------------------------------------------------- dispatch

function stage1_toolchain_zig_main(args: [string]) {
    if args.length() == 0 then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_zig_help())
        os.exit(0)
    }
    let sub = args[0]
    if sub == "-h" or sub == "--help" then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_zig_help())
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
            stage1_toolchain_util_write_stdout(stage1_toolchain_zig_help())
        } else {
            stage1_toolchain_util_write_stdout(stage1_toolchain_zig_cmd_help(rest[0]))
        }
        os.exit(0)
    } else if sub == "init" then {
        stage1_toolchain_zig_init(rest)
    } else if sub == "targets" then {
        stage1_toolchain_zig_targets(rest)
    } else if sub == "env" then {
        stage1_toolchain_zig_env(rest)
    } else if sub == "zen" then {
        stage1_toolchain_zig_zen(rest)
    } else if sub == "version" then {
        stage1_toolchain_zig_version(rest)
    } else if sub == "build" then {
        if stage1_toolchain_zig_list_contains(rest, "--help") or stage1_toolchain_zig_list_contains(rest, "-h") then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_zig_cmd_help("build"))
            os.exit(0)
        }
        stage1_toolchain_pure_zig_build(rest)
    } else if sub == "build-exe" or sub == "build-lib" or sub == "build-obj" or sub == "test" or sub == "test-obj" or sub == "run" or sub == "fmt" or sub == "cc" or sub == "ar" or sub == "objdump" or sub == "objcopy" or sub == "ranlib" or sub == "ast-check" or sub == "translate-c" then {
        let help_flag = stage1_toolchain_zig_list_contains(rest, "--help") or (stage1_toolchain_zig_list_contains(rest, "-h") and sub != "cc" and sub != "ar" and sub != "objdump")
        if help_flag then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_zig_cmd_help(sub))
            os.exit(0)
        }
        if sub == "build-exe" then {
            stage1_toolchain_pure_zig_build_exe(rest)
        } else if sub == "build-lib" then {
            stage1_toolchain_pure_zig_build_lib(rest)
        } else if sub == "build-obj" then {
            stage1_toolchain_pure_zig_build_obj(rest)
        } else if sub == "test" then {
            stage1_toolchain_pure_zig_test(rest)
        } else if sub == "test-obj" then {
            stage1_toolchain_pure_zig_test_obj(rest)
        } else if sub == "run" then {
            stage1_toolchain_pure_zig_run(rest)
        } else if sub == "fmt" then {
            stage1_toolchain_pure_zig_fmt(rest)
        } else if sub == "cc" then {
            stage1_toolchain_c_cc_main(rest)
        } else if sub == "ar" then {
            stage1_toolchain_c_ar_main(rest)
        } else if sub == "objdump" then {
            stage1_toolchain_c_objdump_main(rest)
        } else if sub == "objcopy" then {
            stage1_toolchain_pure_zig_objcopy(rest)
        } else if sub == "ranlib" then {
            stage1_toolchain_pure_zig_ranlib(rest)
        } else if sub == "ast-check" then {
            stage1_toolchain_pure_zig_ast_check(rest)
        } else {
            stage1_toolchain_pure_zig_translate_c(rest)
        }
        os.exit(0)
    } else if strings.starts_with(sub, "-") then {
        stage1_toolchain_zig_fail("unknown option `" + sub + "`")
    } else {
        stage1_toolchain_zig_fail("unknown command `" + sub + "` (expected build, build-exe, build-lib, build-obj, test, test-obj, run, fmt, init, targets, env, zen, cc, ar, ast-check, translate-c, version, or help)")
    }
}
