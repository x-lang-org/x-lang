// fasta-redux -- The Computer Language Benchmarks Game
//
// Produces exactly the same output as fasta, but selects nucleotides the
// "redux" way: cumulative probabilities are encoded in a 512-slot lookup
// table and each random number is first mapped to a table slot, then
// matched forward against the cumulative probabilities.

constant ALU: string = "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA"

constant SLOTS: integer = 512

function next_random(seed: [integer]) -> float {
    let s: integer = (seed[0] * 3877 + 29573) % 139968
    seed[0] = s
    s / 139968.0
}

function repeat_fasta(src: string, chars: integer) -> unit {
    let r: integer = string_length(src)
    let mutable pos: integer = 0
    while pos < chars {
        let mutable line: string = ""
        let mutable k: integer = 0
        while k < 60 && pos < chars {
            line = line + substring(src, pos % r, 1)
            pos += 1
            k += 1
        }
        println(line)
    }
}

function random_fasta(chars_tab: [string], probs: [float], chars: integer, seed: [integer]) -> unit {
    let ntab: integer = len(probs)

    // cumulative probabilities, capped at 1.0, plus their table slots
    let cum: [float] = []
    let pis: [integer] = []
    let mutable p: float = 0.0
    let mutable i: integer = 0
    while i < ntab {
        p += probs[i]
        if p > 1.0 {
            p = 1.0
        }
        push(cum, p)
        push(pis, (p * 512.0) as integer)
        i += 1
    }

    // table[i] = first nucleotide whose slot is at least i
    let table: [integer] = array_filled_int(SLOTS + 1, 0)
    let mutable start: integer = 0
    i = 0
    while i <= SLOTS {
        while start < ntab - 1 && i > pis[start] {
            start += 1
        }
        table[i] = start
        i += 1
    }

    let mutable pos: integer = 0
    while pos < chars {
        let mutable line: string = ""
        let mutable k: integer = 0
        while k < 60 && pos < chars {
            let r: float = next_random(seed)
            let slot: integer = (r * 512.0) as integer
            let mutable j: integer = table[slot]
            while cum[j] < r {
                j += 1
            }
            line = line + chars_tab[j]
            pos += 1
            k += 1
        }
        println(line)
    }
}

let n: integer = if arg_count() > 0 { parse_int(arg_at(1)) } else { 1000 }

println(">ONE Homo sapiens alu")
repeat_fasta(ALU, 2 * n)

let iub_chars: [string] = ["a", "c", "g", "t", "B", "D", "H", "K", "M",
                           "N", "R", "S", "V", "W", "Y"]
let iub_probs: [float] = [0.27, 0.12, 0.12, 0.27,
                          0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02,
                          0.02, 0.02, 0.02]
let homo_chars: [string] = ["a", "c", "g", "t"]
let homo_probs: [float] = [0.3029549426680, 0.1979883004921,
                           0.1975473066391, 0.3015094502008]

let seed: [integer] = array_filled_int(1, 42)
println(">TWO IUB ambiguity codes")
random_fasta(iub_chars, iub_probs, 3 * n, seed)

println(">THREE Homo sapiens frequency")
random_fasta(homo_chars, homo_probs, 5 * n, seed)
