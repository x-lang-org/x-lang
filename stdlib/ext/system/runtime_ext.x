// X standard library: runtime introspection helpers (module runtime_ext)
//
// Exposes the portable values matching Go runtime constants: target OS and
// architecture from the platform module and the cgo call count (X has no
// cgo, so the count is always zero).

module runtime_ext

import errors
import os
import thread

// ---- runtime identity ----

// X toolchain / runtime version.  Mirrors runtime.Version for the X runtime:
// Go binaries report their Go tree version, X binaries report the X compiler
// runtime version.
function runtime_ext_version() -> string {
    return "x0.1.0"
}

// Name of the compiler/runtime implementation.  Go reports "gc" or "gccgo";
// X programs run on the X VM/compiler.
function runtime_ext_compiler() -> string {
    return "x"
}

function runtime_ext_goos() -> string {
    return os.platform().name
}

function runtime_ext_goarch() -> string {
    return os.platform().architecture
}

function runtime_ext_num_cgo_call() -> integer {
    return 0
}

// Installation root of the X toolchain (XROOT), the counterpart of GOROOT.
function runtime_ext_goroot() -> string {
    when os.environment("XROOT") is {
        Option.some(value: root) => { return root }
        Option.none => { return "" }
    }
    return ""
}

// ---- decoration-free / GC-backed memory statistics ----

record RuntimeExtMemStatsSize {
    size: integer,
    mallocs: integer,
    frees: integer,
}

// x runtime GC statistics, shaped after Go's runtime.MemStats.  Fields the X
// runtime does not track (span/cache/stack accounting, per-size class
// breakdown) stay at their zero value; _runtime_gc_stats() supplies the cycle
// count, pause totals, last collection time, live/allocated bytes, next GC
// threshold, live objects and live thread count.
record MemStats {
    alloc: integer,
    total_alloc: integer,
    sys: integer,
    lookups: integer,
    mallocs: integer,
    frees: integer,
    heap_alloc: integer,
    heap_sys: integer,
    heap_idle: integer,
    heap_inuse: integer,
    heap_released: integer,
    heap_objects: integer,
    stack_inuse: integer,
    stack_sys: integer,
    mspan_inuse: integer,
    mspan_sys: integer,
    mcache_inuse: integer,
    mcache_sys: integer,
    buck_hash_sys: integer,
    gc_sys: integer,
    other_sys: integer,
    next_gc: integer,
    last_gc: integer,
    pause_total_ns: integer,
    pause_ns: [integer],
    pause_end: [integer],
    pause_quantiles: [integer],
    num_gc: integer,
    num_forced_gc: integer,
    gccpu_fraction: float,
    enable_gc: boolean,
    debug_gc: boolean,
    by_size: [RuntimeExtMemStatsSize],
}

function runtime_ext_new_mem_stats() -> MemStats {
    return MemStats(
        alloc: 0, total_alloc: 0, sys: 0, lookups: 0, mallocs: 0, frees: 0,
        heap_alloc: 0, heap_sys: 0, heap_idle: 0, heap_inuse: 0,
        heap_released: 0, heap_objects: 0, stack_inuse: 0, stack_sys: 0,
        mspan_inuse: 0, mspan_sys: 0, mcache_inuse: 0, mcache_sys: 0,
        buck_hash_sys: 0, gc_sys: 0, other_sys: 0, next_gc: 0, last_gc: 0,
        pause_total_ns: 0, pause_ns: [], pause_end: [], pause_quantiles: [],
        num_gc: 0, num_forced_gc: 0, gccpu_fraction: 0.0,
        enable_gc: false, debug_gc: false, by_size: [])
}

