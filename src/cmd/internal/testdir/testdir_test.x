// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package testdir_test runs tests in the GOROOT/test directory.

// X 0.0.1 — src/cmd/internal/testdir/testdir_test.x
module testdir_test

import bytes
import encoding.json
import errors
import flag
import fmt
import go.build
import go.build.constraint
import hash.fnv
import internal.testenv
import io
import io.fs
import log
import os
import os.exec
import path
import path.filepath
import regexp
import runtime
import slices
import sort
import strconv
import strings
import sync
import testing
import time
import unicode
import context

let all_codegen = flag::bool_val("all_codegen", default_all_code_gen(), "run all goos/goarch for codegen")

let run_skips = flag::bool_val("run_skips", false, "run skipped tests (ignore skip and build tags)")

let linkshared = flag::bool_val("linkshared", false, "")

let update_errors = flag::bool_val("update_errors", false, "update error messages in test file based on compiler output")

let runoutput_limit = flag::int_val("l", default_run_output_limit(), "number of parallel runoutput tests to run")

let force = flag::bool_val("f", false, "ignore expected-failure test lists")

let target = flag::string_val("target", "", "cross-compile tests for `goos/goarch`")

let shard = flag::int_val("shard", 0, "shard index to run. Only applicable if -shards is non-zero.")

let shards = flag::int_val("shards", 0, "number of shards. If 0, all tests are run. This is used by the continuous build.")

// default_all_code_gen returns the default value of the -all_codegen
// flag. By default, we prefer to be fast (returning false), except on
// the linux-amd64 builder that's already very fast, so we get more
// test coverage on trybots. See https://go.dev/issue/34297.
function default_all_code_gen() -> boolean {
    return strings::has_prefix(testenv::builder(), "gotip-linux-amd64")
}

// Package-scoped variables that are initialized at the start of Test.
let mutable go_tool: string

let mutable goos: string

let mutable goarch: string

let mutable cgo_enabled: boolean

let mutable go_experiment: string

let mutable go_debug: string

let mutable tmp_dir: string

// dirs are the directories to look for *.go files in.
// TODO(bradfitz): just use all directories?
let dirs = [
    ".", "ken", "chan", "interface", "internal/runtime/sys", "syntax", "dwarf", "fixedbugs",
    "codegen", "abi", "typeparam", "typeparam/mdempsky", "arenas", "simd"
]

// test is the main entrypoint that runs tests in the GOROOT/test directory.
// Each .go file test case in GOROOT/test is registered as a subtest with
// a full name like "Test/fixedbugs/bug000.go" ('/'-separated relative path).
export function test(mutable t: &testing::T) {
    if *target != "" {
        let (goos_1, goarch_1, ok) = strings::cut(*target, "/")
        if not ok {
            t.fatalf("bad -target flag %q, expected goos/goarch", *target)
        }
        t.setenv("GOOS", goos_1)
        t.setenv("GOARCH", goarch_1)
    }
    go_tool = testenv::go_tool_path(t)
    let mutable cmd = exec::command(go_tool, "env", "-json")
    let (stdout, err) = cmd.stdout_pipe()
    if err != nil {
        t.fatal("StdoutPipe:", err)
    }
    {
        let err = cmd.start()
        if err != nil {
            t.fatal("Start:", err)
        }
    }
    let mutable env = struct { export goos: string, export goarch: string, export goexperiment: string, export godebug: string, export cgo_enabled: string } {}
    {
        let err = json::new_decoder(stdout).decode(&env)
        if err != nil {
            t.fatal("Decode:", err)
        }
    }
    {
        let err = cmd.wait()
        if err != nil {
            t.fatal("Wait:", err)
        }
    }
    goos = env.goos
    goarch = env.goarch
    (cgo_enabled, _) = strconv::parse_bool(env.cgo_enabled)
    go_experiment = env.goexperiment
    go_debug = env.godebug
    tmp_dir = t.temp_dir()
    let common = TestCommon { goroot_test_dir: filepath::join(testenv::goroot(t), "test"), runoutput_gate: Channel<boolean>::new(*runoutput_limit) }
    {
        let (_, err) = os::stat(common.goroot_test_dir)
        if os::is_not_exist(err) {
            {
                let (_, err) = os::stat(filepath::join(testenv::goroot(t), "VERSION"))
                if err == nil {
                    t.skipf("skipping: GOROOT/test not present")
                }
            }
        }
    }
    for dir in dirs {
        for go_file in go_files(t, dir) {
            let mutable test = Test { test_common: common, dir: dir, go_file: go_file }
            t.run(path::join(dir, go_file), function(mutable t: &testing::T) {
                t.parallel()
                test.t = t
                let test_error = test.run()
                let want_error = test.expect_fail() and not (*force)
                if test_error != nil {
                    if want_error {
                        t.log(test_error.error() + " (expected)")
                    } else {
                        t.fatal(test_error)
                    }
                } else if want_error {
                    t.fatal("unexpected success")
                }
            })
        }
    }
}

function shard_match(name: string) -> boolean {
    if *shards <= 1 {
        return true
    }
    let h = fnv::new32()
    io::write_string(h, name)
    return (h.sum32() % ((*shards) as uint32)) as integer == *shard
}

function go_files(mutable t: &testing::T, dir: string) -> [string] {
    let (files, err) = os::read_dir(filepath::join(testenv::goroot(t), "test", dir))
    if err != nil {
        t.fatal(err)
    }
    let mutable names = ([string])::with_length(0)
    for file in files {
        let name = file.name()
        if not strings::has_prefix(name, ".") and strings::has_suffix(name, ".go") and shard_match(name) {
            names = names.appending(name)
        }
    }
    return names
}

type RunCmd = ([string]...) -> ([byte], Error)

function compile_file(runcmd: RunCmd, longname: string, flags: [string]) -> ([byte], Error) {
    let mutable cmd = [go_tool, "tool", "compile", "-e", "-p=p", "-importcfg=" + stdlib_importcfg_file()]
    cmd = cmd.extend(flags)
    if *linkshared {
        cmd = cmd.appending_all(["-dynlink", "-installsuffix=dynlink"])
    }
    cmd = cmd.appending(longname)
    return runcmd(cmd...)
}

function compile_in_dir(runcmd: RunCmd, dir: string, flags: [string], mutable importcfg: string, mutable pkgname: string, names: [string]...) -> ([byte], Error) {
    if importcfg == "" {
        importcfg = stdlib_importcfg_file()
    }
    let mutable cmd = [go_tool, "tool", "compile", "-e", "-D", "test", "-importcfg=" + importcfg]
    if pkgname == "main" {
        cmd = cmd.appending("-p=main")
    } else {
        pkgname = path::join("test", strings::trim_suffix(names[0], ".go"))
        cmd = cmd.appending_all(["-o", pkgname + ".a", "-p", pkgname])
    }
    cmd = cmd.extend(flags)
    if *linkshared {
        cmd = cmd.appending_all(["-dynlink", "-installsuffix=dynlink"])
    }
    for name in names {
        cmd = cmd.appending(filepath::join(dir, name))
    }
    return runcmd(cmd...)
}

let stdlib_importcfg = sync::once_value(function() -> string {
    let mutable cmd = exec::command(go_tool, "list", "-export", "-f", "{{if .Export}}packagefile {{.ImportPath}}={{.Export}}{{end}}", "std")
    cmd.env = os::environ().appending_all(["GOENV=off", "GOFLAGS="])
    let (output, err) = cmd.output()
    {
        let (err, ok) = try_as<&exec::ExitError>(err)
        if ok and err.stderr.length() != 0 {
            log::fatalf("'go list' failed: %v: %s", err, err.stderr)
        }
    }
    if err != nil {
        log::fatalf("'go list' failed: %v", err)
    }
    return output as string
})

let stdlib_importcfg_file = sync::once_value(function() -> string {
    let filename = filepath::join(tmp_dir, "importcfg")
    let err = os::write_file(filename, stdlib_importcfg() as [byte], 0o644)
    if err != nil {
        log::fatal(err)
    }
    return filename
})

// link_file links infile with the given importcfg and ldflags, writes to outfile.
// infile can be the name of an object file or a go source file.
function link_file(runcmd: RunCmd, outfile: string, mutable infile: string, mutable importcfg: string, ldflags: [string]) -> Error {
    let mutable err: Error = nil
    if importcfg == "" {
        importcfg = stdlib_importcfg_file()
    }
    if strings::has_suffix(infile, ".go") {
        infile = infile[..<infile.length() - 3] + ".o"
    }
    let mutable cmd = [go_tool, "tool", "link", "-s", "-w", "-buildid=test", "-o", outfile, "-importcfg=" + importcfg]
    if *linkshared {
        cmd = cmd.appending_all(["-linkshared", "-installsuffix=dynlink"])
    }
    if ldflags != nil {
        cmd = cmd.extend(ldflags)
    }
    cmd = cmd.appending(infile)
    (_, err) = runcmd(cmd...)
    return err
}

