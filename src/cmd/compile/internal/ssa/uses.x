// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/uses.go
module ssa

// UseInfo provides a map from a value to the users of that value.
// We do not keep track of this data in the IR directly, as it is
// expensive to keep updated. But sometimes we need to compute it
// temporarily.
// A useInfo is only valid until the next modification of the IR.
// Note that block control uses are not reported. (TODO: add
// if needed.)
// Also, index of use is not reported. (TODO: add if needed.)
// We keep track of all uses in a single array, and use a
// starts array to tell us where to find the sub-array for
// each value.
// For a function with 10 values, we would have:
// starts[0]    starts[1]  starts[2] starts[9]   uses.length()
// |            |            |     |            |
// v            v            v     v            v
// +------------+------------+-...-+------------+
// | uses of v0 | uses of v1 | ... | uses of v9 |
// +------------+------------+-...-+------------+
// We can find all the uses of v by listing all entries
// of uses between starts[v.ID] and starts[v.ID+1].
struct UseInfo {
    starts: [int32],
    uses: [&Value],
}

// build useInfo for a function. Result only valid until
// the next modification of f.
function uses(mutable f: &Func) -> UseInfo {
    let mutable idx = f.cache.alloc_int32_slice(f.num_values())
    for b in f.blocks {
        for v in b.values {
            idx[v.id] = v.uses
        }
    }
    let mutable cum: int32 = 0
    for (vid, uses) in idx {
        cum += uses
        idx[vid] = cum
    }
    let mutable uses = f.cache.alloc_value_slice(cum as integer)
    for b in f.blocks {
        for v in b.values {
            for a in v.args {
                idx[a.id] -= 1
                uses[idx[a.id]] = v
            }
        }
    }
    for b in f.blocks {
        for c in b.control_values() {
            idx[c.id] -= 1
        }
    }
    return UseInfo { starts: idx, uses: uses }
}

// UseInfo.get returns a list of uses of v.
// Every use in an argument slot is listed (e.g. for
// w=(Add v v), w is listed twice in the uses of v).
// Uses by Block.Controls are not reported.
function (u: UseInfo).get(v: &Value) -> [&Value] {
    let i = u.starts[v.id]
    let mutable j: int32 = 0
    if v.id as integer < u.starts.length() - 1 {
        j = u.starts[v.id + 1]
    } else {
        j = u.uses.length() as int32
    }
    let mutable r = u.uses[i..<j]
    while r.length() > 0 and r[0] == nil {
        r = r[1..]
    }
    return r
}

function (u: UseInfo).free(mutable f: &Func) {
    f.cache.free_int32_slice(u.starts)
    f.cache.free_value_slice(u.uses)
}
