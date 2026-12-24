// X standard library: ZON dynamic parsing/formatting operations (module zzonalg)
// ZON values are represented dynamically as JsonValue; typed Zig comptime
// lowering is outside X's runtime model.  ZOIR decoding reports an explicit
// unsupported error because it requires compile-time type metadata.

module zzonalg

import errors
import json
import zigast
import strings

record ZzonParser {
    source: string,
    tokens: [ZigToken],
    index: integer,
}

record ZzonDiagnostic {
    path: string,
    line: integer,
    column: integer,
    message: string,
}

function zzonalg_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function zzonalg_tok(p: ZzonParser) -> ZigToken {
    if p.index >= p.tokens.length() then {
        return ZigToken(tag: "eof", start: p.source.length(), end: p.source.length())
    }
    return p.tokens[p.index]
}
function zzonalg_text(p: ZzonParser) -> string {
    return zigast.token_slice(p.source, zzonalg_tok(p))
}
function zzonalg_advance(mutable p: ZzonParser) {
    if p.index < p.tokens.length() then { p.index = p.index + 1 }
}
function zzonalg_is_tag(p: ZzonParser, tag: string) -> boolean {
    return zzonalg_tok(p).tag == tag
}

function zzonalg_decode_string(raw: string) -> string {
    let mutable out = new_string_builder()
    let n = raw.length()
    if n < 2 then { return raw }
    let mutable i = 1
    while i < n - 1 {
        let ch = raw[i]
        let code = ch as integer
        if code == 92 and i + 1 < n - 1 then {
            i = i + 1
            let esc = raw[i] as integer
            if esc == 110 then { out.append_char('\n') }
            else if esc == 114 then { out.append_char('\r') }
            else if esc == 116 then { out.append_char('\t') }
            else if esc == 92 then { out.append_char('\\') }
            else if esc == 34 then { out.append_char('"') }
            else if esc == 39 then { out.append_char('\'') }
            else if esc == 48 then { out.append_char('\0') }
            else if esc == 120 and i + 2 < n - 1 then {
                let mutable mut_value = 0
                let mutable k = 0
                while k < 2 {
                    i = i + 1
                    let digit = raw[i] as integer
                    let mutable mut_d = 0
                    if digit >= 48 and digit <= 57 then { mut_d = digit - 48 }
                    else if digit >= 97 and digit <= 102 then { mut_d = digit - 87 }
                    else if digit >= 65 and digit <= 70 then { mut_d = digit - 55 }
                    mut_value = mut_value * 16 + mut_d
                    k = k + 1
                }
                out.append_char(mut_value as character)
            }
            else { out.append_char(esc as character) }
        } else {
            out.append_char(ch)
        }
        i = i + 1
    }
    return out.to_string()
}

function zzonalg_parse_string(mutable p: ZzonParser) -> Result<JsonValue, Error> {
    let t = zzonalg_tok(p)
    if t.tag != "string_literal" then {
        return Result.error(problem: zzonalg_error("expected string literal"))
    }
    let raw = zigast.token_slice(p.source, t)
    zzonalg_advance(p)
    return Result.ok(value: JsonValue.json_string(value: zzonalg_decode_string(raw)))
}

function zzonalg_parse_multiline(mutable p: ZzonParser) -> Result<JsonValue, Error> {
    let mutable out = new_string_builder()
    let mutable mut_first = true
    let mutable mut_go = true
    while mut_go and zzonalg_is_tag(p, "multiline_string_literal_line") {
        let raw = zzonalg_text(p)
        if not mut_first then { out.append_char('\n') }
        mut_first = false
        if raw.length() >= 2 then { out.append_string(raw[from 2 until raw.length()]) }
        zzonalg_advance(p)
        if zzonalg_is_tag(p, "multiline_string_literal_line") then { let ignored = 0 }
        else { mut_go = false }
    }
    return Result.ok(value: JsonValue.json_string(value: out.to_string()))
}

function zzonalg_parse_number(mutable p: ZzonParser) -> Result<JsonValue, Error> {
    let mutable text = ""
    if zzonalg_is_tag(p, "minus") or zzonalg_is_tag(p, "plus") then {
        text = zzonalg_text(p)
        zzonalg_advance(p)
    }
    if not zzonalg_is_tag(p, "number_literal") then {
        return Result.error(problem: zzonalg_error("expected number literal"))
    }
    text = text + zzonalg_text(p)
    zzonalg_advance(p)
    if zzonalg_is_tag(p, "period") and p.index + 1 < p.tokens.length() and p.tokens[p.index + 1].tag == "identifier" and false then {
        let ignored = 0
    }
    return Result.ok(value: JsonValue.json_number(value: JsonNumber(text: text)))
}

