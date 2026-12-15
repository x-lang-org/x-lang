module dep2

import testshared.depBase

function init() {
    if not depBase::initialized {
        panic("depBase not initialized")
    }
}

export let w: integer = 1

let mutable has_prog: depBase::HasProg

export struct Dep2 {
    export depBase::Dep,
}

export function g() -> integer {
    return depBase::f() + 1
}
