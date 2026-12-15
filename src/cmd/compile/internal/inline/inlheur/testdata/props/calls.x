// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// DO NOT EDIT (use 'go test -v -update-expected' instead.)
// See cmd/compile/internal/inline/inlheur/testdata/props/README.txt
// for more information on the format of this file.
// <endfilepreamble>

module calls

import os

// calls.go T_call_in_panic_arg 19 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// callsite: calls.go:21:15|0 flagstr "CallSiteOnPanicPath" flagval 2 score 42 mask 1 maskstr "panicPathAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_call_in_panic_arg(mutable x: integer) {
    if x < g {
        panic(callee(x))
    }
}

// calls.go T_calls_in_loops 32 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":null}
// callsite: calls.go:34:9|0 flagstr "CallSiteInLoop" flagval 1 score -3 mask 4 maskstr "inLoopAdj"
// callsite: calls.go:37:9|1 flagstr "CallSiteInLoop" flagval 1 score -3 mask 4 maskstr "inLoopAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_calls_in_loops(mutable x: integer, mutable q: [string]) {
    {
        let mutable i = 0
        while i < x {
            callee(i)
            i += 1
        }
    }
    for s in q {
        callee(s.length())
    }
}

// calls.go T_calls_in_pseudo_loop 48 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":null}
// callsite: calls.go:50:9|0 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// callsite: calls.go:54:9|1 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_calls_in_pseudo_loop(mutable x: integer, mutable q: [string]) {
    {
        let mutable i = 0
        while i < x {
            callee(i)
            return
            i += 1
        }
    }
    for s in q {
        callee(s.length())
        break
    }
}

// calls.go T_calls_on_panic_paths 67 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":null}
// callsite: calls.go:69:9|0 flagstr "CallSiteOnPanicPath" flagval 2 score 42 mask 1 maskstr "panicPathAdj"
// callsite: calls.go:73:9|1 flagstr "CallSiteOnPanicPath" flagval 2 score 42 mask 1 maskstr "panicPathAdj"
// callsite: calls.go:77:12|2 flagstr "CallSiteOnPanicPath" flagval 2 score 102 mask 1 maskstr "panicPathAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_calls_on_panic_paths(mutable x: integer, mutable q: [string]) {
    if (x + g) == 101 {
        callee(x)
        panic("ouch")
    }
    if x < (g - 101) {
        callee(x)
        if q.length() == 0 {
            g += 1
        }
        callsexit(x)
    }
}

// calls.go T_calls_not_on_panic_paths 93 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch|ParamMayFeedIfOrSwitch
//   1 ParamNoInfo
// <endpropsdump>
// {"Flags":0,"ParamFlags":[96,0],"ResultFlags":null}
// callsite: calls.go:103:9|0 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// callsite: calls.go:112:9|1 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// callsite: calls.go:115:9|2 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// callsite: calls.go:119:12|3 flagstr "CallSiteOnPanicPath" flagval 2 score 102 mask 1 maskstr "panicPathAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_calls_not_on_panic_paths(mutable x: integer, mutable q: [string]) {
    if x != g {
        panic("ouch")
        callee(x)
    }
    if x != g {
        callee(x)
        if x < 100 {
            panic("ouch")
        }
    }
    if (x + g) == 101 {
        if x < 100 {
            panic("ouch")
        }
        callee(x)
    }
    if x < -101 {
        callee(x)
        if q.length() == 0 {
            return
        }
        callsexit(x)
    }
}

// calls.go init.0 129 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":null}
// callsite: calls.go:130:16|0 flagstr "CallSiteInInitFunc" flagval 4 score 22 mask 2 maskstr "initFuncAdj"
// <endcallsites>
// <endfuncpreamble>
function init() {
    println(callee(5))
}

// calls.go T_pass_inlinable_func_to_param_feeding_indirect_call 140 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// callsite: calls.go:141:19|0 flagstr "" flagval 0 score -24 mask 512 maskstr "passInlinableFuncToIndCallAdj"
// callsite: calls.go:141:19|calls.go:231:10|0 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_pass_inlinable_func_to_param_feeding_indirect_call(mutable x: integer) -> integer {
    return calls_param(x, callee)
}

// calls.go T_pass_noninlinable_func_to_param_feeding_indirect_call 150 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// callsite: calls.go:153:19|0 flagstr "" flagval 0 score -4 mask 128 maskstr "passFuncToIndCallAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_pass_noninlinable_func_to_param_feeding_indirect_call(mutable x: integer) -> integer {
    return calls_param(x, callee_no_inline)
}

// calls.go T_pass_inlinable_func_to_param_feeding_nested_indirect_call 165 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":[0]}
// callsite: calls.go:166:25|0 flagstr "" flagval 0 score -13 mask 1024 maskstr "passInlinableFuncToNestedIndCallAdj"
// callsite: calls.go:166:25|calls.go:236:11|0 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_pass_inlinable_func_to_param_feeding_nested_indirect_call(mutable x: integer) -> integer {
    return calls_param_nested(x, callee)
}

// calls.go T_pass_noninlinable_func_to_param_feeding_nested_indirect_call 177 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":[0]}
// callsite: calls.go:178:25|0 flagstr "" flagval 0 score 7 mask 256 maskstr "passFuncToNestedIndCallAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_pass_noninlinable_func_to_param_feeding_nested_indirect_call(mutable x: integer) -> integer {
    return calls_param_nested(x, callee_no_inline)
}

// calls.go T_call_scoring_in_noninlinable_func 194 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":[0]}
// callsite: calls.go:208:14|0 flagstr "CallSiteOnPanicPath" flagval 2 score 42 mask 1 maskstr "panicPathAdj"
// callsite: calls.go:209:15|1 flagstr "CallSiteOnPanicPath" flagval 2 score 42 mask 1 maskstr "panicPathAdj"
// callsite: calls.go:211:19|2 flagstr "" flagval 0 score -24 mask 512 maskstr "passInlinableFuncToIndCallAdj"
// <endcallsites>
// <endfuncpreamble>
// calls.go T_call_scoring_in_noninlinable_func.func1 211 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// <endcallsites>
// <endfuncpreamble>
export function t_call_scoring_in_noninlinable_func(mutable x: integer, mutable sl: [integer]) -> integer {
    if x == 101 {
        {
            let mutable i = 0
            while i < 10 {
                {
                    let mutable j = 0
                    while j < i {
                        sl = sl.extend(sl.extend(sl.extend(sl.appending(x))))
                        sl = sl.appending(sl[0]).appending(sl[1]).appending(sl[2])
                        x += callee_no_inline(x)
                        j += 1
                    }
                }
                i += 1
            }
        }
    }
    if x < 100 {
        g += callee(101)
        panic(callee(x))
    }
    return calls_param(x, function(mutable y: integer) -> integer {
        return y + x
    })
}

export let mutable g: integer

function callee(mutable x: integer) -> integer {
    return x
}

function callee_no_inline(mutable x: integer) -> integer {
    defer function() {
        g += 1
    }()
    return x
}

function callsexit(mutable x: integer) {
    println(x)
    os::exit(x)
}

function calls_param(mutable x: integer, mutable f: (integer) -> integer) -> integer {
    return f(x)
}

function calls_param_nested(mutable x: integer, mutable f: (integer) -> integer) -> integer {
    if x < 0 {
        return f(x)
    }
    return 0
}