struct TestCommon {
    goroot_test_dir: string,
    runoutput_gate: Channel<boolean>,
}

// Test is a single test case in the GOROOT/test directory.
struct Test {
    test_common: TestCommon,
    export t: &testing::T,
    dir: string,
    go_file: string,
}

export function (self_recv: Test).artifact_dir() -> string {
    return self_recv.t.artifact_dir()
}

export function (self_recv: Test).attr(key: string, value: string) {
    self_recv.t.attr(key, value)
}

export function (self_recv: Test).chdir(dir: string) {
    self_recv.t.chdir(dir)
}

export function (self_recv: Test).cleanup(f: () -> unit) {
    self_recv.t.cleanup(f)
}

export function (self_recv: Test).context() -> context::Context {
    return self_recv.t.context()
}

export function (self_recv: Test).deadline() -> (time::Time, boolean) {
    return self_recv.t.deadline()
}

export function (self_recv: Test).error(args: any...) {
    self_recv.t.error(args...)
}

export function (self_recv: Test).errorf(format: string, args: any...) {
    self_recv.t.errorf(format, args...)
}

export function (self_recv: Test).fail() {
    self_recv.t.fail()
}

export function (self_recv: Test).fail_now() {
    self_recv.t.fail_now()
}

export function (self_recv: Test).failed() -> boolean {
    return self_recv.t.failed()
}

export function (self_recv: Test).fatal(args: any...) {
    self_recv.t.fatal(args...)
}

export function (self_recv: Test).fatalf(format: string, args: any...) {
    self_recv.t.fatalf(format, args...)
}

export function (self_recv: Test).helper() {
    self_recv.t.helper()
}

export function (self_recv: Test).log(args: any...) {
    self_recv.t.log(args...)
}

export function (self_recv: Test).logf(format: string, args: any...) {
    self_recv.t.logf(format, args...)
}

export function (self_recv: Test).name() -> string {
    return self_recv.t.name()
}

export function (self_recv: Test).output() -> io::Writer {
    return self_recv.t.output()
}

export function (self_recv: Test).parallel() {
    self_recv.t.parallel()
}

export function (self_recv: Test).setenv(key: string, value: string) {
    self_recv.t.setenv(key, value)
}

export function (self_recv: Test).skip(args: any...) {
    self_recv.t.skip(args...)
}

export function (self_recv: Test).skip_now() {
    self_recv.t.skip_now()
}

export function (self_recv: Test).skipf(format: string, args: any...) {
    self_recv.t.skipf(format, args...)
}

export function (self_recv: Test).skipped() -> boolean {
    return self_recv.t.skipped()
}

export function (self_recv: Test).temp_dir() -> string {
    return self_recv.t.temp_dir()
}

// Test.expect_fail reports whether the (overall) test recipe is
// expected to fail under the current build+test configuration.
function (t: Test).expect_fail() -> boolean {
    let mutable failure_sets: [{string: boolean}] = [types2_failures]
    when goarch is {
        "386" | "arm" | "mips" | "mipsle" => {
            failure_sets = failure_sets.appending(types2_failures32_bit)
        }
    }
    let test_name = path::join(t.dir, t.go_file)
    for set in failure_sets {
        if set[test_name] {
            return true
        }
    }
    return false
}

function (t: Test).go_file_name() -> string {
    return filepath::join(t.dir, t.go_file)
}

function (t: Test).go_dir_name() -> string {
    return filepath::join(t.dir, strings::replace_all(t.go_file, ".go", ".dir"))
}

// go_dir_files returns .go files in dir.
function go_dir_files(dir: string) -> ([fs::DirEntry], Error) {
    let mutable filter: [fs::DirEntry] = nil
    let (files, err) = os::read_dir(dir)
    if err != nil {
        return (nil, err)
    }
    for go_file in files {
        if filepath::ext(go_file.name()) == ".go" {
            filter = filter.appending(go_file)
        }
    }
    return (filter, nil)
}

let mutable package_re = regexp::must_compile("(?m)^package ([\\p{Lu}\\p{Ll}\\w]+)")

function get_package_name_from_source(fn: string) -> (string, Error) {
    let (data, err) = os::read_file(fn)
    if err != nil {
        return ("", err)
    }
    let pkgname = package_re.find_string_submatch(data as string)
    if pkgname == nil {
        return ("", fmt::errorf("cannot find package name in %s", fn))
    }
    return (pkgname[1], nil)
}

// GoDirPkg represents a Go package in some directory.
struct GoDirPkg {
    name: string,
    files: [string],
}

// go_dir_packages returns distinct Go packages in dir.
// If singlefilepkgs is set, each file is considered a separate package
// even if the package names are the same.
function go_dir_packages(mutable t: &testing::T, dir: string, singlefilepkgs: boolean) -> [&GoDirPkg] {
    let (files, err) = go_dir_files(dir)
    if err != nil {
        t.fatal(err)
    }
    let mutable pkgs: [&GoDirPkg] = nil
    let mutable m = ({string: &GoDirPkg})::new()
    for file in files {
        let name = file.name()
        let (pkgname, err) = get_package_name_from_source(filepath::join(dir, name))
        if err != nil {
            t.fatal(err)
        }
        let (mutable p, ok) = m[pkgname]
        if singlefilepkgs or not ok {
            p = &GoDirPkg { name: pkgname }
            pkgs = pkgs.appending(p)
            m[pkgname] = p
        }
        p.files = p.files.appending(name)
    }
    return pkgs
}

struct Context {
    export goos: string,
    export goarch: string,
    all_goarch: boolean,
    cgo_enabled: boolean,
    no_opt_env: boolean,
}

// should_test looks for build tags in a source file and returns
// whether the file should be used according to the tags.
function should_test(src: string, goos: string, goarch: string) -> (boolean, string) {
    if *run_skips {
        return (true, "")
    }
    let mutable all_goarch = false
    for line in strings::split(src, "\n") {
        if strings::has_prefix(line, "package ") {
            break
        }
        if *all_codegen and strings::trim_space(strings::trim_prefix(line, "//")) == "asmcheck" {
            all_goarch = true
        }
        {
            let (expr, err) = constraint::parse(line)
            if err == nil {
                let gc_flags = os::getenv("GO_GCFLAGS")
                let ctxt = &Context {
                    goos: goos,
                    goarch: goarch,
                    all_goarch: all_goarch,
                    cgo_enabled: cgo_enabled,
                    no_opt_env: strings::contains(gc_flags, "-N") or strings::contains(gc_flags, "-l"),
                }
                if not expr.eval(ctxt.match) {
                    return (false, line)
                }
            }
        }
    }
    return (true, "")
}

function (ctxt: &Context).match(name: string) -> boolean {
    if name == "" {
        return false
    }
    for c in name {
        if not unicode::is_letter(c) and not unicode::is_digit(c) and c != '_' and c != '.' {
            return false
        }
    }
    if slices::contains(build::default.release_tags, name) {
        return true
    }
    if strings::has_prefix(name, "goexperiment.") {
        return slices::contains(build::default.tool_tags, name)
    }
    if name == "cgo" and ctxt.cgo_enabled {
        return true
    }
    if name == ctxt.goos or name == "gc" {
        return true
    }
    if ctxt.all_goarch {
        {
            let (_, ok) = arch_variants[name]
            if ok {
                return ok
            }
        }
    } else {
        if name == ctxt.goarch {
            return true
        }
    }
    if ctxt.no_opt_env and name == "gcflags_noopt" {
        return true
    }
    if name == "test_run" {
        return true
    }
    return false
}

// Test.go_gcflags returns the -gcflags argument to use with go build / go run.
// This must match the flags used for building the standard library,
// or else the commands will rebuild any needed packages (like runtime)
// over and over.
function (Test).go_gcflags() -> string {
    return "-gcflags=all=" + os::getenv("GO_GCFLAGS")
}

function (Test).go_gcflags_is_empty() -> boolean {
    return "" == os::getenv("GO_GCFLAGS")
}

let err_timeout = errors::new("command exceeded time limit")

