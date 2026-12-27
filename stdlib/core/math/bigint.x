// X standard library: arbitrary-precision integers (module bigint)
//
// BigInt is a signed arbitrary-precision integer represented in sign-magnitude
// form with little-endian limbs in base 10^9.  The library implements general
// decimal parsing/formatting, comparison, addition, subtraction, negation,
// multiplication, truncating division and remainder.  All arithmetic is exact;
// operands are never modified by functions taking read-only BigInt values.
//
// Qualified calls use the module prefix, for example
// `bigint.from_integer(1)` and `bigint.add(a, b)`; the module loader resolves
// `bigint.foo(...)` to bigint_foo(...).
//
// Division by a zero divisor is outside the library contract: `divmod`, `div`
// and `mod` require a nonzero divisor.

module bigint

import bytes
import errors

constant BIGINT_BASE = 1000000000

record BigInt {
    negative: boolean,
    limbs: [integer],
}

record BigIntDivMod {
    quotient: BigInt,
    remainder: BigInt,
}

record BigIntLimbDivision {
    quotient: [integer],
    remainder: integer,
}

function bigint_trim_limbs(mutable limbs: [integer]) {
    let mutable n = limbs.length()
    while n > 1 and limbs[n - 1] == 0 {
        limbs.pop()
        n -= 1
    }
    if n == 0 then {
        limbs.push(0)
    }
}

// Copies a limb list element by element.  Slicing (`xs[from 0 until n]`)
// genericizes the source list (boxing every limb), so copies are built with
// push instead, keeping both lists in the unboxed integer-list form.
function bigint_copy_limbs(source: [integer]) -> [integer] {
    let count = source.length()
    let mutable out: [integer] = []
    let mutable i = 0
    while i < count {
        out.push(source[i])
        i += 1
    }
    return out
}

// Copies source scaled by factor (0 < factor < base) in a single pass.
function bigint_copy_scaled(source: [integer], factor: integer) -> [integer] {
    let count = source.length()
    let mutable out: [integer] = []
    let mutable carry = 0
    let mutable i = 0
    while i < count {
        let product = source[i] * factor + carry
        let q = product / BIGINT_BASE
        carry = q
        out.push(product - q * BIGINT_BASE)
        i += 1
    }
    while carry > 0 {
        let q = carry / BIGINT_BASE
        out.push(carry - q * BIGINT_BASE)
        carry = q
    }
    if out.length() == 0 then {
        out.push(0)
    }
    return out
}

function bigint_from_limbs(negative: boolean, source: [integer]) -> BigInt {
    let mut_limbs: [integer] = bigint_copy_limbs(source)
    bigint_trim_limbs(mut_limbs)
    let mutable mut_negative = negative
    if mut_limbs.length() == 1 and mut_limbs[0] == 0 then {
        mut_negative = false
    }
    return BigInt(negative: mut_negative, limbs: mut_limbs)
}

function bigint_from_owned_limbs(negative: boolean, mutable limbs: [integer]) -> BigInt {
    bigint_trim_limbs(limbs)
    let mutable mut_negative = negative
    if limbs.length() == 1 and limbs[0] == 0 then {
        mut_negative = false
    }
    return BigInt(negative: mut_negative, limbs: limbs)
}

function bigint_from_integer(value: integer) -> BigInt {
    let mutable limbs: [integer] = []
    if value == 0 then {
        limbs.push(0)
        return BigInt(negative: false, limbs: limbs)
    }
    let negative = value < 0
    let mutable v = value
    while v != 0 {
        let remainder = v % BIGINT_BASE
        let mutable digit = remainder
        if digit < 0 then {
            digit = -digit
        }
        limbs.push(digit)
        v = v / BIGINT_BASE
    }
    return BigInt(negative: negative, limbs: limbs)
}

function bigint_is_zero(value: BigInt) -> boolean {
    return value.limbs.length() == 1 and value.limbs[0] == 0
}

function bigint_is_negative(value: BigInt) -> boolean {
    return value.negative and not bigint_is_zero(value)
}

function bigint_sign(value: BigInt) -> integer {
    if bigint_is_zero(value) then {
        return 0
    }
    if value.negative then {
        return -1
    }
    return 1
}

// Replaces dst's contents with src's limbs without allocating a new list
// (clear keeps the backing capacity).  A no-op when both name the same list.
function bigint_copy_limbs_into(mutable dst: [integer], src: [integer]) {
    if dst == src then { return }
    let count = src.length()
    dst.clear()
    let mutable i = 0
    while i < count {
        dst.push(src[i])
        i += 1
    }
}

function bigint_set_zero(mutable value: BigInt) {
    value.negative = false
    value.limbs.clear()
    value.limbs.push(0)
}

function bigint_set_integer(mutable value: BigInt, integer_value: integer) {
    let mutable limbs = value.limbs
    limbs.clear()
    if integer_value == 0 then {
        value.negative = false
        limbs.push(0)
        return
    }
    let negative = integer_value < 0
    let mutable v = integer_value
    while v != 0 {
        let remainder = v % 1000000000
        let mutable mut_digit = remainder
        if mut_digit < 0 then {
            mut_digit = -mut_digit
        }
        limbs.push(mut_digit)
        v = v / 1000000000
    }
    value.negative = negative
}

function bigint_copy_into(mutable out: BigInt, value: BigInt) {
    out.negative = value.negative
    bigint_copy_limbs_into(out.limbs, value.limbs)
}

