// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/dist/test.x
module main

import bytes
import encoding.json
import flag
import fmt
import io
import io.fs
import log
import os
import os.exec
import path.filepath
import reflect
import regexp
import runtime
import slices
import strconv
import strings
import time
import unsafe as _

function cmdtest() {
    gogcflags = os::getenv("GO_GCFLAGS")
    set_no_opt()
    let mutable t = Tester {}
    t.asmflags = os::getenv("GO_TEST_ASMFLAGS")
    let mutable no_rebuild: boolean = false
    flag::bool_var(&t.list_mode, "list", false, "list available tests")
    flag::bool_var(&t.rebuild, "rebuild", false, "rebuild everything first")
    flag::bool_var(&no_rebuild, "no-rebuild", false, "overrides -rebuild (historical dreg)")
    flag::bool_var(&t.keep_going, "k", false, "keep going even when error occurred")
    flag::bool_var(&t.race, "race", false, "run in race builder mode (different set of tests)")
    flag::bool_var(&t.compile_only, "compile-only", false, "compile tests, but don't run them")
    flag::string_var(&t.banner, "banner", "##### ", "banner prefix; blank means no section banners")
    flag::string_var(&t.run_rx_str, "run", "", "run only those tests matching the regular expression; empty means to run all. " + "Special exception: if the string begins with '!', the match is inverted.")
    flag::bool_var(&t.msan, "msan", false, "run in memory sanitizer builder mode")
    flag::bool_var(&t.asan, "asan", false, "run in address sanitizer builder mode")
    flag::bool_var(&t.json, "json", false, "report test results in JSON")
    xflagparse(-1)
    if no_rebuild {
        t.rebuild = false
    }
    t.run()
}

// Tester executes cmdtest.
struct Tester {
    race: boolean,
    msan: boolean,
    asan: boolean,
    list_mode: boolean,
    rebuild: boolean,
    failed: boolean,
    keep_going: boolean,
    compile_only: boolean,
    short: boolean,
    cgo_enabled: boolean,
    asmflags: string,
    json: boolean,
    run_rx_str: string,
    run_rx: &regexp::Regexp,
    run_rx_want: boolean,
    run_names: [string],
    banner: string,
    last_heading: string,
    tests: [DistTest],
    test_names: {string: boolean},
    timeout_scale: integer,
    worklist: [&Work],
}

// Work tracks command execution for a test.
struct Work {
    dt: &DistTest,
    cmd: &exec::Cmd,
    flush: () -> unit,
    start: Channel<boolean>,
    out: bytes::Buffer,
    err: Error,
    end: Channel<struct {}>,
}

// Work.print_skip prints a skip message for all of work.
function (mutable w: &Work).print_skip(t: &Tester, msg: string) {
    if t.json {
        synthesize_skip_event(json::new_encoder(&w.out), w.dt.name, msg)
        return
    }
    fmt::fprintln(&w.out, msg)
}

// A distTest is a test run by dist test.
// Each test has a unique name and belongs to a group (heading)
struct DistTest {
    name: string,
    heading: string,
    fn: (&DistTest) -> Error,
}

function (mutable t: &Tester).run() {
    timelog("start", "dist test")
    os::setenv("PATH", fmt::sprintf("%s%c%s", goroot_bin, os::PATH_LIST_SEPARATOR, os::getenv("PATH")))
    t.short = true
    {
        let v = os::getenv("GO_TEST_SHORT")
        if v != "" {
            let (short, err) = strconv::parse_bool(v)
            if err != nil {
                fatalf("invalid GO_TEST_SHORT %q: %v", v, err)
            }
            t.short = short
        }
    }
    let mutable cmd = exec::command(goroot_bin_go, "env", "CGO_ENABLED")
    cmd.stderr = &bytes::Buffer {}
    let (slurp, mutable err) = cmd.output()
    if err != nil {
        fatalf("Error running %s: %v\n%s", cmd, err, cmd.stderr)
    }
    let parts = strings::split(slurp as string, "\n")
    {
        let nlines = parts.length() - 1
        if nlines < 1 {
            fatalf("Error running %s: output contains <1 lines\n%s", cmd, cmd.stderr)
        }
    }
    (t.cgo_enabled, _) = strconv::parse_bool(parts[0])
    if flag::n_arg() > 0 and t.run_rx_str != "" {
        fatalf("the -run regular expression flag is mutually exclusive with test name arguments")
    }
    t.run_names = flag::args()
    {
        let ok = is_env_set("GOTRACEBACK")
        if not ok {
            {
                let err = os::setenv("GOTRACEBACK", "system")
                if err != nil {
                    if t.keep_going {
                        log::printf("Failed to set GOTRACEBACK: %v", err)
                    } else {
                        fatalf("Failed to set GOTRACEBACK: %v", err)
                    }
                }
            }
        }
    }
    if t.rebuild {
        t.out("Building packages and commands.")
        go_install(toolenv(), goroot_bin_go, ([string]) { "-a" }.extend(toolchain)...)
    }
    if not t.list_mode {
        {
            let builder = os::getenv("GO_BUILDER_NAME")
            if builder == "" {
                go_install(toolenv(), goroot_bin_go, toolchain...)
                go_install(toolenv(), goroot_bin_go, toolchain...)
                go_install(toolenv(), goroot_bin_go, tools_to_install...)
            }
        }
    }
    t.timeout_scale = 1
    {
        let s = os::getenv("GO_TEST_TIMEOUT_SCALE")
        if s != "" {
            (t.timeout_scale, err) = strconv::atoi(s)
            if err != nil {
                fatalf("failed to parse $GO_TEST_TIMEOUT_SCALE = %q as integer: %v", s, err)
            }
        }
    }
    if t.run_rx_str != "" {
        if t.run_rx_str[0] == '!' {
            t.run_rx_want = false
            t.run_rx_str = t.run_rx_str[1..]
        } else {
            t.run_rx_want = true
        }
        t.run_rx = regexp::must_compile(t.run_rx_str)
    }
    t.register_tests()
    if t.list_mode {
        for tt in t.tests {
            fmt::println(tt.name)
        }
        return
    }
    for name in t.run_names {
        if not t.test_names[name] {
            fatalf("unknown test %q", name)
        }
    }
    if strings::has_prefix(os::getenv("GO_BUILDER_NAME"), "linux-") {
        if os::getuid() == 0 {
        } else {
            xatexit(t.make_goroot_unwritable())
        }
    }
    if not t.json {
        {
            let err = t.maybe_log_metadata()
            if err != nil {
                t.failed = true
                if t.keep_going {
                    log::printf("Failed logging metadata: %v", err)
                } else {
                    fatalf("Failed logging metadata: %v", err)
                }
            }
        }
    }
    let mutable any_included: boolean = false
    let mutable some_excluded: boolean = false
    for dt in t.tests {
        if not t.should_run_test(dt.name) {
            some_excluded = true
            continue
        }
        any_included = true
        let mutable dt = dt
        {
            let err = dt.fn(&dt)
            if err != nil {
                t.run_pending(&dt)
                t.failed = true
                if t.keep_going {
                    log::printf("Failed: %v", err)
                } else {
                    fatalf("Failed: %v", err)
                }
            }
        }
    }
    t.run_pending(nil)
    timelog("end", "dist test")
    if not t.json {
        if t.failed {
            fmt::println("\nFAILED")
        } else if not any_included {
            fmt::println()
            errprintf("go tool dist: warning: %q matched no tests; use the -list flag to list available tests\n", t.run_rx_str)
            fmt::println("NO TESTS TO RUN")
        } else if some_excluded {
            fmt::println("\nALL TESTS PASSED (some were excluded)")
        } else {
            fmt::println("\nALL TESTS PASSED")
        }
    }
    if t.failed {
        xexit(1)
    }
}

