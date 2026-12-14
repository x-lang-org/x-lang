// errorcheck -0 -d=ssa/prove/debug=1
//x:build amd64

// X 0.0.1 — test/loopbce.x
module main

import math

function f0a(a: [integer]) -> integer {
    let mutable x = 0
    for i in 0..<a.length() {
        x += a[i]
    }
    return x
}

function f0b(a: [integer]) -> integer {
    let mutable x = 0
    for i in 0..<a.length() {
        let b = a[i..]
        x += b[0]
    }
    return x
}

function f0c(a: [integer]) -> integer {
    let mutable x = 0
    for i in 0..<a.length() {
        let b = a[..<i + 1]
        x += b[0]
    }
    return x
}

function f1(a: [integer]) -> integer {
    let mutable x = 0
    for i in a {
        x += i
    }
    return x
}

function f2(a: [integer]) -> integer {
    let mutable x = 0
    {
        let mutable i = 1
        while i < a.length() {
            x += a[i]
            i += 1
        }
    }
    return x
}

function f4(a: [integer; 10]) -> integer {
    let mutable x = 0
    {
        let mutable i = 0
        while i < a.length() {
            x += a[i]
            i += 2
        }
    }
    return x
}

function f5(a: [integer; 10]) -> integer {
    let mutable x = 0
    {
        let mutable i = -10
        while i < a.length() {
            x += a[i + 10]
            i += 2
        }
    }
    return x
}

function f5_int32(a: [integer; 10]) -> integer {
    let mutable x = 0
    {
        let mutable i = (-10) as int32
        while i < a.length() as int32 {
            x += a[i + 10]
            i += 2
        }
    }
    return x
}

function f5_int16(a: [integer; 10]) -> integer {
    let mutable x = 0
    {
        let mutable i = (-10) as int16
        while i < a.length() as int16 {
            x += a[i + 10]
            i += 2
        }
    }
    return x
}

function f5_int8(a: [integer; 10]) -> integer {
    let mutable x = 0
    {
        let mutable i = (-10) as int8
        while i < a.length() as int8 {
            x += a[i + 10]
            i += 2
        }
    }
    return x
}

//x:noinline
function f6(a: [integer]) {
    for i in 0..<a.length() {
        let b = a[0..<i]
        f6(b)
    }
}

function g0a(a: string) -> integer {
    let mutable x = 0
    {
        let mutable i = 0
        while i < a.length() {
            x += a[i] as integer
            i += 1
        }
    }
    return x
}

function g0b(a: string) -> integer {
    let mutable x = 0
    {
        let mutable i = 0
        while a.length() > i {
            x += a[i] as integer
            i += 1
        }
    }
    return x
}

function g0c(a: string) -> integer {
    let mutable x = 0
    {
        let mutable i = a.length()
        while i > 0 {
            x += a[i - 1] as integer
            i -= 1
        }
    }
    return x
}

function g0d(a: string) -> integer {
    let mutable x = 0
    {
        let mutable i = a.length()
        while 0 < i {
            x += a[i - 1] as integer
            i -= 1
        }
    }
    return x
}

function g0e(a: string) -> integer {
    let mutable x = 0
    {
        let mutable i = a.length() - 1
        while i >= 0 {
            x += a[i] as integer
            i -= 1
        }
    }
    return x
}

function g0f(a: string) -> integer {
    let mutable x = 0
    {
        let mutable i = a.length() - 1
        while 0 <= i {
            x += a[i] as integer
            i -= 1
        }
    }
    return x
}

function g1() -> integer {
    let a = "evenlength"
    let mutable x = 0
    {
        let mutable i = 0
        while i < a.length() {
            x += a[i] as integer
            i += 2
        }
    }
    return x
}

function g2() -> integer {
    let a = "evenlength"
    let mutable x = 0
    {
        let mutable i = 0
        while i < a.length() {
            let mutable j = i
            if a[i] == 'e' {
                j = j + 1
            }
            x += a[j] as integer
            i += 2
        }
    }
    return x
}

function g3a() {
    let a = "this string has length 25"
    {
        let mutable i = 0
        while i < a.length() {
            use_string(a[i..])
            use_string(a[..<i + 3])
            use_string(a[..<i + 5])
            use_string(a[..<i + 6])
            i += 5
        }
    }
}

function g3b(a: string) {
    {
        let mutable i = 0
        while i < a.length() {
            use_string(a[i + 1..])
            i += 1
        }
    }
}

function g3c(a: string) {
    {
        let mutable i = 0
        while i < a.length() {
            use_string(a[..<i + 1])
            i += 1
        }
    }
}

function h1(a: [byte]) {
    let mutable c = a[..<128]
    for i in 0..<c.length() {
        c[i] = i as byte
    }
}

function h2(mutable a: [byte]) {
    for i in 0..<a[..<128].length() {
        a[i] = i as byte
    }
}

