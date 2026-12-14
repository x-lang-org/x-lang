// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test maps, almost exhaustively.
// Complexity (linearity) test is in maplinear.go.

// X 0.0.1 — test/map.x
module main

import fmt
import math
import strconv

const COUNT = 100

export function p(a: [string]) -> string {
    let mutable s = "{"
    {
        let mutable i = 0
        while i < a.length() {
            if i > 0 {
                s += ","
            }
            s += "\"" + a[i] + "\""
            i += 1
        }
    }
    s += "}"
    return s
}

function main() {
    testbasic()
    testfloat()
    testnan()
}

function testbasic() {
    let mlit = { "0": 0, "1": 1, "2": 2, "3": 3, "4": 4 }
    {
        let mutable i = 0
        while i < mlit.length() {
            let s = [(i as byte) + '0'] as string
            if mlit[s] != i {
                panic(fmt::sprintf("mlit[%s] = %d\n", s, mlit[s]))
            }
            i += 1
        }
    }
    let mutable mib = ({integer: boolean})::new()
    let mutable mii = ({integer: integer})::new()
    let mutable mfi = ({float32: integer})::new()
    let mutable mif = ({integer: float32})::new()
    let mutable msi = ({string: integer})::new()
    let mutable mis = ({integer: string})::new()
    let mutable mss = ({string: string})::new()
    let mutable mspa = ({string: [string]})::new()
    struct T {
        i: int64,
        f: float32,
    }
    let mutable mip_t = ({integer: &T})::new()
    let mutable mp_ti = ({&T: integer})::new()
    let mutable mit = ({integer: T})::new()
    type M = {integer: integer}
    let mutable mip_m = ({integer: M})::new()
    let mutable ap_t: [&T; 2 * COUNT] = ([&T; 200])::zero()
    {
        let mutable i = 0
        while i < COUNT {
            let s = strconv::itoa(i)
            let s10 = strconv::itoa(i * 10)
            let f = i as float32
            let t = T { i: i as int64, f: f }
            ap_t[i] = &T {}
            ap_t[i].i = i as int64
            ap_t[i].f = f
            ap_t[2 * i] = &T {}
            ap_t[2 * i].i = i as int64
            ap_t[2 * i].f = f
            let m = { i: i + 1 }
            mib[i] = i != 0
            mii[i] = 10 * i
            mfi[i as float32] = 10 * i
            mif[i] = 10.0 * f
            mis[i] = s
            msi[s] = i
            mss[s] = s10
            mss[s] = s10
            let mutable as = ([string])::with_length(2)
            as[0] = s10
            as[1] = s10
            mspa[s] = as
            mip_t[i] = ap_t[i]
            mp_ti[ap_t[i]] = i
            mip_m[i] = m
            mit[i] = t
            i += 1
        }
    }
    if mib.length() != COUNT {
        panic(fmt::sprintf("len(mib) = %d\n", mib.length()))
    }
    if mii.length() != COUNT {
        panic(fmt::sprintf("len(mii) = %d\n", mii.length()))
    }
    if mfi.length() != COUNT {
        panic(fmt::sprintf("len(mfi) = %d\n", mfi.length()))
    }
    if mif.length() != COUNT {
        panic(fmt::sprintf("len(mif) = %d\n", mif.length()))
    }
    if msi.length() != COUNT {
        panic(fmt::sprintf("len(msi) = %d\n", msi.length()))
    }
    if mis.length() != COUNT {
        panic(fmt::sprintf("len(mis) = %d\n", mis.length()))
    }
    if mss.length() != COUNT {
        panic(fmt::sprintf("len(mss) = %d\n", mss.length()))
    }
    if mspa.length() != COUNT {
        panic(fmt::sprintf("len(mspa) = %d\n", mspa.length()))
    }
    if mip_t.length() != COUNT {
        panic(fmt::sprintf("len(mipT) = %d\n", mip_t.length()))
    }
    if mp_ti.length() != COUNT {
        panic(fmt::sprintf("len(mpTi) = %d\n", mp_ti.length()))
    }
    if mip_m.length() != COUNT {
        panic(fmt::sprintf("len(mipM) = %d\n", mip_m.length()))
    }
    if mit.length() != COUNT {
        panic(fmt::sprintf("len(mit) = %d\n", mit.length()))
    }
    {
        let mutable i = 0
        while i < COUNT {
            let s = strconv::itoa(i)
            let s10 = strconv::itoa(i * 10)
            let f = i as float32
            if mib[i] != (i != 0) {
                panic(fmt::sprintf("mib[%d] = %t\n", i, mib[i]))
            }
            if mii[i] != 10 * i {
                panic(fmt::sprintf("mii[%d] = %d\n", i, mii[i]))
            }
            if mfi[f] != 10 * i {
                panic(fmt::sprintf("mfi[%d] = %d\n", i, mfi[f]))
            }
            if mif[i] != 10.0 * f {
                panic(fmt::sprintf("mif[%d] = %g\n", i, mif[i]))
            }
            if mis[i] != s {
                panic(fmt::sprintf("mis[%d] = %s\n", i, mis[i]))
            }
            if msi[s] != i {
                panic(fmt::sprintf("msi[%s] = %d\n", s, msi[s]))
            }
            if mss[s] != s10 {
                panic(fmt::sprintf("mss[%s] = %g\n", s, mss[s]))
            }
            {
                let mutable j = 0
                while j < mspa[s].length() {
                    if mspa[s][j] != s10 {
                        panic(fmt::sprintf("mspa[%s][%d] = %s\n", s, j, mspa[s][j]))
                    }
                    j += 1
                }
            }
            if mip_t[i].i != i as int64 or mip_t[i].f != f {
                panic(fmt::sprintf("mipT[%d] = %v\n", i, mip_t[i]))
            }
            if mp_ti[ap_t[i]] != i {
                panic(fmt::sprintf("mpTi[apT[%d]] = %d\n", i, mp_ti[ap_t[i]]))
            }
            if mip_m[i][i] != i + 1 {
                panic(fmt::sprintf("mipM[%d][%d] = %d\n", i, i, mip_m[i][i]))
            }
            if mit[i].i != i as int64 or mit[i].f != f {
                panic(fmt::sprintf("mit[%d] = {%d %g}\n", i, mit[i].i, mit[i].f))
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < COUNT {
            let s = strconv::itoa(i)
            let f = i as float32
            {
                let (_, mutable b) = mib[i]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: mib[%d]\n", i))
                }
                (_, b) = mib[i]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: mib[%d]\n", i))
                }
            }
            {
                let (_, mutable b) = mii[i]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: mii[%d]\n", i))
                }
                (_, b) = mii[i]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: mii[%d]\n", i))
                }
            }
            {
                let (_, mutable b) = mfi[f]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: mfi[%d]\n", i))
                }
                (_, b) = mfi[f]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: mfi[%d]\n", i))
                }
            }
            {
                let (_, mutable b) = mif[i]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: mif[%d]\n", i))
                }
                (_, b) = mif[i]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: mif[%d]\n", i))
                }
            }
            {
                let (_, mutable b) = mis[i]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: mis[%d]\n", i))
                }
                (_, b) = mis[i]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: mis[%d]\n", i))
                }
            }
            {
                let (_, mutable b) = msi[s]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: msi[%d]\n", i))
                }
                (_, b) = msi[s]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: msi[%d]\n", i))
                }
            }
            {
                let (_, mutable b) = mss[s]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: mss[%d]\n", i))
                }
                (_, b) = mss[s]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: mss[%d]\n", i))
                }
            }
            {
                let (_, mutable b) = mspa[s]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: mspa[%d]\n", i))
                }
                (_, b) = mspa[s]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: mspa[%d]\n", i))
                }
            }
            {
                let (_, mutable b) = mip_t[i]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: mipT[%d]\n", i))
                }
                (_, b) = mip_t[i]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: mipT[%d]\n", i))
                }
            }
            {
                let (_, mutable b) = mp_ti[ap_t[i]]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: mpTi[apT[%d]]\n", i))
                }
                (_, b) = mp_ti[ap_t[i]]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: mpTi[apT[%d]]\n", i))
                }
            }
            {
                let (_, mutable b) = mip_m[i]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: mipM[%d]\n", i))
                }
                (_, b) = mip_m[i]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: mipM[%d]\n", i))
                }
            }
            {
                let (_, mutable b) = mit[i]
                if not b {
                    panic(fmt::sprintf("tuple existence decl: mit[%d]\n", i))
                }
                (_, b) = mit[i]
                if not b {
                    panic(fmt::sprintf("tuple existence assign: mit[%d]\n", i))
                }
            }
            i += 1
        }
    }
    {
        let mutable i = COUNT
        while i < 2 * COUNT {
            let s = strconv::itoa(i)
            let f = i as float32
            {
                let (_, mutable b) = mib[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: mib[%d]", i))
                }
                (_, b) = mib[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: mib[%d]", i))
                }
            }
            {
                let (_, mutable b) = mii[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: mii[%d]", i))
                }
                (_, b) = mii[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: mii[%d]", i))
                }
            }
            {
                let (_, mutable b) = mfi[f]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: mfi[%d]", i))
                }
                (_, b) = mfi[f]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: mfi[%d]", i))
                }
            }
            {
                let (_, mutable b) = mif[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: mif[%d]", i))
                }
                (_, b) = mif[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: mif[%d]", i))
                }
            }
            {
                let (_, mutable b) = mis[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: mis[%d]", i))
                }
                (_, b) = mis[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: mis[%d]", i))
                }
            }
            {
                let (_, mutable b) = msi[s]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: msi[%d]", i))
                }
                (_, b) = msi[s]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: msi[%d]", i))
                }
            }
            {
                let (_, mutable b) = mss[s]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: mss[%d]", i))
                }
                (_, b) = mss[s]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: mss[%d]", i))
                }
            }
            {
                let (_, mutable b) = mspa[s]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: mspa[%d]", i))
                }
                (_, b) = mspa[s]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: mspa[%d]", i))
                }
            }
            {
                let (_, mutable b) = mip_t[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: mipT[%d]", i))
                }
                (_, b) = mip_t[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: mipT[%d]", i))
                }
            }
            {
                let (_, mutable b) = mp_ti[ap_t[i]]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: mpTi[apT[%d]]", i))
                }
                (_, b) = mp_ti[ap_t[i]]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: mpTi[apT[%d]]", i))
                }
            }
            {
                let (_, mutable b) = mip_m[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: mipM[%d]", i))
                }
                (_, b) = mip_m[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: mipM[%d]", i))
                }
            }
            {
                let (_, mutable b) = mit[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence decl: mit[%d]", i))
                }
                (_, b) = mit[i]
                if b {
                    panic(fmt::sprintf("tuple nonexistence assign: mit[%d]", i))
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < COUNT {
            let s = strconv::itoa(i)
            mspa[s][i % 2] = "deleted"
            if mspa[s][i % 2] != "deleted" {
                panic(fmt::sprintf("update mspa[%s][%d] = %s\n", s, i % 2, mspa[s][i % 2]))
            }
            mip_t[i].i += 1
            if mip_t[i].i != (i as int64) + 1 {
                panic(fmt::sprintf("update mipT[%d].i = %d\n", i, mip_t[i].i))
            }
            mip_t[i].f = (i + 1) as float32
            if mip_t[i].f != (i + 1) as float32 {
                panic(fmt::sprintf("update mipT[%d].f = %g\n", i, mip_t[i].f))
            }
            mip_m[i][i] += 1
            if mip_m[i][i] != i + 1 + 1 {
                panic(fmt::sprintf("update mipM[%d][%d] = %d\n", i, i, mip_m[i][i]))
            }
            i += 1
        }
    }
    let mnil: {string: integer} = nil
    for _ in mnil.keys() {
        panic("range mnil")
    }
}

