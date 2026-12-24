import collections
import coll2x
import f128x
import f16x
import int128
import mem3x
import os
import os3x
import rc
import rc2x
import strings
import testing

function main() {
    // f16x next_up/next_down around +/-0 (negative zero must not become NaN).
    testing.equal(f16x.to_bits(f16x.next_up(f16x.from_bits(32768))), 1)
    testing.equal(f16x.to_bits(f16x.next_up(f16x.from_bits(0))), 1)
    testing.equal(f16x.to_bits(f16x.next_down(f16x.from_bits(0))), 32769)
    testing.is_false(f16x.is_nan(f16x.next_up(f16x.from_bits(32768))))

    // f128x Euclidean division and signed-zero-preserving negation/subtraction.
    let neg_zero = f128x.neg(f128x.zero())
    testing.is_true(f128x.is_sign_negative(neg_zero), "neg(+0.0) should be -0.0")
    testing.is_false(f128x.is_sign_negative(f128x.neg(neg_zero)), "neg(-0.0) should be +0.0")
    testing.is_false(f128x.is_sign_negative(f128x.abs(neg_zero)), "abs(-0.0) should be +0.0")
    testing.equal(f128x.to_float(f128x.div_euclid(f128x.from_float(-7.0), f128x.from_float(3.0))), -3.0)
    testing.equal(f128x.to_float(f128x.div_euclid(f128x.from_float(7.0), f128x.from_float(-3.0))), -2.0)
    testing.equal(f128x.to_float(f128x.div_euclid(f128x.from_float(-7.0), f128x.from_float(-3.0))), 3.0)
    testing.equal(f128x.to_float(f128x.rem_euclid(f128x.from_float(-7.0), f128x.from_float(3.0))), 2.0)
    testing.equal(f128x.to_float(f128x.rem_euclid(f128x.from_float(7.0), f128x.from_float(-3.0))), 1.0)
    testing.equal(f128x.to_float(f128x.rem_euclid(f128x.from_float(-7.0), f128x.from_float(-3.0))), 2.0)

    // int128 signed checked multiplication, next power of two, saturation, and
    // truncating signed division/remainder semantics.
    when int128.checked_mul(int128.from_i64(2), int128.from_i64(-1), true) is {
        Option.some(value: v) => { testing.equal(int128.to_string_signed(v), "-2") }
        Option.none => { testing.fail("checked_mul 2 * -1 should succeed") }
    }
    when int128.checked_mul(int128.from_i64(-1), int128.from_i64(-1), true) is {
        Option.some(value: v) => { testing.equal(int128.to_string_signed(v), "1") }
        Option.none => { testing.fail("checked_mul -1 * -1 should succeed") }
    }
    testing.equal(int128.to_string(int128.next_power_of_two(int128.from_u64(5))), "8")
    when int128.checked_next_power_of_two(int128.from_u64(5)) is {
        Option.some(value: v) => { testing.equal(int128.to_string(v), "8") }
        Option.none => { testing.fail("checked_next_power_of_two(5) should succeed") }
    }
    testing.is_none(int128.checked_next_power_of_two(int128.max()))

    testing.equal(int128.to_string(int128.saturating_sub(int128.zero(), int128.one(), false)), "0")
    testing.equal(int128.to_string(int128.saturating_add(int128.max(), int128.one(), false)),
        int128.to_string(int128.max()))
    testing.equal(int128.to_string(int128.saturating_add(int128.max_signed(), int128.one(), true)),
        int128.to_string(int128.max_signed()))
    testing.equal(int128.to_string(int128.saturating_sub(int128.max_signed(), int128.from_i64(-1), true)),
        int128.to_string(int128.max_signed()))
    testing.equal(int128.to_string(int128.saturating_mul(int128.max(), int128.from_u64(2), false)),
        int128.to_string(int128.max()))
    testing.equal(int128.to_string(int128.saturating_mul(int128.min(), int128.from_i64(-1), true)),
        int128.to_string(int128.max_signed()))

    when int128.checked_div(int128.from_i64(-7), int128.from_i64(3), true) is {
        Option.some(value: q) => { testing.equal(int128.to_string_signed(q), "-2") }
        Option.none => { testing.fail("checked_div -7 / 3 should succeed") }
    }
    when int128.checked_rem(int128.from_i64(-7), int128.from_i64(3), true) is {
        Option.some(value: r) => { testing.equal(int128.to_string_signed(r), "-1") }
        Option.none => { testing.fail("checked_rem -7 % 3 should succeed") }
    }
    when int128.checked_div(int128.from_i64(7), int128.from_i64(-3), true) is {
        Option.some(value: q) => { testing.equal(int128.to_string_signed(q), "-2") }
        Option.none => { testing.fail("checked_div 7 / -3 should succeed") }
    }
    when int128.checked_rem(int128.from_i64(7), int128.from_i64(-3), true) is {
        Option.some(value: r) => { testing.equal(int128.to_string_signed(r), "1") }
        Option.none => { testing.fail("checked_rem 7 % -3 should succeed") }
    }
    when int128.checked_div(int128.from_i64(-7), int128.from_i64(-3), true) is {
        Option.some(value: q) => { testing.equal(int128.to_string_signed(q), "2") }
        Option.none => { testing.fail("checked_div -7 / -3 should succeed") }
    }
    when int128.checked_rem(int128.from_i64(-7), int128.from_i64(-3), true) is {
        Option.some(value: r) => { testing.equal(int128.to_string_signed(r), "-1") }
        Option.none => { testing.fail("checked_rem -7 % -3 should succeed") }
    }
    testing.equal(int128.to_string_signed(int128.wrapping_div(int128.from_i64(-7), int128.from_i64(3), true)), "-2")
    testing.equal(int128.to_string_signed(int128.wrapping_rem(int128.from_i64(7), int128.from_i64(-3), true)), "1")
    let (ov_q, ov_flag) = int128.overflowing_div(int128.from_i64(-7), int128.from_i64(3), true)
    testing.is_false(ov_flag)
    testing.equal(int128.to_string_signed(ov_q), "-2")
    let (ov_r, ovr_flag) = int128.overflowing_rem(int128.from_i64(7), int128.from_i64(-3), true)
    testing.is_false(ovr_flag)
    testing.equal(int128.to_string_signed(ov_r), "1")
    testing.equal(int128.to_string_signed(int128.saturating_div(int128.from_i64(-7), int128.from_i64(3))), "-2")
    testing.equal(int128.to_string_signed(int128.div_floor_signed(int128.from_i64(7), int128.from_i64(-3))), "-3")
    testing.equal(int128.to_string_signed(int128.div_floor_signed(int128.from_i64(-7), int128.from_i64(3))), "-3")
    when int128.checked_div_euclid(int128.from_i64(-7), int128.from_i64(3)) is {
        Option.some(value: q) => { testing.equal(int128.to_string_signed(q), "-3") }
        Option.none => { testing.fail("checked_div_euclid should succeed") }
    }
    when int128.checked_rem_euclid(int128.from_i64(-7), int128.from_i64(3)) is {
        Option.some(value: r) => { testing.equal(int128.to_string_signed(r), "2") }
        Option.none => { testing.fail("checked_rem_euclid should succeed") }
    }
    let (rem_euclid_min, rem_euclid_overflow) =
        int128.overflowing_rem_euclid(int128.min(), int128.from_i64(-1))
    testing.is_true(rem_euclid_overflow)
    testing.equal(int128.to_string(rem_euclid_min), "0")

    // coll2x Rust-compatible swap_remove_front and max-heap pop.
    let d = collections.deque_from_list([1, 2, 3, 4])
    when coll2x.deque_swap_remove_front(d, 2) is {
        Option.some(value: removed) => { testing.equal(removed, 3) }
        Option.none => { testing.fail("swap_remove_front returned none") }
    }
    testing.equal(d.items.length(), 3)
    testing.equal(d.items[0], 2)
    testing.equal(d.items[1], 1)
    testing.equal(d.items[2], 4)
    let d0 = collections.deque_from_list([10, 20, 30])
    when coll2x.deque_swap_remove_front(d0, 0) is {
        Option.some(value: removed) => { testing.equal(removed, 10) }
        Option.none => { testing.fail("swap_remove_front(0) returned none") }
    }
    testing.equal(d0.items.length(), 2)
    testing.equal(d0.items[0], 20)
    testing.equal(d0.items[1], 30)

    let heap = BinaryHeapPeekMut(items: [9, 7, 8, 3, 5, 6, 4])
    when coll2x.heap_peekmut_pop(heap) is {
        Option.some(value: top) => { testing.equal(top, 9) }
        Option.none => { testing.fail("heap_peekmut_pop returned none") }
    }
    testing.equal(heap.items.length(), 6)
    testing.equal(heap.items[0], 8)
    testing.equal(heap.items[1], 7)
    testing.equal(heap.items[2], 6)
    let empty_heap = BinaryHeapPeekMut(items: [])
    testing.is_none(coll2x.heap_peekmut_pop(empty_heap))

    // os3x POSIX readonly mode bits and XDG/data-home resolution.
    let perms = os3x.permissions_from_mode(438)
    testing.is_false(os3x.permissions_readonly(perms))
    os3x.permissions_set_readonly(perms, true)
    testing.equal(os3x.permissions_mode(perms), 292)
    testing.is_true(os3x.permissions_readonly(perms))
    os3x.permissions_set_readonly(perms, false)
    testing.equal(os3x.permissions_mode(perms), 438)
    testing.is_false(os3x.permissions_readonly(perms))
    testing.is_true(os3x.permissions_readonly(os3x.permissions_from_mode(292)))

    let mutable data_env = "XDG_DATA_HOME"
    if os.is_windows() then { data_env = "APPDATA" }
    let saved_env = os.environment(data_env)
    when os.set_environment(data_env, "x-lang-data-home-test") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when os3x.data_home_dir() is {
        Result.ok(value: resolved) => { testing.equal(resolved, "x-lang-data-home-test") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    os.remove_environment(data_env)
    when os3x.data_home_dir() is {
        Result.ok(value: fallback) => {
            testing.is_true(fallback.length() > 0)
            let mutable suffix = "share"
            if os.is_windows() then { suffix = "Roaming" }
            testing.is_true(strings.ends_with(fallback, suffix), "data_home_dir fallback path")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when saved_env is {
        Option.some(value: old_value) => {
            when os.set_environment(data_env, old_value) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Option.none => { }
    }

    // mem3x Assume::and combines assumption flags with bitwise OR.
    let align = mem3x.assume_alignment()
    let safety = mem3x.assume_safety()
    let combined = mem3x.assume_and(align, safety)
    testing.equal(combined.flags, 5)
    testing.equal(mem3x.assume_and(align, mem3x.assume_nothing()).flags, 1)
    testing.equal(mem3x.assume_but_not(combined, safety).flags, 1)

    // rc2x strong-count decrements must not underflow below zero.
    let arc = rc2x.arc_new_in(7)
    testing.equal(rc.arc_strong_count(arc), 1)
    testing.equal(rc2x.arc_increment_strong_count(arc), 2)
    testing.equal(rc.arc_strong_count(arc), 2)
    testing.equal(rc2x.arc_decrement_strong_count(arc), 1)
    testing.equal(rc2x.arc_decrement_strong_count(arc), 0)
    testing.equal(rc2x.arc_decrement_strong_count(arc), 0)
    let rc_handle = rc2x.rc_new_in(9)
    testing.equal(rc.strong_count(rc_handle), 1)
    testing.equal(rc2x.rc_increment_strong_count(rc_handle), 2)
    testing.equal(rc2x.rc_decrement_strong_count(rc_handle), 1)
    testing.equal(rc2x.rc_decrement_strong_count(rc_handle), 0)
    testing.equal(rc2x.rc_decrement_strong_count(rc_handle), 0)

    print("compat rust2 fixes ok")
}
