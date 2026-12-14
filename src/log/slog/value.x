// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/value.go
module slog

import fmt
import math
import runtime
import slices
import strconv
import strings
import time as time_pkg
import unsafe

// A Value can represent any Go value, but unlike type any,
// it can represent most small values without an allocation.
// The zero Value corresponds to nil.
export struct Value {
    _pad0: [() -> unit; 0],
    num: uint64,
    any_field: any,
}

type Stringptr = &byte

type Groupptr = &Attr

// Kind is the kind of a `Value`.
export type Kind = integer

export const KIND_ANY: Kind = 0

export const KIND_BOOL: Kind = 1

export const KIND_DURATION: Kind = 2

export const KIND_FLOAT64: Kind = 3

export const KIND_INT64: Kind = 4

export const KIND_STRING: Kind = 5

export const KIND_TIME: Kind = 6

export const KIND_UINT64: Kind = 7

export const KIND_GROUP: Kind = 8

export const KIND_LOG_VALUER: Kind = 9

let kind_strings = ["Any", "Bool", "Duration", "Float64", "Int64", "String", "Time", "Uint64", "Group", "LogValuer"]

export function (k: Kind).string() -> string {
    if k >= 0 and k as integer < kind_strings.length() {
        return kind_strings[k]
    }
    return "<unknown slog.Kind>"
}

// Unexported version of Kind, just so we can store Kinds in Values.
// (No user-provided value has this type.)
type Kind_inner = Kind

// Value.kind returns v's Kind.
export function (v: Value).kind() -> Kind {
    when v.any_field is {
        Kind as x => {
            return x
        }
        Stringptr => {
            return KIND_STRING
        }
        TimeLocation | TimeTime => {
            return KIND_TIME
        }
        Groupptr => {
            return KIND_GROUP
        }
        LogValuer => {
            return KIND_LOG_VALUER
        }
        Kind_inner => {
            return KIND_ANY
        }
        _ => {
            return KIND_ANY
        }
    }
}

// string_value returns a new `Value` for a string.
export function string_value(value: string) -> Value {
    return Value { num: value.length() as uint64, any_field: unsafe::string_data(value) as Stringptr }
}

// int_value returns a `Value` for an int.
export function int_value(v: integer) -> Value {
    return int64_value(v as int64)
}

// int64_value returns a `Value` for an int64.
export function int64_value(v: int64) -> Value {
    return Value { num: v as uint64, any_field: KIND_INT64 }
}

// uint64_value returns a `Value` for a uint64.
export function uint64_value(v: uint64) -> Value {
    return Value { num: v, any_field: KIND_UINT64 }
}

// float64_value returns a `Value` for a floating-point number.
export function float64_value(v: float) -> Value {
    return Value { num: math::float64bits(v), any_field: KIND_FLOAT64 }
}

// bool_value returns a `Value` for a bool.
export function bool_value(v: boolean) -> Value {
    let mutable u = 0 as uint64
    if v {
        u = 1
    }
    return Value { num: u, any_field: KIND_BOOL }
}

// Unexported version of *time.Location, just so we can store *time.Locations in
// Values. (No user-provided value has this type.)
type TimeLocation = &time_pkg::Location

// TimeTime is for times where UnixNano is undefined.
type TimeTime = time_pkg::Time

// time_value returns a `Value` for a `time_pkg::Time`.
// It discards the monotonic portion.
export function time_value(v: time_pkg::Time) -> Value {
    if v.is_zero() {
        return Value { any_field: nil as TimeLocation }
    }
    let nsec = v.unix_nano()
    let t = time_pkg::unix(0, nsec)
    if v.equal(t) {
        return Value { num: nsec as uint64, any_field: v.location() as TimeLocation }
    }
    return Value { any_field: v.round(0) as TimeTime }
}

// duration_value returns a `Value` for a `time_pkg::Duration`.
export function duration_value(v: time_pkg::Duration) -> Value {
    return Value { num: v.nanoseconds() as uint64, any_field: KIND_DURATION }
}

