// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package toolchain implements dynamic switching of Go toolchains.

// Translated from go1.27.5 src/cmd/go/internal/toolchain/select.go
module toolchain

import bytes
import context
import errors
import flag
import fmt
import go.build
import internal.godebug
import io
import io.fs
import log
import os
import path.filepath
import runtime
import strconv
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.modload
import cmd.go.internal.run
import cmd.go.internal.work
import cmd.internal.pathcache
import cmd.internal.telemetry.counter
import "golang.org/x/mod/module" as module_val

// We download golang.org/toolchain version v0.0.1-<gotoolchain>.<goos>-<goarch>.
// If the 0.0.1 indicates anything at all, its the version of the toolchain packaging:
// if for some reason we needed to change the way toolchains are packaged into
// module zip files in a future version of Go, we could switch to v0.0.2 and then
// older versions expecting the old format could use v0.0.1 and newer versions
// would use v0.0.2. Of course, then we'd also have to publish two of each
// module zip file. It's not likely we'll ever need to change this.
const GOTOOLCHAIN_MODULE = "golang.org/toolchain"

const GOTOOLCHAIN_VERSION = "v0.0.1"

// TARGET_ENV is a special environment variable set to the expected
// toolchain version during the toolchain switch by the parent
// process and cleared in the child process. When set, that indicates
// to the child to confirm that it provides the expected toolchain version.
const TARGET_ENV = "GOTOOLCHAIN_INTERNAL_SWITCH_VERSION"

// COUNT_ENV is a special environment variable
// that is incremented during each toolchain switch, to detect loops.
// It is cleared before invoking programs in 'go run', 'go test', 'go generate', and 'go tool'
// by invoking them in an environment filtered with FilterEnv,
// so user programs should not see this in their environment.
const COUNT_ENV = "GOTOOLCHAIN_INTERNAL_SWITCH_COUNT"

// MAX_SWITCH is the maximum toolchain switching depth.
// Most uses should never see more than three.
// (Perhaps one for the initial GOTOOLCHAIN dispatch,
// a second for go get doing an upgrade, and a third if
// for some reason the chosen upgrade version is too small
// by a little.)
// When the count reaches maxSwitch - 10, we start logging
// the switched versions for debugging before crashing with
// a fatal error upon reaching maxSwitch.
// That should be enough to see the repetition.
const MAX_SWITCH = 100

// filter_env returns a copy of env with internal GOTOOLCHAIN environment
// variables filtered out.
export function filter_env(env: [string]) -> [string] {
    let mutable out: [string] = nil
    for e in env {
        if strings::has_prefix(e, COUNT_ENV + "=") {
            continue
        }
        out = out.appending(e)
    }
    return out
}

let mutable counter_errors_invalid_toolchain_in_file = counter::new("go/errors:invalid-toolchain-in-file")

let toolchain_trace = godebug::new("#toolchaintrace").value() == "1"