function k0(mutable a: [integer; 100]) -> [integer; 100] {
    {
        let mutable i = 10
        while i < 90 {
            if a[0] == 0xdeadbeef {
                i += 1
                continue
            }
            a[i - 11] = i
            a[i - 10] = i
            a[i - 5] = i
            a[i] = i
            a[i + 5] = i
            a[i + 10] = i
            a[i + 11] = i
            i += 1
        }
    }
    return a
}

function k1(a: [integer; 100]) -> [integer; 100] {
    {
        let mutable i = 10
        while i < 90 {
            if a[0] == 0xdeadbeef {
                i += 1
                continue
            }
            use_slice(a[..<i - 11])
            use_slice(a[..<i - 10])
            use_slice(a[..<i - 5])
            use_slice(a[..<i])
            use_slice(a[..<i + 5])
            use_slice(a[..<i + 10])
            use_slice(a[..<i + 11])
            use_slice(a[..<i + 12])
            i += 1
        }
    }
    return a
}

function k2(a: [integer; 100]) -> [integer; 100] {
    {
        let mutable i = 10
        while i < 90 {
            if a[0] == 0xdeadbeef {
                i += 1
                continue
            }
            use_slice(a[i - 11..])
            use_slice(a[i - 10..])
            use_slice(a[i - 5..])
            use_slice(a[i..])
            use_slice(a[i + 5..])
            use_slice(a[i + 10..])
            use_slice(a[i + 11..])
            use_slice(a[i + 12..])
            i += 1
        }
    }
    return a
}

function k3(mutable a: [integer; 100]) -> [integer; 100] {
    {
        let mutable i = -10
        while i < 90 {
            if a[0] == 0xdeadbeef {
                i += 1
                continue
            }
            a[i + 9] = i
            a[i + 10] = i
            a[i + 11] = i
            i += 1
        }
    }
    return a
}

function k3neg(mutable a: [integer; 100]) -> [integer; 100] {
    {
        let mutable i = 89
        while i > -11 {
            if a[0] == 0xdeadbeef {
                i -= 1
                continue
            }
            a[i + 9] = i
            a[i + 10] = i
            a[i + 11] = i
            i -= 1
        }
    }
    return a
}

function k3neg2(mutable a: [integer; 100]) -> [integer; 100] {
    {
        let mutable i = 89
        while i >= -10 {
            if a[0] == 0xdeadbeef {
                i -= 1
                continue
            }
            a[i + 9] = i
            a[i + 10] = i
            a[i + 11] = i
            i -= 1
        }
    }
    return a
}

function k4(mutable a: [integer; 100]) -> [integer; 100] {
    let min = (-1 << 63) + 1
    {
        let mutable i = min
        while i < min + 50 {
            a[i - min] = i
            i += 1
        }
    }
    return a
}

function k5(mutable a: [integer; 100]) -> [integer; 100] {
    let max = (1 << 63) - 1
    {
        let mutable i = max - 50
        while i < max {
            a[i - max + 50] = i
            a[i - (max - 70)] = i
            i += 1
        }
    }
    return a
}

function d1(mutable a: [integer; 100]) -> [integer; 100] {
    {
        let mutable i = 0
        while i < 100 {
            {
                let mutable j = 0
                while j < i {
                    a[j] = 0
                    a[j + 1] = 0
                    a[j + 2] = 0
                    j += 1
                }
            }
            i += 1
        }
    }
    return a
}

function d2(mutable a: [integer; 100]) -> [integer; 100] {
    {
        let mutable i = 0
        while i < 100 {
            {
                let mutable j = 0
                while i > j {
                    a[j] = 0
                    a[j + 1] = 0
                    a[j + 2] = 0
                    j += 1
                }
            }
            i += 1
        }
    }
    return a
}

function d3(mutable a: [integer; 100]) -> [integer; 100] {
    {
        let mutable i = 0
        while i <= 99 {
            {
                let mutable j = 0
                while j <= i - 1 {
                    a[j] = 0
                    a[j + 1] = 0
                    a[j + 2] = 0
                    j += 1
                }
            }
            i += 1
        }
    }
    return a
}

function d4() {
    {
        let mutable i = (math::MAX_INT64 - 9) as int64
        while i < math::MAX_INT64 - 2 {
            use_string("foo")
            i += 4
        }
    }
    {
        let mutable i = (math::MAX_INT64 - 8) as int64
        while i < math::MAX_INT64 - 2 {
            use_string("foo")
            i += 4
        }
    }
    {
        let mutable i = (math::MAX_INT64 - 7) as int64
        while i < math::MAX_INT64 - 2 {
            use_string("foo")
            i += 4
        }
    }
    {
        let mutable i = (math::MAX_INT64 - 6) as int64
        while i < math::MAX_INT64 - 2 {
            use_string("foo")
            i += 4
        }
    }
    {
        let mutable i = (math::MAX_INT64 - 9) as int64
        while i <= math::MAX_INT64 - 2 {
            use_string("foo")
            i += 4
        }
    }
    {
        let mutable i = (math::MAX_INT64 - 8) as int64
        while i <= math::MAX_INT64 - 2 {
            use_string("foo")
            i += 4
        }
    }
    {
        let mutable i = (math::MAX_INT64 - 7) as int64
        while i <= math::MAX_INT64 - 2 {
            use_string("foo")
            i += 4
        }
    }
    {
        let mutable i = (math::MAX_INT64 - 6) as int64
        while i <= math::MAX_INT64 - 2 {
            use_string("foo")
            i += 4
        }
    }
}

