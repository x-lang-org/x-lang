import testing
import bytes
import bigint
import math
import zigtarget
import zigplatapi
import zigmathapi
import ziglinuxapi
import zigmathdecl

function expect_byte(data: Bytes, index: integer, expected: integer) {
    when bytes.get(data, index) is {
        Option.some(value: v) => { testing.equal(v, expected) }
        Option.none => { testing.is_true(false) }
    }
}

function main() {
    // zigtarget: feature-set equality is symmetric and ignores duplicate entries.
    testing.is_false(zigtarget.feature_set_eql(zigtarget.feature_set(["a", "a"]), zigtarget.feature_set(["a", "b"])))
    testing.is_false(zigtarget.feature_set_eql(zigtarget.feature_set(["a", "b"]), zigtarget.feature_set(["a", "a"])))
    testing.is_true(zigtarget.feature_set_eql(zigtarget.feature_set(["a", "a"]), zigtarget.feature_set(["a"])))
    testing.is_true(zigtarget.feature_set_eql(zigtarget.feature_set([]), zigtarget.feature_set([])))
    testing.is_false(zigtarget.feature_set_eql(zigtarget.feature_set([]), zigtarget.feature_set(["a"])))

    // zigtarget: unsigned parsing rejects signs, spaces and other non-digits.
    testing.equal(zigtarget.parse_uint("123"), 123)
    testing.equal(zigtarget.parse_uint("007"), 7)
    testing.equal(zigtarget.parse_uint("-5"), -1)
    testing.equal(zigtarget.parse_uint("+5"), -1)
    testing.equal(zigtarget.parse_uint("12a3"), -1)
    testing.equal(zigtarget.parse_uint("1 2"), -1)
    testing.equal(zigtarget.parse_uint(""), -1)

    // zigplatapi: wait-status classes are disjoint.
    testing.is_true(zigplatapi.w_ifexited(0))
    testing.is_false(zigplatapi.w_ifsignaled(0))
    testing.is_true(zigplatapi.w_ifstopped(127))
    testing.is_false(zigplatapi.w_ifsignaled(127))
    testing.is_true(zigplatapi.w_ifexited(128))
    testing.is_false(zigplatapi.w_ifsignaled(128))
    testing.is_true(zigplatapi.w_ifsignaled(9))
    testing.is_true(zigplatapi.w_ifsignaled(137))
    testing.is_true(zigplatapi.w_ifstopped((9 << 8) | 127))
    testing.is_false(zigplatapi.w_ifsignaled((9 << 8) | 127))
    testing.is_true(zigplatapi.w_ifcontinued(65535))
    testing.is_false(zigplatapi.w_ifsignaled(65535))

    // zigplatapi: Mach-O tentative symbols exclude N_STAB bits.
    testing.is_true(zigplatapi.macho_nlist_tentative(0))
    testing.is_false(zigplatapi.macho_nlist_tentative(224))
    testing.is_false(zigplatapi.macho_nlist_tentative(225))
    testing.is_false(zigplatapi.macho_nlist_tentative(2))
    testing.is_false(zigplatapi.macho_nlist_tentative(1))

    // zigplatapi: platform-exclusive IFPORT/IFWHT aliases share type bits.
    testing.is_true(zigplatapi.c_is_port(57344))
    testing.is_true(zigplatapi.c_is_wht(57344))
    testing.is_true(zigplatapi.c_is_port(57344 | 420))
    testing.is_false(zigplatapi.c_is_port(53248))
    testing.is_false(zigplatapi.c_is_wht(53248))
    testing.is_false(zigplatapi.c_is_port(0))

    // zigmathapi: big_pop_count counts binary set bits, not decimal '1' digits.
    testing.equal(zigmathapi.big_pop_count(bigint.from_integer(0)), 0)
    testing.equal(zigmathapi.big_pop_count(bigint.from_integer(1)), 1)
    testing.equal(zigmathapi.big_pop_count(bigint.from_integer(3)), 2)
    testing.equal(zigmathapi.big_pop_count(bigint.from_integer(7)), 3)
    testing.equal(zigmathapi.big_pop_count(bigint.from_integer(8)), 1)
    testing.equal(zigmathapi.big_pop_count(bigint.from_integer(10)), 2)
    testing.equal(zigmathapi.big_pop_count(bigint.from_integer(255)), 8)
    testing.equal(zigmathapi.big_pop_count(bigint.from_integer(256)), 1)
    testing.equal(zigmathapi.big_pop_count(bigint.from_integer(1023)), 10)
    testing.equal(zigmathapi.big_pop_count(bigint.from_integer(1111)), 6)
    testing.equal(zigmathapi.big_pop_count(bigint.from_integer(-7)), 3)
    let large = bigint.add(bigint.pow(bigint.from_integer(2), 100), bigint.from_integer(5))
    testing.equal(zigmathapi.big_pop_count(large), 3)

    // ziglinuxapi: sqe_prep applies opcode/args after copying a template prefix.
    let mutable template = bytes.new(64)
    bytes.append_byte_times(template, 255, 64)
    bytes.set(template, 0, 99)
    bytes.set(template, 1, 7)
    bytes.set(template, 4, 88)
    bytes.set(template, 28, 170)
    bytes.set(template, 63, 85)
    let prepared = ziglinuxapi.sqe_prep_nop(template, 287454020, 72623859790382856, 1, 287454020)
    when prepared is {
        Result.ok(value: data) => {
            testing.equal(bytes.length(data), 64)
            expect_byte(data, 0, 34)
            expect_byte(data, 1, 7)
            expect_byte(data, 2, 255)
            expect_byte(data, 4, 68)
            expect_byte(data, 7, 17)
            expect_byte(data, 8, 8)
            expect_byte(data, 15, 1)
            expect_byte(data, 16, 1)
            expect_byte(data, 23, 0)
            expect_byte(data, 24, 68)
            expect_byte(data, 27, 17)
            expect_byte(data, 28, 170)
            expect_byte(data, 32, 255)
            expect_byte(data, 63, 85)
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }

    // zigmathdecl: known scalar constants are restored as floats.
    testing.close_enough(zigmathdecl.PI, math.PI, 1.0e-15)
    testing.close_enough(zigmathdecl.E, math.E, 1.0e-15)
    testing.close_enough(zigmathdecl.LN2, math.LN2, 1.0e-15)
    testing.close_enough(zigmathdecl.LN10, math.LN10, 1.0e-15)
    testing.close_enough(zigmathdecl.LOG2E, math.LOG2E, 1.0e-15)
    testing.close_enough(zigmathdecl.LOG10E, math.LOG10E, 1.0e-15)
    testing.close_enough(zigmathdecl.PHI, math.PHI, 1.0e-15)
    testing.close_enough(zigmathdecl.TAU, math.TAU, 1.0e-15)
    testing.close_enough(zigmathdecl.SQRT2, math.SQRT2, 1.0e-15)
    testing.close_enough(zigmathdecl.SQRT1_2, math.SQRT1_2, 1.0e-15)
    testing.close_enough(zigmathdecl.TWO_SQRTPI, math.FRAC_2_SQRT_PI, 1.0e-15)
    testing.close_enough(zigmathdecl.RAD_PER_DEG, zigmathapi.degrees_to_radians(1.0), 1.0e-15)
    testing.close_enough(zigmathdecl.DEG_PER_RAD, zigmathapi.radians_to_degrees(1.0), 1.0e-15)

    print("compat zig fixes ok")
}
