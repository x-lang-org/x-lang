// X standard library: Go fmt package compatibility (module gofmtx)
//
// Implements Go's fmt formatting surface over dynamic TemplateValue
// arguments: Print/Sprint/Sprintf/Sprintln/Errorf, Append*, Fprint* into a
// StringBuilder, FormatString/State/Formatter/Stringer/GoStringer models,
// and a real scanning model (ScanState/Scanner/Sscan/Sscanf/Sscanln).

module gofmtx

import bytes
import errors
import format
import goast
import goparser
import goprinter
import gotmpl
import gostrconv
import parse
import strings

record GoFmtStringer {
    text: string,
}

record GoFmtGoStringer {
    text: string,
}

record GoFmtFormatter {
    text: string,
}

record GoFmtIntOk {
    value: integer,
    ok: boolean,
}

record GoFmtState {
    width: integer,
    has_width: boolean,
    precision: integer,
    has_precision: boolean,
    flags: string,
    output: string,
}

record GoFmtScanState {
    input: string,
    pos: integer,
    last_pos: integer,
    width: integer,
    has_width: boolean,
}

record GoFmtScanner {
    text: string,
}

function gofmtx_stringer_string(s: GoFmtStringer) -> string {
    return s.text
}

function gofmtx_gostringer_gostring(s: GoFmtGoStringer) -> string {
    return s.text
}

function gofmtx_state_flag(s: GoFmtState, c: integer) -> boolean {
    let ch = c as character
    let mutable i = 0
    while i < s.flags.length() {
        if s.flags[i] == ch then { return true }
        i += 1
    }
    return false
}

function gofmtx_state_width(s: GoFmtState) -> GoFmtIntOk {
    return GoFmtIntOk(value: s.width, ok: s.has_width)
}

function gofmtx_state_precision(s: GoFmtState) -> GoFmtIntOk {
    return GoFmtIntOk(value: s.precision, ok: s.has_precision)
}

function gofmtx_state_write(mutable s: GoFmtState, text: string) -> Result<integer, Error> {
    s.output = s.output + text
    return Result.ok(value: text.length())
}

function gofmtx_formatter_format(f: GoFmtFormatter, state: GoFmtState, verb: integer) -> string {
    let mutable text = f.text
    if state.has_precision and text.length() > state.precision then {
        text = text[from 0 until state.precision]
    }
    if state.has_width and text.length() < state.width then {
        let pad = strings.repeat(" ", state.width - text.length())
        if gofmtx_state_flag(state, 45) then {
            text = text + pad
        } else {
            text = pad + text
        }
    }
    return text
}

function gofmtx_format_string(state: GoFmtState, verb: integer) -> string {
    let mutable out = new_string_builder()
    out.append("%")
    out.append(state.flags)
    if state.has_width then { out.append(string(state.width)) }
    if state.has_precision then {
        out.append(".")
        out.append(string(state.precision))
    }
    out.append_char(verb as character)
    return out.to_string()
}

function gofmtx_to_integer(v: TemplateValue) -> integer {
    if v.kind == TMPL_INT then { return v.number }
    if v.kind == TMPL_FLOAT then { return v.real as integer }
    if v.kind == TMPL_BOOL then {
        if v.flag then { return 1 }
        return 0
    }
    if v.kind == TMPL_STRING then {
        when parse.integer(v.text, 0, true) is {
            Result.ok(value: n) => { return n }
            Result.error(problem: e) => { return 0 }
        }
    }
    return 0
}

function gofmtx_to_float(v: TemplateValue) -> float {
    if v.kind == TMPL_FLOAT then { return v.real }
    if v.kind == TMPL_INT then { return v.number as float }
    if v.kind == TMPL_STRING then {
        when parse.float(v.text, true) is {
            Result.ok(value: f) => { return f as float }
            Result.error(problem: e) => { return 0.0 }
        }
    }
    return 0.0
}

