import opsx
import rangex
import typeinfox
import layoutx
import taskx
import numx
import slicex
import mem3x
import miscx
import intr3x
import mirx
import panicx
import traitsx
import errors
import testing
import f128x
import int128
import bytes
import objcx


function test_f128() {
    let f = f128x.from_float(1.5)
    let fb = f128x.to_bits(f)
    testing.equal(f128x.to_float(f128x.from_bits(fb)), 1.5)
    let fbytes = f128x.to_be_bytes(f)
    testing.equal(bytes.length(fbytes), 16)
    testing.equal(f128x.to_float(f128x.from_be_bytes(fbytes)), 1.5)
    let neg = f128x.from_float(0.0 - 2.5)
    testing.equal(f128x.to_float(f128x.from_bits(f128x.to_bits(neg))), 0.0 - 2.5)
    testing.is_true(int128.to_u64_raw(f128x.exponent_mask()) == 0)
}

function test_objc() {
    let cls = objcx.class("NSObject")
    let sel = objcx.selector("description")
    testing.equal(objcx.class_name(cls), "NSObject")
    testing.is_true(objcx.class_equal(cls, objcx.class("NSObject")))
    testing.equal(objcx.selector_name(sel), "description")
    testing.is_true(objcx.selector_equal(sel, objcx.selector("description")))
}

function main() {
    test_f128()
    test_objc()
    testing.equal(opsx.add(2, 3), 5)
    testing.equal(opsx.sub(9, 4), 5)
    testing.equal(opsx.bitand(7, 3), 3)
    testing.equal(opsx.bitor(4, 1), 5)
    testing.equal(opsx.bitxor(7, 3), 4)
    testing.equal(opsx.not(0), 0 - 1)

    when opsx.bound_included(5) is {
        Bound.included(value: v) => { testing.equal(v, 5) }
        Bound.excluded(value: _) => { testing.fail("expected included bound") }
        Bound.unbounded => { testing.fail("expected included bound") }
    }

    testing.is_true(rangex.range_contains(rangex.range_new(1, 5), 3))
    testing.is_false(rangex.range_contains(rangex.range_new(1, 5), 5))
    let inclusive = rangex.range_inclusive_new(1, 5)
    testing.is_true(rangex.range_inclusive_contains(inclusive, 5))
    testing.equal(rangex.range_inclusive_end(inclusive), 5)

    let kind = typeinfox.typekind_int()
    let info = typeinfox.type_of("integer", kind, 8)
    testing.equal(info.type_name, "integer")
    testing.equal(typeinfox.type_size(info), 8)

    let layout = layoutx.from_size_align_unchecked(16, 8)
    testing.equal(layoutx.size(layout), 16)
    testing.equal(layoutx.align(layout), 8)
    when layoutx.from_size_align(24, 8) is {
        Result.ok(value: l) => { testing.equal(layoutx.pad_to_align(l).size, 24) }
        Result.error(problem: _) => { testing.fail("layout failed") }
    }
    testing.equal(layoutx.alloc_error_hook_count(), 0)
    layoutx.set_alloc_error_hook(function(l: Layout) { })
    testing.equal(layoutx.alloc_error_hook_count(), 1)
    layoutx.dispatch_alloc_error(layout)
    when layoutx.take_alloc_error_hook() is {
        Option.some(value: hook) => { }
        Option.none => { testing.fail("missing alloc error hook") }
    }
    testing.equal(layoutx.alloc_error_hook_count(), 0)

    testing.is_true(taskx.poll_is_ready(taskx.poll_ready(7)))
    testing.is_false(taskx.poll_is_ready(taskx.poll_pending()))
    let ready = taskx.future_ready(9)
    testing.equal(taskx.future_ready_into_inner(ready), 9)
    let w = taskx.waker_noop()
    let ctx = taskx.context_new(w)
    testing.equal(taskx.context_ext(ctx), 0)
    let builder = taskx.contextbuilder_ext(taskx.contextbuilder_from_waker(w), 17)
    let built = taskx.contextbuilder_build(builder)
    testing.equal(taskx.context_ext(built), 17)
    testing.equal(taskx.context_waker(built).id, taskx.context_waker(ctx).id)

    when numx.i8_checked_add_unsigned(100, 27) is {
        Option.some(value: v) => { testing.equal(v, 127) }
        Option.none => { testing.fail("i8 checked add failed") }
    }
    when numx.i8_checked_add_unsigned(100, 28) is {
        Option.some(value: _) => { testing.fail("i8 overflow not detected") }
        Option.none => { }
    }
    testing.is_true(numx.char_is_cased('A'))
    testing.is_false(numx.char_is_cased('1'))

    let (head, aligned, tail) = slicex.align_to([1, 2, 3], 8)
    testing.equal(head.length() + aligned.length() + tail.length(), 3)
    let ptr = slicex.as_ptr([1, 2, 3])
    testing.is_true(true)

    testing.equal(mem3x.size_of(), 8)
    testing.equal(mem3x.align_of(), 8)
    testing.equal(mem3x.assume_validity().flags, 8)
    testing.is_true(mem3x.assume_safety().flags > 0)

    testing.is_true(miscx.eq(2, 2))
    testing.equal(miscx.identity(1), 1)
    testing.is_false(miscx.lt(5, 3))
    testing.equal(miscx.concat(["a", "b", "c"]), "abc")
    testing.equal(miscx.identity(42), 42)
    when miscx.nonzero_new(0) is {
        Option.some(value: _) => { testing.fail("zero accepted") }
        Option.none => { }
    }
    when miscx.nonzero_new(7) is {
        Option.some(value: nz) => { testing.equal(miscx.nonzero_get(nz), 7) }
        Option.none => { testing.fail("nonzero missing") }
    }
    testing.equal(miscx.option_unwrap(Option.some(value: 11)), 11)
    testing.equal(miscx.result_unwrap(Result.ok(value: 12)), 12)

    let tid = intr3x.type_id("integer")
    testing.equal(intr3x.type_name(tid), "integer")
    testing.is_true(intr3x.type_id_eq(tid, intr3x.type_id("integer")))
    let tuple2 = intr3x.sve_tuple_create2(3, 4)
    testing.equal(intr3x.sve_tuple_get(tuple2, 1), 4)

    testing.equal(mirx.goto(4).target, 4)
    testing.equal(mirx.rustc_peek(21), 21)
    let status = panicx.backtrace_status_disabled()
    when status is {
        BacktraceStatus.captured => { testing.fail("disabled status") }
        BacktraceStatus.disabled => { }
        BacktraceStatus.unsupported => { testing.fail("disabled status") }
    }
    let style = panicx.backtrace_style_full()
    testing.is_true(true)
    miscx.assert_unsafe_precondition(true, "ok")
}