function bigint_parse(text: string) -> BigInt {
    let total = text.length()
    let mutable pos = 0
    let mutable negative = false
    if pos < total and text[pos] as integer == 45 then {
        negative = true
        pos += 1
    } else if pos < total and text[pos] as integer == 43 then {
        pos += 1
    }
    let mutable end = total
    let mutable limbs: [integer] = []
    while end > pos {
        let mutable start = end - 9
        if start < pos then {
            start = pos
        }
        let mutable chunk = 0
        let mutable i = start
        while i < end {
            let code = text[i] as integer
            if code < 48 or code > 57 then {
                return bigint_from_integer(0)
            }
            chunk = chunk * 10 + (code - 48)
            i += 1
        }
        limbs.push(chunk)
        end = start
    }
    if limbs.length() == 0 then {
        return bigint_from_integer(0)
    }
    return bigint_from_owned_limbs(negative, limbs)
}

function bigint_to_string(value: BigInt) -> string {
    let limbs = value.limbs
    let count = limbs.length()
    let mutable out = new_string_builder()
    if value.negative and not bigint_is_zero(value) then {
        out.append_char('-')
    }
    if count == 1 and limbs[0] == 0 then {
        out.append_char('0')
        return out.to_string()
    }
    let mutable i = count - 1
    out.append_integer(limbs[i])
    i -= 1
    while i >= 0 {
        let mutable v = limbs[i]
        let q1 = v / 100000000
        out.append_char((48 + q1) as character)
        v -= q1 * 100000000
        let q2 = v / 10000000
        out.append_char((48 + q2) as character)
        v -= q2 * 10000000
        let q3 = v / 1000000
        out.append_char((48 + q3) as character)
        v -= q3 * 1000000
        let q4 = v / 100000
        out.append_char((48 + q4) as character)
        v -= q4 * 100000
        let q5 = v / 10000
        out.append_char((48 + q5) as character)
        v -= q5 * 10000
        let q6 = v / 1000
        out.append_char((48 + q6) as character)
        v -= q6 * 1000
        let q7 = v / 100
        out.append_char((48 + q7) as character)
        v -= q7 * 100
        let q8 = v / 10
        out.append_char((48 + q8) as character)
        out.append_char((48 + (v - q8 * 10)) as character)
        i -= 1
    }
    return out.to_string()
}

function bigint_to_integer(value: BigInt) -> integer {
    let limbs = value.limbs
    let count = limbs.length()
    let mutable result = 0
    let mutable i = count - 1
    while i >= 0 {
        result = result * 1000000000 + limbs[i]
        i -= 1
    }
    if value.negative and not bigint_is_zero(value) then {
        return -result
    }
    return result
}

function bigint_mag_compare(a: [integer], b: [integer]) -> integer {
    let a_length = a.length()
    let b_length = b.length()
    if a_length < b_length then {
        return -1
    }
    if a_length > b_length then {
        return 1
    }
    let mutable i = a_length - 1
    while i >= 0 {
        if a[i] < b[i] then {
            return -1
        }
        if a[i] > b[i] then {
            return 1
        }
        i -= 1
    }
    return 0
}

function bigint_compare_magnitude(a: BigInt, b: BigInt) -> integer {
    return bigint_mag_compare(a.limbs, b.limbs)
}

function bigint_compare(a: BigInt, b: BigInt) -> integer {
    if a.negative != b.negative then {
        if a.negative then {
            return -1
        }
        return 1
    }
    let order = bigint_mag_compare(a.limbs, b.limbs)
    if a.negative then {
        return -order
    }
    return order
}

function bigint_mag_add(a: [integer], b: [integer]) -> [integer] {
    let a_length = a.length()
    let b_length = b.length()
    let mutable limit = a_length
    if b_length > limit then { limit = b_length }
    let mutable mut_result: [integer] = []
    let mutable carry_value = 0
    let mutable i = 0
    while i < limit {
        let mutable sum = carry_value
        if i < a_length then {
            sum += a[i]
        }
        if i < b_length then {
            sum += b[i]
        }
        if sum >= BIGINT_BASE then {
            mut_result.push(sum - BIGINT_BASE)
            carry_value = 1
        } else {
            mut_result.push(sum)
            carry_value = 0
        }
        i += 1
    }
    if carry_value != 0 then {
        mut_result.push(1)
    }
    return mut_result
}

function bigint_mag_sub(a: [integer], b: [integer]) -> [integer] {
    let a_length = a.length()
    let b_length = b.length()
    let mutable mut_result: [integer] = []
    let mutable borrow = 0
    let mutable i = 0
    while i < a_length {
        let mutable diff = a[i] - borrow
        if i < b_length then {
            diff -= b[i]
        }
        if diff < 0 then {
            diff += BIGINT_BASE
            borrow = 1
        } else {
            borrow = 0
        }
        mut_result.push(diff)
        i += 1
    }
    bigint_trim_limbs(mut_result)
    return mut_result
}

function bigint_add_signed(a: BigInt, b: BigInt, flip_b: boolean) -> BigInt {
    let mutable b_negative = b.negative
    if flip_b and not bigint_is_zero(b) then {
        b_negative = not b_negative
    }
    if bigint_is_zero(b) then {
        return bigint_from_limbs(a.negative, a.limbs)
    }
    if bigint_is_zero(a) then {
        return bigint_from_limbs(b_negative, b.limbs)
    }
    if a.negative == b_negative then {
        let sum = bigint_mag_add(a.limbs, b.limbs)
        return bigint_from_owned_limbs(a.negative, sum)
    }
    let order = bigint_mag_compare(a.limbs, b.limbs)
    if order == 0 then {
        return bigint_from_integer(0)
    }
    if order > 0 then {
        let difference = bigint_mag_sub(a.limbs, b.limbs)
        return bigint_from_owned_limbs(a.negative, difference)
    }
    let difference = bigint_mag_sub(b.limbs, a.limbs)
    return bigint_from_owned_limbs(b_negative, difference)
}

