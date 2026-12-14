// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/database/sql/driver/types.go
module driver

import fmt
import reflect
import strconv
import time
import uuid

// ValueConverter is the interface providing the ConvertValue method.
// Various implementations of ValueConverter are provided by the
// driver package to provide consistent implementations of conversions
// between drivers. The ValueConverters have several uses:
// - converting from the `Value` types as provided by the sql package
// into a database table's specific column type and making sure it
// fits, such as making sure a particular int64 fits in a
// table's uint16 column.
// - converting a value as given from the database into one of the
// driver `Value` types.
// - by the [database/sql] package, for converting from a driver's `Value` type
// to a user's type in a scan.
export interface ValueConverter {
    function convert_value(v: any) -> (Value, Error)
}

// Valuer is the interface providing the Value method.
// Errors returned by the `Value` method are wrapped by the database/sql package.
// This allows callers to use `errors::is` for precise error handling after operations
// like [database/sql.Query], [database/sql.Exec], or [database/sql.QueryRow].
// Types implementing Valuer interface are able to convert
// themselves to a driver `Value`.
export interface Valuer {
    function value() -> (Value, Error)
}

// bool_val is a `ValueConverter` that converts input values to bool.
// The conversion rules are:
// - booleans are returned unchanged
// - for integer types,
// 1 is true
// 0 is false,
// other integers are an error
// - for strings and [byte], same rules as `strconv::parse_bool`
// - all other types are an error
export let mutable bool_val: BoolType

struct BoolType {}

export function (BoolType).string() -> string {
    return "Bool"
}

export function (BoolType).convert_value(src: any) -> (Value, Error) {
    when src is {
        boolean as s => {
            return (s, nil)
        }
        string as s => {
            let (b, err) = strconv::parse_bool(s)
            if err != nil {
                return (nil, fmt::errorf("sql/driver: couldn't convert %q into type bool", s))
            }
            return (b, nil)
        }
        [byte] as s => {
            let (b, err) = strconv::parse_bool(s as string)
            if err != nil {
                return (nil, fmt::errorf("sql/driver: couldn't convert %q into type bool", s))
            }
            return (b, nil)
        }
    }
    let sv = reflect::value_of(src)
    when sv.kind() is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            let iv = sv.int()
            if iv == 1 or iv == 0 {
                return (iv == 1, nil)
            }
            return (nil, fmt::errorf("sql/driver: couldn't convert %d into type bool", iv))
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 => {
            let uv = sv.uint()
            if uv == 1 or uv == 0 {
                return (uv == 1, nil)
            }
            return (nil, fmt::errorf("sql/driver: couldn't convert %d into type bool", uv))
        }
    }
    return (nil, fmt::errorf("sql/driver: couldn't convert %v (%T) into type bool", src, src))
}

// int32_val is a `ValueConverter` that converts input values to int64,
// respecting the limits of an int32 value.
export let mutable int32_val: Int32Type

struct Int32Type {}

export function (Int32Type).convert_value(v: any) -> (Value, Error) {
    let rv = reflect::value_of(v)
    when rv.kind() is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            let i64 = rv.int()
            if i64 > (1 << 31) - 1 or i64 < -(1 << 31) {
                return (nil, fmt::errorf("sql/driver: value %d overflows int32", v))
            }
            return (i64, nil)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 => {
            let u64 = rv.uint()
            if u64 > (1 << 31) - 1 {
                return (nil, fmt::errorf("sql/driver: value %d overflows int32", v))
            }
            return (u64 as int64, nil)
        }
        reflect::STRING => {
            let (i, err) = strconv::atoi(rv.string())
            if err != nil {
                return (nil, fmt::errorf("sql/driver: value %q can't be converted to int32", v))
            }
            return (i as int64, nil)
        }
    }
    return (nil, fmt::errorf("sql/driver: unsupported value %v (type %T) converting to int32", v, v))
}

// string_val is a `ValueConverter` that converts its input to a string.
// If the value is already a string or [byte], it's unchanged.
// If the value is of another type, conversion to string is done
// with fmt.Sprintf("%v", v).
export let mutable string_val: StringType

struct StringType {}

export function (StringType).convert_value(v: any) -> (Value, Error) {
    when v is {
        string | [byte] => {
            return (v, nil)
        }
    }
    return (fmt::sprintf("%v", v), nil)
}

// Null is a type that implements `ValueConverter` by allowing nil
// values but otherwise delegating to another `ValueConverter`.
export struct Null {
    export converter: ValueConverter,
}