function (mutable t: &Tester).should_run_test(name: string) -> boolean {
    if t.run_rx != nil {
        return t.run_rx.match_string(name) == t.run_rx_want
    }
    if t.run_names.length() == 0 {
        return true
    }
    return slices::contains(t.run_names, name)
}

function (mutable t: &Tester).maybe_log_metadata() -> Error {
    if t.compile_only {
        return nil
    }
    t.out("Test execution environment.")
    return t.dir_cmd(filepath::join(goroot, "src/cmd/internal/metadata"), goroot_bin_go, ([string]) { "run", "main.go" }).run()
}

//x:linkname test_name cmd/dist.testName
// test_name returns the dist test name for a given package and variant.
function test_name(pkg: string, variant: string) -> string {
    let mutable name = pkg
    if variant != "" {
        name += ":" + variant
    }
    return name
}

// GoTest represents all options to a "go test" command. The final command will
// combine configuration from goTest and tester flags.
struct GoTest {
    timeout: time::Duration,
    short: boolean,
    tags: [string],
    race: boolean,
    bench: boolean,
    run_tests: string,
    cpu: string,
    skip: string,
    gcflags: string,
    ldflags: string,
    buildmode: string,
    env: [string],
    run_on_host: boolean,
    variant: string,
    omit_variant: boolean,
    pkgs: [string],
    pkg: string,
    test_flags: [string],
}

// GoTest.compile_only reports whether this test is only for compiling,
// indicated by runTests being set to '^$' and bench being false.
function (opts: &GoTest).compile_only() -> boolean {
    return opts.run_tests == "^$" and not opts.bench
}

// GoTest.bg_command returns a go test Cmd and a post-Run flush function. The result
// will write its output to stdout and stderr. If stdout==stderr, bgCommand
// ensures Writes are serialized. The caller should call flush() after Cmd exits.
function (mutable opts: &GoTest).bg_command(t: &Tester, mutable stdout: io::Writer, mutable stderr: io::Writer) -> (&exec::Cmd, () -> unit) {
    let mutable cmd: &exec::Cmd = nil
    let mutable flush: () -> unit = nil
    let (build, run, pkgs, test_flags, setup_cmd) = opts.build_args(t)
    let mutable args = ([string]) { "test" }.extend(build)
    if t.compile_only or opts.compile_only() {
        args = args.appending_all(["-c", "-o", os::DEV_NULL])
    } else {
        args = args.extend(run)
    }
    args = args.extend(pkgs)
    if not t.compile_only and not opts.compile_only() {
        args = args.extend(test_flags)
    }
    cmd = exec::command(goroot_bin_go, args...)
    setup_cmd(cmd)
    if t.json and opts.variant != "" and not opts.omit_variant {
        if stdout == stderr {
            stdout = &LockedWriter { w: stdout }
            stderr = stdout
        }
        let f = &TestJSONFilter { w: stdout, variant: opts.variant }
        cmd.stdout = f
        flush = f.flush
    } else {
        cmd.stdout = stdout
        flush = function() {
        }
    }
    cmd.stderr = stderr
    return (cmd, flush)
}

// GoTest.run runs a go test and returns an error if it does not succeed.
function (mutable opts: &GoTest).run(t: &Tester) -> Error {
    let (mutable cmd, flush) = opts.bg_command(t, os::stdout, os::stderr)
    let err = cmd.run()
    flush()
    return err
}

// GoTest.build_args is in internal helper for goTest that constructs the elements of
// the "go test" command line. build is the flags for building the test. run is
// the flags for running the test. pkgs is the list of packages to build and
// run. testFlags is the list of flags to pass to the test package.
// The caller must call setupCmd on the resulting exec.Cmd to set its directory
// and environment.
function (mutable opts: &GoTest).build_args(t: &Tester) -> ([string], [string], [string], [string], (&exec::Cmd) -> unit) {
    let mutable build: [string] = nil
    let mutable run: [string] = nil
    let mutable pkgs: [string] = nil
    let mutable test_flags: [string] = nil
    let mutable setup_cmd: (&exec::Cmd) -> unit = nil
    run = run.appending("-count=1")
    if opts.timeout != 0 {
        let d = opts.timeout * (t.timeout_scale as time::Duration)
        run = run.appending("-timeout=" + d.string())
    } else if t.timeout_scale != 1 {
        const GO_TEST_DEFAULT_TIMEOUT = 10 * time::MINUTE
        run = run.appending("-timeout=" + (GO_TEST_DEFAULT_TIMEOUT * (t.timeout_scale as time::Duration)).string())
    }
    if opts.short or t.short {
        run = run.appending("-short")
    }
    let mutable tags: [string] = nil
    if no_opt {
        tags = tags.appending("noopt")
    }
    tags = tags.extend(opts.tags)
    if tags.length() > 0 {
        build = build.appending("-tags=" + strings::join(tags, ","))
    }
    if t.race or opts.race {
        build = build.appending("-race")
    }
    if t.msan {
        build = build.appending("-msan")
    }
    if t.asan {
        build = build.appending("-asan")
    }
    if opts.bench {
        run = run.appending("-run=^$")
        run = run.appending_all(["-bench=.*", "-benchtime=.1s"])
    } else if opts.run_tests != "" {
        run = run.appending("-run=" + opts.run_tests)
    }
    if opts.cpu != "" {
        run = run.appending("-cpu=" + opts.cpu)
    }
    if opts.skip != "" {
        run = run.appending("-skip=" + opts.skip)
    }
    if t.json {
        run = run.appending("-json")
    }
    if opts.gcflags != "" {
        build = build.appending("-gcflags=all=" + opts.gcflags)
    }
    if opts.ldflags != "" {
        build = build.appending("-ldflags=" + opts.ldflags)
    }
    if t.asmflags != "" {
        build = build.appending("-asmflags=" + t.asmflags)
    }
    if opts.buildmode != "" {
        build = build.appending("-buildmode=" + opts.buildmode)
    }
    pkgs = opts.packages()
    let run_on_host = opts.run_on_host and (goarch != gohostarch or goos != gohostos)
    let need_test_flags = opts.test_flags.length() > 0 or run_on_host
    if need_test_flags {
        test_flags = ([string]) { "-args" }.extend(opts.test_flags)
    }
    if run_on_host {
        test_flags = test_flags.appending("-target=" + goos + "/" + goarch)
    }
    setup_cmd = function(cmd: &exec::Cmd) {
        set_dir(cmd, filepath::join(goroot, "src"))
        if opts.env.length() != 0 {
            for kv in opts.env {
                {
                    let i = strings::index(kv, "=")
                    if i < 0 {
                        unset_env(cmd, kv[..<kv.length() - 1])
                    } else {
                        set_env(cmd, kv[..<i], kv[i + 1..])
                    }
                }
            }
        }
        if run_on_host {
            set_env(cmd, "GOARCH", gohostarch)
            set_env(cmd, "GOOS", gohostos)
        }
    }
    return (build, run, pkgs, test_flags, setup_cmd)
}

