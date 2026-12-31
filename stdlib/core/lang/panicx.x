// X standard library: panic traps and backtrace helpers (module panicx)
//
// Rust core/std panic entry points map to real X runtime failures
// (_runtime_fail).  Rust's const-panic helpers become distinct named trap
// functions with the corresponding overflow/zero/resume messages.
// Backtrace captures real native return addresses through the runtime
// stack backtrace primitives and symbolizes them (DbgHelp on Windows,
// dladdr on POSIX); disabled() reports status disabled without capturing.

module panicx

import errors

choice BacktraceStatus {
    captured,
    disabled,
    unsupported,
}

choice BacktraceStyle {
    full,
    off,
    short,
}

record Backtrace {
    frames: [string],
    status: BacktraceStatus,
}

record BacktraceFrame {
    index: integer,
    symbol: string,
}

record PanicHookInfo {
    can_unwind: boolean,
    location: string,
    payload: string,
}

record PanicRegistry {
    hooks: [function(string) -> unit],
    backtrace_style: BacktraceStyle,
}

constant PANICX_GLOBAL_REGISTRY = PanicRegistry(
    hooks: [],
    backtrace_style: BacktraceStyle.off)

function panicx_run_hook(message: string) {
    let hooks = PANICX_GLOBAL_REGISTRY.hooks
    if hooks.length() > 0 then {
        let hook = hooks[hooks.length() - 1]
        hook(message)
    }
}

// Single real panic sink: every panic entry point delegates here so hooks or
// message formatting can only ever be added in one place.
function panicx_panic(message: string) {
    panicx_run_hook(message)
    errors.panic(message)
}

function panicx_panic_const(message: string) {
    panicx_panic(message)
}

function panicx_panic_str_2015(message: string) {
    panicx_panic(message)
}

function panicx_panic_fmt(message: string) {
    panicx_panic(message)
}

function panicx_panic_display(message: string) {
    panicx_panic(message)
}

function panicx_panic_nounwind(message: string) {
    panicx_panic(message)
}

function panicx_panic_nounwind_fmt(message: string) {
    panicx_panic(message)
}

function panicx_panic_nounwind_nobacktrace(message: string) {
    panicx_panic(message)
}

function panicx_const_panic_fmt(message: string) {
    panicx_panic_const(message)
}

function panicx_unreachable_display() {
    panicx_panic("entered unreachable code")
}

// ---- const-panic helpers ----

function panicx_panic_const_add_overflow() { panicx_panic_const("attempt to add with overflow") }
function panicx_panic_const_sub_overflow() { panicx_panic_const("attempt to subtract with overflow") }
function panicx_panic_const_mul_overflow() { panicx_panic_const("attempt to multiply with overflow") }
function panicx_panic_const_div_by_zero() { panicx_panic_const("attempt to divide by zero") }
function panicx_panic_const_rem_by_zero() { panicx_panic_const("attempt to calculate the remainder with a divisor of zero") }
function panicx_panic_const_div_overflow() { panicx_panic_const("attempt to divide with overflow") }
function panicx_panic_const_rem_overflow() { panicx_panic_const("attempt to calculate the remainder with overflow") }
function panicx_panic_const_neg_overflow() { panicx_panic_const("attempt to negate with overflow") }
function panicx_panic_const_shl_overflow() { panicx_panic_const("attempt to shift left with overflow") }
function panicx_panic_const_shr_overflow() { panicx_panic_const("attempt to shift right with overflow") }
function panicx_panic_const_async_fn_resumed() { panicx_panic_const("`async fn` resumed after completion") }
function panicx_panic_const_async_fn_resumed_drop() { panicx_panic_const("`async fn` resumed after completion while dropping") }
function panicx_panic_const_async_fn_resumed_panic() { panicx_panic_const("`async fn` resumed after panicking") }
function panicx_panic_const_async_gen_fn_resumed() { panicx_panic_const("`async gen fn` resumed after completion") }
function panicx_panic_const_async_gen_fn_resumed_drop() { panicx_panic_const("`async gen fn` resumed after completion while dropping") }
function panicx_panic_const_async_gen_fn_resumed_panic() { panicx_panic_const("`async gen fn` resumed after panicking") }
function panicx_panic_const_coroutine_resumed() { panicx_panic_const("coroutine resumed after completion") }
function panicx_panic_const_coroutine_resumed_drop() { panicx_panic_const("coroutine resumed after completion while dropping") }
function panicx_panic_const_coroutine_resumed_panic() { panicx_panic_const("coroutine resumed after panicking") }
function panicx_panic_const_gen_fn_none() { panicx_panic_const("`gen fn` returned None") }
function panicx_panic_const_gen_fn_none_drop() { panicx_panic_const("`gen fn` returned None while dropping") }
function panicx_panic_const_gen_fn_none_panic() { panicx_panic_const("`gen fn` returned None after panicking") }

