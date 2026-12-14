// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/fold_test.go
module json

import bytes
import testing

export function fuzz_equal_fold(mutable f: &testing::F) {
    for ss in [
        ["", ""], ["123abc", "123ABC"], ["αβδ", "ΑΒΔ"], ["abc", "xyz"], ["abc", "XYZ"],
        ["1", "2"], ["hello, world!", "hello, world!"], ["hello, world!", "Hello, World!"],
        ["hello, world!", "HELLO, WORLD!"], ["hello, world!", "jello, world!"],
        ["γειά, κόσμε!", "γειά, κόσμε!"],
        ["γειά, κόσμε!", "Γειά, Κόσμε!"],
        ["γειά, κόσμε!", "ΓΕΙΆ, ΚΌΣΜΕ!"],
        ["γειά, κόσμε!", "ΛΕΙΆ, ΚΌΣΜΕ!"], ["AESKey", "aesKey"],
        ["AESKEY", "aes_key"], ["aes_key", "AES_KEY"], ["AES_KEY", "aes-key"],
        ["aes-key", "AES-KEY"], ["AES-KEY", "aesKey"], ["aesKey", "AesKey"], ["AesKey", "AESKey"],
        ["AESKey", "aeskey"], ["DESKey", "aeskey"], ["AES Key", "aeskey"]
    ] {
        f.add(ss[0] as [byte], ss[1] as [byte])
    }
    let equal_fold = function(x: [byte], y: [byte]) -> boolean {
        return fold_name(x) as string == fold_name(y) as string
    }
    f.fuzz(function(mutable t: &testing::T, x: [byte], y: [byte]) {
        let got = equal_fold(x, y)
        let want = bytes::equal_fold(x, y)
        if got != want {
            t.common.errorf("equalFold(%q, %q) = %v, want %v", x, y, got, want)
        }
    })
}
