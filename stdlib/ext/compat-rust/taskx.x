// X standard library: task polling, wakers and ready/pending futures (module taskx)
//
// Poll<T>, Context, ContextBuilder, Waker, LocalWaker, RawWaker and the
// Ready/Pending/PollFn future types are real records/choices.  Waker wake
// operations invoke the stored closure, Context carries a Waker/LocalWaker
// plus extension data, and future helpers build/poll/join values.

module taskx

import errors

choice Poll<T> {
    ready(value: T),
    pending,
}

record Waker {
    callback: function() -> unit,
    data: integer,
    id: integer,
}

record LocalWaker {
    callback: function() -> unit,
    data: integer,
    id: integer,
}

record RawWaker {
    data: integer,
    vtable: integer,
}

record RawWakerVTable {
    clone_fn: integer,
    wake_fn: integer,
    wake_by_ref_fn: integer,
    drop_fn: integer,
}

record TaskContext {
    main_waker: Waker,
    local: LocalWaker,
    ext_value: integer,
}

record TaskContextBuilder {
    builder_waker: Waker,
    builder_local: LocalWaker,
    builder_ext: integer,
}

record ReadyFuture<T> {
    value: T,
}

record PendingFuture {
    marker: integer,
}

record PollFn {
    action: function() -> Poll<integer>,
}

// The noop waker's wake/wake_by_ref operation intentionally does nothing (the
// Rust std::task::Waker::noop contract): it only polls for readiness, so there
// is no executor notification to deliver.  It is also used as the placeholder
// callback created from raw parts, where the vtable id carries the identity.
function taskx_noop_callback() {
}

function taskx_waker_new(callback: function() -> unit, data: integer) -> Waker {
    return Waker(callback: callback, data: data, id: 1)
}

function taskx_waker_from_fn_ptr(callback: function() -> unit) -> Waker {
    return Waker(callback: callback, data: 0, id: 1)
}

function taskx_waker_from_raw(raw: RawWaker) -> Waker {
    return Waker(callback: taskx_noop_callback, data: raw.data, id: raw.vtable)
}

function taskx_waker_noop() -> Waker {
    return Waker(callback: taskx_noop_callback, data: 0, id: 0)
}

function taskx_waker_data(waker: Waker) -> integer { return waker.data }
function taskx_waker_vtable(waker: Waker) -> integer { return waker.id }
function taskx_waker_wake(waker: Waker) { let action = waker.callback
    action() }
function taskx_waker_wake_by_ref(waker: Waker) { let action = waker.callback
    action() }
function taskx_waker_will_wake(a: Waker, b: Waker) -> boolean {
    return a.id == b.id and a.data == b.data
}

function taskx_waker_fn(callback: function() -> unit) -> Waker {
    return taskx_waker_new(callback, 0)
}

function taskx_local_waker_new(callback: function() -> unit, data: integer) -> LocalWaker {
    return LocalWaker(callback: callback, data: data, id: 1)
}

function taskx_local_waker_from_fn_ptr(callback: function() -> unit) -> LocalWaker {
    return LocalWaker(callback: callback, data: 0, id: 1)
}

function taskx_local_waker_from_raw(raw: RawWaker) -> LocalWaker {
    return LocalWaker(callback: taskx_noop_callback, data: raw.data, id: raw.vtable)
}

function taskx_local_waker_noop() -> LocalWaker {
    return LocalWaker(callback: taskx_noop_callback, data: 0, id: 0)
}

function taskx_local_waker_data(waker: LocalWaker) -> integer { return waker.data }
function taskx_local_waker_vtable(waker: LocalWaker) -> integer { return waker.id }
function taskx_local_waker_wake(waker: LocalWaker) { let action = waker.callback
    action() }
function taskx_local_waker_wake_by_ref(waker: LocalWaker) { let action = waker.callback
    action() }
function taskx_local_waker_will_wake(a: LocalWaker, b: LocalWaker) -> boolean {
    return a.id == b.id and a.data == b.data
}

function taskx_local_waker_fn(callback: function() -> unit) -> LocalWaker {
    return taskx_local_waker_new(callback, 0)
}

function taskx_raw_waker_new(data: integer, vtable: integer) -> RawWaker {
    return RawWaker(data: data, vtable: vtable)
}

function taskx_raw_waker_data(raw: RawWaker) -> integer { return raw.data }
function taskx_raw_waker_vtable(raw: RawWaker) -> integer { return raw.vtable }

function taskx_raw_waker_vtable_new(clone_fn: integer, wake_fn: integer, wake_by_ref_fn: integer, drop_fn: integer) -> RawWakerVTable {
    return RawWakerVTable(clone_fn: clone_fn, wake_fn: wake_fn, wake_by_ref_fn: wake_by_ref_fn, drop_fn: drop_fn)
}

