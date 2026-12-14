// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux || (freebsd && amd64)

// Translated from go1.27.5 src/cmd/cgo/internal/testsanitizers/libfuzzer_test.go
module sanitizers_test

import internal.testenv
import strings
import testing

export function test_lib_fuzzer(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("libfuzzer tests can take upwards of minutes to run; skipping in short mode")
    }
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
    if not lib_fuzzer_supported(goos, goarch) {
        t.common.skipf("skipping on %s/%s; libfuzzer option is not supported.", goos, goarch)
    }
    let mutable config = configure("fuzzer")
    config.skip_if_c_sanitizer_broken(t)
    let cases: [struct { go_src: string, c_src: string, expected_error: string }] = [struct { go_src: string, c_src: string, expected_error: string } { go_src: "libfuzzer1.go", expected_error: "panic: found it" }, struct { go_src: string, c_src: string, expected_error: string } { go_src: "libfuzzer2.go", c_src: "libfuzzer2.c", expected_error: "panic: found it" }]
    for tc in cases {
        let name = strings::trim_suffix(tc.go_src, ".go")
        t.run(name, function(mutable t: &testing::T) {
            t.parallel()
            let mutable dir = new_temp_dir(t)
            defer dir.remove_all(t)
            let out_path = dir.join(name)
            let archive_path = dir.join(name + ".a")
            must_run(t, config.go_cmd("build", "-buildmode=c-archive", "-o", archive_path, src_path(tc.go_src)))
            let (mutable cmd, mutable err) = cc(t.common.context(), config.c_flags...)
            if err != nil {
                t.common.fatalf("error running cc: %v", err)
            }
            cmd.args = cmd.args.extend(config.ld_flags)
            cmd.args = cmd.args.appending_all(["-o", out_path, "-I", dir.base()])
            if tc.c_src != "" {
                cmd.args = cmd.args.appending(src_path(tc.c_src))
            }
            cmd.args = cmd.args.appending(archive_path)
            must_run(t, cmd)
            cmd = hang_prone_cmd(out_path)
            cmd.dir = dir.base()
            let mutable outb: [byte] = nil
            (outb, err) = cmd.combined_output()
            let out = outb as string
            if err == nil {
                t.common.fatalf("fuzzing succeeded unexpectedly; output:\n%s", out)
            }
            if not strings::contains(out, tc.expected_error) {
                t.common.errorf("exited without expected error %q; got\n%s", tc.expected_error, out)
            }
        })
    }
}

// lib_fuzzer_supported is a copy of the function internal/platform.FuzzInstrumented,
// because the internal package can't be used here.
function lib_fuzzer_supported(goos: string, goarch: string) -> boolean {
    when goarch is {
        "amd64" | "arm64" => {
            when goos is {
                "darwin" | "freebsd" | "linux" | "windows" => {
                    return true
                }
                _ => {
                    return false
                }
            }
        }
        "loong64" => {
            return true
        }
        _ => {
            return false
        }
    }
}
