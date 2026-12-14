// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/purego_test.go
module crypto_test

import go.build
import internal.testenv
import log
import os
import strings
import testing

// test_pure_go_tag checks that when built with the purego build tag, crypto
// packages don't require any assembly. This is used by alternative compilers
// such as TinyGo. See also the "crypto/...:purego" test in cmd/dist, which
// ensures the packages build correctly.
export function test_pure_go_tag(mutable t: &testing::T) {
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "list", "-e", "crypto/...", "math/big")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.environ().appending_all(["GOOS=linux", "GOFIPS140=off"])
    cmd.stderr = os::stderr
    let (mutable out, mutable err) = cmd.output()
    if err != nil {
        log::fatalf("loading package list: %v\n%s", err, out)
    }
    let pkgs = strings::split(strings::trim_space(out as string), "\n")
    cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "dist", "list")
    cmd.stderr = os::stderr
    (out, err) = testenv::clean_cmd_env(cmd).output()
    if err != nil {
        log::fatalf("loading architecture list: %v\n%s", err, out)
    }
    let mutable all_goarch = ({string: boolean})::new()
    for pair in strings::split(strings::trim_space(out as string), "\n") {
        let goarch = strings::split(pair, "/")[1]
        all_goarch[goarch] = true
    }
    for pkg_name in pkgs {
        if strings::contains(pkg_name, "/boring") {
            continue
        }
        for goarch in all_goarch.keys() {
            let mutable context = build::Context {
                goos: "linux",
                goarch: goarch,
                goroot: testenv::goroot(t),
                compiler: build::default.compiler,
                build_tags: ["purego", "math_big_pure_go"],
            }
            let (pkg, err) = context.import(pkg_name, "", 0)
            if err != nil {
                t.common.fatal(err)
            }
            if pkg.s_files.length() == 0 {
                continue
            }
            t.common.errorf("package %s has purego assembly files on %s: %v", pkg_name, goarch, pkg.s_files)
        }
    }
}
