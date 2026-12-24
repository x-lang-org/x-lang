import bigint
import bigintx
import testing
function main() {
    let a = bigint.from_integer(12)
    let b = bigint.from_integer(10)
    testing.equal(bigint.to_string(bigintx.and(a, b)), "8")
    testing.equal(bigint.to_string(bigintx.or(a, b)), "14")
    testing.equal(bigint.to_string(bigintx.xor(a, b)), "6")
    testing.equal(bigint.to_string(bigintx.and_not(a, b)), "4")
    testing.equal(bigint.to_string(bigintx.set_bit(bigint.from_integer(8), 1, 1)), "10")
    testing.is_true(bigintx.probably_prime(bigint.from_integer(97)))
    testing.is_false(bigintx.probably_prime(bigint.from_integer(91)))
    testing.equal(bigintx.jacobi(bigint.from_integer(5), bigint.from_integer(7)), -1)
    testing.equal(bigint.to_string(bigintx.and(a, b)), "8")
    print("bigintx ok")
    extra()
}
function extra() {
    let a = bigint.from_integer(-7)
    let b = bigint.from_integer(3)
    let dm = bigintx.euclid_divmod(a, b)
    let (q, r) = dm
    testing.equal(bigint.to_string(q), "-3")
    testing.equal(bigint.to_string(r), "2")
    testing.equal(bigint.to_string(bigintx.euclid_mod(a, b)), "2")
    testing.equal(bigint.to_string(bigintx.rem(a, b)), "-1")
    let g = bigintx.gcd_ext(bigint.from_integer(12), bigint.from_integer(18))
    testing.equal(bigint.to_string(g.g), "6")
    testing.equal(bigint.to_string(g.x), "-1")
    testing.equal(bigint.to_string(g.y), "1")
    let e = bigintx.exp(bigint.from_integer(2), bigint.from_integer(10), Option.none)
    when e is {
        Option.some(value: v) => { testing.equal(bigint.to_string(v), "1024") }
        Option.none => { testing.is_true(false) }
    }
    let e2 = bigintx.exp(bigint.from_integer(2), bigint.from_integer(10), Option.some(value: bigint.from_integer(1000)))
    when e2 is {
        Option.some(value: v) => { testing.equal(bigint.to_string(v), "24") }
        Option.none => { testing.is_true(false) }
    }
    let digits = bigintx.append([], bigint.from_integer(123), 10)
    testing.equal(digits.length(), 3)
    testing.equal(digits[0], 49)
    let parts = bigintx.euclid_divmod(bigint.from_integer(7), bigint.from_integer(-3))
    let (q2, r2) = parts
    testing.equal(bigint.to_string(q2), "-2")
    testing.equal(bigint.to_string(r2), "1")
    print("bigintx extra ok")
}
