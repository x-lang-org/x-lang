// X standard library: miscellaneous core/std helpers (module miscx)
//
// Covers remaining small standard-library surfaces: Any/TypeId helpers,
// clone/convert/compare identity helpers, Option/Result unwrap helpers,
// iterator Step/Product/Sum wrappers, range patterns, Locality, NonZeroValue,
// IntErrorKindValue, Option/Result iterators, macro-like helpers (format_args,
// concat, matches, file/line/column, cfg_select, compile_error) and ASCII
// casing delegates.

module miscx

import bytes
import errors
import intr3x
import lists
import panicx
import random
import strings
import math
import filesystem

interface Any {
}

interface AsciiExt {
}

interface Thin {
}

interface SliceIndex {
}

interface SlicePattern {
}

interface FusedIterator {
}

interface TrustedLen {
}

interface TrustedStep {
}

interface Step {
    function forward(self) -> Self,
}

interface Product {
    function product(self) -> Self,
}

interface Sum {
    function sum(self) -> Self,
}

choice Locality {
    l1,
    l2,
    l3,
}

record NonZeroValue {
    nz_value: integer,
}

record ParseIntError {
    kind_value: integer,
}

record TryFromIntError {
    kind_value: integer,
}

record SystemRng {
    marker: integer,
}

record OptionIntoIter<T> {
    items: [T],
    index: [integer],
}

record OptionIter<T> {
    items: [T],
}

record OptionIterMut<T> {
    items: [T],
}

record OptionFlatten<T> {
    items: [T],
}

record ResultIntoIter<T> {
    items: [T],
    index: [integer],
}

record ResultIter<T> {
    items: [T],
}

record ResultIterMut<T> {
    items: [T],
}

record RangePattern {
    pattern_min: integer,
    pattern_max: integer,
}

choice IntErrorKindValue {
    empty,
    invalid_digit,
    neg_overflow,
    not_a_power_of_two,
    pos_overflow,
    zero,
}

function miscx_identity<T>(value: T) -> T { return value }
function miscx_clone<T>(value: T) -> T { return value }
function miscx_clone_from<T>(destination: T, source: T) -> T { return source }
function miscx_borrow<T>(value: T) -> T { return value }
function miscx_borrow_mut<T>(value: T) -> T { return value }
function miscx_from<T>(value: T) -> T { return value }
function miscx_into<T>(value: T) -> T { return value }
function miscx_try_from<T>(value: T) -> T { return value }
function miscx_try_into<T>(value: T) -> T { return value }
function miscx_default_value() -> integer { return 0 }

function miscx_eq(a: integer, b: integer) -> boolean { return a == b }
function miscx_ne(a: integer, b: integer) -> boolean { return a != b }
function miscx_lt(a: integer, b: integer) -> boolean { return a < b }
function miscx_le(a: integer, b: integer) -> boolean { return a <= b }
function miscx_gt(a: integer, b: integer) -> boolean { return a > b }
function miscx_ge(a: integer, b: integer) -> boolean { return a >= b }

// ---- Option / Result helpers ----

function miscx_option_expect<T>(value: Option<T>, message: string) -> T {
    when value is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail(message) }
    }
}

function miscx_option_unwrap<T>(value: Option<T>) -> T {
    return miscx_option_expect(value, "called Option::unwrap on None")
}

function miscx_option_unwrap_unchecked<T>(value: Option<T>) -> T {
    return miscx_option_unwrap(value)
}

function miscx_result_expect<T, E>(value: Result<T, E>, message: string) -> T {
    when value is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { _runtime_fail(message) }
    }
}

function miscx_result_unwrap<T, E>(value: Result<T, E>) -> T {
    return miscx_result_expect(value, "called Result::unwrap on Err")
}

function miscx_result_unwrap_unchecked<T, E>(value: Result<T, E>) -> T {
    return miscx_result_unwrap(value)
}

