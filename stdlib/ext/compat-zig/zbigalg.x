// X standard library: remaining std.math.big.int two's-complement helpers
// (module zbigalg).  BigInt values are core bigint.BigInt arbitrary-precision
// integers; operations here implement two's-complement transforms exactly.

module zbigalg

import bigint

record ZigBigMetadata {
    positive: boolean,
    length: integer,
    value: BigInt,
}

function zbigalg_pow2(exponent: integer) -> BigInt {
    return bigint.pow(bigint.from_integer(2), exponent)
}

function zbigalg_twos_bits(value: BigInt, bit_count: integer) -> [integer] {
    let mutable mut_bits: [integer] = []
    if bit_count <= 0 then { return mut_bits }
    let modulus = zbigalg_pow2(bit_count)
    let rem = bigint.nonnegative_remainder(value, modulus)
    let mutable i = 0
    while i < bit_count {
        mut_bits.push(bigint.bit(rem, i))
        i = i + 1
    }
    return mut_bits
}

function zbigalg_from_twos_bits(bits: [integer], signed: boolean) -> BigInt {
    let mutable mut_value = bigint.from_integer(0)
    let mutable mut_pow = bigint.from_integer(1)
    let mutable i = 0
    while i < bits.length() {
        if bits[i] != 0 then { mut_value = bigint.add(mut_value, mut_pow) }
        mut_pow = bigint.mul(mut_pow, bigint.from_integer(2))
        i = i + 1
    }
    if signed and bits.length() > 0 and bits[bits.length() - 1] == 1 then {
        mut_value = bigint.sub(mut_value, mut_pow)
    }
    return mut_value
}

function zbigalg_bit_count_twos_comp(value: BigInt) -> integer {
    if bigint.is_zero(value) then { return 1 }
    let bits = bigint.bit_length(value)
    if bigint.is_negative(value) then {
        // Negation of a power of two needs one fewer bit.
        let abs_value = bigint.abs(value)
        let sparse = zbigalg_bigint_to_popcount_is_one(abs_value)
        if sparse then { return bits }
        return bits + 1
    }
    return bits
}
// Returns true when `value` is a positive power of two (one set bit in the
// magnitude); the historical name predates the bit-length implementation.
function zbigalg_bigint_to_popcount_is_one(value: BigInt) -> boolean {
    let minus_one = bigint.sub(value, bigint.from_integer(1))
    return bigint.bit_length(minus_one) == bigint.bit_length(value) - 1 and bigint.trailing_zero_bits(value) == bigint.bit_length(value) - 1
}
function zbigalg_bit_count_twos_comp_for_signedness(value: BigInt, signedness: string) -> integer {
    let count = zbigalg_bit_count_twos_comp(value)
    if (not bigint.is_negative(value)) and (not bigint.is_zero(value)) and signedness == "signed" then { return count + 1 }
    return count
}

function zbigalg_const_clz(value: BigInt, bits: integer) -> integer {
    if bigint.is_negative(value) and not bigint.is_zero(value) then { return 0 }
    let length = bigint.bit_length(value)
    if length > bits then { return 0 }
    return bits - length
}

function zbigalg_bit_not_wrap(value: BigInt, signedness: string, bit_count: integer) -> BigInt {
    let bits = zbigalg_twos_bits(value, bit_count)
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < bits.length() {
        if bits[i] == 0 then { mut_out.push(1) } else { mut_out.push(0) }
        i = i + 1
    }
    return zbigalg_from_twos_bits(mut_out, signedness == "signed")
}

function zbigalg_bit_reverse(value: BigInt, signedness: string, bit_count: integer) -> BigInt {
    let bits = zbigalg_twos_bits(value, bit_count)
    let mutable mut_out: [integer] = []
    let mutable i = bits.length()
    while i > 0 {
        i = i - 1
        mut_out.push(bits[i])
    }
    return zbigalg_from_twos_bits(mut_out, signedness == "signed")
}

function zbigalg_byte_swap(value: BigInt, signedness: string, byte_count: integer) -> BigInt {
    if byte_count <= 0 then { return bigint.from_integer(0) }
    let bit_count = byte_count * 8
    let bits = zbigalg_twos_bits(value, bit_count)
    let mutable mut_out: [integer] = []
    let mutable byte_index = 0
    while byte_index < byte_count {
        let src_byte = byte_count - 1 - byte_index
        let mutable bit_in_byte = 0
        while bit_in_byte < 8 {
            mut_out.push(bits[src_byte * 8 + bit_in_byte])
            bit_in_byte = bit_in_byte + 1
        }
        byte_index = byte_index + 1
    }
    return zbigalg_from_twos_bits(mut_out, signedness == "signed")
}

function zbigalg_twos_comp_int_limit(limit: string, signedness: string, bit_count: integer) -> BigInt {
    if bit_count <= 0 then { return bigint.from_integer(0) }
    if signedness == "signed" then {
        if limit == "min" then {
            return bigint.negate(zbigalg_pow2(bit_count - 1))
        }
        if bit_count == 1 then { return bigint.from_integer(0) }
        return bigint.sub(zbigalg_pow2(bit_count - 1), bigint.from_integer(1))
    }
    if limit == "min" then { return bigint.from_integer(0) }
    return bigint.sub(zbigalg_pow2(bit_count), bigint.from_integer(1))
}

function zbigalg_metadata_new(value: BigInt) -> ZigBigMetadata {
    let length = value.limbs.length()
    return ZigBigMetadata(positive: not bigint.is_negative(value), length: length, value: value)
}
function zbigalg_managed_set_len(metadata: ZigBigMetadata, new_len: integer) -> ZigBigMetadata {
    return ZigBigMetadata(positive: metadata.positive, length: new_len, value: metadata.value)
}
function zbigalg_managed_set_metadata(positive: boolean, length: integer, value: BigInt) -> ZigBigMetadata {
    return ZigBigMetadata(positive: positive, length: length, value: value)
}
