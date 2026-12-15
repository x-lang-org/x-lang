// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// DO NOT EDIT (use 'go test -v -update-expected' instead.)
// See cmd/compile/internal/inline/inlheur/testdata/props/README.txt
// for more information on the format of this file.
// <endfilepreamble>

module params

import os

// params.go T_feeds_if_simple 20 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_simple(mutable x: integer) {
    if x < 100 {
        os::exit(1)
    }
    println(x)
}

// params.go T_feeds_if_nested 35 0 1
// ParamFlags
//   0 ParamMayFeedIfOrSwitch
//   1 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[64,32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_nested(mutable x: integer, mutable y: integer) {
    if y != 0 {
        if x < 100 {
            os::exit(1)
        }
    }
    println(x)
}

// params.go T_feeds_if_pointer 51 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_pointer(mutable xp: &integer) {
    if xp != nil {
        os::exit(1)
    }
    println(xp)
}

// params.go T.T_feeds_if_simple_method 66 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
//   1 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32,32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function (mutable r: T).t_feeds_if_simple_method(mutable x: integer) {
    if x < 100 {
        os::exit(1)
    }
    if r != 99 {
        os::exit(2)
    }
    println(x)
}

// params.go T_feeds_if_blanks 86 0 1
// ParamFlags
//   0 ParamNoInfo
//   1 ParamFeedsIfOrSwitch
//   2 ParamNoInfo
//   3 ParamNoInfo
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,32,0,0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_blanks(_: string, mutable x: integer, _: boolean, _: boolean) {
    if x < 100 {
        os::exit(1)
    }
    println(x)
}

// params.go T_feeds_if_with_copy 101 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_with_copy(mutable x: integer) {
    let mutable xx = x
    if xx < 100 {
        os::exit(1)
    }
    println(x)
}

// params.go T_feeds_if_with_copy_expr 115 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_with_copy_expr(mutable x: integer) {
    let mutable xx = x < 100
    if xx {
        os::exit(1)
    }
    println(x)
}

// params.go T_feeds_switch 131 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_switch(mutable x: integer) {
    when x is {
        101 => {
            println(101)
        }
        202 => {
            panic("bad")
        }
    }
    println(x)
}

// params.go T_feeds_if_toocomplex 146 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_toocomplex(mutable x: integer, mutable y: integer) {
    if x < y {
        panic("bad")
    }
    println(x + y)
}

// params.go T_feeds_if_redefined 161 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_redefined(mutable x: integer) {
    if x < g {
        x += 1
    }
    if x == 101 {
        panic("bad")
    }
}

// params.go T_feeds_if_redefined2 175 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_redefined2(mutable x: integer) {
    if x == 101 {
        panic("bad")
    }
    if x < g {
        x += 1
    }
}

// params.go T_feeds_multi_if 196 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
//   1 ParamNoInfo
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32,0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_multi_if(mutable x: integer, mutable y: integer) {
    if x < y {
        panic("bad")
    }
    if x < 10 {
        panic("whatev")
    }
    println(x + y)
}

// params.go T_feeds_if_redefined_indirectwrite 216 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_redefined_indirectwrite(mutable x: integer) {
    let mutable ax = &x
    if g != 2 {
        *ax = g
    }
    if x == 101 {
        panic("bad")
    }
}

// params.go T_feeds_if_redefined_indirectwrite_copy 231 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_redefined_indirectwrite_copy(mutable x: integer) {
    let mutable ax = &x
    let mutable cx = x
    if g != 2 {
        *ax = g
    }
    if cx == 101 {
        panic("bad")
    }
}

// params.go T_feeds_if_expr1 251 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_expr1(mutable x: integer) {
    if ((x == 101) or (x == 102)) or ((x & 0xf) == 0) {
        panic("bad")
    }
}

// params.go T_feeds_if_expr2 262 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_expr2(mutable x: integer) {
    if (((x * x) - ((x + x) % x)) == 101) or ((x & 0xf) == 0) {
        panic("bad")
    }
}

// params.go T_feeds_if_expr3 273 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_expr3(mutable x: integer) {
    if ((x - (x & 0x1)) ^ 378) > (1 - g) {
        panic("bad")
    }
}

// params.go T_feeds_if_shift_may_panic 284 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_shift_may_panic(mutable x: integer) -> &integer {
    if (1 << x) > 1024 {
        return nil
    }
    return &g
}

// params.go T_feeds_if_maybe_divide_by_zero 299 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_if_maybe_divide_by_zero(mutable x: integer) {
    if (99 / x) == 3 {
        return
    }
    println("blarg")
}

// params.go T_feeds_indcall 313 0 1
// ParamFlags
//   0 ParamMayFeedIndirectCall
// <endpropsdump>
// {"Flags":0,"ParamFlags":[16],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_indcall(mutable x: () -> unit) {
    if g != 20 {
        x()
    }
}

// params.go T_feeds_indcall_and_if 326 0 1
// ParamFlags
//   0 ParamMayFeedIndirectCall|ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[48],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_indcall_and_if(mutable x: () -> unit) {
    if x != nil {
        x()
    }
}

// params.go T_feeds_indcall_with_copy 339 0 1
// ParamFlags
//   0 ParamFeedsIndirectCall
// <endpropsdump>
// {"Flags":0,"ParamFlags":[8],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_indcall_with_copy(mutable x: () -> unit) {
    let mutable xx = x
    if g < 10 {
        g -= 1
    }
    xx()
}

// params.go T_feeds_interface_method_call 354 0 1
// ParamFlags
//   0 ParamFeedsInterfaceMethodCall
// <endpropsdump>
// {"Flags":0,"ParamFlags":[2],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_feeds_interface_method_call(mutable i: I) {
    i.blarg()
}

export let mutable g: integer

export type T = integer

export interface I {
    function blarg()
}

export function (mutable r: T).blarg() {
}
