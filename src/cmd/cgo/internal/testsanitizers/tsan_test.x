// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux || (freebsd && amd64)

// Translated from go1.27.5 src/cmd/cgo/internal/testsanitizers/tsan_test.go
module sanitizers_test

import internal.testenv
import os.exec
import strings
import testing

export function test_tsan(mutable t: &testing::T) {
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
    if not compiler_required_tsan_version(goos, goarch) {
        t.common.skipf("skipping on %s/%s; compiler version for -tsan option is too old.", goos, goarch)
    }
    t.parallel()
    require_overcommit(t)
    let mutable config = configure("thread")
    config.skip_if_c_sanitizer_broken(t)
    must_run(t, config.go_cmd("build", "std"))
    let cases: [struct { src: string, needs_runtime: boolean }] = [
        struct { src: string, needs_runtime: boolean } { src: "tsan.go" },
        struct { src: string, needs_runtime: boolean } { src: "tsan2.go" },
        struct { src: string, needs_runtime: boolean } { src: "tsan3.go" },
        struct { src: string, needs_runtime: boolean } { src: "tsan4.go" },
        struct { src: string, needs_runtime: boolean } { src: "tsan5.go", needs_runtime: true },
        struct { src: string, needs_runtime: boolean } { src: "tsan6.go", needs_runtime: true },
        struct { src: string, needs_runtime: boolean } { src: "tsan7.go", needs_runtime: true },
        struct { src: string, needs_runtime: boolean } { src: "tsan8.go" },
        struct { src: string, needs_runtime: boolean } { src: "tsan9.go" },
        struct { src: string, needs_runtime: boolean } { src: "tsan10.go", needs_runtime: true },
        struct { src: string, needs_runtime: boolean } { src: "tsan11.go", needs_runtime: true },
        struct { src: string, needs_runtime: boolean } { src: "tsan12.go", needs_runtime: true },
        struct { src: string, needs_runtime: boolean } { src: "tsan13.go", needs_runtime: true },
        struct { src: string, needs_runtime: boolean } { src: "tsan14.go", needs_runtime: true },
        struct { src: string, needs_runtime: boolean } { src: "tsan15.go", needs_runtime: true },
        struct { src: string, needs_runtime: boolean } { src: "tsan_tracebackctxt", needs_runtime: true }
    ]
    for tc in cases {
        let name = strings::trim_suffix(tc.src, ".go")
        t.run(name, function(mutable t: &testing::T) {
            t.parallel()
            let mutable dir = new_temp_dir(t)
            defer dir.remove_all(t)
            let out_path = dir.join(name)
            must_run(t, config.go_cmd("build", "-o", out_path, "./" + src_path(tc.src)))
            let mutable cmd_args = [out_path]
            if goos == "linux" {
                let (out, err) = exec::command("uname", "-m").output()
                if err != nil {
                    t.common.fatalf("failed to run `uname -m`: %v", err)
                }
                let arch = strings::trim_space(out as string)
                {
                    let (_, err) = exec::command("setarch", arch, "-R", "true").output()
                    if err != nil {
                        t.common.logf("failed to run `setarch %s -R true`: %v", arch, err)
                    } else {
                        cmd_args = ["setarch", arch, "-R", out_path]
                    }
                }
            }
            let mutable cmd = hang_prone_cmd(cmd_args[0], cmd_args[1..]...)
            if tc.needs_runtime {
                config.skip_if_runtime_incompatible(t)
            }
            cmd.env = cmd.environ().appending("TSAN_OPTIONS=halt_on_error=1")
            must_run(t, cmd)
        })
    }
}
