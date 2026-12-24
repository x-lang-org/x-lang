import testing
import zigmathapi
import bigint
function main() {
    testing.is_true(zigmathapi.approx_eq_abs(1.0, 1.001, 0.01))
    testing.is_true(zigmathapi.approx_eq_rel(1000.0, 1001.0, 0.01))
    testing.equal(zigmathapi.gcd(48, 18), 6)
    testing.equal(zigmathapi.lcm(21, 6), 42)
    testing.equal(zigmathapi.div_floor(-7, 3), -3)
    testing.equal(zigmathapi.div_ceil(7, 3), 3)
    testing.equal(zigmathapi.floor_power_of_two(100), 64)
    testing.equal(zigmathapi.ceil_power_of_two(100), 128)
    testing.equal(zigmathapi.log2_int(1024), 10)
    when zigmathapi.add(9223372036854775807, 1) is {
        Result.ok(value: v) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.is_true(e.code == 0) }
    }
    let a = bigint.from_integer(-7)
    let b = bigint.from_integer(3)
    testing.equal(bigint.to_string(zigmathapi.big_div_floor(a, b)), "-3")
    testing.equal(bigint.to_string(zigmathapi.big_div_ceil(a, b)), "-2")
    testing.equal(zigmathapi.big_clz(bigint.from_integer(1)), 63)
    testing.equal(zigmathapi.big_clz(bigint.from_integer(0)), 64)
    testing.equal(zigmathapi.big_bit_count_twos_comp(bigint.from_integer(1), true), 2)
    testing.equal(zigmathapi.big_bit_count_twos_comp(bigint.from_integer(1), false), 1)
    testing.equal(bigint.to_string(zigmathapi.big_bit_not_wrap(bigint.from_integer(0), 8)), "255")
    testing.equal(bigint.to_string(zigmathapi.big_bit_reverse(bigint.from_integer(1), 8)), "128")
    testing.equal(bigint.to_string(zigmathapi.big_byte_swap(bigint.from_integer(258), 2)), "513")
    print("zigmathapi probe ok")
}
