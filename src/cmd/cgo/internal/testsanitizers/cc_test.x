// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test uses the Pdeathsig field of syscall.SysProcAttr, so it only works
// on platforms that support that.
//go:build linux || (freebsd && amd64)
// sanitizers_test checks the use of Go with sanitizers like msan, asan, etc.
// See https://github.com/google/sanitizers.

// Translated from go1.27.5 src/cmd/cgo/internal/testsanitizers/cc_test.go
module sanitizers_test

import bytes
import context
import encoding.json
import errors
import fmt
import internal.testenv
import os
import os.exec
import os.user
import path.filepath
import regexp
import strconv
import strings
import sync
import syscall
import testing
import time
import unicode

let mutable overcommit = struct { export once: sync::Once, value: integer, err: Error } {}

// require_overcommit skips t if the kernel does not allow overcommit.
function require_overcommit(mutable t: &testing::T) {
    t.common.helper()
    overcommit.once.do(function() {
        let mutable out: [byte] = nil
        (out, overcommit.err) = os::read_file("/proc/sys/vm/overcommit_memory")
        if overcommit.err != nil {
            return
        }
        (overcommit.value, overcommit.err) = strconv::atoi(bytes::trim_space(out) as string)
    })
    if overcommit.err != nil {
        t.common.skipf("couldn't determine vm.overcommit_memory (%v); assuming no overcommit", overcommit.err)
    }
    if overcommit.value == 2 {
        t.common.skip("vm.overcommit_memory=2")
    }
}

let mutable env = struct { export once: sync::Once, m: {string: string}, err: Error } {}

// go_env returns the output of $(go env) as a map.
function go_env(key: string) -> (string, Error) {
    env.once.do(function() {
        let mutable out: [byte] = nil
        (out, env.err) = exec::command("go", "env", "-json").output()
        if env.err != nil {
            return
        }
        env.m = ({string: string})::new()
        env.err = json::unmarshal(out, &env.m)
    })
    if env.err != nil {
        return ("", env.err)
    }
    let (v, ok) = env.m[key]
    if not ok {
        return ("", fmt::errorf("`go env`: no entry for %v", key))
    }
    return (v, nil)
}

// replace_env sets the key environment variable to value in cmd.
function replace_env(mutable cmd: &exec::Cmd, key: string, value: string) {
    if cmd.env == nil {
        cmd.env = cmd.environ()
    }
    cmd.env = cmd.env.appending(key + "=" + value)
}

// append_experiment_env appends comma-separated experiments to GOEXPERIMENT.
function append_experiment_env(mutable cmd: &exec::Cmd, experiments: [string]) {
    if cmd.env == nil {
        cmd.env = cmd.environ()
    }
    let mutable exps = strings::join(experiments, ",")
    for evar in cmd.env {
        let c = strings::split_n(evar, "=", 2)
        if c[0] == "GOEXPERIMENT" {
            exps = c[1] + "," + exps
        }
    }
    cmd.env = cmd.env.appending("GOEXPERIMENT=" + exps)
}

function append_asan_options(mutable cmd: &exec::Cmd, opts: [string]...) {
    if cmd.env == nil {
        cmd.env = cmd.environ()
    }
    let mutable asan_options: string = ""
    for evar in cmd.env {
        let (name, value, ok) = strings::cut(evar, "=")
        if ok and name == "ASAN_OPTIONS" {
            asan_options = value
        }
    }
    if asan_options != "" {
        asan_options += ":"
    }
    asan_options += strings::join(opts, ":")
    cmd.env = cmd.env.appending("ASAN_OPTIONS=" + asan_options)
}

