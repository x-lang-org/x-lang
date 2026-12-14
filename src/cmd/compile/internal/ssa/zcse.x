// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/zcse.go
module ssa

import cmd.compile.internal.types
import unsafe as _

// zcse does an initial pass of common-subexpression elimination on the
// function for values with zero arguments to allow the more expensive cse
// to begin with a reduced number of values. Values are just relinked,
// nothing is deleted. A subsequent deadcode pass is required to actually
// remove duplicate expressions.
function zcse(mutable f: &Func) {
    let mutable vals = ({Vkey: &Value})::new()
    for b in f.blocks {
        {
            let mutable i = 0
            while i < b.values.length() {
                let mutable v = b.values[i]
                if opcode_table[v.op].arg_len == 0 {
                    let key = Vkey { op: v.op, ai: key_for(v), ax: v.aux, t: v.type }
                    if vals[key] == nil {
                        vals[key] = v
                        if b != f.entry {
                            v.block = f.entry
                            f.entry.values = f.entry.values.appending(v)
                            let last = b.values.length() - 1
                            b.values[i] = b.values[last]
                            b.values[last] = nil
                            b.values = b.values[..<last]
                            i -= 1
                        }
                    }
                }
                i += 1
            }
        }
    }
    for b in f.blocks {
        for v in b.values {
            for (i, a) in v.args {
                if opcode_table[a.op].arg_len == 0 {
                    let key = Vkey { op: a.op, ai: key_for(a), ax: a.aux, t: a.type }
                    {
                        let (rv, ok) = vals[key]
                        if ok {
                            v.set_arg(i, rv)
                        }
                    }
                }
            }
        }
    }
}

// Vkey is a type used to uniquely identify a zero arg value.
struct Vkey {
    op: Op,
    ai: int64,
    ax: Aux,
    t: &types::Type,
}

//go:linkname key_for cmd/compile/internal/ssa.keyFor
// key_for returns the AuxInt portion of a  key structure uniquely identifying a
// zero arg value for the supported ops.
function key_for(v: &Value) -> int64 {
    when v.op is {
        OP_CONST64 | OP_CONST64_F | OP_CONST32_F => {
            return v.aux_int
        }
        OP_CONST32 => {
            return v.aux_int as int32 as int64
        }
        OP_CONST16 => {
            return v.aux_int as int16 as int64
        }
        OP_CONST8 | OP_CONST_BOOL => {
            return v.aux_int as int8 as int64
        }
        _ => {
            return v.aux_int
        }
    }
}