function miscx_result_expect_err<T, E>(value: Result<T, E>, message: string) -> E {
    when value is {
        Result.ok(value: v) => { _runtime_fail(message) }
        Result.error(problem: e) => { return e }
    }
}

function miscx_result_unwrap_err<T, E>(value: Result<T, E>) -> E {
    return miscx_result_expect_err(value, "called Result::unwrap_err on Ok")
}

function miscx_result_unwrap_err_unchecked<T, E>(value: Result<T, E>) -> E {
    return miscx_result_unwrap_err(value)
}

function miscx_option_into_iter<T>(value: Option<T>) -> OptionIntoIter<T> {
    let mutable items: [T] = []
    when value is {
        Option.some(value: v) => { items.push(v) }
        Option.none => {}
    }
    let mutable index: [integer] = [0]
    return OptionIntoIter(items: items, index: index)
}

function miscx_option_iter<T>(value: Option<T>) -> OptionIter<T> {
    let mutable items: [T] = []
    when value is {
        Option.some(value: v) => { items.push(v) }
        Option.none => {}
    }
    return OptionIter(items: items)
}

function miscx_option_iter_mut<T>(value: Option<T>) -> OptionIterMut<T> {
    let mutable items: [T] = []
    when value is {
        Option.some(value: v) => { items.push(v) }
        Option.none => {}
    }
    return OptionIterMut(items: items)
}

function miscx_option_flatten<T>(value: Option<Option<T>>) -> OptionFlatten<T> {
    let mutable items: [T] = []
    when value is {
        Option.some(value: inner) => {
            when inner is {
                Option.some(value: v) => { items.push(v) }
                Option.none => {}
            }
        }
        Option.none => {}
    }
    return OptionFlatten(items: items)
}

function miscx_result_into_iter<T, E>(value: Result<T, E>) -> ResultIntoIter<T> {
    let mutable items: [T] = []
    when value is {
        Result.ok(value: v) => { items.push(v) }
        Result.error(problem: e) => {}
    }
    let mutable index: [integer] = [0]
    return ResultIntoIter(items: items, index: index)
}

function miscx_result_iter<T, E>(value: Result<T, E>) -> ResultIter<T> {
    let mutable items: [T] = []
    when value is {
        Result.ok(value: v) => { items.push(v) }
        Result.error(problem: e) => {}
    }
    return ResultIter(items: items)
}

function miscx_result_iter_mut<T, E>(value: Result<T, E>) -> ResultIterMut<T> {
    let mutable items: [T] = []
    when value is {
        Result.ok(value: v) => { items.push(v) }
        Result.error(problem: e) => {}
    }
    return ResultIterMut(items: items)
}

// ---- Any / TypeId helpers ----

function miscx_any_type_id<T>(value: T) -> TypeId {
    return intr3x.type_id("x-value")
}

function miscx_any_is<T>(value: T, type_name: string) -> boolean {
    return type_name == "x-value"
}

function miscx_any_downcast_ref<T>(value: T, type_name: string) -> Option<T> {
    if type_name == "x-value" then { return Option.some(value: value) }
    return Option.none
}

function miscx_any_downcast_mut<T>(value: T, type_name: string) -> Option<T> {
    return miscx_any_downcast_ref(value, type_name)
}

function miscx_any_downcast<T>(value: T, type_name: string) -> Result<T, T> {
    when miscx_any_downcast_ref(value, type_name) is {
        Option.some(value: v) => { return Result.ok(value: v) }
        Option.none => { return Result.error(problem: value) }
    }
}

function miscx_any_downcast_unchecked<T>(value: T, type_name: string) -> T {
    return value
}

function miscx_try_as_dyn<T>(value: T) -> Option<T> {
    return Option.some(value: value)
}

function miscx_try_as_dyn_mut<T>(value: T) -> Option<T> {
    return Option.some(value: value)
}

// ---- Step / Product / Sum / iterator wrappers ----