// group_value returns a new `Value` for a list of Attrs.
// The caller must not subsequently mutate the argument slice.
export function group_value(mutable as: [Attr]...) -> Value {
    {
        let n = count_empty_groups(as)
        if n > 0 {
            let mutable as2 = ([Attr])::with_capacity(as.length() - n)
            for a in as {
                if not a.value.is_empty_group() {
                    as2 = as2.appending(a)
                }
            }
            as = as2
        }
    }
    return Value { num: as.length() as uint64, any_field: unsafe::slice_data(as) as Groupptr }
}

// count_empty_groups returns the number of empty group values in its argument.
function count_empty_groups(as: [Attr]) -> integer {
    let mutable n = 0
    for a in as {
        if a.value.is_empty_group() {
            n += 1
        }
    }
    return n
}

// any_value returns a `Value` for the supplied value.
// If the supplied value is of type Value, it is returned
// unmodified.
// Given a value of one of Go's predeclared string, bool, or
// (non-complex) numeric types, AnyValue returns a Value of kind
// `KIND_STRING`, `KIND_BOOL`, `KIND_UINT64`, `KIND_INT64`, or `KIND_FLOAT64`.
// The width of the original numeric type is not preserved.
// Given a `time_pkg::Time` or `time_pkg::Duration` value, AnyValue returns a Value of kind
// `KIND_TIME` or `KIND_DURATION`. The monotonic time is not preserved.
// For nil, or values of all other types, including named types whose
// underlying type is numeric, AnyValue returns a value of kind `KIND_ANY`.
export function any_value(v: any) -> Value {
    {
        let v = v
        when v is {
            string as v => {
                return string_value(v)
            }
            integer as v => {
                return int64_value(v as int64)
            }
            uint as v => {
                return uint64_value(v as uint64)
            }
            int64 as v => {
                return int64_value(v)
            }
            uint64 as v => {
                return uint64_value(v)
            }
            boolean as v => {
                return bool_value(v)
            }
            time_pkg::Duration as v => {
                return duration_value(v)
            }
            time_pkg::Time as v => {
                return time_value(v)
            }
            uint8 as v => {
                return uint64_value(v as uint64)
            }
            uint16 as v => {
                return uint64_value(v as uint64)
            }
            uint32 as v => {
                return uint64_value(v as uint64)
            }
            uintptr as v => {
                return uint64_value(v as uint64)
            }
            int8 as v => {
                return int64_value(v as int64)
            }
            int16 as v => {
                return int64_value(v as int64)
            }
            int32 as v => {
                return int64_value(v as int64)
            }
            float as v => {
                return float64_value(v)
            }
            float32 as v => {
                return float64_value(v as float)
            }
            [Attr] as v => {
                return group_value(v...)
            }
            Kind as v => {
                return Value { any_field: v as Kind_inner }
            }
            Value as v => {
                return v
            }
            _ => {
                return Value { any_field: v }
            }
        }
    }
}

// Value.any returns v's value as an any.
export function (v: Value).any() -> any {
    when v.kind() is {
        KIND_ANY => {
            {
                let (k, ok) = try_as<Kind_inner>(v.any_field)
                if ok {
                    return k as Kind
                }
            }
            return v.any_field
        }
        KIND_LOG_VALUER => {
            return v.any_field
        }
        KIND_GROUP => {
            return v.group_inner()
        }
        KIND_INT64 => {
            return v.num as int64
        }
        KIND_UINT64 => {
            return v.num
        }
        KIND_FLOAT64 => {
            return v.float()
        }
        KIND_STRING => {
            return v.str()
        }
        KIND_BOOL => {
            return v.bool_inner()
        }
        KIND_DURATION => {
            return v.duration_inner()
        }
        KIND_TIME => {
            return v.time_inner()
        }
        _ => {
            panic(fmt::sprintf("bad kind: %s", v.kind()))
        }
    }
}

// Value.string returns Value's value as a string, formatted like `fmt::sprint`. Unlike
// the methods Int64, Float64, and so on, which panic if v is of the
// wrong kind, String never panics.
export function (v: Value).string() -> string {
    {
        let (sp, ok) = try_as<Stringptr>(v.any_field)
        if ok {
            return unsafe::string(sp, v.num)
        }
    }
    let buf: [byte] = nil
    return v.append(buf) as string
}

