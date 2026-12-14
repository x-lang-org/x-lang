// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test concurrency primitives: power series.
// Like powser1.go but uses channels of interfaces.
// Has not been cleaned up as much as powser1.go, to keep
// it distinct and therefore a different test.
// Power series package
// A power series is a channel, along which flow rational
// coefficients.  A denominator of zero signifies the end.
// Original code in Newsqueak by Doug McIlroy.
// See Squinting at Power Series by Doug McIlroy,
//   https://swtch.com/~rsc/thread/squint.pdf

// X 0.0.1 — test/chan/powser2.x
module main

import os

struct Rat {
    num: int64,
    den: int64,
}

interface Item {
    private function pr()
    private function eq(c: Item) -> boolean
}

function (u: &Rat).pr() {
    if u.den == 1 {
        print(u.num)
    } else {
        print(u.num, "/", u.den)
    }
    print(" ")
}

function (u: &Rat).eq(c: Item) -> boolean {
    let c1 = assert_as<&Rat>(c)
    return u.num == c1.num and u.den == c1.den
}

struct Dch {
    req: Channel<integer>,
    dat: Channel<Item>,
    nam: integer,
}

type Dch2 = [&Dch; 2]

let mutable chnames: string

let mutable chnameserial: integer

let mutable seqno: integer

function mkdch() -> &Dch {
    let c = chnameserial % chnames.length()
    chnameserial += 1
    let mutable d = &Dch {}
    d.req = Channel<integer>::new()
    d.dat = Channel<Item>::new()
    d.nam = c
    return d
}

function mkdch2() -> &Dch2 {
    let mutable d2 = &Dch2::zero()
    d2[0] = mkdch()
    d2[1] = mkdch()
    return d2
}

function dosplit(in: &Dch, mutable out: &Dch2, wait: Channel<integer>) {
    let mutable both = false
    wait race {
        out[0].req.receive() => {
        }
        wait.receive() => {
            both = true
            wait race {
                out[0].req.receive() => {
                }
                out[1].req.receive() => {
                    (out[0], out[1]) = (out[1], out[0])
                }
            }
        }
    }
    seqno += 1
    in.req.send(seqno)
    let release = Channel<integer>::new()
    concurrently { dosplit(in, out, release) }
    let dat = in.dat.receive()
    out[0].dat.send(dat)
    if not both {
        wait.receive()
    }
    out[1].req.receive()
    out[1].dat.send(dat)
    release.send(0)
}

function split_inner(in: &Dch, out: &Dch2) {
    let release = Channel<integer>::new()
    concurrently { dosplit(in, out, release) }
    release.send(0)
}

function put(dat: Item, out: &Dch) {
    out.req.receive()
    out.dat.send(dat)
}

function get(in: &Dch) -> &Rat {
    seqno += 1
    in.req.send(seqno)
    return assert_as<&Rat>(in.dat.receive())
}

function getn(in: [&Dch]) -> [Item] {
    let mutable n = in.length()
    if n != 2 {
        panic("bad n in getn")
    }
    let mutable req = ([Channel<integer>])::with_length(2)
    let mutable dat = ([Channel<Item>])::with_length(2)
    let mutable out = ([Item])::with_length(2)
    let mutable i: integer = 0
    let mutable it: Item = nil
    {
        i = 0
        while i < n {
            req[i] = in[i].req
            dat[i] = nil
            i += 1
        }
    }
    {
        n = 2 * n
        while n > 0 {
            seqno += 1
            wait race {
                req[0].send(seqno) => {
                    dat[0] = in[0].dat
                    req[0] = nil
                }
                req[1].send(seqno) => {
                    dat[1] = in[1].dat
                    req[1] = nil
                }
                it = dat[0].receive() => {
                    out[0] = it
                    dat[0] = nil
                }
                it = dat[1].receive() => {
                    out[1] = it
                    dat[1] = nil
                }
            }
            n -= 1
        }
    }
    return out
}

function get2(in0: &Dch, in1: &Dch) -> [Item] {
    return getn([in0, in1])
}

function copy(in: &Dch, out: &Dch) {
    loop {
        out.req.receive()
        out.dat.send(get(in))
    }
}

function repeat(dat: Item, out: &Dch) {
    loop {
        put(dat, out)
    }
}

export type PS = &Dch

export type PS2 = &[PS; 2]

export let mutable ones: PS

export let mutable twos: PS

