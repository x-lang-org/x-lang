// X standard library: operator trait operations and small operator types (module opsx)
//
// Rust's core::ops traits describe arithmetic/bitwise/index/call/deref
// operations.  X has built-in operators on integer/float/list/string values;
// this module exposes those operations as named functions and models the
// Bound, ControlFlow, CoroutineState and OneSidedRangeBound enums.

module opsx

import errors

choice Bound<T> {
    included(value: T),
    excluded(value: T),
    unbounded,
}

choice ControlFlow<B, C> {
    cont(value: C),
    brk(value: B),
}

choice CoroutineState<Y, R> {
    yielded(value: Y),
    complete(value: R),
}

choice OneSidedRangeBound {
    start_inclusive,
    end,
    end_inclusive,
}

// ---- arithmetic and bitwise operations on integers ----

function opsx_add(a: integer, b: integer) -> integer { return a + b }
function opsx_sub(a: integer, b: integer) -> integer { return a - b }
function opsx_mul(a: integer, b: integer) -> integer { return a * b }
function opsx_div(a: integer, b: integer) -> integer { return a / b }
function opsx_rem(a: integer, b: integer) -> integer { return a % b }
function opsx_neg(a: integer) -> integer { return 0 - a }
function opsx_not(a: integer) -> integer { return ~a }
function opsx_bitand(a: integer, b: integer) -> integer { return a & b }
function opsx_bitor(a: integer, b: integer) -> integer { return a | b }
function opsx_bitxor(a: integer, b: integer) -> integer { return a ^ b }
function opsx_shl(a: integer, b: integer) -> integer { return a << b }
function opsx_shr(a: integer, b: integer) -> integer { return a >> b }

function opsx_add_float(a: float, b: float) -> float { return a + b }
function opsx_sub_float(a: float, b: float) -> float { return a - b }
function opsx_mul_float(a: float, b: float) -> float { return a * b }
function opsx_div_float(a: float, b: float) -> float { return a / b }
function opsx_rem_float(a: float, b: float) -> float { return a % b }
function opsx_neg_float(a: float) -> float { return 0.0 - a }

function opsx_add_assign(slot: [integer], value: integer) -> integer {
    let mutable s = slot
    s[0] = s[0] + value
    return s[0]
}

function opsx_sub_assign(slot: [integer], value: integer) -> integer {
    let mutable s = slot
    s[0] = s[0] - value
    return s[0]
}

function opsx_mul_assign(slot: [integer], value: integer) -> integer {
    let mutable s = slot
    s[0] = s[0] * value
    return s[0]
}

function opsx_div_assign(slot: [integer], value: integer) -> integer {
    let mutable s = slot
    s[0] = s[0] / value
    return s[0]
}

function opsx_rem_assign(slot: [integer], value: integer) -> integer {
    let mutable s = slot
    s[0] = s[0] % value
    return s[0]
}

function opsx_bitand_assign(slot: [integer], value: integer) -> integer {
    let mutable s = slot
    s[0] = s[0] & value
    return s[0]
}

function opsx_bitor_assign(slot: [integer], value: integer) -> integer {
    let mutable s = slot
    s[0] = s[0] | value
    return s[0]
}

function opsx_bitxor_assign(slot: [integer], value: integer) -> integer {
    let mutable s = slot
    s[0] = s[0] ^ value
    return s[0]
}

function opsx_shl_assign(slot: [integer], value: integer) -> integer {
    let mutable s = slot
    s[0] = s[0] << value
    return s[0]
}

function opsx_shr_assign(slot: [integer], value: integer) -> integer {
    let mutable s = slot
    s[0] = s[0] >> value
    return s[0]
}

// ---- deref, drop, index, closure calls ----

function opsx_deref<T>(value: T) -> T { return value }

function opsx_deref_mut<T>(value: T) -> T { return value }

function opsx_drop<T>(value: T) {
    let ignored = value
}

function opsx_drop_pin<T>(value: T) {
    let ignored = value
}

function opsx_index<T>(items: [T], index: integer) -> T {
    return items[index]
}

function opsx_index_mut<T>(items: [T], index: integer) -> T {
    return items[index]
}

function opsx_index_set<T>(items: [T], index: integer, value: T) {
    let mutable xs = items
    xs[index] = value
}

function opsx_call0<T>(action: function() -> T) -> T { return action() }

function opsx_call1<T, A>(action: function(A) -> T, a: A) -> T {
    return action(a)
}

function opsx_call2<T, A, B>(action: function(A, B) -> T, a: A, b: B) -> T {
    return action(a, b)
}

function opsx_call0_mut<T>(action: function() -> T) -> T { return action() }

function opsx_call1_mut<T, A>(action: function(A) -> T, a: A) -> T {
    return action(a)
}

