// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This wrapper uses syscall.Flock to prevent concurrent adb commands,
// so for now it only builds on platforms that support that system call.
// TODO(#33974): use a more portable library for file locking.
//go:build darwin || dragonfly || freebsd || illumos || linux || netbsd || openbsd
// This program can be used as go_android_GOARCH_exec by the Go tool.
// It executes binaries on an android device using adb.

// Translated from go1.27.5 misc/go_android_exec/main.go
module main

import bytes
import errors
import fmt
import io
import log
import os
import os.exec
import os.signal
import path
import path.filepath
import regexp
import runtime
import strconv
import strings
import sync
import syscall

function adb_run(mutable args: string) -> (integer, Error) {
    let (mutable filter, exit_str) = new_exit_code_filter(os::stdout)
    args += "; echo -n " + exit_str + "$?"
    let mutable cmd = adb_cmd("exec-out", args)
    cmd.stdout = filter
    cmd.stderr = Anon_main_0 { writer: os::stderr }
    let err = cmd.run()
    let (exit_code, err2) = filter.finish()
    if err != nil {
        return (0, fmt::errorf("adb exec-out %s: %v", args, err))
    }
    return (exit_code, err2)
}

function adb(args: [string]...) -> Error {
    {
        let (out, err) = adb_cmd(args...).combined_output()
        if err != nil {
            fmt::fprintf(os::stderr, "adb %s\n%s", strings::join(args, " "), out)
            return err
        }
    }
    return nil
}

function adb_cmd(mutable args: [string]...) -> &exec::Cmd {
    {
        let flags = os::getenv("GOANDROID_ADB_FLAGS")
        if flags != "" {
            args = strings::split(flags, " ").extend(args)
        }
    }
    return exec::command("adb", args...)
}

const DEVICE_ROOT = "/data/local/tmp/go_android_exec"

const DEVICE_GOROOT = DEVICE_ROOT + "/goroot"

function main() {
    log::set_flags(0)
    log::set_prefix("go_android_exec: ")
    let (exit_code, err) = run_main()
    if err != nil {
        log::fatal(err)
    }
    os::exit(exit_code)
}

function run_main() -> (integer, Error) {
    let lock_path = filepath::join(os::temp_dir(), "go_android_exec-adb-lock")
    let (mutable lock, mutable err) = os::open_file(lock_path, os::O_CREATE | os::O_RDWR, 0o666)
    if err != nil {
        return (0, err)
    }
    defer lock.close()
    {
        let err = syscall::flock(lock.fd() as integer, syscall::LOCK_EX)
        if err != nil {
            return (0, err)
        }
    }
    {
        let err = adb("wait-for-device", "exec-out", "while [[ -z $(getprop sys.boot_completed) ]]; do sleep 1; done;")
        if err != nil {
            return (0, err)
        }
    }
    {
        let err = adb_copy_goroot()
        if err != nil {
            return (0, err)
        }
    }
    let bin_name = filepath::base(os::args[1])
    let device_gotmp = fmt::sprintf(DEVICE_ROOT + "/%s-%d", bin_name, os::getpid())
    let device_gopath = device_gotmp + "/gopath"
    defer adb("exec-out", "rm", "-rf", device_gotmp)
    let mutable import_path: string = ""
    let mutable is_std: boolean = false
    let mutable mod_path: string = ""
    let mutable mod_dir: string = ""
    (import_path, is_std, mod_path, mod_dir, err) = pkg_path()
    if err != nil {
        return (0, err)
    }
    let mutable device_cwd: string = ""
    if is_std {
        device_cwd = path::join(DEVICE_GOROOT, "src", import_path)
    } else {
        device_cwd = path::join(device_gopath, "src", import_path)
        if mod_dir != "" {
            let device_mod_dir = path::join(device_gopath, "src", mod_path)
            {
                let err = adb("exec-out", "mkdir", "-p", path::dir(device_mod_dir))
                if err != nil {
                    return (0, err)
                }
            }
            {
                let err = adb("push", mod_dir, device_mod_dir)
                if err != nil {
                    return (0, err)
                }
            }
        } else {
            {
                let err = adb("exec-out", "mkdir", "-p", device_cwd)
                if err != nil {
                    return (0, err)
                }
            }
            {
                let err = adb_copy_tree(device_cwd, import_path)
                if err != nil {
                    return (0, err)
                }
            }
            let (go_files, err) = filepath::glob("*.go")
            if err != nil {
                return (0, err)
            }
            if go_files.length() > 0 {
                let args = ["push"].extend(go_files).appending(device_cwd)
                {
                    let err = adb(args...)
                    if err != nil {
                        return (0, err)
                    }
                }
            }
        }
    }
    let device_bin = fmt::sprintf("%s/%s", device_gotmp, bin_name)
    {
        let err = adb("push", os::args[1], device_bin)
        if err != nil {
            return (0, err)
        }
    }
    let quit = Channel<os::Signal>::new(1)
    signal::notify(quit, syscall::SIGQUIT)
    concurrently { function() {
        for _ in quit {
            adb("exec-out", "killall -QUIT " + bin_name)
        }
    }() }
    let cmd = "export TMPDIR=\"" + device_gotmp + "\"" + "; export GOROOT=\"" + DEVICE_GOROOT + "\"" + "; export GOPATH=\"" + device_gopath + "\"" + "; export CGO_ENABLED=0" + "; export GOPROXY=" + os::getenv("GOPROXY") + "; export GOCACHE=\"" + DEVICE_ROOT + "/gocache\"" + "; export PATH=\"" + DEVICE_GOROOT + "/bin\":$PATH" + "; export HOME=\"" + DEVICE_ROOT + "/home\"" + "; cd \"" + device_cwd + "\"" + "; '" + device_bin + "' " + strings::join(os::args[2..], " ")
    let mutable code: integer = 0
    (code, err) = adb_run(cmd)
    signal::reset(syscall::SIGQUIT)
    quit.close()
    return (code, err)
}

