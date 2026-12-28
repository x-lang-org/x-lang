// CLBG benchmark: fasta (X language)

constant IM = 139968
constant IA = 3877
constant IC = 29573
constant LINE_LENGTH = 60
constant ALU = "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA"

function make_random_fasta(id: string, desc: string, chars: [character], probs: [float], n: integer, mutable state: [integer]) {
    print(">{id} {desc}")
    let mutable out = new_string_builder()
    let mutable chunk = 0
    let char_count = chars.length()
    let mutable s = state[0]
    let mutable todo = n
    while todo > 0 {
        let mutable m = LINE_LENGTH
        if todo < LINE_LENGTH then { m = todo }
        let mutable i = 0
        while i < m {
            s = (s * IA + IC) % IM
            let r = (s as float) / 139968.0
            let mutable idx = 0
            if r < probs[0] then {
                idx = 0
            } else {
                let mutable lo = 0
                let mutable hi = char_count - 1
                while hi > lo + 1 {
                    let mid = (hi + lo) / 2
                    if r < probs[mid] then {
                        hi = mid
                    } else {
                        lo = mid
                    }
                }
                idx = hi
            }
            out.append_char(chars[idx])
            chunk += 1
            i += 1
        }
        out.append_char('\n')
        chunk += 1
        if chunk >= 65536 then {
            write_string(out)
            out.clear()
            chunk = 0
        }
        todo -= m
    }
    if chunk > 0 then {
        write_string(out)
    }
    state[0] = s
}

function make_repeat_fasta(id: string, desc: string, s: string, n: integer) {
    print(">{id} {desc}")
    let slen = s.length()
    let mutable out = new_string_builder()
    let mutable chunk = 0
    let mutable produced = 0
    let mutable pos = 0
    while produced < n {
        let mutable m = LINE_LENGTH
        if n - produced < LINE_LENGTH then { m = n - produced }
        let mutable i = 0
        while i < m {
            out.append_char(s[pos])
            chunk += 1
            pos += 1
            if pos == slen then { pos = 0 }
            i += 1
        }
        out.append_char('\n')
        chunk += 1
        if chunk >= 65536 then {
            write_string(out)
            out.clear()
            chunk = 0
        }
        produced += m
    }
    if chunk > 0 then {
        write_string(out)
    }
}

function main() {
    let n = argument_integer(1, 1000000)
    let mutable state = [42]

    let iub_chars_raw = ['a', 'c', 'g', 't', 'B', 'D', 'H', 'K', 'M', 'N', 'R', 'S', 'V', 'W', 'Y']
    let iub_probs = cumulative([0.27, 0.12, 0.12, 0.27, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02])
    let homo_chars = ['a', 'c', 'g', 't']
    let homo_probs = cumulative([0.3029549426680, 0.1979883004921, 0.1975473066391, 0.3015094502008])

    make_repeat_fasta("ONE", "Homo sapiens alu", ALU, n * 2)
    make_random_fasta("TWO", "IUB ambiguity codes", iub_chars_raw, iub_probs, n * 3, state)
    make_random_fasta("THREE", "Homo sapiens frequency", homo_chars, homo_probs, n * 5, state)
}

function cumulative(probs: [float]) -> [float] {
    let mutable result = []
    let mutable cp = 0.0
    let mutable i = 0
    while i < probs.length() {
        cp += probs[i]
        result.push(cp)
        i += 1
    }
    return result
}
