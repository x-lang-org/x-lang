// CLBG benchmark: reverse-complement (X language)
//
// Complements of IUB nucleotide symbols are written uppercase, matching the
// canonical CLBG reverse-complement output.

// Maps uppercase and lowercase IUB nucleotide symbols to their uppercase
// complements; other characters are left unchanged.
constant COMPLEMENT_TABLE = "                                                                 TVGH  CD  M KN   YSAABW R       TVGH  CD  M KN   YSAABW R      "

function complement(ch: character) -> character {
    let code = ch as integer
    if code >= 0 and code < 128 then {
        let mapped = COMPLEMENT_TABLE[code]
        if mapped != ' ' then {
            return mapped
        }
    }
    return ch
}

function main() {
    let data: string = read_stdin_all()
    let total = data.length()
    let mutable pos = 0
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
                out.append_char(complement(ch))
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
