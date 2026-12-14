// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Represents JSON data structure using native Go types: booleans, floats,
// strings, arrays, and maps.
//go:build !goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/decode.go
module json

import encoding
import encoding.base64
import fmt
import reflect
import strconv
import strings
import unicode
import unicode.utf16
import unicode.utf8

// unmarshal parses the JSON-encoded data and stores the result
// in the value pointed to by v. If v is nil or not a pointer,
// Unmarshal returns an `InvalidUnmarshalError`.
// Unmarshal uses the inverse of the encodings that
// [Marshal] uses, allocating maps, slices, and pointers as necessary,
// with the following additional rules:
// To unmarshal JSON into a pointer, Unmarshal first handles the case of
// the JSON being the JSON literal null. In that case, Unmarshal sets
// the pointer to nil. Otherwise, Unmarshal unmarshals the JSON into
// the value pointed at by the pointer. If the pointer is nil, Unmarshal
// allocates a new value for it to point to.
// To unmarshal JSON into a value implementing `Unmarshaler`,
// Unmarshal calls that value's `Unmarshaler.unmarshal_json` method, including
// when the input is a JSON null.
// Otherwise, if the value implements `encoding::TextUnmarshaler`
// and the input is a JSON quoted string, Unmarshal calls
// [encoding.TextUnmarshaler.UnmarshalText] with the unquoted form of the string.
// To unmarshal JSON into a struct, Unmarshal matches incoming object keys to
// the keys used by [Marshal] (either the struct field name or its tag),
// ignoring case. If multiple struct fields match an object key, an exact case
// match is preferred over a case-insensitive one.
// Incoming object members are processed in the order observed. If an object
// includes duplicate keys, later duplicates will replace or be merged into
// prior values.
// To unmarshal JSON into an interface value,
// Unmarshal stores one of these in the interface value:
// - bool, for JSON booleans
// - float64, for JSON numbers
// - string, for JSON strings
// - []any, for JSON arrays
// - map[string]any, for JSON objects
// - nil for JSON null
// To unmarshal a JSON array into a slice, Unmarshal decodes each JSON array
// element into the corresponding slice element, reusing existing slice
// elements in-place. The slice grows to accommodate additional elements,
// or is truncated if the JSON array is shorter.
// As a special case, to unmarshal an empty JSON array into a slice,
// Unmarshal replaces the slice with a new empty slice.
// To unmarshal a JSON array into a Go array, Unmarshal decodes
// JSON array elements into corresponding Go array elements.
// If the Go array is smaller than the JSON array,
// the additional JSON array elements are discarded.
// If the JSON array is smaller than the Go array,
// the additional Go array elements are set to zero values.
// To unmarshal a JSON object into a map, Unmarshal first establishes a map to
// use. If the map is nil, Unmarshal allocates a new map. Otherwise Unmarshal
// reuses the existing map, keeping existing entries. Unmarshal then stores
// key-value pairs from the JSON object into the map. The map's key type must
// either be any string type, an integer, or implement `encoding::TextUnmarshaler`.
// If the JSON-encoded data contain a syntax error, Unmarshal returns a [SyntaxError].
// If a JSON value is not appropriate for a given target type,
// or if a JSON number overflows the target type, Unmarshal
// skips that field and completes the unmarshaling as best it can.
// If no more serious errors are encountered, Unmarshal returns
// an `UnmarshalTypeError` describing the earliest such error. In any
// case, it's not guaranteed that all the remaining fields following
// the problematic one will be unmarshaled into the target object.
// The JSON null value unmarshals into an interface, map, pointer, or slice
// by setting that Go value to nil. Because null is often used in JSON to mean
// “not present,” unmarshaling a JSON null into any other Go type has no effect
// on the value and produces no error.
// When unmarshaling quoted strings, invalid UTF-8 or
// invalid UTF-16 surrogate pairs are not treated as an error.
// Instead, they are replaced by the Unicode replacement
// character U+FFFD.
export function unmarshal(data: [byte], v: any) -> Error {
    let mutable d = DecodeState {}
    let err = check_valid(data, &d.scan)
    if err != nil {
        return err
    }
    d.init(data)
    return d.unmarshal(v)
}

// Unmarshaler is the interface implemented by types
// that can unmarshal a JSON description of themselves.
// The input can be assumed to be a valid encoding of
// a JSON value. UnmarshalJSON must copy the JSON data
// if it wishes to retain the data after returning.
export interface Unmarshaler {
    function unmarshal_json(_: [byte]) -> Error
}

// An UnmarshalTypeError describes a JSON value that was
// not appropriate for a value of a specific Go type.
export struct UnmarshalTypeError {
    export value: string,
    export type: reflect::Type,
    export offset: int64,
    export struct: string,
    export field: string,
}