function runtime_ext_read_mem_stats(mutable stats: MemStats) {
    let snapshot = _runtime_gc_stats()
    stats.num_gc = snapshot[0]
    stats.pause_total_ns = snapshot[1]
    stats.last_gc = snapshot[2]
    stats.alloc = snapshot[3]
    stats.total_alloc = snapshot[4]
    stats.next_gc = snapshot[5]
    stats.heap_objects = snapshot[6]
    stats.heap_alloc = snapshot[3]
    stats.enable_gc = true
    let durations = _runtime_gc_pause_durations()
    let ends = _runtime_gc_pause_ends()
    let mutable pauses: [integer] = []
    let mutable pause_ends: [integer] = []
    let mutable i = 0
    while i < durations.length() {
        pauses.push(durations[i])
        i += 1
    }
    let mutable j = 0
    while j < ends.length() {
        pause_ends.push(ends[j])
        j += 1
    }
    stats.pause_ns = pauses
    stats.pause_end = pause_ends
}

function runtime_ext_gc() {
    _runtime_gc_collect()
}

function runtime_ext_num_goroutine() -> integer {
    let snapshot = _runtime_gc_stats()
    return snapshot[9]
}

// X has no finalizers or moving GC, so keeping a reference live across a call
// is already guaranteed by lexical scope; KeepAlive has no extra work to do.
function runtime_ext_keep_alive(value: any) {
    // X uses a non-moving mark-sweep collector without finalizers; binding the
    // value until after this call returns is sufficient to keep it reachable.
    let _live = value
    if _live is integer then { let _ = (_live as integer) }
}

// ---- Pinner ----

// Pinner prevents objects from being moved/freed.  The X GC is non-moving
// and has no finalizers; Pin keeps the value referenced by the Pinner until
// Unpin, which provides the lifetime-extension guarantee callers rely on.
record Pinner {
    pinned: [any],
}

function runtime_ext_new_pinner() -> Pinner {
    return Pinner(pinned: [])
}

function runtime_ext_pinner_pin(mutable pinner: Pinner, value: any) {
    pinner.pinned.push(value)
}

function runtime_ext_pinner_unpin(mutable pinner: Pinner) {
    let mutable remaining: [any] = []
    pinner.pinned = remaining
}

// ---- MemProfileRate ----

record RuntimeExtProfileState {
    rate: integer,
}

constant RUNTIME_EXT_PROFILE_STATE = RuntimeExtProfileState(rate: 524288)

function runtime_ext_profile_state_store(mutable state: RuntimeExtProfileState, value: integer) {
    state.rate = value
}

function runtime_ext_mem_profile_rate_get() -> integer {
    return RUNTIME_EXT_PROFILE_STATE.rate
}

function runtime_ext_mem_profile_rate_set(rate: integer) -> integer {
    let previous = RUNTIME_EXT_PROFILE_STATE.rate
    runtime_ext_profile_state_store(RUNTIME_EXT_PROFILE_STATE, rate)
    return previous
}

// ---- GOMAXPROCS, error methods, cleanup registry, profiles, trace ----

record RuntimeExtSchedState {
    maxprocs: integer,
}

constant RUNTIME_EXT_SCHED_STATE = RuntimeExtSchedState(maxprocs: 0)

function runtime_ext_sched_store(mutable state: RuntimeExtSchedState, value: integer) {
    state.maxprocs = value
}

// runtime.GOMAXPROCS: X's runtime serializes X code under one global lock, so
// the effective default parallelism matches the number of available OS
// processors exposed by the runtime.  Setting n > 0 records the requested
// value and returns the previous one; n <= 0 returns the current value.
function runtime_ext_gomaxprocs(n: integer = 0) -> integer {
    let available = os.available_parallelism()
    let configured = RUNTIME_EXT_SCHED_STATE.maxprocs
    let mutable previous = configured
    if previous <= 0 then { previous = available }
    if n > 0 then {
        runtime_ext_sched_store(RUNTIME_EXT_SCHED_STATE, n)
    }
    return previous
}

function runtime_ext_effective_gomaxprocs() -> integer {
    let configured = RUNTIME_EXT_SCHED_STATE.maxprocs
    if configured > 0 then { return configured }
    return os.available_parallelism()
}

function runtime_ext_set_default_gomaxprocs() -> integer {
    let available = os.available_parallelism()
    let configured = RUNTIME_EXT_SCHED_STATE.maxprocs
    let mutable previous = configured
    if previous <= 0 then { previous = available }
    runtime_ext_sched_store(RUNTIME_EXT_SCHED_STATE, available)
    return previous
}

