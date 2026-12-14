// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/distpack/archive_test.go
module main

import testing

let amatch_tests: [struct { pattern: string, name: string, ok: boolean }] = [
    struct { pattern: string, name: string, ok: boolean } { pattern: "a", name: "a", ok: true },
    struct { pattern: string, name: string, ok: boolean } { pattern: "a", name: "b", ok: false },
    struct { pattern: string, name: string, ok: boolean } { pattern: "a/**", name: "a", ok: true },
    struct { pattern: string, name: string, ok: boolean } { pattern: "a/**", name: "b", ok: false },
    struct { pattern: string, name: string, ok: boolean } { pattern: "a/**", name: "a/b", ok: true },
    struct { pattern: string, name: string, ok: boolean } { pattern: "a/**", name: "b/b", ok: false },
    struct { pattern: string, name: string, ok: boolean } { pattern: "a/**", name: "a/b/c/d/e/f", ok: true },
    struct { pattern: string, name: string, ok: boolean } { pattern: "a/**", name: "z/a/b/c/d/e/f", ok: false },
    struct { pattern: string, name: string, ok: boolean } { pattern: "**/a", name: "a", ok: true },
    struct { pattern: string, name: string, ok: boolean } { pattern: "**/a", name: "b", ok: false },
    struct { pattern: string, name: string, ok: boolean } { pattern: "**/a", name: "x/a", ok: true },
    struct { pattern: string, name: string, ok: boolean } { pattern: "**/a", name: "x/a/b", ok: false },
    struct { pattern: string, name: string, ok: boolean } { pattern: "**/a", name: "x/y/z/a", ok: true },
    struct { pattern: string, name: string, ok: boolean } { pattern: "**/a", name: "x/y/z/a/b", ok: false },
    struct { pattern: string, name: string, ok: boolean } { pattern: "go/pkg/tool/*/compile", name: "go/pkg/tool/darwin_amd64/compile", ok: true }
]

export function test_amatch(mutable t: &testing::T) {
    for tt in amatch_tests {
        let (ok, err) = amatch(tt.pattern, tt.name)
        if ok != tt.ok or err != nil {
            t.common.errorf("amatch(%q, %q) = %v, %v, want %v, nil", tt.pattern, tt.name, ok, err, tt.ok)
        }
    }
}
