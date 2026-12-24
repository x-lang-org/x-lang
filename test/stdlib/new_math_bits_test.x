import bits
import complex
import limits
import math
import random
import testing

function expect_some_integer(value: Option<integer>, message: string) -> integer {
    when value is {
        Option.some(value: inner) => { return inner }
        Option.none => { testing.fail(message) }
    }
    return 0
}

function main() {
    // ---------------------------------------------------------------- limits
    testing.equal(limits.INTEGER_WIDTH, 64)
    testing.equal(limits.INTEGER_RADIX, 2)
    testing.equal(limits.CHARACTER_MIN, 0)
    testing.is_true(limits.CHARACTER_MAX > limits.CHARACTER_MIN)
    testing.equal(limits.INT64_MAX, limits.INTEGER_MAX)
    testing.equal(limits.INT64_MIN, limits.INTEGER_MIN)
    testing.equal(limits.FLOAT32_RADIX, 2)
    testing.equal(limits.LONG_FLOAT_RADIX, 2)
    testing.equal(limits.SIZE_WIDTH, 64)
    testing.equal(limits.PTRDIFF_WIDTH, 64)

    // -------------------------------------------------- math integer methods
    testing.equal(math.signum(-7), -1)
    testing.equal(math.signum(0), 0)
    testing.equal(math.signum(9), 1)
    testing.is_true(math.is_positive(1))
    testing.is_false(math.is_positive(0))
    testing.is_false(math.is_positive(-1))
    testing.is_true(math.is_negative(-1))
    testing.is_false(math.is_negative(0))
    testing.is_true(math.is_even(-4))
    testing.is_true(math.is_even(0))
    testing.is_false(math.is_even(3))
    testing.is_true(math.is_odd(-3))
    testing.is_false(math.is_odd(4))

    let abs_ok = math.checked_abs(-5)
    testing.equal(expect_some_integer(abs_ok, "checked_abs(-5)"), 5)
    testing.is_none(math.checked_abs(limits.INTEGER_MIN))
    testing.equal(math.wrapping_abs(limits.INTEGER_MIN), limits.INTEGER_MIN)
    testing.equal(math.wrapping_abs(-5), 5)
    testing.equal(math.saturating_abs(limits.INTEGER_MIN), limits.INTEGER_MAX)
    testing.equal(math.saturating_abs(-5), 5)

    let (abs_wrapped, abs_overflow) = math.overflowing_abs(limits.INTEGER_MIN)
    testing.equal(abs_wrapped, limits.INTEGER_MIN)
    testing.is_true(abs_overflow)
    let (abs_plain, abs_plain_overflow) = math.overflowing_abs(-5)
    testing.equal(abs_plain, 5)
    testing.is_false(abs_plain_overflow)

    let (sum_wrapped, sum_overflow) = math.overflowing_add(limits.INTEGER_MAX, 1)
    testing.equal(sum_wrapped, limits.INTEGER_MIN)
    testing.is_true(sum_overflow)
    let (sum_plain, sum_plain_overflow) = math.overflowing_add(2, 3)
    testing.equal(sum_plain, 5)
    testing.is_false(sum_plain_overflow)

    let (diff_wrapped, diff_overflow) = math.overflowing_sub(limits.INTEGER_MIN, 1)
    testing.equal(diff_wrapped, limits.INTEGER_MAX)
    testing.is_true(diff_overflow)
    let (prod_wrapped, prod_overflow) = math.overflowing_mul(limits.INTEGER_MAX, 2)
    testing.equal(prod_wrapped, -2)
    testing.is_true(prod_overflow)
    let (neg_wrapped, neg_overflow) = math.overflowing_negate(limits.INTEGER_MIN)
    testing.equal(neg_wrapped, limits.INTEGER_MIN)
    testing.is_true(neg_overflow)
    let (neg_plain, neg_plain_overflow) = math.overflowing_negate(5)
    testing.equal(neg_plain, -5)
    testing.is_false(neg_plain_overflow)

    let (div_wrapped, div_overflow) = math.overflowing_div(limits.INTEGER_MIN, -1)
    testing.equal(div_wrapped, limits.INTEGER_MIN)
    testing.is_true(div_overflow)
    let (div_plain, div_plain_overflow) = math.overflowing_div(7, 2)
    testing.equal(div_plain, 3)
    testing.is_false(div_plain_overflow)
    let (rem_wrapped, rem_overflow) = math.overflowing_rem(limits.INTEGER_MIN, -1)
    testing.equal(rem_wrapped, 0)
    testing.is_true(rem_overflow)
    let (rem_plain, rem_plain_overflow) = math.overflowing_rem(7, 3)
    testing.equal(rem_plain, 1)
    testing.is_false(rem_plain_overflow)

    let (pow_wrapped, pow_overflow) = math.overflowing_pow(2, 63)
    testing.equal(pow_wrapped, limits.INTEGER_MIN)
    testing.is_true(pow_overflow)
    let (pow_plain, pow_plain_overflow) = math.overflowing_pow(2, 10)
    testing.equal(pow_plain, 1024)
    testing.is_false(pow_plain_overflow)
    let (pow_zero, pow_zero_overflow) = math.overflowing_pow(3, 0)
    testing.equal(pow_zero, 1)
    testing.is_false(pow_zero_overflow)
    let (pow_neg, pow_neg_overflow) = math.overflowing_pow(-2, 3)
    testing.equal(pow_neg, -8)
    testing.is_false(pow_neg_overflow)
    let (pow_min, pow_min_overflow) = math.overflowing_pow(-2, 63)
    testing.equal(pow_min, limits.INTEGER_MIN)
    testing.is_false(pow_min_overflow)

    testing.equal(math.wrapping_div(limits.INTEGER_MIN, -1), limits.INTEGER_MIN)
    testing.equal(math.wrapping_div(7, 2), 3)
    testing.equal(math.wrapping_rem(limits.INTEGER_MIN, -1), 0)
    testing.equal(math.wrapping_pow(2, 64), 0)
    testing.equal(math.wrapping_pow(3, 3), 27)
    testing.equal(math.wrapping_shl(1, 63), limits.INTEGER_MIN)
    testing.equal(math.wrapping_shl(1, 64), 1)
    testing.equal(math.wrapping_shl(1, -1), limits.INTEGER_MIN)
    testing.equal(math.wrapping_shr(limits.INTEGER_MIN, 1), -4611686018427387904)
    testing.equal(math.wrapping_shr(8, 65), 4)

    testing.equal(expect_some_integer(math.checked_shl(1, 63), "checked_shl 63"), limits.INTEGER_MIN)
    testing.is_none(math.checked_shl(1, 64))
    testing.is_none(math.checked_shl(1, -1))
    testing.equal(expect_some_integer(math.checked_shr(limits.INTEGER_MIN, 1), "checked_shr"), -4611686018427387904)
    testing.is_none(math.checked_shr(1, 64))

    testing.equal(math.saturating_div(limits.INTEGER_MIN, -1), limits.INTEGER_MAX)
    testing.equal(math.saturating_div(7, 2), 3)
    testing.equal(math.saturating_pow(2, 100), limits.INTEGER_MAX)
    testing.equal(math.saturating_pow(-2, 101), limits.INTEGER_MIN)
    testing.equal(math.saturating_pow(-2, 63), limits.INTEGER_MIN)
    testing.equal(math.saturating_pow(0, 0), 1)
    testing.equal(math.saturating_pow(-1, 1000000000000), 1)
    testing.equal(math.saturating_pow(-1, 1000000000001), -1)

    testing.equal(math.gcd(48, 18), 6)
    testing.equal(math.gcd(-4, 6), 2)
    testing.equal(math.gcd(0, 0), 0)
    testing.equal(math.gcd(0, -5), 5)
    testing.equal(math.gcd(limits.INTEGER_MIN, 2), 2)
    testing.equal(math.gcd(limits.INTEGER_MIN, 1), 1)
    testing.equal(math.gcd(limits.INTEGER_MAX, limits.INTEGER_MAX), limits.INTEGER_MAX)
    testing.equal(math.lcm(21, 6), 42)
    testing.equal(math.lcm(-4, 6), 12)
    testing.equal(math.lcm(0, -5), 0)
    testing.equal(math.lcm(limits.INTEGER_MAX, 1), limits.INTEGER_MAX)
    testing.is_none(math.checked_lcm(limits.INTEGER_MAX, 2))
    testing.is_none(math.checked_lcm(limits.INTEGER_MIN, limits.INTEGER_MIN))

    testing.equal(math.euclid_div(-7, 3), -3)
    testing.equal(math.euclid_rem(-7, 3), 2)
    testing.equal(math.euclid_div(7, -3), -2)
    testing.equal(math.euclid_rem(7, -3), 1)
    testing.equal(math.euclid_div(-7, -3), 3)
    testing.equal(math.euclid_rem(-7, -3), 2)
    testing.equal(math.euclid_div(7, 3), 2)
    testing.equal(math.euclid_rem(7, 3), 1)
    testing.equal(math.euclid_div(limits.INTEGER_MIN, 3), -3074457345618258603)
    testing.equal(math.euclid_rem(limits.INTEGER_MIN, 3), 1)
    testing.equal(math.euclid_div(limits.INTEGER_MIN, -3), 3074457345618258603)
    testing.equal(math.euclid_rem(limits.INTEGER_MIN, -3), 1)
    testing.equal(math.euclid_div(7, limits.INTEGER_MIN), 0)
    testing.equal(math.euclid_rem(-7, limits.INTEGER_MIN), 9223372036854775801)

    testing.equal(math.factorial(0), 1)
    testing.equal(math.factorial(1), 1)
    testing.equal(math.factorial(5), 120)
    testing.equal(math.factorial(20), 2432902008176640000)
    testing.equal(expect_some_integer(math.checked_factorial(10), "checked_factorial"), 3628800)
    testing.is_none(math.checked_factorial(-1))
    testing.is_none(math.checked_factorial(21))

    testing.equal(math.add_mod(-1, 1, 7), 0)
    testing.equal(math.add_mod(limits.INTEGER_MAX, limits.INTEGER_MAX, limits.INTEGER_MAX), 0)
    testing.equal(math.add_mod(limits.INTEGER_MAX, -1, limits.INTEGER_MAX), limits.INTEGER_MAX - 1)
    testing.equal(math.mul_mod(-1, -1, 7), 1)
    testing.equal(math.mul_mod(2, 5, 7), 3)
    testing.equal(math.mul_mod(limits.INTEGER_MAX, limits.INTEGER_MAX, limits.INTEGER_MAX), 0)
    testing.equal(math.pow_mod(2, 10, 1000), 24)
    testing.equal(math.pow_mod(3, 0, 7), 1)
    testing.equal(math.pow_mod(5, 3, 1), 0)
    testing.equal(math.pow_mod(-2, 3, 5), 2)

    let primes = [2, 3, 5, 97, 101, 1000003, 1000000007, 2147483647, 2305843009213693951, 9223372036854775783]
    let mutable i = 0
    while i < primes.length() {
        testing.is_true(math.is_prime(primes[i]), "expected prime")
        i += 1
    }
    let composites = [0, 1, 4, 9, 15, 25, 49, 341, 561, 1105, 1729, 2047, 1373653, 25326001, 3215031751, 2152302898747, 3474749660383, 341550071728321, 3825123056546413051, 9223372036854775807]
    i = 0
    while i < composites.length() {
        testing.is_false(math.is_prime(composites[i]), "expected composite")
        i += 1
    }
    testing.equal(expect_some_integer(math.next_prime(0), "next_prime(0)"), 2)
    testing.equal(expect_some_integer(math.next_prime(2), "next_prime(2)"), 3)
    testing.equal(expect_some_integer(math.next_prime(3), "next_prime(3)"), 5)
    testing.equal(expect_some_integer(math.next_prime(97), "next_prime(97)"), 101)
    testing.equal(expect_some_integer(math.next_prime(1000000), "next_prime(1000000)"), 1000003)
    testing.is_none(math.next_prime(limits.INTEGER_MAX))

    // ---------------------------------------------------- math float helpers
    testing.is_true(math.is_sign_positive(0.0))
    testing.is_true(math.is_sign_positive(1.5))
    testing.is_false(math.is_sign_positive(-0.0))
    testing.is_true(math.is_sign_negative(-0.0))
    testing.is_true(math.is_sign_negative(-1.5))
    testing.is_false(math.is_sign_negative(0.0))

    testing.is_true(math.is_subnormal(limits.FLOAT_TRUE_MIN))
    testing.is_true(math.is_subnormal(1.0e-310))
    testing.is_false(math.is_subnormal(limits.FLOAT_MIN))
    testing.is_false(math.is_subnormal(0.0))
    testing.is_false(math.is_subnormal(1.0))
    testing.is_false(math.is_subnormal(math.inf(1)))
    testing.is_false(math.is_subnormal(math.nan()))

    testing.close_enough(math.mul_add(2.0, 3.0, 4.0), 10.0, 1.0e-12)
    testing.equal(math.round_ties_even(2.5), 2.0)
    testing.equal(math.round_ties_even(3.5), 4.0)
    testing.equal(math.round_ties_even(-2.5), -2.0)
    testing.is_true(math.total_cmp(-0.0, 0.0) < 0)
    testing.is_true(math.total_cmp(0.0, -0.0) > 0)
    testing.equal(math.total_cmp(1.0, 1.0), 0)
    testing.is_true(math.total_cmp(1.0, 2.0) < 0)
    testing.is_true(math.total_cmp(math.nan(), math.inf(1)) > 0)
    testing.close_enough(math.fract(2.75), 0.75, 1.0e-12)
    testing.close_enough(math.fract(-1.25), -0.25, 1.0e-12)
    testing.close_enough(math.fract(3.0), 0.0, 1.0e-12)
    testing.is_true(math.is_nan(math.fract(math.inf(1))))

    testing.close_enough(math.lerp(0.0, 10.0, 0.25), 2.5, 1.0e-12)
    testing.equal(math.lerp(2.0, 8.0, 0.0), 2.0)
    testing.equal(math.lerp(2.0, 8.0, 1.0), 8.0)
    testing.close_enough(math.smoothstep(0.0, 1.0, 0.5), 0.5, 1.0e-12)
    testing.close_enough(math.smoothstep(0.0, 1.0, 0.25), 0.15625, 1.0e-12)
    testing.equal(math.smoothstep(0.0, 1.0, -1.0), 0.0)
    testing.equal(math.smoothstep(0.0, 1.0, 2.0), 1.0)
    testing.equal(math.smoothstep(2.0, 2.0, 1.0), 0.0)
    testing.equal(math.smoothstep(2.0, 2.0, 3.0), 1.0)

    testing.close_enough(math.log_base(8.0, 2.0), 3.0, 1.0e-12)
    testing.close_enough(math.log_base(1000.0, 10.0), 3.0, 1.0e-12)
    testing.close_enough(math.log_base(1.0, 10.0), 0.0, 1.0e-12)
    testing.is_true(math.is_nan(math.log_base(8.0, 1.0)))
    testing.is_true(math.is_nan(math.log_base(8.0, -2.0)))
    testing.close_enough(math.pow10(0), 1.0, 1.0e-12)
    testing.close_enough(math.pow10(2), 100.0, 1.0e-12)
    testing.close_enough(math.pow10(-3), 0.001, 1.0e-15)
    testing.close_enough(math.pow10(3), 1000.0, 1.0e-12)

    testing.equal(math.to_bits(1.0), 4607182418800017408)
    testing.equal(math.to_bits(2.0), 4611686018427387904)
    testing.equal(math.to_bits(0.5), 4602678819172646912)
    testing.equal(math.to_bits(-1.0), -4616189618054758400)
    testing.equal(math.to_bits(0.0), 0)
    testing.equal(math.to_bits(-0.0), limits.INTEGER_MIN)
    testing.equal(math.to_bits(math.inf(1)), 9218868437227405312)
    testing.equal(math.to_bits(math.inf(-1)), limits.INTEGER_MIN + 9218868437227405312)
    testing.equal(math.to_bits(limits.FLOAT_MAX), 9218868437227405311)
    testing.equal(math.to_bits(limits.FLOAT_MIN), 4503599627370496)
    testing.equal(math.to_bits(limits.FLOAT_TRUE_MIN), 1)
    testing.is_true(math.is_nan(math.from_bits(9221120237041090560)))
    testing.equal(math.from_bits(1), limits.FLOAT_TRUE_MIN)
    testing.equal(math.from_bits(4503599627370496), limits.FLOAT_MIN)
    testing.equal(math.from_bits(9218868437227405311), limits.FLOAT_MAX)
    testing.is_true(math.is_infinite(math.from_bits(9218868437227405312)))
    testing.equal(math.from_bits(limits.INTEGER_MIN), -0.0)
    testing.is_true(math.is_sign_negative(math.from_bits(limits.INTEGER_MIN)))
    testing.equal(math.from_bits(0), 0.0)
    testing.is_true(math.is_sign_positive(math.from_bits(0)))

    let float_values = [1.0, -1.0, 0.0, -0.0, 0.5, 0.1, 1.0e-310, -1.0e-310, limits.FLOAT_TRUE_MIN, -limits.FLOAT_TRUE_MIN, limits.FLOAT_MIN, limits.FLOAT_MAX, -limits.FLOAT_MAX, 3.141592653589793, -123.456e-100]
    i = 0
    while i < float_values.length() {
        let value = float_values[i]
        testing.equal(math.from_bits(math.to_bits(value)), value)
        i += 1
    }

    // ------------------------------------------------------------- math bits
    testing.equal(bits.popcount(7), 3)
    testing.equal(bits.popcount_u8(255), 8)
    testing.equal(bits.popcount_u16(65535), 16)
    testing.equal(bits.popcount_u32(4294967295), 32)
    testing.equal(bits.popcount_u64(-1), 64)
    testing.equal(bits.popcount_u8(256), 0)
    testing.equal(bits.count_zeros_u8(255), 0)
    testing.equal(bits.count_zeros_u8(0), 8)
    testing.equal(bits.count_zeros_u8(1), 7)
    testing.equal(bits.count_zeros_u16(0), 16)
    testing.equal(bits.count_zeros_u32(0), 32)
    testing.equal(bits.count_zeros_u64(0), 64)
    testing.equal(bits.count_zeros_u64(-1), 0)

    testing.equal(bits.len8(0), 0)
    testing.equal(bits.len8(1), 1)
    testing.equal(bits.len8(255), 8)
    testing.equal(bits.len8(256), 0)
    testing.equal(bits.len16(65535), 16)
    testing.equal(bits.len32(4294967295), 32)
    testing.equal(bits.len64(1), 1)
    testing.equal(bits.len64(-1), 64)

    testing.equal(bits.mask(0), 0)
    testing.equal(bits.mask(1), 1)
    testing.equal(bits.mask(8), 255)
    testing.equal(bits.mask(32), 4294967295)
    testing.equal(bits.mask(63), limits.INTEGER_MAX)
    testing.equal(bits.mask(64), -1)
    testing.equal(bits.mask(100), -1)
    testing.equal(bits.mask(-1), 0)

    testing.is_true(bits.has_single_bit_width(8, 8))
    testing.is_false(bits.has_single_bit_width(0, 8))
    testing.is_false(bits.has_single_bit_width(256, 8))
    testing.is_false(bits.has_single_bit_width(3, 8))
    testing.is_true(bits.has_single_bit_width(1, 64))
    testing.is_true(bits.has_single_bit_width(limits.INTEGER_MIN, 64))
    testing.is_false(bits.has_single_bit_width(1, 0))
    testing.is_true(bits.has_single_bit_u8(128))
    testing.is_false(bits.has_single_bit_u8(129))
    testing.is_true(bits.has_single_bit_u16(32768))
    testing.is_true(bits.has_single_bit_u32(2147483648))
    testing.is_true(bits.has_single_bit_u64(limits.INTEGER_MIN))
    testing.is_true(bits.is_power_of_two_u8(128))
    testing.is_false(bits.is_power_of_two_u8(0))
    testing.is_true(bits.is_power_of_two_u16(1))
    testing.is_true(bits.is_power_of_two_u32(1073741824))
    testing.is_true(bits.is_power_of_two_u64(limits.INTEGER_MIN))

    testing.equal(bits.leading_ones_width(255, 8), 8)
    testing.equal(bits.leading_ones_width(0, 8), 0)
    testing.equal(bits.leading_ones_width(240, 8), 4)
    testing.equal(bits.leading_ones_width(15, 8), 0)
    testing.equal(bits.leading_ones_width(128, 8), 1)
    testing.equal(bits.trailing_ones_width(7, 8), 3)
    testing.equal(bits.trailing_ones_width(248, 8), 0)
    testing.equal(bits.trailing_ones_width(255, 8), 8)
    testing.equal(bits.trailing_ones_width(0, 8), 0)
    testing.equal(bits.leading_ones_u8(240), 4)
    testing.equal(bits.trailing_ones_u8(7), 3)
    testing.equal(bits.leading_ones_u16(65535), 16)
    testing.equal(bits.trailing_ones_u16(3), 2)
    testing.equal(bits.leading_ones_u32(4294967295), 32)
    testing.equal(bits.trailing_ones_u32(1), 1)
    testing.equal(bits.leading_ones_u64(-1), 64)
    testing.equal(bits.trailing_ones_u64(-1), 64)
    testing.equal(bits.leading_ones_u64(limits.INTEGER_MIN), 1)

    testing.equal(bits.reverse_bytes_u8(18), 18)
    testing.equal(bits.swap_bytes_u8(18), 18)
    testing.equal(bits.swap_bytes_u16(4660), 13330)
    testing.equal(bits.swap_bytes_u32(305419896), 2018915346)
    testing.equal(bits.swap_bytes_u64(72623859790382856), 578437695752307201)

    let (add8_value, add8_carry) = bits.add8(250, 10)
    testing.equal(add8_value, 4)
    testing.equal(add8_carry, 1)
    let (sub8_value, sub8_borrow) = bits.sub8(3, 5)
    testing.equal(sub8_value, 254)
    testing.equal(sub8_borrow, 1)
    let (add16_value, add16_carry) = bits.add16(65535, 1)
    testing.equal(add16_value, 0)
    testing.equal(add16_carry, 1)
    let (sub16_value, sub16_borrow) = bits.sub16(0, 1)
    testing.equal(sub16_value, 65535)
    testing.equal(sub16_borrow, 1)
    let (mul8_low, mul8_high) = bits.mul8(20, 20)
    testing.equal(mul8_low, 144)
    testing.equal(mul8_high, 1)
    let (mul16_low, mul16_high) = bits.mul16(300, 300)
    testing.equal(mul16_low, 24464)
    testing.equal(mul16_high, 1)

    // --------------------------------------------------------- complex extra
    let z = complex.new(3.0, 4.0)
    testing.close_enough(complex.norm_sqr(z), 25.0, 1.0e-12)
    testing.close_enough(complex.abs_squared(z), 25.0, 1.0e-12)
    testing.is_true(complex.is_zero(complex.new(0.0, 0.0)))
    testing.is_true(complex.is_zero(complex.new(-0.0, 0.0)))
    testing.is_false(complex.is_zero(z))
    testing.is_false(complex.is_zero(complex.nan()))
    testing.is_true(complex.is_finite(complex.new(1.0, -2.0)))
    testing.is_false(complex.is_finite(complex.new(math.inf(1), 0.0)))
    testing.is_false(complex.is_finite(complex.new(0.0, math.nan())))
    testing.is_true(complex.is_real(complex.new(2.5, 0.0)))
    testing.is_false(complex.is_real(complex.new(2.5, 1.0)))

    testing.is_true(complex.equals_close(complex.new(1.0, 2.0), complex.new(1.000001, 2.0), 1.0e-5))
    testing.is_false(complex.equals_close(complex.new(1.0, 2.0), complex.new(1.001, 2.0), 1.0e-5))
    testing.is_true(complex.equals_close(complex.new(1.0, 2.0), complex.new(1.0, 2.0), 0.0))
    testing.is_true(complex.equals_close(complex.inf(), complex.inf(), 0.0))

    let reciprocal = complex.reciprocal(complex.new(1.0, 2.0))
    testing.close_enough(complex.real(reciprocal), 0.2, 1.0e-12)
    testing.close_enough(complex.imaginary(reciprocal), -0.4, 1.0e-12)
    let product = complex.mul(complex.new(1.0, 2.0), reciprocal)
    testing.close_enough(complex.real(product), 1.0, 1.0e-12)
    testing.close_enough(complex.imaginary(product), 0.0, 1.0e-12)
    let multiplied_sum = complex.mul_add(complex.new(1.0, 1.0), complex.new(1.0, -1.0), complex.new(2.0, 3.0))
    testing.close_enough(complex.real(multiplied_sum), 4.0, 1.0e-12)
    testing.close_enough(complex.imaginary(multiplied_sum), 3.0, 1.0e-12)

    let shifted_real = complex.add_real(complex.new(1.0, 2.0), 3.0)
    testing.equal(complex.real(shifted_real), 4.0)
    testing.equal(complex.imaginary(shifted_real), 2.0)
    let shifted_other = complex.sub_real(complex.new(1.0, 2.0), 3.0)
    testing.equal(complex.real(shifted_other), -2.0)
    testing.equal(complex.imaginary(shifted_other), 2.0)

    let squared = complex.pow_real(complex.new(1.0, 1.0), 2.0)
    testing.close_enough(complex.real(squared), 0.0, 1.0e-12)
    testing.close_enough(complex.imaginary(squared), 2.0, 1.0e-12)
    let squared_alias = complex.powf(complex.new(1.0, 1.0), 2.0)
    testing.close_enough(complex.real(squared_alias), 0.0, 1.0e-12)
    testing.close_enough(complex.imaginary(squared_alias), 2.0, 1.0e-12)

    let base_three = complex.log_base(complex.new(8.0, 0.0), 2.0)
    testing.close_enough(complex.real(base_three), 3.0, 1.0e-12)
    testing.close_enough(complex.imaginary(base_three), 0.0, 1.0e-12)
    testing.is_true(complex.is_nan(complex.log_base(complex.new(8.0, 0.0), 1.0)))

    let cube_root = complex.nth_root(complex.new(-8.0, 0.0), 3)
    testing.close_enough(complex.real(cube_root), 1.0, 1.0e-12)
    testing.close_enough(complex.imaginary(cube_root), 1.7320508075688772, 1.0e-12)
    let root = complex.nth_root(complex.new(3.0, 4.0), 3)
    let cubed = complex.pow(root, complex.new(3.0, 0.0))
    testing.close_enough(complex.real(cubed), 3.0, 1.0e-9)
    testing.close_enough(complex.imaginary(cubed), 4.0, 1.0e-9)
    let identity_root = complex.nth_root(complex.new(3.0, 4.0), 1)
    testing.equal(complex.real(identity_root), 3.0)
    testing.equal(complex.imaginary(identity_root), 4.0)

    // ---------------------------------------------------------- random extra
    let mutable reseeded = random.from_seed(123)
    let first_draw = random.next_u32(reseeded)
    random.reseed(reseeded, 123)
    testing.equal(random.next_u32(reseeded), first_draw)
    let mutable zero_a = random.from_seed(0)
    let mutable zero_b = random.from_seed(999)
    random.reseed(zero_b, 0)
    testing.equal(random.next_u32(zero_a), random.next_u32(zero_b))

    let mutable wide_a = random.from_seed(42)
    let wide_value = random.next_u64(wide_a)
    let mutable wide_b = random.from_seed(42)
    let wide_high = random.next_u32(wide_b)
    let wide_low = random.next_u32(wide_b)
    testing.equal(wide_value, (wide_high << 32) | wide_low)
    let mutable low_a = random.from_seed(42)
    let low_value = random.next_u63(low_a)
    testing.is_true(low_value >= 0)
    testing.is_true(low_value <= limits.INTEGER_MAX)
    testing.equal(low_value, wide_value & limits.INTEGER_MAX)

    let mutable f64_a = random.from_seed(43)
    let f64_value = random.next_float64(f64_a)
    let mutable f64_b = random.from_seed(43)
    let f64_bits = random.next_u63(f64_b) >> 11
    testing.equal(f64_value, (f64_bits as float) / 9007199254740992.0)
    testing.is_true(f64_value >= 0.0 and f64_value < 1.0)
    let mutable f32_a = random.from_seed(44)
    let f32_value = random.next_float32(f32_a)
    let mutable f32_b = random.from_seed(44)
    let f32_bits = random.next_u32(f32_b) >> 8
    testing.equal(f32_value, (f32_bits as float) / 16777216.0)
    testing.is_true(f32_value >= 0.0 and f32_value < 1.0)

    let mutable below_wide = random.from_seed(45)
    i = 0
    while i < 20 {
        testing.equal(random.next_below_wide(below_wide, 1), 0)
        i += 1
    }
    i = 0
    while i < 100 {
        let value = random.next_below_wide(below_wide, 4294967297)
        testing.is_true(value >= 0 and value < 4294967297)
        let big = random.next_below_wide(below_wide, limits.INTEGER_MAX)
        testing.is_true(big >= 0 and big < limits.INTEGER_MAX)
        i += 1
    }

    let mutable bernoulli = random.from_seed(46)
    i = 0
    while i < 100 {
        testing.is_false(random.next_bernoulli(bernoulli, 0.0))
        testing.is_true(random.next_bernoulli(bernoulli, 1.0))
        i += 1
    }
    let mutable saw_true = false
    let mutable saw_false = false
    i = 0
    while i < 200 {
        if random.next_bernoulli(bernoulli, 0.5) then {
            saw_true = true
        } else {
            saw_false = true
        }
        i += 1
    }
    testing.is_true(saw_true and saw_false)

    let mutable gaussian_a = random.from_seed(47)
    let gaussian_value = random.next_gaussian(gaussian_a)
    let mutable gaussian_b = random.from_seed(47)
    let (gaussian_first, gaussian_second) = random.next_gaussian_pair(gaussian_b)
    testing.equal(gaussian_first, gaussian_value)
    testing.is_true(math.is_finite(gaussian_first) and math.is_finite(gaussian_second))
    testing.is_false(gaussian_first == gaussian_second)

    let mutable normal_a = random.from_seed(48)
    let normal_value = random.next_normal(normal_a, 5.0, 2.0)
    let mutable normal_b = random.from_seed(48)
    testing.close_enough(normal_value, 5.0 + 2.0 * random.next_gaussian(normal_b), 1.0e-12)
    testing.equal(random.next_normal(normal_a, 7.5, 0.0), 7.5)

    let mutable stats_rng = random.from_seed(2026)
    let sample_count = 4000
    let mutable gaussian_sum = 0.0
    let mutable gaussian_squares = 0.0
    i = 0
    while i < sample_count {
        let value = random.next_gaussian(stats_rng)
        testing.is_true(math.is_finite(value))
        gaussian_sum += value
        gaussian_squares += value * value
        i += 1
    }
    let gaussian_mean = gaussian_sum / (sample_count as float)
    let gaussian_variance = gaussian_squares / (sample_count as float) - gaussian_mean * gaussian_mean
    testing.is_true(math.abs(gaussian_mean) < 0.15)
    testing.is_true(gaussian_variance > 0.8 and gaussian_variance < 1.2)

    let mutable exp_rng = random.from_seed(2027)
    let exp_count = 5000
    let mutable exp_sum = 0.0
    i = 0
    while i < exp_count {
        let value = random.next_exponential(exp_rng, 2.0)
        testing.is_true(value >= 0.0 and math.is_finite(value))
        exp_sum += value
        i += 1
    }
    let exp_mean = exp_sum / (exp_count as float)
    testing.is_true(math.abs(exp_mean - 0.5) < 0.06)

    let mutable geo_rng = random.from_seed(2028)
    let geo_count = 5000
    let mutable geo_sum = 0
    i = 0
    while i < geo_count {
        let value = random.next_geometric(geo_rng, 0.5)
        testing.is_true(value >= 0)
        geo_sum += value
        i += 1
    }
    let geo_mean = (geo_sum as float) / (geo_count as float)
    testing.is_true(math.abs(geo_mean - 1.0) < 0.15)
    testing.equal(random.next_geometric(geo_rng, 1.0), 0)

    let mutable perm_rng = random.from_seed(49)
    let permutation = random.perm(perm_rng, 6)
    testing.equal(permutation.length(), 6)
    let mutable seen = [false, false, false, false, false, false]
    i = 0
    while i < permutation.length() {
        let value = permutation[i]
        testing.is_true(value >= 0 and value < 6)
        testing.is_false(seen[value])
        seen[value] = true
        i += 1
    }
    testing.equal(random.perm(perm_rng, 0).length(), 0)
    let mutable perm_a = random.from_seed(50)
    let mutable perm_b = random.from_seed(50)
    let permutation_a = random.perm(perm_a, 5)
    let permutation_b = random.perm(perm_b, 5)
    i = 0
    while i < 5 {
        testing.equal(permutation_a[i], permutation_b[i])
        i += 1
    }

    let candidate_items = [10, 20, 30, 40, 50]
    let mutable sample_rng = random.from_seed(51)
    let picked = random.sample(sample_rng, candidate_items, 3)
    testing.equal(picked.length(), 3)
    i = 0
    while i < picked.length() {
        let value = picked[i]
        testing.is_true(value == 10 or value == 20 or value == 30 or value == 40 or value == 50)
        let mutable j = i + 1
        while j < picked.length() {
            testing.not_equal(picked[j], value)
            j += 1
        }
        i += 1
    }
    testing.equal(random.sample(sample_rng, candidate_items, 0).length(), 0)
    testing.equal(random.sample(sample_rng, candidate_items, 5).length(), 5)
    let mutable sample_a = random.from_seed(52)
    let mutable sample_b = random.from_seed(52)
    let sample_first = random.sample(sample_a, candidate_items, 3)
    let sample_second = random.sample(sample_b, candidate_items, 3)
    i = 0
    while i < 3 {
        testing.equal(sample_first[i], sample_second[i])
        i += 1
    }

    let weighted_items = [10, 20]
    let fixed_weights = [1, 0]
    let mutable weighted_rng = random.from_seed(53)
    i = 0
    while i < 20 {
        let chosen = random.weighted_choose(weighted_rng, weighted_items, fixed_weights)
        testing.equal(expect_some_integer(chosen, "weighted_choose fixed"), 10)
        i += 1
    }
    testing.is_none(random.weighted_choose(weighted_rng, weighted_items, [0, 0]))
    let skewed_weights = [1, 3]
    let mutable second_count = 0
    i = 0
    while i < 2000 {
        let chosen = random.weighted_choose(weighted_rng, weighted_items, skewed_weights)
        when chosen is {
            Option.some(value: value) => {
                if value == 20 then {
                    second_count += 1
                }
            }
            Option.none => { testing.fail("weighted_choose returned none") }
        }
        i += 1
    }
    testing.is_true(second_count > 1350 and second_count < 1650)

    testing.equal(bits.first_leading_one_u8(0), 0)
    testing.equal(bits.first_leading_one_u8(1), 8)
    testing.equal(bits.first_leading_one_u8(128), 1)
    testing.equal(bits.first_leading_one_u8(3), 7)
    testing.equal(bits.first_leading_zero_u8(0), 1)
    testing.equal(bits.first_leading_zero_u8(255), 0)
    testing.equal(bits.first_leading_zero_u8(127), 1)
    testing.equal(bits.first_leading_zero_u8(128), 2)
    testing.equal(bits.first_trailing_one_u8(0), 0)
    testing.equal(bits.first_trailing_one_u8(1), 1)
    testing.equal(bits.first_trailing_one_u8(2), 2)
    testing.equal(bits.first_trailing_one_u8(128), 8)
    testing.equal(bits.first_trailing_zero_u8(0), 1)
    testing.equal(bits.first_trailing_zero_u8(255), 0)
    testing.equal(bits.first_trailing_zero_u8(1), 2)
    testing.equal(bits.first_trailing_zero_u8(254), 1)
    testing.equal(bits.first_leading_one_u16(1), 16)
    testing.equal(bits.first_leading_one_u16(32768), 1)
    testing.equal(bits.first_trailing_zero_u16(65535), 0)
    testing.equal(bits.first_leading_one_u32(1), 32)
    testing.equal(bits.first_trailing_one_u32(2147483648), 32)
    testing.equal(bits.first_trailing_zero_u32(4294967295), 0)
    testing.equal(bits.first_leading_one_u64(1), 64)
    testing.equal(bits.first_trailing_one_u64(1), 1)
    testing.equal(bits.first_leading_zero_u64(-1), 0)
    testing.equal(bits.first_trailing_zero_u64(-1), 0)
    testing.equal(bits.first_leading_one_u64(limits.INTEGER_MIN), 1)
    testing.equal(bits.first_trailing_zero_u64(limits.INTEGER_MIN), 1)

    print("new math/bits/complex/random/limits ok")
}
