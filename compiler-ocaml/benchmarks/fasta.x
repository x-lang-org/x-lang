// Fasta benchmark (Computer Language Benchmarks Game).
// Port of tests/benchmarks_game/fasta.toml to the subset the OCaml
// native (C) backend supports. n = 1000 for each segment.

function randf(last_state) -> float {
    let last = last_state[0]
    let next_last = (last * 3877 + 29573) % 139968
    last_state[0] = next_last;
    (next_last as float) / 139968.0
}

function select_random(chars, probs, last_state) -> string {
    let r = randf(last_state)
    let n = probs.length
    let mutable i = 0
    while i < n {
        let p = probs[i]
        if r < p {
            return chars[i]
        }
        i = i + 1
    }
    chars[n - 1]
}

function make_repeated_fasta(desc: string, alu: string, n: integer) -> unit {
    println(desc)
    let alu_len = alu.length
    let mutable i = 0
    let mutable line = ""
    while i < n {
        let char_idx = i % alu_len
        line = line + (alu[char_idx] as string)
        if line.length == 60 {
            println(line)
            line = ""
        }
        i = i + 1
    }
    if line.length > 0 {
        println(line)
    }
}

function make_random_fasta(desc: string, chars, probs, n: integer, last_state) -> unit {
    println(desc)
    let mutable i = 0
    let mutable line = ""
    while i < n {
        line = line + select_random(chars, probs, last_state)
        if line.length == 60 {
            println(line)
            line = ""
        }
        i = i + 1
    }
    if line.length > 0 {
        println(line)
    }
}

function main() -> integer {
    let alu = "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA"

    let iub_chars = ["a", "c", "g", "t", "B", "D", "H", "K", "M", "N", "R", "S", "V", "W", "Y"]
    let iub_probs = [0.27, 0.39, 0.51, 0.78, 0.80, 0.82, 0.84, 0.86, 0.88, 0.90, 0.92, 0.94, 0.96, 0.98, 1.00]

    let homo_chars = ["a", "c", "g", "t"]
    let homo_probs = [0.3029549426680, 0.5009432431601, 0.6984905497992, 1.0000000000000]

    let last_state = [42]

    make_repeated_fasta(">ONE Homo sapiens alu", alu, 1000)
    make_random_fasta(">TWO IUB ambiguity codes", iub_chars, iub_probs, 1000, last_state)
    make_random_fasta(">THREE Homo sapiens frequency", homo_chars, homo_probs, 1000, last_state)

    0
}
