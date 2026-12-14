// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modload/mvs_test.go
module modload

import testing

export function test_reqs_max(mutable t: &testing::T) {
    struct TestCase {
        a: string,
        b: string,
        want: string,
    }
    let mutable reqs = &MvsReqs {}
    for tc in [
        TestCase { a: "v0.1.0", b: "v0.2.0", want: "v0.2.0" },
        TestCase { a: "v0.2.0", b: "v0.1.0", want: "v0.2.0" },
        TestCase { a: "", b: "v0.1.0", want: "" }, TestCase { a: "v0.1.0", b: "", want: "" },
        TestCase { a: "none", b: "v0.1.0", want: "v0.1.0" },
        TestCase { a: "v0.1.0", b: "none", want: "v0.1.0" },
        TestCase { a: "none", b: "", want: "" }, TestCase { a: "", b: "none", want: "" }
    ] {
        let max = reqs.max("", tc.a, tc.b)
        if max != tc.want {
            t.common.errorf("(%T).Max(%q, %q) = %q; want %q", reqs, tc.a, tc.b, max, tc.want)
        }
    }
}