export function (e: &UnmarshalTypeError).error() -> string {
    if e.struct != "" or e.field != "" {
        return "json: cannot unmarshal " + e.value + " into Go struct field " + e.struct + "." + e.field + " of type " + e.type.string()
    }
    return "json: cannot unmarshal " + e.value + " into Go value of type " + e.type.string()
}

// An UnmarshalFieldError describes a JSON object key that
// led to an unexported (and therefore unwritable) struct field.
// Deprecated: No longer used; kept for compatibility.
export struct UnmarshalFieldError {
    export key: string,
    export type: reflect::Type,
    export field: reflect::StructField,
}

export function (e: &UnmarshalFieldError).error() -> string {
    return "json: cannot unmarshal object key " + strconv::quote(e.key) + " into unexported field " + e.field.name + " of type " + e.type.string()
}

// An InvalidUnmarshalError describes an invalid argument passed to `unmarshal`.
// (The argument to `unmarshal` must be a non-nil pointer.)
export struct InvalidUnmarshalError {
    export type: reflect::Type,
}

export function (e: &InvalidUnmarshalError).error() -> string {
    if e.type == nil {
        return "json: Unmarshal(nil)"
    }
    if e.type.kind() != reflect::POINTER {
        return "json: Unmarshal(non-pointer " + e.type.string() + ")"
    }
    return "json: Unmarshal(nil " + e.type.string() + ")"
}

function (mutable d: &DecodeState).unmarshal(v: any) -> Error {
    let rv = reflect::value_of(v)
    if rv.kind() != reflect::POINTER or rv.is_nil() {
        return &InvalidUnmarshalError { type: reflect::type_of(v) }
    }
    d.scan.reset()
    d.scan_while(scan_skip_space)
    let err = d.value(rv)
    if err != nil {
        return d.add_error_context(err)
    }
    return d.saved_error
}

// A Number represents a JSON number literal.
export type Number = string

// Number.string returns the literal text of the number.
export function (n: Number).string() -> string {
    return n as string
}

// Number.float64 returns the number as a float64.
export function (n: Number).float64() -> (float, Error) {
    return strconv::parse_float(n as string, 64)
}

// Number.int64 returns the number as an int64.
export function (n: Number).int64() -> (int64, Error) {
    return strconv::parse_int(n as string, 10, 64)
}

// An errorContext provides context for type errors during decoding.
struct ErrorContext {
    export struct: reflect::Type,
    export field_stack: [string],
}

// DecodeState represents the state while decoding a JSON value.
struct DecodeState {
    data: [byte],
    off: integer,
    opcode: integer,
    scan: Scanner,
    error_context: &ErrorContext,
    saved_error: Error,
    use_number: boolean,
    disallow_unknown_fields: boolean,
}

// DecodeState.read_index returns the position of the last byte read.
function (d: &DecodeState).read_index() -> integer {
    return d.off - 1
}

// PHASE_PANIC_MSG is used as a panic message when we end up with something that
// shouldn't happen. It can indicate a bug in the JSON decoder, or that
// something is editing the data slice while the decoder executes.
const PHASE_PANIC_MSG = "JSON decoder out of sync - data changing underfoot?"

function (mutable d: &DecodeState).init(data: [byte]) -> &DecodeState {
    d.data = data
    d.off = 0
    d.saved_error = nil
    if d.error_context != nil {
        d.error_context.struct = nil
        d.error_context.field_stack = d.error_context.field_stack[..<0]
    }
    return d
}

// DecodeState.save_error saves the first err it is called with,
// for reporting at the end of the unmarshal.
function (mutable d: &DecodeState).save_error(err: Error) {
    if d.saved_error == nil {
        d.saved_error = d.add_error_context(err)
    }
}

// DecodeState.add_error_context returns a new error enhanced with information from d.errorContext
function (d: &DecodeState).add_error_context(err: Error) -> Error {
    if d.error_context != nil and (d.error_context.struct != nil or d.error_context.field_stack.length() > 0) {
        when err is {
            &UnmarshalTypeError as err => {
                err.struct = d.error_context.struct.name()
                let mutable field_stack = d.error_context.field_stack
                if err.field != "" {
                    field_stack = field_stack.appending(err.field)
                }
                err.field = strings::join(field_stack, ".")
            }
        }
    }
    return err
}

// DecodeState.skip scans to the end of what was started.
function (mutable d: &DecodeState).skip() {
    let s = &d.scan
    let data = d.data
    let mutable i = d.off
    let depth = s.parse_state.length()
    loop {
        let op = s.step(s, data[i])
        i += 1
        if s.parse_state.length() < depth {
            d.off = i
            d.opcode = op
            return
        }
    }
}

