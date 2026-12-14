// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/options.go
module json

import fmt
import encoding.json.internal
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts

// Options configure `marshal`, `marshal_write`, `marshal_encode`,
// `unmarshal`, `unmarshal_read`, and `unmarshal_decode` with specific features.
// Each function takes in a variadic list of options, where properties
// set in later options override the value of previously set properties.
// The Options type is identical to [encoding/json.Options] and
// [encoding/json/jsontext.Options]. Options from the other packages can
// be used interchangeably with functionality in this package.
// An Options value represents either a single option or a set of options.
// It can be thought of as a Go map of option properties
// (even though the underlying implementation avoids Go maps for performance).
// The constructors (e.g., `deterministic`) return a value for a single option:
// opt := Deterministic(true)
// which is analogous to creating a single entry map:
// opt := Options{"Deterministic": true}
// `join_options` composes multiple options values together:
// out := JoinOptions(opts...)
// which is analogous to making a new map and copying the options over:
// out := make(Options)
// for _, m := range opts {
// for k, v := range m {
// out[k] = v
// }
// }
// `get_option` looks up the value of an options parameter:
// v, ok := GetOption(opts, Deterministic)
// which is analogous to a Go map lookup:
// v, ok := Options["Deterministic"]
// There is a single Options type, which is used with both marshal and unmarshal.
// Some options affect both operations, while others only affect one operation:
// - `stringify_numbers` affects marshaling and unmarshaling
// - `deterministic` affects marshaling only
// - `format_nil_slice_as_null` affects marshaling only
// - `format_nil_map_as_null` affects marshaling only
// - `omit_zero_struct_fields` affects marshaling only
// - `match_case_insensitive_names` affects marshaling and unmarshaling
// - `reject_unknown_members` affects unmarshaling only
// - `with_marshalers` affects marshaling only
// - `with_unmarshalers` affects unmarshaling only
// Options that do not affect a particular operation are ignored.
export alias Options = jsonopts::Options

// join_options coalesces the provided list of options into a single Options.
// Properties set in later options override the value of previously set properties.
export function join_options(srcs: [Options]...) -> Options {
    let mutable dst = jsonopts::Struct {}
    dst.join(srcs...)
    return &dst
}

// get_option returns the value stored in opts with the provided setter,
// reporting whether the value is present.
// If not present, the returned value is the zero value for type T.
// Example usage:
// v, ok := json.GetOption(opts, json.Deterministic)
// Options are most commonly introspected to alter the JSON representation of
// `MarshalerTo.marshal_json_to` and `UnmarshalerFrom.unmarshal_json_from` methods, and
// `marshal_to_func` and `unmarshal_from_func` functions.
// In such cases, the presence bit should generally be ignored.
export function get_option<T>(opts: Options, setter: (T) -> Options) -> (T, boolean) {
    return jsonopts::get_option(opts, setter)
}

// default_options_v2 is the full set of all options that define v2 semantics.
// It is equivalent to the set of options in [encoding/json.DefaultOptionsV1]
// all being set to false. All other options are not present.
export function default_options_v2() -> Options {
    return &jsonopts::default_options_v2
}

// stringify_numbers specifies that types that would normally be
// encoded as a JSON number instead be encoded as a JSON string
// containing the equivalent JSON number value.
// When unmarshaling, the value is parsed from a JSON string
// containing the JSON number without any surrounding whitespace.
// Specifying the `string` tag option on a Go struct field applies this option
// to the top-level JSON value for that field. When applied via the `string`
// tag option, StringifyNumbers option does not recursively apply to nested
// JSON numbers within a JSON object or array.
// Like all options, explicitly specifying this option in a call to `marshal`,
// `unmarshal`, etc, will apply recursively.
// A Go type with custom marshal/unmarshal that represents a JSON number
// should respect the StringifyNumbers option and if specified
// serialize as a JSON number within a JSON string.
// Custom marshal/unmarshal should handle nested JSON objects using
// `marshal_encode`/`unmarshal_decode`, which will automatically apply the
// non-recursive `string` tag option behavior.
// According to RFC 8259, section 6, a JSON implementation may choose to
// limit the representation of a JSON number to an IEEE 754 binary64 value.
// This may cause decoders to lose precision for int64 and uint64 types.
// Quoting JSON numbers as a JSON string preserves the exact precision.
// This affects either marshaling or unmarshaling.
export function stringify_numbers(v: boolean) -> Options {
    if v {
        return jsonflags::STRINGIFY_NUMBERS | 1
    } else {
        return jsonflags::STRINGIFY_NUMBERS | 0
    }
}

// deterministic specifies that marshaling the same input value will always
// serialize as the same output bytes.
// For example, Go maps are marshaled sorted by key.
// For native Go types, Determinism is guaranteed across different instances of
// identical binaries, but not across different builds of a program (such as
// different source or toolchain version, different GOOS/GOARCH, different
// build flags).
// A Go type with a custom marshaler should also respect the Deterministic
// option and serialize deterministically if it is true.
// This only affects marshaling and is ignored when unmarshaling.
export function deterministic(v: boolean) -> Options {
    if v {
        return jsonflags::DETERMINISTIC | 1
    } else {
        return jsonflags::DETERMINISTIC | 0
    }
}

