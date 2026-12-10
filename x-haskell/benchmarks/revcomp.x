// revcomp -- The Computer Language Benchmarks Game
// Complement and reverse each sequence, rewrapped at 60 columns.

function complement(c: integer) -> character {
    if c == 'A' { 'T' }
    else if c == 'C' { 'G' }
    else if c == 'B' { 'V' }
    else if c == 'D' { 'H' }
    else if c == 'G' { 'C' }
    else if c == 'H' { 'D' }
    else if c == 'K' { 'M' }
    else if c == 'M' { 'K' }
    else if c == 'N' { 'N' }
    else if c == 'S' { 'S' }
    else if c == 'R' { 'Y' }
    else if c == 'U' { 'A' }
    else if c == 'T' { 'A' }
    else if c == 'W' { 'W' }
    else if c == 'V' { 'B' }
    else if c == 'Y' { 'R' }
    else if c == 'a' { 'T' }
    else if c == 'c' { 'G' }
    else if c == 'b' { 'V' }
    else if c == 'd' { 'H' }
    else if c == 'g' { 'C' }
    else if c == 'h' { 'D' }
    else if c == 'k' { 'M' }
    else if c == 'm' { 'K' }
    else if c == 'n' { 'N' }
    else if c == 's' { 'S' }
    else if c == 'r' { 'Y' }
    else if c == 'u' { 'A' }
    else if c == 't' { 'A' }
    else if c == 'w' { 'W' }
    else if c == 'v' { 'B' }
    else if c == 'y' { 'R' }
    else { 'A' }
}

function line_end(s: string, start: integer) -> integer {
    let mutable i: integer = start
    while i < string_length(s) && byte_at(s, i) != '\n' {
        i += 1
    }
    i
}

function output_segment(s: string, a: integer, b: integer) -> unit {
    let mutable chunk: string = ""
    let mutable clen: integer = 0
    let mutable p: integer = b - 1
    while p >= a {
        let c: integer = byte_at(s, p)
        if c != '\n' && c != '\r' {
            chunk = chunk + complement(c)
            clen += 1
            if clen == 60 {
                println(chunk)
                chunk = ""
                clen = 0
            }
        }
        p -= 1
    }
    if clen > 0 {
        println(chunk)
    }
}

let input: string = read_all_input()
let in_len: integer = string_length(input)

let mutable pos: integer = 0
let mutable seg_start: integer = 0
let mutable have_seg: boolean = false
let mutable finished: boolean = false

while !finished {
    let le: integer = line_end(input, pos)
    let first: integer = if pos < le { byte_at(input, pos) } else { 0 }
    if pos >= in_len || first == '>' || first == ';' {
        if have_seg {
            output_segment(input, seg_start, pos)
        }
        have_seg = false
        if pos >= in_len {
            finished = true
        } else {
            println(substring(input, pos, le - pos))
            pos = le + 1
            seg_start = pos
            have_seg = true
        }
    } else {
        pos = le + 1
    }
}