// DecodeState.scan_next processes the byte at d.data[d.off].
function (mutable d: &DecodeState).scan_next() {
    if d.off < d.data.length() {
        d.opcode = d.scan.step(&d.scan, d.data[d.off])
        d.off += 1
    } else {
        d.opcode = d.scan.eof()
        d.off = d.data.length() + 1
    }
}

// DecodeState.scan_while processes bytes in d.data[d.off:] until it
// receives a scan code not equal to op.
function (mutable d: &DecodeState).scan_while(op: integer) {
    let s = &d.scan
    let data = d.data
    let mutable i = d.off
    while i < data.length() {
        let new_op = s.step(s, data[i])
        i += 1
        if new_op != op {
            d.opcode = new_op
            d.off = i
            return
        }
    }
    d.off = data.length() + 1
    d.opcode = d.scan.eof()
}

// DecodeState.rescan_literal is similar to scanWhile(scanContinue), but it specialises the
// common case where we're decoding a literal. The decoder scans the input
// twice, once for syntax errors and to check the length of the value, and the
// second to perform the decoding.
// Only in the second step do we use decodeState to tokenize literals, so we
// know there aren't any syntax errors. We can take advantage of that knowledge,
// and scan a literal's bytes much more quickly.
function (mutable d: &DecodeState).rescan_literal() {
    let data = d.data
    let mutable i = d.off
    label 'switch:
    when data[i - 1] is {
        '"' => {
            while i < data.length() {
                when data[i] is {
                    '\\' => {
                        i += 1
                    }
                    '"' => {
                        i += 1
                        break 'switch
                    }
                }
                i += 1
            }
        }
        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' | '-' => {
            while i < data.length() {
                when data[i] is {
                    '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' | '.' | 'e' | 'E' | '+' | '-' => {
                    }
                    _ => {
                        break 'switch
                    }
                }
                i += 1
            }
        }
        't' => {
            i += "rue".length()
        }
        'f' => {
            i += "alse".length()
        }
        'n' => {
            i += "ull".length()
        }
    }
    if i < data.length() {
        d.opcode = state_end_value(&d.scan, data[i])
    } else {
        d.opcode = scan_end
    }
    d.off = i + 1
}

// DecodeState.value consumes a JSON value from d.data[d.off-1:], decoding into v, and
// reads the following byte ahead. If v is invalid, the value is discarded.
// The first byte of the value has been read already.
function (mutable d: &DecodeState).value(v: reflect::Value) -> Error {
    when d.opcode is {
        scan_begin_array => {
            if v.is_valid() {
                {
                    let err = d.array(v)
                    if err != nil {
                        return err
                    }
                }
            } else {
                d.skip()
            }
            d.scan_next()
        }
        scan_begin_object => {
            if v.is_valid() {
                {
                    let err = d.object(v)
                    if err != nil {
                        return err
                    }
                }
            } else {
                d.skip()
            }
            d.scan_next()
        }
        scan_begin_literal => {
            let start = d.read_index()
            d.rescan_literal()
            if v.is_valid() {
                {
                    let err = d.literal_store(d.data[start..<d.read_index()], v, false)
                    if err != nil {
                        return err
                    }
                }
            }
        }
        _ => {
            panic(PHASE_PANIC_MSG)
        }
    }
    return nil
}

struct UnquotedValue {}

// DecodeState.value_quoted is like value but decodes a
// quoted string literal or literal null into an interface value.
// If it finds anything other than a quoted string literal or null,
// valueQuoted returns unquotedValue{}.
function (mutable d: &DecodeState).value_quoted() -> any {
    when d.opcode is {
        scan_begin_array | scan_begin_object => {
            d.skip()
            d.scan_next()
        }
        scan_begin_literal => {
            let v = d.literal_interface()
            when v is {
                nil | string => {
                    return v
                }
            }
        }
        _ => {
            panic(PHASE_PANIC_MSG)
        }
    }
    return UnquotedValue {}
}

// indirect walks down v allocating pointers as needed,
// until it gets to a non-pointer.
// If it encounters an Unmarshaler, indirect stops and returns that.
// If decodingNull is true, indirect stops at the first settable pointer so it
// can be set to nil.
function indirect(mutable v: reflect::Value, decoding_null: boolean) -> (Unmarshaler, encoding::TextUnmarshaler, reflect::Value) {
    let v0 = v
    let mutable have_addr = false
    if v.kind() != reflect::POINTER and v.type().name() != "" and v.can_addr() {
        have_addr = true
        v = v.addr()
    }
    loop {
        if v.kind() == reflect::INTERFACE and not v.is_nil() {
            let e = v.elem()
            if e.kind() == reflect::POINTER and not e.is_nil() and (not decoding_null or e.elem().kind() == reflect::POINTER) {
                have_addr = false
                v = e
                continue
            }
        }
        if v.kind() != reflect::POINTER {
            break
        }
        if decoding_null and v.can_set() {
            break
        }
        if v.elem().kind() == reflect::INTERFACE and v.elem().elem().equal(v) {
            v = v.elem()
            break
        }
        if v.is_nil() {
            v.set(reflect::new(v.type().elem()))
        }
        if v.type().num_method() > 0 and v.can_interface() {
            {
                let (u, ok) = reflect::type_assert<Unmarshaler>(v)
                if ok {
                    return (u, nil, reflect::Value {})
                }
            }
            if not decoding_null {
                {
                    let (u, ok) = reflect::type_assert<encoding::TextUnmarshaler>(v)
                    if ok {
                        return (nil, u, reflect::Value {})
                    }
                }
            }
        }
        if have_addr {
            v = v0
            have_addr = false
        } else {
            v = v.elem()
        }
    }
    return (nil, nil, v)
}

