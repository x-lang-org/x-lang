import testing
import zigct

function main() {
    testing.equal(zigct.abs(-5), 5)
    testing.equal(zigct.bswap16(0x1234), 0x3412)
    testing.equal(zigct.bswap32(0x12345678), 0x78563412)
    testing.equal(zigct.clz(1), 63)
    testing.equal(zigct.popcount(7), 3)
    testing.equal(zigct.ceilf(1.2), 2.0)
    testing.is_true(zigct.isnan(zigct.nanf()))
    testing.is_true(zigct.isinf(zigct.inff()))
    testing.equal(zigct.strlen("hello"), 5)
    testing.equal(zigct.f_suffix(), "f")
    let (overflowed, result) = zigct.add_overflow(limits_max_test(), 1)
    testing.is_true(overflowed)
    testing.equal(result, -limits_max_test() - 1)
    print("zigct ok")
}

function limits_max_test() -> integer {
    return 9223372036854775807
}
