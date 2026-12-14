// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/env.go
module unify

import fmt
import iter
import reflect
import strings
import sync.atomic

// An envSet is an immutable set of environments, where each environment is a
// mapping from `Ident`s to `Value`s.
// To keep this compact, we use an algebraic representation similar to
// relational algebra. The atoms are zero, unit, or a singular binding:
// - A singular binding {x: v} is an environment set consisting of a single
// environment that binds a single ident x to a single value v.
// - Zero (0) is the empty set.
// - Unit (1) is an environment set consisting of a single, empty environment
// (no bindings).
// From these, we build up more complex sets of environments using sums and
// cross products:
// - A sum, E + F, is simply the union of the two environment sets: E ∪ F
// - A cross product, E ⨯ F, is the Cartesian product of the two environment
// sets, followed by joining each pair of environments: {e ⊕ f | (e, f) ∊ E ⨯ F}
// The join of two environments, e ⊕ f, is an environment that contains all of
// the bindings in either e or f. To detect bugs, it is an error if an
// identifier is bound in both e and f (however, see below for what we could do
// differently).
// Environment sets form a commutative semiring and thus obey the usual
// commutative semiring rules:
// e + 0 = e
// e ⨯ 0 = 0
// e ⨯ 1 = e
// e + f = f + e
// e ⨯ f = f ⨯ e
// Furthermore, environments sets are additively and multiplicatively idempotent
// because + and ⨯ are themselves defined in terms of sets:
// e + e = e
// e ⨯ e = e
// # Examples
// To represent {{x: 1, y: 1}, {x: 2, y: 2}}, we build the two environments and
// sum them:
// ({x: 1} ⨯ {y: 1}) + ({x: 2} ⨯ {y: 2})
// If we add a third variable z that can be 1 or 2, independent of x and y, we
// get four logical environments:
// {x: 1, y: 1, z: 1}
// {x: 2, y: 2, z: 1}
// {x: 1, y: 1, z: 2}
// {x: 2, y: 2, z: 2}
// This could be represented as a sum of all four environments, but because z is
// independent, we can use a more compact representation:
// (({x: 1} ⨯ {y: 1}) + ({x: 2} ⨯ {y: 2})) ⨯ ({z: 1} + {z: 2})
// # Generalized cross product
// While cross-product is currently restricted to disjoint environments, we
// could generalize the definition of joining two environments to:
// {xₖ: vₖ} ⊕ {xₖ: wₖ} = {xₖ: vₖ ∩ wₖ} (where unbound idents are bound to the `Top` value, ⟙)
// where v ∩ w is the unification of v and w. This itself could be coarsened to
// v ∩ w = v if w = ⟙
// = w if v = ⟙
// = v if v = w
// = 0 otherwise
// We could use this rule to implement substitution. For example, E ⨯ {x: 1}
// narrows environment set E to only environments in which x is bound to 1. But
// we currently don't do this.
struct EnvSet {
    root: &EnvExpr,
}

struct EnvExpr {
    kind: EnvExprKind,
    mask: [uint64; 2],
    id: &Ident,
    val: &Value,
    operands: [&EnvExpr],
}

type EnvExprKind = byte

const ENV_ZERO: EnvExprKind = 0

const ENV_UNIT: EnvExprKind = 1

const ENV_PRODUCT: EnvExprKind = 2

const ENV_SUM: EnvExprKind = 3

const ENV_BINDING: EnvExprKind = 4

// top_env is the unit value (multiplicative identity) of a `EnvSet`.
let top_env = EnvSet { root: env_expr_unit }

// bottom_env is the zero value (additive identity) of a `EnvSet`.
let bottom_env = EnvSet { root: env_expr_zero }

let env_expr_zero = &EnvExpr { kind: ENV_ZERO }

let env_expr_unit = &EnvExpr { kind: ENV_UNIT }

// EnvSet.bind binds id to each of vals in e.
// Its panics if id is already bound in e.
// Environments are typically initially constructed by starting with `top_env`
// and calling bind one or more times.
function (mutable e: EnvSet).bind(id: &Ident, vals: [&Value]...) -> EnvSet {
    if e.is_empty() {
        return bottom_env
    }
    for _ in e.root.bindings(id) {
        panic("id " + id.name + " already present in environment")
    }
    let mutable bindings = ([&EnvExpr])::with_capacity(1)
    for val in vals {
        bindings = bindings.appending(&EnvExpr { kind: ENV_BINDING, mask: id.mask, id: id, val: val })
    }
    return EnvSet { root: new_env_expr_product(e.root, new_env_expr_sum(bindings...)) }
}

function (e: EnvSet).is_empty() -> boolean {
    return e.root.kind == ENV_ZERO
}

