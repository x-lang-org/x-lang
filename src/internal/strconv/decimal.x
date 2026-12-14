// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Multiprecision decimal numbers.
// For floating-point formatting only; not general purpose.
// Only operations are assign and (binary) left/right shift.
// Can do binary floating point in multiprecision decimal precisely
// because 2 divides 10; cannot do decimal floating point
// in multiprecision binary precisely.

// Translated from go1.27.5 src/internal/strconv/decimal.go
module strconv

struct Decimal {
    d: [byte; 800],
    nd: integer,
    dp: integer,
    neg: boolean,
    trunc: boolean,
}

export function (a: &Decimal).string() -> string {
    let mutable n = 10 + a.nd
    if a.dp > 0 {
        n += a.dp
    }
    if a.dp < 0 {
        n += -a.dp
    }
    let mutable buf = ([byte])::with_length(n)
    let mutable w = 0
    when {
        a.nd == 0 => {
            return "0"
        }
        a.dp <= 0 => {
            buf[w] = '0'
            w += 1
            buf[w] = '.'
            w += 1
            w += digit_zero(buf[w..<w + -a.dp])
            w += buf[w..].copy_from(a.d[0..<a.nd])
        }
        a.dp < a.nd => {
            w += buf[w..].copy_from(a.d[0..<a.dp])
            buf[w] = '.'
            w += 1
            w += buf[w..].copy_from(a.d[a.dp..<a.nd])
        }
        _ => {
            w += buf[w..].copy_from(a.d[0..<a.nd])
            w += digit_zero(buf[w..<w + a.dp - a.nd])
        }
    }
    return buf[0..<w] as string
}

function digit_zero(mutable dst: [byte]) -> integer {
    for i in 0..<dst.length() {
        dst[i] = '0'
    }
    return dst.length()
}

// trim trailing zeros from number.
// (They are meaningless; the decimal point is tracked
// independent of the number of digits.)
function trim(mutable a: &Decimal) {
    while a.nd > 0 and a.d[a.nd - 1] == '0' {
        a.nd -= 1
    }
    if a.nd == 0 {
        a.dp = 0
    }
}

// Decimal.assign v to a.
export function (mutable a: &Decimal).assign(mutable v: uint64) {
    let mutable buf: [byte; 24] = ([byte; 24])::zero()
    let mutable n = 0
    while v > 0 {
        let v1 = v / 10
        v -= 10 * v1
        buf[n] = (v + '0') as byte
        n += 1
        v = v1
    }
    a.nd = 0
    {
        n -= 1
        while n >= 0 {
            a.d[a.nd] = buf[n]
            a.nd += 1
            n -= 1
        }
    }
    a.dp = a.nd
    trim(a)
}

// Maximum shift that we can do in one pass without overflow.
// A uint has 32 or 64 bits, and we have to be able to accommodate 9<<k.
const UINT_SIZE = 32 << (~(0 as uint) >> 63)

const MAX_SHIFT = UINT_SIZE - 4

// Binary shift right (/ 2) by k bits.  k <= maxShift to avoid overflow.
function right_shift(mutable a: &Decimal, k: uint) {
    let mutable r = 0
    let mutable w = 0
    let mutable n: uint = 0
    while n >> k == 0 {
        if r >= a.nd {
            if n == 0 {
                a.nd = 0
                return
            }
            while n >> k == 0 {
                n = n * 10
                r += 1
            }
            break
        }
        let c = a.d[r] as uint
        n = n * 10 + c - '0'
        r += 1
    }
    a.dp -= r - 1
    let mask: uint = (1 << k) - 1
    while r < a.nd {
        let c = a.d[r] as uint
        let dig = n >> k
        n &= mask
        a.d[w] = (dig + '0') as byte
        w += 1
        n = n * 10 + c - '0'
        r += 1
    }
    while n > 0 {
        let dig = n >> k
        n &= mask
        if w < a.d.length() {
            a.d[w] = (dig + '0') as byte
            w += 1
        } else if dig > 0 {
            a.trunc = true
        }
        n = n * 10
    }
    a.nd = w
    trim(a)
}

struct LeftCheat {
    delta: integer,
    cutoff: string,
}