function bigint_add(a: BigInt, b: BigInt) -> BigInt {
    return bigint_add_signed(a, b, false)
}

function bigint_sub(a: BigInt, b: BigInt) -> BigInt {
    return bigint_add_signed(a, b, true)
}

function bigint_negate(a: BigInt) -> BigInt {
    return bigint_from_limbs(not a.negative, a.limbs)
}

function bigint_abs(a: BigInt) -> BigInt {
    return bigint_from_limbs(false, a.limbs)
}

function bigint_assign_into(mutable out: BigInt, value: BigInt) {
    out.negative = value.negative
    bigint_copy_limbs_into(out.limbs, value.limbs)
}

function bigint_negate_in_place(mutable a: BigInt) {
    if not bigint_is_zero(a) then {
        a.negative = not a.negative
    }
}

// dst = |a| + |b|, written into dst's existing list.  dst may alias a or b:
// limb i is read before it is overwritten, so in-place accumulation is safe.
function bigint_mag_add_into(mutable dst: [integer], a: [integer], b: [integer]) {
    let a_length = a.length()
    let b_length = b.length()
    let mutable limit = a_length
    if b_length > limit then { limit = b_length }
    let mutable carry_value = 0
    let mutable i = 0
    while i < limit {
        let mutable sum = carry_value
        if i < a_length then {
            sum += a[i]
        }
        if i < b_length then {
            sum += b[i]
        }
        if sum >= BIGINT_BASE then {
            sum -= BIGINT_BASE
            carry_value = 1
        } else {
            carry_value = 0
        }
        if i < dst.length() then {
            dst[i] = sum
        } else {
            dst.push(sum)
        }
        i += 1
    }
    if carry_value != 0 then {
        if limit < dst.length() then {
            dst[limit] = 1
        } else {
            dst.push(1)
        }
        limit += 1
    }
    while dst.length() > limit {
        dst.pop()
    }
}

// dst = |a| - |b| with |a| >= |b|, written into dst's existing list.  dst may
// alias a or b (limb i is read before it is overwritten).
function bigint_mag_sub_into(mutable dst: [integer], a: [integer], b: [integer]) {
    let a_length = a.length()
    let b_length = b.length()
    let mutable borrow = 0
    let mutable i = 0
    while i < a_length {
        let mutable diff = a[i] - borrow
        if i < b_length then {
            diff -= b[i]
        }
        if diff < 0 then {
            diff += BIGINT_BASE
            borrow = 1
        } else {
            borrow = 0
        }
        if i < dst.length() then {
            dst[i] = diff
        } else {
            dst.push(diff)
        }
        i += 1
    }
    while dst.length() > a_length {
        dst.pop()
    }
    bigint_trim_limbs(dst)
}

function bigint_add_into(mutable out: BigInt, a: BigInt, b: BigInt) {
    let a_zero = bigint_is_zero(a)
    let b_zero = bigint_is_zero(b)
    if b_zero then {
        if a_zero then {
            bigint_set_zero(out)
        } else {
            out.negative = a.negative
            bigint_copy_limbs_into(out.limbs, a.limbs)
        }
        return
    }
    if a_zero then {
        out.negative = b.negative
        bigint_copy_limbs_into(out.limbs, b.limbs)
        return
    }
    if a.negative == b.negative then {
        out.negative = a.negative
        bigint_mag_add_into(out.limbs, a.limbs, b.limbs)
        return
    }
    let order = bigint_mag_compare(a.limbs, b.limbs)
    if order == 0 then {
        bigint_set_zero(out)
        return
    }
    if order > 0 then {
        out.negative = a.negative
        bigint_mag_sub_into(out.limbs, a.limbs, b.limbs)
    } else {
        out.negative = b.negative
        bigint_mag_sub_into(out.limbs, b.limbs, a.limbs)
    }
}

function bigint_add_in_place(mutable a: BigInt, b: BigInt) {
    bigint_add_into(a, a, b)
}

function bigint_sub_into(mutable out: BigInt, a: BigInt, b: BigInt) {
    let a_zero = bigint_is_zero(a)
    let b_zero = bigint_is_zero(b)
    if b_zero then {
        if a_zero then {
            bigint_set_zero(out)
        } else {
            out.negative = a.negative
            bigint_copy_limbs_into(out.limbs, a.limbs)
        }
        return
    }
    if a_zero then {
        out.negative = not b.negative
        bigint_copy_limbs_into(out.limbs, b.limbs)
        return
    }
    let b_negative = not b.negative
    if a.negative == b_negative then {
        out.negative = a.negative
        bigint_mag_add_into(out.limbs, a.limbs, b.limbs)
        return
    }
    let order = bigint_mag_compare(a.limbs, b.limbs)
    if order == 0 then {
        bigint_set_zero(out)
        return
    }
    if order > 0 then {
        out.negative = a.negative
        bigint_mag_sub_into(out.limbs, a.limbs, b.limbs)
    } else {
        out.negative = b_negative
        bigint_mag_sub_into(out.limbs, b.limbs, a.limbs)
    }
}

function bigint_sub_in_place(mutable a: BigInt, b: BigInt) {
    bigint_sub_into(a, a, b)
}