// Test.run runs the test case.
// When there is a problem, run uses t.Fatal to signify that it's an unskippable
// infrastructure error (such as failing to read an input file or the test recipe
// being malformed), or it returns a non-nil error to signify a test case error.
// t.Error isn't used here to give the caller the opportunity to decide whether
// the test case failing is expected before promoting it to a real test failure.
// See expectFail and -f flag.
function (mutable t: Test).run() -> Error {
    let (src_bytes, mutable err) = os::read_file(filepath::join(t.test_common.goroot_test_dir, t.go_file_name()))
    if err != nil {
        t.fatal("reading test case .go file:", err)
    } else if bytes::has_prefix(src_bytes, ['\n']) {
        t.fatal(".go file source starts with a newline")
    }
    let src = src_bytes as string
    let mutable action: string = ""
    {
        let mutable action_src = src
        while action == "" and action_src != "" {
            let mutable line: string = ""
            (line, action_src, _) = strings::cut(action_src, "\n")
            if constraint::is_go_build(line) or constraint::is_plus_build(line) {
                continue
            }
            action = strings::trim_space(strings::trim_prefix(line, "//"))
        }
    }
    if action == "" {
        t.fatalf("execution recipe not found in GOROOT/test/%s", t.go_file_name())
    }
    let (mutable header, _, ok) = strings::cut(src, "\npackage")
    if not ok {
        header = action
    }
    {
        let (ok, why) = should_test(header, goos, goarch)
        if not ok {
            t.skip(why)
        }
    }
    let mutable args: [string] = nil
    let mutable flags: [string] = nil
    let mutable runenv: [string] = nil
    let mutable tim: integer = 0
    let mutable want_error = false
    let mutable want_auto = false
    let mutable singlefilepkgs = false
    let (f, _re_0_1) = split_quoted(action)
    err = _re_0_1
    if err != nil {
        t.fatal("invalid test recipe:", err)
    }
    if f.length() > 0 {
        action = f[0]
        args = f[1..]
    }
    when action is {
        "compile" | "compiledir" | "build" | "builddir" | "buildrundir" | "run" | "buildrun" | "runoutput" | "rundir" | "runindir" | "asmcheck" => {
        }
        "errorcheckandrundir" => {
            want_error = false
        }
        "errorcheckwithauto" => {
            action = "errorcheck"
            want_auto = true
            want_error = true
        }
        "errorcheck" | "errorcheckdir" | "errorcheckoutput" => {
            want_error = true
        }
        "skip" => {
            if *run_skips {
                break
            }
            t.skip("skip")
        }
        _ => {
            t.fatalf("unknown pattern: %q", action)
        }
    }
    let mutable goexp = go_experiment
    let mutable godebug = go_debug
    let mutable gomodvers = ""
    while args.length() > 0 and strings::has_prefix(args[0], "-") {
        when args[0] is {
            "-1" => {
                want_error = true
            }
            "-0" => {
                want_error = false
            }
            "-s" => {
                singlefilepkgs = true
            }
            "-t" => {
                args = args[1..]
                let mutable err: Error = nil
                (tim, err) = strconv::atoi(args[0])
                if err != nil {
                    t.fatalf("need number of seconds for -t timeout, got %s instead", args[0])
                }
                {
                    let s = os::getenv("GO_TEST_TIMEOUT_SCALE")
                    if s != "" {
                        let (timeout_scale, err) = strconv::atoi(s)
                        if err != nil {
                            t.fatalf("failed to parse $GO_TEST_TIMEOUT_SCALE = %q as integer: %v", s, err)
                        }
                        tim *= timeout_scale
                    }
                }
            }
            "-goexperiment" => {
                args = args[1..]
                if goexp != "" {
                    goexp += ","
                }
                goexp += args[0]
                runenv = runenv.appending("GOEXPERIMENT=" + goexp)
            }
            "-godebug" => {
                args = args[1..]
                if godebug != "" {
                    godebug += ","
                }
                godebug += args[0]
                runenv = runenv.appending("GODEBUG=" + godebug)
            }
            "-gomodversion" => {
                args = args[1..]
                gomodvers = args[0]
            }
            _ => {
                flags = flags.appending(args[0])
            }
        }
        args = args[1..]
    }
    if action == "errorcheck" {
        let mutable found = false
        for (i, f) in flags {
            if strings::has_prefix(f, "-d=") {
                flags[i] = f + ",ssa/check/on"
                found = true
                break
            }
        }
        if not found {
            flags = flags.appending("-d=ssa/check/on")
        }
    }
    let temp_dir = t.temp_dir()
    err = os::mkdir(filepath::join(temp_dir, "test"), 0o755)
    if err != nil {
        t.fatal(err)
    }
    err = os::write_file(filepath::join(temp_dir, t.go_file), src_bytes, 0o644)
    if err != nil {
        t.fatal(err)
    }
    let mutable run_in_dir = temp_dir
    let mutable temp_dir_is_gopath = false
    let runcmd = function(args: [string]...) -> ([byte], Error) {
        let mutable cmd = exec::command(args[0], args[1..]...)
        let mutable buf = bytes::Buffer {}
        cmd.stdout = &buf
        cmd.stderr = &buf
        cmd.env = os::environ().appending_all(["GOENV=off", "GOFLAGS="])
        if run_in_dir != "" {
            cmd.dir = run_in_dir
            cmd.env = cmd.env.appending("PWD=" + cmd.dir)
        } else {
            cmd.dir = t.test_common.goroot_test_dir
            cmd.env = cmd.env.appending("PWD=" + cmd.dir)
        }
        if temp_dir_is_gopath {
            cmd.env = cmd.env.appending("GOPATH=" + temp_dir)
        }
        cmd.env = cmd.env.appending("STDLIB_IMPORTCFG=" + stdlib_importcfg_file())
        cmd.env = cmd.env.extend(runenv)
        let mutable err: Error = nil
        if tim != 0 {
            err = cmd.start()
            if err == nil {
                let mutable tick = time::new_timer((tim as time::Duration) * time::SECOND)
                let done = Channel<Error>::new()
                concurrently { function() {
                    done.send(cmd.wait())
                }() }
                wait race {
                    err = done.receive() => {
                    }
                    tick.c.receive() => {
                        cmd.process.signal(os::interrupt)
                        time::sleep(1 * time::SECOND)
                        cmd.process.kill()
                        done.receive()
                        err = err_timeout
                    }
                }
                tick.stop()
            }
        } else {
            err = cmd.run()
        }
        if err != nil and err != err_timeout {
            err = fmt::errorf("%s\n%s", err, buf.bytes())
        }
        return (buf.bytes(), err)
    }
    let importcfg = function(pkgs: [&GoDirPkg]) -> string {
        let mutable cfg = stdlib_importcfg()
        for pkg in pkgs {
            let pkgpath = path::join("test", strings::trim_suffix(pkg.files[0], ".go"))
            cfg += "\npackagefile " + pkgpath + "=" + filepath::join(temp_dir, pkgpath + ".a")
        }
        let filename = filepath::join(temp_dir, "importcfg")
        let err = os::write_file(filename, cfg as [byte], 0o644)
        if err != nil {
            t.fatal(err)
        }
        return filename
    }
    let long = filepath::join(t.test_common.goroot_test_dir, t.go_file_name())
    when action is {
        "asmcheck" => {
            let ops = t.wanted_asm_opcodes(long)
            let self = runtime::GOOS + "/" + runtime::GOARCH
            let mutable last_err: Error = nil
            for env in ops.envs() {
                if env as string != self and not strings::has_prefix(env as string, self + "/") and not (*all_codegen) {
                    continue
                }
                let mutable cmdline = ["build", "-gcflags", "-S=2"]
                {
                    let mutable i = 0
                    while i < flags.length() {
                        let flag = flags[i]
                        when {
                            strings::has_prefix(flag, "-gcflags=") => {
                                cmdline[2] += " " + strings::trim_prefix(flag, "-gcflags=")
                            }
                            strings::has_prefix(flag, "--gcflags=") => {
                                cmdline[2] += " " + strings::trim_prefix(flag, "--gcflags=")
                            }
                            flag == "-gcflags" | flag == "--gcflags" => {
                                i += 1
                                if i < flags.length() {
                                    cmdline[2] += " " + flags[i]
                                }
                            }
                            _ => {
                                cmdline = cmdline.appending(flag)
                            }
                        }
                        i += 1
                    }
                }
                cmdline = cmdline.appending(long)
                let mutable cmd = exec::command(go_tool, cmdline...)
                cmd.env = os::environ().extend(env.environ())
                if flags.length() > 0 and flags[0] == "-race" {
                    cmd.env = cmd.env.appending("CGO_ENABLED=1")
                }
                let mutable buf = bytes::Buffer {}
                (cmd.stdout, cmd.stderr) = (&buf, &buf)
                {
                    let err = cmd.run()
                    if err != nil {
                        last_err = err
                        t.log(env, "\n", cmd.stderr)
                    }
                }
                let err = t.asm_check(buf.string(), long, env, ops[env])
                if err != nil {
                    last_err = err
                    t.log(err)
                }
            }
            if last_err != nil {
                return errors::new("One or more asmcheck tests failed. Check log for failure details.")
            }
            return nil
        }
        "errorcheck" => {
            let mutable cmdline = [
                go_tool, "tool", "compile", "-p=p", "-d=panic", "-C", "-e",
                "-importcfg=" + stdlib_importcfg_file(), "-o", "a.o"
            ]
            cmdline = cmdline.extend(flags)
            cmdline = cmdline.appending(long)
            let (out, err) = runcmd(cmdline...)
            if want_error {
                if err == nil {
                    return fmt::errorf("compilation succeeded unexpectedly\n%s", out)
                }
                if err == err_timeout {
                    return fmt::errorf("compilation timed out")
                }
            } else {
                if err != nil {
                    return err
                }
            }
            if *update_errors {
                t.update_errors(out as string, long)
            }
            return t.error_check(out as string, want_auto, long, t.go_file)
        }
        "compile" => {
            let (_, err) = compile_file(runcmd, long, flags)
            return err
        }
        "compiledir" => {
            let longdir = filepath::join(t.test_common.goroot_test_dir, t.go_dir_name())
            let pkgs = go_dir_packages(t.t, longdir, singlefilepkgs)
            let importcfgfile = importcfg(pkgs)
            for pkg in pkgs {
                let (_, err) = compile_in_dir(runcmd, longdir, flags, importcfgfile, pkg.name, pkg.files...)
                if err != nil {
                    return err
                }
            }
            return nil
        }
        "errorcheckdir" | "errorcheckandrundir" => {
            flags = flags.appending("-d=panic")
            let longdir = filepath::join(t.test_common.goroot_test_dir, t.go_dir_name())
            let pkgs = go_dir_packages(t.t, longdir, singlefilepkgs)
            let mutable err_pkg = pkgs.length() - 1
            if want_error and action == "errorcheckandrundir" {
                err_pkg -= 1
            }
            let importcfgfile = importcfg(pkgs)
            for (i, pkg) in pkgs {
                let (out, mutable err) = compile_in_dir(runcmd, longdir, flags, importcfgfile, pkg.name, pkg.files...)
                if i == err_pkg {
                    if want_error and err == nil {
                        return fmt::errorf("compilation succeeded unexpectedly\n%s", out)
                    } else if not want_error and err != nil {
                        return err
                    }
                } else if err != nil {
                    return err
                }
                let mutable fullshort: [string] = nil
                for name in pkg.files {
                    fullshort = fullshort.appending_all([filepath::join(longdir, name), name])
                }
                err = t.error_check(out as string, want_auto, fullshort...)
                if err != nil {
                    return err
                }
            }
            if action == "errorcheckdir" {
                return nil
            }
            {
                let longdir = filepath::join(t.test_common.goroot_test_dir, t.go_dir_name())
                let pkgs = go_dir_packages(t.t, longdir, singlefilepkgs)
                let mutable ldflags = ([string])::with_length(0)
                for (i, fl) in flags {
                    if fl == "-ldflags" {
                        ldflags = flags[i + 1..]
                        flags = flags[0..<i]
                        break
                    }
                }
                let importcfgfile = importcfg(pkgs)
                for (i, pkg) in pkgs {
                    let (_, mutable err) = compile_in_dir(runcmd, longdir, flags, importcfgfile, pkg.name, pkg.files...)
                    if err != nil and not (want_error and action == "errorcheckandrundir" and i == pkgs.length() - 2) {
                        return err
                    }
                    if i == pkgs.length() - 1 {
                        err = link_file(runcmd, "a.exe", pkg.files[0], importcfgfile, ldflags)
                        if err != nil {
                            return err
                        }
                        let mutable cmd: [string] = nil
                        cmd = cmd.extend(find_exec_cmd())
                        cmd = cmd.appending(filepath::join(temp_dir, "a.exe"))
                        cmd = cmd.extend(args)
                        let (out, err) = runcmd(cmd...)
                        if err != nil {
                            return err
                        }
                        t.check_expected_output(out)
                    }
                }
                return nil
            }
        }
        "rundir" => {
            let longdir = filepath::join(t.test_common.goroot_test_dir, t.go_dir_name())
            let pkgs = go_dir_packages(t.t, longdir, singlefilepkgs)
            let mutable ldflags = ([string])::with_length(0)
            for (i, fl) in flags {
                if fl == "-ldflags" {
                    ldflags = flags[i + 1..]
                    flags = flags[0..<i]
                    break
                }
            }
            let importcfgfile = importcfg(pkgs)
            for (i, pkg) in pkgs {
                let (_, mutable err) = compile_in_dir(runcmd, longdir, flags, importcfgfile, pkg.name, pkg.files...)
                if err != nil and not (want_error and action == "errorcheckandrundir" and i == pkgs.length() - 2) {
                    return err
                }
                if i == pkgs.length() - 1 {
                    err = link_file(runcmd, "a.exe", pkg.files[0], importcfgfile, ldflags)
                    if err != nil {
                        return err
                    }
                    let mutable cmd: [string] = nil
                    cmd = cmd.extend(find_exec_cmd())
                    cmd = cmd.appending(filepath::join(temp_dir, "a.exe"))
                    cmd = cmd.extend(args)
                    let (out, err) = runcmd(cmd...)
                    if err != nil {
                        return err
                    }
                    t.check_expected_output(out)
                }
            }
            return nil
        }
        "runindir" => {
            temp_dir_is_gopath = true
            let src_dir = filepath::join(t.test_common.goroot_test_dir, t.go_dir_name())
            let mod_name = filepath::base(src_dir)
            let gopath_src_dir = filepath::join(temp_dir, "src", mod_name)
            run_in_dir = gopath_src_dir
            {
                let err = overlay_dir(gopath_src_dir, src_dir)
                if err != nil {
                    t.fatal(err)
                }
            }
            let mutable mod_version = gomodvers
            if mod_version == "" {
                mod_version = "1.14"
            }
            let mod_file = fmt::sprintf("module %s\ngo %s\n", mod_name, mod_version)
            {
                let err = os::write_file(filepath::join(gopath_src_dir, "go.mod"), mod_file as [byte], 0o666)
                if err != nil {
                    t.fatal(err)
                }
            }
            let mutable cmd = [go_tool, "run", t.go_gcflags()]
            if *linkshared {
                cmd = cmd.appending("-linkshared")
            }
            cmd = cmd.extend(flags)
            cmd = cmd.appending(".")
            let (out, err) = runcmd(cmd...)
            if err != nil {
                return err
            }
            return t.check_expected_output(out)
        }
        "build" => {
            let mutable cmd = [go_tool, "build", t.go_gcflags()]
            cmd = cmd.extend(flags)
            cmd = cmd.appending_all(["-o", "a.exe", long])
            let (_, err) = runcmd(cmd...)
            return err
        }
        "builddir" | "buildrundir" => {
            let longdir = filepath::join(t.test_common.goroot_test_dir, t.go_dir_name())
            let (files, mutable err) = os::read_dir(longdir)
            if err != nil {
                t.fatal(err)
            }
            let mutable gos: [string] = nil
            let mutable asms: [string] = nil
            for file in files {
                when filepath::ext(file.name()) is {
                    ".go" => {
                        gos = gos.appending(filepath::join(longdir, file.name()))
                    }
                    ".s" => {
                        asms = asms.appending(filepath::join(longdir, file.name()))
                    }
                }
            }
            if asms.length() > 0 {
                let empty_hdr_file = filepath::join(temp_dir, "go_asm.h")
                {
                    let err = os::write_file(empty_hdr_file, nil, 0o666)
                    if err != nil {
                        t.fatalf("write empty go_asm.h: %v", err)
                    }
                }
                let mutable cmd = [go_tool, "tool", "asm", "-p=main", "-gensymabis", "-o", "symabis"]
                cmd = cmd.extend(asms)
                (_, err) = runcmd(cmd...)
                if err != nil {
                    return err
                }
            }
            let mutable objs: [string] = nil
            let mutable cmd = [
                go_tool, "tool", "compile", "-p=main", "-e", "-D", ".",
                "-importcfg=" + stdlib_importcfg_file(), "-o", "go.o"
            ]
            if asms.length() > 0 {
                cmd = cmd.appending_all(["-asmhdr", "go_asm.h", "-symabis", "symabis"])
            }
            cmd = cmd.extend(gos)
            (_, err) = runcmd(cmd...)
            if err != nil {
                return err
            }
            objs = objs.appending("go.o")
            if asms.length() > 0 {
                cmd = [go_tool, "tool", "asm", "-p=main", "-e", "-I", ".", "-o", "asm.o"]
                cmd = cmd.extend(asms)
                (_, err) = runcmd(cmd...)
                if err != nil {
                    return err
                }
                objs = objs.appending("asm.o")
            }
            cmd = [go_tool, "tool", "pack", "c", "all.a"]
            cmd = cmd.extend(objs)
            (_, err) = runcmd(cmd...)
            if err != nil {
                return err
            }
            err = link_file(runcmd, "a.exe", "all.a", stdlib_importcfg_file(), nil)
            if err != nil {
                return err
            }
            if action == "builddir" {
                return nil
            }
            cmd = find_exec_cmd().appending(filepath::join(temp_dir, "a.exe"))
            let (out, _re_1_1) = runcmd(cmd...)
            err = _re_1_1
            if err != nil {
                return err
            }
            return t.check_expected_output(out)
        }
        "buildrun" => {
            let mutable cmd = [go_tool, "build", t.go_gcflags(), "-o", "a.exe"]
            if *linkshared {
                cmd = cmd.appending("-linkshared")
            }
            let long_dir_go_file = filepath::join(filepath::join(t.test_common.goroot_test_dir, t.dir), t.go_file)
            cmd = cmd.extend(flags)
            cmd = cmd.appending(long_dir_go_file)
            let (_, mutable err) = runcmd(cmd...)
            if err != nil {
                return err
            }
            cmd = ["./a.exe"]
            let (out, _re_2_1) = runcmd(cmd.extend(args)...)
            err = _re_2_1
            if err != nil {
                return err
            }
            return t.check_expected_output(out)
        }
        "run" => {
            run_in_dir = ""
            let mutable out: [byte] = nil
            let mutable err: Error = nil
            if flags.length() + args.length() == 0 and t.go_gcflags_is_empty() and not (*linkshared) and goarch == runtime::GOARCH and goos == runtime::GOOS and goexp == go_experiment and godebug == go_debug {
                let pkg = filepath::join(temp_dir, "pkg.a")
                {
                    let (_, err) = runcmd(go_tool, "tool", "compile", "-p=main", "-importcfg=" + stdlib_importcfg_file(), "-o", pkg, t.go_file_name())
                    if err != nil {
                        return err
                    }
                }
                let exe = filepath::join(temp_dir, "test.exe")
                {
                    let err = link_file(runcmd, exe, pkg, stdlib_importcfg_file(), nil)
                    if err != nil {
                        return err
                    }
                }
                (out, err) = runcmd(([string]) { exe }.extend(args)...)
            } else {
                let mutable cmd = [go_tool, "run", t.go_gcflags()]
                if *linkshared {
                    cmd = cmd.appending("-linkshared")
                }
                cmd = cmd.extend(flags)
                cmd = cmd.appending(t.go_file_name())
                (out, err) = runcmd(cmd.extend(args)...)
            }
            if err != nil {
                return err
            }
            return t.check_expected_output(out)
        }
        "runoutput" => {
            t.test_common.runoutput_gate.send(true)
            defer function() {
                t.test_common.runoutput_gate.receive()
            }()
            run_in_dir = ""
            let mutable cmd = [go_tool, "run", t.go_gcflags()]
            if *linkshared {
                cmd = cmd.appending("-linkshared")
            }
            cmd = cmd.appending(t.go_file_name())
            let (mutable out, mutable err) = runcmd(cmd.extend(args)...)
            if err != nil {
                return err
            }
            let tfile = filepath::join(temp_dir, "tmp__.go")
            {
                let err = os::write_file(tfile, out, 0o666)
                if err != nil {
                    t.fatalf("write tempfile: %v", err)
                }
            }
            cmd = [go_tool, "run", t.go_gcflags()]
            if *linkshared {
                cmd = cmd.appending("-linkshared")
            }
            cmd = cmd.appending(tfile)
            (out, err) = runcmd(cmd...)
            if err != nil {
                return err
            }
            return t.check_expected_output(out)
        }
        "errorcheckoutput" => {
            run_in_dir = ""
            let mutable cmd = [go_tool, "run", t.go_gcflags()]
            if *linkshared {
                cmd = cmd.appending("-linkshared")
            }
            cmd = cmd.appending(t.go_file_name())
            let (mutable out, mutable err) = runcmd(cmd.extend(args)...)
            if err != nil {
                return err
            }
            let tfile = filepath::join(temp_dir, "tmp__.go")
            err = os::write_file(tfile, out, 0o666)
            if err != nil {
                t.fatalf("write tempfile: %v", err)
            }
            let mutable cmdline = [
                go_tool, "tool", "compile", "-importcfg=" + stdlib_importcfg_file(), "-p=p", "-d=panic",
                "-e", "-o", "a.o"
            ]
            cmdline = cmdline.extend(flags)
            cmdline = cmdline.appending(tfile)
            (out, err) = runcmd(cmdline...)
            if want_error {
                if err == nil {
                    return fmt::errorf("compilation succeeded unexpectedly\n%s", out)
                }
            } else {
                if err != nil {
                    return err
                }
            }
            return t.error_check(out as string, false, tfile, "tmp__.go")
        }
        _ => {
            t.fatalf("unimplemented action %q", action)
            panic("unreachable")
        }
    }
}

