// errorcheck -0 -d=ssa/prove/debug=1
//x:build amd64 || arm64
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/prove.x
module main

import math
import math.bits

function f0(mutable a: [integer]) -> integer {
    a[0] = 1
    a[0] = 1
    a[6] = 1
    a[6] = 1
    a[5] = 1
    a[5] = 1
    return 13
}

function f1(mutable a: [integer]) -> integer {
    if a.length() <= 5 {
        return 18
    }
    a[0] = 1
    a[0] = 1
    a[6] = 1
    a[6] = 1
    a[5] = 1
    a[5] = 1
    return 26
}

function f1b(a: [integer], i: integer, j: uint) -> integer {
    if i >= 0 and i < a.length() {
        return a[i]
    }
    if i >= 10 and i < a.length() {
        return a[i]
    }
    if i >= 10 and i < a.length() {
        return a[i]
    }
    if i >= 10 and i < a.length() {
        return a[i - 10]
    }
    if j < a.length() as uint {
        return a[j]
    }
    return 0
}

function f1c(a: [integer], i: int64) -> integer {
    let c = (math::MAX_INT64 + 10) as uint64
    let d = c as int64
    if i >= d and i < a.length() as int64 {
        return a[i]
    }
    return 0
}

function f2(mutable a: [integer]) -> integer {
    for i in 0..<a.length() {
        a[i + 1] = i
        a[i + 1] = i
    }
    return 34
}

function f3(mutable a: [uint]) -> integer {
    {
        let mutable i = 0 as uint
        while i < a.length() as uint {
            a[i] = i
            i += 1
        }
    }
    return 41
}

function f4a(a: integer, b: integer, c: integer) -> integer {
    if a < b {
        if a == b {
            return 47
        }
        if a > b {
            return 50
        }
        if a < b {
            return 53
        }
        if a != a {
            return 56
        }
        return 61
    }
    return 63
}

function f4b(a: integer, b: integer, c: integer) -> integer {
    if a <= b {
        if a >= b {
            if a == b {
                return 70
            }
            return 75
        }
        return 77
    }
    return 79
}

function f4c(a: integer, b: integer, c: integer) -> integer {
    if a <= b {
        if a >= b {
            if a != b {
                return 73
            }
            return 75
        }
        return 77
    }
    return 79
}

function f4d(a: integer, b: integer, c: integer) -> integer {
    if a < b {
        if a < c {
            if a < b {
                if a < c {
                    return 87
                }
                return 89
            }
            return 91
        }
        return 93
    }
    return 95
}

function f4e(a: integer, b: integer, c: integer) -> integer {
    if a < b {
        if b > a {
            return 101
        }
        return 103
    }
    return 105
}

function f4f(a: integer, b: integer, c: integer) -> integer {
    if a <= b {
        if b > a {
            if b == a {
                return 112
            }
            return 114
        }
        if b >= a {
            if b == a {
                return 118
            }
            return 120
        }
        return 122
    }
    return 124
}

function f5(a: uint, b: uint) -> integer {
    if a == b {
        if a <= b {
            return 130
        }
        return 132
    }
    return 134
}

// These comparisons are compile time constants.
function f6a(a: uint8) -> integer {
    if a < a {
        return 140
    }
    return 151
}

function f6b(a: uint8) -> integer {
    if a < a {
        return 140
    }
    return 151
}

function f6x(a: uint8) -> integer {
    if a > a {
        return 143
    }
    return 151
}

function f6d(a: uint8) -> integer {
    if a <= a {
        return 146
    }
    return 151
}

function f6e(a: uint8) -> integer {
    if a >= a {
        return 149
    }
    return 151
}

function f7(mutable a: [integer], b: integer) -> integer {
    if b < a.length() {
        a[b] = 3
        if b < a.length() {
            a[b] = 5
        }
    }
    return 161
}

function f8(a: uint, b: uint) -> integer {
    if a == b {
        return 166
    }
    if a > b {
        return 169
    }
    if a < b {
        return 172
    }
    return 174
}

function f9(a: boolean, b: boolean) -> integer {
    if a {
        return 1
    }
    if a or b {
        return 2
    }
    return 3
}

function f10(a: string) -> integer {
    let n = a.length()
    let b = a[..<n >> 1]
    if b == "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" {
        return 0
    }
    return 1
}

function f11a(a: [integer], i: integer) {
    use_int(a[i])
    use_int(a[i])
}

function f11b(a: [integer], i: integer) {
    use_slice(a[i..])
    use_slice(a[i..])
}

function f11c(a: [integer], i: integer) {
    use_slice(a[..<i])
    use_slice(a[..<i])
}

function f11d(a: [integer], i: integer) {
    use_int(a[2 * i + 7])
    use_int(a[2 * i + 7])
}

function f12(a: [integer], b: integer) {
    use_slice(a[..<b])
}

function f13a(a: integer, b: integer, c: integer, x: boolean) -> integer {
    if a > 12 {
        if x {
            if a < 12 {
                return 1
            }
        }
        if x {
            if a <= 12 {
                return 2
            }
        }
        if x {
            if a == 12 {
                return 3
            }
        }
        if x {
            if a >= 12 {
                return 4
            }
        }
        if x {
            if a > 12 {
                return 5
            }
        }
        return 6
    }
    return 0
}

function f13b(a: integer, x: boolean) -> integer {
    if a == -9 {
        if x {
            if a < -9 {
                return 7
            }
        }
        if x {
            if a <= -9 {
                return 8
            }
        }
        if x {
            if a == -9 {
                return 9
            }
        }
        if x {
            if a >= -9 {
                return 10
            }
        }
        if x {
            if a > -9 {
                return 11
            }
        }
        return 12
    }
    return 0
}

function f13c(a: integer, x: boolean) -> integer {
    if a < 90 {
        if x {
            if a < 90 {
                return 13
            }
        }
        if x {
            if a <= 90 {
                return 14
            }
        }
        if x {
            if a == 90 {
                return 15
            }
        }
        if x {
            if a >= 90 {
                return 16
            }
        }
        if x {
            if a > 90 {
                return 17
            }
        }
        return 18
    }
    return 0
}

function f13d(a: integer) -> integer {
    if a < 5 {
        if a < 9 {
            return 1
        }
    }
    return 0
}

function f13e(a: integer) -> integer {
    if a > 9 {
        if a > 5 {
            return 1
        }
    }
    return 0
}

function f13f(a: int64, b: int64) -> int64 {
    if b != math::MAX_INT64 {
        return 42
    }
    if a > b {
        if a == 0 {
            return 1
        }
    }
    return 0
}

function f13g(a: integer) -> integer {
    if a < 3 {
        return 5
    }
    if a > 3 {
        return 6
    }
    if a == 3 {
        return 7
    }
    return 8
}

function f13h(a: integer) -> integer {
    if a < 3 {
        if a > 1 {
            if a == 2 {
                return 5
            }
        }
    }
    return 0
}

function f13i(a: uint) -> integer {
    if a == 0 {
        return 1
    }
    if a > 0 {
        return 2
    }
    return 3
}

function f14(p: &integer, q: &integer, a: [integer]) {
    let i1 = *p
    let j = *q
    let i2 = *p
    use_int(a[i1 + j])
    use_int(a[i2 + j])
}

