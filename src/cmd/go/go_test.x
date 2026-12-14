// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/go_test.go
module main_test

import bytes
import debug.elf
import debug.macho
import debug.pe
import flag
import fmt
import go.format
import internal.godebug
import internal.platform
import internal.testenv
import io
import io.fs
import log
import math
import os
import os.exec
import path.filepath
import regexp
import runtime
import slices
import strconv
import strings
import testing
import time
import cmd.go.internal.base
import cmd.go.internal.cache
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.search
import cmd.go.internal.toolchain
import cmd.go.internal.vcs
import cmd.go.internal.vcweb.vcstest
import cmd.go.internal.web.intercept
import cmd.go.internal.work
import cmd.internal.robustio
import cmd.internal.sys
import cmd.go as cmdgo

function init() {
    os::setenv("GOVCS", "*:all")
}

let mutable can_race = false

let mutable can_m_san = false

let mutable can_a_san = false

let mutable go_host_os: string = ""

let mutable go_host_arch: string = ""

let mutable cgo_enabled: string = ""

// net_test_sem is a semaphore limiting the number of tests that may use the
// external network in parallel. If non-nil, it contains one buffer slot per
// test (send to acquire), with a low enough limit that the overall number of
// connections (summed across subprocesses) stays at or below base.NetLimit.
let mutable net_test_sem: Channel<struct {}> = nil

let exe_suffix: string = function() -> string {
    if runtime::GOOS == "windows" {
        return ".exe"
    }
    return ""
}()

function too_slow(mutable t: &testing::T, reason: string) {
    if testing::short() {
        t.common.helper()
        t.common.skipf("skipping test in -short mode: %s", reason)
    }
}

// test_goroot is the GOROOT to use when running testgo, a cmd/go binary
// build from this process's current GOROOT, but run from a different
// (temp) directory.
let mutable test_goroot: string = ""

let mutable test_gocache: string = ""

let mutable test_go: string = ""

let mutable test_tmp_dir: string = ""

let mutable test_bin: string = ""

// The TestMain function creates a go command for testing purposes and
// deletes it after the tests have been run.
export function test_main(mutable m: &testing::M) {
    if os::getenv("CMDGO_TEST_RUN_MAIN") != "" {
        cfg::set_goroot(cfg::goroot, true)
        gover::test_version = os::getenv("TESTGO_VERSION")
        toolchain::test_version_switch = os::getenv("TESTGO_VERSION_SWITCH")
        {
            let v = os::getenv("TESTGO_TOOLCHAIN_VERSION")
            if v != "" {
                work::toolchain_version = v
            }
        }
        {
            let test_goroot = os::getenv("TESTGO_GOROOT")
            if test_goroot != "" {
                work::allow_install = function(a: &work::Action) -> Error {
                    if cfg::build_n {
                        return nil
                    }
                    let rel = search::in_dir(a.target, test_goroot)
                    if rel == "" {
                        return nil
                    }
                    let mutable caller_pos = ""
                    {
                        let (_, mutable file, line, ok) = runtime::caller(1)
                        if ok {
                            {
                                let short_file = search::in_dir(file, filepath::join(test_goroot, "src"))
                                if short_file != "" {
                                    file = short_file
                                }
                            }
                            caller_pos = fmt::sprintf("%s:%d: ", file, line)
                        }
                    }
                    let notice = "This error error can occur if GOROOT is stale, in which case rerunning make.bash will fix it."
                    return fmt::errorf("%stestgo must not write to GOROOT (installing to %s) (%v)", caller_pos, filepath::join("GOROOT", rel), notice)
                }
            }
        }
        {
            let vcs_test_host = os::getenv("TESTGO_VCSTEST_HOST")
            if vcs_test_host != "" {
                vcs::vcs_test_repo_url = "http://" + vcs_test_host
                vcs::vcs_test_hosts = vcstest::hosts
                let vcs_test_tls_host = os::getenv("TESTGO_VCSTEST_TLS_HOST")
                let (vcs_test_client, err) = vcstest::tls_client(os::getenv("TESTGO_VCSTEST_CERT"))
                if err != nil {
                    fmt::fprintf(os::stderr, "loading certificates from $TESTGO_VCSTEST_CERT: %v", err)
                }
                let mutable interceptors: [intercept::Interceptor] = nil
                for host in vcstest::hosts {
                    interceptors = interceptors.appending_all([intercept::Interceptor { scheme: "http", from_host: host, to_host: vcs_test_host }, intercept::Interceptor { scheme: "https", from_host: host, to_host: vcs_test_tls_host, client: vcs_test_client }])
                }
                intercept::enable_test_hooks(interceptors)
            }
        }
        cmdgo::main()
        os::exit(0)
    }
    os::setenv("CMDGO_TEST_RUN_MAIN", "true")
    if os::getenv("GO_GCFLAGS") != "" {
        fmt::fprintf(os::stderr, "testing: warning: no tests to run\n")
        fmt::printf("cmd/go test is not compatible with $GO_GCFLAGS being set\n")
        fmt::printf("SKIP\n")
        return
    }
    flag::parse()
    if *proxy_addr != "" {
        start_proxy()
        wait race {
        }
    }
    let (top_tmpdir, mutable err) = os::mkdir_temp("", "cmd-go-test-")
    if err != nil {
        log::fatal(err)
    }
    if not (*test_work) {
        defer remove_all(top_tmpdir)
    } else {
        fmt::fprintf(os::stderr, "TESTWORK: preserving top level tempdir %s\n", top_tmpdir)
    }
    os::setenv(temp_env_name(), top_tmpdir)
    let mutable dir: string = ""
    (dir, err) = os::mkdir_temp(top_tmpdir, "tmpdir")
    if err != nil {
        log::fatal(err)
    }
    test_tmp_dir = dir
    if not (*test_work) {
        defer remove_all(test_tmp_dir)
    }
    (test_gocache, _, _) = cache::default_dir()
    if testenv::has_go_build() {
        test_bin = filepath::join(test_tmp_dir, "testbin")
        {
            let err = os::mkdir(test_bin, 0o777)
            if err != nil {
                log::fatal(err)
            }
        }
        test_go = filepath::join(test_bin, "go" + exe_suffix)
        let (gotool, mutable err) = testenv::go_tool()
        if err != nil {
            fmt::fprintln(os::stderr, "locating go tool: ", err)
            os::exit(2)
        }
        let go_env = function(name: string) -> string {
            let (out, err) = exec::command(gotool, "env", name).combined_output()
            if err != nil {
                fmt::fprintf(os::stderr, "go env %s: %v\n%s", name, err, out)
                os::exit(2)
            }
            return strings::trim_space(out as string)
        }
        test_goroot = go_env("GOROOT")
        os::setenv("TESTGO_GOROOT", test_goroot)
        os::setenv("GOROOT", test_goroot)
        go_host_os = go_env("GOHOSTOS")
        os::setenv("TESTGO_GOHOSTOS", go_host_os)
        go_host_arch = go_env("GOHOSTARCH")
        os::setenv("TESTGO_GOHOSTARCH", go_host_arch)
        cgo_enabled = go_env("CGO_ENABLED")
        let mutable test_exe: string = ""
        (test_exe, err) = os::executable()
        if err != nil {
            log::fatal(err)
        }
        {
            let err = os::symlink(test_exe, test_go)
            if err != nil {
                let (mutable src, mutable err) = os::open(test_exe)
                if err != nil {
                    log::fatal(err)
                }
                defer src.close()
                let mutable dst: &os::File = nil
                (dst, err) = os::open_file(test_go, os::O_WRONLY | os::O_CREATE | os::O_EXCL, 0o777)
                if err != nil {
                    log::fatal(err)
                }
                (_, err) = io::copy(dst, src)
                {
                    let close_err = dst.close()
                    if err == nil {
                        err = close_err
                    }
                }
                if err != nil {
                    log::fatal(err)
                }
            }
        }
        let mutable out: [byte] = nil
        (out, err) = exec::command(gotool, "env", "GOCACHE").combined_output()
        if err != nil {
            fmt::fprintf(os::stderr, "could not find testing GOCACHE: %v\n%s", err, out)
            os::exit(2)
        }
        test_gocache = strings::trim_space(out as string)
        can_m_san = testenv::has_cgo() and platform::m_san_supported(runtime::GOOS, runtime::GOARCH)
        can_a_san = testenv::has_cgo() and platform::a_san_supported(runtime::GOOS, runtime::GOARCH)
        can_race = testenv::has_cgo() and platform::race_detector_supported(runtime::GOOS, runtime::GOARCH)
        if is_alpine_linux() or runtime::COMPILER == "gccgo" {
            can_race = false
        }
    }
    {
        let (n, limited) = base::net_limit()
        if limited and n > 0 {
            let net_test_limit = math::sqrt(n as float) as integer
            net_test_sem = Channel<struct {}>::new(net_test_limit)
            let reduced_limit = fmt::sprintf(",%s=%d", base::net_limit_godebug.name(), n / net_test_limit)
            os::setenv("GODEBUG", os::getenv("GODEBUG") + reduced_limit)
        }
    }
    os::setenv("GOENV", "off")
    os::unsetenv("GOFLAGS")
    os::unsetenv("GOBIN")
    os::unsetenv("GOPATH")
    os::unsetenv("GIT_ALLOW_PROTOCOL")
    os::setenv("HOME", "/test-go-home-does-not-exist")
    os::setenv("CCACHE_DISABLE", "1")
    if cfg::getenv("GOCACHE") == "" {
        os::setenv("GOCACHE", test_gocache)
    }
    if testenv::builder() != "" or os::getenv("GIT_TRACE_CURL") == "1" {
        os::setenv("GIT_TRACE_CURL", "1")
        os::setenv("GIT_TRACE_CURL_NO_DATA", "1")
        os::setenv("GIT_REDACT_COOKIES", "o,SSO,GSSO_Uberproxy")
    }
    let r = m.run()
    if not (*test_work) {
        remove_all(test_tmp_dir)
    }
    if not (*test_work) {
        let mutable extra_files: [string] = nil
        let mutable extra_dirs: [string] = nil
        let err = filepath::walk_dir(top_tmpdir, function(mutable path: string, d: fs::DirEntry, err: Error) -> Error {
            if err != nil {
                return err
            }
            if path == top_tmpdir {
                return nil
            }
            {
                let (rel, err) = filepath::rel(top_tmpdir, path)
                if err == nil {
                    path = rel
                }
            }
            if d.is_dir() {
                extra_dirs = extra_dirs.appending(path)
            } else {
                extra_files = extra_files.appending(path)
            }
            return nil
        })
        if err != nil {
            log::fatal(err)
        }
        if extra_files.length() > 0 {
            log::fatalf("unexpected files left in tmpdir: %q", extra_files)
        } else if extra_dirs.length() > 0 {
            log::fatalf("unexpected subdirectories left in tmpdir: %q", extra_dirs)
        }
        remove_all(top_tmpdir)
    }
    os::exit(r)
}

function is_alpine_linux() -> boolean {
    if runtime::GOOS != "linux" {
        return false
    }
    let (fi, err) = os::lstat("/etc/alpine-release")
    return err == nil and fi.mode().is_regular()
}

// The length of an mtime tick on this system. This is an estimate of
// how long we need to sleep to ensure that the mtime of two files is
// different.
// We used to try to be clever but that didn't always work (see golang.org/issue/12205).
let mtime_tick: time::Duration = 1 * time::SECOND

