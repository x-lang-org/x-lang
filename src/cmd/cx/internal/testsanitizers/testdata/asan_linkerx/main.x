module main

import cmd.cx.internal.testsanitizers.testdata.asan_linkerx.p

function pstring(mutable s: &string) {
    println(*s)
}

function main() {
    let mutable all = ([&string]) { &s1, &s2, &s3, &s4, &s5, &s6, &s7, &s8, &s9, &s10, &p::S1, &p::S2, &p::S3, &p::S4, &p::S5, &p::S6, &p::S7, &p::S8, &p::S9, &p::S10 }
    for ps in all {
        pstring(ps)
    }
}

export let mutable s1: string

export let mutable s2: string

export let mutable s3: string

export let mutable s4: string

export let mutable s5: string

export let mutable s6: string

export let mutable s7: string

export let mutable s8: string

export let mutable s9: string

export let mutable s10: string
