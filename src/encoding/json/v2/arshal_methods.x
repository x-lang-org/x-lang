// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/arshal_methods.go
module json

import encoding
import errors
import io
import reflect
import encoding.json.internal
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.internal.jsonwire
import encoding.json.jsontext

let err_non_string_value = errors::new("JSON value must be string type")

let json_marshaler_type = reflect::type_for<Marshaler>()

let json_marshaler_to_type = reflect::type_for<MarshalerTo>()

let json_unmarshaler_type = reflect::type_for<Unmarshaler>()

let json_unmarshaler_from_type = reflect::type_for<UnmarshalerFrom>()

let text_appender_type = reflect::type_for<encoding::TextAppender>()

let text_marshaler_type = reflect::type_for<encoding::TextMarshaler>()

let text_unmarshaler_type = reflect::type_for<encoding::TextUnmarshaler>()

let all_marshaler_types: [reflect::Type] = [json_marshaler_to_type, json_marshaler_type, text_appender_type, text_marshaler_type]

let all_unmarshaler_types: [reflect::Type] = [json_unmarshaler_from_type, json_unmarshaler_type, text_unmarshaler_type]

let all_method_types = all_marshaler_types.extend(all_unmarshaler_types)

// Marshaler is implemented by types that can marshal themselves.
// It is recommended that types implement `MarshalerTo` unless the implementation
// is trying to avoid directly depending on the "jsontext" package.
// Implementations should return a buffer that is safe
// for the caller to retain and potentially mutate.
// Implementations must not return `errors::err_unsupported`.
// If the returned error is a `SemanticError`, then unpopulated fields
// of the error may be populated by [json] with additional context.
// Errors of other types are wrapped within a `SemanticError`.
// Implementations should assume `deterministic` is true and return
// deterministic output.
export interface Marshaler {
    function marshal_json() -> ([byte], Error)
}

// MarshalerTo is implemented by types that can marshal themselves.
// It is recommended that types implement MarshalerTo instead of `Marshaler`
// since it is both more performant and more flexible.
// If a type implements both Marshaler and MarshalerTo,
// then MarshalerTo takes precedence. In such a case, both implementations
// should aim to have equivalent behavior for the default marshal options.
// The implementation must write only one JSON value to the Encoder.
// Alternatively, it may return `errors::err_unsupported` without mutating
// the Encoder. The "json" package calling the method will
// use the next available JSON representation for the receiver type,
// as described in `marshal`.
// Implementations must not retain the pointer to `jsontext::Encoder`.
// If the returned error is a `SemanticError`, then unpopulated fields
// of the error may be populated by [json] with additional context.
// Errors of other types are wrapped within a `SemanticError`,
// except for IO errors.
// The MarshalJSONTo method should not be called directly as it may
// return sentinel errors that need special handling.
// Users should instead call `marshal_encode`, which handles such cases.
// Implementations should inspect the marshal options from
// [jsontext.Encoder.Options] and adjust behavior to respect the options as
// necessary.
// The following options may be relevant to MarshalerTo implementations:
// - [Deterministic]: if the implementation may produce non-deterministic output
// - [StringifyNumbers]: if the type is represented as a JSON number
// Several options, such as `format_nil_slice_as_null`, apply only to native Go
// types. Thus, these options are typically not directly relevant to
// MarshalerTo implementations. However, types representing a composite type
// should marshal contained types using `marshal_encode` to ensure these options
// apply to the contained types. Similarly, `with_marshalers` may influence
// marshaling of any contained type within a composite type.
// All other options are automatically handled outside of the MarshalerTo
// implementation, and thus are not relevant to implementations.
export interface MarshalerTo {
    function marshal_json_to(_: &jsontext::Encoder) -> Error
}

// Unmarshaler is implemented by types that can unmarshal themselves.
// It is recommended that types implement `UnmarshalerFrom` unless the implementation
// is trying to avoid a direct dependency on the "jsontext" package.
// The input can be assumed to be a valid encoding of a JSON value
// if called from unmarshal functionality in this package.
// It is recommended that UnmarshalJSON implement merge semantics
// when unmarshaling into a pre-populated value, as described in `unmarshal`.
// Implementations must not retain or mutate the input [byte].
// Implementations must not return `errors::err_unsupported`.
// If the returned error is a `SemanticError`, then unpopulated fields
// of the error may be populated by [json] with additional context.
// Errors of other types are wrapped within a `SemanticError`.
export interface Unmarshaler {
    function unmarshal_json(_: [byte]) -> Error
}

