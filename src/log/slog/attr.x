// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/attr.go
module slog

import time as time_pkg

// An Attr is a key-value pair.
export struct Attr {
    export key: string,
    export value: Value,
}

// string_val returns an Attr for a string value.
export function string_val(key: string, value: string) -> Attr {
    return Attr { key: key, value: string_value(value) }
}

// int64_val returns an Attr for an int64.
export function int64_val(key: string, value: int64) -> Attr {
    return Attr { key: key, value: int64_value(value) }
}

// int_val converts an int to an int64 and returns
// an Attr with that value.
export function int_val(key: string, value: integer) -> Attr {
    return int64_val(key, value as int64)
}

// uint64_val returns an Attr for a uint64.
export function uint64_val(key: string, v: uint64) -> Attr {
    return Attr { key: key, value: uint64_value(v) }
}

// float64_val returns an Attr for a floating-point number.
export function float64_val(key: string, v: float) -> Attr {
    return Attr { key: key, value: float64_value(v) }
}

// bool_val returns an Attr for a bool.
export function bool_val(key: string, v: boolean) -> Attr {
    return Attr { key: key, value: bool_value(v) }
}

// time returns an Attr for a `time_pkg::Time`.
// It discards the monotonic portion.
export function time(key: string, v: time_pkg::Time) -> Attr {
    return Attr { key: key, value: time_value(v) }
}

// duration returns an Attr for a `time_pkg::Duration`.
export function duration(key: string, v: time_pkg::Duration) -> Attr {
    return Attr { key: key, value: duration_value(v) }
}

// group returns an Attr for a Group `Value`.
// The first argument is the key; the remaining arguments
// are converted to Attrs as in `Logger.log`.
// Use Group to collect several key-value pairs under a single
// key on a log line, or as the result of LogValue
// in order to log a single value as multiple Attrs.
export function group(key: string, args: [any]...) -> Attr {
    return Attr { key: key, value: group_value(args_to_attr_slice(args)...) }
}

// group_attrs returns an Attr for a Group `Value`
// consisting of the given Attrs.
// GroupAttrs is a more efficient version of `group`
// that accepts only `Attr` values.
export function group_attrs(key: string, attrs: [Attr]...) -> Attr {
    return Attr { key: key, value: group_value(attrs...) }
}

function args_to_attr_slice(mutable args: [any]) -> [Attr] {
    let mutable attr = Attr {}
    let mutable attrs: [Attr] = nil
    while args.length() > 0 {
        (attr, args) = args_to_attr(args)
        attrs = attrs.appending(attr)
    }
    return attrs
}

// any_val returns an Attr for the supplied value.
// See `any_value` for how values are treated.
export function any_val(key: string, value: any) -> Attr {
    return Attr { key: key, value: any_value(value) }
}

// Attr.equal reports whether a and b have equal keys and values.
export function (a: Attr).equal(b: Attr) -> boolean {
    return a.key == b.key and a.value.equal(b.value)
}

export function (a: Attr).string() -> string {
    return a.key + "=" + a.value.string()
}

// Attr.is_empty reports whether a has an empty key and a nil value.
// That can be written as Attr{} or Any("", nil).
function (a: Attr).is_empty() -> boolean {
    return a.key == "" and a.value.num == 0 and a.value.any_field == nil
}