// DecodeState.array consumes an array from d.data[d.off-1:], decoding into v.
// The first byte of the array ('[') has been read already.
function (mutable d: &DecodeState).array(mutable v: reflect::Value) -> Error {
    let (u, ut, pv) = indirect(v, false)
    if u != nil {
        let start = d.read_index()
        d.skip()
        return u.unmarshal_json(d.data[start..<d.off])
    }
    if ut != nil {
        d.save_error(&UnmarshalTypeError { value: "array", type: v.type(), offset: d.off as int64 })
        d.skip()
        return nil
    }
    v = pv
    when v.kind() is {
        reflect::INTERFACE => {
            if v.num_method() == 0 {
                let ai = d.array_interface()
                v.set(reflect::value_of(ai))
                return nil
            }
            {
                d.save_error(&UnmarshalTypeError { value: "array", type: v.type(), offset: d.off as int64 })
                d.skip()
                return nil
            }
        }
        reflect::ARRAY | reflect::SLICE => {
            break
        }
        _ => {
            d.save_error(&UnmarshalTypeError { value: "array", type: v.type(), offset: d.off as int64 })
            d.skip()
            return nil
        }
    }
    let mutable i = 0
    loop {
        d.scan_while(scan_skip_space)
        if d.opcode == scan_end_array {
            break
        }
        if v.kind() == reflect::SLICE {
            if i >= v.cap() {
                v.grow(1)
            }
            if i >= v.len() {
                v.set_len(i + 1)
            }
        }
        if i < v.len() {
            {
                let err = d.value(v.index(i))
                if err != nil {
                    return err
                }
            }
        } else {
            {
                let err = d.value(reflect::Value {})
                if err != nil {
                    return err
                }
            }
        }
        i += 1
        if d.opcode == scan_skip_space {
            d.scan_while(scan_skip_space)
        }
        if d.opcode == scan_end_array {
            break
        }
        if d.opcode != scan_array_value {
            panic(PHASE_PANIC_MSG)
        }
    }
    if i < v.len() {
        if v.kind() == reflect::ARRAY {
            while i < v.len() {
                v.index(i).set_zero()
                i += 1
            }
        } else {
            v.set_len(i)
        }
    }
    if i == 0 and v.kind() == reflect::SLICE {
        v.set(reflect::make_slice(v.type(), 0, 0))
    }
    return nil
}

let null_literal = "null" as [byte]

let text_unmarshaler_type = reflect::type_for<encoding::TextUnmarshaler>()