function gofmtx_format_verb(verb: character, arg: TemplateValue, width: integer, has_width: boolean, precision: integer, has_precision: boolean, left_align: boolean, zero_pad: boolean) -> string {
    let mutable text = ""
    let mutable is_numeric = false
    if verb == 's' or verb == 'v' then {
        text = gotmpl.value_string(arg)
        if has_precision and text.length() > precision then {
            text = text[from 0 until precision]
        }
    } else if verb == 'q' then {
        text = gostrconv.quote(gotmpl.value_string(arg))
    } else if verb == 'd' then {
        text = format.integer(gofmtx_to_integer(arg), 10)
        is_numeric = true
    } else if verb == 'x' then {
        text = format.integer(gofmtx_to_integer(arg), 16)
        is_numeric = true
    } else if verb == 'X' then {
        text = strings.to_upper(format.integer(gofmtx_to_integer(arg), 16))
        is_numeric = true
    } else if verb == 'o' then {
        text = format.integer(gofmtx_to_integer(arg), 8)
        is_numeric = true
    } else if verb == 'b' then {
        text = format.integer(gofmtx_to_integer(arg), 2)
        is_numeric = true
    } else if verb == 'c' then {
        let mutable sb = new_string_builder()
        sb.append_char(gofmtx_to_integer(arg) as character)
        text = sb.to_string()
    } else if verb == 't' then {
        if gotmpl.value_truth(arg) then { text = "true" } else { text = "false" }
    } else if verb == 'f' or verb == 'F' then {
        let mutable digits = precision
        if not has_precision then { digits = 6 }
        if digits < 0 then { digits = 6 }
        text = format.fixed(gofmtx_to_float(arg), digits)
        is_numeric = true
    } else if verb == 'e' or verb == 'E' then {
        let mutable digits = precision
        if not has_precision then { digits = 6 }
        if digits < 0 then { digits = 6 }
        text = format.scientific(gofmtx_to_float(arg), digits)
        if verb == 'E' then { text = strings.to_upper(text) }
        is_numeric = true
    } else if verb == 'g' or verb == 'G' then {
        text = gostrconv.format_float(gofmtx_to_float(arg), "g", precision, 64)
        if verb == 'G' then { text = strings.to_upper(text) }
        is_numeric = true
    } else {
        text = gotmpl.value_string(arg)
    }
    if has_width and text.length() < width then {
        let pad_len = width - text.length()
        if left_align then {
            text = text + strings.repeat(" ", pad_len)
        } else if zero_pad and is_numeric then {
            if text.length() > 0 and (text[0] == '-' or text[0] == '+') then {
                text = text[0 as integer] as string + strings.repeat("0", pad_len) + text[from 1 until text.length()]
            } else {
                text = strings.repeat("0", pad_len) + text
            }
        } else {
            text = strings.repeat(" ", pad_len) + text
        }
    }
    return text
}

function gofmtx_sprintf(format_text: string, args: [TemplateValue]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    let mutable arg_index = 0
    while i < format_text.length() {
        let ch = format_text[i]
        if ch != '%' then {
            out.append_char(ch)
            i += 1
        } else {
            i += 1
            if i >= format_text.length() then {
                out.append("%")
                i = format_text.length()
            } else if format_text[i] == '%' then {
                out.append_char('%')
                i += 1
            } else {
                let mutable left_align = false
                let mutable zero_pad = false
                let mutable parsing_flags = true
                while i < format_text.length() and parsing_flags {
                    let fc = format_text[i]
                    if fc == '-' then { left_align = true; i += 1 }
                    else if fc == '0' then { zero_pad = true; i += 1 }
                    else if fc == '+' or fc == ' ' or fc == '#' then { i += 1 }
                    else { parsing_flags = false }
                }
                let mutable has_width = false
                let mutable width = 0
                while i < format_text.length() and format_text[i] >= '0' and format_text[i] <= '9' {
                    has_width = true
                    width = width * 10 + ((format_text[i] as integer) - 48)
                    i += 1
                }
                let mutable has_precision = false
                let mutable precision = 0
                if i < format_text.length() and format_text[i] == '.' then {
                    has_precision = true
                    i += 1
                    while i < format_text.length() and format_text[i] >= '0' and format_text[i] <= '9' {
                        precision = precision * 10 + ((format_text[i] as integer) - 48)
                        i += 1
                    }
                }
                if i < format_text.length() then {
                    let verb = format_text[i]
                    i += 1
                    if arg_index < args.length() then {
                        let arg = args[arg_index]
                        arg_index += 1
                        out.append(gofmtx_format_verb(verb, arg, width, has_width, precision, has_precision, left_align, zero_pad))
                    } else {
                        out.append("%!")
                        out.append_char(verb)
                        out.append("(MISSING)")
                    }
                }
            }
        }
    }
    return out.to_string()
}

