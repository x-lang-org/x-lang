// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Script-driven tests.
// See testdata/script/README for an overview.
//go:generate go test cmd/go -v -run=TestScript/README --fixreadme

// Translated from go1.27.5 src/cmd/go/script_test.go
module main_test

import bufio
import bytes
import context
import embed as _
import flag
import internal.testenv
import internal.txtar
import net.url
import os
import path.filepath
import runtime
import strings
import testing
import time
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.vcweb.vcstest
import cmd.internal.script
import cmd.internal.script.scripttest
import "golang.org/x/telemetry/counter/countertest"

let test_sum = flag::string("testsum", "", "may be tidy, listm, or listall. If set, TestScript generates a go.sum file at the beginning of each test and updates test files if they pass.")

// test_script runs the tests in testdata/script/*.txt.
export function test_script(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    testenv::skip_if_short_and_slow(t)
    if testing::short() and runtime::GOOS == "plan9" {
        t.common.skipf("skipping test in -short mode on %s", runtime::GOOS)
    }
    let (mutable srv, mutable err) = vcstest::new_server()
    if err != nil {
        t.common.fatal(err)
    }
    t.common.cleanup(function() {
        {
            let err = srv.close()
            if err != nil {
                t.common.fatal(err)
            }
        }
    })
    let mutable cert_file: string = ""
    (cert_file, err) = srv.write_certificate_file()
    if err != nil {
        t.common.fatal(err)
    }
    start_proxy()
    let mutable ctx = context::background()
    let mutable grace_period = 100 * time::MILLISECOND
    {
        let (deadline, ok) = t.deadline()
        if ok {
            let mutable timeout = time::until(deadline)
            {
                let gp = timeout / 20
                if gp > grace_period {
                    grace_period = gp
                }
            }
            timeout -= 2 * grace_period
            let mutable cancel: context::CancelFunc = nil
            (ctx, cancel) = context::with_timeout(ctx, timeout)
            t.common.cleanup(cancel)
        }
    }
    let mutable env: [string] = nil
    (env, err) = script_env(srv, cert_file)
    if err != nil {
        t.common.fatal(err)
    }
    let engine = &script::Engine { conds: script_conditions(t), cmds: script_commands(quit_signal(), grace_period), quiet: not testing::verbose() }
    t.run("README", function(mutable t: &testing::T) {
        t.parallel()
        check_script_readme(t, engine, env)
    })
    let mutable files: [string] = nil
    (files, err) = filepath::glob("testdata/script/*.txt")
    if err != nil {
        t.common.fatal(err)
    }
    for file in files {
        let name = strings::trim_suffix(filepath::base(file), ".txt")
        t.run(name, function(mutable t: &testing::T) {
            t.parallel()
            start_proxy()
            let (workdir, mutable err) = os::mkdir_temp(test_tmp_dir, name)
            if err != nil {
                t.common.fatal(err)
            }
            if not (*test_work) {
                defer remove_all(workdir)
            }
            let mutable s: &script::State = nil
            (s, err) = script::new_state(tb_context(ctx, t), workdir, env)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable a: &txtar::Archive = nil
            (a, err) = txtar::parse_file(file)
            if err != nil {
                t.common.fatal(err)
            }
            let telemetry_dir = init_script_dirs(t, s)
            {
                let err = s.extract_files(a)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            t.common.log(time::now().utc().format(time::RFC3339))
            let (work, _) = s.lookup_env("WORK")
            t.common.logf("$WORK=%s", work)
            if *test_sum != "" {
                if update_sum(t, engine, s, a) {
                    defer function() {
                        if t.common.failed() {
                            return
                        }
                        let data = txtar::format(a)
                        {
                            let err = os::write_file(file, data, 0o666)
                            if err != nil {
                                t.common.errorf("rewriting test file: %v", err)
                            }
                        }
                    }()
                }
            }
            scripttest::run(t, engine, s, file, bytes::new_reader(a.comment))
            check_counters(t, telemetry_dir)
        })
    }
}

// TestingTBKey is the Context key for a testing.TB.
struct TestingTBKey {}

// tb_context returns a Context derived from ctx and associated with t.
function tb_context(ctx: context::Context, t: testing::TB) -> context::Context {
    return context::with_value(ctx, TestingTBKey {}, t)
}

// tb_from_context returns the testing.TB associated with ctx, if any.
function tb_from_context(ctx: context::Context) -> (testing::TB, boolean) {
    let t = ctx.value(TestingTBKey {})
    if t == nil {
        return (nil, false)
    }
    return (assert_as<testing::TB>(t), true)
}

// init_script_dirs creates the initial directory structure in s for unpacking a
// cmd/go script.
function init_script_dirs(t: testing::TB, mutable s: &script::State) -> string {
    let mutable telemetry_dir: string = ""
    let must = function(err: Error) {
        if err != nil {
            t.helper()
            t.fatal(err)
        }
    }
    let work = s.getwd()
    must(s.setenv("WORK", work))
    telemetry_dir = filepath::join(work, "telemetry")
    must(os::mkdir_all(telemetry_dir, 0o777))
    must(s.setenv("TEST_TELEMETRY_DIR", filepath::join(work, "telemetry")))
    must(os::mkdir_all(filepath::join(work, "tmp"), 0o777))
    must(s.setenv(temp_env_name(), filepath::join(work, "tmp")))
    let gopath = filepath::join(work, "gopath")
    must(s.setenv("GOPATH", gopath))
    let gopath_src = filepath::join(gopath, "src")
    must(os::mkdir_all(gopath_src, 0o777))
    must(s.chdir(gopath_src))
    return telemetry_dir
}

function script_env(srv: &vcstest::Server, srv_cert_file: string) -> ([string], Error) {
    let (http_url, mutable err) = url::parse(srv.http.url)
    if err != nil {
        return (nil, err)
    }
    let mutable https_url: &url::URL = nil
    (https_url, err) = url::parse(srv.https.url)
    if err != nil {
        return (nil, err)
    }
    let mutable env = [
        path_env_name() + "=" + test_bin + (filepath::LIST_SEPARATOR as string) + os::getenv(path_env_name()),
        home_env_name() + "=/no-home", "CCACHE_DISABLE=1", "GOARCH=" + runtime::GOARCH,
        "TESTGO_GOHOSTARCH=" + go_host_arch, "GOCACHE=" + test_gocache,
        "GOCOVERDIR=" + os::getenv("GOCOVERDIR"), "GODEBUG=" + os::getenv("GODEBUG"),
        "GOEXE=" + cfg::exe_suffix, "GOEXPERIMENT=" + os::getenv("GOEXPERIMENT"),
        "GOOS=" + runtime::GOOS, "TESTGO_GOHOSTOS=" + go_host_os, "GOPROXY=" + proxy_url,
        "GOPRIVATE=", "GOROOT=" + test_goroot, "GOTRACEBACK=system", "TESTGONETWORK=panic",
        "TESTGO_GOROOT=" + test_goroot, "TESTGO_EXE=" + test_go,
        "TESTGO_VCSTEST_HOST=" + http_url.host, "TESTGO_VCSTEST_TLS_HOST=" + https_url.host,
        "TESTGO_VCSTEST_CERT=" + srv_cert_file, "TESTGONETWORK=panic",
        "GOSUMDB=" + TEST_SUM_DB_VERIFIER_KEY, "TESTGO_SUMDB=" + TEST_SUM_DB_NAME, "GONOPROXY=",
        "GONOSUMDB=", "GOVCS=*:all", "devnull=" + os::DEV_NULL, "goversion=" + gover::local(),
        "CMDGO_TEST_RUN_MAIN=true", "HGRCPATH=", "GOTOOLCHAIN=auto", "newline=\n"
    ]
    if testenv::builder() != "" or os::getenv("GIT_TRACE_CURL") == "1" {
        env = env.appending_all(["GIT_TRACE_CURL=1", "GIT_TRACE_CURL_NO_DATA=1", "GIT_REDACT_COOKIES=o,SSO,GSSO_Uberproxy"])
    }
    if testing::short() {
        env = env.appending("TESTGOVCSREMOTE=panic")
    }
    if os::getenv("CGO_ENABLED") != "" or runtime::GOOS != go_host_os or runtime::GOARCH != go_host_arch {
        env = env.appending("CGO_ENABLED=" + cgo_enabled)
    }
    for key in extra_env_keys {
        {
            let (val, ok) = os::lookup_env(key)
            if ok {
                env = env.appending(key + "=" + val)
            }
        }
    }
    return (env, nil)
}

let extra_env_keys = [
    "SYSTEMROOT", "WINDIR", "LD_LIBRARY_PATH", "LIBRARY_PATH", "C_INCLUDE_PATH", "CC",
    "GO_TESTING_GOTOOLS", "GCCGO", "GCCGOTOOLDIR"
]

// update_sum runs 'go mod tidy', 'go list -mod=mod -m all', or
// 'go list -mod=mod all' in the test's current directory if a file named
// "go.mod" is present after the archive has been extracted. updateSum modifies
// archive and returns true if go.mod or go.sum were changed.
function update_sum(t: testing::TB, mutable e: &script::Engine, mutable s: &script::State, mutable archive: &txtar::Archive) -> boolean {
    let mutable rewrite: boolean = false
    let mutable gomod_idx = -1
    let mutable gosum_idx = -1
    for i in 0..<archive.files.length() {
        when archive.files[i].name is {
            "go.mod" => {
                gomod_idx = i
            }
            "go.sum" => {
                gosum_idx = i
            }
        }
    }
    if gomod_idx < 0 {
        return false
    }
    let mutable cmd: string = ""
    when *test_sum is {
        "tidy" => {
            cmd = "go mod tidy"
        }
        "listm" => {
            cmd = "go list -m -mod=mod all"
        }
        "listall" => {
            cmd = "go list -mod=mod all"
        }
        _ => {
            t.fatalf("unknown value for -testsum %q; may be \"tidy\", \"listm\", or \"listall\"", *test_sum)
        }
    }
    let mutable log = &strings::Builder {}
    let mutable err = e.execute(s, "updateSum", bufio::new_reader(strings::new_reader(cmd)), log)
    if log.len() > 0 {
        t.logf("%s", log)
    }
    if err != nil {
        t.fatal(err)
    }
    let mutable new_gomod_data: [byte] = nil
    (new_gomod_data, err) = os::read_file(s.path("go.mod"))
    if err != nil {
        t.fatalf("reading go.mod after -testsum: %v", err)
    }
    if not bytes::equal(new_gomod_data, archive.files[gomod_idx].data) {
        archive.files[gomod_idx].data = new_gomod_data
        rewrite = true
    }
    let mutable new_gosum_data: [byte] = nil
    (new_gosum_data, err) = os::read_file(s.path("go.sum"))
    if err != nil and not os::is_not_exist(err) {
        t.fatalf("reading go.sum after -testsum: %v", err)
    }
    when {
        os::is_not_exist(err) and gosum_idx >= 0 => {
            rewrite = true
            archive.files = archive.files[..<gosum_idx].extend(archive.files[gosum_idx + 1..])
        }
        err == nil and gosum_idx < 0 => {
            rewrite = true
            gosum_idx = gomod_idx + 1
            archive.files = archive.files.appending(txtar::File {})
            archive.files[gosum_idx + 1..].copy_from(archive.files[gosum_idx..])
            archive.files[gosum_idx] = txtar::File { name: "go.sum", data: new_gosum_data }
        }
        err == nil and gosum_idx >= 0 and not bytes::equal(new_gosum_data, archive.files[gosum_idx].data) => {
            rewrite = true
            archive.files[gosum_idx].data = new_gosum_data
        }
    }
    return rewrite
}

function read_counters(mutable t: &testing::T, telemetry_dir: string) -> {string: uint64} {
    let local_dir = filepath::join(telemetry_dir, "local")
    let (dirents, err) = os::read_dir(local_dir)
    if err != nil {
        if os::is_not_exist(err) {
            return nil
        }
        t.common.fatalf("reading telemetry local dir: %v", err)
    }
    let mutable totals = ({string: uint64})::new()
    for dirent in dirents {
        if dirent.is_dir() or not strings::has_suffix(dirent.name(), ".count") {
            continue
        }
        let (counters, _, err) = countertest::read_file(filepath::join(local_dir, dirent.name()))
        if err != nil {
            t.common.fatalf("reading counter file: %v", err)
        }
        for (k, v) in counters {
            totals[k] += v
        }
    }
    return totals
}

function check_counters(mutable t: &testing::T, telemetry_dir: string) {
    let counters = read_counters(t, telemetry_dir)
    {
        let (_, ok) = script_go_invoked.load(t as testing::TB)
        if ok {
            if not DISABLED_ON_PLATFORM and counters.length() == 0 {
                t.common.fatal("go was invoked but no counters were incremented")
            }
        }
    }
}

// Copied from https://go.googlesource.com/telemetry/+/5f08a0cbff3f/internal/telemetry/mode.go#122
// TODO(go.dev/issues/66205): replace this with the public API once it becomes available.
// disabledOnPlatform indicates whether telemetry is disabled
// due to bugs in the current platform.
const DISABLED_ON_PLATFORM = false or runtime::GOOS == "openbsd" or runtime::GOOS == "solaris" or runtime::GOOS == "android" or runtime::GOOS == "illumos" or runtime::GOOS == "js" or runtime::GOOS == "wasip1" or runtime::GOOS == "plan9"
