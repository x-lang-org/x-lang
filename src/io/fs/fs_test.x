// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/fs_test.go
module fs_test

import io.fs as .
import testing

let is_valid_path_tests: [struct { name: string, ok: boolean }] = [
    struct { name: string, ok: boolean } { name: ".", ok: true },
    struct { name: string, ok: boolean } { name: "x", ok: true },
    struct { name: string, ok: boolean } { name: "x/y", ok: true },
    struct { name: string, ok: boolean } { name: "", ok: false },
    struct { name: string, ok: boolean } { name: "..", ok: false },
    struct { name: string, ok: boolean } { name: "/", ok: false },
    struct { name: string, ok: boolean } { name: "x/", ok: false },
    struct { name: string, ok: boolean } { name: "/x", ok: false },
    struct { name: string, ok: boolean } { name: "x/y/", ok: false },
    struct { name: string, ok: boolean } { name: "/x/y", ok: false },
    struct { name: string, ok: boolean } { name: "./", ok: false },
    struct { name: string, ok: boolean } { name: "./x", ok: false },
    struct { name: string, ok: boolean } { name: "x/.", ok: false },
    struct { name: string, ok: boolean } { name: "x/./y", ok: false },
    struct { name: string, ok: boolean } { name: "../", ok: false },
    struct { name: string, ok: boolean } { name: "../x", ok: false },
    struct { name: string, ok: boolean } { name: "x/..", ok: false },
    struct { name: string, ok: boolean } { name: "x/../y", ok: false },
    struct { name: string, ok: boolean } { name: "x//y", ok: false },
    struct { name: string, ok: boolean } { name: "x\\", ok: true },
    struct { name: string, ok: boolean } { name: "x\\y", ok: true },
    struct { name: string, ok: boolean } { name: "x:y", ok: true },
    struct { name: string, ok: boolean } { name: "\\x", ok: true }
]

export function test_valid_path(mutable t: &testing::T) {
    for tt in is_valid_path_tests {
        let ok = valid_path(tt.name)
        if ok != tt.ok {
            t.common.errorf("ValidPath(%q) = %v, want %v", tt.name, ok, tt.ok)
        }
    }
}