// ---- panic hooks and backtrace control ----

function panicx_panic_hook_info_new(can_unwind: boolean, location: string, payload: string) -> PanicHookInfo {
    return PanicHookInfo(can_unwind: can_unwind, location: location, payload: payload)
}

function panicx_panic_hook_info_can_unwind(info: PanicHookInfo) -> boolean { return info.can_unwind }
function panicx_panic_hook_info_location(info: PanicHookInfo) -> string { return info.location }
function panicx_panic_hook_info_payload(info: PanicHookInfo) -> string { return info.payload }
function panicx_panic_hook_info_payload_as_str(info: PanicHookInfo) -> string { return info.payload }

function panicx_registry_new() -> PanicRegistry {
    return PANICX_GLOBAL_REGISTRY
}

function panicx_set_hook(registry: PanicRegistry, hook: function(string) -> unit) {
    let mutable hooks = registry.hooks
    if hooks.length() == 0 then {
        hooks.push(hook)
    } else {
        hooks[hooks.length() - 1] = hook
    }
}

function panicx_take_hook(registry: PanicRegistry) -> integer {
    let mutable hooks = registry.hooks
    if hooks.length() == 0 then { return 0 }
    hooks.clear()
    return 1
}

function panicx_update_hook(registry: PanicRegistry, hook: function(string) -> unit) {
    let mutable hooks = registry.hooks
    if hooks.length() == 0 then {
        hooks.push(hook)
    } else {
        hooks[hooks.length() - 1] = hook
    }
}

function panicx_set_backtrace_style(registry: PanicRegistry, style: BacktraceStyle) -> BacktraceStyle {
    let mutable r = registry
    r.backtrace_style = style
    return style
}

function panicx_get_backtrace_style(registry: PanicRegistry) -> BacktraceStyle {
    return registry.backtrace_style
}

function panicx_backtrace_style_full() -> BacktraceStyle { return BacktraceStyle.full }
function panicx_backtrace_style_off() -> BacktraceStyle { return BacktraceStyle.off }
function panicx_backtrace_style_short() -> BacktraceStyle { return BacktraceStyle.short }

function panicx_backtrace_capture() -> Backtrace {
    let (status, payload) = _runtime_backtrace_capture(1)
    let mutable frames: [string] = []
    let mutable resolved_status = BacktraceStatus.captured
    if status == 0 then {
        frames = payload
    } else {
        resolved_status = BacktraceStatus.unsupported
    }
    return Backtrace(frames: frames, status: resolved_status)
}

function panicx_backtrace_force_capture() -> Backtrace {
    return panicx_backtrace_capture()
}

function panicx_backtrace_disabled() -> Backtrace {
    let mutable frames: [string] = []
    return Backtrace(frames: frames, status: BacktraceStatus.disabled)
}

function panicx_backtrace_frames(bt: Backtrace) -> [string] {
    return bt.frames
}

function panicx_backtrace_status(bt: Backtrace) -> BacktraceStatus {
    return bt.status
}

function panicx_backtrace_frame_new(index: integer, symbol: string) -> BacktraceFrame {
    return BacktraceFrame(index: index, symbol: symbol)
}

function panicx_backtrace_status_captured() -> BacktraceStatus { return BacktraceStatus.captured }
function panicx_backtrace_status_disabled() -> BacktraceStatus { return BacktraceStatus.disabled }
function panicx_backtrace_status_unsupported() -> BacktraceStatus { return BacktraceStatus.unsupported }