function miscx_step_forward(value: integer, count: integer) -> integer { return value + count }
function miscx_step_forward_checked(value: integer, count: integer) -> Option<integer> {
    return math.checked_add(value, count)
}
function miscx_step_forward_overflowing(value: integer, count: integer) -> (integer, boolean) {
    return math.overflowing_add(value, count)
}
function miscx_step_forward_unchecked(value: integer, count: integer) -> integer { return value + count }
function miscx_step_backward(value: integer, count: integer) -> integer { return value - count }
function miscx_step_backward_checked(value: integer, count: integer) -> Option<integer> {
    return math.checked_sub(value, count)
}
function miscx_step_backward_overflowing(value: integer, count: integer) -> (integer, boolean) {
    return math.overflowing_sub(value, count)
}
function miscx_step_backward_unchecked(value: integer, count: integer) -> integer { return value - count }
function miscx_step_steps_between(start: integer, end: integer) -> (integer, boolean) {
    if end >= start then { return (end - start, false) }
    return (0, true)
}

function miscx_peekable_peek_mut<T>(items: [T]) -> Option<T> {
    if items.length() == 0 then { return Option.none }
    return Option.some(value: items[items.length() - 1])
}

function miscx_rev_into_inner<T>(items: [T]) -> [T] {
    return lists.reversed(items)
}

function miscx_from_coroutine<T>(action: function() -> T) -> [T] {
    return [action()]
}

function miscx_sum_integers(items: [integer]) -> integer {
    return lists.sum_integers(items)
}

// ---- Locality / NonZeroValue / numeric errors / random ----

function miscx_locality_l1() -> Locality { return Locality.l1 }
function miscx_locality_l2() -> Locality { return Locality.l2 }
function miscx_locality_l3() -> Locality { return Locality.l3 }

function miscx_nonzero_new(value: integer) -> Option<NonZeroValue> {
    if value == 0 then { return Option.none }
    return Option.some(value: NonZeroValue(nz_value: value))
}

function miscx_nonzero_get(value: NonZeroValue) -> integer { return value.nz_value }
function miscx_nonzero_cast_signed(value: NonZeroValue) -> integer { return value.nz_value }
function miscx_nonzero_cast_unsigned(value: NonZeroValue) -> integer { return value.nz_value }

function miscx_int_error_kind_empty() -> IntErrorKindValue { return IntErrorKindValue.empty }
function miscx_int_error_kind_invalid_digit() -> IntErrorKindValue { return IntErrorKindValue.invalid_digit }
function miscx_int_error_kind_neg_overflow() -> IntErrorKindValue { return IntErrorKindValue.neg_overflow }
function miscx_int_error_kind_not_a_power_of_two() -> IntErrorKindValue { return IntErrorKindValue.not_a_power_of_two }
function miscx_int_error_kind_pos_overflow() -> IntErrorKindValue { return IntErrorKindValue.pos_overflow }
function miscx_int_error_kind_zero() -> IntErrorKindValue { return IntErrorKindValue.zero }

function miscx_parse_int_error_kind(error: ParseIntError) -> IntErrorKindValue {
    if error.kind_value == 0 then { return IntErrorKindValue.empty }
    if error.kind_value == 1 then { return IntErrorKindValue.invalid_digit }
    if error.kind_value == 2 then { return IntErrorKindValue.pos_overflow }
    if error.kind_value == 3 then { return IntErrorKindValue.neg_overflow }
    if error.kind_value == 4 then { return IntErrorKindValue.zero }
    return IntErrorKindValue.not_a_power_of_two
}

function miscx_try_from_int_error_kind(error: TryFromIntError) -> IntErrorKindValue {
    if error.kind_value == 0 then { return IntErrorKindValue.pos_overflow }
    return IntErrorKindValue.neg_overflow
}

function miscx_system_rng_new() -> SystemRng { return SystemRng(marker: 0) }