// GoTest.packages returns the full list of packages to be run by this goTest. This
// will always include at least one package.
function (opts: &GoTest).packages() -> [string] {
    let mutable pkgs = opts.pkgs
    if opts.pkg != "" {
        pkgs = pkgs[..<pkgs.length()].clip().appending(opts.pkg)
    }
    if pkgs.length() == 0 {
        panic("no packages")
    }
    return pkgs
}

// GoTest.print_skip prints a skip message for all of goTest.
function (mutable opts: &GoTest).print_skip(t: &Tester, msg: string) {
    if t.json {
        let enc = json::new_encoder(os::stdout)
        for pkg in opts.packages() {
            synthesize_skip_event(enc, pkg, msg)
        }
        return
    }
    fmt::println(msg)
}

//x:linkname ran_go_test cmd/dist.ranGoTest
let mutable ran_go_test: boolean

//x:linkname std_matches cmd/dist.stdMatches
let mutable std_matches: [string]

//x:linkname ran_go_bench cmd/dist.ranGoBench
let mutable ran_go_bench: boolean

//x:linkname bench_matches cmd/dist.benchMatches
let mutable bench_matches: [string]

function (mutable t: &Tester).register_std_test(pkg: string) {
    const STD_TEST_HEADING = "Testing packages."
    let gcflags = gogcflags
    let name = test_name(pkg, "")
    if t.run_rx == nil or t.run_rx.match_string(name) == t.run_rx_want {
        std_matches = std_matches.appending(pkg)
    }
    t.add_test(name, STD_TEST_HEADING, function(dt: &DistTest) -> Error {
        if ran_go_test {
            return nil
        }
        t.run_pending(dt)
        timelog("start", dt.name)
        defer timelog("end", dt.name)
        ran_go_test = true
        let mutable timeout_sec = 180 * time::SECOND
        for pkg in std_matches {
            when pkg is {
                "cmd/go" => {
                    timeout_sec *= 3
                }
                "cmd/cgo/internal/testshared" => {
                    timeout_sec = 0
                }
                "internal/godebugs" => {
                    timeout_sec = 0
                }
            }
        }
        return (&GoTest { timeout: timeout_sec, gcflags: gcflags, pkgs: std_matches }).run(t)
    })
}

function (mutable t: &Tester).register_race_bench_test(pkg: string) {
    const RACE_BENCH_HEADING = "Running benchmarks briefly."
    let name = test_name(pkg, "racebench")
    if t.run_rx == nil or t.run_rx.match_string(name) == t.run_rx_want {
        bench_matches = bench_matches.appending(pkg)
    }
    t.add_test(name, RACE_BENCH_HEADING, function(dt: &DistTest) -> Error {
        if ran_go_bench {
            return nil
        }
        t.run_pending(dt)
        timelog("start", dt.name)
        defer timelog("end", dt.name)
        ran_go_bench = true
        return (&GoTest {
            variant: "racebench",
            omit_variant: false,
            timeout: 1200 * time::SECOND,
            race: true,
            bench: true,
            cpu: "4",
            pkgs: bench_matches,
        }).run(t)
    })
}

