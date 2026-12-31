import filesystem
import os

record JState {
    text: string,
    pos: integer,
    len: integer,
    err: boolean,
    count: integer,
    score_sum: integer,
    num_is_int: boolean,
    num_val: integer,
    nm0: integer,
    nm1: integer,
    nm2: integer,
    nm3: integer,
    nm4: integer,
    nlen: integer,
}

function skip_ws(mutable s: JState) {
    let mutable go = true
    while go and s.pos < s.len {
        let c = s.text[s.pos] as integer
        if c == 32 or c == 9 or c == 10 or c == 13 then {
            s.pos += 1
        } else {
            go = false
        }
    }
}

function note_name_byte(mutable s: JState, b: integer) {
    if s.nlen == 0 then { s.nm0 = b }
    else if s.nlen == 1 then { s.nm1 = b }
    else if s.nlen == 2 then { s.nm2 = b }
    else if s.nlen == 3 then { s.nm3 = b }
    else if s.nlen == 4 then { s.nm4 = b }
    s.nlen += 1
}

function parse_string(mutable s: JState) {
    if s.err then { return }
    if s.pos >= s.len or (s.text[s.pos] as integer) != 34 then {
        s.err = true
        return
    }
    s.pos += 1
    s.nlen = 0
    s.nm0 = 0
    s.nm1 = 0
    s.nm2 = 0
    s.nm3 = 0
    s.nm4 = 0
    let mutable done = false
    while not done {
        if s.pos >= s.len then {
            s.err = true
            return
        }
        let c = s.text[s.pos] as integer
        s.pos += 1
        if c == 34 then {
            done = true
        } else if c < 32 then {
            s.err = true
            return
        } else if c == 92 then {
            if s.pos >= s.len then {
                s.err = true
                return
            }
            let e = s.text[s.pos] as integer
            s.pos += 1
            if e == 34 or e == 92 or e == 47 then {
                note_name_byte(s, e)
            } else if e == 98 then {
                note_name_byte(s, 8)
            } else if e == 102 then {
                note_name_byte(s, 12)
            } else if e == 110 then {
                note_name_byte(s, 10)
            } else if e == 114 then {
                note_name_byte(s, 13)
            } else if e == 116 then {
                note_name_byte(s, 9)
            } else if e == 117 then {
                if s.pos + 4 > s.len then {
                    s.err = true
                    return
                }
                let mutable cp = 0
                let mutable k = 0
                while k < 4 {
                    let hc = s.text[s.pos] as integer
                    s.pos += 1
                    let mutable v = -1
                    if hc >= 48 and hc <= 57 then { v = hc - 48 }
                    else if hc >= 97 and hc <= 102 then { v = hc - 97 + 10 }
                    else if hc >= 65 and hc <= 70 then { v = hc - 65 + 10 }
                    if v < 0 then {
                        s.err = true
                        return
                    }
                    cp = cp * 16 + v
                    k += 1
                }
                if cp >= 55296 and cp <= 57343 then {
                    s.err = true
                    return
                }
                if cp < 128 then {
                    note_name_byte(s, cp)
                } else if cp < 2048 then {
                    note_name_byte(s, 192 + (cp >> 6))
                    note_name_byte(s, 128 + (cp & 63))
                } else {
                    note_name_byte(s, 224 + (cp >> 12))
                    note_name_byte(s, 128 + ((cp >> 6) & 63))
                    note_name_byte(s, 128 + (cp & 63))
                }
            } else {
                s.err = true
                return
            }
        } else {
            note_name_byte(s, c)
        }
    }
}

function is_digit(c: integer) -> boolean {
    return c >= 48 and c <= 57
}

function parse_number(mutable s: JState) {
    if s.err then { return }
    let start = s.pos
    if s.pos < s.len and (s.text[s.pos] as integer) == 45 then { s.pos += 1 }
    if s.pos >= s.len then {
        s.err = true
        return
    }
    let c = s.text[s.pos] as integer
    if c == 48 then {
        s.pos += 1
        if s.pos < s.len and is_digit(s.text[s.pos] as integer) then {
            s.err = true
            return
        }
    } else if c >= 49 and c <= 57 then {
        while s.pos < s.len and is_digit(s.text[s.pos] as integer) {
            s.pos += 1
        }
    } else {
        s.err = true
        return
    }
    let mutable frac = false
    if s.pos < s.len and (s.text[s.pos] as integer) == 46 then {
        frac = true
        s.pos += 1
        if s.pos >= s.len or not is_digit(s.text[s.pos] as integer) then {
            s.err = true
            return
        }
        while s.pos < s.len and is_digit(s.text[s.pos] as integer) {
            s.pos += 1
        }
    }
    if s.pos < s.len then {
        let e = s.text[s.pos] as integer
        if e == 101 or e == 69 then {
            frac = true
            s.pos += 1
            if s.pos < s.len then {
                let sg = s.text[s.pos] as integer
                if sg == 43 or sg == 45 then { s.pos += 1 }
            }
            if s.pos >= s.len or not is_digit(s.text[s.pos] as integer) then {
                s.err = true
                return
            }
            while s.pos < s.len and is_digit(s.text[s.pos] as integer) {
                s.pos += 1
            }
        }
    }
    s.num_is_int = false
    s.num_val = 0
    if not frac then {
        let mutable i = start
        let mutable neg = false
        if (s.text[i] as integer) == 45 then {
            neg = true
            i += 1
        }
        let mutable v = 0
        let mutable ok = true
        while i < s.pos and ok {
            let d = (s.text[i] as integer) - 48
            if v > (9223372036854775807 - d) / 10 then {
                ok = false
            } else {
                v = v * 10 + d
            }
            i += 1
        }
        if ok then {
            s.num_is_int = true
            if neg then { s.num_val = 0 - v } else { s.num_val = v }
        }
    }
}

