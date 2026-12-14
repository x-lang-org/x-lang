// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/pcg.go
module fuzz

import math.bits
import os
import strconv
import strings
import sync.atomic
import time

interface MutatorRand {
    private function uint32() -> uint32
    private function intn(_: integer) -> integer
    private function uint32n(_: uint32) -> uint32
    private function bool() -> boolean
    private function save(rand_state: &uint64, rand_inc: &uint64)
    private function restore(rand_state: uint64, rand_inc: uint64)
}

let mutable global_inc: atomic::Uint64

const MULTIPLIER: uint64 = 6364136223846793005

// PcgRand is a PRNG. It should not be copied or shared. No Rand methods are
// concurrency safe.
struct PcgRand {
    no_copy: NoCopy,
    state: uint64,
    inc: uint64,
}

function godebug_seed() -> &integer {
    let debug = strings::split(os::getenv("GODEBUG"), ",")
    for f in debug {
        if strings::has_prefix(f, "fuzzseed=") {
            let (mutable seed, err) = strconv::atoi(strings::trim_prefix(f, "fuzzseed="))
            if err != nil {
                panic("malformed fuzzseed")
            }
            return &seed
        }
    }
    return nil
}

// new_pcg_rand generates a new, seeded Rand, ready for use.
function new_pcg_rand() -> &PcgRand {
    let mutable r = &PcgRand {}
    let mutable now = time::now().unix_nano() as uint64
    {
        let seed = godebug_seed()
        if seed != nil {
            now = (*seed) as uint64
        }
    }
    let inc = global_inc.add(1)
    r.state = now
    r.inc = (inc << 1) | 1
    r.step()
    r.state += now
    r.step()
    return r
}

function (mutable r: &PcgRand).step() {
    r.state *= MULTIPLIER
    r.state += r.inc
}

function (r: &PcgRand).save(mutable rand_state: &uint64, mutable rand_inc: &uint64) {
    *rand_state = r.state
    *rand_inc = r.inc
}

function (mutable r: &PcgRand).restore(rand_state: uint64, rand_inc: uint64) {
    r.state = rand_state
    r.inc = rand_inc
}

// PcgRand.uint32 returns a pseudo-random uint32.
function (mutable r: &PcgRand).uint32() -> uint32 {
    let x = r.state
    r.step()
    return bits::rotate_left32((((x >> 18) ^ x) >> 27) as uint32, -((x >> 59) as integer))
}

// PcgRand.intn returns a pseudo-random number in [0, n).
// n must fit in a uint32.
function (mutable r: &PcgRand).intn(n: integer) -> integer {
    if n as uint32 as integer != n {
        panic("large Intn")
    }
    return r.uint32n(n as uint32) as integer
}

// PcgRand.uint32n returns a pseudo-random number in [0, n).
// For implementation details, see:
// https://lemire.me/blog/2016/06/27/a-fast-alternative-to-the-modulo-reduction
// https://lemire.me/blog/2016/06/30/fast-random-shuffling
function (mutable r: &PcgRand).uint32n(n: uint32) -> uint32 {
    let mutable v = r.uint32()
    let mutable prod = (v as uint64) * (n as uint64)
    let mutable low = prod as uint32
    if low < n {
        let thresh = ((-(n as int32)) as uint32) % n
        while low < thresh {
            v = r.uint32()
            prod = (v as uint64) * (n as uint64)
            low = prod as uint32
        }
    }
    return (prod >> 32) as uint32
}

// PcgRand.bool generates a random bool.
function (mutable r: &PcgRand).bool() -> boolean {
    return r.uint32() & 1 == 0
}

// NoCopy may be embedded into structs which must not be copied
// after the first use.
// See https://golang.org/issues/8005#issuecomment-190753527
// for details.
struct NoCopy {}

// NoCopy.lock is a no-op used by -copylocks checker from `go vet`.
export function (&NoCopy).lock() {
}

export function (&NoCopy).unlock() {
}
