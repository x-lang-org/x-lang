// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/sha256/example_test.go
module sha256_test

import crypto.sha256
import fmt
import io
import log
import os

export function example_sum256() {
    let sum = sha256::sum256("hello world\n" as [byte])
    fmt::printf("%x", sum)
}

export function example_new() {
    let h = sha256::new()
    h.write("hello world\n" as [byte])
    fmt::printf("%x", h.sum(nil))
}

export function example_new_file() {
    let (mutable f, err) = os::open("file.txt")
    if err != nil {
        log::fatal(err)
    }
    defer f.close()
    let h = sha256::new()
    {
        let (_, err) = io::copy(h, f)
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::printf("%x", h.sum(nil))
}