function gofmtx_sprint(args: [TemplateValue]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < args.length() {
        if i > 0 and args[i - 1].kind != TMPL_STRING and args[i].kind != TMPL_STRING then {
            out.append(" ")
        }
        out.append(gotmpl.value_string(args[i]))
        i += 1
    }
    return out.to_string()
}

function gofmtx_sprintln(args: [TemplateValue]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < args.length() {
        if i > 0 then { out.append(" ") }
        out.append(gotmpl.value_string(args[i]))
        i += 1
    }
    out.append("\n")
    return out.to_string()
}

function gofmtx_errorf(format_text: string, args: [TemplateValue]) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: gofmtx_sprintf(format_text, args))
}

function gofmtx_print(args: [TemplateValue]) -> integer {
    let text = gofmtx_sprint(args)
    print(text)
    return text.length()
}

function gofmtx_printf(format_text: string, args: [TemplateValue]) -> integer {
    let text = gofmtx_sprintf(format_text, args)
    print(text)
    return text.length()
}

function gofmtx_println(args: [TemplateValue]) -> integer {
    let text = gofmtx_sprint(args)
    print(text)
    return text.length() + 1
}

function gofmtx_fprint(mutable dst: StringBuilder, args: [TemplateValue]) -> integer {
    let text = gofmtx_sprint(args)
    dst.append(text)
    return text.length()
}

function gofmtx_fprintf(mutable dst: StringBuilder, format_text: string, args: [TemplateValue]) -> integer {
    let text = gofmtx_sprintf(format_text, args)
    dst.append(text)
    return text.length()
}

function gofmtx_fprintln(mutable dst: StringBuilder, args: [TemplateValue]) -> integer {
    let text = gofmtx_sprintln(args)
    dst.append(text)
    return text.length()
}

function gofmtx_append_text(mutable dst: [integer], text: string) -> [integer] {
    let mutable i = 0
    while i < text.length() {
        dst.push(text[i] as integer)
        i += 1
    }
    return dst
}

function gofmtx_append(dst: [integer], args: [TemplateValue]) -> [integer] {
    let mutable out = dst
    return gofmtx_append_text(out, gofmtx_sprint(args))
}

function gofmtx_appendf(dst: [integer], format_text: string, args: [TemplateValue]) -> [integer] {
    let mutable out = dst
    return gofmtx_append_text(out, gofmtx_sprintf(format_text, args))
}

function gofmtx_appendln(dst: [integer], args: [TemplateValue]) -> [integer] {
    let mutable out = dst
    return gofmtx_append_text(out, gofmtx_sprintln(args))
}

// --- Scanning ---

function gofmtx_scan_state_read(mutable s: GoFmtScanState, count: integer) -> string {
    if count <= 0 or s.pos >= s.input.length() then { return "" }
    let mutable take = count
    let remaining = s.input.length() - s.pos
    if take > remaining then { take = remaining }
    let text = s.input[from s.pos until s.pos + take]
    s.last_pos = s.pos
    s.pos += take
    s.width = take
    s.has_width = true
    return text
}

function gofmtx_scan_state_read_rune(mutable s: GoFmtScanState) -> Option<integer> {
    if s.pos >= s.input.length() then { return Option.none }
    let code = s.input[s.pos] as integer
    s.last_pos = s.pos
    s.pos += 1
    s.width = 1
    s.has_width = true
    return Option.some(value: code)
}

function gofmtx_scan_state_unread_rune(mutable s: GoFmtScanState) -> boolean {
    if s.pos <= s.last_pos then { return false }
    s.pos = s.last_pos
    return true
}

function gofmtx_scan_is_space(ch: character) -> boolean {
    return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == '\v' or ch == '\f'
}

function gofmtx_scan_state_skip_space(mutable s: GoFmtScanState) {
    while s.pos < s.input.length() and gofmtx_scan_is_space(s.input[s.pos]) {
        s.pos += 1
    }
}

function gofmtx_scan_state_token(mutable s: GoFmtScanState, skip_space: boolean, pred: function(integer) -> boolean) -> string {
    if skip_space then { gofmtx_scan_state_skip_space(s) }
    let start = s.pos
    while s.pos < s.input.length() and pred(s.input[s.pos] as integer) {
        s.pos += 1
    }
    s.width = s.pos - start
    s.has_width = true
    return s.input[from start until s.pos]
}

function gofmtx_scan_state_width(s: GoFmtScanState) -> GoFmtIntOk {
    return GoFmtIntOk(value: s.width, ok: s.has_width)
}

