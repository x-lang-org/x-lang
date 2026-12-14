// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/routing_index.go
module http

import math

// A routingIndex optimizes conflict detection by indexing patterns.
// The basic idea is to rule out patterns that cannot conflict with a given
// pattern because they have a different literal in a corresponding segment.
// See the comments in `RoutingIndex.possibly_conflicting_patterns` for more details.
struct RoutingIndex {
    segments: {RoutingIndexKey: [&Pattern]},
    multis: [&Pattern],
}

struct RoutingIndexKey {
    pos: integer,
    s: string,
}

function (mutable idx: &RoutingIndex).add_pattern(mutable pat: &Pattern) {
    if pat.last_segment().multi {
        idx.multis = idx.multis.appending(pat)
    } else {
        if idx.segments == nil {
            idx.segments = ({RoutingIndexKey: [&Pattern]})::new()
        }
        for (pos, seg) in pat.segments {
            let mutable key = RoutingIndexKey { pos: pos, s: "" }
            if not seg.wild {
                key.s = seg.s
            }
            idx.segments[key] = idx.segments[key].appending(pat)
        }
    }
}

// RoutingIndex.possibly_conflicting_patterns calls f on all patterns that might conflict with
// pat. If f returns a non-nil error, possiblyConflictingPatterns returns immediately
// with that error.
// To be correct, possiblyConflictingPatterns must include all patterns that
// might conflict. But it may also include patterns that cannot conflict.
// For instance, an implementation that returns all registered patterns is correct.
// We use this fact throughout, simplifying the implementation by returning more
// patterns that we might need to.
function (idx: &RoutingIndex).possibly_conflicting_patterns(mutable pat: &Pattern, f: (&Pattern) -> Error) -> Error {
    let mutable err: Error = nil
    let apply = function(pats: [&Pattern]) -> Error {
        if err != nil {
            return err
        }
        for p in pats {
            err = f(p)
            if err != nil {
                return err
            }
        }
        return nil
    }
    {
        let err = apply(idx.multis)
        if err != nil {
            return err
        }
    }
    if pat.last_segment().s == "/" {
        return apply(idx.segments[RoutingIndexKey { s: "/", pos: pat.segments.length() - 1 }])
    }
    let mutable lmin: [&Pattern] = nil
    let mutable wmin: [&Pattern] = nil
    let mutable min = math::MAX_INT
    let mutable has_lit = false
    for (i, seg) in pat.segments {
        if seg.multi {
            break
        }
        if not seg.wild {
            has_lit = true
            let lpats = idx.segments[RoutingIndexKey { s: seg.s, pos: i }]
            let wpats = idx.segments[RoutingIndexKey { s: "", pos: i }]
            {
                let sum = lpats.length() + wpats.length()
                if sum < min {
                    lmin = lpats
                    wmin = wpats
                    min = sum
                }
            }
        }
    }
    if has_lit {
        apply(lmin)
        apply(wmin)
        return err
    }
    for pats in idx.segments.values() {
        apply(pats)
    }
    return err
}
