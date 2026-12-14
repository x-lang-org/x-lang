// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/softfloat.go
module ssa

import cmd.compile.internal.types
import math

function softfloat(mutable f: &Func) {
    if not f.config.soft_float {
        return
    }
    let mutable new_int64 = false
    for b in f.blocks {
        for v in b.values {
            if v.type.is_float() {
                f.un_cache(v)
                when v.op is {
                    OP_PHI | OP_LOAD | OP_ARG => {
                        if v.type.size() == 4 {
                            v.type = f.config.types.u_int32
                        } else {
                            v.type = f.config.types.u_int64
                        }
                    }
                    OP_CONST32_F => {
                        v.op = OP_CONST32
                        v.type = f.config.types.u_int32
                        v.aux_int = math::float32bits(aux_to32_f(v.aux_int)) as int32 as int64
                    }
                    OP_CONST64_F => {
                        v.op = OP_CONST64
                        v.type = f.config.types.u_int64
                    }
                    OP_NEG32_F => {
                        let arg0 = v.args[0]
                        v.reset(OP_XOR32)
                        v.type = f.config.types.u_int32
                        v.add_arg(arg0)
                        let mutable mask = v.block.new_value0(v.pos, OP_CONST32, v.type)
                        mask.aux_int = -0x80000000
                        v.add_arg(mask)
                    }
                    OP_NEG64_F => {
                        let arg0 = v.args[0]
                        v.reset(OP_XOR64)
                        v.type = f.config.types.u_int64
                        v.add_arg(arg0)
                        let mutable mask = v.block.new_value0(v.pos, OP_CONST64, v.type)
                        mask.aux_int = -0x8000000000000000
                        v.add_arg(mask)
                    }
                    OP_ROUND32_F => {
                        v.op = OP_COPY
                        v.type = f.config.types.u_int32
                    }
                    OP_ROUND64_F => {
                        v.op = OP_COPY
                        v.type = f.config.types.u_int64
                    }
                }
                new_int64 = new_int64 or v.type.size() == 8
            } else if (v.op == OP_STORE or v.op == OP_ZERO or v.op == OP_MOVE) and (assert_as<&types::Type>(v.aux)).is_float() {
                {
                    let size = (assert_as<&types::Type>(v.aux)).size()
                    when size is {
                        4 => {
                            v.aux = f.config.types.u_int32
                        }
                        8 => {
                            v.aux = f.config.types.u_int64
                            new_int64 = true
                        }
                        _ => {
                            v.fatalf("bad float type with size %d", size)
                        }
                    }
                }
            }
        }
    }
    if new_int64 and f.config.reg_size == 4 {
        decompose_builtin(f)
        apply_rewrite(f, rewrite_blockdec64, rewrite_valuedec64, REMOVE_DEAD_VALUES)
    }
}
