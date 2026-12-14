// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unique/clone_test.go
module unique

import internal.abi
import internal.goarch
import reflect
import testing

export function test_make_clone_seq(t: &testing::T) {
    test_clone_seq<TestString>(t, c_seq(0))
    test_clone_seq<TestIntArray>(t, c_seq())
    test_clone_seq<TestEface>(t, c_seq())
    test_clone_seq<TestStringArray>(t, c_seq(0, 2 * goarch::PTR_SIZE, 4 * goarch::PTR_SIZE))
    test_clone_seq<TestStringStruct>(t, c_seq(0))
    test_clone_seq<TestStringStructArrayStruct>(t, c_seq(0, 2 * goarch::PTR_SIZE))
    test_clone_seq<TestStruct>(t, c_seq(8))
}

function c_seq(string_offsets: [uintptr]...) -> CloneSeq {
    return CloneSeq { string_offsets: string_offsets }
}

function test_clone_seq<T>(mutable t: &testing::T, want: CloneSeq) {
    let typ_name = reflect::type_for<T>().name()
    let typ = abi::type_for<T>()
    t.run(typ_name, function(mutable t: &testing::T) {
        let got = make_clone_seq(typ)
        if not reflect::deep_equal(got, want) {
            t.common.errorf("unexpected cloneSeq for type %s: got %#v, want %#v", typ_name, got, want)
        }
    })
}
