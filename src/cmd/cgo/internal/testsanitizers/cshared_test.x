// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux || (freebsd && amd64)

// Translated from go1.27.5 src/cmd/cgo/internal/testsanitizers/cshared_test.go
module sanitizers_test

import fmt
import internal.platform
import internal.testenv
import os
import os.exec
import strings
import testing

export function test_shared(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-shared")
    t.parallel()
    require_overcommit(t)
    let (goos, mutable err) = go_env("GOOS")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable goarch: string = ""
    (goarch, err) = go_env("GOARCH")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable lib_ext = "so"
    if goos == "darwin" {
        lib_ext = "dylib"
    }
    let cases: [struct { src: string, sanitizer: string }] = [struct { src: string, sanitizer: string } { src: "msan_shared.go", sanitizer: "memory" }, struct { src: string, sanitizer: string } { src: "tsan_shared.go", sanitizer: "thread" }]
    for tc in cases {
        let name = strings::trim_suffix(tc.src, ".go")
        if tc.sanitizer == "memory" and not platform::m_san_supported(goos, goarch) {
            t.common.logf("skipping %s test on %s/%s; -msan option is not supported.", name, goos, goarch)
            continue
        }
        if tc.sanitizer == "thread" and not compiler_required_tsan_version(goos, goarch) {
            t.common.logf("skipping %s test on %s/%s; compiler version too old for -tsan.", name, goos, goarch)
            continue
        }
        t.run(name, function(mutable t: &testing::T) {
            t.parallel()
            let mutable config = configure(tc.sanitizer)
            config.skip_if_c_sanitizer_broken(t)
            let mutable dir = new_temp_dir(t)
            defer dir.remove_all(t)
            let lib = dir.join(fmt::sprintf("lib%s.%s", name, lib_ext))
            must_run(t, config.go_cmd("build", "-buildmode=c-shared", "-o", lib, src_path(tc.src)))
            let c_src = dir.join("main.c")
            {
                let err = os::write_file(c_src, c_main, 0o600)
                if err != nil {
                    t.common.fatalf("failed to write C source file: %v", err)
                }
            }
            let dst_bin = dir.join(name)
            let (mutable cmd, err) = cc(t.common.context(), config.c_flags...)
            if err != nil {
                t.common.fatal(err)
            }
            cmd.args = cmd.args.extend(config.ld_flags)
            cmd.args = cmd.args.appending_all(["-o", dst_bin, c_src, lib])
            must_run(t, cmd)
            let mutable cmd_args = [dst_bin]
            if tc.sanitizer == "thread" and goos == "linux" {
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
                        cmd_args = ["setarch", arch, "-R", dst_bin]
                    }
                }
            }
            cmd = hang_prone_cmd(cmd_args[0], cmd_args[1..]...)
            replace_env(cmd, "LD_LIBRARY_PATH", ".")
            must_run(t, cmd)
        })
    }
}