// EnvExpr.bindings yields all `ENV_BINDING` nodes in e with the given id. If id is nil,
// it yields all binding nodes.
function (e: &EnvExpr).bindings(id: &Ident) -> iter::Seq<&EnvExpr> {
    return function(yield: (&EnvExpr) -> boolean) {
        let mutable rec: (&EnvExpr) -> boolean = nil
        rec = function(e: &EnvExpr) -> boolean {
            if id != nil and e.mask[0] & id.mask[0] == 0 and e.mask[1] & id.mask[1] == 0 {
                return true
            }
            if e.kind == ENV_BINDING and (id == nil or e.id == id) {
                if not yield(e) {
                    return false
                }
            }
            for o in e.operands {
                if not rec(o) {
                    return false
                }
            }
            return true
        }
        rec(e)
    }
}

// new_env_expr_product constructs a product node from exprs, performing
// simplifications. It does NOT check that bindings are disjoint.
function new_env_expr_product(exprs: [&EnvExpr]...) -> &EnvExpr {
    let mutable factors = ([&EnvExpr])::with_capacity(2)
    for expr in exprs {
        when expr.kind is {
            ENV_ZERO => {
                return env_expr_zero
            }
            ENV_UNIT => {
            }
            ENV_PRODUCT => {
                factors = factors.extend(expr.operands)
            }
            _ => {
                factors = factors.appending(expr)
            }
        }
    }
    if factors.length() == 0 {
        return env_expr_unit
    } else if factors.length() == 1 {
        return factors[0]
    }
    let mutable mask: [uint64; 2] = ([uint64; 2])::zero()
    for f in factors {
        mask[0] |= f.mask[0]
        mask[1] |= f.mask[1]
    }
    return &EnvExpr { kind: ENV_PRODUCT, mask: mask, operands: factors }
}

// new_env_expr_sum constructs a sum node from exprs, performing simplifications.
function new_env_expr_sum(exprs: [&EnvExpr]...) -> &EnvExpr {
    let mutable have = SmallSet<&EnvExpr> {}
    let mutable terms = ([&EnvExpr])::with_capacity(2)
    for expr in exprs {
        when expr.kind is {
            ENV_ZERO => {
            }
            ENV_SUM => {
                for expr1 in expr.operands {
                    if have.add(expr1) {
                        terms = terms.appending(expr1)
                    }
                }
            }
            _ => {
                if have.add(expr) {
                    terms = terms.appending(expr)
                }
            }
        }
    }
    if terms.length() == 0 {
        return env_expr_zero
    } else if terms.length() == 1 {
        return terms[0]
    }
    let mutable mask: [uint64; 2] = ([uint64; 2])::zero()
    for t in terms {
        mask[0] |= t.mask[0]
        mask[1] |= t.mask[1]
    }
    return &EnvExpr { kind: ENV_SUM, mask: mask, operands: terms }
}

function cross_envs(mutable env1: EnvSet, mutable env2: EnvSet) -> EnvSet {
    let mutable ids1 = SmallSet<&Ident> {}
    for e in env1.root.bindings(nil) {
        ids1.add(e.id)
    }
    for e in env2.root.bindings(nil) {
        if ids1.has(e.id) {
            panic(fmt::sprintf("%s bound on both sides of cross-product", e.id.name))
        }
    }
    return EnvSet { root: new_env_expr_product(env1.root, env2.root) }
}

function union_envs(envs: [EnvSet]...) -> EnvSet {
    let mutable exprs = ([&EnvExpr])::with_length(envs.length())
    for i in 0..<envs.length() {
        exprs[i] = envs[i].root
    }
    return EnvSet { root: new_env_expr_sum(exprs...) }
}

// EnvPartition is a subset of an env where id is bound to value in all
// deterministic environments.
struct EnvPartition {
    id: &Ident,
    value: &Value,
    env: EnvSet,
}

// EnvSet.partition_by splits e by distinct bindings of id and removes id from each
// partition.
// If there are environments in e where id is not bound, they will not be
// reflected in any partition.
// It panics if e is bottom, since attempting to partition an empty environment
// set almost certainly indicates a bug.
function (mutable e: EnvSet).partition_by(id: &Ident) -> [EnvPartition] {
    if e.is_empty() {
        panic("cannot partition empty environment set")
    }
    let mutable seen = SmallSet<&Value> {}
    let mutable parts: [EnvPartition] = nil
    for n in e.root.bindings(id) {
        if not seen.add(n.val) {
            continue
        }
        parts = parts.appending(EnvPartition { id: id, value: n.val, env: EnvSet { root: e.root.substitute(id, n.val) } })
    }
    return parts
}

