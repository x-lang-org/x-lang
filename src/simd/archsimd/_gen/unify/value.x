// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/value.go
module unify

import fmt
import iter
import reflect

// A Value represents a structured, non-deterministic value consisting of
// strings, tuples of Values, and string-keyed maps of Values. A
// non-deterministic Value will also contain variables, which are resolved via
// an environment as part of a `Closure`.
// For debugging, a Value can also track the source position it was read from in
// an input file, and its provenance from other Values.
export struct Value {
    export domain: Domain,
    pos_field: &Pos,
    parents: &[&Value; 2],
}

let top_value = &Value { domain: Top {} }

let bottom_value = &Value { domain: nil }

// new_value returns a new `Value` with the given domain and no position
// information.
export function new_value(d: Domain) -> &Value {
    return &Value { domain: d }
}

// new_value_pos returns a new `Value` with the given domain at position p.
export function new_value_pos(d: Domain, mutable p: Pos) -> &Value {
    return &Value { domain: d, pos_field: &p }
}

// new_value_from returns a new `Value` with the given domain that copies the
// position information of p.
function new_value_from(d: Domain, p: &Value) -> &Value {
    return &Value { domain: d, pos_field: p.pos_field, parents: p.parents }
}

function unified(d: Domain, p1: &Value, p2: &Value) -> &Value {
    return &Value { domain: d, parents: &([&Value; 2]) { p1, p2 } }
}

export function (v: &Value).pos() -> Pos {
    if v.pos_field == nil {
        return Pos {}
    }
    return *v.pos_field
}

export function (mutable v: &Value).pos_string() -> string {
    let mutable b: [byte] = nil
    for root in v.provenance() {
        if b.length() > 0 {
            b = b.appending(' ')
        }
        (b, _) = root.pos_field.append_text(b)
    }
    return b as string
}

export function (v: &Value).why_not_exact() -> string {
    if v.domain == nil {
        return "v.Domain is nil"
    }
    return v.domain.why_not_exact()
}

export function (v: &Value).exact() -> boolean {
    if v.domain == nil {
        return false
    }
    return v.domain.exact()
}

// Value.decode decodes v into a Go value.
// v must be exact, except that it can include Top. into must be a pointer.
// `Def`s are decoded into structs. `Tuple`s are decoded into slices. `StringValue`s
// are decoded into strings or ints. Any field can itself be a pointer to one of
// these types. Top can be decoded into a pointer-typed field and will set the
// field to nil. Anything else will allocate a value if necessary.
// Any type may implement `Decoder`, in which case its DecodeUnified method will
// be called instead of using the default decoding scheme.
export function (v: &Value).decode(into: any) -> Error {
    let rv = reflect::value_of(into)
    if rv.kind() != reflect::POINTER {
        return fmt::errorf("cannot decode into non-pointer %T", into)
    }
    return decode_reflect(v, rv.elem())
}

function decode_reflect(v: &Value, mutable rv: reflect::Value) -> Error {
    let mutable ptr = reflect::Value {}
    if rv.kind() == reflect::POINTER {
        if rv.is_nil() {
            {
                let (_, ok) = try_as<Top>(v.domain)
                if not ok {
                    ptr = rv
                    rv = reflect::new(rv.type().elem()).elem()
                }
            }
        } else {
            rv = rv.elem()
        }
    }
    let mutable err: Error = nil
    if reflect::pointer_to(rv.type()).implements(decoder_type) {
        err = (assert_as<Decoder>(rv.addr().interface())).decode_unified(v)
    } else {
        err = v.domain.decode(rv)
    }
    if err == nil and ptr.is_valid() {
        ptr.set(rv.addr())
    }
    return err
}

// Decoder can be implemented by types as a custom implementation of [Decode]
// for that type.
export interface Decoder {
    function decode_unified(v: &Value) -> Error
}

let decoder_type = reflect::type_of(nil as &Decoder).elem()

// Value.provenance iterates over all of the source Values that have contributed to
// this Value.
export function (v: &Value).provenance() -> iter::Seq<&Value> {
    return function(yield: (&Value) -> boolean) {
        let mutable rec: (&Value) -> boolean = nil
        rec = function(d: &Value) -> boolean {
            if d.pos_field != nil {
                if not yield(d) {
                    return false
                }
            }
            if d.parents != nil {
                for p in d.parents {
                    if not rec(p) {
                        return false
                    }
                }
            }
            return true
        }
        rec(v)
    }
}