let find_exec_cmd = sync::once_value(function() -> [string] {
    let mutable exec_cmd: [string] = nil
    if goos == runtime::GOOS and goarch == runtime::GOARCH {
        return nil
    }
    {
        let (path, err) = exec::look_path(fmt::sprintf("go_%s_%s_exec", goos, goarch))
        if err == nil {
            exec_cmd = [path]
        }
    }
    return exec_cmd
})

// Test.check_expected_output compares the output from compiling and/or running with the contents
// of the corresponding reference output file, if any (replace ".go" with ".out").
// If they don't match, fail with an informative message.
function (t: Test).check_expected_output(got_bytes: [byte]) -> Error {
    let mutable got = got_bytes as string
    let mutable filename = filepath::join(t.dir, t.go_file)
    filename = filename[..<filename.length() - ".go".length()]
    filename += ".out"
    let (mutable b, err) = os::read_file(filepath::join(t.test_common.goroot_test_dir, filename))
    if errors::is(err, fs::err_not_exist) {
        b = nil
    } else if err != nil {
        return err
    }
    got = strings::replace_all(got, "\r\n", "\n")
    if got != b as string {
        if err == nil {
            return fmt::errorf("output does not match expected in %s. Instead saw\n%s", filename, got)
        } else {
            return fmt::errorf("output should be empty when (optional) expected-output file %s is not present. Instead saw\n%s", filename, got)
        }
    }
    return nil
}