function bigint_mag_mul(a: [integer], b: [integer]) -> [integer] {
    let base_value = 1000000000
    let a_length = a.length()
    let b_length = b.length()
    if a_length == 1 and a[0] == 0 then {
        let mutable zero_limbs: [integer] = []
        zero_limbs.push(0)
        return zero_limbs
    }
    if b_length == 1 and b[0] == 0 then {
        let mutable zero_limbs: [integer] = []
        zero_limbs.push(0)
        return zero_limbs
    }
    if a_length == 1 then {
        return bigint_mag_mul_limb(b, a[0])
    }
    if b_length == 1 then {
        return bigint_mag_mul_limb(a, b[0])
    }
    // Schoolbook multiplication.  The result list starts with b_length zero
    // limbs and grows by one pushed limb per outer step (instead of
    // pre-filling a_length + b_length zeros and overwriting them): after
    // iteration i the list holds at least i + 1 + b_length limbs.
    let mutable result: [integer] = []
    let mutable z = 0
    while z < b_length {
        result.push(0)
        z += 1
    }
    let mutable i = 0
    let mutable ai = 0
    let mutable carry = 0
    let mutable j = 0
    while i < a_length {
        ai = a[i]
        carry = 0
        j = 0
        while j < b_length {
            let idx = i + j
            let product = result[idx] + ai * b[j] + carry
            let q = product / base_value
            carry = q
            result[idx] = product - q * base_value
            j += 1
        }
        let mutable top = i + b_length
        if top < result.length() then {
            let sum = result[top] + carry
            let tq = sum / base_value
            result[top] = sum - tq * base_value
            carry = tq
            top += 1
            while carry > 0 {
                if top < result.length() then {
                    let s2 = result[top] + carry
                    let tq2 = s2 / base_value
                    result[top] = s2 - tq2 * base_value
                    carry = tq2
                } else {
                    let tq2 = carry / base_value
                    result.push(carry - tq2 * base_value)
                    carry = tq2
                }
                top += 1
            }
        } else {
            let tq = carry / base_value
            result.push(carry - tq * base_value)
            carry = tq
            top += 1
            while carry > 0 {
                let tq2 = carry / base_value
                result.push(carry - tq2 * base_value)
                carry = tq2
                top += 1
            }
        }
        i += 1
    }
    bigint_trim_limbs(result)
    return result
}

function bigint_mul(a: BigInt, b: BigInt) -> BigInt {
    if bigint_is_zero(a) or bigint_is_zero(b) then {
        return bigint_from_integer(0)
    }
    let negative = a.negative != b.negative
    let magnitudes = bigint_mag_mul(a.limbs, b.limbs)
    return bigint_from_owned_limbs(negative, magnitudes)
}

// dst = |a| * factor for a single-limb factor (0 < factor < base), written
// into dst's existing list.  dst may alias a: limb i is read before it is
// overwritten, so in-place scaling is safe.
function bigint_mag_mul_limb_into(mutable dst: [integer], a: [integer], factor: integer) {
    let base_value = 1000000000
    let count = a.length()
    let mutable carry = 0
    let mutable i = 0
    while i < count {
        let product = a[i] * factor + carry
        let q = product / base_value
        carry = q
        let limb = product - q * base_value
        if i < dst.length() then {
            dst[i] = limb
        } else {
            dst.push(limb)
        }
        i += 1
    }
    while carry > 0 {
        let q = carry / base_value
        let limb = carry - q * base_value
        if i < dst.length() then {
            dst[i] = limb
        } else {
            dst.push(limb)
        }
        carry = q
        i += 1
    }
    while dst.length() > i {
        dst.pop()
    }
    if dst.length() == 0 then {
        dst.push(0)
    }
    bigint_trim_limbs(dst)
}

function bigint_mul_into(mutable out: BigInt, a: BigInt, b: BigInt) {
    if bigint_is_zero(a) or bigint_is_zero(b) then {
        bigint_set_zero(out)
        return
    }
    let negative = a.negative != b.negative
    let a_length = a.limbs.length()
    let b_length = b.limbs.length()
    if b_length == 1 then {
        out.negative = negative
        bigint_mag_mul_limb_into(out.limbs, a.limbs, b.limbs[0])
        return
    }
    if a_length == 1 then {
        out.negative = negative
        bigint_mag_mul_limb_into(out.limbs, b.limbs, a.limbs[0])
        return
    }
    let magnitudes = bigint_mag_mul(a.limbs, b.limbs)
    out.negative = negative
    out.limbs = magnitudes
}

function bigint_mul_in_place(mutable a: BigInt, b: BigInt) {
    bigint_mul_into(a, a, b)
}

function bigint_mag_mul_limb(a: [integer], factor: integer) -> [integer] {
    let base_value = 1000000000
    let count = a.length()
    let mutable mut_result: [integer] = []
    if factor == 0 then {
        mut_result.push(0)
        return mut_result
    }
    let mutable carry = 0
    let mutable i = 0
    while i < count {
        let product = a[i] * factor + carry
        let q = product / base_value
        carry = q
        mut_result.push(product - q * base_value)
        i += 1
    }
    while carry > 0 {
        let q = carry / base_value
        mut_result.push(carry - q * base_value)
        carry = q
    }
    if mut_result.length() == 0 then {
        mut_result.push(0)
    }
    bigint_trim_limbs(mut_result)
    return mut_result
}

function bigint_mag_div_limb(a: [integer], divisor: integer) -> BigIntLimbDivision {
    let base_value = 1000000000
    let count = a.length()
    // Long division produces quotient limbs from the most significant down;
    // push them in that order and reverse in place (no zero-fill loop).
    let mutable quotient: [integer] = []
    let mutable remainder = 0
    let mutable i = count - 1
    while i >= 0 {
        let current = remainder * base_value + a[i]
        let q = current / divisor
        quotient.push(q)
        remainder = current - q * divisor
        i -= 1
    }
    let qn = quotient.length()
    let mutable lo = 0
    let mutable hi = qn - 1
    while lo < hi {
        let tmp = quotient[lo]
        quotient[lo] = quotient[hi]
        quotient[hi] = tmp
        lo += 1
        hi -= 1
    }
    bigint_trim_limbs(quotient)
    let mutable remainder_limbs: [integer] = []
    remainder_limbs.push(remainder)
    return BigIntLimbDivision(quotient: quotient, remainder: remainder)
}