// UnmarshalerFrom is implemented by types that can unmarshal themselves.
// It is recommended that types implement UnmarshalerFrom instead of `Unmarshaler`
// since this is both more performant and more flexible.
// If a type implements both Unmarshaler and UnmarshalerFrom,
// then UnmarshalerFrom takes precedence. In such a case, both implementations
// should aim to have equivalent behavior for the default unmarshal options.
// The implementation must read only one JSON value from the Decoder.
// It is recommended that UnmarshalJSONFrom implement merge semantics when
// unmarshaling into a pre-populated value, as described in `unmarshal`.
// Alternatively, it may return `errors::err_unsupported` without mutating
// the Decoder. The "json" package calling the method will
// use the next available JSON representation for the receiver type.
// Implementations must not retain the pointer to `jsontext::Decoder`.
// If the returned error is a `SemanticError`, then unpopulated fields
// of the error may be populated by [json] with additional context.
// Errors of other types are wrapped within a `SemanticError`,
// except for `jsontext::SyntacticError`s and IO errors.
// The UnmarshalJSONFrom method should not be called directly as it may
// return sentinel errors that need special handling.
// Users should instead call `unmarshal_decode`, which handles such cases.
// Implementations should inspect the unmarshal options from
// [jsontext.Decoder.Options] and adjust behavior to respect the options as
// necessary.
// The following options may be relevant to UnmarshalerFrom implementations:
// - [StringifyNumbers]: if the type is represented as a JSON number
// Several options, such as `format_nil_slice_as_null`, apply only to native Go
// types. Thus, these options are typically not directly relevant to
// UnmarshalerFrom implementations. However, types representing a composite
// type should unmarshal contained types using `unmarshal_decode` to ensure
// these options apply to the contained types. Similarly, `with_unmarshalers`
// may influence unmarshaling of any contained type within a composite type.
// All other options are automatically handled outside of the UnmarshalerFrom
// implementation, and thus are not relevant to implementations.
export interface UnmarshalerFrom {
    function unmarshal_json_from(_: &jsontext::Decoder) -> Error
}