function split_output(out: string, want_auto: boolean) -> [string] {
    let mutable res: [string] = nil
    for line in strings::split(out, "\n") {
        if strings::has_suffix(line, "\r") {
            line = line[..<line.length() - 1]
        }
        if strings::has_prefix(line, "\t") {
            res[res.length() - 1] += "\n" + line
        } else if strings::has_prefix(line, "go tool") or strings::has_prefix(line, "#") or (not want_auto and strings::has_prefix(line, "<autogenerated>")) {
            continue
        } else if strings::trim_space(line) != "" {
            res = res.appending(line)
        }
    }
    return res
}

// Test.error_check matches errors in outStr against comments in source files.
// For each line of the source files which should generate an error,
// there should be a comment of the form // ERROR "regexp".
// If outStr has an error for a line which has no such comment,
// this function will report an error.
// Likewise if outStr does not have an error for a line which has a comment,
// or if the error message does not match the <regexp>.
// The <regexp> syntax is Perl but it's best to stick to egrep.
// Sources files are supplied as fullshort slice.
// It consists of pairs: full path to source file and its base name.
function (mutable t: Test).error_check(out_str: string, want_auto: boolean, fullshort: [string]...) -> (mutable err: Error) {
    defer function() {
        if testing::verbose() and err != nil {
            t.logf("gc output:\n%s", out_str)
        }
    }()
    let mutable errs: [Error] = nil
    let mutable out = split_output(out_str, want_auto)
    for i in 0..<out.length() {
        {
            let mutable j = 0
            while j < fullshort.length() {
                let full = fullshort[j]
                let short = fullshort[j + 1]
                out[i] = replace_prefix(out[i], full, short)
                j += 2
            }
        }
    }
    let mutable want: [WantedError] = nil
    {
        let mutable j = 0
        while j < fullshort.length() {
            let full = fullshort[j]
            let short = fullshort[j + 1]
            want = want.extend(t.wanted_errors(full, short))
            j += 2
        }
    }
    for we in want {
        let mutable errmsgs: [string] = nil
        if we.auto {
            (errmsgs, out) = partition_strings("<autogenerated>", out)
        } else {
            (errmsgs, out) = partition_strings(we.prefix, out)
        }
        if errmsgs.length() == 0 {
            errs = errs.appending(fmt::errorf("%s:%d: missing error %q", we.file, we.line_num, we.re_str))
            continue
        }
        let mutable matched = false
        let n = out.length()
        for errmsg in errmsgs {
            let mutable text = errmsg
            {
                let (_, suffix, ok) = strings::cut(text, " ")
                if ok {
                    text = suffix
                }
            }
            if we.re.match_string(text) {
                matched = true
            } else {
                out = out.appending(errmsg)
            }
        }
        if not matched {
            errs = errs.appending(fmt::errorf("%s:%d: no match for %#q in:\n\t%s", we.file, we.line_num, we.re_str, strings::join(out[n..], "\n\t")))
            continue
        }
    }
    if out.length() > 0 {
        let mutable local_out = ([string])::with_capacity(out.length())
        label 'out_loop:
        for err_line in out {
            {
                let mutable j = 0
                while j < fullshort.length() {
                    let full = fullshort[j]
                    let short = fullshort[j + 1]
                    if strings::has_prefix(err_line, full + ":") or strings::has_prefix(err_line, short + ":") {
                        local_out = local_out.appending(err_line)
                        continue 'out_loop
                    }
                    j += 2
                }
            }
        }
        out = local_out
    }
    if out.length() > 0 {
        errs = errs.appending(fmt::errorf("Unmatched Errors:"))
        for err_line in out {
            errs = errs.appending(fmt::errorf("%s", err_line))
        }
    }
    if errs.length() == 0 {
        return nil
    }
    if errs.length() == 1 {
        return errs[0]
    }
    let mutable buf = bytes::Buffer {}
    fmt::fprintf(&buf, "\n")
    for err in errs {
        fmt::fprintf(&buf, "%s\n", err.error())
    }
    return errors::new(buf.string())
}