function (v: Value).str() -> string {
    return unsafe::string(assert_as<Stringptr>(v.any_field), v.num)
}

// Value.int64 returns v's value as an int64. It panics
// if v is not a signed integer.
export function (v: Value).int64() -> int64 {
    {
        let g = v.kind()
        let w = KIND_INT64
        if g != w {
            panic(fmt::sprintf("Value kind is %s, not %s", g, w))
        }
    }
    return v.num as int64
}

// Value.uint64 returns v's value as a uint64. It panics
// if v is not an unsigned integer.
export function (v: Value).uint64() -> uint64 {
    {
        let g = v.kind()
        let w = KIND_UINT64
        if g != w {
            panic(fmt::sprintf("Value kind is %s, not %s", g, w))
        }
    }
    return v.num
}

// Value.bool returns v's value as a bool. It panics
// if v is not a bool.
export function (v: Value).bool() -> boolean {
    {
        let g = v.kind()
        let w = KIND_BOOL
        if g != w {
            panic(fmt::sprintf("Value kind is %s, not %s", g, w))
        }
    }
    return v.bool_inner()
}

function (v: Value).bool_inner() -> boolean {
    return v.num == 1
}

// Value.duration returns v's value as a `time_pkg::Duration`. It panics
// if v is not a time.Duration.
export function (v: Value).duration() -> time_pkg::Duration {
    {
        let g = v.kind()
        let w = KIND_DURATION
        if g != w {
            panic(fmt::sprintf("Value kind is %s, not %s", g, w))
        }
    }
    return v.duration_inner()
}

function (v: Value).duration_inner() -> time_pkg::Duration {
    return v.num as int64 as time_pkg::Duration
}

// Value.float64 returns v's value as a float64. It panics
// if v is not a float64.
export function (v: Value).float64() -> float {
    {
        let g = v.kind()
        let w = KIND_FLOAT64
        if g != w {
            panic(fmt::sprintf("Value kind is %s, not %s", g, w))
        }
    }
    return v.float()
}

function (v: Value).float() -> float {
    return math::float64frombits(v.num)
}

// Value.time returns v's value as a `time_pkg::Time`. It panics
// if v is not a time.Time.
export function (v: Value).time() -> time_pkg::Time {
    {
        let g = v.kind()
        let w = KIND_TIME
        if g != w {
            panic(fmt::sprintf("Value kind is %s, not %s", g, w))
        }
    }
    return v.time_inner()
}

// See TimeValue to understand how times are represented.
function (v: Value).time_inner() -> time_pkg::Time {
    when v.any_field is {
        TimeLocation as a => {
            if a == nil {
                return time_pkg::Time {}
            }
            return time_pkg::unix(0, v.num as int64).in(a)
        }
        TimeTime as a => {
            return a as time_pkg::Time
        }
        _ => {
            panic(fmt::sprintf("bad time type %T", v.any_field))
        }
    }
}

// Value.log_valuer returns v's value as a LogValuer. It panics
// if v is not a LogValuer.
export function (v: Value).log_valuer() -> LogValuer {
    return assert_as<LogValuer>(v.any_field)
}

// Value.group returns v's value as a []Attr.
// It panics if v's `Kind` is not `KIND_GROUP`.
export function (v: Value).group() -> [Attr] {
    {
        let (sp, ok) = try_as<Groupptr>(v.any_field)
        if ok {
            return unsafe::slice(sp as &Attr, v.num)
        }
    }
    panic("Group: bad kind")
}

function (v: Value).group_inner() -> [Attr] {
    return unsafe::slice(assert_as<Groupptr>(v.any_field) as &Attr, v.num)
}