function (mutable t: &Tester).register_tests() {
    let register_std_test_specially: {string: boolean} = { "cmd/internal/testdir": true }
    if t.run_names.length() > 0 {
        for name in t.run_names {
            if not strings::contains(name, ":") {
                t.register_std_test(name)
            } else if strings::has_suffix(name, ":racebench") {
                t.register_race_bench_test(strings::trim_suffix(name, ":racebench"))
            }
        }
    } else {
        let mutable cmd = exec::command(goroot_bin_go, "list")
        if t.race {
            cmd.args = cmd.args.appending("-tags=race")
        }
        cmd.args = cmd.args.appending_all(["std", "cmd"])
        cmd.stderr = &bytes::Buffer {}
        let (all, err) = cmd.output()
        if err != nil {
            fatalf("Error running go list std cmd: %v:\n%s", err, cmd.stderr)
        }
        let pkgs = strings::fields(all as string)
        for pkg in pkgs {
            if register_std_test_specially[pkg] {
                continue
            }
            if t.short and (strings::has_prefix(pkg, "vendor/") or strings::has_prefix(pkg, "cmd/vendor/")) {
                continue
            }
            t.register_std_test(pkg)
        }
        if t.race and not t.short {
            for pkg in pkgs {
                if t.package_has_benchmarks(pkg) {
                    t.register_race_bench_test(pkg)
                }
            }
        }
    }
    if t.race {
        return
    }
    if not t.compile_only {
        t.register_test("os/user with tag osusergo", &GoTest { variant: "osusergo", timeout: 300 * time::SECOND, tags: ["osusergo"], pkg: "os/user" })
    }
    t.register_test("net/http with tag nethttpomithttp2", &GoTest { variant: "nethttpomithttp2", tags: ["nethttpomithttp2"], pkg: "net/http" })
    t.register_test("crypto with tag purego (build and vet only)", &GoTest { variant: "purego", tags: ["purego"], pkg: "crypto/...", run_tests: "^$" })
    if t.fips140_supported() {
        t.register_test("GOFIPS140=latest go test crypto/...", &GoTest { variant: "gofips140", env: ["GOFIPS140=latest"], pkg: "crypto/..." })
        for version in fips140_versions() {
            let mutable suffix = " # (build and vet only)"
            let mutable run = "^$"
            if not t.short {
                suffix = ""
                run = ""
            }
            t.register_test("GOFIPS140=" + version + " go test crypto/..." + suffix, &GoTest {
                variant: "gofips140-" + version,
                pkg: "crypto/...",
                run_tests: run,
                env: ["GOFIPS140=" + version, "GOMODCACHE=" + filepath::join(workdir, "fips-" + version)],
            })
        }
    }
    if not strings::contains(goexperiment, "nojsonv2") {
        t.register_test("GOEXPERIMENT=nojsonv2 go test encoding/json/...", &GoTest { variant: "nojsonv2", env: ["GOEXPERIMENT=" + goexperiments("nojsonv2")], pkg: "encoding/json/..." })
    }
    if not strings::contains(goexperiment, "runtimesecret") {
        t.register_test("GOEXPERIMENT=runtimesecret go test runtime/secret/...", &GoTest { variant: "runtimesecret", env: ["GOEXPERIMENT=" + goexperiments("runtimesecret")], pkg: "runtime/secret/..." })
    }
    if not strings::contains(goexperiment, "simd") {
        t.register_test("GOEXPERIMENT=simd go test simd", &GoTest { variant: "simd", env: ["GOEXPERIMENT=" + goexperiments("simd")], pkg: "simd" })
        let archsimd_supported = goarch == "amd64" or goarch == "arm64" or goarch == "wasm"
        if archsimd_supported {
            t.register_test("GOEXPERIMENT=simd go test simd/archsimd/...", &GoTest { variant: "simd", env: ["GOEXPERIMENT=" + goexperiments("simd")], pkg: "simd/archsimd/..." })
        }
    }
    if goos == "darwin" and goarch == "amd64" and t.cgo_enabled {
        t.register_test("GOOS=ios on darwin/amd64", &GoTest {
            variant: "amd64ios",
            timeout: 300 * time::SECOND,
            run_tests: "SystemRoots",
            env: ["GOOS=ios", "CGO_ENABLED=1"],
            pkg: "crypto/x509",
        })
    }
    if not t.compile_only and not t.short {
        t.register_test("GODEBUG=gcstoptheworld=2 archive/zip", &GoTest {
            variant: "gcstoptheworld2",
            timeout: 300 * time::SECOND,
            short: true,
            env: ["GODEBUG=gcstoptheworld=2"],
            pkg: "archive/zip",
        })
        t.register_test("GODEBUG=gccheckmark=1 runtime", &GoTest {
            variant: "gccheckmark",
            timeout: 300 * time::SECOND,
            short: true,
            env: ["GODEBUG=gccheckmark=1"],
            pkg: "runtime",
        })
    }
    if goos == "linux" and goarch == "amd64" and not (gogcflags == "-spectre=all" and t.asmflags == "all=-spectre=all") {
        let mutable pkgs = ["internal/runtime/...", "reflect", "crypto/..."]
        if not t.short {
            pkgs = pkgs.appending("runtime")
        }
        t.register_test("spectre", &GoTest {
            variant: "spectre",
            short: true,
            env: ["GOFLAGS=-gcflags=all=-spectre=all -asmflags=all=-spectre=all"],
            pkgs: pkgs,
        })
    }
    if not t.compile_only and not t.short {
        let hooks = ["mayMoreStackPreempt", "mayMoreStackMove"]
        let hook_pkgs = ["runtime/...", "reflect", "sync"]
        let unhook_pkgs = ["runtime/testdata/..."]
        for hook in hooks {
            let mutable go_flags_list = ([string])::with_length(0)
            for flag in (([string]) { "-gcflags", "-asmflags" }) {
                for hook_pkg in hook_pkgs {
                    go_flags_list = go_flags_list.appending(flag + "=" + hook_pkg + "=-d=maymorestack=runtime." + hook)
                }
                for unhook_pkg in unhook_pkgs {
                    go_flags_list = go_flags_list.appending(flag + "=" + unhook_pkg + "=")
                }
            }
            let go_flags = strings::join(go_flags_list, " ")
            t.register_test("maymorestack=" + hook, &GoTest {
                variant: hook,
                timeout: 600 * time::SECOND,
                short: true,
                env: ["GOFLAGS=" + go_flags],
                pkgs: ["runtime", "reflect", "sync"],
            })
        }
    }
    for pkg in cgo_packages {
        if not t.internal_link() {
            break
        }
        if goarch == "arm" {
            break
        }
        let mutable run = "^Test[^CS]"
        if pkg == "net" {
            run = "TestTCPStress"
        }
        t.register_test("Testing without libgcc.", &GoTest { variant: "nolibgcc", ldflags: "-linkmode=internal -libgcc=none", run_tests: run, pkg: pkg })
    }
    let builder_name = os::getenv("GO_BUILDER_NAME")
    let disable_pie = strings::has_suffix(builder_name, "-alpine")
    if t.internal_link_pie() and not disable_pie {
        t.register_test("internal linking, -buildmode=pie", &GoTest {
            variant: "pie_internal",
            timeout: 60 * time::SECOND,
            buildmode: "pie",
            ldflags: "-linkmode=internal",
            env: ["CGO_ENABLED=0"],
            pkg: "reflect",
        })
        t.register_test("internal linking, -buildmode=pie", &GoTest {
            variant: "pie_internal",
            timeout: 60 * time::SECOND,
            buildmode: "pie",
            ldflags: "-linkmode=internal",
            env: ["CGO_ENABLED=0"],
            pkg: "crypto/internal/fips140test",
            run_tests: "TestFIPSCheck",
        })
        if t.cgo_enabled and t.internal_link() and not disable_pie {
            t.register_test("internal linking, -buildmode=pie", &GoTest {
                variant: "pie_internal",
                timeout: 60 * time::SECOND,
                buildmode: "pie",
                ldflags: "-linkmode=internal",
                pkg: "os/user",
            })
        }
    }
    if t.ext_link() and not t.compile_only {
        if goos != "android" {
            t.register_test("external linking, -buildmode=exe", &GoTest {
                variant: "exe_external",
                timeout: 60 * time::SECOND,
                buildmode: "exe",
                ldflags: "-linkmode=external",
                env: ["CGO_ENABLED=1"],
                pkg: "crypto/internal/fips140test",
                run_tests: "TestFIPSCheck",
            })
        }
        if t.external_link_pie() and not disable_pie {
            t.register_test("external linking, -buildmode=pie", &GoTest {
                variant: "pie_external",
                timeout: 60 * time::SECOND,
                buildmode: "pie",
                ldflags: "-linkmode=external",
                env: ["CGO_ENABLED=1"],
                pkg: "crypto/internal/fips140test",
                run_tests: "TestFIPSCheck",
            })
        }
    }
    if t.has_parallelism() {
        t.register_test("sync -cpu=10", &GoTest { variant: "cpu10", timeout: 120 * time::SECOND, cpu: "10", pkg: "sync" })
    }
    const CGO_HEADING = "Testing cgo"
    if t.cgo_enabled {
        t.register_cgo_tests(CGO_HEADING)
    }
    if goos == "wasip1" {
        t.register_test("wasip1 host tests", &GoTest { variant: "host", pkg: "internal/runtime/wasitest", timeout: 1 * time::MINUTE, run_on_host: true })
    }
    if goos == "darwin" or ((goos == "linux" or goos == "windows") and (goarch == "amd64" and not strings::contains(goexperiment, "simd"))) {
        t.register_test("API release note check", &GoTest { variant: "check", pkg: "cmd/relnote", test_flags: ["-check"] })
        t.register_test("API check", &GoTest { variant: "check", pkg: "cmd/api", timeout: 5 * time::MINUTE, test_flags: ["-check"] })
    }
    if not t.compile_only and t.has_parallelism() {
        {
            let mutable i = 1
            while i <= 4 {
                t.register_test(fmt::sprintf("GOMAXPROCS=2 runtime -cpu=%d -quick", i), &GoTest {
                    variant: "cpu" + strconv::itoa(i),
                    timeout: 300 * time::SECOND,
                    cpu: strconv::itoa(i),
                    gcflags: gogcflags,
                    short: true,
                    test_flags: ["-quick"],
                    env: ["GOMAXPROCS=2"],
                    pkg: "runtime",
                })
                i *= 2
            }
        }
    }
    if t.race_detector_supported() and not t.msan and not t.asan {
        t.register_race_tests()
    }
    if goos != "android" and not t.i_os() {
        let mutable n_shards = 1
        if os::getenv("GO_BUILDER_NAME") != "" {
            n_shards = 10
        }
        {
            let (n, err) = strconv::atoi(os::getenv("GO_TEST_SHARDS"))
            if err == nil {
                n_shards = n
            }
        }
        {
            let mutable shard = 0
            while shard < n_shards {
                let id = fmt::sprintf("%d_%d", shard, n_shards)
                t.register_test("../test", &GoTest {
                    variant: id,
                    omit_variant: false,
                    pkg: "cmd/internal/testdir",
                    test_flags: [fmt::sprintf("-shard=%d", shard), fmt::sprintf("-shards=%d", n_shards)],
                    run_on_host: true,
                })
                shard += 1
            }
        }
    }
}