function gofmtx_token_pred_default(code: integer) -> boolean {
    let ch = code as character
    return not gofmtx_scan_is_space(ch)
}

function gofmtx_scanner_scan(scanner: GoFmtScanner, mutable state: GoFmtScanState, verb: integer) -> Result<integer, Error> {
    let token = gofmtx_scan_state_token(state, true, gofmtx_token_pred_default)
    if token.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: scan: unexpected EOF"))
    }
    let vch = verb as character
    if vch == 'd' or vch == 'v' then {
        when parse.integer(token, 0, false) is {
            Result.ok(value: n) => { return Result.ok(value: n) }
            Result.error(problem: e) => {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: expected integer, got " + gostrconv.quote(token)))
            }
        }
    } else if vch == 's' then {
        return Result.ok(value: token.length())
    } else if vch == 'f' then {
        when parse.float(token, false) is {
            Result.ok(value: f) => { return Result.ok(value: f as integer) }
            Result.error(problem: e) => {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: expected float, got " + gostrconv.quote(token)))
            }
        }
    }
    return Result.ok(value: token.length())
}

function gofmtx_scan_tokens(input: string) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < input.length() {
        while i < input.length() and gofmtx_scan_is_space(input[i]) {
            i += 1
        }
        let start = i
        while i < input.length() and not gofmtx_scan_is_space(input[i]) {
            i += 1
        }
        if i > start then {
            out.push(input[from start until i])
        }
    }
    return out
}

function gofmtx_convert_token(token: string, target: TemplateValue) -> Result<TemplateValue, Error> {
    if target.kind == TMPL_INT then {
        when parse.integer(token, 0, true) is {
            Result.ok(value: n) => { return Result.ok(value: gotmpl.int(n)) }
            Result.error(problem: e) => {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: expected integer, got " + gostrconv.quote(token)))
            }
        }
    }
    if target.kind == TMPL_FLOAT then {
        when parse.float(token, true) is {
            Result.ok(value: f) => { return Result.ok(value: gotmpl.float(f as float)) }
            Result.error(problem: e) => {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: expected float, got " + gostrconv.quote(token)))
            }
        }
    }
    if target.kind == TMPL_BOOL then {
        when gostrconv.parse_bool(token) is {
            Result.ok(value: b) => { return Result.ok(value: gotmpl.bool(b)) }
            Result.error(problem: e) => {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: expected bool, got " + gostrconv.quote(token)))
            }
        }
    }
    return Result.ok(value: gotmpl.string(token))
}