let leftcheats: [LeftCheat] = [
    LeftCheat { delta: 0, cutoff: "" }, LeftCheat { delta: 1, cutoff: "5" },
    LeftCheat { delta: 1, cutoff: "25" }, LeftCheat { delta: 1, cutoff: "125" },
    LeftCheat { delta: 2, cutoff: "625" }, LeftCheat { delta: 2, cutoff: "3125" },
    LeftCheat { delta: 2, cutoff: "15625" }, LeftCheat { delta: 3, cutoff: "78125" },
    LeftCheat { delta: 3, cutoff: "390625" }, LeftCheat { delta: 3, cutoff: "1953125" },
    LeftCheat { delta: 4, cutoff: "9765625" }, LeftCheat { delta: 4, cutoff: "48828125" },
    LeftCheat { delta: 4, cutoff: "244140625" }, LeftCheat { delta: 4, cutoff: "1220703125" },
    LeftCheat { delta: 5, cutoff: "6103515625" },
    LeftCheat { delta: 5, cutoff: "30517578125" },
    LeftCheat { delta: 5, cutoff: "152587890625" },
    LeftCheat { delta: 6, cutoff: "762939453125" },
    LeftCheat { delta: 6, cutoff: "3814697265625" },
    LeftCheat { delta: 6, cutoff: "19073486328125" },
    LeftCheat { delta: 7, cutoff: "95367431640625" },
    LeftCheat { delta: 7, cutoff: "476837158203125" },
    LeftCheat { delta: 7, cutoff: "2384185791015625" },
    LeftCheat { delta: 7, cutoff: "11920928955078125" },
    LeftCheat { delta: 8, cutoff: "59604644775390625" },
    LeftCheat { delta: 8, cutoff: "298023223876953125" },
    LeftCheat { delta: 8, cutoff: "1490116119384765625" },
    LeftCheat { delta: 9, cutoff: "7450580596923828125" },
    LeftCheat { delta: 9, cutoff: "37252902984619140625" },
    LeftCheat { delta: 9, cutoff: "186264514923095703125" },
    LeftCheat { delta: 10, cutoff: "931322574615478515625" },
    LeftCheat { delta: 10, cutoff: "4656612873077392578125" },
    LeftCheat { delta: 10, cutoff: "23283064365386962890625" },
    LeftCheat { delta: 10, cutoff: "116415321826934814453125" },
    LeftCheat { delta: 11, cutoff: "582076609134674072265625" },
    LeftCheat { delta: 11, cutoff: "2910383045673370361328125" },
    LeftCheat { delta: 11, cutoff: "14551915228366851806640625" },
    LeftCheat { delta: 12, cutoff: "72759576141834259033203125" },
    LeftCheat { delta: 12, cutoff: "363797880709171295166015625" },
    LeftCheat { delta: 12, cutoff: "1818989403545856475830078125" },
    LeftCheat { delta: 13, cutoff: "9094947017729282379150390625" },
    LeftCheat { delta: 13, cutoff: "45474735088646411895751953125" },
    LeftCheat { delta: 13, cutoff: "227373675443232059478759765625" },
    LeftCheat { delta: 13, cutoff: "1136868377216160297393798828125" },
    LeftCheat { delta: 14, cutoff: "5684341886080801486968994140625" },
    LeftCheat { delta: 14, cutoff: "28421709430404007434844970703125" },
    LeftCheat { delta: 14, cutoff: "142108547152020037174224853515625" },
    LeftCheat { delta: 15, cutoff: "710542735760100185871124267578125" },
    LeftCheat { delta: 15, cutoff: "3552713678800500929355621337890625" },
    LeftCheat { delta: 15, cutoff: "17763568394002504646778106689453125" },
    LeftCheat { delta: 16, cutoff: "88817841970012523233890533447265625" },
    LeftCheat { delta: 16, cutoff: "444089209850062616169452667236328125" },
    LeftCheat { delta: 16, cutoff: "2220446049250313080847263336181640625" },
    LeftCheat { delta: 16, cutoff: "11102230246251565404236316680908203125" },
    LeftCheat { delta: 17, cutoff: "55511151231257827021181583404541015625" },
    LeftCheat { delta: 17, cutoff: "277555756156289135105907917022705078125" },
    LeftCheat { delta: 17, cutoff: "1387778780781445675529539585113525390625" },
    LeftCheat { delta: 18, cutoff: "6938893903907228377647697925567626953125" },
    LeftCheat { delta: 18, cutoff: "34694469519536141888238489627838134765625" },
    LeftCheat { delta: 18, cutoff: "173472347597680709441192448139190673828125" },
    LeftCheat { delta: 19, cutoff: "867361737988403547205962240695953369140625" }
]