function (Test).update_errors(out: string, file: string) {
    let base = path::base(file)
    let (src, mutable err) = os::read_file(file)
    if err != nil {
        fmt::fprintln(os::stderr, err)
        return
    }
    let mutable lines = strings::split(src as string, "\n")
    for i in 0..<lines.length() {
        (lines[i], _, _) = strings::cut(lines[i], " // ERROR ")
    }
    let mutable errors = ({integer: {string: boolean}})::new()
    let mutable tmp_re = regexp::must_compile("autotmp_\\d+")
    let mutable file_re = regexp::must_compile("(\\.go):\\d+:")
    for err_str in split_output(out, false) {
        let m = file_re.find_string_submatch_index(err_str)
        if m.length() != 4 {
            continue
        }
        let err_file = err_str[..<m[3]]
        let rest = err_str[m[3] + 1..]
        if err_file != file {
            continue
        }
        let (line_str, mutable msg, ok) = strings::cut(rest, ":")
        if not ok {
            continue
        }
        let (mutable line, err) = strconv::atoi(line_str)
        line -= 1
        if err != nil or line < 0 or line >= lines.length() {
            continue
        }
        msg = strings::replace_all(msg, file, base)
        msg = strings::trim_left(msg, " \t")
        for r in (([string]) { "\\", "*", "+", "?", "[", "]", "(", ")" }) {
            msg = strings::replace_all(msg, r, "\\" + r)
        }
        msg = strings::replace_all(msg, "\"", ".")
        msg = tmp_re.replace_all_literal_string(msg, "autotmp_[0-9]+")
        if errors[line] == nil {
            errors[line] = ({string: boolean})::new()
        }
        errors[line][msg] = true
    }
    for (line, errs) in errors {
        let mutable sorted: [string] = nil
        for e in errs.keys() {
            sorted = sorted.appending(e)
        }
        sort::strings(sorted)
        lines[line] += " // ERROR"
        for e in sorted {
            lines[line] += fmt::sprintf(" \"%s$\"", e)
        }
    }
    err = os::write_file(file, strings::join(lines, "\n") as [byte], 0o640)
    if err != nil {
        fmt::fprintln(os::stderr, err)
        return
    }
    exec::command(go_tool, "fmt", file).combined_output()
}

// match_prefix reports whether s is of the form ^(.*/)?prefix(:|[),
// That is, it needs the file name prefix followed by a : or a [,
// and possibly preceded by a directory name.
function match_prefix(mutable s: string, prefix: string) -> boolean {
    s = s[filepath::volume_name(s).length()..]
    let i = strings::index(s, ":")
    if i < 0 {
        return false
    }
    let j = strings::last_index(s[..<i], filepath::SEPARATOR as string)
    s = s[j + 1..]
    if s.length() <= prefix.length() or s[..<prefix.length()] != prefix {
        return false
    }
    when s[prefix.length()] is {
        '[' | ':' => {
            return true
        }
    }
    return false
}

function partition_strings(prefix: string, strs: [string]) -> ([string], [string]) {
    let mutable matched: [string] = nil
    let mutable unmatched: [string] = nil
    for s in strs {
        if match_prefix(s, prefix) {
            matched = matched.appending(s)
        } else {
            unmatched = unmatched.appending(s)
        }
    }
    return (matched, unmatched)
}

struct WantedError {
    re_str: string,
    re: &regexp::Regexp,
    line_num: integer,
    auto: boolean,
    file: string,
    prefix: string,
}

let mutable err_rx = regexp::must_compile("// (?:GC_)?ERROR (.*)")

let mutable err_auto_rx = regexp::must_compile("// (?:GC_)?ERRORAUTO (.*)")

let mutable err_quotes_rx = regexp::must_compile("\"([^\"]*)\"")

let mutable line_rx = regexp::must_compile("LINE(([+-])(\\d+))?")

let mutable possible_opcode_rx = regexp::must_compile("([A-Z][A-Z]|[IF](32|64))")

function (mutable t: Test).wanted_errors(file: string, short: string) -> [WantedError] {
    let mutable errs: [WantedError] = nil
    let mutable cache = ({string: &regexp::Regexp})::new()
    let (src, _) = os::read_file(file)
    for (i, line) in strings::split(src as string, "\n") {
        let line_num = i + 1
        if strings::contains(line, "////") {
            continue
        }
        let mutable auto: boolean = false
        let mutable m = err_auto_rx.find_string_submatch(line)
        if m != nil {
            auto = true
        } else {
            m = err_rx.find_string_submatch(line)
        }
        if m == nil {
            continue
        }
        let all = m[1]
        let mm = err_quotes_rx.find_all_string_submatch(all, -1)
        if mm == nil {
            t.fatalf("%s:%d: invalid errchk line: %s", t.go_file_name(), line_num, line)
        }
        for m in mm {
            let rx = line_rx.replace_all_string_func(m[1], function(m: string) -> string {
                let mutable n = line_num
                if strings::has_prefix(m, "LINE+") {
                    let (delta, _) = strconv::atoi(m[5..])
                    n += delta
                } else if strings::has_prefix(m, "LINE-") {
                    let (delta, _) = strconv::atoi(m[5..])
                    n -= delta
                }
                return fmt::sprintf("%s:%d", short, n)
            })
            let mutable re = cache[rx]
            if re == nil {
                let mutable err: Error = nil
                (re, err) = regexp::compile(rx)
                if err != nil {
                    t.fatalf("%s:%d: invalid regexp \"%s\" in ERROR line: %v", t.go_file_name(), line_num, rx, err)
                }
                cache[rx] = re
            }
            let prefix = fmt::sprintf("%s:%d", short, line_num)
            errs = errs.appending(WantedError { re_str: rx, re: re, prefix: prefix, auto: auto, line_num: line_num, file: short })
        }
    }
    return errs
}

// Regexp to match a single opcode check: optionally begin with "-" (to indicate
// a negative check) or a positive number (to specify the expected number of
// matches), followed by a string literal enclosed in "" or ``. For "",
// backslashes must be handled.
const RE_MATCH_CHECK = "(-|[1-9]\\d*)?(?:\\x60[^\\x60]*\\x60|\"(?:[^\"\\\\]|\\\\.)*\")"

// Regexp to split a line in code and comment, trimming spaces
let mutable rx_asm_comment = regexp::must_compile("^\\s*(.*?)\\s*(?://\\s*(.+)\\s*)?$")

