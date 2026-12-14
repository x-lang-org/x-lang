// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/toolchain/toolchain_test.go
module toolchain

import strings
import testing

export function test_newer_toolchain(mutable t: &testing::T) {
    for tt in newer_toolchain_tests {
        let (out, err) = newer_toolchain_inner(tt.need, tt.list)
        if (err != nil) != (out == "") {
            t.common.errorf("newerToolchain(%v, %v) = %v, %v, want error", tt.need, tt.list, out, err)
            continue
        }
        if out != tt.out {
            t.common.errorf("newerToolchain(%v, %v) = %v, %v want %v, nil", tt.need, tt.list, out, err, tt.out)
        }
    }
}

let f = strings::fields

let rel_rc = ["1.39.0", "1.39.1", "1.39.2", "1.40.0", "1.40.1", "1.40.2", "1.41rc1"]

let rel2 = ["1.39.0", "1.39.1", "1.39.2", "1.40.0", "1.40.1", "1.40.2"]

let rel0 = ["1.39.0", "1.39.1", "1.39.2", "1.40.0"]

let newer_toolchain_tests: [struct { need: string, list: [string], out: string }] = [
    struct { need: string, list: [string], out: string } { need: "1.30", list: rel0, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.30", list: rel2, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.30", list: rel_rc, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.38", list: rel0, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.38", list: rel2, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.38", list: rel_rc, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.38.1", list: rel0, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.38.1", list: rel2, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.38.1", list: rel_rc, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.39", list: rel0, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.39", list: rel2, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.39", list: rel_rc, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.39.2", list: rel0, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.39.2", list: rel2, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.39.2", list: rel_rc, out: "go1.39.2" },
    struct { need: string, list: [string], out: string } { need: "1.39.3", list: rel0, out: "go1.40.0" },
    struct { need: string, list: [string], out: string } { need: "1.39.3", list: rel2, out: "go1.40.2" },
    struct { need: string, list: [string], out: string } { need: "1.39.3", list: rel_rc, out: "go1.40.2" },
    struct { need: string, list: [string], out: string } { need: "1.40", list: rel0, out: "go1.40.0" },
    struct { need: string, list: [string], out: string } { need: "1.40", list: rel2, out: "go1.40.2" },
    struct { need: string, list: [string], out: string } { need: "1.40", list: rel_rc, out: "go1.40.2" },
    struct { need: string, list: [string], out: string } { need: "1.40.1", list: rel0, out: "" },
    struct { need: string, list: [string], out: string } { need: "1.40.1", list: rel2, out: "go1.40.2" },
    struct { need: string, list: [string], out: string } { need: "1.40.1", list: rel_rc, out: "go1.40.2" },
    struct { need: string, list: [string], out: string } { need: "1.41", list: rel0, out: "" },
    struct { need: string, list: [string], out: string } { need: "1.41", list: rel2, out: "" },
    struct { need: string, list: [string], out: string } { need: "1.41", list: rel_rc, out: "go1.41rc1" },
    struct { need: string, list: [string], out: string } { need: "1.41.0", list: rel0, out: "" },
    struct { need: string, list: [string], out: string } { need: "1.41.0", list: rel2, out: "" },
    struct { need: string, list: [string], out: string } { need: "1.41.0", list: rel_rc, out: "" },
    struct { need: string, list: [string], out: string } { need: "1.40", list: nil, out: "" }
]