// DecodeState.object consumes an object from d.data[d.off-1:], decoding into v.
// The first byte ('{') of the object has been read already.
function (mutable d: &DecodeState).object(mutable v: reflect::Value) -> Error {
    let (u, ut, pv) = indirect(v, false)
    if u != nil {
        let start = d.read_index()
        d.skip()
        return u.unmarshal_json(d.data[start..<d.off])
    }
    if ut != nil {
        d.save_error(&UnmarshalTypeError { value: "object", type: v.type(), offset: d.off as int64 })
        d.skip()
        return nil
    }
    v = pv
    let t = v.type()
    if v.kind() == reflect::INTERFACE and v.num_method() == 0 {
        let oi = d.object_interface()
        v.set(reflect::value_of(oi))
        return nil
    }
    let mutable fields: StructFields = any::zero()
    when v.kind() is {
        reflect::MAP => {
            when t.key().kind() is {
                reflect::STRING | reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
                }
                _ => {
                    if not reflect::pointer_to(t.key()).implements(text_unmarshaler_type) {
                        d.save_error(&UnmarshalTypeError { value: "object", type: t, offset: d.off as int64 })
                        d.skip()
                        return nil
                    }
                }
            }
            if v.is_nil() {
                v.set(reflect::make_map(t))
            }
        }
        reflect::STRUCT => {
            fields = cached_type_fields(t)
        }
        _ => {
            d.save_error(&UnmarshalTypeError { value: "object", type: t, offset: d.off as int64 })
            d.skip()
            return nil
        }
    }
    let mutable map_elem = reflect::Value {}
    let mutable orig_error_context = ErrorContext {}
    if d.error_context != nil {
        orig_error_context = *d.error_context
    }
    loop {
        d.scan_while(scan_skip_space)
        if d.opcode == scan_end_object {
            break
        }
        if d.opcode != scan_begin_literal {
            panic(PHASE_PANIC_MSG)
        }
        let start = d.read_index()
        d.rescan_literal()
        let item = d.data[start..<d.read_index()]
        let (key, ok) = unquote_bytes(item)
        if not ok {
            panic(PHASE_PANIC_MSG)
        }
        let mutable subv = reflect::Value {}
        let mutable destring = false
        if v.kind() == reflect::MAP {
            let elem_type = t.elem()
            if not map_elem.is_valid() {
                map_elem = reflect::new(elem_type).elem()
            } else {
                map_elem.set_zero()
            }
            subv = map_elem
        } else {
            let mutable f = fields.by_exact_name[key as string]
            if f == nil {
                f = fields.by_folded_name[fold_name(key) as string]
            }
            if f != nil {
                subv = v
                destring = f.quoted
                if d.error_context == nil {
                    d.error_context = &ErrorContext {}
                }
                for (i, ind) in f.index {
                    if subv.kind() == reflect::POINTER {
                        if subv.is_nil() {
                            if not subv.can_set() {
                                d.save_error(fmt::errorf("json: cannot set embedded pointer to unexported struct: %v", subv.type().elem()))
                                subv = reflect::Value {}
                                destring = false
                                break
                            }
                            subv.set(reflect::new(subv.type().elem()))
                        }
                        subv = subv.elem()
                    }
                    if i < f.index.length() - 1 {
                        d.error_context.field_stack = d.error_context.field_stack.appending(subv.type().field(ind).name)
                    }
                    subv = subv.field(ind)
                }
                d.error_context.struct = t
                d.error_context.field_stack = d.error_context.field_stack.appending(f.name)
            } else if d.disallow_unknown_fields {
                d.save_error(fmt::errorf("json: unknown field %q", key))
            }
        }
        if d.opcode == scan_skip_space {
            d.scan_while(scan_skip_space)
        }
        if d.opcode != scan_object_key {
            panic(PHASE_PANIC_MSG)
        }
        d.scan_while(scan_skip_space)
        if destring {
            when d.value_quoted() is {
                nil => {
                    {
                        let err = d.literal_store(null_literal, subv, false)
                        if err != nil {
                            return err
                        }
                    }
                }
                string as qv => {
                    {
                        let err = d.literal_store(qv as [byte], subv, true)
                        if err != nil {
                            return err
                        }
                    }
                }
                _ => {
                    d.save_error(fmt::errorf("json: invalid use of ,string struct tag, trying to unmarshal unquoted value into %v", subv.type()))
                }
            }
        } else {
            {
                let err = d.value(subv)
                if err != nil {
                    return err
                }
            }
        }
        if v.kind() == reflect::MAP {
            let kt = t.key()
            let mutable kv = reflect::Value {}
            if reflect::pointer_to(kt).implements(text_unmarshaler_type) {
                kv = reflect::new(kt)
                {
                    let err = d.literal_store(item, kv, true)
                    if err != nil {
                        return err
                    }
                }
                kv = kv.elem()
            } else {
                when kt.kind() is {
                    reflect::STRING => {
                        kv = reflect::new(kt).elem()
                        kv.set_string(key as string)
                    }
                    reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                        let s = key as string
                        let (n, err) = strconv::parse_int(s, 10, 64)
                        if err != nil or kt.overflow_int(n) {
                            d.save_error(&UnmarshalTypeError { value: "number " + s, type: kt, offset: (start + 1) as int64 })
                            break
                        }
                        kv = reflect::new(kt).elem()
                        kv.set_int(n)
                    }
                    reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
                        let s = key as string
                        let (n, err) = strconv::parse_uint(s, 10, 64)
                        if err != nil or kt.overflow_uint(n) {
                            d.save_error(&UnmarshalTypeError { value: "number " + s, type: kt, offset: (start + 1) as int64 })
                            break
                        }
                        kv = reflect::new(kt).elem()
                        kv.set_uint(n)
                    }
                    _ => {
                        panic("json: Unexpected key type")
                    }
                }
            }
            if kv.is_valid() {
                v.set_map_index(kv, subv)
            }
        }
        if d.opcode == scan_skip_space {
            d.scan_while(scan_skip_space)
        }
        if d.error_context != nil {
            d.error_context.field_stack = d.error_context.field_stack[..<orig_error_context.field_stack.length()]
            d.error_context.struct = orig_error_context.struct
        }
        if d.opcode == scan_end_object {
            break
        }
        if d.opcode != scan_object_value {
            panic(PHASE_PANIC_MSG)
        }
    }
    return nil
}