function f14mem(q: &integer, a: [integer]) -> integer {
    let mutable r: integer = 0
    let mutable p = &r
    let i1 = *q
    *p = 1
    let i2 = *q
    use_int(a[i1])
    use_int(a[i2])
    return r
}

function sliceptr(a: &[integer], i: integer) -> integer {
    let mutable x: integer = 0
    let mutable y: integer = 0
    let mutable px = &x
    let mutable py = &y
    *px = (*a)[i]
    *py = (*a)[i]
    return x + y
}

function f15(s: [integer], x: integer) {
    use_slice(s[x..])
    use_slice(s[..<x])
}

function f16(s: [integer]) -> [integer] {
    if s.length() >= 10 {
        return s[..<10]
    }
    return nil
}

function f17(b: [integer]) {
    {
        let mutable i = 0
        while i < b.length() {
            use_slice(b[..<i])
            i += 1
        }
    }
}

function f18(b: [integer], x: integer, y: uint) {
    _ = b[x]
    _ = b[y]
    if x > b.length() {
        return
    }
    if y > b.length() as uint {
        return
    }
    if y as integer > b.length() {
        return
    }
}

function f19() -> (int64, Error) {
    let mutable e: int64 = 0
    let mutable stack: [int64] = nil
    stack = stack.appending(123)
    if stack.length() > 1 {
        panic("too many elements")
    }
    let last = stack.length() - 1
    e = stack[last]
    stack = stack[..<last]
    return (e, nil)
}

function sm1(b: [integer], x: integer) {
    use_slice(b[2..<8])
    if b.capacity() > 10 {
        use_slice(b[2..])
    }
}

function lim1(x: integer, y: integer, z: integer) {
    if x > 5 {
        if x as uint > 5 {
            return
        }
    }
    if y >= 0 and y < 4 {
        if y as uint > 4 {
            return
        }
        if y as uint < 5 {
            return
        }
    }
    if z < 4 {
        if z as uint > 4 {
            return
        }
    }
}

function fence1(mutable b: [integer], x: integer, y: integer) {
    if x + 1 > y {
        if x < y {
            return
        }
    }
    if b.length() < b.capacity() {
        b = b.appending(1)
    }
}

function fence2(x: integer, y: integer) {
    if x - 1 < y {
        if x > y {
            return
        }
    }
}

function fence3(mutable b: [integer], mutable c: [integer], x: int64, y: int64) {
    if x - 1 >= y {
        if x <= y {
            return
        }
    }
    if x != math::MIN_INT64 and x - 1 >= y {
        if x <= y {
            return
        }
    }
    c[c.length() - 1] = 0
    {
        let n = b.length()
        if n > 0 {
            b[n - 1] = 0
        }
    }
}

function fence4(x: int64, y: int64) {
    if x >= y + 1 {
        if x <= y {
            return
        }
    }
    if y != math::MAX_INT64 and x >= y + 1 {
        if x <= y {
            return
        }
    }
}

// Check transitive relations
function trans1(x: int64, y: int64) {
    if x > 5 {
        if y > x {
            if y > 2 {
                return
            }
        } else if y == x {
            if y > 5 {
                return
            }
        }
    }
    if x >= 10 {
        if y > x {
            if y > 10 {
                return
            }
        }
    }
}

function trans2(a: [integer], b: [integer], i: integer) {
    if a.length() != b.length() {
        return
    }
    _ = a[i]
    _ = b[i]
}

function trans3(a: [integer], b: [integer], i: integer) {
    if a.length() > b.length() {
        return
    }
    _ = a[i]
    _ = b[i]
}

function trans4(b: [byte], x: integer) {
    when x is {
        0 => {
            if b.length() < 20 {
                return
            }
            _ = b[..<2]
        }
        1 => {
            if b.length() < 40 {
                return
            }
            _ = b[..<2]
        }
    }
}

// Derived from nat.cmp
function natcmp(x: [uint], y: [uint]) -> integer {
    let mutable r: integer = 0
    let m = x.length()
    let n = y.length()
    if m != n or m == 0 {
        return r
    }
    let mutable i = m - 1
    while i > 0 and x[i] == y[i] {
        i -= 1
    }
    when {
        x[i] < y[i] => {
            r = -1
        }
        x[i] > y[i] => {
            r = 1
        }
    }
    return r
}

function suffix(s: string, suffix: string) -> boolean {
    return s.length() >= suffix.length() and s[s.length() - suffix.length()..] == suffix
}

function constsuffix(s: string) -> boolean {
    return suffix(s, "abc")
}

function atexit(mutable foobar: [() -> unit]) {
    {
        let mutable i = foobar.length() - 1
        while i >= 0 {
            let f = foobar[i]
            foobar = foobar[..<i]
            f()
            i -= 1
        }
    }
}

function make1(n: integer) -> [integer] {
    let mutable s = ([integer])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            s[i] = 1
            i += 1
        }
    }
    return s
}

function make2(n: integer) -> [integer] {
    let mutable s = ([integer])::with_length(n)
    for i in 0..<s.length() {
        s[i] = 1
    }
    return s
}

// range1 compiles to the "efficiently indexable" form of a range loop.
function range1(mutable b: [integer]) {
    for (i, v) in b {
        b[i] = v + 1
        if i < b.length() {
            println("x")
        }
        if i >= 0 {
            println("x")
        }
    }
}

// range2 elements are larger, so they use the general form of a range loop.
function range2(mutable b: [[integer; 32]]) {
    for (i, v) in b {
        b[i][0] = v[0] + 1
        if i < b.length() {
            println("x")
        }
        if i >= 0 {
            println("x")
        }
    }
}

// signhint1-2 test whether the hint (int >= 0) is propagated into the loop.
function sign_hint1(mutable i: integer, data: [byte]) {
    if i >= 0 {
        while i < data.length() {
            _ = data[i]
            i += 1
        }
    }
}

function sign_hint2(mutable b: [byte], n: integer) {
    if n < 0 {
        panic("")
    }
    _ = b[25]
    {
        let mutable i = n
        while i <= 25 {
            b[i] = 123
            i += 1
        }
    }
}

// index_gt0 tests whether prove learns int index >= 0 from bounds check.
function index_gt0(mutable b: [byte], n: integer) {
    _ = b[n]
    _ = b[25]
    {
        let mutable i = n
        while i <= 25 {
            b[i] = 123
            i += 1
        }
    }
}

// Induction variable in unrolled loop.
function unroll_up_excl(a: [integer]) -> integer {
    let mutable i: integer = 0
    let mutable x: integer = 0
    {
        i = 0
        while i < a.length() - 1 {
            x += a[i]
            x += a[i + 1]
            i += 2
        }
    }
    if i == a.length() - 1 {
        x += a[i]
    }
    return x
}

// Induction variable in unrolled loop.
function unroll_up_incl(a: [integer]) -> integer {
    let mutable i: integer = 0
    let mutable x: integer = 0
    {
        i = 0
        while i <= a.length() - 2 {
            x += a[i]
            x += a[i + 1]
            i += 2
        }
    }
    if i == a.length() - 1 {
        x += a[i]
    }
    return x
}

// Induction variable in unrolled loop.
function unroll_down_excl0(a: [integer]) -> integer {
    let mutable i: integer = 0
    let mutable x: integer = 0
    {
        i = a.length() - 1
        while i > 0 {
            x += a[i]
            x += a[i - 1]
            i -= 2
        }
    }
    if i == 0 {
        x += a[i]
    }
    return x
}