// format_nil_slice_as_null specifies that a nil Go slice should marshal as a
// JSON null instead of the default representation as an empty JSON array
// (or an empty JSON string in the case of ~[byte]).
// This only affects marshaling and is ignored when unmarshaling.
export function format_nil_slice_as_null(v: boolean) -> Options {
    if v {
        return jsonflags::FORMAT_NIL_SLICE_AS_NULL | 1
    } else {
        return jsonflags::FORMAT_NIL_SLICE_AS_NULL | 0
    }
}

// format_nil_map_as_null specifies that a nil Go map should marshal as a
// JSON null instead of the default representation as an empty JSON object.
// This only affects marshaling and is ignored when unmarshaling.
export function format_nil_map_as_null(v: boolean) -> Options {
    if v {
        return jsonflags::FORMAT_NIL_MAP_AS_NULL | 1
    } else {
        return jsonflags::FORMAT_NIL_MAP_AS_NULL | 0
    }
}

// omit_zero_struct_fields specifies that zero-valued fields of Go struct should be
// omitted from the marshaled output.
// A value is considered zero if its type has an "IsZero() bool" method that returns true,
// or if it lacks such a method and the value is a Go zero value.
// This option is equivalent to specifying the `omitzero` tag option
// on every field in a Go struct.
// This only affects marshaling and is ignored when unmarshaling.
export function omit_zero_struct_fields(v: boolean) -> Options {
    if v {
        return jsonflags::OMIT_ZERO_STRUCT_FIELDS | 1
    } else {
        return jsonflags::OMIT_ZERO_STRUCT_FIELDS | 0
    }
}

// match_case_insensitive_names specifies that JSON object members are matched
// against Go struct fields using a case-insensitive match of the name.
// If a name matches multiple fields, the field whose name matches exactly is chosen.
// If there is none, an error is reported.
// Go struct fields explicitly marked with `case:strict` or `case:ignore`
// always use case-sensitive (or case-insensitive) name matching,
// regardless of the value of this option.
// This affects either marshaling or unmarshaling.
// Matching names case-insensitively also affects duplicate name detection
// (assuming `jsontext::allow_duplicate_names` is false) since
// variations of the same name may match the same Go struct field.
// For example, when unmarshaling, the names "foo" and "Foo" may both
// match the same Go struct field and therefore be considered a duplicate name.
// When marshaling, normally it is impossible for any two Go struct fields to
// serialize in a way where they unmarshal into the same Go struct field
// since they all have unique exact names.
// However, it is possible for an
// embedded fallback to contain a name that also matches the name for
// a Go struct field, resulting in a duplicate name error.
export function match_case_insensitive_names(v: boolean) -> Options {
    if v {
        return jsonflags::MATCH_CASE_INSENSITIVE_NAMES | 1
    } else {
        return jsonflags::MATCH_CASE_INSENSITIVE_NAMES | 0
    }
}

// reject_unknown_members specifies that unknown members should be rejected
// when unmarshaling a JSON object.
// This only affects unmarshaling and is ignored when marshaling.
export function reject_unknown_members(v: boolean) -> Options {
    if v {
        return jsonflags::REJECT_UNKNOWN_MEMBERS | 1
    } else {
        return jsonflags::REJECT_UNKNOWN_MEMBERS | 0
    }
}

// with_marshalers specifies a list of type-specific marshalers to use,
// which can be used to override the default marshal behavior for values
// of particular types.
// This only affects marshaling and is ignored when unmarshaling.
export function with_marshalers(v: &Marshalers) -> Options {
    return v as &MarshalersOption
}

// with_unmarshalers specifies a list of type-specific unmarshalers to use,
// which can be used to override the default unmarshal behavior for values
// of particular types.
// This only affects unmarshaling and is ignored when marshaling.
export function with_unmarshalers(v: &Unmarshalers) -> Options {
    return v as &UnmarshalersOption
}

type MarshalersOption = Marshalers

type UnmarshalersOption = Unmarshalers

export function (&MarshalersOption).json_options(_: internal::NotForPublicUse) {
}

export function (&UnmarshalersOption).json_options(_: internal::NotForPublicUse) {
}

// Inject support into "jsonopts" to handle these types.
function init() {
    jsonopts::get_unknown_option = function(src: jsonopts::Struct, zero: jsonopts::Options) -> (any, boolean) {
        when zero is {
            &MarshalersOption => {
                if not src.flags.has(jsonflags::MARSHALERS) {
                    return (nil as &Marshalers, false)
                }
                return (assert_as<&Marshalers>(src.arshal_values.marshalers), true)
            }
            &UnmarshalersOption => {
                if not src.flags.has(jsonflags::UNMARSHALERS) {
                    return (nil as &Unmarshalers, false)
                }
                return (assert_as<&Unmarshalers>(src.arshal_values.unmarshalers), true)
            }
            _ => {
                panic(fmt::sprintf("unknown option %T", zero))
            }
        }
    }
    jsonopts::join_unknown_option = function(mutable dst: jsonopts::Struct, src: jsonopts::Options) -> jsonopts::Struct {
        {
            let src = src
            when src is {
                &MarshalersOption as src => {
                    dst.flags.set(jsonflags::MARSHALERS | 1)
                    dst.arshal_values.marshalers = src as &Marshalers
                }
                &UnmarshalersOption as src => {
                    dst.flags.set(jsonflags::UNMARSHALERS | 1)
                    dst.arshal_values.unmarshalers = src as &Unmarshalers
                }
                _ => {
                    panic(fmt::sprintf("unknown option %T", src))
                }
            }
        }
        return dst
    }
}
