// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/cache/hash_test.go
module cache

import fmt
import os
import testing

export function test_hash(mutable t: &testing::T) {
    let old_salt = hash_salt
    hash_salt = nil
    defer function() {
        hash_salt = old_salt
    }()
    let mutable h = new_hash("alice")
    h.write("hello world" as [byte])
    let sum = fmt::sprintf("%x", h.sum())
    let want = "b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9"
    if sum != want {
        t.common.errorf("hash(hello world) = %v, want %v", sum, want)
    }
}

export function test_hash_file(mutable t: &testing::T) {
    let (mutable f, mutable err) = os::create_temp("", "cmd-go-test-")
    if err != nil {
        t.common.fatal(err)
    }
    let name = f.name()
    fmt::fprintf(f, "hello world")
    defer os::remove(name)
    {
        let err = f.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable h: ActionID = ActionID::zero()
    (h, err) = file_hash(name)
    if err != nil {
        t.common.fatal(err)
    }
    let sum = fmt::sprintf("%x", h)
    let want = "b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9"
    if sum != want {
        t.common.errorf("hash(hello world) = %v, want %v", sum, want)
    }
}
