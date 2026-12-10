// K-nucleotide benchmark (Computer Language Benchmarks Game).
// Counts k-mers in the ">THREE" record read from stdin and prints
// frequency tables for k=1 and k=2 plus the standard query counts,
// matching tests/benchmarks_game/c/k-nucleotide.c output format.

function fmt_fixed(x: float, digits: integer) -> string {
    let ax = if x < 0.0 { -x } else { x }
    let mutable scale_f = 1.0
    let mutable i = 0
    while i < digits {
        scale_f = scale_f * 10.0
        i = i + 1
    }
    let scaled = (floor(ax * scale_f + 0.5)) as integer
    let scale_i = scale_f as integer
    let ip = scaled / scale_i
    let mutable out = ip as string
    out = out + "."
    let mutable frac = scaled % scale_i
    let mutable divisor = scale_i
    let mutable d = digits
    while d > 0 {
        divisor = divisor / 10
        out = out + ((frac / divisor) as string)
        frac = frac % divisor
        d = d - 1
    }
    out
}

function count_kmer(seq: string, key: string) -> integer {
    let k = key.length
    let n = seq.length
    let mutable count = 0
    let mutable pos = 0
    while pos + k <= n {
        let mutable found = true
        let mutable j = 0
        while j < k {
            if seq[pos + j] != key[j] {
                found = false
            }
            j = j + 1
        }
        if found {
            count = count + 1
        }
        pos = pos + 1
    }
    count
}

function sort_entries(keys, counts) -> unit {
    let n = keys.length
    let mutable i = 1
    while i < n {
        let mutable j = i
        while j > 0 {
            let swap = counts[j] > counts[j - 1]
                || (counts[j] == counts[j - 1] && keys[j] < keys[j - 1])
            if swap {
                let tc = counts[j]
                counts[j] = counts[j - 1]
                counts[j - 1] = tc
                let tk = keys[j]
                keys[j] = keys[j - 1]
                keys[j - 1] = tk
            }
            j = j - 1
        }
        i = i + 1
    }
}

function print_sorted(keys, counts, total: float) -> unit {
    sort_entries(keys, counts)
    let n = keys.length
    let mutable i = 0
    while i < n {
        if counts[i] > 0 {
            let pct = (counts[i] as float) * 100.0 / total
            println(keys[i] + " " + fmt_fixed(pct, 3))
        }
        i = i + 1
    }
    println("")
}

function main() -> integer {
    let bases = ["A", "C", "G", "T"]
    let mutable seq = ""
    let mutable reading = false
    let mutable line = read_line()
    while line != "" {
        if line[0] == '>' {
            reading = line.length >= 6
                && line[0] == '>'
                && line[1] == 'T'
                && line[2] == 'H'
                && line[3] == 'R'
                && line[4] == 'E'
                && line[5] == 'E'
        } else if reading {
            let mutable idx = 0
            let llen = line.length
            while idx < llen {
                let c = line[idx]
                if c == 'a' {
                    seq = seq + "A"
                } else if c == 'c' {
                    seq = seq + "C"
                } else if c == 'g' {
                    seq = seq + "G"
                } else if c == 't' {
                    seq = seq + "T"
                } else {
                    seq = seq + (c as string)
                }
                idx = idx + 1
            }
        }
        line = read_line()
    }

    let total = seq.length as float
    if total > 0.0 {
        // k = 1
        let mutable keys1 = []
        let mutable counts1 = []
        let mutable a = 0
        while a < 4 {
            keys1.push(bases[a])
            counts1.push(count_kmer(seq, bases[a]))
            a = a + 1
        }
        print_sorted(keys1, counts1, total)

        // k = 2
        let mutable keys2 = []
        let mutable counts2 = []
        let mutable a2 = 0
        while a2 < 4 {
            let mutable b2 = 0
            while b2 < 4 {
                let key = bases[a2] + bases[b2]
                keys2.push(key)
                counts2.push(count_kmer(seq, key))
                b2 = b2 + 1
            }
            a2 = a2 + 1
        }
        print_sorted(keys2, counts2, total - 1.0)

        // standard queries
        println(count_kmer(seq, "GGT") as string + " GGT")
        println(count_kmer(seq, "GGTA") as string + " GGTA")
        println(count_kmer(seq, "GGTATT") as string + " GGTATT")
        println(count_kmer(seq, "GGTATTTTAATT") as string + " GGTATTTTAATT")
        println(count_kmer(seq, "GGTATTTTAATTTATAGT") as string + " GGTATTTTAATTTATAGT")
    }
    0
}