function make_method_arshaler(mutable fncs: &Arshaler, t: reflect::Type) -> &Arshaler {
    if t.kind() == reflect::POINTER or t.kind() == reflect::INTERFACE {
        return fncs
    }
    {
        let (need_addr, ok) = implements(t, text_marshaler_type)
        if ok {
            fncs.non_default = true
            let prev_marshal = fncs.marshal
            fncs.marshal = function(enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
                if mo.flags.get(jsonflags::CALL_METHODS_WITH_LEGACY_SEMANTICS) and ((need_addr and va.forced_addr) or (export_item.encoder(enc).state.tokens.last.need_object_name() and t.kind() == reflect::STRING)) {
                    return prev_marshal(enc, va, mo)
                }
                let (marshaler, _) = reflect::type_assert<encoding::TextMarshaler>(va.value.addr())
                {
                    let mutable err = export_item.encoder(enc).append_raw('"', false, function(b: [byte]) -> ([byte], Error) {
                        let (b2, err) = marshaler.marshal_text()
                        return (b.extend(b2), err)
                    })
                    if err != nil {
                        err = wrap_err_unsupported(err, "MarshalText method")
                        if mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                            return internal::new_marshaler_error(va.value.addr().interface(), err, "MarshalText")
                        }
                        if not is_semantic_error(err) and not export_item.is_io_error(err) {
                            err = new_marshal_error_before(enc, t, err)
                        }
                        return err
                    }
                }
                return nil
            }
        }
    }
    {
        let (need_addr, ok) = implements(t, text_appender_type)
        if ok {
            fncs.non_default = true
            let prev_marshal = fncs.marshal
            fncs.marshal = function(enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
                if mo.flags.get(jsonflags::CALL_METHODS_WITH_LEGACY_SEMANTICS) and ((need_addr and va.forced_addr) or (export_item.encoder(enc).state.tokens.last.need_object_name() and t.kind() == reflect::STRING)) {
                    return prev_marshal(enc, va, mo)
                }
                let (appender, _) = reflect::type_assert<encoding::TextAppender>(va.value.addr())
                {
                    let mutable err = export_item.encoder(enc).append_raw('"', false, appender.append_text)
                    if err != nil {
                        err = wrap_err_unsupported(err, "AppendText method")
                        if mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                            return internal::new_marshaler_error(va.value.addr().interface(), err, "AppendText")
                        }
                        if not is_semantic_error(err) and not export_item.is_io_error(err) {
                            err = new_marshal_error_before(enc, t, err)
                        }
                        return err
                    }
                }
                return nil
            }
        }
    }
    {
        let (need_addr, ok) = implements(t, json_marshaler_type)
        if ok {
            fncs.non_default = true
            let prev_marshal = fncs.marshal
            fncs.marshal = function(mutable enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
                if mo.flags.get(jsonflags::CALL_METHODS_WITH_LEGACY_SEMANTICS) and ((need_addr and va.forced_addr) or export_item.encoder(enc).state.tokens.last.need_object_name()) {
                    return prev_marshal(enc, va, mo)
                }
                let (marshaler, _) = reflect::type_assert<Marshaler>(va.value.addr())
                let (val, mutable err) = marshaler.marshal_json()
                if err != nil {
                    err = wrap_err_unsupported(err, "MarshalJSON method")
                    if mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                        return internal::new_marshaler_error(va.value.addr().interface(), err, "MarshalJSON")
                    }
                    err = new_marshal_error_before(enc, t, err)
                    return collapse_semantic_errors(err)
                }
                {
                    let mutable err = enc.write_value(val)
                    if err != nil {
                        if mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                            return internal::new_marshaler_error(va.value.addr().interface(), err, "MarshalJSON")
                        }
                        if is_syntactic_error(err) {
                            err = new_marshal_error_before(enc, t, err)
                        }
                        return err
                    }
                }
                return nil
            }
        }
    }
    {
        let (need_addr, ok) = implements(t, json_marshaler_to_type)
        if ok {
            fncs.non_default = true
            let prev_marshal = fncs.marshal
            fncs.marshal = function(enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
                if mo.flags.get(jsonflags::CALL_METHODS_WITH_LEGACY_SEMANTICS) and ((need_addr and va.forced_addr) or export_item.encoder(enc).state.tokens.last.need_object_name()) {
                    return prev_marshal(enc, va, mo)
                }
                let mutable xe = export_item.encoder(enc)
                let (prev_depth, prev_length) = xe.state.tokens.depth_length()
                xe.struct.flags.set(jsonflags::WITHIN_ARSHAL_CALL | 1)
                let (marshaler, _) = reflect::type_assert<MarshalerTo>(va.value.addr())
                let mutable err = marshaler.marshal_json_to(enc)
                xe.struct.flags.set(jsonflags::WITHIN_ARSHAL_CALL | 0)
                let (curr_depth, curr_length) = xe.state.tokens.depth_length()
                if (prev_depth != curr_depth or prev_length + 1 != curr_length) and err == nil {
                    err = err_non_singular_value
                }
                if err != nil {
                    if errors::is(err, errors::err_unsupported) {
                        if prev_depth == curr_depth and prev_length == curr_length {
                            return prev_marshal(enc, va, mo)
                        }
                        err = err_unsupported_mutation
                    }
                    if mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                        return internal::new_marshaler_error(va.value.addr().interface(), err, "MarshalJSONTo")
                    }
                    if not export_item.is_io_error(err) {
                        err = new_semantic_error_with_position(enc, t, prev_depth, prev_length, err)
                    }
                    return err
                }
                return nil
            }
        }
    }
    {
        let (_, ok) = implements(t, text_unmarshaler_type)
        if ok {
            fncs.non_default = true
            fncs.unmarshal = function(dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
                let mutable xd = export_item.decoder(dec)
                let mutable flags: jsonwire::ValueFlags = 0
                let (val, err) = xd.read_value(&flags)
                if err != nil {
                    return err
                }
                if val.kind() == 'n' {
                    if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                        va.value.set_zero()
                    }
                    return nil
                }
                if val.kind() != '"' {
                    return new_unmarshal_error_after(dec, t, err_non_string_value)
                }
                let s = jsonwire::unquote_may_copy(val, flags.is_verbatim())
                let (unmarshaler, _) = reflect::type_assert<encoding::TextUnmarshaler>(va.value.addr())
                {
                    let mutable err = unmarshaler.unmarshal_text(s)
                    if err != nil {
                        err = wrap_err_unsupported(err, "UnmarshalText method")
                        if uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                            return err
                        }
                        if not is_semantic_error(err) and not is_syntactic_error(err) and not export_item.is_io_error(err) {
                            err = new_unmarshal_error_after(dec, t, err)
                        }
                        return err
                    }
                }
                return nil
            }
        }
    }
    {
        let (_, ok) = implements(t, json_unmarshaler_type)
        if ok {
            fncs.non_default = true
            let prev_unmarshal = fncs.unmarshal
            fncs.unmarshal = function(mutable dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
                if uo.flags.get(jsonflags::CALL_METHODS_WITH_LEGACY_SEMANTICS) and export_item.decoder(dec).state.tokens.last.need_object_name() {
                    return prev_unmarshal(dec, va, uo)
                }
                let (val, err) = dec.read_value()
                if err != nil {
                    return err
                }
                let (unmarshaler, _) = reflect::type_assert<Unmarshaler>(va.value.addr())
                {
                    let mutable err = unmarshaler.unmarshal_json(val)
                    if err != nil {
                        err = wrap_err_unsupported(err, "UnmarshalJSON method")
                        if uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                            return err
                        }
                        err = new_unmarshal_error_after(dec, t, err)
                        return collapse_semantic_errors(err)
                    }
                }
                return nil
            }
        }
    }
    {
        let (_, ok) = implements(t, json_unmarshaler_from_type)
        if ok {
            fncs.non_default = true
            let prev_unmarshal = fncs.unmarshal
            fncs.unmarshal = function(dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
                if uo.flags.get(jsonflags::CALL_METHODS_WITH_LEGACY_SEMANTICS) and export_item.decoder(dec).state.tokens.last.need_object_name() {
                    return prev_unmarshal(dec, va, uo)
                }
                let mutable xd = export_item.decoder(dec)
                let (prev_depth, prev_length) = xd.state.tokens.depth_length()
                if prev_depth == 1 and xd.at_eof() {
                    return io::eof
                }
                xd.struct.flags.set(jsonflags::WITHIN_ARSHAL_CALL | 1)
                let (unmarshaler, _) = reflect::type_assert<UnmarshalerFrom>(va.value.addr())
                let mutable err = unmarshaler.unmarshal_json_from(dec)
                xd.struct.flags.set(jsonflags::WITHIN_ARSHAL_CALL | 0)
                let (curr_depth, curr_length) = xd.state.tokens.depth_length()
                if (prev_depth != curr_depth or prev_length + 1 != curr_length) and err == nil {
                    err = err_non_singular_value
                }
                if err != nil {
                    if errors::is(err, errors::err_unsupported) {
                        if prev_depth == curr_depth and prev_length == curr_length {
                            return prev_unmarshal(dec, va, uo)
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
            }
        }
    }
    return fncs
}

// implements_any is like t.Implements(ifaceType) for a list of interfaces,
// but checks whether either t or reflect.PointerTo(t) implements the interface.
function implements_any(t: reflect::Type, iface_types: [reflect::Type]...) -> boolean {
    for iface_type in iface_types {
        {
            let (_, ok) = implements(t, iface_type)
            if ok {
                return true
            }
        }
    }
    return false
}

// implements is like t.Implements(ifaceType) but checks whether
// either t or reflect.PointerTo(t) implements the interface.
// It also reports whether the value needs to be addressed
// in order to satisfy the interface.
function implements(t: reflect::Type, iface_type: reflect::Type) -> (boolean, boolean) {
    when {
        t.implements(iface_type) => {
            return (false, true)
        }
        reflect::pointer_to(t).implements(iface_type) => {
            return (true, true)
        }
        _ => {
            return (false, false)
        }
    }
}
