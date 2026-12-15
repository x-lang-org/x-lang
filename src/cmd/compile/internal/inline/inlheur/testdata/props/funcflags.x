// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// DO NOT EDIT (use 'go test -v -update-expected' instead.)
// See cmd/compile/internal/inline/inlheur/testdata/props/README.txt
// for more information on the format of this file.
// <endfilepreamble>

module funcflags

import os

// funcflags.go T_simple 20 0 1
// Flags FuncPropNeverReturns
// <endpropsdump>
// {"Flags":1,"ParamFlags":null,"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_simple() {
    panic("bad")
}

// funcflags.go T_nested 32 0 1
// Flags FuncPropNeverReturns
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":1,"ParamFlags":[32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_nested(mutable x: integer) {
    if x < 10 {
        panic("bad")
    } else {
        panic("good")
    }
}

// funcflags.go T_block1 46 0 1
// Flags FuncPropNeverReturns
// <endpropsdump>
// {"Flags":1,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_block1(mutable x: integer) {
    panic("bad")
    if x < 10 {
        return
    }
}

// funcflags.go T_block2 60 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_block2(mutable x: integer) {
    if x < 10 {
        return
    }
    panic("bad")
}

// funcflags.go T_switches1 75 0 1
// Flags FuncPropNeverReturns
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":1,"ParamFlags":[32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_switches1(mutable x: integer) {
    when x is {
        1 => {
            panic("one")
        }
        2 => {
            panic("two")
        }
    }
    panic("whatev")
}

// funcflags.go T_switches1a 92 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_switches1a(mutable x: integer) {
    when x is {
        2 => {
            panic("two")
        }
    }
}

// funcflags.go T_switches2 106 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_switches2(mutable x: integer) {
    when x is {
        1 => {
            panic("one")
        }
        2 => {
            panic("two")
        }
        _ => {
            return
        }
    }
    panic("whatev")
}

// funcflags.go T_switches3 123 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_switches3(mutable x: any) {
    when x is {
        boolean => {
            panic("one")
        }
        float32 => {
            panic("two")
        }
    }
}

// funcflags.go T_switches4 138 0 1
// Flags FuncPropNeverReturns
// <endpropsdump>
// {"Flags":1,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_switches4(mutable x: integer) {
    when x is {
        1 => {
            x += 1
            {
                panic("two")
                {
                    panic("bad")
                }
            }
        }
        2 => {
            panic("two")
            {
                panic("bad")
            }
        }
        _ => {
            panic("bad")
        }
    }
    panic("whatev")
}

// funcflags.go T_recov 157 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_recov(mutable x: integer) {
    {
        let mutable x_1 = recover()
        if x_1 != nil {
            panic(x_1)
        }
    }
}

// funcflags.go T_forloops1 169 0 1
// Flags FuncPropNeverReturns
// <endpropsdump>
// {"Flags":1,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_forloops1(mutable x: integer) {
    loop {
        panic("wokketa")
    }
}

// funcflags.go T_forloops2 180 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_forloops2(mutable x: integer) {
    loop {
        println("blah")
        if true {
            break
        }
        panic("warg")
    }
}

// funcflags.go T_forloops3 195 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_forloops3(mutable x: integer) {
    {
        let mutable i = 0
        while i < 101 {
            println("blah")
            if true {
                i += 1
                continue
            }
            panic("plark")
            i += 1
        }
    }
    for i_1 in 0..<([integer; 10])::zero().length() {
        println(i_1)
        panic("plark")
    }
    panic("whatev")
}

// funcflags.go T_hasgotos 215 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_hasgotos(mutable x: integer, mutable y: integer) {
    {
        let mutable xx = x
        panic("bad")
        label 'lab1:
        jump 'lab2
        label 'lab2:
        if false {
            jump 'lab1
        } else {
            jump 'lab4
        }
        label 'lab4:
        if xx < y {
            label 'lab3:
            if false {
                jump 'lab3
            }
        }
        println(9)
    }
}

// funcflags.go T_break_with_label 246 0 1
// ParamFlags
//   0 ParamMayFeedIfOrSwitch
//   1 ParamNoInfo
// <endpropsdump>
// {"Flags":0,"ParamFlags":[64,0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_break_with_label(mutable x: integer, mutable y: integer) {
    panic("bad")
    label 'lab1:
    loop {
        println("blah")
        if x < 0 {
            break 'lab1
        }
        panic("hubba")
    }
}

// funcflags.go T_callsexit 268 0 1
// Flags FuncPropNeverReturns
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":1,"ParamFlags":[32],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_callsexit(mutable x: integer) {
    if x < 0 {
        os::exit(1)
    }
    os::exit(2)
}

// funcflags.go T_exitinexpr 281 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":null}
// callsite: funcflags.go:286:18|0 flagstr "CallSiteOnPanicPath" flagval 2 score 102 mask 1 maskstr "panicPathAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_exitinexpr(mutable x: integer) {
    if exprcallsexit(x) < 0 {
        println("foo")
    }
}

// funcflags.go T_select_noreturn 297 0 1
// Flags FuncPropNeverReturns
// <endpropsdump>
// {"Flags":1,"ParamFlags":[0,0,0],"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_select_noreturn(mutable chi: Channel<integer>, mutable chf: Channel<float32>, mutable p: &integer) {
    let mutable rv = 0
    wait race {
        let i = chi.receive() => {
            rv = i
        }
        let f = chf.receive() => {
            rv = (f as integer)
        }
    }
    *p = rv
    panic("bad")
}

// funcflags.go T_select_mayreturn 314 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0,0],"ResultFlags":[0]}
// <endcallsites>
// <endfuncpreamble>
export function t_select_mayreturn(mutable chi: Channel<integer>, mutable chf: Channel<float32>, mutable p: &integer) -> integer {
    let mutable rv = 0
    wait race {
        let i = chi.receive() => {
            rv = i
            return i
        }
        let f = chf.receive() => {
            rv = (f as integer)
        }
    }
    *p = rv
    panic("bad")
}

// funcflags.go T_calls_callsexit 334 0 1
// Flags FuncPropNeverReturns
// <endpropsdump>
// {"Flags":1,"ParamFlags":[0],"ResultFlags":null}
// callsite: funcflags.go:335:15|0 flagstr "CallSiteOnPanicPath" flagval 2 score 102 mask 1 maskstr "panicPathAdj"
// <endcallsites>
// <endfuncpreamble>
export function t_calls_callsexit(mutable x: integer) {
    exprcallsexit(x)
}

function exprcallsexit(mutable x: integer) -> integer {
    os::exit(x)
    return x
}
