// CLBG benchmark: pidigits (X language)
//
// Implements Gibbons' unbounded spigot algorithm (the sequential extract(3) /
// extract(4) version from pages 4, 6 and 7 of "Unbounded Spigot Algorithms
// for the Digits of Pi").  The arbitrary-precision magnitudes are base 10^9
// limb lists; all multiplications in this algorithm use a small integer
// multiplier, so they run in place on reused limb buffers.

constant PB_BASE = 1000000000

function pb_trim(mutable a: [integer]) {
    let mutable n = a.length()
    while n > 1 and a[n - 1] == 0 {
        a.pop()
        n -= 1
    }
    if n == 0 then {
        a.push(0)
    }
}

function pb_set_integer(mutable dst: [integer], value: integer) {
    dst.clear()
    let mutable v = value
    if v == 0 then {
        dst.push(0)
        return
    }
    while v > 0 {
        let q = v / PB_BASE
        dst.push(v - q * PB_BASE)
        v = q
    }
}

function pb_mul_scalar_into(mutable dst: [integer], a: [integer], factor: integer) {
    let count = a.length()
    while dst.length() < count {
        dst.push(0)
    }
    let mutable carry = 0
    let mutable i = 0
    while i < count {
        let product = a[i] * factor + carry
        let q = product / PB_BASE
        dst[i] = product - q * PB_BASE
        carry = q
        i += 1
    }
    while carry > 0 {
        let q = carry / PB_BASE
        let limb = carry - q * PB_BASE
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
    pb_trim(dst)
}

function pb_add_into(mutable dst: [integer], a: [integer], b: [integer]) {
    let al = a.length()
    let bl = b.length()
    let mutable limit = al
    if bl > limit then { limit = bl }
    while dst.length() < limit {
        dst.push(0)
    }
    let mutable carry = 0
    let mutable i = 0
    while i < limit {
        let mutable sum = carry
        if i < al then { sum += a[i] }
        if i < bl then { sum += b[i] }
        if sum >= PB_BASE then {
            dst[i] = sum - PB_BASE
            carry = 1
        } else {
            dst[i] = sum
            carry = 0
        }
        i += 1
    }
    if carry != 0 then {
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

function pb_sub_into(mutable dst: [integer], a: [integer], b: [integer]) {
    let al = a.length()
    let bl = b.length()
    while dst.length() < al {
        dst.push(0)
    }
    let mutable borrow = 0
    let mutable i = 0
    while i < al {
        let mutable diff = a[i] - borrow
        if i < bl then { diff -= b[i] }
        if diff < 0 then {
            diff += PB_BASE
            borrow = 1
        } else {
            borrow = 0
        }
        dst[i] = diff
        i += 1
    }
    while dst.length() > al {
        dst.pop()
    }
    pb_trim(dst)
}

function pb_compare(a: [integer], b: [integer]) -> integer {
    let al = a.length()
    let bl = b.length()
    if al < bl then { return -1 }
    if al > bl then { return 1 }
    let mutable i = al - 1
    while i >= 0 {
        let x = a[i]
        let y = b[i]
        if x < y then { return -1 }
        if x > y then { return 1 }
        i -= 1
    }
    return 0
}

record PSigned {
    negative: boolean,
    limbs: [integer],
}

function psigned_add_positive(mutable a: PSigned, b: [integer]) {
    if a.negative then {
        let cmp = pb_compare(a.limbs, b)
        if cmp > 0 then {
            pb_sub_into(a.limbs, a.limbs, b)
        } else if cmp == 0 then {
            pb_set_integer(a.limbs, 0)
            a.negative = false
        } else {
            pb_sub_into(a.limbs, b, a.limbs)
            a.negative = false
        }
    } else {
        pb_add_into(a.limbs, a.limbs, b)
    }
}

function psigned_sub_positive(mutable a: PSigned, b: [integer]) {
    if a.negative then {
        pb_add_into(a.limbs, a.limbs, b)
    } else {
        let cmp = pb_compare(a.limbs, b)
        if cmp > 0 then {
            pb_sub_into(a.limbs, a.limbs, b)
        } else if cmp == 0 then {
            pb_set_integer(a.limbs, 0)
            a.negative = false
        } else {
            pb_sub_into(a.limbs, b, a.limbs)
            a.negative = true
        }
    }
}

function psigned_mul_scalar(mutable a: PSigned, factor: integer) {
    if factor == 0 or (a.limbs.length() == 1 and a.limbs[0] == 0) then {
        pb_set_integer(a.limbs, 0)
        a.negative = false
        return
    }
    pb_mul_scalar_into(a.limbs, a.limbs, factor)
}

function psigned_compare_positive(a: PSigned, b: [integer]) -> integer {
    if a.negative then { return -1 }
    return pb_compare(a.limbs, b)
}

function pb_extract_digit(
    num: [integer],
    acc: [integer],
    den: [integer],
    mutable tmp1: [integer],
    mutable tmp2: [integer],
) -> integer {
    pb_mul_scalar_into(tmp1, num, 3)
    pb_add_into(tmp2, acc, tmp1)

    // The spigot invariant guarantees the quotient is a decimal digit 0..9.
    // Estimate it from the leading limbs, then correct with at most one
    // multiply/subtract adjustment.
    let nu = tmp2.length()
    let nd = den.length()
    let mutable q = 0
    if nu >= nd then {
        let u1 = tmp2[nu - 1]
        let mutable u0 = 0
        if nu >= 2 then { u0 = tmp2[nu - 2] }
        let d1 = den[nd - 1]
        let mutable d0 = 0
        if nd >= 2 then { d0 = den[nd - 2] }
        let uf = (u1 as float) * 1000000000.0 + (u0 as float)
        let df = (d1 as float) * 1000000000.0 + (d0 as float)
        let mutable ratio = uf * 1000000000.0 / df
        if nu == nd then {
            ratio = uf / df
        }
        q = ratio as integer
        if q > 9 then { q = 9 }
        if q < 0 then { q = 0 }
    }
    if q == 0 then {
        pb_mul_scalar_into(tmp1, den, 0)
    } else {
        pb_mul_scalar_into(tmp1, den, q)
    }
    while q > 0 and pb_compare(tmp1, tmp2) > 0 {
        pb_sub_into(tmp1, tmp1, den)
        q -= 1
    }
    if q == 0 then {
        pb_set_integer(tmp1, 0)
        // tmp2 is already the remainder
    } else {
        pb_sub_into(tmp2, tmp2, tmp1)
    }
    while q < 9 and pb_compare(tmp2, den) >= 0 {
        pb_sub_into(tmp2, tmp2, den)
        q += 1
    }
    // extract(4) equals extract(3) exactly when (remainder + num) < den.
    pb_add_into(tmp1, tmp2, num)
    if pb_compare(tmp1, den) < 0 then {
        return q
    }
    return -1
}

function main() {
    let n = argument_integer(1, 30)
    let mutable acc = PSigned(negative: false, limbs: [0])
    let mutable den: [integer] = [1]
    let mutable num: [integer] = [1]
    let mutable tmp1: [integer] = [0]
    let mutable tmp2: [integer] = [0]
    let mutable line = new_string_builder()

    let mutable i = 0
    let mutable k = 0
    while i < n {
        k += 1
        let k2 = k * 2 + 1
        pb_mul_scalar_into(tmp1, num, 2)
        psigned_add_positive(acc, tmp1)
        psigned_mul_scalar(acc, k2)
        pb_mul_scalar_into(den, den, k2)
        pb_mul_scalar_into(num, num, k)

        if psigned_compare_positive(acc, num) >= 0 then {
            let d = pb_extract_digit(num, acc.limbs, den, tmp1, tmp2)
            if d >= 0 then {
                line.append_integer(d)
                i += 1
                if i % 10 == 0 then {
                    line.append_char('\t')
                    line.append_char(':')
                    line.append_integer(i)
                    print(line.to_string())
                    line.clear()
                }
                pb_mul_scalar_into(tmp1, den, d)
                psigned_sub_positive(acc, tmp1)
                psigned_mul_scalar(acc, 10)
                pb_mul_scalar_into(num, num, 10)
            }
        }
    }
    if line.length() > 0 then {
        line.append_char('\t')
        line.append_char(':')
        line.append_integer(i)
        print(line.to_string())
    }
}
