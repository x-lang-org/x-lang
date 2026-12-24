// Tests for the audited compatibility helpers changed alongside runtime
// work: intr3x validity guards/deallocation, taskx noop waker, flagx default
// usage placeholder and zigiomore Writer vtable error semantics.

import bytes
import errors
import flagx
import intr3x
import taskx
import testing
import zigiomore

function expect_ok(result: Result<unit, Error>, what: string) {
    when result is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(what + ": " + e.message) }
    }
}

function main() {
    // intr3x validity guards: zero-argument form and caller-supplied condition.
    intr3x.assert_inhabited()
    intr3x.assert_inhabited(true)
    intr3x.assert_mem_uninitialized_valid()
    intr3x.assert_mem_uninitialized_valid(true)
    intr3x.assert_zero_valid()
    intr3x.assert_zero_valid(true)

    let mutable allocation = intr3x.const_allocate(16)
    testing.equal(bytes.length(allocation), 16, "const_allocate size")
    bytes.set(allocation, 0, 65)
    intr3x.const_deallocate(allocation)
    testing.is_true(bytes.is_empty(allocation), "const_deallocate clears observable length")
    testing.is_none(bytes.get(allocation, 0), "const_deallocate removes contents")

    // taskx noop waker callback: wake calls succeed without side effects.
    let noop = taskx.waker_noop()
    testing.equal(taskx.waker_data(noop), 0)
    testing.equal(taskx.waker_vtable(noop), 0)
    taskx.waker_wake(noop)
    taskx.waker_wake_by_ref(noop)
    let local_noop = taskx.local_waker_noop()
    taskx.local_waker_wake(local_noop)
    taskx.local_waker_wake_by_ref(local_noop)
    let raw = taskx.raw_waker_new(7, 9)
    let from_raw = taskx.waker_from_raw(raw)
    testing.equal(taskx.waker_data(from_raw), 7)
    testing.equal(taskx.waker_vtable(from_raw), 9)
    taskx.waker_wake(from_raw)
    taskx.future_async_drop(5)

    // flagx default usage callback is an intentional placeholder no-op.
    testing.is_false(flagx.usage_configured(), "flagx usage initially unset")
    let usage = flagx.usage_get()
    usage()
    let mutable flag_set = flagx.new("prog")
    testing.equal(flagx.name(flag_set), "prog")
    let set_usage = flag_set.usage
    set_usage()

    // zigiomore Writer vtable helpers map Zig errors deliberately.
    let mutable writer = zigiomore.buf_writer_init()
    let unimplemented = zigiomore.buf_writer_unimplemented_send_file(writer, 32)
    testing.is_true(errors.is_kind(unimplemented, ErrorKind.unsupported), "unimplemented send_file reports unsupported")
    let failing_drain = zigiomore.buf_writer_failing_drain(writer, bytes.new())
    testing.is_true(errors.is_kind(failing_drain, ErrorKind.io_failure), "failing drain reports io_failure")
    let failing_rebase = zigiomore.buf_writer_failing_rebase(writer)
    testing.is_true(errors.is_kind(failing_rebase, ErrorKind.io_failure), "failing rebase reports io_failure")
    let failing_send = zigiomore.buf_writer_failing_send_file(writer, 4)
    testing.is_true(errors.is_kind(failing_send, ErrorKind.io_failure), "failing send_file reports io_failure")

    zigiomore.buf_writer_send_file_reading(writer, bytes.from_string("abc"))
    let _ = zigiomore.buf_writer_send_file_reading_all(writer, bytes.from_string("def"))
    testing.is_true(bytes.equal(zigiomore.buf_writer_to_array_list(writer), bytes.from_string("abcdef")), "send_file_reading writes bytes")

    print("own_stub_audit_test ok")
}