// Induction variable in unrolled loop.
function unroll_down_excl1(a: [integer]) -> integer {
    let mutable i: integer = 0
    let mutable x: integer = 0
    {
        i = a.length() - 1
        while i >= 1 {
            x += a[i]
            x += a[i - 1]
            i -= 2
        }
    }
    if i == 0 {
        x += a[i]
    }
    return x
}

// Induction variable in unrolled loop.
function unroll_down_incl_step(a: [integer]) -> integer {
    let mutable i: integer = 0
    let mutable x: integer = 0
    {
        i = a.length()
        while i >= 2 {
            x += a[i - 1]
            x += a[i - 2]
            i -= 2
        }
    }
    if i == 1 {
        x += a[i - 1]
    }
    return x
}

// Not an induction variable (step too large)
function unroll_excl_step_too_large(a: [integer]) -> integer {
    let mutable i: integer = 0
    let mutable x: integer = 0
    {
        i = 0
        while i < a.length() - 1 {
            x += a[i]
            x += a[i + 1]
            i += 3
        }
    }
    if i == a.length() - 1 {
        x += a[i]
    }
    return x
}

// Not an induction variable (step too large)
function unroll_incl_step_too_large(a: [integer]) -> integer {
    let mutable i: integer = 0
    let mutable x: integer = 0
    {
        i = 0
        while i <= a.length() - 2 {
            x += a[i]
            x += a[i + 1]
            i += 3
        }
    }
    if i == a.length() - 1 {
        x += a[i]
    }
    return x
}

// Not an induction variable (min too small, iterating down)
function unroll_dec_min(a: [integer], b: integer) -> integer {
    if b != math::MIN_INT64 {
        return 42
    }
    let mutable i: integer = 0
    let mutable x: integer = 0
    {
        i = a.length()
        while i >= b {
            x += a[i - 1]
            x += a[i - 2]
            i -= 2
        }
    }
    if i == 1 {
        x += a[i - 1]
    }
    return x
}

// Not an induction variable (min too small, iterating up -- perhaps could allow, but why bother?)
function unroll_inc_min(a: [integer], b: integer) -> integer {
    if b != math::MIN_INT64 {
        return 42
    }
    let mutable i: integer = 0
    let mutable x: integer = 0
    {
        i = a.length()
        while i >= b {
            x += a[i - 1]
            x += a[i - 2]
            i += 2
        }
    }
    if i == 1 {
        x += a[i - 1]
    }
    return x
}

// Look through all extensions
function sign_ext_nto64(x: [integer], j8: int8, j16: int16, j32: int32) -> integer {
    if x.length() < 22 {
        return 0
    }
    if j8 >= 0 and j8 < 22 {
        return x[j8]
    }
    if j16 >= 0 and j16 < 22 {
        return x[j16]
    }
    if j32 >= 0 and j32 < 22 {
        return x[j32]
    }
    return 0
}

function zero_ext_nto64(x: [integer], j8: uint8, j16: uint16, j32: uint32) -> integer {
    if x.length() < 22 {
        return 0
    }
    if j8 >= 0 and j8 < 22 {
        return x[j8]
    }
    if j16 >= 0 and j16 < 22 {
        return x[j16]
    }
    if j32 >= 0 and j32 < 22 {
        return x[j32]
    }
    return 0
}

// Process fence-post implications through 32to64 extensions (issue #29964)
function sign_ext32to64_fence(x: [integer], j: int32) -> integer {
    if x[j] != 0 {
        return 1
    }
    if j > 0 and x[j - 1] != 0 {
        return 1
    }
    return 0
}

function zero_ext32to64_fence(x: [integer], j: uint32) -> integer {
    if x[j] != 0 {
        return 1
    }
    if j > 0 and x[j - 1] != 0 {
        return 1
    }
    return 0
}

// Ensure that bounds checks with negative indexes are not incorrectly removed.
function neg_index() {
    let mutable n = ([integer])::with_length(1)
    {
        let mutable i = -1
        while i <= 0 {
            n[i] = 1
            i += 1
        }
    }
}

function neg_index2(mutable n: integer) {
    let a = ([integer])::with_length(5)
    let mutable b = ([integer])::with_length(5)
    let c = ([integer])::with_length(5)
    {
        let mutable i = -1
        while i <= 0 {
            b[i] = i
            n += 1
            if n > 10 {
                break
            }
            i -= 1
        }
    }
    use_slice(a)
    use_slice(c)
}

// These cases are division of a positive signed integer by a power of 2.
// The opt pass doesnt have sufficient information to see that n is positive.
// So, instead, opt rewrites the division with a less-than-optimal replacement.
// Prove, which can see that n is nonnegative, cannot see the division because
// opt, an earlier pass, has already replaced it.
// The fix for this issue allows prove to zero a right shift that was added as
// part of the less-than-optimal reqwrite. That change by prove then allows
// lateopt to clean up all the unnecessary parts of the original division
// replacement. See issue #36159.
function div_shift_clean(n: integer) -> integer {
    if n < 0 {
        return n
    }
    return n / (8 as integer)
}

function div_shift_clean64(n: int64) -> int64 {
    if n < 0 {
        return n
    }
    return n / (16 as int64)
}

function div_shift_clean32(n: int32) -> int32 {
    if n < 0 {
        return n
    }
    return n / (16 as int32)
}

function slice_bce1(p: [string], h: uint) -> string {
    if p.length() == 0 {
        return ""
    }
    let i = h & ((p.length() - 1) as uint)
    return p[i]
}

function slice_bce2(p: [string], h: integer) -> string {
    if p.length() == 0 {
        return ""
    }
    let i = h & (p.length() - 1)
    return p[i]
}

function and_also(p: [byte]) -> ([byte], [byte]) {
    const BLOCKSIZE = 16
    let full_blocks = p.length() & ~(BLOCKSIZE - 1)
    let blk = p[..<full_blocks]
    let rem = p[full_blocks..]
    return (blk, rem)
}

function rshu(x: uint, y: uint) -> integer {
    let z = x >> y
    if z <= x {
        return 1
    }
    return 0
}

function divu(x: uint, y: uint) -> integer {
    let z = x / y
    if z <= x {
        return 1
    }
    return 0
}

function divu_round_up(mutable x: uint, mutable y: uint, mutable z: uint) -> integer {
    x &= ~(0 as uint) >> 8
    y = min(y, 0xff - 1)
    z = max(z, 0xff)
    let r = (x + y) / z
    if r <= x {
        return 1
    }
    return 0
}

function divu_round_up_slice(x: [string]) {
    let half_rounded_up = ((x.length() + 1) as uint) / 2
    _ = x[..<half_rounded_up]
    _ = x[half_rounded_up..]
}

function modu1(x: uint, y: uint) -> integer {
    let z = x % y
    if z < y {
        return 1
    }
    return 0
}

function modu2(x: uint, y: uint) -> integer {
    let z = x % y
    if z <= x {
        return 1
    }
    return 0
}

function issue57077(s: [integer]) -> ([integer], [integer]) {
    let mutable left: [integer] = nil
    let mutable right: [integer] = nil
    let middle = s.length() / 2
    left = s[..<middle]
    right = s[middle..]
    return (left, right)
}

