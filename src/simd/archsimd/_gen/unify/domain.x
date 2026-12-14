// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/domain.go
module unify

import fmt
import iter
import maps
import reflect
import regexp
import slices
import strconv
import strings

// A Domain is a non-empty set of values, all of the same kind.
// Domain may be a scalar:
// - `StringValue` - Represents string-typed values.
// Or a composite:
// - `Def` - A mapping from fixed keys to `Domain`s.
// - `Tuple` - A fixed-length sequence of `Domain`s or
// all possible lengths repeating a `Domain`.
// Or top or bottom:
// - `Top` - Represents all possible values of all kinds.
// - nil - Represents no values.
// Or a variable:
// - `Var` - A value captured in the environment.
export interface Domain {
    function exact() -> boolean
    function why_not_exact() -> string
    private function decode(_: reflect::Value) -> Error
}

struct InexactError {
    value_type: string,
    go_type: string,
}

export function (e: &InexactError).error() -> string {
    return fmt::sprintf("cannot store inexact %s value in %s", e.value_type, e.go_type)
}

struct DecodeError {
    path: string,
    err: Error,
}

function new_decode_error(path: string, err: Error) -> &DecodeError {
    {
        let (err, ok) = try_as<&DecodeError>(err)
        if ok {
            return &DecodeError { path: path + "." + err.path, err: err.err }
        }
    }
    return &DecodeError { path: path, err: err }
}

export function (e: &DecodeError).unwrap() -> Error {
    return e.err
}

export function (e: &DecodeError).error() -> string {
    return fmt::sprintf("%s: %s", e.path, e.err)
}

// Top represents all possible values of all possible types.
export struct Top {}

export function (t: Top).exact() -> boolean {
    return false
}

export function (t: Top).why_not_exact() -> string {
    return "is top"
}

function (t: Top).decode(rv: reflect::Value) -> Error {
    if rv.kind() != reflect::POINTER {
        return &InexactError { value_type: "top", go_type: rv.type().string() }
    }
    rv.set_zero()
    return nil
}

// A Def is a mapping from field names to `Value`s. Any fields not explicitly
// listed have `Value` `Top`.
export struct Def {
    fields: {string: &Value},
}

// A DefBuilder builds a `Def` one field at a time. The zero value is an empty
// `Def`.
export struct DefBuilder {
    fields: {string: &Value},
}

export function (mutable b: &DefBuilder).add(name: string, v: &Value) {
    if b.fields == nil {
        b.fields = ({string: &Value})::new()
    }
    {
        let (old, ok) = b.fields[name]
        if ok {
            panic(fmt::sprintf("duplicate field %q, added value is %v, old value is %v", name, v, old))
        }
    }
    b.fields[name] = v
}

// DefBuilder.build constructs a `Def` from the fields added to this builder.
export function (b: &DefBuilder).build() -> Def {
    return Def { fields: maps::clone(b.fields) }
}

// Def.exact returns true if all field Values are exact.
export function (d: Def).exact() -> boolean {
    for v in d.fields.values() {
        if not v.exact() {
            return false
        }
    }
    return true
}

// Def.why_not_exact returns why the value is not exact
export function (d: Def).why_not_exact() -> string {
    for (s, v) in d.fields {
        if not v.exact() {
            let w = v.why_not_exact()
            return "field " + s + ": " + w
        }
    }
    return ""
}

function (d: Def).decode(rv: reflect::Value) -> Error {
    if rv.kind() != reflect::STRUCT {
        return fmt::errorf("cannot decode Def into %s", rv.type())
    }
    let mutable lowered: {string: string} = nil
    let rt = rv.type()
    for fi in 0..<rv.num_field() {
        let f_type = rt.field(fi)
        if f_type.pkg_path != "" {
            continue
        }
        let mutable v = d.fields[f_type.name]
        if v == nil {
            v = top_value
            let (canon, ok) = d.fields[strings::to_lower(f_type.name)]
            if ok {
                v = canon
            } else {
                if lowered == nil {
                    lowered = ({string: string})::with_capacity(d.fields.length())
                    for k in d.fields.keys() {
                        let l = strings::to_lower(k)
                        if k != l {
                            lowered[l] = k
                        }
                    }
                }
                let (canon, ok) = lowered[strings::to_lower(f_type.name)]
                if ok {
                    v = d.fields[canon]
                }
            }
        }
        {
            let err = decode_reflect(v, rv.field(fi))
            if err != nil {
                return new_decode_error(f_type.name, err)
            }
        }
    }
    return nil
}

function (d: Def).keys() -> [string] {
    return slices::sorted(maps::keys(d.fields))
}