function mk_ps() -> &Dch {
    return mkdch()
}

function mk_ps2() -> &Dch2 {
    return mkdch2()
}

function gcd(u: int64, v: int64) -> int64 {
    if u < 0 {
        return gcd(-u, v)
    }
    if u == 0 {
        return v
    }
    return gcd(v % u, u)
}

function i2tor(u: int64, v: int64) -> &Rat {
    let g = gcd(u, v)
    let mutable r = &Rat {}
    if v > 0 {
        r.num = u / g
        r.den = v / g
    } else {
        r.num = -u / g
        r.den = -v / g
    }
    return r
}

function itor(u: int64) -> &Rat {
    return i2tor(u, 1)
}

let mutable zero: &Rat

let mutable one: &Rat

let mutable finis: &Rat

function end(u: &Rat) -> int64 {
    if u.den == 0 {
        return 1
    }
    return 0
}

function add_inner(u: &Rat, v: &Rat) -> &Rat {
    let g = gcd(u.den, v.den)
    return i2tor(u.num * v.den / g + v.num * u.den / g, u.den * v.den / g)
}

function mul_inner(u: &Rat, v: &Rat) -> &Rat {
    let g1 = gcd(u.num, v.den)
    let g2 = gcd(u.den, v.num)
    let mutable r = &Rat {}
    r.num = u.num / g1 * v.num / g2
    r.den = u.den / g2 * v.den / g1
    return r
}

function neg(u: &Rat) -> &Rat {
    return i2tor(-u.num, u.den)
}

function sub_inner(u: &Rat, v: &Rat) -> &Rat {
    return add_inner(u, neg(v))
}

function inv(u: &Rat) -> &Rat {
    if u.num == 0 {
        panic("zero divide in inv")
    }
    return i2tor(u.den, u.num)
}

// print eval in floating point of PS at x=c to n terms
export function evaln(c: &Rat, u_1: PS, n: integer) {
    let mutable xn = 1 as float
    let x = (c.num as float) / (c.den as float)
    let mutable val = 0 as float
    {
        let mutable i = 0
        while i < n {
            let u = get(u_1)
            if end(u) != 0 {
                break
            }
            val = val + x * (u.num as float) / (u.den as float)
            xn = xn * x
            i += 1
        }
    }
    print(val, "\n")
}

// Print n terms of a power series
export function printn(u_1: PS, mutable n: integer) {
    let mutable done = false
    while not done and n > 0 {
        let mutable u = get(u_1)
        if end(u) != 0 {
            done = true
        } else {
            u.pr()
        }
        n -= 1
    }
    print("\n")
}

export function print(u: PS) {
    printn(u, 1000000000)
}

// Evaluate n terms of power series U at x=c
function eval(c: &Rat, u: PS, n: integer) -> &Rat {
    if n == 0 {
        return zero
    }
    let y = get(u)
    if end(y) != 0 {
        return zero
    }
    return add_inner(y, mul_inner(c, eval(c, u, n - 1)))
}

export function split(u: PS) -> &Dch2 {
    let uu = mkdch2()
    concurrently { split_inner(u, uu) }
    return uu
}

// add two power series
export function add(u: PS, v: PS) -> PS {
    let z = mk_ps()
    concurrently { function(u: PS, v: PS, z: PS) {
        let mutable uv: [Item] = nil
        loop {
            z.req.receive()
            uv = get2(u, v)
            when end(assert_as<&Rat>(uv[0])) + 2 * end(assert_as<&Rat>(uv[1])) is {
                0 => {
                    z.dat.send(add_inner(assert_as<&Rat>(uv[0]), assert_as<&Rat>(uv[1])))
                }
                1 => {
                    z.dat.send(uv[1])
                    copy(v, z)
                }
                2 => {
                    z.dat.send(uv[0])
                    copy(u, z)
                }
                3 => {
                    z.dat.send(finis)
                }
            }
        }
    }(u, v, z) }
    return z
}

// Multiply a power series by a constant
export function cmul(c: &Rat, u_1: PS) -> PS {
    let z = mk_ps()
    concurrently { function(c: &Rat, u: PS, z: PS) {
        let mutable done = false
        while not done {
            z.req.receive()
            let u = get(u)
            if end(u) != 0 {
                done = true
            } else {
                z.dat.send(mul_inner(c, u))
            }
        }
        z.dat.send(finis)
    }(c, u_1, z) }
    return z
}

