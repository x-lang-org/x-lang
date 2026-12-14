// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/ld_test.go
module ld

import bytes
import debug.pe
import fmt
import internal.testenv
import os
import path.filepath
import runtime
import strings
import testing

export function test_undefined_reloc_errors(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_internal_link(t, testenv::no_special_build_types)
    t.parallel()
    let (out, err) = testenv::command(t, testenv::go_tool_path(t), "build", "./testdata/issue10978").combined_output()
    if err == nil {
        t.common.fatal("expected build to fail")
    }
    let mutable want_errors = {
        "function main is undeclared in the main package": 1,
        "main.defined1: relocation target main.undefined not defined": 1,
        "main.defined2: relocation target main.undefined not defined": 1,
    }
    let mutable unexpected_errors = ({string: integer})::new()
    for l in strings::split(out as string, "\n") {
        if strings::has_prefix(l, "#") or l == "" {
            continue
        }
        let mutable matched = ""
        for want in want_errors.keys() {
            if strings::contains(l, want) {
                matched = want
                break
            }
        }
        if matched != "" {
            want_errors[matched] -= 1
        } else {
            unexpected_errors[l] += 1
        }
    }
    for (want, n) in want_errors {
        when {
            n > 0 => {
                t.common.errorf("unmatched error: %s (x%d)", want, n)
            }
            n < 0 => {
                if runtime::GOOS == "android" and runtime::GOARCH == "arm64" {
                    testenv::skip_flaky(t, 58807)
                }
                t.common.errorf("extra errors: %s (x%d)", want, -n)
            }
        }
    }
    for (unexpected, n) in unexpected_errors {
        t.common.errorf("unexpected error: %s (x%d)", unexpected, n)
    }
}

const CARCHIVE_SRC_TEXT = "\npackage main\n\n//export GoFunc\nfunc GoFunc() {\n\tprintln(42)\n}\n\nfunc main() {\n}\n"