// Tester.add_test adds an arbitrary test callback to the test list.
// name must uniquely identify the test and heading must be non-empty.
function (mutable t: &Tester).add_test(name: string, heading: string, fn: (&DistTest) -> Error) {
    if t.test_names[name] {
        panic("duplicate registered test name " + name)
    }
    if heading == "" {
        panic("empty heading")
    }
    if not strings::contains(name, ":") and heading != "Testing packages." {
        panic("empty variant is reserved exclusively for registerStdTest")
    } else if strings::has_suffix(name, ":racebench") and heading != "Running benchmarks briefly." {
        panic("racebench variant is reserved exclusively for registerRaceBenchTest")
    }
    if t.test_names == nil {
        t.test_names = ({string: boolean})::new()
    }
    t.test_names[name] = true
    t.tests = t.tests.appending(DistTest { name: name, heading: heading, fn: fn })
}

interface RegisterTestOpt {
    private function is_register_test_opt()
}

// RtSkipFunc is a registerTest option that runs a skip check function before
// running the test.
struct RtSkipFunc {
    skip: (&DistTest) -> (string, boolean),
}

function (RtSkipFunc).is_register_test_opt() {
}

// Tester.register_test registers a test that runs the given goTest.
// Each Go package in goTest will have a corresponding test
// "<pkg>:<variant>", which must uniquely identify the test.
// heading and test.variant must be non-empty.
function (mutable t: &Tester).register_test(heading: string, mutable test: &GoTest, opts: [RegisterTestOpt]...) {
    let mutable skip_func: (&DistTest) -> (string, boolean) = nil
    for opt in opts {
        when opt is {
            RtSkipFunc as opt => {
                skip_func = opt.skip
            }
        }
    }
    let register1 = function(mutable test: &GoTest) {
        if test.variant == "" {
            panic("empty variant")
        }
        let name = test_name(test.pkg, test.variant)
        t.add_test(name, heading, function(dt: &DistTest) -> Error {
            if skip_func != nil {
                let (msg, skip) = skip_func(dt)
                if skip {
                    test.print_skip(t, msg)
                    return nil
                }
            }
            let mutable w = &Work { dt: dt }
            (w.cmd, w.flush) = test.bg_command(t, &w.out, &w.out)
            t.worklist = t.worklist.appending(w)
            return nil
        })
    }
    if test.pkg != "" and test.pkgs.length() == 0 {
        register1(test)
        return
    }
    for pkg in test.packages() {
        let mutable test1 = *test
        (test1.pkg, test1.pkgs) = (pkg, nil)
        register1(&test1)
    }
}

// Tester.dir_cmd constructs a Cmd intended to be run in the foreground.
// The command will be run in dir, and Stdout and Stderr will go to os.Stdout
// and os.Stderr.
function (t: &Tester).dir_cmd(dir: string, cmdline: [any]...) -> &exec::Cmd {
    let (bin, args) = flatten_cmdline(cmdline)
    let mutable cmd = exec::command(bin, args...)
    if filepath::is_abs(dir) {
        set_dir(cmd, dir)
    } else {
        set_dir(cmd, filepath::join(goroot, dir))
    }
    cmd.stdout = os::stdout
    cmd.stderr = os::stderr
    if vflag > 1 {
        errprintf("%#q\n", cmd)
    }
    return cmd
}

//x:linkname flatten_cmdline cmd/dist.flattenCmdline
// flatten_cmdline flattens a mixture of string and []string as single list
// and then interprets it as a command line: first element is binary, then args.
function flatten_cmdline(cmdline: [any]) -> (string, [string]) {
    let mutable bin: string = ""
    let mutable list: [string] = nil
    for x in cmdline {
        {
            let x = x
            when x is {
                string as x => {
                    list = list.appending(x)
                }
                [string] as x => {
                    list = list.extend(x)
                }
                _ => {
                    panic("invalid dirCmd argument type: " + reflect::type_of(x).string())
                }
            }
        }
    }
    bin = list[0]
    if not filepath::is_abs(bin) {
        panic("command is not absolute: " + bin)
    }
    return (bin, list[1..])
}

function (t: &Tester).i_os() -> boolean {
    return goos == "ios"
}

function (t: &Tester).out(v: string) {
    if t.json {
        return
    }
    if t.banner == "" {
        return
    }
    fmt::println("\n" + t.banner + v)
}

// Tester.ext_link reports whether the current goos/goarch supports
// external linking.
function (t: &Tester).ext_link() -> boolean {
    if not cgo_enabled[goos + "/" + goarch] {
        return false
    }
    if goarch == "ppc64" and goos != "aix" and goos != "linux" {
        return false
    }
    return true
}

function (t: &Tester).internal_link() -> boolean {
    if gohostos == "dragonfly" {
        return false
    }
    if goos == "android" {
        return false
    }
    if goos == "ios" {
        return false
    }
    if goarch == "mips64" or goarch == "mips64le" or goarch == "mips" or goarch == "mipsle" or goarch == "riscv64" {
        return false
    }
    if goos == "aix" {
        return false
    }
    if t.msan or t.asan {
        return false
    }
    return true
}

