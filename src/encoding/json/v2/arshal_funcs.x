// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.3 — src/encoding/json/v2/arshal_funcs.x
module json

import errors
import fmt
import io
import reflect
import sync
import encoding.json.internal
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.jsontext

let err_unsupported_mutation = errors::new("unsupported calls must not read or write any tokens")

let err_non_singular_value = errors::new("must read or write exactly one value")

// Marshalers is a list of functions that may override the marshal behavior
// of specific types. Populate `with_marshalers` to use it with
// `marshal`, `marshal_write`, or `marshal_encode`.
// A nil *Marshalers is equivalent to an empty list.
// There are no exported fields or methods on Marshalers.
export alias Marshalers = TypedMarshalers

// join_marshalers constructs a flattened list of marshal functions.
// If multiple functions in the list are applicable for a value of a given type,
// then those earlier in the list take precedence over those that come later.
// If a function returns `errors::err_unsupported`,
// then the next applicable function is called,
// otherwise the default marshaling behavior is used.
// For example:
// m1 := JoinMarshalers(f1, f2)
// m2 := JoinMarshalers(f0, m1, f3)     // equivalent to m3
// m3 := JoinMarshalers(f0, f1, f2, f3) // equivalent to m2
export function join_marshalers(ms: [&Marshalers]...) -> &Marshalers {
    return new_marshalers(ms...)
}

// Unmarshalers is a list of functions that may override the unmarshal behavior
// of specific types. Populate `with_unmarshalers` to use it with
// `unmarshal`, `unmarshal_read`, or `unmarshal_decode`.
// A nil *Unmarshalers is equivalent to an empty list.
// There are no exported fields or methods on Unmarshalers.
export alias Unmarshalers = TypedUnmarshalers

// join_unmarshalers constructs a flattened list of unmarshal functions.
// If multiple functions in the list are applicable for a value of a given type,
// then those earlier in the list take precedence over those that come later.
// If a function returns `errors::err_unsupported`,
// then the next applicable function is called,
// otherwise the default unmarshaling behavior is used.
// For example:
// u1 := JoinUnmarshalers(f1, f2)
// u2 := JoinUnmarshalers(f0, u1, f3)     // equivalent to u3
// u3 := JoinUnmarshalers(f0, f1, f2, f3) // equivalent to u2
export function join_unmarshalers(us: [&Unmarshalers]...) -> &Unmarshalers {
    return new_unmarshalers(us...)
}

alias TypedMarshalers = TypedArshalers<jsontext::Encoder>

alias TypedUnmarshalers = TypedArshalers<jsontext::Decoder>

struct TypedArshalers<Coder> {
    non_comparable: NonComparable,
    fnc_vals: [TypedArshaler<Coder>],
    fnc_cache: sync::Map,
    from_any: boolean,
}

alias TypedMarshaler = TypedArshaler<jsontext::Encoder>

alias TypedUnmarshaler = TypedArshaler<jsontext::Decoder>

struct TypedArshaler<Coder> {
    typ: reflect::Type,
    fnc: (&Coder, AddressableValue, &jsonopts::Struct) -> Error,
    may_skip: boolean,
}

function new_marshalers(ms: [&Marshalers]...) -> &Marshalers {
    return new_typed_arshalers(ms...)
}

function new_unmarshalers(us: [&Unmarshalers]...) -> &Unmarshalers {
    return new_typed_arshalers(us...)
}

function new_typed_arshalers<Coder>(as: [&TypedArshalers<Coder>]...) -> &TypedArshalers<Coder> {
    let mutable a = TypedArshalers<Coder> {}
    for a2 in as {
        if a2 != nil {
            a.fnc_vals = a.fnc_vals.extend(a2.fnc_vals)
            a.from_any = a.from_any or a2.from_any
        }
    }
    if a.fnc_vals.length() == 0 {
        return nil
    }
    return &a
}

function (mutable a: &TypedArshalers<Coder>).lookup(mutable fnc: (&Coder, AddressableValue, &jsonopts::Struct) -> Error, t: reflect::Type) -> ((&Coder, AddressableValue, &jsonopts::Struct) -> Error, boolean) {
    if a == nil {
        return (fnc, false)
    }
    {
        let (v, ok) = a.fnc_cache.load(t)
        if ok {
            if v == nil {
                return (fnc, false)
            }
            return (assert_as<(&Coder, AddressableValue, &jsonopts::Struct) -> Error>(v), true)
        }
    }
    let mutable fncs: [(&Coder, AddressableValue, &jsonopts::Struct) -> Error] = nil
    for fnc_val in a.fnc_vals {
        if not castable_to(t, fnc_val.typ) {
            continue
        }
        fncs = fncs.appending(fnc_val.fnc)
        if not fnc_val.may_skip {
            break
        }
    }
    if fncs.length() == 0 {
        a.fnc_cache.store(t, nil)
        return (fnc, false)
    }
    let fnc_default = fnc
    fnc = function(c: &Coder, v: AddressableValue, o: &jsonopts::Struct) -> Error {
        for fnc in fncs {
            {
                let err = fnc(c, v, o)
                if not errors::is(err, errors::err_unsupported) {
                    return err
                }
            }
        }
        return fnc_default(c, v, o)
    }
    let (v, _) = a.fnc_cache.load_or_store(t, fnc)
    return (assert_as<(&Coder, AddressableValue, &jsonopts::Struct) -> Error>(v), true)
}