// select invokes a different Go toolchain if directed by
// the GOTOOLCHAIN environment variable or the user's configuration
// or go.mod file.
// It must be called early in startup.
// See https://go.dev/doc/toolchain#select.
export function select() {
    let mutable module_loader = modload::new_loader()
    log::set_prefix("go: ")
    defer log::set_prefix("")
    if not module_loader.will_be_enabled() {
        return
    }
    if (os::args.length() == 3 and os::args[1] == "env" and os::args[2] == "GOTOOLCHAIN") or (os::args.length() == 4 and os::args[1] == "env" and os::args[2] == "-w" and strings::has_prefix(os::args[3], "GOTOOLCHAIN=")) {
        return
    }
    if os::args.length() == 3 and os::args[1] == "env" and (os::args[2] == "GOMOD" or os::args[2] == "GOWORK") {
        return
    }
    let mutable gotoolchain = cfg::getenv("GOTOOLCHAIN")
    gover::startup.gotoolchain = gotoolchain
    if gotoolchain == "" {
        return
    }
    let mutable min_toolchain = gover::local_toolchain()
    let mutable min_vers = gover::local()
    let mutable mode: string = ""
    let mutable toolchain_trace_buffer = bytes::Buffer {}
    if gotoolchain == "auto" {
        mode = "auto"
    } else if gotoolchain == "path" {
        mode = "path"
    } else {
        let (min, suffix, plus) = strings::cut(gotoolchain, "+")
        if min != "local" {
            let v = gover::from_toolchain(min)
            if v == "" {
                if plus {
                    base::fatalf("invalid GOTOOLCHAIN %q: invalid minimum toolchain %q", gotoolchain, min)
                }
                base::fatalf("invalid GOTOOLCHAIN %q", gotoolchain)
            }
            min_toolchain = min
            min_vers = v
        }
        if plus and suffix != "auto" and suffix != "path" {
            base::fatalf("invalid GOTOOLCHAIN %q: only version suffixes are +auto and +path", gotoolchain)
        }
        mode = suffix
        if toolchain_trace {
            fmt::fprintf(&toolchain_trace_buffer, "go: default toolchain set to %s from GOTOOLCHAIN=%s\n", min_toolchain, gotoolchain)
        }
    }
    gotoolchain = min_toolchain
    if mode == "auto" or mode == "path" {
        let (file, go_vers, toolchain) = mod_go_toolchain(module_loader)
        gover::startup.auto_file = file
        if toolchain == "default" {
            gover::startup.auto_toolchain = toolchain
        } else {
            if toolchain != "" {
                let tool_vers = gover::from_toolchain(toolchain)
                if tool_vers == "" or (not strings::has_prefix(toolchain, "go") and not strings::contains(toolchain, "-go")) {
                    counter_errors_invalid_toolchain_in_file.inc()
                    base::fatalf("invalid toolchain %q in %s", toolchain, base::short_path(file))
                }
                if gover::compare(tool_vers, min_vers) > 0 {
                    if toolchain_trace {
                        let mutable mode_format = mode
                        if strings::contains(cfg::getenv("GOTOOLCHAIN"), "+") {
                            mode_format = fmt::sprintf("<name>+%s", mode)
                        }
                        fmt::fprintf(&toolchain_trace_buffer, "go: upgrading toolchain to %s (required by toolchain line in %s; upgrade allowed by GOTOOLCHAIN=%s)\n", toolchain, base::short_path(file), mode_format)
                    }
                    gotoolchain = toolchain
                    min_vers = tool_vers
                    gover::startup.auto_toolchain = toolchain
                }
            }
            if gover::compare(go_vers, min_vers) > 0 {
                gotoolchain = "go" + go_vers
                min_vers = go_vers
                if gover::is_lang(go_vers) and gover::compare(go_vers, "1.21") >= 0 {
                    gotoolchain += ".0"
                }
                gover::startup.auto_go_version = go_vers
                gover::startup.auto_toolchain = ""
                if toolchain_trace {
                    let mutable mode_format = mode
                    if strings::contains(cfg::getenv("GOTOOLCHAIN"), "+") {
                        mode_format = fmt::sprintf("<name>+%s", mode)
                    }
                    fmt::fprintf(&toolchain_trace_buffer, "go: upgrading toolchain to %s (required by go line in %s; upgrade allowed by GOTOOLCHAIN=%s)\n", gotoolchain, base::short_path(file), mode_format)
                }
            }
        }
        maybe_switch_for_go_install_version(module_loader, min_vers)
    }
    {
        let target = os::getenv(TARGET_ENV)
        if target != "" and test_version_switch != "loop" {
            if gover::local_toolchain() != target {
                base::fatalf("toolchain %v invoked to provide %v", gover::local_toolchain(), target)
            }
            os::unsetenv(TARGET_ENV)
            return
        }
    }
    if toolchain_trace {
        io::copy(os::stderr, &toolchain_trace_buffer)
    }
    if gotoolchain == "local" or gotoolchain == gover::local_toolchain() {
        if toolchain_trace {
            fmt::fprintf(os::stderr, "go: using local toolchain %s\n", gover::local_toolchain())
        }
        return
    }
    if not strings::has_prefix(gotoolchain, "go1") and not strings::contains(gotoolchain, "-go1") {
        base::fatalf("invalid GOTOOLCHAIN %q", gotoolchain)
    }
    counter_select_exec.inc()
    exec(module_loader, gotoolchain)
    panic("unreachable")
}