// Reusable scratch limb lists for Knuth algorithm D.  The runtime serializes
// X code under its global lock and divmod never blocks or calls back into X,
// so a single pair of scratch lists is safe to share across calls; clear()
// keeps the backing capacity, so steady-state division allocates nothing for
// its working buffers.
record BigIntScratch {
    un: [integer],
    vn: [integer],
}

constant BIGINT_SCRATCH = BigIntScratch(un: [], vn: [])

function bigint_scratch_un() -> [integer] {
    return BIGINT_SCRATCH.un
}

function bigint_scratch_vn() -> [integer] {
    return BIGINT_SCRATCH.vn
}

// Writes |u| / |v| into q_out and |u| % |v| into r_out (both magnitudes,
// trimmed, non-negative).  q_out and r_out may alias u or v: the working
// copies live in the scratch buffers, so the inputs are fully consumed before
// the outputs are written.  q_out and r_out must be distinct lists.
function bigint_mag_divmod_into(mutable q_out: [integer], mutable r_out: [integer], u: [integer], v: [integer]) {
    let base_value = 1000000000
    let u_length = u.length()
    let v_length = v.length()
    if v_length == 1 and v[0] == 0 then {
        q_out.clear()
        q_out.push(0)
        r_out.clear()
        r_out.push(0)
        return
    }
    if v_length == 1 then {
        let divisor = v[0]
        // Long division produces quotient limbs from the most significant
        // down; push them in that order and reverse in place.
        q_out.clear()
        let mutable remainder = 0
        let mutable i = u_length - 1
        while i >= 0 {
            let current = remainder * base_value + u[i]
            let q = current / divisor
            q_out.push(q)
            remainder = current - q * divisor
            i -= 1
        }
        let qn = q_out.length()
        let mutable lo = 0
        let mutable hi = qn - 1
        while lo < hi {
            let tmp = q_out[lo]
            q_out[lo] = q_out[hi]
            q_out[hi] = tmp
            lo += 1
            hi -= 1
        }
        bigint_trim_limbs(q_out)
        r_out.clear()
        r_out.push(remainder)
        return
    }
    if bigint_mag_compare(u, v) < 0 then {
        q_out.clear()
        q_out.push(0)
        bigint_copy_limbs_into(r_out, u)
        return
    }
    let n = v_length
    let m = u_length - n
    let vn_top = v[n - 1]
    let scale = base_value / (vn_top + 1)
    let mutable un = bigint_scratch_un()
    let mutable vn = bigint_scratch_vn()
    un.clear()
    vn.clear()
    if scale == 1 then {
        let mutable i = 0
        while i < u_length {
            un.push(u[i])
            i += 1
        }
        un.push(0)
        i = 0
        while i < n {
            vn.push(v[i])
            i += 1
        }
    } else {
        let mutable carry = 0
        let mutable i = 0
        while i < u_length {
            let product = u[i] * scale + carry
            let q = product / base_value
            carry = q
            un.push(product - q * base_value)
            i += 1
        }
        while carry > 0 {
            let q = carry / base_value
            un.push(carry - q * base_value)
            carry = q
        }
        carry = 0
        i = 0
        while i < n {
            let product = v[i] * scale + carry
            let q = product / base_value
            carry = q
            vn.push(product - q * base_value)
            i += 1
        }
        while carry > 0 {
            let q = carry / base_value
            vn.push(carry - q * base_value)
            carry = q
        }
    }
    while un.length() < n + m + 1 {
        un.push(0)
    }
    let vn_last = vn[n - 1]
    let vn_prev = vn[n - 2]
    let len_v = n
    let mutable j = m
    let mutable qhat = 0
    let mutable rhat = 0
    // Quotient limbs are produced from the most significant down; push them
    // and reverse at the end (no zero-fill pass).
    q_out.clear()
    while j >= 0 {
        let jn = j + n
        let numerator = un[jn] * base_value + un[jn - 1]
        qhat = numerator / vn_last
        rhat = numerator - qhat * vn_last
        let mutable correcting = true
        while correcting {
            let mutable too_high = qhat >= base_value
            if not too_high then {
                let left = qhat * vn_prev
                let right = base_value * rhat + un[jn - 2]
                if left > right then {
                    too_high = true
                }
            }
            if too_high then {
                qhat -= 1
                rhat += vn_last
                if rhat >= base_value then {
                    correcting = false
                }
            } else {
                correcting = false
            }
        }
        let mutable borrow = 0
        let mutable i = 0
        let mutable vj = 0
        while i < len_v {
            let product = qhat * vn[i] + borrow
            let q = product / base_value
            let subtract = product - q * base_value
            borrow = q
            let idx = j + i
            vj = un[idx] - subtract
            if vj < 0 then {
                vj += base_value
                borrow += 1
            }
            un[idx] = vj
            i += 1
        }
        let mutable top = un[jn] - borrow
        if top < 0 then {
            qhat -= 1
            let mutable carry = 0
            i = 0
            while i < len_v {
                let idx = j + i
                let mutable sum = un[idx] + vn[i] + carry
                if sum >= base_value then {
                    un[idx] = sum - base_value
                    carry = 1
                } else {
                    un[idx] = sum
                    carry = 0
                }
                i += 1
            }
            un[jn] = top + carry
        } else {
            un[jn] = top
        }
        q_out.push(qhat)
        j -= 1
    }
    let qn = q_out.length()
    let mutable lo = 0
    let mutable hi = qn - 1
    while lo < hi {
        let tmp = q_out[lo]
        q_out[lo] = q_out[hi]
        q_out[hi] = tmp
        lo += 1
        hi -= 1
    }
    bigint_trim_limbs(q_out)
    // Remainder: the low n limbs of un, divided by scale when scaled.
    r_out.clear()
    let mutable ri = 0
    while ri < n {
        r_out.push(un[ri])
        ri += 1
    }
    if scale != 1 then {
        let mutable rem = 0
        let mutable i = n - 1
        while i >= 0 {
            let current = rem * base_value + r_out[i]
            let q = current / scale
            r_out[i] = q
            rem = current - q * scale
            i -= 1
        }
    }
    bigint_trim_limbs(r_out)
}

