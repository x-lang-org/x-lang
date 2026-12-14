// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package pgo contains the compiler-agnostic portions of PGO profile handling.
// Notably, parsing pprof profiles and serializing/deserializing from a custom
// intermediate representation.

// Translated from go1.27.5 src/cmd/internal/pgo/pgo.go
module pgo

// Profile contains the processed data from the PGO profile.
export struct Profile {
    export total_weight: int64,
    export named_edge_map: NamedEdgeMap,
}

// NamedCallEdge identifies a call edge by linker symbol names and call site
// offset.
export struct NamedCallEdge {
    export caller_name: string,
    export callee_name: string,
    export call_site_offset: integer,
}

// NamedEdgeMap contains all unique call edges in the profile and their
// edge weight.
export struct NamedEdgeMap {
    export weight: {NamedCallEdge: int64},
    export by_weight: [NamedCallEdge],
}

function empty_profile() -> &Profile {
    return &Profile { named_edge_map: NamedEdgeMap { by_weight: ([NamedCallEdge])::with_length(0), weight: ({NamedCallEdge: int64})::new() } }
}

// weight_in_percentage converts profile weights to a percentage.
export function weight_in_percentage(value: int64, total: int64) -> float {
    return (value as float) / (total as float) * 100
}