function gofmtx_sscan(input: string, targets: [TemplateValue]) -> Result<[TemplateValue], Error> {
    let tokens = gofmtx_scan_tokens(input)
    if tokens.length() < targets.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: unexpected EOF"))
    }
    let mutable out: [TemplateValue] = []
    let mutable i = 0
    while i < targets.length() {
        when gofmtx_convert_token(tokens[i], targets[i]) is {
            Result.ok(value: v) => { out.push(v) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    return Result.ok(value: out)
}

function gofmtx_sscanln(input: string, targets: [TemplateValue]) -> Result<[TemplateValue], Error> {
    return gofmtx_sscan(input, targets)
}

function gofmtx_sscanf_pred(kind: character, ch: character) -> boolean {
    let code = ch as integer
    if kind == 'd' then {
        return (code >= 48 and code <= 57) or ch == '+' or ch == '-' or ch == 'x' or ch == 'X' or (code >= 97 and code <= 102) or (code >= 65 and code <= 70)
    }
    if kind == 'f' or kind == 'e' or kind == 'g' then {
        return (code >= 48 and code <= 57) or ch == '+' or ch == '-' or ch == '.' or ch == 'e' or ch == 'E'
    }
    if kind == 't' then {
        return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
    }
    return not gofmtx_scan_is_space(ch)
}

function gofmtx_sscanf(input: string, format_text: string, targets: [TemplateValue]) -> Result<[TemplateValue], Error> {
    let mutable out: [TemplateValue] = []
    let mutable ip = 0
    let mutable fi = 0
    let mutable ai = 0
    while fi < format_text.length() {
        let fc = format_text[fi]
        if fc == '%' then {
            fi += 1
            if fi >= format_text.length() then {
                fi = format_text.length()
            } else if format_text[fi] == '%' then {
                fi += 1
                if ip < input.length() and input[ip] == '%' then { ip += 1 }
            } else {
                let verb = format_text[fi]
                fi += 1
                let mutable sstate = GoFmtScanState(input: input, pos: ip, last_pos: ip, width: 0, has_width: false)
                gofmtx_scan_state_skip_space(sstate)
                ip = sstate.pos
                let mutable pred_kind = 's'
                if verb == 'd' or verb == 'x' or verb == 'o' then {
                    pred_kind = 'd'
                } else if verb == 'f' or verb == 'e' or verb == 'g' then {
                    pred_kind = 'f'
                } else if verb == 't' then {
                    pred_kind = 't'
                }
                let pstate = GoFmtScanState(input: input, pos: ip, last_pos: ip, width: 0, has_width: false)
                let token = gofmtx_scan_state_token(pstate, false, function(code: integer) -> boolean { return gofmtx_sscanf_pred(pred_kind, code as character) })
                ip = pstate.pos
                if token.length() == 0 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: unexpected EOF"))
                }
                if ai >= targets.length() then {
                    return Result.ok(value: out)
                }
                let target = targets[ai]
                ai += 1
                if verb == 'd' or verb == 'x' or verb == 'o' or verb == 'v' then {
                    when parse.integer(token, 0, true) is {
                        Result.ok(value: n) => { out.push(gotmpl.int(n)) }
                        Result.error(problem: e) => {
                            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: expected integer, got " + gostrconv.quote(token)))
                        }
                    }
                } else if verb == 'f' or verb == 'e' or verb == 'g' then {
                    when parse.float(token, true) is {
                        Result.ok(value: f) => { out.push(gotmpl.float(f as float)) }
                        Result.error(problem: e) => {
                            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: expected float, got " + gostrconv.quote(token)))
                        }
                    }
                } else if verb == 't' then {
                    when gostrconv.parse_bool(token) is {
                        Result.ok(value: b) => { out.push(gotmpl.bool(b)) }
                        Result.error(problem: e) => {
                            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: expected bool, got " + gostrconv.quote(token)))
                        }
                    }
                } else {
                    out.push(gotmpl.string(token))
                }
            }
        } else if gofmtx_scan_is_space(fc) then {
            while ip < input.length() and gofmtx_scan_is_space(input[ip]) {
                ip += 1
            }
            fi += 1
        } else {
            if ip < input.length() and input[ip] == fc then {
                ip += 1
            } else {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fmt: input does not match format"))
            }
            fi += 1
        }
    }
    return Result.ok(value: out)
}

function gofmtx_fscan(input: string, targets: [TemplateValue]) -> Result<[TemplateValue], Error> {
    return gofmtx_sscan(input, targets)
}

function gofmtx_fscanf(input: string, format_text: string, targets: [TemplateValue]) -> Result<[TemplateValue], Error> {
    return gofmtx_sscanf(input, format_text, targets)
}

function gofmtx_fscanln(input: string, targets: [TemplateValue]) -> Result<[TemplateValue], Error> {
    return gofmtx_sscanln(input, targets)
}

function gofmtx_scan(input: string, targets: [TemplateValue]) -> Result<[TemplateValue], Error> {
    return gofmtx_sscan(input, targets)
}

function gofmtx_scanf(input: string, format_text: string, targets: [TemplateValue]) -> Result<[TemplateValue], Error> {
    return gofmtx_sscanf(input, format_text, targets)
}

function gofmtx_scanln(input: string, targets: [TemplateValue]) -> Result<[TemplateValue], Error> {
    return gofmtx_sscanln(input, targets)
}

// --- go/format.Source ---

// gofmtx_source formats Go source text held in a Bytes buffer using the
// X Go parser and printer (canonical indentation/token spacing for the
// supported Go grammar subset).  Unsupported or invalid syntax yields an
// error instead of silently returning unchanged input.
function gofmtx_source(src: Bytes) -> Result<Bytes, Error> {
    let mutable text = ""
    when bytes.to_string(src) is {
        Result.ok(value: s) => { text = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let parsed = goparser.parse_file(0, "", text, goparser.PARSECOMMENTS)
    let mutable file_node = GoAstFile(Doc: Option.none, Package: 0, Name: GoIdent(NamePos: 0, Name: "", Obj: Option.none), Decls: [], FileStart: 0, FileEnd: 0, Scope: Option.none, Imports: [], Unresolved: [], Comments: [], GoVersion: "")
    when parsed is {
        Result.ok(value: f) => { file_node = f }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let formatted = goprinter.print(GoAstNode.node_file(value: file_node))
    return Result.ok(value: bytes.from_string(formatted))
}