function bigint_mag_divmod(u: [integer], v: [integer]) -> BigIntDivMod {
    let mutable q: [integer] = []
    let mutable r: [integer] = []
    bigint_mag_divmod_into(q, r, u, v)
    return BigIntDivMod(
        quotient: bigint_from_owned_limbs(false, q),
        remainder: bigint_from_owned_limbs(false, r),
    )
}

function bigint_divmod(a: BigInt, b: BigInt) -> BigIntDivMod {
    let division = bigint_mag_divmod(a.limbs, b.limbs)
    let q_limbs = division.quotient.limbs
    let r_limbs = division.remainder.limbs
    let quotient_negative = (a.negative != b.negative) and not (q_limbs.length() == 1 and q_limbs[0] == 0)
    let remainder_negative = a.negative and not (r_limbs.length() == 1 and r_limbs[0] == 0)
    return BigIntDivMod(
        quotient: BigInt(negative: quotient_negative, limbs: q_limbs),
        remainder: BigInt(negative: remainder_negative, limbs: r_limbs),
    )
}

function bigint_div(a: BigInt, b: BigInt) -> BigInt {
    let division = bigint_divmod(a, b)
    return division.quotient
}

function bigint_mod(a: BigInt, b: BigInt) -> BigInt {
    let division = bigint_divmod(a, b)
    return division.remainder
}

function bigint_divmod_into(mutable quotient_out: BigInt, mutable remainder_out: BigInt, a: BigInt, b: BigInt) {
    bigint_mag_divmod_into(quotient_out.limbs, remainder_out.limbs, a.limbs, b.limbs)
    let q_zero = quotient_out.limbs.length() == 1 and quotient_out.limbs[0] == 0
    let r_zero = remainder_out.limbs.length() == 1 and remainder_out.limbs[0] == 0
    quotient_out.negative = (a.negative != b.negative) and not q_zero
    remainder_out.negative = a.negative and not r_zero
}

// Additional arithmetic and number-theory helpers for arbitrary-precision
// integers.  All functions operate on immutable BigInt values and return new
// BigInt results.

function bigint_copy(value: BigInt) -> BigInt {
    return bigint_from_limbs(value.negative, value.limbs)
}

function bigint_is_even(value: BigInt) -> boolean {
    return value.limbs[0] % 2 == 0
}

function bigint_is_odd(value: BigInt) -> boolean {
    return not bigint_is_even(value)
}

function bigint_pow(base: BigInt, exponent: integer) -> BigInt {
    if exponent < 0 then {
        errors.panic("bigint.pow: exponent must not be negative")
    }
    let mutable result = bigint_from_integer(1)
    let mutable factor = bigint_copy(base)
    let mutable n = exponent
    while n > 0 {
        if n % 2 == 1 then {
            result = bigint_mul(result, factor)
        }
        n = n / 2
        if n > 0 then {
            factor = bigint_mul(factor, factor)
        }
    }
    return result
}

function bigint_nonnegative_remainder(value: BigInt, modulus: BigInt) -> BigInt {
    let mutable remainder = bigint_mod(value, modulus)
    if bigint_is_negative(remainder) then {
        remainder = bigint_add(remainder, modulus)
    }
    return remainder
}

function bigint_pow_mod(base: BigInt, exponent: BigInt, modulus: BigInt) -> BigInt {
    if bigint_is_zero(modulus) then {
        errors.panic("bigint.pow_mod: modulus must not be zero")
    }
    if bigint_is_negative(modulus) then {
        errors.panic("bigint.pow_mod: modulus must not be negative")
    }
    if bigint_is_negative(exponent) then {
        errors.panic("bigint.pow_mod: exponent must not be negative")
    }
    if bigint_compare(modulus, bigint_from_integer(1)) == 0 then {
        return bigint_from_integer(0)
    }
    let mutable result = bigint_from_integer(1)
    let mutable factor = bigint_nonnegative_remainder(base, modulus)
    let mutable power = bigint_copy(exponent)
    let two = bigint_from_integer(2)
    while not bigint_is_zero(power) {
        if bigint_is_odd(power) then {
            result = bigint_mod(bigint_mul(result, factor), modulus)
        }
        power = bigint_div(power, two)
        if not bigint_is_zero(power) then {
            factor = bigint_mod(bigint_mul(factor, factor), modulus)
        }
    }
    return result
}

function bigint_gcd(a: BigInt, b: BigInt) -> BigInt {
    let mutable x = bigint_abs(a)
    let mutable y = bigint_abs(b)
    while not bigint_is_zero(y) {
        let remainder = bigint_mod(x, y)
        x = y
        y = bigint_abs(remainder)
    }
    return x
}

function bigint_lcm(a: BigInt, b: BigInt) -> BigInt {
    if bigint_is_zero(a) or bigint_is_zero(b) then {
        return bigint_from_integer(0)
    }
    let common = bigint_gcd(a, b)
    return bigint_abs(bigint_mul(bigint_div(a, common), b))
}