// DecodeState.convert_number converts the number literal s to a float64 or a Number
// depending on the setting of d.useNumber.
function (d: &DecodeState).convert_number(s: string) -> (any, Error) {
    if d.use_number {
        return (s as Number, nil)
    }
    let (f, err) = strconv::parse_float(s, 64)
    if err != nil {
        return (nil, &UnmarshalTypeError { value: "number " + s, type: reflect::type_for<float>(), offset: d.off as int64 })
    }
    return (f, nil)
}

let number_type = reflect::type_for<Number>()

// DecodeState.literal_store decodes a literal stored in item into v.
// fromQuoted indicates whether this literal came from unwrapping a
// string from the ",string" struct tag option. this is used only to
// produce more helpful error messages.
function (mutable d: &DecodeState).literal_store(item: [byte], mutable v: reflect::Value, from_quoted: boolean) -> Error {
    if item.length() == 0 {
        d.save_error(fmt::errorf("json: invalid use of ,string struct tag, trying to unmarshal %q into %v", item, v.type()))
        return nil
    }
    let is_null = item[0] == 'n'
    let (u, ut, pv) = indirect(v, is_null)
    if u != nil {
        return u.unmarshal_json(item)
    }
    if ut != nil {
        if item[0] != '"' {
            if from_quoted {
                d.save_error(fmt::errorf("json: invalid use of ,string struct tag, trying to unmarshal %q into %v", item, v.type()))
                return nil
            }
            let mutable val = "number"
            when item[0] is {
                'n' => {
                    val = "null"
                }
                't' | 'f' => {
                    val = "bool"
                }
            }
            d.save_error(&UnmarshalTypeError { value: val, type: v.type(), offset: d.read_index() as int64 })
            return nil
        }
        let (s, ok) = unquote_bytes(item)
        if not ok {
            if from_quoted {
                return fmt::errorf("json: invalid use of ,string struct tag, trying to unmarshal %q into %v", item, v.type())
            }
            panic(PHASE_PANIC_MSG)
        }
        return ut.unmarshal_text(s)
    }
    v = pv
    {
        let c = item[0]
        when c is {
            'n' => {
                if from_quoted and item as string != "null" {
                    d.save_error(fmt::errorf("json: invalid use of ,string struct tag, trying to unmarshal %q into %v", item, v.type()))
                    break
                }
                when v.kind() is {
                    reflect::INTERFACE | reflect::POINTER | reflect::MAP | reflect::SLICE => {
                        v.set_zero()
                    }
                }
            }
            't' | 'f' => {
                let value = item[0] == 't'
                if from_quoted and item as string != "true" and item as string != "false" {
                    d.save_error(fmt::errorf("json: invalid use of ,string struct tag, trying to unmarshal %q into %v", item, v.type()))
                    break
                }
                when v.kind() is {
                    reflect::BOOL => {
                        v.set_bool(value)
                    }
                    reflect::INTERFACE => {
                        if v.num_method() == 0 {
                            v.set(reflect::value_of(value))
                        } else {
                            d.save_error(&UnmarshalTypeError { value: "bool", type: v.type(), offset: d.read_index() as int64 })
                        }
                    }
                    _ => {
                        if from_quoted {
                            d.save_error(fmt::errorf("json: invalid use of ,string struct tag, trying to unmarshal %q into %v", item, v.type()))
                        } else {
                            d.save_error(&UnmarshalTypeError { value: "bool", type: v.type(), offset: d.read_index() as int64 })
                        }
                    }
                }
            }
            '"' => {
                let (s, ok) = unquote_bytes(item)
                if not ok {
                    if from_quoted {
                        return fmt::errorf("json: invalid use of ,string struct tag, trying to unmarshal %q into %v", item, v.type())
                    }
                    panic(PHASE_PANIC_MSG)
                }
                when v.kind() is {
                    reflect::SLICE => {
                        if v.type().elem().kind() != reflect::UINT8 {
                            d.save_error(&UnmarshalTypeError { value: "string", type: v.type(), offset: d.read_index() as int64 })
                            break
                        }
                        let b = ([byte])::with_length(base64::std_encoding.decoded_len(s.length()))
                        let (n, err) = base64::std_encoding.decode(b, s)
                        if err != nil {
                            d.save_error(err)
                            break
                        }
                        v.set_bytes(b[..<n])
                    }
                    reflect::STRING => {
                        let t = s as string
                        if v.type() == number_type and not is_valid_number(t) {
                            return fmt::errorf("json: invalid number literal, trying to unmarshal %q into Number", item)
                        }
                        v.set_string(t)
                    }
                    reflect::INTERFACE => {
                        if v.num_method() == 0 {
                            v.set(reflect::value_of(s as string))
                        } else {
                            d.save_error(&UnmarshalTypeError { value: "string", type: v.type(), offset: d.read_index() as int64 })
                        }
                    }
                    _ => {
                        d.save_error(&UnmarshalTypeError { value: "string", type: v.type(), offset: d.read_index() as int64 })
                    }
                }
            }
            _ => {
                if c != '-' and (c < '0' or c > '9') {
                    if from_quoted {
                        return fmt::errorf("json: invalid use of ,string struct tag, trying to unmarshal %q into %v", item, v.type())
                    }
                    panic(PHASE_PANIC_MSG)
                }
                when v.kind() is {
                    reflect::INTERFACE => {
                        let (n, err) = d.convert_number(item as string)
                        if err != nil {
                            d.save_error(err)
                            break
                        }
                        if v.num_method() != 0 {
                            d.save_error(&UnmarshalTypeError { value: "number", type: v.type(), offset: d.read_index() as int64 })
                            break
                        }
                        v.set(reflect::value_of(n))
                    }
                    reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                        let (n, err) = strconv::parse_int(item as string, 10, 64)
                        if err != nil or v.overflow_int(n) {
                            d.save_error(&UnmarshalTypeError { value: "number " + (item as string), type: v.type(), offset: d.read_index() as int64 })
                            break
                        }
                        v.set_int(n)
                    }
                    reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
                        let (n, err) = strconv::parse_uint(item as string, 10, 64)
                        if err != nil or v.overflow_uint(n) {
                            d.save_error(&UnmarshalTypeError { value: "number " + (item as string), type: v.type(), offset: d.read_index() as int64 })
                            break
                        }
                        v.set_uint(n)
                    }
                    reflect::FLOAT32 | reflect::FLOAT64 => {
                        let (n, err) = strconv::parse_float(item as string, v.type().bits())
                        if err != nil or v.overflow_float(n) {
                            d.save_error(&UnmarshalTypeError { value: "number " + (item as string), type: v.type(), offset: d.read_index() as int64 })
                            break
                        }
                        v.set_float(n)
                    }
                    _ => {
                        if v.kind() == reflect::STRING and v.type() == number_type {
                            v.set_string(item as string)
                            break
                        }
                        if from_quoted {
                            return fmt::errorf("json: invalid use of ,string struct tag, trying to unmarshal %q into %v", item, v.type())
                        }
                        d.save_error(&UnmarshalTypeError { value: "number", type: v.type(), offset: d.read_index() as int64 })
                    }
                }
            }
        }
    }
    return nil
}

