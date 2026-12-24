import errors
import runtime_ext
import testing

function main() {
    testing.is_true(runtime_ext.goos().length() > 0)
    testing.is_true(runtime_ext.goarch().length() > 0)
    testing.equal(runtime_ext.num_cgo_call(), 0)
    testing.equal(runtime_ext.version(), "x0.1.0")
    testing.equal(runtime_ext.compiler(), "x")
    testing.is_true(runtime_ext.num_goroutine() >= 1)

    runtime_ext.gc()
    let mutable stats = runtime_ext.new_mem_stats()
    runtime_ext.read_mem_stats(stats)
    testing.is_true(stats.enable_gc)
    testing.is_true(stats.num_gc >= 0)
    testing.is_true(stats.alloc >= 0)
    testing.is_true(stats.heap_alloc == stats.alloc)
    testing.is_true(stats.total_alloc >= stats.alloc)
    testing.equal(stats.pause_ns.length(), stats.pause_end.length())

    runtime_ext.keep_alive("kept")
    let mutable pinner = runtime_ext.new_pinner()
    runtime_ext.pinner_pin(pinner, "object")
    testing.equal(pinner.pinned.length(), 1)
    runtime_ext.pinner_unpin(pinner)
    testing.equal(pinner.pinned.length(), 0)

    let previous = runtime_ext.mem_profile_rate_set(4096)
    testing.equal(runtime_ext.mem_profile_rate_get(), 4096)
    runtime_ext.mem_profile_rate_set(previous)
    testing.equal(runtime_ext.mem_profile_rate_get(), previous)
    // GOMAXPROCS and scheduler state
    let current_procs = runtime_ext.gomaxprocs()
    testing.is_true(current_procs >= 1)
    let mutable configured = runtime_ext.gomaxprocs(2)
    testing.equal(runtime_ext.effective_gomaxprocs(), 2)
    let back = runtime_ext.gomaxprocs(0)
    testing.equal(back, 2)
    let _ = runtime_ext.set_default_gomaxprocs()
    testing.is_true(runtime_ext.effective_gomaxprocs() >= 1)
    // error method helpers
    let sample_error = errors.new(kind: ErrorKind.invalid_input, message: "bad")
    testing.equal(runtime_ext.error_error(sample_error), "bad")
    testing.equal(runtime_ext.panic_nil_error(), "panic called with nil argument")
    let assertion_error = runtime_ext.type_assertion_error(5, "string")
    testing.is_true(assertion_error.message.length() > 0)
    // cleanups and finalizers
    let before_cleanups = runtime_ext.pending_cleanup_count()
    let item1 = runtime_ext.add_cleanup("a", "cb")
    let item2 = runtime_ext.add_cleanup("b", "cb")
    testing.equal(runtime_ext.pending_cleanup_count(), before_cleanups + 2)
    let mutable stop_me = item2
    testing.is_true(runtime_ext.cleanup_stop(stop_me))
    runtime_ext.set_finalizer("x", function (v: any) { let _ = v })
    testing.is_true(runtime_ext.run_cleanups() >= 2)
    testing.equal(runtime_ext.pending_cleanup_count(), 0)
    let _ = item1
    // thread lock state
    testing.is_false(runtime_ext.thread_locked())
    runtime_ext.lock_os_thread()
    runtime_ext.lock_os_thread()
    testing.is_true(runtime_ext.thread_locked())
    runtime_ext.unlock_os_thread()
    testing.is_true(runtime_ext.thread_locked())
    runtime_ext.unlock_os_thread()
    testing.is_false(runtime_ext.thread_locked())
    runtime_ext.breakpoint()
    runtime_ext.set_cgo_traceback(0, 0, 0, 0)
    // profiling toggles
    testing.equal(runtime_ext.set_mutex_profile_fraction(7), 0)
    testing.equal(runtime_ext.set_mutex_profile_fraction(0), 7)
    testing.equal(runtime_ext.set_block_profile_rate(3), 0)
    testing.equal(runtime_ext.set_block_profile_rate(0), 3)
    runtime_ext.set_cpu_profile_rate(100)
    testing.is_true(errors.is_ok(runtime_ext.start_trace()))
    runtime_ext.stop_trace()
    let (trace_events, trace_count) = runtime_ext.read_trace()
    testing.equal(trace_events.length(), trace_count)
    let mem_records = runtime_ext.mem_profile()
    testing.is_true(mem_records.length() >= 1)
    testing.is_true(runtime_ext.mem_profile_record_in_use_bytes(mem_records[0]) >= 0)
    testing.is_true(runtime_ext.mem_profile_record_in_use_objects(mem_records[0]) >= 0)
    testing.equal(runtime_ext.mem_profile_record_stack(mem_records[0]).length() >= 1, true)
    testing.equal(runtime_ext.block_profile().length(), 0)
    testing.equal(runtime_ext.mutex_profile().length(), 0)
    testing.is_true(runtime_ext.thread_create_profile().length() >= 1)
    let stack_records = runtime_ext.goroutine_profile()
    testing.is_true(stack_records.length() >= 1)
    testing.is_true(runtime_ext.stack_record_stack(stack_records[0]).length() >= 1)
    let block_record = BlockProfileRecord(count: 2, cycles: 3, stack: StackRecord(stack0: [4, 5]))
    testing.equal(runtime_ext.block_profile_record_stack(block_record).length(), 2)
    testing.is_true(runtime_ext.stack().length() >= 1)
    // Goexit throws
    let mutable goexit_caught = false
    try {
        runtime_ext.goexit()
    } catch problem: string {
        goexit_caught = true
    }
    testing.is_true(goexit_caught)
    print("runtime_ext ok")
}