struct ExitCodeFilter {
    w: io::Writer,
    exit_re: &regexp::Regexp,
    buf: bytes::Buffer,
}

function new_exit_code_filter(w: io::Writer) -> (&ExitCodeFilter, string) {
    const EXIT_STR = "exitcode="
    let mutable exit_re_str = strings::Builder {}
    {
        let mutable i = 1
        while i <= EXIT_STR.length() {
            fmt::fprintf(&exit_re_str, "%s$|", EXIT_STR[..<i])
            i += 1
        }
    }
    fmt::fprintf(&exit_re_str, "%s([0-9]+)$", EXIT_STR)
    let exit_re = regexp::must_compile(exit_re_str.string())
    return (&ExitCodeFilter { w: w, exit_re: exit_re }, EXIT_STR)
}

export function (mutable f: &ExitCodeFilter).write(data: [byte]) -> (integer, Error) {
    let n = data.length()
    f.buf.write(data)
    let b = f.buf.bytes()
    let match = f.exit_re.find_index(b)
    if match == nil {
        let (_, err) = f.w.write(b)
        f.buf.reset()
        if err != nil {
            return (n, err)
        }
    } else {
        let (_, err) = f.w.write(b[..<match[0]])
        f.buf.next(match[0])
        if err != nil {
            return (n, err)
        }
    }
    return (n, nil)
}

export function (mutable f: &ExitCodeFilter).finish() -> (integer, Error) {
    let b = f.buf.bytes()
    defer f.buf.reset()
    let match = f.exit_re.find_submatch(b)
    if match.length() < 2 or match[1] == nil {
        {
            let (_, err) = f.w.write(b)
            if err != nil {
                return (0, err)
            }
        }
        return (0, fmt::errorf("no exit code (in %q)", b as string))
    }
    let (code, err) = strconv::atoi(match[1] as string)
    if err != nil {
        {
            let (_, err) = f.w.write(b)
            if err != nil {
                return (0, err)
            }
        }
        return (0, fmt::errorf("bad exit code: %v (in %q)", err, b as string))
    }
    return (code, nil)
}