// DecodeState.value_interface is like value but returns any.
function (mutable d: &DecodeState).value_interface() -> any {
    let mutable val: any = nil
    when d.opcode is {
        scan_begin_array => {
            val = d.array_interface()
            d.scan_next()
        }
        scan_begin_object => {
            val = d.object_interface()
            d.scan_next()
        }
        scan_begin_literal => {
            val = d.literal_interface()
        }
        _ => {
            panic(PHASE_PANIC_MSG)
        }
    }
    return val
}

// DecodeState.array_interface is like array but returns []any.
function (mutable d: &DecodeState).array_interface() -> [any] {
    let mutable v = ([any])::with_length(0)
    loop {
        d.scan_while(scan_skip_space)
        if d.opcode == scan_end_array {
            break
        }
        v = v.appending(d.value_interface())
        if d.opcode == scan_skip_space {
            d.scan_while(scan_skip_space)
        }
        if d.opcode == scan_end_array {
            break
        }
        if d.opcode != scan_array_value {
            panic(PHASE_PANIC_MSG)
        }
    }
    return v
}

// DecodeState.object_interface is like object but returns map[string]any.
function (mutable d: &DecodeState).object_interface() -> {string: any} {
    let mutable m = ({string: any})::new()
    loop {
        d.scan_while(scan_skip_space)
        if d.opcode == scan_end_object {
            break
        }
        if d.opcode != scan_begin_literal {
            panic(PHASE_PANIC_MSG)
        }
        let start = d.read_index()
        d.rescan_literal()
        let item = d.data[start..<d.read_index()]
        let (key, ok) = unquote(item)
        if not ok {
            panic(PHASE_PANIC_MSG)
        }
        if d.opcode == scan_skip_space {
            d.scan_while(scan_skip_space)
        }
        if d.opcode != scan_object_key {
            panic(PHASE_PANIC_MSG)
        }
        d.scan_while(scan_skip_space)
        m[key] = d.value_interface()
        if d.opcode == scan_skip_space {
            d.scan_while(scan_skip_space)
        }
        if d.opcode == scan_end_object {
            break
        }
        if d.opcode != scan_object_value {
            panic(PHASE_PANIC_MSG)
        }
    }
    return m
}