function (t: &Tester).internal_link_pie() -> boolean {
    if t.msan or t.asan {
        return false
    }
    when goos + "-" + goarch is {
        "darwin-amd64" | "darwin-arm64" | "linux-amd64" | "linux-arm64" | "linux-loong64" | "linux-ppc64" | "linux-ppc64le" | "linux-s390x" | "android-arm64" | "windows-amd64" | "windows-386" | "windows-arm64" => {
            return true
        }
    }
    return false
}

function (mutable t: &Tester).external_link_pie() -> boolean {
    return t.internal_link_pie() and t.ext_link()
}

// Tester.supported_buildmode reports whether the given build mode is supported.
function (t: &Tester).supported_buildmode(mode: string) -> boolean {
    when mode is {
        "c-archive" | "c-shared" | "shared" | "plugin" | "pie" => {
        }
        _ => {
            fatalf("internal error: unknown buildmode %s", mode)
            return false
        }
    }
    return build_mode_supported("gc", mode, goos, goarch)
}

function (mutable t: &Tester).register_cgo_tests(heading: string) {
    let cgo_test = function(variant: string, subdir: string, linkmode: string, buildmode: string, opts: [RegisterTestOpt]...) -> &GoTest {
        let mutable gt = &GoTest { variant: variant, pkg: "cmd/cgo/internal/" + subdir, buildmode: buildmode }
        let mutable ldflags: [string] = nil
        if linkmode != "auto" {
            ldflags = ldflags.appending("-linkmode=" + linkmode)
        }
        if linkmode == "internal" {
            gt.tags = gt.tags.appending("internal")
            if buildmode == "pie" {
                gt.tags = gt.tags.appending("internal_pie")
            }
        }
        if buildmode == "static" {
            gt.buildmode = ""
            when linkmode is {
                "external" => {
                    ldflags = ldflags.appending("-extldflags \"-static -pthread\"")
                }
                "auto" => {
                    gt.env = gt.env.appending("CGO_LDFLAGS=-static -pthread")
                }
                _ => {
                    panic("unknown linkmode with static build: " + linkmode)
                }
            }
            gt.tags = gt.tags.appending("static")
        }
        gt.ldflags = strings::join(ldflags, " ")
        t.register_test(heading, gt, opts...)
        return gt
    }
    let builder_name = os::getenv("GO_BUILDER_NAME")
    let disable_pie = strings::has_suffix(builder_name, "-alpine")
    if t.internal_link() {
        cgo_test("internal", "test", "internal", "")
    }
    let os = gohostos
    let p = gohostos + "/" + goarch
    when os is {
        "darwin" | "windows" => {
            if not t.ext_link() {
                break
            }
            cgo_test("external", "test", "external", "")
            let mutable gt = cgo_test("external-s", "test", "external", "")
            gt.ldflags += " -s"
            if t.supported_buildmode("pie") and not disable_pie {
                cgo_test("auto-pie", "test", "auto", "pie")
                if t.internal_link() and t.internal_link_pie() {
                    cgo_test("internal-pie", "test", "internal", "pie")
                }
            }
        }
        "aix" | "android" | "dragonfly" | "freebsd" | "linux" | "netbsd" | "openbsd" => {
            let mutable gt = cgo_test("external-g0", "test", "external", "")
            gt.env = gt.env.appending("CGO_CFLAGS=-g0 -fdiagnostics-color")
            cgo_test("external", "testtls", "external", "")
            when {
                os == "aix" => {
                }
                p == "freebsd/arm" => {
                }
                _ => {
                    let mutable static_check = RtSkipFunc {}
                    let cc_name = compiler_env_lookup("CC", defaultcc, goos, goarch)
                    let (cc, err) = exec::look_path(cc_name)
                    if err != nil {
                        static_check.skip = function(_: &DistTest) -> (string, boolean) {
                            return (fmt::sprintf("$CC (%q) not found, skip cgo static linking test.", cc_name), true)
                        }
                    } else {
                        let mutable cmd = t.dir_cmd("src/cmd/cgo/internal/test", cc, "-xc", "-o", "/dev/null", "-static", "-")
                        cmd.stdin = strings::new_reader("int main() {}")
                        (cmd.stdout, cmd.stderr) = (nil, nil)
                        {
                            let err = cmd.run()
                            if err != nil {
                                static_check.skip = function(_: &DistTest) -> (string, boolean) {
                                    return ("No support for static linking found (lacks libc.a?), skip cgo static linking test.", true)
                                }
                            }
                        }
                    }
                    if static_check.skip == nil and goos == "linux" and strings::contains(goexperiment, "boringcrypto") {
                        static_check.skip = function(_: &DistTest) -> (string, boolean) {
                            return ("skipping static linking check on Linux when using boringcrypto to avoid C linker warning about getaddrinfo", true)
                        }
                    }
                    if goos != "android" and p != "netbsd/arm" and not t.msan and not t.asan {
                        cgo_test("static", "testtls", "external", "static", static_check)
                    }
                    cgo_test("external", "testnocgo", "external", "", static_check)
                    if goos != "android" and not t.msan and not t.asan {
                        cgo_test("static", "testnocgo", "external", "static", static_check)
                        cgo_test("static", "test", "external", "static", static_check)
                        if goarch != "loong64" and not t.msan and not t.asan {
                            cgo_test("auto-static", "test", "auto", "static", static_check)
                        }
                    }
                    if t.supported_buildmode("pie") and not disable_pie {
                        cgo_test("auto-pie", "test", "auto", "pie")
                        if t.internal_link() and t.internal_link_pie() {
                            cgo_test("internal-pie", "test", "internal", "pie")
                        }
                        cgo_test("auto-pie", "testtls", "auto", "pie")
                        cgo_test("auto-pie", "testnocgo", "auto", "pie")
                    }
                }
            }
        }
    }
}