function issue76332(s: [integer]) -> ([integer], [integer]) {
    let mutable left: [integer] = nil
    let mutable right: [integer] = nil
    let middle = s.length() >> 1
    left = s[..<middle]
    right = s[middle..]
    return (left, right)
}

function issue51622(b: [byte]) -> integer {
    if b.length() >= 3 and b[b.length() - 3] == '#' {
        return b.length()
    }
    return 0
}

function issue45928(x: integer) {
    let combined_frac = x / (x | (1 << 31))
    use_int(combined_frac)
}

function constant_bounds1(i: uint, j: uint) -> integer {
    let a: [integer; 10] = ([integer; 10])::zero()
    if j < 11 and i < j {
        return a[i]
    }
    return 0
}

function constant_bounds2(i: uint, j: uint) -> integer {
    let a: [integer; 10] = ([integer; 10])::zero()
    if i < j and j < 11 {
        return a[i]
    }
    return 0
}

function constant_bounds3(i: uint, j: uint, k: uint, l: uint) -> integer {
    let a: [integer; 8] = ([integer; 8])::zero()
    if i < j and j < k and k < l and l < 11 {
        return a[i]
    }
    return 0
}

function equality_propagation(a: [integer; 1], i: uint, j: uint) -> integer {
    if i == j and i == 5 {
        return a[j - 5]
    }
    return 0
}

function inequality_propagation(a: [integer; 1], i: uint, j: uint) -> integer {
    if i != j and j >= 5 and j <= 6 and i == 5 {
        return a[j - 6]
    }
    return 0
}

function issue66826a(a: [byte; 21]) {
    {
        let mutable i = 0
        while i <= 10 {
            _ = a[2 * i]
            i += 1
        }
    }
}

function issue66826b(a: [byte; 31], i: integer) {
    if i < 0 or i > 10 {
        return
    }
    _ = a[3 * i]
}

function f20(a: boolean, b: boolean) -> integer {
    if a == b {
        if a {
            if b {
                return 1
            }
        }
    }
    return 0
}

function f21(a: &integer, b: &integer) -> integer {
    if a == b {
        if a != nil {
            if b != nil {
                return 1
            }
        }
    }
    return 0
}

function f22(b: boolean, x: integer, y: integer) -> integer {
    let b2 = x < y
    if b == b2 {
        if b {
            if x >= y {
                return 1
            }
        }
    }
    return 0
}

function ctz64(x: uint64, ensure_both_branches_could_happen: boolean) -> integer {
    const MAX = math::MAX_UINT64
    let sz = bits::len64(MAX)
    let log2half = (MAX as uint64) >> (sz / 2)
    if x >= log2half or x == 0 {
        return 42
    }
    let y = bits::trailing_zeros64(x)
    let z = sz / 2
    if ensure_both_branches_could_happen {
        if y < z {
            return -42
        }
    } else {
        if y >= z {
            return 1337
        }
    }
    return y
}

function ctz32(x: uint32, ensure_both_branches_could_happen: boolean) -> integer {
    const MAX = math::MAX_UINT32
    let sz = bits::len32(MAX)
    let log2half = (MAX as uint32) >> (sz / 2)
    if x >= log2half or x == 0 {
        return 42
    }
    let y = bits::trailing_zeros32(x)
    let z = sz / 2
    if ensure_both_branches_could_happen {
        if y < z {
            return -42
        }
    } else {
        if y >= z {
            return 1337
        }
    }
    return y
}

function ctz16(x: uint16, ensure_both_branches_could_happen: boolean) -> integer {
    const MAX = math::MAX_UINT16
    let sz = bits::len16(MAX)
    let log2half = (MAX as uint16) >> (sz / 2)
    if x >= log2half or x == 0 {
        return 42
    }
    let y = bits::trailing_zeros16(x)
    let z = sz / 2
    if ensure_both_branches_could_happen {
        if y < z {
            return -42
        }
    } else {
        if y >= z {
            return 1337
        }
    }
    return y
}

function ctz8(x: uint8, ensure_both_branches_could_happen: boolean) -> integer {
    const MAX = math::MAX_UINT8
    let sz = bits::len8(MAX)
    let log2half = (MAX as uint8) >> (sz / 2)
    if x >= log2half or x == 0 {
        return 42
    }
    let y = bits::trailing_zeros8(x)
    let z = sz / 2
    if ensure_both_branches_could_happen {
        if y < z {
            return -42
        }
    } else {
        if y >= z {
            return 1337
        }
    }
    return y
}

function bit_len64(x: uint64, ensure_both_branches_could_happen: boolean) -> integer {
    const MAX = math::MAX_UINT64
    let sz = bits::len64(MAX)
    if x >= MAX >> 3 {
        return 42
    }
    if x <= MAX >> 6 {
        return 42
    }
    let y = bits::len64(x)
    if ensure_both_branches_could_happen {
        if sz - 6 <= y and y <= sz - 3 {
            return -42
        }
    } else {
        if y < sz - 6 or sz - 3 < y {
            return 1337
        }
    }
    return y
}

function bit_len32(x: uint32, ensure_both_branches_could_happen: boolean) -> integer {
    const MAX = math::MAX_UINT32
    let sz = bits::len32(MAX)
    if x >= MAX >> 3 {
        return 42
    }
    if x <= MAX >> 6 {
        return 42
    }
    let y = bits::len32(x)
    if ensure_both_branches_could_happen {
        if sz - 6 <= y and y <= sz - 3 {
            return -42
        }
    } else {
        if y < sz - 6 or sz - 3 < y {
            return 1337
        }
    }
    return y
}

function bit_len16(x: uint16, ensure_both_branches_could_happen: boolean) -> integer {
    const MAX = math::MAX_UINT16
    let sz = bits::len16(MAX)
    if x >= MAX >> 3 {
        return 42
    }
    if x <= MAX >> 6 {
        return 42
    }
    let y = bits::len16(x)
    if ensure_both_branches_could_happen {
        if sz - 6 <= y and y <= sz - 3 {
            return -42
        }
    } else {
        if y < sz - 6 or sz - 3 < y {
            return 1337
        }
    }
    return y
}

function bit_len8(x: uint8, ensure_both_branches_could_happen: boolean) -> integer {
    const MAX = math::MAX_UINT8
    let sz = bits::len8(MAX)
    if x >= MAX >> 3 {
        return 42
    }
    if x <= MAX >> 6 {
        return 42
    }
    let y = bits::len8(x)
    if ensure_both_branches_could_happen {
        if sz - 6 <= y and y <= sz - 3 {
            return -42
        }
    } else {
        if y < sz - 6 or sz - 3 < y {
            return 1337
        }
    }
    return y
}

function xor64(mutable a: uint64, mutable b: uint64, ensure_both_branches_could_happen: boolean) -> integer {
    a = min(a, 0xff)
    b = min(b, 0xfff)
    let z = a ^ b
    if ensure_both_branches_could_happen {
        if z > 0xfff {
            return 42
        }
    } else {
        if z <= 0xfff {
            return 1337
        }
    }
    return z as integer
}

function or64(mutable a: uint64, mutable b: uint64, ensure_both_branches_could_happen: boolean) -> integer {
    a = min(a, 0xff)
    b = min(b, 0xfff)
    let z = a | b
    if ensure_both_branches_could_happen {
        if z > 0xfff {
            return 42
        }
    } else {
        if z <= 0xfff {
            return 1337
        }
    }
    return z as integer
}