let mutable counter_select_exec = counter::new("go/toolchain/select-exec")

// test_version_switch is set in the test go binary to the value in $TESTGO_VERSION_SWITCH.
// Valid settings are:
// "switch" - simulate version switches by reinvoking the test go binary with a different TESTGO_VERSION.
// "mismatch" - like "switch" but forget to set TESTGO_VERSION, so it looks like we invoked a mismatched toolchain
// "loop" - like "mismatch" but forget the target check, causing a toolchain switching loop
export let mutable test_version_switch: string

// exec invokes the specified Go toolchain or else prints an error and exits the process.
// If $GOTOOLCHAIN is set to path or min+path, Exec only considers the PATH
// as a source of Go toolchains. Otherwise Exec tries the PATH but then downloads
// a toolchain if necessary.
export function exec(mutable s: &modload::Loader, gotoolchain: string) {
    log::set_prefix("go: ")
    write_bits = sys_write_bits()
    let (count, _) = strconv::atoi(os::getenv(COUNT_ENV))
    if count >= MAX_SWITCH - 10 {
        fmt::fprintf(os::stderr, "go: switching from go%v to %v [depth %d]\n", gover::local(), gotoolchain, count)
    }
    if count >= MAX_SWITCH {
        base::fatalf("too many toolchain switches")
    }
    os::setenv(COUNT_ENV, fmt::sprint(count + 1))
    let env = cfg::getenv("GOTOOLCHAIN")
    let path_only = env == "path" or strings::has_suffix(env, "+path")
    when test_version_switch is {
        "switch" => {
            os::setenv("TESTGO_VERSION", gotoolchain)
            {
                let (exe, err) = os::executable()
                if err != nil {
                    base::fatalf("%v", err)
                }
                exec_go_toolchain(gotoolchain, os::getenv("GOROOT"), exe)
            }
        }
        "loop" | "mismatch" => {
            let (exe, err) = os::executable()
            if err != nil {
                base::fatalf("%v", err)
            }
            exec_go_toolchain(gotoolchain, os::getenv("GOROOT"), exe)
        }
    }
    {
        let (exe, err) = pathcache::look_path(gotoolchain)
        if err == nil {
            exec_go_toolchain(gotoolchain, "", exe)
        }
    }
    if path_only {
        base::fatalf("cannot find %q in PATH", gotoolchain)
    }
    let m = module_val::Version { path: GOTOOLCHAIN_MODULE, version: GOTOOLCHAIN_VERSION + "-" + gotoolchain + "." + runtime::GOOS + "-" + runtime::GOARCH }
    let (dir, err) = s.fetcher().download(context::background(), m)
    if err != nil {
        if errors::is(err, fs::err_not_exist) {
            let tool_vers = gover::from_toolchain(gotoolchain)
            if gover::is_lang(tool_vers) and gover::compare(tool_vers, "1.21") >= 0 {
                base::fatalf("invalid toolchain: %s is a language version but not a toolchain version (%s.x)", gotoolchain, gotoolchain)
            }
            base::fatalf("download %s for %s/%s: toolchain not available", gotoolchain, runtime::GOOS, runtime::GOARCH)
        }
        base::fatalf("download %s: %v", gotoolchain, err)
    }
    if runtime::GOOS != "windows" {
        let (info, err) = os::stat(filepath::join(dir, "bin/go"))
        if err != nil {
            base::fatalf("download %s: %v", gotoolchain, err)
        }
        if info.mode() & 0o111 == 0 {
            let allow_exec = function(dir: string, pattern: string) {
                let err = filepath::walk_dir(dir, function(path: string, d: fs::DirEntry, err: Error) -> Error {
                    if err != nil {
                        return err
                    }
                    if not d.is_dir() {
                        if pattern != "" {
                            {
                                let (matched, _) = filepath::match(pattern, d.name())
                                if not matched {
                                    return nil
                                }
                            }
                        }
                        let (info, err) = os::stat(path)
                        if err != nil {
                            return err
                        }
                        {
                            let err = os::chmod(path, (info.mode() & 0o777) | 0o111)
                            if err != nil {
                                return err
                            }
                        }
                    }
                    return nil
                })
                if err != nil {
                    base::fatalf("download %s: %v", gotoolchain, err)
                }
            }
            allow_exec(filepath::join(dir, "pkg/tool"), "")
            allow_exec(filepath::join(dir, "lib"), "go_?*_?*_exec")
            allow_exec(filepath::join(dir, "bin/gofmt"), "")
            allow_exec(filepath::join(dir, "bin"), "")
        }
    }
    let src_u_go_mod = filepath::join(dir, "src/_go.mod")
    let src_go_mod = filepath::join(dir, "src/go.mod")
    if size(src_go_mod) != size(src_u_go_mod) {
        let mutable err = filepath::walk_dir(dir, function(path: string, d: fs::DirEntry, err: Error) -> Error {
            if err != nil {
                return err
            }
            if path == src_u_go_mod {
                return nil
            }
            {
                let (pdir, name) = filepath::split(path)
                if name == "_go.mod" {
                    {
                        let err = race_safe_copy(path, pdir + "go.mod")
                        if err != nil {
                            return err
                        }
                    }
                }
            }
            return nil
        })
        if err == nil {
            err = race_safe_copy(src_u_go_mod, src_go_mod)
        }
        if err != nil {
            base::fatalf("download %s: %v", gotoolchain, err)
        }
    }
    exec_go_toolchain(gotoolchain, dir, filepath::join(dir, "bin/go"))
}

