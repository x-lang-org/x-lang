// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/str/str_test.go
module str

import os
import path.filepath
import runtime
import strings
import testing

let fold_dup_tests: [struct { list: [string], f1: string, f2: string }] = [
    struct { list: [string], f1: string, f2: string } { list: string_list("math/rand", "math/big"), f1: "", f2: "" },
    struct { list: [string], f1: string, f2: string } { list: string_list("math", "strings"), f1: "", f2: "" },
    struct { list: [string], f1: string, f2: string } { list: string_list("strings"), f1: "", f2: "" },
    struct { list: [string], f1: string, f2: string } { list: string_list("strings", "strings"), f1: "strings", f2: "strings" },
    struct { list: [string], f1: string, f2: string } { list: string_list("Rand", "rand", "math", "math/rand", "math/Rand"), f1: "Rand", f2: "rand" }
]

export function test_fold_dup(mutable t: &testing::T) {
    for tt in fold_dup_tests {
        let (f1, f2) = fold_dup(tt.list)
        if f1 != tt.f1 or f2 != tt.f2 {
            t.common.errorf("foldDup(%q) = %q, %q, want %q, %q", tt.list, f1, f2, tt.f1, tt.f2)
        }
    }
}

export function test_has_path_prefix(mutable t: &testing::T) {
    struct TestCase {
        s: string,
        prefix: string,
        want: boolean,
    }
    for tt in [
        TestCase { s: "", prefix: "", want: true }, TestCase { s: "", prefix: "/", want: false },
        TestCase { s: "foo", prefix: "", want: true },
        TestCase { s: "foo", prefix: "/", want: false },
        TestCase { s: "foo", prefix: "foo", want: true },
        TestCase { s: "foo", prefix: "foo/", want: false },
        TestCase { s: "foo", prefix: "/foo", want: false },
        TestCase { s: "foo/bar", prefix: "", want: true },
        TestCase { s: "foo/bar", prefix: "foo", want: true },
        TestCase { s: "foo/bar", prefix: "foo/", want: true },
        TestCase { s: "foo/bar", prefix: "/foo", want: false },
        TestCase { s: "foo/bar", prefix: "foo/bar", want: true },
        TestCase { s: "foo/bar", prefix: "foo/bar/", want: false },
        TestCase { s: "foo/bar", prefix: "/foo/bar", want: false }
    ] {
        let got = has_path_prefix(tt.s, tt.prefix)
        if got != tt.want {
            t.common.errorf("HasPathPrefix(%q, %q) = %v; want %v", tt.s, tt.prefix, got, tt.want)
        }
    }
}

export function test_trim_file_path_prefix_slash(mutable t: &testing::T) {
    if os::PATH_SEPARATOR != '/' {
        t.common.skipf("test requires slash-separated file paths")
    }
    struct TestCase {
        s: string,
        prefix: string,
        want: string,
    }
    for tt in [
        TestCase { s: "/", prefix: "", want: "/" }, TestCase { s: "/", prefix: "/", want: "" },
        TestCase { s: "/foo", prefix: "", want: "/foo" },
        TestCase { s: "/foo", prefix: "/", want: "foo" },
        TestCase { s: "/foo", prefix: "/foo", want: "" },
        TestCase { s: "/foo/bar", prefix: "/foo", want: "bar" },
        TestCase { s: "/foo/bar", prefix: "/foo/", want: "bar" },
        TestCase { s: "/foo/", prefix: "/", want: "foo/" },
        TestCase { s: "/foo/", prefix: "/foo", want: "" },
        TestCase { s: "/foo/", prefix: "/foo/", want: "" },
        TestCase { s: "", prefix: "/", want: "" },
        TestCase { s: "/foo", prefix: "/bar", want: "/foo" },
        TestCase { s: "/foo", prefix: "/foo/bar", want: "/foo" },
        TestCase { s: "foo", prefix: "/foo", want: "foo" },
        TestCase { s: "/foo", prefix: "foo", want: "/foo" },
        TestCase { s: "/foo", prefix: "/foo/", want: "/foo" }
    ] {
        let got = trim_file_path_prefix(tt.s, tt.prefix)
        if got == tt.want {
            t.common.logf("TrimFilePathPrefix(%q, %q) = %q", tt.s, tt.prefix, got)
        } else {
            t.common.errorf("TrimFilePathPrefix(%q, %q) = %q, want %q", tt.s, tt.prefix, got, tt.want)
        }
        if has_file_path_prefix(tt.s, tt.prefix) {
            let joined = filepath::join(tt.prefix, got)
            {
                let clean = filepath::clean(tt.s)
                if joined != clean {
                    t.common.errorf("filepath.Join(%q, %q) = %q, want %q", tt.prefix, got, joined, clean)
                }
            }
        }
    }
}

