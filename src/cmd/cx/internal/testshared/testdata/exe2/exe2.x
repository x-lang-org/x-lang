module main

import testshared.dep2

function main() {
    let mutable d = &dep2::Dep2 {}
    dep2::W = (dep2::g() + 1) + d.method()
}
