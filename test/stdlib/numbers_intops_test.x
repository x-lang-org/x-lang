import errors
import intops
import numbers
import testing

function main() {
    testing.equal(numbers.fp_category(1.0), numbers.FP_CATEGORY_NORMAL)
    testing.equal(numbers.fp_category(0.0), numbers.FP_CATEGORY_ZERO)
    testing.equal(numbers.fp_category(1.0 / 0.0), numbers.FP_CATEGORY_INFINITE)
    let nz = numbers.nonzero_new(5)
    when nz is {
        Option.some(value: value) => { testing.equal(numbers.nonzero_get(value), 5) }
        Option.none => { testing.fail("nonzero some expected") }
    }
    testing.is_false(errors.is_some(numbers.nonzero_new(0)))
    testing.equal(intops.normalize(255, 8, true), -1)
    testing.equal(intops.normalize(256, 8, false), 0)
    testing.equal(intops.cast_signed(200, 8), -56)
    testing.equal(intops.cast_unsigned(200, 8), 200)
    let sum = intops.checked_add(200, 100, 8, false)
    when sum is {
        Option.some(value: value) => { testing.fail("overflow expected") }
        Option.none => {}
    }
    testing.equal(intops.wrapping_add(200, 100, 8, false), 44)
    testing.equal(intops.saturating_add(200, 100, 8, false), 255)
    testing.equal(intops.saturating_add(120, 20, 8, true), 127)
    let (ov, flag) = intops.overflowing_add(120, 20, 8, true)
    testing.is_true(flag)
    testing.equal(ov, -116)
    testing.equal(intops.wrapping_sub(5, 10, 8, false), 251)
    testing.equal(intops.wrapping_mul(200, 2, 8, false), 144)
    testing.equal(intops.div_euclid(-7, 3, 32, true), -3)
    testing.equal(intops.rem_euclid(-7, 3, 32, true), 2)
    testing.equal(intops.div_floor(-7, 3, 32, true), -3)
    testing.equal(intops.div_ceil(-7, 3, 32, true), -2)
    testing.equal(intops.isqrt(17, 32, false), 4)
    testing.equal(intops.highest_one(12), 8)
    testing.equal(intops.lowest_one(12), 4)
    let parsed = intops.from_str_radix("ff", 16, 8, false)
    when parsed is {
        Option.some(value: value) => { testing.equal(value, 255) }
        Option.none => { testing.fail("parse expected") }
    }
    testing.equal(intops.endian_swap(0x1234, 16, false), 0x3412)
    let (lo, hi) = intops.widening_mul(65535, 65535, 16, false)
    testing.is_true(lo > 0)
    let p = intops.checked_pow(2, 10, 32, false)
    when p is {
        Option.some(value: value) => { testing.equal(value, 1024) }
        Option.none => { testing.fail("pow expected") }
    }
}
