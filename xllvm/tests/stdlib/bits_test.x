// math/bits acceptance tests.
//
// Every table is transcribed from Go's math/bits/bits_test.go: the
// LeadingZeros/Len/TrailingZeros/OnesCount relation checks, the
// TestRotateLeft loop (k over 0..127, forward and inverse), the Reverse,
// ReverseBytes, Add/Sub and MulDiv tables, quotient-overflow guards, and
// Rem64Overflow (including the 3968194946088682615 case).  Go's
// TestUintSize checks UintSize against unsafe.Sizeof; X fixes it at 64.
//
// Go prints errors only on failure; here every row prints its value so the
// .expected file is a transcription of the tables.  Exhaustive loops print
// one line with the number of checks that passed.

import std.math.bits
import std.strconv

const t_mask32: integer = 4294967295
const t_min_int: integer = (0 - 9223372036854775807) - 1

function t_lshr(u: integer, k: integer) -> integer {
    if k <= 0 {
        return u
    }
    if k >= 64 {
        return 0
    }
    return (u >> k) & ((1 << (64 - k)) - 1)
}

function t_mask(x: integer, n: integer) -> integer {
    if n >= 64 {
        return x
    }
    return x & ((1 << n) - 1)
}

function hex_nib(n: integer) -> string {
    let digits = "0123456789abcdef"
    let i = n & 15
    return digits.substring(i, i + 1)
}

function hex16(v: integer) -> string {
    let s = ""
    let i = 15
    while i >= 0 {
        s = s + hex_nib(v >> (i * 4))
        i = i - 1
    }
    return s
}

function hex8(v: integer) -> string {
    let s = ""
    let i = 7
    while i >= 0 {
        s = s + hex_nib(v >> (i * 4))
        i = i - 1
    }
    return s
}

function hex4(v: integer) -> string {
    let s = ""
    let i = 3
    while i >= 0 {
        s = s + hex_nib(v >> (i * 4))
        i = i - 1
    }
    return s
}

function dec(v: integer) -> string {
    return strconv.itoa(v)
}

function yn(b: boolean) -> string {
    return strconv.format_bool(b)
}

function lz_row(v: integer) -> string {
    return "LeadingZeros " + hex16(v) +
        " 8:" + dec(bits.leading_zeros_8(v)) +
        " 16:" + dec(bits.leading_zeros_16(v)) +
        " 32:" + dec(bits.leading_zeros_32(v)) +
        " 64:" + dec(bits.leading_zeros_64(v)) +
        " all:" + dec(bits.leading_zeros(v))
}

function len_row(v: integer) -> string {
    return "Len " + hex16(v) +
        " 8:" + dec(bits.len_8(v)) +
        " 16:" + dec(bits.len_16(v)) +
        " 32:" + dec(bits.len_32(v)) +
        " 64:" + dec(bits.len_64(v)) +
        " all:" + dec(bits.len(v))
}

function tz_row(v: integer) -> string {
    return "TrailingZeros " + hex16(v) +
        " 8:" + dec(bits.trailing_zeros_8(v)) +
        " 16:" + dec(bits.trailing_zeros_16(v)) +
        " 32:" + dec(bits.trailing_zeros_32(v)) +
        " 64:" + dec(bits.trailing_zeros_64(v)) +
        " all:" + dec(bits.trailing_zeros(v))
}

function oc_row(v: integer) -> string {
    return "OnesCount " + hex16(v) +
        " 8:" + dec(bits.ones_count_8(v)) +
        " 16:" + dec(bits.ones_count_16(v)) +
        " 32:" + dec(bits.ones_count_32(v)) +
        " 64:" + dec(bits.ones_count_64(v)) +
        " all:" + dec(bits.ones_count(v))
}