function opsx_call1_once<T, A>(action: function(A) -> T, a: A) -> T {
    return action(a)
}

// ---- Try / FromResidual / bounds ----

function opsx_from_residual<T>(value: T) -> T { return value }
function opsx_branch<T>(value: T) -> T { return value }
function opsx_from_output<T>(value: T) -> T { return value }
function opsx_try_type<T>(value: T) -> T { return value }
function opsx_into_bounds(value: integer) -> integer { return value }
function opsx_intersect(a: integer, b: integer) -> integer { return a }

function opsx_resume<T>(action: function() -> T) -> T { return action() }

function opsx_async_call0<T>(action: function() -> T) -> T { return action() }
function opsx_async_call1<T, A>(action: function(A) -> T, a: A) -> T { return action(a) }

// ---- Bound methods ----

function opsx_bound_included(value: integer) -> Bound<integer> {
    return Bound.included(value: value)
}

function opsx_bound_excluded(value: integer) -> Bound<integer> {
    return Bound.excluded(value: value)
}

function opsx_bound_unbounded() -> Bound<integer> {
    return Bound.unbounded
}

function opsx_bound_as_ref(bound: Bound<integer>) -> integer {
    when bound is {
        Bound.included(value: v) => { return v }
        Bound.excluded(value: v) => { return v }
        Bound.unbounded => { return 0 }
    }
}

function opsx_bound_cloned(bound: Bound<integer>) -> Bound<integer> {
    return bound
}

function opsx_bound_copied(bound: Bound<integer>) -> Bound<integer> {
    return bound
}

function opsx_bound_map(bound: Bound<integer>, transform: function(integer) -> integer) -> Bound<integer> {
    when bound is {
        Bound.included(value: v) => { return Bound.included(value: transform(v)) }
        Bound.excluded(value: v) => { return Bound.excluded(value: transform(v)) }
        Bound.unbounded => { return Bound.unbounded }
    }
}

// ---- ControlFlow methods ----

function opsx_controlflow_continue(value: integer) -> ControlFlow<integer, integer> {
    return ControlFlow.cont(value: value)
}

function opsx_controlflow_break(value: integer) -> ControlFlow<integer, integer> {
    return ControlFlow.brk(value: value)
}

function opsx_controlflow_is_break(flow: ControlFlow<integer, integer>) -> boolean {
    when flow is {
        ControlFlow.brk(value: v) => { return true }
        ControlFlow.cont(value: v) => { return false }
    }
}

function opsx_controlflow_is_continue(flow: ControlFlow<integer, integer>) -> boolean {
    when flow is {
        ControlFlow.brk(value: v) => { return false }
        ControlFlow.cont(value: v) => { return true }
    }
}

function opsx_controlflow_into_value(flow: ControlFlow<integer, integer>) -> integer {
    when flow is {
        ControlFlow.brk(value: v) => { return v }
        ControlFlow.cont(value: v) => { return v }
    }
}

function opsx_controlflow_break_value(flow: ControlFlow<integer, integer>) -> Option<integer> {
    when flow is {
        ControlFlow.brk(value: v) => { return Option.some(value: v) }
        ControlFlow.cont(value: v) => { return Option.none }
    }
}

function opsx_controlflow_continue_value(flow: ControlFlow<integer, integer>) -> Option<integer> {
    when flow is {
        ControlFlow.brk(value: v) => { return Option.none }
        ControlFlow.cont(value: v) => { return Option.some(value: v) }
    }
}

function opsx_controlflow_map_break(flow: ControlFlow<integer, integer>, transform: function(integer) -> integer) -> ControlFlow<integer, integer> {
    when flow is {
        ControlFlow.brk(value: v) => { return ControlFlow.brk(value: transform(v)) }
        ControlFlow.cont(value: v) => { return ControlFlow.cont(value: v) }
    }
}

function opsx_controlflow_map_continue(flow: ControlFlow<integer, integer>, transform: function(integer) -> integer) -> ControlFlow<integer, integer> {
    when flow is {
        ControlFlow.brk(value: v) => { return ControlFlow.brk(value: v) }
        ControlFlow.cont(value: v) => { return ControlFlow.cont(value: transform(v)) }
    }
}

function opsx_controlflow_break_ok(flow: ControlFlow<integer, integer>) -> Option<integer> {
    return opsx_controlflow_break_value(flow)
}

function opsx_controlflow_continue_ok(flow: ControlFlow<integer, integer>) -> Option<integer> {
    return opsx_controlflow_continue_value(flow)
}

function opsx_coroutine_yielded(value: integer) -> CoroutineState<integer, integer> {
    return CoroutineState.yielded(value: value)
}

function opsx_coroutine_complete(value: integer) -> CoroutineState<integer, integer> {
    return CoroutineState.complete(value: value)
}
