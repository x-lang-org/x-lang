// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/objabi/line_test.go
module objabi

import path.filepath
import runtime
import testing

// On Windows, "/foo" is reported as a relative path
// (it is relative to the current drive letter),
// so we need add a drive letter to test absolute path cases.
function drive() -> string {
    if runtime::GOOS == "windows" {
        return "c:"
    }
    return ""
}

let abs_file_tests: [struct { dir: string, file: string, rewrites: string, abs: string }] = [struct { dir: string, file: string, rewrites: string, abs: string } { dir: "/d", file: "f", rewrites: "", abs: "/d/f" }, struct { dir: string, file: string, rewrites: string, abs: string } {
    dir: "/d",
    file: drive() + "/f",
    rewrites: "",
    abs: drive() + "/f",
}, struct { dir: string, file: string, rewrites: string, abs: string } {
    dir: "/d",
    file: "f/g",
    rewrites: "",
    abs: "/d/f/g",
}, struct { dir: string, file: string, rewrites: string, abs: string } {
    dir: "/d",
    file: drive() + "/f/g",
    rewrites: "",
    abs: drive() + "/f/g",
}, struct { dir: string, file: string, rewrites: string, abs: string } {
    dir: "/d",
    file: "f",
    rewrites: "/d/f",
    abs: "??",
}, struct { dir: string, file: string, rewrites: string, abs: string } {
    dir: "/d",
    file: "f/g",
    rewrites: "/d/f",
    abs: "g",
}, struct { dir: string, file: string, rewrites: string, abs: string } {
    dir: "/d",
    file: "f/g",
    rewrites: "/d/f=>h",
    abs: "h/g",
}, struct { dir: string, file: string, rewrites: string, abs: string } {
    dir: "/d",
    file: "f/g",
    rewrites: "/d/f=>/h",
    abs: "/h/g",
}, struct { dir: string, file: string, rewrites: string, abs: string } {
    dir: "/d",
    file: "f/g",
    rewrites: "/d/f=>/h;/d/e=>/i",
    abs: "/h/g",
}, struct { dir: string, file: string, rewrites: string, abs: string } {
    dir: "/d",
    file: "e/f",
    rewrites: "/d/f=>/h;/d/e=>/i",
    abs: "/i/f",
}]

export function test_abs_file(mutable t: &testing::T) {
    for tt in abs_file_tests {
        let abs = filepath::from_slash(abs_file(filepath::from_slash(tt.dir), filepath::from_slash(tt.file), tt.rewrites))
        let want = filepath::from_slash(tt.abs)
        if abs != want {
            t.common.errorf("AbsFile(%q, %q, %q) = %q, want %q", tt.dir, tt.file, tt.rewrites, abs, want)
        }
    }
}