// must_run executes t and fails cmd with a well-formatted message if it fails.
function must_run(mutable t: &testing::T, mutable cmd: &exec::Cmd) {
    t.common.helper()
    let out = &strings::Builder {}
    cmd.stdout = out
    cmd.stderr = out
    let err = cmd.start()
    if err != nil {
        t.common.fatalf("%v: %v", cmd, err)
    }
    {
        let (deadline, ok) = t.deadline()
        if ok {
            let mutable timeout = time::until(deadline)
            timeout -= timeout / 10
            let mutable timer = time::after_func(timeout, function() {
                cmd.process.signal(syscall::SIGQUIT)
            })
            defer timer.stop()
        }
    }
    {
        let err = cmd.wait()
        if err != nil {
            t.common.fatalf("%v exited with %v\n%s", cmd, err, out)
        }
    }
}

// cc returns a cmd that executes `$(go env CC) $(go env GOGCCFLAGS) $args`.
function cc(ctx: context::Context, args: [string]...) -> (&exec::Cmd, Error) {
    let (cc, mutable err) = go_env("CC")
    if err != nil {
        return (nil, err)
    }
    let mutable gogccflags: string = ""
    (gogccflags, err) = go_env("GOGCCFLAGS")
    if err != nil {
        return (nil, err)
    }
    let mutable flags: [string] = nil
    let mutable quote = '\000'
    let mutable start = 0
    let mutable last_space = true
    let mutable backslash = false
    for (i, c) in gogccflags {
        if quote == '\000' and unicode::is_space(c) {
            if not last_space {
                flags = flags.appending(gogccflags[start..<i])
                last_space = true
            }
        } else {
            if last_space {
                start = i
                last_space = false
            }
            if quote == '\000' and not backslash and (c == '"' or c == '\'') {
                quote = c
                backslash = false
            } else if not backslash and quote == c {
                quote = '\000'
            } else if (quote == '\000' or quote == '"') and not backslash and c == '\\' {
                backslash = true
            } else {
                backslash = false
            }
        }
    }
    if not last_space {
        flags = flags.appending(gogccflags[start..])
    }
    let mutable cmd = exec::command_context(ctx, cc, flags...)
    cmd.args = cmd.args.extend(args)
    return (cmd, nil)
}

struct Version {
    name: string,
    major: integer,
    minor: integer,
}

let mutable compiler = struct { export once: sync::Once, version: Version, err: Error } {}

// compiler_version detects the version of $(go env CC).
// It returns a non-nil error if the compiler matches a known version schema but
// the version could not be parsed, or if $(go env CC) could not be determined.
function compiler_version() -> (Version, Error) {
    compiler.once.do(function() {
        compiler.err = function() -> Error {
            compiler.version.name = "unknown"
            let (mutable cmd, mutable err) = cc(context::background(), "--version")
            if err != nil {
                return err
            }
            let mutable out: [byte] = nil
            (out, err) = cmd.output()
            if err != nil {
                return nil
            }
            let mutable match: [[byte]] = nil
            if bytes::has_prefix(out, "gcc" as [byte]) {
                compiler.version.name = "gcc"
                let (mutable cmd, mutable err) = cc(context::background(), "-dumpfullversion", "-dumpversion")
                if err != nil {
                    return err
                }
                let mutable out: [byte] = nil
                (out, err) = cmd.output()
                if err != nil {
                    return err
                }
                let mutable gcc_re = regexp::must_compile("(\\d+)\\.(\\d+)")
                match = gcc_re.find_submatch(out)
            } else {
                let mutable clang_re = regexp::must_compile("clang version (\\d+)\\.(\\d+)")
                {
                    match = clang_re.find_submatch(out)
                    if match.length() > 0 {
                        compiler.version.name = "clang"
                    }
                }
            }
            if match.length() < 3 {
                return nil
            }
            {
                (compiler.version.major, err) = strconv::atoi(match[1] as string)
                if err != nil {
                    return err
                }
            }
            {
                (compiler.version.minor, err) = strconv::atoi(match[2] as string)
                if err != nil {
                    return err
                }
            }
            return nil
        }()
    })
    return (compiler.version, compiler.err)
}

