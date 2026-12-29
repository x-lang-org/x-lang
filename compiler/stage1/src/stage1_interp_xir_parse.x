// X stage1 pure-X XIR interpreter: textual XIR (dump_program) parser
// (module stage1_interp_xir_parse)
//
// Parses the deterministic text emitted by `stage1_xir.dump_program` and
// `stage1_xir.dump_function` back into a `Stage1XirProgram` so
// `stage1_interp.interp_eval_xir_file(path, gc_kind_name)` can evaluate a
// dumped XIR file without re-lowering source.
//
// The dump grammar includes every one of the 67 `Stage1XirInstr` forms:
//   record NAME #ID / choice NAME #ID / variant NAME #ID
//   constant initialization: <instructions>
//   function NAME(slots=N, params=[t0, t1]): <instructions>
//
// Limitations (properties inherent to the textual dump):
//   - Record field names and choice variant field names are not printed by
//     `dump_program`; parsed metadata carries empty field-name lists.  Index
//     based field access (`field(t, i)` and `typed_field(..., record#id, idx)`)
//     works; member-by-name access (`t.name`) needs the metadata present when
//     lowering from source.
//   - Closure capture counts are inferred from the `closure NAME[...]`
//     instructions (`xcapture_count`), because the dump does not print them.
//   - Long string constants are truncated to 40 bytes plus "..." by the dump
//     (matching stage1_xir_const_string_text).
//
// Public API:
//   stage1_interp_xir_parse_parse(text) -> Result<Stage1XirProgram, string>
//   stage1_interp_xir_parse_parse_instr(text) -> Result<Stage1XirInstr, string>

module stage1_interp_xir_parse

import errors
import stage1_ast
import stage1_xir

// ---------------------------------------------------------------- small string helpers

