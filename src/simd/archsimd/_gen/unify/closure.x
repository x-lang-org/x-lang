// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/closure.go
module unify

import fmt
import iter
import maps
import slices

export struct Closure {
    val: &Value,
    env: EnvSet,
}

export function new_sum(vs: [&Value]...) -> Closure {
    let id = new_ident("sum")
    return Closure { val: new_value(Var { id: id }), env: top_env.bind(id, vs...) }
}

// Closure.is_bottom returns whether c consists of no values.
export function (c: Closure).is_bottom() -> boolean {
    return c.val.domain == nil
}

// Closure.summands returns the top-level Values of c. This assumes the top-level of c
// was constructed as a sum, and is mostly useful for debugging.
export function (c: Closure).summands() -> iter::Seq<&Value> {
    return function(yield: (&Value) -> boolean) {
        let mutable rec: (&Value, EnvSet) -> boolean = nil
        rec = function(v: &Value, env: EnvSet) -> boolean {
            when v.domain is {
                Var as d => {
                    let parts = env.partition_by(d.id)
                    for part in parts {
                        if not rec(part.value, part.env) {
                            return false
                        }
                    }
                    return true
                }
                _ => {
                    return yield(v)
                }
            }
        }
        rec(c.val, c.env)
    }
}

// Closure.all enumerates all possible concrete values of c by substituting variables
// from the environment.
// E.g., enumerating this Value
// a: !sum [1, 2]
// b: !sum [3, 4]
// results in
// - {a: 1, b: 3}
// - {a: 1, b: 4}
// - {a: 2, b: 3}
// - {a: 2, b: 4}
export function (mutable c: Closure).all() -> iter::Seq<&Value> {
    return function(yield: (&Value) -> boolean) {
        c.val.all1(c.env, function(v: &Value, e: EnvSet) -> boolean {
            return yield(v)
        })
    }
}

function (v: &Value).all1(e: EnvSet, cont: (&Value, EnvSet) -> boolean) -> boolean {
    {
        let d = v.domain
        when d is {
            _ => {
                panic(fmt::sprintf("unknown domain type %T", d))
            }
            nil => {
                return true
            }
            Top | StringValue => {
                return cont(v, e)
            }
            Def as d => {
                let fields = d.keys()
                let mutable parts = ({string: &Value})::with_capacity(fields.length())
                let mutable all_elt: (integer, EnvSet) -> boolean = nil
                all_elt = function(elt: integer, e: EnvSet) -> boolean {
                    if elt == fields.length() {
                        let n_val = new_value_from(Def { fields: maps::clone(parts) }, v)
                        return cont(n_val, e)
                    }
                    return d.fields[fields[elt]].all1(e, function(v: &Value, e: EnvSet) -> boolean {
                        parts[fields[elt]] = v
                        return all_elt(elt + 1, e)
                    })
                }
                return all_elt(0, e)
            }
            Tuple as d => {
                if d.repeat != nil {
                    return cont(v, e)
                }
                let mutable parts = ([&Value])::with_length(d.vs.length())
                let mutable all_elt: (integer, EnvSet) -> boolean = nil
                all_elt = function(elt: integer, e: EnvSet) -> boolean {
                    if elt == d.vs.length() {
                        let n_val = new_value_from(Tuple { vs: slices::clone(parts) }, v)
                        return cont(n_val, e)
                    }
                    return d.vs[elt].all1(e, function(v: &Value, e: EnvSet) -> boolean {
                        parts[elt] = v
                        return all_elt(elt + 1, e)
                    })
                }
                return all_elt(0, e)
            }
            Var as d => {
                for e_part in e.partition_by(d.id) {
                    let env = e_part.env.bind(d.id, e_part.value)
                    if not e_part.value.all1(env, cont) {
                        return false
                    }
                }
                return true
            }
        }
    }
}
