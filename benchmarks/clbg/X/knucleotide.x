// CLBG benchmark: k-nucleotide (X language)
//
// Reads the FASTA sequence THREE from stdin and counts 1/2-mer frequencies
// plus the requested 3/4/6/12/18-mer target counts.

constant BASE_CODE_TABLE = "\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x00\x03\x01\x03\x03\x03\x02\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x00\x03\x01\x03\x03\x03\x02\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03\x03"

function base_code(ch: character) -> integer {
    let code = ch as integer
    if code >= 0 and code < 128 then {
        return BASE_CODE_TABLE[code] as integer
    }
    return 3
}

function encode_target(text: string) -> integer {
    let table = BASE_CODE_TABLE
    let n = text.length()
    let mutable key = 0
    let mutable i = 0
    while i < n {
        let code = text[i] as integer
        if code < 128 then {
            key = (key << 2) | (table[code] as integer)
        } else {
            key = (key << 2) | 3
        }
        i += 1
    }
    return key
}

function extract_sequence(data: string, start_pos: integer, end_pos: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = start_pos
    while i < end_pos {
        let ch = data[i]
        if ch != '\n' and ch != '\r' then {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function build_counts(data: string, k: integer) -> {integer: integer} {
    let mutable counts: {integer: integer} = {}
    let table = BASE_CODE_TABLE
    let n = data.length()
    let mask = (1 << (2 * k)) - 1
    let mutable key = 0
    let mutable i = 0
    while i < k - 1 and i < n {
        let code = data[i] as integer
        let mutable b = 3
        if code < 128 then { b = table[code] as integer }
        key = ((key << 2) & mask) | b
        i += 1
    }
    while i < n {
        let code = data[i] as integer
        let mutable b = 3
        if code < 128 then { b = table[code] as integer }
        key = ((key << 2) & mask) | b
        if key in counts then {
            counts[key] = counts[key] + 1
        } else {
            counts[key] = 1
        }
        i += 1
    }
    return counts
}

function count_target_direct(data: string, target: string) -> integer {
    let k = target.length()
    let n = data.length()
    if k <= 0 or k > n then { return 0 }
    let target_key = encode_target(target)
    let table = BASE_CODE_TABLE
    let mask = (1 << (2 * k)) - 1
    let mutable key = 0
    let mutable i = 0
    while i < k - 1 {
        let code = data[i] as integer
        let mutable b = 3
        if code < 128 then { b = table[code] as integer }
        key = ((key << 2) & mask) | b
        i += 1
    }
    let mutable count = 0
    while i < n {
        let code = data[i] as integer
        let mutable b = 3
        if code < 128 then { b = table[code] as integer }
        key = ((key << 2) & mask) | b
        if key == target_key then {
            count += 1
        }
        i += 1
    }
    return count
}

function frequencies_output(counts: {integer: integer}, k: integer, total: integer) -> string {
    let mutable ks = counts.keys()
    let mutable vs = counts.values()
    let n = ks.length()

    // Insertion sort: descending count, then ascending key.  Only used for
    // k=1 and k=2 (at most 16 entries).
    let mutable i = 1
    while i < n {
        let key = ks[i]
        let value = vs[i]
        let mutable j = i - 1
        let mutable moving = true
        while j >= 0 and moving {
            let other_key = ks[j]
            let other_value = vs[j]
            if other_value < value or (other_value == value and other_key > key) then {
                ks[j + 1] = other_key
                vs[j + 1] = other_value
                j -= 1
            } else {
                moving = false
            }
        }
        ks[j + 1] = key
        vs[j + 1] = value
        i += 1
    }

    let bases = "ACGT"
    let mutable builder = new_string_builder()
    let float_total = total as float
    i = 0
    while i < n {
        let key = ks[i]
        let value = vs[i]
        let mutable shift = 2 * (k - 1)
        while shift >= 0 {
            builder.append_char(bases[(key >> shift) & 3])
            shift -= 2
        }
        builder.append(" ")
        builder.append(format_fixed(100.0 * (value as float) / float_total, 3))
        builder.append("\n")
        i += 1
    }
    return builder.to_string()
}

function main() {
    let mutable data: string = read_stdin_all()
    let total_bytes = data.length()
    let mutable seq_start = -1
    let mutable seq_end = total_bytes
    let mutable pos = 0

    while pos < total_bytes {
        if data[pos] == '>' and pos + 6 <= total_bytes and data[pos + 1] == 'T' and data[pos + 2] == 'H' and data[pos + 3] == 'R' and data[pos + 4] == 'E' and data[pos + 5] == 'E' then {
            while pos < total_bytes and data[pos] != '\n' {
                pos += 1
            }
            if pos < total_bytes then { pos += 1 }
            seq_start = pos
            let mutable scan = pos
            while scan < total_bytes {
                if data[scan] == '>' then {
                    seq_end = scan
                    break
                }
                while scan < total_bytes and data[scan] != '\n' {
                    scan += 1
                }
                if scan < total_bytes then { scan += 1 }
            }
            pos = total_bytes
        } else {
            while pos < total_bytes and data[pos] != '\n' {
                pos += 1
            }
            if pos < total_bytes then { pos += 1 }
        }
    }

    if seq_start < 0 then {
        exit_program(1)
    }

    let seq = extract_sequence(data, seq_start, seq_end)
    data = ""
    let length = seq.length()
    let mutable outputs: [string] = []

    let count1 = build_counts(seq, 1)
    outputs.push(frequencies_output(count1, 1, length))
    let count2 = build_counts(seq, 2)
    outputs.push(frequencies_output(count2, 2, length - 1))

    let lengths = [3, 4, 6, 12, 18]
    let targets = ["GGT", "GGTA", "GGTATT", "GGTATTTTAATT", "GGTATTTTAATTTATAGT"]
    let mutable t = 0
    while t < 5 {
        let k = lengths[t]
        let target = targets[t]
        let value = count_target_direct(seq, target)
        let mutable line = new_string_builder()
        line.append_integer(value)
        line.append_char('\t')
        line.append(target)
        outputs.push(line.to_string())
        t += 1
    }

    for line in outputs {
        print(line)
    }
}