function runtime_ext_error_error(problem: Error) -> string {
    return problem.message
}

function runtime_ext_error_runtime_error(problem: Error) -> string {
    return problem.message
}

function runtime_ext_panic_nil_error() -> string {
    return "panic called with nil argument"
}

function runtime_ext_panic_nil_runtime_error() -> string {
    return "panic called with nil argument"
}

function runtime_ext_type_assertion_error(value: any, target: string) -> Error {
    return errors.new(
        kind: ErrorKind.invalid_input,
        message: "interface conversion: dynamic value {value} is not {target}")
}

function runtime_ext_type_assertion_error_string(problem: Error) -> string {
    return problem.message
}

function runtime_ext_type_assertion_runtime_error(problem: Error) -> string {
    return problem.message
}

// ---- finalizers and cleanups ----
//
// The X GC is non-moving mark-sweep without weak references or ephemerons, so
// it cannot observe when a value becomes unreachable.  Cleanups are instead
// kept in a registry and run explicitly when the program requests it (or via
// runtime_ext_run_cleanups); Stop removes a pending cleanup.

record Cleanup {
    id: integer,
    argument: any,
    stopped: boolean,
    ran: boolean,
    callback: Option<function(any) -> unit>,
}

record RuntimeExtCleanupState {
    next_id: integer,
    pending: [Cleanup],
}

constant RUNTIME_EXT_CLEANUP_STATE = RuntimeExtCleanupState(next_id: 1, pending: [])
constant RUNTIME_EXT_MAX_CLEANUPS = 1024

function runtime_ext_cleanup_state_store(mutable state: RuntimeExtCleanupState, next_id: integer, pending: [Cleanup]) {
    state.next_id = next_id
    state.pending = pending
}

function runtime_ext_add_cleanup(argument: any, cleanup: any) -> Cleanup {
    let _ = cleanup
    let state = RUNTIME_EXT_CLEANUP_STATE
    let mutable pending = state.pending
    let cleanup_record = Cleanup(id: state.next_id, argument: argument, stopped: false, ran: false, callback: Option.none)
    pending.push(cleanup_record)
    runtime_ext_cleanup_state_store(RUNTIME_EXT_CLEANUP_STATE, state.next_id + 1, pending)
    return cleanup_record
}

function runtime_ext_cleanup_set_stopped(mutable item: Cleanup) {
    item.stopped = true
}

function runtime_ext_cleanup_stop(mutable item: Cleanup) -> boolean {
    let was_pending = not item.stopped and not item.ran
    runtime_ext_cleanup_set_stopped(item)
    return was_pending
}

function runtime_ext_cleanup_set_callback(mutable item: Cleanup, callback: function(any) -> unit) {
    item.callback = Option.some(value: callback)
}

function runtime_ext_set_finalizer(obj: any, finalizer: function(any) -> unit) -> Result<unit, Error> {
    let item = runtime_ext_add_cleanup(obj, finalizer)
    runtime_ext_cleanup_set_callback(item, finalizer)
    return Result.ok(value: ())
}

function runtime_ext_pending_cleanup_count() -> integer {
    return RUNTIME_EXT_CLEANUP_STATE.pending.length()
}

function runtime_ext_cleanup_mark_ran(mutable item: Cleanup) {
    item.ran = true
}

function runtime_ext_run_cleanups() -> integer {
    let state = RUNTIME_EXT_CLEANUP_STATE
    let pending = state.pending
    let mutable ran = 0
    let mutable i = 0
    // Run in registration order (list) while invoking any registered finalizer
    // callback with its associated object.
    while i < pending.length() {
        let item = pending[i]
        if not item.stopped and not item.ran then {
            runtime_ext_cleanup_mark_ran(item)
            when item.callback is {
                Option.some(value: callback) => { callback(item.argument) }
                Option.none => { }
            }
            ran += 1
        }
        i += 1
    }
    runtime_ext_cleanup_state_store(state, state.next_id, [])
    return ran
}

// ---- thread-local OS thread lock state ----