export function sub(u: PS, v: PS) -> PS {
    return add(u, cmul(neg(one), v))
}

export function monmul(u: PS, n: integer) -> PS {
    let z = mk_ps()
    concurrently { function(mutable n: integer, u: PS, z: PS) {
        while n > 0 {
            put(zero, z)
            n -= 1
        }
        copy(u, z)
    }(n, u, z) }
    return z
}

export function xmul(u: PS) -> PS {
    return monmul(u, 1)
}

export function rep(c: &Rat) -> PS {
    let z = mk_ps()
    concurrently { repeat(c, z) }
    return z
}

export function mon(c: &Rat, n: integer) -> PS {
    let z = mk_ps()
    concurrently { function(c: &Rat, mutable n: integer, z: PS) {
        if c.num != 0 {
            while n > 0 {
                put(zero, z)
                n = n - 1
            }
            put(c, z)
        }
        put(finis, z)
    }(c, n, z) }
    return z
}

export function shift(c: &Rat, u: PS) -> PS {
    let z = mk_ps()
    concurrently { function(c: &Rat, u: PS, z: PS) {
        put(c, z)
        copy(u, z)
    }(c, u, z) }
    return z
}

export function mul(u: PS, v: PS) -> PS {
    let z = mk_ps()
    concurrently { function(u: PS, v: PS, z: PS) {
        z.req.receive()
        let uv = get2(u, v)
        if end(assert_as<&Rat>(uv[0])) != 0 or end(assert_as<&Rat>(uv[1])) != 0 {
            z.dat.send(finis)
        } else {
            z.dat.send(mul_inner(assert_as<&Rat>(uv[0]), assert_as<&Rat>(uv[1])))
            let uu = split(u)
            let vv = split(v)
            let w = add(cmul(assert_as<&Rat>(uv[0]), vv[0]), cmul(assert_as<&Rat>(uv[1]), uu[0]))
            z.req.receive()
            z.dat.send(get(w))
            copy(add(w, mul(uu[1], vv[1])), z)
        }
    }(u, v, z) }
    return z
}

export function diff(u_1: PS) -> PS {
    let z = mk_ps()
    concurrently { function(u: PS, z: PS) {
        z.req.receive()
        let mutable u = get(u)
        if end(u) == 0 {
            let mutable done = false
            {
                let mutable i = 1
                while not done {
                    u = get(u)
                    if end(u) != 0 {
                        done = true
                    } else {
                        z.dat.send(mul_inner(itor(i as int64), u))
                        z.req.receive()
                    }
                    i += 1
                }
            }
        }
        z.dat.send(finis)
    }(u_1, z) }
    return z
}

// Integrate, with const of integration
export function integ(c: &Rat, u_1: PS) -> PS {
    let z = mk_ps()
    concurrently { function(c: &Rat, u: PS, z: PS) {
        put(c, z)
        let mutable done = false
        {
            let mutable i = 1
            while not done {
                z.req.receive()
                let u = get(u)
                if end(u) != 0 {
                    done = true
                }
                z.dat.send(mul_inner(i2tor(1, i as int64), u))
                i += 1
            }
        }
        z.dat.send(finis)
    }(c, u_1, z) }
    return z
}

export function binom(c: &Rat) -> PS {
    let z = mk_ps()
    concurrently { function(mutable c: &Rat, z: PS) {
        let mutable n = 1
        let mutable t = itor(1)
        while c.num != 0 {
            put(t, z)
            t = mul_inner(mul_inner(t, c), i2tor(1, n as int64))
            c = sub_inner(c, one)
            n += 1
        }
        put(finis, z)
    }(c, z) }
    return z
}

export function recip(u: PS) -> PS {
    let z_1 = mk_ps()
    concurrently { function(u: PS, z: PS) {
        let zz = mk_ps2()
        z.req.receive()
        let z = inv(get(u))
        z.dat.send(z)
        split_inner(mul(cmul(neg(z), u), shift(z, zz[0])), zz)
        copy(zz[1], z)
    }(u, z_1) }
    return z_1
}

export function exp(u: PS) -> PS {
    let zz = mk_ps2()
    split_inner(integ(one, mul(zz[0], diff(u))), zz)
    return zz[1]
}