// Manage a single run of the testgo binary.
struct TestgoData {
    t: &testing::T,
    temps: [string],
    env: [string],
    tempdir: string,
    ran: boolean,
    in_parallel: boolean,
    stdout: bytes::Buffer,
    stderr: bytes::Buffer,
    exec_dir: string,
}

// skip_if_gccgo skips the test if using gccgo.
function skip_if_gccgo(mutable t: &testing::T, msg: string) {
    if runtime::COMPILER == "gccgo" {
        t.common.skipf("skipping test not supported on gccgo: %s", msg)
    }
}

// testgo sets up for a test that runs testgo.
function testgo(mutable t: &testing::T) -> &TestgoData {
    t.common.helper()
    testenv::must_have_go_build(t)
    testenv::skip_if_short_and_slow(t)
    return &TestgoData { t: t }
}

// TestgoData.must gives a fatal error if err is not nil.
function (mutable tg: &TestgoData).must(err: Error) {
    tg.t.common.helper()
    if err != nil {
        tg.t.common.fatal(err)
    }
}

// TestgoData.check gives a test non-fatal error if err is not nil.
function (mutable tg: &TestgoData).check(err: Error) {
    tg.t.common.helper()
    if err != nil {
        tg.t.common.error(err)
    }
}

// TestgoData.parallel runs the test in parallel by calling t.Parallel.
function (mutable tg: &TestgoData).parallel() {
    tg.t.common.helper()
    if tg.ran {
        tg.t.common.fatal("internal testsuite error: call to parallel after run")
    }
    for e in tg.env {
        if strings::has_prefix(e, "GOROOT=") or strings::has_prefix(e, "GOPATH=") or strings::has_prefix(e, "GOBIN=") {
            let val = e[strings::index(e, "=") + 1..]
            if strings::has_prefix(val, "testdata") or strings::has_prefix(val, "./testdata") {
                tg.t.common.fatalf("internal testsuite error: call to parallel with testdata in environment (%s)", e)
            }
        }
    }
    tg.in_parallel = true
    tg.t.parallel()
}

// TestgoData.pwd returns the current directory.
function (mutable tg: &TestgoData).pwd() -> string {
    tg.t.common.helper()
    let (wd, err) = os::getwd()
    if err != nil {
        tg.t.common.fatalf("could not get working directory: %v", err)
    }
    return wd
}

// TestgoData.sleep sleeps for one tick, where a tick is a conservative estimate
// of how long it takes for a file modification to get a different
// mtime.
function (tg: &TestgoData).sleep() {
    time::sleep(mtime_tick)
}

// TestgoData.setenv sets an environment variable to use when running the test go
// command.
function (mutable tg: &TestgoData).setenv(name: string, val: string) {
    tg.t.common.helper()
    tg.unsetenv(name)
    tg.env = tg.env.appending(name + "=" + val)
}

// TestgoData.unsetenv removes an environment variable.
function (mutable tg: &TestgoData).unsetenv(name: string) {
    if tg.env == nil {
        tg.env = (nil as [string]).extend(os::environ())
        tg.env = tg.env.appending_all(["GO111MODULE=off", "TESTGONETWORK=panic"])
        if testing::short() {
            tg.env = tg.env.appending("TESTGOVCSREMOTE=panic")
        }
    }
    for (i, v) in tg.env {
        if strings::has_prefix(v, name + "=") {
            tg.env = slices::delete(tg.env, i, i + 1)
            break
        }
    }
}

function (tg: &TestgoData).go_tool() -> string {
    return test_go
}

// TestgoData.do_run runs the test go command, recording stdout and stderr and
// returning exit status.
function (mutable tg: &TestgoData).do_run(args: [string]) -> Error {
    tg.t.common.helper()
    if not tg.in_parallel {
        tg.t.common.fatal("all tests using testgoData must run in parallel")
    }
    for arg in args {
        if strings::has_prefix(arg, "testdata") or strings::has_prefix(arg, "./testdata") {
            tg.t.common.fatal("internal testsuite error: parallel run using testdata")
        }
    }
    let mutable has_goroot = false
    for v in tg.env {
        if strings::has_prefix(v, "GOROOT=") {
            has_goroot = true
            break
        }
    }
    let prog = tg.go_tool()
    if not has_goroot {
        tg.setenv("GOROOT", test_goroot)
    }
    tg.t.common.logf("running testgo %v", args)
    let mutable cmd = testenv::command(tg.t, prog, args...)
    tg.stdout.reset()
    tg.stderr.reset()
    cmd.dir = tg.exec_dir
    cmd.stdout = &tg.stdout
    cmd.stderr = &tg.stderr
    cmd.env = tg.env
    let status = cmd.run()
    if tg.stdout.len() > 0 {
        tg.t.common.log("standard output:")
        tg.t.common.log(tg.stdout.string())
    }
    if tg.stderr.len() > 0 {
        tg.t.common.log("standard error:")
        tg.t.common.log(tg.stderr.string())
    }
    tg.ran = true
    return status
}

// TestgoData.run runs the test go command, and expects it to succeed.
function (mutable tg: &TestgoData).run(args: [string]...) {
    tg.t.common.helper()
    {
        let status = tg.do_run(args)
        if status != nil {
            let (wd, _) = os::getwd()
            tg.t.common.logf("go %v failed unexpectedly in %s: %v", args, wd, status)
            tg.t.common.fail_now()
        }
    }
}

// TestgoData.run_fail runs the test go command, and expects it to fail.
function (mutable tg: &TestgoData).run_fail(args: [string]...) {
    tg.t.common.helper()
    {
        let status = tg.do_run(args)
        if status == nil {
            tg.t.common.fatal("testgo succeeded unexpectedly")
        } else {
            tg.t.common.log("testgo failed as expected:", status)
        }
    }
}

// TestgoData.get_stdout returns standard output of the testgo run as a string.
function (mutable tg: &TestgoData).get_stdout() -> string {
    tg.t.common.helper()
    if not tg.ran {
        tg.t.common.fatal("internal testsuite error: stdout called before run")
    }
    return tg.stdout.string()
}

// TestgoData.get_stderr returns standard error of the testgo run as a string.
function (mutable tg: &TestgoData).get_stderr() -> string {
    tg.t.common.helper()
    if not tg.ran {
        tg.t.common.fatal("internal testsuite error: stdout called before run")
    }
    return tg.stderr.string()
}

// TestgoData.do_grep_match looks for a regular expression in a buffer, and returns
// whether it is found. The regular expression is matched against
// each line separately, as with the grep command.
function (mutable tg: &TestgoData).do_grep_match(match: string, mutable b: &bytes::Buffer) -> boolean {
    tg.t.common.helper()
    if not tg.ran {
        tg.t.common.fatal("internal testsuite error: grep called before run")
    }
    let mutable re = regexp::must_compile(match)
    for ln in bytes::split(b.bytes(), ['\n']) {
        if re.match(ln) {
            return true
        }
    }
    return false
}

// TestgoData.do_grep looks for a regular expression in a buffer and fails if it
// is not found. The name argument is the name of the output we are
// searching, "output" or "error". The msg argument is logged on
// failure.
function (mutable tg: &TestgoData).do_grep(match: string, b: &bytes::Buffer, name: string, msg: string) {
    tg.t.common.helper()
    if not tg.do_grep_match(match, b) {
        tg.t.common.log(msg)
        tg.t.common.logf("pattern %v not found in standard %s", match, name)
        tg.t.common.fail_now()
    }
}

// TestgoData.grep_stdout looks for a regular expression in the test run's
// standard output and fails, logging msg, if it is not found.
function (mutable tg: &TestgoData).grep_stdout(match: string, msg: string) {
    tg.t.common.helper()
    tg.do_grep(match, &tg.stdout, "output", msg)
}

// TestgoData.grep_stderr looks for a regular expression in the test run's
// standard error and fails, logging msg, if it is not found.
function (mutable tg: &TestgoData).grep_stderr(match: string, msg: string) {
    tg.t.common.helper()
    tg.do_grep(match, &tg.stderr, "error", msg)
}

// TestgoData.grep_both looks for a regular expression in the test run's standard
// output or stand error and fails, logging msg, if it is not found.
function (mutable tg: &TestgoData).grep_both(match: string, msg: string) {
    tg.t.common.helper()
    if not tg.do_grep_match(match, &tg.stdout) and not tg.do_grep_match(match, &tg.stderr) {
        tg.t.common.log(msg)
        tg.t.common.logf("pattern %v not found in standard output or standard error", match)
        tg.t.common.fail_now()
    }
}

// TestgoData.do_grep_not looks for a regular expression in a buffer and fails if
// it is found. The name and msg arguments are as for doGrep.
function (mutable tg: &TestgoData).do_grep_not(match: string, b: &bytes::Buffer, name: string, msg: string) {
    tg.t.common.helper()
    if tg.do_grep_match(match, b) {
        tg.t.common.log(msg)
        tg.t.common.logf("pattern %v found unexpectedly in standard %s", match, name)
        tg.t.common.fail_now()
    }
}

// TestgoData.grep_stdout_not looks for a regular expression in the test run's
// standard output and fails, logging msg, if it is found.
function (mutable tg: &TestgoData).grep_stdout_not(match: string, msg: string) {
    tg.t.common.helper()
    tg.do_grep_not(match, &tg.stdout, "output", msg)
}

// TestgoData.grep_stderr_not looks for a regular expression in the test run's
// standard error and fails, logging msg, if it is found.
function (mutable tg: &TestgoData).grep_stderr_not(match: string, msg: string) {
    tg.t.common.helper()
    tg.do_grep_not(match, &tg.stderr, "error", msg)
}

// TestgoData.grep_both_not looks for a regular expression in the test run's
// standard output or standard error and fails, logging msg, if it is
// found.
function (mutable tg: &TestgoData).grep_both_not(match: string, msg: string) {
    tg.t.common.helper()
    if tg.do_grep_match(match, &tg.stdout) or tg.do_grep_match(match, &tg.stderr) {
        tg.t.common.log(msg)
        tg.t.common.fatalf("pattern %v found unexpectedly in standard output or standard error", match)
    }
}

// TestgoData.do_grep_count counts the number of times a regexp is seen in a buffer.
function (mutable tg: &TestgoData).do_grep_count(match: string, mutable b: &bytes::Buffer) -> integer {
    tg.t.common.helper()
    if not tg.ran {
        tg.t.common.fatal("internal testsuite error: doGrepCount called before run")
    }
    let mutable re = regexp::must_compile(match)
    let mutable c = 0
    for ln in bytes::split(b.bytes(), ['\n']) {
        if re.match(ln) {
            c += 1
        }
    }
    return c
}

// TestgoData.grep_count_both returns the number of times a regexp is seen in both
// standard output and standard error.
function (mutable tg: &TestgoData).grep_count_both(match: string) -> integer {
    tg.t.common.helper()
    return tg.do_grep_count(match, &tg.stdout) + tg.do_grep_count(match, &tg.stderr)
}

// TestgoData.creating_temp records that the test plans to create a temporary file
// or directory. If the file or directory exists already, it will be
// removed. When the test completes, the file or directory will be
// removed if it exists.
function (mutable tg: &TestgoData).creating_temp(path: string) {
    tg.t.common.helper()
    if filepath::is_abs(path) and not strings::has_prefix(path, tg.tempdir) {
        tg.t.common.fatalf("internal testsuite error: creatingTemp(%q) with absolute path not in temporary directory", path)
    }
    tg.must(robustio::remove_all(path))
    tg.temps = tg.temps.appending(path)
}

