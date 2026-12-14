// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux || (freebsd && amd64)

// Translated from go1.27.5 src/cmd/cgo/internal/testsanitizers/asan_test.go
module sanitizers_test

import bytes
import crypto.fips140
import fmt
import internal.platform
import internal.testenv
import os.exec
import strings
import testing

export function test_asan(mutable t: &testing::T) {
    let mutable config = must_have_asan(t)
    t.parallel()
    must_run(t, config.go_cmd("build", "std"))
    let cases: [struct { src: string, memory_access_error: string, error_location: string, experiments: [string] }] = [struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan1_fail.go", memory_access_error: "heap-use-after-free", error_location: "asan1_fail.go:25" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan2_fail.go", memory_access_error: "heap-buffer-overflow", error_location: "asan2_fail.go:31" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan3_fail.go", memory_access_error: "use-after-poison", error_location: "asan3_fail.go:13" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan4_fail.go", memory_access_error: "use-after-poison", error_location: "asan4_fail.go:13" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan5_fail.go", memory_access_error: "use-after-poison", error_location: "asan5_fail.go:18" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan_useAfterReturn.go" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan_unsafe_fail1.go", memory_access_error: "use-after-poison", error_location: "asan_unsafe_fail1.go:25" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan_unsafe_fail2.go", memory_access_error: "use-after-poison", error_location: "asan_unsafe_fail2.go:25" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan_unsafe_fail3.go", memory_access_error: "use-after-poison", error_location: "asan_unsafe_fail3.go:18" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan_global1_fail.go", memory_access_error: "global-buffer-overflow", error_location: "asan_global1_fail.go:12" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan_global2_fail.go", memory_access_error: "global-buffer-overflow", error_location: "asan_global2_fail.go:19" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan_global3_fail.go", memory_access_error: "global-buffer-overflow", error_location: "asan_global3_fail.go:13" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan_global4_fail.go", memory_access_error: "global-buffer-overflow", error_location: "asan_global4_fail.go:21" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan_global5.go" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan_global_asm" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } { src: "asan_global_asm2_fail", memory_access_error: "global-buffer-overflow", error_location: "main.go:17" }, struct { src: string, memory_access_error: string, error_location: string, experiments: [string] } {
        src: "arena_fail.go",
        memory_access_error: "use-after-poison",
        error_location: "arena_fail.go:26",
        experiments: ["arenas"],
    }]
    for tc in cases {
        let name = strings::trim_suffix(tc.src, ".go")
        t.run(name, function(mutable t: &testing::T) {
            t.parallel()
            let mutable dir = new_temp_dir(t)
            defer dir.remove_all(t)
            let out_path = dir.join(name)
            must_run(t, config.go_cmd_with_experiments("build", ["-o", out_path, src_path(tc.src)], tc.experiments))
            let mutable cmd = hang_prone_cmd(out_path)
            if tc.memory_access_error != "" {
                let (outb, err) = cmd.combined_output()
                let out = outb as string
                if err != nil and strings::contains(out, tc.memory_access_error) {
                    // This string is output if the
                    // sanitizer library needs a
                    // symbolizer program and can't find it.
                    const NO_SYMBOLIZER = "external symbolizer"
                    if tc.error_location != "" and not strings::contains(out, tc.error_location) and not strings::contains(out, NO_SYMBOLIZER) and compiler_supports_location() {
                        t.common.errorf("%#q exited without expected location of the error\n%s; got failure\n%s", cmd, tc.error_location, out)
                    }
                    return
                }
                t.common.fatalf("%#q exited without expected memory access error\n%s; got failure\n%s", cmd, tc.memory_access_error, out)
            }
            must_run(t, cmd)
        })
    }
}

export function test_asan_linker_x(mutable t: &testing::T) {
    let mutable config = must_have_asan(t)
    t.parallel()
    let mutable dir = new_temp_dir(t)
    defer dir.remove_all(t)
    let mutable ldflags: string = ""
    {
        let mutable i = 1
        while i <= 10 {
            ldflags += fmt::sprintf("-X=main.S%d=%d -X=cmd/cgo/internal/testsanitizers/testdata/asan_linkerx/p.S%d=%d ", i, i, i, i)
            i += 1
        }
    }
    let out_path = dir.join("main.exe")
    let mutable cmd = config.go_cmd("build", "-ldflags=" + ldflags, "-o", out_path)
    cmd.dir = src_path("asan_linkerx")
    must_run(t, cmd)
    must_run(t, hang_prone_cmd(out_path))
}

// Issue 66966.
export function test_asan_fuzz(mutable t: &testing::T) {
    let mutable config = must_have_asan(t)
    t.parallel()
    let mutable dir = new_temp_dir(t)
    defer dir.remove_all(t)
    let exe = dir.join("asan_fuzz_test.exe")
    let mutable cmd = config.go_cmd("test", "-c", "-o", exe, src_path("asan_fuzz_test.go"))
    t.common.logf("%v", cmd)
    let (mutable out, mutable err) = cmd.combined_output()
    t.common.logf("%s", out)
    if err != nil {
        t.common.fatal(err)
    }
    cmd = exec::command(exe, "-test.fuzz=Fuzz", "-test.fuzzcachedir=" + dir.base())
    cmd.dir = dir.base()
    t.common.logf("%v", cmd)
    (out, err) = cmd.combined_output()
    t.common.logf("%s", out)
    if err == nil {
        t.common.error("expected fuzzing failure")
    }
    if bytes::contains(out, "AddressSanitizer" as [byte]) {
        t.common.error("output contains \"AddressSanitizer\", but should not")
    }
    if not bytes::contains(out, "FUZZ FAILED" as [byte]) {
        t.common.error("fuzz test did not fail with a \"FUZZ FAILED\" sentinel error")
    }
}

function must_have_asan(mutable t: &testing::T) -> &Config {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    let (goos, mutable err) = go_env("GOOS")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable goarch: string = ""
    (goarch, err) = go_env("GOARCH")
    if err != nil {
        t.common.fatal(err)
    }
    if not platform::a_san_supported(goos, goarch) {
        t.common.skipf("skipping on %s/%s; -asan option is not supported.", goos, goarch)
    }
    if fips140::enabled() {
        t.common.skipf("skipping with FIPS 140 mode; -asan option is not supported.")
    }
    if not compiler_required_asan_version(goos, goarch) {
        t.common.skipf("skipping on %s/%s: too old version of compiler", goos, goarch)
    }
    require_overcommit(t)
    let mutable config = configure("address")
    config.skip_if_c_sanitizer_broken(t)
    return config
}
