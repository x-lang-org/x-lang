// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/link_test.go
module obj

import testing

export function test_is_go_type(mutable t: &testing::T) {
    for tc in [
        struct { name: string, want: boolean } { name: "type:int", want: true },
        struct { name: string, want: boolean } { name: "type:main.Info", want: true },
        struct { name: string, want: boolean } { name: "type:*main.Info", want: true },
        struct { name: string, want: boolean } { name: "type:.eqfunc.EE", want: false },
        struct { name: string, want: boolean } { name: "type:.hashfunc.8", want: false },
        struct { name: string, want: boolean } { name: "type:.namedata.foo", want: false },
        struct { name: string, want: boolean } { name: "type:", want: false },
        struct { name: string, want: boolean } { name: "type", want: false },
        struct { name: string, want: boolean } { name: "go:itab.main.T,main.I", want: false },
        struct { name: string, want: boolean } { name: "main.f", want: false },
        struct { name: string, want: boolean } { name: "", want: false }
    ] {
        let mutable s = &LSym { name: tc.name }
        {
            let got = s.is_go_type()
            if got != tc.want {
                t.common.errorf("(&LSym{Name: %q}).IsGoType() = %v, want %v", tc.name, got, tc.want)
            }
        }
    }
}