function d5() {
    {
        let mutable i = (math::MIN_INT64 + 9) as int64
        while i > math::MIN_INT64 + 2 {
            use_string("foo")
            i -= 4
        }
    }
    {
        let mutable i = (math::MIN_INT64 + 8) as int64
        while i > math::MIN_INT64 + 2 {
            use_string("foo")
            i -= 4
        }
    }
    {
        let mutable i = (math::MIN_INT64 + 7) as int64
        while i > math::MIN_INT64 + 2 {
            use_string("foo")
            i -= 4
        }
    }
    {
        let mutable i = (math::MIN_INT64 + 6) as int64
        while i > math::MIN_INT64 + 2 {
            use_string("foo")
            i -= 4
        }
    }
    {
        let mutable i = (math::MIN_INT64 + 9) as int64
        while i >= math::MIN_INT64 + 2 {
            use_string("foo")
            i -= 4
        }
    }
    {
        let mutable i = (math::MIN_INT64 + 8) as int64
        while i >= math::MIN_INT64 + 2 {
            use_string("foo")
            i -= 4
        }
    }
    {
        let mutable i = (math::MIN_INT64 + 7) as int64
        while i >= math::MIN_INT64 + 2 {
            use_string("foo")
            i -= 4
        }
    }
    {
        let mutable i = (math::MIN_INT64 + 6) as int64
        while i >= math::MIN_INT64 + 2 {
            use_string("foo")
            i -= 4
        }
    }
}

function bce1() {
    let a = 9223372036854774057 as int64
    let b = (-1547) as int64
    let z = 1337 as int64
    if a % z == b % z {
        panic("invalid test: modulos should differ")
    }
    {
        let mutable i = b
        while i < a {
            use_string("foobar")
            i += z
        }
    }
}

function nobce2(a: string) {
    {
        let mutable i = 0 as int64
        while i < a.length() as int64 {
            use_string(a[i..])
            i += 1
        }
    }
    {
        let mutable i = 0 as int64
        while i < (a.length() as int64) - 31337 {
            use_string(a[i..])
            i += 1
        }
    }
    {
        let mutable i = 0 as int64
        while i < (a.length() as int64) + ((-1 << 63) as int64) {
            use_string(a[i..])
            i += 1
        }
    }
    let j = (a.length() as int64) - 123
    {
        let mutable i = 0 as int64
        while i < j + 123 + ((-1 << 63) as int64) {
            use_string(a[i..])
            i += 1
        }
    }
    {
        let mutable i = 0 as int64
        while i < j + 122 + ((-1 << 63) as int64) {
            use_string(a[i..])
            i += 1
        }
    }
}

function nobce3(a: [int64; 100]) -> [int64; 100] {
    let min = (-1 << 63) as int64
    let max = ((1 << 63) - 1) as int64
    {
        let mutable i = min
        while i < max {
            i += 1
        }
    }
    return a
}

function issue26116a(mutable a: [integer]) {
    {
        let mutable i = 3
        while i > 6 {
            a[i] = 0
            i += 1
        }
    }
    {
        let mutable i = 7
        while i < 3 {
            a[i] = 1
            i -= 1
        }
    }
}

function stride1(x: &[integer; 7]) -> integer {
    let mutable s = 0
    {
        let mutable i = 0
        while i <= 8 {
            s += x[i]
            i += 3
        }
    }
    return s
}

function stride2(x: &[integer; 7]) -> integer {
    let mutable s = 0
    {
        let mutable i = 0
        while i < 9 {
            s += x[i]
            i += 3
        }
    }
    return s
}

// This loop should not be proved anything.
function small_int_up(mutable arr: &[integer; 128]) {
    {
        let mutable i = 0 as int8
        while i <= 120 as int8 {
            arr[i] = i as integer
            i += 10 as int8
        }
    }
}

// This loop should not be proved anything.
function small_int_down(mutable arr: &[integer; 128]) {
    {
        let mutable i = 0 as int8
        while i >= (-120) as int8 {
            arr[127 + i] = i as integer
            i -= 10 as int8
        }
    }
}

// This loop should not be proved anything.
function small_uint_up(mutable arr: &[integer; 128]) {
    {
        let mutable i = 0 as uint8
        while i <= 250 as uint8 {
            arr[i] = i as integer
            i += 10 as uint8
        }
    }
}

// This loop should not be proved anything.
function small_uint_down(mutable arr: &[integer; 128]) {
    {
        let mutable i = 255 as uint8
        while i >= 0 as uint8 {
            arr[127 + i] = i as integer
            i -= 10 as uint8
        }
    }
}

//x:noinline
function use_string(a: string) {
}

//x:noinline
function use_slice(a: [integer]) {
}

function main() {
}
