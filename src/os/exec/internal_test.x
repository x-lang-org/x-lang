// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec/internal_test.go
module exec

import io
import testing

export function test_prefix_suffix_saver(mutable t: &testing::T) {
    let tests: [struct { export n: integer, writes: [string], want: string }] = [
        struct { export n: integer, writes: [string], want: string } { n: 2, writes: nil, want: "" },
        struct { export n: integer, writes: [string], want: string } { n: 2, writes: ["a"], want: "a" },
        struct { export n: integer, writes: [string], want: string } { n: 2, writes: ["abc", "d"], want: "abcd" },
        struct { export n: integer, writes: [string], want: string } { n: 2, writes: ["abc", "d", "e"], want: "ab\n... omitting 1 bytes ...\nde" },
        struct { export n: integer, writes: [string], want: string } { n: 2, writes: ["ab______________________yz"], want: "ab\n... omitting 22 bytes ...\nyz" },
        struct { export n: integer, writes: [string], want: string } { n: 2, writes: ["ab_______________________y", "z"], want: "ab\n... omitting 23 bytes ...\nyz" }
    ]
    for (i, tt) in tests {
        let mutable w = &PrefixSuffixSaver { n: tt.n }
        for s in tt.writes {
            let (n, err) = io::write_string(w, s)
            if err != nil or n != s.length() {
                t.common.errorf("%d. WriteString(%q) = %v, %v; want %v, %v", i, s, n, err, s.length(), nil)
            }
        }
        {
            let got = w.bytes() as string
            if got != tt.want {
                t.common.errorf("%d. Bytes = %q; want %q", i, got, tt.want)
            }
        }
    }
}