// pkg_path determines the package import path of the current working directory,
// and indicates whether it is
// and returns the path to the package source relative to $GOROOT (or $GOPATH).
function pkg_path() -> (string, boolean, string, string, Error) {
    let mutable import_path: string = ""
    let mutable is_std: boolean = false
    let mutable mod_path: string = ""
    let mutable mod_dir: string = ""
    let mutable err: Error = nil
    let errorf = function(format: string, args: [any]...) -> (string, boolean, string, string, Error) {
        return ("", false, "", "", fmt::errorf(format, args...))
    }
    let mutable go_tool_1: string = ""
    (go_tool, err) = go_tool()
    if err != nil {
        return errorf("%w", err)
    }
    let mutable cmd = exec::command(go_tool_1, "list", "-e", "-f", "{{.ImportPath}}:{{.Standard}}{{with .Module}}:{{.Path}}:{{.Dir}}{{end}}", ".")
    let mutable out: [byte] = nil
    (out, err) = cmd.output()
    if err != nil {
        {
            let (ee, ok) = try_as<&exec::ExitError>(err)
            if ok and ee.stderr.length() > 0 {
                return errorf("%v: %s", cmd, ee.stderr)
            }
        }
        return errorf("%v: %w", cmd, err)
    }
    let parts = strings::split_n(bytes::trim_space(out) as string, ":", 4)
    if parts.length() < 2 {
        return errorf("%v: missing ':' in output: %q", cmd, out)
    }
    import_path = parts[0]
    if import_path == "" or import_path == "." {
        return errorf("current directory does not have a Go import path")
    }
    (is_std, err) = strconv::parse_bool(parts[1])
    if err != nil {
        return errorf("%v: non-boolean .Standard in output: %q", cmd, out)
    }
    if parts.length() >= 4 {
        mod_path = parts[2]
        mod_dir = parts[3]
    }
    return (import_path, is_std, mod_path, mod_dir, nil)
}

// adb_copy_tree copies testdata, go.mod, go.sum files from subdir
// and from parent directories all the way up to the root of subdir.
// go.mod and go.sum files are needed for the go tool modules queries,
// and the testdata directories for tests.  It is common for tests to
// reach out into testdata from parent packages.
function adb_copy_tree(device_cwd: string, mutable subdir: string) -> Error {
    let mutable dir = ""
    loop {
        for name in ["testdata", "go.mod", "go.sum"] {
            let host_path = filepath::join(dir, name)
            {
                let (_, err) = os::stat(host_path)
                if err != nil {
                    continue
                }
            }
            let device_path = path::join(device_cwd, dir)
            {
                let err = adb("exec-out", "mkdir", "-p", device_path)
                if err != nil {
                    return err
                }
            }
            {
                let err = adb("push", host_path, device_path)
                if err != nil {
                    return err
                }
            }
        }
        if subdir == "." {
            break
        }
        subdir = filepath::dir(subdir)
        dir = path::join(dir, "..")
    }
    return nil
}

