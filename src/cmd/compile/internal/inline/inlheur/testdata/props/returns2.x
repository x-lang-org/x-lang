// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// DO NOT EDIT (use 'go test -v -update-expected' instead.)
// See cmd/compile/internal/inline/inlheur/testdata/props/README.txt
// for more information on the format of this file.
// <endfilepreamble>

module returns2

// returns2.go T_return_feeds_iface_call 18 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":null}
// callsite: returns2.go:19:13|0 flagstr "" flagval 0 score 1 mask 16384 maskstr "returnFeedsConcreteToInterfaceCallAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_return_feeds_iface_call() {
    let mutable b = new_bar(10)
    b.plark()
}

// returns2.go T_multi_return_feeds_iface_call 29 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":null}
// callsite: returns2.go:30:20|0 flagstr "" flagval 0 score 3 mask 16384 maskstr "returnFeedsConcreteToInterfaceCallAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_multi_return_feeds_iface_call() {
    let (_, mutable b, _) = new_bar2(10)
    b.plark()
}

// returns2.go T_returned_inlinable_func_feeds_indirect_call 41 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// callsite: returns2.go:42:18|0 flagstr "" flagval 0 score -51 mask 8200 maskstr "passConstToIfAdj|returnFeedsInlinableFuncToIndCallAdj"
// callsite: returns2.go:44:20|1 flagstr "" flagval 0 score -23 mask 8192 maskstr "returnFeedsInlinableFuncToIndCallAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_returned_inlinable_func_feeds_indirect_call(mutable q: integer) {
    let mutable f = returns_func(10)
    f(q)
    let mutable f2 = returns_func2()
    f2(q)
}

// returns2.go T_returned_noninlineable_func_feeds_indirect_call 54 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// callsite: returns2.go:55:30|0 flagstr "" flagval 0 score -23 mask 4096 maskstr "returnFeedsFuncToIndCallAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_returned_noninlineable_func_feeds_indirect_call(mutable q: integer) {
    let mutable f = returns_non_inlinable_func()
    f(q)
}

// returns2.go T_multi_return_feeds_indirect_call 65 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// callsite: returns2.go:66:29|0 flagstr "" flagval 0 score -21 mask 8192 maskstr "returnFeedsInlinableFuncToIndCallAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_multi_return_feeds_indirect_call(mutable q: integer) {
    let (_, mutable f, _) = multi_returns_func()
    f(q)
}

// returns2.go T_return_feeds_ifswitch 76 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// callsite: returns2.go:77:14|0 flagstr "" flagval 0 score 10 mask 2048 maskstr "returnFeedsConstToIfAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_return_feeds_ifswitch(mutable q: integer) -> integer {
    let mutable x = meaning(q)
    if x < 42 {
        when x is {
            42 => {
                return 1
            }
        }
    }
    return 0
}

// returns2.go T_multi_return_feeds_ifswitch 93 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// callsite: returns2.go:94:21|0 flagstr "" flagval 0 score 9 mask 2048 maskstr "returnFeedsConstToIfAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_multi_return_feeds_ifswitch(mutable q: integer) -> integer {
    let (mutable x, mutable y, mutable z) = meanings(q)
    if x < y {
        when x is {
            42 => {
                return z
            }
        }
    }
    return 0
}

// returns2.go T_two_calls_feed_ifswitch 111 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// callsite: returns2.go:115:14|0 flagstr "" flagval 0 score 25 mask 0 maskstr ""
// callsite: returns2.go:116:14|1 flagstr "" flagval 0 score 25 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_two_calls_feed_ifswitch(mutable q: integer) -> integer {
    let mutable x = meaning(q)
    let mutable y = meaning(-q)
    if x < y {
        when x + y is {
            42 => {
                return 1
            }
        }
    }
    return 0
}

// returns2.go T_chained_indirect_call 132 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":null}
// callsite: returns2.go:135:18|0 flagstr "" flagval 0 score -31 mask 8192 maskstr "returnFeedsInlinableFuncToIndCallAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_chained_indirect_call(mutable x: integer, mutable y: integer) {
    g += returns_func(x - y)(x + y)
}

// returns2.go T_chained_conc_iface_call 144 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":null}
// callsite: returns2.go:148:8|0 flagstr "" flagval 0 score 1 mask 16384 maskstr "returnFeedsConcreteToInterfaceCallAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_chained_conc_iface_call(mutable x: integer, mutable y: integer) {
    new_bar(10).plark().plark()
}

function returns_func(mutable x: integer) -> (integer) -> integer {
    if x < 0 {
        g += 1
    }
    return adder
}

function returns_func2() -> (integer) -> integer {
    return function(mutable x: integer) -> integer {
        return adder(x)
    }
}

function returns_non_inlinable_func() -> (integer) -> integer {
    return adder_no_inline
}

function multi_returns_func() -> (integer, (integer) -> integer, integer) {
    return (42, function(mutable x: integer) -> integer {
        g += 1
        return 1
    }, -42)
}

function adder(mutable x: integer) -> integer {
    g += 1
    return g
}

function adder_no_inline(mutable x: integer) -> integer {
    defer function() {
        g += x
    }()
    g += 1
    return g
}

function meaning(mutable q: integer) -> integer {
    let mutable r = 0
    {
        let mutable i = 0
        while i < 42 {
            r += q
            i += 1
        }
    }
    g += r
    return 42
}

function meanings(mutable q: integer) -> (integer, integer, integer) {
    let mutable r = 0
    {
        let mutable i = 0
        while i < 42 {
            r += q
            i += 1
        }
    }
    return (42, 43, r)
}

export struct Bar {
    x: integer,
    y: string,
}

export function (mutable b: &Bar).plark() -> Itf {
    return b
}

export interface Itf {
    function plark() -> Itf
}

function new_bar(mutable x: integer) -> Itf {
    let mutable s = 0
    {
        let mutable i = 0
        while i < x {
            s += i
            i += 1
        }
    }
    return &Bar { x: s }
}

function new_bar2(mutable x: integer) -> (integer, Itf, boolean) {
    let mutable s = 0
    {
        let mutable i = 0
        while i < x {
            s += i
            i += 1
        }
    }
    return (0, &Bar { x: s }, false)
}

export let mutable g: integer