function stage1_interp_xir_parse_starts_with(s: string, prefix: string) -> boolean {
    if s.length() < prefix.length() then {
        return false
    }
    let mutable i = 0
    while i < prefix.length() {
        if s[i] != prefix[i] then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_interp_xir_parse_index_of_from(s: string, needle: string, start: integer) -> integer {
    let n = s.length()
    let m = needle.length()
    if m == 0 then {
        return start
    }
    let mutable i = start
    while i + m <= n {
        let mutable ok = true
        let mutable j = 0
        while j < m {
            if s[i + j] != needle[j] then {
                ok = false
                break
            }
            j += 1
        }
        if ok then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_interp_xir_parse_trim(s: string) -> string {
    let n = s.length()
    let mutable a = 0
    while a < n and (s[a] == ' ' or s[a] == '\t' or s[a] == '\r') {
        a += 1
    }
    let mutable b = n
    while b > a and (s[b - 1] == ' ' or s[b - 1] == '\t' or s[b - 1] == '\r') {
        b -= 1
    }
    return s[from a until b]
}

function stage1_interp_xir_parse_is_digit(c: character) -> boolean {
    let code: integer = c as integer
    return code >= 48 and code <= 57
}

function stage1_interp_xir_parse_parse_uint(text: string, start: integer) -> (boolean, integer, integer) {
    let n = text.length()
    let mutable i = start
    let mutable acc = 0
    let mutable digits = 0
    while i < n and stage1_interp_xir_parse_is_digit(text[i]) {
        acc = acc * 10 + ((text[i] as integer) - 48)
        digits += 1
        i += 1
    }
    if digits == 0 then {
        return (false, 0, i)
    }
    return (true, acc, i)
}

// Signed decimal int64 text (supports INT64_MIN via negative accumulation).
function stage1_interp_xir_parse_parse_i64(text: string) -> (boolean, integer) {
    let n = text.length()
    let mutable i = 0
    let mutable neg = false
    if i < n and text[i] == '-' then {
        neg = true
        i += 1
    } else if i < n and text[i] == '+' then {
        i += 1
    }
    let floor_div = -922337203685477580
    let mutable acc = 0
    let mutable digits = 0
    let mutable overflow = false
    while i < n and not overflow {
        let ch = text[i] as integer
        if ch < 48 or ch > 57 then {
            return (false, 0)
        }
        let digit = ch - 48
        if acc < floor_div then {
            overflow = true
        } else if acc == floor_div and digit > 8 then {
            overflow = true
        } else {
            acc = acc * 10 - digit
            digits += 1
        }
        i += 1
    }
    if overflow or digits == 0 then {
        return (false, 0)
    }
    if neg then {
        return (true, acc)
    }
    if acc == (-9223372036854775807 - 1) then {
        return (false, 0)
    }
    return (true, -acc)
}

function stage1_interp_xir_parse_hex_digit(c: character) -> integer {
    let code: integer = c as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 97 and code <= 102 then { return code - 97 + 10 }
    if code >= 65 and code <= 70 then { return code - 65 + 10 }
    return -1
}

// Parses an unsigned 64-bit hex literal (with optional 0x prefix) into the
// signed bit pattern, by combining two 32-bit halves so no intermediate
// multiplication overflows.
function stage1_interp_xir_parse_parse_hex64(text: string) -> (boolean, integer) {
    let n = text.length()
    let mutable i = 0
    if n >= 2 and text[0] == '0' and (text[1] == 'x' or text[1] == 'X') then {
        i = 2
    }
    let start = i
    let mutable digits = 0
    while i < n {
        if stage1_interp_xir_parse_hex_digit(text[i]) < 0 then {
            return (false, 0)
        }
        digits += 1
        i += 1
    }
    if digits == 0 or digits > 16 then {
        return (false, 0)
    }
    // Right-align into a 64-bit pair: the last up-to-8 digits form the low
    // word and any leading digits form the high word (so 0x10000000000000,
    // a 14-digit dump, parses as 0x0010000000000000 rather than mis-splitting
    // at digit 8).
    let mutable split = 0
    if digits > 8 then {
        split = digits - 8
    }
    let mutable hi = 0
    let mutable lo = 0
    let mutable k = 0
    while k < digits {
        let d = stage1_interp_xir_parse_hex_digit(text[start + k])
        if k < split then {
            hi = hi * 16 + d
        } else {
            lo = lo * 16 + d
        }
        k += 1
    }
    let bits: integer = (hi << 32) | lo
    return (true, bits)
}

// Parses an XIR slot reference `t<digits>` at `pos`; returns
// (ok, slot, next_pos).
function stage1_interp_xir_parse_parse_slot_at(s: string, pos: integer) -> (boolean, integer, integer) {
    let n = s.length()
    if pos >= n or s[pos] != 't' then {
        return (false, 0, pos)
    }
    let r = stage1_interp_xir_parse_parse_uint(s, pos + 1)
    let (ok, slot, next) = r
    if not ok then {
        return (false, 0, pos)
    }
    return (true, slot, next)
}

// Parses a label reference `L<digits>` at `pos`.
function stage1_interp_xir_parse_parse_label_at(s: string, pos: integer) -> (boolean, integer, integer) {
    let n = s.length()
    if pos >= n or s[pos] != 'L' then {
        return (false, 0, pos)
    }
    let r = stage1_interp_xir_parse_parse_uint(s, pos + 1)
    let (ok, label, next) = r
    if not ok then {
        return (false, 0, pos)
    }
    return (true, label, next)
}

function stage1_interp_xir_parse_slot_list(s: string, start: integer, stop: integer) -> (boolean, [integer]) {
    // Parses "t0, t1, t2" within s[start until stop]; empty allowed.
    // Whitespace around commas is tolerated (dump format uses ", " but
    // hand-written or reformatted XIR may use "," or extra spaces).
    let mutable out: [integer] = []
    let sub = stage1_interp_xir_parse_trim(s[from start until stop])
    let n = sub.length()
    let mutable pos = 0
    while pos < n {
        while pos < n and (sub[pos] == ' ' or sub[pos] == '\t') {
            pos += 1
        }
        if pos >= n then {
            break
        }
        let r = stage1_interp_xir_parse_parse_slot_at(sub, pos)
        let (ok, slot, next) = r
        if not ok then {
            return (false, out)
        }
        out.push(slot)
        pos = next
        while pos < n and (sub[pos] == ' ' or sub[pos] == '\t') {
            pos += 1
        }
        if pos < n then {
            if sub[pos] == ',' then {
                pos += 1
                while pos < n and (sub[pos] == ' ' or sub[pos] == '\t') {
                    pos += 1
                }
                if pos >= n then {
                    return (false, out)
                }
            } else {
                return (false, out)
            }
        }
    }
    return (true, out)
}

// Unescapes an OCaml %S-style string literal starting at `start` (which must
// be a '"'); returns (ok, text, next_pos_after_quote).
function stage1_interp_xir_parse_parse_string_literal(s: string, start: integer) -> (boolean, string, integer) {
    let n = s.length()
    if start >= n or s[start] != '"' then {
        return (false, "", start)
    }
    let mutable out = new_string_builder()
    let mutable i = start + 1
    let mutable done = false
    while i < n and not done {
        let c = s[i]
        if c == '"' then {
            i += 1
            done = true
        } else if c == '\\' then {
            if i + 1 >= n then {
                return (false, "", start)
            }
            let e = s[i + 1]
            if e == 'n' then {
                out.append_char('\n')
                i += 2
            } else if e == 't' then {
                out.append_char('\t')
                i += 2
            } else if e == 'r' then {
                out.append_char('\r')
                i += 2
            } else if e == 'b' then {
                out.append_char('\b')
                i += 2
            } else if e == '"' then {
                out.append_char('"')
                i += 2
            } else if e == '\\' then {
                out.append_char('\\')
                i += 2
            } else if e == ' ' then {
                out.append_char(' ')
                i += 2
            } else if e == '\'' then {
                out.append_char('\'')
                i += 2
            } else if e == 'x' then {
                if i + 3 >= n then {
                    return (false, "", start)
                }
                let hi_d = stage1_interp_xir_parse_hex_digit(s[i + 2])
                let lo_d = stage1_interp_xir_parse_hex_digit(s[i + 3])
                if hi_d < 0 or lo_d < 0 then {
                    return (false, "", start)
                }
                out.append_byte(hi_d * 16 + lo_d)
                i += 4
            } else if e >= '0' and e <= '9' then {
                if i + 3 >= n then {
                    return (false, "", start)
                }
                let d0: integer = (s[i + 1] as integer) - 48
                let d1: integer = (s[i + 2] as integer) - 48
                let d2: integer = (s[i + 3] as integer) - 48
                if d1 < 0 or d1 > 9 or d2 < 0 or d2 > 9 then {
                    return (false, "", start)
                }
                let byte_value = d0 * 100 + d1 * 10 + d2
                if byte_value > 255 then {
                    return (false, "", start)
                }
                out.append_byte(byte_value)
                i += 4
            } else {
                out.append_char(e)
                i += 2
            }
        } else {
            out.append_char(c)
            i += 1
        }
    }
    if not done then {
        return (false, "", start)
    }
    return (true, out.to_string(), i)
}

// Parses a type test text at `pos`; returns (ok, ty, next_pos).
function stage1_interp_xir_parse_parse_typetest_at(s: string, pos: integer) -> (boolean, Stage1XirTypetest, integer) {
    if stage1_interp_xir_parse_starts_with(s[from pos until s.length()], "record#") then {
        let r = stage1_interp_xir_parse_parse_uint(s, pos + 7)
        let (ok, id, next) = r
        if not ok then {
            return (false, Stage1XirTypetest.tt_any, pos)
        }
        return (true, Stage1XirTypetest.tt_record(id: id), next)
    }
    if stage1_interp_xir_parse_starts_with(s[from pos until s.length()], "choice#") then {
        let r = stage1_interp_xir_parse_parse_uint(s, pos + 7)
        let (ok, id, next) = r
        if not ok then {
            return (false, Stage1XirTypetest.tt_any, pos)
        }
        return (true, Stage1XirTypetest.tt_choice(id: id), next)
    }
    let words: [(string, integer)] = [("integer", 1), ("float", 2), ("boolean", 3), ("character", 4), ("string", 5), ("unit", 6), ("none", 7), ("list", 8), ("map", 9), ("tuple", 10), ("any", 11)]
    let mutable i = 0
    while i < words.length() {
        let (w, code) = words[i]
        let rest = s[from pos until s.length()]
        if rest.length() >= w.length() and stage1_interp_xir_parse_starts_with(rest, w) then {
            let after = pos + w.length()
            if after >= s.length() or s[after] == ' ' or s[after] == ')' or s[after] == ',' or s[after] == ']' then {
                return (true, stage1_interp_xir_parse_ty_of_code(code), after)
            }
        }
        i += 1
    }
    return (false, Stage1XirTypetest.tt_any, pos)
}

// Helper choice-free typetest builder.
function stage1_interp_xir_parse_ty_of_code(code: integer) -> Stage1XirTypetest {
    if code == 1 then { return Stage1XirTypetest.tt_integer }
    if code == 2 then { return Stage1XirTypetest.tt_float }
    if code == 3 then { return Stage1XirTypetest.tt_boolean }
    if code == 4 then { return Stage1XirTypetest.tt_character }
    if code == 5 then { return Stage1XirTypetest.tt_string }
    if code == 6 then { return Stage1XirTypetest.tt_unit }
    if code == 7 then { return Stage1XirTypetest.tt_none }
    if code == 8 then { return Stage1XirTypetest.tt_list }
    if code == 9 then { return Stage1XirTypetest.tt_map }
    if code == 10 then { return Stage1XirTypetest.tt_tuple }
    return Stage1XirTypetest.tt_any
}

// Reads a plain name token (up to any of the stop characters) starting at
// pos; returns the name and next pos.
function stage1_interp_xir_parse_read_name_until(s: string, pos: integer, stop_chars: string) -> (string, integer) {
    let n = s.length()
    let mutable i = pos
    while i < n {
        let c = s[i]
        let mutable stop = false
        let mutable k = 0
        while k < stop_chars.length() {
            if stop_chars[k] == c then {
                stop = true
                break
            }
            k += 1
        }
        if stop then {
            break
        }
        i += 1
    }
    return (s[from pos until i], i)
}

// ---------------------------------------------------------------- instruction parser

function stage1_interp_xir_parse_parse_instr(line: string) -> Result<Stage1XirInstr, string> {
    let t = stage1_interp_xir_parse_trim(line)
    let n = t.length()
    if n == 0 then {
        return Result.ok(value: Stage1XirInstr.i_nop)
    }
    // label
    if t[0] == 'L' then {
        let r = stage1_interp_xir_parse_parse_uint(t, 1)
        let (ok, label, next) = r
        if ok and next == n - 1 and t[next] == ':' then {
            return Result.ok(value: Stage1XirInstr.i_label(label: label))
        }
    }
    // jumps/returns/throw statements
    if t == "return" then {
        return Result.ok(value: Stage1XirInstr.i_return(value: Option.none))
    }
    if stage1_interp_xir_parse_starts_with(t, "return ") then {
        let r = stage1_interp_xir_parse_parse_slot_at(t, 7)
        let (ok, slot, next) = r
        if ok and next == n then {
            return Result.ok(value: Stage1XirInstr.i_return(value: Option.some(value: slot)))
        }
    }
    if stage1_interp_xir_parse_starts_with(t, "jump L") then {
        let r = stage1_interp_xir_parse_parse_label_at(t, 5)
        let (ok, label, next) = r
        if ok and next == n then {
            return Result.ok(value: Stage1XirInstr.i_jump(label: label))
        }
    }
    if stage1_interp_xir_parse_starts_with(t, "if not ") then {
        // if not tN jump LK
        let r = stage1_interp_xir_parse_parse_slot_at(t, 7)
        let (ok, slot, next) = r
        if ok and stage1_interp_xir_parse_starts_with(t[from next until n], " jump L") then {
            let rr = stage1_interp_xir_parse_parse_label_at(t, next + 6)
            let (ok2, label, next2) = rr
            if ok2 and next2 == n then {
                return Result.ok(value: Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(src: slot, label: label)))
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(t, "if throw jump L") then {
        let r = stage1_interp_xir_parse_parse_label_at(t, 14)
        let (ok, label, next) = r
        if ok and next == n then {
            return Result.ok(value: Stage1XirInstr.i_jump_if_throw(label: label))
        }
    }
    if stage1_interp_xir_parse_starts_with(t, "if t") then {
        let r = stage1_interp_xir_parse_parse_slot_at(t, 3)
        let (ok, slot, next) = r
        if ok and stage1_interp_xir_parse_starts_with(t[from next until n], " jump L") then {
            let rr = stage1_interp_xir_parse_parse_label_at(t, next + 6)
            let (ok2, label, next2) = rr
            if ok2 and next2 == n then {
                return Result.ok(value: Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(src: slot, label: label)))
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(t, "throw t") then {
        let r = stage1_interp_xir_parse_parse_slot_at(t, 6)
        let (ok, slot, next) = r
        if ok and next == n then {
            return Result.ok(value: Stage1XirInstr.i_throw(src: slot))
        }
    }
    if stage1_interp_xir_parse_starts_with(t, "set_throw t") then {
        let r = stage1_interp_xir_parse_parse_slot_at(t, 10)
        let (ok, slot, next) = r
        if ok and next == n then {
            return Result.ok(value: Stage1XirInstr.i_set_throw(src: slot))
        }
    }
    if t == "clear_throw" then {
        return Result.ok(value: Stage1XirInstr.i_clear_throw)
    }
    if t == "rethrow" then {
        return Result.ok(value: Stage1XirInstr.i_rethrow)
    }
    if t == "nop" then {
        return Result.ok(value: Stage1XirInstr.i_nop)
    }
    if stage1_interp_xir_parse_starts_with(t, "fail ") then {
        let r = stage1_interp_xir_parse_parse_string_literal(t, 5)
        let (ok, msg, next) = r
        if ok and next == n then {
            return Result.ok(value: Stage1XirInstr.i_fail(message: msg))
        }
        return Result.error(problem: "bad fail instruction: " + t)
    }
    if stage1_interp_xir_parse_starts_with(t, "box_set(") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(t, 8)
        let (ok1, box, p1) = r1
        if ok1 and p1 + 1 < n and t[p1] == ',' and t[p1 + 1] == ' ' then {
            let r2 = stage1_interp_xir_parse_parse_slot_at(t, p1 + 2)
            let (ok2, value, p2) = r2
            if ok2 and p2 + 1 == n and t[p2] == ')' then {
                return Result.ok(value: Stage1XirInstr.i_box_set(payload: Stage1XirBoxSet(box: box, value: value)))
            }
        }
        return Result.error(problem: "bad box_set instruction: " + t)
    }
    if stage1_interp_xir_parse_starts_with(t, "channel_send(") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(t, 13)
        let (ok1, ch, p1) = r1
        if ok1 and p1 + 1 < n and t[p1] == ',' and t[p1 + 1] == ' ' then {
            let r2 = stage1_interp_xir_parse_parse_slot_at(t, p1 + 2)
            let (ok2, value, p2) = r2
            if ok2 and p2 + 1 == n and t[p2] == ')' then {
                return Result.ok(value: Stage1XirInstr.i_channel_send(payload: Stage1XirChannelSend(channel: ch, value: value)))
            }
        }
        return Result.error(problem: "bad channel_send instruction: " + t)
    }
    if stage1_interp_xir_parse_starts_with(t, "field(") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(t, 6)
        let (ok1, obj, p1) = r1
        if ok1 and p1 + 1 < n and t[p1] == ',' and t[p1 + 1] == ' ' then {
            let r2 = stage1_interp_xir_parse_parse_uint(t, p1 + 2)
            let (ok2, idx, p2) = r2
            if ok2 and p2 + 4 < n and t[p2] == ')' and t[p2 + 1] == ' ' and t[p2 + 2] == '=' and t[p2 + 3] == ' ' then {
                let r3 = stage1_interp_xir_parse_parse_slot_at(t, p2 + 4)
                let (ok3, value, p3) = r3
                if ok3 and p3 == n then {
                    return Result.ok(value: Stage1XirInstr.i_field_set(payload: Stage1XirFieldSet(obj: obj, index: idx, value: value)))
                }
            }
        }
        return Result.error(problem: "bad field set instruction: " + t)
    }
    if stage1_interp_xir_parse_starts_with(t, "typed_field(") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(t, 12)
        let (ok1, obj, p1) = r1
        if ok1 and p1 + 1 < n and t[p1] == ',' and t[p1 + 1] == ' ' then {
            let (name, p2) = stage1_interp_xir_parse_read_name_until(t, p1 + 2, ",)")
            if p2 + 1 < n and t[p2] == ',' and t[p2 + 1] == ' ' and stage1_interp_xir_parse_starts_with(t[from p2 + 2 until n], "record#") then {
                let r2 = stage1_interp_xir_parse_parse_uint(t, p2 + 2 + 7)
                let (ok2, rid, p3) = r2
                if ok2 and p3 + 1 < n and t[p3] == ',' and t[p3 + 1] == ' ' then {
                    let r3 = stage1_interp_xir_parse_parse_uint(t, p3 + 2)
                    let (ok3, idx, p4) = r3
                    if ok3 and p4 + 4 < n and t[p4] == ')' and t[p4 + 1] == ' ' and t[p4 + 2] == '=' and t[p4 + 3] == ' ' then {
                        let r4 = stage1_interp_xir_parse_parse_slot_at(t, p4 + 4)
                        let (ok4, value, p5) = r4
                        if ok4 and p5 == n then {
                            return Result.ok(value: Stage1XirInstr.i_typed_field_set(payload: Stage1XirTypedFieldSet(obj: obj, name: name, record_id: rid, index: idx, value: value)))
                        }
                    }
                }
            }
        }
        return Result.error(problem: "bad typed_field set instruction: " + t)
    }
    if stage1_interp_xir_parse_starts_with(t, "list[t") then {
        // list[t<obj>][t<idx>] = t<val>
        let r1 = stage1_interp_xir_parse_parse_slot_at(t, 5)
        let (ok1, obj, p1) = r1
        if ok1 and p1 + 4 < n and t[p1] == ']' and t[p1 + 1] == '[' and t[p1 + 2] == 't' then {
            let r2 = stage1_interp_xir_parse_parse_slot_at(t, p1 + 2)
            let (ok2, idx, p2) = r2
            if ok2 and p2 + 5 < n and t[p2] == ']' and t[p2 + 1] == ' ' and t[p2 + 2] == '=' and t[p2 + 3] == ' ' then {
                let r3 = stage1_interp_xir_parse_parse_slot_at(t, p2 + 4)
                let (ok3, value, p3) = r3
                if ok3 and p3 == n then {
                    return Result.ok(value: Stage1XirInstr.i_typed_index_set(payload: Stage1XirTypedIndexSet(obj: obj, index: idx, value: value)))
                }
            }
        }
        return Result.error(problem: "bad list set instruction: " + t)
    }
    if stage1_interp_xir_parse_starts_with(t, "global ") then {
        let eq = stage1_interp_xir_parse_index_of_from(t, " = t", 7)
        if eq > 0 then {
            let gname = t[from 7 until eq]
            let r = stage1_interp_xir_parse_parse_slot_at(t, eq + 3)
            let (ok, src, next) = r
            if ok and next == n then {
                return Result.ok(value: Stage1XirInstr.i_set_global(payload: Stage1XirSetGlobal(name: gname, src: src)))
            }
        }
        return Result.error(problem: "bad global set instruction: " + t)
    }
    // Assignment forms starting with t<digits>: `tN = ...`, `tN[..] = ...`, `tN.member = ...`
    if t[0] == 't' then {
        let r = stage1_interp_xir_parse_parse_slot_at(t, 0)
        let (ok, first, pos) = r
        if ok and pos < n then {
            if t[pos] == '[' then {
                // t<obj>[t<idx>] = t<val>
                let r2 = stage1_interp_xir_parse_parse_slot_at(t, pos + 1)
                let (ok2, idx, p2) = r2
                if ok2 and p2 + 4 < n and t[p2] == ']' and t[p2 + 1] == ' ' and t[p2 + 2] == '=' and t[p2 + 3] == ' ' then {
                    let r3 = stage1_interp_xir_parse_parse_slot_at(t, p2 + 4)
                    let (ok3, value, p3) = r3
                    if ok3 and p3 == n then {
                        return Result.ok(value: Stage1XirInstr.i_index_set(payload: Stage1XirIndexSet(obj: first, index: idx, value: value)))
                    }
                }
                return Result.error(problem: "bad index set instruction: " + t)
            }
            if t[pos] == '.' then {
                let (name, p2) = stage1_interp_xir_parse_read_name_until(t, pos + 1, " ")
                if p2 + 4 < n and t[p2] == ' ' and t[p2 + 1] == '=' and t[p2 + 2] == ' ' then {
                    let r3 = stage1_interp_xir_parse_parse_slot_at(t, p2 + 3)
                    let (ok3, value, p3) = r3
                    if ok3 and p3 == n then {
                        return Result.ok(value: Stage1XirInstr.i_member_set(payload: Stage1XirMemberSet(obj: first, name: name, value: value)))
                    }
                }
                return Result.error(problem: "bad member set instruction: " + t)
            }
            if pos + 3 <= n and t[pos] == ' ' and t[pos + 1] == '=' and t[pos + 2] == ' ' then {
                return stage1_interp_xir_parse_parse_rhs(t, first, pos + 3)
            }
        }
    }
    return Result.error(problem: "unrecognized XIR instruction: " + t)
}

// Parses the right-hand side of `t<dst> = <rhs>` where rhs starts at `pos`.
function stage1_interp_xir_parse_parse_rhs(t: string, dst: integer, pos: integer) -> Result<Stage1XirInstr, string> {
    let n = t.length()
    let rhs = t[from pos until n]
    let rn = rhs.length()
    if rn == 0 then {
        return Result.error(problem: "empty rhs in: " + t)
    }
    if stage1_interp_xir_parse_starts_with(rhs, "int ") then {
        let r = stage1_interp_xir_parse_parse_i64(stage1_interp_xir_parse_trim(rhs[from 4 until rn]))
        let (ok, value) = r
        if ok then {
            return Result.ok(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: dst, value: value)))
        }
        return Result.error(problem: "bad int literal in: " + t)
    }
    if stage1_interp_xir_parse_starts_with(rhs, "float 0x") then {
        let r = stage1_interp_xir_parse_parse_hex64(rhs[from 6 until rn])
        let (ok, bits) = r
        if ok then {
            return Result.ok(value: Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(dst: dst, bits: bits)))
        }
        return Result.error(problem: "bad float bits in: " + t)
    }
    if rhs == "true" then {
        return Result.ok(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: dst, value: true)))
    }
    if rhs == "false" then {
        return Result.ok(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: dst, value: false)))
    }
    if stage1_interp_xir_parse_starts_with(rhs, "char ") then {
        let r = stage1_interp_xir_parse_parse_i64(stage1_interp_xir_parse_trim(rhs[from 5 until rn]))
        let (ok, value) = r
        if ok then {
            return Result.ok(value: Stage1XirInstr.i_const_char(payload: Stage1XirConstChar(dst: dst, value: value)))
        }
        return Result.error(problem: "bad char literal in: " + t)
    }
    if stage1_interp_xir_parse_starts_with(rhs, "string ") then {
        let r = stage1_interp_xir_parse_parse_string_literal(rhs, 7)
        let (ok, text, next) = r
        if ok and next == rn then {
            return Result.ok(value: Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: dst, text: text)))
        }
        return Result.error(problem: "bad string literal in: " + t)
    }
    if rhs == "()" then {
        return Result.ok(value: Stage1XirInstr.i_const_unit(dst: dst))
    }
    if rhs == "none" then {
        return Result.ok(value: Stage1XirInstr.i_const_none(dst: dst))
    }
    if stage1_interp_xir_parse_starts_with(rhs, "not t") or stage1_interp_xir_parse_starts_with(rhs, "~ t") or stage1_interp_xir_parse_starts_with(rhs, "- t") or stage1_interp_xir_parse_starts_with(rhs, "+ t") then {
        let mutable op = rhs[from 0 until 1]
        if op == "n" then {
            op = "not"
        }
        let offset = op.length() + 1
        let r = stage1_interp_xir_parse_parse_slot_at(rhs, offset)
        let (ok, src, next) = r
        if ok and next == rn then {
            return Result.ok(value: Stage1XirInstr.i_unary(payload: Stage1XirUnary(dst: dst, op: op, src: src)))
        }
        return Result.error(problem: "bad unary in: " + t)
    }
    if stage1_interp_xir_parse_starts_with(rhs, "range t") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(rhs, 6)
        let (ok1, a, p1) = r1
        if ok1 then {
            let mutable inclusive = false
            let mutable p2 = -1
            if stage1_interp_xir_parse_starts_with(rhs[from p1 until rn], " until t") then {
                p2 = p1 + 7
                inclusive = false
            } else if stage1_interp_xir_parse_starts_with(rhs[from p1 until rn], " through t") then {
                p2 = p1 + 9
                inclusive = true
            }
            if p2 >= 0 then {
                let r2 = stage1_interp_xir_parse_parse_slot_at(rhs, p2)
                let (ok2, b, p3) = r2
                if ok2 and p3 == rn then {
                    return Result.ok(value: Stage1XirInstr.i_make_range(payload: Stage1XirMakeRange(dst: dst, start: a, stop: b, inclusive: inclusive)))
                }
            }
        }
        return Result.error(problem: "bad range in: " + t)
    }
    if stage1_interp_xir_parse_starts_with(rhs, "string(") then {
        let r = stage1_interp_xir_parse_parse_slot_at(rhs, 7)
        let (ok, src, next) = r
        if ok and next + 1 == rn and rhs[next] == ')' then {
            return Result.ok(value: Stage1XirInstr.i_to_string_value(payload: Stage1XirToStringValue(dst: dst, src: src)))
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "concat t") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(rhs, 7)
        let (ok1, a, p1) = r1
        if ok1 and p1 + 2 < rn and rhs[p1] == ' ' and rhs[p1 + 1] == 't' then {
            let r2 = stage1_interp_xir_parse_parse_slot_at(rhs, p1 + 1)
            let (ok2, b, p2) = r2
            if ok2 and p2 == rn then {
                return Result.ok(value: Stage1XirInstr.i_concat_string(payload: Stage1XirConcatString(dst: dst, left: a, right: b)))
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "list_length t") then {
        let r = stage1_interp_xir_parse_parse_slot_at(rhs, 12)
        let (ok, obj, next) = r
        if ok and next == rn then {
            return Result.ok(value: Stage1XirInstr.i_typed_list_length(payload: Stage1XirTypedListLength(dst: dst, obj: obj)))
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "builder_clear t") then {
        let r = stage1_interp_xir_parse_parse_slot_at(rhs, 14)
        let (ok, obj, next) = r
        if ok and next == rn then {
            return Result.ok(value: Stage1XirInstr.i_typed_builder_clear(payload: Stage1XirTypedBuilderClear(dst: dst, obj: obj)))
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "builder_append_char t") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(rhs, 20)
        let (ok1, obj, p1) = r1
        if ok1 and p1 + 2 < rn and rhs[p1] == ' ' and rhs[p1 + 1] == 't' then {
            let r2 = stage1_interp_xir_parse_parse_slot_at(rhs, p1 + 1)
            let (ok2, value, p2) = r2
            if ok2 and p2 == rn then {
                return Result.ok(value: Stage1XirInstr.i_typed_builder_append_char(payload: Stage1XirTypedBuilderAppendChar(dst: dst, obj: obj, value: value)))
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "builder_to_string t") then {
        let r = stage1_interp_xir_parse_parse_slot_at(rhs, 18)
        let (ok, obj, next) = r
        if ok and next == rn then {
            return Result.ok(value: Stage1XirInstr.i_typed_builder_to_string(payload: Stage1XirTypedBuilderToString(dst: dst, obj: obj)))
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "list[") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(rhs, 5)
        let (ok1, obj, p1) = r1
        if ok1 and p1 + 2 < rn and rhs[p1] == ']' and rhs[p1 + 1] == ' ' and rhs[p1 + 2] == 't' then {
            let r2 = stage1_interp_xir_parse_parse_slot_at(rhs, p1 + 2)
            let (ok2, index, p2) = r2
            if ok2 and p2 == rn then {
                return Result.ok(value: Stage1XirInstr.i_typed_index_get(payload: Stage1XirTypedIndexGet(dst: dst, obj: obj, index: index)))
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "string[") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(rhs, 7)
        let (ok1, obj, p1) = r1
        if ok1 and p1 + 2 < rn and rhs[p1] == ']' and rhs[p1 + 1] == ' ' and rhs[p1 + 2] == 't' then {
            let r2 = stage1_interp_xir_parse_parse_slot_at(rhs, p1 + 2)
            let (ok2, index, p2) = r2
            if ok2 and p2 == rn then {
                return Result.ok(value: Stage1XirInstr.i_typed_string_get(payload: Stage1XirTypedStringGet(dst: dst, obj: obj, index: index)))
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "field(") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(rhs, 6)
        let (ok1, obj, p1) = r1
        if ok1 and p1 + 1 < rn and rhs[p1] == ',' and rhs[p1 + 1] == ' ' then {
            let r2 = stage1_interp_xir_parse_parse_uint(rhs, p1 + 2)
            let (ok2, idx, p2) = r2
            if ok2 and p2 + 1 == rn and rhs[p2] == ')' then {
                return Result.ok(value: Stage1XirInstr.i_field_get(payload: Stage1XirFieldGet(dst: dst, obj: obj, index: idx)))
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "typed_field(") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(rhs, 12)
        let (ok1, obj, p1) = r1
        if ok1 and p1 + 1 < rn and rhs[p1] == ',' and rhs[p1 + 1] == ' ' then {
            let (name, p2) = stage1_interp_xir_parse_read_name_until(rhs, p1 + 2, ",)")
            if p2 + 1 < rn and rhs[p2] == ',' and rhs[p2 + 1] == ' ' and stage1_interp_xir_parse_starts_with(rhs[from p2 + 2 until rn], "record#") then {
                let r2 = stage1_interp_xir_parse_parse_uint(rhs, p2 + 2 + 7)
                let (ok2, rid, p3) = r2
                if ok2 and p3 + 1 < rn and rhs[p3] == ',' and rhs[p3 + 1] == ' ' then {
                    let r3 = stage1_interp_xir_parse_parse_uint(rhs, p3 + 2)
                    let (ok3, idx, p4) = r3
                    if ok3 and p4 + 1 == rn and rhs[p4] == ')' then {
                        return Result.ok(value: Stage1XirInstr.i_typed_field_get(payload: Stage1XirTypedFieldGet(dst: dst, obj: obj, name: name, record_id: rid, index: idx)))
                    }
                }
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "box(") then {
        let r = stage1_interp_xir_parse_parse_slot_at(rhs, 4)
        let (ok, init, next) = r
        if ok and next + 1 == rn and rhs[next] == ')' then {
            return Result.ok(value: Stage1XirInstr.i_box_new(payload: Stage1XirBoxNew(dst: dst, init: init)))
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "box_get(") then {
        let r = stage1_interp_xir_parse_parse_slot_at(rhs, 8)
        let (ok, box, next) = r
        if ok and next + 1 == rn and rhs[next] == ')' then {
            return Result.ok(value: Stage1XirInstr.i_box_get(payload: Stage1XirBoxGet(dst: dst, box: box)))
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "channel_new()") then {
        return Result.ok(value: Stage1XirInstr.i_channel_new(dst: dst))
    }
    if stage1_interp_xir_parse_starts_with(rhs, "channel_receive(") then {
        let r = stage1_interp_xir_parse_parse_slot_at(rhs, 16)
        let (ok, ch, next) = r
        if ok and next + 1 == rn and rhs[next] == ')' then {
            return Result.ok(value: Stage1XirInstr.i_channel_receive(payload: Stage1XirChannelReceive(dst: dst, channel: ch)))
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "iterator(") then {
        let r = stage1_interp_xir_parse_parse_slot_at(rhs, 9)
        let (ok, src, next) = r
        if ok and next + 1 == rn and rhs[next] == ')' then {
            return Result.ok(value: Stage1XirInstr.i_iter_new(payload: Stage1XirIterNew(dst: dst, src: src)))
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "iterate t") then {
        let r1 = stage1_interp_xir_parse_parse_slot_at(rhs, 8)
        let (ok1, iter, p1) = r1
        if ok1 and p1 + 4 < rn and stage1_interp_xir_parse_starts_with(rhs[from p1 until rn], " -> t") then {
            let r2 = stage1_interp_xir_parse_parse_slot_at(rhs, p1 + 4)
            let (ok2, key, p2) = r2
            if ok2 and p2 + 3 < rn and rhs[p2] == ',' and rhs[p2 + 1] == ' ' and rhs[p2 + 2] == 't' then {
                let r3 = stage1_interp_xir_parse_parse_slot_at(rhs, p2 + 2)
                let (ok3, value, p3) = r3
                if ok3 and p3 == rn then {
                    return Result.ok(value: Stage1XirInstr.i_iter_step(payload: Stage1XirIterStep(dst: dst, iter: iter, key: key, value: value)))
                }
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "record#") then {
        let r = stage1_interp_xir_parse_parse_uint(rhs, 7)
        let (ok, rid, p1) = r
        if ok and p1 < rn and rhs[p1] == '(' and rhs[rn - 1] == ')' then {
            let lr = stage1_interp_xir_parse_slot_list(rhs, p1 + 1, rn - 1)
            let (lok, fields) = lr
            if lok then {
                return Result.ok(value: Stage1XirInstr.i_record_new(payload: Stage1XirRecordNew(dst: dst, record_id: rid, fields: fields)))
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "choice?#") then {
        let r = stage1_interp_xir_parse_parse_uint(rhs, 8)
        let (ok, cid, p1) = r
        if ok and p1 < rn and rhs[p1] == '.' then {
            let r2 = stage1_interp_xir_parse_parse_uint(rhs, p1 + 1)
            let (ok2, vid, p2) = r2
            if ok2 and p2 + 2 < rn and rhs[p2] == '(' and rhs[p2 + 1] == 't' then {
                let r3 = stage1_interp_xir_parse_parse_slot_at(rhs, p2 + 1)
                let (ok3, src, p3) = r3
                if ok3 and p3 + 1 == rn and rhs[p3] == ')' then {
                    return Result.ok(value: Stage1XirInstr.i_choice_test(payload: Stage1XirChoiceTest(dst: dst, src: src, choice_id: cid, variant_id: vid)))
                }
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "choice#") then {
        let r = stage1_interp_xir_parse_parse_uint(rhs, 7)
        let (ok, cid, p1) = r
        if ok and p1 < rn and rhs[p1] == '.' then {
            let r2 = stage1_interp_xir_parse_parse_uint(rhs, p1 + 1)
            let (ok2, vid, p2) = r2
            if ok2 and p2 < rn and rhs[p2] == '(' and rhs[rn - 1] == ')' then {
                let lr = stage1_interp_xir_parse_slot_list(rhs, p2 + 1, rn - 1)
                let (lok, fields) = lr
                if lok then {
                    return Result.ok(value: Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(dst: dst, choice_id: cid, variant_id: vid, fields: fields)))
                }
            }
        }
    }
    if stage1_interp_xir_parse_starts_with(rhs, "call_closure t") then {
        let r = stage1_interp_xir_parse_parse_slot_at(rhs, 13)
        let (ok, fn, p1) = r
        if ok and p1 < rn and rhs[p1] == '(' and rhs[rn - 1] == ')' then {
            // parse named or positional args
            let inner = stage1_interp_xir_parse_trim(rhs[from p1 + 1 until rn - 1])
            let mutable cargs: [Stage1XirClosureArg] = []
            let mutable good = true
            if inner.length() > 0 then {
                let parts = stage1_interp_xir_parse_split_commas(inner)
                let mutable i = 0
                while i < parts.length() and good {
                    let part = stage1_interp_xir_parse_trim(parts[i])
                    let colon = stage1_interp_xir_parse_index_of_from(part, ": ", 0)
                    let mutable is_named = false
                    if colon > 0 and part[0] == 't' then {
                        let r0 = stage1_interp_xir_parse_parse_slot_at(part, 0)
                        let (ok0, s0, p0) = r0
                        if ok0 and p0 == colon then {
                            is_named = true
                        }
                    }
                    if is_named then {
                        let nm = part[from 0 until colon]
                        let r2 = stage1_interp_xir_parse_parse_slot_at(part, colon + 2)
                        let (ok2, slot, p2) = r2
                        if ok2 and p2 == part.length() then {
                            cargs.push(Stage1XirClosureArg(arg_name: Option.some(value: nm), slot: slot))
                        } else {
                            good = false
                        }
                    } else {
                        let r2 = stage1_interp_xir_parse_parse_slot_at(part, 0)
                        let (ok2, slot, p2) = r2
                        if ok2 and p2 == part.length() then {
                            cargs.push(Stage1XirClosureArg(arg_name: Option.none, slot: slot))
                        } else {
                            good = false
                        }
                    }
                    i += 1
                }
            }
            if good then {
                return Result.ok(value: Stage1XirInstr.i_call_closure(payload: Stage1XirCallClosure(dst: dst, fn: fn, args: cargs)))
            }
        }
        return Result.error(problem: "bad call_closure in: " + t)
    }
    if stage1_interp_xir_parse_starts_with(rhs, "call ") then {
        let (name, p1) = stage1_interp_xir_parse_read_name_until(rhs, 5, "(")
        if p1 < rn and rhs[p1] == '(' and rhs[rn - 1] == ')' then {
            let lr = stage1_interp_xir_parse_slot_list(rhs, p1 + 1, rn - 1)
            let (lok, args) = lr
            if lok then {
                return Result.ok(value: Stage1XirInstr.i_call(payload: Stage1XirCall(dst: dst, name: name, args: args)))
            }
        }
        return Result.error(problem: "bad call in: " + t)
    }
    if stage1_interp_xir_parse_starts_with(rhs, "closure ") then {
        let (name, p1) = stage1_interp_xir_parse_read_name_until(rhs, 8, "[")
        if p1 < rn and rhs[p1] == '[' and rhs[rn - 1] == ']' then {
            let lr = stage1_interp_xir_parse_slot_list(rhs, p1 + 1, rn - 1)
            let (lok, caps) = lr
            if lok then {
                return Result.ok(value: Stage1XirInstr.i_make_closure(payload: Stage1XirMakeClosure(dst: dst, name: name, captures: caps)))
            }
        }
        return Result.error(problem: "bad closure in: " + t)
    }
    if stage1_interp_xir_parse_starts_with(rhs, "builtin ") then {
        let (name, p1) = stage1_interp_xir_parse_read_name_until(rhs, 8, "(")
        if p1 < rn and rhs[p1] == '(' and rhs[rn - 1] == ')' then {
            let lr = stage1_interp_xir_parse_slot_list(rhs, p1 + 1, rn - 1)
            let (lok, args) = lr
            if lok then {
                return Result.ok(value: Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(dst: dst, name: name, args: args)))
            }
        }
        return Result.error(problem: "bad builtin in: " + t)
    }
    if stage1_interp_xir_parse_starts_with(rhs, "asm ") then {
        let r = stage1_interp_xir_parse_parse_string_literal(rhs, 4)
        let (ok, template, next) = r
        if ok then {
            let mutable pos = next
            while pos < rn and (rhs[pos] == ' ' or rhs[pos] == '\t') {
                pos += 1
            }
            if pos >= rn then {
                let mutable empty_ops: [Stage1XirAsmOperand] = []
                let mutable empty_clob: [string] = []
                return Result.ok(value: Stage1XirInstr.i_inline_asm(payload: Stage1XirInlineAsm(dst: dst, template: template, outputs: empty_ops, inputs: empty_ops, clobbers: empty_clob)))
            }
            let ro = stage1_interp_xir_parse_parse_asm_operands_section(rhs, pos, "outs[")
            let (ok_o, outputs, p1) = ro
            if ok_o then {
                let mutable q1 = p1
                while q1 < rn and (rhs[q1] == ' ' or rhs[q1] == '\t') {
                    q1 += 1
                }
                let ri = stage1_interp_xir_parse_parse_asm_operands_section(rhs, q1, "ins[")
                let (ok_i, inputs, p2) = ri
                if ok_i then {
                    let mutable q2 = p2
                    while q2 < rn and (rhs[q2] == ' ' or rhs[q2] == '\t') {
                        q2 += 1
                    }
                    let rc = stage1_interp_xir_parse_parse_clobbers_section(rhs, q2, "clobbers[")
                    let (ok_c, clobbers, p3) = rc
                    if ok_c and p3 == rn then {
                        return Result.ok(value: Stage1XirInstr.i_inline_asm(payload: Stage1XirInlineAsm(dst: dst, template: template, outputs: outputs, inputs: inputs, clobbers: clobbers)))
                    }
                }
            }
        }
        return Result.error(problem: "bad asm in: " + t)
    }
    if stage1_interp_xir_parse_starts_with(rhs, "global ") then {
        let name = stage1_interp_xir_parse_trim(rhs[from 7 until rn])
        return Result.ok(value: Stage1XirInstr.i_get_global(payload: Stage1XirGetGlobal(dst: dst, name: name)))
    }
    if stage1_interp_xir_parse_starts_with(rhs, "get_thrown") then {
        return Result.ok(value: Stage1XirInstr.i_get_thrown(dst: dst))
    }
    if rhs == "[]" then {
        let mutable empty: [integer] = []
        return Result.ok(value: Stage1XirInstr.i_make_list(payload: Stage1XirMakeList(dst: dst, items: empty)))
    }
    if rn == 2 and rhs[0] == '{' and rhs[1] == '}' then {
        let mutable empty_entries: [Stage1XirMapEntry] = []
        return Result.ok(value: Stage1XirInstr.i_make_map(payload: Stage1XirMakeMap(dst: dst, entries: empty_entries)))
    }
    if stage1_interp_xir_parse_starts_with(rhs, "[t") then {
        if rhs[rn - 1] == ']' then {
            let lr = stage1_interp_xir_parse_slot_list(rhs, 1, rn - 1)
            let (lok, items) = lr
            if lok then {
                return Result.ok(value: Stage1XirInstr.i_make_list(payload: Stage1XirMakeList(dst: dst, items: items)))
            }
        }
        return Result.error(problem: "bad list literal in: " + t)
    }
    if stage1_interp_xir_parse_starts_with(rhs, "{{") and rn >= 4 and rhs[rn - 1] == '}' and rhs[rn - 2] == '}' then {
        let inner = stage1_interp_xir_parse_trim(rhs[from 2 until rn - 2])
        let mutable entries: [Stage1XirMapEntry] = []
        if inner.length() > 0 then {
            let parts = stage1_interp_xir_parse_split_commas(inner)
            let mutable i = 0
            while i < parts.length() {
                let part = stage1_interp_xir_parse_trim(parts[i])
                let colon = stage1_interp_xir_parse_index_of_from(part, ": t", 0)
                if colon <= 0 then {
                    return Result.error(problem: "bad map entry in: " + t)
                }
                let r1 = stage1_interp_xir_parse_parse_slot_at(part, 0)
                let (ok1, key, p1) = r1
                let r2 = stage1_interp_xir_parse_parse_slot_at(part, colon + 2)
                let (ok2, value, p2) = r2
                if ok1 and p1 == colon and ok2 and p2 == part.length() then {
                    entries.push(Stage1XirMapEntry(key: key, value: value))
                } else {
                    return Result.error(problem: "bad map entry in: " + t)
                }
                i += 1
            }
        }
        return Result.ok(value: Stage1XirInstr.i_make_map(payload: Stage1XirMakeMap(dst: dst, entries: entries)))
    }
    if stage1_interp_xir_parse_starts_with(rhs, "(") and rhs[rn - 1] == ')' then {
        let lr = stage1_interp_xir_parse_slot_list(rhs, 1, rn - 1)
        let (lok, items) = lr
        if lok then {
            return Result.ok(value: Stage1XirInstr.i_make_tuple(payload: Stage1XirMakeTuple(dst: dst, items: items)))
        }
    }
    if rhs[0] == 't' then {
        let r = stage1_interp_xir_parse_parse_slot_at(rhs, 0)
        let (ok, src, p1) = r
        if ok then {
            if p1 == rn then {
                return Result.ok(value: Stage1XirInstr.i_move(payload: Stage1XirMove(dst: dst, src: src)))
            }
            // t<src> is <ty> / t<src> as <ty>
            if stage1_interp_xir_parse_starts_with(rhs[from p1 until rn], " is ") then {
                let tr = stage1_interp_xir_parse_parse_typetest_at(rhs, p1 + 4)
                let (tok, ty, tp) = tr
                if tok and tp == rn then {
                    return Result.ok(value: Stage1XirInstr.i_is_type(payload: Stage1XirIsType(dst: dst, src: src, ty: ty)))
                }
            }
            if stage1_interp_xir_parse_starts_with(rhs[from p1 until rn], " as ") then {
                let tr = stage1_interp_xir_parse_parse_typetest_at(rhs, p1 + 4)
                let (tok, ty, tp) = tr
                if tok and tp == rn then {
                    return Result.ok(value: Stage1XirInstr.i_as_type(payload: Stage1XirAsType(dst: dst, src: src, ty: ty)))
                }
            }
            if rhs[p1] == '[' then {
                // index get t<obj>[t<idx>] or slice t<obj>[from tN until tM] / [from tN through tM] / [from tN ] / [until tN]
                if p1 + 1 < rn and rhs[p1 + 1] == 't' then {
                    let r2 = stage1_interp_xir_parse_parse_slot_at(rhs, p1 + 1)
                    let (ok2, idx, p2) = r2
                    if ok2 and p2 + 1 == rn and rhs[p2] == ']' then {
                        return Result.ok(value: Stage1XirInstr.i_index_get(payload: Stage1XirIndexGet(dst: dst, obj: src, index: idx)))
                    }
                }
                // slice
                if rhs[rn - 1] == ']' then {
                    let startv: any = stage1_interp_xir_parse_parse_slice_start(rhs, p1 + 1, rn - 1)
                    let stopv: any = stage1_interp_xir_parse_parse_slice_stop(rhs, p1 + 1, rn - 1)
                    let (sok, skind) = startv
                    let (tok, tkind, stop_slot) = stopv
                    if sok and tok then {
                        return Result.ok(value: Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(dst: dst, obj: src, start: skind, stop: tkind)))
                    }
                }
                return Result.error(problem: "bad index/slice in: " + t)
            }
            if rhs[p1] == '.' then {
                // t<obj>.<member> or t<obj>.<member>(args) or t<obj>.<digits>
                let (name, p2) = stage1_interp_xir_parse_read_name_until(rhs, p1 + 1, "(")
                if p2 == rn then {
                    // tuple get is t<obj>.<integer>; check all digits
                    let mutable all_digits = name.length() > 0
                    let mutable di = 0
                    while di < name.length() {
                        if not stage1_interp_xir_parse_is_digit(name[di]) then {
                            all_digits = false
                            break
                        }
                        di += 1
                    }
                    if all_digits and name.length() > 0 then {
                        let rr = stage1_interp_xir_parse_parse_uint(name, 0)
                        let (tok, idx, tp) = rr
                        if tok then {
                            return Result.ok(value: Stage1XirInstr.i_tuple_get(payload: Stage1XirTupleGet(dst: dst, obj: src, index: idx)))
                        }
                    }
                    return Result.ok(value: Stage1XirInstr.i_member_get(payload: Stage1XirMemberGet(dst: dst, obj: src, name: name)))
                }
                if p2 < rn and rhs[p2] == '(' and rhs[rn - 1] == ')' then {
                    let lr = stage1_interp_xir_parse_slot_list(rhs, p2 + 1, rn - 1)
                    let (lok, args) = lr
                    if lok then {
                        return Result.ok(value: Stage1XirInstr.i_method_call(payload: Stage1XirMethodCall(dst: dst, receiver: src, name: name, args: args)))
                    }
                }
                return Result.error(problem: "bad member/method in: " + t)
            }
            if rhs[p1] == ' ' then {
                // binary op
                let rest = rhs[from p1 + 1 until rn]
                let (op, op_len) = stage1_interp_xir_parse_read_op(rest)
                let mutable slot_pos = op_len
                if slot_pos < rest.length() and rest[slot_pos] == ' ' then {
                    slot_pos += 1
                }
                if op_len > 0 and slot_pos < rest.length() and rest[slot_pos] == 't' then {
                    let r2 = stage1_interp_xir_parse_parse_slot_at(rest, slot_pos)
                    let (ok2, right, p2) = r2
                    if ok2 and p2 == rest.length() then {
                        return Result.ok(value: Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: dst, op: op, left: src, right: right)))
                    }
                }
                return Result.error(problem: "bad binary in: " + t)
            }
        }
    }
    return Result.error(problem: "unrecognized rhs in: " + t)
}

function stage1_interp_xir_parse_read_op(s: string) -> (string, integer) {
    let ops: [string] = ["==", "!=", "<=", ">=", "<<", ">>", "and ", "or ", "in ", "+", "-", "*", "/", "%", "<", ">", "&", "|", "^"]
    let mutable i = 0
    while i < ops.length() {
        let op = ops[i]
        if s.length() >= op.length() and stage1_interp_xir_parse_starts_with(s, op) then {
            let trimmed = stage1_interp_xir_parse_trim(op)
            return (trimmed, trimmed.length())
        }
        i += 1
    }
    return ("", 0)
}

function stage1_interp_xir_parse_split_commas(s: string) -> [string] {
    let mutable out: [string] = []
    let n = s.length()
    let mutable start = 0
    let mutable i = 0
    while i < n {
        if s[i] == ',' then {
            out.push(s[from start until i])
            start = i + 1
            if start < n and s[start] == ' ' then {
                start += 1
            }
        }
        i += 1
    }
    out.push(s[from start until n])
    return out
}

function stage1_interp_xir_parse_parse_asm_operands_section(s: string, pos: integer, key: string) -> (boolean, [Stage1XirAsmOperand], integer) {
    let n = s.length()
    let mutable out: [Stage1XirAsmOperand] = []
    if pos < 0 or pos >= n or not stage1_interp_xir_parse_starts_with(s[from pos until n], key) then {
        return (false, out, pos)
    }
    let start = pos + key.length()
    let end = stage1_interp_xir_parse_index_of_from(s, "]", start)
    if end < 0 then {
        return (false, out, pos)
    }
    let inner = stage1_interp_xir_parse_trim(s[from start until end])
    if inner.length() > 0 then {
        let parts = stage1_interp_xir_parse_split_commas(inner)
        let mutable i = 0
        while i < parts.length() {
            let part = stage1_interp_xir_parse_trim(parts[i])
            // Format: "<operand> t<slot>" where <operand> may contain no space
            // (e.g. "r", "=r"); find the last space-t boundary.
            let mutable sp = -1
            let mutable k = 0
            while k + 1 < part.length() {
                if part[k] == ' ' and part[k + 1] == 't' then {
                    sp = k
                }
                k += 1
            }
            if sp < 0 then {
                return (false, out, pos)
            }
            let opname = stage1_interp_xir_parse_trim(part[from 0 until sp])
            let r = stage1_interp_xir_parse_parse_slot_at(part, sp + 1)
            let (ok, slot, next) = r
            if not ok or next != part.length() then {
                return (false, out, pos)
            }
            out.push(Stage1XirAsmOperand(operand: opname, slot: slot))
            i += 1
        }
    }
    return (true, out, end + 1)
}

function stage1_interp_xir_parse_parse_clobbers_section(s: string, pos: integer, key: string) -> (boolean, [string], integer) {
    let n = s.length()
    let mutable out: [string] = []
    if pos < 0 or pos >= n or not stage1_interp_xir_parse_starts_with(s[from pos until n], key) then {
        return (false, out, pos)
    }
    let start = pos + key.length()
    let end = stage1_interp_xir_parse_index_of_from(s, "]", start)
    if end < 0 then {
        return (false, out, pos)
    }
    let inner = stage1_interp_xir_parse_trim(s[from start until end])
    if inner.length() > 0 then {
        let parts = stage1_interp_xir_parse_split_commas(inner)
        let mutable i = 0
        while i < parts.length() {
            out.push(stage1_interp_xir_parse_trim(parts[i]))
            i += 1
        }
    }
    return (true, out, end + 1)
}

// Parses the slice start portion: "from tN " or "" -> (ok, Stage1XirSliceStart)
function stage1_interp_xir_parse_parse_slice_start(s: string, a: integer, b: integer) -> (boolean, Stage1XirSliceStart) {
    let inner = s[from a until b]
    if inner.length() >= 5 and stage1_interp_xir_parse_starts_with(inner, "from ") then {
        let r = stage1_interp_xir_parse_parse_slot_at(inner, 5)
        let (ok, slot, next) = r
        if ok then {
            return (true, Stage1XirSliceStart.start_slot(slot: slot))
        }
        return (false, Stage1XirSliceStart.start_none)
    }
    return (true, Stage1XirSliceStart.start_none)
}

// Parses the slice stop portion: "until tN", "through tN", or "".
function stage1_interp_xir_parse_parse_slice_stop(s: string, a: integer, b: integer) -> (boolean, Stage1XirSliceStop, integer) {
    let inner = s[from a until b]
    let u = stage1_interp_xir_parse_index_of_from(inner, "until ", 0)
    if u >= 0 then {
        let r = stage1_interp_xir_parse_parse_slot_at(inner, u + 6)
        let (ok, slot, next) = r
        if ok and next == inner.length() then {
            return (true, Stage1XirSliceStop.stop_until(slot: slot), slot)
        }
    }
    let th = stage1_interp_xir_parse_index_of_from(inner, "through ", 0)
    if th >= 0 then {
        let r = stage1_interp_xir_parse_parse_slot_at(inner, th + 8)
        let (ok, slot, next) = r
        if ok and next == inner.length() then {
            return (true, Stage1XirSliceStop.stop_through(slot: slot), slot)
        }
    }
    return (true, Stage1XirSliceStop.stop_none, 0)
}

// ---------------------------------------------------------------- program parser

function stage1_interp_xir_parse_split_lines(text: string) -> [string] {
    let mutable out: [string] = []
    let n = text.length()
    let mutable start = 0
    let mutable i = 0
    while i < n {
        if text[i] == '\n' then {
            out.push(text[from start until i])
            start = i + 1
        }
        i += 1
    }
    if start < n then {
        out.push(text[from start until n])
    }
    return out
}

function stage1_interp_xir_parse_parse_function_header(line: string) -> Result<Stage1XirFunc, string> {
    // line trimmed: function NAME(slots=N, params=[t0, t1]):
    // Whitespace around `=`, `[` and inside the parameter list is tolerated.
    let t = stage1_interp_xir_parse_trim(line)
    if not stage1_interp_xir_parse_starts_with(t, "function ") then {
        return Result.error(problem: "bad function header: " + t)
    }
    let open = stage1_interp_xir_parse_index_of_from(t, "(", 9)
    if open < 0 then {
        return Result.error(problem: "bad function header: " + t)
    }
    let name = stage1_interp_xir_parse_trim(t[from 9 until open])
    if name.length() == 0 then {
        return Result.error(problem: "empty function name: " + t)
    }
    let close = stage1_interp_xir_parse_index_of_from(t, ")", open)
    if close < 0 then {
        return Result.error(problem: "bad function header: " + t)
    }
    let inside = t[from open + 1 until close]
    let slots_pos = stage1_interp_xir_parse_index_of_from(inside, "slots", 0)
    if slots_pos < 0 then {
        return Result.error(problem: "bad slots in: " + t)
    }
    let mutable p = slots_pos + 5
    while p < inside.length() and (inside[p] == ' ' or inside[p] == '\t') {
        p += 1
    }
    if p >= inside.length() or inside[p] != '=' then {
        return Result.error(problem: "bad slots in: " + t)
    }
    p += 1
    while p < inside.length() and (inside[p] == ' ' or inside[p] == '\t') {
        p += 1
    }
    let r = stage1_interp_xir_parse_parse_uint(inside, p)
    let (ok, nslots, p1) = r
    if not ok then {
        return Result.error(problem: "bad slots in: " + t)
    }
    let ps = stage1_interp_xir_parse_index_of_from(inside, "params", p1)
    if ps < 0 then {
        return Result.error(problem: "bad params in: " + t)
    }
    let mutable q = ps + 6
    while q < inside.length() and (inside[q] == ' ' or inside[q] == '\t') {
        q += 1
    }
    if q >= inside.length() or inside[q] != '=' then {
        return Result.error(problem: "bad params in: " + t)
    }
    q += 1
    while q < inside.length() and (inside[q] == ' ' or inside[q] == '\t') {
        q += 1
    }
    if q >= inside.length() or inside[q] != '[' then {
        return Result.error(problem: "bad params in: " + t)
    }
    let pend = stage1_interp_xir_parse_index_of_from(inside, "]", q + 1)
    if pend < 0 then {
        return Result.error(problem: "bad params in: " + t)
    }
    let lr = stage1_interp_xir_parse_slot_list(inside, q + 1, pend)
    let (lok, params) = lr
    if not lok then {
        return Result.error(problem: "bad param list in: " + t)
    }
    let mutable kinds: [Stage1XirScalarKind] = []
    let mutable ki = 0
    while ki < nslots {
        kinds.push(Stage1XirScalarKind.sk_unknown)
        ki += 1
    }
    let mutable pnames: [string] = []
    let mutable pi = 0
    while pi < params.length() {
        pnames.push("arg" + string(pi))
        pi += 1
    }
    let mutable body: [Stage1XirInstr] = []
    return Result.ok(value: Stage1XirFunc(
        xname: name,
        xparams: params,
        xnslots: nslots,
        xbody: body,
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: kinds,
        xret_kind: Stage1XirScalarKind.sk_unknown,
        xcapture_count: 0,
        xparam_names: pnames,
        xnaked: false))
}

function stage1_interp_xir_parse_parse(text: string) -> Result<Stage1XirProgram, string> {
    let mutable source = text
    if source.length() > 0 and (source[0] as integer) == 65279 then {
        // Strip a leading UTF-8 BOM (U+FEFF).
        source = source[from 1 until source.length()]
    }
    if stage1_interp_xir_parse_trim(source).length() == 0 then {
        return Result.error(problem: "empty XIR text")
    }
    let lines = stage1_interp_xir_parse_split_lines(source)
    let mutable records: [Stage1XirRecordMeta] = []
    let mutable choices: [Stage1XirChoiceMeta] = []
    let mutable functions: [Stage1XirFunc] = []
    let mutable init_body: [Stage1XirInstr] = []
    let mutable init_slots = 1
    let mutable cur_choice = -1
    let mutable state = 0
    // capture counts inferred from closure instructions: name -> count
    let mutable cap_counts: {string: integer} = {}
    let mutable li = 0
    while li < lines.length() {
        let trimmed = stage1_interp_xir_parse_trim(lines[li])
        if trimmed.length() == 0 or stage1_interp_xir_parse_starts_with(trimmed, "//") or stage1_interp_xir_parse_starts_with(trimmed, "#") then {
            li += 1
            continue
        }
        if state != 2 and stage1_interp_xir_parse_starts_with(trimmed, "record ") then {
            // record NAME #ID
            let hash = stage1_interp_xir_parse_index_of_from(trimmed, " #", 7)
            if hash < 0 then {
                return Result.error(problem: "line " + string(li + 1) + ": bad record line: " + trimmed)
            }
            let rname = stage1_interp_xir_parse_trim(trimmed[from 7 until hash])
            let rr = stage1_interp_xir_parse_parse_uint(trimmed, hash + 2)
            let (ok, rid, _) = rr
            if not ok then {
                return Result.error(problem: "line " + string(li + 1) + ": bad record id: " + trimmed)
            }
            let mutable empty_fields: [string] = []
            records.push(Stage1XirRecordMeta(rm_name: rname, rm_id: rid, rm_fields: empty_fields))
            cur_choice = -1
            li += 1
            continue
        }
        if state != 2 and stage1_interp_xir_parse_starts_with(trimmed, "choice ") then {
            let hash = stage1_interp_xir_parse_index_of_from(trimmed, " #", 7)
            if hash < 0 then {
                return Result.error(problem: "line " + string(li + 1) + ": bad choice line: " + trimmed)
            }
            let cname = stage1_interp_xir_parse_trim(trimmed[from 7 until hash])
            let rr = stage1_interp_xir_parse_parse_uint(trimmed, hash + 2)
            let (ok, cid, _) = rr
            if not ok then {
                return Result.error(problem: "line " + string(li + 1) + ": bad choice id: " + trimmed)
            }
            let mutable variants: [Stage1XirVariantMeta] = []
            choices.push(Stage1XirChoiceMeta(cm_name: cname, cm_id: cid, cm_variants: variants))
            cur_choice = choices.length() - 1
            li += 1
            continue
        }
        if state != 2 and stage1_interp_xir_parse_starts_with(trimmed, "variant ") and cur_choice >= 0 then {
            let hash = stage1_interp_xir_parse_index_of_from(trimmed, " #", 8)
            if hash < 0 then {
                return Result.error(problem: "line " + string(li + 1) + ": bad variant line: " + trimmed)
            }
            let vname = stage1_interp_xir_parse_trim(trimmed[from 8 until hash])
            let rr = stage1_interp_xir_parse_parse_uint(trimmed, hash + 2)
            let (ok, vid, _) = rr
            if not ok then {
                return Result.error(problem: "line " + string(li + 1) + ": bad variant id: " + trimmed)
            }
            let mutable empty_fields: [string] = []
            let cm = choices[cur_choice]
            let mutable vs = cm.cm_variants
            vs.push(Stage1XirVariantMeta(vm_name: vname, vm_id: vid, vm_fields: empty_fields))
            choices[cur_choice] = Stage1XirChoiceMeta(cm_name: cm.cm_name, cm_id: cm.cm_id, cm_variants: vs)
            li += 1
            continue
        }
        if trimmed == "constant initialization:" then {
            state = 1
            cur_choice = -1
            li += 1
            continue
        }
        if stage1_interp_xir_parse_starts_with(trimmed, "function ") then {
            when stage1_interp_xir_parse_parse_function_header(lines[li]) is {
                Result.ok(value: fn) => {
                    functions.push(fn)
                    state = 2
                }
                Result.error(problem: e) => { return Result.error(problem: "line " + string(li + 1) + ": " + e) }
            }
            li += 1
            continue
        }
        // instruction line
        when stage1_interp_xir_parse_parse_instr(lines[li]) is {
            Result.ok(value: instr) => {
                if state == 1 then {
                    init_body.push(instr)
                    // track max dst slot for init_slots
                    let mutable d = stage1_interp_xir_parse_instr_dst_max(instr, -1)
                    if d + 1 > init_slots then {
                        init_slots = d + 1
                    }
                } else if state == 2 and functions.length() > 0 then {
                    let fi = functions.length() - 1
                    let fn = functions[fi]
                    let mutable body = fn.xbody
                    body.push(instr)
                    functions[fi] = Stage1XirFunc(
                        xname: fn.xname,
                        xparams: fn.xparams,
                        xnslots: fn.xnslots,
                        xbody: body,
                        xpos: fn.xpos,
                        xslot_kinds: fn.xslot_kinds,
                        xret_kind: fn.xret_kind,
                        xcapture_count: fn.xcapture_count,
                        xparam_names: fn.xparam_names,
                        xnaked: fn.xnaked)
                    when instr is {
                        Stage1XirInstr.i_make_closure(payload: p) => {
                            if p.name in cap_counts then {
                                // keep the maximum
                                let prev = cap_counts[p.name]
                                if p.captures.length() > prev then {
                                    cap_counts[p.name] = p.captures.length()
                                }
                            } else {
                                cap_counts[p.name] = p.captures.length()
                            }
                        }
                        _ => { }
                    }
                } else {
                    return Result.error(problem: "line " + string(li + 1) + ": instruction outside a function: " + trimmed)
                }
            }
            Result.error(problem: e) => { return Result.error(problem: "line " + string(li + 1) + ": " + e) }
        }
        li += 1
    }
    // Apply inferred capture counts and rebuild xparam_names.  Also make
    // sure `xnslots` covers every instruction dst slot the dump references.
    let mutable fi2 = 0
    while fi2 < functions.length() {
        let fn = functions[fi2]
        let mutable max_dst = fn.xnslots - 1
        let mutable bi = 0
        while bi < fn.xbody.length() {
            let d = stage1_interp_xir_parse_instr_dst_max(fn.xbody[bi], max_dst)
            if d > max_dst then { max_dst = d }
            bi += 1
        }
        let mutable ns = fn.xnslots
        if max_dst + 1 > ns then { ns = max_dst + 1 }
        let mutable cc = 0
        if fn.xname in cap_counts then {
            cc = cap_counts[fn.xname]
        }
        let mutable pnames: [string] = []
        let nuser = fn.xparams.length() - cc
        let mutable ui = 0
        while ui < nuser {
            pnames.push("arg" + string(ui))
            ui += 1
        }
        functions[fi2] = Stage1XirFunc(
            xname: fn.xname,
            xparams: fn.xparams,
            xnslots: ns,
            xbody: fn.xbody,
            xpos: fn.xpos,
            xslot_kinds: fn.xslot_kinds,
            xret_kind: fn.xret_kind,
            xcapture_count: cc,
            xparam_names: pnames,
            xnaked: fn.xnaked)
        fi2 += 1
    }
    let mutable globals: [string] = []
    let mutable global_kinds: [Stage1XirScalarKind] = []
    let mutable global_asm: [string] = []
    return Result.ok(value: Stage1XirProgram(
        functions: functions,
        globals: globals,
        global_kinds: global_kinds,
        init_slots: init_slots,
        init_body: init_body,
        records: records,
        choices: choices,
        global_asm: global_asm,
        main_name: "main"))
}

// Returns the highest dst slot referenced by an instruction (for init_slots).
function stage1_interp_xir_parse_instr_dst_max(instr: Stage1XirInstr, current: integer) -> integer {
    let mutable m = current
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_const_float_bits(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_const_bool(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_const_char(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_const_string(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_const_unit(dst: d) => { if d > m then { m = d } }
        Stage1XirInstr.i_const_none(dst: d) => { if d > m then { m = d } }
        Stage1XirInstr.i_move(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_unary(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_binary(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_make_range(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_is_type(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_as_type(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_to_string_value(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_concat_string(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_make_list(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_make_map(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_make_tuple(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_index_get(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_typed_index_get(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_typed_string_get(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_typed_list_length(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_slice_get(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_field_get(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_typed_field_get(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_member_get(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_record_new(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_choice_new(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_choice_test(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_tuple_get(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_call(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_call_closure(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_make_closure(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_box_new(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_box_get(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_channel_new(dst: d) => { if d > m then { m = d } }
        Stage1XirInstr.i_channel_receive(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_builtin(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_method_call(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_iter_new(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_iter_step(payload: p) => {
            if p.dst > m then { m = p.dst }
            if p.key > m then { m = p.key }
            if p.value > m then { m = p.value }
        }
        Stage1XirInstr.i_get_global(payload: p) => { if p.dst > m then { m = p.dst } }
        Stage1XirInstr.i_get_thrown(dst: d) => { if d > m then { m = d } }
        _ => { }
    }
    return m
}
