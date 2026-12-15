// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.2 — src/encoding/json/v2/example_orderedobject_test.x
module json_test

import fmt
import log
import reflect
import encoding.json.jsontext
import encoding.json.v2 as json

// OrderedObject is an ordered sequence of name/value members in a JSON object.
// RFC 8259 defines an object as an "unordered collection".
// JSON implementations need not make "ordering of object members visible"
// to applications nor will they agree on the semantic meaning of an object if
// "the names within an object are not unique". For maximum compatibility,
// applications should avoid relying on ordering or duplicity of object names.
export type OrderedObject<V> = [ObjectMember<V>]

// ObjectMember is a JSON object member.
export struct ObjectMember<V> {
    export name: string `json:"Name"`,
    export value: V `json:"Value"`,
}

// OrderedObject.marshal_json_to encodes obj as a JSON object into enc.
export function (mutable obj: &OrderedObject<V>).marshal_json_to(mutable enc: &jsontext::Encoder) -> Error {
    {
        let err = enc.write_token(jsontext::begin_object)
        if err != nil {
            return err
        }
    }
    for i in 0..<(*obj).length() {
        let mutable member = &(*obj)[i]
        {
            let err = json::marshal_encode(enc, &member.name)
            if err != nil {
                return err
            }
        }
        {
            let err = json::marshal_encode(enc, &member.value)
            if err != nil {
                return err
            }
        }
    }
    {
        let err = enc.write_token(jsontext::end_object)
        if err != nil {
            return err
        }
    }
    return nil
}

// OrderedObject.unmarshal_json_from decodes a JSON object from dec into obj.
export function (mutable obj: &OrderedObject<V>).unmarshal_json_from(mutable dec: &jsontext::Decoder) -> Error {
    {
        let k = dec.peek_kind()
        if k != '{' {
            return &json::SemanticError { json_kind: k }
        }
    }
    {
        let (_, err) = dec.read_token()
        if err != nil {
            return err
        }
    }
    while dec.peek_kind() != '}' {
        *obj = (*obj).appending(ObjectMember<V> {})
        let mutable member = &(*obj)[(*obj).length() - 1]
        {
            let err = json::unmarshal_decode(dec, &member.name)
            if err != nil {
                return err
            }
        }
        {
            let err = json::unmarshal_decode(dec, &member.value)
            if err != nil {
                return err
            }
        }
    }
    {
        let (_, err) = dec.read_token()
        if err != nil {
            return err
        }
    }
    return nil
}

// The exact order of JSON object can be preserved through the use of a
// specialized type that implements [MarshalerTo] and [UnmarshalerFrom].
export function example_ordered_object() {
    let mutable want = OrderedObject<string> { ObjectMember<string> { name: "fizz", value: "buzz" }, ObjectMember<string> { name: "hello", value: "world" }, ObjectMember<string> { name: "fizz", value: "wuzz" } }
    let (b, mutable err) = json::marshal(&want, jsontext::allow_duplicate_names(true))
    if err != nil {
        log::fatal(err)
    }
    let mutable got: OrderedObject<string> = nil
    err = json::unmarshal(b, &got, jsontext::allow_duplicate_names(true))
    if err != nil {
        log::fatal(err)
    }
    if not reflect::deep_equal(got, want) {
        log::fatalf("roundtrip mismatch: got %v, want %v", got, want)
    }
    let mutable v = b as jsontext::Value
    v.indent()
    fmt::println(v as string)
}
