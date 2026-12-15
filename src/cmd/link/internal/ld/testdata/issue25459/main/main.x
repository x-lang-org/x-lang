module main

import cmd.link.internal.ld.testdata.issue25459.a

export let mutable glob: integer

function main() {
    a::another()
    glob += a::const_if() + a::call_const_if()
}