// TestgoData.make_tempdir makes a temporary directory for a run of testgo. If
// the temporary directory was already created, this does nothing.
function (mutable tg: &TestgoData).make_tempdir() {
    tg.t.common.helper()
    if tg.tempdir == "" {
        let mutable err: Error = nil
        (tg.tempdir, err) = os::mkdir_temp("", "gotest")
        tg.must(err)
    }
}

// TestgoData.temp_file adds a temporary file for a run of testgo.
function (mutable tg: &TestgoData).temp_file(path: string, contents: string) {
    tg.t.common.helper()
    tg.make_tempdir()
    tg.must(os::mkdir_all(filepath::join(tg.tempdir, filepath::dir(path)), 0o755))
    let mutable bytes = contents as [byte]
    if strings::has_suffix(path, ".go") {
        let (formatted, err) = format::source(bytes)
        if err == nil {
            bytes = formatted
        }
    }
    tg.must(os::write_file(filepath::join(tg.tempdir, path), bytes, 0o644))
}

// TestgoData.temp_dir adds a temporary directory for a run of testgo.
function (mutable tg: &TestgoData).temp_dir(path: string) {
    tg.t.common.helper()
    tg.make_tempdir()
    {
        let err = os::mkdir_all(filepath::join(tg.tempdir, path), 0o755)
        if err != nil and not os::is_exist(err) {
            tg.t.common.fatal(err)
        }
    }
}

// TestgoData.path returns the absolute pathname to file with the temporary
// directory.
function (mutable tg: &TestgoData).path(name: string) -> string {
    tg.t.common.helper()
    if tg.tempdir == "" {
        tg.t.common.fatalf("internal testsuite error: path(%q) with no tempdir", name)
    }
    if name == "." {
        return tg.tempdir
    }
    return filepath::join(tg.tempdir, name)
}

// TestgoData.must_exist fails if path does not exist.
function (mutable tg: &TestgoData).must_exist(path: string) {
    tg.t.common.helper()
    {
        let (_, err) = os::stat(path)
        if err != nil {
            if os::is_not_exist(err) {
                tg.t.common.fatalf("%s does not exist but should", path)
            }
            tg.t.common.fatalf("%s stat failed: %v", path, err)
        }
    }
}

// TestgoData.must_not_exist fails if path exists.
function (mutable tg: &TestgoData).must_not_exist(path: string) {
    tg.t.common.helper()
    {
        let (_, err) = os::stat(path)
        if err == nil or not os::is_not_exist(err) {
            tg.t.common.fatalf("%s exists but should not (%v)", path, err)
        }
    }
}

// TestgoData.want_executable fails with msg if path is not executable.
function (mutable tg: &TestgoData).want_executable(path: string, msg: string) {
    tg.t.common.helper()
    {
        let (st, err) = os::stat(path)
        if err != nil {
            if not os::is_not_exist(err) {
                tg.t.common.log(err)
            }
            tg.t.common.fatal(msg)
        } else {
            if runtime::GOOS != "windows" and st.mode() & 0o111 == 0 {
                tg.t.common.fatalf("binary %s exists but is not executable", path)
            }
        }
    }
}

// TestgoData.is_stale reports whether pkg is stale, and why
function (mutable tg: &TestgoData).is_stale(pkg: string) -> (boolean, string) {
    tg.t.common.helper()
    tg.run("list", "-f", "{{.Stale}}:{{.StaleReason}}", pkg)
    let v = strings::trim_space(tg.get_stdout())
    let f = strings::split_n(v, ":", 2)
    if f.length() == 2 {
        when f[0] is {
            "true" => {
                return (true, f[1])
            }
            "false" => {
                return (false, f[1])
            }
        }
    }
    tg.t.common.fatalf("unexpected output checking staleness of package %v: %v", pkg, v)
    panic("unreachable")
}

// TestgoData.want_stale fails with msg if pkg is not stale.
function (mutable tg: &TestgoData).want_stale(pkg: string, reason: string, msg: string) {
    tg.t.common.helper()
    let (stale, why) = tg.is_stale(pkg)
    if not stale {
        tg.t.common.fatal(msg)
    }
    if (reason == "" and why != "") or (not strings::contains(why, reason) and not strings::contains(why, "not installed but available in build cache")) {
        tg.t.common.errorf("wrong reason for Stale=true: %q, want %q", why, reason)
    }
}

// TestgoData.want_not_stale fails with msg if pkg is stale.
function (mutable tg: &TestgoData).want_not_stale(pkg: string, reason: string, msg: string) {
    tg.t.common.helper()
    let (stale, why) = tg.is_stale(pkg)
    if stale {
        tg.t.common.fatal(msg)
    }
    if (reason == "" and why != "") or not strings::contains(why, reason) {
        tg.t.common.errorf("wrong reason for Stale=false: %q, want %q", why, reason)
    }
}

// If -testwork is specified, the test prints the name of the temp directory
// and does not remove it when done, so that a programmer can
// poke at the test file tree afterward.
let test_work = flag::bool("testwork", false, "")

// TestgoData.cleanup cleans up a test that runs testgo.
function (mutable tg: &TestgoData).cleanup() {
    tg.t.common.helper()
    if *test_work {
        if tg.tempdir != "" {
            tg.t.common.logf("TESTWORK=%s\n", tg.path("."))
        }
        return
    }
    for path in tg.temps {
        tg.check(remove_all(path))
    }
    if tg.tempdir != "" {
        tg.check(remove_all(tg.tempdir))
    }
}

function remove_all(dir: string) -> Error {
    filepath::walk_dir(dir, function(path: string, info: fs::DirEntry, err: Error) -> Error {
        if err != nil or info.is_dir() {
            os::chmod(path, 0o777)
        }
        return nil
    })
    return robustio::remove_all(dir)
}

