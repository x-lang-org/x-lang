// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/objabi/path_test.go
module objabi

import internal.testenv
import os.exec
import strings
import testing

let escape_tests: [struct { export path: string, export escaped: string }] = [
    struct { export path: string, export escaped: string } { path: "foo/bar/v1", escaped: "foo/bar/v1" },
    struct { export path: string, export escaped: string } { path: "foo/bar/v.1", escaped: "foo/bar/v%2e1" },
    struct { export path: string, export escaped: string } { path: "f.o.o/b.a.r/v1", escaped: "f.o.o/b.a.r/v1" },
    struct { export path: string, export escaped: string } { path: "f.o.o/b.a.r/v.1", escaped: "f.o.o/b.a.r/v%2e1" },
    struct { export path: string, export escaped: string } { path: "f.o.o/b.a.r/v..1", escaped: "f.o.o/b.a.r/v%2e%2e1" },
    struct { export path: string, export escaped: string } { path: "f.o.o/b.a.r/v..1.", escaped: "f.o.o/b.a.r/v%2e%2e1%2e" },
    struct { export path: string, export escaped: string } { path: "f.o.o/b.a.r/v%1", escaped: "f.o.o/b.a.r/v%251" },
    struct { export path: string, export escaped: string } { path: "runtime", escaped: "runtime" },
    struct { export path: string, export escaped: string } { path: "sync/atomic", escaped: "sync/atomic" },
    struct { export path: string, export escaped: string } { path: "golang.org/x/tools/godoc", escaped: "golang.org/x/tools/godoc" },
    struct { export path: string, export escaped: string } { path: "foo.bar/baz.quux", escaped: "foo.bar/baz%2equux" },
    struct { export path: string, export escaped: string } { path: "", escaped: "" },
    struct { export path: string, export escaped: string } { path: "%foo%bar", escaped: "%25foo%25bar" },
    struct { export path: string, export escaped: string } { path: "\x01\x00\x7F☺", escaped: "%01%00%7f%e2%98%ba" }
]

export function test_path_to_prefix(mutable t: &testing::T) {
    for tc in escape_tests {
        {
            let got = path_to_prefix(tc.path)
            if got != tc.escaped {
                t.common.errorf("expected PathToPrefix(%s) = %s, got %s", tc.path, tc.escaped, got)
            }
        }
    }
}

export function test_prefix_to_path(mutable t: &testing::T) {
    for tc in escape_tests {
        let (got, err) = prefix_to_path(tc.escaped)
        if err != nil {
            t.common.errorf("expected PrefixToPath(%s) err = nil, got %v", tc.escaped, err)
        }
        if got != tc.path {
            t.common.errorf("expected PrefixToPath(%s) = %s, got %s", tc.escaped, tc.path, got)
        }
    }
}

export function test_prefix_to_path_error(mutable t: &testing::T) {
    let tests = ["foo%", "foo%1", "foo%%12", "foo%1g"]
    for tc in tests {
        let (_, err) = prefix_to_path(tc)
        if err == nil {
            t.common.errorf("expected PrefixToPath(%s) err != nil, got nil", tc)
        }
    }
}

export function test_runtime_package_list(mutable t: &testing::T) {
    t.common.skip("TODO: XXX")
    testenv::must_have_go_build(t)
    let (go_cmd, mutable err) = testenv::go_tool()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable pkg_list: [byte] = nil
    (pkg_list, err) = exec::command(go_cmd, "list", "-deps", "runtime").output()
    if err != nil {
        {
            let (err, ok) = try_as<&exec::ExitError>(err)
            if ok {
                t.common.log(err.stderr as string)
            }
        }
        t.common.fatal(err)
    }
    for pkg in strings::split(strings::trim_right(pkg_list as string, "\n"), "\n") {
        if pkg == "unsafe" {
            continue
        }
        if not lookup_pkg_special(pkg).runtime {
            t.common.errorf("package %s is imported by runtime, but not marked Runtime", pkg)
        }
    }
}
