// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux || (freebsd && amd64)

// Translated from go1.27.5 src/cmd/cgo/internal/testsanitizers/msan_test.go
module sanitizers_test

import internal.platform
import internal.testenv
import strings
import testing

export function test_msan(mutable t: &testing::T) {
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
    if not platform::m_san_supported(goos, goarch) {
        t.common.skipf("skipping on %s/%s; -msan option is not supported.", goos, goarch)
    }
    t.parallel()
    if goos == "linux" {
        require_overcommit(t)
    }
    let mutable config = configure("memory")
    config.skip_if_c_sanitizer_broken(t)
    must_run(t, config.go_cmd("build", "std"))
    let cases: [struct { src: string, want_err: boolean, experiments: [string] }] = [
        struct { src: string, want_err: boolean, experiments: [string] } { src: "msan.go" },
        struct { src: string, want_err: boolean, experiments: [string] } { src: "msan2.go" },
        struct { src: string, want_err: boolean, experiments: [string] } { src: "msan2_cmsan.go" },
        struct { src: string, want_err: boolean, experiments: [string] } { src: "msan3.go" },
        struct { src: string, want_err: boolean, experiments: [string] } { src: "msan4.go" },
        struct { src: string, want_err: boolean, experiments: [string] } { src: "msan5.go" },
        struct { src: string, want_err: boolean, experiments: [string] } { src: "msan6.go" },
        struct { src: string, want_err: boolean, experiments: [string] } { src: "msan7.go" },
        struct { src: string, want_err: boolean, experiments: [string] } { src: "msan8.go" },
        struct { src: string, want_err: boolean, experiments: [string] } { src: "msan_fail.go", want_err: true },
        struct { src: string, want_err: boolean, experiments: [string] } { src: "arena_fail.go", want_err: true, experiments: ["arenas"] }
    ]
    for tc in cases {
        let name = strings::trim_suffix(tc.src, ".go")
        t.run(name, function(mutable t: &testing::T) {
            t.parallel()
            let mutable dir = new_temp_dir(t)
            defer dir.remove_all(t)
            let out_path = dir.join(name)
            must_run(t, config.go_cmd_with_experiments("build", ["-o", out_path, src_path(tc.src)], tc.experiments))
            let mutable cmd = hang_prone_cmd(out_path)
            if tc.want_err {
                let (out, err) = cmd.combined_output()
                if err != nil {
                    return
                }
                t.common.fatalf("%#q exited without error; want MSAN failure\n%s", cmd, out)
            }
            must_run(t, cmd)
        })
    }
}