// Regexp to extract an architecture check: architecture name (or triplet),
// followed by semi-colon, followed by a comma-separated list of opcode checks.
// Extraneous spaces are ignored.
// An example: arm64/v8.1 : -`ADD` `SUB`
// "(\w+)" matches "arm64" (architecture name)
// "(/[\w.]+)?" matches "v8.1" (architecture version)
// "(/\w*)?" doesn't match anything here (it's an optional part of the triplet)
// "\s*:\s*" matches " : " (semi-colon)
// "(" starts a capturing group
// first reMatchCheck matches "-`ADD`"
// `(?:" starts a non-capturing group
// "[\s,]+" matches " "
// second reMatchCheck matches "`SUB`"
// ")*)" closes started groups; "*" means that there might be other elements in the space-separated list
let mutable rx_asm_platform = regexp::must_compile("(\\w+)(/[\\w.]+)?(/\\w*)?\\s*:\\s*(" + RE_MATCH_CHECK + "(?:[\\s,]+" + RE_MATCH_CHECK + ")*)")

// Regexp to extract a single opcoded check
let mutable rx_asm_check = regexp::must_compile(RE_MATCH_CHECK)

// List of all architecture variants. Key is the GOARCH architecture,
// value[0] is the variant-changing environment variable, and values[1:]
// are the supported variants.
let arch_variants: {string: [string]} = {
    "386": ["GO386", "sse2", "softfloat"],
    "amd64": ["GOAMD64", "v1", "v2", "v3", "v4"],
    "arm": ["GOARM", "5", "6", "7", "7,softfloat"],
    "arm64": ["GOARM64", "v8.0", "v8.1"],
    "loong64": ([string])::with_length(0),
    "mips": ["GOMIPS", "hardfloat", "softfloat"],
    "mips64": ["GOMIPS64", "hardfloat", "softfloat"],
    "ppc64": ["GOPPC64", "power8", "power9", "power10"],
    "ppc64le": ["GOPPC64", "power8", "power9", "power10"],
    "ppc64x": ([string])::with_length(0),
    "s390x": ([string])::with_length(0),
    "wasm": ([string])::with_length(0),
    "riscv64": ["GORISCV64", "rva20u64", "rva22u64", "rva23u64"],
}

// WantedAsmOpcode is a single asmcheck check
struct WantedAsmOpcode {
    fileline: string,
    line: integer,
    opcode: &regexp::Regexp,
    expected: integer,
    actual: integer,
    negative: boolean,
    found: boolean,
}

// A build environment triplet separated by slashes (eg: linux/386/sse2).
// The third field can be empty if the arch does not support variants (eg: "plan9/amd64/")
type BuildEnv = string

// BuildEnv.environ returns the environment it represents in cmd.Environ() "key=val" format
// For instance, "linux/386/sse2".Environ() returns {"GOOS=linux", "GOARCH=386", "GO386=sse2"}
export function (b: BuildEnv).environ() -> [string] {
    let fields = strings::split(b as string, "/")
    if fields.length() != 3 {
        panic("invalid buildEnv string: " + (b as string))
    }
    let mutable env = ["GOOS=" + fields[0], "GOARCH=" + fields[1]]
    if fields[2] != "" {
        env = env.appending(arch_variants[fields[1]][0] + "=" + fields[2])
    }
    return env
}

// AsmChecks represents all the asmcheck checks present in a test file
// The outer map key is the build triplet in which the checks must be performed.
// The inner map key represent the source file line ("filename.go:1234") at which the
// checks must be performed.
type AsmChecks = {BuildEnv: {string: [WantedAsmOpcode]}}

// AsmChecks.envs returns all the buildEnv in which at least one check is present
export function (a: AsmChecks).envs() -> [BuildEnv] {
    let mutable envs: [BuildEnv] = nil
    for (e, _) in a {
        envs = envs.appending(e)
    }
    sort::slice(envs, function(i: integer, j: integer) -> boolean {
        return envs[i] as string < envs[j] as string
    })
    return envs
}

function (mutable t: Test).wanted_asm_opcodes(fn: string) -> AsmChecks {
    let mutable ops = AsmChecks::new()
    let mutable comment = ""
    let (src, err) = os::read_file(fn)
    if err != nil {
        t.fatal(err)
    }
    for (i, line) in strings::split(src as string, "\n") {
        let matches = rx_asm_comment.find_string_submatch(line)
        let code = matches[1]
        let cmt = matches[2]
        comment += " " + cmt
        if code == "" {
            continue
        }
        let lnum = fn + ":" + strconv::itoa(i + 1)
        let mutable last_used = 0
        for ac in rx_asm_platform.find_all_string_submatch(comment, -1) {
            let archspec = ac[1..<4]
            let allchecks = ac[4]
            last_used = strings::last_index(comment, allchecks) + allchecks.length()
            let mutable arch: string = ""
            let mutable subarch: string = ""
            let mutable os: string = ""
            when {
                archspec[2] != "" => {
                    (os, arch, subarch) = (archspec[0], archspec[1][1..], archspec[2][1..])
                }
                archspec[1] != "" => {
                    (os, arch, subarch) = ("linux", archspec[0], archspec[1][1..])
                }
                _ => {
                    (os, arch, subarch) = ("linux", archspec[0], "")
                    if arch == "wasm" {
                        os = "js"
                    }
                }
            }
            {
                let (_, ok) = arch_variants[arch]
                if not ok {
                    t.fatalf("%s:%d: unsupported architecture: %v", t.go_file_name(), i + 1, arch)
                }
            }
            let mutable envs = ([BuildEnv])::with_capacity(4)
            let mutable arches = [arch]
            if arch == "ppc64x" {
                arches = ["ppc64", "ppc64le"]
            }
            for arch in arches {
                if subarch != "" {
                    envs = envs.appending((os + "/" + arch + "/" + subarch) as BuildEnv)
                } else {
                    let subarchs = arch_variants[arch]
                    if subarchs.length() == 0 {
                        envs = envs.appending((os + "/" + arch + "/") as BuildEnv)
                    } else {
                        for sa in arch_variants[arch][1..] {
                            envs = envs.appending((os + "/" + arch + "/" + sa) as BuildEnv)
                        }
                    }
                }
            }
            for m in rx_asm_check.find_all_string(allchecks, -1) {
                let mutable negative = false
                let mutable expected = 0
                if m[0] == '-' {
                    negative = true
                    m = m[1..]
                } else if '1' <= m[0] and m[0] <= '9' {
                    while '0' <= m[0] and m[0] <= '9' {
                        expected *= 10
                        expected += (m[0] - '0') as integer
                        m = m[1..]
                    }
                }
                let (rxsrc, mutable err) = strconv::unquote(m)
                if err != nil {
                    t.fatalf("%s:%d: error unquoting string: %v", t.go_file_name(), i + 1, err)
                }
                let (oprx, _re_3_1) = regexp::compile("^" + rxsrc)
                err = _re_3_1
                if err != nil {
                    t.fatalf("%s:%d: %v", t.go_file_name(), i + 1, err)
                }
                for env in envs {
                    if ops[env] == nil {
                        ops[env] = ({string: [WantedAsmOpcode]})::new()
                    }
                    ops[env][lnum] = ops[env][lnum].appending(WantedAsmOpcode { expected: expected, negative: negative, fileline: lnum, line: i + 1, opcode: oprx })
                }
            }
        }
        if last_used > 0 {
            let tail = comment[last_used..]
            if possible_opcode_rx.match_string(tail) {
                t.errorf("%s:%d: possible unused assembly pattern: %v", t.go_file_name(), i + 1, tail)
            } else if strings::count(comment, "\"") % 2 != 0 or strings::count(comment, "`") % 2 != 0 {
                t.errorf("%s:%d: unbalanced quotes: %v", t.go_file_name(), i + 1, comment)
            } else if strings::contains(comment, "\",") or strings::contains(comment, "`,") {
                t.errorf("%s:%d: comma separator - use space instead: %v", t.go_file_name(), i + 1, comment)
            }
        }
        comment = ""
    }
    return ops
}

