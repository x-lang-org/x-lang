// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import runtime
import testing

let mutable data1: [int32; 26]

let mutable data2: [int64; 26]

function init() {
    {
        let mutable i = 0
        while i < 26 {
            data2[i] = 0x100000000
            i += 1
        }
    }
}

function foo() -> int32 {
    let mutable a_1: int32 = 0
    let mutable b_1: int32 = 0
    let mutable c: int32 = 0
    let mutable d: int32 = 0
    let mutable e: int32 = 0
    let mutable f: int32 = 0
    let mutable g_1: int32 = 0
    let mutable h_1: int32 = 0
    let mutable i: int32 = 0
    let mutable j: int32 = 0
    let mutable k: int32 = 0
    let mutable l: int32 = 0
    let mutable m: int32 = 0
    let mutable n: int32 = 0
    let mutable o: int32 = 0
    let mutable p: int32 = 0
    let mutable q: int32 = 0
    let mutable r: int32 = 0
    let mutable s_1: int32 = 0
    let mutable t: int32 = 0
    let mutable u_1: int32 = 0
    let mutable v: int32 = 0
    let mutable w: int32 = 0
    let mutable x: int32 = 0
    let mutable y: int32 = 0
    let mutable z: int32 = 0
    if always {
        a_1 = data1[0]
        b_1 = data1[1]
        c = data1[2]
        d = data1[3]
        e = data1[4]
        f = data1[5]
        g_1 = data1[6]
        h_1 = data1[7]
        i = data1[8]
        j = data1[9]
        k = data1[10]
        l = data1[11]
        m = data1[12]
        n = data1[13]
        o = data1[14]
        p = data1[15]
        q = data1[16]
        r = data1[17]
        s_1 = data1[18]
        t = data1[19]
        u_1 = data1[20]
        v = data1[21]
        w = data1[22]
        x = data1[23]
        y = data1[24]
        z = data1[25]
    } else {
        a_1 = (data2[0] as int32)
        b_1 = (data2[1] as int32)
        c = (data2[2] as int32)
        d = (data2[3] as int32)
        e = (data2[4] as int32)
        f = (data2[5] as int32)
        g_1 = (data2[6] as int32)
        h_1 = (data2[7] as int32)
        i = (data2[8] as int32)
        j = (data2[9] as int32)
        k = (data2[10] as int32)
        l = (data2[11] as int32)
        m = (data2[12] as int32)
        n = (data2[13] as int32)
        o = (data2[14] as int32)
        p = (data2[15] as int32)
        q = (data2[16] as int32)
        r = (data2[17] as int32)
        s_1 = (data2[18] as int32)
        t = (data2[19] as int32)
        u_1 = (data2[20] as int32)
        v = (data2[21] as int32)
        w = (data2[22] as int32)
        x = (data2[23] as int32)
        y = (data2[24] as int32)
        z = (data2[25] as int32)
    }
    runtime::gosched()
    return ((((((((((((((((((((((((a_1 + b_1) + c) + d) + e) + f) + g_1) + h_1) + i) + j) + k) + l) + m) + n) + o) + p) + q) + r) + s_1) + t) + u_1) + v) + w) + x) + y) + z
}

export function test_phi(mutable t: &testing::T) {
    let mutable want = (0 as int32)
    let mutable got = foo()
    if got != want {
        t.fatalf("want %d, got %d\n", want, got)
    }
}
