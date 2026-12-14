// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package pgo contains the compiler-agnostic portions of PGO profile handling.
// Notably, parsing pprof profiles and serializing/deserializing from a custom
// intermediate representation.

// Translated from go1.27.5 src/cmd/internal/pgo/pprof.go
module pgo

import errors
import fmt
import internal.profile
import io
import sort

// from_p_prof parses Profile from a pprof profile.
export function from_p_prof(r: io::Reader) -> (&Profile, Error) {
    let (p, mutable err) = profile::parse(r)
    if errors::is(err, profile::err_no_data) {
        return (empty_profile(), nil)
    } else if err != nil {
        return (nil, fmt::errorf("error parsing profile: %w", err))
    }
    if p.sample.length() == 0 {
        return (empty_profile(), nil)
    }
    let mutable value_index = -1
    for (i, s) in p.sample_type {
        if (s.type == "samples" and s.unit == "count") or (s.type == "cpu" and s.unit == "nanoseconds") {
            value_index = i
            break
        }
    }
    if value_index == -1 {
        return (nil, fmt::errorf("profile does not contain a sample index with value/type \"samples/count\" or cpu/nanoseconds\""))
    }
    let g = profile::new_graph(p, &profile::Options { sample_value: function(v: [int64]) -> int64 {
        return v[value_index]
    } })
    if g.nodes.length() == 0 {
        return (empty_profile(), nil)
    }
    let mutable named_edge_map = NamedEdgeMap {}
    let mutable total_weight: int64 = 0
    (named_edge_map, total_weight, err) = create_named_edge_map(g)
    if err != nil {
        return (nil, err)
    }
    if total_weight == 0 {
        return (empty_profile(), nil)
    }
    return (&Profile { total_weight: total_weight, named_edge_map: named_edge_map }, nil)
}

// create_named_edge_map builds a map of callsite-callee edge weights from the
// profile-graph.
// Caller should ignore the profile if totalWeight == 0.
function create_named_edge_map(g: &profile::Graph) -> (NamedEdgeMap, int64, Error) {
    let mutable total_weight: int64 = 0
    let mutable seen_start_line = false
    let mutable weight = ({NamedCallEdge: int64})::new()
    for n in g.nodes {
        seen_start_line = seen_start_line or n.info.start_line != 0
        let canonical_name = n.info.name
        let mutable named_edge = NamedCallEdge { caller_name: canonical_name, call_site_offset: n.info.lineno - n.info.start_line }
        for e in n.out {
            total_weight += e.weight_value()
            named_edge.callee_name = e.dest.info.name
            weight[named_edge] += e.weight_value()
        }
    }
    if not seen_start_line {
        return (NamedEdgeMap {}, 0, fmt::errorf("profile missing Function.start_line data (Go version of profiled application too old? Go 1.20+ automatically adds this to profiles)"))
    }
    return post_process_named_edge_map(weight, total_weight)
}

function sort_by_weight(edges: [NamedCallEdge], weight: {NamedCallEdge: int64}) {
    sort::slice(edges, function(i: integer, j: integer) -> boolean {
        let ei = edges[i]
        let ej = edges[j]
        {
            let wi = weight[ei]
            let wj = weight[ej]
            if wi != wj {
                return wi > wj
            }
        }
        if ei.caller_name != ej.caller_name {
            return ei.caller_name < ej.caller_name
        }
        if ei.callee_name != ej.callee_name {
            return ei.callee_name < ej.callee_name
        }
        return ei.call_site_offset < ej.call_site_offset
    })
}

function post_process_named_edge_map(weight: {NamedCallEdge: int64}, weight_val: int64) -> (NamedEdgeMap, int64, Error) {
    let mutable edge_map = NamedEdgeMap {}
    let mutable total_weight: int64 = 0
    if weight_val == 0 {
        return (NamedEdgeMap {}, 0, nil)
    }
    let mutable by_weight = ([NamedCallEdge])::with_capacity(weight.length())
    for named_edge in weight.keys() {
        by_weight = by_weight.appending(named_edge)
    }
    sort_by_weight(by_weight, weight)
    edge_map = NamedEdgeMap { weight: weight, by_weight: by_weight }
    total_weight = weight_val
    return (edge_map, total_weight, nil)
}