function bigint_shift_left(value: BigInt, count: integer) -> BigInt {
    if count < 0 then {
        errors.panic("bigint.shift_left: count must not be negative")
    }
    if count == 0 or bigint_is_zero(value) then {
        return bigint_copy(value)
    }
    let factor = bigint_pow(bigint_from_integer(2), count)
    return bigint_mul(value, factor)
}

function bigint_shift_right(value: BigInt, count: integer) -> BigInt {
    if count < 0 then {
        errors.panic("bigint.shift_right: count must not be negative")
    }
    if count == 0 or bigint_is_zero(value) then {
        return bigint_copy(value)
    }
    let factor = bigint_pow(bigint_from_integer(2), count)
    return bigint_div(value, factor)
}

// Floor square root for non-negative values (Newton iteration).
function bigint_sqrt(value: BigInt) -> BigInt {
    if bigint_is_negative(value) then {
        errors.panic("bigint.sqrt: value must not be negative")
    }
    if bigint_is_zero(value) then {
        return bigint_from_integer(0)
    }
    let one = bigint_from_integer(1)
    let two = bigint_from_integer(2)
    let bit_length = bigint_to_string(value).length() * 4
    let mutable guess = bigint_pow(two, (bit_length + 1) / 2)
    while true {
        let quotient = bigint_div(value, guess)
        let next_guess = bigint_div(bigint_add(guess, quotient), two)
        if bigint_compare(next_guess, guess) >= 0 then {
            return guess
        }
        guess = next_guess
    }
    return one
}

function bigint_mag_is_zero(limbs: [integer]) -> boolean {
    return limbs.length() == 1 and limbs[0] == 0
}

// Multiplies a magnitude by a non-negative small factor and adds a non-negative
// small addend: result = a * factor + addend.  The caller keeps the product
// limb * factor + carry within signed 64-bit range.
function bigint_mag_mul_add_small(a: [integer], factor: integer, addend: integer) -> [integer] {
    let base_value = 1000000000
    let count = a.length()
    let mutable mut_result: [integer] = []
    let mutable i = 0
    while i < count {
        mut_result.push(0)
        i += 1
    }
    let mutable carry = addend
    i = 0
    while i < count {
        let product = a[i] * factor + carry
        let q = product / base_value
        carry = q
        mut_result[i] = product - q * base_value
        i += 1
    }
    while carry > 0 {
        let q = carry / base_value
        mut_result.push(carry - q * base_value)
        carry = q
    }
    if mut_result.length() == 0 then {
        mut_result.push(0)
    }
    bigint_trim_limbs(mut_result)
    return mut_result
}

function bigint_parse_base(text: string, base: integer) -> Result<BigInt, Error> {
    if base < 2 or base > 36 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigint.parse_base: base must be between 2 and 36"))
    }
    let total = text.length()
    if total == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigint.parse_base: empty input"))
    }
    let mutable pos = 0
    let mutable negative = false
    if text[pos] == '-' then {
        negative = true
        pos += 1
    } else if text[pos] == '+' then {
        pos += 1
    }
    if pos >= total then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigint.parse_base: no digits"))
    }
    let mutable limbs: [integer] = []
    limbs.push(0)
    while pos < total {
        let ch = text[pos]
        let code = ch as integer
        let mutable digit = -1
        if code >= 48 and code <= 57 then {
            digit = code - 48
        } else if code >= 97 and code <= 122 then {
            digit = code - 97 + 10
        } else if code >= 65 and code <= 90 then {
            digit = code - 65 + 10
        }
        if digit < 0 or digit >= base then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "bigint.parse_base: invalid digit at index {string(pos)}"))
        }
        limbs = bigint_mag_mul_add_small(limbs, base, digit)
        pos += 1
    }
    return Result.ok(value: bigint_from_limbs(negative, limbs))
}

function bigint_to_string_base(value: BigInt, base: integer, uppercase: boolean = false) -> Result<string, Error> {
    if base < 2 or base > 36 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigint.to_string_base: base must be between 2 and 36"))
    }
    let mutable mut_work = bigint_copy_limbs(value.limbs)
    let mutable digit_codes: [integer] = []
    while not bigint_mag_is_zero(mut_work) {
        let division = bigint_mag_div_limb(mut_work, base)
        let digit = division.remainder
        let mutable mut_code = 0
        if digit < 10 then {
            mut_code = 48 + digit
        } else if uppercase then {
            mut_code = 65 + digit - 10
        } else {
            mut_code = 97 + digit - 10
        }
        digit_codes.push(mut_code)
        mut_work = division.quotient
    }
    let mutable mut_out = new_string_builder()
    if value.negative and not bigint_is_zero(value) then {
        mut_out.append_char('-')
    }
    if digit_codes.length() == 0 then {
        mut_out.append_char('0')
    } else {
        let mutable i = digit_codes.length() - 1
        while i >= 0 {
            mut_out.append_char(digit_codes[i] as character)
            i -= 1
        }
    }
    return Result.ok(value: mut_out.to_string())
}

function bigint_bit_length(value: BigInt) -> integer {
    if bigint_mag_is_zero(value.limbs) then {
        return 0
    }
    let chunk_bits = 30
    let chunk_base = 1073741824
    let mutable work = bigint_copy_limbs(value.limbs)
    let mutable bits = 0
    while not bigint_mag_is_zero(work) {
        let division = bigint_mag_div_limb(work, chunk_base)
        if bigint_mag_is_zero(division.quotient) then {
            let mutable top = division.remainder
            let mutable extra = 0
            while top > 0 {
                top = top / 2
                extra += 1
            }
            bits += extra
            break
        }
        bits += chunk_bits
        work = division.quotient
    }
    return bits
}

