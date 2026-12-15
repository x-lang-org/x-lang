module a_test

import cfg.a
import testing

export function testa(mutable t: &testing::T) {
    a::a(0)
    let mutable aat: a::Atyp = nil
    let mutable at = &aat
    at.set(42)
    println(at.get())
}
