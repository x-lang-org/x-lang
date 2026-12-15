// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// DO NOT EDIT (use 'go test -v -update-expected' instead.)
// See cmd/compile/internal/inline/inlheur/testdata/props/README.txt
// for more information on the format of this file.
// <endfilepreamble>

module params

// acrosscall.go T_feeds_indirect_call_via_call_toplevel 19 0 1
// ParamFlags
//   0 ParamFeedsIndirectCall
// <endpropsdump>
// {"Flags":0,"ParamFlags":[8],"ResultFlags":null}
// callsite: acrosscall.go:20:12|0 flagstr "" flagval 0 score 20 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_indirect_call_via_call_toplevel(mutable f: (integer) -> unit) {
    callsparam(f)
}

// acrosscall.go T_feeds_indirect_call_via_call_conditional 31 0 1
// ParamFlags
//   0 ParamMayFeedIndirectCall
// <endpropsdump>
// {"Flags":0,"ParamFlags":[16],"ResultFlags":null}
// callsite: acrosscall.go:33:13|0 flagstr "" flagval 0 score 20 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_indirect_call_via_call_conditional(mutable f: (integer) -> unit) {
    if g != 101 {
        callsparam(f)
    }
}

// acrosscall.go T_feeds_conditional_indirect_call_via_call_toplevel 45 0 1
// ParamFlags
//   0 ParamMayFeedIndirectCall
// <endpropsdump>
// {"Flags":0,"ParamFlags":[16],"ResultFlags":null}
// callsite: acrosscall.go:46:23|0 flagstr "" flagval 0 score 24 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_conditional_indirect_call_via_call_toplevel(mutable f: (integer) -> unit) {
    callsparamconditional(f)
}

// acrosscall.go T_feeds_if_via_call 57 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":null}
// callsite: acrosscall.go:58:9|0 flagstr "" flagval 0 score 8 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_via_call(mutable x: integer) {
    feedsif(x)
}

// acrosscall.go T_feeds_if_via_call_conditional 69 0 1
// ParamFlags
//   0 ParamMayFeedIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[64],"ResultFlags":null}
// callsite: acrosscall.go:71:10|0 flagstr "" flagval 0 score 8 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_via_call_conditional(mutable x: integer) {
    if g != 101 {
        feedsif(x)
    }
}

// acrosscall.go T_feeds_conditional_if_via_call 83 0 1
// ParamFlags
//   0 ParamMayFeedIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[64],"ResultFlags":null}
// callsite: acrosscall.go:84:20|0 flagstr "" flagval 0 score 12 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_conditional_if_via_call(mutable x: integer) {
    feedsifconditional(x)
}

// acrosscall.go T_multifeeds1 97 0 1
// ParamFlags
//   0 ParamFeedsIndirectCall|ParamMayFeedIndirectCall
//   1 ParamNoInfo
// <endpropsdump>
// {"Flags":0,"ParamFlags":[24,0],"ResultFlags":null}
// callsite: acrosscall.go:98:12|0 flagstr "" flagval 0 score 20 mask 0 maskstr ""
// callsite: acrosscall.go:99:23|1 flagstr "" flagval 0 score 24 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_multifeeds1(mutable f1: (integer) -> unit, mutable f2: (integer) -> unit) {
    callsparam(f1)
    callsparamconditional(f1)
}

// acrosscall.go T_acrosscall_returnsconstant 110 0 1
// ResultFlags
//   0 ResultAlwaysSameConstant
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":[8]}
// callsite: acrosscall.go:111:24|0 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_acrosscall_returnsconstant() -> integer {
    return returnsconstant()
}

// acrosscall.go T_acrosscall_returnsmem 122 0 1
// ResultFlags
//   0 ResultIsAllocatedMem
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":[2]}
// callsite: acrosscall.go:123:19|0 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_acrosscall_returnsmem() -> &integer {
    return returnsmem()
}

// acrosscall.go T_acrosscall_returnscci 134 0 1
// ResultFlags
//   0 ResultIsConcreteTypeConvertedToInterface
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":[4]}
// callsite: acrosscall.go:135:19|0 flagstr "" flagval 0 score 7 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_acrosscall_returnscci() -> I {
    return returnscci()
}

// acrosscall.go T_acrosscall_multiret 144 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// callsite: acrosscall.go:146:25|0 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_acrosscall_multiret(mutable q: integer) -> integer {
    if q != g {
        return returnsconstant()
    }
    return 0
}

// acrosscall.go T_acrosscall_multiret2 158 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// callsite: acrosscall.go:160:25|0 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// callsite: acrosscall.go:162:25|1 flagstr "" flagval 0 score 2 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
export function t_acrosscall_multiret2(mutable q: integer) -> integer {
    if q == g {
        return returnsconstant()
    } else {
        return returnsconstant()
    }
}

function callsparam(mutable f: (integer) -> unit) {
    f(2)
}

function callsparamconditional(mutable f: (integer) -> unit) {
    if g != 101 {
        f(2)
    }
}

function feedsif(mutable x: integer) -> integer {
    if x != 101 {
        return 42
    }
    return 43
}

function feedsifconditional(mutable x: integer) -> integer {
    if g != 101 {
        if x != 101 {
            return 42
        }
    }
    return 43
}

function returnsconstant() -> integer {
    return 42
}

function returnsmem() -> &integer {
    return new(integer)
}

function returnscci() -> I {
    let mutable q: Q = 0
    return q
}

export interface I {
    function blarg()
}

export type Q = integer

export function (mutable q: Q).foo() {
}

export let mutable g: integer
