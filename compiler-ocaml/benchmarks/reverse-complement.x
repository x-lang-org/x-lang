// Reverse-complement benchmark (Computer Language Benchmarks Game).
// Reads FASTA records from stdin, prints each record header followed by
// the reverse complement of its sequence wrapped at 60 columns.

function complement(c: character) -> string {
    when c is {
        'A' => "T"
        'a' => "T"
        'T' => "A"
        't' => "A"
        'U' => "A"
        'u' => "A"
        'C' => "G"
        'c' => "G"
        'G' => "C"
        'g' => "C"
        'R' => "Y"
        'r' => "Y"
        'Y' => "R"
        'y' => "R"
        'S' => "S"
        's' => "S"
        'W' => "W"
        'w' => "W"
        'K' => "M"
        'k' => "M"
        'M' => "K"
        'm' => "K"
        'B' => "V"
        'b' => "V"
        'D' => "H"
        'd' => "H"
        'H' => "D"
        'h' => "D"
        'V' => "B"
        'v' => "B"
        'N' => "N"
        'n' => "N"
        _ => c as string
    }
}

function print_wrapped(s: string) -> unit {
    let len = s.length
    let mutable start = 0
    while start < len {
        let chunk = if start + 60 <= len { 60 } else { len - start }
        let mutable line = ""
        let mutable k = 0
        while k < chunk {
            line = line + (s[start + k] as string)
            k = k + 1
        }
        println(line)
        start = start + 60
    }
}

function print_reverse_complement(seq: string) -> unit {
    let mutable rev = ""
    let mutable i = seq.length - 1
    while i >= 0 {
        rev = rev + complement(seq[i])
        i = i - 1
    }
    print_wrapped(rev)
}

function main() -> integer {
    let mutable seq = ""
    let mutable line = read_line()
    while line != "" {
        if line[0] == '>' {
            print_reverse_complement(seq)
            seq = ""
            println(line)
        } else {
            seq = seq + line
        }
        line = read_line()
    }
    print_reverse_complement(seq)
    0
}
