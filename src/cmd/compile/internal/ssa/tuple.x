// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/tuple.go
module ssa

import unsafe as _

//go:linkname tighten_tuple_selectors cmd/compile/internal/ssa.tightenTupleSelectors
// tighten_tuple_selectors ensures that tuple selectors (Select0, Select1,
// and SelectN ops) are in the same block as their tuple generator. The
// function also ensures that there are no duplicate tuple selectors.
// These properties are expected by the scheduler but may not have
// been maintained by the optimization pipeline up to this point.
// See issues 16741 and 39472.
function tighten_tuple_selectors(mutable f: &Func) {
    let mutable selectors = ({struct { id: ID, which: integer }: &Value})::new()
    for b in f.blocks {
        for selector in b.values {
            let mutable tuple: &Value = nil
            let mutable idx = 0
            when selector.op is {
                OP_SELECT1 => {
                    idx = 1
                    {
                        tuple = selector.args[0]
                        if not tuple.type.is_tuple() {
                            f.fatalf("arg of tuple selector %s is not a tuple: %s", selector.string(), tuple.long_string())
                        }
                    }
                }
                OP_SELECT0 => {
                    tuple = selector.args[0]
                    if not tuple.type.is_tuple() {
                        f.fatalf("arg of tuple selector %s is not a tuple: %s", selector.string(), tuple.long_string())
                    }
                }
                OP_SELECT_N => {
                    tuple = selector.args[0]
                    idx = selector.aux_int as integer
                    if not tuple.type.is_results() {
                        f.fatalf("arg of result selector %s is not a results: %s", selector.string(), tuple.long_string())
                    }
                }
                _ => {
                    continue
                }
            }
            let key = struct { id: ID, which: integer } { id: tuple.id, which: idx }
            {
                let t = selectors[key]
                if t != nil {
                    if selector != t {
                        selector.copy_of(t)
                    }
                    continue
                }
            }
            if selector.block != tuple.block {
                let t = selector.copy_into(tuple.block)
                selector.copy_of(t)
                selectors[key] = t
                continue
            }
            selectors[key] = selector
        }
    }
}
