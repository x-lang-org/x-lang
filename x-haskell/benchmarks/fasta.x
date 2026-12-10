// fasta -- The Computer Language Benchmarks Game
// LCG-driven sequence generation: repeated ALU prefix, then two random
// tables (IUB ambiguity codes and Homo sapiens frequencies).

constant ALU: string = "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA"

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

function random_fasta(chars_tab: [string], cum: [float], chars: integer, seed: [integer]) -> unit {
    let ntab: integer = len(cum)
    let mutable pos: integer = 0
    while pos < chars {
        let mutable line: string = ""
        let mutable k: integer = 0
        while k < 60 && pos < chars {
            let r: float = next_random(seed)
            let mutable idx: integer = 0
            while idx < ntab && r >= cum[idx] {
                idx += 1
            }
            if idx >= ntab {
                idx = ntab - 1
            }
            line = line + chars_tab[idx]
            pos += 1
            k += 1
        }
        println(line)
    }
}

function cumulative(probs: [float]) -> [float] {
    let r: [float] = []
    let mutable acc: float = 0.0
    let mutable i: integer = 0
    while i < len(probs) {
        acc += probs[i]
        push(r, acc)
        i += 1
    }
    r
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
random_fasta(iub_chars, cumulative(iub_probs), 3 * n, seed)

println(">THREE Homo sapiens frequency")
random_fasta(homo_chars, cumulative(homo_probs), 5 * n, seed)