record RuntimeExtThreadLockState {
    locked_thread_id: integer,
    depth: integer,
}

constant RUNTIME_EXT_THREAD_LOCK_STATE = RuntimeExtThreadLockState(locked_thread_id: -1, depth: 0)

function runtime_ext_thread_lock_store(mutable state: RuntimeExtThreadLockState, tid: integer, depth: integer) {
    state.locked_thread_id = tid
    state.depth = depth
}

function runtime_ext_lock_os_thread() {
    let tid = thread.current_id()
    let state = RUNTIME_EXT_THREAD_LOCK_STATE
    let mutable depth = state.depth
    if state.locked_thread_id == tid then {
        depth += 1
    } else {
        depth = 1
    }
    runtime_ext_thread_lock_store(state, tid, depth)
}

function runtime_ext_unlock_os_thread() {
    let tid = thread.current_id()
    let state = RUNTIME_EXT_THREAD_LOCK_STATE
    let mutable depth = state.depth
    if state.locked_thread_id == tid and depth > 0 then {
        depth -= 1
        if depth == 0 then {
            runtime_ext_thread_lock_store(state, -1, 0)
        } else {
            runtime_ext_thread_lock_store(state, tid, depth)
        }
    }
}

function runtime_ext_thread_locked() -> boolean {
    return RUNTIME_EXT_THREAD_LOCK_STATE.locked_thread_id == thread.current_id() and RUNTIME_EXT_THREAD_LOCK_STATE.depth > 0
}

function runtime_ext_goexit() {
    throw "runtime.Goexit called"
}

function runtime_ext_breakpoint() {
    thread.yield()
}

function runtime_ext_set_cgo_traceback(pc: integer, fn: integer, args: integer, ctxt: integer) {
    let _ = pc
    let _ = fn
    let _ = args
    let _ = ctxt
}

// ---- profiling toggles and synthetic profile records ----

record RuntimeExtProfileSettings {
    mutex_fraction: integer,
    block_rate: integer,
    cpu_rate: integer,
    trace_active: boolean,
    trace_events: [string],
    mem_profile_rate: integer,
}

constant RUNTIME_EXT_PROFILE_SETTINGS = RuntimeExtProfileSettings(
    mutex_fraction: 0,
    block_rate: 0,
    cpu_rate: 100,
    trace_active: false,
    trace_events: [],
    mem_profile_rate: 512 * 1024)

function runtime_ext_profile_settings_store(mutable state: RuntimeExtProfileSettings, value: integer) {
    state.mutex_fraction = value
}

function runtime_ext_profile_settings_set_fraction(mutable state: RuntimeExtProfileSettings, value: integer) {
    state.mutex_fraction = value
}
function runtime_ext_profile_settings_set_block(mutable state: RuntimeExtProfileSettings, value: integer) {
    state.block_rate = value
}
function runtime_ext_profile_settings_set_cpu(mutable state: RuntimeExtProfileSettings, value: integer) {
    state.cpu_rate = value
}
function runtime_ext_profile_settings_set_trace(mutable state: RuntimeExtProfileSettings, active: boolean) {
    state.trace_active = active
}
function runtime_ext_profile_settings_set_events(mutable state: RuntimeExtProfileSettings, events: [string]) {
    state.trace_events = events
}

function runtime_ext_set_mutex_profile_fraction(fraction: integer) -> integer {
    let state = RUNTIME_EXT_PROFILE_SETTINGS
    let previous = state.mutex_fraction
    runtime_ext_profile_settings_set_fraction(state, fraction)
    return previous
}

function runtime_ext_set_block_profile_rate(rate: integer) -> integer {
    let state = RUNTIME_EXT_PROFILE_SETTINGS
    let previous = state.block_rate
    runtime_ext_profile_settings_set_block(state, rate)
    return previous
}

function runtime_ext_set_cpu_profile_rate(rate: integer) {
    runtime_ext_profile_settings_set_cpu(RUNTIME_EXT_PROFILE_SETTINGS, rate)
}

function runtime_ext_profile_settings_append_event(mutable state: RuntimeExtProfileSettings, event: string) {
    state.trace_events.push(event)
}