export function test_new_release_rebuilds_stale_packages_in_gopath(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping lengthy test in short mode")
    }
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_dir("gocache")
    tg.setenv("GOCACHE", tg.path("gocache"))
    let mutable dirs: [string] = nil
    tg.run("list", "-deps", "runtime")
    let pkgs = strings::split(strings::trim_space(tg.get_stdout()), "\n")
    for pkg in pkgs {
        dirs = dirs.appending(filepath::join("src", pkg))
    }
    dirs = dirs.appending_all([filepath::join("pkg/tool", go_host_os + "_" + go_host_arch), "pkg/include"])
    for copydir in dirs {
        let srcdir = filepath::join(test_goroot, copydir)
        tg.temp_dir(filepath::join("goroot", copydir))
        let err = filepath::walk_dir(srcdir, function(path: string, info: fs::DirEntry, mutable err: Error) -> Error {
            if err != nil {
                return err
            }
            if info.is_dir() {
                return nil
            }
            let mutable srcrel: string = ""
            (srcrel, err) = filepath::rel(srcdir, path)
            if err != nil {
                return err
            }
            let dest = filepath::join("goroot", copydir, srcrel)
            {
                let (_, err) = os::stat(dest)
                if err == nil {
                    return nil
                }
            }
            let mutable data: [byte] = nil
            (data, err) = os::read_file(path)
            if err != nil {
                return err
            }
            tg.temp_file(dest, data as string)
            if strings::contains(copydir, filepath::join("pkg", "tool")) {
                os::chmod(tg.path(dest), 0o777)
            }
            return nil
        })
        if err != nil {
            t.common.fatal(err)
        }
    }
    tg.setenv("GOROOT", tg.path("goroot"))
    let add_var = function(name: string, idx: integer) -> () -> unit {
        let (mutable data, err) = os::read_file(name)
        if err != nil {
            t.common.fatal(err)
        }
        let old = data
        data = data.extend(fmt::sprintf("var DummyUnusedVar%d bool\n", idx))
        {
            let err = os::write_file(name, data.appending('\n'), 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        tg.sleep()
        return function() {
            {
                let err = os::write_file(name, old, 0o666)
                if err != nil {
                    t.common.fatal(err)
                }
            }
        }
    }
    tg.temp_file("d1/src/p1/p1.go", "package main; func main(){}")
    tg.setenv("GOPATH", tg.path("d1"))
    tg.run("install", "p1")
    tg.want_not_stale("p1", "", "./testgo list claims p1 is stale, incorrectly, before any changes")
    let sys = tg.path("goroot/src/internal/runtime/sys/sys.go")
    tg.sleep()
    let mutable restore = add_var(sys, 0)
    restore()
    tg.want_not_stale("p1", "", "./testgo list claims p1 is stale, incorrectly, after updating mtime of internal/runtime/sys/sys.go")
    restore = add_var(sys, 1)
    defer restore()
    tg.want_stale("p1", "stale dependency: internal/runtime/sys", "./testgo list claims p1 is NOT stale, incorrectly, after changing sys.go")
    restore()
    tg.want_not_stale("p1", "", "./testgo list claims p1 is stale, incorrectly, after changing back to old release")
    add_var(sys, 2)
    tg.want_stale("p1", "stale dependency: internal/runtime/sys", "./testgo list claims p1 is NOT stale, incorrectly, after changing sys.go again")
    tg.run("install", "p1")
    tg.want_not_stale("p1", "", "./testgo list claims p1 is stale after building with new release")
    restore()
    tg.want_stale("p1", "not installed but available in build cache", "./testgo list claims p1 is NOT stale, incorrectly, after restoring sys.go")
    tg.run("install", "p1")
    tg.want_not_stale("p1", "", "./testgo list claims p1 is stale after building with old release")
}

// Issue 4104.
export function test_go_test_with_package_listed_multiple_times(mutable t: &testing::T) {
    too_slow(t, "links and runs a test")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.run("test", "errors", "errors", "errors", "errors", "errors")
    if strings::contains(strings::trim_space(tg.get_stdout()), "\n") {
        t.common.error("go test errors errors errors errors errors tested the same package multiple times")
    }
}

export function test_go_list_has_a_consistent_order(mutable t: &testing::T) {
    too_slow(t, "walks all of GOROOT/src twice")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.run("list", "std")
    let first = tg.get_stdout()
    tg.run("list", "std")
    if first != tg.get_stdout() {
        t.common.error("go list std ordering is inconsistent")
    }
}

export function test_go_list_std_does_not_include_commands(t: &testing::T) {
    too_slow(t, "walks all of GOROOT/src")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.run("list", "std")
    tg.grep_stdout_not("cmd/", "go list std shows commands")
}

export function test_go_list_cmd_only_shows_commands(mutable t: &testing::T) {
    skip_if_gccgo(t, "gccgo does not have GOROOT")
    too_slow(t, "walks all of GOROOT/src/cmd")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.run("list", "cmd")
    let out = strings::trim_space(tg.get_stdout())
    for line in strings::split(out, "\n") {
        if not strings::contains(line, "cmd/") {
            t.common.error("go list cmd shows non-commands")
            break
        }
    }
}

export function test_go_list_deps(mutable t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_dir("src/p1/p2/p3/p4")
    tg.setenv("GOPATH", tg.path("."))
    tg.temp_file("src/p1/p.go", "package p1\nimport _ \"p1/p2\"\n")
    tg.temp_file("src/p1/p2/p.go", "package p2\nimport _ \"p1/p2/p3\"\n")
    tg.temp_file("src/p1/p2/p3/p.go", "package p3\nimport _ \"p1/p2/p3/p4\"\n")
    tg.temp_file("src/p1/p2/p3/p4/p.go", "package p4\n")
    tg.run("list", "-f", "{{.Deps}}", "p1")
    tg.grep_stdout("p1/p2/p3/p4", "Deps(p1) does not mention p4")
    tg.run("list", "-deps", "p1")
    tg.grep_stdout("p1/p2/p3/p4", "-deps p1 does not mention p4")
    if runtime::COMPILER != "gccgo" {
        tg.run("list", "-deps", "math")
        let mutable want = "unsafe\ninternal/cpu\nmath/bits\nmath\n"
        let out = tg.stdout.string()
        if not strings::contains(out, "internal/cpu") {
            want = "unsafe\nmath/bits\nmath\n"
        }
        if tg.stdout.string() != want {
            t.common.fatalf("list -deps math: wrong order\nhave %q\nwant %q", tg.stdout.string(), want)
        }
    }
}

export function test_go_list_compiled_cgo(mutable t: &testing::T) {
    too_slow(t, "compiles cgo files")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.make_tempdir()
    tg.setenv("GOCACHE", tg.tempdir)
    tg.run("list", "-f", "{{join .CgoFiles \"\\n\"}}", "net")
    if tg.stdout.string() == "" {
        t.common.skip("net does not use cgo")
    }
    if strings::contains(tg.stdout.string(), tg.tempdir) {
        t.common.fatalf(".CgoFiles unexpectedly mentioned cache %s", tg.tempdir)
    }
    tg.run("list", "-compiled", "-f", "{{.Dir}}{{\"\\n\"}}{{join .CompiledGoFiles \"\\n\"}}", "net")
    if not strings::contains(tg.stdout.string(), tg.tempdir) {
        t.common.fatalf(".CompiledGoFiles with -compiled did not mention cache %s", tg.tempdir)
    }
    let mutable dir = ""
    for file in strings::split(tg.stdout.string(), "\n") {
        if file == "" {
            continue
        }
        if dir == "" {
            dir = file
            continue
        }
        if not strings::contains(file, "/") and not strings::contains(file, "\\") {
            file = filepath::join(dir, file)
        }
        {
            let (_, err) = os::stat(file)
            if err != nil {
                t.common.fatalf("cannot find .CompiledGoFiles result %s: %v", file, err)
            }
        }
    }
}

export function test_go_list_export(mutable t: &testing::T) {
    too_slow(t, "runs build for -export")
    skip_if_gccgo(t, "gccgo does not have standard packages")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.make_tempdir()
    tg.setenv("GOCACHE", tg.tempdir)
    tg.run("list", "-f", "{{.Export}}", "strings")
    if tg.stdout.string() != "" {
        t.common.fatalf(".Export without -export unexpectedly set")
    }
    tg.run("list", "-export", "-f", "{{.Export}}", "strings")
    let file = strings::trim_space(tg.stdout.string())
    if file == "" {
        t.common.fatalf(".Export with -export was empty")
    }
    {
        let (_, err) = os::stat(file)
        if err != nil {
            t.common.fatalf("cannot find .Export result %s: %v", file, err)
        }
    }
    tg.run("list", "-export", "-f", "{{.BuildID}}", "strings")
    let build_id = strings::trim_space(tg.stdout.string())
    if build_id == "" {
        t.common.fatalf(".BuildID with -export was empty")
    }
    tg.run("tool", "buildid", file)
    let tool_build_id = strings::trim_space(tg.stdout.string())
    if build_id != tool_build_id {
        t.common.fatalf(".BuildID with -export %q disagrees with 'go tool buildid' %q", build_id, tool_build_id)
    }
}

// Issue 4096. Validate the output of unsuccessful go install foo/quxx.
export function test_unsuccessful_go_install_should_mention_missing_package(mutable t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.run_fail("install", "foo/quxx")
    if tg.grep_count_both("cannot find package \"foo/quxx\" in any of") != 1 {
        t.common.error("go install foo/quxx expected error: .*cannot find package \"foo/quxx\" in any of")
    }
}

export function test_goroot_search_failure_reporting(mutable t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.run_fail("install", "foo/quxx")
    if tg.grep_count_both(regexp::quote_meta(filepath::join("foo", "quxx")) + " \\(from \\$GOROOT\\)$") != 1 {
        t.common.error("go install foo/quxx expected error: .*foo/quxx (from $GOROOT)")
    }
}

export function test_multiple_gopath_entries_reported_separately(mutable t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    let sep = filepath::LIST_SEPARATOR as string
    tg.setenv("GOPATH", filepath::join(tg.pwd(), "testdata", "a") + sep + filepath::join(tg.pwd(), "testdata", "b"))
    tg.run_fail("install", "foo/quxx")
    if tg.grep_count_both("testdata[/\\\\].[/\\\\]src[/\\\\]foo[/\\\\]quxx") != 2 {
        t.common.error("go install foo/quxx expected error: .*testdata/a/src/foo/quxx (from $GOPATH)\\n.*testdata/b/src/foo/quxx")
    }
}

// Test (from $GOPATH) annotation is reported for the first GOPATH entry,
export function test_mention_gopath_in_first_gopath_entry(mutable t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    let sep = filepath::LIST_SEPARATOR as string
    tg.setenv("GOPATH", filepath::join(tg.pwd(), "testdata", "a") + sep + filepath::join(tg.pwd(), "testdata", "b"))
    tg.run_fail("install", "foo/quxx")
    if tg.grep_count_both(regexp::quote_meta(filepath::join("testdata", "a", "src", "foo", "quxx")) + " \\(from \\$GOPATH\\)$") != 1 {
        t.common.error("go install foo/quxx expected error: .*testdata/a/src/foo/quxx (from $GOPATH)")
    }
}

// but not on the second.
export function test_mention_gopath_not_on_second_entry(mutable t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    let sep = filepath::LIST_SEPARATOR as string
    tg.setenv("GOPATH", filepath::join(tg.pwd(), "testdata", "a") + sep + filepath::join(tg.pwd(), "testdata", "b"))
    tg.run_fail("install", "foo/quxx")
    if tg.grep_count_both(regexp::quote_meta(filepath::join("testdata", "b", "src", "foo", "quxx")) + "$") != 1 {
        t.common.error("go install foo/quxx expected error: .*testdata/b/src/foo/quxx")
    }
}

function home_env_name() -> string {
    when runtime::GOOS is {
        "windows" => {
            return "USERPROFILE"
        }
        "plan9" => {
            return "home"
        }
        _ => {
            return "HOME"
        }
    }
}

function temp_env_name() -> string {
    when runtime::GOOS is {
        "windows" => {
            return "TMP"
        }
        "plan9" => {
            return "TMPDIR"
        }
        _ => {
            return "TMPDIR"
        }
    }
}

function path_env_name() -> string {
    when runtime::GOOS is {
        "plan9" => {
            return "path"
        }
        _ => {
            return "PATH"
        }
    }
}

export function test_default_gopath(t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_dir("home/go")
    tg.setenv(home_env_name(), tg.path("home"))
    tg.setenv("TEST_TELEMETRY_DIR", "/no-telemetry-dir")
    tg.run("env", "GOPATH")
    tg.grep_stdout(regexp::quote_meta(tg.path("home/go")), "want GOPATH=$HOME/go")
    tg.setenv("GOROOT", tg.path("home/go"))
    tg.run("env", "GOPATH")
    tg.grep_stdout_not(".", "want unset GOPATH because GOROOT=$HOME/go")
    tg.setenv("GOROOT", tg.path("home/go") + "/")
    tg.run("env", "GOPATH")
    tg.grep_stdout_not(".", "want unset GOPATH because GOROOT=$HOME/go/")
}

export function test_default_gopath_printed_search_list(t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.setenv("GOPATH", "")
    tg.temp_dir("home")
    tg.setenv(home_env_name(), tg.path("home"))
    tg.setenv("TEST_TELEMETRY_DIR", "/no-telemetry-dir")
    tg.run_fail("install", "github.com/golang/example/hello")
    tg.grep_stderr(regexp::quote_meta(tg.path("home/go/src/github.com/golang/example/hello")) + ".*from \\$GOPATH", "expected default GOPATH")
}

export function test_ldflags_arguments_with_spaces_issue3941(t: &testing::T) {
    skip_if_gccgo(t, "gccgo does not support -ldflags -X")
    too_slow(t, "compiles and links a binary")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("main.go", "package main\n\t\tvar extern string\n\t\tfunc main() {\n\t\t\tprintln(extern)\n\t\t}")
    tg.run("run", "-ldflags", "-X \"main.extern=hello world\"", tg.path("main.go"))
    tg.grep_stderr("^hello world", "ldflags -X \"main.extern=hello world\"' failed")
}

export function test_ld_flags_long_arguments_issue42295(mutable t: &testing::T) {
    skip_if_gccgo(t, "gccgo does not support -ldflags -X")
    too_slow(t, "compiles and links a binary")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("main.go", "package main\n\t\tvar extern string\n\t\tfunc main() {\n\t\t\tprint(extern)\n\t\t}")
    let test_str = "test test test test test \n\\ "
    let mutable buf = strings::Builder {}
    while buf.len() < sys::EXEC_ARG_LENGTH_LIMIT + 1 {
        buf.write_string(test_str)
    }
    tg.run("run", "-ldflags", fmt::sprintf("-X \"main.extern=%s\"", buf.string()), tg.path("main.go"))
    if tg.stderr.string() != buf.string() {
        t.common.errorf("strings differ")
    }
}

export function test_go_test_dash_c_dash_o_controls_binary_location(t: &testing::T) {
    skip_if_gccgo(t, "gccgo has no standard packages")
    too_slow(t, "compiles and links a test binary")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.make_tempdir()
    tg.run("test", "-c", "-o", tg.path("myerrors.test" + exe_suffix), "errors")
    tg.want_executable(tg.path("myerrors.test" + exe_suffix), "go test -c -o myerrors.test did not create myerrors.test")
}

export function test_go_test_dash_o_writes_binary(t: &testing::T) {
    skip_if_gccgo(t, "gccgo has no standard packages")
    too_slow(t, "compiles and runs a test binary")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.make_tempdir()
    tg.run("test", "-o", tg.path("myerrors.test" + exe_suffix), "errors")
    tg.want_executable(tg.path("myerrors.test" + exe_suffix), "go test -o myerrors.test did not create myerrors.test")
}

// Issue 4515.
export function test_install_with_tags(mutable t: &testing::T) {
    too_slow(t, "compiles and links binaries")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_dir("bin")
    tg.temp_file("src/example/a/main.go", "package main\n\t\tfunc main() {}")
    tg.temp_file("src/example/b/main.go", "// +build mytag\n\n\t\tpackage main\n\t\tfunc main() {}")
    tg.setenv("GOPATH", tg.path("."))
    tg.run("install", "-tags", "mytag", "example/a", "example/b")
    tg.want_executable(tg.path("bin/a" + exe_suffix), "go install example/a example/b did not install binaries")
    tg.want_executable(tg.path("bin/b" + exe_suffix), "go install example/a example/b did not install binaries")
    tg.must(os::remove(tg.path("bin/a" + exe_suffix)))
    tg.must(os::remove(tg.path("bin/b" + exe_suffix)))
    tg.run("install", "-tags", "mytag", "example/...")
    tg.want_executable(tg.path("bin/a" + exe_suffix), "go install example/... did not install binaries")
    tg.want_executable(tg.path("bin/b" + exe_suffix), "go install example/... did not install binaries")
    tg.run("list", "-tags", "mytag", "example/b...")
    if strings::trim_space(tg.get_stdout()) != "example/b" {
        t.common.error("go list example/b did not find example/b")
    }
}

// Issue 17451, 17662.
export function test_symlink_warning(mutable t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.make_tempdir()
    tg.setenv("GOPATH", tg.path("."))
    tg.temp_dir("src/example/xx")
    tg.temp_dir("yy/zz")
    tg.temp_file("yy/zz/zz.go", "package zz\n")
    {
        let err = os::symlink(tg.path("yy"), tg.path("src/example/xx/yy"))
        if err != nil {
            t.common.skipf("symlink failed: %v", err)
        }
    }
    tg.run("list", "example/xx/z...")
    tg.grep_stdout_not(".", "list should not have matched anything")
    tg.grep_stderr("matched no packages", "list should have reported that pattern matched no packages")
    tg.grep_stderr_not("symlink", "list should not have reported symlink")
    tg.run("list", "example/xx/...")
    tg.grep_stdout_not(".", "list should not have matched anything")
    tg.grep_stderr("matched no packages", "list should have reported that pattern matched no packages")
    tg.grep_stderr("ignoring symlink", "list should have reported symlink")
}

export function test_cgo_shows_full_path_names(t: &testing::T) {
    testenv::must_have_cgo(t)
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("src/x/y/dirname/foo.go", "\n\t\tpackage foo\n\t\timport \"C\"\n\t\tfunc f() {")
    tg.setenv("GOPATH", tg.path("."))
    tg.run_fail("build", "x/y/dirname")
    tg.grep_both("x/y/dirname", "error did not use full path")
}

export function test_cgo_handles_wl_origin(t: &testing::T) {
    too_slow(t, "compiles cgo files")
    testenv::must_have_cgo(t)
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("src/origin/origin.go", "package origin\n\t\t// #cgo !darwin,!windows LDFLAGS: -Wl,-rpath,$ORIGIN\n\t\t// void f(void) {}\n\t\timport \"C\"\n\t\tfunc f() { C.f() }")
    tg.setenv("GOPATH", tg.path("."))
    tg.run("build", "origin")
}

export function test_cgo_pkg_config(mutable t: &testing::T) {
    too_slow(t, "compiles cgo files")
    testenv::must_have_cgo(t)
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.run("env", "PKG_CONFIG")
    let pkg_config = strings::trim_space(tg.get_stdout())
    testenv::must_have_exec_path(t, pkg_config)
    {
        let (out, err) = testenv::command(t, pkg_config, "--atleast-pkgconfig-version", "0.24").combined_output()
        if err != nil {
            t.common.skipf("%s --atleast-pkgconfig-version 0.24: %v\n%s", pkg_config, err, out)
        }
    }
    tg.temp_file("foo.pc", "\nName: foo\nDescription: The foo library\nVersion: 1.0.0\nCflags: -Dhello=10 -Dworld=+32 -DDEFINED_FROM_PKG_CONFIG=hello\\ world\n")
    tg.temp_file("foo.go", "package main\n\n/*\n#cgo pkg-config: foo\nint value() {\n\treturn DEFINED_FROM_PKG_CONFIG;\n}\n*/\nimport \"C\"\nimport \"os\"\n\nfunc main() {\n\tif C.value() != 42 {\n\t\tprintln(\"value() =\", C.value(), \"wanted 42\")\n\t\tos.Exit(1)\n\t}\n}\n")
    tg.setenv("PKG_CONFIG_PATH", tg.path("."))
    tg.run("run", tg.path("foo.go"))
    let mutable libs = "Libs: -Wl,-rpath=/path\\ with\\ spaces/bin"
    if runtime::GOOS == "darwin" {
        libs = ""
    }
    tg.temp_file("bar.pc", "\nName: bar\nDescription: The bar library\nVersion: 1.0.0\n" + libs + "\n")
    tg.temp_file("bar.go", "package main\n/*\n#cgo pkg-config: bar\n*/\nimport \"C\"\nfunc main() {}\n")
    tg.run("run", tg.path("bar.go"))
}

// Test that you cannot use a local import in a package
// accessed by a non-local import (found in a GOPATH/GOROOT).
// See golang.org/issue/17475.
export function test_import_local(t: &testing::T) {
    too_slow(t, "builds a lot of sequential packages")
    let mutable tg = testgo(t)
    tg.parallel()
    defer tg.cleanup()
    tg.temp_file("src/dir/x/x.go", "package x\n\t\tvar X int\n\t")
    tg.setenv("GOPATH", tg.path("."))
    tg.run("build", "dir/x")
    tg.temp_file("src/dir/p0/p.go", "package p0\n\t\timport \"dir/x\"\n\t\tvar _ = x.X\n\t")
    tg.run("build", "dir/p0")
    tg.temp_file("src/dir/p1/p.go", "package p1\n\t\timport \"../x\"\n\t\tvar _ = x.X\n\t")
    tg.run_fail("build", "dir/p1")
    tg.grep_stderr("local import.*in non-local package", "did not diagnose local import")
    tg.temp_file("src/dir/p2/p.go", "package p2\n\t")
    tg.temp_file("src/dir/p2/p_test.go", "package p2\n\t\timport \"../x\"\n\t\timport \"testing\"\n\t\tvar _ = x.X\n\t\tfunc TestFoo(t *testing.T) {}\n\t")
    tg.run("build", "dir/p2")
    tg.run_fail("test", "dir/p2")
    tg.grep_stderr("local import.*in non-local package", "did not diagnose local import")
    tg.temp_file("src/dir/p2/p_test.go", "package p2_test\n\t\timport \"../x\"\n\t\timport \"testing\"\n\t\tvar _ = x.X\n\t\tfunc TestFoo(t *testing.T) {}\n\t")
    tg.run("build", "dir/p2")
    tg.run_fail("test", "dir/p2")
    tg.grep_stderr("local import.*in non-local package", "did not diagnose local import")
    tg.temp_file("src/dir/d.go", "package dir\n\t\timport \"./x\"\n\t\tvar _ = x.X\n\t")
    tg.run_fail("build", "dir")
    tg.grep_stderr("local import.*in non-local package", "did not diagnose local import")
    tg.temp_file("src/dir/d.go", "package dir\n\t")
    tg.temp_file("src/dir/d_test.go", "package dir\n\t\timport \"./x\"\n\t\timport \"testing\"\n\t\tvar _ = x.X\n\t\tfunc TestFoo(t *testing.T) {}\n\t")
    tg.run("build", "dir")
    tg.run_fail("test", "dir")
    tg.grep_stderr("local import.*in non-local package", "did not diagnose local import")
    tg.temp_file("src/dir/d_test.go", "package dir_test\n\t\timport \"./x\"\n\t\timport \"testing\"\n\t\tvar _ = x.X\n\t\tfunc TestFoo(t *testing.T) {}\n\t")
    tg.run("build", "dir")
    tg.run_fail("test", "dir")
    tg.grep_stderr("local import.*in non-local package", "did not diagnose local import")
    tg.temp_file("src/dir/x/y/y.go", "package dir\n\t\timport \"..\"\n\t\tvar _ = x.X\n\t")
    tg.run_fail("build", "dir/x/y")
    tg.grep_stderr("local import.*in non-local package", "did not diagnose local import")
    tg.temp_file("src/dir/x/y/y.go", "package y\n\t")
    tg.temp_file("src/dir/x/y/y_test.go", "package y\n\t\timport \"..\"\n\t\timport \"testing\"\n\t\tvar _ = x.X\n\t\tfunc TestFoo(t *testing.T) {}\n\t")
    tg.run("build", "dir/x/y")
    tg.run_fail("test", "dir/x/y")
    tg.grep_stderr("local import.*in non-local package", "did not diagnose local import")
    tg.temp_file("src/dir/x/y/y_test.go", "package y_test\n\t\timport \"..\"\n\t\timport \"testing\"\n\t\tvar _ = x.X\n\t\tfunc TestFoo(t *testing.T) {}\n\t")
    tg.run("build", "dir/x/y")
    tg.run_fail("test", "dir/x/y")
    tg.grep_stderr("local import.*in non-local package", "did not diagnose local import")
    tg.temp_file("src/dir/x/xx.go", "package x\n\t\timport \".\"\n\t\tvar _ = x.X\n\t")
    tg.run_fail("build", "dir/x")
    tg.grep_stderr("cannot import current directory", "did not diagnose import current directory")
    tg.temp_file("src/dir/x/xx.go", "package x\n\t")
    tg.temp_file("src/dir/x/xx_test.go", "package x\n\t\timport \".\"\n\t\timport \"testing\"\n\t\tvar _ = x.X\n\t\tfunc TestFoo(t *testing.T) {}\n\t")
    tg.run("build", "dir/x")
    tg.run_fail("test", "dir/x")
    tg.grep_stderr("cannot import current directory", "did not diagnose import current directory")
    tg.temp_file("src/dir/x/xx.go", "package x\n\t")
    tg.temp_file("src/dir/x/xx_test.go", "package x_test\n\t\timport \".\"\n\t\timport \"testing\"\n\t\tvar _ = x.X\n\t\tfunc TestFoo(t *testing.T) {}\n\t")
    tg.run("build", "dir/x")
    tg.run_fail("test", "dir/x")
    tg.grep_stderr("cannot import current directory", "did not diagnose import current directory")
}

export function test_go_install_pkgdir(t: &testing::T) {
    skip_if_gccgo(t, "gccgo has no standard packages")
    too_slow(t, "builds a package with cgo dependencies")
    testenv::must_have_cgo(t)
    let mutable tg = testgo(t)
    tg.parallel()
    tg.setenv("GODEBUG", "installgoroot=all")
    defer tg.cleanup()
    tg.make_tempdir()
    let pkg = tg.path(".")
    tg.run("install", "-pkgdir", pkg, "net")
    tg.must_exist(filepath::join(pkg, "net.a"))
    tg.must_not_exist(filepath::join(pkg, "runtime/cgo.a"))
}

// For issue 14337.
export function test_parallel_test(t: &testing::T) {
    too_slow(t, "links and runs test binaries")
    let mutable tg = testgo(t)
    tg.parallel()
    defer tg.cleanup()
    tg.make_tempdir()
    const TEST_SRC = "package package_test\n\t\timport (\n\t\t\t\"testing\"\n\t\t)\n\t\tfunc TestTest(t *testing.T) {\n\t\t}"
    tg.temp_file("src/p1/p1_test.go", strings::replace(TEST_SRC, "package_test", "p1_test", 1))
    tg.temp_file("src/p2/p2_test.go", strings::replace(TEST_SRC, "package_test", "p2_test", 1))
    tg.temp_file("src/p3/p3_test.go", strings::replace(TEST_SRC, "package_test", "p3_test", 1))
    tg.temp_file("src/p4/p4_test.go", strings::replace(TEST_SRC, "package_test", "p4_test", 1))
    tg.setenv("GOPATH", tg.path("."))
    tg.run("test", "-p=4", "p1", "p2", "p3", "p4")
}

export function test_binary_only_packages(t: &testing::T) {
    too_slow(t, "compiles several packages sequentially")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.make_tempdir()
    tg.setenv("GOPATH", tg.path("."))
    tg.temp_file("src/p1/p1.go", "//go:binary-only-package\n\n\t\tpackage p1\n\t")
    tg.want_stale("p1", "binary-only packages are no longer supported", "p1 is binary-only, and this message should always be printed")
    tg.run_fail("install", "p1")
    tg.grep_stderr("binary-only packages are no longer supported", "did not report attempt to compile binary-only package")
    tg.temp_file("src/p1/p1.go", "\n\t\tpackage p1\n\t\timport \"fmt\"\n\t\tfunc F(b bool) { fmt.Printf(\"hello from p1\\n\"); if b { F(false) } }\n\t")
    tg.run("install", "p1")
    os::remove(tg.path("src/p1/p1.go"))
    tg.must_not_exist(tg.path("src/p1/p1.go"))
    tg.temp_file("src/p2/p2.go", "//go:binary-only-packages-are-not-great\n\n\t\tpackage p2\n\t\timport \"p1\"\n\t\tfunc F() { p1.F(true) }\n\t")
    tg.run_fail("install", "p2")
    tg.grep_stderr("no Go files", "did not complain about missing sources")
    tg.temp_file("src/p1/missing.go", "//go:binary-only-package\n\n\t\tpackage p1\n\t\timport _ \"fmt\"\n\t\tfunc G()\n\t")
    tg.want_stale("p1", "binary-only package", "should NOT want to rebuild p1 (first)")
    tg.run_fail("install", "p2")
    tg.grep_stderr("p1: binary-only packages are no longer supported", "did not report error for binary-only p1")
    tg.run("list", "-deps", "-f", "{{.ImportPath}}: {{.BinaryOnly}}", "p2")
    tg.grep_stdout("p1: true", "p1 not listed as BinaryOnly")
    tg.grep_stdout("p2: false", "p2 listed as BinaryOnly")
}

// Issue 16050 and 21884.
export function test_link_syso_files(mutable t: &testing::T) {
    if runtime::GOOS != "linux" or runtime::GOARCH != "amd64" {
        t.common.skip("not linux/amd64")
    }
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_dir("src/syso")
    tg.temp_file("src/syso/a.syso", "")
    tg.temp_file("src/syso/b.go", "package syso")
    tg.setenv("GOPATH", tg.path("."))
    tg.setenv("CGO_ENABLED", "1")
    tg.run("list", "-f", "{{.SysoFiles}}", "syso")
    tg.grep_stdout("a.syso", "missing syso file with CGO_ENABLED=1")
    tg.setenv("CGO_ENABLED", "0")
    tg.run("list", "-f", "{{.SysoFiles}}", "syso")
    tg.grep_stdout("a.syso", "missing syso file with CGO_ENABLED=0")
    tg.setenv("CGO_ENABLED", "1")
    tg.run("list", "-msan", "-f", "{{.SysoFiles}}", "syso")
    tg.grep_stdout_not("a.syso", "unexpected syso file with -msan")
}

// Issue 16120.
export function test_generate_uses_build_context(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.common.skip("this test won't run under Windows")
    }
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_dir("src/gen")
    tg.temp_file("src/gen/gen.go", "package gen\n//go:generate echo $GOOS $GOARCH\n")
    tg.setenv("GOPATH", tg.path("."))
    tg.setenv("GOOS", "linux")
    tg.setenv("GOARCH", "amd64")
    tg.run("generate", "gen")
    tg.grep_stdout("linux amd64", "unexpected GOOS/GOARCH combination")
    tg.setenv("GOOS", "darwin")
    tg.setenv("GOARCH", "arm64")
    tg.run("generate", "gen")
    tg.grep_stdout("darwin arm64", "unexpected GOOS/GOARCH combination")
}

