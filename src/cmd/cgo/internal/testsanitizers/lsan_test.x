// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux || (freebsd && amd64)

// Translated from go1.27.5 src/cmd/cgo/internal/testsanitizers/lsan_test.go
module sanitizers_test

import internal.platform
import internal.testenv
import strings
import testing

export function test_lsan(mutable t: &testing::T) {
    let mutable config = must_have_lsan(t)
    t.parallel()
    must_run(t, config.go_cmd("build", "std"))
    let cases: [struct { src: string, leak_error: string, error_location: string }] = [struct { src: string, leak_error: string, error_location: string } { src: "lsan1.go", leak_error: "detected memory leaks", error_location: "lsan1.go:11" }, struct { src: string, leak_error: string, error_location: string } { src: "lsan2.go" }, struct { src: string, leak_error: string, error_location: string } { src: "lsan3.go" }]
    for tc in cases {
        let name = strings::trim_suffix(tc.src, ".go")
        t.run(name, function(mutable t: &testing::T) {
            t.parallel()
            let mutable dir = new_temp_dir(t)
            defer dir.remove_all(t)
            let out_path = dir.join(name)
            must_run(t, config.go_cmd("build", "-o", out_path, src_path(tc.src)))
            let mutable cmd = hang_prone_cmd(out_path)
            if tc.leak_error == "" {
                must_run(t, cmd)
            } else {
                let (outb, err) = cmd.combined_output()
                let out = outb as string
                if err != nil or out.length() > 0 {
                    t.common.logf("%s\n%v\n%s", cmd, err, out)
                }
                if err != nil and strings::contains(out, tc.leak_error) {
                    // This string is output if the
                    // sanitizer library needs a
                    // symbolizer program and can't find it.
                    const NO_SYMBOLIZER = "external symbolizer"
                    if tc.error_location != "" and not strings::contains(out, tc.error_location) and not strings::contains(out, NO_SYMBOLIZER) and compiler_supports_location() {
                        t.common.errorf("output does not contain expected location of the error %q", tc.error_location)
                    }
                } else {
                    t.common.errorf("output does not contain expected leak error %q", tc.leak_error)
                }
                cmd = hang_prone_cmd(out_path)
                replace_env(cmd, "ASAN_OPTIONS", "detect_leaks=0")
                must_run(t, cmd)
            }
        })
    }
}

function must_have_lsan(mutable t: &testing::T) -> &Config {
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
    if not compiler_required_lsan_version(goos, goarch) {
        t.common.skipf("skipping on %s/%s: too old version of compiler", goos, goarch)
    }
    require_overcommit(t)
    let mutable config = configure("leak")
    config.skip_if_c_sanitizer_broken(t)
    return config
}