// marshal_func constructs a type-specific marshaler that
// specifies how to marshal values of type T.
// T can be any type except a named pointer.
// The function is always provided with a non-nil pointer value
// if T is an interface or pointer type.
// Implementations must follow the requirements of `Marshaler`.
// Implementations must not retain the value of T.
export function marshal_func<T>(fn: (T) -> ([byte], Error)) -> &Marshalers {
    let t = reflect::type_for<T>()
    assert_castable_to(t, true)
    let typ_fnc = TypedMarshaler { typ: t, fnc: function(mutable enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
        let (v, _) = reflect::type_assert<T>(va.cast_to(t))
        let (val, mutable err) = fn(v)
        if err != nil {
            err = wrap_err_unsupported(err, "marshal function of type func(T) ([]byte, error)")
            if mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return internal::new_marshaler_error(va.value.addr().interface(), err, "MarshalFunc")
            }
            err = new_marshal_error_before(enc, t, err)
            return collapse_semantic_errors(err)
        }
        {
            let mutable err = enc.write_value(val)
            if err != nil {
                if mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                    return internal::new_marshaler_error(va.value.addr().interface(), err, "MarshalFunc")
                }
                if is_syntactic_error(err) {
                    err = new_marshal_error_before(enc, t, err)
                }
                return err
            }
        }
        return nil
    } }
    return &Marshalers { fnc_vals: [typ_fnc], from_any: castable_to_from_any(t) }
}

// marshal_to_func constructs a type-specific marshaler that
// specifies how to marshal values of type T.
// T can be any type except a named pointer.
// The function is always provided with a non-nil pointer value
// if T is an interface or pointer type.
// Implementations must follow the requirements of `MarshalerTo`.
// Implementations must not retain the pointer to `jsontext::Encoder` or the
// value of T.
export function marshal_to_func<T>(fn: (&jsontext::Encoder, T) -> Error) -> &Marshalers {
    let t = reflect::type_for<T>()
    assert_castable_to(t, true)
    let typ_fnc = TypedMarshaler { typ: t, fnc: function(enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
        let mutable xe = export_item.encoder(enc)
        let (prev_depth, prev_length) = xe.state.tokens.depth_length()
        xe.struct.flags.set(jsonflags::WITHIN_ARSHAL_CALL | 1)
        let (v, _) = reflect::type_assert<T>(va.cast_to(t))
        let mutable err = fn(enc, v)
        xe.struct.flags.set(jsonflags::WITHIN_ARSHAL_CALL | 0)
        let (curr_depth, curr_length) = xe.state.tokens.depth_length()
        if err == nil and (prev_depth != curr_depth or prev_length + 1 != curr_length) {
            err = err_non_singular_value
        }
        if err != nil {
            if errors::is(err, errors::err_unsupported) {
                if prev_depth == curr_depth and prev_length == curr_length {
                    return err
                }
                err = err_unsupported_mutation
            }
            if mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return internal::new_marshaler_error(va.value.addr().interface(), err, "MarshalToFunc")
            }
            if not export_item.is_io_error(err) {
                err = new_semantic_error_with_position(enc, t, prev_depth, prev_length, err)
            }
            return err
        }
        return nil
    }, may_skip: true }
    return &Marshalers { fnc_vals: [typ_fnc], from_any: castable_to_from_any(t) }
}

// unmarshal_func constructs a type-specific unmarshaler that
// specifies how to unmarshal values of type T.
// T must be an unnamed pointer or an interface type.
// The function is always provided with a non-nil pointer value.
// Implementations must follow the requirements of `Unmarshaler`.
// Implementations must not retain the value of T.
export function unmarshal_func<T>(fn: ([byte], T) -> Error) -> &Unmarshalers {
    let t = reflect::type_for<T>()
    assert_castable_to(t, false)
    let typ_fnc = TypedUnmarshaler { typ: t, fnc: function(mutable dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
        let (val, mutable err) = dec.read_value()
        if err != nil {
            return err
        }
        let (v, _) = reflect::type_assert<T>(va.cast_to(t))
        err = fn(val, v)
        if err != nil {
            err = wrap_err_unsupported(err, "unmarshal function of type func([]byte, T) error")
            if uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return err
            }
            err = new_unmarshal_error_after(dec, t, err)
            return collapse_semantic_errors(err)
        }
        return nil
    } }
    return &Unmarshalers { fnc_vals: [typ_fnc], from_any: castable_to_from_any(t) }
}

