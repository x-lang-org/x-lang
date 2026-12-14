// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/build/constraint/vers_test.go
module constraint

import fmt
import testing

let tests: [struct { in: string, out: integer }] = [
    struct { in: string, out: integer } { in: "//go:build linux && go1.60", out: 60 },
    struct { in: string, out: integer } { in: "//go:build ignore && go1.60", out: 60 },
    struct { in: string, out: integer } { in: "//go:build ignore || go1.60", out: -1 },
    struct { in: string, out: integer } { in: "//go:build go1.50 || (ignore && go1.60)", out: 50 },
    struct { in: string, out: integer } { in: "// +build go1.60,linux", out: 60 },
    struct { in: string, out: integer } { in: "// +build go1.60 linux", out: -1 },
    struct { in: string, out: integer } { in: "//go:build go1.50 && !go1.60", out: 50 },
    struct { in: string, out: integer } { in: "//go:build !go1.60", out: -1 },
    struct { in: string, out: integer } { in: "//go:build linux && go1.50 || darwin && go1.60", out: 50 },
    struct { in: string, out: integer } { in: "//go:build linux && go1.50 || !(!darwin || !go1.60)", out: 50 }
]

export function test_go_version(mutable t: &testing::T) {
    for tt in tests {
        let (x, err) = parse(tt.in)
        if err != nil {
            t.common.fatal(err)
        }
        let v = go_version(x)
        let mutable want = ""
        if tt.out == 0 {
            want = "go1"
        } else if tt.out > 0 {
            want = fmt::sprintf("go1.%d", tt.out)
        }
        if v != want {
            t.common.errorf("GoVersion(%q) = %q, want %q, nil", tt.in, v, want)
        }
    }
}