function size(path: string) -> int64 {
    let (info, err) = os::stat(path)
    if err != nil {
        return -1
    }
    return info.size()
}

let mutable write_bits: fs::FileMode

// race_safe_copy copies the file old to the file new, being careful to ensure
// that if multiple go commands call raceSafeCopy(old, new) at the same time,
// they don't interfere with each other: both will succeed and return and
// later observe the correct content in new. Like in the build cache, we arrange
// this by opening new without truncation and then writing the content.
// Both go commands can do this simultaneously and will write the same thing
// (old never changes content).
function race_safe_copy(old: string, new: string) -> Error {
    let (old_info, mutable err) = os::stat(old)
    if err != nil {
        return err
    }
    let mutable new_info: os::FileInfo = nil
    (new_info, err) = os::stat(new)
    if err == nil and new_info.size() == old_info.size() {
        return nil
    }
    let mutable data: [byte] = nil
    (data, err) = os::read_file(old)
    if err != nil {
        return err
    }
    let dir = filepath::dir(old)
    let mutable info: os::FileInfo = nil
    (info, err) = os::stat(dir)
    if err != nil {
        return err
    }
    {
        let err = os::chmod(dir, info.mode() | write_bits)
        if err != nil {
            return err
        }
    }
    defer os::chmod(dir, info.mode())
    let mutable f: &os::File = nil
    (f, err) = os::open_file(new, os::O_CREATE | os::O_WRONLY, write_bits & ~(0o111 as fs::FileMode))
    if err != nil {
        if size(old) == size(new) {
            return nil
        }
        return err
    }
    defer os::chmod(new, old_info.mode())
    {
        let (_, err) = f.write(data)
        if err != nil {
            f.close()
            return err
        }
    }
    return f.close()
}

// mod_go_toolchain finds the enclosing go.work or go.mod file
// and returns the go version and toolchain lines from the file.
// The toolchain line overrides the version line
function mod_go_toolchain(mutable ld: &modload::Loader) -> (string, string, string) {
    let mutable file: string = ""
    let wd = base::uncached_cwd()
    file = ld.find_go_work(wd)
    {
        let (_, err) = os::stat(file)
        if err != nil {
            file = ""
        }
    }
    if file == "" {
        file = modload::find_go_mod(wd)
    }
    if file == "" {
        return ("", "", "")
    }
    let (data, err) = os::read_file(file)
    if err != nil {
        base::fatalf("%v", err)
    }
    return (file, gover::go_mod_lookup(data, "go"), gover::go_mod_lookup(data, "toolchain"))
}

