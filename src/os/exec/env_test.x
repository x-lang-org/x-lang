// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec/env_test.go
module exec

import slices
import testing

export function test_dedup_env(mutable t: &testing::T) {
    t.parallel()
    let tests: [struct { no_case: boolean, nul_ok: boolean, in: [string], want: [string], want_err: boolean }] = [
        struct { no_case: boolean, nul_ok: boolean, in: [string], want: [string], want_err: boolean } { no_case: true, in: ["k1=v1", "k2=v2", "K1=v3"], want: ["k2=v2", "K1=v3"] },
        struct { no_case: boolean, nul_ok: boolean, in: [string], want: [string], want_err: boolean } { no_case: false, in: ["k1=v1", "K1=V2", "k1=v3"], want: ["K1=V2", "k1=v3"] },
        struct { no_case: boolean, nul_ok: boolean, in: [string], want: [string], want_err: boolean } { in: ["=a", "=b", "foo", "bar"], want: ["=b", "foo", "bar"] },
        struct { no_case: boolean, nul_ok: boolean, in: [string], want: [string], want_err: boolean } { no_case: true, in: ["=C:=C:\\golang", "=D:=D:\\tmp", "=D:=D:\\"], want: ["=C:=C:\\golang", "=D:=D:\\"] },
        struct { no_case: boolean, nul_ok: boolean, in: [string], want: [string], want_err: boolean } { in: ["dodgy", "entries"], want: ["dodgy", "entries"] },
        struct { no_case: boolean, nul_ok: boolean, in: [string], want: [string], want_err: boolean } { in: ["A=a\x00b", "B=b", "C\x00C=c"], want: ["B=b"], want_err: true },
        struct { no_case: boolean, nul_ok: boolean, in: [string], want: [string], want_err: boolean } { nul_ok: true, in: ["path=one\x00two"], want: ["path=one\x00two"] }
    ]
    for tt in tests {
        let (got, err) = dedup_env_case(tt.no_case, tt.nul_ok, tt.in)
        if not slices::equal(got, tt.want) or (err != nil) != tt.want_err {
            t.common.errorf("Dedup(%v, %q) = %q, %v; want %q, error:%v", tt.no_case, tt.in, got, err, tt.want, tt.want_err)
        }
    }
}
