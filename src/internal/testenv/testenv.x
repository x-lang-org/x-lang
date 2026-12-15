// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package testenv provides information about what functionality
// is available in different testing environments run by the Go team.
//
// It is an internal package because these details are specific
// to the Go team's test setup (on build.golang.org) and not
// fundamental to tests in general.

// X 0.0.2 — src/internal/testenv/testenv.x
module testenv

import bytes
import errors
import flag
import fmt
import internal.cfg
import internal.goarch
import internal.platform
import os
import os.exec
import path.filepath
import runtime
import strconv
import strings
import sync
import testing

// Save the original environment during init for use in checks. A test
// binary may modify its environment before calling HasExec to change its
// behavior (such as mimicking a command-line tool), and that modified
// environment might cause environment checks to behave erratically.
let orig_env = os::environ()

// builder reports the name of the builder running this test. For example,
// "gotip-linux-amd64_avx512-test_only" or "go1.24-windows-arm64" on LUCI,
// or "linux-amd64" on our old infrastructure. Prefer using runtime.GOOS,
// runtime.GOARCH, race.Enabled, reading the OS version, checking CPU
// feature flags with internal/cpu, etc. over parsing builder names when
// possible. When matching builder names, prefer a fuzzy match instead
// of a strict comparison.
// If the test is not running on the build infrastructure,
// Builder returns the empty string.
export function builder() -> string {
    return os::getenv("GO_BUILDER_NAME")
}

// has_go_build reports whether the current system can build programs with “go build”
// and then run them with os.StartProcess or exec.Command.
export function has_go_build() -> boolean {
    if os::getenv("GO_GCFLAGS") != "" {
        return false
    }
    return try_go_build() == nil
}

let try_go_build = sync::once_value(function() -> Error {
    let (go_tool, mutable err) = go_tool_inner()
    if err != nil {
        return err
    }
    let mutable cmd = exec::command(go_tool, "tool", "-n", "compile")
    cmd.env = orig_env
    let (mutable out, _re_0_1) = cmd.output()
    err = _re_0_1
    if err != nil {
        return fmt::errorf("%v: %w", cmd, err)
    }
    out = bytes::trim_space(out)
    if out.length() == 0 {
        return fmt::errorf("%v: no tool reported", cmd)
    }
    {
        let (_, err) = exec::look_path(out as string)
        if err != nil {
            return err
        }
    }
    if platform::must_link_external(runtime::GOOS, runtime::GOARCH, false) {
        if os::getenv("CC") == "" {
            let mutable cmd = exec::command(go_tool, "env", "CC")
            cmd.env = orig_env
            let (mutable out, mutable err) = cmd.output()
            if err != nil {
                return fmt::errorf("%v: %w", cmd, err)
            }
            out = bytes::trim_space(out)
            if out.length() == 0 {
                return fmt::errorf("%v: no CC reported", cmd)
            }
            (_, err) = exec::look_path(out as string)
            return err
        }
    }
    return nil
})

// must_have_go_build checks that the current system can build programs with “go build”
// and then run them with os.StartProcess or exec.Command.
// If not, MustHaveGoBuild calls t.Skip with an explanation.
export function must_have_go_build(t: testing::TB) {
    if os::getenv("GO_GCFLAGS") != "" {
        t.helper()
        t.skipf("skipping test: 'go build' not compatible with setting $GO_GCFLAGS")
    }
    if not has_go_build() {
        t.helper()
        t.skipf("skipping test: 'go build' unavailable: %v", try_go_build())
    }
}

// has_go_run reports whether the current system can run programs with “go run”.
export function has_go_run() -> boolean {
    return has_go_build()
}

