// CLBG benchmark: k-nucleotide (X language)
//
// Reads the FASTA sequence THREE from stdin and uses the built-in map as a
// hash table to count all k-mers for k = 1, 2, 3, 4, 6, 12, 18, following
// the CLBG algorithm and output format.

function base_code(ch: character) -> integer {
    if ch == 'A' or ch == 'a' then { return 0 }
    if ch == 'C' or ch == 'c' then { return 1 }
    if ch == 'G' or ch == 'g' then { return 2 }
    return 3
}

function encode_target(text: string) -> integer {
    let n = text.length()
    let mutable key = 0
    let mutable i = 0
    while i < n {
        key = (key << 2) | base_code(text[i])
        i += 1
    }
    return key
}

function build_counts(data: string, start_pos: integer, end_pos: integer, k: integer) -> {integer: integer} {
    let mutable counts: {integer: integer} = {}
    let mask = (1 << (2 * k)) - 1
    let mutable key = 0
    let mutable seen = 0
    let mutable i = start_pos
    while i < end_pos {
        let ch = data[i]
        if ch != '\n' and ch != '\r' then {
            key = ((key << 2) & mask) | base_code(ch)
            seen += 1
            if seen >= k then {
                if key in counts then {
                    counts[key] = counts[key] + 1
                } else {
                    counts[key] = 1
                }
            }
        }
        i += 1
    }
    return counts
}

function sequence_length(data: string, start_pos: integer, end_pos: integer) -> integer {
    let mutable length = 0
    let mutable i = start_pos
    while i < end_pos {
        let ch = data[i]
        if ch != '\n' and ch != '\r' then {
            length += 1
        }
        i += 1
    }
    return length
}

function frequencies_output(counts: {integer: integer}, k: integer, total: integer) -> string {
    let mutable ks = counts.keys()
    let mutable vs = counts.values()
    let n = ks.length()

    // Insertion sort: descending count, then ascending key.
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

function count_target(counts: {integer: integer}, target: string) -> integer {
    let key = encode_target(target)
    if key in counts then {
        return counts[key]
    }
    return 0
}

function main() {
    let data: string = read_stdin_all()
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

    let length = sequence_length(data, seq_start, seq_end)
    let mutable outputs: [string] = []

    let count1 = build_counts(data, seq_start, seq_end, 1)
    outputs.push(frequencies_output(count1, 1, length))
    let count2 = build_counts(data, seq_start, seq_end, 2)
    outputs.push(frequencies_output(count2, 2, length - 1))

    let lengths = [3, 4, 6, 12, 18]
    let targets = ["GGT", "GGTA", "GGTATT", "GGTATTTTAATT", "GGTATTTTAATTTATAGT"]
    let mutable t = 0
    while t < 5 {
        let k = lengths[t]
        let target = targets[t]
        let counts = build_counts(data, seq_start, seq_end, k)
        let value = count_target(counts, target)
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