// Tester.run_pending runs pending test commands, in parallel, emitting headers as appropriate.
// When finished, it emits header for nextTest, which is going to run after the
// pending commands are done (and runPending returns).
// A test should call runPending if it wants to make sure that it is not
// running in parallel with earlier tests, or if it has some other reason
// for needing the earlier tests to be done.
function (mutable t: &Tester).run_pending(next_test: &DistTest) {
    let worklist = t.worklist
    t.worklist = nil
    for w in worklist {
        w.start = Channel<boolean>::new()
        w.end = Channel<struct {}>::new()
        if w.cmd.stdout == nil or w.cmd.stdout == os::stdout or w.cmd.stderr == nil or w.cmd.stderr == os::stderr {
            panic("work.cmd.Stdout/Stderr must be redirected")
        }
        concurrently { function(mutable w: &Work) {
            if not (w.start.receive()) {
                timelog("skip", w.dt.name)
                w.print_skip(t, "skipped due to earlier error")
            } else {
                timelog("start", w.dt.name)
                w.err = w.cmd.run()
                if w.flush != nil {
                    w.flush()
                }
                if w.err != nil {
                    if is_unsupported_vma_size(w) {
                        timelog("skip", w.dt.name)
                        w.out.reset()
                        w.print_skip(t, "skipped due to unsupported VMA")
                        w.err = nil
                    }
                }
            }
            timelog("end", w.dt.name)
            w.end.send(struct {})
        }(w) }
    }
    let mutable maxbg_1 = maxbg
    if runtime::num_cpu() > 4 and runtime::gomaxprocs(0) != 1 {
        for w in worklist {
            if strings::contains(w.dt.heading, "GOMAXPROCS=2 runtime") {
                maxbg_1 = runtime::num_cpu()
                break
            }
        }
    }
    let mutable started = 0
    let mutable ended = 0
    let mutable last: &DistTest = nil
    while ended < worklist.length() {
        while started < worklist.length() and started - ended < maxbg_1 {
            let w = worklist[started]
            started += 1
            w.start.send(not t.failed or t.keep_going)
        }
        let mutable w = worklist[ended]
        let dt = w.dt
        if t.last_heading != dt.heading {
            t.last_heading = dt.heading
            t.out(dt.heading)
        }
        if dt != last {
            last = w.dt
            if vflag > 0 {
                fmt::printf("# go tool dist test -run=^%s$\n", dt.name)
            }
        }
        if vflag > 1 {
            errprintf("%#q\n", w.cmd)
        }
        ended += 1
        w.end.receive()
        os::stdout.write(w.out.bytes())
        w.out = bytes::Buffer {}
        if w.err != nil {
            log::printf("Failed: %v", w.err)
            t.failed = true
        }
    }
    if t.failed and not t.keep_going {
        fatalf("FAILED")
    }
    {
        let dt = next_test
        if dt != nil {
            if t.last_heading != dt.heading {
                t.last_heading = dt.heading
                t.out(dt.heading)
            }
            if vflag > 0 {
                fmt::printf("# go tool dist test -run=^%s$\n", dt.name)
            }
        }
    }
}

// Tester.has_parallelism is a copy of the function
// internal/testenv.HasParallelism, which can't be used here
// because cmd/dist can not import internal packages during bootstrap.
function (t: &Tester).has_parallelism() -> boolean {
    when goos is {
        "js" | "wasip1" => {
            return false
        }
    }
    return true
}

function (t: &Tester).race_detector_supported() -> boolean {
    if gohostos != goos {
        return false
    }
    if not t.cgo_enabled {
        return false
    }
    if not race_detector_supported(goos, goarch) {
        return false
    }
    if is_alpine_linux() {
        return false
    }
    if goos == "netbsd" {
        return false
    }
    return true
}

//x:linkname is_alpine_linux cmd/dist.isAlpineLinux
function is_alpine_linux() -> boolean {
    if runtime::GOOS != "linux" {
        return false
    }
    let (fi, err) = os::lstat("/etc/alpine-release")
    return err == nil and fi.mode().is_regular()
}

function (mutable t: &Tester).register_race_tests() {
    let hdr = "Testing race detector"
    t.register_test(hdr, &GoTest { variant: "race", race: true, run_tests: "Output", pkg: "runtime/race" })
    t.register_test(hdr, &GoTest {
        variant: "race",
        race: true,
        run_tests: "TestParse|TestEcho|TestStdinCloseRace|TestClosedPipeRace|TestTypeRace|TestFdRace|TestFdReadRace|TestFileCloseRace",
        pkgs: ["flag", "net", "os", "os/exec", "encoding/gob"],
    })
    if t.cgo_enabled {
    }
    if t.ext_link() {
        t.register_test(hdr, &GoTest {
            variant: "race-external",
            race: true,
            ldflags: "-linkmode=external",
            run_tests: "TestParse|TestEcho|TestStdinCloseRace",
            pkgs: ["flag", "os/exec"],
        })
    }
}

//x:linkname cgo_packages cmd/dist.cgoPackages
// cgo_packages is the standard packages that use cgo.
let cgo_packages = ["net", "os/user"]

//x:linkname func_benchmark cmd/dist.funcBenchmark
let func_benchmark = "\nfunc Benchmark" as [byte]

// Tester.package_has_benchmarks reports whether pkg has benchmarks.
// On any error, it conservatively returns true.
// This exists just to eliminate work on the builders, since compiling
// a test in race mode just to discover it has no benchmarks costs a
// second or two per package, and this function returns false for
// about 100 packages.
function (t: &Tester).package_has_benchmarks(pkg: string) -> boolean {
    let pkg_dir = filepath::join(goroot, "src", pkg)
    let (mutable d, mutable err) = os::open(pkg_dir)
    if err != nil {
        return true
    }
    defer d.close()
    let (names, _re_0_1) = d.readdirnames(-1)
    err = _re_0_1
    if err != nil {
        return true
    }
    for name in names {
        if not strings::has_suffix(name, "_test.go") {
            continue
        }
        let (slurp, err) = os::read_file(filepath::join(pkg_dir, name))
        if err != nil {
            return true
        }
        if bytes::contains(slurp, func_benchmark) {
            return true
        }
    }
    return false
}

// Tester.make_goroot_unwritable makes all $GOROOT files & directories non-writable to
// check that no tests accidentally write to $GOROOT.
function (t: &Tester).make_goroot_unwritable() -> () -> unit {
    let mutable undo: () -> unit = nil
    let dir = os::getenv("GOROOT")
    if dir == "" {
        panic("GOROOT not set")
    }
    struct PathMode {
        path: string,
        mode: os::FileMode,
    }
    let mutable dirs: [PathMode] = nil
    undo = function() {
        for i in 0..<dirs.length() {
            os::chmod(dirs[i].path, dirs[i].mode)
        }
    }
    filepath::walk_dir(dir, function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
        {
            let suffix = strings::trim_prefix(path, dir + (filepath::SEPARATOR as string))
            if suffix != "" {
                if suffix == ".git" {
                    return filepath::skip_dir
                }
            }
        }
        if err != nil {
            return nil
        }
        let (info, _re_1_1) = d.info()
        err = _re_1_1
        if err != nil {
            return nil
        }
        let mode = info.mode()
        if mode & 0o222 != 0 and (mode.is_dir() or mode.is_regular()) {
            dirs = dirs.appending(PathMode { path: path, mode: mode })
        }
        return nil
    })
    {
        let mutable i = dirs.length() - 1
        while i >= 0 {
            let err = os::chmod(dirs[i].path, dirs[i].mode & ~(0o222 as os::FileMode))
            if err != nil {
                dirs = dirs[i..]
                undo()
                fatalf("failed to make GOROOT read-only: %v", err)
            }
            i -= 1
        }
    }
    return undo
}