// EnvExpr.substitute replaces bindings of id to val with 1 and bindings of id to any
// other value with 0 and simplifies the result.
function (e: &EnvExpr).substitute(id: &Ident, val: &Value) -> &EnvExpr {
    if e.mask[0] & id.mask[0] == 0 and e.mask[1] & id.mask[1] == 0 {
        return e
    }
    when e.kind is {
        ENV_ZERO | ENV_UNIT => {
            return e
        }
        ENV_BINDING => {
            if e.id != id {
                return e
            } else if e.val != val {
                return env_expr_zero
            } else {
                return env_expr_unit
            }
        }
        ENV_PRODUCT | ENV_SUM => {
            let mutable n_operands: [&EnvExpr] = nil
            for (i, op) in e.operands {
                let n_op = op.substitute(id, val)
                if n_operands == nil and op != n_op {
                    n_operands = ([&EnvExpr])::with_capacity(e.operands.length())
                    n_operands = n_operands.extend(e.operands[..<i])
                }
                if n_operands != nil {
                    n_operands = n_operands.appending(n_op)
                }
            }
            if n_operands == nil {
                return e
            }
            if e.kind == ENV_PRODUCT {
                return new_env_expr_product(n_operands...)
            } else {
                return new_env_expr_sum(n_operands...)
            }
        }
        _ => {
            panic("bad kind")
        }
    }
}

// A smallSet is a set optimized for stack allocation when small.
struct SmallSet<T: Comparable> {
    array: [T; 32],
    n: integer,
    m: {T: struct {}},
}

// SmallSet.has returns whether val is in set.
export function (s: &SmallSet<T>).has(val: T) -> boolean {
    let arr = s.array[..<s.n]
    for i in 0..<arr.length() {
        if arr[i] == val {
            return true
        }
    }
    let (_, ok) = s.m[val]
    return ok
}

// SmallSet.add adds val to the set and returns true if it was added (not already
// present).
export function (mutable s: &SmallSet<T>).add(val: T) -> boolean {
    if s.has(val) {
        return false
    }
    if s.n < s.array.length() {
        s.array[s.n] = val
        s.n += 1
    } else {
        if s.m == nil {
            s.m = ({T: struct {}})::new()
        }
        s.m[val] = struct {}
    }
    return true
}

struct Ident {
    _pad0: [() -> unit; 0],
    mask: [uint64; 2],
    name: string,
}

let mutable ident_counter = atomic::Uint64 {}

function new_ident(name: string) -> &Ident {
    let c = ident_counter.add(1)
    let mutable mask: [uint64; 2] = ([uint64; 2])::zero()
    let bit = c % 128
    mask[bit / 64] = 1 << (bit % 64)
    return &Ident { mask: mask, name: name }
}

export struct Var {
    id: &Ident,
}

export function (d: Var).exact() -> boolean {
    panic("Exact called on non-concrete Value")
}

export function (d: Var).why_not_exact() -> string {
    return "WhyNotExact called on non-concrete Value"
}

function (d: Var).decode(rv: reflect::Value) -> Error {
    return &InexactError { value_type: "var", go_type: rv.type().string() }
}

function (d: Var).unify(mutable w: &Value, e: EnvSet, swap: boolean, mutable uf: &Unifier) -> (Domain, EnvSet, Error) {
    {
        let (vd, ok) = try_as<Var>(w.domain)
        if ok and d.id == vd.id {
            return (vd, e, nil)
        }
    }
    let mutable n_envs: [EnvSet] = nil
    let env_parts = e.partition_by(d.id)
    for (i, env_part) in env_parts {
        let exit = uf.tracer.enter_var(d.id, i)
        let (res, e2, err) = w.unify(env_part.value, env_part.env, swap, uf)
        exit.exit()
        if err != nil {
            return (nil, EnvSet {}, err)
        }
        if res.domain == nil {
            continue
        }
        let n_env = e2.bind(d.id, res)
        n_envs = n_envs.appending(n_env)
    }
    if n_envs.length() == 0 {
        return (nil, bottom_env, nil)
    }
    return (d, union_envs(n_envs...), nil)
}

// An identPrinter maps `Ident`s to unique string names.
struct IdentPrinter {
    ids: {&Ident: string},
    id_gen: {string: integer},
}

function (mutable p: &IdentPrinter).unique(id: &Ident) -> string {
    if p.ids == nil {
        p.ids = ({&Ident: string})::new()
        p.id_gen = ({string: integer})::new()
    }
    let (mutable name, ok) = p.ids[id]
    if not ok {
        let gen = p.id_gen[id.name]
        p.id_gen[id.name] += 1
        if gen == 0 {
            name = id.name
        } else {
            name = fmt::sprintf("%s#%d", id.name, gen)
        }
        p.ids[id] = name
    }
    return name
}

function (mutable p: &IdentPrinter).slice(ids: [&Ident]) -> string {
    let mutable strs: [string] = nil
    for id in ids {
        strs = strs.appending(p.unique(id))
    }
    return fmt::sprintf("[%s]", strings::join(strs, ", "))
}