function mod64u_with_smaller_dividend_max(mutable a: uint64, mutable b: uint64, ensure_both_branches_could_happen: boolean) -> integer {
    a = min(a, 0xff)
    b = min(b, 0xfff)
    let z = bits::len64(a % b)
    if ensure_both_branches_could_happen {
        if z > bits::len64(0xff) {
            return 42
        }
    } else {
        if z <= bits::len64(0xff) {
            return 1337
        }
    }
    return z
}

function mod64u_with_smaller_divisor_max(mutable a: uint64, mutable b: uint64, ensure_both_branches_could_happen: boolean) -> integer {
    a = min(a, 0xfff)
    b = min(b, 0x10)
    let z = bits::len64(a % b)
    if ensure_both_branches_could_happen {
        if z > bits::len64(0x10 - 1) {
            return 42
        }
    } else {
        if z <= bits::len64(0x10 - 1) {
            return 1337
        }
    }
    return z
}

function mod64u_with_identical_max(mutable a: uint64, mutable b: uint64, ensure_both_branches_could_happen: boolean) -> integer {
    a = min(a, 0x10)
    b = min(b, 0x10)
    let z = bits::len64(a % b)
    if ensure_both_branches_could_happen {
        if z > bits::len64(0x10 - 1) {
            return 42
        }
    } else {
        if z <= bits::len64(0x10 - 1) {
            return 1337
        }
    }
    return z
}

function mod64s_positive_with_smaller_dividend_max(mutable a: int64, mutable b: int64, ensure_both_branches_could_happen: boolean) -> int64 {
    if a < 0 or b < 0 {
        return 42
    }
    a = min(a, 0xff)
    b = min(b, 0xfff)
    let z = a % b
    if ensure_both_branches_could_happen {
        if z > 0xff {
            return 42
        }
    } else {
        if z <= 0xff {
            return 1337
        }
    }
    return z
}

function mod64s_positive_with_smaller_divisor_max(mutable a: int64, mutable b: int64, ensure_both_branches_could_happen: boolean) -> int64 {
    if a < 0 or b < 0 {
        return 42
    }
    a = min(a, 0xfff)
    b = min(b, 0xff)
    let z = a % b
    if ensure_both_branches_could_happen {
        if z > 0xff - 1 {
            return 42
        }
    } else {
        if z <= 0xff - 1 {
            return 1337
        }
    }
    return z
}

function mod64s_positive_with_identical_max(mutable a: int64, mutable b: int64, ensure_both_branches_could_happen: boolean) -> int64 {
    if a < 0 or b < 0 {
        return 42
    }
    a = min(a, 0xfff)
    b = min(b, 0xfff)
    let z = a % b
    if ensure_both_branches_could_happen {
        if z > 0xfff - 1 {
            return 42
        }
    } else {
        if z <= 0xfff - 1 {
            return 1337
        }
    }
    return z
}

function div64u(mutable a: uint64, mutable b: uint64, ensure_all_branches_could_happen: () -> boolean) -> uint64 {
    a = min(a, 0xffff)
    a = max(a, 0xfff)
    b = min(b, 0xff)
    b = max(b, 0xf)
    let z = a / b
    if ensure_all_branches_could_happen() and z > 0xffff / 0xf {
        return 42
    }
    if ensure_all_branches_could_happen() and z <= 0xffff / 0xf {
        return 1337
    }
    if ensure_all_branches_could_happen() and z < 0xfff / 0xff {
        return 42
    }
    if ensure_all_branches_could_happen() and z >= 0xfff / 0xff {
        return 42
    }
    return z
}

function div64s(mutable a: int64, mutable b: int64, ensure_all_branches_could_happen: () -> boolean) -> int64 {
    if a < 0 or b < 0 {
        return 42
    }
    a = min(a, 0xffff)
    a = max(a, 0xfff)
    b = min(b, 0xff)
    b = max(b, 0xf)
    let z = a / b
    if ensure_all_branches_could_happen() and z > 0xffff / 0xf {
        return 42
    }
    if ensure_all_branches_could_happen() and z <= 0xffff / 0xf {
        return 1337
    }
    if ensure_all_branches_could_happen() and z < 0xfff / 0xff {
        return 42
    }
    if ensure_all_branches_could_happen() and z >= 0xfff / 0xff {
        return 42
    }
    return z
}

function trunc64to16(mutable a: uint64, ensure_all_branches_could_happen: () -> boolean) -> uint16 {
    a = min(a, 0xfff)
    a = max(a, 0xff)
    let z = a as uint16
    if ensure_all_branches_could_happen() and z > 0xfff {
        return 42
    }
    if ensure_all_branches_could_happen() and z <= 0xfff {
        return 1337
    }
    if ensure_all_branches_could_happen() and z < 0xff {
        return 42
    }
    if ensure_all_branches_could_happen() and z >= 0xff {
        return 1337
    }
    return z
}

function com64(mutable a: uint64, ensure_all_branches_could_happen: () -> boolean) -> uint64 {
    a = min(a, 0xffff)
    a = max(a, 0xff)
    let z = ~a
    if ensure_all_branches_could_happen() and z > ~(0xff as uint64) {
        return 42
    }
    if ensure_all_branches_could_happen() and z <= ~(0xff as uint64) {
        return 1337
    }
    if ensure_all_branches_could_happen() and z < ~(0xffff as uint64) {
        return 42
    }
    if ensure_all_branches_could_happen() and z >= ~(0xffff as uint64) {
        return 1337
    }
    return z
}

function neg64(mutable a: uint64, ensure_all_branches_could_happen: () -> boolean) -> uint64 {
    let lo: uint64 = 0xff
    let hi: uint64 = 0xfff
    a = min(a, hi)
    a = max(a, lo)
    let z = -a
    if ensure_all_branches_could_happen() and z > -lo {
        return 42
    }
    if ensure_all_branches_could_happen() and z <= -lo {
        return 1337
    }
    if ensure_all_branches_could_happen() and z < -hi {
        return 42
    }
    if ensure_all_branches_could_happen() and z >= -hi {
        return 1337
    }
    return z
}

function neg64might_overflow_during_neg(mutable a: uint64, ensure_all_branches_could_happen: () -> boolean) -> uint64 {
    let lo: uint64 = 0
    let hi: uint64 = 0xfff
    a = min(a, hi)
    a = max(a, lo)
    let z = -a
    if ensure_all_branches_could_happen() and z > -lo {
        return 42
    }
    if ensure_all_branches_could_happen() and z <= -lo {
        return 1337
    }
    if ensure_all_branches_could_happen() and z < -hi {
        return 42
    }
    if ensure_all_branches_could_happen() and z >= -hi {
        return 1337
    }
    return z
}

function phi_min(a: [byte], b: [byte]) {
    _ = a[..<min(a.length(), b.length())]
    _ = b[..<min(a.length(), b.length())]
    _ = a[..<max(a.length(), b.length())]
    _ = b[..<max(a.length(), b.length())]
    let mutable x = a.length()
    if x > b.length() {
        x = b.length()
        use_int(0)
    }
    _ = a[..<x]
    let mutable y = a.length()
    if y > b.length() {
        y = b.length()
        use_int(0)
    } else {
        use_int(1)
    }
    _ = b[..<y]
}

