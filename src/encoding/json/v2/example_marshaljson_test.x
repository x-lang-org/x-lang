// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/example_marshaljson_test.go
module json_test

import fmt
import log
import maps
import slices
import encoding.json.jsontext
import encoding.json.v2 as json

// IntSet is a simple set of numbers, implemented using a map.
export type IntSet = {integer: struct {}}

// IntSet.marshal_json_to encodes s as a JSON array into enc.
export function (s: &IntSet).marshal_json_to(mutable enc: &jsontext::Encoder) -> Error {
    {
        let err = enc.write_token(jsontext::begin_array)
        if err != nil {
            return err
        }
    }
    let mutable keys = maps::keys(*s)
    let (deterministic, _) = json::get_option(enc.options(), json::deterministic)
    if deterministic {
        keys = slices::values(slices::sorted(keys))
    }
    for k in keys {
        {
            let err = json::marshal_encode(enc, k)
            if err != nil {
                return err
            }
        }
    }
    {
        let err = enc.write_token(jsontext::end_array)
        if err != nil {
            return err
        }
    }
    return nil
}

// IntSet.unmarshal_json_from decodes a JSON array from dec into s.
export function (mutable s: &IntSet).unmarshal_json_from(mutable dec: &jsontext::Decoder) -> Error {
    {
        let k = dec.peek_kind()
        if k != '[' {
            return &json::SemanticError { json_kind: k }
        }
    }
    {
        let (_, err) = dec.read_token()
        if err != nil {
            return err
        }
    }
    while dec.peek_kind() != ']' {
        let mutable v: integer = 0
        {
            let err = json::unmarshal_decode(dec, &v)
            if err != nil {
                return err
            }
        }
        if *s == nil {
            *s = IntSet::new()
        }
        (*s)[v] = struct {}
    }
    {
        let (_, err) = dec.read_token()
        if err != nil {
            return err
        }
    }
    return nil
}

// Custom types may define custom marshal behavior with [MarshalerTo].
export function example_marshaler_to() {
    let mutable set = { 1: struct {}, 2: struct {}, 3: struct {} }
    let (b, err) = json::marshal(&set, json::deterministic(true))
    if err != nil {
        log::fatal(err)
    }
    let mutable v = b as jsontext::Value
    v.indent()
    fmt::println(v as string)
}

// Custom types may define custom unmarshal behavior with [UnmarshalerFrom].
export function example_unmarshaler_from() {
    let s = "[1,2,3]"
    let mutable set: IntSet = nil
    let err = json::unmarshal(s as [byte], &set)
    if err != nil {
        log::fatal(err)
    }
    fmt::println(set)
}