function zzonalg_parse_field_name(mutable p: ZzonParser) -> Result<string, Error> {
    if zzonalg_is_tag(p, "period") then { zzonalg_advance(p) }
    let t = zzonalg_tok(p)
    if t.tag == "string_literal" then {
        let name = zzonalg_decode_string(zigast.token_slice(p.source, t))
        zzonalg_advance(p)
        return Result.ok(value: name)
    }
    if t.tag == "identifier" then {
        let name = zzonalg_text(p)
        zzonalg_advance(p)
        return Result.ok(value: name)
    }
    return Result.error(problem: zzonalg_error("expected ZON field name"))
}

function zzonalg_parse_container(mutable p: ZzonParser) -> Result<JsonValue, Error> {
    if zzonalg_is_tag(p, "period") then { zzonalg_advance(p) }
    if not zzonalg_is_tag(p, "l_brace") then {
        return Result.error(problem: zzonalg_error("expected opening brace"))
    }
    zzonalg_advance(p)
    if zzonalg_is_tag(p, "r_brace") then {
        zzonalg_advance(p)
        let empty: [JsonValue] = []
        return Result.ok(value: JsonValue.json_array(items: empty))
    }
    let mutable mut_is_struct = false
    if zzonalg_is_tag(p, "period") then {
        if p.index + 2 < p.tokens.length() then {
            let t1 = p.tokens[p.index + 1].tag
            let t2 = p.tokens[p.index + 2].tag
            if (t1 == "identifier" or t1 == "string_literal") and t2 == "equal" then { mut_is_struct = true }
        }
    } else if zzonalg_is_tag(p, "identifier") and p.index + 1 < p.tokens.length() and p.tokens[p.index + 1].tag == "equal" then {
        mut_is_struct = true
    }
    if mut_is_struct then {
        let mutable mut_fields: [JsonField] = []
        let mutable mut_go = true
        while mut_go {
            let name_res = zzonalg_parse_field_name(p)
            let mutable mut_name = ""
            when name_res is {
                Result.ok(value: name) => { mut_name = name }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if not zzonalg_is_tag(p, "equal") then {
                return Result.error(problem: zzonalg_error("expected equals in ZON struct field"))
            }
            zzonalg_advance(p)
            let value_res = zzonalg_parse_value(p)
            let mutable mut_value = JsonValue.json_null
            when value_res is {
                Result.ok(value: value) => { mut_value = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            mut_fields.push(JsonField(name: mut_name, value: mut_value))
            if zzonalg_is_tag(p, "comma") then {
                zzonalg_advance(p)
                if zzonalg_is_tag(p, "r_brace") then { mut_go = false }
            } else { mut_go = false }
        }
        if not zzonalg_is_tag(p, "r_brace") then {
            return Result.error(problem: zzonalg_error("expected closing brace"))
        }
        zzonalg_advance(p)
        return Result.ok(value: JsonValue.json_object(fields: mut_fields))
    }
    let mutable mut_items: [JsonValue] = []
    let mutable mut_go2 = true
    while mut_go2 {
        let value_res = zzonalg_parse_value(p)
        when value_res is {
            Result.ok(value: value) => { mut_items.push(value) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if zzonalg_is_tag(p, "comma") then {
            zzonalg_advance(p)
            if zzonalg_is_tag(p, "r_brace") then { mut_go2 = false }
        } else { mut_go2 = false }
    }
    if not zzonalg_is_tag(p, "r_brace") then {
        return Result.error(problem: zzonalg_error("expected closing brace"))
    }
    zzonalg_advance(p)
    return Result.ok(value: JsonValue.json_array(items: mut_items))
}

function zzonalg_parse_value(mutable p: ZzonParser) -> Result<JsonValue, Error> {
    let t = zzonalg_tok(p)
    if t.tag == "eof" then { return Result.error(problem: zzonalg_error("unexpected end of ZON input")) }
    if t.tag == "l_brace" then { return zzonalg_parse_container(p) }
    if t.tag == "period" then {
        if p.index + 1 < p.tokens.length() and p.tokens[p.index + 1].tag == "l_brace" then {
            return zzonalg_parse_container(p)
        }
        let name_res = zzonalg_parse_field_name(p)
        when name_res is {
            Result.ok(value: name) => { return Result.ok(value: JsonValue.json_string(value: name)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if t.tag == "string_literal" then { return zzonalg_parse_string(p) }
    if t.tag == "char_literal" then {
        let raw = zigast.token_slice(p.source, t)
        zzonalg_advance(p)
        let decoded = zzonalg_decode_string("\"" + raw[from 1 until raw.length() - 1] + "\"")
        return Result.ok(value: JsonValue.json_string(value: decoded))
    }
    if t.tag == "multiline_string_literal_line" then { return zzonalg_parse_multiline(p) }
    if t.tag == "number_literal" or t.tag == "minus" or t.tag == "plus" then { return zzonalg_parse_number(p) }
    if t.tag == "identifier" or t.tag == "keyword_null" or t.tag == "keyword_true" or t.tag == "keyword_false" then {
        let text = zzonalg_text(p)
        zzonalg_advance(p)
        if text == "null" then { return Result.ok(value: JsonValue.json_null) }
        if text == "true" then { return Result.ok(value: JsonValue.json_boolean(value: true)) }
        if text == "false" then { return Result.ok(value: JsonValue.json_boolean(value: false)) }
        if text == "nan" or text == "inf" then {
            return Result.ok(value: JsonValue.json_number(value: JsonNumber(text: text)))
        }
        return Result.ok(value: JsonValue.json_string(value: text))
    }
    return Result.error(problem: zzonalg_error("unexpected token in ZON input"))
}

function zzonalg_parse_text(text: string) -> Result<JsonValue, Error> {
    let tokens = zigast.tokenize(text)
    let mutable p = ZzonParser(source: text, tokens: tokens, index: 0)
    let res = zzonalg_parse_value(p)
    when res is {
        Result.ok(value: value) => {
            if zzonalg_tok(p).tag != "eof" then {
                return Result.error(problem: zzonalg_error("trailing tokens after ZON value"))
            }
            return Result.ok(value: value)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function zzonalg_from_slice(text: string) -> Result<JsonValue, Error> {
    return zzonalg_parse_text(text)
}
function zzonalg_from_slice_no_alloc(text: string) -> Result<JsonValue, Error> {
    return zzonalg_parse_text(text)
}

function zzonalg_merge_objects(existing: JsonValue, parsed: JsonValue) -> JsonValue {
    when existing is {
        JsonValue.json_object(fields: old_fields) => {
            when parsed is {
                JsonValue.json_object(fields: new_fields) => {
                    let mutable mut_out: [JsonField] = []
                    let mutable i = 0
                    while i < old_fields.length() {
                        let mutable mut_name = old_fields[i].name
                        let mutable mut_found = false
                        let mutable merged_value = old_fields[i].value
                        let mutable j = 0
                        while j < new_fields.length() {
                            if new_fields[j].name == mut_name then {
                                merged_value = new_fields[j].value
                                mut_found = true
                            }
                            j = j + 1
                        }
                        mut_out.push(JsonField(name: mut_name, value: merged_value))
                        i = i + 1
                    }
                    let mutable k = 0
                    while k < new_fields.length() {
                        let mutable mut_name2 = new_fields[k].name
                        let mutable mut_present = false
                        let mutable q = 0
                        while q < old_fields.length() {
                            if old_fields[q].name == mut_name2 then { mut_present = true }
                            q = q + 1
                        }
                        if not mut_present then { mut_out.push(new_fields[k]) }
                        k = k + 1
                    }
                    return JsonValue.json_object(fields: mut_out)
                }
                JsonValue.json_null => { return existing }
                JsonValue.json_boolean(value: b) => { return existing }
                JsonValue.json_number(value: n) => { return existing }
                JsonValue.json_string(value: s) => { return existing }
                JsonValue.json_array(items: a) => { return existing }
            }
        }
        JsonValue.json_null => { return parsed }
        JsonValue.json_boolean(value: b) => { return parsed }
        JsonValue.json_number(value: n) => { return parsed }
        JsonValue.json_string(value: s) => { return parsed }
        JsonValue.json_array(items: a) => { return parsed }
    }
    return parsed
}

function zzonalg_update_from_slice(text: string, existing: JsonValue) -> Result<JsonValue, Error> {
    let parsed = zzonalg_parse_text(text)
    when parsed is {
        Result.ok(value: value) => { return Result.ok(value: zzonalg_merge_objects(existing, value)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}
function zzonalg_update_from_slice_no_alloc(text: string, existing: JsonValue) -> Result<JsonValue, Error> {
    return zzonalg_update_from_slice(text, existing)
}

function zzonalg_from_zoir(payload: string) -> Result<JsonValue, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "ZON fromZoir requires compile-time Zig type metadata and a ZOIR runtime decoder, which X does not model"))
}
function zzonalg_from_zoir_no_alloc(payload: string) -> Result<JsonValue, Error> {
    return zzonalg_from_zoir(payload)
}
function zzonalg_update_from_zoir(payload: string, existing: JsonValue) -> Result<JsonValue, Error> {
    return zzonalg_from_zoir(payload)
}
function zzonalg_update_from_zoir_no_alloc(payload: string, existing: JsonValue) -> Result<JsonValue, Error> {
    return zzonalg_from_zoir(payload)
}

function zzonalg_formatter_format(value: JsonValue) -> string {
    return json.stringify(value)
}

function zzonalg_diag_formatter_format(path: string, message: string) -> string {
    return path + ":1:1: error: " + message
}
function zzonalg_format_diagnostics(path: string, diagnostics: [ZzonDiagnostic]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < diagnostics.length() {
        if i > 0 then { out.append_char('\n') }
        out.append_string(diagnostics[i].path)
        out.append_char(':')
        out.append_string(string(diagnostics[i].line))
        out.append_char(':')
        out.append_string(string(diagnostics[i].column))
        out.append_string(": error: ")
        out.append_string(diagnostics[i].message)
        i = i + 1
    }
    return out.to_string()
}