function min_phi_leq<T: uint | integer>(x: T, y: T) -> T {
    let mutable z: T = T::zero()
    if x <= y {
        z = x
    } else {
        z = y
    }
    return z
}

function max_phi_leq<T: uint | integer>(x: T, y: T) -> T {
    let mutable z: T = T::zero()
    if y <= x {
        z = x
    } else {
        z = y
    }
    return z
}

function math_based_on_phi_losange_min_u_first_leq(mutable x: uint, ensure_all_branches_could_happen: () -> boolean) -> uint {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = min_phi_leq(x, MAXC)
    x = max_phi_leq(x, MINC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function math_based_on_phi_losange_min_u_second_leq(mutable x: uint, ensure_all_branches_could_happen: () -> boolean) -> uint {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = max_phi_leq(x, MINC)
    x = min_phi_leq(x, MAXC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function math_based_on_phi_losange_min_first_leq(mutable x: integer, ensure_all_branches_could_happen: () -> boolean) -> integer {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = min_phi_leq(x, MAXC)
    x = max_phi_leq(x, MINC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function math_based_on_phi_losange_min_second_leq(mutable x: integer, ensure_all_branches_could_happen: () -> boolean) -> integer {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = max_phi_leq(x, MINC)
    x = min_phi_leq(x, MAXC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function min_phi_less<T: uint | integer>(x: T, y: T) -> T {
    let mutable z: T = T::zero()
    if x < y {
        z = x
    } else {
        z = y
    }
    return z
}

function max_phi_less<T: uint | integer>(x: T, y: T) -> T {
    let mutable z: T = T::zero()
    if y < x {
        z = x
    } else {
        z = y
    }
    return z
}

function math_based_on_phi_losange_min_u_first_less(mutable x: uint, ensure_all_branches_could_happen: () -> boolean) -> uint {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = min_phi_less(x, MAXC)
    x = max_phi_less(x, MINC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function math_based_on_phi_losange_min_u_second_less(mutable x: uint, ensure_all_branches_could_happen: () -> boolean) -> uint {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = max_phi_less(x, MINC)
    x = min_phi_less(x, MAXC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function math_based_on_phi_losange_min_first_less(mutable x: integer, ensure_all_branches_could_happen: () -> boolean) -> integer {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = min_phi_less(x, MAXC)
    x = max_phi_less(x, MINC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function math_based_on_phi_losange_min_second_less(mutable x: integer, ensure_all_branches_could_happen: () -> boolean) -> integer {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = max_phi_less(x, MINC)
    x = min_phi_less(x, MAXC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function math_based_on_phi_builtin_min_u_first(mutable x: uint, ensure_all_branches_could_happen: () -> boolean) -> uint {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = min(x, MAXC)
    x = max(x, MINC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function math_based_on_phi_builtin_min_u_second(mutable x: uint, ensure_all_branches_could_happen: () -> boolean) -> uint {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = max(x, MINC)
    x = min(x, MAXC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function math_based_on_phi_builtin_min_first(mutable x: integer, ensure_all_branches_could_happen: () -> boolean) -> integer {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = min(x, MAXC)
    x = max(x, MINC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function math_based_on_phi_builtin_min_second(mutable x: integer, ensure_all_branches_could_happen: () -> boolean) -> integer {
    const MAXC = 0xf2a
    const MINC = 0xf0a
    x = max(x, MINC)
    x = min(x, MAXC)
    const K = 1
    x += K
    if ensure_all_branches_could_happen() and x > MAXC + K {
        return 42
    }
    if ensure_all_branches_could_happen() and x <= MAXC + K {
        return 4242
    }
    if ensure_all_branches_could_happen() and x < MINC + K {
        return 424242
    }
    if ensure_all_branches_could_happen() and x >= MINC + K {
        return 42424242
    }
    return x
}

function issue16833(a: [byte], b: [byte]) {
    let n = a.copy_from(b)
    _ = a[n..]
    _ = b[n..]
    _ = a[..<n]
    _ = b[..<n]
}

function clamped_idx1(x: [integer], i: integer) -> integer {
    if x.length() == 0 {
        return 0
    }
    return x[min(max(0, i), x.length() - 1)]
}

function clamped_idx2(x: [integer], i: integer) -> integer {
    if x.length() == 0 {
        return 0
    }
    return x[max(min(i, x.length() - 1), 0)]
}

function cvt_bool_to_uint8_disprove(b: boolean) -> byte {
    let mutable c: byte = 0
    if b {
        c = 1
    }
    if c == 2 {
        c = 3
    }
    return c
}

function cvt_bool_to_uint8_bce(b: boolean, a: [int64; 2]) -> int64 {
    let mutable c = 0 as byte
    if b {
        c = 1
    }
    return a[c]
}

function transitive_proofs_through_non_overflowing_unsigned_add(mutable x: uint64, mutable y: uint64, z: uint64) {
    x &= (1 << 63) - 1
    y &= (1 << 63) - 1
    let mutable a = x + y
    if a > z {
        return
    }
    if x > z {
        return
    }
    if y > z {
        return
    }
    if a == x {
        return
    }
    if a == y {
        return
    }
    x |= 1
    y |= 1
    a = x + y
    if a == x {
        return
    }
    if a == y {
        return
    }
}

function transitive_proofs_through_overflowing_unsigned_add(mutable x: uint64, mutable y: uint64, z: uint64) {
    let mutable a = x + y
    if a > z {
        return
    }
    if x > z {
        return
    }
    if y > z {
        return
    }
    if a == x {
        return
    }
    if a == y {
        return
    }
    x |= 1
    y |= 1
    a = x + y
    if a == x {
        return
    }
    if a == y {
        return
    }
}

function transitive_proofs_through_non_overflowing_signed_add_positive(mutable x: int64, mutable y: int64, z: int64) {
    x &= (1 << 62) - 1
    y &= (1 << 62) - 1
    let mutable a = x + y
    if a > z {
        return
    }
    if x > z {
        return
    }
    if y > z {
        return
    }
    if a == x {
        return
    }
    if a == y {
        return
    }
    x |= 1
    y |= 1
    a = x + y
    if a == x {
        return
    }
    if a == y {
        return
    }
}

function transitive_proofs_through_overflowing_signed_add_positive(mutable x: int64, mutable y: int64, z: int64) {
    if x < 0 or y < 0 {
        return
    }
    let mutable a = x + y
    if a > z {
        return
    }
    if x > z {
        return
    }
    if y > z {
        return
    }
    if a == x {
        return
    }
    if a == y {
        return
    }
    x |= 1
    y |= 1
    a = x + y
    if a == x {
        return
    }
    if a == y {
        return
    }
}

function transitive_proofs_through_non_overflowing_signed_add_negative(x: int64, y: int64, z: int64) {
    if x < math::MIN_INT64 >> 1 or x > 0 or y < math::MIN_INT64 >> 1 or y > 0 {
        return
    }
    let mutable a = x + y
    if a < z {
        return
    }
    if x < z {
        return
    }
    if y < z {
        return
    }
    if a == x {
        return
    }
    if a == y {
        return
    }
    if x == 0 and y == 0 {
        return
    }
    a = x + y
    if a == x {
        return
    }
    if a == y {
        return
    }
}

function transitive_proofs_through_overflowing_signed_add_negative(mutable x: int64, mutable y: int64, z: int64) {
    if x >= 0 or y >= 0 {
        return
    }
    let mutable a = x + y
    if a < z {
        return
    }
    if x < z {
        return
    }
    if y < z {
        return
    }
    if a == x {
        return
    }
    if a == y {
        return
    }
    x |= 1
    y |= 1
    a = x + y
    if a == x {
        return
    }
    if a == y {
        return
    }
}

function transitive_proofs_through_non_overflowing_unsigned_sub(mutable x: uint64, mutable y: uint64, z: uint64) {
    x |= 0xfff
    y &= 0xfff
    let mutable a = x - y
    if a < z {
        return
    }
    if x < z {
        return
    }
    if y < z {
        return
    }
    if a == x {
        return
    }
    if a == y {
        return
    }
    y |= 1
    a = x - y
    if a == x {
        return
    }
    if a == y {
        return
    }
}

function transitive_proofs_through_overflowing_unsigned_sub(x: uint64, mutable y: uint64, z: uint64) {
    let mutable a = x - y
    if a < z {
        return
    }
    if x < z {
        return
    }
    if y < z {
        return
    }
    if a == x {
        return
    }
    if a == y {
        return
    }
    y |= 1
    a = x - y
    if a == x {
        return
    }
    if a == y {
        return
    }
}

function reslice_string(mutable s: string) -> byte {
    if s.length() >= 4 {
        s = s[2..]
        s = s[1..]
        return s[0]
    }
    return 0
}

function reslice_bytes(mutable b: [byte]) -> byte {
    if b.length() >= 4 {
        b = b[2..]
        b = b[1..]
        return b[0]
    }
    return 0
}

function issue74473(s: [uint]) {
    let mutable i = 0
    loop {
        if i >= s.length() {
            break
        }
        _ = s[i]
        i += 1
    }
}

function set_cap_max_based_on_element_size(x: [uint64]) -> integer {
    let c = x.capacity() as uintptr
    let max = ~(0 as uintptr) >> 3
    if c > max {
        return 42
    }
    if c <= max {
        return 1337
    }
    return 0
}

function issue75144for(mutable a: [uint64], mutable b: [uint64]) -> boolean {
    if a.length() == b.length() {
        while a.length() > 4 {
            a = a[4..]
            b = b[4..]
        }
        if a.length() == b.length() {
            return true
        }
    }
    return false
}

function issue75144if(mutable a: [uint64], mutable b: [uint64]) -> boolean {
    if a.length() == b.length() {
        if a.length() > 4 {
            a = a[4..]
            b = b[4..]
        }
        if a.length() == b.length() {
            return true
        }
    }
    return false
}

function issue75144if2(mutable a: [uint64], mutable b: [uint64], mutable c: [uint64], mutable d: [uint64]) -> boolean {
    let mutable r: boolean = false
    if a.length() != b.length() or c.length() != d.length() {
        return r
    }
    if a.length() <= 4 or c.length() <= 4 {
        return r
    }
    if a.length() < c.length() {
        c = c[4..]
        d = d[4..]
    } else {
        a = a[4..]
        b = b[4..]
    }
    if a.length() == c.length() {
        return r
    }
    if a.length() == b.length() {
        r = true
    }
    if c.length() == d.length() {
        r = true
    }
    return r
}

function issue75144for_cannot(mutable a: [uint64], mutable b: [uint64]) -> boolean {
    if a.length() == b.length() {
        while a.length() > 4 {
            a = a[4..]
            b = b[4..]
            while a.length() > 2 {
                a = a[2..]
                b = b[2..]
            }
        }
        if a.length() == b.length() {
            return true
        }
    }
    return false
}

function issue75144if_cannot(mutable a: [uint64], mutable b: [uint64]) -> boolean {
    if a.length() == b.length() {
        if a.length() > 4 {
            a = a[4..]
            b = b[4..]
            if a.length() > 2 {
                a = a[2..]
                b = b[2..]
            }
        }
        if a.length() == b.length() {
            return true
        }
    }
    return false
}

function issue75144if_cannot2(mutable a: [uint64], mutable b: [uint64]) -> boolean {
    if a.length() == b.length() {
        if a.length() > 4 {
            a = a[4..]
            b = b[4..]
        } else if a.length() > 2 {
            a = a[2..]
            b = b[2..]
        }
        if a.length() == b.length() {
            return true
        }
    }
    return false
}

function issue75144for_not(mutable a: [uint64], mutable b: [uint64]) -> boolean {
    if a.length() == b.length() {
        while a.length() > 4 {
            a = a[4..]
            b = b[3..]
        }
        if a.length() == b.length() {
            return true
        }
    }
    return false
}

function issue75144for_not2(mutable a: [uint64], mutable b: [uint64], c: [uint64]) -> boolean {
    if a.length() == b.length() {
        while a.length() > 4 {
            a = a[4..]
            b = c[4..]
        }
        if a.length() == b.length() {
            return true
        }
    }
    return false
}

function issue75144if_not(mutable a: [uint64], mutable b: [uint64]) -> boolean {
    if a.length() == b.length() {
        if a.length() > 4 {
            a = a[4..]
        } else {
            b = b[4..]
        }
        if a.length() == b.length() {
            return true
        }
    }
    return false
}

function issue76269(a: [byte], b: [byte]) -> byte {
    let len_a = a.length()
    let len_b = b.length()
    let mutable idx_a = len_a - 1
    let mutable idx_b = len_b - 1
    let mutable c = 0 as byte
    while idx_a >= 0 and idx_b >= 0 {
        c ^= a[idx_a]
        c ^= b[idx_b]
        idx_a -= 1
        idx_b -= 1
    }
    return c
}

function ex76269should_not_ind_var() {
    let mutable i = 0
    let mutable j = 0
    let a: [byte; 4] = ([byte; 4])::zero()
    loop {
        if i >= 4 {
            jump 'next
        }
        if j >= 4 {
            break
        }
        label 'next:
        (_, _) = (a[i], a[j])
        i += 1
        j += 1
    }
}

function issue45078reverse(mutable s: [integer]) {
    {
        let mutable i = 0
        let mutable j = s.length() - 1
        while i < j {
            let tmp = s[i]
            s[i] = s[j]
            s[j] = tmp
            (i, j) = (i + 1, j - 1)
        }
    }
}

function ex45078reverse(mutable s: [integer], low: integer, high: integer) {
    if low >= 0 and high < s.length() {
        {
            let mutable i = low
            let mutable j = high
            while i < j {
                let tmp = s[i]
                s[i] = s[j]
                s[j] = tmp
                (i, j) = (i + 1, j - 1)
            }
        }
    }
}

function mul_into_and(a: uint, b: uint) -> uint {
    if a > 1 or b > 1 {
        return 0
    }
    return a * b
}

function mul_into_cond_select(a: uint, b: uint) -> uint {
    if a > 1 {
        return 0
    }
    return a * b
}

function div7pos(x: int32) -> boolean {
    if x > 0 {
        return x % 7 == 0
    }
    return false
}

function div2pos(x: [integer]) -> integer {
    return x.length() / 2
}

function div3pos(x: [integer]) -> integer {
    return x.length() / 3
}

let mutable len200: [integer; 200]

function modbound1(mutable u: uint64) -> integer {
    let mutable s = 0
    while u > 0 {
        let mutable d: uint64 = 0
        (u, d) = (u / 100, u % 100)
        s += len200[d * 2 + 1]
    }
    return s
}

function modbound2(p: &[integer; 10], x: uint) -> integer {
    return p[x % 9 + 1]
}

function shiftbound(x: integer) -> integer {
    return 1 << (x % 11)
}

function shiftbound2(x: integer) -> integer {
    return 1 << (x % 8)
}

function rangebound1(x: [integer]) -> integer {
    let mutable s = 0
    for i in 0..<1000 {
        if i < x.length() {
            s += x[i]
        }
    }
    return s
}

function rangebound2(x: [integer]) -> integer {
    let mutable s = 0
    if x.length() > 0 {
        for i in 0..<1000 {
            s += x[i % x.length()]
        }
    }
    return s
}

function swapbound(mutable v: [integer]) {
    {
        let mutable i = 0
        while i < v.length() / 2 {
            (v[i], v[v.length() - 1 - i]) = (v[v.length() - 1 - i], v[i])
            i += 1
        }
    }
}

function rightshift(v: &[integer; 256]) -> integer {
    for i in 0..<1024 {
        if v[i / 32] == 0 {
            return i
        }
    }
    for i in 0..<1024 {
        if v[i >> 2] == 0 {
            return i
        }
    }
    return -1
}

function right_shift_bounds(v: integer, s: integer) {
    if -8 <= v and v <= -2 and 1 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
    if -80 <= v and v <= -20 and 1 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
    if -8 <= v and v <= 10 and 1 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
    if 2 <= v and v <= 10 and 1 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
    if -8 <= v and v <= -2 and 0 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
    if -80 <= v and v <= -20 and 0 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
    if -8 <= v and v <= 10 and 0 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
    if 2 <= v and v <= 10 and 0 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
    if -8 <= v and v <= -2 and -1 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
    if -80 <= v and v <= -20 and -1 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
    if -8 <= v and v <= 10 and -1 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
    if 2 <= v and v <= 10 and -1 <= s and s <= 3 {
        let x = v >> s
        prove(x)
    }
}

function unsigned_right_shift_bounds(v: uint, s: integer) {
    if 2 <= v and v <= 10 and -1 <= s and s <= 3 {
        let x = v >> s
        proveu(x)
    }
    if 2 <= v and v <= 10 and 0 <= s and s <= 3 {
        let x = v >> s
        proveu(x)
    }
    if 2 <= v and v <= 10 and 1 <= s and s <= 3 {
        let x = v >> s
        proveu(x)
    }
    if 20 <= v and v <= 100 and 1 <= s and s <= 3 {
        let x = v >> s
        proveu(x)
    }
}

function sub_lengths1(b: [byte], i: integer) {
    if i >= 0 and i <= b.length() {
        _ = b[b.length() - i..]
    }
}

function sub_lengths2(b: [byte], i: integer) {
    if i >= 0 and i <= b.length() {
        _ = b[..<b.length() - i]
    }
}

function issue76355(s: [integer], i: integer) -> integer {
    let a: [integer; 10] = ([integer; 10])::zero()
    if i <= s.length() - 1 {
        let v = s.length() - i
        if v < 10 {
            return a[v]
        }
    }
    return 0
}

function string_dot_dot_dot(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() - 2 {
            if s[i] == '.' and s[i + 1] == '.' and s[i + 2] == '.' {
                return true
            }
            i += 1
        }
    }
    return false
}

function bytes_dot_dot_dot(s: [byte]) -> boolean {
    {
        let mutable i = 0
        while i < s.length() - 2 {
            if s[i] == '.' and s[i + 1] == '.' and s[i + 2] == '.' {
                return true
            }
            i += 1
        }
    }
    return false
}

// detect_slice_len_relation matches the pattern where
// 1. v := slicelen - index, OR v := slicecap - index
// AND
// 2. index <= slicelen - K
// THEN
// slicecap - index >= slicelen - index >= K
function detect_slice_len_relation(s: [byte]) -> boolean {
    {
        let mutable i = 0
        while i <= s.length() - 3 {
            let v = s.length() - i
            if v >= 3 {
                return true
            }
            i += 1
        }
    }
    return false
}

function detect_string_len_relation(s: string) -> boolean {
    {
        let mutable i = 0
        while i <= s.length() - 3 {
            let v = s.length() - i
            if v >= 3 {
                return true
            }
            i += 1
        }
    }
    return false
}

function issue76688(x: uint64, y: uint64) -> uint64 {
    if x > 1 or y != 1 << 63 {
        return 42
    }
    return x * y
}

function issue76429(mutable s: [byte], k: integer) -> byte {
    if k < 0 or k >= s.length() {
        return 0
    }
    s = s[k..]
    return s[0]
}

function boolean_like_neq_with_one_to_eq_with_zero(mutable x: uint64) -> uint64 {
    x = min(x, 1)
    if x != 1 {
        return 42
    }
    return 1337
}

function boolean_like_eq_with_one_to_neq_with_zero(mutable x: uint64) -> uint64 {
    x = min(x, 1)
    if x == 1 {
        return 42
    }
    return 1337
}

function noop_and64(mutable x: uint64) -> uint64 {
    x = max(x, 0x0f0f0)
    x = min(x, 0x0f0ff)
    x &= 0xff0ff
    return x
}

function noop_and64_do_nothing_clears_fixed(mutable x: uint64) -> uint64 {
    x = max(x, 0x0f0f0)
    x = min(x, 0x0f0ff)
    x &= 0xf80ff
    return x
}

function noop_and64_do_nothing_may_clear_varying(mutable x: uint64) -> uint64 {
    x = max(x, 0x0f0f0)
    x = min(x, 0x0f0ff)
    x &= 0xff0f8
    return x
}

function noop_or64(mutable x: uint64) -> uint64 {
    x = max(x, 0x0f0f0)
    x = min(x, 0x0f0ff)
    x |= 0x0f0f0
    return x
}

function noop_or64_do_nothing_sets_fixed(mutable x: uint64) -> uint64 {
    x = max(x, 0x0f0f0)
    x = min(x, 0x0f0ff)
    x |= 0x8f0f0
    return x
}

function noop_or64_do_nothing_may_set_varying(mutable x: uint64) -> uint64 {
    x = max(x, 0x0f0f0)
    x = min(x, 0x0f0ff)
    x |= 0x0f0f8
    return x
}

function limit_flow_through_and(mutable x: uint64, y: uint64, ensure_all_branches_could_happen: () -> boolean) -> integer {
    x = min(x, 1337)
    x &= y
    if ensure_all_branches_could_happen() and x <= 1337 {
        return 1
    }
    if ensure_all_branches_could_happen() and x < 1338 {
        return 2
    }
    if ensure_all_branches_could_happen() and x <= 1336 {
        return 3
    }
    if ensure_all_branches_could_happen() and x < 1337 {
        return 4
    }
    return 0
}

//x:noinline
function prove(x: integer) {
}

//x:noinline
function proveu(x: uint) {
}

//x:noinline
function use_int(a: integer) {
}

//x:noinline
function use_slice(a: [integer]) {
}

function main() {
}
