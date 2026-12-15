module test

import cmd.x.internal.imports.testdata.test.child
import fmt

export function f() {
    fmt::println(child::V)
}