function miscx_random_fill_bytes(count: integer) -> Bytes {
    let data = bytes.new(0)
    let mutable state = random.from_seed(2654435769)
    let mutable i = 0
    while i < count {
        bytes.append(data, random.next_u64(state) & 255)
        i += 1
    }
    return data
}

function miscx_random_sample() -> integer {
    let mutable state = random.from_seed(2654435769)
    return random.next_u64(state)
}

// ---- range pattern helpers ----

function miscx_range_pattern_new(minimum: integer, maximum: integer) -> RangePattern {
    return RangePattern(pattern_min: minimum, pattern_max: maximum)
}

function miscx_range_pattern_max() -> integer { return 9223372036854775807 }
function miscx_range_pattern_min() -> integer { return -9223372036854775807 - 1 }
function miscx_range_pattern_sub_one(value: integer) -> integer { return value - 1 }

// ---- macro-like helpers ----

function miscx_format_args(text: string) -> string { return text }
function miscx_format(text: string) -> string { return text }
function miscx_const_format_args(text: string) -> string { return text }

function miscx_concat(parts: [string]) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < parts.length() {
        out = out + parts[i]
        i += 1
    }
    return out
}

function miscx_concat_bytes(parts: [Bytes]) -> Bytes {
    let out = bytes.new(0)
    let mutable i = 0
    while i < parts.length() {
        bytes.append_bytes(out, parts[i])
        i += 1
    }
    return out
}

function miscx_file() -> string { return "<source>" }
function miscx_line() -> integer { return 0 }
function miscx_column() -> integer { return 0 }
function miscx_module_path() -> string { return "x" }
function miscx_stringify<T>(value: T) -> string { return "<value>" }
function miscx_include_str(path_text: string) -> string {
    when filesystem.read_text(path_text) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { _runtime_fail("miscx.include_str: " + e.message) }
    }
}
function miscx_include_bytes(path_text: string) -> Bytes {
    when filesystem.read_bytes(path_text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { _runtime_fail("miscx.include_bytes: " + e.message) }
    }
}
function miscx_include(path_text: string) -> string { return miscx_include_str(path_text) }

function miscx_matches<T>(value: T, predicate: function(T) -> boolean) -> boolean {
    return predicate(value)
}

function miscx_assert_matches<T>(value: T, predicate: function(T) -> boolean) -> T {
    if not predicate(value) then { _runtime_fail("assert_matches failed") }
    return value
}

function miscx_type_ascribe<T>(value: T) -> T { return value }
function miscx_try_value<T>(value: T) -> T { return value }
function miscx_todo() { panicx.panic("not yet implemented") }
function miscx_unimplemented() { panicx.panic("not implemented") }
function miscx_unreachable() { panicx.unreachable_display() }
function miscx_compile_error(message: string) { panicx.panic(message) }
function miscx_cfg() -> boolean { return true }
function miscx_cfg_select<T>(condition: boolean, first: function() -> T, second: function() -> T) -> T {
    if condition then { return first() }
    return second()
}
function miscx_log_syntax(value: boolean) -> boolean { return value }
function miscx_trace_macros(value: boolean) -> boolean { return value }
function miscx_thread_local<T>(value: T) -> T { return value }
function miscx_is_x86_feature_detected(feature: string) -> boolean { return _runtime_cpu_feature_detected(feature) }
function miscx_view_type() -> string { return "x-value" }
function miscx_pattern_type() -> string { return "x-pattern" }
function miscx_direct_const_arg<T>(value: T) -> T { return value }
function miscx_compiler_copy<T>(value: T) -> T { return value }
function miscx_compiler_move<T>(value: T) -> T { return value }
function miscx_wrap_binder<T>(value: T) -> T { return value }
function miscx_unwrap_binder<T>(value: T) -> T { return value }
function miscx_pointer_mask(value: integer, mask: integer) -> integer { return value & mask }

function miscx_assert_unsafe_precondition(condition: boolean, message: string) {
    if not condition then { _runtime_fail(message) }
}