// maybe_switch_for_go_install_version reports whether the command line is go install m@v or go run m@v.
// If so, switch to the go version required to build m@v if it's higher than minVers.
function maybe_switch_for_go_install_version(mutable ld: &modload::Loader, min_vers: string) {
    if os::args.length() < 3 {
        return
    }
    let mutable cmd_flags: &flag::FlagSet = nil
    when os::args[1] is {
        "install" => {
            cmd_flags = &work::cmd_install.flag
        }
        "run" => {
            cmd_flags = &run::cmd_run.flag
        }
        _ => {
            return
        }
    }
    let modcacherw_flag = cmd_flags.lookup("modcacherw")
    if modcacherw_flag == nil {
        base::fatalf("internal error: modcacherw flag not registered for command")
    }
    let (modcacherw_val, ok) = try_as<interface { flag::Value; function is_bool_flag() -> boolean }>(modcacherw_flag.value)
    if not ok or not modcacherw_val.is_bool_flag() {
        base::fatalf("internal error: modcacherw is not a boolean flag")
    }
    let mutable pkg_arg: string = ""
    let mutable modcacherw_seen: boolean = false
    {
        let mutable args = os::args[2..]
        while args.length() > 0 {
            let mutable a = args[0]
            args = args[1..]
            if a == "--" {
                if args.length() == 0 {
                    return
                }
                pkg_arg = args[0]
                break
            }
            let mutable ok: boolean = false
            (a, ok) = strings::cut_prefix(a, "-")
            if not ok {
                pkg_arg = a
                break
            }
            a = strings::trim_prefix(a, "-")
            let (name, mutable val, has_eq) = strings::cut(a, "=")
            if name == "modcacherw" {
                if not has_eq {
                    val = "true"
                }
                {
                    let err = modcacherw_val.set(val)
                    if err != nil {
                        return
                    }
                }
                modcacherw_seen = true
                continue
            }
            if has_eq {
                continue
            }
            let f = cmd_flags.lookup(a)
            if f == nil {
                if os::args[1] == "run" {
                    return
                }
                while args.length() > 0 {
                    let a = args[0]
                    let (name, _, _) = strings::cut(a, "=")
                    if name == "-modcacherw" or name == "--modcacherw" {
                        break
                    }
                    if args.length() == 1 and not strings::has_prefix(a, "-") {
                        pkg_arg = a
                    }
                    args = args[1..]
                }
                continue
            }
            {
                let (bf, ok) = try_as<interface { function is_bool_flag() -> boolean }>(f.value)
                if not ok or not bf.is_bool_flag() {
                    if args.length() == 0 {
                        return
                    }
                    args = args[1..]
                    continue
                }
            }
        }
    }
    if not strings::contains(pkg_arg, "@") or build::is_local_import(pkg_arg) or filepath::is_abs(pkg_arg) {
        return
    }
    let (path, version, _, mutable err) = modload::parse_path_version(pkg_arg)
    if err != nil {
        base::fatalf("go: %v", err)
    }
    if path == "" or version == "" or gover::is_toolchain(path) {
        return
    }
    if not modcacherw_seen and base::in_goflags("-modcacherw") {
        let mutable fs = flag::new_flag_set("goInstallVersion", flag::EXIT_ON_ERROR)
        fs.var(modcacherw_val, "modcacherw", modcacherw_flag.usage)
        base::set_from_goflags(fs)
    }
    ld.force_use_modules = true
    ld.root_mode = modload::NO_ROOT
    modload::init(ld)
    defer ld.reset()
    let ctx = context::background()
    let mutable allowed = ld.check_allowed
    if modload::is_revision_query(path, version) {
        allowed = nil
    }
    let none_selected = function(path: string) -> string {
        return "none"
    }
    (_, err) = modload::query_packages(ld, ctx, path, version, none_selected, allowed)
    if errors::is(err, gover::err_too_new) {
        let mutable s = new_switcher(ld)
        s.error(err)
        if s.too_new != nil and gover::compare(s.too_new.go_version, min_vers) > 0 {
            switch_or_fatal(ld, ctx, err)
        }
    }
}
