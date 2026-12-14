// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package unify implements unification of structured values.
//
// A [Value] represents a possibly infinite set of concrete values, where a
// value is either a string ([String]), a tuple of values ([Tuple]), or a
// string-keyed map of values called a "def" ([Def]). These sets can be further
// constrained by variables ([Var]). A [Value] combined with bindings of
// variables is a [Closure].
//
// [Unify] finds a [Closure] that satisfies two or more other [Closure]s. This
// can be thought of as intersecting the sets represented by these Closures'
// values, or as the greatest lower bound/infimum of these Closures. If no such
// Closure exists, the result of unification is "bottom", or the empty set.
//
// # Examples
//
// The regular expression "a*" is the infinite set of strings of zero or more
// "a"s. "a*" can be unified with "a" or "aa" or "aaa", and the result is just
// "a", "aa", or "aaa", respectively. However, unifying "a*" with "b" fails
// because there are no values that satisfy both.
//
// Sums express sets directly. For example, !sum [a, b] is the set consisting of
// "a" and "b". Unifying this with !sum [b, c] results in just "b". This also
// makes it easy to demonstrate that unification isn't necessarily a single
// concrete value. For example, unifying !sum [a, b, c] with !sum [b, c, d]
// results in two concrete values: "b" and "c".
//
// The special value _ or "top" represents all possible values. Unifying _ with
// any value x results in x.
//
// Unifying composite values—tuples and defs—unifies their elements.
//
// The value [a*, aa] is an infinite set of tuples. If we unify that with the
// value [aaa, a*], the only possible value that satisfies both is [aaa, aa].
// Likewise, this is the intersection of the sets described by these two values.
//
// Defs are similar to tuples, but they are indexed by strings and don't have a
// fixed length. For example, {x: a, y: b} is a def with two fields. Any field
// not mentioned in a def is implicitly top. Thus, unifying this with {y: b, z:
// c} results in {x: a, y: b, z: c}.
//
// Variables constrain values. For example, the value [$x, $x] represents all
// tuples whose first and second values are the same, but doesn't otherwise
// constrain that value. Thus, this set includes [a, a] as well as [[b, c, d],
// [b, c, d]], but it doesn't include [a, b].
//
// Sums are internally implemented as fresh variables that are simultaneously
// bound to all values of the sum. That is !sum [a, b] is actually $var (where
// var is some fresh name), closed under the environment $var=a | $var=b.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/unify.go
module unify

import errors
import fmt
import slices
import io

// unify computes a Closure that satisfies each input Closure. If no such
// Closure exists, it returns bottom.
export function unify(closures: [Closure]...) -> (Closure, Error) {
    if closures.length() == 0 {
        return (Closure { val: top_value, env: top_env }, nil)
    }
    let mutable trace: &Tracer = nil
    if debug.unify_log != nil or debug.html != nil {
        trace = &Tracer { logw: debug.unify_log, save_tree: debug.html != nil }
    }
    let mutable unified = closures[0]
    for c in closures[1..] {
        let mutable err: Error = nil
        let mutable uf = new_unifier()
        uf.tracer = trace
        let e = cross_envs(unified.env, c.env)
        (unified.val, unified.env, err) = unified.val.unify(c.val, e, false, uf)
        if debug.html != nil {
            uf.tracer.write_html(debug.html)
        }
        if err != nil {
            return (Closure {}, err)
        }
    }
    return (unified, nil)
}

struct Unifier {
    tracer: &Tracer,
}

function (self_recv: Unifier).enter(pat: string, vals: any...) -> TracerExit {
    return self_recv.tracer.enter(pat, vals...)
}

function (self_recv: Unifier).enter_var(id: &Ident, branch: integer) -> TracerExit {
    return self_recv.tracer.enter_var(id, branch)
}

function (self_recv: Unifier).logf(pat: string, vals: any...) {
    self_recv.tracer.logf(pat, vals...)
}

function (self_recv: Unifier).trace_done(res: &Value, e: EnvSet, err: Error) {
    self_recv.tracer.trace_done(res, e, err)
}

function (self_recv: Unifier).trace_unify(v: &Value, w: &Value, e: EnvSet) {
    self_recv.tracer.trace_unify(v, w, e)
}

function (self_recv: Unifier).write_html(w: io::Writer) {
    self_recv.tracer.write_html(w)
}

function new_unifier() -> &Unifier {
    return &Unifier {}
}

// err_domains is a sentinel error used between unify and unify1 to indicate that
// unify1 could not unify the domains of the two values.
let err_domains = errors::new("cannot unify domains")

function (mutable v: &Value).unify(mutable w: &Value, e: EnvSet, swap: boolean, mutable uf: &Unifier) -> (&Value, EnvSet, Error) {
    if swap {
        (v, w) = (w, v)
    }
    uf.tracer.trace_unify(v, w, e)
    let (mutable d, mutable e2, mutable err) = v.unify1(w, e, false, uf)
    if err == err_domains {
        (d, e2, err) = w.unify1(v, e, true, uf)
        if err == err_domains {
            err = fmt::errorf("cannot unify %T (%s) and %T (%s): kind mismatch", v.domain, v.pos_string(), w.domain, w.pos_string())
        }
    }
    if err != nil {
        uf.tracer.trace_done(nil, EnvSet {}, err)
        return (nil, EnvSet {}, err)
    }
    let res = unified(d, v, w)
    uf.tracer.trace_done(res, e2, nil)
    if d == nil {
        if not e2.is_empty() {
            panic("bottom Value has non-bottom environment")
        }
    }
    return (res, e2, nil)
}