// TestRotateLeft: for every k in 0..127, check the definition
// x<<(k&m) | x>>(n-k&m) and that rotating back by -k returns x.
function rotate_checks(n: integer, m: integer) -> integer {
    let x = t_mask(bits.de_bruijn64, n)
    let pass = 0
    let k = 0
    while k < 128 {
        let s = k & m
        let want = t_mask((x << s) | t_lshr(x, n - s), n)
        let got = 0
        if n == 8 {
            got = bits.rotate_left_8(x, k)
        } else if n == 16 {
            got = bits.rotate_left_16(x, k)
        } else if n == 32 {
            got = bits.rotate_left_32(x, k)
        } else {
            got = bits.rotate_left_64(x, k)
        }
        if got == want {
            pass = pass + 1
        }
        let back = 0
        if n == 8 {
            back = bits.rotate_left_8(want, 0 - k)
        } else if n == 16 {
            back = bits.rotate_left_16(want, 0 - k)
        } else if n == 32 {
            back = bits.rotate_left_32(want, 0 - k)
        } else {
            back = bits.rotate_left_64(want, 0 - k)
        }
        if back == x {
            pass = pass + 1
        }
        k = k + 1
    }
    return pass
}

function add_row(x: integer, y: integer, c: integer) -> string {
    let r = bits.add(x, y, c)
    return "Add " + hex16(x) + " " + hex16(y) + " " + dec(c) + " -> " + hex16(r.b) + " " + dec(r.a)
}

function sub_row(z: integer, x: integer, c: integer) -> string {
    let r = bits.sub(z, x, c)
    return "Sub " + hex16(z) + " " + hex16(x) + " " + dec(c) + " -> " + hex16(r.b) + " " + dec(r.a)
}

function add32_row(x: integer, y: integer, c: integer) -> string {
    let r = bits.add_32(x, y, c)
    return "Add32 " + hex8(x) + " " + hex8(y) + " " + dec(c) + " -> " + hex8(r.b) + " " + dec(r.a)
}

function sub32_row(z: integer, x: integer, c: integer) -> string {
    let r = bits.sub_32(z, x, c)
    return "Sub32 " + hex8(z) + " " + hex8(x) + " " + dec(c) + " -> " + hex8(r.b) + " " + dec(r.a)
}

function mul_row(x: integer, y: integer) -> string {
    let r = bits.mul(x, y)
    return "Mul64 " + hex16(x) + " " + hex16(y) + " -> " + hex16(r.a) + " " + hex16(r.b)
}

function mul32_row(x: integer, y: integer) -> string {
    let r = bits.mul_32(x, y)
    return "Mul32 " + hex8(x) + " " + hex8(y) + " -> " + hex8(r.a) + " " + hex8(r.b)
}

function div_row(hi: integer, lo: integer, y: integer) -> string {
    let r = bits.div(hi, lo, y)
    return "Div64 " + hex16(hi) + " " + hex16(lo) + " " + hex16(y) + " -> " + hex16(r.quo) + " " + hex16(r.rem) + " " + yn(r.ok)
}

function div32_row(hi: integer, lo: integer, y: integer) -> string {
    let r = bits.div_32(hi, lo, y)
    return "Div32 " + hex8(hi) + " " + hex8(lo) + " " + hex8(y) + " -> " + hex8(r.quo) + " " + hex8(r.rem) + " " + yn(r.ok)
}

function rem64_row(hi: integer, lo: integer, y: integer) -> string {
    return "Rem64 " + hex16(hi) + " " + hex16(lo) + " " + hex16(y) + " -> " + hex16(bits.rem(hi, lo, y))
}

