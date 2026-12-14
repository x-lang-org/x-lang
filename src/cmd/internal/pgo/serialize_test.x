// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/pgo/serialize_test.go
module pgo

import bytes
import encoding.binary
import fmt
import reflect
import strings
import testing

// equal returns an error if got and want are not equal.
function equal(got: &Profile, want: &Profile) -> Error {
    if got.total_weight != want.total_weight {
        return fmt::errorf("got.TotalWeight %d != want.TotalWeight %d", got.total_weight, want.total_weight)
    }
    if not reflect::deep_equal(got.named_edge_map.by_weight, want.named_edge_map.by_weight) {
        return fmt::errorf("got.NamedEdgeMap.ByWeight != want.NamedEdgeMap.ByWeight\ngot = %+v\nwant = %+v", got.named_edge_map.by_weight, want.named_edge_map.by_weight)
    }
    if not reflect::deep_equal(got.named_edge_map.weight, want.named_edge_map.weight) {
        return fmt::errorf("got.NamedEdgeMap.Weight != want.NamedEdgeMap.Weight\ngot = %+v\nwant = %+v", got.named_edge_map.weight, want.named_edge_map.weight)
    }
    return nil
}

function test_round_trip_inner(mutable t: &testing::T, mutable d: &Profile) -> [byte] {
    let mutable buf = bytes::Buffer {}
    let (n, mutable err) = d.write_to(&buf)
    if err != nil {
        t.common.fatalf("WriteTo got err %v want nil", err)
    }
    if n != buf.len() as int64 {
        t.common.errorf("WriteTo got n %d want %d", n, buf.len() as int64)
    }
    let b = buf.bytes()
    let mutable got: &Profile = nil
    (got, err) = from_serialized(&buf)
    if err != nil {
        t.common.fatalf("processSerialized got err %v want nil", err)
    }
    {
        let err = equal(got, d)
        if err != nil {
            t.common.errorf("processSerialized output does not match input: %v", err)
        }
    }
    return b
}

export function test_empty(mutable t: &testing::T) {
    let d = empty_profile()
    let b = test_round_trip_inner(t, d)
    if b as string != SERIALIZATION_HEADER {
        t.common.errorf("WriteTo got %q want %q", b as string, SERIALIZATION_HEADER)
    }
}

export function test_round_trip(t: &testing::T) {
    let d = &Profile { total_weight: 3, named_edge_map: NamedEdgeMap { by_weight: [NamedCallEdge { caller_name: "a", callee_name: "b", call_site_offset: 14 }, NamedCallEdge { caller_name: "c", callee_name: "d", call_site_offset: 15 }], weight: { NamedCallEdge { caller_name: "a", callee_name: "b", call_site_offset: 14 }: 2, NamedCallEdge { caller_name: "c", callee_name: "d", call_site_offset: 15 }: 1 } } }
    test_round_trip_inner(t, d)
}

function construct_fuzz_profile(mutable t: &testing::T, b: [byte]) -> &Profile {
    let mutable r = bytes::new_reader(b)
    let consume_string = function() -> (string, boolean) {
        let (length, mutable err) = r.read_byte()
        if err != nil {
            return ("", false)
        }
        if length == 0 {
            return ("", false)
        }
        let b = ([byte])::with_length(length)
        (_, err) = r.read(b)
        if err != nil {
            return ("", false)
        }
        return (b as string, true)
    }
    let consume_int64 = function() -> (int64, boolean) {
        let b = ([byte])::with_length(8)
        let (_, err) = r.read(b)
        if err != nil {
            return (0, false)
        }
        return (binary::little_endian.uint64(b) as int64, true)
    }
    let mutable d = empty_profile()
    loop {
        let (caller, mutable ok) = consume_string()
        if not ok {
            break
        }
        if strings::contains_any(caller, " \r\n") {
            t.common.skip("caller contains space or newline")
        }
        let mutable callee: string = ""
        (callee, ok) = consume_string()
        if not ok {
            break
        }
        if strings::contains_any(callee, " \r\n") {
            t.common.skip("callee contains space or newline")
        }
        let mutable line: int64 = 0
        (line, ok) = consume_int64()
        if not ok {
            break
        }
        let mutable weight: int64 = 0
        (weight, ok) = consume_int64()
        if not ok {
            break
        }
        let edge = NamedCallEdge { caller_name: caller, callee_name: callee, call_site_offset: line as integer }
        {
            let (_, ok) = d.named_edge_map.weight[edge]
            if ok {
                t.common.skip("duplicate edge")
            }
        }
        d.named_edge_map.weight[edge] = weight
        d.total_weight += weight
    }
    let mutable by_weight = ([NamedCallEdge])::with_capacity(d.named_edge_map.weight.length())
    for named_edge in d.named_edge_map.weight.keys() {
        by_weight = by_weight.appending(named_edge)
    }
    sort_by_weight(by_weight, d.named_edge_map.weight)
    d.named_edge_map.by_weight = by_weight
    return d
}

export function fuzz_round_trip(mutable f: &testing::F) {
    f.add("" as [byte])
    f.fuzz(function(t: &testing::T, b: [byte]) {
        let d = construct_fuzz_profile(t, b)
        test_round_trip_inner(t, d)
    })
}