export function subst(u_1: PS, v: PS) -> PS {
    let z = mk_ps()
    concurrently { function(u: PS, v: PS, z: PS) {
        let vv = split(v)
        z.req.receive()
        let u = get(u)
        z.dat.send(u)
        if end(u) == 0 {
            if end(get(vv[0])) != 0 {
                put(finis, z)
            } else {
                copy(mul(vv[0], subst(u, vv[1])), z)
            }
        }
    }(u_1, v, z) }
    return z
}

export function mon_subst(u_1: PS, c0: &Rat, n: integer) -> PS {
    let z = mk_ps()
    concurrently { function(u: PS, z: PS, c0: &Rat, n: integer) {
        let mutable c = one
        loop {
            z.req.receive()
            let u = get(u)
            z.dat.send(mul_inner(u, c))
            c = mul_inner(c, c0)
            if end(u) != 0 {
                z.dat.send(finis)
                break
            }
            {
                let mutable i = 1
                while i < n {
                    z.req.receive()
                    z.dat.send(zero)
                    i += 1
                }
            }
        }
    }(u_1, z, c0, n) }
    return z
}

export function init() {
    chnameserial = -1
    seqno = 0
    chnames = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
    zero = itor(0)
    one = itor(1)
    finis = i2tor(1, 0)
    ones = rep(one)
    twos = rep(itor(2))
}

function check(u: PS, mutable c: &Rat, count: integer, str: string) {
    {
        let mutable i = 0
        while i < count {
            let mutable r = get(u)
            if not r.eq(c) {
                print("got: ")
                r.pr()
                print("should get ")
                c.pr()
                print("\n")
                panic(str)
            }
            i += 1
        }
    }
}

export const N = 10

function checka(u: PS, a: [&Rat], str: string) {
    {
        let mutable i = 0
        while i < N {
            check(u, a[i], 1, str)
            i += 1
        }
    }
}

function main() {
    init()
    if os::args.length() > 1 {
        print("Ones: ")
        printn(ones, 10)
        print("Twos: ")
        printn(twos, 10)
        print("Add: ")
        printn(add(ones, twos), 10)
        print("Diff: ")
        printn(diff(ones), 10)
        print("Integ: ")
        printn(integ(zero, ones), 10)
        print("CMul: ")
        printn(cmul(neg(one), ones), 10)
        print("Sub: ")
        printn(sub(ones, twos), 10)
        print("Mul: ")
        printn(mul(ones, ones), 10)
        print("Exp: ")
        printn(exp(ones), 15)
        print("MonSubst: ")
        printn(mon_subst(ones, neg(one), 2), 10)
        print("ATan: ")
        printn(integ(zero, mon_subst(ones, neg(one), 2)), 10)
    } else {
        check(ones, one, 5, "Ones")
        check(add(ones, ones), itor(2), 0, "Add Ones Ones")
        check(add(ones, twos), itor(3), 0, "Add Ones Twos")
        let mutable a = ([&Rat])::with_length(N)
        let d = diff(ones)
        {
            let mutable i = 0
            while i < N {
                a[i] = itor((i + 1) as int64)
                i += 1
            }
        }
        checka(d, a, "Diff")
        let in = integ(zero, ones)
        a[0] = zero
        {
            let mutable i = 1
            while i < N {
                a[i] = i2tor(1, i as int64)
                i += 1
            }
        }
        checka(in, a, "Integ")
        check(cmul(neg(one), twos), itor(-2), 10, "CMul")
        check(sub(ones, twos), itor(-1), 0, "Sub Ones Twos")
        let m = mul(ones, ones)
        {
            let mutable i = 0
            while i < N {
                a[i] = itor((i + 1) as int64)
                i += 1
            }
        }
        checka(m, a, "Mul")
        let e = exp(ones)
        a[0] = itor(1)
        a[1] = itor(1)
        a[2] = i2tor(3, 2)
        a[3] = i2tor(13, 6)
        a[4] = i2tor(73, 24)
        a[5] = i2tor(167, 40)
        a[6] = i2tor(4051, 720)
        a[7] = i2tor(37633, 5040)
        a[8] = i2tor(43817, 4480)
        a[9] = i2tor(4596553, 362880)
        checka(e, a, "Exp")
        let at = integ(zero, mon_subst(ones, neg(one), 2))
        {
            let mutable c = 1
            let mutable i = 0
            while i < N {
                if i % 2 == 0 {
                    a[i] = zero
                } else {
                    a[i] = i2tor(c as int64, i as int64)
                    c *= -1
                }
                i += 1
            }
        }
        checka(at, a, "ATan")
    }
}
