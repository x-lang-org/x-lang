// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/script/conds.go
module script

import fmt
import internal.syslist
import os
import runtime
import sync

// default_conds returns a set of broadly useful script conditions.
// Run the 'help' command within a script engine to view a list of the available
// conditions.
export function default_conds() -> {string: Cond} {
    let mutable conds = ({string: Cond})::new()
    conds["GOOS"] = prefix_condition("runtime.GOOS == <suffix>", function(_: &State, suffix: string) -> (boolean, Error) {
        if suffix == runtime::GOOS {
            return (true, nil)
        }
        {
            let (_, ok) = syslist::known_os[suffix]
            if not ok {
                return (false, fmt::errorf("unrecognized GOOS %q", suffix))
            }
        }
        return (false, nil)
    })
    conds["GOARCH"] = prefix_condition("runtime.GOARCH == <suffix>", function(_: &State, suffix: string) -> (boolean, Error) {
        if suffix == runtime::GOARCH {
            return (true, nil)
        }
        {
            let (_, ok) = syslist::known_arch[suffix]
            if not ok {
                return (false, fmt::errorf("unrecognized GOARCH %q", suffix))
            }
        }
        return (false, nil)
    })
    conds["compiler"] = prefix_condition("runtime.Compiler == <suffix>", function(_: &State, suffix: string) -> (boolean, Error) {
        if suffix == runtime::COMPILER {
            return (true, nil)
        }
        when suffix is {
            "gc" | "gccgo" => {
                return (false, nil)
            }
            _ => {
                return (false, fmt::errorf("unrecognized compiler %q", suffix))
            }
        }
    })
    conds["root"] = bool_condition("os.Geteuid() == 0", os::geteuid() == 0)
    return conds
}

// condition returns a Cond with the given summary and evaluation function.
export function condition(summary: string, eval: (&State) -> (boolean, Error)) -> Cond {
    return &FuncCond { eval_field: eval, usage_field: CondUsage { summary: summary } }
}

struct FuncCond {
    eval_field: (&State) -> (boolean, Error),
    usage_field: CondUsage,
}

export function (mutable c: &FuncCond).usage() -> &CondUsage {
    return &c.usage_field
}

export function (c: &FuncCond).eval(s: &State, suffix: string) -> (boolean, Error) {
    if suffix != "" {
        return (false, err_usage)
    }
    return c.eval_field(s)
}

// prefix_condition returns a Cond with the given summary and evaluation function.
export function prefix_condition(summary: string, eval: (&State, string) -> (boolean, Error)) -> Cond {
    return &PrefixCond { eval_field: eval, usage_field: CondUsage { summary: summary, prefix: true } }
}

struct PrefixCond {
    eval_field: (&State, string) -> (boolean, Error),
    usage_field: CondUsage,
}

export function (mutable c: &PrefixCond).usage() -> &CondUsage {
    return &c.usage_field
}

export function (c: &PrefixCond).eval(s: &State, suffix: string) -> (boolean, Error) {
    return c.eval_field(s, suffix)
}

// bool_condition returns a Cond with the given truth value and summary.
// The Cond rejects the use of condition suffixes.
export function bool_condition(summary: string, v: boolean) -> Cond {
    return &BoolCond { v: v, usage_field: CondUsage { summary: summary } }
}

struct BoolCond {
    v: boolean,
    usage_field: CondUsage,
}

export function (mutable b: &BoolCond).usage() -> &CondUsage {
    return &b.usage_field
}

export function (b: &BoolCond).eval(s: &State, suffix: string) -> (boolean, Error) {
    if suffix != "" {
        return (false, err_usage)
    }
    return (b.v, nil)
}

// once_condition returns a Cond that calls eval the first time the condition is
// evaluated. Future calls reuse the same result.
// The eval function is not passed a *State because the condition is cached
// across all execution states and must not vary by state.
export function once_condition(summary: string, eval: () -> (boolean, Error)) -> Cond {
    return &OnceCond { eval_field: sync::once_values(eval), usage_field: CondUsage { summary: summary } }
}

struct OnceCond {
    eval_field: () -> (boolean, Error),
    usage_field: CondUsage,
}

export function (mutable l: &OnceCond).usage() -> &CondUsage {
    return &l.usage_field
}

export function (l: &OnceCond).eval(s: &State, suffix: string) -> (boolean, Error) {
    if suffix != "" {
        return (false, err_usage)
    }
    return l.eval_field()
}

// cached_condition is like Condition but only calls eval the first time the
// condition is evaluated for a given suffix.
// Future calls with the same suffix reuse the earlier result.
// The eval function is not passed a *State because the condition is cached
// across all execution states and must not vary by state.
export function cached_condition(summary: string, eval: (string) -> (boolean, Error)) -> Cond {
    return &CachedCond { eval_field: eval, usage_field: CondUsage { summary: summary, prefix: true } }
}

struct CachedCond {
    m: sync::Map,
    eval_field: (string) -> (boolean, Error),
    usage_field: CondUsage,
}

export function (mutable c: &CachedCond).usage() -> &CondUsage {
    return &c.usage_field
}

export function (mutable c: &CachedCond).eval(_: &State, suffix: string) -> (boolean, Error) {
    loop {
        let mutable ready: Channel<struct {}> = nil
        let (mutable v, mutable loaded) = c.m.load(suffix)
        if not loaded {
            ready = Channel<struct {}>::new()
            (v, loaded) = c.m.load_or_store(suffix, ready as Channel<struct {}>)
            if not loaded {
                let mutable in_panic = true
                defer function() {
                    if in_panic {
                        c.m.delete(suffix)
                    }
                    ready.close()
                }()
                let (b, err) = c.eval_field(suffix)
                in_panic = false
                if err == nil {
                    c.m.store(suffix, b)
                    return (b, nil)
                } else {
                    c.m.store(suffix, err)
                    return (false, err)
                }
            }
        }
        when v is {
            boolean as v => {
                return (v, nil)
            }
            Error as v => {
                return (false, v)
            }
            Channel<struct {}> as v => {
                v.receive()
            }
        }
    }
}