function bigint_trailing_zero_bits(value: BigInt) -> integer {
    if bigint_is_zero(value) then {
        return 0
    }
    let chunk_base = 1073741824
    let mutable work = bigint_copy_limbs(value.limbs)
    let mutable count = 0
    while not bigint_mag_is_zero(work) {
        if work[0] % 2 != 0 then {
            break
        }
        let division = bigint_mag_div_limb(work, chunk_base)
        if division.remainder == 0 then {
            work = division.quotient
            count += 30
        } else {
            let mutable mut_rem = division.remainder
            while mut_rem % 2 == 0 {
                mut_rem = mut_rem / 2
                count += 1
            }
            break
        }
    }
    return count
}

function bigint_bit(value: BigInt, index: integer) -> integer {
    if index < 0 then {
        errors.panic("bigint.bit: index must not be negative")
    }
    if bigint_is_zero(value) then {
        return 0
    }
    if index >= bigint_bit_length(value) then {
        return 0
    }
    let chunk_base = 1073741824
    let mutable work = bigint_copy_limbs(value.limbs)
    let mutable chunks = index / 30
    while chunks > 0 and not bigint_mag_is_zero(work) {
        let division = bigint_mag_div_limb(work, chunk_base)
        work = division.quotient
        chunks -= 1
    }
    let mutable mut_remain = index % 30
    while mut_remain >= 0 {
        let division = bigint_mag_div_limb(work, 2)
        if mut_remain == 0 then {
            return division.remainder
        }
        work = division.quotient
        mut_remain -= 1
        if bigint_mag_is_zero(work) then {
            return 0
        }
    }
    return 0
}

function bigint_is_int64(value: BigInt) -> boolean {
    if bigint_is_negative(value) then {
        let magnitude = bigint_abs(value)
        return bigint_compare(magnitude, bigint_parse("9223372036854775808")) <= 0
    }
    return bigint_compare(value, bigint_parse("9223372036854775807")) <= 0
}

function bigint_is_uint64(value: BigInt) -> boolean {
    if bigint_is_negative(value) then {
        return false
    }
    return bigint_compare(value, bigint_parse("18446744073709551615")) <= 0
}

function bigint_bytes(value: BigInt) -> Bytes {
    let mutable work = bigint_copy_limbs(value.limbs)
    let mutable reversed: [integer] = []
    while not bigint_mag_is_zero(work) {
        let division = bigint_mag_div_limb(work, 256)
        reversed.push(division.remainder)
        work = division.quotient
    }
    let out = bytes.new(reversed.length())
    let mutable i = reversed.length() - 1
    while i >= 0 {
        bytes.append(out, reversed[i])
        i -= 1
    }
    return out
}

function bigint_set_bytes(data: Bytes) -> BigInt {
    let count = bytes.length(data)
    let mutable limbs: [integer] = []
    limbs.push(0)
    let mutable index = 0
    while index < count {
        let mutable byte_value = 0
        let item = bytes.get(data, index)
        when item is {
            Option.some(value: v) => { byte_value = v }
            Option.none => { }
        }
        limbs = bigint_mag_mul_add_small(limbs, 256, byte_value)
        index += 1
    }
    return bigint_from_limbs(false, limbs)
}

// Converts the magnitude by Horner accumulation from the most significant
// limb.  Values outside the float64 range become positive or negative infinity.
function bigint_float64(value: BigInt) -> float {
    if bigint_is_zero(value) then {
        return 0.0
    }
    let count = value.limbs.length()
    let mutable magnitude = 0.0
    let mutable i = count - 1
    while i >= 0 {
        magnitude = magnitude * 1000000000.0 + (value.limbs[i] as float)
        i -= 1
    }
    if value.negative then {
        return -magnitude
    }
    return magnitude
}

function bigint_binomial(n: integer, k: integer) -> BigInt {
    if n < 0 or k < 0 or k > n then {
        return bigint_from_integer(0)
    }
    let mutable width = k
    if n - k < width then {
        width = n - k
    }
    let mutable result = bigint_from_integer(1)
    let mutable i = 1
    while i <= width {
        let factor = bigint_from_integer(n - width + i)
        let divisor = bigint_from_integer(i)
        result = bigint_div(bigint_mul(result, factor), divisor)
        i += 1
    }
    return result
}

function bigint_mul_range(m: integer, n: integer) -> BigInt {
    if m > n then {
        return bigint_from_integer(1)
    }
    if m <= 0 and n >= 0 then {
        return bigint_from_integer(0)
    }
    let mutable result = bigint_from_integer(1)
    let mutable current = m
    while current < n {
        result = bigint_mul(result, bigint_from_integer(current))
        current += 1
    }
    result = bigint_mul(result, bigint_from_integer(n))
    return result
}

function bigint_mod_inverse(value: BigInt, modulus: BigInt) -> Result<BigInt, Error> {
    if bigint_is_zero(modulus) or bigint_is_negative(modulus) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigint.mod_inverse: modulus must be positive"))
    }
    let mutable r0 = bigint_copy(modulus)
    let mutable r1 = bigint_nonnegative_remainder(value, modulus)
    let mutable t0 = bigint_from_integer(0)
    let mutable t1 = bigint_from_integer(1)
    while not bigint_is_zero(r1) {
        let quotient = bigint_div(r0, r1)
        let next_r = bigint_sub(r0, bigint_mul(quotient, r1))
        let next_t = bigint_sub(t0, bigint_mul(quotient, t1))
        r0 = r1
        r1 = next_r
        t0 = t1
        t1 = next_t
    }
    if bigint_compare(r0, bigint_from_integer(1)) != 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigint.mod_inverse: value and modulus are not coprime"))
    }
    return Result.ok(value: bigint_nonnegative_remainder(t0, modulus))
}