// unmarshal_from_func constructs a type-specific unmarshaler that
// specifies how to unmarshal values of type T.
// T must be an unnamed pointer or an interface type.
// The function is always provided with a non-nil pointer value.
// Implementations must follow the requirements of `UnmarshalerFrom`.
// Implementations must not retain the pointer to `jsontext::Decoder` or the
// value of T.
export function unmarshal_from_func<T>(fn: (&jsontext::Decoder, T) -> Error) -> &Unmarshalers {
    let t = reflect::type_for<T>()
    assert_castable_to(t, false)
    let typ_fnc = TypedUnmarshaler { typ: t, fnc: function(dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
        let mutable xd = export_item.decoder(dec)
        let (prev_depth, prev_length) = xd.state.tokens.depth_length()
        if prev_depth == 1 and xd.at_eof() {
            return io::eof
        }
        xd.struct.flags.set(jsonflags::WITHIN_ARSHAL_CALL | 1)
        let (v, _) = reflect::type_assert<T>(va.cast_to(t))
        let mutable err = fn(dec, v)
        xd.struct.flags.set(jsonflags::WITHIN_ARSHAL_CALL | 0)
        let (curr_depth, curr_length) = xd.state.tokens.depth_length()
        if err == nil and (prev_depth != curr_depth or prev_length + 1 != curr_length) {
            err = err_non_singular_value
        }
        if err != nil {
            if errors::is(err, errors::err_unsupported) {
                if prev_depth == curr_depth and prev_length == curr_length {
                    return err
                }
                err = err_unsupported_mutation
            }
            if uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                {
                    let err2 = xd.skip_until(prev_depth, prev_length + 1)
                    if err2 != nil {
                        return err2
                    }
                }
                return err
            }
            if not is_syntactic_error(err) and not export_item.is_io_error(err) {
                err = new_semantic_error_with_position(dec, t, prev_depth, prev_length, err)
            }
            return err
        }
        return nil
    }, may_skip: true }
    return &Unmarshalers { fnc_vals: [typ_fnc], from_any: castable_to_from_any(t) }
}

// assert_castable_to asserts that "to" is a valid type to be casted to.
// These are the Go types that type-specific arshalers may operate upon.
// Let AllTypes be the universal set of all possible Go types.
// This function generally asserts that:
// len([from for from in AllTypes if castableTo(from, to)]) > 0
// otherwise it panics.
// As a special-case if marshal is false, then we forbid any non-pointer or
// non-interface type since it is almost always a bug trying to unmarshal
// into something where the end-user caller did not pass in an addressable value
// since they will not observe the mutations.
function assert_castable_to(to: reflect::Type, marshal: boolean) {
    when to.kind() is {
        reflect::INTERFACE => {
            return
        }
        reflect::POINTER => {
            if to.name() == "" {
                return
            }
        }
        _ => {
            if marshal {
                return
            }
        }
    }
    if marshal {
        panic(fmt::sprintf("input type %v must be an interface type, an unnamed pointer type, or a non-pointer type", to))
    } else {
        panic(fmt::sprintf("input type %v must be an interface type or an unnamed pointer type", to))
    }
}

// castable_to checks whether values of type "from" can be casted to type "to".
// Nil pointer or interface "from" values are never considered castable.
// This function must be kept in sync with addressableValue.castTo.
function castable_to(from: reflect::Type, to: reflect::Type) -> boolean {
    when to.kind() is {
        reflect::INTERFACE => {
            return reflect::pointer_to(from).implements(to)
        }
        reflect::POINTER => {
            return reflect::pointer_to(from) == to
        }
        _ => {
            return from == to
        }
    }
}

// AddressableValue.cast_to casts va to the specified type.
// If the type is an interface, then the underlying type will always
// be a non-nil pointer to a concrete type.
// Requirement: castableTo(va.Type(), to) must hold.
function (va: AddressableValue).cast_to(to: reflect::Type) -> reflect::Value {
    when to.kind() is {
        reflect::INTERFACE => {
            return va.value.addr().convert(to)
        }
        reflect::POINTER => {
            return va.value.addr()
        }
        _ => {
            return va.value
        }
    }
}

// castable_to_from_any reports whether "to" can be casted to from any
// of the dynamic types used to represent arbitrary JSON.
function castable_to_from_any(to: reflect::Type) -> boolean {
    for from in (([reflect::Type]) { any_type, bool_type, string_type, float64_type, map_string_any_type, slice_any_type }) {
        if castable_to(from, to) {
            return true
        }
    }
    return false
}
