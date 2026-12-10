// knucleotide -- The Computer Language Benchmarks Game

function line_end(s: string, start: integer) -> integer {
    let mutable i: integer = start
    while i < string_length(s) && byte_at(s, i) != '\n' {
        i += 1
    }
    i
}

function matches_at(s: string, pat: string, at: integer) -> boolean {
    let mutable i: integer = 0
    let mutable ok: boolean = true
    while i < string_length(pat) {
        if byte_at(s, at + i) != byte_at(pat, i) {
            ok = false
        }
        i += 1
    }
    ok
}

function count_overlapping(s: string, pat: string) -> integer {
    let mutable count: integer = 0
    let mutable i: integer = 0
    while i + string_length(pat) <= string_length(s) {
        if matches_at(s, pat, i) {
            count += 1
        }
        i += 1
    }
    count
}

// Print frequencies for one frame length, sorted by count descending,
// then sequence descending (matching the canonical tuple sort).
function print_freqs(seq: string, frame: integer) -> unit {
    let total: integer = string_length(seq) + 1 - frame
    let keys: [string] = []
    let counts: [integer] = []
    let mutable i: integer = 0
    while i < total {
        let key: string = substring(seq, i, frame)
        let mutable found: integer = -1
        let mutable j: integer = 0
        while j < string_length(keys) {
            if keys[j] == key {
                found = j
            }
            j += 1
        }
        if found >= 0 {
            counts[found] += 1
        } else {
            push(keys, key)
            push(counts, 1)
        }
        i += 1
    }
    // insertion sort: count descending, then key descending
    let mutable a: integer = 1
    while a < string_length(keys) {
        let mutable b: integer = a
        let moving_key: string = keys[a]
        let moving_count: integer = counts[a]
        let mutable shifted: boolean = true
        while b > 0 && shifted {
            let swap: boolean = moving_count > counts[b - 1] || (moving_count == counts[b - 1] && moving_key > keys[b - 1])
            if swap {
                keys[b] = keys[b - 1]
                counts[b] = counts[b - 1]
                b -= 1
            } else {
                shifted = false
            }
        }
        keys[b] = moving_key
        counts[b] = moving_count
        a += 1
    }
    let mutable k: integer = 0
    while k < string_length(keys) {
        let pct: float = 100.0 * counts[k] / total
        println(keys[k] + " " + format_float(pct, 3))
        k += 1
    }
    println("")
}

let input: string = read_all_input()
let in_len: integer = string_length(input)

// Skip lines until the line starting with >TH
let mutable pos: integer = 0
let mutable scanning: boolean = true
while scanning {
    let le: integer = line_end(input, pos)
    let is_th: boolean = pos + 2 < le && byte_at(input, pos) == '>' && byte_at(input, pos + 1) == 'T' && byte_at(input, pos + 2) == 'H'
    if is_th {
        scanning = false
    }
    pos = le + 1
    if pos > in_len {
        scanning = false
    }
}

// Sequence runs from pos until the next header line ('>' or ';')
let seq_start: integer = pos
let mutable seq_end: integer = in_len
let mutable in_seq: boolean = true
while in_seq {
    let le2: integer = line_end(input, pos)
    if pos >= in_len {
        in_seq = false
    } else if byte_at(input, pos) == '>' || byte_at(input, pos) == ';' {
        seq_end = pos
        in_seq = false
    } else {
        pos = le2 + 1
    }
}

let raw: string = substring(input, seq_start, seq_end - seq_start)
let no_nl1: string = replace_all(raw, "\n", "")
let no_nl: string = replace_all(no_nl1, "\r", "")
let sequence: string = to_uppercase(no_nl)

print_freqs(sequence, 1)
print_freqs(sequence, 2)

let targets: [string] = ["GGT", "GGTA", "GGTATT", "GGTATTTTAATT", "GGTATTTTAATTTATAGT"]
let mutable ti: integer = 0
while ti < 5 {
    println(count_overlapping(sequence, targets[ti]) + "\t" + targets[ti])
    ti += 1
}
