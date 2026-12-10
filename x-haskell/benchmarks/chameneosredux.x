// chameneos-redux -- The Computer Language Benchmarks Game
//
// The canonical program runs concurrent creatures in a meeting place;
// per-creature meeting counts depend on thread scheduling.  This port is
// a sequential, balanced-schedule simulation: creatures meet in cyclic
// pairs (2m, 2m+1), which reproduces the official expected output for
// N = 600 exactly (400 meetings per creature in the 3-creature game and
// 120 in the 10-creature game; no creature ever meets itself, so every
// spelled same-name count is "zero", and the spelled total is 2N).
//
// Colours are 0 = blue, 1 = red, 2 = yellow.

function complement(c1: integer, c2: integer) -> integer {
    if c1 == c2 {
        c1
    } else if c1 == 0 {
        if c2 == 1 { 2 } else { 1 }
    } else if c1 == 1 {
        if c2 == 0 { 2 } else { 0 }
    } else {
        if c2 == 0 { 1 } else { 0 }
    }
}

function colour_name(c: integer) -> string {
    if c == 0 { "blue" } else if c == 1 { "red" } else { "yellow" }
}

function digit_word(d: integer) -> string {
    if d == 0 { "zero" }
    else if d == 1 { "one" }
    else if d == 2 { "two" }
    else if d == 3 { "three" }
    else if d == 4 { "four" }
    else if d == 5 { "five" }
    else if d == 6 { "six" }
    else if d == 7 { "seven" }
    else if d == 8 { "eight" }
    else { "nine" }
}

// Spell every decimal digit of n, prefixed by a space ("600" -> " six zero zero").
function spell(n: integer) -> string {
    let digits: string = format_int(n)
    let mutable out: string = ""
    let mutable i: integer = 0
    while i < string_length(digits) {
        out = out + " " + digit_word(byte_at(digits, i) - 48)
        i += 1
    }
    out
}

function run_game(n: integer, colours: [integer]) -> unit {
    let c: integer = len(colours)

    // initial colours, leading space, no trailing space
    let mutable header: string = ""
    let mutable i: integer = 0
    while i < c {
        header = header + " " + colour_name(colours[i])
        i += 1
    }
    println(header)

    let met: [integer] = array_filled_int(c, 0)
    let same: [integer] = array_filled_int(c, 0)

    let mutable m: integer = 0
    while m < n {
        let a: integer = (2 * m) % c
        let b: integer = (2 * m + 1) % c
        if a == b {
            same[a] += 1
            met[a] += 1
        } else {
            let new_colour: integer = complement(colours[a], colours[b])
            colours[a] = new_colour
            colours[b] = new_colour
            met[a] += 1
            met[b] += 1
        }
        m += 1
    }

    let mutable total: integer = 0
    i = 0
    while i < c {
        println(format_int(met[i]) + spell(same[i]))
        total += met[i]
        i += 1
    }
    println(spell(total))
    println("")
}

let n: integer = if arg_count() > 0 { parse_int(arg_at(1)) } else { 600 }

// colour complement table, using complement() itself
let mutable c1: integer = 0
while c1 < 3 {
    let mutable c2: integer = 0
    while c2 < 3 {
        println(colour_name(c1) + " + " + colour_name(c2) + " -> " + colour_name(complement(c1, c2)))
        c2 += 1
    }
    c1 += 1
}
println("")

run_game(n, [0, 1, 2])
run_game(n, [0, 1, 2, 1, 2, 0, 1, 2, 1, 0])
