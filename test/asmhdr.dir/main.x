// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/asmhdr.dir/main.x
module main

import unsafe

const SMALL_INT = 42

// For bigInt, we use a value that's too big for an int64, but still
// fits in uint64. go/constant uses a different representation for
// values larger than int64, but the cmd/asm parser can't parse
// anything bigger than a uint64.
const BIG_INT = 0xffffffffffffffff

const STRING_VAL = "test"

const LONG_STRING_VAL = "this_is_a_string_constant_longer_than_seventy_characters_which_used_to_fail_see_issue_50253"

let mutable small_int_asm: int64

let mutable big_int_asm: uint64

let mutable string_asm: [byte; STRING_VAL.length()]

let mutable long_string_asm: [byte; LONG_STRING_VAL.length()]

struct Typ {
    a: uint64,
    b: [uint8; 100],
    c: uint8,
}

let mutable typ_size: uint64

let mutable typ_a: uint64

let mutable typ_b: uint64

let mutable typ_c: uint64

function main() {
    if SMALL_INT != small_int_asm {
        println("smallInt", SMALL_INT, "!=", small_int_asm)
    }
    if BIG_INT != big_int_asm {
        println("bigInt", BIG_INT as uint64, "!=", big_int_asm)
    }
    if STRING_VAL != string_asm[..] as string {
        println("stringVal", STRING_VAL, "!=", string_asm[..] as string)
    }
    if LONG_STRING_VAL != long_string_asm[..] as string {
        println("longStringVal", LONG_STRING_VAL, "!=", long_string_asm[..] as string)
    }
    {
        let want = unsafe::sizeof(Typ {})
        if want != typ_size as uintptr {
            println("typSize", want, "!=", typ_size)
        }
    }
    {
        let want = unsafe::offsetof(Typ {}.a)
        if want != typ_a as uintptr {
            println("typA", want, "!=", typ_a)
        }
    }
    {
        let want = unsafe::offsetof(Typ {}.b)
        if want != typ_b as uintptr {
            println("typB", want, "!=", typ_b)
        }
    }
    {
        let want = unsafe::offsetof(Typ {}.c)
        if want != typ_c as uintptr {
            println("typC", want, "!=", typ_c)
        }
    }
}