function (mutable t: Test).asm_check(out_str: string, fn: string, env: BuildEnv, fullops: {string: [WantedAsmOpcode]}) -> Error {
    let mutable function_markers = ([integer])::with_length(1)
    let mutable line_func_map = ({string: integer})::new()
    let lines = strings::split(out_str, "\n")
    let mutable rx_line = regexp::must_compile(fmt::sprintf("\\((%s:\\d+)\\)\\s+(.*)", regexp::quote_meta(fn)))
    for (nl, line) in lines {
        if line.length() > 0 and line[0] != '\t' {
            function_markers = function_markers.appending(nl)
        }
        let matches = rx_line.find_string_submatch(line)
        if matches.length() == 0 {
            continue
        }
        let src_file_line = matches[1]
        let mutable asm = matches[2]
        asm = strings::replace_all(asm, "\t", " ")
        line_func_map[src_file_line] = function_markers.length() - 1
        {
            let (mutable ops, found) = fullops[src_file_line]
            if found {
                for i in 0..<ops.length() {
                    if (not ops[i].found or ops[i].expected > 0) and ops[i].opcode.find_string(asm) != "" {
                        ops[i].actual += 1
                        ops[i].found = true
                    }
                }
            }
        }
    }
    function_markers = function_markers.appending(lines.length())
    let mutable failed: [WantedAsmOpcode] = nil
    for ops in fullops.values() {
        for o in ops {
            if o.negative == o.found {
                failed = failed.appending(o)
            }
            if o.expected > 0 and o.expected != o.actual {
                failed = failed.appending(o)
            }
        }
    }
    if failed.length() == 0 {
        return nil
    }
    let mutable last_function = -1
    let mutable errbuf = bytes::Buffer {}
    fmt::fprintln(&errbuf)
    sort::slice(failed, function(i: integer, j: integer) -> boolean {
        return failed[i].line < failed[j].line
    })
    for o in failed {
        let func_idx = line_func_map[o.fileline]
        if func_idx != 0 and func_idx != last_function {
            let func_lines = lines[function_markers[func_idx]..<function_markers[func_idx + 1]]
            t.log(strings::join(func_lines, "\n"))
            last_function = func_idx
        }
        if o.negative {
            fmt::fprintf(&errbuf, "%s:%d: %s: wrong opcode found: %#q\n", t.go_file_name(), o.line, env, o.opcode.string())
        } else if o.expected > 0 {
            fmt::fprintf(&errbuf, "%s:%d: %s: wrong number of opcodes: %#q\n", t.go_file_name(), o.line, env, o.opcode.string())
        } else {
            fmt::fprintf(&errbuf, "%s:%d: %s: opcode not found: %#q\n", t.go_file_name(), o.line, env, o.opcode.string())
        }
    }
    return errors::new(errbuf.string())
}

// default_run_output_limit returns the number of runoutput tests that
// can be executed in parallel.
function default_run_output_limit() -> integer {
    const MAX_ARM_CPU = 2
    let mutable cpu = runtime::num_cpu()
    if runtime::GOARCH == "arm" and cpu > MAX_ARM_CPU {
        cpu = MAX_ARM_CPU
    }
    return cpu
}

export function test_should_test(mutable t: &testing::T) {
    if *shard != 0 {
        t.skipf("nothing to test on shard index %d", *shard)
    }
    let assert = function(ok: boolean, _: string) {
        t.helper()
        if not ok {
            t.error("test case failed")
        }
    }
    let assert_not = function(ok: boolean, _: string) {
        t.helper()
        assert(not ok, "")
    }
    assert(should_test("// +build linux", "linux", "arm"))
    assert(should_test("// +build !windows", "linux", "arm"))
    assert_not(should_test("// +build !windows", "windows", "amd64"))
    assert(should_test("// This is a test.", "os", "arch"))
    assert_not(should_test("// +build arm 386", "linux", "amd64"))
    assert_not(should_test("// +build !windows,!plan9", "windows", "amd64"))
    assert_not(should_test("// +build !windows,!plan9", "plan9", "386"))
    assert(should_test("// +build !windows\n// +build amd64", "linux", "amd64"))
    assert_not(should_test("// +build !windows\n// +build amd64", "windows", "amd64"))
    assert(should_test("// +build !windows !plan9", "windows", "amd64"))
    assert(should_test("//go:build go1.4", "linux", "amd64"))
}

// overlay_dir makes a minimal-overhead copy of srcRoot in which new files may be added.
function overlay_dir(mutable dst_root: string, mutable src_root: string) -> Error {
    dst_root = filepath::clean(dst_root)
    {
        let err = os::mkdir_all(dst_root, 0o777)
        if err != nil {
            return err
        }
    }
    let (_re_4_0, err) = filepath::abs(src_root)
    src_root = _re_4_0
    if err != nil {
        return err
    }
    return filepath::walk_dir(src_root, function(src_path: string, d: fs::DirEntry, mutable err: Error) -> Error {
        if err != nil or src_path == src_root {
            return err
        }
        let mutable suffix = strings::trim_prefix(src_path, src_root)
        while suffix.length() > 0 and suffix[0] == filepath::SEPARATOR {
            suffix = suffix[1..]
        }
        let dst_path = filepath::join(dst_root, suffix)
        let mutable info: fs::FileInfo = nil
        if d.type() & os::MODE_SYMLINK != 0 {
            (info, err) = os::stat(src_path)
        } else {
            (info, err) = d.info()
        }
        if err != nil {
            return err
        }
        let perm = info.mode() & os::MODE_PERM
        if info.is_dir() {
            return os::mkdir_all(dst_path, perm | 0o200)
        }
        {
            let err = os::symlink(src_path, dst_path)
            if err == nil {
                return nil
            }
        }
        let (mutable src, _re_5_1) = os::open(src_path)
        err = _re_5_1
        if err != nil {
            return err
        }
        defer src.close()
        let (mutable dst, _re_6_1) = os::open_file(dst_path, os::O_WRONLY | os::O_CREATE | os::O_EXCL, perm)
        err = _re_6_1
        if err != nil {
            return err
        }
        (_, err) = io::copy(dst, src)
        {
            let close_err = dst.close()
            if err == nil {
                err = close_err
            }
        }
        return err
    })
}

// List of files that the compiler cannot errorcheck with the new typechecker (types2).
let types2_failures = set_of("shift1.go", "fixedbugs/issue10700.go", "fixedbugs/issue18331.go", "fixedbugs/issue18419.go", "fixedbugs/issue20233.go", "fixedbugs/issue20245.go", "fixedbugs/issue31053.go")

let types2_failures32_bit = set_of("printbig.go", "fixedbugs/bug114.go", "fixedbugs/issue23305.go")

function set_of(keys: [string]...) -> {string: boolean} {
    let mutable m = ({string: boolean})::with_capacity(keys.length())
    for key in keys {
        m[key] = true
    }
    return m
}

// split_quoted splits the string s around each instance of one or more consecutive
// white space characters while taking into account quotes and escaping, and
// returns an array of substrings of s or an empty list if s contains only white space.
// Single quotes and double quotes are recognized to prevent splitting within the
// quoted region, and are removed from the resulting substrings. If a quote in s
// isn't closed err will be set and r will have the unclosed argument as the
// last element. The backslash is used for escaping.
// For example, the following string:
// a b:"c d" 'e''f'  "g\""
// Would be parsed as:
// []string{"a", "b:c d", "ef", `g"`}
// [copied from src/go/build/build.go]
function split_quoted(s: string) -> ([string], Error) {
    let mutable err: Error = nil
    let mutable args: [string] = nil
    let mutable arg = ([character])::with_length(s.length())
    let mutable escaped = false
    let mutable quoted = false
    let mutable quote = '\x00'
    let mutable i = 0
    for rune_val in s {
        when {
            escaped => {
                escaped = false
            }
            rune_val == '\\' => {
                escaped = true
                continue
            }
            quote != '\x00' => {
                if rune_val == quote {
                    quote = '\x00'
                    continue
                }
            }
            rune_val == '"' or rune_val == '\'' => {
                quoted = true
                quote = rune_val
                continue
            }
            unicode::is_space(rune_val) => {
                if quoted or i > 0 {
                    quoted = false
                    args = args.appending(arg[..<i] as string)
                    i = 0
                }
                continue
            }
        }
        arg[i] = rune_val
        i += 1
    }
    if quoted or i > 0 {
        args = args.appending(arg[..<i] as string)
    }
    if quote != 0 {
        err = errors::new("unclosed quote")
    } else if escaped {
        err = errors::new("unfinished escaping")
    }
    return (args, err)
}

// replace_prefix is like strings.ReplaceAll, but only replaces instances of old
// that are preceded by ' ', '\t', or appear at the beginning of a line.
// This does the same kind of filename string replacement as cmd/go.
// Pilfered from src/cmd/go/internal/work/shell.go .
function replace_prefix(mutable s: string, old: string, new: string) -> string {
    let n = strings::count(s, old)
    if n == 0 {
        return s
    }
    s = strings::replace_all(s, " " + old, " " + new)
    s = strings::replace_all(s, "\n" + old, "\n" + new)
    s = strings::replace_all(s, "\n\t" + old, "\n\t" + new)
    if strings::has_prefix(s, old) {
        s = new + s[old.length()..]
    }
    return s
}