export function test_trim_file_path_prefix_windows(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.common.skipf("test requires Windows file paths")
    }
    struct TestCase {
        s: string,
        prefix: string,
        want: string,
    }
    for tt in [
        TestCase { s: "\\", prefix: "", want: "\\" }, TestCase { s: "\\", prefix: "\\", want: "" },
        TestCase { s: "C:", prefix: "C:", want: "" },
        TestCase { s: "C:\\", prefix: "C:", want: "\\" },
        TestCase { s: "C:\\", prefix: "C:\\", want: "" },
        TestCase { s: "C:\\foo", prefix: "", want: "C:\\foo" },
        TestCase { s: "C:\\foo", prefix: "C:", want: "\\foo" },
        TestCase { s: "C:\\foo", prefix: "C:\\", want: "foo" },
        TestCase { s: "C:\\foo", prefix: "C:\\foo", want: "" },
        TestCase { s: "C:\\foo\\", prefix: "C:\\foo", want: "" },
        TestCase { s: "C:\\foo\\bar", prefix: "C:\\foo", want: "bar" },
        TestCase { s: "C:\\foo\\bar", prefix: "C:\\foo\\", want: "bar" },
        TestCase { s: "C:\\foo", prefix: "C:\\bar", want: "C:\\foo" },
        TestCase { s: "C:\\foo", prefix: "C:\\foo\\bar", want: "C:\\foo" },
        TestCase { s: "C:", prefix: "C:\\", want: "C:" },
        TestCase { s: "C:", prefix: "", want: "C:" },
        TestCase { s: "C:\\", prefix: "", want: "C:\\" },
        TestCase { s: "C:\\foo", prefix: "", want: "C:\\foo" },
        TestCase { s: "C:\\foo", prefix: "\\foo", want: "C:\\foo" },
        TestCase { s: "C:\\foo", prefix: "D:\\foo", want: "C:\\foo" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\\\host\\share", want: "foo" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\\\host\\share\\", want: "foo" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\\\host\\share\\foo", want: "" },
        TestCase { s: "\\\\host\\share\\foo\\bar", prefix: "\\\\host\\share\\foo", want: "bar" },
        TestCase { s: "\\\\host\\share\\foo\\bar", prefix: "\\\\host\\share\\foo\\", want: "bar" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\\\host\\share\\bar", want: "\\\\host\\share\\foo" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\\\host\\share\\foo\\bar", want: "\\\\host\\share\\foo" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "", want: "\\\\host\\share\\foo" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\foo", want: "\\\\host\\share\\foo" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\\\host\\other\\", want: "\\\\host\\share\\foo" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\\\other\\share\\", want: "\\\\host\\share\\foo" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\\\host\\", want: "\\\\host\\share\\foo" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\share\\", want: "\\\\host\\share\\foo" },
        TestCase { s: "C:\\foo", prefix: "c:", want: "\\foo" },
        TestCase { s: "C:\\foo", prefix: "c:\\foo", want: "" },
        TestCase { s: "c:\\foo", prefix: "C:", want: "\\foo" },
        TestCase { s: "c:\\foo", prefix: "C:\\foo", want: "" },
        TestCase { s: "C:\\foo", prefix: "C:\\Foo", want: "C:\\foo" },
        TestCase { s: "\\\\Host\\Share\\foo", prefix: "\\\\host\\share", want: "foo" },
        TestCase { s: "\\\\Host\\Share\\foo", prefix: "\\\\host\\share\\foo", want: "" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\\\Host\\Share", want: "foo" },
        TestCase { s: "\\\\host\\share\\foo", prefix: "\\\\Host\\Share\\foo", want: "" },
        TestCase { s: "\\\\Host\\Share\\foo", prefix: "\\\\Host\\Share\\Foo", want: "\\\\Host\\Share\\foo" }
    ] {
        let got = trim_file_path_prefix(tt.s, tt.prefix)
        if got == tt.want {
            t.common.logf("TrimFilePathPrefix(%#q, %#q) = %#q", tt.s, tt.prefix, got)
        } else {
            t.common.errorf("TrimFilePathPrefix(%#q, %#q) = %#q, want %#q", tt.s, tt.prefix, got, tt.want)
        }
        if has_file_path_prefix(tt.s, tt.prefix) {
            let joined = filepath::join(tt.prefix, got)
            {
                let clean = filepath::clean(tt.s)
                if not strings::equal_fold(joined, clean) {
                    t.common.errorf("filepath.Join(%#q, %#q) = %#q, want %#q", tt.prefix, got, joined, clean)
                }
            }
        }
    }
}
