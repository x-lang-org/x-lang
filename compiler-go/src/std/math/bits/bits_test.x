module std.math.bits_test

import std.math.bits
import testing

export function test_bits_ops(t: &testing::T) {
    if bits::leading_zeros32(1) != 31 or bits::trailing_zeros32(8) != 3 {
        t.Errorf("zeros32 failed")
    }
    if bits::ones_count64(0xff0f) != 12 {
        t.Errorf("ones_count64 failed")
    }
    if bits::rotate_left32(0x12345678, 8) != 0x34567812 {
        t.Errorf("rotate_left32 failed")
    }
    if bits::reverse_bytes32(0x11223344) != 0x44332211 {
        t.Errorf("reverse_bytes32 failed")
    }
    let (sum, carry) = bits::add64(0xffffffffffffffff, 2, 0)
    if sum != 1 or carry != 1 {
        t.Errorf("add64 = (%d, %d), want (1, 1)", sum, carry)
    }
    let (hi, lo) = bits::mul64(0x100000000, 0x100000000)
    if hi != 1 or lo != 0 {
        t.Errorf("mul64 = (%d, %d), want (1, 0)", hi, lo)
    }
    let (q, rem) = bits::div64(0, 100, 7)
    if q != 14 or rem != 2 {
        t.Errorf("div64 = (%d, %d), want (14, 2)", q, rem)
    }
}