// compiler_supports_location reports whether the compiler should be
// able to provide file/line information in backtraces.
function compiler_supports_location() -> boolean {
    let (compiler, err) = compiler_version()
    if err != nil {
        return false
    }
    when compiler.name is {
        "gcc" => {
            return compiler.major > 10
        }
        "clang" => {
            if in_luci_build() {
                return false
            }
            return true
        }
        _ => {
            return false
        }
    }
}

// in_luci_build returns true if we're currently executing in a LUCI build.
function in_luci_build() -> boolean {
    let (u, err) = user::current()
    if err != nil {
        return false
    }
    return testenv::builder() != "" and u.username == "swarming"
}

// compiler_required_tsan_version reports whether the compiler is the version required by Tsan.
// Only restrictions for ppc64le are known; otherwise return true.
function compiler_required_tsan_version(goos: string, goarch: string) -> boolean {
    let (compiler, err) = compiler_version()
    if err != nil {
        return false
    }
    if compiler.name == "gcc" and goarch == "ppc64le" {
        return compiler.major >= 9
    }
    return true
}

// compiler_required_asan_version reports whether the compiler is the version required by Asan.
function compiler_required_asan_version(goos: string, goarch: string) -> boolean {
    let (compiler, err) = compiler_version()
    if err != nil {
        return false
    }
    when compiler.name is {
        "gcc" => {
            if goarch == "loong64" {
                return compiler.major >= 14
            }
            if goarch == "ppc64le" {
                return compiler.major >= 9
            }
            return compiler.major >= 7
        }
        "clang" => {
            if goarch == "loong64" {
                return compiler.major >= 16
            }
            return compiler.major >= 9
        }
        _ => {
            return false
        }
    }
}

// compiler_required_lsan_version reports whether the compiler is the
// version required by Lsan.
function compiler_required_lsan_version(goos: string, goarch: string) -> boolean {
    return compiler_required_asan_version(goos, goarch)
}

struct CompilerCheck {
    once: sync::Once,
    err: Error,
    skip: boolean,
}

struct Config {
    sanitizer: string,
    c_flags: [string],
    ld_flags: [string],
    go_flags: [string],
    sanitizer_check: CompilerCheck,
    runtime_check: CompilerCheck,
}

let mutable configs = struct { export mutex: sync::Mutex, m: {string: &Config} } {}

// configure returns the configuration for the given sanitizer.
function configure(sanitizer: string) -> &Config {
    configs.mutex.lock()
    defer configs.mutex.unlock()
    {
        let (c, ok) = configs.m[sanitizer]
        if ok {
            return c
        }
    }
    let mutable sanitizer_opt = sanitizer
    if sanitizer == "leak" {
        sanitizer_opt = "address"
    }
    let mutable c = &Config { sanitizer: sanitizer, c_flags: ["-fsanitize=" + sanitizer_opt], ld_flags: ["-fsanitize=" + sanitizer_opt] }
    if testing::verbose() {
        c.go_flags = c.go_flags.appending("-x")
    }
    when sanitizer is {
        "memory" => {
            c.go_flags = c.go_flags.appending("-msan")
        }
        "thread" => {
            c.go_flags = c.go_flags.appending("--installsuffix=tsan")
            let (compiler, _) = compiler_version()
            if compiler.name == "gcc" {
                c.c_flags = c.c_flags.appending("-fPIC")
                c.ld_flags = c.ld_flags.appending_all(["-fPIC", "-static-libtsan"])
            }
        }
        "address" | "leak" => {
            c.go_flags = c.go_flags.appending("-asan")
            c.c_flags = c.c_flags.appending("-g")
        }
        "fuzzer" => {
            c.go_flags = c.go_flags.appending_all(["-tags=libfuzzer", "-gcflags=-d=libfuzzer"])
        }
        _ => {
            panic(fmt::sprintf("unrecognized sanitizer: %q", sanitizer))
        }
    }
    if configs.m == nil {
        configs.m = ({string: &Config})::new()
    }
    configs.m[sanitizer] = c
    return c
}