// adb_copy_goroot clears deviceRoot for previous versions of GOROOT, GOPATH
// and temporary data. Then, it copies relevant parts of GOROOT to the device,
// including the go tool built for android.
// A lock file ensures this only happens once, even with concurrent exec
// wrappers.
function adb_copy_goroot() -> Error {
    let (go_tool_1, mutable err) = go_tool()
    if err != nil {
        return err
    }
    let mutable cmd = exec::command(go_tool_1, "version")
    cmd.stderr = os::stderr
    let mutable out: [byte] = nil
    (out, err) = cmd.output()
    if err != nil {
        return fmt::errorf("%v: %w", cmd, err)
    }
    let go_version = out as string
    let stat_path = filepath::join(os::temp_dir(), "go_android_exec-adb-sync-status")
    let mutable stat: &os::File = nil
    (stat, err) = os::open_file(stat_path, os::O_CREATE | os::O_RDWR, 0o666)
    if err != nil {
        return err
    }
    defer stat.close()
    {
        let err = syscall::flock(stat.fd() as integer, syscall::LOCK_EX)
        if err != nil {
            return err
        }
    }
    let mutable s: [byte] = nil
    (s, err) = io::read_all(stat)
    if err != nil {
        return err
    }
    if s as string == go_version {
        return nil
    }
    let mutable goroot: string = ""
    (goroot, err) = find_goroot()
    if err != nil {
        return err
    }
    {
        let err = adb("exec-out", "rm", "-rf", DEVICE_ROOT)
        if err != nil {
            return err
        }
    }
    cmd = exec::command(go_tool_1, "install", "cmd")
    (out, err) = cmd.combined_output()
    if err != nil {
        if bytes::trim_space(out).length() > 0 {
            log::printf("\n%s", out)
        }
        return fmt::errorf("%v: %w", cmd, err)
    }
    {
        let err = adb("exec-out", "mkdir", "-p", DEVICE_GOROOT)
        if err != nil {
            return err
        }
    }
    cmd = exec::command(go_tool_1, "list", "-f", "{{.Target}}", "cmd/go")
    cmd.stderr = os::stderr
    (out, err) = cmd.output()
    if err != nil {
        return fmt::errorf("%v: %w", cmd, err)
    }
    let platform_bin = filepath::dir(bytes::trim_space(out) as string)
    if platform_bin == "." {
        return errors::new("failed to locate cmd/go for target platform")
    }
    {
        let err = adb("push", platform_bin, path::join(DEVICE_GOROOT, "bin"))
        if err != nil {
            return err
        }
    }
    {
        let err = adb("exec-out", "mkdir", "-p", path::join(DEVICE_GOROOT, "pkg", "tool"))
        if err != nil {
            return err
        }
    }
    {
        let err = adb("push", filepath::join(goroot, "pkg", "include"), path::join(DEVICE_GOROOT, "pkg", "include"))
        if err != nil {
            return err
        }
    }
    cmd = exec::command(go_tool_1, "list", "-f", "{{.Target}}", "cmd/compile")
    cmd.stderr = os::stderr
    (out, err) = cmd.output()
    if err != nil {
        return fmt::errorf("%v: %w", cmd, err)
    }
    let platform_tool_dir = filepath::dir(bytes::trim_space(out) as string)
    if platform_tool_dir == "." {
        return errors::new("failed to locate cmd/compile for target platform")
    }
    let mutable rel_tool_dir: string = ""
    (rel_tool_dir, err) = filepath::rel(filepath::join(goroot), platform_tool_dir)
    if err != nil {
        return err
    }
    {
        let err = adb("push", platform_tool_dir, path::join(DEVICE_GOROOT, rel_tool_dir))
        if err != nil {
            return err
        }
    }
    let mutable dirents: [os::DirEntry] = nil
    (dirents, err) = os::read_dir(goroot)
    if err != nil {
        return err
    }
    for de in dirents {
        when de.name() is {
            "bin" | "pkg" => {
                continue
            }
        }
        {
            let err = adb("push", filepath::join(goroot, de.name()), path::join(DEVICE_GOROOT, de.name()))
            if err != nil {
                return err
            }
        }
    }
    {
        let (_, err) = stat.write_string(go_version)
        if err != nil {
            return err
        }
    }
    return nil
}

function find_goroot() -> (string, Error) {
    goroot_once.do(function() {
        goroot_path = runtime::goroot()
        if goroot_path != "" {
            return
        }
        let mutable cmd = exec::command("go", "env", "GOROOT")
        cmd.stderr = os::stderr
        let (out, err) = cmd.output()
        if err != nil {
            goroot_err = fmt::errorf("%v: %w", cmd, err)
        }
        goroot_path = bytes::trim_space(out) as string
        if goroot_path == "" {
            goroot_err = errors::new("GOROOT not found")
        }
    })
    return (goroot_path, goroot_err)
}

function go_tool() -> (string, Error) {
    let (goroot, err) = find_goroot()
    if err != nil {
        return ("", err)
    }
    return (filepath::join(goroot, "bin", "go"), nil)
}

let mutable goroot_once: sync::Once

let mutable goroot_path: string

let mutable goroot_err: Error

struct Anon_main_0 {
    export writer: io::Writer,
}

export function (self_recv: Anon_main_0).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}
