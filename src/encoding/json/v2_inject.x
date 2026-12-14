// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2_inject.go
module json

import errors
import fmt
import reflect
import strconv
import strings
import encoding.json.internal
import encoding.json.jsontext
import encoding.json.v2 as jsonv2

// Inject functionality into v2 to properly handle v1 types.
function init() {
    internal::transform_marshal_error = transform_marshal_error
    internal::transform_unmarshal_error = transform_unmarshal_error
    internal::new_marshaler_error = function(val: any, err: Error, func_name: string) -> Error {
        return &MarshalerError { type: reflect::type_of(val), err: err, source_func: func_name }
    }
    internal::new_raw_number = function() -> any {
        return &Number::zero()
    }
    internal::raw_number_of = function(b: [byte]) -> any {
        return b as Number
    }
}

function transform_marshal_error(root: any, err: Error) -> Error {
    {
        let (err, ok) = try_as<&jsonv2::SemanticError>(err)
        if err != nil {
            if err.err == nil {
                return &UnsupportedTypeError { type: err.go_type }
            } else {
                let mutable v = reflect::Value {}
                {
                    let (err, ok) = errors::as_type<&internal::ValueError>(err.err)
                    if ok {
                        v = reflect::value_of(err.val)
                    }
                }
                let mutable err_str = err.err.error()
                if errors::is(err.err, internal::err_cycle) and err.go_type != nil {
                    err_str += " via " + err.go_type.string()
                }
                err_str = strings::trim_prefix(err_str, "unsupported value: ")
                return &UnsupportedValueError { value: v, str: err_str }
            }
        } else if ok {
            return nil as &UnsupportedValueError
        }
    }
    {
        let (mutable err, _) = try_as<&MarshalerError>(err)
        if err != nil {
            err.err = transform_syntactic_error(err.err)
            return err
        }
    }
    return transform_syntactic_error(err)
}

function transform_unmarshal_error(root: any, err: Error) -> Error {
    {
        let (mutable err, ok) = try_as<&jsonv2::SemanticError>(err)
        if err != nil {
            if err.err == internal::err_non_nil_reference {
                return &InvalidUnmarshalError { type: err.go_type }
            }
            if err.err == jsonv2::err_unknown_name {
                return fmt::errorf("json: unknown field %q", err.json_pointer.last_token())
            }
            if err.err == internal::err_nil_interface {
                err.err = nil
            }
            let mutable value: string = ""
            when err.json_kind is {
                'n' | '"' | '0' => {
                    value = err.json_kind.string()
                }
                'f' | 't' => {
                    value = "bool"
                }
                '[' | ']' => {
                    value = "array"
                }
                '{' | '}' => {
                    value = "object"
                }
            }
            if err.json_value.length() > 0 {
                let is_strconv_error = err.err == strconv::err_range or err.err == strconv::err_syntax
                let is_numeric_kind = function(t: reflect::Type) -> boolean {
                    if t == nil {
                        return false
                    }
                    when t.kind() is {
                        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR | reflect::FLOAT32 | reflect::FLOAT64 => {
                            return true
                        }
                    }
                    return false
                }
                if is_strconv_error and is_numeric_kind(err.go_type) {
                    value = "number"
                    if err.json_kind == '"' {
                        (err.json_value, _) = jsontext::append_unquote(nil, err.json_value)
                    }
                    err.err = nil
                }
                value += " " + (err.json_value as string)
            }
            let mutable root_name: string = ""
            {
                let mutable t = reflect::type_of(root)
                if t != nil and err.json_pointer != "" {
                    if t.kind() == reflect::POINTER {
                        t = t.elem()
                    }
                    root_name = t.name()
                }
            }
            let mutable field_path = err.json_pointer as string
            field_path = strings::trim_prefix(field_path, "/")
            field_path = strings::replace_all(field_path, "/", ".")
            return &UnmarshalTypeError {
                value: value,
                type: err.go_type,
                offset: err.byte_offset,
                struct: root_name,
                field: field_path,
                err: transform_syntactic_error(err.err),
            }
        } else if ok {
            return nil as &UnmarshalTypeError
        }
    }
    return transform_syntactic_error(err)
}