export function test_go_env(mutable t: &testing::T) {
    let mutable tg = testgo(t)
    tg.parallel()
    defer tg.cleanup()
    tg.setenv("GOOS", "freebsd")
    tg.setenv("GOARCH", "arm")
    tg.run("env", "GOARCH")
    tg.grep_stdout("^arm$", "GOARCH not honored")
    tg.run("env", "GCCGO")
    tg.grep_stdout(".", "GCCGO unexpectedly empty")
    tg.run("env", "CGO_CFLAGS")
    tg.grep_stdout(".", "default CGO_CFLAGS unexpectedly empty")
    tg.setenv("CGO_CFLAGS", "-foobar")
    tg.run("env", "CGO_CFLAGS")
    tg.grep_stdout("^-foobar$", "CGO_CFLAGS not honored")
    tg.setenv("CC", "gcc -fmust -fgo -ffaster")
    tg.run("env", "CC")
    tg.grep_stdout("gcc", "CC not found")
    tg.run("env", "GOGCCFLAGS")
    tg.grep_stdout("-ffaster", "CC arguments not found")
    tg.run("env", "GOVERSION")
    let env_version = strings::trim_space(tg.stdout.string())
    tg.run("version")
    let cmd_version = strings::trim_space(tg.stdout.string())
    if cmd_version == env_version or not strings::contains(cmd_version, env_version) {
        t.common.fatalf("'go env GOVERSION' %q should be a shorter substring of 'go version' %q", env_version, cmd_version)
    }
}