// Is the leading prefix of b lexicographically less than s?
function prefix_is_less_than(b: [byte], s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            if i >= b.length() {
                return true
            }
            if b[i] != s[i] {
                return b[i] < s[i]
            }
            i += 1
        }
    }
    return false
}

// Binary shift left (* 2) by k bits.  k <= maxShift to avoid overflow.
function left_shift(mutable a: &Decimal, k: uint) {
    let mutable delta = leftcheats[k].delta
    if prefix_is_less_than(a.d[0..<a.nd], leftcheats[k].cutoff) {
        delta -= 1
    }
    let mutable r = a.nd
    let mutable w = a.nd + delta
    let mutable n: uint = 0
    {
        r -= 1
        while r >= 0 {
            n += ((a.d[r] as uint) - '0') << k
            let quo = n / 10
            let rem = n - 10 * quo
            w -= 1
            if w < a.d.length() {
                a.d[w] = (rem + '0') as byte
            } else if rem != 0 {
                a.trunc = true
            }
            n = quo
            r -= 1
        }
    }
    while n > 0 {
        let quo = n / 10
        let rem = n - 10 * quo
        w -= 1
        if w < a.d.length() {
            a.d[w] = (rem + '0') as byte
        } else if rem != 0 {
            a.trunc = true
        }
        n = quo
    }
    a.nd += delta
    if a.nd >= a.d.length() {
        a.nd = a.d.length()
    }
    a.dp += delta
    trim(a)
}

// Binary shift left (k > 0) or right (k < 0).
export function (a: &Decimal).shift(mutable k: integer) {
    when {
        a.nd == 0 => {
        }
        k > 0 => {
            while k > MAX_SHIFT {
                left_shift(a, MAX_SHIFT)
                k -= MAX_SHIFT
            }
            left_shift(a, k as uint)
        }
        k < 0 => {
            while k < -MAX_SHIFT {
                right_shift(a, MAX_SHIFT)
                k += MAX_SHIFT
            }
            right_shift(a, (-k) as uint)
        }
    }
}

// If we chop a at nd digits, should we round up?
function should_round_up(a: &Decimal, nd: integer) -> boolean {
    if nd < 0 or nd >= a.nd {
        return false
    }
    if a.d[nd] == '5' and nd + 1 == a.nd {
        if a.trunc {
            return true
        }
        return nd > 0 and (a.d[nd - 1] - '0') % 2 != 0
    }
    return a.d[nd] >= '5'
}

// Decimal.round a to nd digits (or fewer).
// If nd is zero, it means we're rounding
// just to the left of the digits, as in
// 0.09 -> 0.1.
export function (mutable a: &Decimal).round(nd: integer) {
    if nd < 0 or nd >= a.nd {
        return
    }
    if should_round_up(a, nd) {
        a.round_up(nd)
    } else {
        a.round_down(nd)
    }
}

// Round a down to nd digits (or fewer).
export function (mutable a: &Decimal).round_down(nd: integer) {
    if nd < 0 or nd >= a.nd {
        return
    }
    a.nd = nd
    trim(a)
}

// Round a up to nd digits (or fewer).
export function (mutable a: &Decimal).round_up(nd: integer) {
    if nd < 0 or nd >= a.nd {
        return
    }
    {
        let mutable i = nd - 1
        while i >= 0 {
            let c = a.d[i]
            if c < '9' {
                a.d[i] += 1
                a.nd = i + 1
                return
            }
            i -= 1
        }
    }
    a.d[0] = '1'
    a.nd = 1
    a.dp += 1
}

// Extract integer part, rounded appropriately.
// No guarantees about overflow.
export function (a: &Decimal).rounded_integer() -> uint64 {
    if a.dp > 20 {
        return 0xFFFFFFFFFFFFFFFF
    }
    let mutable i: integer = 0
    let mutable n = 0 as uint64
    {
        i = 0
        while i < a.dp and i < a.nd {
            n = n * 10 + ((a.d[i] - '0') as uint64)
            i += 1
        }
    }
    while i < a.dp {
        n *= 10
        i += 1
    }
    if should_round_up(a, a.dp) {
        n += 1
    }
    return n
}
