// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/sysrand/rand_plan9.go
module sysrand

import internal.byteorder
import internal.chacha8rand
import io
import os
import sync

const RANDOM_DEVICE = "/dev/random"

let mutable mu = sync::Mutex {}

let mutable seeded = sync::Once {}

let mutable seed_err: Error = nil

let mutable state = chacha8rand::State {}

function read_inner(mutable b: [byte]) -> Error {
    seeded.do(function() {
        let (mutable entropy, mutable err) = os::open(RANDOM_DEVICE)
        if err != nil {
            seed_err = err
            return
        }
        defer entropy.close()
        let seed: [byte; 32] = ([byte; 32])::zero()
        (_, err) = io::read_full(entropy, seed[..])
        if err != nil {
            seed_err = err
            return
        }
        state.init(seed)
    })
    if seed_err != nil {
        return seed_err
    }
    mu.lock()
    defer mu.unlock()
    while b.length() >= 8 {
        {
            let (x, ok) = state.next()
            if ok {
                byteorder::be_put_uint64(b, x)
                b = b[8..]
            } else {
                state.refill()
            }
        }
    }
    while b.length() > 0 {
        {
            let (x, ok) = state.next()
            if ok {
                let buf: [byte; 8] = ([byte; 8])::zero()
                byteorder::be_put_uint64(buf[..], x)
                let n = b.copy_from(buf[..])
                b = b[n..]
            } else {
                state.refill()
            }
        }
    }
    state.reseed()
    return nil
}
