// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/func_test.go
module ir

import testing

export function test_split_pkg(mutable t: &testing::T) {
    let tests: [struct { in: string, pkg: string, sym: string }] = [
        struct { in: string, pkg: string, sym: string } { in: "foo.Bar", pkg: "foo", sym: "Bar" },
        struct { in: string, pkg: string, sym: string } { in: "foo/bar.Baz", pkg: "foo/bar", sym: "Baz" },
        struct { in: string, pkg: string, sym: string } { in: "memeqbody", pkg: "", sym: "memeqbody" },
        struct { in: string, pkg: string, sym: string } { in: "example%2ecom.Bar", pkg: "example%2ecom", sym: "Bar" },
        struct { in: string, pkg: string, sym: string } { in: "foo.Bar[sync/atomic.Uint64]", pkg: "foo", sym: "Bar[sync/atomic.Uint64]" },
        struct { in: string, pkg: string, sym: string } { in: "example%2ecom.Bar[sync/atomic.Uint64]", pkg: "example%2ecom", sym: "Bar[sync/atomic.Uint64]" },
        struct { in: string, pkg: string, sym: string } { in: "gopkg.in/yaml%2ev3.Bar[sync/atomic.Uint64]", pkg: "gopkg.in/yaml%2ev3", sym: "Bar[sync/atomic.Uint64]" },
        struct { in: string, pkg: string, sym: string } { in: "foo.Bar[go.shape.struct { sync/atomic._ sync/atomic.noCopy; sync/atomic._ sync/atomic.align64; sync/atomic.v uint64 }]", pkg: "foo", sym: "Bar[go.shape.struct { sync/atomic._ sync/atomic.noCopy; sync/atomic._ sync/atomic.align64; sync/atomic.v uint64 }]" },
        struct { in: string, pkg: string, sym: string } { in: "example%2ecom.Bar[go.shape.struct { sync/atomic._ sync/atomic.noCopy; sync/atomic._ sync/atomic.align64; sync/atomic.v uint64 }]", pkg: "example%2ecom", sym: "Bar[go.shape.struct { sync/atomic._ sync/atomic.noCopy; sync/atomic._ sync/atomic.align64; sync/atomic.v uint64 }]" },
        struct { in: string, pkg: string, sym: string } { in: "gopkg.in/yaml%2ev3.Bar[go.shape.struct { sync/atomic._ sync/atomic.noCopy; sync/atomic._ sync/atomic.align64; sync/atomic.v uint64 }]", pkg: "gopkg.in/yaml%2ev3", sym: "Bar[go.shape.struct { sync/atomic._ sync/atomic.noCopy; sync/atomic._ sync/atomic.align64; sync/atomic.v uint64 }]" }
    ]
    for tc in tests {
        t.run(tc.in, function(mutable t: &testing::T) {
            let (pkg, sym) = split_pkg(tc.in)
            if pkg != tc.pkg {
                t.common.errorf("splitPkg(%q) got pkg %q want %q", tc.in, pkg, tc.pkg)
            }
            if sym != tc.sym {
                t.common.errorf("splitPkg(%q) got sym %q want %q", tc.in, sym, tc.sym)
            }
        })
    }
}