export function (n: Null).convert_value(v: any) -> (Value, Error) {
    if v == nil {
        return (nil, nil)
    }
    return n.converter.convert_value(v)
}

// NotNull is a type that implements `ValueConverter` by disallowing nil
// values but otherwise delegating to another `ValueConverter`.
export struct NotNull {
    export converter: ValueConverter,
}

export function (n: NotNull).convert_value(v: any) -> (Value, Error) {
    if v == nil {
        return (nil, fmt::errorf("nil value not allowed"))
    }
    return n.converter.convert_value(v)
}

// is_value reports whether v is a valid `Value` parameter type.
export function is_value(v: any) -> boolean {
    if v == nil {
        return true
    }
    when v is {
        [byte] | boolean | float | int64 | string | time::Time => {
            return true
        }
        DecimalDecompose => {
            return true
        }
    }
    return false
}

// is_scan_value is equivalent to `is_value`.
// It exists for compatibility.
export function is_scan_value(v: any) -> boolean {
    return is_value(v)
}

// default_parameter_converter is the default implementation of
// `ValueConverter` that's used when a `Stmt` doesn't implement
// `ColumnConverter`.
// DefaultParameterConverter returns its argument directly if
// IsValue(arg). Otherwise, if the argument implements `Valuer`, its
// Value method is used to return a `Value`. As a fallback, the provided
// argument's underlying type is used to convert it to a [Value]:
// underlying integer types are converted to int64, floats to float64,
// bool, string, and [byte] to themselves. If the argument is a nil
// pointer, defaultConverter.ConvertValue returns a nil `Value`.
// If the argument is a non-nil pointer, it is dereferenced and
// defaultConverter.ConvertValue is called recursively. Other types
// are an error.
export let mutable default_parameter_converter: DefaultConverter

struct DefaultConverter {}

let valuer_reflect_type = reflect::type_for<Valuer>()

// call_valuer_value returns vr.Value(), with one exception:
// If vr.Value is an auto-generated method on a pointer type and the
// pointer is nil, it would panic at runtime in the panicwrap
// method. Treat it like nil instead.
// Issue 8415.
// This is so people can implement driver.Value on value types and
// still use nil pointers to those types to mean nil/NULL, just like
// string/*string.
// This function is mirrored in the database/sql package.
function call_valuer_value(vr: Valuer) -> (Value, Error) {
    {
        let rv = reflect::value_of(vr)
        if rv.kind() == reflect::POINTER and rv.is_nil() and rv.type().elem().implements(valuer_reflect_type) {
            return (nil, nil)
        }
    }
    return vr.value()
}

export function (DefaultConverter).convert_value(v: any) -> (Value, Error) {
    if is_value(v) {
        return (v, nil)
    }
    when v is {
        Valuer as vr => {
            let (sv, err) = call_valuer_value(vr)
            if err != nil {
                return (nil, err)
            }
            if not is_value(sv) {
                return (nil, fmt::errorf("non-Value type %T returned from Value", sv))
            }
            return (sv, nil)
        }
        DecimalDecompose as vr => {
            return (vr, nil)
        }
        uuid::UUID as vr => {
            return (vr.string(), nil)
        }
    }
    let rv = reflect::value_of(v)
    when rv.kind() is {
        reflect::POINTER => {
            if rv.is_nil() {
                return (nil, nil)
            } else {
                return DefaultConverter {}.convert_value(rv.elem().interface())
            }
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return (rv.int(), nil)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 => {
            return (rv.uint() as int64, nil)
        }
        reflect::UINT64 => {
            let u64 = rv.uint()
            if u64 >= 1 << 63 {
                return (nil, fmt::errorf("uint64 values with high bit set are not supported"))
            }
            return (u64 as int64, nil)
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            return (rv.float(), nil)
        }
        reflect::BOOL => {
            return (rv.bool(), nil)
        }
        reflect::SLICE => {
            let ek = rv.type().elem().kind()
            if ek == reflect::UINT8 {
                return (rv.bytes(), nil)
            }
            return (nil, fmt::errorf("unsupported type %T, a slice of %s", v, ek))
        }
        reflect::STRING => {
            return (rv.string(), nil)
        }
    }
    return (nil, fmt::errorf("unsupported type %T, a %s", v, rv.kind()))
}

interface DecimalDecompose {
    function decompose(buf: [byte]) -> (byte, boolean, [byte], int32)
}
