// X standard library: cancellation, deadlines and request-scoped values
// (module context)
//
// Context values form a parent chain.  Cancellation is cooperative: cancel
// sets the flag (and optional cause) on the context record and calls any
// registered AfterFunc callbacks; code checks done/err at safe points.  A
// context created with without_cancel ignores parent cancellation and has no
// deadline while still exposing parent values.

module context

import errors
import time

record ContextValue {
    kind: string,
    text: string,
    integer_value: integer,
    flag: boolean,
}

record Context {
    name: string,
    parent: Option<Context>,
    cancelled: boolean,
    cause: Option<Error>,
    deadline: Option<Instant>,
    values: [(string, ContextValue)],
    detached: boolean,
    callbacks: [function() -> unit],
}

function context_canceled_error() -> Error {
    return errors.new(kind: ErrorKind.interrupted, message: "context canceled")
}

function context_deadline_exceeded_error() -> Error {
    return errors.new(kind: ErrorKind.other, message: "context deadline exceeded")
}

function context_text_value(value: string) -> ContextValue {
    return ContextValue(kind: "text", text: value, integer_value: 0, flag: false)
}

function context_integer_value(value: integer) -> ContextValue {
    return ContextValue(kind: "integer", text: string(value), integer_value: value, flag: false)
}

function context_flag_value(value: boolean) -> ContextValue {
    return ContextValue(kind: "flag", text: string(value), integer_value: 0, flag: value)
}

function context_root() -> Context {
    let mutable values: [(string, ContextValue)] = []
    let mutable callbacks: [function() -> unit] = []
    return Context(
        name: "",
        parent: Option.none,
        cancelled: false,
        cause: Option.none,
        deadline: Option.none,
        values: values,
        detached: false,
        callbacks: callbacks)
}

function context_background() -> Context {
    return context_root()
}

function context_todo() -> Context {
    return context_root()
}

function context_child(mutable parent: Context) -> Context {
    let mutable values: [(string, ContextValue)] = []
    let mutable callbacks: [function() -> unit] = []
    let mutable child = Context(
        name: "",
        parent: Option.some(value: parent),
        cancelled: false,
        cause: Option.none,
        deadline: Option.none,
        values: values,
        detached: false,
        callbacks: callbacks)
    // Propagate parent cancellation/deadline to this child and fire its
    // AfterFunc callbacks when the parent is cancelled.
    when context_cause(parent) is {
        Option.some(value: parent_cause) => {
            context_cancel_cause(child, parent_cause)
        }
        Option.none => {
            parent.callbacks.push(function () -> unit {
                when context_cause(parent) is {
                    Option.some(value: parent_cause) => {
                        context_cancel_cause(child, parent_cause)
                    }
                    Option.none => { }
                }
            })
        }
    }
    return child
}

function context_with_cancel(parent: Context) -> Context {
    return context_child(parent)
}

function context_with_cancel_cause(parent: Context, cause: Option<Error> = Option.none) -> Context {
    let mutable mut_child = context_child(parent)
    when cause is {
        Option.some(value: error_value) => { mut_child.cause = Option.some(value: error_value) }
        Option.none => { }
    }
    return mut_child
}

function context_run_callbacks(ctx: Context) {
    let mutable index = 0
    while index < ctx.callbacks.length() {
        let callback = ctx.callbacks[index]
        callback()
        index += 1
    }
}

function context_cancel(mutable ctx: Context) {
    if not ctx.cancelled then {
        ctx.cancelled = true
        ctx.cause = Option.some(value: context_canceled_error())
        context_run_callbacks(ctx)
    }
}

function context_cancel_cause(mutable ctx: Context, cause: Error) {
    if not ctx.cancelled then {
        ctx.cancelled = true
        ctx.cause = Option.some(value: cause)
        context_run_callbacks(ctx)
    }
}

function context_with_deadline(parent: Context, deadline: Instant) -> Context {
    let mutable child = context_child(parent)
    child.deadline = Option.some(value: deadline)
    return child
}

function context_with_deadline_cause(parent: Context, deadline: Instant, cause: Option<Error> = Option.none) -> Context {
    let mutable mut_child = context_with_deadline(parent, deadline)
    when cause is {
        Option.some(value: error_value) => { mut_child.cause = Option.some(value: error_value) }
        Option.none => { }
    }
    return mut_child
}

function context_with_timeout(parent: Context, timeout: Duration) -> Context {
    let deadline = time.instant_add(time.monotonic(), timeout)
    return context_with_deadline(parent, deadline)
}

function context_with_timeout_cause(parent: Context, timeout: Duration, cause: Option<Error> = Option.none) -> Context {
    let mutable mut_child = context_with_timeout(parent, timeout)
    when cause is {
        Option.some(value: error_value) => { mut_child.cause = Option.some(value: error_value) }
        Option.none => { }
    }
    return mut_child
}

function context_without_cancel(parent: Context) -> Context {
    let mutable values: [(string, ContextValue)] = []
    let mutable callbacks: [function() -> unit] = []
    return Context(
        name: parent.name,
        parent: Option.some(value: parent),
        cancelled: false,
        cause: Option.none,
        deadline: Option.none,
        values: values,
        detached: true,
        callbacks: callbacks)
}

function context_with_value(parent: Context, key: string, value: ContextValue) -> Context {
    let mutable child = context_child(parent)
    child.values.push((key, value))
    return child
}

function context_value(ctx: Context, key: string) -> Option<ContextValue> {
    let mutable index = 0
    while index < ctx.values.length() {
        let (name, value) = ctx.values[index]
        if name == key then {
            return Option.some(value: value)
        }
        index += 1
    }
    when ctx.parent is {
        Option.some(value: parent) => {
            return context_value(parent, key)
        }
        Option.none => { }
    }
    return Option.none
}

function context_deadline(ctx: Context) -> Option<Instant> {
    when ctx.deadline is {
        Option.some(value: deadline) => {
            return Option.some(value: deadline)
        }
        Option.none => { }
    }
    if ctx.detached then {
        return Option.none
    }
    when ctx.parent is {
        Option.some(value: parent) => {
            return context_deadline(parent)
        }
        Option.none => { }
    }
    return Option.none
}

function context_deadline_passed(ctx: Context) -> boolean {
    when context_deadline(ctx) is {
        Option.some(value: deadline) => {
            return time.instant_compare(time.monotonic(), deadline) >= 0
        }
        Option.none => {
            return false
        }
    }
}

function context_done(ctx: Context) -> boolean {
    if ctx.cancelled then {
        return true
    }
    if context_deadline_passed(ctx) then {
        return true
    }
    if ctx.detached then {
        return false
    }
    when ctx.parent is {
        Option.some(value: parent) => {
            return context_done(parent)
        }
        Option.none => {
            return false
        }
    }
}

function context_cause(ctx: Context) -> Option<Error> {
    if ctx.cancelled then {
        return ctx.cause
    }
    if context_deadline_passed(ctx) then {
        when ctx.cause is {
            Option.some(value: error_value) => { return Option.some(value: error_value) }
            Option.none => { return Option.some(value: context_deadline_exceeded_error()) }
        }
    }
    if ctx.detached then {
        return Option.none
    }
    when ctx.parent is {
        Option.some(value: parent) => {
            return context_cause(parent)
        }
        Option.none => {
            return Option.none
        }
    }
}

function context_err(ctx: Context) -> Option<Error> {
    return context_cause(ctx)
}

function context_after_func(mutable ctx: Context, callback: function() -> unit) {
    if context_done(ctx) then {
        callback()
        return
    }
    ctx.callbacks.push(callback)
}