const NO_MATCHES_PATTERN = "(?m)^ok.*\\[no tests to run\\]"

const OK_PATTERN = "(?m)^ok"

// Issue 18044.
export function test_ld_bind_now(t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.setenv("LD_BIND_NOW", "1")
    tg.run("help")
}

// Issue 18225.
// This is really a cmd/asm issue but this is a convenient place to test it.
export function test_concurrent_asm(t: &testing::T) {
    skip_if_gccgo(t, "gccgo does not use cmd/asm")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    let asm = "DATA ·constants<>+0x0(SB)/8,$0\nGLOBL ·constants<>(SB),8,$8\n"
    tg.temp_file("go/src/p/a.s", asm)
    tg.temp_file("go/src/p/b.s", asm)
    tg.temp_file("go/src/p/p.go", "package p")
    tg.setenv("GOPATH", tg.path("go"))
    tg.run("build", "p")
}

// Issue 18975.
export function test_fflags(t: &testing::T) {
    testenv::must_have_cgo(t)
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("p/src/p/main.go", "package main\n\t\t// #cgo FFLAGS: -no-such-fortran-flag\n\t\timport \"C\"\n\t\tfunc main() {}\n\t")
    tg.temp_file("p/src/p/a.f", "! comment")
    tg.setenv("GOPATH", tg.path("p"))
    tg.do_run(["build", "-x", "p"])
    tg.grep_stderr("no-such-fortran-flag", "missing expected \"-no-such-fortran-flag\"")
}

// Issue 19198.
// This is really a cmd/link issue but this is a convenient place to test it.
export function test_duplicate_global_asm_symbols(mutable t: &testing::T) {
    skip_if_gccgo(t, "gccgo does not use cmd/asm")
    too_slow(t, "links a binary with cgo dependencies")
    if runtime::GOARCH != "386" and runtime::GOARCH != "amd64" {
        t.common.skipf("skipping test on %s", runtime::GOARCH)
    }
    testenv::must_have_cgo(t)
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    let asm = "\n#include \"textflag.h\"\n\nDATA sym<>+0x0(SB)/8,$0\nGLOBL sym<>(SB),(NOPTR+RODATA),$8\n\nTEXT ·Data(SB),NOSPLIT,$0\n\tMOVB sym<>(SB), AX\n\tMOVB AX, ret+0(FP)\n\tRET\n"
    tg.temp_file("go/src/a/a.s", asm)
    tg.temp_file("go/src/a/a.go", "package a; func Data() uint8")
    tg.temp_file("go/src/b/b.s", asm)
    tg.temp_file("go/src/b/b.go", "package b; func Data() uint8")
    tg.temp_file("go/src/p/p.go", "\npackage main\nimport \"a\"\nimport \"b\"\nimport \"C\"\nfunc main() {\n\t_ = a.Data() + b.Data()\n}\n")
    tg.setenv("GOPATH", tg.path("go"))
    let exe = tg.path("p.exe")
    tg.creating_temp(exe)
    tg.run("build", "-o", exe, "p")
}

function copy_file(src: string, dst: string, perm: fs::FileMode) -> Error {
    let (mutable sf, mutable err) = os::open(src)
    if err != nil {
        return err
    }
    defer sf.close()
    let mutable df: &os::File = nil
    (df, err) = os::open_file(dst, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, perm)
    if err != nil {
        return err
    }
    (_, err) = io::copy(df, sf)
    let err2 = df.close()
    if err != nil {
        return err
    }
    return err2
}

export function test_need_version(t: &testing::T) {
    skip_if_gccgo(t, "gccgo does not use cmd/compile")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("goversion.go", "package main; func main() {}")
    let path = tg.path("goversion.go")
    tg.setenv("TESTGO_TOOLCHAIN_VERSION", "go1.testgo")
    tg.run_fail("run", path)
    tg.grep_stderr("compile", "does not match go tool version")
}

export function test_buildmode_pie(mutable t: &testing::T) {
    too_slow(t, "links binaries")
    t.parallel()
    if not platform::build_mode_supported(runtime::COMPILER, "pie", runtime::GOOS, runtime::GOARCH) {
        t.common.skipf("skipping test because buildmode=pie is not supported on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
    if strings::has_suffix(testenv::builder(), "-alpine") {
        t.common.skip("skipping PIE tests on alpine; see https://go.dev/issues/54354")
    }
    t.run("non-cgo", function(t: &testing::T) {
        test_buildmode_pie_inner(t, false, true)
    })
    t.run("cgo", function(t: &testing::T) {
        testenv::must_have_cgo(t)
        test_buildmode_pie_inner(t, true, true)
    })
}

export function test_windows_default_buildmod_is_pie(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.common.skip("skipping windows only test")
    }
    too_slow(t, "links binaries")
    t.parallel()
    t.run("non-cgo", function(t: &testing::T) {
        test_buildmode_pie_inner(t, false, false)
    })
    t.run("cgo", function(t: &testing::T) {
        testenv::must_have_cgo(t)
        test_buildmode_pie_inner(t, true, false)
    })
}

function test_buildmode_pie_inner(mutable t: &testing::T, use_cgo: boolean, set_buildmode_to_pie: boolean) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    let mutable s: string = ""
    if use_cgo {
        s = "import \"C\";"
    }
    tg.temp_file("main.go", fmt::sprintf("package main;%s func main() { print(\"hello\") }", s))
    let src = tg.path("main.go")
    let obj = tg.path("main.exe")
    let mutable args = ["build"]
    if set_buildmode_to_pie {
        args = args.appending("-buildmode=pie")
    }
    args = args.appending_all(["-o", obj, src])
    tg.run(args...)
    when runtime::GOOS is {
        "linux" | "android" | "freebsd" => {
            let (mutable f, err) = elf::open(obj)
            if err != nil {
                t.common.fatal(err)
            }
            defer f.close()
            if f.file_header.type != elf::ET_DYN {
                t.common.errorf("PIE type must be ET_DYN, but %s", f.file_header.type)
            }
        }
        "darwin" | "ios" => {
            let (mutable f, err) = macho::open(obj)
            if err != nil {
                t.common.fatal(err)
            }
            defer f.close()
            if f.file_header.flags & macho::FLAG_DYLD_LINK == 0 {
                t.common.error("PIE must have DyldLink flag, but not")
            }
            if f.file_header.flags & macho::FLAG_PIE == 0 {
                t.common.error("PIE must have PIE flag, but not")
            }
        }
        "windows" => {
            let (mutable f, err) = pe::open(obj)
            if err != nil {
                t.common.fatal(err)
            }
            defer f.close()
            if f.section(".reloc") == nil {
                t.common.error(".reloc section is not present")
            }
            if f.file_header.characteristics & pe::IMAGE_FILE_RELOCS_STRIPPED != 0 {
                t.common.error("IMAGE_FILE_RELOCS_STRIPPED flag is set")
            }
            let mutable dc: uint16 = 0
            when f.optional_header is {
                &pe::OptionalHeader32 as oh => {
                    dc = oh.dll_characteristics
                }
                &pe::OptionalHeader64 as oh => {
                    dc = oh.dll_characteristics
                    if dc & pe::IMAGE_DLLCHARACTERISTICS_HIGH_ENTROPY_VA == 0 {
                        t.common.error("IMAGE_DLLCHARACTERISTICS_HIGH_ENTROPY_VA flag is not set")
                    }
                }
                _ => {
                    t.common.fatalf("unexpected optional header type of %T", f.optional_header)
                }
            }
            if dc & pe::IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE == 0 {
                t.common.error("IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE flag is not set")
            }
        }
        _ => {
            t.common.skipf("skipping test: test helper does not support %s", runtime::GOOS)
        }
    }
    let (out, err) = testenv::command(t, obj).combined_output()
    if err != nil {
        t.common.fatal(err)
    }
    if out as string != "hello" {
        t.common.errorf("got %q; want %q", out, "hello")
    }
}