function testfloat() {
    {
        let pz = 0 as float32
        let nz = math::float32frombits(1 << 31)
        let nana = math::nan() as float32
        let nanb = math::float32frombits(math::float32bits(nana) ^ 2)
        let mutable m = { pz: "+0", nana: "NaN", nanb: "NaN" }
        if m[pz] != "+0" {
            panic(fmt::sprintln("float32 map cannot read back m[+0]:", m[pz]))
        }
        if m[nz] != "+0" {
            fmt::sprintln("float32 map does not treat", pz, "and", nz, "as equal for read")
            panic(fmt::sprintln("float32 map does not treat -0 and +0 as equal for read"))
        }
        m[nz] = "-0"
        if m[pz] != "-0" {
            panic(fmt::sprintln("float32 map does not treat -0 and +0 as equal for write"))
        }
        {
            let (_, ok) = m[nana]
            if ok {
                panic(fmt::sprintln("float32 map allows NaN lookup (a)"))
            }
        }
        {
            let (_, ok) = m[nanb]
            if ok {
                panic(fmt::sprintln("float32 map allows NaN lookup (b)"))
            }
        }
        if m.length() != 3 {
            panic(fmt::sprintln("float32 map should have 3 entries:", m))
        }
        m[nana] = "NaN"
        m[nanb] = "NaN"
        if m.length() != 5 {
            panic(fmt::sprintln("float32 map should have 5 entries:", m))
        }
    }
    {
        let pz = 0 as float
        let nz = math::float64frombits(1 << 63)
        let nana = math::nan() as float
        let nanb = math::float64frombits(math::float64bits(nana) ^ 2)
        let mutable m = { pz: "+0", nana: "NaN", nanb: "NaN" }
        if m[nz] != "+0" {
            panic(fmt::sprintln("float64 map does not treat -0 and +0 as equal for read"))
        }
        m[nz] = "-0"
        if m[pz] != "-0" {
            panic(fmt::sprintln("float64 map does not treat -0 and +0 as equal for write"))
        }
        {
            let (_, ok) = m[nana]
            if ok {
                panic(fmt::sprintln("float64 map allows NaN lookup (a)"))
            }
        }
        {
            let (_, ok) = m[nanb]
            if ok {
                panic(fmt::sprintln("float64 map allows NaN lookup (b)"))
            }
        }
        if m.length() != 3 {
            panic(fmt::sprintln("float64 map should have 3 entries:", m))
        }
        m[nana] = "NaN"
        m[nanb] = "NaN"
        if m.length() != 5 {
            panic(fmt::sprintln("float64 map should have 5 entries:", m))
        }
    }
    {
        let pz = 0 as complex32
        let nz = complex(0, math::float32frombits(1 << 31))
        let nana = complex(5, math::nan() as float32)
        let nanb = complex(5, math::float32frombits(math::float32bits(math::nan() as float32) ^ 2))
        let mutable m = { pz: "+0", nana: "NaN", nanb: "NaN" }
        if m[nz] != "+0" {
            panic(fmt::sprintln("complex64 map does not treat -0 and +0 as equal for read"))
        }
        m[nz] = "-0"
        if m[pz] != "-0" {
            panic(fmt::sprintln("complex64 map does not treat -0 and +0 as equal for write"))
        }
        {
            let (_, ok) = m[nana]
            if ok {
                panic(fmt::sprintln("complex64 map allows NaN lookup (a)"))
            }
        }
        {
            let (_, ok) = m[nanb]
            if ok {
                panic(fmt::sprintln("complex64 map allows NaN lookup (b)"))
            }
        }
        if m.length() != 3 {
            panic(fmt::sprintln("complex64 map should have 3 entries:", m))
        }
        m[nana] = "NaN"
        m[nanb] = "NaN"
        if m.length() != 5 {
            panic(fmt::sprintln("complex64 map should have 5 entries:", m))
        }
    }
    {
        let pz = 0 as complex64
        let nz = complex(0, math::float64frombits(1 << 63))
        let nana = complex(5, math::nan() as float)
        let nanb = complex(5, math::float64frombits(math::float64bits(math::nan() as float) ^ 2))
        let mutable m = { pz: "+0", nana: "NaN", nanb: "NaN" }
        if m[nz] != "+0" {
            panic(fmt::sprintln("complex128 map does not treat -0 and +0 as equal for read"))
        }
        m[nz] = "-0"
        if m[pz] != "-0" {
            panic(fmt::sprintln("complex128 map does not treat -0 and +0 as equal for write"))
        }
        {
            let (_, ok) = m[nana]
            if ok {
                panic(fmt::sprintln("complex128 map allows NaN lookup (a)"))
            }
        }
        {
            let (_, ok) = m[nanb]
            if ok {
                panic(fmt::sprintln("complex128 map allows NaN lookup (b)"))
            }
        }
        if m.length() != 3 {
            panic(fmt::sprintln("complex128 map should have 3 entries:", m))
        }
        m[nana] = "NaN"
        m[nanb] = "NaN"
        if m.length() != 5 {
            panic(fmt::sprintln("complex128 map should have 5 entries:", m))
        }
    }
}

function testnan() {
    let n = 500
    let mutable m = ({float: integer})::new()
    let nan = math::nan()
    {
        let mutable i = 0
        while i < n {
            m[nan] = 1
            i += 1
        }
    }
    if m.length() != n {
        panic("wrong size map after nan insertion")
    }
    let mutable iters = 0
    for (k, v) in m {
        iters += 1
        if not math::is_nan(k) {
            panic("not NaN")
        }
        if v != 1 {
            panic("wrong value")
        }
    }
    if iters != n {
        panic("wrong number of nan range iters")
    }
}
