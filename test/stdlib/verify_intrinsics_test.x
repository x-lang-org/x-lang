import intrinsics
import strings
import testing

function main() {
    testing.equal(intrinsics.likely(5), 5)
    testing.equal(intrinsics.unlikely(6), 6)
    testing.equal(intrinsics.black_box(7), 7)
    testing.equal(intrinsics.black_box("text"), "text")
    testing.is_false(intrinsics.cold_path())
    testing.equal(intrinsics.select_unpredictable(true, 8, 9), 8)
    testing.equal(intrinsics.select_unpredictable(false, 8, 9), 9)
    testing.equal(intrinsics.float_to_int_unchecked(3.9), 3)
    testing.equal(intrinsics.float_to_int_unchecked(-2.9), -2)
    testing.is_true(intrinsics.raw_eq(4, 4))
    testing.is_false(intrinsics.raw_eq(4, 5))
    testing.is_true(intrinsics.raw_eq("x", "x"))
    testing.is_false(intrinsics.raw_eq("x", "y"))
    let loc = intrinsics.caller_location()
    testing.is_true(loc.length() > 0)
    testing.is_true(strings.contains(loc, "x_fn_") or strings.contains(loc, "<caller location unavailable>"))
    testing.is_true(intrinsics.ub_checks())
    testing.is_true(intrinsics.overflow_checks())
    testing.is_false(intrinsics.is_val_statically_known(1))
    intrinsics.assume(true)
    intrinsics.assume(1 == 1)
    intrinsics.assert_unchecked(true)
    intrinsics.prefetch_read_data(5)
    intrinsics.prefetch_read_instruction(5)
    intrinsics.prefetch_write_data(5)
    intrinsics.prefetch_write_instruction(5)
    intrinsics.nontemporal_store(5)
    intrinsics.breakpoint()
    when intrinsics.catch_unwind(function() -> integer { return 42 }) is {
        Result.ok(value: value) => { testing.equal(value, 42) }
        Result.error(problem: e) => { testing.fail("unexpected catch error: " + e) }
    }
    when intrinsics.catch_unwind(function() -> integer { throw "verify_intrinsics boom" }) is {
        Result.ok(value: value) => { testing.fail("expected caught throw, got " + string(value)) }
        Result.error(problem: p) => { testing.is_true(strings.contains(p, "boom")) }
    }
    print("verify_intrinsics ok")
}