export function test_upx_compression(mutable t: &testing::T) {
    if runtime::GOOS != "linux" or (runtime::GOARCH != "amd64" and runtime::GOARCH != "386") {
        t.common.skipf("skipping upx test on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
    testenv::must_have_exec_path(t, "upx")
    let (mutable out, mutable err) = testenv::command(t, "upx", "--version").combined_output()
    if err != nil {
        t.common.fatalf("upx --version failed: %v", err)
    }
    let mutable re = regexp::must_compile("([[:digit:]]+)\\.([[:digit:]]+)")
    let upx_version = re.find_string_submatch(out as string)
    if upx_version.length() != 3 {
        t.common.fatalf("bad upx version string: %s", upx_version)
    }
    let (major, err1) = strconv::atoi(upx_version[1])
    let (minor, err2) = strconv::atoi(upx_version[2])
    if err1 != nil or err2 != nil {
        t.common.fatalf("bad upx version string: %s", upx_version[0])
    }
    if major < 3 or (major == 3 and minor < 94) {
        t.common.skipf("skipping because upx version %v.%v is too old", major, minor)
    }
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("main.go", "package main; import \"fmt\"; func main() { fmt.Print(\"hello upx\") }")
    let src = tg.path("main.go")
    let obj = tg.path("main")
    tg.run("build", "-o", obj, src)
    (out, err) = testenv::command(t, "upx", obj).combined_output()
    if err != nil {
        t.common.logf("executing upx\n%s\n", out)
        t.common.fatalf("upx failed with %v", err)
    }
    (out, err) = testenv::command(t, obj).combined_output()
    if err != nil {
        t.common.logf("%s", out)
        t.common.fatalf("running compressed go binary failed with error %s", err)
    }
    if out as string != "hello upx" {
        t.common.fatalf("bad output from compressed go binary:\ngot %q; want %q", out, "hello upx")
    }
}

let mutable gocacheverify = godebug::new("#gocacheverify")

export function test_cache_list_stale(mutable t: &testing::T) {
    too_slow(t, "links a binary")
    if gocacheverify.value() == "1" {
        t.common.skip("GODEBUG gocacheverify")
    }
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.make_tempdir()
    tg.setenv("GOCACHE", tg.path("cache"))
    tg.temp_file("gopath/src/p/p.go", "package p; import _ \"q\"; func F(){}\n")
    tg.temp_file("gopath/src/q/q.go", "package q; func F(){}\n")
    tg.temp_file("gopath/src/m/m.go", "package main; import _ \"q\"; func main(){}\n")
    tg.setenv("GOPATH", tg.path("gopath"))
    tg.run("install", "p", "m")
    tg.run("list", "-f={{.ImportPath}} {{.Stale}}", "m", "q", "p")
    tg.grep_stdout("^m false", "m should not be stale")
    tg.grep_stdout("^q true", "q should be stale")
    tg.grep_stdout("^p false", "p should not be stale")
}

export function test_cache_coverage(mutable t: &testing::T) {
    too_slow(t, "links and runs a test binary with coverage enabled")
    if gocacheverify.value() == "1" {
        t.common.skip("GODEBUG gocacheverify")
    }
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.setenv("GOPATH", filepath::join(tg.pwd(), "testdata"))
    tg.make_tempdir()
    tg.setenv("GOCACHE", tg.path("c1"))
    tg.run("test", "-cover", "-short", "strings")
    tg.run("test", "-cover", "-short", "math", "strings")
}

export function test_issue22531(mutable t: &testing::T) {
    too_slow(t, "links binaries")
    if gocacheverify.value() == "1" {
        t.common.skip("GODEBUG gocacheverify")
    }
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.make_tempdir()
    tg.setenv("GOPATH", tg.tempdir)
    tg.setenv("GOCACHE", tg.path("cache"))
    tg.temp_file("src/m/main.go", "package main /* c1 */; func main() {}\n")
    tg.run("install", "-x", "m")
    tg.run("list", "-f", "{{.Stale}}", "m")
    tg.grep_stdout("false", "reported m as stale after install")
    tg.run("tool", "buildid", tg.path("bin/m" + exe_suffix))
    tg.temp_file("src/m/main.go", "package main /* c2 */; func main() {}\n")
    tg.run("install", "-x", "m")
    tg.run("list", "-f", "{{.Stale}}", "m")
    tg.grep_stdout("false", "reported m as stale after reinstall")
    tg.run("tool", "buildid", tg.path("bin/m" + exe_suffix))
}

export function test_issue22596(mutable t: &testing::T) {
    too_slow(t, "links binaries")
    if gocacheverify.value() == "1" {
        t.common.skip("GODEBUG gocacheverify")
    }
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.make_tempdir()
    tg.setenv("GOCACHE", tg.path("cache"))
    tg.temp_file("gopath1/src/p/p.go", "package p; func F(){}\n")
    tg.temp_file("gopath2/src/p/p.go", "package p; func F(){}\n")
    tg.setenv("GOPATH", tg.path("gopath1"))
    tg.run("list", "-f={{.Target}}", "p")
    let target1 = strings::trim_space(tg.get_stdout())
    tg.run("install", "p")
    tg.want_not_stale("p", "", "p stale after install")
    tg.setenv("GOPATH", tg.path("gopath2"))
    tg.run("list", "-f={{.Target}}", "p")
    let target2 = strings::trim_space(tg.get_stdout())
    tg.must(os::mkdir_all(filepath::dir(target2), 0o777))
    tg.must(copy_file(target1, target2, 0o666))
    tg.want_stale("p", "build ID mismatch", "p not stale after copy from gopath1")
    tg.run("install", "p")
    tg.want_not_stale("p", "", "p stale after install2")
}

export function test_test_cache(mutable t: &testing::T) {
    too_slow(t, "links and runs test binaries")
    if gocacheverify.value() == "1" {
        t.common.skip("GODEBUG gocacheverify")
    }
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.make_tempdir()
    tg.setenv("GOPATH", tg.tempdir)
    tg.setenv("GOCACHE", tg.path("cache"))
    t.common.log("\n\nINITIAL\n\n")
    tg.temp_file("src/p1/p1.go", "package p1\nvar X =  1\n")
    tg.temp_file("src/p2/p2.go", "package p2\nimport _ \"p1\"\nvar X = 1\n")
    tg.temp_file("src/t/t1/t1_test.go", "package t\nimport \"testing\"\nfunc Test1(*testing.T) {}\n")
    tg.temp_file("src/t/t2/t2_test.go", "package t\nimport _ \"p1\"\nimport \"testing\"\nfunc Test2(*testing.T) {}\n")
    tg.temp_file("src/t/t3/t3_test.go", "package t\nimport \"p1\"\nimport \"testing\"\nfunc Test3(t *testing.T) {t.Log(p1.X)}\n")
    tg.temp_file("src/t/t4/t4_test.go", "package t\nimport \"p2\"\nimport \"testing\"\nfunc Test4(t *testing.T) {t.Log(p2.X)}")
    tg.run("test", "-x", "-v", "-short", "t/...")
    t.common.log("\n\nREPEAT\n\n")
    tg.run("test", "-x", "-v", "-short", "t/...")
    tg.grep_stdout("ok  \\tt/t1\\t\\(cached\\)", "did not cache t1")
    tg.grep_stdout("ok  \\tt/t2\\t\\(cached\\)", "did not cache t2")
    tg.grep_stdout("ok  \\tt/t3\\t\\(cached\\)", "did not cache t3")
    tg.grep_stdout("ok  \\tt/t4\\t\\(cached\\)", "did not cache t4")
    tg.grep_stderr_not("[\\\\/](compile|gccgo) ", "incorrectly ran compiler")
    tg.grep_stderr_not("[\\\\/](link|gccgo) ", "incorrectly ran linker")
    tg.grep_stderr_not("p[0-9]\\.test", "incorrectly ran test")
    t.common.log("\n\nCOMMENT\n\n")
    tg.temp_file("src/p1/p1.go", "package p1\nvar X = 01\n")
    tg.run("test", "-p=1", "-x", "-v", "-short", "t/...")
    tg.grep_stdout("ok  \\tt/t1\\t\\(cached\\)", "did not cache t1")
    tg.grep_stdout("ok  \\tt/t2\\t\\(cached\\)", "did not cache t2")
    tg.grep_stdout("ok  \\tt/t3\\t\\(cached\\)", "did not cache t3")
    tg.grep_stdout("ok  \\tt/t4\\t\\(cached\\)", "did not cache t4")
    tg.grep_stderr_not("([\\\\/](compile|gccgo) ).*t[0-9]_test\\.go", "incorrectly ran compiler")
    tg.grep_stderr_not("[\\\\/](link|gccgo) ", "incorrectly ran linker")
    tg.grep_stderr_not("t[0-9]\\.test.*test\\.short", "incorrectly ran test")
    t.common.log("\n\nCHANGE\n\n")
    tg.temp_file("src/p1/p1.go", "package p1\nvar X = 02\n")
    tg.run("test", "-p=1", "-x", "-v", "-short", "t/...")
    tg.grep_stderr("([\\\\/]compile|gccgo).*p2.go", "did not recompile p2")
    tg.grep_stderr_not("([\\\\/]compile|gccgo).*t1_test.go", "incorrectly recompiled t1")
    tg.grep_stderr_not("([\\\\/]link|gccgo).*t1_test", "incorrectly relinked t1_test")
    tg.grep_stdout("ok  \\tt/t1\\t\\(cached\\)", "did not cache t/t1")
    tg.grep_stderr("([\\\\/]compile|gccgo).*t2_test.go", "did not recompile t2")
    tg.grep_stderr("([\\\\/]link|gccgo).*t2\\.test", "did not relink t2_test")
    if runtime::COMPILER != "gccgo" {
        tg.grep_stdout("ok  \\tt/t2\\t\\(cached\\)", "did not cache t/t2")
    }
    tg.grep_stderr("([\\\\/]compile|gccgo).*t3_test.go", "did not recompile t3")
    tg.grep_stderr("([\\\\/]link|gccgo).*t3\\.test", "did not relink t3_test")
    tg.grep_stderr("t3\\.test.*-test.short", "did not rerun t3_test")
    tg.grep_stdout_not("ok  \\tt/t3\\t\\(cached\\)", "reported cached t3_test result")
    tg.grep_stderr_not("([\\\\/]compile|gccgo).*t4_test.go", "incorrectly recompiled t4")
    tg.grep_stderr("([\\\\/]link|gccgo).*t4\\.test", "did not relink t4_test")
    if runtime::COMPILER != "gccgo" {
        tg.grep_stdout("ok  \\tt/t4\\t\\(cached\\)", "did not cache t/t4")
    }
}

export function test_test_skip_vet_after_failed_build(t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("x_test.go", "package x\n\t\tfunc f() {\n\t\t\treturn 1\n\t\t}\n\t")
    tg.run_fail("test", tg.path("x_test.go"))
    tg.grep_stderr_not("vet", "vet should be skipped after the failed build")
}

export function test_test_vet_rebuild(t: &testing::T) {
    too_slow(t, "links and runs test binaries")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("src/a/a.go", "package a\n\t\timport \"b\"\n\t\ttype Type struct{}\n\t\tfunc (*Type) M() b.T {return 0}\n\t")
    tg.temp_file("src/b/b.go", "package b\n\t\ttype T int\n\t\ttype I interface {M() T}\n\t")
    tg.temp_file("src/b/export_test.go", "package b\n\t\tfunc (*T) Method() *T { return nil }\n\t")
    tg.temp_file("src/b/b_test.go", "package b_test\n\t\timport (\n\t\t\t\"testing\"\n\t\t\t\"a\"\n\t\t\t. \"b\"\n\t\t)\n\t\tfunc TestBroken(t *testing.T) {\n\t\t\tx := new(T)\n\t\t\tx.Method()\n\t\t\t_ = new(a.Type)\n\t\t}\n\t")
    tg.setenv("GOPATH", tg.path("."))
    tg.run("test", "b")
    tg.run("vet", "b")
}

export function test_install_deps(t: &testing::T) {
    too_slow(t, "links a binary")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.make_tempdir()
    tg.setenv("GOPATH", tg.tempdir)
    tg.temp_file("src/p1/p1.go", "package p1\nvar X =  1\n")
    tg.temp_file("src/p2/p2.go", "package p2\nimport _ \"p1\"\n")
    tg.temp_file("src/main1/main.go", "package main\nimport _ \"p2\"\nfunc main() {}\n")
    tg.run("list", "-f={{.Target}}", "p1")
    let p1 = strings::trim_space(tg.get_stdout())
    tg.run("list", "-f={{.Target}}", "p2")
    let p2 = strings::trim_space(tg.get_stdout())
    tg.run("list", "-f={{.Target}}", "main1")
    let main1 = strings::trim_space(tg.get_stdout())
    tg.run("install", "main1")
    tg.must_exist(main1)
    tg.must_not_exist(p2)
    tg.must_not_exist(p1)
    tg.run("install", "p2")
    tg.must_exist(p2)
    tg.must_not_exist(p1)
}

// Issue 22986.
export function test_import_path(t: &testing::T) {
    too_slow(t, "links and runs a test binary")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("src/a/a.go", "\npackage main\n\nimport (\n\t\"log\"\n\tp \"a/p-1.0\"\n)\n\nfunc main() {\n\tif !p.V {\n\t\tlog.Fatal(\"false\")\n\t}\n}")
    tg.temp_file("src/a/a_test.go", "\npackage main_test\n\nimport (\n\tp \"a/p-1.0\"\n\t\"testing\"\n)\n\nfunc TestV(t *testing.T) {\n\tif !p.V {\n\t\tt.Fatal(\"false\")\n\t}\n}")
    tg.temp_file("src/a/p-1.0/p.go", "\npackage p\n\nvar V = true\n\nfunc init() {}\n")
    tg.setenv("GOPATH", tg.path("."))
    tg.run("build", "-o", tg.path("a.exe"), "a")
    tg.run("test", "a")
}

export function test_bad_command_lines(t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("src/x/x.go", "package x\n")
    tg.setenv("GOPATH", tg.path("."))
    tg.run("build", "x")
    tg.temp_file("src/x/@y.go", "package x\n")
    tg.run_fail("build", "x")
    tg.grep_stderr("invalid input file name \"@y.go\"", "did not reject @y.go")
    tg.must(os::remove(tg.path("src/x/@y.go")))
    tg.temp_file("src/x/-y.go", "package x\n")
    tg.run_fail("build", "x")
    tg.grep_stderr("invalid input file name \"-y.go\"", "did not reject -y.go")
    tg.must(os::remove(tg.path("src/x/-y.go")))
    if runtime::COMPILER == "gccgo" {
        tg.run_fail("build", "-gccgoflags=all=@x", "x")
    } else {
        tg.run_fail("build", "-gcflags=all=@x", "x")
    }
    tg.grep_stderr("invalid command-line argument @x in command", "did not reject @x during exec")
    tg.temp_file("src/@x/x.go", "package x\n")
    tg.setenv("GOPATH", tg.path("."))
    tg.run_fail("build", "@x")
    tg.grep_stderr("invalid input directory name \"@x\"|can only use path@version syntax with 'go get' and 'go install' in module-aware mode", "did not reject @x directory")
    tg.temp_file("src/@x/y/y.go", "package y\n")
    tg.setenv("GOPATH", tg.path("."))
    tg.run_fail("build", "@x/y")
    tg.grep_stderr("invalid import path \"@x/y\"|can only use path@version syntax with 'go get' and 'go install' in module-aware mode", "did not reject @x/y import path")
    tg.temp_file("src/-x/x.go", "package x\n")
    tg.setenv("GOPATH", tg.path("."))
    tg.run_fail("build", "--", "-x")
    tg.grep_stderr("invalid import path \"-x\"", "did not reject -x import path")
    tg.temp_file("src/-x/y/y.go", "package y\n")
    tg.setenv("GOPATH", tg.path("."))
    tg.run_fail("build", "--", "-x/y")
    tg.grep_stderr("invalid import path \"-x/y\"", "did not reject -x/y import path")
}

export function test_two_pkg_configs(mutable t: &testing::T) {
    testenv::must_have_cgo(t)
    if runtime::GOOS == "windows" or runtime::GOOS == "plan9" {
        t.common.skipf("no shell scripts on %s", runtime::GOOS)
    }
    too_slow(t, "builds a package with cgo dependencies")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("src/x/a.go", "package x\n\t\t// #cgo pkg-config: --static a\n\t\timport \"C\"\n\t")
    tg.temp_file("src/x/b.go", "package x\n\t\t// #cgo pkg-config: --static a\n\t\timport \"C\"\n\t")
    tg.temp_file("pkg-config.sh", "#!/bin/sh\necho $* >>" + tg.path("pkg-config.out"))
    tg.must(os::chmod(tg.path("pkg-config.sh"), 0o755))
    tg.setenv("GOPATH", tg.path("."))
    tg.setenv("PKG_CONFIG", tg.path("pkg-config.sh"))
    tg.run("build", "x")
    let (mutable out, err) = os::read_file(tg.path("pkg-config.out"))
    tg.must(err)
    out = bytes::trim_space(out)
    let want = "--cflags --static --static -- a a\n--libs --static --static -- a a"
    if not bytes::equal(out, want as [byte]) {
        t.common.errorf("got %q want %q", out, want)
    }
}

export function test_cgo_cache(t: &testing::T) {
    testenv::must_have_cgo(t)
    too_slow(t, "builds a package with cgo dependencies")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("src/x/a.go", "package main\n\t\t// #ifndef VAL\n\t\t// #define VAL 0\n\t\t// #endif\n\t\t// int val = VAL;\n\t\timport \"C\"\n\t\timport \"fmt\"\n\t\tfunc main() { fmt.Println(C.val) }\n\t")
    tg.setenv("GOPATH", tg.path("."))
    let exe = tg.path("x.exe")
    tg.run("build", "-o", exe, "x")
    tg.setenv("CGO_LDFLAGS", "-lnosuchlibraryexists")
    tg.run_fail("build", "-o", exe, "x")
    tg.grep_stderr("nosuchlibraryexists", "did not run linker with changed CGO_LDFLAGS")
}

// Issue 23982
export function test_filepath_under_cwd_format(t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.run("test", "-x", "-cover", "log")
    tg.grep_stderr_not("\\.log\\.cover\\.go", "-x output should contain correctly formatted filepath under cwd")
}

// Issue 24396.
export function test_dont_report_remove_of_empty_dir(mutable t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("src/a/a.go", "package a")
    tg.setenv("GOPATH", tg.path("."))
    tg.run("install", "-x", "a")
    tg.run("install", "-x", "a")
    if bytes::count(tg.stdout.bytes(), ['\n']) + bytes::count(tg.stderr.bytes(), ['\n']) > 1 {
        t.common.error("unnecessary output when installing installed package")
    }
}

// Issue 24704.
export function test_linker_tmp_dir_is_deleted(mutable t: &testing::T) {
    skip_if_gccgo(t, "gccgo does not use cmd/link")
    testenv::must_have_cgo(t)
    too_slow(t, "builds a package with cgo dependencies")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("a.go", "package main; import \"C\"; func main() {}")
    tg.run("build", "-ldflags", "-v", "-o", os::DEV_NULL, tg.path("a.go"))
    let stderr = tg.get_stderr()
    let mutable host_link_line: string = ""
    for line in strings::split(stderr, "\n") {
        if not strings::contains(line, "host link:") {
            continue
        }
        host_link_line = line
        break
    }
    if host_link_line == "" {
        t.common.fatal("fail to find with \"host link:\" string in linker output")
    }
    let mutable tmpdir = host_link_line
    let mutable i = strings::index(tmpdir, "go.o\"")
    if i == -1 {
        t.common.fatalf("fail to find \"go.o\" in \"host link:\" line %q", host_link_line)
    }
    tmpdir = tmpdir[..<i - 1]
    i = strings::last_index(tmpdir, "\"")
    if i == -1 {
        t.common.fatalf("fail to find \" in \"host link:\" line %q", host_link_line)
    }
    tmpdir = tmpdir[i + 1..]
    let (_, err) = os::stat(tmpdir)
    if err == nil {
        t.common.fatalf("temp directory %q has not been removed", tmpdir)
    }
    if not os::is_not_exist(err) {
        t.common.fatalf("Stat(%q) returns unexpected error: %v", tmpdir, err)
    }
}

// Issue 25093.
export function test_coverpkg_test_only(t: &testing::T) {
    skip_if_gccgo(t, "gccgo has no cover tool")
    too_slow(t, "links and runs a test binary with coverage enabled")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("src/a/a.go", "package a\n\t\tfunc F(i int) int {\n\t\t\treturn i*i\n\t\t}")
    tg.temp_file("src/atest/a_test.go", "\n\t\tpackage a_test\n\t\timport ( \"a\"; \"testing\" )\n\t\tfunc TestF(t *testing.T) { a.F(2) }\n\t")
    tg.setenv("GOPATH", tg.path("."))
    tg.run("test", "-coverpkg=a", "atest")
    tg.grep_stderr_not("no packages being tested depend on matches", "bad match message")
    tg.grep_stdout("coverage: 100", "no coverage")
}