export function test_archive_build_invoke_with_exec(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    let pair = runtime::GOOS + "-" + runtime::GOARCH
    when pair is {
        "darwin-amd64" | "darwin-arm64" | "linux-amd64" | "freebsd-amd64" => {
        }
        _ => {
            t.common.skip("no need for test on " + pair)
        }
    }
    when runtime::GOOS is {
        "openbsd" | "windows" => {
            t.common.skip("c-archive unsupported")
        }
    }
    let dir = t.common.temp_dir()
    let srcfile = filepath::join(dir, "test.go")
    let arfile = filepath::join(dir, "test.a")
    {
        let err = os::write_file(srcfile, CARCHIVE_SRC_TEXT as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let ldf = fmt::sprintf("-ldflags=-v -tmpdir=%s", dir)
    let argv = ["build", "-buildmode=c-archive", "-o", arfile, ldf, srcfile]
    let (out, err) = testenv::command(t, testenv::go_tool_path(t), argv...).combined_output()
    if err != nil {
        t.common.fatalf("build failure: %s\n%s\n", err, out as string)
    }
    let mutable found = false
    const WANT = "invoking archiver with syscall.Exec"
    for l in strings::split(out as string, "\n") {
        if strings::has_prefix(l, WANT) {
            found = true
            break
        }
    }
    if not found {
        t.common.errorf("expected '%s' in -v output, got:\n%s\n", WANT, out as string)
    }
}

export function test_large_text_section_splitting(mutable t: &testing::T) {
    when runtime::GOARCH is {
        "ppc64" | "ppc64le" | "arm" => {
        }
        "arm64" => {
            if runtime::GOOS == "darwin" {
                break
            }
            {
                t.common.skipf("text section splitting is not done in %s/%s", runtime::GOOS, runtime::GOARCH)
            }
        }
        _ => {
            t.common.skipf("text section splitting is not done in %s/%s", runtime::GOOS, runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    t.parallel()
    let dir = t.common.temp_dir()
    let exe = filepath::join(dir, "go.exe")
    let (mutable out, mutable err) = testenv::command(t, testenv::go_tool_path(t), "build", "-o", exe, "-ldflags=-linkmode=external -debugtextsize=1048576", "cmd/go").combined_output()
    if err != nil {
        t.common.fatalf("build failure: %s\n%s\n", err, out as string)
    }
    (out, err) = testenv::command(t, testenv::go_tool_path(t), "tool", "nm", exe).combined_output()
    if err != nil {
        t.common.fatalf("nm failure: %s\n%s\n", err, out as string)
    }
    if not bytes::contains(out, "runtime.text.1" as [byte]) {
        t.common.errorf("runtime.text.1 not found, text section not split?")
    }
    (_, err) = testenv::command(t, exe, "version").combined_output()
    if err != nil {
        t.common.fatal(err)
    }
}

export function test_windows_buildmode_c_shared_aslr(mutable t: &testing::T) {
    let platform = fmt::sprintf("%s/%s", runtime::GOOS, runtime::GOARCH)
    when platform is {
        "windows/amd64" | "windows/386" => {
        }
        _ => {
            t.common.skip("skipping windows amd64/386 only test")
        }
    }
    testenv::must_have_cgo(t)
    t.run("aslr", function(t: &testing::T) {
        test_windows_buildmode_c_shared_aslr_inner(t, true)
    })
    t.run("no-aslr", function(t: &testing::T) {
        test_windows_buildmode_c_shared_aslr_inner(t, false)
    })
}

export function test_windows_buildmode_c_shared_trailing_dot_output(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.common.skip("skipping windows only test")
    }
    t.parallel()
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-shared")
    let dir = t.common.temp_dir()
    let srcfile = filepath::join(dir, "test.go")
    let objfile = filepath::join(dir, "mypackage.")
    let linktmp = filepath::join(dir, "linktmp")
    {
        let err = os::mkdir(linktmp, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(srcfile, "package main\nimport \"C\"\n\n//export Hello\nfunc Hello() {}\n\nfunc main() {}\n" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let argv = ["build", "-buildmode=c-shared", "-o", objfile, "-ldflags", "-tmpdir=" + linktmp, srcfile]
    let (out, mutable err) = testenv::command(t, testenv::go_tool_path(t), argv...).combined_output()
    if err != nil {
        t.common.fatalf("build failure: %s\n%s\n", err, out as string)
    }
    let mutable def: [byte] = nil
    (def, err) = os::read_file(filepath::join(linktmp, "export_file.def"))
    if err != nil {
        t.common.fatal(err)
    }
    {
        let want = "LIBRARY \"mypackage.\"\n" as [byte]
        if not bytes::has_prefix(def, want) {
            t.common.fatalf("export_file.def begins with %q, want %q", def, want)
        }
    }
}

function test_windows_buildmode_c_shared_aslr_inner(mutable t: &testing::T, use_aslr: boolean) {
    t.parallel()
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let srcfile = filepath::join(dir, "test.go")
    let objfile = filepath::join(dir, "test.dll")
    {
        let err = os::write_file(srcfile, "package main; func main() { print(\"hello\") }" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable argv = ["build", "-buildmode=c-shared"]
    if not use_aslr {
        argv = argv.appending_all(["-ldflags", "-aslr=false"])
    }
    argv = argv.appending_all(["-o", objfile, srcfile])
    let (out, mutable err) = testenv::command(t, testenv::go_tool_path(t), argv...).combined_output()
    if err != nil {
        t.common.fatalf("build failure: %s\n%s\n", err, out as string)
    }
    let mutable f: &pe::File = nil
    (f, err) = pe::open(objfile)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let mutable dc: uint16 = 0
    when f.optional_header is {
        &pe::OptionalHeader32 as oh => {
            dc = oh.dll_characteristics
        }
        &pe::OptionalHeader64 as oh => {
            dc = oh.dll_characteristics
            let has_heva = dc & pe::IMAGE_DLLCHARACTERISTICS_HIGH_ENTROPY_VA != 0
            if use_aslr and not has_heva {
                t.common.error("IMAGE_DLLCHARACTERISTICS_HIGH_ENTROPY_VA flag is not set")
            } else if not use_aslr and has_heva {
                t.common.error("IMAGE_DLLCHARACTERISTICS_HIGH_ENTROPY_VA flag should not be set")
            }
        }
        _ => {
            t.common.fatalf("unexpected optional header type of %T", f.optional_header)
        }
    }
    let has_aslr = dc & pe::IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE != 0
    if use_aslr and not has_aslr {
        t.common.error("IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE flag is not set")
    } else if not use_aslr and has_aslr {
        t.common.error("IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE flag should not be set")
    }
}

// test_mem_profile_check tests that cmd/link sets
// runtime.disableMemoryProfiling if the runtime.MemProfile
// symbol is unreachable after deadcode (and not dynlinking).
// The runtime then uses that to set the default value of
// runtime.MemProfileRate, which this test checks.
export function test_mem_profile_check(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tests: [struct { name: string, prog: string, want_out: string }] = [
        struct { name: string, prog: string, want_out: string } { name: "no_memprofile", prog: "\npackage main\nimport \"runtime\"\nfunc main() {\n\tprintln(runtime.MemProfileRate)\n}\n", want_out: "0" },
        struct { name: string, prog: string, want_out: string } { name: "with_memprofile", prog: "\npackage main\nimport \"runtime\"\nfunc main() {\n\truntime.MemProfile(nil, false)\n\tprintln(runtime.MemProfileRate)\n}\n", want_out: "524288" },
        struct { name: string, prog: string, want_out: string } { name: "with_memprofile_indirect", prog: "\npackage main\nimport \"runtime\"\nvar f = runtime.MemProfile\nfunc main() {\n\tif f == nil {\n\t\tpanic(\"no f\")\n\t}\n\tprintln(runtime.MemProfileRate)\n}\n", want_out: "524288" },
        struct { name: string, prog: string, want_out: string } { name: "with_memprofile_runtime_pprof", prog: "\npackage main\nimport \"runtime\"\nimport \"runtime/pprof\"\nfunc main() {\n\t_ = pprof.Profiles()\n\tprintln(runtime.MemProfileRate)\n}\n", want_out: "524288" },
        struct { name: string, prog: string, want_out: string } { name: "with_memprofile_runtime_pprof_writeheap", prog: "\npackage main\nimport \"io\"\nimport \"runtime\"\nimport \"runtime/pprof\"\nfunc main() {\n\t_ = pprof.WriteHeapProfile(io.Discard)\n\tprintln(runtime.MemProfileRate)\n}\n", want_out: "524288" },
        struct { name: string, prog: string, want_out: string } { name: "with_memprofile_runtime_pprof_lookupheap", prog: "\npackage main\nimport \"runtime\"\nimport \"runtime/pprof\"\nfunc main() {\n\t_ = pprof.Lookup(\"heap\")\n\tprintln(runtime.MemProfileRate)\n}\n", want_out: "524288" },
        struct { name: string, prog: string, want_out: string } { name: "with_memprofile_http_pprof", prog: "\npackage main\nimport \"runtime\"\nimport _ \"net/http/pprof\"\nfunc main() {\n\tprintln(runtime.MemProfileRate)\n}\n", want_out: "524288" }
    ]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            t.parallel()
            let temp_dir = t.common.temp_dir()
            let src = filepath::join(temp_dir, "x.go")
            {
                let err = os::write_file(src, tt.prog as [byte], 0o644)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "run", src)
            let (out, err) = cmd.combined_output()
            if err != nil {
                t.common.fatal(err)
            }
            let got = strings::trim_space(out as string)
            if got != tt.want_out {
                t.common.errorf("got %q; want %q", got, tt.want_out)
            }
        })
    }
}

export function test_riscv_trampolines(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmp_dir = t.common.temp_dir()
    let tmp_file = filepath::join(tmp_dir, "x.s")
    let mutable buf = &bytes::Buffer {}
    fmt::fprintf(buf, "TEXT a(SB),$0-0\n")
    {
        let mutable i = 0
        while i < 1 << 17 {
            fmt::fprintf(buf, "\tADD $0, X5, X0\n")
            i += 1
        }
    }
    fmt::fprintf(buf, "\tCALL b(SB)\n")
    fmt::fprintf(buf, "\tRET\n")
    fmt::fprintf(buf, "TEXT b(SB),$0-0\n")
    fmt::fprintf(buf, "\tRET\n")
    fmt::fprintf(buf, "TEXT c(SB),$0-0\n")
    fmt::fprintf(buf, "\tCALL b(SB)\n")
    fmt::fprintf(buf, "\tRET\n")
    fmt::fprintf(buf, "TEXT ·d(SB),0,$0-0\n")
    {
        let mutable i = 0
        while i < 1 << 17 {
            fmt::fprintf(buf, "\tADD $0, X5, X0\n")
            i += 1
        }
    }
    fmt::fprintf(buf, "\tCALL a(SB)\n")
    fmt::fprintf(buf, "\tCALL c(SB)\n")
    fmt::fprintf(buf, "\tRET\n")
    {
        let err = os::write_file(tmp_file, buf.bytes(), 0o644)
        if err != nil {
            t.common.fatalf("Failed to write assembly file: %v", err)
        }
    }
    {
        let err = os::write_file(filepath::join(tmp_dir, "go.mod"), "module riscvtramp" as [byte], 0o644)
        if err != nil {
            t.common.fatalf("Failed to write file: %v\n", err)
        }
    }
    let main = "package main\nfunc main() {\n\td()\n}\n\nfunc d()\n"
    {
        let err = os::write_file(filepath::join(tmp_dir, "x.go"), main as [byte], 0o644)
        if err != nil {
            t.common.fatalf("failed to write main: %v\n", err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-ldflags=-linkmode=internal")
    cmd.dir = tmp_dir
    cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
    let (mutable out, mutable err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("Build failed: %v, output: %s", err, out)
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "nm", filepath::join(tmp_dir, "riscvtramp"))
    cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("nm failure: %s\n%s\n", err, out as string)
    }
    if not bytes::contains(out, " T a-tramp0" as [byte]) {
        t.common.errorf("Trampoline a-tramp0 is missing")
    }
    if bytes::contains(out, " T b-tramp0" as [byte]) {
        t.common.errorf("Trampoline b-tramp0 exists unnecessarily")
    }
}

export function test_rounding(mutable t: &testing::T) {
    let test_cases: [struct { input: int64, quantum: int64, expected: int64 }] = [
        struct { input: int64, quantum: int64, expected: int64 } { input: 0x30000000, quantum: 0x2000, expected: 0x30000000 },
        struct { input: int64, quantum: int64, expected: int64 } { input: 0x30002000, quantum: 0x2000, expected: 0x30002000 },
        struct { input: int64, quantum: int64, expected: int64 } { input: 0x30001234, quantum: 0x2000, expected: 0x30002000 },
        struct { input: int64, quantum: int64, expected: int64 } { input: 0x30001000, quantum: 0x2000, expected: 0x30002000 },
        struct { input: int64, quantum: int64, expected: int64 } { input: 0x30001fff, quantum: 0x2000, expected: 0x30002000 }
    ]
    for tc in test_cases {
        let result = rnd(tc.input, tc.quantum)
        if result != tc.expected {
            t.common.errorf("Rnd(0x%x, 0x%x) = 0x%x, expected 0x%x", tc.input, tc.quantum, result, tc.expected)
        }
    }
}