function (v: &Value).unify1(w: &Value, mutable e: EnvSet, swap: boolean, uf: &Unifier) -> (Domain, EnvSet, Error) {
    let vd = v.domain
    let wd = w.domain
    if vd == nil or wd == nil {
        return (nil, bottom_env, nil)
    }
    {
        let (_, ok) = try_as<Top>(vd)
        if ok {
            return (wd, e, nil)
        }
    }
    {
        let (vd, ok) = try_as<Var>(vd)
        if ok {
            return vd.unify(w, e, swap, uf)
        }
    }
    {
        let (vd, ok) = try_as<Def>(vd)
        if ok {
            {
                let (wd, ok) = try_as<Def>(wd)
                if ok {
                    return vd.unify(wd, e, swap, uf)
                }
            }
        }
    }
    {
        let (vd, ok) = try_as<Tuple>(vd)
        if ok {
            {
                let (wd, ok) = try_as<Tuple>(wd)
                if ok {
                    return vd.unify(wd, e, swap, uf)
                }
            }
        }
    }
    {
        let (vd, ok) = try_as<StringValue>(vd)
        if ok {
            {
                let (wd, ok) = try_as<StringValue>(wd)
                if ok {
                    let res = vd.unify(wd)
                    if res == nil {
                        e = bottom_env
                    }
                    return (res, e, nil)
                }
            }
        }
    }
    return (nil, EnvSet {}, err_domains)
}

function (d: Def).unify(o: Def, mutable e: EnvSet, swap: boolean, mutable uf: &Unifier) -> (Domain, EnvSet, Error) {
    let mutable out = Def { fields: ({string: &Value})::new() }
    for (key, dv) in d.all() {
        let (ov, ok) = o.fields[key]
        if not ok {
            out.fields[key] = dv
            continue
        }
        let exit = uf.tracer.enter("%s", key)
        let (res, e2, err) = dv.unify(ov, e, swap, uf)
        exit.exit()
        if err != nil {
            return (nil, EnvSet {}, err)
        } else if res.domain == nil {
            return (nil, bottom_env, nil)
        }
        out.fields[key] = res
        e = e2
    }
    for (key, dv) in o.all() {
        {
            let (_, ok) = d.fields[key]
            if not ok {
                out.fields[key] = dv
            }
        }
    }
    return (out, e, nil)
}

function (v: Tuple).unify(w: Tuple, mutable e: EnvSet, swap: boolean, mutable uf: &Unifier) -> (Domain, EnvSet, Error) {
    if v.repeat != nil and w.repeat != nil {
        return (Tuple { repeat: concat(v.repeat, w.repeat) }, e, nil)
    }
    let mutable tuples = ([Tuple])::with_capacity(2)
    if v.repeat == nil {
        tuples = tuples.appending(v)
    } else {
        let (v2, e2) = v.do_repeat(e, w.vs.length())
        tuples = tuples.extend(v2)
        e = e2
    }
    if w.repeat == nil {
        tuples = tuples.appending(w)
    } else {
        let (w2, e2) = w.do_repeat(e, v.vs.length())
        tuples = tuples.extend(w2)
        e = e2
    }
    let mutable out = tuples[0]
    for t in tuples[1..] {
        if out.vs.length() != t.vs.length() {
            uf.tracer.logf("tuple length mismatch")
            return (nil, bottom_env, nil)
        }
        let mutable zs = ([&Value])::with_length(out.vs.length())
        for (i, v1) in out.vs {
            let exit = uf.tracer.enter("%d", i)
            let (z, e2, err) = v1.unify(t.vs[i], e, swap, uf)
            exit.exit()
            if err != nil {
                return (nil, EnvSet {}, err)
            } else if z.domain == nil {
                return (nil, bottom_env, nil)
            }
            zs[i] = z
            e = e2
        }
        out = Tuple { vs: zs }
    }
    return (out, e, nil)
}

// Tuple.do_repeat creates a fixed-length tuple from a repeated tuple. The caller is
// expected to unify the returned tuples.
function (v: Tuple).do_repeat(mutable e: EnvSet, n: integer) -> ([Tuple], EnvSet) {
    let mutable res = ([Tuple])::with_length(v.repeat.length())
    for (i, gen) in v.repeat {
        res[i].vs = ([&Value])::with_length(n)
        for j in 0..<n {
            (res[i].vs[j], e) = gen(e)
        }
    }
    return (res, e)
}

// StringValue.unify intersects the domains of two `StringValue`s. If it can prove that this
// domain is empty, it returns nil (bottom).
// TODO: Consider splitting literals and regexps into two domains.
function (mutable v: StringValue).unify(mutable w: StringValue) -> Domain {
    if v.kind > w.kind {
        (v, w) = (w, v)
    }
    when v.kind is {
        STRING_REGEX => {
            when w.kind is {
                STRING_REGEX => {
                    return StringValue { kind: STRING_REGEX, re: slices::concat(v.re, w.re) }
                }
                STRING_EXACT => {
                    for re in v.re {
                        if not re.match_string(w.exact_field) {
                            return nil
                        }
                    }
                    return w
                }
            }
        }
        STRING_EXACT => {
            if v.exact_field != w.exact_field {
                return nil
            }
            return v
        }
    }
    panic("bad string kind")
}

function concat<T>(s1: [T], s2: [T]) -> [T] {
    if s1.length() == 0 {
        return s2
    }
    return s1[..<s1.length()].clip().extend(s2)
}
