// CLBG benchmark: fasta (X language)

constant IM = 139968
constant IA = 3877
constant IC = 29573
constant LINE_LENGTH = 60
constant ALU = "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA"

function next_random(mutable state: [integer], maximum: float) -> float {
    let value = (state[0] * IA + IC) % IM
    state[0] = value
    return maximum * (value as float) / (IM as float)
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

function select_random(chars: [character], probs: [float], count: integer, mutable state: [integer]) -> character {
    let r = next_random(state, 1.0)
    if r < probs[0] then { return chars[0] }
    let mutable lo = 0
    let mutable hi = count - 1
    while hi > lo + 1 {
        let i = (hi + lo) / 2
        if r < probs[i] then {
            hi = i
        } else {
            lo = i
        }
    }
    return chars[hi]
}

function make_random_fasta(id: string, desc: string, chars: [character], probs: [float], n: integer, mutable state: [integer]) {
    print(">{id} {desc}")
    let mutable line = new_string_builder()
    let char_count = chars.length()
    let mutable todo = n
    while todo > 0 {
        let mutable m = LINE_LENGTH
        if todo < LINE_LENGTH then { m = todo }
        line.clear()
        let mutable i = 0
        while i < m {
            line.append_char(select_random(chars, probs, char_count, state))
            i += 1
        }
        print(line.to_string())
        todo -= m
    }
}

function make_repeat_fasta(id: string, desc: string, s: string, n: integer) {
    print(">{id} {desc}")
    let slen = s.length()
    let mutable line = new_string_builder()
    let mutable produced = 0
    let mutable pos = 0
    while produced < n {
        let mutable m = LINE_LENGTH
        if n - produced < LINE_LENGTH then { m = n - produced }
        line.clear()
        let mutable i = 0
        while i < m {
            line.append_char(s[pos])
            pos += 1
            if pos == slen then { pos = 0 }
            i += 1
        }
        print(line.to_string())
        produced += m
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
