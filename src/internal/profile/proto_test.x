// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/profile/proto_test.go
module profile

import slices
import testing

export function test_packed_encoding(mutable t: &testing::T) {
    struct Testcase {
        uint64s: [uint64],
        int64s: [int64],
        encoded: [byte],
    }
    for (i, tc) in [Testcase { uint64s: [0, 1, 10, 100, 1000, 10000], int64s: [1000, 0, 1000], encoded: [10, 8, 0, 1, 10, 100, 232, 7, 144, 78, 18, 5, 232, 7, 0, 232, 7] }, Testcase { uint64s: [10000], int64s: nil, encoded: [8, 144, 78] }, Testcase { uint64s: nil, int64s: [-10000], encoded: [16, 240, 177, 255, 255, 255, 255, 255, 255, 255, 1] }] {
        let source = &PackedInts { uint64s: tc.uint64s, int64s: tc.int64s }
        {
            let got = marshal(source)
            let want = tc.encoded
            if not slices::equal(got, want) {
                t.common.errorf("failed encode %d, got %v, want %v", i, got, want)
            }
        }
        let dest = &PackedInts {}
        {
            let err = unmarshal(tc.encoded, dest)
            if err != nil {
                t.common.errorf("failed decode %d: %v", i, err)
                continue
            }
        }
        {
            let got = dest.uint64s
            let want = tc.uint64s
            if not slices::equal(got, want) {
                t.common.errorf("failed decode uint64s %d, got %v, want %v", i, got, want)
            }
        }
        {
            let got = dest.int64s
            let want = tc.int64s
            if not slices::equal(got, want) {
                t.common.errorf("failed decode int64s %d, got %v, want %v", i, got, want)
            }
        }
    }
}

struct PackedInts {
    uint64s: [uint64],
    int64s: [int64],
}

function (u: &PackedInts).decoder() -> [Decoder] {
    return [nil, function(b: &Buffer, m: Message) -> Error {
        return decode_uint64s(b, &(assert_as<&PackedInts>(m)).uint64s)
    }, function(b: &Buffer, m: Message) -> Error {
        return decode_int64s(b, &(assert_as<&PackedInts>(m)).int64s)
    }]
}

function (u: &PackedInts).encode(b: &Buffer) {
    encode_uint64s(b, 1, u.uint64s)
    encode_int64s(b, 2, u.int64s)
}