// must_have_go_run checks that the current system can run programs with “go run”.
// If not, MustHaveGoRun calls t.Skip with an explanation.
export function must_have_go_run(t: testing::TB) {
    if not has_go_run() {
        t.helper()
        t.skipf("skipping test: 'go run' not available on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
}

// has_parallelism reports whether the current system can execute multiple
// threads in parallel.
// There is a copy of this function in cmd/dist/test.go.
export function has_parallelism() -> boolean {
    when runtime::GOOS is {
        "js" | "wasip1" => {
            return false
        }
    }
    return true
}

// must_have_parallelism checks that the current system can execute multiple
// threads in parallel. If not, MustHaveParallelism calls t.Skip with an explanation.
export function must_have_parallelism(t: testing::TB) {
    if not has_parallelism() {
        t.helper()
        t.skipf("skipping test: no parallelism available on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
}

// go_tool_path reports the path to the Go tool.
// It is a convenience wrapper around GoTool.
// If the tool is unavailable GoToolPath calls t.Skip.
// If the tool should be available and isn't, GoToolPath calls t.Fatal.
export function go_tool_path(t: testing::TB) -> string {
    must_have_go_build(t)
    let (path, err) = go_tool()
    if err != nil {
        t.fatal(err)
    }
    for env_var in strings::fields(cfg::KNOWN_ENV) {
        os::getenv(env_var)
    }
    return path
}

let find_goroot = sync::once_values(function() -> (string, Error) {
    let mutable err: Error = nil
    {
        let path = runtime::goroot()
        if path != "" {
            return (path, nil)
        }
    }
    let (cwd, _re_1_1) = os::getwd()
    err = _re_1_1
    if err != nil {
        return ("", fmt::errorf("finding GOROOT: %w", err))
    }
    let mutable dir = cwd
    loop {
        let parent = filepath::dir(dir)
        if parent == dir {
            return ("", fmt::errorf("failed to locate GOROOT/src in any parent directory"))
        }
        {
            let base = filepath::base(dir)
            if base != "src" {
                dir = parent
                continue
            }
        }
        let (b, err) = os::read_file(filepath::join(dir, "x.mod"))
        if err != nil {
            if os::is_not_exist(err) {
                dir = parent
                continue
            }
            return ("", fmt::errorf("finding GOROOT: %w", err))
        }
        let mutable go_mod = b as string
        while go_mod != "" {
            let mutable line: string = ""
            (line, go_mod, _) = strings::cut(go_mod, "\n")
            let fields = strings::fields(line)
            if fields.length() >= 2 and fields[0] == "module" and fields[1] == "std" {
                return (parent, nil)
            }
        }
    }
})

// goroot reports the path to the directory containing the root of the Go
// project source tree. This is normally equivalent to runtime.GOROOT, but
// works even if the test binary was built with -trimpath and cannot exec
// 'go env GOROOT'.
// If GOROOT cannot be found, GOROOT skips t if t is non-nil,
// or panics otherwise.
export function goroot(t: testing::TB) -> string {
    let (path, err) = find_goroot()
    if err != nil {
        if t == nil {
            panic(err)
        }
        t.helper()
        t.skip(err)
    }
    return path
}

// go_tool reports the path to the Go tool.
export function go_tool() -> (string, Error) {
    if not has_go_build() {
        return ("", errors::new("platform cannot run go tool"))
    }
    return go_tool_inner()
}

let go_tool_inner = sync::once_values(function() -> (string, Error) {
    let (goroot, err) = find_goroot()
    if err == nil {
        let mutable exe_name = "x"
        if runtime::GOOS == "windows" {
            exe_name = "x.exe"
        }
        let cand = filepath::join(goroot, "bin", exe_name)
        let (_, st_err) = os::stat(cand)
        if st_err == nil {
            return (cand, nil)
        }
    }
    return exec::look_path("x")
})

// must_have_source checks that the entire source tree is available under GOROOT.
// If not, it calls t.Skip with an explanation.
// This is needed when reading files from GOROOT that are not in ./testdata.
export function must_have_source(t: testing::TB) {
    t.helper()
    when runtime::GOOS is {
        "ios" => {
            t.skip("skipping test: no source tree on " + runtime::GOOS)
        }
    }
    if builder() != "" {
        return
    }
    let (goroot, err) = find_goroot()
    if err != nil {
        t.skipf("skipping test: cannot locate GOROOT: %v", err)
    }
    {
        let (_, err) = os::stat(filepath::join(goroot, "src", "x.mod"))
        if err != nil {
            t.skipf("skipping test: GOROOT/src not available: %v", err)
        }
    }
}

// has_external_network reports whether the current system can use
// external (non-localhost) networks.
export function has_external_network() -> boolean {
    return not testing::short() and runtime::GOOS != "js" and runtime::GOOS != "wasip1"
}

// must_have_external_network checks that the current system can use
// external (non-localhost) networks.
// If not, MustHaveExternalNetwork calls t.Skip with an explanation.
export function must_have_external_network(t: testing::TB) {
    if runtime::GOOS == "js" or runtime::GOOS == "wasip1" {
        t.helper()
        t.skipf("skipping test: no external network on %s", runtime::GOOS)
    }
    if testing::short() {
        t.helper()
        t.skipf("skipping test: no external network in -short mode")
    }
}

// has_cgo reports whether the current system can use cgo.
export function has_cgo() -> boolean {
    return has_cgo_inner()
}

let has_cgo_inner = sync::once_value(function() -> boolean {
    let (go_tool, mutable err) = go_tool_inner()
    if err != nil {
        return false
    }
    let mutable cmd = exec::command(go_tool, "env", "CGO_ENABLED")
    cmd.env = orig_env
    let (out, _re_2_1) = cmd.output()
    err = _re_2_1
    if err != nil {
        panic(fmt::sprintf("%v: %v", cmd, out))
    }
    let (ok, _re_3_1) = strconv::parse_bool(bytes::trim_space(out) as string)
    err = _re_3_1
    if err != nil {
        panic(fmt::sprintf("%v: non-boolean output %q", cmd, out))
    }
    return ok
})

// must_have_cgo calls t.Skip if cgo is not available.
export function must_have_cgo(t: testing::TB) {
    if not has_cgo() {
        t.helper()
        t.skipf("skipping test: no cgo")
    }
}

// can_internal_link reports whether the current system can link programs with
// internal linking.
export function can_internal_link(with_cgo: boolean) -> boolean {
    return not platform::must_link_external(runtime::GOOS, runtime::GOARCH, with_cgo)
}

// SpecialBuildTypes are interesting build types that may affect linking.
export struct SpecialBuildTypes {
    export cgo: boolean,
    export asan: boolean,
    export msan: boolean,
    export race: boolean,
}

// no_special_build_types indicates a standard, no cgo go build.
export let mutable no_special_build_types: SpecialBuildTypes

// must_internal_link checks that the current system can link programs with internal
// linking.
// If not, MustInternalLink calls t.Skip with an explanation.
export function must_internal_link(t: testing::TB, with_val: SpecialBuildTypes) {
    if with_val.asan or with_val.msan or with_val.race {
        t.skipf("skipping test: internal linking with sanitizers is not supported")
    }
    if not can_internal_link(with_val.cgo) {
        t.helper()
        if with_val.cgo and can_internal_link(false) {
            t.skipf("skipping test: internal linking on %s/%s is not supported with cgo", runtime::GOOS, runtime::GOARCH)
        }
        t.skipf("skipping test: internal linking on %s/%s is not supported", runtime::GOOS, runtime::GOARCH)
    }
}

// must_internal_link_pie checks whether the current system can link PIE binary using
// internal linking.
// If not, MustInternalLinkPIE calls t.Skip with an explanation.
export function must_internal_link_pie(t: testing::TB) {
    if not platform::internal_link_pie_supported(runtime::GOOS, runtime::GOARCH) {
        t.helper()
        t.skipf("skipping test: internal linking for buildmode=pie on %s/%s is not supported", runtime::GOOS, runtime::GOARCH)
    }
}

// must_have_build_mode reports whether the current system can build programs in
// the given build mode.
// If not, MustHaveBuildMode calls t.Skip with an explanation.
export function must_have_build_mode(t: testing::TB, buildmode: string) {
    if not platform::build_mode_supported(runtime::COMPILER, buildmode, runtime::GOOS, runtime::GOARCH) {
        t.helper()
        t.skipf("skipping test: build mode %s on %s/%s is not supported by the %s compiler", buildmode, runtime::GOOS, runtime::GOARCH, runtime::COMPILER)
    }
}

// has_symlink reports whether the current system can use os.Symlink.
export function has_symlink() -> boolean {
    let (ok, _) = has_symlink_inner()
    return ok
}

// must_have_symlink reports whether the current system can use os.Symlink.
// If not, MustHaveSymlink calls t.Skip with an explanation.
export function must_have_symlink(t: testing::TB) {
    let (ok, reason) = has_symlink_inner()
    if not ok {
        t.helper()
        t.skipf("skipping test: cannot make symlinks on %s/%s: %s", runtime::GOOS, runtime::GOARCH, reason)
    }
}

// has_link reports whether the current system can use os.Link.
export function has_link() -> boolean {
    return runtime::GOOS != "plan9" and runtime::GOOS != "android"
}

// must_have_link reports whether the current system can use os.Link.
// If not, MustHaveLink calls t.Skip with an explanation.
export function must_have_link(t: testing::TB) {
    if not has_link() {
        t.helper()
        t.skipf("skipping test: hardlinks are not supported on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
}

let flaky = flag::bool_val("flaky", false, "run known-flaky tests too")

export function skip_flaky(t: testing::TB, issue: integer) {
    if not (*flaky) {
        t.helper()
        t.skipf("skipping known flaky test without the -flaky flag; see golang.org/issue/%d", issue)
    }
}

export function skip_flaky_net(t: testing::TB) {
    {
        let (v, _) = strconv::parse_bool(os::getenv("GO_BUILDER_FLAKY_NET"))
        if v {
            t.helper()
            t.skip("skipping test on builder known to have frequent network failures")
        }
    }
}

// cpu_is_slow reports whether the CPU running the test is suspected to be slow.
export function cpu_is_slow() -> boolean {
    when runtime::GOARCH is {
        "arm" | "mips" | "mipsle" | "mips64" | "mips64le" | "wasm" => {
            return true
        }
    }
    return false
}

// skip_if_short_and_slow skips t if -short is set and the CPU running the test is
// suspected to be slow.
// (This is useful for CPU-intensive tests that otherwise complete quickly.)
export function skip_if_short_and_slow(t: testing::TB) {
    if testing::short() and cpu_is_slow() {
        t.helper()
        t.skipf("skipping test in -short mode on %s", runtime::GOARCH)
    }
}

// skip_if_optimization_off skips t if optimization is disabled.
export function skip_if_optimization_off(t: testing::TB) {
    if optimization_off() {
        t.helper()
        t.skip("skipping test with optimization disabled")
    }
}

// write_importcfg writes an importcfg file used by the compiler or linker to
// dstPath containing entries for the file mappings in packageFiles, as well
// as for the packages transitively imported by the package(s) in pkgs.
// pkgs may include any package pattern that is valid to pass to 'go list',
// so it may also be a list of Go source files all in the same directory.
export function write_importcfg(t: testing::TB, dst_path: string, package_files: {string: string}, pkgs: [string]...) {
    t.helper()
    let mutable icfg = &bytes::Buffer {}
    icfg.write_string("# import config\n")
    for (k, v) in package_files {
        fmt::fprintf(icfg, "packagefile %s=%s\n", k, v)
    }
    if pkgs.length() > 0 {
        let mutable cmd = command(t, go_tool_path(t), "list", "-export", "-deps", "-f", "{{if ne .ImportPath \"command-line-arguments\"}}{{if .Export}}{{.ImportPath}}={{.Export}}{{end}}{{end}}")
        cmd.args = cmd.args.extend(pkgs)
        cmd.stderr = &strings::Builder {}
        let (out, err) = cmd.output()
        if err != nil {
            t.fatalf("%v: %v\n%s", cmd, err, cmd.stderr)
        }
        for line in strings::split_seq(out as string, "\n") {
            if line == "" {
                continue
            }
            let (import_path, export_item, ok) = strings::cut(line, "=")
            if not ok {
                t.fatalf("invalid line in output from %v:\n%s", cmd, line)
            }
            if package_files[import_path] == "" {
                fmt::fprintf(icfg, "packagefile %s=%s\n", import_path, export_item)
            }
        }
    }
    {
        let err = os::write_file(dst_path, icfg.bytes(), 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
}

// syscall_is_not_supported reports whether err may indicate that a system call is
// not supported by the current platform or execution environment.
export function syscall_is_not_supported(err: Error) -> boolean {
    return syscall_is_not_supported_inner(err)
}

// parallel_on64_bit calls t.Parallel() unless there is a case that cannot be parallel.
// This function should be used when it is necessary to avoid t.Parallel on
// 32-bit machines, typically because the test uses lots of memory.
export function parallel_on64_bit(mutable t: &testing::T) {
    if goarch::PTR_SIZE == 4 {
        return
    }
    t.parallel()
}

// cpu_profiling_broken returns true if CPU profiling has known issues on this
// platform.
export function cpu_profiling_broken() -> boolean {
    when runtime::GOOS is {
        "plan9" => {
            return true
        }
        "aix" => {
            return true
        }
        "ios" | "dragonfly" | "netbsd" | "illumos" | "solaris" => {
            return true
        }
        "openbsd" => {
            if runtime::GOARCH == "arm" or runtime::GOARCH == "arm64" {
                return true
            }
        }
    }
    return false
}

// set_godebug appends v to the GODEBUG environment variable for the
// duration of the test.
export function set_godebug(t: testing::TB, v: string) {
    t.helper()
    t.setenv("GODEBUG", os::getenv("GODEBUG") + "," + v)
}