export function (d: Def).all() -> iter::Seq2<string, &Value> {
    let keys = slices::sorted(maps::keys(d.fields))
    return function(yield: (string, &Value) -> boolean) {
        for k in keys {
            if not yield(k, d.fields[k]) {
                return
            }
        }
    }
}

// A Tuple is a sequence of Values in one of two forms: 1. a fixed-length tuple,
// where each Value can be different or 2. a "repeated tuple", which is a Value
// repeated 0 or more times.
export struct Tuple {
    vs: [&Value],
    repeat: [(EnvSet) -> (&Value, EnvSet)],
}

export function new_tuple(vs: [&Value]...) -> Tuple {
    return Tuple { vs: vs }
}

export function new_repeat(gens: [(EnvSet) -> (&Value, EnvSet)]...) -> Tuple {
    return Tuple { repeat: gens }
}

export function (d: Tuple).exact() -> boolean {
    if d.repeat != nil {
        return false
    }
    for v in d.vs {
        if not v.exact() {
            return false
        }
    }
    return true
}

export function (d: Tuple).why_not_exact() -> string {
    if d.repeat != nil {
        return "d.repeat is not nil"
    }
    for (i, v) in d.vs {
        if not v.exact() {
            let w = v.why_not_exact()
            return "index " + strconv::format_int(i as int64, 10) + ": " + w
        }
    }
    return ""
}

function (d: Tuple).decode(rv: reflect::Value) -> Error {
    if d.repeat != nil {
        return &InexactError { value_type: "repeated tuple", go_type: rv.type().string() }
    }
    if rv.kind() != reflect::SLICE {
        return fmt::errorf("cannot decode Tuple into %s", rv.type())
    }
    if rv.is_nil() or rv.cap() < d.vs.length() {
        rv.set(reflect::make_slice(rv.type(), d.vs.length(), d.vs.length()))
    } else {
        rv.set_len(d.vs.length())
    }
    for (i, v) in d.vs {
        {
            let err = decode_reflect(v, rv.index(i))
            if err != nil {
                return new_decode_error(fmt::sprintf("%d", i), err)
            }
        }
    }
    return nil
}

// A String represents a set of strings. It can represent the intersection of a
// set of regexps, or a single exact string. In general, the domain of a String
// is non-empty, but we do not attempt to prove emptiness of a regexp value.
export struct StringValue {
    kind: StringKind,
    re: [&regexp::Regexp],
    exact_field: string,
}

type StringKind = integer

const STRING_REGEX: StringKind = 0

const STRING_EXACT: StringKind = 1

export function new_string_regex(mutable exprs: [string]...) -> (StringValue, Error) {
    if exprs.length() == 0 {
        exprs = [""]
    }
    let mutable v = StringValue { kind: -1 }
    for expr in exprs {
        if expr == "" {
            v = StringValue { kind: STRING_EXACT, exact_field: "" }
            continue
        }
        let (mutable re, err) = regexp::compile("\\A(?:" + expr + ")\\z")
        if err != nil {
            return (StringValue {}, fmt::errorf("parsing value: %s", err))
        }
        if v.kind == STRING_EXACT {
            continue
        }
        {
            let (exact, complete) = re.literal_prefix()
            if complete {
                v = StringValue { kind: STRING_EXACT, exact_field: exact }
            } else {
                v.kind = STRING_REGEX
                v.re = v.re.appending(re)
            }
        }
    }
    return (v, nil)
}

export function new_string_exact(s: string) -> StringValue {
    return StringValue { kind: STRING_EXACT, exact_field: s }
}

// StringValue.exact returns whether this Value is known to consist of a single string.
export function (d: StringValue).exact() -> boolean {
    return d.kind == STRING_EXACT
}

export function (d: StringValue).why_not_exact() -> string {
    if d.kind == STRING_EXACT {
        return ""
    }
    return "string is not exact"
}

function (d: StringValue).decode(rv: reflect::Value) -> Error {
    if d.kind != STRING_EXACT {
        return &InexactError { value_type: "regex", go_type: rv.type().string() }
    }
    when rv.kind() is {
        reflect::STRING => {
            rv.set_string(d.exact_field)
        }
        reflect::INT => {
            let (i, err) = strconv::atoi(d.exact_field)
            if err != nil {
                return fmt::errorf("cannot decode String into %s: %s", rv.type(), err)
            }
            rv.set_int(i as int64)
        }
        reflect::BOOL => {
            let (b, err) = strconv::parse_bool(d.exact_field)
            if err != nil {
                return fmt::errorf("cannot decode String into %s: %s", rv.type(), err)
            }
            rv.set_bool(b)
        }
        _ => {
            return fmt::errorf("cannot decode String into %s", rv.type())
        }
    }
    return nil
}