//x:linkname race_detector_supported cmd/dist.raceDetectorSupported
// race_detector_supported is a copy of the function
// internal/platform.RaceDetectorSupported, which can't be used here
// because cmd/dist can not import internal packages during bootstrap.
// The race detector only supports 48-bit VMA on arm64. But we don't have
// a good solution to check VMA size (see https://go.dev/issue/29948).
// raceDetectorSupported will always return true for arm64. But race
// detector tests may abort on non 48-bit VMA configuration, the tests
// will be marked as "skipped" in this case.
function race_detector_supported(goos: string, goarch: string) -> boolean {
    when goos is {
        "linux" => {
            return goarch == "amd64" or goarch == "arm64" or goarch == "loong64" or goarch == "ppc64le" or goarch == "riscv64" or goarch == "s390x"
        }
        "darwin" => {
            return goarch == "amd64" or goarch == "arm64"
        }
        "freebsd" | "netbsd" | "windows" => {
            return goarch == "amd64"
        }
        _ => {
            return false
        }
    }
}

//x:linkname fips140_supported cmd/dist.fips140Supported
// fips140_supported is a copy of the function
// internal/platform.FIPS140Supported, which can't be used here
// because cmd/dist can not import internal packages during bootstrap.
function fips140_supported(goos: string, goarch: string) -> boolean {
    when {
        goarch == "wasm" | goos == "windows" and goarch == "386" | goos == "openbsd" | goos == "aix" => {
            return false
        }
    }
    return true
}

//x:linkname build_mode_supported cmd/dist.buildModeSupported
// build_mode_supported is a copy of the function
// internal/platform.BuildModeSupported, which can't be used here
// because cmd/dist can not import internal packages during bootstrap.
function build_mode_supported(compiler: string, buildmode: string, goos: string, goarch: string) -> boolean {
    if compiler == "gccgo" {
        return true
    }
    let platform = goos + "/" + goarch
    when buildmode is {
        "archive" => {
            return true
        }
        "c-archive" => {
            when goos is {
                "aix" | "darwin" | "ios" | "windows" => {
                    return true
                }
                "linux" => {
                    when goarch is {
                        "386" | "amd64" | "arm" | "armbe" | "arm64" | "arm64be" | "loong64" | "ppc64" | "ppc64le" | "riscv64" | "s390x" => {
                            return true
                        }
                        _ => {
                            return false
                        }
                    }
                }
                "freebsd" => {
                    return goarch == "amd64"
                }
            }
            return false
        }
        "c-shared" => {
            when platform is {
                "linux/amd64" | "linux/arm" | "linux/arm64" | "linux/loong64" | "linux/386" | "linux/ppc64" | "linux/ppc64le" | "linux/riscv64" | "linux/s390x" | "android/amd64" | "android/arm" | "android/arm64" | "android/386" | "freebsd/amd64" | "darwin/amd64" | "darwin/arm64" | "windows/amd64" | "windows/386" | "windows/arm64" | "wasip1/wasm" => {
                    return true
                }
            }
            return false
        }
        "default" => {
            return true
        }
        "exe" => {
            return true
        }
        "pie" => {
            when platform is {
                "linux/386" | "linux/amd64" | "linux/arm" | "linux/arm64" | "linux/loong64" | "linux/ppc64" | "linux/ppc64le" | "linux/riscv64" | "linux/s390x" | "android/amd64" | "android/arm" | "android/arm64" | "android/386" | "freebsd/amd64" | "darwin/amd64" | "darwin/arm64" | "ios/amd64" | "ios/arm64" | "aix/ppc64" | "openbsd/arm64" | "windows/386" | "windows/amd64" | "windows/arm64" => {
                    return true
                }
            }
            return false
        }
        "shared" => {
            when platform is {
                "linux/386" | "linux/amd64" | "linux/arm" | "linux/arm64" | "linux/ppc64" | "linux/ppc64le" | "linux/s390x" => {
                    return true
                }
            }
            return false
        }
        "plugin" => {
            when platform is {
                "linux/amd64" | "linux/arm" | "linux/arm64" | "linux/386" | "linux/loong64" | "linux/riscv64" | "linux/s390x" | "linux/ppc64" | "linux/ppc64le" | "android/amd64" | "android/386" | "darwin/amd64" | "darwin/arm64" | "freebsd/amd64" => {
                    return true
                }
            }
            return false
        }
        _ => {
            return false
        }
    }
}

//x:linkname is_unsupported_vma_size cmd/dist.isUnsupportedVMASize
// is_unsupported_vma_size reports whether the failure is caused by an unsupported
// VMA for the race detector (for example, running the race detector on an
// arm64 machine configured with 39-bit VMA).
function is_unsupported_vma_size(mutable w: &Work) -> boolean {
    let unsupported_vma = "unsupported VMA range" as [byte]
    return strings::contains(w.dt.name, ":race") and bytes::contains(w.out.bytes(), unsupported_vma)
}

//x:linkname is_env_set cmd/dist.isEnvSet
// is_env_set reports whether the environment variable evar is
// set in the environment.
function is_env_set(evar: string) -> boolean {
    let evar_eq = evar + "="
    for e in os::environ() {
        if strings::has_prefix(e, evar_eq) {
            return true
        }
    }
    return false
}

function (t: &Tester).fips140_supported() -> boolean {
    if not fips140_supported(goos, goarch) {
        return false
    }
    if strings::contains(goexperiment, "boringcrypto") {
        return false
    }
    if t.asan {
        return false
    }
    return true
}

//x:linkname fips140_versions cmd/dist.fips140Versions
// fips140_versions returns the list of versions available in lib/fips140.
function fips140_versions() -> [string] {
    let mutable versions: [string] = nil
    let (zips, mutable err) = filepath::glob(filepath::join(goroot, "lib/fips140/*.zip"))
    if err != nil {
        fatalf("%v", err)
    }
    for zip in zips {
        versions = versions.appending(strings::trim_suffix(filepath::base(zip), ".zip"))
    }
    let (txts, _re_2_1) = filepath::glob(filepath::join(goroot, "lib/fips140/*.txt"))
    err = _re_2_1
    if err != nil {
        fatalf("%v", err)
    }
    for txt in txts {
        versions = versions.appending(strings::trim_suffix(filepath::base(txt), ".txt"))
    }
    return versions
}

// goexperiments returns the GOEXPERIMENT value to use
// when running a test with the given experiments enabled.
// It preserves any existing GOEXPERIMENTs.
function goexperiments(exps: [string]...) -> string {
    if exps.length() == 0 {
        return goexperiment
    }
    let mutable existing = goexperiment
    if existing != "" {
        existing += ","
    }
    return existing + strings::join(exps, ",")
}