// Config.go_cmd returns a Cmd that executes "go $subcommand $args" with appropriate
// additional flags and environment.
function (mutable c: &Config).go_cmd(subcommand: string, args: [string]...) -> &exec::Cmd {
    return c.go_cmd_with_experiments(subcommand, args, nil)
}

// Config.go_cmd_with_experiments returns a Cmd that executes
// "GOEXPERIMENT=$experiments go $subcommand $args" with appropriate
// additional flags and CGO-related environment variables.
function (c: &Config).go_cmd_with_experiments(subcommand: string, args: [string], experiments: [string]) -> &exec::Cmd {
    let mutable cmd = exec::command("go", subcommand)
    cmd.args = cmd.args.extend(c.go_flags)
    cmd.args = cmd.args.extend(args)
    replace_env(cmd, "CGO_CFLAGS", strings::join(c.c_flags, " "))
    replace_env(cmd, "CGO_LDFLAGS", strings::join(c.ld_flags, " "))
    append_experiment_env(cmd, experiments)
    return cmd
}

// Config.skip_if_c_sanitizer_broken skips t if the C compiler does not produce working
// binaries as configured.
function (mutable c: &Config).skip_if_c_sanitizer_broken(mutable t: &testing::T) {
    let mutable check = &c.sanitizer_check
    check.once.do(function() {
        (check.skip, check.err) = c.check_c_sanitizer()
    })
    if check.err != nil {
        t.common.helper()
        if check.skip {
            t.common.skip(check.err)
        }
        t.common.fatal(check.err)
    }
}

let c_main = "\nint main() {\n\treturn 0;\n}\n" as [byte]

let c_lib_fuzzer_input = "\n#include <stddef.h>\nint LLVMFuzzerTestOneInput(char *data, size_t size) {\n\treturn 0;\n}\n" as [byte]

function (c: &Config).check_c_sanitizer() -> (boolean, Error) {
    let mutable err: Error = nil
    let probe_timeout = 20 * time::SECOND
    let mutable dir: string = ""
    (dir, err) = os::mkdir_temp("", c.sanitizer)
    if err != nil {
        return (false, fmt::errorf("failed to create temp directory: %v", err))
    }
    defer os::remove_all(dir)
    let src = filepath::join(dir, "return0.c")
    let mutable c_input = c_main
    if c.sanitizer == "fuzzer" {
        c_input = c_lib_fuzzer_input
    }
    {
        let err = os::write_file(src, c_input, 0o600)
        if err != nil {
            return (false, fmt::errorf("failed to write C source file: %v", err))
        }
    }
    let dst = filepath::join(dir, "return0")
    let (compile_ctx, cancel_compile) = context::with_timeout(context::background(), probe_timeout)
    defer cancel_compile()
    let mutable cmd: &exec::Cmd = nil
    (cmd, err) = cc(compile_ctx, c.c_flags...)
    if err != nil {
        return (false, err)
    }
    cmd.args = cmd.args.extend(c.ld_flags)
    cmd.args = cmd.args.appending_all(["-o", dst, src])
    if c.sanitizer == "address" {
        append_asan_options(cmd, "leak_check_at_exit=0")
    }
    make_hang_prone(cmd)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        if errors::is(compile_ctx.err(), context::deadline_exceeded) {
            return (true, fmt::errorf("%#q timed out after %v", cmd, probe_timeout))
        }
        if bytes::contains(out, "-fsanitize" as [byte]) and (bytes::contains(out, "unrecognized" as [byte]) or bytes::contains(out, "unsupported" as [byte])) {
            return (true, errors::new(out as string))
        }
        return (true, fmt::errorf("%#q failed: %v\n%s", cmd, err, out))
    }
    if c.sanitizer == "fuzzer" {
        return (false, nil)
    }
    let (run_ctx, cancel_run) = context::with_timeout(context::background(), probe_timeout)
    defer cancel_run()
    cmd = exec::command_context(run_ctx, dst)
    make_hang_prone(cmd)
    if c.sanitizer == "address" {
        append_asan_options(cmd, "leak_check_at_exit=0")
    }
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            if errors::is(run_ctx.err(), context::deadline_exceeded) {
                return (true, fmt::errorf("%#q timed out after %v", cmd, probe_timeout))
            }
            if os::is_not_exist(err) {
                return (true, fmt::errorf("%#q failed to produce executable: %v", cmd, err))
            }
            let (snippet, _, _) = bytes::cut(out, "\n" as [byte])
            return (true, fmt::errorf("%#q generated broken executable: %v\n%s", cmd, err, snippet))
        }
    }
    return (false, nil)
}