// DecodeState.literal_interface consumes and returns a literal from d.data[d.off-1:] and
// it reads the following byte ahead. The first byte of the literal has been
// read already (that's how the caller knows it's a literal).
function (mutable d: &DecodeState).literal_interface() -> any {
    let start = d.read_index()
    d.rescan_literal()
    let item = d.data[start..<d.read_index()]
    {
        let c = item[0]
        when c is {
            'n' => {
                return nil
            }
            't' | 'f' => {
                return c == 't'
            }
            '"' => {
                let (s, ok) = unquote(item)
                if not ok {
                    panic(PHASE_PANIC_MSG)
                }
                return s
            }
            _ => {
                if c != '-' and (c < '0' or c > '9') {
                    panic(PHASE_PANIC_MSG)
                }
                let (n, err) = d.convert_number(item as string)
                if err != nil {
                    d.save_error(err)
                }
                return n
            }
        }
    }
}

// getu4 decodes \uXXXX from the beginning of s, returning the hex value,
// or it returns -1.
function getu4(s: [byte]) -> character {
    if s.length() < 6 or s[0] != '\\' or s[1] != 'u' {
        return -1
    }
    let mutable r: character = '\0'
    for c in s[2..<6] {
        when {
            '0' <= c and c <= '9' => {
                c = c - '0'
            }
            'a' <= c and c <= 'f' => {
                c = c - 'a' + 10
            }
            'A' <= c and c <= 'F' => {
                c = c - 'A' + 10
            }
            _ => {
                return -1
            }
        }
        r = r * 16 + (c as character)
    }
    return r
}

// unquote converts a quoted JSON string literal s into an actual string t.
// The rules are different than for Go, so cannot use strconv.Unquote.
function unquote(mutable s: [byte]) -> (string, boolean) {
    let mutable t: string = ""
    let mutable ok: boolean = false
    (s, ok) = unquote_bytes(s)
    t = s as string
    return (t, ok)
}

function unquote_bytes(mutable s: [byte]) -> ([byte], boolean) {
    let t: [byte] = nil
    let ok: boolean = false
    if s.length() < 2 or s[0] != '"' or s[s.length() - 1] != '"' {
        return (t, ok)
    }
    s = s[1..<s.length() - 1]
    let mutable r = 0
    while r < s.length() {
        let c = s[r]
        if c == '\\' or c == '"' or c < ' ' {
            break
        }
        let (rr, size) = utf8::decode_rune(s[r..])
        if rr == utf8::RUNE_ERROR and size == 1 {
            break
        }
        r += size
    }
    if r == s.length() {
        return (s, true)
    }
    let mutable b = ([byte])::with_length(s.length() + 2 * utf8::UTF_MAX)
    let mutable w = b.copy_from(s[0..<r])
    while r < s.length() {
        if w >= b.length() - 2 * utf8::UTF_MAX {
            let nb = ([byte])::with_length((b.length() + utf8::UTF_MAX) * 2)
            nb.copy_from(b[0..<w])
            b = nb
        }
        {
            let c = s[r]
            when {
                c == '\\' => {
                    r += 1
                    if r >= s.length() {
                        return (t, ok)
                    }
                    when s[r] is {
                        '"' | '\\' | '/' | '\'' => {
                            b[w] = s[r]
                            r += 1
                            w += 1
                        }
                        'b' => {
                            b[w] = '\b'
                            r += 1
                            w += 1
                        }
                        'f' => {
                            b[w] = '\f'
                            r += 1
                            w += 1
                        }
                        'n' => {
                            b[w] = '\n'
                            r += 1
                            w += 1
                        }
                        'r' => {
                            b[w] = '\r'
                            r += 1
                            w += 1
                        }
                        't' => {
                            b[w] = '\t'
                            r += 1
                            w += 1
                        }
                        'u' => {
                            r -= 1
                            let mutable rr = getu4(s[r..])
                            if rr < 0 {
                                return (t, ok)
                            }
                            r += 6
                            if utf16::is_surrogate(rr) {
                                let rr1 = getu4(s[r..])
                                {
                                    let dec = utf16::decode_rune(rr, rr1)
                                    if dec != unicode::REPLACEMENT_CHAR {
                                        r += 6
                                        w += utf8::encode_rune(b[w..], dec)
                                        break
                                    }
                                }
                                rr = unicode::REPLACEMENT_CHAR
                            }
                            w += utf8::encode_rune(b[w..], rr)
                        }
                        _ => {
                            return (t, ok)
                        }
                    }
                }
                c == '"' | c < ' ' => {
                    return (t, ok)
                }
                c < utf8::RUNE_SELF => {
                    b[w] = c
                    r += 1
                    w += 1
                }
                _ => {
                    let (rr, size) = utf8::decode_rune(s[r..])
                    r += size
                    w += utf8::encode_rune(b[w..], rr)
                }
            }
        }
    }
    return (b[0..<w], true)
}