function main() -> integer {
    // ---- UintSize / DeBruijn (TestUintSize, export_test.go) ---------------
    println("UintSize " + dec(bits.UintSize))
    println("DeBruijn32 " + hex8(bits.de_bruijn32))
    println("DeBruijn64 " + hex16(bits.de_bruijn64))

    // ---- LeadingZeros / Len (TestLeadingZeros, TestLen) ------------------
    let vals: [integer] = [0, 1, 0xFF, 0x100, 0xFFFF, 0x10000, 0xFFFFFFFF, 0x100000000, 0x8000000000000000, -1]
    let i = 0
    while i < vals.length() {
        println(lz_row(vals[i]))
        println(len_row(vals[i]))
        i = i + 1
    }

    // Narrow conversions may leave unrelated high bits set: for k >= 8 a
    // byte sees zero, and so on (TestLeadingZeros, TestLen second loops).
    let k = 8
    while k < 64 {
        let x = 1 << k
        let lz8 = bits.leading_zeros_8(x)
        let lz16 = bits.leading_zeros_16(x)
        let lz32 = bits.leading_zeros_32(x)
        let len8 = bits.len_8(x)
        let len16 = bits.len_16(x)
        let len32 = bits.len_32(x)
        println("Narrow k=" + dec(k) + " lz8:" + dec(lz8) + " lz16:" + dec(lz16) + " lz32:" + dec(lz32) +
            " len8:" + dec(len8) + " len16:" + dec(len16) + " len32:" + dec(len32))
        k = k + 1
    }

    // ---- TrailingZeros (TestTrailingZeros) -------------------------------
    let tz: [integer] = [0, 1, 2, 3, 4, 0x100, 0x80000000, 0x8000000000000000, -1]
    i = 0
    while i < tz.length() {
        println(tz_row(tz[i]))
        i = i + 1
    }
    let tzpass = 0
    i = 0
    while i < 64 {
        if bits.trailing_zeros_64(1 << i) == i {
            tzpass = tzpass + 1
        }
        if bits.trailing_zeros(1 << i) == i {
            tzpass = tzpass + 1
        }
        i = i + 1
    }
    println("TrailingZeros powers of two passes " + dec(tzpass))

    // ---- OnesCount (TestOnesCount) ---------------------------------------
    let oc: [integer] = [0, 1, 0xFF, 0xFFFF, 0xFFFFFFFF, -1, 0x0123456789abcdef, 0x8000000000000001]
    i = 0
    while i < oc.length() {
        println(oc_row(oc[i]))
        i = i + 1
    }

    // ---- RotateLeft (TestRotateLeft) -------------------------------------
    println("RotateLeft8 passes " + dec(rotate_checks(8, 7)))
    println("RotateLeft16 passes " + dec(rotate_checks(16, 15)))
    println("RotateLeft32 passes " + dec(rotate_checks(32, 31)))
    println("RotateLeft64 passes " + dec(rotate_checks(64, 63)))
    let ra = 0
    k = 0
    while k < 128 {
        if bits.rotate_left(bits.de_bruijn64, k) == bits.rotate_left_64(bits.de_bruijn64, k) {
            ra = ra + 1
        }
        k = k + 1
    }
    println("RotateLeft generic agrees with 64 passes " + dec(ra))

    // ---- Reverse (TestReverse) -------------------------------------------
    // each single bit: Reverse64(1<<i) == 1<<(63-i)
    let rpass = 0
    i = 0
    while i < 64 {
        if bits.reverse_64(1 << i) == (1 << (63 - i)) {
            rpass = rpass + 1
        }
        if bits.reverse_64(bits.reverse_64(1 << i)) == (1 << i) {
            rpass = rpass + 1
        }
        i = i + 1
    }
    println("Reverse bits passes " + dec(rpass))
    // TestReverse pattern table
    let rx: [integer] = [0, 0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, 0x9, 0xA, 0xB, 0xC, 0xD, 0xE, 0xF, 0x5686487, 0x0123456789abcdef]
    let rr: [integer] = [0, 0x8 << 60, 0x4 << 60, 0xC << 60, 0x2 << 60, 0xA << 60, 0x6 << 60, 0xE << 60, 0x1 << 60, 0x9 << 60, 0x5 << 60, 0xD << 60, 0x3 << 60, 0xB << 60, 0x7 << 60, 0xF << 60, 0xE12616A000000000, 0xF7B3D591E6A2C480]
    i = 0
    while i < rx.length() {
        println("Reverse " + hex16(rx[i]) + " -> " + hex16(bits.reverse_64(rx[i])) +
            " 8:" + hex4(bits.reverse_8(rx[i])) +
            " 16:" + hex4(bits.reverse_16(rx[i])) +
            " 32:" + hex8(bits.reverse_32(rx[i])))
        i = i + 1
    }
    // Reverse(pattern) is an involution, as TestReverse checks both ways.
    i = 0
    let rinv = 0
    while i < rr.length() {
        if bits.reverse_64(rr[i]) == rx[i] {
            rinv = rinv + 1
        }
        i = i + 1
    }
    println("Reverse inverse passes " + dec(rinv))

    // ---- ReverseBytes (TestReverseBytes) ---------------------------------
    let bx: [integer] = [0, 0x01, 0x0123, 0x012345, 0x01234567, 0x0123456789, 0x0123456789AB, 0x0123456789ABCD, 0x0123456789ABCDEF]
    let br: [integer] = [0, 0x01 << 56, 0x2301 << 48, 0x452301 << 40, 0x67452301 << 32, 0x8967452301 << 24, 0xAB8967452301 << 16, 0xCDAB8967452301 << 8, 0xEFCDAB8967452301]
    i = 0
    while i < bx.length() {
        println("ReverseBytes " + hex16(bx[i]) +
            " 16:" + hex4(bits.reverse_bytes_16(bx[i])) +
            " 32:" + hex8(bits.reverse_bytes_32(bx[i])) +
            " 64:" + hex16(bits.reverse_bytes_64(bx[i])))
        i = i + 1
    }
    let binv = 0
    i = 0
    while i < br.length() {
        if bits.reverse_bytes_64(br[i]) == bx[i] {
            binv = binv + 1
        }
        i = i + 1
    }
    println("ReverseBytes inverse passes " + dec(binv))

    // ---- Add / Sub (TestAddSubUint, 32 and 64) ---------------------------
    let addx: [integer] = [0, 0, 0, 0, 12345, 12345, -1, -1, -1, -1, -1]
    let addy: [integer] = [0, 1, 0, 1, 67890, 67890, 1, 0, 1, -1, -1]
    let addc: [integer] = [0, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1]
    let addz: [integer] = [0, 1, 1, 2, 80235, 80236, 0, 0, 1, 0 - 2, -1]
    i = 0
    while i < addx.length() {
        println(add_row(addx[i], addy[i], addc[i]))
        println(add_row(addy[i], addx[i], addc[i]))
        // Sub(addz, addx, addc) == (addy, cout)
        println(sub_row(addz[i], addx[i], addc[i]))
        println(sub_row(addz[i], addy[i], addc[i]))
        i = i + 1
    }
    // TestAddSubUint64 uses the same table with _M64; same values here since
    // X's uint is 64 bits.
    let m32 = t_mask32
    let x32: [integer] = [0, 0, 0, 0, 12345, 12345, m32, m32, m32, m32, m32]
    let y32: [integer] = [0, 1, 0, 1, 67890, 67890, 1, 0, 1, m32, m32]
    let c32: [integer] = [0, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1]
    let z32: [integer] = [0, 1, 1, 2, 80235, 80236, 0, 0, 1, m32 - 1, m32]
    i = 0
    while i < x32.length() {
        println(add32_row(x32[i], y32[i], c32[i]))
        println(add32_row(y32[i], x32[i], c32[i]))
        println(sub32_row(z32[i], x32[i], c32[i]))
        println(sub32_row(z32[i], y32[i], c32[i]))
        i = i + 1
    }

    // ---- Mul / Div (TestMulDiv, TestMulDiv32, TestMulDiv64) --------------
    println(mul_row(1 << 63, 2))
    println(mul_row(2, 1 << 63))
    println(mul_row(-1, -1))
    println(div_row(1, 1, 2))
    println(div_row(1, 1, 2))
    println(div_row(-1 - 1, 1 + 42, -1))
    println(div_row(-1 - 1, 1 + 42, -1))
    println(mul_row(0x3626229738A3B9, 0x0D8988A9F1CC4A61))
    println(div_row(0x2DD0712657FE8, 0x9DD6A3364C358319 + 13, 0x0D8988A9F1CC4A61))
    println(div_row(0x2DD0712657FE8, 0x9DD6A3364C358319 + 13, 0x3626229738A3B9))

    println(mul32_row(1 << 31, 2))
    println(mul32_row(2, 1 << 31))
    println(div32_row(1, 1, 2))
    println(mul32_row(0xC47DFA8C, 50911))
    println(div32_row(0x98A4, 0x998587F4 + 13, 50911))
    println(div32_row(0x98A4, 0x998587F4 + 13, 0xC47DFA8C))
    println(mul32_row(m32, m32))
    println(div32_row(m32 - 1, 1 + 42, m32))
    println(div32_row(m32 - 1, 1 + 42, m32))

    // ---- Div/Rem panic guards (TestDiv*Panic*, TestRem*Overflow) ---------
    // TestDivPanicOverflow / TestDiv64PanicOverflow: Div(1, 0, 1)
    // TestDivPanicZero / TestDiv64PanicZero: Div(1, 1, 0)
    println("Div64 overflow ok " + yn(bits.div(1, 0, 1).ok))
    println("Div64 zero ok " + yn(bits.div(1, 1, 0).ok))
    println("Div64 y>hi ok " + yn(bits.div(0, 7, 5).ok))
    // TestDiv32PanicOverflow / TestDiv32PanicZero
    println("Div32 overflow ok " + yn(bits.div_32(1, 0, 1).ok))
    println("Div32 zero ok " + yn(bits.div_32(1, 1, 0).ok))
    println("Div32 y>hi ok " + yn(bits.div_32(0, 7, 5).ok))

    // TestRem32 sanity: rem_32(hi, lo, y) == rem_64(0, hi<<32|lo, y)
    let r32pass = 0
    let rh = 510510
    let rl = 9699690
    let ry = 7
    let it = 0
    while it < 1000 {
        let z = (rh << 32) | rl
        if bits.rem_32(rh, rl, ry) == bits.rem_64(0, z, ry) {
            r32pass = r32pass + 1
        }
        ry = ry + 13
        it = it + 1
    }
    println("Rem32 overflow agrees with Rem64 passes " + dec(r32pass))

    // TestRem64 sanity: for hi < y, rem == Div64's rem
    let r64pass = 0
    let shi = 510510
    let slo = 9699690
    let sy = 510511
    it = 0
    while it < 1000 {
        let qr = bits.div(shi, slo, sy)
        if bits.rem(shi, slo, sy) == qr.rem {
            r64pass = r64pass + 1
        }
        sy = sy + 13
        it = it + 1
    }
    println("Rem64 agrees with Div64 passes " + dec(r64pass))

    // TestRem64Overflow
    println(rem64_row(42, 1119, 42))
    println(rem64_row(42, 1119, 38))
    println(rem64_row(42, 1119, 26))
    println(rem64_row(469, 0, 467))
    println(rem64_row(469, 0, 113))
    println(rem64_row(111111, 111111, 1171))
    println(rem64_row(3968194946088682615, 3192705705065114702, 1000037))

    // ---- Len relation on all 256 byte values (tab-driven in Go) ----------
    // LenN(x) + LeadingZerosN(x) == N for every N and every byte value.
    let lrel = 0
    let b = 0
    while b < 256 {
        if bits.len_8(b) + bits.leading_zeros_8(b) == 8 {
            lrel = lrel + 1
        }
        if bits.len_16(b) + bits.leading_zeros_16(b) == 16 {
            lrel = lrel + 1
        }
        if bits.len_32(b) + bits.leading_zeros_32(b) == 32 {
            lrel = lrel + 1
        }
        if bits.len_64(b) + bits.leading_zeros_64(b) == 64 {
            lrel = lrel + 1
        }
        b = b + 1
    }
    println("Len+LeadingZeros byte passes " + dec(lrel))

    let _min = t_min_int
    return 0
}
