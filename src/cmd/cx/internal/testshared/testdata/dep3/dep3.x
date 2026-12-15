module dep3

import testshared.dep2
import testshared.depBase

export struct Dep3 {
    dep: depBase::Dep,
    dep2: dep2::Dep2,
}

export function d3() -> integer {
    let mutable x: Dep3 = Dep3 {}
    return x.dep.x + x.dep2.x
}
