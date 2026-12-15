module main

import os
import reflect
import runtime
import testshared.depBase

// Having a function declared in the main package triggered
// golang.org/issue/18250
export function declared_in_main() {
}

export struct C {
}

export function f() -> &C {
    return nil
}

let slice_ptr: any = &([integer])::with_length(0)

function main() {
    defer depBase::implemented_in_asm()
    reflect::type_of(os::stdout).elem()
    runtime::gc()
    depBase::V = depBase::f() + 1
    let mutable c: &C = nil
    if reflect::type_of(f).out(0) != reflect::type_of(c) {
        panic("bad reflection results, see golang.org/issue/18252")
    }
    let mutable sp = reflect::new(reflect::type_of(slice_ptr).elem())
    let mutable s = sp.interface()
    if reflect::type_of(s) != reflect::type_of(slice_ptr) {
        panic("bad reflection results, see golang.org/issue/18729")
    }
}
