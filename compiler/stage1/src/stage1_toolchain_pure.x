// X stage1 self-hosting compiler: pure-X internal toolchain engine
// (module stage1_toolchain_pure)
//
// Pure-X mirror of compiler/lib/xcli_toolchain_pure.ml.  Translates a
// documented subset of C, Go, Zig and Rust source text into X source and
// compiles that X source in-process through the stage1 driver and native
// backend (stage1_driver_lower_source + stage1_backend_api_compile_xir_to_native).
// No external compiler/toolchain process is ever spawned: the only child
// process is the user program itself for run/test/bench.

module stage1_toolchain_pure

import bytes
import filesystem
import io
import os
import parse
import sort
import strings
import stage1_driver
import stage1_interp
import stage1_backend_api
import stage1_native_obj
import stage1_toolchain_obj
import stage1_toolchain_util
import stage1_xir

// ---------------------------------------------------------------- errors

choice StpErr {
    stp_error(message: string),
}

function stp_fail(message: string) {
    throw StpErr.stp_error(message: message)
}

function stp_catch_text(err: StpErr) -> string {
    when err is {
        StpErr.stp_error(message: m) => { return m }
    }
    return "unknown error"
}

// ---------------------------------------------------------------- X prelude

constant STP_PRELUDE_PRINT_INT: string = `function __x_tc_print_int(n: integer) {
    let mutable x = n
    if x < 0 then {
        write_string("-")
        x = 0 - x
    }
    if x == 0 then {
        write_string("0")
        return
    }
    let mutable v = x
    let mutable d = 1
    while v / (d * 10) > 0 {
        d = d * 10
    }
    while d > 0 {
        let r = v / d
        v = v - r * d
        if r == 0 then { write_string("0") } else if r == 1 then { write_string("1") } else if r == 2 then { write_string("2") } else if r == 3 then { write_string("3") } else if r == 4 then { write_string("4") } else if r == 5 then { write_string("5") } else if r == 6 then { write_string("6") } else if r == 7 then { write_string("7") } else if r == 8 then { write_string("8") } else { write_string("9") }
        d = d / 10
    }
}
`

constant STP_PRELUDE_PRINT_BOOL: string = `function __x_tc_print_bool(b: boolean) {
    if b then { write_string("true") } else { write_string("false") }
}
`

constant STP_PRELUDE_INT_STR: string = `function __x_tc_int_str(n: integer) -> string {
    let mutable x = n
    let mutable prefix = ""
    if x < 0 then {
        prefix = "-"
        x = 0 - x
    }
    if x == 0 then {
        return prefix + "0"
    }
    let mutable d = 1
    while x / (d * 10) > 0 {
        d = d * 10
    }
    let mutable out = prefix
    let mutable v = x
    while d > 0 {
        let r = v / d
        v = v - r * d
        if r == 0 then { out = out + "0" } else if r == 1 then { out = out + "1" } else if r == 2 then { out = out + "2" } else if r == 3 then { out = out + "3" } else if r == 4 then { out = out + "4" } else if r == 5 then { out = out + "5" } else if r == 6 then { out = out + "6" } else if r == 7 then { out = out + "7" } else if r == 8 then { out = out + "8" } else { out = out + "9" }
        d = d / 10
    }
    return out
}
`

constant STP_PRELUDE_BOOL_STR: string = `function __x_tc_bool_str(b: boolean) -> string {
    if b then { return "true" }
    return "false"
}
`

function stp_prelude_for(used: [string]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < used.length() {
        let name = used[i]
        if name == "print_int" then {
            out.append(STP_PRELUDE_PRINT_INT)
        } else if name == "print_bool" then {
            out.append(STP_PRELUDE_PRINT_BOOL)
        } else if name == "int_str" then {
            out.append(STP_PRELUDE_INT_STR)
        } else if name == "bool_str" then {
            out.append(STP_PRELUDE_BOOL_STR)
        }
        i += 1
    }
    return out.to_string()
}

function stp_prelude_all() -> string {
    return STP_PRELUDE_PRINT_INT + STP_PRELUDE_PRINT_BOOL + STP_PRELUDE_INT_STR + STP_PRELUDE_BOOL_STR
}

// ---------------------------------------------------------------- small helpers

function stp_in_list(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stp_list_index(items: [string], value: string) -> integer {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return i
        }
        i += 1
    }
    return -1
}

function stp_substr(s: string, start: integer, length: integer) -> string {
    let n = s.length()
    let mutable a = start
    let mutable b = start + length
    if a < 0 then { a = 0 }
    if b > n then { b = n }
    if a >= b then {
        return ""
    }
    return s[from a until b]
}

function stp_starts_with(text: string, prefix: string) -> boolean {
    return strings.starts_with(text, prefix)
}

function stp_ends_with(text: string, suffix: string) -> boolean {
    return strings.ends_with(text, suffix)
}

function stp_contains(text: string, needle: string) -> boolean {
    return strings.contains(text, needle)
}

function stp_trim(text: string) -> string {
    return strings.trim(text)
}

function stp_int_to_string(n: integer) -> string {
    return string(n)
}

function stp_parse_int_text(text: string) -> integer {
    let mutable value = 0
    let mutable i = 0
    let mutable neg = false
    if text.length() > 0 and text[0] == '-' then {
        neg = true
        i = 1
    }
    while i < text.length() {
        let code = text[i] as integer
        if code >= 48 and code <= 57 then {
            value = value * 10 + (code - 48)
        }
        i += 1
    }
    if neg then {
        return 0 - value
    }
    return value
}

function stp_escape_x_string(s: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < s.length() {
        let c = s[i]
        let code = c as integer
        if code == 92 then {
            out.append("\\\\")
        } else if code == 34 then {
            out.append("\\\"")
        } else if code == 10 then {
            out.append("\\n")
        } else if code == 13 then {
            out.append("\\r")
        } else if code == 9 then {
            out.append("\\t")
        } else if code == 123 then {
            out.append("{{{{")
        } else if code == 125 then {
            out.append("}}}}")
        } else if code < 32 then {
            out.append("\\x")
            let digits = "0123456789abcdef"
            out.append_char(digits[(code >> 4) & 15])
            out.append_char(digits[code & 15])
        } else {
            out.append_char(c)
        }
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- tokenizer

record StpToken {
    stp_tk_kind: string,
    stp_tk_text: string,
    stp_tk_line: integer,
}

record StpEsc {
    stp_esc_text: string,
    stp_esc_next: integer,
}

function stp_is_ident_start(c: character) -> boolean {
    let code = c as integer
    return (code >= 97 and code <= 122) or (code >= 65 and code <= 90) or code == 95
}

function stp_is_ident_char(c: character) -> boolean {
    let code = c as integer
    return stp_is_ident_start(c) or (code >= 48 and code <= 57)
}

function stp_is_digit(c: character) -> boolean {
    let code = c as integer
    return code >= 48 and code <= 57
}

function stp_hex_val(c: character) -> integer {
    let code = c as integer
    if code >= 48 and code <= 57 then {
        return code - 48
    }
    if code >= 97 and code <= 102 then {
        return code - 87
    }
    if code >= 65 and code <= 70 then {
        return code - 55
    }
    return -1
}

function stp_read_escape(src: string, i: integer) -> StpEsc {
    let n = src.length()
    if i >= n then {
        stp_fail("incomplete escape sequence")
    }
    let c = src[i]
    let code = c as integer
    if code == 110 then {
        return StpEsc(stp_esc_text: "\n", stp_esc_next: i + 1)
    } else if code == 114 then {
        return StpEsc(stp_esc_text: "\r", stp_esc_next: i + 1)
    } else if code == 116 then {
        return StpEsc(stp_esc_text: "\t", stp_esc_next: i + 1)
    } else if code == 92 then {
        return StpEsc(stp_esc_text: "\\", stp_esc_next: i + 1)
    } else if code == 34 then {
        return StpEsc(stp_esc_text: "\"", stp_esc_next: i + 1)
    } else if code == 39 then {
        return StpEsc(stp_esc_text: "'", stp_esc_next: i + 1)
    } else if code == 48 then {
        return StpEsc(stp_esc_text: "\0", stp_esc_next: i + 1)
    } else if code == 120 then {
        if i + 2 >= n then {
            stp_fail("incomplete \\x escape")
        }
        let h1 = stp_hex_val(src[i + 1])
        let h2 = stp_hex_val(src[i + 2])
        if h1 < 0 or h2 < 0 then {
            stp_fail("invalid \\x escape")
        }
        let mutable b = new_string_builder()
        b.append_char(((h1 << 4) | h2) as character)
        return StpEsc(stp_esc_text: b.to_string(), stp_esc_next: i + 3)
    } else if code == 117 or code == 85 then {
        let mutable len = 8
        if code == 117 then {
            len = 4
        }
        if i + len >= n then {
            stp_fail("incomplete unicode escape")
        }
        let mutable cp = 0
        let mutable k = 1
        while k <= len {
            let h = stp_hex_val(src[i + k])
            if h < 0 then {
                stp_fail("invalid unicode escape")
            }
            cp = (cp << 4) | h
            k += 1
        }
        let mutable b = new_string_builder()
        b.append_char(cp as character)
        return StpEsc(stp_esc_text: b.to_string(), stp_esc_next: i + len + 1)
    }
    let mutable b2 = new_string_builder()
    b2.append_char(c)
    return StpEsc(stp_esc_text: b2.to_string(), stp_esc_next: i + 1)
}

// ---------------------------------------------------------------- C preprocessor
//
// Documented-subset C preprocessor for `x cc`: object-like and function-like
// `#define` macros, `#undef`, `-DNAME` / `-DNAME=VAL`, `-UNAME`, `-I` include
// directories, `#include "file"` / `#include <file>`, and conditional
// compilation (`#ifdef` / `#ifndef` / `#if` / `#elif` / `#else` / `#endif`).
// Mirrors compiler/lib/xcli_toolchain_pure.ml.

record StpPpMacro {
    stp_pm_name: string,
    stp_pm_is_func: boolean,
    stp_pm_params: [string],
    stp_pm_body: string,
}

record StpPpState {
    stp_pp_macros: [StpPpMacro],
    stp_pp_depth: integer,
}

record StpPpTok {
    stp_pt_text: string,
    stp_pt_hide: [string],
}

record StpPpEval {
    stp_pe_toks: [string],
    stp_pe_pos: integer,
}

record StpPpCond {
    stp_pc_parent: boolean,
    stp_pc_taken: boolean,
    stp_pc_active: boolean,
}

function stp_pp_sub(s: string, start: integer, length: integer) -> string {
    if length <= 0 then {
        return ""
    }
    if start < 0 then {
        return stp_substr(s, 0, length)
    }
    if start >= s.length() then {
        return ""
    }
    if start + length > s.length() then {
        return stp_substr(s, start, s.length() - start)
    }
    return stp_substr(s, start, length)
}

function stp_pp_is_ident_start(c: character) -> boolean {
    let code = c as integer
    return (code >= 97 and code <= 122) or (code >= 65 and code <= 90) or code == 95
}

function stp_pp_is_ident_char(c: character) -> boolean {
    if stp_pp_is_ident_start(c) then {
        return true
    }
    let code = c as integer
    return code >= 48 and code <= 57
}

function stp_pp_is_digit(c: character) -> boolean {
    let code = c as integer
    return code >= 48 and code <= 57
}

function stp_pp_is_space(c: character) -> boolean {
    let code = c as integer
    return code == 32 or code == 9 or code == 13 or code == 10 or code == 12 or code == 11
}

function stp_pp_tok_is_ws(t: string) -> boolean {
    if t.length() == 0 then {
        return false
    }
    return stp_pp_is_space(t[0])
}

function stp_pp_tok_is_ident(t: string) -> boolean {
    if t.length() == 0 then {
        return false
    }
    if not stp_pp_is_ident_start(t[0]) then {
        return false
    }
    let mutable i = 1
    while i < t.length() {
        if not stp_pp_is_ident_char(t[i]) then {
            return false
        }
        i += 1
    }
    return true
}

function stp_pp_lex(text: string) -> [string] {
    let n = text.length()
    let mutable out: [string] = []
    let mutable i = 0
    while i < n {
        let c = text[i]
        if stp_pp_is_space(c) then {
            let s = i
            while i < n and stp_pp_is_space(text[i]) {
                i += 1
            }
            out.push(stp_pp_sub(text, s, i - s))
        } else if stp_pp_is_ident_start(c) then {
            let s = i
            while i < n and stp_pp_is_ident_char(text[i]) {
                i += 1
            }
            out.push(stp_pp_sub(text, s, i - s))
        } else if stp_pp_is_digit(c) or (c == '.' and i + 1 < n and stp_pp_is_digit(text[i + 1])) then {
            let s = i
            let mutable go = true
            while go and i < n {
                let ch = text[i]
                if stp_pp_is_ident_char(ch) or ch == '.' then {
                    i += 1
                } else if (ch == '+' or ch == '-') and i > s and (text[i - 1] == 'e' or text[i - 1] == 'E' or text[i - 1] == 'p' or text[i - 1] == 'P') then {
                    i += 1
                } else {
                    go = false
                }
            }
            out.push(stp_pp_sub(text, s, i - s))
        } else if c == '"' then {
            let s = i
            i += 1
            let mutable go = true
            while go and i < n {
                if text[i] == '\\' and i + 1 < n then {
                    i += 2
                } else if text[i] == '"' then {
                    i += 1
                    go = false
                } else {
                    i += 1
                }
            }
            out.push(stp_pp_sub(text, s, i - s))
        } else if c == '\'' then {
            let s = i
            i += 1
            let mutable go = true
            while go and i < n {
                if text[i] == '\\' and i + 1 < n then {
                    i += 2
                } else if text[i] == '\'' then {
                    i += 1
                    go = false
                } else {
                    i += 1
                }
            }
            out.push(stp_pp_sub(text, s, i - s))
        } else if c == '/' and i + 1 < n and text[i + 1] == '/' then {
            let s = i
            while i < n and text[i] != '\n' {
                i += 1
            }
            out.push(stp_pp_sub(text, s, i - s))
        } else if c == '/' and i + 1 < n and text[i + 1] == '*' then {
            let s = i
            i += 2
            while i + 1 < n and not (text[i] == '*' and text[i + 1] == '/') {
                i += 1
            }
            if i + 1 < n then {
                i += 2
            } else {
                i = n
            }
            out.push(stp_pp_sub(text, s, i - s))
        } else {
            let mutable three = ""
            if i + 2 < n then {
                three = stp_pp_sub(text, i, 3)
            }
            let mutable two = ""
            if i + 1 < n then {
                two = stp_pp_sub(text, i, 2)
            }
            if three == "<<=" or three == ">>=" then {
                out.push(three)
                i += 3
            } else if stp_in_list(["==", "!=", "<=", ">=", "&&", "||", "<<", ">>", "++", "--", "->", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "##"], two) then {
                out.push(two)
                i += 2
            } else {
                out.push(stp_pp_sub(text, i, 1))
                i += 1
            }
        }
    }
    return out
}

function stp_pp_macro_index(mutable st: StpPpState, name: string) -> integer {
    let mutable i = 0
    while i < st.stp_pp_macros.length() {
        if st.stp_pp_macros[i].stp_pm_name == name then {
            return i
        }
        i += 1
    }
    return -1
}

function stp_pp_define(mutable st: StpPpState, name: string, is_func: boolean, params: [string], body: string) {
    let m = StpPpMacro(stp_pm_name: name, stp_pm_is_func: is_func, stp_pm_params: params, stp_pm_body: body)
    let mutable out: [StpPpMacro] = []
    let mutable i = 0
    while i < st.stp_pp_macros.length() {
        if st.stp_pp_macros[i].stp_pm_name != name then {
            out.push(st.stp_pp_macros[i])
        }
        i += 1
    }
    out.push(m)
    st.stp_pp_macros = out
}

function stp_pp_undef(mutable st: StpPpState, name: string) {
    let mutable out: [StpPpMacro] = []
    let mutable i = 0
    while i < st.stp_pp_macros.length() {
        if st.stp_pp_macros[i].stp_pm_name != name then {
            out.push(st.stp_pp_macros[i])
        }
        i += 1
    }
    st.stp_pp_macros = out
}

function stp_pp_parse_define_spec(mutable st: StpPpState, raw_spec: string, default_one: boolean) {
    let spec = strings.trim(raw_spec)
    let n = spec.length()
    if n > 0 and stp_pp_is_ident_start(spec[0]) then {
        let mutable i = 0
        while i < n and stp_pp_is_ident_char(spec[i]) {
            i += 1
        }
        let name = stp_pp_sub(spec, 0, i)
        if i < n and spec[i] == '(' then {
            let mutable j = i + 1
            let mutable depth = 0
            let mutable close = -1
            while j < n and close < 0 {
                let ch = spec[j]
                if ch == '(' then {
                    depth += 1
                } else if ch == ')' then {
                    if depth == 0 then {
                        close = j
                    } else {
                        depth -= 1
                    }
                }
                j += 1
            }
            let mutable k = n
            if close >= 0 then {
                k = close
            }
            let params_text = stp_pp_sub(spec, i + 1, k - i - 1)
            let parts = strings.split(params_text, ",")
            let mutable params: [string] = []
            let mutable pi = 0
            while pi < parts.length() {
                let pt = strings.trim(parts[pi])
                if pt != "" then {
                    params.push(pt)
                }
                pi += 1
            }
            let mutable body = ""
            if k < n then {
                body = strings.trim(stp_pp_sub(spec, k + 1, n - k - 1))
            }
            stp_pp_define(st, name, true, params, body)
        } else {
            let mutable rs = i
            while rs < n and (spec[rs] == ' ' or spec[rs] == '\t') {
                rs += 1
            }
            let mutable body = ""
            if rs < n and spec[rs] == '=' then {
                body = strings.trim(stp_pp_sub(spec, rs + 1, n - rs - 1))
            } else if rs < n then {
                body = strings.trim(stp_pp_sub(spec, rs, n - rs))
            }
            if body == "" and default_one then {
                body = "1"
            }
            stp_pp_define(st, name, false, [], body)
        }
    }
}

function stp_pp_join(toks: [string]) -> string {
    let mutable b = new_string_builder()
    let mutable i = 0
    while i < toks.length() {
        b.append(toks[i])
        i += 1
    }
    return b.to_string()
}

function stp_pp_to_toks(toks: [string], hide: [string]) -> [StpPpTok] {
    let mutable out: [StpPpTok] = []
    let mutable i = 0
    while i < toks.length() {
        out.push(StpPpTok(stp_pt_text: toks[i], stp_pt_hide: hide))
        i += 1
    }
    return out
}

function stp_pp_hide_add(hide: [string], name: string) -> [string] {
    let mutable out: [string] = [name]
    let mutable i = 0
    while i < hide.length() {
        out.push(hide[i])
        i += 1
    }
    return out
}

function stp_pp_replace_range(q: [StpPpTok], start: integer, stop: integer, repl: [StpPpTok]) -> [StpPpTok] {
    let mutable out: [StpPpTok] = []
    let mutable i = 0
    while i < start {
        out.push(q[i])
        i += 1
    }
    i = 0
    while i < repl.length() {
        out.push(repl[i])
        i += 1
    }
    i = stop
    while i < q.length() {
        out.push(q[i])
        i += 1
    }
    return out
}

function stp_pp_expand_text(mutable st: StpPpState, text: string) -> string {
    let q = stp_pp_to_toks(stp_pp_lex(text), [])
    return stp_pp_join(stp_pp_expand_queue(st, q, []))
}

function stp_pp_expand_tokens_str(mutable st: StpPpState, toks: [string]) -> string {
    let q = stp_pp_to_toks(toks, [])
    return stp_pp_join(stp_pp_expand_queue(st, q, []))
}

function stp_pp_expand_queue(mutable st: StpPpState, q0: [StpPpTok], out0: [string]) -> [string] {
    let mutable toks = q0
    let mutable out = out0
    let mutable idx = 0
    while idx < toks.length() {
        let tok = toks[idx]
        let t = tok.stp_pt_text
        if stp_pp_tok_is_ident(t) and not stp_in_list(tok.stp_pt_hide, t) then {
            let mi = stp_pp_macro_index(st, t)
            if mi >= 0 then {
                let m = st.stp_pp_macros[mi]
                let hide2 = stp_pp_hide_add(tok.stp_pt_hide, t)
                let mutable mut_substituted = false
                if not m.stp_pm_is_func then {
                    let body_tokens = stp_pp_lex(m.stp_pm_body)
                    let repl = stp_pp_to_toks(body_tokens, hide2)
                    toks = stp_pp_replace_range(toks, idx, idx + 1, repl)
                    mut_substituted = true
                } else {
                    let mutable j = idx + 1
                    while j < toks.length() and stp_pp_tok_is_ws(toks[j].stp_pt_text) {
                        j += 1
                    }
                    if j < toks.length() and toks[j].stp_pt_text == "(" then {
                        let mutable depth = 0
                        let mutable k = j + 1
                        let mutable close = -1
                        let mutable args: [string] = []
                        let mutable cur = new_string_builder()
                        while k < toks.length() and close < 0 {
                            let tk = toks[k].stp_pt_text
                            if tk == "(" or tk == "[" or tk == "{{" then {
                                depth += 1
                                cur.append(tk)
                            } else if tk == ")" then {
                                if depth == 0 then {
                                    args.push(strings.trim(cur.to_string()))
                                    close = k
                                } else {
                                    depth -= 1
                                    cur.append(tk)
                                }
                            } else if tk == "," and depth == 0 then {
                                args.push(strings.trim(cur.to_string()))
                                cur = new_string_builder()
                            } else {
                                cur.append(tk)
                            }
                            k += 1
                        }
                        if close >= 0 then {
                            let mutable ok = false
                            if m.stp_pm_params.length() == 0 and (args.length() == 0 or (args.length() == 1 and args[0] == "")) then {
                                ok = true
                                args = []
                            } else if args.length() == m.stp_pm_params.length() then {
                                ok = true
                            }
                            if ok then {
                                let mutable expanded: [string] = []
                                let mutable ai = 0
                                while ai < args.length() {
                                    expanded.push(stp_pp_expand_text(st, args[ai]))
                                    ai += 1
                                }
                                let body_tokens = stp_pp_lex(m.stp_pm_body)
                                let mutable repl: [StpPpTok] = []
                                let mutable bi = 0
                                while bi < body_tokens.length() {
                                    let bt = body_tokens[bi]
                                    let mutable done_one = false
                                    if stp_pp_tok_is_ident(bt) then {
                                        let mutable pi = 0
                                        while pi < m.stp_pm_params.length() and not done_one {
                                            if m.stp_pm_params[pi] == bt then {
                                                let atoks = stp_pp_lex(expanded[pi])
                                                let mutable qi = 0
                                                while qi < atoks.length() {
                                                    repl.push(StpPpTok(stp_pt_text: atoks[qi], stp_pt_hide: hide2))
                                                    qi += 1
                                                }
                                                done_one = true
                                            }
                                            pi += 1
                                        }
                                    }
                                    if not done_one then {
                                        repl.push(StpPpTok(stp_pt_text: bt, stp_pt_hide: hide2))
                                    }
                                    bi += 1
                                }
                                toks = stp_pp_replace_range(toks, idx, close + 1, repl)
                                mut_substituted = true
                            }
                        }
                    }
                }
                if not mut_substituted then {
                    out.push(t)
                    idx += 1
                }
            } else {
                out.push(t)
                idx += 1
            }
        } else {
            out.push(t)
            idx += 1
        }
    }
    return out
}

function stp_pp_digit_val(c: character) -> integer {
    let code = c as integer
    if code >= 48 and code <= 57 then {
        return code - 48
    }
    if code >= 97 and code <= 102 then {
        return code - 87
    }
    if code >= 65 and code <= 70 then {
        return code - 55
    }
    return -1
}

function stp_pp_parse_int_literal(s: string) -> integer {
    let n = s.length()
    let mutable i = 0
    let mutable base = 10
    if n >= 2 and s[0] == '0' and (s[1] == 'x' or s[1] == 'X') then {
        base = 16
        i = 2
    } else if n >= 2 and s[0] == '0' and (s[1] == 'b' or s[1] == 'B') then {
        base = 2
        i = 2
    } else if n >= 2 and s[0] == '0' then {
        base = 8
        i = 1
    }
    let mutable v = 0
    while i < n {
        let d = stp_pp_digit_val(s[i])
        if d >= 0 and d < base then {
            v = v * base + d
        }
        i += 1
    }
    return v
}

function stp_pp_char_literal_value(s: string) -> integer {
    let n = s.length()
    if n < 2 then {
        return 0
    }
    if s[1] == '\\' and n >= 3 then {
        let c = s[2]
        if c == 'n' then { return 10 }
        if c == 'r' then { return 13 }
        if c == 't' then { return 9 }
        if c == '0' then { return 0 }
        if c == '\\' then { return 92 }
        if c == '\'' then { return 39 }
        if c == '"' then { return 34 }
        if c == 'x' then {
            let mutable v = 0
            let mutable i = 3
            while i < n - 1 {
                let d = stp_pp_digit_val(s[i])
                if d >= 0 then {
                    v = v * 16 + d
                }
                i += 1
            }
            return v
        }
        return c as integer
    }
    return s[1] as integer
}

function stp_pp_if_prepare(mutable st: StpPpState, expr: string) -> [string] {
    let raw = stp_pp_lex(expr)
    let mutable filtered: [string] = []
    let mutable i = 0
    while i < raw.length() {
        if not stp_pp_tok_is_ws(raw[i]) then {
            filtered.push(raw[i])
        }
        i += 1
    }
    let mutable toks1: [string] = []
    i = 0
    while i < filtered.length() {
        let t = filtered[i]
        if t == "defined" then {
            let mutable name = ""
            let mutable consumed = 1
            if i + 3 < filtered.length() and filtered[i + 1] == "(" and filtered[i + 3] == ")" then {
                name = filtered[i + 2]
                consumed = 4
            } else if i + 1 < filtered.length() and stp_pp_tok_is_ident(filtered[i + 1]) then {
                name = filtered[i + 1]
                consumed = 2
            }
            if stp_pp_macro_index(st, name) >= 0 then {
                toks1.push("1")
            } else {
                toks1.push("0")
            }
            i += consumed
        } else {
            toks1.push(t)
            i += 1
        }
    }
    let expanded = stp_pp_expand_tokens_str(st, toks1)
    let raw2 = stp_pp_lex(expanded)
    let mutable toks2: [string] = []
    i = 0
    while i < raw2.length() {
        if not stp_pp_tok_is_ws(raw2[i]) then {
            toks2.push(raw2[i])
        }
        i += 1
    }
    return toks2
}

function stp_pp_eval_peek(mutable ev: StpPpEval) -> string {
    if ev.stp_pe_pos < ev.stp_pe_toks.length() then {
        return ev.stp_pe_toks[ev.stp_pe_pos]
    }
    return ""
}

function stp_pp_eval_advance(mutable ev: StpPpEval) {
    if ev.stp_pe_pos < ev.stp_pe_toks.length() then {
        ev.stp_pe_pos += 1
    }
}

function stp_pp_eval_primary(mutable ev: StpPpEval) -> integer {
    let t = stp_pp_eval_peek(ev)
    if t == "(" then {
        stp_pp_eval_advance(ev)
        let v = stp_pp_eval_or(ev)
        if stp_pp_eval_peek(ev) == ")" then {
            stp_pp_eval_advance(ev)
        }
        return v
    }
    if t == "" then {
        return 0
    }
    if stp_pp_is_digit(t[0]) then {
        stp_pp_eval_advance(ev)
        return stp_pp_parse_int_literal(t)
    }
    if t[0] == '\'' then {
        stp_pp_eval_advance(ev)
        return stp_pp_char_literal_value(t)
    }
    stp_pp_eval_advance(ev)
    return 0
}

function stp_pp_eval_unary(mutable ev: StpPpEval) -> integer {
    let t = stp_pp_eval_peek(ev)
    if t == "!" then {
        stp_pp_eval_advance(ev)
        let v = stp_pp_eval_unary(ev)
        if v == 0 then {
            return 1
        }
        return 0
    }
    if t == "~" then {
        stp_pp_eval_advance(ev)
        let v = stp_pp_eval_unary(ev)
        return v ^ (-1)
    }
    if t == "-" then {
        stp_pp_eval_advance(ev)
        return 0 - stp_pp_eval_unary(ev)
    }
    if t == "+" then {
        stp_pp_eval_advance(ev)
        return stp_pp_eval_unary(ev)
    }
    return stp_pp_eval_primary(ev)
}

function stp_pp_eval_mul(mutable ev: StpPpEval) -> integer {
    let mutable v = stp_pp_eval_unary(ev)
    let mutable go = true
    while go {
        let t = stp_pp_eval_peek(ev)
        if t == "*" or t == "/" or t == "%" then {
            stp_pp_eval_advance(ev)
            let r = stp_pp_eval_unary(ev)
            if t == "*" then {
                v = v * r
            } else if t == "/" then {
                if r == 0 then { v = 0 } else { v = v / r }
            } else {
                if r == 0 then { v = 0 } else { v = v % r }
            }
        } else {
            go = false
        }
    }
    return v
}

function stp_pp_eval_add(mutable ev: StpPpEval) -> integer {
    let mutable v = stp_pp_eval_mul(ev)
    let mutable go = true
    while go {
        let t = stp_pp_eval_peek(ev)
        if t == "+" or t == "-" then {
            stp_pp_eval_advance(ev)
            let r = stp_pp_eval_mul(ev)
            if t == "+" then {
                v = v + r
            } else {
                v = v - r
            }
        } else {
            go = false
        }
    }
    return v
}

function stp_pp_eval_shift(mutable ev: StpPpEval) -> integer {
    let mutable v = stp_pp_eval_add(ev)
    let mutable go = true
    while go {
        let t = stp_pp_eval_peek(ev)
        if t == "<<" or t == ">>" then {
            stp_pp_eval_advance(ev)
            let r = stp_pp_eval_add(ev)
            if t == "<<" then {
                v = v << r
            } else {
                v = v >> r
            }
        } else {
            go = false
        }
    }
    return v
}

function stp_pp_eval_rel(mutable ev: StpPpEval) -> integer {
    let mutable v = stp_pp_eval_shift(ev)
    let mutable go = true
    while go {
        let t = stp_pp_eval_peek(ev)
        if t == "<" or t == "<=" or t == ">" or t == ">=" then {
            stp_pp_eval_advance(ev)
            let r = stp_pp_eval_shift(ev)
            let mutable c = false
            if t == "<" then { c = v < r }
            else if t == "<=" then { c = v <= r }
            else if t == ">" then { c = v > r }
            else { c = v >= r }
            if c then { v = 1 } else { v = 0 }
        } else {
            go = false
        }
    }
    return v
}

function stp_pp_eval_eq(mutable ev: StpPpEval) -> integer {
    let mutable v = stp_pp_eval_rel(ev)
    let mutable go = true
    while go {
        let t = stp_pp_eval_peek(ev)
        if t == "==" or t == "!=" then {
            stp_pp_eval_advance(ev)
            let r = stp_pp_eval_rel(ev)
            let eq = v == r
            if t == "==" then {
                if eq then { v = 1 } else { v = 0 }
            } else {
                if eq then { v = 0 } else { v = 1 }
            }
        } else {
            go = false
        }
    }
    return v
}

function stp_pp_eval_bitand(mutable ev: StpPpEval) -> integer {
    let mutable v = stp_pp_eval_eq(ev)
    while stp_pp_eval_peek(ev) == "&" {
        stp_pp_eval_advance(ev)
        v = v & stp_pp_eval_eq(ev)
    }
    return v
}

function stp_pp_eval_bitxor(mutable ev: StpPpEval) -> integer {
    let mutable v = stp_pp_eval_bitand(ev)
    while stp_pp_eval_peek(ev) == "^" {
        stp_pp_eval_advance(ev)
        v = v ^ stp_pp_eval_bitand(ev)
    }
    return v
}

function stp_pp_eval_bitor(mutable ev: StpPpEval) -> integer {
    let mutable v = stp_pp_eval_bitxor(ev)
    while stp_pp_eval_peek(ev) == "|" {
        stp_pp_eval_advance(ev)
        v = v | stp_pp_eval_bitxor(ev)
    }
    return v
}

function stp_pp_eval_and(mutable ev: StpPpEval) -> integer {
    let mutable v = stp_pp_eval_bitor(ev)
    while stp_pp_eval_peek(ev) == "&&" {
        stp_pp_eval_advance(ev)
        let r = stp_pp_eval_bitor(ev)
        if v != 0 and r != 0 then { v = 1 } else { v = 0 }
    }
    return v
}

function stp_pp_eval_or(mutable ev: StpPpEval) -> integer {
    let mutable v = stp_pp_eval_and(ev)
    while stp_pp_eval_peek(ev) == "||" {
        stp_pp_eval_advance(ev)
        let r = stp_pp_eval_and(ev)
        if v != 0 or r != 0 then { v = 1 } else { v = 0 }
    }
    return v
}

function stp_pp_eval_expr(mutable st: StpPpState, expr_text: string) -> boolean {
    let toks = stp_pp_if_prepare(st, expr_text)
    let mutable ev = StpPpEval(stp_pe_toks: toks, stp_pe_pos: 0)
    let v = stp_pp_eval_or(ev)
    return v != 0
}

function stp_pp_dirname(path: string) -> string {
    let mutable last = -1
    let mutable i = 0
    while i < path.length() {
        let c = path[i]
        if c == '/' or c == '\\' then {
            last = i
        }
        i += 1
    }
    if last < 0 then {
        return ""
    }
    return stp_pp_sub(path, 0, last)
}

function stp_pp_load_include(mutable st: StpPpState, include_dirs: [string], filepath: string, rest: string, mutable out: StringBuilder) {
    let n = rest.length()
    if n >= 2 and rest[0] == '"' then {
        let mutable q = 1
        while q < n and rest[q] != '"' {
            q += 1
        }
        if q < n then {
            let p = stp_pp_sub(rest, 1, q - 1)
            let mutable found = ""
            let dir = stp_pp_dirname(filepath)
            if dir != "" then {
                let cand = dir + "/" + p
                if filesystem.is_file(cand) then {
                    found = cand
                }
            }
            if found == "" and filesystem.is_file(p) then {
                found = p
            }
            let mutable di = 0
            while found == "" and di < include_dirs.length() {
                let cand = include_dirs[di] + "/" + p
                if filesystem.is_file(cand) then {
                    found = cand
                }
                di += 1
            }
            if found != "" then {
                when stp_read_text(found) is {
                    Result.ok(value: sub) => {
                        out.append(stp_pp_process_file(st, include_dirs, found, sub))
                    }
                    Result.error(problem: _) => { }
                }
            }
        }
    } else if n >= 2 and rest[0] == '<' then {
        let mutable q = 1
        while q < n and rest[q] != '>' {
            q += 1
        }
        if q < n then {
            let p = stp_pp_sub(rest, 1, q - 1)
            let mutable found = ""
            let mutable di = 0
            while found == "" and di < include_dirs.length() {
                let cand = include_dirs[di] + "/" + p
                if filesystem.is_file(cand) then {
                    found = cand
                }
                di += 1
            }
            if found != "" then {
                when stp_read_text(found) is {
                    Result.ok(value: sub) => {
                        out.append(stp_pp_process_file(st, include_dirs, found, sub))
                    }
                    Result.error(problem: _) => { }
                }
            }
        }
    }
}

function stp_pp_process_file(mutable st: StpPpState, include_dirs: [string], filepath: string, text: string) -> string {
    let mutable out = new_string_builder()
    if st.stp_pp_depth > 32 then {
        return ""
    }
    st.stp_pp_depth += 1
    let mutable conds: [StpPpCond] = []
    let lines = strings.split(text, "\n")
    let nlines = lines.length()
    let mutable li = 0
    while li < nlines {
        let mutable line = lines[li]
        if line.length() > 0 and line[line.length() - 1] == '\r' then {
            line = stp_pp_sub(line, 0, line.length() - 1)
        }
        while line.length() > 0 and line[line.length() - 1] == '\\' and li + 1 < nlines {
            let mutable nxt = lines[li + 1]
            if nxt.length() > 0 and nxt[nxt.length() - 1] == '\r' then {
                nxt = stp_pp_sub(nxt, 0, nxt.length() - 1)
            }
            line = stp_pp_sub(line, 0, line.length() - 1) + nxt
            li += 1
        }
        let trimmed = strings.trim(line)
        if trimmed.length() > 0 and trimmed[0] == '#' then {
            let s = strings.trim(stp_pp_sub(trimmed, 1, trimmed.length() - 1))
            let sn = s.length()
            let mutable j = 0
            while j < sn and stp_pp_is_ident_char(s[j]) {
                j += 1
            }
            let word = stp_pp_sub(s, 0, j)
            let rest = strings.trim(stp_pp_sub(s, j, sn - j))
            let mutable active_now = true
            if conds.length() > 0 then {
                active_now = conds[conds.length() - 1].stp_pc_active
            }
            if word == "define" then {
                if active_now then {
                    stp_pp_parse_define_spec(st, rest, false)
                }
            } else if word == "undef" then {
                if active_now then {
                    let mutable k = 0
                    while k < rest.length() and stp_pp_is_ident_char(rest[k]) {
                        k += 1
                    }
                    if k > 0 then {
                        stp_pp_undef(st, stp_pp_sub(rest, 0, k))
                    }
                }
            } else if word == "ifdef" or word == "ifndef" then {
                let parent = active_now
                let name = strings.trim(rest)
                let isdef = stp_pp_macro_index(st, name) >= 0
                let mutable cond = isdef
                if word == "ifndef" then {
                    cond = not isdef
                }
                let c = StpPpCond(stp_pc_parent: parent, stp_pc_taken: parent and cond, stp_pc_active: parent and cond)
                conds.push(c)
            } else if word == "if" then {
                let parent = active_now
                let mutable cond = false
                if parent then {
                    cond = stp_pp_eval_expr(st, rest)
                }
                let c = StpPpCond(stp_pc_parent: parent, stp_pc_taken: parent and cond, stp_pc_active: parent and cond)
                conds.push(c)
            } else if word == "elif" then {
                if conds.length() > 0 then {
                    let mutable c = conds[conds.length() - 1]
                    if c.stp_pc_parent and not c.stp_pc_taken then {
                        let v = stp_pp_eval_expr(st, rest)
                        c.stp_pc_taken = v
                        c.stp_pc_active = v
                    } else {
                        c.stp_pc_active = false
                    }
                }
            } else if word == "else" then {
                if conds.length() > 0 then {
                    let mutable c = conds[conds.length() - 1]
                    c.stp_pc_active = c.stp_pc_parent and not c.stp_pc_taken
                    c.stp_pc_taken = true
                }
            } else if word == "endif" then {
                if conds.length() > 0 then {
                    let mutable kept: [StpPpCond] = []
                    let mutable ci = 0
                    while ci + 1 < conds.length() {
                        kept.push(conds[ci])
                        ci += 1
                    }
                    conds = kept
                }
            } else if word == "include" then {
                if active_now then {
                    stp_pp_load_include(st, include_dirs, filepath, rest, out)
                }
            }
            out.append("\n")
        } else {
            let mutable mut_active = true
            if conds.length() > 0 then {
                mut_active = conds[conds.length() - 1].stp_pc_active
            }
            if mut_active then {
                out.append(stp_pp_expand_text(st, line))
            }
            out.append("\n")
        }
        li += 1
    }
    st.stp_pp_depth -= 1
    return out.to_string()
}

function stp_preprocess_c(defines: [string], undefs: [string], include_dirs: [string], filepath: string, src: string) -> string {
    let mutable st = StpPpState(stp_pp_macros: [], stp_pp_depth: 0)
    let mutable i = 0
    while i < defines.length() {
        stp_pp_parse_define_spec(st, defines[i], true)
        i += 1
    }
    i = 0
    while i < undefs.length() {
        stp_pp_undef(st, strings.trim(undefs[i]))
        i += 1
    }
    return stp_pp_process_file(st, include_dirs, filepath, src)
}

function stp_strip_c_preproc(src: string) -> string {
    return stp_preprocess_c([], [], [], "", src)
}

function stp_digit_valid(c: character, base: integer) -> boolean {
    let v = stp_hex_val(c)
    if v < 0 then {
        return false
    }
    return v < base
}

function stp_token_can_end(kind: string, text: string) -> boolean {
    if kind == "id" or kind == "int" or kind == "str" or kind == "char" then {
        return true
    }
    if kind == "sym" and (text == ")" or text == "]" or text == "}}" or text == "++" or text == "--") then {
        return true
    }
    return false
}

function stp_tokenize(dialect: string, raw_src: string) -> [StpToken] {
    let mutable src = raw_src
    if dialect == "c" then {
        src = stp_strip_c_preproc(raw_src)
    }
    let n = src.length()
    let mutable toks: [StpToken] = []
    let mutable i = 0
    let mutable line = 1
    let mutable paren = 0
    let mutable can_end = false
    while i < n {
        let c = src[i]
        let code = c as integer
        if code == 10 then {
            if dialect == "go" and paren <= 0 and can_end then {
                toks.push(StpToken(stp_tk_kind: "sym", stp_tk_text: ";", stp_tk_line: line))
                can_end = false
            }
            line += 1
            i += 1
        } else if code == 32 or code == 9 or code == 13 then {
            i += 1
        } else if c == '/' and i + 1 < n and src[i + 1] == '/' then {
            while i < n and src[i] != '\n' {
                i += 1
            }
        } else if c == '/' and i + 1 < n and src[i + 1] == '*' then {
            i += 2
            let mutable closed = false
            while i + 1 < n and not closed {
                if src[i] == '*' and src[i + 1] == '/' then {
                    i += 2
                    closed = true
                } else {
                    if src[i] == '\n' then {
                        line += 1
                    }
                    i += 1
                }
            }
            if not closed then {
                stp_fail("unterminated block comment")
            }
        } else if c == '"' then {
            i += 1
            let mutable b = new_string_builder()
            let mutable done_str = false
            while i < n and not done_str {
                let sc = src[i]
                if sc == '"' then {
                    i += 1
                    done_str = true
                } else if sc == '\n' then {
                    stp_fail("newline in string literal")
                } else if sc == '\\' then {
                    let esc = stp_read_escape(src, i + 1)
                    b.append(esc.stp_esc_text)
                    i = esc.stp_esc_next
                } else {
                    b.append_char(sc)
                    i += 1
                }
            }
            if not done_str then {
                stp_fail("unterminated string literal")
            }
            toks.push(StpToken(stp_tk_kind: "str", stp_tk_text: b.to_string(), stp_tk_line: line))
            can_end = true
        } else if c == '`' and dialect == "go" then {
            i += 1
            let mutable b = new_string_builder()
            let mutable done_raw = false
            while i < n and not done_raw {
                let sc = src[i]
                if sc == '`' then {
                    i += 1
                    done_raw = true
                } else {
                    if sc == '\n' then {
                        line += 1
                    }
                    b.append_char(sc)
                    i += 1
                }
            }
            if not done_raw then {
                stp_fail("unterminated raw string literal")
            }
            toks.push(StpToken(stp_tk_kind: "str", stp_tk_text: b.to_string(), stp_tk_line: line))
            can_end = true
        } else if c == '\'' then {
            i += 1
            let mutable cp = 0
            if i < n and src[i] == '\\' then {
                let esc = stp_read_escape(src, i + 1)
                i = esc.stp_esc_next
                if esc.stp_esc_text.length() > 0 then {
                    cp = esc.stp_esc_text[0] as integer
                }
            } else {
                if i >= n then {
                    stp_fail("unterminated character literal")
                }
                cp = src[i] as integer
                i += 1
            }
            while i < n and src[i] != '\'' {
                i += 1
            }
            if i >= n then {
                stp_fail("unterminated character literal")
            }
            i += 1
            toks.push(StpToken(stp_tk_kind: "char", stp_tk_text: string(cp), stp_tk_line: line))
            can_end = true
        } else if stp_is_digit(c) then {
            let mutable base = 10
            let mutable value = 0
            let mutable is_hex = false
            let mutable is_bin = false
            let mutable is_oct = false
            if code == 48 and i + 1 < n then {
                let nc = src[i + 1]
                if nc == 'x' or nc == 'X' then {
                    is_hex = true
                    base = 16
                    i += 2
                } else if nc == 'b' or nc == 'B' then {
                    is_bin = true
                    base = 2
                    i += 2
                } else if nc == 'o' or nc == 'O' then {
                    is_oct = true
                    base = 8
                    i += 2
                }
            }
            let mutable reading = true
            while i < n and reading {
                let dc = src[i]
                if dc == '_' then {
                    i += 1
                } else if stp_digit_valid(dc, base) then {
                    value = value * base + stp_hex_val(dc)
                    i += 1
                } else {
                    reading = false
                }
            }
            while i < n and stp_is_ident_char(src[i]) {
                i += 1
            }
            if not is_hex and not is_bin and not is_oct and i < n and src[i] == '.' and i + 1 < n and stp_is_digit(src[i + 1]) then {
                stp_fail("floating-point literals are not supported by the pure-X frontend")
            }
            toks.push(StpToken(stp_tk_kind: "int", stp_tk_text: string(value), stp_tk_line: line))
            can_end = true
        } else if stp_is_ident_start(c) then {
            let start = i
            while i < n and stp_is_ident_char(src[i]) {
                i += 1
            }
            let name = stp_substr(src, start, i - start)
            toks.push(StpToken(stp_tk_kind: "id", stp_tk_text: name, stp_tk_line: line))
            can_end = true
        } else {
            let mutable three = ""
            if i + 2 < n then {
                three = stp_substr(src, i, 3)
            }
            let mutable two = ""
            if i + 1 < n then {
                two = stp_substr(src, i, 2)
            }
            let mutable op = ""
            if stp_in_list(["<<=", ">>=", "..."], three) then {
                op = three
            } else if stp_in_list(["==", "!=", "<=", ">=", "&&", "||", "++", "--", "+=", "-=", "*=", "/=", "%=", "->", "=>", "::", "..", "<<", ">>", ":="], two) then {
                op = two
            } else if strings.contains_char("+-*/%<>=&|^~.,:;()[]{{}}!?@#", c) then {
                op = stp_substr(src, i, 1)
            } else {
                stp_fail("unsupported character `" + stp_substr(src, i, 1) + "`")
            }
            i += op.length()
            toks.push(StpToken(stp_tk_kind: "sym", stp_tk_text: op, stp_tk_line: line))
            if op == "(" or op == "[" then {
                paren += 1
            } else if op == ")" or op == "]" then {
                paren -= 1
            }
            can_end = stp_token_can_end("sym", op)
        }
    }
    if dialect == "go" and can_end then {
        toks.push(StpToken(stp_tk_kind: "sym", stp_tk_text: ";", stp_tk_line: line))
    }
    toks.push(StpToken(stp_tk_kind: "sym", stp_tk_text: "<eof>", stp_tk_line: line))
    return toks
}

// ---------------------------------------------------------------- AST

record StpExpr {
    stp_expr_kind: StpExprKind,
}

choice StpExprKind {
    stp_e_int(value: integer),
    stp_e_bool(value: boolean),
    stp_e_str(value: string),
    stp_e_char(value: integer),
    stp_e_var(name: string),
    stp_e_bin(op: string, left: StpExpr, right: StpExpr),
    stp_e_un(op: string, operand: StpExpr),
    stp_e_call(name: string, args: [StpExpr]),
    stp_e_tuple(items: [StpExpr]),
}

record StpStmt {
    stp_stmt_kind: StpStmtKind,
}

choice StpStmtKind {
    stp_s_decl(name: string, typ: Option<string>, init: Option<StpExpr>),
    stp_s_assign(name: string, op: string, value: StpExpr),
    stp_s_incdec(name: string, inc: boolean),
    stp_s_if(cond: StpExpr, then_body: [StpStmt], else_body: [StpStmt]),
    stp_s_while(cond: StpExpr, body: [StpStmt]),
    stp_s_for(init: Option<StpStmt>, cond: Option<StpExpr>, step: Option<StpStmt>, body: [StpStmt]),
    stp_s_return(value: Option<StpExpr>),
    stp_s_expr(value: StpExpr),
    stp_s_break,
    stp_s_continue,
    stp_s_block(stmts: [StpStmt]),
    stp_s_assert_eq(left: StpExpr, right: StpExpr),
    stp_s_assert(cond: StpExpr),
}

record StpFunc {
    stp_fn_name: string,
    stp_fn_params: [(string, string)],
    stp_fn_ret: string,
    stp_fn_body: [StpStmt],
    stp_fn_is_test: boolean,
    stp_fn_is_bench: boolean,
    stp_fn_is_proto: boolean,
}

record StpParsed {
    stp_p_fns: [StpFunc],
    stp_p_tests: [StpFunc],
}

record StpPState {
    stp_ps_toks: [StpToken],
    stp_ps_pos: integer,
    stp_ps_dialect: string,
}

function stp_mk_expr(kind: StpExprKind) -> StpExpr {
    return StpExpr(stp_expr_kind: kind)
}

function stp_mk_stmt(kind: StpStmtKind) -> StpStmt {
    return StpStmt(stp_stmt_kind: kind)
}

function stp_peek(st: StpPState) -> StpToken {
    let n = st.stp_ps_toks.length()
    if st.stp_ps_pos < n then {
        return st.stp_ps_toks[st.stp_ps_pos]
    }
    return st.stp_ps_toks[n - 1]
}

function stp_peek_at(st: StpPState, k: integer) -> StpToken {
    let idx = st.stp_ps_pos + k
    let n = st.stp_ps_toks.length()
    if idx < n then {
        return st.stp_ps_toks[idx]
    }
    return st.stp_ps_toks[n - 1]
}

function stp_advance(mutable st: StpPState) -> StpToken {
    let t = stp_peek(st)
    if not (t.stp_tk_kind == "sym" and t.stp_tk_text == "<eof>") then {
        st.stp_ps_pos += 1
    }
    return t
}

function stp_at_eof(st: StpPState) -> boolean {
    let t = stp_peek(st)
    return t.stp_tk_kind == "sym" and t.stp_tk_text == "<eof>"
}

function stp_is_sym(st: StpPState, s: string) -> boolean {
    let t = stp_peek(st)
    return t.stp_tk_kind == "sym" and t.stp_tk_text == s
}

function stp_is_sym_at(st: StpPState, k: integer, s: string) -> boolean {
    let t = stp_peek_at(st, k)
    return t.stp_tk_kind == "sym" and t.stp_tk_text == s
}

function stp_is_kw(st: StpPState, s: string) -> boolean {
    let t = stp_peek(st)
    return t.stp_tk_kind == "id" and t.stp_tk_text == s
}

function stp_is_kw_at(st: StpPState, k: integer, s: string) -> boolean {
    let t = stp_peek_at(st, k)
    return t.stp_tk_kind == "id" and t.stp_tk_text == s
}

function stp_accept_sym(mutable st: StpPState, s: string) -> boolean {
    if stp_is_sym(st, s) then {
        stp_advance(st)
        return true
    }
    return false
}

function stp_accept_kw(mutable st: StpPState, s: string) -> boolean {
    if stp_is_kw(st, s) then {
        stp_advance(st)
        return true
    }
    return false
}

function stp_expect_sym(mutable st: StpPState, s: string) {
    if not stp_accept_sym(st, s) then {
        stp_fail("line " + string(stp_peek(st).stp_tk_line) + ": expected `" + s + "`")
    }
}

function stp_expect_kw(mutable st: StpPState, s: string) {
    if not stp_accept_kw(st, s) then {
        stp_fail("line " + string(stp_peek(st).stp_tk_line) + ": expected `" + s + "`")
    }
}

function stp_expect_ident(mutable st: StpPState) -> string {
    let t = stp_peek(st)
    if t.stp_tk_kind == "id" then {
        stp_advance(st)
        return t.stp_tk_text
    }
    stp_fail("line " + string(t.stp_tk_line) + ": expected identifier")
    return ""
}

constant STP_C_TYPE_KEYWORDS: [string] = ["int", "char", "void", "bool", "_Bool", "double", "float"]
constant STP_C_TYPE_MODIFIERS: [string] = ["const", "static", "inline", "unsigned", "signed", "long", "short", "volatile", "register", "extern"]
constant STP_GO_TYPE_NAMES: [string] = ["int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16", "uint32", "uint64", "uintptr", "byte", "rune", "bool", "string", "float32", "float64", "error", "any", "testing"]
constant STP_ASSIGN_OPS: [string] = ["=", "+=", "-=", "*=", "/=", "%="]

function stp_is_c_decl_start(st: StpPState) -> boolean {
    let t = stp_peek(st)
    if t.stp_tk_kind != "id" then {
        return false
    }
    return stp_in_list(STP_C_TYPE_KEYWORDS, t.stp_tk_text) or stp_in_list(STP_C_TYPE_MODIFIERS, t.stp_tk_text)
}

function stp_is_go_type_start(st: StpPState) -> boolean {
    let t = stp_peek(st)
    if t.stp_tk_kind == "id" then {
        return stp_in_list(STP_GO_TYPE_NAMES, t.stp_tk_text)
    }
    return t.stp_tk_kind == "sym" and t.stp_tk_text == "*"
}

function stp_go_has_semicolon_before_brace(st: StpPState) -> boolean {
    let n = st.stp_ps_toks.length()
    let mutable idx = st.stp_ps_pos
    let mutable depth = 0
    let mutable result = false
    let mutable running = true
    while running and idx < n {
        let t = st.stp_ps_toks[idx]
        if t.stp_tk_kind == "sym" then {
            let tx = t.stp_tk_text
            if tx == "<eof>" then {
                running = false
            } else if tx == ";" and depth == 0 then {
                result = true
                running = false
            } else if tx == "{{" and depth == 0 then {
                running = false
            } else if tx == "(" or tx == "[" or tx == "{{" then {
                depth += 1
            } else if tx == ")" or tx == "]" or tx == "}}" then {
                if depth > 0 then {
                    depth -= 1
                }
            }
        }
        idx += 1
    }
    return result
}

// ---------------------------------------------------------------- parser

function stp_parse_block(mutable st: StpPState, want_value: boolean) -> [StpStmt] {
    stp_expect_sym(st, "{{")
    let mutable stmts: [StpStmt] = []
    let mutable looping = true
    while looping {
        if stp_at_eof(st) then {
            stp_fail("unexpected end of file in block")
        }
        if stp_accept_sym(st, "}}") then {
            looping = false
        } else if stp_accept_sym(st, ";") then {
        } else {
            let before = st.stp_ps_pos
            let s = stp_parse_stmt(st)
            let had_semi = stp_accept_sym(st, ";")
            let mutable s2 = s
            if want_value and (not had_semi) and stp_is_sym(st, "}}") and st.stp_ps_dialect == "rust" then {
                when s.stp_stmt_kind is {
                    StpStmtKind.stp_s_expr(value: e) => {
                        s2 = stp_mk_stmt(StpStmtKind.stp_s_return(value: Option.some(value: e)))
                    }
                    _ => { }
                }
            }
            if st.stp_ps_pos == before then {
                stp_fail("parser made no progress")
            }
            stmts.push(s2)
        }
    }
    return stmts
}

function stp_parse_stmt(mutable st: StpPState) -> StpStmt {
    if st.stp_ps_dialect == "c" then {
        return stp_parse_c_stmt(st)
    } else if st.stp_ps_dialect == "go" then {
        return stp_parse_go_stmt(st)
    } else if st.stp_ps_dialect == "zig" then {
        return stp_parse_zig_stmt(st)
    }
    return stp_parse_rust_stmt(st)
}

function stp_parse_c_type(mutable st: StpPState) -> string {
    let mutable base = ""
    let mutable looping = true
    while looping {
        let t = stp_peek(st)
        if t.stp_tk_kind == "id" and stp_in_list(STP_C_TYPE_MODIFIERS, t.stp_tk_text) then {
            stp_advance(st)
        } else if t.stp_tk_kind == "id" and stp_in_list(STP_C_TYPE_KEYWORDS, t.stp_tk_text) then {
            base = t.stp_tk_text
            stp_advance(st)
        } else {
            looping = false
        }
    }
    let mutable ptr = false
    while stp_accept_sym(st, "*") {
        ptr = true
    }
    if base == "" then {
        stp_fail("line " + string(stp_peek(st).stp_tk_line) + ": expected C type")
    }
    if ptr then {
        if base == "char" then {
            return "string"
        }
        stp_fail("unsupported pointer type `" + base + " *`")
    }
    if base == "void" then {
        return "unit"
    }
    if base == "bool" or base == "_Bool" then {
        return "bool"
    }
    return "int"
}

function stp_parse_c_params(mutable st: StpPState) -> [(string, string)] {
    let mutable params: [(string, string)] = []
    if stp_is_sym(st, ")") then {
        return params
    }
    if stp_is_kw(st, "void") and stp_is_sym_at(st, 1, ")") then {
        stp_advance(st)
        return params
    }
    let mutable idx = 0
    let mutable looping = true
    while looping {
        let t = stp_parse_c_type(st)
        let mutable name = ""
        let tk = stp_peek(st)
        if tk.stp_tk_kind == "id" and tk.stp_tk_text != ")" and tk.stp_tk_text != "," then {
            name = tk.stp_tk_text
            stp_advance(st)
        } else {
            idx += 1
            name = "arg" + string(idx)
        }
        params.push((name, t))
        if not stp_accept_sym(st, ",") then {
            looping = false
        }
    }
    return params
}

function stp_parse_c_decl(mutable st: StpPState) -> StpStmt {
    let t = stp_parse_c_type(st)
    let mutable decls: [StpStmt] = []
    let mutable looping = true
    while looping {
        let name = stp_expect_ident(st)
        let mutable init: Option<StpExpr> = Option.none
        if stp_accept_sym(st, "=") then {
            init = Option.some(value: stp_parse_expr(st))
        }
        decls.push(stp_mk_stmt(StpStmtKind.stp_s_decl(name: name, typ: Option.some(value: t), init: init)))
        if not stp_accept_sym(st, ",") then {
            looping = false
        }
    }
    if decls.length() == 1 then {
        return decls[0]
    }
    return stp_mk_stmt(StpStmtKind.stp_s_block(stmts: decls))
}

function stp_parse_c_simple(mutable st: StpPState) -> StpStmt {
    if stp_is_c_decl_start(st) then {
        return stp_parse_c_decl(st)
    }
    let t = stp_peek(st)
    if t.stp_tk_kind == "id" then {
        let t1 = stp_peek_at(st, 1)
        if t1.stp_tk_kind == "sym" and stp_in_list(STP_ASSIGN_OPS, t1.stp_tk_text) then {
            stp_advance(st)
            let op = stp_advance(st).stp_tk_text
            return stp_mk_stmt(StpStmtKind.stp_s_assign(name: t.stp_tk_text, op: op, value: stp_parse_expr(st)))
        }
        if t1.stp_tk_kind == "sym" and (t1.stp_tk_text == "++" or t1.stp_tk_text == "--") then {
            stp_advance(st)
            let inc = stp_advance(st).stp_tk_text == "++"
            return stp_mk_stmt(StpStmtKind.stp_s_incdec(name: t.stp_tk_text, inc: inc))
        }
    }
    return stp_mk_stmt(StpStmtKind.stp_s_expr(value: stp_parse_expr(st)))
}

function stp_parse_c_stmt(mutable st: StpPState) -> StpStmt {
    if stp_is_sym(st, "{{") then {
        return stp_mk_stmt(StpStmtKind.stp_s_block(stmts: stp_parse_block(st, false)))
    }
    if stp_accept_kw(st, "return") then {
        let mutable e: Option<StpExpr> = Option.none
        if not (stp_is_sym(st, ";") or stp_is_sym(st, "}}")) then {
            e = Option.some(value: stp_parse_expr(st))
        }
        return stp_mk_stmt(StpStmtKind.stp_s_return(value: e))
    }
    if stp_accept_kw(st, "if") then {
        stp_expect_sym(st, "(")
        let cond = stp_parse_expr(st)
        stp_expect_sym(st, ")")
        let th_stmt = stp_parse_c_stmt(st)
        let mutable th: [StpStmt] = []
        when th_stmt.stp_stmt_kind is {
            StpStmtKind.stp_s_block(stmts: l) => { th = l }
            _ => { th = [th_stmt] }
        }
        let mutable el: [StpStmt] = []
        if stp_accept_kw(st, "else") then {
            let el_stmt = stp_parse_c_stmt(st)
            when el_stmt.stp_stmt_kind is {
                StpStmtKind.stp_s_block(stmts: l) => { el = l }
                _ => { el = [el_stmt] }
            }
        }
        return stp_mk_stmt(StpStmtKind.stp_s_if(cond: cond, then_body: th, else_body: el))
    }
    if stp_accept_kw(st, "while") then {
        stp_expect_sym(st, "(")
        let cond = stp_parse_expr(st)
        stp_expect_sym(st, ")")
        let body_stmt = stp_parse_c_stmt(st)
        let mutable body: [StpStmt] = []
        when body_stmt.stp_stmt_kind is {
            StpStmtKind.stp_s_block(stmts: l) => { body = l }
            _ => { body = [body_stmt] }
        }
        return stp_mk_stmt(StpStmtKind.stp_s_while(cond: cond, body: body))
    }
    if stp_accept_kw(st, "for") then {
        stp_expect_sym(st, "(")
        let mutable init: Option<StpStmt> = Option.none
        if not stp_is_sym(st, ";") then {
            init = Option.some(value: stp_parse_c_simple(st))
        }
        stp_expect_sym(st, ";")
        let mutable cond: Option<StpExpr> = Option.none
        if not stp_is_sym(st, ";") then {
            cond = Option.some(value: stp_parse_expr(st))
        }
        stp_expect_sym(st, ";")
        let mutable step: Option<StpStmt> = Option.none
        if not stp_is_sym(st, ")") then {
            step = Option.some(value: stp_parse_c_simple(st))
        }
        stp_expect_sym(st, ")")
        let body_stmt = stp_parse_c_stmt(st)
        let mutable body: [StpStmt] = []
        when body_stmt.stp_stmt_kind is {
            StpStmtKind.stp_s_block(stmts: l) => { body = l }
            _ => { body = [body_stmt] }
        }
        return stp_mk_stmt(StpStmtKind.stp_s_for(init: init, cond: cond, step: step, body: body))
    }
    if stp_accept_kw(st, "break") then {
        return stp_mk_stmt(StpStmtKind.stp_s_break)
    }
    if stp_accept_kw(st, "continue") then {
        return stp_mk_stmt(StpStmtKind.stp_s_continue)
    }
    return stp_parse_c_simple(st)
}

function stp_parse_go_type(mutable st: StpPState) -> string {
    if stp_accept_sym(st, "*") then {
        let a = stp_expect_ident(st)
        if a == "testing" and stp_accept_sym(st, ".") then {
            let b = stp_expect_ident(st)
            if b == "T" then {
                return "testing"
            }
            stp_fail("unsupported Go pointer type `*" + a + "." + b + "`")
        }
        stp_fail("unsupported Go pointer type `*" + a + "`")
    }
    let a = stp_expect_ident(st)
    if a == "bool" then {
        return "bool"
    }
    if a == "string" then {
        return "string"
    }
    if stp_in_list(["int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16", "uint32", "uint64", "uintptr", "byte", "rune", "float32", "float64"], a) then {
        return "int"
    }
    stp_fail("unsupported Go type `" + a + "`")
    return "int"
}

function stp_parse_go_params(mutable st: StpPState) -> [(string, string)] {
    let mutable params: [(string, string)] = []
    if not stp_is_sym(st, ")") then {
        let mutable looping = true
        while looping {
            let name = stp_expect_ident(st)
            if stp_is_go_type_start(st) then {
                let t = stp_parse_go_type(st)
                params.push((name, t))
            } else {
                let mutable names: [string] = [name]
                while stp_accept_sym(st, ",") and not stp_is_go_type_start(st) and not stp_is_sym(st, ")") {
                    names.push(stp_expect_ident(st))
                }
                let t = stp_parse_go_type(st)
                let mutable ni = 0
                while ni < names.length() {
                    params.push((names[ni], t))
                    ni += 1
                }
            }
            if not stp_accept_sym(st, ",") then {
                looping = false
            }
        }
    }
    return params
}

function stp_parse_go_simple(mutable st: StpPState) -> StpStmt {
    let t = stp_peek(st)
    let t1 = stp_peek_at(st, 1)
    if t.stp_tk_kind == "id" and t1.stp_tk_kind == "sym" and t1.stp_tk_text == ":=" then {
        stp_advance(st)
        stp_advance(st)
        return stp_mk_stmt(StpStmtKind.stp_s_decl(name: t.stp_tk_text, typ: Option.none, init: Option.some(value: stp_parse_expr(st))))
    }
    if t.stp_tk_kind == "id" and t1.stp_tk_kind == "sym" and stp_in_list(STP_ASSIGN_OPS, t1.stp_tk_text) then {
        stp_advance(st)
        let op = stp_advance(st).stp_tk_text
        return stp_mk_stmt(StpStmtKind.stp_s_assign(name: t.stp_tk_text, op: op, value: stp_parse_expr(st)))
    }
    if t.stp_tk_kind == "id" and t1.stp_tk_kind == "sym" and (t1.stp_tk_text == "++" or t1.stp_tk_text == "--") then {
        stp_advance(st)
        let inc = stp_advance(st).stp_tk_text == "++"
        return stp_mk_stmt(StpStmtKind.stp_s_incdec(name: t.stp_tk_text, inc: inc))
    }
    return stp_mk_stmt(StpStmtKind.stp_s_expr(value: stp_parse_expr(st)))
}

function stp_parse_go_stmt(mutable st: StpPState) -> StpStmt {
    if stp_is_sym(st, "{{") then {
        return stp_mk_stmt(StpStmtKind.stp_s_block(stmts: stp_parse_block(st, false)))
    }
    if stp_accept_kw(st, "return") then {
        let mutable e: Option<StpExpr> = Option.none
        if not (stp_is_sym(st, ";") or stp_is_sym(st, "}}")) then {
            e = Option.some(value: stp_parse_expr(st))
        }
        return stp_mk_stmt(StpStmtKind.stp_s_return(value: e))
    }
    if stp_accept_kw(st, "if") then {
        let mutable init: Option<StpStmt> = Option.none
        let mutable cond: StpExpr = stp_mk_expr(StpExprKind.stp_e_bool(value: true))
        if stp_go_has_semicolon_before_brace(st) then {
            init = Option.some(value: stp_parse_go_simple(st))
            stp_expect_sym(st, ";")
            cond = stp_parse_expr(st)
        } else {
            cond = stp_parse_expr(st)
        }
        let th = stp_parse_block(st, false)
        let mutable el: [StpStmt] = []
        if stp_accept_kw(st, "else") then {
            if stp_is_kw(st, "if") then {
                el = [stp_parse_go_stmt(st)]
            } else {
                el = stp_parse_block(st, false)
            }
        }
        let base = stp_mk_stmt(StpStmtKind.stp_s_if(cond: cond, then_body: th, else_body: el))
        when init is {
            Option.some(value: i) => {
                let mutable both: [StpStmt] = [i, base]
                return stp_mk_stmt(StpStmtKind.stp_s_block(stmts: both))
            }
            Option.none => { return base }
        }
    }
    if stp_accept_kw(st, "for") then {
        if stp_is_sym(st, "{{") then {
            return stp_mk_stmt(StpStmtKind.stp_s_while(cond: stp_mk_expr(StpExprKind.stp_e_bool(value: true)), body: stp_parse_block(st, false)))
        }
        if stp_go_has_semicolon_before_brace(st) then {
            let mutable init: Option<StpStmt> = Option.none
            if not stp_is_sym(st, ";") then {
                init = Option.some(value: stp_parse_go_simple(st))
            }
            stp_expect_sym(st, ";")
            let mutable cond: Option<StpExpr> = Option.none
            if not stp_is_sym(st, ";") then {
                cond = Option.some(value: stp_parse_expr(st))
            }
            stp_expect_sym(st, ";")
            let mutable step: Option<StpStmt> = Option.none
            if not stp_is_sym(st, "{{") then {
                step = Option.some(value: stp_parse_go_simple(st))
            }
            let body = stp_parse_block(st, false)
            return stp_mk_stmt(StpStmtKind.stp_s_for(init: init, cond: cond, step: step, body: body))
        }
        let cond = stp_parse_expr(st)
        return stp_mk_stmt(StpStmtKind.stp_s_while(cond: cond, body: stp_parse_block(st, false)))
    }
    if stp_accept_kw(st, "var") or stp_accept_kw(st, "const") then {
        let name = stp_expect_ident(st)
        let mutable typ: Option<string> = Option.none
        if not (stp_is_sym(st, "=") or stp_is_sym(st, ";")) then {
            typ = Option.some(value: stp_parse_go_type(st))
        }
        let mutable init: Option<StpExpr> = Option.none
        if stp_accept_sym(st, "=") then {
            init = Option.some(value: stp_parse_expr(st))
        }
        return stp_mk_stmt(StpStmtKind.stp_s_decl(name: name, typ: typ, init: init))
    }
    if stp_accept_kw(st, "break") then {
        return stp_mk_stmt(StpStmtKind.stp_s_break)
    }
    if stp_accept_kw(st, "continue") then {
        return stp_mk_stmt(StpStmtKind.stp_s_continue)
    }
    return stp_parse_go_simple(st)
}

function stp_parse_zig_type(mutable st: StpPState) -> string {
    if stp_accept_sym(st, "!") then {
        return stp_parse_zig_type(st)
    }
    if stp_accept_sym(st, "[") then {
        while not (stp_is_sym(st, "]")) and not stp_at_eof(st) {
            stp_advance(st)
        }
        stp_expect_sym(st, "]")
        stp_accept_kw(st, "const")
        stp_expect_ident(st)
        return "string"
    }
    let a = stp_expect_ident(st)
    if a == "void" then {
        return "unit"
    }
    if a == "bool" then {
        return "bool"
    }
    if stp_in_list(["i8", "i16", "i32", "i64", "i128", "isize", "u8", "u16", "u32", "u64", "u128", "usize", "comptime_int", "f32", "f64"], a) then {
        return "int"
    }
    stp_fail("unsupported Zig type `" + a + "`")
    return "int"
}

function stp_parse_zig_params(mutable st: StpPState) -> [(string, string)] {
    let mutable params: [(string, string)] = []
    if not stp_is_sym(st, ")") then {
        let mutable looping = true
        while looping {
            let name = stp_expect_ident(st)
            stp_expect_sym(st, ":")
            let t = stp_parse_zig_type(st)
            params.push((name, t))
            if not stp_accept_sym(st, ",") then {
                looping = false
            }
        }
    }
    return params
}

function stp_parse_zig_simple(mutable st: StpPState) -> StpStmt {
    let t = stp_peek(st)
    let t1 = stp_peek_at(st, 1)
    if t.stp_tk_kind == "id" and t1.stp_tk_kind == "sym" and stp_in_list(STP_ASSIGN_OPS, t1.stp_tk_text) then {
        stp_advance(st)
        let op = stp_advance(st).stp_tk_text
        return stp_mk_stmt(StpStmtKind.stp_s_assign(name: t.stp_tk_text, op: op, value: stp_parse_expr(st)))
    }
    if t.stp_tk_kind == "id" and t1.stp_tk_kind == "sym" and (t1.stp_tk_text == "++" or t1.stp_tk_text == "--") then {
        stp_advance(st)
        let inc = stp_advance(st).stp_tk_text == "++"
        return stp_mk_stmt(StpStmtKind.stp_s_incdec(name: t.stp_tk_text, inc: inc))
    }
    return stp_mk_stmt(StpStmtKind.stp_s_expr(value: stp_parse_expr(st)))
}

function stp_parse_zig_stmt(mutable st: StpPState) -> StpStmt {
    if stp_is_sym(st, "{{") then {
        return stp_mk_stmt(StpStmtKind.stp_s_block(stmts: stp_parse_block(st, false)))
    }
    if stp_accept_kw(st, "return") then {
        let mutable e: Option<StpExpr> = Option.none
        if not (stp_is_sym(st, ";") or stp_is_sym(st, "}}")) then {
            e = Option.some(value: stp_parse_expr(st))
        }
        return stp_mk_stmt(StpStmtKind.stp_s_return(value: e))
    }
    if stp_accept_kw(st, "const") or stp_accept_kw(st, "var") then {
        let name = stp_expect_ident(st)
        let mutable typ: Option<string> = Option.none
        if stp_accept_sym(st, ":") then {
            typ = Option.some(value: stp_parse_zig_type(st))
        }
        stp_expect_sym(st, "=")
        return stp_mk_stmt(StpStmtKind.stp_s_decl(name: name, typ: typ, init: Option.some(value: stp_parse_expr(st))))
    }
    if stp_accept_kw(st, "if") then {
        let mutable cond: StpExpr = stp_mk_expr(StpExprKind.stp_e_bool(value: true))
        if stp_accept_sym(st, "(") then {
            cond = stp_parse_expr(st)
            stp_expect_sym(st, ")")
        } else {
            cond = stp_parse_expr(st)
        }
        let th = stp_parse_block(st, false)
        let mutable el: [StpStmt] = []
        if stp_accept_kw(st, "else") then {
            if stp_is_kw(st, "if") then {
                el = [stp_parse_zig_stmt(st)]
            } else {
                el = stp_parse_block(st, false)
            }
        }
        return stp_mk_stmt(StpStmtKind.stp_s_if(cond: cond, then_body: th, else_body: el))
    }
    if stp_accept_kw(st, "while") then {
        let mutable cond: StpExpr = stp_mk_expr(StpExprKind.stp_e_bool(value: true))
        if stp_accept_sym(st, "(") then {
            cond = stp_parse_expr(st)
            stp_expect_sym(st, ")")
        } else {
            cond = stp_parse_expr(st)
        }
        let mutable step: Option<StpStmt> = Option.none
        if stp_accept_sym(st, ":") then {
            stp_expect_sym(st, "(")
            step = Option.some(value: stp_parse_zig_simple(st))
            stp_expect_sym(st, ")")
        }
        let mutable body = stp_parse_block(st, false)
        when step is {
            Option.some(value: s) => { body.push(s) }
            Option.none => { }
        }
        return stp_mk_stmt(StpStmtKind.stp_s_while(cond: cond, body: body))
    }
    if stp_accept_kw(st, "break") then {
        return stp_mk_stmt(StpStmtKind.stp_s_break)
    }
    if stp_accept_kw(st, "continue") then {
        return stp_mk_stmt(StpStmtKind.stp_s_continue)
    }
    if stp_accept_kw(st, "try") then {
        return stp_parse_zig_simple(st)
    }
    return stp_parse_zig_simple(st)
}

function stp_parse_rust_type(mutable st: StpPState) -> string {
    if stp_accept_sym(st, "&") then {
        stp_accept_kw(st, "mut")
        let a = stp_expect_ident(st)
        if a == "str" then {
            return "string"
        }
        if a == "Bencher" then {
            return "testing"
        }
        stp_fail("unsupported Rust reference type `&" + a + "`")
    }
    if stp_accept_sym(st, "(") then {
        if stp_accept_sym(st, ")") then {
            return "unit"
        }
        stp_fail("unsupported Rust tuple type")
    }
    let a = stp_expect_ident(st)
    if stp_in_list(["i8", "i16", "i32", "i64", "i128", "isize", "u8", "u16", "u32", "u64", "u128", "usize", "f32", "f64", "char"], a) then {
        return "int"
    }
    if a == "bool" then {
        return "bool"
    }
    if a == "String" then {
        return "string"
    }
    if a == "Bencher" then {
        return "testing"
    }
    stp_fail("unsupported Rust type `" + a + "`")
    return "int"
}

function stp_parse_rust_params(mutable st: StpPState) -> [(string, string)] {
    let mutable params: [(string, string)] = []
    if not stp_is_sym(st, ")") then {
        let mutable looping = true
        while looping {
            stp_accept_kw(st, "mut")
            let name = stp_expect_ident(st)
            stp_expect_sym(st, ":")
            let t = stp_parse_rust_type(st)
            params.push((name, t))
            if not stp_accept_sym(st, ",") then {
                looping = false
            }
        }
    }
    return params
}

function stp_parse_rust_stmt(mutable st: StpPState) -> StpStmt {
    if stp_is_sym(st, "{{") then {
        return stp_mk_stmt(StpStmtKind.stp_s_block(stmts: stp_parse_block(st, false)))
    }
    if stp_accept_kw(st, "let") then {
        stp_accept_kw(st, "mut")
        let name = stp_expect_ident(st)
        let mutable typ: Option<string> = Option.none
        if stp_accept_sym(st, ":") then {
            typ = Option.some(value: stp_parse_rust_type(st))
        }
        let mutable init: Option<StpExpr> = Option.none
        if stp_accept_sym(st, "=") then {
            init = Option.some(value: stp_parse_expr(st))
        }
        return stp_mk_stmt(StpStmtKind.stp_s_decl(name: name, typ: typ, init: init))
    }
    if stp_accept_kw(st, "return") then {
        let mutable e: Option<StpExpr> = Option.none
        if not (stp_is_sym(st, ";") or stp_is_sym(st, "}}")) then {
            e = Option.some(value: stp_parse_expr(st))
        }
        return stp_mk_stmt(StpStmtKind.stp_s_return(value: e))
    }
    if stp_accept_kw(st, "if") then {
        let cond = stp_parse_expr(st)
        let th = stp_parse_block(st, false)
        let mutable el: [StpStmt] = []
        if stp_accept_kw(st, "else") then {
            if stp_is_kw(st, "if") then {
                el = [stp_parse_rust_stmt(st)]
            } else {
                el = stp_parse_block(st, false)
            }
        }
        return stp_mk_stmt(StpStmtKind.stp_s_if(cond: cond, then_body: th, else_body: el))
    }
    if stp_accept_kw(st, "while") then {
        let cond = stp_parse_expr(st)
        return stp_mk_stmt(StpStmtKind.stp_s_while(cond: cond, body: stp_parse_block(st, false)))
    }
    if stp_accept_kw(st, "loop") then {
        return stp_mk_stmt(StpStmtKind.stp_s_while(cond: stp_mk_expr(StpExprKind.stp_e_bool(value: true)), body: stp_parse_block(st, false)))
    }
    if stp_accept_kw(st, "for") then {
        let name = stp_expect_ident(st)
        stp_expect_kw(st, "in")
        let start = stp_parse_expr(st)
        stp_expect_sym(st, "..")
        let inclusive = stp_accept_sym(st, "=")
        let stop = stp_parse_expr(st)
        let body = stp_parse_block(st, false)
        let mutable cmp = "<"
        if inclusive then {
            cmp = "<="
        }
        let init = stp_mk_stmt(StpStmtKind.stp_s_decl(name: name, typ: Option.none, init: Option.some(value: start)))
        let cond = stp_mk_expr(StpExprKind.stp_e_bin(op: cmp, left: stp_mk_expr(StpExprKind.stp_e_var(name: name)), right: stop))
        let step = stp_mk_stmt(StpStmtKind.stp_s_incdec(name: name, inc: true))
        return stp_mk_stmt(StpStmtKind.stp_s_for(init: Option.some(value: init), cond: Option.some(value: cond), step: Option.some(value: step), body: body))
    }
    if stp_accept_kw(st, "break") then {
        return stp_mk_stmt(StpStmtKind.stp_s_break)
    }
    if stp_accept_kw(st, "continue") then {
        return stp_mk_stmt(StpStmtKind.stp_s_continue)
    }
    let t = stp_peek(st)
    let t1 = stp_peek_at(st, 1)
    if t.stp_tk_kind == "id" and t1.stp_tk_kind == "sym" and stp_in_list(STP_ASSIGN_OPS, t1.stp_tk_text) then {
        stp_advance(st)
        let op = stp_advance(st).stp_tk_text
        return stp_mk_stmt(StpStmtKind.stp_s_assign(name: t.stp_tk_text, op: op, value: stp_parse_expr(st)))
    }
    let e = stp_parse_expr(st)
    when e.stp_expr_kind is {
        StpExprKind.stp_e_call(name: nm, args: args) => {
            if nm == "assert_eq!" and args.length() == 2 then {
                return stp_mk_stmt(StpStmtKind.stp_s_assert_eq(left: args[0], right: args[1]))
            }
            if nm == "assert!" and args.length() == 1 then {
                return stp_mk_stmt(StpStmtKind.stp_s_assert(cond: args[0]))
            }
        }
        _ => { }
    }
    return stp_mk_stmt(StpStmtKind.stp_s_expr(value: e))
}

function stp_binop_prec(st: StpPState) -> integer {
    let t = stp_peek(st)
    if t.stp_tk_kind == "sym" then {
        let op = t.stp_tk_text
        if op == "||" then { return 1 }
        if op == "&&" then { return 2 }
        if op == "|" then { return 3 }
        if op == "^" then { return 4 }
        if op == "&" then { return 5 }
        if op == "==" or op == "!=" then { return 6 }
        if op == "<" or op == "<=" or op == ">" or op == ">=" then { return 7 }
        if op == "<<" or op == ">>" then { return 8 }
        if op == "+" or op == "-" then { return 9 }
        if op == "*" or op == "/" or op == "%" then { return 10 }
    } else if t.stp_tk_kind == "id" then {
        if t.stp_tk_text == "and" then { return 2 }
        if t.stp_tk_text == "or" then { return 1 }
    }
    return 0
}

function stp_binop_text(st: StpPState) -> string {
    return stp_peek(st).stp_tk_text
}

function stp_parse_expr(mutable st: StpPState) -> StpExpr {
    return stp_parse_bin(st, 1)
}

function stp_parse_bin(mutable st: StpPState, min_prec: integer) -> StpExpr {
    let mutable lhs = stp_parse_unary(st)
    let mutable looping = true
    while looping {
        let prec = stp_binop_prec(st)
        if prec >= min_prec and prec > 0 then {
            let op = stp_binop_text(st)
            stp_advance(st)
            let rhs = stp_parse_bin(st, prec + 1)
            lhs = stp_mk_expr(StpExprKind.stp_e_bin(op: op, left: lhs, right: rhs))
        } else {
            looping = false
        }
    }
    return lhs
}

function stp_parse_unary(mutable st: StpPState) -> StpExpr {
    if stp_accept_sym(st, "-") then {
        return stp_mk_expr(StpExprKind.stp_e_un(op: "-", operand: stp_parse_unary(st)))
    }
    if stp_accept_sym(st, "!") then {
        return stp_mk_expr(StpExprKind.stp_e_un(op: "!", operand: stp_parse_unary(st)))
    }
    if stp_accept_sym(st, "+") then {
        return stp_parse_unary(st)
    }
    if stp_accept_kw(st, "try") then {
        return stp_parse_unary(st)
    }
    if stp_accept_sym(st, "&") then {
        return stp_parse_unary(st)
    }
    return stp_parse_primary(st)
}

function stp_parse_call_args(mutable st: StpPState) -> [StpExpr] {
    stp_expect_sym(st, "(")
    let mutable args: [StpExpr] = []
    if not stp_is_sym(st, ")") then {
        args.push(stp_parse_expr(st))
        while stp_accept_sym(st, ",") {
            if not stp_is_sym(st, ")") then {
                args.push(stp_parse_expr(st))
            }
        }
    }
    stp_expect_sym(st, ")")
    return args
}

function stp_parse_primary(mutable st: StpPState) -> StpExpr {
    let t = stp_peek(st)
    if t.stp_tk_kind == "int" then {
        stp_advance(st)
        return stp_mk_expr(StpExprKind.stp_e_int(value: stp_parse_int_text(t.stp_tk_text)))
    }
    if t.stp_tk_kind == "str" then {
        stp_advance(st)
        return stp_mk_expr(StpExprKind.stp_e_str(value: t.stp_tk_text))
    }
    if t.stp_tk_kind == "char" then {
        stp_advance(st)
        return stp_mk_expr(StpExprKind.stp_e_char(value: stp_parse_int_text(t.stp_tk_text)))
    }
    if t.stp_tk_kind == "id" and t.stp_tk_text == "true" then {
        stp_advance(st)
        return stp_mk_expr(StpExprKind.stp_e_bool(value: true))
    }
    if t.stp_tk_kind == "id" and t.stp_tk_text == "false" then {
        stp_advance(st)
        return stp_mk_expr(StpExprKind.stp_e_bool(value: false))
    }
    if t.stp_tk_kind == "id" then {
        stp_advance(st)
        let name = t.stp_tk_text
        if stp_accept_sym(st, "!") then {
            let args = stp_parse_call_args(st)
            return stp_mk_expr(StpExprKind.stp_e_call(name: name + "!", args: args))
        }
        let mutable path = name
        while stp_accept_sym(st, ".") {
            let seg = stp_expect_ident(st)
            path = path + "." + seg
        }
        if stp_is_sym(st, "(") then {
            let args = stp_parse_call_args(st)
            return stp_mk_expr(StpExprKind.stp_e_call(name: path, args: args))
        }
        if stp_contains(path, ".") then {
            stp_fail("unsupported member expression `" + path + "`")
        }
        return stp_mk_expr(StpExprKind.stp_e_var(name: path))
    }
    if t.stp_tk_kind == "sym" and t.stp_tk_text == "(" then {
        stp_advance(st)
        let e = stp_parse_expr(st)
        stp_expect_sym(st, ")")
        return e
    }
    if t.stp_tk_kind == "sym" and t.stp_tk_text == "." then {
        stp_advance(st)
        if stp_accept_sym(st, "{{") then {
            let mutable args: [StpExpr] = []
            if not stp_is_sym(st, "}}") then {
                args.push(stp_parse_expr(st))
                while stp_accept_sym(st, ",") {
                    if not stp_is_sym(st, "}}") then {
                        args.push(stp_parse_expr(st))
                    }
                }
            }
            stp_expect_sym(st, "}}")
            return stp_mk_expr(StpExprKind.stp_e_tuple(items: args))
        }
        stp_fail("unsupported `.` expression")
    }
    stp_fail("line " + string(t.stp_tk_line) + ": unsupported expression")
    return stp_mk_expr(StpExprKind.stp_e_int(value: 0))
}

function stp_parse_c_program(mutable st: StpPState) -> StpParsed {
    let mutable fns: [StpFunc] = []
    let mutable tests: [StpFunc] = []
    while not stp_at_eof(st) {
        if stp_accept_sym(st, ";") then {
        } else {
            let ret = stp_parse_c_type(st)
            let name = stp_expect_ident(st)
            if stp_accept_sym(st, "(") then {
                let params = stp_parse_c_params(st)
                stp_expect_sym(st, ")")
                if stp_accept_sym(st, ";") then {
                    fns.push(StpFunc(stp_fn_name: name, stp_fn_params: params, stp_fn_ret: ret, stp_fn_body: [], stp_fn_is_test: false, stp_fn_is_bench: false, stp_fn_is_proto: true))
                } else if stp_is_sym(st, "{{") then {
                    let body = stp_parse_block(st, false)
                    fns.push(StpFunc(stp_fn_name: name, stp_fn_params: params, stp_fn_ret: ret, stp_fn_body: body, stp_fn_is_test: false, stp_fn_is_bench: false, stp_fn_is_proto: false))
                } else {
                    stp_fail("line " + string(stp_peek(st).stp_tk_line) + ": expected function body or prototype")
                }
            } else {
                while not stp_is_sym(st, ";") and not stp_at_eof(st) {
                    stp_advance(st)
                }
                stp_accept_sym(st, ";")
            }
        }
    }
    return StpParsed(stp_p_fns: fns, stp_p_tests: tests)
}

function stp_parse_go_program(mutable st: StpPState) -> StpParsed {
    let mutable fns: [StpFunc] = []
    let mutable tests: [StpFunc] = []
    while not stp_at_eof(st) {
        if stp_accept_sym(st, ";") then {
        } else if stp_accept_kw(st, "package") then {
            while not stp_is_sym(st, ";") and not stp_at_eof(st) {
                stp_advance(st)
            }
            stp_accept_sym(st, ";")
        } else if stp_accept_kw(st, "import") then {
            if stp_accept_sym(st, "(") then {
                let mutable depth = 1
                while depth > 0 and not stp_at_eof(st) {
                    if stp_accept_sym(st, "(") then {
                        depth += 1
                    } else if stp_accept_sym(st, ")") then {
                        depth -= 1
                    } else {
                        stp_advance(st)
                    }
                }
            } else {
                while not stp_is_sym(st, ";") and not stp_at_eof(st) {
                    stp_advance(st)
                }
                stp_accept_sym(st, ";")
            }
        } else if stp_accept_kw(st, "func") then {
            let name = stp_expect_ident(st)
            stp_expect_sym(st, "(")
            let params = stp_parse_go_params(st)
            stp_expect_sym(st, ")")
            let mutable ret = "unit"
            if not stp_is_sym(st, "{{") then {
                ret = stp_parse_go_type(st)
            }
            let body = stp_parse_block(st, false)
            let mutable has_testing = false
            let mutable pi = 0
            while pi < params.length() {
                let ppair = params[pi]
                let (_pn, pty) = ppair
                if pty == "testing" then {
                    has_testing = true
                }
                pi += 1
            }
            let is_test = name.length() > 4 and stp_starts_with(name, "Test") and has_testing
            let fd = StpFunc(stp_fn_name: name, stp_fn_params: params, stp_fn_ret: ret, stp_fn_body: body, stp_fn_is_test: is_test, stp_fn_is_bench: false, stp_fn_is_proto: false)
            if is_test then {
                tests.push(fd)
            } else {
                fns.push(fd)
            }
        } else {
            stp_advance(st)
        }
    }
    return StpParsed(stp_p_fns: fns, stp_p_tests: tests)
}

function stp_parse_zig_program(mutable st: StpPState) -> StpParsed {
    let mutable fns: [StpFunc] = []
    let mutable tests: [StpFunc] = []
    while not stp_at_eof(st) {
        if stp_accept_sym(st, ";") then {
        } else if stp_accept_kw(st, "pub") or stp_accept_kw(st, "export") or stp_accept_kw(st, "inline") or stp_accept_kw(st, "extern") or stp_accept_kw(st, "comptime") then {
        } else if stp_accept_kw(st, "fn") then {
            let name = stp_expect_ident(st)
            stp_expect_sym(st, "(")
            let params = stp_parse_zig_params(st)
            stp_expect_sym(st, ")")
            let mutable ret = "unit"
            if not stp_is_sym(st, "{{") then {
                ret = stp_parse_zig_type(st)
            }
            let body = stp_parse_block(st, false)
            fns.push(StpFunc(stp_fn_name: name, stp_fn_params: params, stp_fn_ret: ret, stp_fn_body: body, stp_fn_is_test: false, stp_fn_is_bench: false, stp_fn_is_proto: false))
        } else if stp_accept_kw(st, "test") then {
            let mutable name = "test"
            let t = stp_peek(st)
            if t.stp_tk_kind == "str" then {
                name = t.stp_tk_text
                stp_advance(st)
            }
            let body = stp_parse_block(st, false)
            tests.push(StpFunc(stp_fn_name: name, stp_fn_params: [], stp_fn_ret: "unit", stp_fn_body: body, stp_fn_is_test: true, stp_fn_is_bench: false, stp_fn_is_proto: false))
        } else if stp_accept_kw(st, "const") or stp_accept_kw(st, "var") then {
            let mutable depth = 0
            let mutable running = true
            while running and not stp_at_eof(st) {
                if depth == 0 and stp_is_sym(st, ";") then {
                    running = false
                } else {
                    if stp_is_sym(st, "{{") or stp_is_sym(st, "(") then {
                        depth += 1
                    } else if stp_is_sym(st, "}}") or stp_is_sym(st, ")") then {
                        depth -= 1
                    }
                    stp_advance(st)
                }
            }
            stp_accept_sym(st, ";")
        } else {
            stp_advance(st)
        }
    }
    return StpParsed(stp_p_fns: fns, stp_p_tests: tests)
}

function stp_parse_rust_items(mutable st: StpPState, mutable fns: [StpFunc], mutable tests: [StpFunc]) {
    let mutable pending_test = false
    let mutable pending_bench = false
    while not stp_at_eof(st) and not stp_is_sym(st, "}}") {
        if stp_accept_sym(st, ";") then {
        } else if stp_accept_sym(st, "#") then {
            stp_accept_sym(st, "!")
            stp_expect_sym(st, "[")
            let mutable depth = 1
            let mutable words: [string] = []
            while depth > 0 and not stp_at_eof(st) {
                if stp_is_sym(st, "[") then {
                    depth += 1
                }
                if stp_is_sym(st, "]") then {
                    depth -= 1
                }
                if depth > 0 then {
                    let t = stp_peek(st)
                    if t.stp_tk_kind == "id" then {
                        words.push(t.stp_tk_text)
                    }
                }
                stp_advance(st)
            }
            if words.length() == 1 and words[0] == "test" then {
                pending_test = true
            } else if words.length() == 1 and words[0] == "bench" then {
                pending_bench = true
            }
        } else if stp_accept_kw(st, "pub") then {
        } else if stp_accept_kw(st, "use") then {
            while not stp_is_sym(st, ";") and not stp_at_eof(st) {
                stp_advance(st)
            }
            stp_accept_sym(st, ";")
        } else if stp_accept_kw(st, "mod") then {
            stp_expect_ident(st)
            if stp_accept_sym(st, "{{") then {
                stp_parse_rust_items(st, fns, tests)
                stp_expect_sym(st, "}}")
            } else {
                stp_accept_sym(st, ";")
            }
        } else if stp_accept_kw(st, "fn") then {
            let name = stp_expect_ident(st)
            stp_expect_sym(st, "(")
            let params = stp_parse_rust_params(st)
            stp_expect_sym(st, ")")
            let mutable ret = "unit"
            if stp_accept_sym(st, "->") then {
                ret = stp_parse_rust_type(st)
            }
            let body = stp_parse_block(st, ret != "unit")
            let is_test = pending_test or pending_bench
            let fd = StpFunc(stp_fn_name: name, stp_fn_params: params, stp_fn_ret: ret, stp_fn_body: body, stp_fn_is_test: pending_test, stp_fn_is_bench: pending_bench, stp_fn_is_proto: false)
            pending_test = false
            pending_bench = false
            if is_test then {
                tests.push(fd)
            } else {
                fns.push(fd)
            }
        } else if stp_accept_kw(st, "struct") or stp_accept_kw(st, "enum") or stp_accept_kw(st, "impl") or stp_accept_kw(st, "trait") then {
            let mutable depth = 0
            let mutable looping = true
            while looping and not stp_at_eof(st) {
                if stp_is_sym(st, "{{") then {
                    depth += 1
                    stp_advance(st)
                } else if stp_is_sym(st, "}}") then {
                    depth -= 1
                    stp_advance(st)
                    if depth <= 0 then {
                        looping = false
                    }
                } else if depth == 0 and stp_is_sym(st, ";") then {
                    stp_advance(st)
                    looping = false
                } else {
                    stp_advance(st)
                }
            }
        } else if stp_accept_kw(st, "const") or stp_accept_kw(st, "static") or stp_accept_kw(st, "type") then {
            while not stp_is_sym(st, ";") and not stp_at_eof(st) {
                stp_advance(st)
            }
            stp_accept_sym(st, ";")
        } else {
            stp_advance(st)
        }
    }
}

function stp_parse_rust_program(mutable st: StpPState) -> StpParsed {
    let mutable fns: [StpFunc] = []
    let mutable tests: [StpFunc] = []
    stp_parse_rust_items(st, fns, tests)
    return StpParsed(stp_p_fns: fns, stp_p_tests: tests)
}

function stp_parse_dialect(dialect: string, src: string) -> StpParsed {
    try {
        let toks = stp_tokenize(dialect, src)
        let mutable st = StpPState(stp_ps_toks: toks, stp_ps_pos: 0, stp_ps_dialect: dialect)
        if dialect == "c" then {
            return stp_parse_c_program(st)
        } else if dialect == "go" then {
            return stp_parse_go_program(st)
        } else if dialect == "zig" then {
            return stp_parse_zig_program(st)
        }
        return stp_parse_rust_program(st)
    } catch err: StpErr {
        stp_fail(stp_catch_text(err))
    }
    return StpParsed(stp_p_fns: [], stp_p_tests: [])
}

// ---------------------------------------------------------------- emitter

choice StpFPart {
    stp_fp_lit(text: string),
    stp_fp_arg(expr: StpExpr, conv: string),
}

record StpEmitter {
    stp_em_dialect: string,
    stp_em_funcs: [(string, [string], string)],
    stp_em_used: [string],
    stp_em_counter: integer,
    stp_em_in_test: boolean,
    stp_em_in_main: boolean,
    stp_em_vars: [(string, string)],
    stp_em_ret: string,
}

function stp_join_lines(lines: [string]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < lines.length() {
        if i > 0 then {
            out.append("\n")
        }
        out.append(lines[i])
        i += 1
    }
    return out.to_string()
}

function stp_use_helper(mutable em: StpEmitter, name: string) {
    if not stp_in_list(em.stp_em_used, name) then {
        em.stp_em_used.push(name)
    }
}

function stp_fresh(mutable em: StpEmitter, prefix: string) -> string {
    em.stp_em_counter += 1
    return "__x_tc_" + prefix + "_" + string(em.stp_em_counter)
}

function stp_sanitize_ident(s: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < s.length() {
        let c = s[i]
        if stp_is_ident_char(c) then {
            out.append_char(c)
        } else {
            out.append_char('_')
        }
        i += 1
    }
    let r = out.to_string()
    if r == "" then {
        return "v"
    }
    let code = r[0] as integer
    if code >= 48 and code <= 57 then {
        return "_" + r
    }
    return r
}

function stp_x_var(name: string) -> string {
    return "__v_" + stp_sanitize_ident(name)
}

constant STP_X_RESERVED: [string] = [
    "let", "mutable", "function", "return", "if", "then", "else", "while", "for", "in",
    "until", "through", "when", "is", "as", "and", "or", "not", "true", "false", "record",
    "choice", "module", "import", "export", "constant", "type", "alias", "newtype",
    "interface", "naked", "asm", "global", "where", "match", "try", "catch", "finally",
    "throw", "break", "continue", "print", "write_string", "exit_program", "length",
    "new_string_builder"]

function stp_x_fn_name(name: string) -> string {
    if name == "main" then {
        return "main"
    }
    if stp_in_list(STP_X_RESERVED, name) or stp_starts_with(name, "__x_tc_") then {
        return "__x_f_" + stp_sanitize_ident(name)
    }
    return name
}

function stp_x_type(t: string) -> string {
    if t == "int" or t == "testing" then {
        return "integer"
    }
    if t == "bool" then {
        return "boolean"
    }
    if t == "string" then {
        return "string"
    }
    return ""
}

function stp_default_value(t: string) -> string {
    if t == "string" then {
        return "\"\""
    }
    if t == "bool" then {
        return "false"
    }
    if t == "unit" then {
        return ""
    }
    return "0"
}

function stp_lookup_var(vars: [(string, string)], name: string) -> Option<string> {
    let mutable i = vars.length() - 1
    while i >= 0 {
        let pair = vars[i]
        let (n, t) = pair
        if n == name then {
            return Option.some(value: t)
        }
        i -= 1
    }
    return Option.none
}

function stp_call_type(mutable em: StpEmitter, name: string, args: [StpExpr]) -> string {
    if name == "strconv.Itoa" or name == "fmt.Sprintf" or name == "format!" or name == "fmt.Sprint" then {
        return "string"
    }
    if name == "len" then {
        return "int"
    }
    if stp_in_list(["int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16", "uint32", "uint64", "usize", "isize", "i32", "i64", "u32", "u64", "u8", "u16", "i8", "i16", "byte", "rune", "uintptr"], name) then {
        return "int"
    }
    if stp_in_list(["fmt.Println", "fmt.Printf", "fmt.Print", "println!", "print!", "eprintln!", "eprint!", "std.debug.print", "std.testing.expect", "std.testing.expectEqual", "assert_eq!", "assert!", "printf", "puts", "t.Errorf", "t.Error", "t.Fatalf", "t.Fatal", "t.Logf", "t.Log"], name) then {
        return "unit"
    }
    let mutable i = 0
    while i < em.stp_em_funcs.length() {
        let entry = em.stp_em_funcs[i]
        let (n, _pt, rt) = entry
        if n == name then {
            return rt
        }
        i += 1
    }
    stp_fail("unsupported call `" + name + "`")
    return "int"
}

function stp_type_of(mutable em: StpEmitter, e: StpExpr) -> string {
    when e.stp_expr_kind is {
        StpExprKind.stp_e_int(value: _) => { return "int" }
        StpExprKind.stp_e_char(value: _) => { return "int" }
        StpExprKind.stp_e_bool(value: _) => { return "bool" }
        StpExprKind.stp_e_str(value: _) => { return "string" }
        StpExprKind.stp_e_var(name: n) => {
            when stp_lookup_var(em.stp_em_vars, n) is {
                Option.some(value: t) => { return t }
                Option.none => { stp_fail("unknown variable `" + n + "`") }
            }
        }
        StpExprKind.stp_e_bin(op: op, left: a, right: b) => {
            if stp_in_list(["==", "!=", "<", "<=", ">", ">=", "&&", "||", "and", "or"], op) then {
                return "bool"
            }
            if op == "+" and (stp_type_of(em, a) == "string" or stp_type_of(em, b) == "string") then {
                return "string"
            }
            return "int"
        }
        StpExprKind.stp_e_un(op: op, operand: _) => {
            if op == "!" then {
                return "bool"
            }
            return "int"
        }
        StpExprKind.stp_e_call(name: n, args: args) => {
            return stp_call_type(em, n, args)
        }
        StpExprKind.stp_e_tuple(items: _) => {
            stp_fail("tuple expression is not allowed here")
        }
    }
    return "int"
}

function stp_emit_expr(mutable em: StpEmitter, e: StpExpr) -> string {
    when e.stp_expr_kind is {
        StpExprKind.stp_e_int(value: v) => { return string(v) }
        StpExprKind.stp_e_bool(value: b) => {
            if b then {
                return "true"
            }
            return "false"
        }
        StpExprKind.stp_e_str(value: s) => { return "\"" + stp_escape_x_string(s) + "\"" }
        StpExprKind.stp_e_char(value: c) => { return string(c) }
        StpExprKind.stp_e_var(name: n) => { return stp_x_var(n) }
        StpExprKind.stp_e_bin(op: op, left: a, right: b) => {
            if op == "&&" or op == "and" then {
                return "(" + stp_emit_cond(em, a) + " and " + stp_emit_cond(em, b) + ")"
            }
            if op == "||" or op == "or" then {
                return "(" + stp_emit_cond(em, a) + " or " + stp_emit_cond(em, b) + ")"
            }
            return "(" + stp_emit_expr(em, a) + " " + op + " " + stp_emit_expr(em, b) + ")"
        }
        StpExprKind.stp_e_un(op: op, operand: a) => {
            if op == "!" then {
                if stp_type_of(em, a) == "bool" then {
                    return "(not (" + stp_emit_expr(em, a) + "))"
                }
                return "((" + stp_emit_expr(em, a) + ") == 0)"
            }
            if op == "-" then {
                return "(-(" + stp_emit_expr(em, a) + "))"
            }
            return "(" + op + "(" + stp_emit_expr(em, a) + "))"
        }
        StpExprKind.stp_e_call(name: n, args: args) => {
            return stp_emit_call_expr(em, n, args)
        }
        StpExprKind.stp_e_tuple(items: _) => {
            stp_fail("tuple expression is not allowed here")
        }
    }
    return ""
}

function stp_emit_cond(mutable em: StpEmitter, e: StpExpr) -> string {
    let s = stp_emit_expr(em, e)
    if stp_type_of(em, e) == "bool" then {
        return "(" + s + ")"
    }
    return "((" + s + ") != 0)"
}

function stp_string_value_expr(mutable em: StpEmitter, e: StpExpr) -> string {
    let t = stp_type_of(em, e)
    if t == "string" then {
        return "(" + stp_emit_expr(em, e) + ")"
    }
    if t == "bool" then {
        stp_use_helper(em, "bool_str")
        return "__x_tc_bool_str(" + stp_emit_expr(em, e) + ")"
    }
    stp_use_helper(em, "int_str")
    return "__x_tc_int_str(" + stp_emit_expr(em, e) + ")"
}

function stp_expand_format(mutable em: StpEmitter, fmt: string, args: [StpExpr]) -> [StpFPart] {
    let mutable parts: [StpFPart] = []
    let mutable lit = new_string_builder()
    let mutable argi = 0
    let n = fmt.length()
    let mutable i = 0
    let mutable lit_has = false
    while i < n {
        let c = fmt[i]
        if em.stp_em_dialect == "c" or em.stp_em_dialect == "go" then {
            if c == '%' then {
                if i + 1 < n and fmt[i + 1] == '%' then {
                    lit.append_char('%')
                    lit_has = true
                    i += 2
                } else {
                    i += 1
                    let mutable conv_found = false
                    while i < n and not conv_found {
                        let cc = fmt[i]
                        if stp_in_list(["d", "i", "u", "x", "X", "o", "s", "c", "v", "q", "f", "g", "e", "p"], stp_substr(fmt, i, 1)) then {
                            conv_found = true
                        } else {
                            i += 1
                        }
                    }
                    if i >= n then {
                        stp_fail("incomplete format specifier")
                    }
                    let conv = stp_substr(fmt, i, 1)
                    i += 1
                    if lit_has then {
                        parts.push(StpFPart.stp_fp_lit(text: lit.to_string()))
                        lit.clear()
                        lit_has = false
                    }
                    if argi >= args.length() then {
                        stp_fail("format string has more placeholders than arguments")
                    }
                    parts.push(StpFPart.stp_fp_arg(expr: args[argi], conv: conv))
                    argi += 1
                }
            } else {
                lit.append_char(c)
                lit_has = true
                i += 1
            }
        } else {
            if c == '{' then {
                if i + 1 < n and fmt[i + 1] == '{' then {
                    lit.append_char('{')
                    lit_has = true
                    i += 2
                } else {
                    if lit_has then {
                        parts.push(StpFPart.stp_fp_lit(text: lit.to_string()))
                        lit.clear()
                        lit_has = false
                    }
                    i += 1
                    let mutable spec = new_string_builder()
                    while i < n and fmt[i] != '}' {
                        spec.append_char(fmt[i])
                        i += 1
                    }
                    if i >= n then {
                        stp_fail("unterminated format placeholder")
                    }
                    i += 1
                    if argi >= args.length() then {
                        stp_fail("format string has more placeholders than arguments")
                    }
                    parts.push(StpFPart.stp_fp_arg(expr: args[argi], conv: spec.to_string()))
                    argi += 1
                }
            } else if c == '}' then {
                if i + 1 < n and fmt[i + 1] == '}' then {
                    lit.append_char('}')
                    lit_has = true
                    i += 2
                } else {
                    lit.append_char('}')
                    lit_has = true
                    i += 1
                }
            } else {
                lit.append_char(c)
                lit_has = true
                i += 1
            }
        }
    }
    if lit_has then {
        parts.push(StpFPart.stp_fp_lit(text: lit.to_string()))
    }
    return parts
}

function stp_build_format_string(mutable em: StpEmitter, fmt: string, args: [StpExpr]) -> string {
    let parts = stp_expand_format(em, fmt, args)
    let mutable pieces: [string] = []
    let mutable i = 0
    while i < parts.length() {
        when parts[i] is {
            StpFPart.stp_fp_lit(text: s) => {
                if s != "" then {
                    pieces.push("\"" + stp_escape_x_string(s) + "\"")
                }
            }
            StpFPart.stp_fp_arg(expr: e, conv: _) => {
                pieces.push(stp_string_value_expr(em, e))
            }
        }
        i += 1
    }
    if pieces.length() == 0 then {
        return "\"\""
    }
    if pieces.length() == 1 then {
        return pieces[0]
    }
    return "(" + strings.join(pieces, " + ") + ")"
}

function stp_emit_print_parts(mutable em: StpEmitter, parts: [StpFPart]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < parts.length() {
        when parts[i] is {
            StpFPart.stp_fp_lit(text: s) => {
                if s != "" then {
                    out.push("write_string(\"" + stp_escape_x_string(s) + "\")")
                }
            }
            StpFPart.stp_fp_arg(expr: e, conv: _) => {
                let t = stp_type_of(em, e)
                if t == "string" then {
                    out.push("write_string(" + stp_emit_expr(em, e) + ")")
                } else if t == "bool" then {
                    stp_use_helper(em, "print_bool")
                    out.push("__x_tc_print_bool(" + stp_emit_expr(em, e) + ")")
                } else {
                    stp_use_helper(em, "print_int")
                    out.push("__x_tc_print_int(" + stp_emit_expr(em, e) + ")")
                }
            }
        }
        i += 1
    }
    return out
}

function stp_emit_print_args(mutable em: StpEmitter, args: [StpExpr], spaces: boolean, newline: boolean) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < args.length() {
        if spaces and i > 0 then {
            out.push("write_string(\" \")")
        }
        let a = args[i]
        let t = stp_type_of(em, a)
        if t == "string" then {
            out.push("write_string(" + stp_emit_expr(em, a) + ")")
        } else if t == "bool" then {
            stp_use_helper(em, "print_bool")
            out.push("__x_tc_print_bool(" + stp_emit_expr(em, a) + ")")
        } else {
            stp_use_helper(em, "print_int")
            out.push("__x_tc_print_int(" + stp_emit_expr(em, a) + ")")
        }
        i += 1
    }
    if newline then {
        out.push("write_string(\"\\n\")")
    }
    return out
}

function stp_emit_format_to_stdout(mutable em: StpEmitter, fmt: string, args: [StpExpr]) -> [string] {
    return stp_emit_print_parts(em, stp_expand_format(em, fmt, args))
}

function stp_wrap_lines(ind: string, lines: [string]) -> string {
    let mutable out: [string] = []
    let mutable i = 0
    while i < lines.length() {
        out.push(ind + lines[i])
        i += 1
    }
    return stp_join_lines(out)
}

function stp_emit_call_expr(mutable em: StpEmitter, name: string, args: [StpExpr]) -> string {
    if name == "strconv.Itoa" then {
        if args.length() == 1 then {
            stp_use_helper(em, "int_str")
            return "__x_tc_int_str(" + stp_emit_expr(em, args[0]) + ")"
        }
        stp_fail("strconv.Itoa expects one argument")
    }
    if name == "fmt.Sprintf" or name == "format!" then {
        if args.length() >= 1 then {
            when args[0].stp_expr_kind is {
                StpExprKind.stp_e_str(value: fmt) => {
                    let mutable rest: [StpExpr] = []
                    let mutable i = 1
                    while i < args.length() {
                        rest.push(args[i])
                        i += 1
                    }
                    return stp_build_format_string(em, fmt, rest)
                }
                _ => { stp_fail(name + " requires a literal format string") }
            }
        }
        stp_fail(name + " requires a literal format string")
    }
    if name == "fmt.Sprint" then {
        let mutable pieces: [string] = []
        let mutable i = 0
        while i < args.length() {
            pieces.push(stp_string_value_expr(em, args[i]))
            i += 1
        }
        if pieces.length() == 0 then {
            return "\"\""
        }
        if pieces.length() == 1 then {
            return pieces[0]
        }
        return "(" + strings.join(pieces, " + ") + ")"
    }
    if name == "len" then {
        if args.length() == 1 then {
            when args[0].stp_expr_kind is {
                StpExprKind.stp_e_str(value: s) => { return string(s.length()) }
                _ => { stp_fail("len() is only supported on string literals") }
            }
        }
        stp_fail("len() is only supported on string literals")
    }
    if stp_in_list(["int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16", "uint32", "uint64", "usize", "isize", "i32", "i64", "u32", "u64", "u8", "u16", "i8", "i16", "byte", "rune", "uintptr"], name) then {
        if args.length() == 1 then {
            return stp_emit_expr(em, args[0])
        }
        stp_fail(name + " expects one argument")
    }
    let mutable i = 0
    while i < em.stp_em_funcs.length() {
        let entry = em.stp_em_funcs[i]
        let (n, _pt, _rt) = entry
        if n == name then {
            let mutable rendered: [string] = []
            let mutable ai = 0
            while ai < args.length() {
                rendered.push(stp_emit_expr(em, args[ai]))
                ai += 1
            }
            return stp_x_fn_name(name) + "(" + strings.join(rendered, ", ") + ")"
        }
        i += 1
    }
    stp_fail("unsupported call `" + name + "`")
    return ""
}

function stp_emit_stmt(mutable em: StpEmitter, indent: integer, s: StpStmt) -> string {
    let ind = strings.repeat(" ", indent)
    let sub_indent = indent + 4
    let sub = strings.repeat(" ", sub_indent)
    when s.stp_stmt_kind is {
        StpStmtKind.stp_s_decl(name: name, typ: typ_opt, init: init_opt) => {
            let mutable t = "int"
            when typ_opt is {
                Option.some(value: tt) => { t = tt }
                Option.none => {
                    when init_opt is {
                        Option.some(value: e) => { t = stp_type_of(em, e) }
                        Option.none => { t = "int" }
                    }
                }
            }
            let mutable init = stp_default_value(t)
            when init_opt is {
                Option.some(value: e) => { init = stp_emit_expr(em, e) }
                Option.none => { }
            }
            em.stp_em_vars.push((name, t))
            return ind + "let mutable " + stp_x_var(name) + " = " + init
        }
        StpStmtKind.stp_s_assign(name: name, op: op, value: e) => {
            let v = stp_x_var(name)
            if op == "=" then {
                return ind + v + " = " + stp_emit_expr(em, e)
            }
            let bop = stp_substr(op, 0, op.length() - 1)
            return ind + v + " = (" + v + " " + bop + " " + stp_emit_expr(em, e) + ")"
        }
        StpStmtKind.stp_s_incdec(name: name, inc: inc) => {
            let v = stp_x_var(name)
            if inc then {
                return ind + v + " = (" + v + " + 1)"
            }
            return ind + v + " = (" + v + " - 1)"
        }
        StpStmtKind.stp_s_if(cond: cond, then_body: then_s, else_body: else_s) => {
            let mutable th_lines: [string] = []
            let mutable i = 0
            while i < then_s.length() {
                th_lines.push(stp_emit_stmt(em, sub_indent, then_s[i]))
                i += 1
            }
            let th = stp_join_lines(th_lines)
            if else_s.length() == 0 then {
                return ind + "if " + stp_emit_cond(em, cond) + " then {{\n" + th + "\n" + ind + "}}"
            }
            let mutable el_lines: [string] = []
            i = 0
            while i < else_s.length() {
                el_lines.push(stp_emit_stmt(em, sub_indent, else_s[i]))
                i += 1
            }
            let el = stp_join_lines(el_lines)
            return ind + "if " + stp_emit_cond(em, cond) + " then {{\n" + th + "\n" + ind + "}} else {{\n" + el + "\n" + ind + "}}"
        }
        StpStmtKind.stp_s_while(cond: cond, body: body) => {
            let mutable lines: [string] = []
            let mutable i = 0
            while i < body.length() {
                lines.push(stp_emit_stmt(em, sub_indent, body[i]))
                i += 1
            }
            return ind + "while " + stp_emit_cond(em, cond) + " {{\n" + stp_join_lines(lines) + "\n" + ind + "}}"
        }
        StpStmtKind.stp_s_for(init: init, cond: cond, step: step, body: body) => {
            let mutable parts: [string] = []
            when init is {
                Option.some(value: i0) => { parts.push(stp_emit_stmt(em, indent, i0)) }
                Option.none => { }
            }
            let mutable c = "true"
            when cond is {
                Option.some(value: c0) => { c = stp_emit_cond(em, c0) }
                Option.none => { }
            }
            let mutable inner: [string] = []
            let mutable i = 0
            while i < body.length() {
                inner.push(stp_emit_stmt(em, sub_indent, body[i]))
                i += 1
            }
            when step is {
                Option.some(value: st) => { inner.push(stp_emit_stmt(em, sub_indent, st)) }
                Option.none => { }
            }
            parts.push(ind + "while " + c + " {{\n" + stp_join_lines(inner) + "\n" + ind + "}}")
            return stp_join_lines(parts)
        }
        StpStmtKind.stp_s_return(value: value) => {
            if em.stp_em_in_test then {
                when value is {
                    Option.some(value: x) => { return ind + "return " + stp_emit_expr(em, x) }
                    Option.none => { return ind + "return __x_tc_test_fail" }
                }
            }
            if em.stp_em_in_main then {
                when value is {
                    Option.some(value: x) => { return ind + "return " + stp_emit_expr(em, x) }
                    Option.none => { return ind + "return 0" }
                }
            }
            if em.stp_em_ret == "unit" then {
                return ind + "return"
            }
            when value is {
                Option.some(value: x) => { return ind + "return " + stp_emit_expr(em, x) }
                Option.none => { return ind + "return " + stp_default_value(em.stp_em_ret) }
            }
        }
        StpStmtKind.stp_s_break => { return ind + "break" }
        StpStmtKind.stp_s_continue => { return ind + "continue" }
        StpStmtKind.stp_s_block(stmts: stmts) => {
            let mutable lines: [string] = []
            let mutable i = 0
            while i < stmts.length() {
                lines.push(stp_emit_stmt(em, indent, stmts[i]))
                i += 1
            }
            return stp_join_lines(lines)
        }
        StpStmtKind.stp_s_assert_eq(left: a, right: b) => {
            let mutable inner: [string] = ["write_string(\"assertion failed\\n\")"]
            if em.stp_em_in_test then {
                inner.push("__x_tc_test_fail = 1")
            }
            let mutable inner_lines: [string] = []
            let mutable i = 0
            while i < inner.length() {
                inner_lines.push(sub + inner[i])
                i += 1
            }
            return ind + "if not ((" + stp_emit_expr(em, a) + ") == (" + stp_emit_expr(em, b) + ")) then {{\n" + stp_join_lines(inner_lines) + "\n" + ind + "}}"
        }
        StpStmtKind.stp_s_assert(cond: c) => {
            let mutable inner: [string] = ["write_string(\"assertion failed\\n\")"]
            if em.stp_em_in_test then {
                inner.push("__x_tc_test_fail = 1")
            }
            let mutable inner_lines: [string] = []
            let mutable i = 0
            while i < inner.length() {
                inner_lines.push(sub + inner[i])
                i += 1
            }
            return ind + "if not (" + stp_emit_cond(em, c) + ") then {{\n" + stp_join_lines(inner_lines) + "\n" + ind + "}}"
        }
        StpStmtKind.stp_s_expr(value: e) => {
            return stp_emit_expr_stmt(em, ind, e)
        }
    }
    return ""
}

function stp_emit_expr_stmt(mutable em: StpEmitter, ind: string, e: StpExpr) -> string {
    when e.stp_expr_kind is {
        StpExprKind.stp_e_call(name: name, args: args) => {
            if name == "fmt.Println" then {
                return stp_wrap_lines(ind, stp_emit_print_args(em, args, true, true))
            }
            if name == "fmt.Print" then {
                return stp_wrap_lines(ind, stp_emit_print_args(em, args, false, false))
            }
            if name == "fmt.Printf" then {
                if args.length() >= 1 then {
                    when args[0].stp_expr_kind is {
                        StpExprKind.stp_e_str(value: fmt) => {
                            let mutable rest: [StpExpr] = []
                            let mutable i = 1
                            while i < args.length() {
                                rest.push(args[i])
                                i += 1
                            }
                            return stp_wrap_lines(ind, stp_emit_format_to_stdout(em, fmt, rest))
                        }
                        _ => { stp_fail("fmt.Printf requires a literal format string") }
                    }
                }
                stp_fail("fmt.Printf requires a literal format string")
            }
            if name == "println!" or name == "eprintln!" or name == "print!" or name == "eprint!" then {
                if args.length() >= 1 then {
                    when args[0].stp_expr_kind is {
                        StpExprKind.stp_e_str(value: fmt) => {
                            let mutable rest: [StpExpr] = []
                            let mutable i = 1
                            while i < args.length() {
                                rest.push(args[i])
                                i += 1
                            }
                            let mutable lines = stp_emit_format_to_stdout(em, fmt, rest)
                            if name == "println!" or name == "eprintln!" then {
                                lines.push("write_string(\"\\n\")")
                            }
                            return stp_wrap_lines(ind, lines)
                        }
                        _ => { stp_fail("println!/print! require a literal format string") }
                    }
                }
                stp_fail("println!/print! require a literal format string")
            }
            if name == "std.debug.print" then {
                if args.length() >= 1 then {
                    when args[0].stp_expr_kind is {
                        StpExprKind.stp_e_str(value: fmt) => {
                            let mutable tuple_args: [StpExpr] = []
                            if args.length() == 2 then {
                                when args[1].stp_expr_kind is {
                                    StpExprKind.stp_e_tuple(items: l) => {
                                        let mutable i = 0
                                        while i < l.length() {
                                            tuple_args.push(l[i])
                                            i += 1
                                        }
                                    }
                                    _ => { stp_fail("std.debug.print expects a .{{...}} argument tuple") }
                                }
                            } else if args.length() > 2 then {
                                stp_fail("std.debug.print expects a .{{...}} argument tuple")
                            }
                            return stp_wrap_lines(ind, stp_emit_format_to_stdout(em, fmt, tuple_args))
                        }
                        _ => { stp_fail("std.debug.print requires a literal format string") }
                    }
                }
                stp_fail("std.debug.print requires a literal format string")
            }
            if name == "printf" then {
                if args.length() >= 1 then {
                    when args[0].stp_expr_kind is {
                        StpExprKind.stp_e_str(value: fmt) => {
                            let mutable rest: [StpExpr] = []
                            let mutable i = 1
                            while i < args.length() {
                                rest.push(args[i])
                                i += 1
                            }
                            return stp_wrap_lines(ind, stp_emit_format_to_stdout(em, fmt, rest))
                        }
                        _ => { stp_fail("printf requires a literal format string") }
                    }
                }
                stp_fail("printf requires a literal format string")
            }
            if name == "puts" and args.length() == 1 then {
                let mutable lines: [string] = ["write_string(" + stp_emit_expr(em, args[0]) + ")", "write_string(\"\\n\")"]
                return stp_wrap_lines(ind, lines)
            }
            if name == "std.testing.expect" and args.length() == 1 then {
                let mutable inner: [string] = ["write_string(\"expect failed\\n\")"]
                if em.stp_em_in_test then {
                    inner.push("__x_tc_test_fail = 1")
                }
                let mutable lines: [string] = []
                let mutable i = 0
                while i < inner.length() {
                    lines.push("    " + inner[i])
                    i += 1
                }
                return ind + "if not (" + stp_emit_cond(em, args[0]) + ") then {{\n" + stp_join_lines(lines) + "\n" + ind + "}}"
            }
            if name == "std.testing.expectEqual" and args.length() == 2 then {
                let mutable inner: [string] = ["write_string(\"expectEqual failed\\n\")"]
                if em.stp_em_in_test then {
                    inner.push("__x_tc_test_fail = 1")
                }
                let mutable lines: [string] = []
                let mutable i = 0
                while i < inner.length() {
                    lines.push("    " + inner[i])
                    i += 1
                }
                return ind + "if not ((" + stp_emit_expr(em, args[0]) + ") == (" + stp_emit_expr(em, args[1]) + ")) then {{\n" + stp_join_lines(lines) + "\n" + ind + "}}"
            }
            if name == "assert_eq!" and args.length() == 2 then {
                return stp_emit_stmt(em, ind.length(), stp_mk_stmt(StpStmtKind.stp_s_assert_eq(left: args[0], right: args[1])))
            }
            if name == "assert!" and args.length() == 1 then {
                return stp_emit_stmt(em, ind.length(), stp_mk_stmt(StpStmtKind.stp_s_assert(cond: args[0])))
            }
            if name == "t.Errorf" or name == "t.Error" then {
                let mutable lines: [string] = []
                if args.length() >= 1 then {
                    when args[0].stp_expr_kind is {
                        StpExprKind.stp_e_str(value: fmt) => {
                            let mutable rest: [StpExpr] = []
                            let mutable i = 1
                            while i < args.length() {
                                rest.push(args[i])
                                i += 1
                            }
                            let ls = stp_emit_format_to_stdout(em, fmt, rest)
                            let mutable j = 0
                            while j < ls.length() {
                                lines.push(ls[j])
                                j += 1
                            }
                        }
                        _ => {
                            let ls = stp_emit_print_args(em, args, true, false)
                            let mutable j = 0
                            while j < ls.length() {
                                lines.push(ls[j])
                                j += 1
                            }
                        }
                    }
                }
                lines.push("__x_tc_test_fail = 1")
                return stp_wrap_lines(ind, lines)
            }
            if name == "t.Fatalf" or name == "t.Fatal" then {
                let mutable lines: [string] = []
                if args.length() >= 1 then {
                    when args[0].stp_expr_kind is {
                        StpExprKind.stp_e_str(value: fmt) => {
                            let mutable rest: [StpExpr] = []
                            let mutable i = 1
                            while i < args.length() {
                                rest.push(args[i])
                                i += 1
                            }
                            let ls = stp_emit_format_to_stdout(em, fmt, rest)
                            let mutable j = 0
                            while j < ls.length() {
                                lines.push(ls[j])
                                j += 1
                            }
                        }
                        _ => {
                            let ls = stp_emit_print_args(em, args, true, false)
                            let mutable j = 0
                            while j < ls.length() {
                                lines.push(ls[j])
                                j += 1
                            }
                        }
                    }
                }
                lines.push("return 1")
                return stp_wrap_lines(ind, lines)
            }
            if name == "t.Logf" and args.length() >= 1 then {
                when args[0].stp_expr_kind is {
                    StpExprKind.stp_e_str(value: fmt) => {
                        let mutable rest: [StpExpr] = []
                        let mutable i = 1
                        while i < args.length() {
                            rest.push(args[i])
                            i += 1
                        }
                        let mutable lines = stp_emit_format_to_stdout(em, fmt, rest)
                        lines.push("write_string(\"\\n\")")
                        return stp_wrap_lines(ind, lines)
                    }
                    _ => { }
                }
            }
            if name == "t.Log" then {
                return stp_wrap_lines(ind, stp_emit_print_args(em, args, true, true))
            }
        }
        _ => { }
    }
    return ind + stp_emit_expr(em, e)
}

function stp_make_emitter(dialect: string, funcs: [StpFunc]) -> StpEmitter {
    let mutable efuncs: [(string, [string], string)] = []
    let mutable i = 0
    while i < funcs.length() {
        let f = funcs[i]
        let mutable pts: [string] = []
        let mutable pi = 0
        while pi < f.stp_fn_params.length() {
            let pair = f.stp_fn_params[pi]
            let (_n, t) = pair
            pts.push(t)
            pi += 1
        }
        efuncs.push((f.stp_fn_name, pts, f.stp_fn_ret))
        i += 1
    }
    return StpEmitter(stp_em_dialect: dialect, stp_em_funcs: efuncs, stp_em_used: [], stp_em_counter: 0, stp_em_in_test: false, stp_em_in_main: false, stp_em_vars: [], stp_em_ret: "unit")
}

function stp_emit_function(mutable em: StpEmitter, fd: StpFunc, xname: string, as_test: boolean) -> string {
    em.stp_em_vars = []
    let mutable pi = 0
    while pi < fd.stp_fn_params.length() {
        em.stp_em_vars.push(fd.stp_fn_params[pi])
        pi += 1
    }
    em.stp_em_ret = fd.stp_fn_ret
    em.stp_em_in_test = as_test
    em.stp_em_in_main = (xname == "main")
    let mutable xparams: [string] = []
    pi = 0
    while pi < fd.stp_fn_params.length() {
        let pair = fd.stp_fn_params[pi]
        let (n, t) = pair
        if t != "testing" then {
            xparams.push(stp_x_var(n) + ": " + stp_x_type(t))
        }
        pi += 1
    }
    let params_str = strings.join(xparams, ", ")
    let mutable body_lines: [string] = []
    let mutable i = 0
    while i < fd.stp_fn_body.length() {
        body_lines.push(stp_emit_stmt(em, 4, fd.stp_fn_body[i]))
        i += 1
    }
    let body = stp_join_lines(body_lines)
    if as_test then {
        return "function " + xname + "() -> integer {{\n    let mutable __x_tc_test_fail = 0\n" + body + "\n    return __x_tc_test_fail\n}}\n"
    }
    let mutable ret_str = ""
    if xname == "main" then {
        ret_str = " -> integer"
    } else if fd.stp_fn_ret == "unit" then {
        ret_str = ""
    } else {
        ret_str = " -> " + stp_x_type(fd.stp_fn_ret)
    }
    let mutable tail = ""
    if xname == "main" then {
        tail = "\n    return 0"
    } else if fd.stp_fn_ret == "unit" then {
        tail = ""
    } else {
        tail = "\n    return " + stp_default_value(fd.stp_fn_ret)
    }
    return "function " + xname + "(" + params_str + ")" + ret_str + " {{\n" + body + tail + "\n}}\n"
}

function stp_emit_c_main_function(mutable em: StpEmitter, f: StpFunc) -> string {
    let inner = stp_emit_function(em, f, "__x_tc_c_main", false)
    let mutable body = ""
    if f.stp_fn_ret == "unit" then {
        body = "    __x_tc_c_main()\n    exit_program(0)\n"
    } else {
        body = "    let __x_tc_main_rc = __x_tc_c_main()\n    exit_program(__x_tc_main_rc)\n"
    }
    return inner + "function main() -> integer {{\n" + body + "    return 0\n}}\n"
}

function stp_merge_parsed(ps: [StpParsed]) -> StpParsed {
    let mutable fns: [StpFunc] = []
    let mutable tests: [StpFunc] = []
    let mutable i = 0
    while i < ps.length() {
        let p = ps[i]
        let mutable j = 0
        while j < p.stp_p_fns.length() {
            fns.push(p.stp_p_fns[j])
            j += 1
        }
        j = 0
        while j < p.stp_p_tests.length() {
            tests.push(p.stp_p_tests[j])
            j += 1
        }
        i += 1
    }
    return StpParsed(stp_p_fns: fns, stp_p_tests: tests)
}

function stp_emit_build(dialect: string, p: StpParsed) -> (string, [string]) {
    let mutable em = stp_make_emitter(dialect, p.stp_p_fns)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < p.stp_p_fns.length() {
        let f = p.stp_p_fns[i]
        if not f.stp_fn_is_proto then {
            if dialect == "c" and f.stp_fn_name == "main" and f.stp_fn_params.length() == 0 then {
                out.append(stp_emit_c_main_function(em, f))
            } else {
                out.append(stp_emit_function(em, f, stp_x_fn_name(f.stp_fn_name), false))
            }
        }
        i += 1
    }
    return (out.to_string(), em.stp_em_used)
}

function stp_go_test_match(filter: string, name: string) -> boolean {
    if filter == "" then {
        return true
    }
    if filter == "." then {
        return true
    }
    let n = filter.length()
    let starts_caret = n > 0 and filter[0] == '^'
    let ends_dollar = n > 0 and filter[n - 1] == '$'
    let mutable a = 0
    if starts_caret then {
        a = 1
    }
    let mutable b = n
    if ends_dollar then {
        b = n - 1
    }
    let mutable pat = ""
    if b > a then {
        pat = stp_substr(filter, a, b - a)
    }
    if starts_caret and ends_dollar then {
        return name == pat
    }
    if starts_caret then {
        return name.length() >= pat.length() and stp_substr(name, 0, pat.length()) == pat
    }
    if ends_dollar then {
        return name.length() >= pat.length() and stp_substr(name, name.length() - pat.length(), pat.length()) == pat
    }
    return stp_contains(name, pat)
}

function stp_go_test_harness_body(entries: [(string, string)], filter: string, list_only: boolean) -> string {
    let mutable matched: [(string, string)] = []
    let mutable i = 0
    while i < entries.length() {
        let entry = entries[i]
        let (name, _xname) = entry
        if stp_go_test_match(filter, name) then {
            matched.push(entry)
        }
        i += 1
    }
    let mutable b = new_string_builder()
    if list_only then {
        let mutable j = 0
        while j < matched.length() {
            let entry = matched[j]
            let (name, _xname) = entry
            b.append("    write_string(\"" + stp_escape_x_string(name) + "\\n\")\n")
            j += 1
        }
        b.append("    return 0\n")
    } else {
        b.append("    let mutable __x_tc_total_fail = 0\n")
        let mutable j = 0
        while j < matched.length() {
            let entry = matched[j]
            let (name, xname) = entry
            let en = stp_escape_x_string(name)
            let v = "__x_tc_res_" + string(j)
            b.append("    write_string(\"=== RUN   " + en + "\\n\")\n")
            b.append("    let " + v + " = " + xname + "()\n")
            b.append("    if " + v + " == 0 then {{\n        write_string(\"--- PASS: " + en + " (0.00s)\\n\")\n    }} else {{\n        write_string(\"--- FAIL: " + en + " (0.00s)\\n\")\n        __x_tc_total_fail = __x_tc_total_fail + 1\n    }}\n")
            j += 1
        }
        b.append("    if __x_tc_total_fail == 0 then {{\n        write_string(\"PASS\\n\")\n        write_string(\"ok  x-go-test 0.00s\\n\")\n        return 0\n    }}\n")
        b.append("    write_string(\"FAIL\\n\")\n    write_string(\"FAIL x-go-test 0.00s\\n\")\n    return 1\n")
    }
    return "function main() -> integer {{\n" + b.to_string() + "}}\n"
}

function stp_zig_test_harness_body(entries: [(string, string)]) -> string {
    let mutable b = new_string_builder()
    b.append("    let mutable __x_tc_total_fail = 0\n")
    let mutable i = 0
    while i < entries.length() {
        let entry = entries[i]
        let (name, xname) = entry
        let en = stp_escape_x_string(name)
        let v = "__x_tc_res_" + string(i)
        b.append("    write_string(\"" + string(i + 1) + "/" + string(entries.length()) + " " + en + "... \")\n")
        b.append("    let " + v + " = " + xname + "()\n")
        b.append("    if " + v + " == 0 then {{\n        write_string(\"OK\\n\")\n    }} else {{\n        write_string(\"FAIL\\n\")\n        __x_tc_total_fail = __x_tc_total_fail + 1\n    }}\n")
        i += 1
    }
    b.append("    if __x_tc_total_fail == 0 then {{\n        write_string(\"All " + string(entries.length()) + " tests passed.\\n\")\n        return 0\n    }}\n")
    b.append("    write_string(\"Tests failed.\\n\")\n    return 1\n")
    return "function main() -> integer {{\n" + b.to_string() + "}}\n"
}

function stp_rust_test_harness_body(entries: [(string, string)]) -> string {
    let mutable b = new_string_builder()
    b.append("    write_string(\"running " + string(entries.length()) + " tests\\n\")\n")
    b.append("    let mutable __x_tc_total_fail = 0\n")
    let mutable i = 0
    while i < entries.length() {
        let entry = entries[i]
        let (name, xname) = entry
        let en = stp_escape_x_string(name)
        let v = "__x_tc_res_" + string(i)
        b.append("    let " + v + " = " + xname + "()\n")
        b.append("    if " + v + " == 0 then {{\n        write_string(\"test " + en + " ... ok\\n\")\n    }} else {{\n        write_string(\"test " + en + " ... FAILED\\n\")\n        __x_tc_total_fail = __x_tc_total_fail + 1\n    }}\n")
        i += 1
    }
    b.append("    if __x_tc_total_fail == 0 then {{\n        write_string(\"test result: ok. " + string(entries.length()) + " passed; 0 failed; 0 ignored\\n\")\n        return 0\n    }}\n")
    b.append("    write_string(\"test result: FAILED.\\n\")\n    return 1\n")
    return "function main() -> integer {{\n" + b.to_string() + "}}\n"
}

function stp_rust_bench_harness_body(entries: [(string, string)]) -> string {
    let mutable b = new_string_builder()
    b.append("    write_string(\"running " + string(entries.length()) + " benchmarks\\n\")\n")
    b.append("    let mutable __x_tc_total_fail = 0\n")
    let rounds = 5
    let iters = 500
    let mutable i = 0
    while i < entries.length() {
        let entry = entries[i]
        let (name, xname) = entry
        let en = stp_escape_x_string(name)
        let p = "__x_tc_b" + string(i) + "_"
        b.append("    let " + p + "v = " + xname + "()\n")
        b.append("    if " + p + "v == 0 then {{\n")
        b.append("        let mutable " + p + "first = 0\n")
        b.append("        let mutable " + p + "sumd = 0\n")
        b.append("        let mutable " + p + "sumsqd = 0\n")
        b.append("        let mutable " + p + "round = 0\n")
        b.append("        while " + p + "round < " + string(rounds) + " {{\n")
        b.append("            let " + p + "start = _runtime_time_monotonic_ns()\n")
        b.append("            let mutable " + p + "k = 0\n")
        b.append("            while " + p + "k < " + string(iters) + " {{\n")
        b.append("                let " + p + "r = " + xname + "()\n")
        b.append("                " + p + "k = " + p + "k + 1\n")
        b.append("            }}\n")
        b.append("            let " + p + "elapsed = _runtime_time_monotonic_ns() - " + p + "start\n")
        b.append("            let " + p + "per = " + p + "elapsed / " + string(iters) + "\n")
        b.append("            if " + p + "round == 0 then {{ " + p + "first = " + p + "per }}\n")
        b.append("            let " + p + "d = " + p + "per - " + p + "first\n")
        b.append("            " + p + "sumd = " + p + "sumd + " + p + "d\n")
        b.append("            " + p + "sumsqd = " + p + "sumsqd + " + p + "d * " + p + "d\n")
        b.append("            " + p + "round = " + p + "round + 1\n")
        b.append("        }}\n")
        b.append("        let " + p + "meand = " + p + "sumd / " + string(rounds) + "\n")
        b.append("        let " + p + "mean = " + p + "first + " + p + "meand\n")
        b.append("        let mutable " + p + "var = " + p + "sumsqd / " + string(rounds) + " - " + p + "meand * " + p + "meand\n")
        b.append("        if " + p + "var < 0 then {{\n            " + p + "var = 0\n        }}\n")
        b.append("        let mutable " + p + "sd = 0\n")
        b.append("        if " + p + "var > 0 then {{\n")
        b.append("            let mutable " + p + "g = " + p + "var\n")
        b.append("            while " + p + "g > " + p + "var / " + p + "g {{\n")
        b.append("                " + p + "g = (" + p + "g + " + p + "var / " + p + "g) / 2\n")
        b.append("            }}\n")
        b.append("            " + p + "sd = " + p + "g\n")
        b.append("        }}\n")
        b.append("        write_string(\"test " + en + " ... bench: \" + string(" + p + "mean) + \" ns/iter (+/- \" + string(" + p + "sd) + \")\\n\")\n")
        b.append("    }} else {{\n        write_string(\"test " + en + " ... FAILED\\n\")\n        __x_tc_total_fail = __x_tc_total_fail + 1\n    }}\n")
        i += 1
    }
    b.append("    if __x_tc_total_fail == 0 then {{\n        write_string(\"test result: ok. " + string(entries.length()) + " benchmarks passed; 0 failed; 0 ignored\\n\")\n        return 0\n    }}\n")
    b.append("    write_string(\"test result: FAILED.\\n\")\n    return 1\n")
    return "function main() -> integer {{\n" + b.to_string() + "}}\n"
}

function stp_emit_harness(dialect: string, funcs: [StpFunc], tests: [StpFunc], kind: string, prefix: string, filter: string, list_only: boolean) -> (string, [string]) {
    let mutable all_funcs: [StpFunc] = []
    let mutable ai = 0
    while ai < funcs.length() {
        all_funcs.push(funcs[ai])
        ai += 1
    }
    ai = 0
    while ai < tests.length() {
        all_funcs.push(tests[ai])
        ai += 1
    }
    let mutable em = stp_make_emitter(dialect, all_funcs)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < funcs.length() {
        let f = funcs[i]
        if (not f.stp_fn_is_proto) and f.stp_fn_name != "main" then {
            out.append(stp_emit_function(em, f, stp_x_fn_name(f.stp_fn_name), false))
        }
        i += 1
    }
    let mutable entries: [(string, string)] = []
    i = 0
    while i < tests.length() {
        let f = tests[i]
        let xname = prefix + "_" + string(i)
        out.append(stp_emit_function(em, f, xname, true))
        entries.push((f.stp_fn_name, xname))
        i += 1
    }
    let mutable harness = ""
    if kind == "go" then {
        harness = stp_go_test_harness_body(entries, filter, list_only)
    } else if kind == "zig" then {
        harness = stp_zig_test_harness_body(entries)
    } else if kind == "rust_bench" then {
        harness = stp_rust_bench_harness_body(entries)
    } else {
        harness = stp_rust_test_harness_body(entries)
    }
    out.append(harness)
    return (out.to_string(), em.stp_em_used)
}

function stp_build_source(dialect: string, p: StpParsed) -> (string, string, [string]) {
    let pair = stp_emit_build(dialect, p)
    let (body, used) = pair
    return (stp_prelude_for(used) + body, body, used)
}

// ---------------------------------------------------------------- formatters

function stp_format_source(text: string, unit_indent: string) -> string {
    let lines = strings.lines(text)
    let mutable out = new_string_builder()
    let mutable depth = 0
    let mutable in_block = false
    let mutable in_raw = false
    let mutable li = 0
    while li < lines.length() {
        let line = lines[li]
        let trimmed = strings.trim(line)
        if trimmed == "" then {
            out.append("\n")
        } else {
            let starts_close = trimmed.length() > 0 and trimmed[0] == '}'
            let mutable indent_depth = depth
            if starts_close and depth > 0 then {
                indent_depth = depth - 1
            }
            let mutable k = 0
            while k < indent_depth {
                out.append(unit_indent)
                k += 1
            }
            out.append(trimmed)
            out.append("\n")
            let n = line.length()
            let mutable i = 0
            let mutable delta = 0
            let mutable in_str = false
            let mutable in_char = false
            while i < n {
                let c = line[i]
                if in_block then {
                    if c == '*' and i + 1 < n and line[i + 1] == '/' then {
                        in_block = false
                        i += 2
                    } else {
                        i += 1
                    }
                } else if in_raw then {
                    if c == '`' then {
                        in_raw = false
                        i += 1
                    } else {
                        i += 1
                    }
                } else if in_str then {
                    if c == '\\' then {
                        i += 2
                    } else if c == '"' then {
                        in_str = false
                        i += 1
                    } else {
                        i += 1
                    }
                } else if in_char then {
                    if c == '\\' then {
                        i += 2
                    } else if c == '\'' then {
                        in_char = false
                        i += 1
                    } else {
                        i += 1
                    }
                } else if c == '/' and i + 1 < n and line[i + 1] == '/' then {
                    i = n
                } else if c == '/' and i + 1 < n and line[i + 1] == '*' then {
                    in_block = true
                    i += 2
                } else if c == '"' then {
                    in_str = true
                    i += 1
                } else if c == '\'' then {
                    in_char = true
                    i += 1
                } else if c == '`' then {
                    in_raw = true
                    i += 1
                } else if c == '{' then {
                    delta += 1
                    i += 1
                } else if c == '}' then {
                    delta -= 1
                    i += 1
                } else {
                    i += 1
                }
            }
            depth += delta
            if depth < 0 then {
                depth = 0
            }
        }
        li += 1
    }
    return out.to_string()
}

function stp_format_go(text: string) -> string {
    return stp_format_source(text, "\t")
}

function stp_format_zig(text: string) -> string {
    return stp_format_source(text, "    ")
}

function stp_format_rust(text: string) -> string {
    return stp_format_source(text, "    ")
}

// ---------------------------------------------------------------- simple tools

function stp_count_go_format_verbs(fmt: string) -> integer {
    let n = fmt.length()
    let mutable i = 0
    let mutable count = 0
    while i < n {
        if fmt[i] == '%' then {
            if i + 1 < n and fmt[i + 1] == '%' then {
                i += 2
            } else {
                count += 1
                i += 1
                let mutable running = true
                while i < n and running {
                    if stp_in_list(["d", "i", "u", "x", "X", "o", "s", "c", "v", "q", "f", "g", "e", "p"], stp_substr(fmt, i, 1)) then {
                        running = false
                    } else {
                        i += 1
                    }
                }
                i += 1
            }
        } else {
            i += 1
        }
    }
    return count
}

function stp_go_vet_source(src: string) -> [string] {
    let mutable diags: [string] = []
    let lines = strings.lines(src)
    let mutable li = 0
    while li < lines.length() {
        let lineno = li + 1
        let trimmed = strings.trim(lines[li])
        if trimmed.length() >= 12 and stp_substr(trimmed, 0, 12) == "fmt.Printf(" then {
            let n = trimmed.length()
            let mutable i = 12
            if i < n and trimmed[i] == '"' then {
                i += 1
                let mutable fb = new_string_builder()
                let mutable reading = true
                while i < n and reading {
                    let c = trimmed[i]
                    if c == '"' then {
                        reading = false
                    } else if c == '\\' and i + 1 < n then {
                        fb.append_char(c)
                        fb.append_char(trimmed[i + 1])
                        i += 2
                    } else {
                        fb.append_char(c)
                        i += 1
                    }
                }
                let fmt = fb.to_string()
                let verbs = stp_count_go_format_verbs(fmt)
                let mutable depth = 0
                let mutable commas = 0
                let mutable j = i + 1
                let mutable in_str = false
                let mutable in_ch = false
                let mutable running = true
                while j < n and running {
                    let c = trimmed[j]
                    if depth == 0 and c == ')' then {
                        running = false
                    } else {
                        if in_str then {
                            if c == '\\' then {
                                j += 1
                            } else if c == '"' then {
                                in_str = false
                            }
                        } else if in_ch then {
                            if c == '\\' then {
                                j += 1
                            } else if c == '\'' then {
                                in_ch = false
                            }
                        } else if c == '"' then {
                            in_str = true
                        } else if c == '\'' then {
                            in_ch = true
                        } else if c == '(' or c == '[' or c == '{' then {
                            depth += 1
                        } else if c == ')' or c == ']' or c == '}' then {
                            depth -= 1
                        } else if c == ',' and depth == 0 then {
                            commas += 1
                        }
                        j += 1
                    }
                }
                if verbs != commas then {
                    diags.push(string(lineno) + ": fmt.Printf format has " + string(verbs) + " verbs but " + string(commas) + " arguments")
                }
            }
        }
        li += 1
    }
    return diags
}

function stp_go_doc_source(src: string) -> string {
    let mutable b = new_string_builder()
    let lines = strings.lines(src)
    let mutable li = 0
    while li < lines.length() {
        let t = strings.trim(lines[li])
        if stp_starts_with(t, "//") or stp_starts_with(t, "func ") or stp_starts_with(t, "type ") or stp_starts_with(t, "var ") or stp_starts_with(t, "const ") then {
            b.append(t)
            b.append("\n")
        }
        li += 1
    }
    return b.to_string()
}

function stp_rust_doc_source(src: string) -> string {
    let mutable b = new_string_builder()
    b.append("<!DOCTYPE html>\n<html><head><meta charset=\"utf-8\"><title>X rustdoc</title></head><body>\n")
    let lines = strings.lines(src)
    let mutable in_doc = false
    let mutable li = 0
    while li < lines.length() {
        let t = strings.trim(lines[li])
        if stp_starts_with(t, "///") then {
            if not in_doc then {
                b.append("<p>")
                in_doc = true
            }
            b.append(stp_substr(t, 3, t.length() - 3))
            b.append(" ")
        } else {
            if in_doc then {
                b.append("</p>\n")
                in_doc = false
            }
            if stp_starts_with(t, "pub") or stp_starts_with(t, "fn ") then {
                b.append("<pre>")
                b.append(stp_html_escape(t))
                b.append("</pre>\n")
            }
        }
        li += 1
    }
    if in_doc then {
        b.append("</p>\n")
    }
    b.append("</body></html>\n")
    return b.to_string()
}

function stp_html_escape(s: string) -> string {
    let mutable b = new_string_builder()
    let mutable i = 0
    while i < s.length() {
        let c = s[i]
        if c == '&' then {
            b.append("&amp;")
        } else if c == '<' then {
            b.append("&lt;")
        } else if c == '>' then {
            b.append("&gt;")
        } else if c == '"' then {
            b.append("&quot;")
        } else {
            b.append_char(c)
        }
        i += 1
    }
    return b.to_string()
}

function stp_rust_clippy_source(src: string) -> [string] {
    let mutable diags: [string] = []
    let lines = strings.lines(src)
    let mutable li = 0
    while li < lines.length() {
        let lineno = li + 1
        let t = strings.trim(lines[li])
        if stp_contains(t, "== true") or stp_contains(t, "== false") then {
            diags.push(string(lineno) + ": clippy: comparison to a boolean literal")
        }
        li += 1
    }
    return diags
}

// ---------------------------------------------------------------- C -> Zig

function stp_zig_escape_string(s: string) -> string {
    let mutable b = new_string_builder()
    let mutable i = 0
    while i < s.length() {
        let c = s[i]
        if c == '\\' then {
            b.append("\\\\")
        } else if c == '"' then {
            b.append("\\\"")
        } else if c == '\n' then {
            b.append("\\n")
        } else if c == '\r' then {
            b.append("\\r")
        } else if c == '\t' then {
            b.append("\\t")
        } else {
            b.append_char(c)
        }
        i += 1
    }
    return b.to_string()
}

function stp_zig_c_format_to_zig(fmt: string) -> string {
    let mutable b = new_string_builder()
    let n = fmt.length()
    let mutable i = 0
    while i < n {
        let c = fmt[i]
        if c == '%' then {
            if i + 1 < n and fmt[i + 1] == '%' then {
                b.append_char('%')
                i += 2
            } else {
                i += 1
                let mutable running = true
                while i < n and running {
                    if stp_in_list(["d", "i", "u", "x", "X", "o", "s", "c", "v", "q", "f", "g", "e", "p"], stp_substr(fmt, i, 1)) then {
                        running = false
                    } else {
                        i += 1
                    }
                }
                let mutable spec = "d"
                if i < n then {
                    spec = stp_substr(fmt, i, 1)
                    i += 1
                }
                let mutable zspec = "d"
                if spec == "s" then {
                    zspec = "s"
                } else if spec == "c" then {
                    zspec = "c"
                } else if spec == "x" then {
                    zspec = "x"
                } else if spec == "X" then {
                    zspec = "X"
                } else if spec == "o" then {
                    zspec = "o"
                }
                b.append("{{")
                b.append(zspec)
                b.append("}}")
            }
        } else {
            b.append_char(c)
            i += 1
        }
    }
    return b.to_string()
}

function stp_zig_type_of(t: string) -> string {
    if t == "int" or t == "testing" then {
        return "i64"
    }
    if t == "bool" then {
        return "bool"
    }
    if t == "string" then {
        return "[*:0]const u8"
    }
    return "void"
}

function stp_zig_expr_of(e: StpExpr) -> string {
    when e.stp_expr_kind is {
        StpExprKind.stp_e_int(value: v) => { return string(v) }
        StpExprKind.stp_e_bool(value: b) => {
            if b then {
                return "true"
            }
            return "false"
        }
        StpExprKind.stp_e_str(value: s) => { return "\"" + stp_zig_escape_string(s) + "\"" }
        StpExprKind.stp_e_char(value: c) => { return string(c) }
        StpExprKind.stp_e_var(name: n) => { return n }
        StpExprKind.stp_e_bin(op: op, left: a, right: b) => {
            let mutable zop = op
            if op == "&&" then {
                zop = "and"
            } else if op == "||" then {
                zop = "or"
            }
            return "(" + stp_zig_expr_of(a) + " " + zop + " " + stp_zig_expr_of(b) + ")"
        }
        StpExprKind.stp_e_un(op: op, operand: a) => {
            if op == "!" then {
                return "(!" + stp_zig_expr_of(a) + ")"
            }
            if op == "-" then {
                return "(-" + stp_zig_expr_of(a) + ")"
            }
            return "(" + op + stp_zig_expr_of(a) + ")"
        }
        StpExprKind.stp_e_call(name: n, args: args) => {
            let mutable rendered: [string] = []
            let mutable i = 0
            while i < args.length() {
                rendered.push(stp_zig_expr_of(args[i]))
                i += 1
            }
            return n + "(" + strings.join(rendered, ", ") + ")"
        }
        StpExprKind.stp_e_tuple(items: items) => {
            let mutable rendered: [string] = []
            let mutable i = 0
            while i < items.length() {
                rendered.push(stp_zig_expr_of(items[i]))
                i += 1
            }
            return ".{{ " + strings.join(rendered, ", ") + " }}"
        }
    }
    return ""
}

function stp_zig_print_of_call(name: string, args: [StpExpr]) -> string {
    if (name == "printf" or name == "std.debug.print") and args.length() >= 1 then {
        when args[0].stp_expr_kind is {
            StpExprKind.stp_e_str(value: fmt) => {
                let mutable rendered: [string] = []
                let mutable i = 1
                while i < args.length() {
                    rendered.push(stp_zig_expr_of(args[i]))
                    i += 1
                }
                return "std.debug.print(\"" + stp_zig_escape_string(stp_zig_c_format_to_zig(fmt)) + "\", .{{ " + strings.join(rendered, ", ") + " }});"
            }
            _ => { }
        }
    }
    if name == "puts" and args.length() == 1 then {
        return "std.debug.print(\"{{s}}\\n\", .{{ " + stp_zig_expr_of(args[0]) + " }});"
    }
    let mutable rendered: [string] = []
    let mutable i = 0
    while i < args.length() {
        rendered.push(stp_zig_expr_of(args[i]))
        i += 1
    }
    return name + "(" + strings.join(rendered, ", ") + ");"
}

function stp_zig_stmts_of(indent: integer, stmts: [StpStmt]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < stmts.length() {
        out.append(stp_zig_stmt_of(indent, stmts[i]))
        i += 1
    }
    return out.to_string()
}

function stp_zig_stmt_of(indent: integer, s: StpStmt) -> string {
    let pad = strings.repeat(" ", indent)
    when s.stp_stmt_kind is {
        StpStmtKind.stp_s_decl(name: name, typ: typ_opt, init: init_opt) => {
            let mutable ty = ""
            when typ_opt is {
                Option.some(value: t) => { ty = " : " + stp_zig_type_of(t) }
                Option.none => { }
            }
            let mutable init_s = " = undefined"
            when init_opt is {
                Option.some(value: e) => { init_s = " = " + stp_zig_expr_of(e) }
                Option.none => { }
            }
            return pad + "var " + name + ty + init_s + ";\n"
        }
        StpStmtKind.stp_s_assign(name: name, op: op, value: e) => {
            if op == "=" then {
                return pad + name + " = " + stp_zig_expr_of(e) + ";\n"
            }
            return pad + name + " " + op + " " + stp_zig_expr_of(e) + ";\n"
        }
        StpStmtKind.stp_s_incdec(name: name, inc: inc) => {
            if inc then {
                return pad + name + " += 1;\n"
            }
            return pad + name + " -= 1;\n"
        }
        StpStmtKind.stp_s_if(cond: c, then_body: th, else_body: el) => {
            let base = pad + "if (" + stp_zig_expr_of(c) + ") {{\n" + stp_zig_stmts_of(indent + 4, th) + pad + "}}"
            if el.length() == 0 then {
                return base + "\n"
            }
            return base + " else {{\n" + stp_zig_stmts_of(indent + 4, el) + pad + "}}\n"
        }
        StpStmtKind.stp_s_while(cond: c, body: body) => {
            return pad + "while (" + stp_zig_expr_of(c) + ") {{\n" + stp_zig_stmts_of(indent + 4, body) + pad + "}}\n"
        }
        StpStmtKind.stp_s_for(init: init, cond: cond, step: step, body: body) => {
            let mutable init_s = ""
            when init is {
                Option.some(value: ist) => {
                    when ist.stp_stmt_kind is {
                        StpStmtKind.stp_s_decl(name: n, typ: _, init: iopt) => {
                            when iopt is {
                                Option.some(value: e) => { init_s = "var " + n + " = " + stp_zig_expr_of(e) + "; " }
                                Option.none => { }
                            }
                        }
                        _ => { }
                    }
                }
                Option.none => { }
            }
            let mutable cond_s = "true"
            when cond is {
                Option.some(value: c) => { cond_s = stp_zig_expr_of(c) }
                Option.none => { }
            }
            let mutable step_s = ""
            when step is {
                Option.some(value: st) => {
                    when st.stp_stmt_kind is {
                        StpStmtKind.stp_s_incdec(name: n, inc: true) => { step_s = " : (" + n + " += 1)" }
                        StpStmtKind.stp_s_incdec(name: n, inc: false) => { step_s = " : (" + n + " -= 1)" }
                        StpStmtKind.stp_s_assign(name: n, op: _, value: e) => { step_s = " : (" + n + " = " + stp_zig_expr_of(e) + ")" }
                        _ => { }
                    }
                }
                Option.none => { }
            }
            return pad + "{{\n" + pad + "    " + init_s + "while (" + cond_s + ")" + step_s + " {{\n" + stp_zig_stmts_of(indent + 8, body) + pad + "    }}\n" + pad + "}}\n"
        }
        StpStmtKind.stp_s_return(value: value) => {
            when value is {
                Option.some(value: e) => { return pad + "return " + stp_zig_expr_of(e) + ";\n" }
                Option.none => { return pad + "return;\n" }
            }
        }
        StpStmtKind.stp_s_expr(value: e) => {
            when e.stp_expr_kind is {
                StpExprKind.stp_e_call(name: n, args: args) => {
                    if n == "printf" or n == "puts" or n == "std.debug.print" then {
                        return pad + stp_zig_print_of_call(n, args) + "\n"
                    }
                }
                _ => { }
            }
            return pad + stp_zig_expr_of(e) + ";\n"
        }
        StpStmtKind.stp_s_break => { return pad + "break;\n" }
        StpStmtKind.stp_s_continue => { return pad + "continue;\n" }
        StpStmtKind.stp_s_block(stmts: l) => { return stp_zig_stmts_of(indent, l) }
        StpStmtKind.stp_s_assert_eq(left: a, right: b) => {
            return pad + "if (!(" + stp_zig_expr_of(a) + " == " + stp_zig_expr_of(b) + ")) {{ unreachable; }}\n"
        }
        StpStmtKind.stp_s_assert(cond: c) => {
            return pad + "if (!(" + stp_zig_expr_of(c) + ")) {{ unreachable; }}\n"
        }
    }
    return ""
}

function stp_translate_c_to_zig(p: StpParsed) -> string {
    let mutable b = new_string_builder()
    b.append("const std = @import(\"std\");\n\n")
    let mutable i = 0
    while i < p.stp_p_fns.length() {
        let f = p.stp_p_fns[i]
        if not f.stp_fn_is_proto then {
            let mutable params: [string] = []
            let mutable pi = 0
            while pi < f.stp_fn_params.length() {
                let pair = f.stp_fn_params[pi]
                let (n, t) = pair
                params.push(n + ": " + stp_zig_type_of(t))
                pi += 1
            }
            b.append("pub fn " + f.stp_fn_name + "(" + strings.join(params, ", ") + ") " + stp_zig_type_of(f.stp_fn_ret) + " {{\n")
            b.append(stp_zig_stmts_of(4, f.stp_fn_body))
            b.append("}}\n\n")
        }
        i += 1
    }
    return b.to_string()
}

// ---------------------------------------------------------------- compile glue

function stp_driver_error_text(err: Stage1DriverError) -> string {
    if err.line > 0 then {
        return "line " + string(err.line) + ": " + err.message
    }
    return err.message
}

function stp_compile_x_to_exe(xsrc: string, out_path: string) -> Result<unit, string> {
    when stage1_driver_lower_source(xsrc) is {
        Result.ok(value: xir) => {
            when stage1_backend_api_compile_xir_to_native(xir, false, "lxr") is {
                Result.ok(value: image) => {
                    when stage1_toolchain_util_write_bytes(out_path, image) is {
                        Result.ok(value: _) => { return Result.ok(value: ()) }
                        Result.error(problem: msg) => { return Result.error(problem: msg) }
                    }
                }
                Result.error(problem: msg) => { return Result.error(problem: msg) }
            }
        }
        Result.error(problem: err) => {
            return Result.error(problem: stp_driver_error_text(err))
        }
    }
    return Result.error(problem: "unreachable")
}

function stp_check_x_source(xsrc: string) -> Result<unit, string> {
    when stage1_driver_lower_source(xsrc) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: err) => { return Result.error(problem: stp_driver_error_text(err)) }
    }
    return Result.error(problem: "unreachable")
}

record StpTempExe {
    stp_te_dir: string,
    stp_te_path: string,
}

function stp_make_temp_exe(name: string) -> StpTempExe {
    when filesystem.temporary_directory() is {
        Result.ok(value: dir) => {
            let mutable suffix = ""
            if os.is_windows() then {
                suffix = ".exe"
            }
            let exe = stage1_toolchain_util_join_path(dir, name + suffix)
            return StpTempExe(stp_te_dir: dir, stp_te_path: exe)
        }
        Result.error(problem: _) => {
            stp_fail("cannot create temporary directory")
        }
    }
    return StpTempExe(stp_te_dir: "", stp_te_path: "")
}

function stp_temp_cleanup(t: StpTempExe) {
    when filesystem.remove_all(t.stp_te_dir) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
}

function stp_abs_path(path: string) -> string {
    if path == "" then {
        return path
    }
    if stp_starts_with(path, "/") or stp_starts_with(path, "\\") then {
        return path
    }
    if os.is_windows() then {
        when strings.index_char(path, ':') is {
            Option.some(value: idx) => {
                if idx == 1 then {
                    return path
                }
            }
            Option.none => { }
        }
    }
    return stage1_toolchain_util_join_path(stp_cwd(), path)
}

function stp_run_program(exe: string, args: [string]) -> integer {
    let abs_exe = stp_abs_path(exe)
    when stage1_toolchain_util_run_and_forward(abs_exe, args) is {
        Result.ok(value: code) => { return code }
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x: " + msg + "\n")
            return 127
        }
    }
    return 127
}

function stp_b_append_u16(mutable b: Bytes, v: integer) {
    bytes.append(b, v & 255)
    bytes.append(b, (v >> 8) & 255)
}

function stp_b_append_u32(mutable b: Bytes, v: integer) {
    bytes.append(b, v & 255)
    bytes.append(b, (v >> 8) & 255)
    bytes.append(b, (v >> 16) & 255)
    bytes.append(b, (v >> 24) & 255)
}

function stp_b_append_u64(mutable b: Bytes, v: integer) {
    let mutable k = 0
    while k < 8 {
        bytes.append(b, (v >> (8 * k)) & 255)
        k += 1
    }
}

function stp_b_append_name8(mutable b: Bytes, name: string) {
    let mutable i = 0
    while i < 8 {
        if i < name.length() then {
            bytes.append(b, name[i] as integer)
        } else {
            bytes.append(b, 0)
        }
        i += 1
    }
}

function stp_b_append_padded(mutable b: Bytes, text: string, width: integer) {
    let mutable i = 0
    while i < width {
        if i < text.length() then {
            bytes.append(b, text[i] as integer)
        } else {
            bytes.append(b, 32)
        }
        i += 1
    }
}

function stp_write_coff_object(text: Bytes, symbols: [(string, integer)], debug_bytes: Bytes, xsrc: string, out_path: string) -> Result<unit, string> {
    let xsrc_bytes = bytes.from_string(xsrc)
    let text_len = bytes.length(text)
    let debug_len = bytes.length(debug_bytes)
    let xsrc_len = bytes.length(xsrc_bytes)
    let hdr_size = 20 + 40 * 3
    let ptr_text = hdr_size
    let ptr_debug = ptr_text + text_len
    let ptr_xsrc = ptr_debug + debug_len
    let symptr = ptr_xsrc + xsrc_len
    let nsym = symbols.length()
    let strtab = bytes.new()
    stp_b_append_u32(strtab, 0)
    let mutable name_offs: [integer] = []
    let mutable si = 0
    while si < nsym {
        let pair = symbols[si]
        let (name, _value) = pair
        if name.length() > 8 then {
            name_offs.push(bytes.length(strtab))
            bytes.append_string(strtab, name)
            bytes.append(strtab, 0)
        } else {
            name_offs.push(-1)
        }
        si += 1
    }
    let strtab_len = bytes.length(strtab)
    bytes.set(strtab, 0, strtab_len & 255)
    bytes.set(strtab, 1, (strtab_len >> 8) & 255)
    bytes.set(strtab, 2, (strtab_len >> 16) & 255)
    bytes.set(strtab, 3, (strtab_len >> 24) & 255)
    let out = bytes.new()
    stp_b_append_u16(out, 0x8664)
    stp_b_append_u16(out, 3)
    stp_b_append_u32(out, 0)
    stp_b_append_u32(out, symptr)
    stp_b_append_u32(out, nsym)
    stp_b_append_u16(out, 0)
    stp_b_append_u16(out, 0)
    stp_b_append_name8(out, ".text")
    stp_b_append_u32(out, 0)
    stp_b_append_u32(out, 0)
    stp_b_append_u32(out, text_len)
    stp_b_append_u32(out, ptr_text)
    stp_b_append_u32(out, 0)
    stp_b_append_u32(out, 0)
    stp_b_append_u16(out, 0)
    stp_b_append_u16(out, 0)
    stp_b_append_u32(out, 0x60000020)
    stp_b_append_name8(out, ".debug$T")
    stp_b_append_u32(out, 0)
    stp_b_append_u32(out, 0)
    stp_b_append_u32(out, debug_len)
    stp_b_append_u32(out, ptr_debug)
    stp_b_append_u32(out, 0)
    stp_b_append_u32(out, 0)
    stp_b_append_u16(out, 0)
    stp_b_append_u16(out, 0)
    stp_b_append_u32(out, 0x40000040)
    stp_b_append_name8(out, ".xsrc")
    stp_b_append_u32(out, 0)
    stp_b_append_u32(out, 0)
    stp_b_append_u32(out, xsrc_len)
    stp_b_append_u32(out, ptr_xsrc)
    stp_b_append_u32(out, 0)
    stp_b_append_u32(out, 0)
    stp_b_append_u16(out, 0)
    stp_b_append_u16(out, 0)
    stp_b_append_u32(out, 0x40000040)
    bytes.append_bytes(out, text)
    bytes.append_bytes(out, debug_bytes)
    bytes.append_bytes(out, xsrc_bytes)
    si = 0
    while si < nsym {
        let pair = symbols[si]
        let (name, value) = pair
        if name.length() <= 8 then {
            stp_b_append_name8(out, name)
        } else {
            stp_b_append_u32(out, 0)
            stp_b_append_u32(out, name_offs[si])
        }
        stp_b_append_u32(out, value)
        stp_b_append_u16(out, 1)
        stp_b_append_u16(out, 0x20)
        bytes.append(out, 2)
        bytes.append(out, 0)
        si += 1
    }
    bytes.append_bytes(out, strtab)
    return stage1_toolchain_util_write_bytes(out_path, out)
}

function stp_align_up(value: integer, alignment: integer) -> integer {
    let r = value % alignment
    if r == 0 then {
        return value
    }
    return value + (alignment - r)
}

function stp_write_elf_object(text: Bytes, symbols: [(string, integer)], debug_bytes: Bytes, xsrc: string, out_path: string) -> Result<unit, string> {
    let xsrc_bytes = bytes.from_string(xsrc)
    let mutable shstr = new_string_builder()
    shstr.append_char('\0')
    shstr.append(".text")
    shstr.append_char('\0')
    shstr.append(".debug_info")
    shstr.append_char('\0')
    shstr.append(".xsrc")
    shstr.append_char('\0')
    shstr.append(".symtab")
    shstr.append_char('\0')
    shstr.append(".strtab")
    shstr.append_char('\0')
    shstr.append(".shstrtab")
    shstr.append_char('\0')
    let shstr_text = shstr.to_string()
    let text_len = bytes.length(text)
    let debug_len = bytes.length(debug_bytes)
    let xsrc_len = bytes.length(xsrc_bytes)
    let off_text = 64
    let off_debug = off_text + text_len
    let off_xsrc = off_debug + debug_len
    let off_symtab = stp_align_up(off_xsrc + xsrc_len, 8)
    let strtab = bytes.new()
    bytes.append(strtab, 0)
    let mutable name_offs: [integer] = []
    let nsym = symbols.length()
    let mutable si = 0
    while si < nsym {
        let pair = symbols[si]
        let (name, _value) = pair
        name_offs.push(bytes.length(strtab))
        bytes.append_string(strtab, name)
        bytes.append(strtab, 0)
        si += 1
    }
    let strtab_len = bytes.length(strtab)
    let off_strtab = off_symtab + (1 + nsym) * 24
    let off_shstrtab = off_strtab + strtab_len
    let off_shdr = stp_align_up(off_shstrtab + shstr_text.length(), 8)
    let out = bytes.new()
    bytes.append(out, 127)
    bytes.append(out, 69)
    bytes.append(out, 76)
    bytes.append(out, 70)
    bytes.append(out, 2)
    bytes.append(out, 1)
    bytes.append(out, 1)
    bytes.append(out, 0)
    let mutable z = 0
    while z < 8 {
        bytes.append(out, 0)
        z += 1
    }
    stp_b_append_u16(out, 1)
    stp_b_append_u16(out, 62)
    stp_b_append_u32(out, 1)
    stp_b_append_u64(out, 0)
    stp_b_append_u64(out, 0)
    stp_b_append_u64(out, off_shdr)
    stp_b_append_u32(out, 0)
    stp_b_append_u16(out, 64)
    stp_b_append_u16(out, 0)
    stp_b_append_u16(out, 0)
    stp_b_append_u16(out, 64)
    stp_b_append_u16(out, 7)
    stp_b_append_u16(out, 6)
    bytes.append_bytes(out, text)
    bytes.append_bytes(out, debug_bytes)
    bytes.append_bytes(out, xsrc_bytes)
    while bytes.length(out) < off_symtab {
        bytes.append(out, 0)
    }
    z = 0
    while z < 24 {
        bytes.append(out, 0)
        z += 1
    }
    si = 0
    while si < nsym {
        let pair = symbols[si]
        let (name, value) = pair
        stp_b_append_u32(out, name_offs[si])
        bytes.append(out, 0x12)
        bytes.append(out, 0)
        stp_b_append_u16(out, 1)
        stp_b_append_u64(out, value)
        stp_b_append_u64(out, 0)
        si += 1
    }
    bytes.append_bytes(out, strtab)
    bytes.append_string(out, shstr_text)
    while bytes.length(out) < off_shdr {
        bytes.append(out, 0)
    }
    let shdr = function (name_off: integer, typ: integer, flags: integer, addr: integer, offset: integer, size: integer, link: integer, info: integer, align: integer, entsize: integer) {
        stp_b_append_u32(out, name_off)
        stp_b_append_u32(out, typ)
        stp_b_append_u64(out, flags)
        stp_b_append_u64(out, addr)
        stp_b_append_u64(out, offset)
        stp_b_append_u64(out, size)
        stp_b_append_u32(out, link)
        stp_b_append_u32(out, info)
        stp_b_append_u64(out, align)
        stp_b_append_u64(out, entsize)
    }
    shdr(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    shdr(1, 1, 6, 0, off_text, text_len, 0, 0, 16, 0)
    shdr(7, 1, 0, 0, off_debug, debug_len, 0, 0, 1, 0)
    shdr(19, 1, 0, 0, off_xsrc, xsrc_len, 0, 0, 1, 0)
    shdr(25, 2, 0, 0, off_symtab, (1 + nsym) * 24, 5, 1, 8, 24)
    shdr(33, 3, 0, 0, off_strtab, strtab_len, 0, 0, 1, 0)
    shdr(41, 3, 0, 0, off_shstrtab, shstr_text.length(), 0, 0, 1, 0)
    return stage1_toolchain_util_write_bytes(out_path, out)
}

function stp_debug_bytes() -> Bytes {
    let d = bytes.new()
    bytes.append_string(d, "XDBG")
    let mutable i = 0
    while i < 28 {
        bytes.append(d, 0)
        i += 1
    }
    return d
}

function stp_compile_x_to_object(full_src: string, body_src: string, elf: boolean, out_path: string) -> Result<unit, string> {
    let has_main = stp_contains(full_src, "function main(")
    let mutable source_with_main = full_src
    if not has_main then {
        source_with_main = full_src + "\nfunction main() -> integer {{ return 0 }}\n"
    }
    when stage1_driver_lower_source(source_with_main) is {
        Result.ok(value: xir) => {
            when stage1_native_obj_compile_program(xir, Stage1NativeObjTarget.not_coff) is {
                Result.ok(value: obj) => {
                    let mutable symbols: [(string, integer)] = []
                    let mutable i = 0
                    while i < obj.no_functions.length() {
                        let f = obj.no_functions[i]
                        if f.nof_name != "main" or has_main then {
                            symbols.push((f.nof_name, f.nof_offset))
                        }
                        i += 1
                    }
                    if elf then {
                        return stp_write_elf_object(obj.no_text, symbols, stp_debug_bytes(), body_src, out_path)
                    }
                    return stp_write_coff_object(obj.no_text, symbols, stp_debug_bytes(), body_src, out_path)
                }
                Result.error(problem: e) => {
                    return Result.error(problem: stage1_native_obj_error_text(e))
                }
            }
        }
        Result.error(problem: err) => {
            return Result.error(problem: stp_driver_error_text(err))
        }
    }
    return Result.error(problem: "unreachable")
}

function stp_read_xsrc_from_object(data: Bytes) -> Result<string, string> {
    when stage1_toolchain_obj_detect_format(data) is {
        Stage1ToolchainObjFormat.tof_coff => {
            when stage1_toolchain_obj_parse_coff(data) is {
                Option.some(value: co) => {
                    let mutable i = 0
                    while i < co.co_sections.length() {
                        let s = co.co_sections[i]
                        if s.cs_name == ".xsrc" and s.cs_rawsize > 0 and s.cs_rawptr + s.cs_rawsize <= bytes.length(data) then {
                            let slice = bytes.slice(data, s.cs_rawptr, s.cs_rawptr + s.cs_rawsize)
                            when bytes.to_string(slice) is {
                                Result.ok(value: text) => { return Result.ok(value: text) }
                                Result.error(problem: _) => { return Result.error(problem: "invalid UTF-8 in .xsrc section") }
                            }
                        }
                        i += 1
                    }
                    return Result.error(problem: "object has no .xsrc section (not produced by the pure-X C frontend)")
                }
                Option.none => { return Result.error(problem: "not a COFF object") }
            }
        }
        Stage1ToolchainObjFormat.tof_elf => {
            when stage1_toolchain_obj_parse_elf(data) is {
                Option.some(value: eo) => {
                    let mutable i = 0
                    while i < eo.eo_sections.length() {
                        let s = eo.eo_sections[i]
                        if s.es_name == ".xsrc" and s.es_size > 0 and s.es_offset + s.es_size <= bytes.length(data) then {
                            let slice = bytes.slice(data, s.es_offset, s.es_offset + s.es_size)
                            when bytes.to_string(slice) is {
                                Result.ok(value: text) => { return Result.ok(value: text) }
                                Result.error(problem: _) => { return Result.error(problem: "invalid UTF-8 in .xsrc section") }
                            }
                        }
                        i += 1
                    }
                    return Result.error(problem: "object has no .xsrc section")
                }
                Option.none => { return Result.error(problem: "not an ELF64 object") }
            }
        }
        _ => { return Result.error(problem: "unknown object format") }
    }
    return Result.error(problem: "unreachable")
}

function stp_read_xsrc_from_archive(data: Bytes) -> Result<[string], string> {
    when stage1_toolchain_obj_parse_archive(data) is {
        Option.some(value: members) => {
            let mutable out: [string] = []
            let mutable i = 0
            while i < members.length() {
                let m = members[i]
                when stp_read_xsrc_from_object(m.am_data) is {
                    Result.ok(value: text) => { out.push(text) }
                    Result.error(problem: msg) => {
                        return Result.error(problem: m.am_name + ": " + msg)
                    }
                }
                i += 1
            }
            return Result.ok(value: out)
        }
        Option.none => { return Result.error(problem: "not an ar archive") }
    }
    return Result.error(problem: "unreachable")
}

function stp_is_archive_magic(data: Bytes) -> boolean {
    if bytes.length(data) < 8 then {
        return false
    }
    return stage1_toolchain_util_bytes_to_string_or(bytes.slice(data, 0, 8), "") == "!<arch>\n"
}

// ---------------------------------------------------------------- env helpers

function stp_env(name: string) -> string {
    when os.environment(name) is {
        Option.some(value: v) => { return v }
        Option.none => { return "" }
    }
    return ""
}

function stp_env_nonempty(name: string, fallback: string) -> string {
    let v = stp_env(name)
    if strings.trim(v) != "" then {
        return v
    }
    return fallback
}

function stp_cwd() -> string {
    when os.current_directory() is {
        Result.ok(value: d) => { return d }
        Result.error(problem: _) => { return "." }
    }
    return "."
}

function stp_create_directories(path: string) -> Result<unit, string> {
    if filesystem.is_directory(path) then {
        return Result.ok(value: ())
    }
    when filesystem.create_directories(path) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e.message) }
    }
    return Result.error(problem: "unreachable")
}

function stp_exe_ext() -> string {
    if os.is_windows() then {
        return ".exe"
    }
    return ""
}

function stp_obj_ext() -> string {
    if os.is_windows() then {
        return ".obj"
    }
    return ".o"
}

function stp_host_os() -> string {
    if os.is_windows() then {
        return "windows"
    }
    if os.is_macos() then {
        return "darwin"
    }
    return "linux"
}

function stp_host_arch() -> string {
    return "amd64"
}

function stp_read_text(path: string) -> Result<string, string> {
    return stage1_toolchain_util_read_text(path)
}

function stp_write_text(path: string, content: string) -> Result<unit, string> {
    return stage1_toolchain_util_write_text(path, content)
}

function stp_read_bytes(path: string) -> Result<Bytes, string> {
    return stage1_toolchain_util_read_bytes(path)
}

function stp_remove_ext(path: string) -> string {
    let mutable last_slash = -1
    let mutable last_dot = -1
    let mutable i = 0
    while i < path.length() {
        let c = path[i]
        if c == '/' or c == '\\' then {
            last_slash = i
        } else if c == '.' then {
            last_dot = i
        }
        i += 1
    }
    if last_dot > last_slash then {
        return stp_substr(path, 0, last_dot)
    }
    return path
}

function stp_is_elf_target(target: string) -> boolean {
    return stp_contains(target, "linux") or stp_contains(target, "elf") or stp_contains(target, "unix")
}

function stp_fail_msg(cmd: string, message: string, code: integer) {
    stage1_toolchain_util_write_stderr("x " + cmd + ": " + message + "\n")
    os.exit(code)
}

// ---------------------------------------------------------------- C driver

record StpCTrans {
    stp_ct_src: string,
    stp_ct_body: string,
    stp_ct_used: [string],
}

record StpCcFlags {
    stp_cf_defines: [string],
    stp_cf_undefs: [string],
    stp_cf_includes: [string],
}

function stp_cc_pair_values(items: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i + 1 < items.length() {
        let tag = items[i]
        if tag.length() > 0 and tag[0] == '-' then {
            out.push(items[i + 1])
            i += 2
        } else {
            i += 1
        }
    }
    return out
}

function stp_cc_preproc_flags(includes: [string], defines: [string], undefs: [string], env_flags: [string]) -> StpCcFlags {
    let mutable defs = stp_cc_pair_values(defines)
    let mutable undefs_l = stp_cc_pair_values(undefs)
    let mutable incs = stp_cc_pair_values(includes)
    let mutable i = 0
    while i < env_flags.length() {
        let t = env_flags[i]
        if t == "-D" and i + 1 < env_flags.length() then {
            defs.push(env_flags[i + 1])
            i += 2
        } else if t == "-U" and i + 1 < env_flags.length() then {
            undefs_l.push(env_flags[i + 1])
            i += 2
        } else if t == "-I" and i + 1 < env_flags.length() then {
            incs.push(env_flags[i + 1])
            i += 2
        } else {
            if t.length() > 2 and t[0] == '-' and t[1] == 'D' then {
                defs.push(stp_substr(t, 2, t.length() - 2))
            } else if t.length() > 2 and t[0] == '-' and t[1] == 'U' then {
                undefs_l.push(stp_substr(t, 2, t.length() - 2))
            } else if t.length() > 2 and t[0] == '-' and t[1] == 'I' then {
                incs.push(stp_substr(t, 2, t.length() - 2))
            }
            i += 1
        }
    }
    return StpCcFlags(stp_cf_defines: defs, stp_cf_undefs: undefs_l, stp_cf_includes: incs)
}

function stp_cc_translate_c(flags: StpCcFlags, path: string) -> Result<StpCTrans, string> {
    when stp_read_text(path) is {
        Result.ok(value: src) => {
            try {
                let expanded = stp_preprocess_c(flags.stp_cf_defines, flags.stp_cf_undefs, flags.stp_cf_includes, path, src)
                let parsed = stp_parse_dialect("c", expanded)
                let pair = stp_emit_build("c", parsed)
                let (body, used) = pair
                return Result.ok(value: StpCTrans(stp_ct_src: src, stp_ct_body: body, stp_ct_used: used))
            } catch err: StpErr {
                return Result.error(problem: path + ": " + stp_catch_text(err))
            }
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "unreachable")
}

function stp_cc_is_object_input(path: string) -> boolean {
    let lower = strings.to_lower(path)
    return stp_ends_with(lower, ".o") or stp_ends_with(lower, ".obj") or stp_ends_with(lower, ".a") or stp_ends_with(lower, ".lib")
}

function stp_cc_read_object_xsrc(path: string) -> Result<[string], string> {
    when stp_read_bytes(path) is {
        Result.ok(value: data) => {
            if stp_is_archive_magic(data) then {
                return stp_read_xsrc_from_archive(data)
            }
            when stp_read_xsrc_from_object(data) is {
                Result.ok(value: x) => {
                    let mutable xs: [string] = [x]
                    return Result.ok(value: xs)
                }
                Result.error(problem: msg) => { return Result.error(problem: path + ": " + msg) }
            }
        }
        Result.error(problem: msg) => { return Result.error(problem: path + ": " + msg) }
    }
    return Result.error(problem: "unreachable")
}

function stp_cc_compile_one_object(elf: boolean, flags: StpCcFlags, input: string, out_path: string) -> Result<unit, string> {
    when stp_cc_translate_c(flags, input) is {
        Result.error(problem: msg) => { return Result.error(problem: msg) }
        Result.ok(value: tr) => {
            let full = stp_prelude_for(tr.stp_ct_used) + tr.stp_ct_body
            return stp_compile_x_to_object(full, tr.stp_ct_body, elf, out_path)
        }
    }
    return Result.error(problem: "unreachable")
}

function stp_cc_emit_preprocessed(flags: StpCcFlags, out_opt: Option<string>, inputs: [string]) -> Result<unit, string> {
    let mutable b = new_string_builder()
    let mutable i = 0
    while i < inputs.length() {
        when stp_read_text(inputs[i]) is {
            Result.ok(value: src) => { b.append(stp_preprocess_c(flags.stp_cf_defines, flags.stp_cf_undefs, flags.stp_cf_includes, inputs[i], src)) }
            Result.error(problem: msg) => { return Result.error(problem: inputs[i] + ": " + msg) }
        }
        i += 1
    }
    let text = b.to_string()
    when out_opt is {
        Option.some(value: p) => { return stp_write_text(p, text) }
        Option.none => {
            stage1_toolchain_util_write_stdout(text)
            return Result.ok(value: ())
        }
    }
    return Result.ok(value: ())
}

function stp_cc_emit_asm(flags: StpCcFlags, out_opt: Option<string>, input: string) -> Result<unit, string> {
    when stp_cc_translate_c(flags, input) is {
        Result.error(problem: msg) => { return Result.error(problem: msg) }
        Result.ok(value: tr) => {
            let full = stp_prelude_for(tr.stp_ct_used) + tr.stp_ct_body
            let t = stp_make_temp_exe("asmobj")
            let mutable obj_ext = ".o"
            if os.is_windows() then {
                obj_ext = ".obj"
            }
            let obj_path = stp_remove_ext(t.stp_te_path) + obj_ext
            when stp_compile_x_to_object(full, tr.stp_ct_body, false, obj_path) is {
                Result.error(problem: msg) => {
                    stp_temp_cleanup(t)
                    return Result.error(problem: msg)
                }
                Result.ok(value: _) => { }
            }
            let mutable text_bytes: Bytes = bytes.new()
            when stp_read_bytes(obj_path) is {
                Result.ok(value: data) => {
                    when stage1_toolchain_obj_parse_coff(data) is {
                        Option.some(value: co) => {
                            let mutable j = 0
                            while j < co.co_sections.length() {
                                let s = co.co_sections[j]
                                if s.cs_name == ".text" and s.cs_rawptr + s.cs_rawsize <= bytes.length(data) then {
                                    text_bytes = bytes.slice(data, s.cs_rawptr, s.cs_rawptr + s.cs_rawsize)
                                }
                                j += 1
                            }
                        }
                        Option.none => { }
                    }
                }
                Result.error(problem: _) => { }
            }
            stp_temp_cleanup(t)
            let mutable b = new_string_builder()
            b.append("\t.text\n")
            let n = bytes.length(text_bytes)
            let mutable i = 0
            while i < n {
                if i % 16 == 0 then {
                    if i == 0 then {
                        b.append("\t.byte ")
                    } else {
                        b.append("\n\t.byte ")
                    }
                }
                if i % 16 > 0 then {
                    b.append_char(',')
                }
                let v = bytes.at(text_bytes, i)
                b.append("0x")
                let digits = "0123456789abcdef"
                b.append_char(digits[(v >> 4) & 15])
                b.append_char(digits[v & 15])
                i += 1
            }
            if n > 0 then {
                b.append("\n")
            }
            let out_text = b.to_string()
            when out_opt is {
                Option.some(value: p) => { return stp_write_text(p, out_text) }
                Option.none => {
                    stage1_toolchain_util_write_stdout(out_text)
                    return Result.ok(value: ())
                }
            }
        }
    }
    return Result.ok(value: ())
}

function stp_cc_check_syntax(flags: StpCcFlags, input: string) -> Result<unit, string> {
    when stp_cc_translate_c(flags, input) is {
        Result.error(problem: msg) => { return Result.error(problem: msg) }
        Result.ok(value: tr) => {
            let full = stp_prelude_for(tr.stp_ct_used) + tr.stp_ct_body
            return stp_check_x_source(full)
        }
    }
    return Result.ok(value: ())
}

function stp_cc_link(elf: boolean, flags: StpCcFlags, inputs: [string], out_path: string) -> Result<unit, string> {
    let mutable bodies: [string] = []
    let mutable i = 0
    while i < inputs.length() {
        let input = inputs[i]
        if stp_cc_is_object_input(input) then {
            when stp_cc_read_object_xsrc(input) is {
                Result.error(problem: msg) => { return Result.error(problem: msg) }
                Result.ok(value: xs) => {
                    let mutable j = 0
                    while j < xs.length() {
                        bodies.push(xs[j])
                        j += 1
                    }
                }
            }
        } else {
            when stp_cc_translate_c(flags, input) is {
                Result.error(problem: msg) => { return Result.error(problem: msg) }
                Result.ok(value: tr) => { bodies.push(tr.stp_ct_body) }
            }
        }
        i += 1
    }
    let full = stp_prelude_all() + "\n" + strings.join(bodies, "\n")
    return stp_compile_x_to_exe(full, out_path)
}

function stage1_toolchain_pure_cc_execute(mode: string, target: string, out_opt: Option<string>, inputs: [string], flags: StpCcFlags) -> integer {
    let elf = stp_is_elf_target(target)
    if mode == "-E" then {
        when stp_cc_emit_preprocessed(flags, out_opt, inputs) is {
            Result.ok(value: _) => { return 0 }
            Result.error(problem: msg) => {
                stage1_toolchain_util_write_stderr("x cc: " + msg + "\n")
                return 1
            }
        }
    }
    if mode == "-S" then {
        let mutable i = 0
        while i < inputs.length() {
            let input = inputs[i]
            let mutable target_out: Option<string> = Option.some(value: stp_remove_ext(input) + ".s")
            when out_opt is {
                Option.some(value: p) => { target_out = Option.some(value: p) }
                Option.none => { }
            }
            when stp_cc_emit_asm(flags, target_out, input) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x cc: " + msg + "\n")
                    return 1
                }
                Result.ok(value: _) => { }
            }
            i += 1
        }
        return 0
    }
    if mode == "-c" then {
        let mutable i = 0
        while i < inputs.length() {
            let input = inputs[i]
            if not stp_cc_is_object_input(input) then {
                let mutable out_path = stp_remove_ext(input) + ".o"
                when out_opt is {
                    Option.some(value: p) => { out_path = p }
                    Option.none => { }
                }
                when stp_cc_compile_one_object(elf, flags, input, out_path) is {
                    Result.error(problem: msg) => {
                        stage1_toolchain_util_write_stderr("x cc: " + msg + "\n")
                        return 1
                    }
                    Result.ok(value: _) => { }
                }
            }
            i += 1
        }
        return 0
    }
    if mode == "syntax" then {
        let mutable i = 0
        while i < inputs.length() {
            when stp_cc_check_syntax(flags, inputs[i]) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x cc: " + msg + "\n")
                    return 1
                }
                Result.ok(value: _) => { }
            }
            i += 1
        }
        return 0
    }
    let mutable out_path = "a.out"
    when out_opt is {
        Option.some(value: p) => { out_path = p }
        Option.none => {
            if inputs.length() == 1 then {
                out_path = stp_remove_ext(inputs[0]) + ".out"
            } else if os.is_windows() then {
                out_path = "a.exe"
            }
        }
    }
    when stp_cc_link(elf, flags, inputs, out_path) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x cc: " + msg + "\n")
            return 1
        }
        Result.ok(value: _) => { return 0 }
    }
    return 1
}

// ---------------------------------------------------------------- Go driver

function stp_go_env_values() -> [(string, string)] {
    let os_name = stp_host_os()
    let arch = stp_host_arch()
    let home = stp_env("HOME")
    let mutable gopath = stp_env("GOPATH")
    if gopath == "" then {
        if home != "" then {
            gopath = stage1_toolchain_util_join_path(home, "go")
        }
    }
    let mutable gocache = stp_env("GOCACHE")
    if gocache == "" then {
        let la = stp_env("LOCALAPPDATA")
        if la != "" then {
            gocache = stage1_toolchain_util_join_path(la, "go-build")
        } else if home != "" then {
            gocache = stage1_toolchain_util_join_path(stage1_toolchain_util_join_path(home, ".cache"), "go-build")
        }
    }
    let cwd = stp_cwd()
    let mutable gomod = ""
    if filesystem.is_file("go.mod") then {
        gomod = stage1_toolchain_util_join_path(cwd, "go.mod")
    }
    let mutable gowork = ""
    if filesystem.is_file("go.work") then {
        gowork = stage1_toolchain_util_join_path(cwd, "go.work")
    }
    let mutable exe_suffix = ""
    if os.is_windows() then {
        exe_suffix = ".exe"
    }
    let mutable out: [(string, string)] = []
    out.push(("CGO_ENABLED", "0"))
    out.push(("GO111MODULE", "on"))
    out.push(("GOAMD64", "v1"))
    out.push(("GOARCH", arch))
    out.push(("GOBIN", stp_env("GOBIN")))
    out.push(("GOCACHE", gocache))
    out.push(("GOENV", stp_env("GOENV")))
    out.push(("GOEXE", exe_suffix))
    out.push(("GOFLAGS", stp_env("GOFLAGS")))
    out.push(("GOHOSTARCH", arch))
    out.push(("GOHOSTOS", os_name))
    out.push(("GOMOD", gomod))
    out.push(("GOMODCACHE", stage1_toolchain_util_join_path(gopath, "pkg/mod")))
    out.push(("GOOS", os_name))
    out.push(("GOPATH", gopath))
    out.push(("GOPROXY", "off"))
    out.push(("GOROOT", "x-pure-toolchain"))
    out.push(("GOSUMDB", "off"))
    out.push(("GOTOOLCHAIN", "local"))
    out.push(("GOVERSION", "go1.27.5-xpure"))
    out.push(("GOWORK", gowork))
    return out
}

function stp_go_env_lookup(name: string) -> string {
    let vals = stp_go_env_values()
    let mutable i = 0
    while i < vals.length() {
        let pair = vals[i]
        let (k, v) = pair
        if k == name then {
            return v
        }
        i += 1
    }
    return ""
}

function stp_go_read_file(path: string) -> Result<string, string> {
    when stp_read_text(path) is {
        Result.ok(value: s) => { return Result.ok(value: s) }
        Result.error(problem: msg) => { return Result.error(problem: path + ": " + msg) }
    }
    return Result.error(problem: path)
}

function stp_go_parse_files(files: [string]) -> Result<[StpParsed], string> {
    let mutable out: [StpParsed] = []
    let mutable i = 0
    while i < files.length() {
        when stp_go_read_file(files[i]) is {
            Result.error(problem: msg) => { return Result.error(problem: msg) }
            Result.ok(value: src) => {
                try {
                    out.push(stp_parse_dialect("go", src))
                } catch err: StpErr {
                    return Result.error(problem: files[i] + ": " + stp_catch_text(err))
                }
            }
        }
        i += 1
    }
    return Result.ok(value: out)
}

record StpEmit {
    stp_em_parsed: StpParsed,
    stp_em_full: string,
    stp_em_body: string,
    stp_em_used: [string],
}

function stp_go_emit_program(files: [string]) -> Result<StpEmit, string> {
    when stp_go_parse_files(files) is {
        Result.error(problem: msg) => { return Result.error(problem: msg) }
        Result.ok(value: ps) => {
            let merged = stp_merge_parsed(ps)
            try {
                let triple = stp_build_source("go", merged)
                let (full, body, used) = triple
                return Result.ok(value: StpEmit(stp_em_parsed: merged, stp_em_full: full, stp_em_body: body, stp_em_used: used))
            } catch err: StpErr {
                return Result.error(problem: stp_catch_text(err))
            }
        }
    }
    return Result.error(problem: "unreachable")
}

function stp_has_main(p: StpParsed) -> boolean {
    let mutable i = 0
    while i < p.stp_p_fns.length() {
        let f = p.stp_p_fns[i]
        if f.stp_fn_name == "main" and not f.stp_fn_is_proto then {
            return true
        }
        i += 1
    }
    return false
}

function stp_go_walk(dir: string, include_tests: boolean, mutable acc: [string]) {
    when filesystem.list_directory(dir) is {
        Result.ok(value: entries) => {
            let mutable names: [string] = []
            let mutable i = 0
            while i < entries.length() {
                names.push(entries[i].name)
                i += 1
            }
            sort.sort_strings(names)
            let mutable j = 0
            while j < names.length() {
                let name = names[j]
                let full = stage1_toolchain_util_join_path(dir, name)
                if filesystem.is_directory(full) then {
                    let skip = name == "vendor" or name == "testdata" or name == "target" or (name.length() > 0 and (name[0] == '.' or name[0] == '_'))
                    if not skip then {
                        stp_go_walk(full, include_tests, acc)
                    }
                } else if strings.ends_with(name, ".go") and (include_tests or not strings.ends_with(name, "_test.go")) then {
                    acc.push(full)
                }
                j += 1
            }
        }
        Result.error(problem: _) => { }
    }
}

function stp_go_collect_files(pkgs: [string], include_tests: boolean) -> [string] {
    let mutable out: [string] = []
    let mutable pi = 0
    while pi < pkgs.length() {
        let pkg = pkgs[pi]
        if strings.ends_with(pkg, ".go") then {
            if filesystem.is_file(pkg) then {
                out.push(pkg)
            }
        } else if pkg == "..." or strings.ends_with(pkg, "/...") then {
            let mutable root = "."
            if pkg != "..." then {
                root = stp_substr(pkg, 0, pkg.length() - 4)
                if root == "" then {
                    root = "."
                }
            }
            if filesystem.is_directory(root) then {
                stp_go_walk(root, include_tests, out)
            }
        } else {
            let mutable dir = "."
            if filesystem.is_directory(pkg) then {
                dir = pkg
            }
            when filesystem.list_directory(dir) is {
                Result.ok(value: entries) => {
                    let mutable names: [string] = []
                    let mutable i = 0
                    while i < entries.length() {
                        names.push(entries[i].name)
                        i += 1
                    }
                    sort.sort_strings(names)
                    let mutable j = 0
                    while j < names.length() {
                        let name = names[j]
                        let full = stage1_toolchain_util_join_path(dir, name)
                        if filesystem.is_file(full) and strings.ends_with(name, ".go") and (include_tests or not strings.ends_with(name, "_test.go")) then {
                            out.push(full)
                        }
                        j += 1
                    }
                }
                Result.error(problem: _) => { }
            }
        }
        pi += 1
    }
    let mutable uniq: [string] = []
    let mutable k = 0
    while k < out.length() {
        if not stp_in_list(uniq, out[k]) then {
            uniq.push(out[k])
        }
        k += 1
    }
    sort.sort_strings(uniq)
    return uniq
}

record StpGoMod {
    stp_gm_module: string,
    stp_gm_go: string,
    stp_gm_requires: [(string, string)],
    stp_gm_replaces: [(string, string)],
}

function stp_parse_go_mod(text: string) -> StpGoMod {
    let mutable module_name = ""
    let mutable go_ver = ""
    let mutable requires: [(string, string)] = []
    let mutable replaces: [(string, string)] = []
    let lines = strings.lines(text)
    let mutable in_require = false
    let mutable in_replace = false
    let mutable i = 0
    while i < lines.length() {
        let raw = lines[i]
        let mutable cut = raw.length()
        let mutable k = 0
        while k + 1 < raw.length() {
            if raw[k] == '/' and raw[k + 1] == '/' then {
                if k < cut then {
                    cut = k
                }
                k = raw.length()
            } else {
                k += 1
            }
        }
        let line = strings.trim(stp_substr(raw, 0, cut))
        if line == "" then {
        } else if line == ")" then {
            in_require = false
            in_replace = false
        } else if stp_starts_with(line, "module ") then {
            module_name = strings.trim(stp_substr(line, 7, line.length() - 7))
        } else if stp_starts_with(line, "go ") then {
            go_ver = strings.trim(stp_substr(line, 3, line.length() - 3))
        } else if stp_starts_with(line, "require (") then {
            in_require = true
        } else if stp_starts_with(line, "replace (") then {
            in_replace = true
        } else if stp_starts_with(line, "require ") then {
            let parts = strings.fields(stp_substr(line, 8, line.length() - 8))
            if parts.length() >= 2 then {
                requires.push((parts[0], parts[1]))
            }
        } else if stp_starts_with(line, "replace ") then {
            let parts = strings.fields(stp_substr(line, 8, line.length() - 8))
            if parts.length() >= 4 and parts[2] == "=>" then {
                replaces.push((parts[0], parts[3]))
            } else if parts.length() >= 3 and parts[1] == "=>" then {
                replaces.push((parts[0], parts[2]))
            }
        } else if in_require then {
            let parts = strings.fields(line)
            if parts.length() >= 2 then {
                requires.push((parts[0], parts[1]))
            }
        } else if in_replace then {
            let parts = strings.fields(line)
            if parts.length() >= 4 and parts[2] == "=>" then {
                replaces.push((parts[0], parts[3]))
            } else if parts.length() >= 3 and parts[1] == "=>" then {
                replaces.push((parts[0], parts[2]))
            }
        }
        i += 1
    }
    return StpGoMod(stp_gm_module: module_name, stp_gm_go: go_ver, stp_gm_requires: requires, stp_gm_replaces: replaces)
}

function stp_read_go_mod() -> Result<StpGoMod, string> {
    if not filesystem.is_file("go.mod") then {
        return Result.error(problem: "go: go.mod file not found in current directory or any parent directory")
    }
    when stp_read_text("go.mod") is {
        Result.ok(value: text) => { return Result.ok(value: stp_parse_go_mod(text)) }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "go.mod")
}

function stp_go_render_mod(gm: StpGoMod) -> string {
    let mutable b = new_string_builder()
    b.append("module " + gm.stp_gm_module + "\n\n")
    if gm.stp_gm_go != "" then {
        b.append("go " + gm.stp_gm_go + "\n\n")
    }
    if gm.stp_gm_requires.length() == 1 then {
        let pair = gm.stp_gm_requires[0]
        let (p, v) = pair
        b.append("require " + p + " " + v + "\n")
    } else if gm.stp_gm_requires.length() > 1 then {
        b.append("require (\n")
        let mutable i = 0
        while i < gm.stp_gm_requires.length() {
            let pair = gm.stp_gm_requires[i]
            let (p, v) = pair
            b.append("\t" + p + " " + v + "\n")
            i += 1
        }
        b.append(")\n")
    }
    if gm.stp_gm_replaces.length() == 1 then {
        let pair = gm.stp_gm_replaces[0]
        let (a, c) = pair
        b.append("replace " + a + " => " + c + "\n")
    } else if gm.stp_gm_replaces.length() > 1 then {
        b.append("replace (\n")
        let mutable i = 0
        while i < gm.stp_gm_replaces.length() {
            let pair = gm.stp_gm_replaces[i]
            let (a, c) = pair
            b.append("\t" + a + " => " + c + "\n")
            i += 1
        }
        b.append(")\n")
    }
    return b.to_string()
}

function stp_parse_go_work(text: string) -> [string] {
    let mutable uses: [string] = []
    let lines = strings.lines(text)
    let mutable in_use = false
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(lines[i])
        if line == ")" then {
            in_use = false
        } else if stp_starts_with(line, "use (") then {
            in_use = true
        } else if stp_starts_with(line, "use ") then {
            uses.push(strings.trim(stp_substr(line, 4, line.length() - 4)))
        } else if in_use and line != "" then {
            uses.push(line)
        }
        i += 1
    }
    return uses
}

function stp_render_go_work(uses: [string]) -> string {
    let mutable b = new_string_builder()
    b.append("go 1.27\n\n")
    if uses.length() == 1 then {
        b.append("use " + uses[0] + "\n")
    } else if uses.length() > 1 then {
        b.append("use (\n")
        let mutable i = 0
        while i < uses.length() {
            b.append("\t" + uses[i] + "\n")
            i += 1
        }
        b.append(")\n")
    }
    return b.to_string()
}

function stp_go_default_exe_name(pkg: string) -> string {
    let mutable module_name = ""
    if filesystem.is_file("go.mod") then {
        when stp_read_text("go.mod") is {
            Result.ok(value: text) => {
                let gm = stp_parse_go_mod(text)
                let parts = strings.split(gm.stp_gm_module, "/")
                if parts.length() > 0 then {
                    module_name = parts[parts.length() - 1]
                }
            }
            Result.error(problem: _) => { }
        }
    }
    let mutable base = module_name
    if base == "" then {
        if pkg == "." or pkg == "" then {
            when os.current_directory() is {
                Result.ok(value: d) => { base = stage1_toolchain_util_basename(d) }
                Result.error(problem: _) => { base = "main" }
            }
        } else {
            base = stage1_toolchain_util_basename(pkg)
        }
        if base == "." or base == "" then {
            base = "main"
        }
    }
    if os.is_windows() and not strings.ends_with(base, ".exe") then {
        base = base + ".exe"
    }
    return base
}

function stage1_toolchain_pure_go_version(args: [string]) {
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-json" or a == "--json" then {
            json = true
        } else if a == "-m" then {
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        }
        i += 1
    }
    let version = "go version xgo0.0.3 (pure-X toolchain; go1.27.5 baseline) " + stp_host_os() + "/" + stp_host_arch()
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("version", stage1_toolchain_util_json_string(version))]))
    } else {
        stage1_toolchain_util_write_stdout(version + "\n")
    }
    os.exit(0)
}

function stage1_toolchain_pure_go_env(args: [string]) {
    let mutable json = false
    let mutable names: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-json" or a == "--json" then {
            json = true
        } else if a == "-u" or a == "-w" then {
            i += 1
        } else if strings.starts_with(a, "-u=") or strings.starts_with(a, "-w=") then {
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            names.push(a)
        }
        i += 1
    }
    let vals = stp_go_env_values()
    if json then {
        let mutable fields: [(string, string)] = []
        if names.length() == 0 then {
            let mutable j = 0
            while j < vals.length() {
                let pair = vals[j]
                let (k, v) = pair
                fields.push((k, stage1_toolchain_util_json_string(v)))
                j += 1
            }
        } else {
            let mutable j = 0
            while j < names.length() {
                fields.push((names[j], stage1_toolchain_util_json_string(stp_go_env_lookup(names[j]))))
                j += 1
            }
        }
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object(fields))
    } else if names.length() == 0 then {
        let mutable j = 0
        while j < vals.length() {
            let pair = vals[j]
            let (k, v) = pair
            stage1_toolchain_util_write_stdout(k + "=" + v + "\n")
            j += 1
        }
    } else {
        let mutable j = 0
        while j < names.length() {
            stage1_toolchain_util_write_stdout(stp_go_env_lookup(names[j]) + "\n")
            j += 1
        }
    }
    os.exit(0)
}

function stp_go_apply_chdir(chdir: Option<string>) {
    when chdir is {
        Option.some(value: d) => {
            if filesystem.is_directory(d) then {
                when os.change_directory(d) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: msg) => { stp_fail_msg("go", msg, 2) }
                }
            } else {
                stp_fail_msg("go", "chdir " + d + ": no such directory", 2)
            }
        }
        Option.none => { }
    }
}

record StpGoBuildOpts {
    stp_gbo_out: Option<string>,
    stp_gbo_dry: boolean,
    stp_gbo_x: boolean,
    stp_gbo_v: boolean,
    stp_gbo_json: boolean,
    stp_gbo_chdir: Option<string>,
    stp_gbo_pkgs: [string],
    stp_gbo_prog_args: [string],
}

function stp_go_parse_build_flags(run_mode: boolean, args: [string]) -> StpGoBuildOpts {
    let mutable out: Option<string> = Option.none
    let mutable dry = false
    let mutable px = false
    let mutable pv = false
    let mutable pj = false
    let mutable chdir: Option<string> = Option.none
    let mutable pkgs: [string] = []
    let mutable prog_args: [string] = []
    let value_flags = ["-tags", "-gcflags", "-ldflags", "-mod", "-buildmode", "-compiler", "-asmflags", "-p", "-pkgdir", "-toolexec", "-overlay", "-vettool", "-buildvcs", "-modfile", "-pgo", "-gccgoflags", "-installsuffix"]
    let mutable i = 0
    let mutable stop = false
    while i < args.length() and not stop {
        let a = args[i]
        if a == "--" then {
            let mutable j = i + 1
            while j < args.length() {
                prog_args.push(args[j])
                j += 1
            }
            stop = true
        } else if a == "-o" or a == "--o" then {
            if i + 1 >= args.length() then {
                stp_fail_msg("go", "option `" + a + "` requires a value", 2)
            }
            out = Option.some(value: args[i + 1])
            i += 2
        } else if strings.starts_with(a, "-o=") then {
            out = Option.some(value: stp_substr(a, 3, a.length() - 3))
            i += 1
        } else if a == "-n" then {
            dry = true
            i += 1
        } else if a == "-x" then {
            px = true
            i += 1
        } else if a == "-v" then {
            pv = true
            i += 1
        } else if a == "-json" then {
            pj = true
            i += 1
        } else if a == "-C" then {
            if i + 1 >= args.length() then {
                stp_fail_msg("go", "option `-C` requires a value", 2)
            }
            chdir = Option.some(value: args[i + 1])
            i += 2
        } else if strings.starts_with(a, "-C=") then {
            chdir = Option.some(value: stp_substr(a, 3, a.length() - 3))
            i += 1
        } else if a == "-a" or a == "-trimpath" or a == "-race" or a == "-msan" or a == "-asan" or a == "-linkshared" or a == "-work" or a == "-cover" then {
            i += 1
        } else if stp_in_list(value_flags, a) then {
            i += 2
        } else if strings.starts_with(a, "-") then {
            let mutable known = false
            let mutable k = 0
            while k < value_flags.length() {
                if strings.starts_with(a, value_flags[k] + "=") then {
                    known = true
                }
                k += 1
            }
            if known then {
                i += 1
            } else {
                stp_fail_msg("go", "unknown option `" + a + "`", 2)
            }
        } else if run_mode then {
            pkgs.push(a)
            let mutable j = i + 1
            while j < args.length() {
                prog_args.push(args[j])
                j += 1
            }
            stop = true
        } else {
            pkgs.push(a)
            i += 1
        }
    }
    return StpGoBuildOpts(stp_gbo_out: out, stp_gbo_dry: dry, stp_gbo_x: px, stp_gbo_v: pv, stp_gbo_json: pj, stp_gbo_chdir: chdir, stp_gbo_pkgs: pkgs, stp_gbo_prog_args: prog_args)
}

function stage1_toolchain_pure_go_build(args: [string]) {
    let opts = stp_go_parse_build_flags(false, args)
    stp_go_apply_chdir(opts.stp_gbo_chdir)
    let mutable pkgs: [string] = ["."]
    if opts.stp_gbo_pkgs.length() > 0 then {
        pkgs = opts.stp_gbo_pkgs
    }
    let files = stp_go_collect_files(pkgs, false)
    if files.length() == 0 then {
        stage1_toolchain_util_write_stderr("x go build: no Go files in " + strings.join(pkgs, " ") + "\n")
        os.exit(1)
    }
    let mutable out = stp_go_default_exe_name(pkgs[0])
    when opts.stp_gbo_out is {
        Option.some(value: o) => { out = o }
        Option.none => { }
    }
    if opts.stp_gbo_x or opts.stp_gbo_v then {
        stage1_toolchain_util_write_stderr("x go build -o " + out + " " + strings.join(files, " ") + "\n")
    }
    if opts.stp_gbo_dry then {
        stage1_toolchain_util_write_stdout("x go build -o " + out + " " + strings.join(files, " ") + "\n")
        os.exit(0)
    }
    when stp_go_emit_program(files) is {
        Result.error(problem: msg) => {
            if opts.stp_gbo_json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go build: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: em) => {
            if not stp_has_main(em.stp_em_parsed) then {
                let msg = "no main function in package"
                if opts.stp_gbo_json then {
                    stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
                } else {
                    stage1_toolchain_util_write_stderr("x go build: " + msg + "\n")
                }
                os.exit(1)
            }
            when stp_compile_x_to_exe(em.stp_em_full, out) is {
                Result.error(problem: msg) => {
                    if opts.stp_gbo_json then {
                        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
                    } else {
                        stage1_toolchain_util_write_stderr("x go build: " + msg + "\n")
                    }
                    os.exit(1)
                }
                Result.ok(value: _) => {
                    if opts.stp_gbo_json then {
                        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("output", stage1_toolchain_util_json_string(out))]))
                    }
                    os.exit(0)
                }
            }
        }
    }
}

function stage1_toolchain_pure_go_run(args: [string]) {
    let opts = stp_go_parse_build_flags(true, args)
    stp_go_apply_chdir(opts.stp_gbo_chdir)
    if opts.stp_gbo_pkgs.length() == 0 then {
        stp_fail_msg("go", "no package or .go files listed", 2)
    }
    let files = stp_go_collect_files(opts.stp_gbo_pkgs, false)
    if files.length() == 0 then {
        stage1_toolchain_util_write_stderr("x go run: no Go files in " + strings.join(opts.stp_gbo_pkgs, " ") + "\n")
        os.exit(1)
    }
    when stp_go_emit_program(files) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x go run: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: em) => {
            if not stp_has_main(em.stp_em_parsed) then {
                stage1_toolchain_util_write_stderr("x go run: no main function in package\n")
                os.exit(1)
            }
            let t = stp_make_temp_exe("x_go_run")
            when stp_compile_x_to_exe(em.stp_em_full, t.stp_te_path) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x go run: " + msg + "\n")
                    stp_temp_cleanup(t)
                    os.exit(1)
                }
                Result.ok(value: _) => { }
            }
            let code = stp_run_program(t.stp_te_path, opts.stp_gbo_prog_args)
            stp_temp_cleanup(t)
            os.exit(code)
        }
    }
}

function stage1_toolchain_pure_go_test(args: [string]) {
    let mutable run_filter = ""
    let mutable skip_filter = ""
    let mutable list_pat = ""
    let mutable has_list = false
    let mutable json = false
    let mutable compile_only = false
    let mutable out_opt = ""
    let mutable has_out = false
    let mutable chdir: Option<string> = Option.none
    let mutable pkgs: [string] = []
    let mutable prog_args: [string] = []
    let value_flags = ["-run", "-skip", "-list", "-count", "-timeout", "-shuffle", "-vet", "-parallel", "-p", "-exec", "-bench", "-benchtime", "-cpu", "-coverprofile", "-covermode", "-coverpkg", "-cpuprofile", "-memprofile", "-blockprofile", "-mutexprofile", "-trace", "-mod", "-tags", "-C", "-o", "-gcflags", "-ldflags"]
    let mutable i = 0
    let mutable stop = false
    while i < args.length() and not stop {
        let a = args[i]
        if a == "-args" then {
            let mutable j = i + 1
            while j < args.length() {
                prog_args.push(args[j])
                j += 1
            }
            stop = true
        } else if a == "-run" and i + 1 < args.length() then {
            run_filter = args[i + 1]
            i += 2
        } else if strings.starts_with(a, "-run=") then {
            run_filter = stp_substr(a, 5, a.length() - 5)
            i += 1
        } else if a == "-skip" and i + 1 < args.length() then {
            skip_filter = args[i + 1]
            i += 2
        } else if a == "-list" and i + 1 < args.length() then {
            list_pat = args[i + 1]
            has_list = true
            i += 2
        } else if strings.starts_with(a, "-list=") then {
            list_pat = stp_substr(a, 6, a.length() - 6)
            has_list = true
            i += 1
        } else if a == "-v" then {
            i += 1
        } else if a == "-json" then {
            json = true
            i += 1
        } else if a == "-c" then {
            compile_only = true
            i += 1
        } else if a == "-o" and i + 1 < args.length() then {
            out_opt = args[i + 1]
            has_out = true
            i += 2
        } else if strings.starts_with(a, "-o=") then {
            out_opt = stp_substr(a, 3, a.length() - 3)
            has_out = true
            i += 1
        } else if a == "-C" and i + 1 < args.length() then {
            chdir = Option.some(value: args[i + 1])
            i += 2
        } else if a == "-short" or a == "-failfast" or a == "-race" or a == "-cover" or a == "-benchmem" or a == "-fullpath" then {
            i += 1
        } else if stp_in_list(value_flags, a) then {
            i += 2
        } else if strings.starts_with(a, "-") then {
            let mutable known = false
            let mutable k = 0
            while k < value_flags.length() {
                if strings.starts_with(a, value_flags[k] + "=") then {
                    known = true
                }
                k += 1
            }
            if known then {
                i += 1
            } else {
                stp_fail_msg("go", "unknown option `" + a + "`", 2)
            }
        } else {
            pkgs.push(a)
            i += 1
        }
    }
    stp_go_apply_chdir(chdir)
    let mutable real_pkgs: [string] = ["."]
    if pkgs.length() > 0 then {
        real_pkgs = pkgs
    }
    let all_files = stp_go_collect_files(real_pkgs, true)
    let mutable test_files: [string] = []
    let mutable src_files: [string] = []
    let mutable fi = 0
    while fi < all_files.length() {
        if strings.ends_with(all_files[fi], "_test.go") then {
            test_files.push(all_files[fi])
        } else {
            src_files.push(all_files[fi])
        }
        fi += 1
    }
    let src_parsed_r = stp_go_parse_files(src_files)
    let test_parsed_r = stp_go_parse_files(test_files)
    let mutable src_parsed = StpParsed(stp_p_fns: [], stp_p_tests: [])
    let mutable test_parsed = StpParsed(stp_p_fns: [], stp_p_tests: [])
    when src_parsed_r is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go test: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: ps) => { src_parsed = stp_merge_parsed(ps) }
    }
    when test_parsed_r is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go test: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: ps) => { test_parsed = stp_merge_parsed(ps) }
    }
    let mutable tests: [StpFunc] = []
    let mutable ti = 0
    while ti < test_parsed.stp_p_tests.length() {
        tests.push(test_parsed.stp_p_tests[ti])
        ti += 1
    }
    if has_list then {
        let mutable j = 0
        while j < tests.length() {
            let f = tests[j]
            if stp_go_test_match(list_pat, f.stp_fn_name) then {
                stage1_toolchain_util_write_stdout(f.stp_fn_name + "\n")
            }
            j += 1
        }
        os.exit(0)
    }
    if tests.length() == 0 then {
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("exit_code", stage1_toolchain_util_json_int(0)), ("output", stage1_toolchain_util_json_string(""))]))
        } else {
            stage1_toolchain_util_write_stdout("?   x-go-test [no test files]\n")
        }
        os.exit(0)
    }
    let mutable filtered: [StpFunc] = []
    let mutable j = 0
    while j < tests.length() {
        let f = tests[j]
        if stp_go_test_match(run_filter, f.stp_fn_name) and (skip_filter == "" or not stp_go_test_match(skip_filter, f.stp_fn_name)) then {
            filtered.push(f)
        }
        j += 1
    }
    let mutable funcs: [StpFunc] = []
    let mutable k = 0
    while k < src_parsed.stp_p_fns.length() {
        funcs.push(src_parsed.stp_p_fns[k])
        k += 1
    }
    k = 0
    while k < test_parsed.stp_p_fns.length() {
        funcs.push(test_parsed.stp_p_fns[k])
        k += 1
    }
    let mutable full_r: Result<string, string> = Result.error(problem: "unreachable")
    try {
        let pair = stp_emit_harness("go", funcs, filtered, "go", "__x_tc_gotest", run_filter, false)
        let (body, used) = pair
        full_r = Result.ok(value: stp_prelude_for(used) + body)
    } catch err: StpErr {
        full_r = Result.error(problem: stp_catch_text(err))
    }
    let mutable full = ""
    when full_r is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go test: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: s) => { full = s }
    }
    let mutable exe = ""
    let mutable temp: Option<StpTempExe> = Option.none
    if compile_only then {
        if has_out then {
            exe = out_opt
        } else {
            let mutable base = "x"
            if real_pkgs[0] == "." then {
                when os.current_directory() is {
                    Result.ok(value: d) => { base = stage1_toolchain_util_basename(d) }
                    Result.error(problem: _) => { base = "x" }
                }
            } else {
                base = stage1_toolchain_util_basename(real_pkgs[0])
            }
            let mutable test_ext = ""
            if os.is_windows() then {
                test_ext = ".exe"
            }
            exe = base + ".test" + test_ext
        }
    } else {
        let t = stp_make_temp_exe("x_go_test")
        temp = Option.some(value: t)
        exe = t.stp_te_path
    }
    when stp_compile_x_to_exe(full, exe) is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go test: " + msg + "\n")
            }
            when temp is {
                Option.some(value: t) => { stp_temp_cleanup(t) }
                Option.none => { }
            }
            os.exit(1)
        }
        Result.ok(value: _) => { }
    }
    if compile_only then {
        stage1_toolchain_util_write_stdout(exe + "\n")
        os.exit(0)
    }
    if json then {
        when stage1_toolchain_util_run_capture(exe, prog_args) is {
            Result.ok(value: res) => {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(res.exit_code == 0)), ("exit_code", stage1_toolchain_util_json_int(res.exit_code)), ("output", stage1_toolchain_util_json_string(res.stdout))]))
                when temp is {
                    Option.some(value: t) => { stp_temp_cleanup(t) }
                    Option.none => { }
                }
                os.exit(res.exit_code)
            }
            Result.error(problem: msg) => {
                stage1_toolchain_util_write_stderr("x go test: " + msg + "\n")
                when temp is {
                    Option.some(value: t) => { stp_temp_cleanup(t) }
                    Option.none => { }
                }
                os.exit(1)
            }
        }
    }
    let code = stp_run_program(exe, prog_args)
    when temp is {
        Option.some(value: t) => { stp_temp_cleanup(t) }
        Option.none => { }
    }
    os.exit(code)
}

function stage1_toolchain_pure_go_fmt(args: [string]) {
    let mutable dry = false
    let mutable print_cmds = false
    let mutable list_only = false
    let mutable pkgs: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-n" then {
            dry = true
        } else if a == "-x" then {
            print_cmds = true
        } else if a == "-l" then {
            list_only = true
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            pkgs.push(a)
        }
        i += 1
    }
    let mutable real_pkgs: [string] = ["."]
    if pkgs.length() > 0 then {
        real_pkgs = pkgs
    }
    let files = stp_go_collect_files(real_pkgs, true)
    if files.length() == 0 then {
        stage1_toolchain_util_write_stderr("x go fmt: no Go files in " + strings.join(real_pkgs, " ") + "\n")
        os.exit(1)
    }
    let mutable fi = 0
    while fi < files.length() {
        let f = files[fi]
        when stp_go_read_file(f) is {
            Result.error(problem: msg) => {
                stage1_toolchain_util_write_stderr("x go fmt: " + msg + "\n")
                os.exit(1)
            }
            Result.ok(value: src) => {
                let formatted = stp_format_go(src)
                if formatted != src then {
                    if dry or print_cmds then {
                        stage1_toolchain_util_write_stdout("gofmt -w " + f + "\n")
                    }
                    if not dry then {
                        if list_only then {
                            stage1_toolchain_util_write_stdout(f + "\n")
                        } else {
                            when stp_write_text(f, formatted) is {
                                Result.error(problem: msg) => {
                                    stage1_toolchain_util_write_stderr("x go fmt: " + f + ": " + msg + "\n")
                                    os.exit(1)
                                }
                                Result.ok(value: _) => { }
                            }
                            stage1_toolchain_util_write_stdout(f + "\n")
                        }
                    }
                }
            }
        }
        fi += 1
    }
    os.exit(0)
}

function stage1_toolchain_pure_go_vet(args: [string]) {
    let mutable json = false
    let mutable chdir: Option<string> = Option.none
    let mutable pkgs: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-json" or a == "--json" then {
            json = true
        } else if a == "-C" and i + 1 < args.length() then {
            chdir = Option.some(value: args[i + 1])
            i += 1
        } else if strings.starts_with(a, "-C=") then {
            chdir = Option.some(value: stp_substr(a, 3, a.length() - 3))
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            pkgs.push(a)
        }
        i += 1
    }
    stp_go_apply_chdir(chdir)
    let mutable real_pkgs: [string] = ["."]
    if pkgs.length() > 0 then {
        real_pkgs = pkgs
    }
    let files = stp_go_collect_files(real_pkgs, true)
    let mutable diags: [string] = []
    let mutable fi = 0
    while fi < files.length() {
        let f = files[fi]
        when stp_go_read_file(f) is {
            Result.error(problem: msg) => {
                stage1_toolchain_util_write_stderr("x go vet: " + msg + "\n")
                os.exit(1)
            }
            Result.ok(value: src) => {
                let ds = stp_go_vet_source(src)
                let mutable j = 0
                while j < ds.length() {
                    diags.push(f + ":" + ds[j])
                    j += 1
                }
            }
        }
        fi += 1
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(diags.length() == 0)), ("diagnostics", stage1_toolchain_util_json_strings(diags))]))
    } else {
        let mutable j = 0
        while j < diags.length() {
            stage1_toolchain_util_write_stderr(diags[j] + "\n")
            j += 1
        }
    }
    if diags.length() == 0 then {
        os.exit(0)
    }
    os.exit(1)
}

function stage1_toolchain_pure_go_doc(args: [string]) {
    let mutable pkgs: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-all" or a == "--all" or a == "-short" or a == "-src" or a == "-u" then {
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            pkgs.push(a)
        }
        i += 1
    }
    let mutable dir = "."
    let mutable symbol = ""
    let mutable has_symbol = false
    let mutable pi = 0
    while pi < pkgs.length() {
        let p = pkgs[pi]
        if filesystem.is_directory(p) then {
            dir = p
        } else if p == "." then {
            dir = "."
        } else {
            symbol = p
            has_symbol = true
        }
        pi += 1
    }
    let mutable files: [string] = []
    when filesystem.list_directory(dir) is {
        Result.ok(value: entries) => {
            let mutable names: [string] = []
            let mutable j = 0
            while j < entries.length() {
                names.push(entries[j].name)
                j += 1
            }
            sort.sort_strings(names)
            j = 0
            while j < names.length() {
                let name = names[j]
                let full = stage1_toolchain_util_join_path(dir, name)
                if filesystem.is_file(full) and strings.ends_with(name, ".go") and not strings.ends_with(name, "_test.go") then {
                    files.push(full)
                }
                j += 1
            }
        }
        Result.error(problem: _) => { }
    }
    if files.length() == 0 then {
        stage1_toolchain_util_write_stderr("x go doc: no Go files in " + dir + "\n")
        os.exit(1)
    }
    let mutable b = new_string_builder()
    let mutable fi = 0
    while fi < files.length() {
        when stp_go_read_file(files[fi]) is {
            Result.ok(value: src) => { b.append(stp_go_doc_source(src)) }
            Result.error(problem: _) => { }
        }
        fi += 1
    }
    let text = b.to_string()
    if not has_symbol then {
        stage1_toolchain_util_write_stdout(text)
        os.exit(0)
    }
    let lines = strings.lines(text)
    let mutable matched: [string] = []
    let mutable li = 0
    while li < lines.length() {
        if stp_contains(lines[li], symbol) then {
            matched.push(lines[li])
        }
        li += 1
    }
    if matched.length() == 0 then {
        stage1_toolchain_util_write_stderr("x go doc: no symbol `" + symbol + "` in package\n")
        os.exit(1)
    }
    let mutable m = 0
    while m < matched.length() {
        stage1_toolchain_util_write_stdout(matched[m] + "\n")
        m += 1
    }
    os.exit(0)
}

function stage1_toolchain_pure_go_list(args: [string]) {
    let mutable json = false
    let mutable modules = false
    let mutable fmt_opt = ""
    let mutable has_fmt = false
    let mutable pkgs: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-json" or a == "--json" then {
            json = true
        } else if a == "-m" then {
            modules = true
        } else if a == "-deps" then {
        } else if a == "-f" and i + 1 < args.length() then {
            fmt_opt = args[i + 1]
            has_fmt = true
            i += 1
        } else if strings.starts_with(a, "-f=") then {
            fmt_opt = stp_substr(a, 3, a.length() - 3)
            has_fmt = true
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            pkgs.push(a)
        }
        i += 1
    }
    let mutable module_path = ""
    if filesystem.is_file("go.mod") then {
        when stp_read_text("go.mod") is {
            Result.ok(value: text) => { module_path = stp_parse_go_mod(text).stp_gm_module }
            Result.error(problem: _) => { }
        }
    }
    if modules then {
        if module_path == "" then {
            stage1_toolchain_util_write_stderr("x go list: go.mod not found\n")
            os.exit(1)
        }
        if json then {
            let cwd = stp_cwd()
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("Path", stage1_toolchain_util_json_string(module_path)), ("Main", stage1_toolchain_util_json_bool(true)), ("Dir", stage1_toolchain_util_json_string(cwd))]))
        } else {
            stage1_toolchain_util_write_stdout(module_path + "\n")
        }
        os.exit(0)
    }
    let mutable real_pkgs: [string] = ["."]
    if pkgs.length() > 0 then {
        real_pkgs = pkgs
    }
    let mutable pi = 0
    while pi < real_pkgs.length() {
        let pkg = real_pkgs[pi]
        let mutable dir = "."
        if filesystem.is_directory(pkg) then {
            dir = pkg
        }
        let mutable rel = ""
        if pkg != "." and filesystem.is_directory(pkg) then {
            if strings.starts_with(pkg, "./") then {
                rel = stp_substr(pkg, 2, pkg.length() - 2)
            } else {
                rel = pkg
            }
        }
        let mutable import_path = "."
        if rel == "" then {
            if module_path != "" then {
                import_path = module_path
            }
        } else if module_path != "" then {
            import_path = module_path + "/" + rel
        } else {
            import_path = rel
        }
        let mutable go_files: [string] = []
        when filesystem.list_directory(dir) is {
            Result.ok(value: entries) => {
                let mutable names: [string] = []
                let mutable j = 0
                while j < entries.length() {
                    names.push(entries[j].name)
                    j += 1
                }
                sort.sort_strings(names)
                j = 0
                while j < names.length() {
                    let name = names[j]
                    let full = stage1_toolchain_util_join_path(dir, name)
                    if filesystem.is_file(full) and strings.ends_with(name, ".go") and not strings.ends_with(name, "_test.go") then {
                        go_files.push(name)
                    }
                    j += 1
                }
            }
            Result.error(problem: _) => { }
        }
        if has_fmt then {
            let cwd = stp_cwd()
            let mutable dir_text = dir
            if dir == "." then {
                dir_text = cwd
            }
            let mutable s = strings.replace(fmt_opt, "{{{{.ImportPath}}}}", import_path)
            s = strings.replace(s, "{{{{.Dir}}}}", dir_text)
            s = strings.replace(s, "{{{{.Name}}}}", "main")
            stage1_toolchain_util_write_stdout(s + "\n")
        } else if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ImportPath", stage1_toolchain_util_json_string(import_path)), ("Name", stage1_toolchain_util_json_string("main")), ("Dir", stage1_toolchain_util_json_string(dir)), ("GoFiles", stage1_toolchain_util_json_strings(go_files))]))
        } else {
            stage1_toolchain_util_write_stdout(import_path + "\n")
        }
        pi += 1
    }
    os.exit(0)
}

function stage1_toolchain_pure_go_fix(args: [string]) {
    let mutable dry = false
    let mutable diff = false
    let mutable pkgs: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-n" then {
            dry = true
        } else if a == "-diff" then {
            diff = true
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            pkgs.push(a)
        }
        i += 1
    }
    let mutable real_pkgs: [string] = ["."]
    if pkgs.length() > 0 then {
        real_pkgs = pkgs
    }
    let files = stp_go_collect_files(real_pkgs, true)
    let mutable fi = 0
    while fi < files.length() {
        let f = files[fi]
        when stp_go_read_file(f) is {
            Result.error(problem: msg) => {
                stage1_toolchain_util_write_stderr("x go fix: " + msg + "\n")
                os.exit(1)
            }
            Result.ok(value: src) => {
                let fixed = strings.replace(src, "interface{{}}", "any")
                if fixed != src then {
                    if dry then {
                        stage1_toolchain_util_write_stdout("x go fix: would rewrite " + f + "\n")
                    } else if diff then {
                        stage1_toolchain_util_write_stdout("--- " + f + "\n+++ " + f + "\n")
                    } else {
                        when stp_write_text(f, fixed) is {
                            Result.error(problem: msg) => {
                                stage1_toolchain_util_write_stderr("x go fix: " + f + ": " + msg + "\n")
                                os.exit(1)
                            }
                            Result.ok(value: _) => { }
                        }
                        stage1_toolchain_util_write_stdout("x go fix: rewrote " + f + "\n")
                    }
                }
            }
        }
        fi += 1
    }
    os.exit(0)
}

function stage1_toolchain_pure_go_generate(args: [string]) {
    let mutable dry = false
    let mutable pkgs: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-n" then {
            dry = true
        } else if a == "-x" or a == "-v" then {
        } else if a == "-run" or a == "-skip" or a == "-exec" then {
            i += 1
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            pkgs.push(a)
        }
        i += 1
    }
    let mutable real_pkgs: [string] = ["."]
    if pkgs.length() > 0 then {
        real_pkgs = pkgs
    }
    let files = stp_go_collect_files(real_pkgs, true)
    let mutable directives: [string] = []
    let mutable fi = 0
    while fi < files.length() {
        when stp_go_read_file(files[fi]) is {
            Result.ok(value: src) => {
                let lines = strings.lines(src)
                let mutable li = 0
                while li < lines.length() {
                    let t = strings.trim(lines[li])
                    if stp_starts_with(t, "//go:generate ") then {
                        directives.push(files[fi] + ": " + stp_substr(t, 14, t.length() - 14))
                    }
                    li += 1
                }
            }
            Result.error(problem: _) => { }
        }
        fi += 1
    }
    if directives.length() == 0 then {
        os.exit(0)
    }
    if dry then {
        let mutable j = 0
        while j < directives.length() {
            stage1_toolchain_util_write_stdout(directives[j] + "\n")
            j += 1
        }
        os.exit(0)
    }
    stage1_toolchain_util_write_stderr("x go generate: " + string(directives.length()) + " external directive(s) found; the pure-X toolchain does not spawn external commands\n")
    os.exit(1)
}

function stage1_toolchain_pure_go_tool(args: [string]) {
    let mutable dry = false
    let mutable rest: [string] = []
    let mutable i = 0
    while i < args.length() {
        if args[i] == "-n" then {
            dry = true
        } else {
            rest.push(args[i])
        }
        i += 1
    }
    if rest.length() == 0 then {
        stage1_toolchain_util_write_stdout("x go tool: pure-X internal tools: build, doc, fix, fmt, test, vet\n")
        os.exit(0)
    }
    let name = rest[0]
    let mutable targs: [string] = []
    let mutable j = 1
    while j < rest.length() {
        targs.push(rest[j])
        j += 1
    }
    if dry then {
        stage1_toolchain_util_write_stdout("x go tool " + name + " " + strings.join(targs, " ") + "\n")
        os.exit(0)
    }
    if name == "build" then {
        stage1_toolchain_pure_go_build(targs)
    } else if name == "test" then {
        stage1_toolchain_pure_go_test(targs)
    } else if name == "vet" then {
        stage1_toolchain_pure_go_vet(targs)
    } else if name == "doc" then {
        stage1_toolchain_pure_go_doc(targs)
    } else if name == "fmt" then {
        stage1_toolchain_pure_go_fmt(targs)
    } else if name == "fix" then {
        stage1_toolchain_pure_go_fix(targs)
    }
    stp_fail_msg("go", "unknown tool `" + name + "` (pure-X internal tools: build, doc, fix, fmt, test, vet)", 2)
}

function stage1_toolchain_pure_go_mod_download(args: [string]) {
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        if args[i] == "--json" then {
            json = true
        }
        i += 1
    }
    when stp_read_go_mod() is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go mod download: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: _) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("command", stage1_toolchain_util_json_string("mod download")), ("exit_code", stage1_toolchain_util_json_int(0))]))
            }
            os.exit(0)
        }
    }
}

function stage1_toolchain_pure_go_mod_edit(args: [string]) {
    let mutable module_opt = ""
    let mutable has_module = false
    let mutable go_opt = ""
    let mutable has_go = false
    let mutable req_adds: [string] = []
    let mutable req_drops: [string] = []
    let mutable rep_adds: [string] = []
    let mutable rep_drops: [string] = []
    let mutable print_only = false
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-print" then {
            print_only = true
        } else if a == "-json" or a == "--json" then {
            json = true
        } else if a == "-fmt" then {
        } else if a == "-module" and i + 1 < args.length() then {
            module_opt = args[i + 1]
            has_module = true
            i += 1
        } else if strings.starts_with(a, "-module=") then {
            module_opt = stp_substr(a, 8, a.length() - 8)
            has_module = true
        } else if a == "-go" and i + 1 < args.length() then {
            go_opt = args[i + 1]
            has_go = true
            i += 1
        } else if strings.starts_with(a, "-go=") then {
            go_opt = stp_substr(a, 4, a.length() - 4)
            has_go = true
        } else if a == "-require" and i + 1 < args.length() then {
            req_adds.push(args[i + 1])
            i += 1
        } else if strings.starts_with(a, "-require=") then {
            req_adds.push(stp_substr(a, 9, a.length() - 9))
        } else if a == "-droprequire" and i + 1 < args.length() then {
            req_drops.push(args[i + 1])
            i += 1
        } else if strings.starts_with(a, "-droprequire=") then {
            req_drops.push(stp_substr(a, 13, a.length() - 13))
        } else if a == "-replace" and i + 1 < args.length() then {
            rep_adds.push(args[i + 1])
            i += 1
        } else if strings.starts_with(a, "-replace=") then {
            rep_adds.push(stp_substr(a, 9, a.length() - 9))
        } else if a == "-dropreplace" and i + 1 < args.length() then {
            rep_drops.push(args[i + 1])
            i += 1
        } else if strings.starts_with(a, "-dropreplace=") then {
            rep_drops.push(stp_substr(a, 13, a.length() - 13))
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            stp_fail_msg("go", "unexpected argument `" + a + "`", 2)
        }
        i += 1
    }
    when stp_read_go_mod() is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go mod edit: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: gm) => {
            let mutable cur_module = gm.stp_gm_module
            if has_module then {
                cur_module = module_opt
            }
            let mutable cur_go = gm.stp_gm_go
            if has_go then {
                cur_go = go_opt
            }
            let mutable cur_requires: [(string, string)] = []
            let mutable ri = 0
            while ri < gm.stp_gm_requires.length() {
                cur_requires.push(gm.stp_gm_requires[ri])
                ri += 1
            }
            let mutable cur_replaces: [(string, string)] = []
            ri = 0
            while ri < gm.stp_gm_replaces.length() {
                cur_replaces.push(gm.stp_gm_replaces[ri])
                ri += 1
            }
            let mutable ai = 0
            while ai < req_adds.length() {
                let spec = req_adds[ai]
                when strings.index_char(spec, '@') is {
                    Option.some(value: at) => {
                        let p = stp_substr(spec, 0, at)
                        let v = stp_substr(spec, at + 1, spec.length() - at - 1)
                        let mutable kept: [(string, string)] = []
                        let mutable k = 0
                        while k < cur_requires.length() {
                            let pair = cur_requires[k]
                            let (rp, rv) = pair
                            if rp != p then {
                                kept.push(pair)
                            }
                            k += 1
                        }
                        cur_requires = kept
                        cur_requires.push((p, v))
                    }
                    Option.none => { stp_fail_msg("go", "invalid -require value `" + spec + "` (expected module@version)", 2) }
                }
                ai += 1
            }
            ai = 0
            while ai < req_drops.length() {
                let p = req_drops[ai]
                let mutable kept: [(string, string)] = []
                let mutable k = 0
                while k < cur_requires.length() {
                    let pair = cur_requires[k]
                    let (rp, rv) = pair
                    if rp != p then {
                        kept.push(pair)
                    }
                    k += 1
                }
                cur_requires = kept
                ai += 1
            }
            ai = 0
            while ai < rep_adds.length() {
                let spec = rep_adds[ai]
                when strings.index_char(spec, '=') is {
                    Option.some(value: eq) => {
                        let a0 = stp_substr(spec, 0, eq)
                        let c0 = stp_substr(spec, eq + 1, spec.length() - eq - 1)
                        let mutable kept: [(string, string)] = []
                        let mutable k = 0
                        while k < cur_replaces.length() {
                            let pair = cur_replaces[k]
                            let (ra, rc) = pair
                            if ra != a0 then {
                                kept.push(pair)
                            }
                            k += 1
                        }
                        cur_replaces = kept
                        cur_replaces.push((a0, c0))
                    }
                    Option.none => { stp_fail_msg("go", "invalid -replace value `" + spec + "` (expected old=new)", 2) }
                }
                ai += 1
            }
            ai = 0
            while ai < rep_drops.length() {
                let p = rep_drops[ai]
                let mutable kept: [(string, string)] = []
                let mutable k = 0
                while k < cur_replaces.length() {
                    let pair = cur_replaces[k]
                    let (ra, rc) = pair
                    if ra != p then {
                        kept.push(pair)
                    }
                    k += 1
                }
                cur_replaces = kept
                ai += 1
            }
            let updated = StpGoMod(stp_gm_module: cur_module, stp_gm_go: cur_go, stp_gm_requires: cur_requires, stp_gm_replaces: cur_replaces)
            let text = stp_go_render_mod(updated)
            if print_only then {
                stage1_toolchain_util_write_stdout(text)
            } else {
                when stp_write_text("go.mod", text) is {
                    Result.error(problem: msg) => { stp_fail_msg("go", msg, 2) }
                    Result.ok(value: _) => { }
                }
            }
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("module", stage1_toolchain_util_json_string(cur_module))]))
            }
            os.exit(0)
        }
    }
}

function stage1_toolchain_pure_go_mod_vendor(args: [string]) {
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "--json" or a == "-json" then {
            json = true
        } else if a == "-v" or a == "-e" then {
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            stp_fail_msg("go", "unexpected argument `" + a + "`", 2)
        }
        i += 1
    }
    when stp_read_go_mod() is {
        Result.error(problem: msg) => {
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
            } else {
                stage1_toolchain_util_write_stderr("x go mod vendor: " + msg + "\n")
            }
            os.exit(1)
        }
        Result.ok(value: gm) => {
            when stp_create_directories("vendor") is {
                Result.ok(value: _) => { }
                Result.error(problem: msg) => { stp_fail_msg("go", msg, 2) }
            }
            let mutable b = new_string_builder()
            let mutable j = 0
            while j < gm.stp_gm_requires.length() {
                let pair = gm.stp_gm_requires[j]
                let (m, v) = pair
                b.append("# " + m + " " + v + "\n## explicit\n")
                j += 1
            }
            when stp_write_text(stage1_toolchain_util_join_path("vendor", "modules.txt"), b.to_string()) is {
                Result.error(problem: msg) => { stp_fail_msg("go", msg, 2) }
                Result.ok(value: _) => { }
            }
            if json then {
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("vendor", stage1_toolchain_util_json_string("vendor/modules.txt"))]))
            } else {
                stage1_toolchain_util_write_stdout("go: writing vendor/modules.txt\n")
            }
            os.exit(0)
        }
    }
}

function stage1_toolchain_pure_go_mod_why(args: [string]) {
    let mutable pkgs: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-m" or a == "-vendor" then {
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            pkgs.push(a)
        }
        i += 1
    }
    when stp_read_go_mod() is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x go mod why: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: gm) => {
            let mutable targets: [string] = [gm.stp_gm_module]
            if pkgs.length() > 0 then {
                targets = pkgs
            }
            let mutable ti = 0
            while ti < targets.length() {
                stage1_toolchain_util_write_stdout("# " + targets[ti] + "\n")
                stage1_toolchain_util_write_stdout("(main module does not need package " + targets[ti] + ")\n")
                ti += 1
            }
            os.exit(0)
        }
    }
}

function stage1_toolchain_pure_go_work_edit(args: [string]) {
    let mutable use_adds: [string] = []
    let mutable use_drops: [string] = []
    let mutable print_only = false
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-print" then {
            print_only = true
        } else if a == "-json" or a == "--json" then {
            json = true
        } else if a == "-fmt" then {
        } else if a == "-use" and i + 1 < args.length() then {
            use_adds.push(args[i + 1])
            i += 1
        } else if strings.starts_with(a, "-use=") then {
            use_adds.push(stp_substr(a, 5, a.length() - 5))
        } else if a == "-dropuse" and i + 1 < args.length() then {
            use_drops.push(args[i + 1])
            i += 1
        } else if strings.starts_with(a, "-dropuse=") then {
            use_drops.push(stp_substr(a, 9, a.length() - 9))
        } else if a == "-go" and i + 1 < args.length() then {
            i += 1
        } else if strings.starts_with(a, "-go=") then {
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            stp_fail_msg("go", "unexpected argument `" + a + "`", 2)
        }
        i += 1
    }
    let mutable uses: [string] = []
    if filesystem.is_file("go.work") then {
        when stp_read_text("go.work") is {
            Result.ok(value: text) => {
                let existing = stp_parse_go_work(text)
                let mutable j = 0
                while j < existing.length() {
                    uses.push(existing[j])
                    j += 1
                }
            }
            Result.error(problem: _) => { }
        }
    }
    let mutable ai = 0
    while ai < use_adds.length() {
        if not stp_in_list(uses, use_adds[ai]) then {
            uses.push(use_adds[ai])
        }
        ai += 1
    }
    ai = 0
    while ai < use_drops.length() {
        let mutable kept: [string] = []
        let mutable k = 0
        while k < uses.length() {
            if uses[k] != use_drops[ai] then {
                kept.push(uses[k])
            }
            k += 1
        }
        uses = kept
        ai += 1
    }
    let text = stp_render_go_work(uses)
    if print_only then {
        stage1_toolchain_util_write_stdout(text)
    } else {
        when stp_write_text("go.work", text) is {
            Result.error(problem: msg) => { stp_fail_msg("go", msg, 2) }
            Result.ok(value: _) => { }
        }
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("use", stage1_toolchain_util_json_strings(uses))]))
    }
    os.exit(0)
}

function stage1_toolchain_pure_go_work_sync(args: [string]) {
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "--json" or a == "-json" then {
            json = true
        } else if a == "-v" then {
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            stp_fail_msg("go", "unexpected argument `" + a + "`", 2)
        }
        i += 1
    }
    if not filesystem.is_file("go.work") then {
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string("go.work not found"))]))
        } else {
            stage1_toolchain_util_write_stderr("x go work sync: go.work not found\n")
        }
        os.exit(1)
    }
    let mutable uses: [string] = []
    when stp_read_text("go.work") is {
        Result.ok(value: text) => {
            let existing = stp_parse_go_work(text)
            let mutable j = 0
            while j < existing.length() {
                uses.push(existing[j])
                j += 1
            }
        }
        Result.error(problem: _) => { }
    }
    let mutable missing: [string] = []
    let mutable j = 0
    while j < uses.length() {
        if not filesystem.is_file(stage1_toolchain_util_join_path(uses[j], "go.mod")) then {
            missing.push(uses[j])
        }
        j += 1
    }
    if missing.length() > 0 then {
        let msg = "workspace directory missing go.mod: " + strings.join(missing, ", ")
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
        } else {
            stage1_toolchain_util_write_stderr("x go work sync: " + msg + "\n")
        }
        os.exit(1)
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("use", stage1_toolchain_util_json_strings(uses))]))
    }
    os.exit(0)
}

function stage1_toolchain_pure_go_work_vendor(args: [string]) {
    let mutable json = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "--json" or a == "-json" then {
            json = true
        } else if a == "-v" or a == "-e" then {
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("go", "unknown option `" + a + "`", 2)
        } else {
            stp_fail_msg("go", "unexpected argument `" + a + "`", 2)
        }
        i += 1
    }
    if not filesystem.is_file("go.work") then {
        if json then {
            stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string("go.work not found"))]))
        } else {
            stage1_toolchain_util_write_stderr("x go work vendor: go.work not found\n")
        }
        os.exit(1)
    }
    let mutable uses: [string] = []
    when stp_read_text("go.work") is {
        Result.ok(value: text) => {
            let existing = stp_parse_go_work(text)
            let mutable j = 0
            while j < existing.length() {
                uses.push(existing[j])
                j += 1
            }
        }
        Result.error(problem: _) => { }
    }
    when stp_create_directories("vendor") is {
        Result.ok(value: _) => { }
        Result.error(problem: msg) => { stp_fail_msg("go", msg, 2) }
    }
    let mutable b = new_string_builder()
    let mutable j = 0
    while j < uses.length() {
        let mpath = stage1_toolchain_util_join_path(uses[j], "go.mod")
        if filesystem.is_file(mpath) then {
            when stp_read_text(mpath) is {
                Result.ok(value: text) => {
                    let gm = stp_parse_go_mod(text)
                    b.append("# " + gm.stp_gm_module + "\n## explicit; go " + gm.stp_gm_go + "\n")
                }
                Result.error(problem: _) => { }
            }
        }
        j += 1
    }
    when stp_write_text(stage1_toolchain_util_join_path("vendor", "modules.txt"), b.to_string()) is {
        Result.error(problem: msg) => { stp_fail_msg("go", msg, 2) }
        Result.ok(value: _) => { }
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(true)), ("vendor", stage1_toolchain_util_json_string("vendor/modules.txt"))]))
    } else {
        stage1_toolchain_util_write_stdout("go: writing vendor/modules.txt\n")
    }
    os.exit(0)
}

function stage1_toolchain_pure_go_command(sub: string, args: [string]) {
    if sub == "build" then {
        stage1_toolchain_pure_go_build(args)
    } else if sub == "run" then {
        stage1_toolchain_pure_go_run(args)
    } else if sub == "test" then {
        stage1_toolchain_pure_go_test(args)
    } else if sub == "fmt" then {
        stage1_toolchain_pure_go_fmt(args)
    } else if sub == "vet" then {
        stage1_toolchain_pure_go_vet(args)
    } else if sub == "doc" then {
        stage1_toolchain_pure_go_doc(args)
    } else if sub == "env" then {
        stage1_toolchain_pure_go_env(args)
    } else if sub == "version" then {
        stage1_toolchain_pure_go_version(args)
    } else if sub == "list" then {
        stage1_toolchain_pure_go_list(args)
    } else if sub == "tool" then {
        stage1_toolchain_pure_go_tool(args)
    } else if sub == "fix" then {
        stage1_toolchain_pure_go_fix(args)
    } else if sub == "generate" then {
        stage1_toolchain_pure_go_generate(args)
    }
    stp_fail_msg("go", "unknown command `" + sub + "`", 2)
}

// ---------------------------------------------------------------- Zig driver

function stp_find_sub(text: string, sub: string, start: integer) -> integer {
    when strings.find_from(text, sub, start) is {
        Option.some(value: idx) => { return idx }
        Option.none => { return -1 }
    }
    return -1
}

function stp_zig_extract_quoted(text: string, needle: string) -> string {
    let idx = stp_find_sub(text, needle, 0)
    if idx < 0 then {
        return ""
    }
    let after = idx + needle.length()
    let mutable start = after
    if not (needle.length() > 0 and needle[needle.length() - 1] == '"') then {
        let q = stp_find_sub(text, "\"", after)
        if q >= 0 then {
            start = q + 1
        }
    }
    let e = stp_find_sub(text, "\"", start)
    if e < 0 then {
        return ""
    }
    return stp_substr(text, start, e - start)
}

function stp_zig_build_info() -> (string, string) {
    let mutable text = ""
    when stp_read_text("build.zig") is {
        Result.ok(value: t) => { text = t }
        Result.error(problem: _) => { text = "" }
    }
    let mutable name = stp_zig_extract_quoted(text, ".name = \"")
    if name == "" then {
        when os.current_directory() is {
            Result.ok(value: d) => { name = stage1_toolchain_util_basename(d) }
            Result.error(problem: _) => { name = "main" }
        }
    }
    let mutable root = stp_zig_extract_quoted(text, ".root_source_file = b.path(\"")
    if root == "" then {
        root = stp_zig_extract_quoted(text, "root_source_file")
    }
    if root == "" then {
        root = "src/main.zig"
    }
    return (name, root)
}

function stp_zig_read_file(path: string) -> Result<string, string> {
    when stp_read_text(path) is {
        Result.ok(value: s) => { return Result.ok(value: s) }
        Result.error(problem: msg) => { return Result.error(problem: path + ": " + msg) }
    }
    return Result.error(problem: path)
}

function stp_zig_parse_files(files: [string]) -> Result<[StpParsed], string> {
    let mutable out: [StpParsed] = []
    let mutable i = 0
    while i < files.length() {
        when stp_zig_read_file(files[i]) is {
            Result.error(problem: msg) => { return Result.error(problem: msg) }
            Result.ok(value: src) => {
                try {
                    out.push(stp_parse_dialect("zig", src))
                } catch err: StpErr {
                    return Result.error(problem: files[i] + ": " + stp_catch_text(err))
                }
            }
        }
        i += 1
    }
    return Result.ok(value: out)
}

function stp_zig_emit_program(files: [string]) -> Result<StpEmit, string> {
    when stp_zig_parse_files(files) is {
        Result.error(problem: msg) => { return Result.error(problem: msg) }
        Result.ok(value: ps) => {
            let merged = stp_merge_parsed(ps)
            try {
                let triple = stp_build_source("zig", merged)
                let (full, body, used) = triple
                return Result.ok(value: StpEmit(stp_em_parsed: merged, stp_em_full: full, stp_em_body: body, stp_em_used: used))
            } catch err: StpErr {
                return Result.error(problem: stp_catch_text(err))
            }
        }
    }
    return Result.error(problem: "unreachable")
}

function stp_zig_test_harness_source(files: [string]) -> Result<string, string> {
    when stp_zig_parse_files(files) is {
        Result.error(problem: msg) => { return Result.error(problem: msg) }
        Result.ok(value: ps) => {
            let merged = stp_merge_parsed(ps)
            try {
                let pair = stp_emit_harness("zig", merged.stp_p_fns, merged.stp_p_tests, "zig", "__x_tc_zigtest", "", false)
                let (body, used) = pair
                return Result.ok(value: stp_prelude_for(used) + body)
            } catch err: StpErr {
                return Result.error(problem: stp_catch_text(err))
            }
        }
    }
    return Result.error(problem: "unreachable")
}

record StpZigArgs {
    stp_za_inputs: [string],
    stp_za_out: Option<string>,
    stp_za_name: Option<string>,
    stp_za_target: string,
    stp_za_asm: Option<string>,
}

function stp_zig_parse_compile_args(args: [string]) -> StpZigArgs {
    let mutable inputs: [string] = []
    let mutable out: Option<string> = Option.none
    let mutable name: Option<string> = Option.none
    let mutable target = ""
    let mutable asm_opt: Option<string> = Option.none
    let value_flags = ["-isystem", "-L", "-I", "-mcpu", "-x", "--color", "-femit-llvm-ir", "-femit-llvm-bc", "-femit-h", "-femit-implib", "-fsoname", "-rpath", "-dynamic-linker", "--name"]
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            os.exit(0)
        } else if a == "-femit-bin" and i + 1 < args.length() then {
            out = Option.some(value: args[i + 1])
            i += 1
        } else if strings.starts_with(a, "-femit-bin=") then {
            out = Option.some(value: stp_substr(a, 11, a.length() - 11))
        } else if a == "--name" and i + 1 < args.length() then {
            name = Option.some(value: args[i + 1])
            i += 1
        } else if strings.starts_with(a, "--name=") then {
            name = Option.some(value: stp_substr(a, 7, a.length() - 7))
        } else if a == "-femit-asm" and i + 1 < args.length() then {
            asm_opt = Option.some(value: args[i + 1])
            i += 1
        } else if strings.starts_with(a, "-femit-asm=") then {
            asm_opt = Option.some(value: stp_substr(a, 11, a.length() - 11))
        } else if (a == "-target" or a == "--target") and i + 1 < args.length() then {
            target = args[i + 1]
            i += 1
        } else if strings.starts_with(a, "-target=") then {
            target = stp_substr(a, 8, a.length() - 8)
        } else if strings.starts_with(a, "-O") then {
        } else if strings.starts_with(a, "-l") and a.length() > 2 then {
        } else if a == "-lc" or a == "--verbose-cc" or a == "--verbose-link" or a == "-fstrip" or a == "-fPIC" or a == "-fPIE" or a == "-fdata-sections" or a == "-ffunction-sections" or a == "-fno-omit-frame-pointer" or a == "-fstack-protector" or a == "-fno-builtin" or a == "-fno-stack-check" or a == "-fno-valgrind" or a == "--test-no-exec" or a == "-fno-emit-bin" then {
        } else if stp_in_list(value_flags, a) then {
            i += 1
        } else if strings.starts_with(a, "-") then {
            let mutable known = false
            let mutable k = 0
            while k < value_flags.length() {
                if strings.starts_with(a, value_flags[k] + "=") then {
                    known = true
                }
                k += 1
            }
            if not known then {
                stp_fail_msg("zig", "unknown option `" + a + "`", 2)
            }
        } else {
            inputs.push(a)
        }
        i += 1
    }
    return StpZigArgs(stp_za_inputs: inputs, stp_za_out: out, stp_za_name: name, stp_za_target: target, stp_za_asm: asm_opt)
}

function stp_zig_default_out(args: StpZigArgs, ext: string) -> string {
    when args.stp_za_out is {
        Option.some(value: p) => { return p }
        Option.none => {
            let mutable base = "main"
            when args.stp_za_name is {
                Option.some(value: n) => { base = n }
                Option.none => {
                    if args.stp_za_inputs.length() > 0 then {
                        base = stp_remove_ext(stage1_toolchain_util_basename(args.stp_za_inputs[0]))
                    }
                }
            }
            return base + ext
        }
    }
    return "main"
}

function stp_zig_emit_asm_from_full(full: string, out_path: string) -> Result<unit, string> {
    let t = stp_make_temp_exe("x_zig_asm")
    let obj_ext = stp_obj_ext()
    let obj_path = stp_remove_ext(t.stp_te_path) + obj_ext
    when stp_compile_x_to_object(full, full, false, obj_path) is {
        Result.error(problem: msg) => {
            stp_temp_cleanup(t)
            return Result.error(problem: msg)
        }
        Result.ok(value: _) => { }
    }
    let mutable text_bytes: Bytes = bytes.new()
    when stp_read_bytes(obj_path) is {
        Result.ok(value: data) => {
            when stage1_toolchain_obj_parse_coff(data) is {
                Option.some(value: co) => {
                    let mutable j = 0
                    while j < co.co_sections.length() {
                        let s = co.co_sections[j]
                        if s.cs_name == ".text" and s.cs_rawptr + s.cs_rawsize <= bytes.length(data) then {
                            text_bytes = bytes.slice(data, s.cs_rawptr, s.cs_rawptr + s.cs_rawsize)
                        }
                        j += 1
                    }
                }
                Option.none => { }
            }
        }
        Result.error(problem: _) => { }
    }
    stp_temp_cleanup(t)
    let mutable b = new_string_builder()
    b.append("\t.text\n")
    let insns = stage1_toolchain_obj_disassemble_x64(0, text_bytes)
    let mutable i = 0
    while i < insns.length() {
        let ins = insns[i]
        b.append("\t" + ins.di_text + " # " + ins.di_hex + "\n")
        i += 1
    }
    return stp_write_text(out_path, b.to_string())
}

function stp_zig_compile_exe_cmd(args: StpZigArgs) {
    if args.stp_za_inputs.length() == 0 then {
        stp_fail_msg("zig", "missing input file", 2)
    }
    when stp_zig_emit_program(args.stp_za_inputs) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: em) => {
            if not stp_has_main(em.stp_em_parsed) then {
                stage1_toolchain_util_write_stderr("x zig: no main function in source file\n")
                os.exit(1)
            }
            let exe_ext = stp_exe_ext()
            let out = stp_zig_default_out(args, exe_ext)
            when stp_compile_x_to_exe(em.stp_em_full, out) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { }
            }
            when args.stp_za_asm is {
                Option.some(value: p) => {
                    when stp_zig_emit_asm_from_full(em.stp_em_full, p) is {
                        Result.error(problem: msg) => {
                            stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
                            os.exit(1)
                        }
                        Result.ok(value: _) => { }
                    }
                }
                Option.none => { }
            }
            os.exit(0)
        }
    }
}

function stp_zig_compile_object_cmd(args: StpZigArgs, elf: boolean, default_ext: string) {
    if args.stp_za_inputs.length() == 0 then {
        stp_fail_msg("zig", "missing input file", 2)
    }
    when stp_zig_emit_program(args.stp_za_inputs) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: em) => {
            let out = stp_zig_default_out(args, default_ext)
            when stp_compile_x_to_object(em.stp_em_full, em.stp_em_body, elf, out) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { os.exit(0) }
            }
        }
    }
}

function stp_zig_compile_lib_cmd(args: StpZigArgs) {
    if args.stp_za_inputs.length() == 0 then {
        stp_fail_msg("zig", "missing input file", 2)
    }
    when stp_zig_emit_program(args.stp_za_inputs) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: em) => {
            let mutable obj_name = "main"
            when args.stp_za_name is {
                Option.some(value: n) => { obj_name = n }
                Option.none => { obj_name = stp_remove_ext(stage1_toolchain_util_basename(args.stp_za_inputs[0])) }
            }
            let mutable out = "lib" + obj_name + ".a"
            if os.is_windows() then {
                out = obj_name + ".lib"
            }
            when args.stp_za_out is {
                Option.some(value: p) => { out = p }
                Option.none => { }
            }
            let t = stp_make_temp_exe("x_zig_lib")
            let obj_ext = stp_obj_ext()
            let tmp = stp_remove_ext(t.stp_te_path) + obj_ext
            when stp_compile_x_to_object(em.stp_em_full, em.stp_em_body, false, tmp) is {
                Result.error(problem: msg) => {
                    stp_temp_cleanup(t)
                    stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { }
            }
            let mutable obj_data = bytes.new()
            when stp_read_bytes(tmp) is {
                Result.ok(value: d) => { obj_data = d }
                Result.error(problem: msg) => {
                    stp_temp_cleanup(t)
                    stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
                    os.exit(1)
                }
            }
            stp_temp_cleanup(t)
            let mutable members: [Stage1ToolchainObjArMember] = []
            members.push(Stage1ToolchainObjArMember(am_name: obj_name + obj_ext, am_data: obj_data, am_mtime: 0, am_mode: 420, am_uid: 0, am_gid: 0))
            let archive = stage1_toolchain_obj_build_archive(members, true, true)
            when stage1_toolchain_util_write_bytes(out, archive) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { os.exit(0) }
            }
        }
    }
}

function stp_zig_run_tests(args: StpZigArgs) {
    if args.stp_za_inputs.length() == 0 then {
        stp_fail_msg("zig", "missing input file", 2)
    }
    when stp_zig_test_harness_source(args.stp_za_inputs) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: full) => {
            let t = stp_make_temp_exe("x_zig_test")
            when stp_compile_x_to_exe(full, t.stp_te_path) is {
                Result.error(problem: msg) => {
                    stp_temp_cleanup(t)
                    stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { }
            }
            let code = stp_run_program(t.stp_te_path, [])
            stp_temp_cleanup(t)
            os.exit(code)
        }
    }
}

function stp_zig_test_obj_cmd(args: StpZigArgs) {
    if args.stp_za_inputs.length() == 0 then {
        stp_fail_msg("zig", "missing input file", 2)
    }
    when stp_zig_test_harness_source(args.stp_za_inputs) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: full) => {
            let ext = stp_obj_ext()
            let out = stp_zig_default_out(args, ext)
            when stp_compile_x_to_object(full, full, false, out) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x zig: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { os.exit(0) }
            }
        }
    }
}

function stage1_toolchain_pure_zig_build(args: [string]) {
    if not filesystem.is_file("build.zig") then {
        stage1_toolchain_util_write_stderr("x zig build: no build.zig found in the current directory (run `x zig init` first)\n")
        os.exit(1)
    }
    let mutable step = ""
    let mutable prefix = "zig-out"
    let mutable passthru: [string] = []
    let value_flags = ["--cache-dir", "--global-cache-dir", "--color", "--maxrss", "--seed"]
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "--" then {
            let mutable j = i + 1
            while j < args.length() {
                passthru.push(args[j])
                j += 1
            }
            i = args.length()
        } else if (a == "--prefix" or a == "-p") and i + 1 < args.length() then {
            prefix = args[i + 1]
            i += 1
        } else if strings.starts_with(a, "--prefix=") then {
            prefix = stp_substr(a, 9, a.length() - 9)
        } else if strings.starts_with(a, "-D") then {
        } else if a == "--summary" or a == "--verbose" or a == "--verbose-link" or a == "--verbose-cc" or a == "--verbose-air" or a == "--verbose-generic-instances" or a == "--prominent-compile-errors" or a == "--fetch" then {
        } else if stp_in_list(value_flags, a) then {
            i += 1
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("zig", "unknown option `" + a + "`", 2)
        } else if step == "" then {
            step = a
        }
        i += 1
    }
    let info = stp_zig_build_info()
    let (name, root) = info
    if step == "test" then {
        let args_t = StpZigArgs(stp_za_inputs: [root], stp_za_out: Option.none, stp_za_name: Option.none, stp_za_target: "", stp_za_asm: Option.none)
        stp_zig_run_tests(args_t)
    }
    if step != "" and step != "install" and step != "run" then {
        stage1_toolchain_util_write_stderr("x zig build: no step named `" + step + "`\n")
        os.exit(1)
    }
    when stp_zig_emit_program([root]) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x zig build: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: em) => {
            if not stp_has_main(em.stp_em_parsed) then {
                stage1_toolchain_util_write_stderr("x zig build: no main function in " + root + "\n")
                os.exit(1)
            }
            let bin_dir = stage1_toolchain_util_join_path(prefix, "bin")
            let exe_ext = stp_exe_ext()
            let out = stage1_toolchain_util_join_path(bin_dir, name + exe_ext)
            when stp_create_directories(bin_dir) is {
                Result.ok(value: _) => { }
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x zig build: " + msg + "\n")
                    os.exit(1)
                }
            }
            when stp_compile_x_to_exe(em.stp_em_full, out) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x zig build: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { }
            }
            if step == "run" then {
                let code = stp_run_program(out, passthru)
                os.exit(code)
            }
            os.exit(0)
        }
    }
}

function stage1_toolchain_pure_zig_fmt(args: [string]) {
    let mutable check = false
    let mutable stdin_mode = false
    let mutable ast_check = false
    let mutable files: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "--check" then {
            check = true
        } else if a == "--stdin" then {
            stdin_mode = true
        } else if a == "--ast-check" then {
            ast_check = true
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("zig", "unknown option `" + a + "`", 2)
        } else {
            files.push(a)
        }
        i += 1
    }
    if stdin_mode then {
        let mutable text = ""
        when io.read_all_text(io.stdin()) is {
            Result.ok(value: t) => { text = t }
            Result.error(problem: _) => { text = "" }
        }
        if ast_check then {
            try {
                let _p = stp_parse_dialect("zig", text)
            } catch err: StpErr {
                stage1_toolchain_util_write_stderr("x zig fmt: " + stp_catch_text(err) + "\n")
                os.exit(1)
            }
            os.exit(0)
        }
        stage1_toolchain_util_write_stdout(stp_format_zig(text))
        os.exit(0)
    }
    let mutable out_files: [string] = []
    let mutable inputs: [string] = ["."]
    if files.length() > 0 then {
        inputs = files
    }
    let mutable ii = 0
    while ii < inputs.length() {
        let f = inputs[ii]
        if filesystem.is_directory(f) then {
            let mutable acc: [string] = []
            stp_go_walk_zig(f, acc)
            let mutable k = 0
            while k < acc.length() {
                out_files.push(acc[k])
                k += 1
            }
        } else {
            out_files.push(f)
        }
        ii += 1
    }
    sort.sort_strings(out_files)
    let mutable changed = false
    let mutable fi = 0
    while fi < out_files.length() {
        let f = out_files[fi]
        when stp_zig_read_file(f) is {
            Result.error(problem: msg) => {
                stage1_toolchain_util_write_stderr("x zig fmt: " + msg + "\n")
                os.exit(1)
            }
            Result.ok(value: src) => {
                if ast_check then {
                    try {
                        let _p = stp_parse_dialect("zig", src)
                    } catch err: StpErr {
                        stage1_toolchain_util_write_stderr("x zig fmt: " + f + ": " + stp_catch_text(err) + "\n")
                        os.exit(1)
                    }
                } else {
                    let formatted = stp_format_zig(src)
                    if formatted != src then {
                        changed = true
                        if check then {
                            stage1_toolchain_util_write_stdout(f + "\n")
                        } else {
                            when stp_write_text(f, formatted) is {
                                Result.error(problem: msg) => {
                                    stage1_toolchain_util_write_stderr("x zig fmt: " + f + ": " + msg + "\n")
                                    os.exit(1)
                                }
                                Result.ok(value: _) => { }
                            }
                            stage1_toolchain_util_write_stdout(f + "\n")
                        }
                    }
                }
            }
        }
        fi += 1
    }
    if check and changed then {
        os.exit(1)
    }
    os.exit(0)
}

function stp_go_walk_zig(dir: string, mutable acc: [string]) {
    when filesystem.list_directory(dir) is {
        Result.ok(value: entries) => {
            let mutable names: [string] = []
            let mutable i = 0
            while i < entries.length() {
                names.push(entries[i].name)
                i += 1
            }
            sort.sort_strings(names)
            let mutable j = 0
            while j < names.length() {
                let name = names[j]
                let full = stage1_toolchain_util_join_path(dir, name)
                if filesystem.is_directory(full) then {
                    let skip = name == ".zig-cache" or name == "zig-cache" or name == "zig-out" or (name.length() > 0 and name[0] == '.')
                    if not skip then {
                        stp_go_walk_zig(full, acc)
                    }
                } else if strings.ends_with(name, ".zig") then {
                    acc.push(full)
                }
                j += 1
            }
        }
        Result.error(problem: _) => { }
    }
}

function stage1_toolchain_pure_zig_ast_check(args: [string]) {
    let mutable files: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if strings.starts_with(a, "-") then {
            stp_fail_msg("zig", "unknown option `" + a + "`", 2)
        } else {
            files.push(a)
        }
        i += 1
    }
    if files.length() == 0 then {
        stp_fail_msg("zig", "missing input file", 2)
    }
    let mutable fi = 0
    while fi < files.length() {
        when stp_zig_read_file(files[fi]) is {
            Result.error(problem: msg) => {
                stage1_toolchain_util_write_stderr("x zig ast-check: " + msg + "\n")
                os.exit(1)
            }
            Result.ok(value: src) => {
                try {
                    let _p = stp_parse_dialect("zig", src)
                } catch err: StpErr {
                    stage1_toolchain_util_write_stderr("x zig ast-check: " + files[fi] + ": " + stp_catch_text(err) + "\n")
                    os.exit(1)
                }
            }
        }
        fi += 1
    }
    os.exit(0)
}

function stage1_toolchain_pure_zig_translate_c(args: [string]) {
    let mutable out: Option<string> = Option.none
    let mutable files: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-o" and i + 1 < args.length() then {
            out = Option.some(value: args[i + 1])
            i += 1
        } else if strings.starts_with(a, "-o=") then {
            out = Option.some(value: stp_substr(a, 3, a.length() - 3))
        } else if strings.starts_with(a, "-femit-bin=") then {
            out = Option.some(value: stp_substr(a, 11, a.length() - 11))
        } else if strings.starts_with(a, "-") then {
        } else {
            files.push(a)
        }
        i += 1
    }
    if files.length() == 0 then {
        stp_fail_msg("zig", "missing input file", 2)
    }
    let mutable ps: [StpParsed] = []
    let mutable fi = 0
    while fi < files.length() {
        when stp_read_text(files[fi]) is {
            Result.error(problem: msg) => {
                stage1_toolchain_util_write_stderr("x zig translate-c: " + files[fi] + ": " + msg + "\n")
                os.exit(1)
            }
            Result.ok(value: src) => {
                try {
                    ps.push(stp_parse_dialect("c", src))
                } catch err: StpErr {
                    stage1_toolchain_util_write_stderr("x zig translate-c: " + files[fi] + ": " + stp_catch_text(err) + "\n")
                    os.exit(1)
                }
            }
        }
        fi += 1
    }
    let merged = stp_merge_parsed(ps)
    let zig_text = stp_translate_c_to_zig(merged)
    when out is {
        Option.some(value: p) => {
            when stp_write_text(p, zig_text) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x zig translate-c: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { }
            }
        }
        Option.none => { stage1_toolchain_util_write_stdout(zig_text) }
    }
    os.exit(0)
}

function stage1_toolchain_pure_zig_run(args: [string]) {
    let mutable files: [string] = []
    let mutable prog_args: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "--" then {
            let mutable j = i + 1
            while j < args.length() {
                prog_args.push(args[j])
                j += 1
            }
            i = args.length()
        } else if strings.starts_with(a, "-") then {
            if (a == "-target" or a == "-femit-bin" or a == "-isystem" or a == "-L" or a == "-I" or a == "-mcpu" or a == "-x") and i + 1 < args.length() then {
                i += 1
            }
        } else if files.length() == 0 then {
            files.push(a)
        } else {
            prog_args.push(a)
        }
        i += 1
    }
    if files.length() == 0 then {
        stp_fail_msg("zig", "missing input file", 2)
    }
    when stp_zig_emit_program(files) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x zig run: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: em) => {
            if not stp_has_main(em.stp_em_parsed) then {
                stage1_toolchain_util_write_stderr("x zig run: no main function in source file\n")
                os.exit(1)
            }
            let t = stp_make_temp_exe("x_zig_run")
            when stp_compile_x_to_exe(em.stp_em_full, t.stp_te_path) is {
                Result.error(problem: msg) => {
                    stp_temp_cleanup(t)
                    stage1_toolchain_util_write_stderr("x zig run: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { }
            }
            let code = stp_run_program(t.stp_te_path, prog_args)
            stp_temp_cleanup(t)
            os.exit(code)
        }
    }
}

function stage1_toolchain_pure_zig_objcopy(args: [string]) {
    let mutable out: Option<string> = Option.none
    let mutable strip_debug = false
    let mutable strip_all = false
    let mutable files: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "--strip-debug" or a == "-S" or a == "-g" then {
            strip_debug = true
        } else if a == "--strip-all" then {
            strip_all = true
        } else if a == "-o" and i + 1 < args.length() then {
            out = Option.some(value: args[i + 1])
            i += 1
        } else if (a == "-O" or a == "--output-target" or a == "--input-target") and i + 1 < args.length() then {
            i += 1
        } else if strings.starts_with(a, "-") then {
        } else {
            files.push(a)
        }
        i += 1
    }
    if files.length() == 0 then {
        stp_fail_msg("zig", "missing input file", 2)
    }
    let input = files[0]
    let mutable output = input
    if files.length() >= 2 then {
        output = files[1]
    }
    when out is {
        Option.some(value: o) => { output = o }
        Option.none => { }
    }
    when stp_read_bytes(input) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x zig objcopy: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: data) => {
            let mutable result_data = data
            if strip_all or strip_debug then {
                when stage1_toolchain_obj_strip_object(data, strip_all, []) is {
                    Result.ok(value: d) => { result_data = d }
                    Result.error(problem: msg) => {
                        stage1_toolchain_util_write_stderr("x zig objcopy: " + msg + "\n")
                        os.exit(1)
                    }
                }
            }
            when stage1_toolchain_util_write_bytes(output, result_data) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x zig objcopy: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { os.exit(0) }
            }
        }
    }
}

function stage1_toolchain_pure_zig_ranlib(args: [string]) {
    let mutable files: [string] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if strings.starts_with(a, "-") then {
            stp_fail_msg("zig", "unknown option `" + a + "`", 2)
        } else {
            files.push(a)
        }
        i += 1
    }
    if files.length() == 0 then {
        stp_fail_msg("zig", "missing archive file", 2)
    }
    let mutable fi = 0
    while fi < files.length() {
        let archive = files[fi]
        when stp_read_bytes(archive) is {
            Result.error(problem: msg) => {
                stage1_toolchain_util_write_stderr("x zig ranlib: " + msg + "\n")
                os.exit(1)
            }
            Result.ok(value: data) => {
                when stage1_toolchain_obj_parse_archive(data) is {
                    Option.some(value: members) => {
                        let rebuilt = stage1_toolchain_obj_build_archive(members, true, true)
                        when stage1_toolchain_util_write_bytes(archive, rebuilt) is {
                            Result.error(problem: msg) => {
                                stage1_toolchain_util_write_stderr("x zig ranlib: " + msg + "\n")
                                os.exit(1)
                            }
                            Result.ok(value: _) => { }
                        }
                    }
                    Option.none => {
                        stage1_toolchain_util_write_stderr("x zig ranlib: " + archive + ": not an ar archive\n")
                        os.exit(1)
                    }
                }
            }
        }
        fi += 1
    }
    os.exit(0)
}

function stage1_toolchain_pure_zig_build_exe(args: [string]) {
    let za = stp_zig_parse_compile_args(args)
    stp_zig_compile_exe_cmd(za)
}

function stage1_toolchain_pure_zig_build_obj(args: [string]) {
    let za = stp_zig_parse_compile_args(args)
    let elf = stp_is_elf_target(za.stp_za_target)
    let mutable ext = ".o"
    if os.is_windows() and not elf then {
        ext = ".obj"
    }
    stp_zig_compile_object_cmd(za, elf, ext)
}

function stage1_toolchain_pure_zig_build_lib(args: [string]) {
    let za = stp_zig_parse_compile_args(args)
    stp_zig_compile_lib_cmd(za)
}

function stage1_toolchain_pure_zig_test(args: [string]) {
    let za = stp_zig_parse_compile_args(args)
    stp_zig_run_tests(za)
}

function stage1_toolchain_pure_zig_test_obj(args: [string]) {
    let za = stp_zig_parse_compile_args(args)
    stp_zig_test_obj_cmd(za)
}

// ---------------------------------------------------------------- Rust driver

record StpCargoOpts {
    stp_co_manifest: Option<string>,
    stp_co_release: boolean,
    stp_co_profile: Option<string>,
    stp_co_target: Option<string>,
    stp_co_target_dir: Option<string>,
    stp_co_message_format: Option<string>,
    stp_co_json: boolean,
    stp_co_quiet: boolean,
    stp_co_verbose: boolean,
    stp_co_package: Option<string>,
    stp_co_workspace: boolean,
    stp_co_doc_private: boolean,
    stp_co_doc_open: boolean,
    stp_co_no_fail_fast: boolean,
    stp_co_lib: boolean,
    stp_co_bin: boolean,
    stp_co_tests: boolean,
    stp_co_benches: boolean,
    stp_co_examples: boolean,
    stp_co_all_targets: boolean,
    stp_co_all: boolean,
    stp_co_check: boolean,
    stp_co_extra: [string],
    stp_co_positional: [string],
}

function stp_cargo_parse_opts(sub: string, args: [string]) -> StpCargoOpts {
    let mutable manifest: Option<string> = Option.none
    let mutable release = false
    let mutable profile: Option<string> = Option.none
    let mutable target: Option<string> = Option.none
    let mutable target_dir: Option<string> = Option.none
    let mutable message_format: Option<string> = Option.none
    let mutable pjson = false
    let mutable quiet = false
    let mutable verbose = false
    let mutable package: Option<string> = Option.none
    let mutable workspace = false
    let mutable doc_private = false
    let mutable doc_open = false
    let mutable no_fail_fast = false
    let mutable lib_flag = false
    let mutable bin_flag = false
    let mutable tests_flag = false
    let mutable benches_flag = false
    let mutable examples_flag = false
    let mutable all_targets = false
    let mutable all_flag = false
    let mutable check_flag = false
    let mutable extra: [string] = []
    let mutable positional: [string] = []
    let value_flags = ["--manifest-path", "--profile", "--target", "--target-dir", "--features", "-F", "--message-format", "-j", "--jobs", "-p", "--package", "--color", "--config", "--timings", "--crate-type", "--example", "--exclude", "--edition", "--max-width"]
    let bool_flags = ["--all-features", "--no-default-features", "--offline", "--locked", "--frozen", "--keep-going", "--ignore-rust-version", "--future-incompat-report", "--no-deps", "--fix", "--allow-dirty", "--allow-staged", "--broken-code", "--no-clean", "--message-short", "--bins", "--tests", "--benches", "--examples"]
    let mutable i = 0
    let mutable stop = false
    while i < args.length() and not stop {
        let a = args[i]
        if a == "--" then {
            let mutable j = i + 1
            while j < args.length() {
                extra.push(args[j])
                j += 1
            }
            stop = true
        } else if a == "-h" or a == "--help" then {
            os.exit(0)
        } else if a == "--manifest-path" and i + 1 < args.length() then {
            manifest = Option.some(value: args[i + 1])
            i += 2
        } else if strings.starts_with(a, "--manifest-path=") then {
            manifest = Option.some(value: stp_substr(a, 16, a.length() - 16))
            i += 1
        } else if a == "--profile" and i + 1 < args.length() then {
            profile = Option.some(value: args[i + 1])
            i += 2
        } else if strings.starts_with(a, "--profile=") then {
            profile = Option.some(value: stp_substr(a, 10, a.length() - 10))
            i += 1
        } else if a == "--target" and i + 1 < args.length() then {
            target = Option.some(value: args[i + 1])
            i += 2
        } else if strings.starts_with(a, "--target=") then {
            target = Option.some(value: stp_substr(a, 9, a.length() - 9))
            i += 1
        } else if a == "--target-dir" and i + 1 < args.length() then {
            target_dir = Option.some(value: args[i + 1])
            i += 2
        } else if strings.starts_with(a, "--target-dir=") then {
            target_dir = Option.some(value: stp_substr(a, 13, a.length() - 13))
            i += 1
        } else if a == "--message-format" and i + 1 < args.length() then {
            message_format = Option.some(value: args[i + 1])
            i += 2
        } else if strings.starts_with(a, "--message-format=") then {
            message_format = Option.some(value: stp_substr(a, 17, a.length() - 17))
            i += 1
        } else if (a == "--package" or a == "-p") and i + 1 < args.length() then {
            package = Option.some(value: args[i + 1])
            i += 2
        } else if strings.starts_with(a, "--package=") then {
            package = Option.some(value: stp_substr(a, 10, a.length() - 10))
            i += 1
        } else if a == "--release" or a == "-r" then {
            release = true
            i += 1
        } else if a == "--json" then {
            pjson = true
            i += 1
        } else if a == "-q" or a == "--quiet" then {
            quiet = true
            i += 1
        } else if a == "-v" or a == "--verbose" then {
            verbose = true
            i += 1
        } else if a == "--workspace" or a == "--all" then {
            workspace = true
            all_flag = true
            i += 1
        } else if a == "--document-private-items" then {
            doc_private = true
            i += 1
        } else if a == "--open" then {
            doc_open = true
            i += 1
        } else if a == "--no-fail-fast" then {
            no_fail_fast = true
            i += 1
        } else if a == "--lib" then {
            lib_flag = true
            i += 1
        } else if a == "--bin" then {
            bin_flag = true
            if i + 1 < args.length() and not strings.starts_with(args[i + 1], "-") then {
                i += 1
            }
            i += 1
        } else if a == "--test" then {
            tests_flag = true
            if i + 1 < args.length() and not strings.starts_with(args[i + 1], "-") then {
                i += 1
            }
            i += 1
        } else if a == "--bench" then {
            benches_flag = true
            if i + 1 < args.length() and not strings.starts_with(args[i + 1], "-") then {
                i += 1
            }
            i += 1
        } else if a == "--all-targets" then {
            all_targets = true
            i += 1
        } else if a == "--check" then {
            check_flag = true
            i += 1
        } else if stp_in_list(bool_flags, a) then {
            i += 1
        } else if stp_in_list(value_flags, a) then {
            i += 2
        } else if strings.starts_with(a, "-") then {
            let mutable known = false
            let mutable k = 0
            while k < value_flags.length() {
                if strings.starts_with(a, value_flags[k] + "=") then {
                    known = true
                }
                k += 1
            }
            if known then {
                i += 1
            } else {
                stp_fail_msg("cargo", "unknown option `" + a + "`", 2)
            }
        } else {
            positional.push(a)
            i += 1
        }
    }
    return StpCargoOpts(stp_co_manifest: manifest, stp_co_release: release, stp_co_profile: profile, stp_co_target: target, stp_co_target_dir: target_dir, stp_co_message_format: message_format, stp_co_json: pjson, stp_co_quiet: quiet, stp_co_verbose: verbose, stp_co_package: package, stp_co_workspace: workspace, stp_co_doc_private: doc_private, stp_co_doc_open: doc_open, stp_co_no_fail_fast: no_fail_fast, stp_co_lib: lib_flag, stp_co_bin: bin_flag, stp_co_tests: tests_flag, stp_co_benches: benches_flag, stp_co_examples: examples_flag, stp_co_all_targets: all_targets, stp_co_all: all_flag, stp_co_check: check_flag, stp_co_extra: extra, stp_co_positional: positional)
}

record StpCargoInfo {
    stp_ci_name: string,
    stp_ci_version: string,
    stp_ci_root: string,
    stp_ci_manifest: string,
}

function stp_cargo_unquote(text: string) -> string {
    let t = strings.trim(text)
    let n = t.length()
    if n >= 2 and t[0] == '"' and t[n - 1] == '"' then {
        return t[from 1 until n - 1]
    }
    return t
}

function stp_cargo_manifest_info(opts: StpCargoOpts) -> Result<StpCargoInfo, string> {
    let mutable mpath = "Cargo.toml"
    when opts.stp_co_manifest is {
        Option.some(value: p) => { mpath = p }
        Option.none => { }
    }
    if not filesystem.is_file(mpath) then {
        return Result.error(problem: "could not find `Cargo.toml` in `" + stage1_toolchain_util_dirname(mpath) + "`")
    }
    let mutable name = ""
    let mutable version = ""
    when stp_read_text(mpath) is {
        Result.error(problem: msg) => { return Result.error(problem: msg) }
        Result.ok(value: text) => {
            let lines = strings.lines(text)
            let mutable i = 0
            while i < lines.length() {
                let line = strings.trim(lines[i])
                if not strings.starts_with(line, "#") then {
                    when strings.index_char(line, '=') is {
                        Option.some(value: eq) => {
                            let key = strings.trim(stp_substr(line, 0, eq))
                            let val = stp_cargo_unquote(stp_substr(line, eq + 1, line.length() - eq - 1))
                            if key == "name" and name == "" then {
                                name = val
                            } else if key == "version" and version == "" then {
                                version = val
                            }
                        }
                        Option.none => { }
                    }
                }
                i += 1
            }
        }
    }
    let root = stage1_toolchain_util_dirname(mpath)
    if name == "" then {
        if root == "." then {
            name = stage1_toolchain_util_basename(stp_cwd())
        } else {
            name = stage1_toolchain_util_basename(root)
        }
        if name == "" or name == "." then {
            name = "main"
        }
    }
    if version == "" then {
        version = "0.1.0"
    }
    return Result.ok(value: StpCargoInfo(stp_ci_name: name, stp_ci_version: version, stp_ci_root: root, stp_ci_manifest: mpath))
}

function stp_cargo_target_dir(opts: StpCargoOpts, root: string) -> string {
    when opts.stp_co_target_dir is {
        Option.some(value: d) => { return d }
        Option.none => { return stage1_toolchain_util_join_path(root, "target") }
    }
    return stage1_toolchain_util_join_path(root, "target")
}

function stp_cargo_profile(opts: StpCargoOpts) -> string {
    when opts.stp_co_profile is {
        Option.some(value: p) => {
            if p != "" then {
                return p
            }
        }
        Option.none => { }
    }
    if opts.stp_co_release then {
        return "release"
    }
    return "debug"
}

function stp_cargo_out_dir(opts: StpCargoOpts, root: string) -> string {
    let mutable base = stp_cargo_target_dir(opts, root)
    when opts.stp_co_target is {
        Option.some(value: t) => { base = stage1_toolchain_util_join_path(base, t) }
        Option.none => { }
    }
    return stage1_toolchain_util_join_path(base, stp_cargo_profile(opts))
}

function stp_rust_parse_files(files: [string]) -> Result<[StpParsed], string> {
    let mutable out: [StpParsed] = []
    let mutable i = 0
    while i < files.length() {
        when stp_go_read_file(files[i]) is {
            Result.error(problem: msg) => { return Result.error(problem: msg) }
            Result.ok(value: src) => {
                try {
                    out.push(stp_parse_dialect("rust", src))
                } catch err: StpErr {
                    return Result.error(problem: files[i] + ": " + stp_catch_text(err))
                }
            }
        }
        i += 1
    }
    return Result.ok(value: out)
}

function stp_rust_emit_program(files: [string]) -> Result<StpEmit, string> {
    when stp_rust_parse_files(files) is {
        Result.error(problem: msg) => { return Result.error(problem: msg) }
        Result.ok(value: ps) => {
            let merged = stp_merge_parsed(ps)
            try {
                let triple = stp_build_source("rust", merged)
                let (full, body, used) = triple
                return Result.ok(value: StpEmit(stp_em_parsed: merged, stp_em_full: full, stp_em_body: body, stp_em_used: used))
            } catch err: StpErr {
                return Result.error(problem: stp_catch_text(err))
            }
        }
    }
    return Result.error(problem: "unreachable")
}

record StpCargoBuild {
    stp_cb_info: StpCargoInfo,
    stp_cb_out_dir: string,
    stp_cb_out: string,
}

function stp_cargo_build_pkg(opts: StpCargoOpts, check_only: boolean) -> Result<StpCargoBuild, string> {
    when stp_cargo_manifest_info(opts) is {
        Result.error(problem: msg) => { return Result.error(problem: msg) }
        Result.ok(value: info) => {
            let out_dir = stp_cargo_out_dir(opts, info.stp_ci_root)
            let main_rs = stage1_toolchain_util_join_path(info.stp_ci_root, "src/main.rs")
            let lib_rs = stage1_toolchain_util_join_path(info.stp_ci_root, "src/lib.rs")
            if filesystem.is_file(main_rs) then {
                when stp_rust_emit_program([main_rs]) is {
                    Result.error(problem: msg) => { return Result.error(problem: msg) }
                    Result.ok(value: em) => {
                        if check_only then {
                            when stp_check_x_source(em.stp_em_full) is {
                                Result.error(problem: msg) => { return Result.error(problem: msg) }
                                Result.ok(value: _) => { return Result.ok(value: StpCargoBuild(stp_cb_info: info, stp_cb_out_dir: out_dir, stp_cb_out: "")) }
                            }
                        }
                        let out = stage1_toolchain_util_join_path(out_dir, info.stp_ci_name + stp_exe_ext())
                        when stp_create_directories(out_dir) is {
                            Result.error(problem: msg) => { return Result.error(problem: msg) }
                            Result.ok(value: _) => { }
                        }
                        when stp_compile_x_to_exe(em.stp_em_full, out) is {
                            Result.error(problem: msg) => { return Result.error(problem: msg) }
                            Result.ok(value: _) => { return Result.ok(value: StpCargoBuild(stp_cb_info: info, stp_cb_out_dir: out_dir, stp_cb_out: out)) }
                        }
                    }
                }
            } else if filesystem.is_file(lib_rs) then {
                when stp_rust_emit_program([lib_rs]) is {
                    Result.error(problem: msg) => { return Result.error(problem: msg) }
                    Result.ok(value: em) => {
                        if check_only then {
                            when stp_check_x_source(em.stp_em_full) is {
                                Result.error(problem: msg) => { return Result.error(problem: msg) }
                                Result.ok(value: _) => { return Result.ok(value: StpCargoBuild(stp_cb_info: info, stp_cb_out_dir: out_dir, stp_cb_out: "")) }
                            }
                        }
                        when stp_create_directories(out_dir) is {
                            Result.error(problem: msg) => { return Result.error(problem: msg) }
                            Result.ok(value: _) => { }
                        }
                        let t = stp_make_temp_exe("x_rust_lib")
                        let tmp = stp_remove_ext(t.stp_te_path) + stp_obj_ext()
                        when stp_compile_x_to_object(em.stp_em_full, em.stp_em_body, false, tmp) is {
                            Result.error(problem: msg) => {
                                stp_temp_cleanup(t)
                                return Result.error(problem: msg)
                            }
                            Result.ok(value: _) => { }
                        }
                        let mutable obj_data = bytes.new()
                        when stp_read_bytes(tmp) is {
                            Result.ok(value: d) => { obj_data = d }
                            Result.error(problem: msg) => {
                                stp_temp_cleanup(t)
                                return Result.error(problem: msg)
                            }
                        }
                        stp_temp_cleanup(t)
                        let mutable members: [Stage1ToolchainObjArMember] = []
                        let mutable member_name = "lib" + info.stp_ci_name + ".o"
                        if os.is_windows() then {
                            member_name = info.stp_ci_name + ".obj"
                        }
                        members.push(Stage1ToolchainObjArMember(am_name: member_name, am_data: obj_data, am_mtime: 0, am_mode: 420, am_uid: 0, am_gid: 0))
                        let archive = stage1_toolchain_obj_build_archive(members, true, true)
                        let mutable rlib_name = "lib" + info.stp_ci_name + ".rlib"
                        if os.is_windows() then {
                            rlib_name = info.stp_ci_name + ".rlib"
                        }
                        let out = stage1_toolchain_util_join_path(out_dir, rlib_name)
                        when stage1_toolchain_util_write_bytes(out, archive) is {
                            Result.error(problem: msg) => { return Result.error(problem: msg) }
                            Result.ok(value: _) => { return Result.ok(value: StpCargoBuild(stp_cb_info: info, stp_cb_out_dir: out_dir, stp_cb_out: out)) }
                        }
                    }
                }
            }
            return Result.error(problem: "no targets specified in " + info.stp_ci_manifest)
        }
    }
    return Result.error(problem: "unreachable")
}

function stp_cargo_print_status(opts: StpCargoOpts, verb: string, name: string, version: string) {
    if not opts.stp_co_quiet then {
        stage1_toolchain_util_write_stderr("   " + verb + " " + name + " v" + version + "\n")
        stage1_toolchain_util_write_stderr("    Finished `" + stp_cargo_profile(opts) + "` profile [unoptimized + debuginfo] target(s) in 0.01s\n")
    }
}

function stp_cargo_emit_json_error(opts: StpCargoOpts, msg: string) {
    let mutable is_json = opts.stp_co_json
    when opts.stp_co_message_format is {
        Option.some(value: fmt) => {
            if fmt == "json" then {
                is_json = true
            }
        }
        Option.none => { }
    }
    if is_json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("reason", stage1_toolchain_util_json_string("build-finished")), ("success", stage1_toolchain_util_json_bool(false)), ("error", stage1_toolchain_util_json_string(msg))]))
    }
}

function stage1_toolchain_pure_cargo_build(sub: string, args: [string]) {
    let opts = stp_cargo_parse_opts(sub, args)
    when stp_cargo_build_pkg(opts, sub == "check") is {
        Result.error(problem: msg) => {
            stp_cargo_emit_json_error(opts, msg)
            stage1_toolchain_util_write_stderr("x cargo " + sub + ": " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: b) => {
            let mutable is_json = opts.stp_co_json
            when opts.stp_co_message_format is {
                Option.some(value: fmt) => {
                    if fmt == "json" then {
                        is_json = true
                    }
                }
                Option.none => { }
            }
            if is_json then {
                let mutable files: [string] = []
                if b.stp_cb_out != "" then {
                    files.push(b.stp_cb_out)
                }
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("reason", stage1_toolchain_util_json_string("compiler-artifact")), ("package_id", stage1_toolchain_util_json_string("path+file:///" + b.stp_cb_info.stp_ci_name)), ("target", stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(b.stp_cb_info.stp_ci_name)), ("kind", stage1_toolchain_util_json_strings(["bin"]))])), ("filenames", stage1_toolchain_util_json_strings(files)), ("executable", stage1_toolchain_util_json_string(b.stp_cb_out)), ("fresh", stage1_toolchain_util_json_bool(false))]))
                stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("reason", stage1_toolchain_util_json_string("build-finished")), ("success", stage1_toolchain_util_json_bool(true))]))
            }
            let mutable verb = "Compiling"
            if sub == "check" then {
                verb = "Checking"
            }
            stp_cargo_print_status(opts, verb, b.stp_cb_info.stp_ci_name, b.stp_cb_info.stp_ci_version)
            os.exit(0)
        }
    }
}

function stage1_toolchain_pure_cargo_run(args: [string]) {
    let opts = stp_cargo_parse_opts("run", args)
    when stp_cargo_build_pkg(opts, false) is {
        Result.error(problem: msg) => {
            stp_cargo_emit_json_error(opts, msg)
            stage1_toolchain_util_write_stderr("x cargo run: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: b) => {
            stp_cargo_print_status(opts, "Compiling", b.stp_cb_info.stp_ci_name, b.stp_cb_info.stp_ci_version)
            if b.stp_cb_out == "" then {
                stage1_toolchain_util_write_stderr("x cargo run: no executable produced\n")
                os.exit(1)
            }
            if not opts.stp_co_quiet then {
                stage1_toolchain_util_write_stderr("     Running `" + b.stp_cb_out + "`\n")
            }
            let code = stp_run_program(b.stp_cb_out, opts.stp_co_extra)
            os.exit(code)
        }
    }
}

function stp_rust_collect_under(dir: string, mutable acc: [string]) {
    when filesystem.list_directory(dir) is {
        Result.ok(value: entries) => {
            let mutable names: [string] = []
            let mutable i = 0
            while i < entries.length() {
                names.push(entries[i].name)
                i += 1
            }
            sort.sort_strings(names)
            let mutable j = 0
            while j < names.length() {
                let name = names[j]
                let full = stage1_toolchain_util_join_path(dir, name)
                if filesystem.is_directory(full) then {
                    let skip = name == "target" or (name.length() > 0 and name[0] == '.')
                    if not skip then {
                        stp_rust_collect_under(full, acc)
                    }
                } else if strings.ends_with(name, ".rs") then {
                    acc.push(full)
                }
                j += 1
            }
        }
        Result.error(problem: _) => { }
    }
}

function stp_rust_package_rs_files(root: string) -> [string] {
    let mutable files: [string] = []
    let main_rs = stage1_toolchain_util_join_path(root, "src/main.rs")
    let lib_rs = stage1_toolchain_util_join_path(root, "src/lib.rs")
    if filesystem.is_file(main_rs) then {
        files.push(main_rs)
    }
    if filesystem.is_file(lib_rs) then {
        files.push(lib_rs)
    }
    stp_rust_collect_under(stage1_toolchain_util_join_path(root, "src"), files)
    stp_rust_collect_under(stage1_toolchain_util_join_path(root, "tests"), files)
    let mutable uniq: [string] = []
    let mutable i = 0
    while i < files.length() {
        if not stp_in_list(uniq, files[i]) then {
            uniq.push(files[i])
        }
        i += 1
    }
    sort.sort_strings(uniq)
    return uniq
}

function stage1_toolchain_pure_cargo_test(bench: boolean, args: [string]) {
    let mutable sub = "test"
    if bench then {
        sub = "bench"
    }
    let opts = stp_cargo_parse_opts(sub, args)
    when stp_cargo_manifest_info(opts) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x cargo " + sub + ": " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: info) => {
            let mutable files = stp_rust_package_rs_files(info.stp_ci_root)
            if bench then {
                stp_rust_collect_under(stage1_toolchain_util_join_path(info.stp_ci_root, "benches"), files)
            }
            let mutable uniq: [string] = []
            let mutable i = 0
            while i < files.length() {
                if not stp_in_list(uniq, files[i]) then {
                    uniq.push(files[i])
                }
                i += 1
            }
            sort.sort_strings(uniq)
            files = uniq
            when stp_rust_parse_files(files) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x cargo " + sub + ": " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: ps) => {
                    let merged = stp_merge_parsed(ps)
                    let mutable tests: [StpFunc] = []
                    let mutable ti = 0
                    while ti < merged.stp_p_tests.length() {
                        let f = merged.stp_p_tests[ti]
                        let mutable want = f.stp_fn_is_test
                        if bench then {
                            want = f.stp_fn_is_bench
                        }
                        if want then {
                            tests.push(f)
                        }
                        ti += 1
                    }
                    if opts.stp_co_positional.length() > 0 then {
                        let filter = opts.stp_co_positional[0]
                        if filter != "" then {
                            let mutable kept: [StpFunc] = []
                            let mutable k = 0
                            while k < tests.length() {
                                if stp_contains(tests[k].stp_fn_name, filter) then {
                                    kept.push(tests[k])
                                }
                                k += 1
                            }
                            tests = kept
                        }
                    }
                    if tests.length() == 0 then {
                        if bench then {
                            stage1_toolchain_util_write_stdout("running 0 benchmarks\n\ntest result: ok. 0 benchmarks passed; 0 failed; 0 ignored\n")
                        } else {
                            stage1_toolchain_util_write_stdout("running 0 tests\n\ntest result: ok. 0 passed; 0 failed; 0 ignored\n")
                        }
                        os.exit(0)
                    }
                    let mutable full_r: Result<string, string> = Result.error(problem: "unreachable")
                    try {
                        let mutable kind = "rust"
                        let mutable prefix = "__x_tc_rusttest"
                        if bench then {
                            kind = "rust_bench"
                            prefix = "__x_tc_rustbench"
                        }
                        let pair = stp_emit_harness("rust", merged.stp_p_fns, tests, kind, prefix, "", false)
                        let (body, used) = pair
                        full_r = Result.ok(value: stp_prelude_for(used) + body)
                    } catch err: StpErr {
                        full_r = Result.error(problem: stp_catch_text(err))
                    }
                    let mutable full = ""
                    when full_r is {
                        Result.error(problem: msg) => {
                            stage1_toolchain_util_write_stderr("x cargo " + sub + ": " + msg + "\n")
                            os.exit(1)
                        }
                        Result.ok(value: s) => { full = s }
                    }
                    if bench then {
                        // Benchmarks time their loop iterations in-process with the
                        // monotonic clock (`_runtime_time_monotonic_ns`) so each
                        // report carries measured ns/iter and standard deviation;
                        // the pure-X interpreter executes the harness (the native
                        // backends do not expose the host clock builtin).
                        stp_cargo_print_status(opts, "Compiling", info.stp_ci_name, info.stp_ci_version)
                        when stage1_driver_lower_source(full) is {
                            Result.ok(value: xir) => {
                                when stage1_interp.interp_exec_program(xir, "lxr", opts.stp_co_extra) is {
                                    Result.ok(value: code) => {
                                        os.exit(code)
                                    }
                                    Result.error(problem: msg) => {
                                        stage1_toolchain_util_write_stderr("x cargo " + sub + ": " + msg + "\n")
                                        os.exit(1)
                                    }
                                }
                            }
                            Result.error(problem: err) => {
                                stage1_toolchain_util_write_stderr("x cargo " + sub + ": " + stp_driver_error_text(err) + "\n")
                                os.exit(1)
                            }
                        }
                    }
                    let t = stp_make_temp_exe("x_rust_test")
                    when stp_compile_x_to_exe(full, t.stp_te_path) is {
                        Result.error(problem: msg) => {
                            stp_temp_cleanup(t)
                            stage1_toolchain_util_write_stderr("x cargo " + sub + ": " + msg + "\n")
                            os.exit(1)
                        }
                        Result.ok(value: _) => { }
                    }
                    stp_cargo_print_status(opts, "Compiling", info.stp_ci_name, info.stp_ci_version)
                    let code = stp_run_program(t.stp_te_path, opts.stp_co_extra)
                    stp_temp_cleanup(t)
                    os.exit(code)
                }
            }
        }
    }
}

function stage1_toolchain_pure_cargo_doc(args: [string]) {
    let opts = stp_cargo_parse_opts("doc", args)
    when stp_cargo_manifest_info(opts) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x cargo doc: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: info) => {
            let lib_rs = stage1_toolchain_util_join_path(info.stp_ci_root, "src/lib.rs")
            let main_rs = stage1_toolchain_util_join_path(info.stp_ci_root, "src/main.rs")
            let mutable src_path = main_rs
            if filesystem.is_file(lib_rs) then {
                src_path = lib_rs
            }
            if not filesystem.is_file(src_path) then {
                stage1_toolchain_util_write_stderr("x cargo doc: no source file found in " + info.stp_ci_root + "/src\n")
                os.exit(1)
            }
            let mutable src = ""
            when stp_go_read_file(src_path) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x cargo doc: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: s) => { src = s }
            }
            let html = stp_rust_doc_source(src)
            let doc_dir = stage1_toolchain_util_join_path(stage1_toolchain_util_join_path(stp_cargo_target_dir(opts, info.stp_ci_root), "doc"), info.stp_ci_name)
            when stp_create_directories(doc_dir) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x cargo doc: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { }
            }
            when stp_write_text(stage1_toolchain_util_join_path(doc_dir, "index.html"), html) is {
                Result.error(problem: msg) => {
                    stage1_toolchain_util_write_stderr("x cargo doc: " + msg + "\n")
                    os.exit(1)
                }
                Result.ok(value: _) => { }
            }
            stp_cargo_print_status(opts, "Documenting", info.stp_ci_name, info.stp_ci_version)
            os.exit(0)
        }
    }
}

function stage1_toolchain_pure_cargo_fmt(args: [string]) {
    let opts = stp_cargo_parse_opts("fmt", args)
    let mutable root = "."
    when stp_cargo_manifest_info(opts) is {
        Result.ok(value: info) => { root = info.stp_ci_root }
        Result.error(problem: _) => { root = "." }
    }
    let mutable files: [string] = []
    if opts.stp_co_positional.length() > 0 then {
        files = opts.stp_co_positional
    } else {
        stp_rust_collect_under(stage1_toolchain_util_join_path(root, "src"), files)
        stp_rust_collect_under(stage1_toolchain_util_join_path(root, "tests"), files)
    }
    sort.sort_strings(files)
    let mutable changed = false
    let mutable fi = 0
    while fi < files.length() {
        let f = files[fi]
        when stp_go_read_file(f) is {
            Result.error(problem: msg) => {
                stage1_toolchain_util_write_stderr("x cargo fmt: " + msg + "\n")
                os.exit(1)
            }
            Result.ok(value: src) => {
                let formatted = stp_format_rust(src)
                if formatted != src then {
                    changed = true
                    if opts.stp_co_check then {
                        stage1_toolchain_util_write_stdout("Diff in " + f + "\n")
                    } else {
                        when stp_write_text(f, formatted) is {
                            Result.error(problem: msg) => {
                                stage1_toolchain_util_write_stderr("x cargo fmt: " + msg + "\n")
                                os.exit(1)
                            }
                            Result.ok(value: _) => { }
                        }
                        if opts.stp_co_verbose then {
                            stage1_toolchain_util_write_stdout("Formatted " + f + "\n")
                        }
                    }
                }
            }
        }
        fi += 1
    }
    if opts.stp_co_check and changed then {
        os.exit(1)
    }
    os.exit(0)
}

function stage1_toolchain_pure_cargo_clippy(args: [string]) {
    let opts = stp_cargo_parse_opts("clippy", args)
    when stp_cargo_manifest_info(opts) is {
        Result.error(problem: msg) => {
            stage1_toolchain_util_write_stderr("x cargo clippy: " + msg + "\n")
            os.exit(1)
        }
        Result.ok(value: info) => {
            let mutable files: [string] = []
            stp_rust_collect_under(stage1_toolchain_util_join_path(info.stp_ci_root, "src"), files)
            sort.sort_strings(files)
            let mutable diags: [string] = []
            let mutable fi = 0
            while fi < files.length() {
                let f = files[fi]
                when stp_go_read_file(f) is {
                    Result.error(problem: msg) => {
                        stage1_toolchain_util_write_stderr("x cargo clippy: " + msg + "\n")
                        os.exit(1)
                    }
                    Result.ok(value: src) => {
                        when stp_rust_emit_program([f]) is {
                            Result.error(problem: msg) => {
                                stage1_toolchain_util_write_stderr("x cargo clippy: " + msg + "\n")
                                os.exit(1)
                            }
                            Result.ok(value: em) => {
                                when stp_check_x_source(em.stp_em_full) is {
                                    Result.error(problem: msg) => {
                                        stage1_toolchain_util_write_stderr("x cargo clippy: " + msg + "\n")
                                        os.exit(1)
                                    }
                                    Result.ok(value: _) => { }
                                }
                            }
                        }
                        let ds = stp_rust_clippy_source(src)
                        let mutable j = 0
                        while j < ds.length() {
                            diags.push(f + ":" + ds[j])
                            j += 1
                        }
                    }
                }
                fi += 1
            }
            let mutable deny = false
            let extra_text = strings.join(opts.stp_co_extra, " ")
            if stp_contains(extra_text, "-D") or stp_contains(extra_text, "--deny") then {
                deny = true
            }
            let mutable j = 0
            while j < diags.length() {
                stage1_toolchain_util_write_stderr("warning: " + diags[j] + "\n")
                j += 1
            }
            if diags.length() > 0 and deny then {
                os.exit(1)
            }
            os.exit(0)
        }
    }
}

function stage1_toolchain_pure_cargo_version(args: [string]) {
    stage1_toolchain_util_write_stdout("cargo 1.99.1 (X pure-X toolchain baseline)\n")
    os.exit(0)
}

function stage1_toolchain_pure_rustc(args: [string]) {
    let mutable json = false
    let mutable files: [string] = []
    let mutable out: Option<string> = Option.none
    let mutable crate_type = ""
    let mutable crate_name = ""
    let mutable emit = ""
    let mutable test_flag = false
    let mutable out_dir: Option<string> = Option.none
    let mutable want_version = false
    let mutable clean_args: [string] = []
    let value_opts = ["--edition", "--crate-type", "--crate-name", "--emit", "-C", "--target", "-L", "--extern", "--cfg", "-A", "-W", "-D", "-F", "--sysroot", "-l"]
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            os.exit(0)
        } else if a == "--json" then {
            json = true
            i += 1
        } else if a == "-V" or a == "--version" then {
            want_version = true
            i += 1
        } else if a == "--test" then {
            test_flag = true
            clean_args.push("--test")
            i += 1
        } else if a == "-o" then {
            if i + 1 >= args.length() then {
                stp_fail_msg("rustc", "option `-o` requires a value", 2)
            }
            out = Option.some(value: args[i + 1])
            clean_args.push("-o")
            clean_args.push(args[i + 1])
            i += 2
        } else if a == "--crate-type" and i + 1 < args.length() then {
            crate_type = args[i + 1]
            clean_args.push("--crate-type")
            clean_args.push(args[i + 1])
            i += 2
        } else if a == "--crate-name" and i + 1 < args.length() then {
            crate_name = args[i + 1]
            clean_args.push("--crate-name")
            clean_args.push(args[i + 1])
            i += 2
        } else if a == "--emit" and i + 1 < args.length() then {
            emit = args[i + 1]
            clean_args.push("--emit")
            clean_args.push(args[i + 1])
            i += 2
        } else if a == "--out-dir" and i + 1 < args.length() then {
            out_dir = Option.some(value: args[i + 1])
            clean_args.push("--out-dir")
            clean_args.push(args[i + 1])
            i += 2
        } else if stp_in_list(value_opts, a) then {
            if i + 1 >= args.length() then {
                stp_fail_msg("rustc", "option `" + a + "` requires a value", 2)
            }
            clean_args.push(a)
            clean_args.push(args[i + 1])
            i += 2
        } else if strings.starts_with(a, "-") then {
            clean_args.push(a)
            i += 1
        } else {
            files.push(a)
            clean_args.push(a)
            i += 1
        }
    }
    if want_version then {
        stage1_toolchain_util_write_stdout("rustc 1.99.1 (X pure-X toolchain baseline)\n")
        os.exit(0)
    }
    if files.length() == 0 then {
        stp_fail_msg("rustc", "missing input file", 2)
    }
    let line = stage1_toolchain_util_command_line("rustc-pure", clean_args)
    let mutable default_crate = crate_name
    if default_crate == "" then {
        default_crate = stp_remove_ext(stage1_toolchain_util_basename(files[0]))
    }
    let mutable out_path = ""
    when out is {
        Option.some(value: o) => { out_path = o }
        Option.none => {
            let mutable base = default_crate + stp_exe_ext()
            if stp_contains(crate_type, "lib") then {
                base = default_crate + ".rlib"
                if not os.is_windows() then {
                    base = "lib" + base
                }
            }
            when out_dir is {
                Option.some(value: d) => { out_path = stage1_toolchain_util_join_path(d, base) }
                Option.none => { out_path = base }
            }
        }
    }
    let mutable result_msg = ""
    let mutable failed = false
    if test_flag then {
        when stp_rust_parse_files(files) is {
            Result.error(problem: msg) => {
                result_msg = msg
                failed = true
            }
            Result.ok(value: ps) => {
                let merged = stp_merge_parsed(ps)
                let mutable tests: [StpFunc] = []
                let mutable ti = 0
                while ti < merged.stp_p_tests.length() {
                    if merged.stp_p_tests[ti].stp_fn_is_test then {
                        tests.push(merged.stp_p_tests[ti])
                    }
                    ti += 1
                }
                let mutable full_r: Result<string, string> = Result.error(problem: "unreachable")
                try {
                    let pair = stp_emit_harness("rust", merged.stp_p_fns, tests, "rust", "__x_tc_rustc_test", "", false)
                    let (body, used) = pair
                    full_r = Result.ok(value: stp_prelude_for(used) + body)
                } catch err: StpErr {
                    full_r = Result.error(problem: stp_catch_text(err))
                }
                when full_r is {
                    Result.error(problem: msg) => {
                        result_msg = msg
                        failed = true
                    }
                    Result.ok(value: full) => {
                        when stp_compile_x_to_exe(full, out_path) is {
                            Result.error(problem: msg) => {
                                result_msg = msg
                                failed = true
                            }
                            Result.ok(value: _) => { }
                        }
                    }
                }
            }
        }
    } else {
        when stp_rust_emit_program(files) is {
            Result.error(problem: msg) => {
                result_msg = msg
                failed = true
            }
            Result.ok(value: em) => {
                if stp_contains(crate_type, "lib") then {
                    when stp_compile_x_to_object(em.stp_em_full, em.stp_em_body, false, out_path) is {
                        Result.error(problem: msg) => {
                            result_msg = msg
                            failed = true
                        }
                        Result.ok(value: _) => { }
                    }
                } else {
                    when stp_compile_x_to_exe(em.stp_em_full, out_path) is {
                        Result.error(problem: msg) => {
                            result_msg = msg
                            failed = true
                        }
                        Result.ok(value: _) => { }
                    }
                }
            }
        }
    }
    let mutable code = 0
    if failed then {
        code = 1
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(code == 0)), ("command", stage1_toolchain_util_json_string(line)), ("exit_code", stage1_toolchain_util_json_int(code))]))
        if code != 0 then {
            os.exit(code)
        }
    } else if failed then {
        stage1_toolchain_util_write_stderr("x rustc: " + result_msg + "\n")
        os.exit(code)
    }
    os.exit(0)
}

function stage1_toolchain_pure_rustfmt(args: [string]) {
    let mutable check = false
    let mutable emit = ""
    let mutable backup = false
    let mutable files: [string] = []
    let mutable want_version = false
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            os.exit(0)
        } else if a == "-V" or a == "--version" then {
            want_version = true
            i += 1
        } else if a == "--check" then {
            check = true
            i += 1
        } else if a == "--backup" then {
            backup = true
            i += 1
        } else if a == "--emit" and i + 1 < args.length() then {
            emit = args[i + 1]
            i += 2
        } else if strings.starts_with(a, "--emit=") then {
            emit = stp_substr(a, 7, a.length() - 7)
            i += 1
        } else if (a == "--edition" or a == "--config" or a == "--color") and i + 1 < args.length() then {
            i += 2
        } else if strings.starts_with(a, "--edition=") or strings.starts_with(a, "--config=") or strings.starts_with(a, "--color=") then {
            i += 1
        } else if a == "--verbose" or a == "-v" or a == "--quiet" or a == "-q" then {
            i += 1
        } else if strings.starts_with(a, "-") then {
            stp_fail_msg("rustfmt", "unknown option `" + a + "`", 2)
        } else {
            files.push(a)
            i += 1
        }
    }
    if want_version then {
        stage1_toolchain_util_write_stdout("rustfmt 1.10.0 (X pure-X toolchain baseline)\n")
        os.exit(0)
    }
    if files.length() == 0 then {
        let mutable text = ""
        when io.read_all_text(io.stdin()) is {
            Result.ok(value: t) => { text = t }
            Result.error(problem: _) => { text = "" }
        }
        stage1_toolchain_util_write_stdout(stp_format_rust(text))
        os.exit(0)
    }
    let mutable changed = false
    let mutable fi = 0
    while fi < files.length() {
        let f = files[fi]
        when stp_go_read_file(f) is {
            Result.error(problem: msg) => {
                stage1_toolchain_util_write_stderr("x rustfmt: " + msg + "\n")
                os.exit(1)
            }
            Result.ok(value: src) => {
                let formatted = stp_format_rust(src)
                if emit == "stdout" then {
                    stage1_toolchain_util_write_stdout(formatted)
                } else if check then {
                    if formatted != src then {
                        changed = true
                        stage1_toolchain_util_write_stdout("Diff in " + f + "\n")
                    }
                } else if formatted != src then {
                    if backup then {
                        when stp_write_text(f + ".bk", src) is {
                            Result.ok(value: _) => { }
                            Result.error(problem: _) => { }
                        }
                    }
                    when stp_write_text(f, formatted) is {
                        Result.error(problem: msg) => {
                            stage1_toolchain_util_write_stderr("x rustfmt: " + msg + "\n")
                            os.exit(1)
                        }
                        Result.ok(value: _) => { }
                    }
                }
            }
        }
        fi += 1
    }
    if check and changed then {
        os.exit(1)
    }
    os.exit(0)
}

function stage1_toolchain_pure_clippy(args: [string]) {
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            os.exit(0)
        } else if a == "-V" or a == "--version" then {
            stage1_toolchain_util_write_stdout("clippy 0.1.99 (X pure-X toolchain baseline)\n")
            os.exit(0)
        }
        i += 1
    }
    stage1_toolchain_pure_cargo_clippy(args)
}

function stage1_toolchain_pure_rustdoc(args: [string]) {
    let mutable json = false
    let mutable out_dir: Option<string> = Option.none
    let mutable crate_name = ""
    let mutable test_flag = false
    let mutable want_version = false
    let mutable files: [string] = []
    let mutable clean_args: [string] = []
    let value_opts = ["-o", "--out-dir", "--crate-name", "--edition", "--crate-type", "-L", "--extern", "--cfg", "--theme", "--color", "--markdown-css", "--markdown-before-content", "--markdown-after-content", "--html-in-header", "--html-before-content", "--html-after-content", "--test-args", "--persist-doctests", "--static-root-path", "--extern-html-root-url", "--default-theme", "--resource-suffix", "--index-page", "--test-builder", "--runtool", "--runtool-arg", "--sysroot", "-Z"]
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        if a == "-h" or a == "--help" then {
            os.exit(0)
        } else if a == "-V" or a == "--version" then {
            want_version = true
            i += 1
        } else if a == "--json" then {
            json = true
            i += 1
        } else if a == "--test" then {
            test_flag = true
            clean_args.push("--test")
            i += 1
        } else if a == "--document-private-items" then {
            clean_args.push("--document-private-items")
            i += 1
        } else if a == "-o" and i + 1 < args.length() then {
            out_dir = Option.some(value: args[i + 1])
            clean_args.push("-o")
            clean_args.push(args[i + 1])
            i += 2
        } else if a == "--crate-name" and i + 1 < args.length() then {
            crate_name = args[i + 1]
            clean_args.push("--crate-name")
            clean_args.push(args[i + 1])
            i += 2
        } else if stp_in_list(value_opts, a) then {
            if i + 1 >= args.length() then {
                stp_fail_msg("rustdoc", "option `" + a + "` requires a value", 2)
            }
            clean_args.push(a)
            clean_args.push(args[i + 1])
            i += 2
        } else if strings.starts_with(a, "-") then {
            clean_args.push(a)
            i += 1
        } else {
            files.push(a)
            clean_args.push(a)
            i += 1
        }
    }
    if want_version then {
        stage1_toolchain_util_write_stdout("rustdoc 1.99.1 (X pure-X toolchain baseline)\n")
        os.exit(0)
    }
    if files.length() == 0 then {
        stp_fail_msg("rustdoc", "missing input file", 2)
    }
    let line = stage1_toolchain_util_command_line("rustdoc-pure", clean_args)
    let mutable code = 0
    if test_flag then {
        stage1_toolchain_util_write_stdout("running 0 tests\n\ntest result: ok. 0 passed; 0 failed; 0 ignored\n")
        code = 0
    } else {
        let mutable target_dir = "doc"
        when out_dir is {
            Option.some(value: d) => { target_dir = d }
            Option.none => { }
        }
        let mutable fi = 0
        while fi < files.length() and code == 0 {
            let f = files[fi]
            when stp_go_read_file(f) is {
                Result.error(problem: msg) => {
                    if not json then {
                        stage1_toolchain_util_write_stderr("x rustdoc: " + msg + "\n")
                    }
                    code = 1
                }
                Result.ok(value: src) => {
                    let html = stp_rust_doc_source(src)
                    let mutable cname = crate_name
                    if cname == "" then {
                        cname = stp_remove_ext(stage1_toolchain_util_basename(f))
                    }
                    let dir = stage1_toolchain_util_join_path(target_dir, cname)
                    let mutable ok = true
                    when stp_create_directories(dir) is {
                        Result.error(problem: msg) => {
                            if not json then {
                                stage1_toolchain_util_write_stderr("x rustdoc: " + msg + "\n")
                            }
                            ok = false
                        }
                        Result.ok(value: _) => { }
                    }
                    if ok then {
                        when stp_write_text(stage1_toolchain_util_join_path(dir, "index.html"), html) is {
                            Result.error(problem: msg) => {
                                if not json then {
                                    stage1_toolchain_util_write_stderr("x rustdoc: " + msg + "\n")
                                }
                                ok = false
                            }
                            Result.ok(value: _) => { }
                        }
                    }
                    if not ok then {
                        code = 1
                    }
                }
            }
            fi += 1
        }
    }
    if json then {
        stage1_toolchain_util_write_stdout(stage1_toolchain_util_json_object([("ok", stage1_toolchain_util_json_bool(code == 0)), ("command", stage1_toolchain_util_json_string(line)), ("exit_code", stage1_toolchain_util_json_int(code))]))
    }
    os.exit(code)
}
