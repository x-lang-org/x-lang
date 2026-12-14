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
        ([string; 2]) { "", "" }, ([string; 2]) { "123abc", "123ABC" },
        ([string; 2]) { "αβδ", "ΑΒΔ" }, ([string; 2]) { "abc", "xyz" },
        ([string; 2]) { "abc", "XYZ" }, ([string; 2]) { "1", "2" },
        ([string; 2]) { "hello, world!", "hello, world!" },
        ([string; 2]) { "hello, world!", "Hello, World!" },
        ([string; 2]) { "hello, world!", "HELLO, WORLD!" },
        ([string; 2]) { "hello, world!", "jello, world!" },
        ([string; 2]) { "γειά, κόσμε!", "γειά, κόσμε!" },
        ([string; 2]) { "γειά, κόσμε!", "Γειά, Κόσμε!" },
        ([string; 2]) { "γειά, κόσμε!", "ΓΕΙΆ, ΚΌΣΜΕ!" },
        ([string; 2]) { "γειά, κόσμε!", "ΛΕΙΆ, ΚΌΣΜΕ!" },
        ([string; 2]) { "AESKey", "aesKey" }, ([string; 2]) { "AESKEY", "aes_key" },
        ([string; 2]) { "aes_key", "AES_KEY" }, ([string; 2]) { "AES_KEY", "aes-key" },
        ([string; 2]) { "aes-key", "AES-KEY" }, ([string; 2]) { "AES-KEY", "aesKey" },
        ([string; 2]) { "aesKey", "AesKey" }, ([string; 2]) { "AesKey", "AESKey" },
        ([string; 2]) { "AESKey", "aeskey" }, ([string; 2]) { "DESKey", "aeskey" },
        ([string; 2]) { "AES Key", "aeskey" }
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
            t.errorf("equalFold(%q, %q) = %v, want %v", x, y, got, want)
        }
    })
}
