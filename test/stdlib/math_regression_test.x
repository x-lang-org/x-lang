import bigfloat
import bigint
import bigintx
import bigrat
import bigx
import bytes
import crand
import errors
import ring
import testing

function expect_big(value: Result<BigInt, Error>, expected: string, label: string) {
    when value is {
        Result.ok(value: v) => { testing.equal(bigint.to_string(v), expected, label) }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function expect_big_error(value: Result<BigInt, Error>, label: string) {
    when value is {
        Result.ok(value: _) => { testing.fail(label + ": accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, label) }
    }
}

function main() {
    // crand.prime for bit lengths where the two top bits straddle bytes.
    let prime_bits = [9, 16, 17]
    let mutable pi = 0
    while pi < prime_bits.length() {
        let bits = prime_bits[pi]
        when crand.prime(bits) is {
            Result.ok(value: p) => {
                testing.equal(bigint.bit_length(p), bits, "prime bit length")
                testing.is_true(bigint.is_odd(p), "prime odd")
                testing.equal(bigint.bit(p, bits - 1), 1, "prime top bit")
                testing.equal(bigint.bit(p, bits - 2), 1, "prime second top bit")
            }
            Result.error(problem: e) => { testing.fail("prime: " + e.message) }
        }
        pi += 1
    }

    // bigintx: two's-complement bitwise semantics for negative values.
    let n7 = bigint.from_integer(-7)
    let n3 = bigint.from_integer(-3)
    let p3 = bigint.from_integer(3)
    expect_big(Result.ok(value: bigintx.and(n7, p3)), "1", "and neg")
    expect_big(Result.ok(value: bigintx.or(n7, p3)), "-5", "or neg")
    expect_big(Result.ok(value: bigintx.xor(n7, p3)), "-6", "xor neg")
    expect_big(Result.ok(value: bigintx.and_not(n7, p3)), "-8", "and_not neg")
    expect_big(Result.ok(value: bigintx.and(n7, n3)), "-7", "and both neg")
    expect_big(Result.ok(value: bigintx.or(n7, n3)), "-3", "or both neg")
    expect_big(Result.ok(value: bigintx.xor(n7, n3)), "4", "xor both neg")
    expect_big(Result.ok(value: bigintx.not(bigint.from_integer(5))), "-6", "not pos")
    expect_big(Result.ok(value: bigintx.not(bigint.from_integer(-6))), "5", "not neg")
    expect_big(Result.ok(value: bigintx.not(bigint.from_integer(0))), "-1", "not zero")
    expect_big(Result.ok(value: bigintx.and(p3, n7)), "1", "and neg rhs")
    expect_big(Result.ok(value: bigintx.or(p3, n7)), "-5", "or neg rhs")
    expect_big(Result.ok(value: bigintx.xor(p3, n7)), "-6", "xor neg rhs")

    // bigintx: negative bit_value is non-zero and sets the bit.
    expect_big(Result.ok(value: bigintx.set_bit(bigint.from_integer(0), 1, -1)), "2", "set_bit neg value")
    expect_big(Result.ok(value: bigintx.set_bit(bigint.from_integer(8), 2, -1)), "12", "set_bit neg value 2")
    expect_big(Result.ok(value: bigintx.set_bit(bigint.from_integer(7), 1, 0)), "5", "set_bit clear")

    // bigintx: one-byte and malformed gob encodings.
    let one_zero = bytes.new()
    bytes.append(one_zero, 0)
    expect_big(bigintx.gob_decode(one_zero), "0", "gob one byte zero")
    let one_neg = bytes.new()
    bytes.append(one_neg, 1)
    expect_big_error(bigintx.gob_decode(one_neg), "gob one byte negative zero")
    let bad_sign = bytes.new()
    bytes.append(bad_sign, 2)
    bytes.append(bad_sign, 1)
    expect_big_error(bigintx.gob_decode(bad_sign), "gob bad sign")
    let zero_mag_neg = bytes.new()
    bytes.append(zero_mag_neg, 1)
    bytes.append(zero_mag_neg, 0)
    expect_big_error(bigintx.gob_decode(zero_mag_neg), "gob negative zero magnitude")

    // bigrat exponent parser rejects missing or non-digit exponents.
    let bad_exponents = ["1e", "1e+", "1e-", "1e2x", "1e2.5"]
    let mutable ei = 0
    while ei < bad_exponents.length() {
        testing.is_true(errors.is_kind(bigrat.set_string(bad_exponents[ei]), ErrorKind.invalid_input), "bad exponent")
        ei += 1
    }
    when bigrat.set_string("1e+2") is {
        Result.ok(value: r) => { testing.equal(bigrat.rat_string(r), "100") }
        Result.error(problem: e) => { testing.fail("1e+2: " + e.message) }
    }
    when bigrat.set_string("1e-2") is {
        Result.ok(value: r) => { testing.equal(bigrat.rat_string(r), "1/100") }
        Result.error(problem: e) => { testing.fail("1e-2: " + e.message) }
    }

    // ring: every node carries the ring length after construction.
    let r = ring.new(3)
    testing.equal(ring.len(ring.next(r)), 3, "ring next length")
    testing.equal(ring.len(ring.next(ring.next(r))), 3, "ring next next length")
    testing.equal(ring.len(ring.prev(r)), 3, "ring prev length")
    ring.set_value(r, 1)
    ring.set_value(ring.next(r), 2)
    ring.set_value(ring.next(ring.next(r)), 4)
    testing.equal(ring.move(ring.next(r), 1).value, 4, "ring move from non-root")

    // bigx: empty gob error, underscore validation in all bases, base 36 letters.
    when bigx.gob_decode(bytes.new()) is {
        Result.ok(value: _) => { testing.fail("bigx empty gob accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0) }
    }
    expect_big(bigx.scan("1_000", 10), "1000", "scan underscore base 10")
    expect_big(bigx.scan("0x1_0", 0), "16", "scan underscore prefixed hex")
    expect_big(bigx.scan("1_010", 2), "10", "scan underscore base 2")
    expect_big(bigx.scan("FF", 16), "255", "scan upper hex")
    expect_big(bigx.scan("ff", 16), "255", "scan lower hex")
    expect_big(bigx.scan("Z", 36), "35", "scan base36 upper")
    expect_big(bigx.scan("z", 36), "35", "scan base36 lower")
    expect_big_error(bigx.scan("G", 16), "scan invalid hex G")
    expect_big_error(bigx.scan("Z", 10), "scan invalid decimal Z")
    expect_big_error(bigx.scan("_10", 10), "scan leading underscore")
    expect_big_error(bigx.scan("10_", 10), "scan trailing underscore")
    expect_big_error(bigx.scan("1__0", 10), "scan double underscore")
    expect_big_error(bigx.scan("_10", 0), "scan leading underscore base0")
    expect_big_error(bigx.scan("10_", 0), "scan trailing underscore base0")

    // bigfloat: signed-zero multiply and quotient.
    let f = bigfloat.new(53)
    let pz = bigfloat.set_int64(f, 0)
    let nz = bigfloat.neg(pz)
    let three = bigfloat.set_int64(f, 3)
    let neg_three = bigfloat.set_int64(f, -3)
    let nz3 = bigfloat.mul(nz, three)
    testing.equal(bigfloat.string(nz3), "-0", "mul -0 * 3")
    testing.is_true(bigfloat.signbit(nz3), "signbit -0 * 3")
    let nzn3 = bigfloat.mul(nz, neg_three)
    testing.equal(bigfloat.string(nzn3), "0", "mul -0 * -3")
    testing.is_false(bigfloat.signbit(nzn3), "signbit -0 * -3")
    let pzn3 = bigfloat.mul(pz, neg_three)
    testing.equal(bigfloat.string(pzn3), "-0", "mul 0 * -3")
    testing.is_true(bigfloat.signbit(pzn3), "signbit 0 * -3")
    let qnz = bigfloat.quo(nz, three)
    testing.equal(bigfloat.string(qnz), "-0", "quo -0 / 3")
    testing.is_true(bigfloat.signbit(qnz), "signbit -0 / 3")
    let qpzn3 = bigfloat.quo(pz, neg_three)
    testing.equal(bigfloat.string(qpzn3), "-0", "quo 0 / -3")
    testing.is_true(bigfloat.signbit(qpzn3), "signbit 0 / -3")
    let qnzn3 = bigfloat.quo(nz, neg_three)
    testing.equal(bigfloat.string(qnzn3), "0", "quo -0 / -3")
    testing.is_false(bigfloat.signbit(qnzn3), "signbit -0 / -3")

    // bigfloat: MantExp and SetMantExp.
    let (m3, e3) = bigfloat.mant_exp(three)
    testing.equal(e3, 2, "mant_exp exp 3")
    testing.equal(bigfloat.string(m3), "3/4", "mant_exp mant 3")
    testing.equal(bigfloat.string(bigfloat.set_mant_exp(m3, e3)), "3", "set_mant_exp 3")
    let (mn3, en3) = bigfloat.mant_exp(neg_three)
    testing.equal(en3, 2, "mant_exp exp -3")
    testing.equal(bigfloat.string(mn3), "-3/4", "mant_exp mant -3")
    testing.equal(bigfloat.string(bigfloat.set_mant_exp(mn3, en3)), "-3", "set_mant_exp -3")
    let (m1, e1) = bigfloat.mant_exp(bigfloat.set_int64(f, 1))
    testing.equal(e1, 1, "mant_exp exp 1")
    testing.equal(bigfloat.string(m1), "1/2", "mant_exp mant 1")
    let (m0, e0) = bigfloat.mant_exp(pz)
    testing.equal(e0, 0, "mant_exp exp 0")
    testing.equal(bigfloat.string(m0), "0", "mant_exp mant 0")

    // bigfloat: Sqrt rounding modes and exactness/accuracy.
    let f2 = bigfloat.new(2)
    let two2 = bigfloat.set_int64(f2, 2)
    let sq = bigfloat.sqrt(two2)
    testing.equal(bigfloat.string(sq), "3/2", "sqrt2 nearest even")
    testing.equal(bigfloat.acc(sq), 1, "sqrt2 acc above")
    let sq_zero = bigfloat.sqrt(bigfloat.set_mode(two2, 2))
    testing.equal(bigfloat.string(sq_zero), "5/4", "sqrt2 to zero")
    testing.equal(bigfloat.acc(sq_zero), -1, "sqrt2 to zero acc")
    let sq_pos = bigfloat.sqrt(bigfloat.set_mode(two2, 3))
    testing.equal(bigfloat.string(sq_pos), "3/2", "sqrt2 positive inf")
    let sq_neg = bigfloat.sqrt(bigfloat.set_mode(two2, 4))
    testing.equal(bigfloat.string(sq_neg), "5/4", "sqrt2 negative inf")
    let sq_away = bigfloat.sqrt(bigfloat.set_mode(two2, 1))
    testing.equal(bigfloat.string(sq_away), "3/2", "sqrt2 nearest away")
    let sq4 = bigfloat.sqrt(bigfloat.set_int64(f2, 4))
    testing.equal(bigfloat.string(sq4), "2", "sqrt4 exact")
    testing.equal(bigfloat.acc(sq4), 0, "sqrt4 acc exact")
    let (tie_in, tie_ok) = bigfloat.set_string(bigfloat.new(1), "1.5625")
    testing.is_true(tie_ok, "parse 1.5625")
    let tie_even = bigfloat.sqrt(tie_in)
    testing.equal(bigfloat.string(tie_even), "1", "sqrt tie nearest even")
    testing.equal(bigfloat.acc(tie_even), -1, "sqrt tie even acc")
    let tie_away = bigfloat.sqrt(bigfloat.set_mode(tie_in, 1))
    testing.equal(bigfloat.string(tie_away), "3/2", "sqrt tie nearest away")
    testing.equal(bigfloat.acc(tie_away), 1, "sqrt tie away acc")

    print("math regression ok")
}