// Value.equal reports whether v and w represent the same Go value.
export function (v: Value).equal(w: Value) -> boolean {
    let k1 = v.kind()
    let k2 = w.kind()
    if k1 != k2 {
        return false
    }
    when k1 is {
        KIND_INT64 | KIND_UINT64 | KIND_BOOL | KIND_DURATION => {
            return v.num == w.num
        }
        KIND_STRING => {
            return v.str() == w.str()
        }
        KIND_FLOAT64 => {
            return v.float() == w.float()
        }
        KIND_TIME => {
            return v.time_inner().equal(w.time_inner())
        }
        KIND_ANY | KIND_LOG_VALUER => {
            return v.any_field == w.any_field
        }
        KIND_GROUP => {
            return slices::equal_func(v.group_inner(), w.group_inner(), Attr::equal)
        }
        _ => {
            panic(fmt::sprintf("bad kind: %s", k1))
        }
    }
}

// Value.is_empty_group reports whether v is a group that has no attributes.
function (v: Value).is_empty_group() -> boolean {
    if v.kind() != KIND_GROUP {
        return false
    }
    return v.group_inner().length() == 0
}

// Value.append appends a text representation of v to dst.
// v is formatted as with fmt.Sprint.
function (v: Value).append(dst: [byte]) -> [byte] {
    when v.kind() is {
        KIND_STRING => {
            return dst.extend(v.str())
        }
        KIND_INT64 => {
            return strconv::append_int(dst, v.num as int64, 10)
        }
        KIND_UINT64 => {
            return strconv::append_uint(dst, v.num, 10)
        }
        KIND_FLOAT64 => {
            return strconv::append_float(dst, v.float(), 'g', -1, 64)
        }
        KIND_BOOL => {
            return strconv::append_bool(dst, v.bool_inner())
        }
        KIND_DURATION => {
            return dst.extend(v.duration_inner().string())
        }
        KIND_TIME => {
            return v.time_inner().append_format(dst, "2006-01-02 15:04:05.999999999 -0700 MST")
        }
        KIND_GROUP => {
            return fmt::append(dst, v.group_inner())
        }
        KIND_ANY | KIND_LOG_VALUER => {
            return fmt::append(dst, v.any_field)
        }
        _ => {
            panic(fmt::sprintf("bad kind: %s", v.kind()))
        }
    }
}

// A LogValuer is any Go value that can convert itself into a Value for logging.
// This mechanism may be used to defer expensive operations until they are
// needed, or to expand a single value into a sequence of components.
export interface LogValuer {
    function log_value() -> Value
}

const MAX_LOG_VALUES = 100

// Value.resolve repeatedly calls LogValue on v while it implements `LogValuer`,
// and returns the result.
// If v resolves to a group, the group's attributes' values are not recursively
// resolved.
// If the number of LogValue calls exceeds a threshold, a Value containing an
// error is returned.
// Resolve's return value is guaranteed not to be of Kind `KIND_LOG_VALUER`.
export function (mutable v: Value).resolve() -> Value {
    let mutable rv = Value {}
    _ = rv
    let orig = v
    defer function() {
        {
            let r = recover()
            if r != nil {
                rv = any_value(fmt::errorf("LogValue panicked\n%s", stack(3, 5)))
            }
        }
    }()
    {
        let mutable i = 0
        while i < MAX_LOG_VALUES {
            if v.kind() != KIND_LOG_VALUER {
                return v
            }
            v = v.log_valuer().log_value()
            i += 1
        }
    }
    let err = fmt::errorf("LogValue called too many times on Value of type %T", orig.any())
    return any_value(err)
}

function stack(skip: integer, n_frames: integer) -> string {
    let pcs = ([uintptr])::with_length(n_frames + 1)
    let n = runtime::callers(skip + 1, pcs)
    if n == 0 {
        return "(no stack)"
    }
    let mutable frames = runtime::callers_frames(pcs[..<n])
    let mutable b = strings::Builder {}
    let mutable i = 0
    loop {
        let (frame, more) = frames.next()
        fmt::fprintf(&b, "called from %s (%s:%d)\n", frame.function, frame.file, frame.line)
        if not more {
            break
        }
        i += 1
        if i >= n_frames {
            fmt::fprintf(&b, "(rest of stack elided)\n")
            break
        }
    }
    return b.string()
}
