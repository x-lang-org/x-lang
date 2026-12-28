// CLBG benchmark: reverse-complement (X language)
//
// Complements of IUB nucleotide symbols are written uppercase, matching the
// canonical CLBG reverse-complement output.

// Maps uppercase and lowercase IUB nucleotide symbols to their uppercase
// complements; other characters are left unchanged.
constant COMPLEMENT_TABLE = "\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20\x21\x22\x23\x24\x25\x26\x27\x28\x29\x2a\x2b\x2c\x2d\x2e\x2f\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x3a\x3b\x3c\x3d\x3e\x3f\x40\x54\x56\x47\x48\x45\x46\x43\x44\x49\x4a\x4d\x4c\x4b\x4e\x4f\x50\x51\x59\x53\x41\x41\x42\x57\x58\x52\x5a\x5b\x5c\x5d\x5e\x5f\x60\x54\x56\x47\x48\x65\x66\x43\x44\x69\x6a\x4d\x6c\x4b\x4e\x6f\x70\x71\x59\x53\x41\x41\x42\x57\x78\x52\x7a\x7b\x7c\x7d\x7e\x7f"

function main() {
    let data: string = read_stdin_all()
    let total = data.length()
    let mutable pos = 0
    let table = COMPLEMENT_TABLE
    let mutable out = new_string_builder()
    let mutable chunk = 0

    while pos < total {
        if data[pos] != '>' then {
            pos += 1
            continue
        }

        // Header line: emit it unchanged.
        let header_start = pos
        while pos < total and data[pos] != '\n' {
            pos += 1
        }
        let header_end = pos
        print(data[from header_start until header_end])
        if pos < total then { pos += 1 }

        // Find the end of this sequence (the next header line or EOF).
        let seq_start = pos
        let mutable scan = pos
        let mutable seq_end = total
        while scan < total {
            if data[scan] == '>' then {
                seq_end = scan
                break
            }
            while scan < total and data[scan] != '\n' {
                scan += 1
            }
            if scan < total then { scan += 1 }
        }

        // Emit the reverse complement in lines of 60 characters.
        let mutable col = 0
        let mutable i = seq_end - 1
        while i >= seq_start {
            let ch = data[i]
            if ch != '\n' and ch != '\r' then {
                let code = ch as integer
                let mutable outch = ch
                if code < 128 then { outch = table[code] }
                out.append_char(outch)
                col += 1
                if col == 60 then {
                    out.append_char('\n')
                    col = 0
                    chunk += 61
                    if chunk >= 131072 then {
                        write_string(out)
                        out.clear()
                        chunk = 0
                    }
                }
            }
            i -= 1
        }
        if col > 0 then {
            out.append_char('\n')
            chunk += 1
        }
        if chunk > 0 then {
            write_string(out)
            out.clear()
            chunk = 0
        }
        pos = seq_end
    }
}