// Config.skip_if_runtime_incompatible skips t if the Go runtime is suspected not to work
// with cgo as configured.
function (mutable c: &Config).skip_if_runtime_incompatible(mutable t: &testing::T) {
    let mutable check = &c.runtime_check
    check.once.do(function() {
        (check.skip, check.err) = c.check_runtime()
    })
    if check.err != nil {
        t.common.helper()
        if check.skip {
            t.common.skip(check.err)
        }
        t.common.fatal(check.err)
    }
}

function (c: &Config).check_runtime() -> (boolean, Error) {
    let mutable err: Error = nil
    if c.sanitizer != "thread" {
        return (false, nil)
    }
    let mutable cmd: &exec::Cmd = nil
    (cmd, err) = cc(context::background(), c.c_flags...)
    if err != nil {
        return (false, err)
    }
    cmd.args = cmd.args.appending_all(["-dM", "-E", "../../../../runtime/cgo/libcgo.h"])
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        return (false, fmt::errorf("%#q exited with %v\n%s", cmd, err, out))
    }
    if not bytes::contains(out, "#define CGO_TSAN" as [byte]) {
        return (true, fmt::errorf("%#q did not define CGO_TSAN", cmd))
    }
    return (false, nil)
}

// src_path returns the path to the given file relative to this test's source tree.
function src_path(path: string) -> string {
    return "./testdata/" + path
}

// A tempDir manages a temporary directory within a test.
struct TempDir {
    base_field: string,
}

export function (d: &TempDir).remove_all(mutable t: &testing::T) {
    t.common.helper()
    if d.base_field == "" {
        return
    }
    {
        let err = os::remove_all(d.base_field)
        if err != nil {
            t.common.fatalf("Failed to remove temp dir: %v", err)
        }
    }
}

export function (d: &TempDir).base() -> string {
    return d.base_field
}

export function (d: &TempDir).join(name: string) -> string {
    return filepath::join(d.base_field, name)
}

function new_temp_dir(mutable t: &testing::T) -> &TempDir {
    return &TempDir { base_field: t.common.temp_dir() }
}

// hang_prone_cmd returns an exec.Cmd for a command that is likely to hang.
// If one of these tests hangs, the caller is likely to kill the test process
// using SIGINT, which will be sent to all of the processes in the test's group.
// Unfortunately, TSAN in particular is prone to dropping signals, so the SIGINT
// may terminate the test binary but leave the subprocess running. hangProneCmd
// configures subprocess to receive SIGKILL instead to ensure that it won't
// leak.
function hang_prone_cmd(name: string, arg: [string]...) -> &exec::Cmd {
    let cmd = exec::command(name, arg...)
    make_hang_prone(cmd)
    return cmd
}

// make_hang_prone configures cmd to receive SIGKILL when the parent process receives SIGINT.
// See `hang_prone_cmd` for details.
function make_hang_prone(mutable cmd: &exec::Cmd) {
    cmd.sys_proc_attr = &syscall::SysProcAttr { pdeathsig: syscall::SIGKILL }
}