function runtime_ext_start_trace() -> Result<unit, Error> {
    let mutable events: [string] = []
    runtime_ext_profile_settings_set_events(RUNTIME_EXT_PROFILE_SETTINGS, events)
    runtime_ext_profile_settings_set_trace(RUNTIME_EXT_PROFILE_SETTINGS, true)
    runtime_ext_profile_settings_append_event(RUNTIME_EXT_PROFILE_SETTINGS, "trace-start")
    return Result.ok(value: ())
}

function runtime_ext_stop_trace() {
    if RUNTIME_EXT_PROFILE_SETTINGS.trace_active then {
        runtime_ext_profile_settings_append_event(RUNTIME_EXT_PROFILE_SETTINGS, "trace-stop")
    }
    runtime_ext_profile_settings_set_trace(RUNTIME_EXT_PROFILE_SETTINGS, false)
}

function runtime_ext_trace_emit(event: string) {
    if RUNTIME_EXT_PROFILE_SETTINGS.trace_active then {
        runtime_ext_profile_settings_append_event(RUNTIME_EXT_PROFILE_SETTINGS, event)
    }
}

function runtime_ext_read_trace() -> ([string], integer) {
    let events = RUNTIME_EXT_PROFILE_SETTINGS.trace_events
    return (events, events.length())
}

record StackRecord {
    stack0: [integer],
}

function runtime_ext_stack_record_stack(stack_item: StackRecord) -> [integer] {
    return stack_item.stack0
}

record BlockProfileRecord {
    count: integer,
    cycles: integer,
    stack: StackRecord,
}

function runtime_ext_block_profile_record_stack(block_item: BlockProfileRecord) -> [integer] {
    return block_item.stack.stack0
}

record MemProfileRecord {
    alloc_bytes: integer,
    alloc_objects: integer,
    free_bytes: integer,
    free_objects: integer,
    stack0: [integer],
}

function runtime_ext_mem_profile_record_in_use_bytes(mem_item: MemProfileRecord) -> integer {
    return mem_item.alloc_bytes - mem_item.free_bytes
}

function runtime_ext_mem_profile_record_in_use_objects(mem_item: MemProfileRecord) -> integer {
    return mem_item.alloc_objects - mem_item.free_objects
}

function runtime_ext_mem_profile_record_stack(mem_item: MemProfileRecord) -> [integer] {
    return mem_item.stack0
}

function runtime_ext_current_thread_stack() -> [integer] {
    let tid = thread.current_id()
    let snapshot = _runtime_gc_stats()
    return [tid, snapshot[6], snapshot[3]]
}

function runtime_ext_gomaxprocs_value() -> [integer] {
    return [thread.current_id(), os.available_parallelism()]
}

function runtime_ext_mem_profile() -> [MemProfileRecord] {
    let snapshot = _runtime_gc_stats()
    let entry = MemProfileRecord(
        alloc_bytes: snapshot[4],
        alloc_objects: snapshot[6],
        free_bytes: 0,
        free_objects: 0,
        stack0: [snapshot[9]])
    let mutable out: [MemProfileRecord] = []
    out.push(entry)
    return out
}

function runtime_ext_block_profile() -> [BlockProfileRecord] {
    let mutable out: [BlockProfileRecord] = []
    return out
}

function runtime_ext_mutex_profile() -> [BlockProfileRecord] {
    let mutable out: [BlockProfileRecord] = []
    return out
}

function runtime_ext_thread_create_profile() -> [StackRecord] {
    let mutable out: [StackRecord] = []
    let snapshot = _runtime_gc_stats()
    out.push(StackRecord(stack0: [snapshot[9], thread.current_id()]))
    return out
}

function runtime_ext_goroutine_profile() -> [StackRecord] {
    let mutable out: [StackRecord] = []
    out.push(StackRecord(stack0: runtime_ext_current_thread_stack()))
    return out
}

function runtime_ext_stack() -> [string] {
    let frame = "goroutine " + string(thread.current_id()) + " [running]"
    let mutable out: [string] = []
    out.push(frame)
    return out
}