function expect_literal(mutable s: JState, lit: string) {
    let n = lit.length()
    if s.pos + n > s.len then {
        s.err = true
        return
    }
    let mutable i = 0
    while i < n {
        if (s.text[s.pos + i] as integer) != (lit[i] as integer) then {
            s.err = true
            return
        }
        i += 1
    }
    s.pos += n
}


function parse_object(mutable s: JState, top: boolean, depth: integer) {
    s.pos += 1
    skip_ws(s)
    if s.pos < s.len and (s.text[s.pos] as integer) == 125 then {
        s.pos += 1
        return
    }
    let mutable done = false
    while not done and not s.err {
        skip_ws(s)
        parse_string(s)
        if s.err then { return }
        let is_score = top and s.nlen == 5 and s.nm0 == 115 and s.nm1 == 99 and s.nm2 == 111 and s.nm3 == 114 and s.nm4 == 101
        skip_ws(s)
        if s.pos >= s.len or (s.text[s.pos] as integer) != 58 then {
            s.err = true
            return
        }
        s.pos += 1
        skip_ws(s)
        if is_score and s.pos < s.len and ((s.text[s.pos] as integer) == 45 or is_digit(s.text[s.pos] as integer)) then {
            parse_number(s)
            if s.err then { return }
            if s.num_is_int then { s.score_sum += s.num_val }
        } else {
            parse_value(s, depth + 1)
        }
        if s.err then { return }
        skip_ws(s)
        if s.pos >= s.len then {
            s.err = true
            return
        }
        let c = s.text[s.pos] as integer
        if c == 44 then {
            s.pos += 1
        } else if c == 125 then {
            s.pos += 1
            done = true
        } else {
            s.err = true
            return
        }
    }
}

function parse_array(mutable s: JState, depth: integer) {
    s.pos += 1
    skip_ws(s)
    if s.pos < s.len and (s.text[s.pos] as integer) == 93 then {
        s.pos += 1
        return
    }
    let mutable done = false
    while not done and not s.err {
        skip_ws(s)
        parse_value(s, depth + 1)
        if s.err then { return }
        skip_ws(s)
        if s.pos >= s.len then {
            s.err = true
            return
        }
        let c = s.text[s.pos] as integer
        if c == 44 then {
            s.pos += 1
        } else if c == 93 then {
            s.pos += 1
            done = true
        } else {
            s.err = true
            return
        }
    }
}

function parse_value(mutable s: JState, depth: integer) {
    skip_ws(s)
    if s.err then { return }
    if depth > 1000 or s.pos >= s.len then {
        s.err = true
        return
    }
    let c = s.text[s.pos] as integer
    if c == 123 then {
        parse_object(s, false, depth)
    } else if c == 91 then {
        parse_array(s, depth)
    } else if c == 34 then {
        parse_string(s)
    } else if c == 116 then {
        expect_literal(s, "true")
    } else if c == 102 then {
        expect_literal(s, "false")
    } else if c == 110 then {
        expect_literal(s, "null")
    } else if c == 45 or is_digit(c) then {
        parse_number(s)
    } else {
        s.err = true
    }
}

function main() {
    let mutable path = "/tmp/grace_std_bench/payload.json"
    when os.environment("ICHOR_TELEMETRY_PAYLOAD") is {
        Option.some(value: v) => {
            if v != "" then { path = v }
        }
        Option.none => { }
    }
    let mutable text = ""
    when filesystem.read_text(path) is {
        Result.ok(value: t) => { text = t }
        Result.error(problem: _) => {
            print("payload read error")
            return
        }
    }
    let mutable s = JState(
        text: text, pos: 0, len: text.length(), err: false, count: 0, score_sum: 0,
        num_is_int: false, num_val: 0, nm0: 0, nm1: 0, nm2: 0, nm3: 0, nm4: 0, nlen: 0)
    skip_ws(s)
    if s.pos >= s.len or (s.text[s.pos] as integer) != 91 then {
        print("parse error")
        return
    }
    s.pos += 1
    skip_ws(s)
    if s.pos < s.len and (s.text[s.pos] as integer) == 93 then {
        s.pos += 1
    } else {
        let mutable done = false
        while not done and not s.err {
            skip_ws(s)
            if s.pos < s.len and (s.text[s.pos] as integer) == 123 then {
                parse_object(s, true, 0)
            } else {
                parse_value(s, 0)
            }
            if s.err then {
                done = true
            } else {
                s.count += 1
                skip_ws(s)
                if s.pos >= s.len then {
                    s.err = true
                    done = true
                } else {
                    let c = s.text[s.pos] as integer
                    if c == 44 then {
                        s.pos += 1
                    } else if c == 93 then {
                        s.pos += 1
                        done = true
                    } else {
                        s.err = true
                        done = true
                    }
                }
            }
        }
    }
    skip_ws(s)
    if s.err or s.pos != s.len then {
        print("parse error")
        return
    }
    print(s.score_sum)
}