function taskx_context_new(waker: Waker) -> TaskContext {
    return TaskContext(main_waker: waker, local: taskx_local_waker_noop(), ext_value: 0)
}

function taskx_context_from_waker(waker: Waker) -> TaskContext {
    return taskx_context_new(waker)
}

function taskx_context_waker(context: TaskContext) -> Waker { return context.main_waker }
function taskx_context_local_waker(context: TaskContext) -> LocalWaker { return context.local }
function taskx_context_ext(context: TaskContext) -> integer { return context.ext_value }

function taskx_contextbuilder_new() -> TaskContextBuilder {
    return TaskContextBuilder(builder_waker: taskx_waker_noop(), builder_local: taskx_local_waker_noop(), builder_ext: 0)
}

function taskx_contextbuilder_waker(builder: TaskContextBuilder, waker: Waker) -> TaskContextBuilder {
    return TaskContextBuilder(builder_waker: waker, builder_local: builder.builder_local, builder_ext: builder.builder_ext)
}

function taskx_contextbuilder_local_waker(builder: TaskContextBuilder, waker: LocalWaker) -> TaskContextBuilder {
    return TaskContextBuilder(builder_waker: builder.builder_waker, builder_local: waker, builder_ext: builder.builder_ext)
}

function taskx_contextbuilder_ext(builder: TaskContextBuilder, value: integer) -> TaskContextBuilder {
    return TaskContextBuilder(builder_waker: builder.builder_waker, builder_local: builder.builder_local, builder_ext: value)
}

function taskx_contextbuilder_from_waker(waker: Waker) -> TaskContextBuilder {
    return taskx_contextbuilder_waker(taskx_contextbuilder_new(), waker)
}

function taskx_contextbuilder_build(builder: TaskContextBuilder) -> TaskContext {
    return TaskContext(main_waker: builder.builder_waker, local: builder.builder_local, ext_value: builder.builder_ext)
}

// ---- Poll methods ----

function taskx_poll_ready<T>(value: T) -> Poll<T> {
    return Poll.ready(value: value)
}

function taskx_poll_pending<T>() -> Poll<T> {
    return Poll.pending
}

function taskx_poll_is_ready<T>(poll: Poll<T>) -> boolean {
    when poll is {
        Poll.ready(value: ignored) => { return true }
        Poll.pending => { return false }
    }
}

function taskx_poll_is_pending<T>(poll: Poll<T>) -> boolean {
    when poll is {
        Poll.ready(value: ignored) => { return false }
        Poll.pending => { return true }
    }
}

function taskx_poll_map<T, U>(poll: Poll<T>, transform: function(T) -> U) -> Poll<U> {
    when poll is {
        Poll.ready(value: v) => { return Poll.ready(value: transform(v)) }
        Poll.pending => { return Poll.pending }
    }
}

function taskx_poll_map_ok<T, E>(poll: Poll<Result<T, E>>, transform: function(T) -> T) -> Poll<Result<T, E>> {
    when poll is {
        Poll.ready(value: r) => {
            when r is {
                Result.ok(value: v) => { return Poll.ready(value: Result.ok(value: transform(v))) }
                Result.error(problem: e) => { return Poll.ready(value: Result.error(problem: e)) }
            }
        }
        Poll.pending => { return Poll.pending }
    }
}

function taskx_ready_poll<T>(value: T) -> Poll<T> {
    return Poll.ready(value: value)
}

// ---- futures ----

function taskx_future_ready<T>(value: T) -> ReadyFuture<T> {
    return ReadyFuture(value: value)
}

function taskx_future_pending<T>() -> PendingFuture {
    return PendingFuture(marker: 0)
}

function taskx_future_poll_fn(action: function() -> Poll<integer>) -> PollFn {
    return PollFn(action: action)
}

function taskx_future_poll_fn_call(f: PollFn) -> Poll<integer> {
    let action = f.action
    return action()
}

function taskx_future_ready_into_inner<T>(future: ReadyFuture<T>) -> T {
    return future.value
}

function taskx_future_poll<T>(future: ReadyFuture<T>) -> Poll<T> {
    return Poll.ready(value: future.value)
}

function taskx_future_into_future<T>(value: T) -> ReadyFuture<T> {
    return ReadyFuture(value: value)
}

// Rust's async-drop hook consumes a future so its async destructor can run.
// X has no user-defined destructors or async drop glue (all values are
// GC-managed), so consuming the value is the complete observable behavior;
// this is a documented no-op rather than a deferred cleanup queue.
function taskx_future_async_drop<T>(value: T) {
    let ignored = value
}

function taskx_future_join(first: Poll<integer>, second: Poll<integer>) -> Poll<integer> {
    when first is {
        Poll.ready(value: a) => {
            when second is {
                Poll.ready(value: b) => { return Poll.ready(value: a + b) }
                Poll.pending => { return Poll.pending }
            }
        }
        Poll.pending => { return Poll.pending }
    }
}
