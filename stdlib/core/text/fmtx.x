// X standard library: formatting framework helpers (module fmtx)
//
// Implements the observable parts of Rust's core::fmt: FormattingOptions and
// Formatter (with a shared mutable output buffer), padding/integral writing,
// DebugList/DebugSet/DebugTuple/DebugStruct/DebugMap builders, and Display/
// Debug/Binary/Octal/Hex/Exp formatting helpers built on format/strings.

module fmtx

import format
import strings

choice Alignment {
    left,
    right,
    center,
    unknown,
}

choice DebugAsHex {
    lower,
    upper,
}

record FormattingOptions {
    width: integer,
    precision: integer,
    align: Alignment,
    fill: character,
    alternate: boolean,
    sign_plus: boolean,
    sign_minus: boolean,
    zero_pad: boolean,
    debug_as_hex: DebugAsHex,
}

record Formatter {
    buffer: [string],
    options: FormattingOptions,
}

record DebugList {
    items: [string],
    non_exhaustive: boolean,
}

record DebugSet {
    items: [string],
    non_exhaustive: boolean,
}

record DebugTuple {
    fields: [string],
    non_exhaustive: boolean,
}

record DebugStruct {
    name: string,
    fields: [string],
    non_exhaustive: boolean,
}

record DebugMap {
    keys: [string],
    values: [string],
    non_exhaustive: boolean,
}

function fmtx_options_new() -> FormattingOptions {
    return FormattingOptions(
        width: 0, precision: -1, align: Alignment.left, fill: ' ',
        alternate: false, sign_plus: false, sign_minus: false,
        zero_pad: false, debug_as_hex: DebugAsHex.lower)
}

function fmtx_options_width(o: FormattingOptions, value: integer) -> FormattingOptions {
    return FormattingOptions(width: value, precision: o.precision, align: o.align, fill: o.fill,
        alternate: o.alternate, sign_plus: o.sign_plus, sign_minus: o.sign_minus,
        zero_pad: o.zero_pad, debug_as_hex: o.debug_as_hex)
}

function fmtx_options_precision(o: FormattingOptions, value: integer) -> FormattingOptions {
    return FormattingOptions(width: o.width, precision: value, align: o.align, fill: o.fill,
        alternate: o.alternate, sign_plus: o.sign_plus, sign_minus: o.sign_minus,
        zero_pad: o.zero_pad, debug_as_hex: o.debug_as_hex)
}

function fmtx_options_align(o: FormattingOptions, value: Alignment) -> FormattingOptions {
    return FormattingOptions(width: o.width, precision: o.precision, align: value, fill: o.fill,
        alternate: o.alternate, sign_plus: o.sign_plus, sign_minus: o.sign_minus,
        zero_pad: o.zero_pad, debug_as_hex: o.debug_as_hex)
}

function fmtx_options_fill(o: FormattingOptions, value: character) -> FormattingOptions {
    return FormattingOptions(width: o.width, precision: o.precision, align: o.align, fill: value,
        alternate: o.alternate, sign_plus: o.sign_plus, sign_minus: o.sign_minus,
        zero_pad: o.zero_pad, debug_as_hex: o.debug_as_hex)
}

function fmtx_options_alternate(o: FormattingOptions, value: boolean) -> FormattingOptions {
    return FormattingOptions(width: o.width, precision: o.precision, align: o.align, fill: o.fill,
        alternate: value, sign_plus: o.sign_plus, sign_minus: o.sign_minus,
        zero_pad: o.zero_pad, debug_as_hex: o.debug_as_hex)
}

function fmtx_options_sign_aware_zero_pad(o: FormattingOptions, value: boolean) -> FormattingOptions {
    return FormattingOptions(width: o.width, precision: o.precision, align: o.align, fill: o.fill,
        alternate: o.alternate, sign_plus: o.sign_plus, sign_minus: o.sign_minus,
        zero_pad: value, debug_as_hex: o.debug_as_hex)
}

function fmtx_options_debug_as_hex(o: FormattingOptions, value: DebugAsHex) -> FormattingOptions {
    return FormattingOptions(width: o.width, precision: o.precision, align: o.align, fill: o.fill,
        alternate: o.alternate, sign_plus: o.sign_plus, sign_minus: o.sign_minus,
        zero_pad: o.zero_pad, debug_as_hex: value)
}

function fmtx_options_sign(o: FormattingOptions, plus: boolean, minus: boolean) -> FormattingOptions {
    return FormattingOptions(width: o.width, precision: o.precision, align: o.align, fill: o.fill,
        alternate: o.alternate, sign_plus: plus, sign_minus: minus,
        zero_pad: o.zero_pad, debug_as_hex: o.debug_as_hex)
}

function fmtx_options_get_width(o: FormattingOptions) -> integer { return o.width }
function fmtx_options_get_precision(o: FormattingOptions) -> integer { return o.precision }
function fmtx_options_get_align(o: FormattingOptions) -> Alignment { return o.align }
function fmtx_options_get_fill(o: FormattingOptions) -> character { return o.fill }
function fmtx_options_get_alternate(o: FormattingOptions) -> boolean { return o.alternate }
function fmtx_options_get_sign_aware_zero_pad(o: FormattingOptions) -> boolean { return o.zero_pad }
function fmtx_options_get_debug_as_hex(o: FormattingOptions) -> DebugAsHex { return o.debug_as_hex }
function fmtx_options_get_sign(o: FormattingOptions) -> string {
    if o.sign_plus then { return "+" }
    if o.sign_minus then { return "-" }
    return ""
}

function fmtx_options_create_formatter(o: FormattingOptions) -> Formatter {
    let mutable buffer: [string] = [""]
    return Formatter(buffer: buffer, options: o)
}

function fmtx_formatter_new() -> Formatter {
    return fmtx_options_create_formatter(fmtx_options_new())
}

function fmtx_formatter_options(f: Formatter) -> FormattingOptions {
    return f.options
}

function fmtx_formatter_with_options(o: FormattingOptions) -> Formatter {
    return fmtx_options_create_formatter(o)
}

function fmtx_formatter_align(f: Formatter) -> Alignment { return f.options.align }
function fmtx_formatter_alternate(f: Formatter) -> boolean { return f.options.alternate }
function fmtx_formatter_fill(f: Formatter) -> character { return f.options.fill }
function fmtx_formatter_precision(f: Formatter) -> integer { return f.options.precision }
function fmtx_formatter_sign(f: Formatter) -> string { return fmtx_options_get_sign(f.options) }
function fmtx_formatter_sign_minus(f: Formatter) -> boolean { return f.options.sign_minus }
function fmtx_formatter_sign_plus(f: Formatter) -> boolean { return f.options.sign_plus }
function fmtx_formatter_sign_aware_zero_pad(f: Formatter) -> boolean { return f.options.zero_pad }
function fmtx_formatter_width(f: Formatter) -> integer { return f.options.width }

function fmtx_formatter_contents(f: Formatter) -> string {
    return f.buffer[0]
}

function fmtx_write_str(f: Formatter, text: string) {
    let mutable buf = f.buffer
    buf[0] = buf[0] + text
}

function fmtx_write_fmt(f: Formatter, text: string) {
    fmtx_write_str(f, text)
}

function fmtx_pad_string(text: string, width: integer, align: Alignment, fill: character) -> string {
    let length = text.length()
    if width <= length then { return text }
    let pad_count = width - length
    let mutable pad = ""
    let mutable i = 0
    while i < pad_count {
        pad = pad + (fill as string)
        i = i + 1
    }
    when align is {
        Alignment.right => { return pad + text }
        Alignment.center => {
            let left = pad_count / 2
            let mutable lpad = ""
            let mutable rpad = ""
            let mutable k = 0
            while k < left {
                lpad = lpad + (fill as string)
                k = k + 1
            }
            while k < pad_count {
                rpad = rpad + (fill as string)
                k = k + 1
            }
            return lpad + text + rpad
        }
        Alignment.left => { return text + pad }
        Alignment.unknown => { return text + pad }
    }
}

function fmtx_pad(f: Formatter, text: string, width: integer, align: Alignment, fill: character) {
    fmtx_write_str(f, fmtx_pad_string(text, width, align, fill))
}

// Display padding for a signed integer handled by fmtx_pad_integral uses the
// sign "=" alignment rule for zero padding: the sign and prefix precede the
// padded digits (Rust {:+08} => "+0000042").
function fmtx_pad_integral(f: Formatter, negative: boolean, prefix: string, digits: string) {
    let mutable sign = ""
    if negative then { sign = "-" } else if f.options.sign_plus then { sign = "+" }
    let body = sign + prefix + digits
    let fill = f.options.fill
    let width = f.options.width
    if f.options.zero_pad then {
        let mutable zeros = ""
        let mutable i = body.length()
        while i < width {
            zeros = zeros + "0"
            i = i + 1
        }
        fmtx_write_str(f, sign + prefix + zeros + digits)
    } else {
        let align = f.options.align
        let pad_count = width - body.length()
        if pad_count <= 0 then {
            fmtx_write_str(f, body)
        } else if align == Alignment.left or align == Alignment.unknown then {
            fmtx_write_str(f, body + fmtx_repeat_char(fill, pad_count))
        } else if align == Alignment.right then {
            fmtx_write_str(f, fmtx_repeat_char(fill, pad_count) + body)
        } else {
            // Sign-aware center: left pad with fill, except when the fill is
            // '0' Rust places the sign first.
            let left = pad_count / 2
            let right = pad_count - left
            if fill == '0' then {
                fmtx_write_str(f, sign + prefix + fmtx_repeat_char(fill, left) + digits + fmtx_repeat_char(fill, right))
            } else {
                fmtx_write_str(f, fmtx_repeat_char(fill, left) + body + fmtx_repeat_char(fill, right))
            }
        }
    }
}

function fmtx_repeat_char(fill: character, count: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < count {
        out.append_char(fill)
        i = i + 1
    }
    return out.to_string()
}

// ---- Debug builders ----

function fmtx_debuglist_new() -> DebugList {
    let mutable items: [string] = []
    return DebugList(items: items, non_exhaustive: false)
}

function fmtx_debuglist_entry(list: DebugList, text: string) {
    let mutable items = list.items
    items.push(text)
}

function fmtx_debuglist_entry_with(list: DebugList, text: string) {
    fmtx_debuglist_entry(list, text)
}

function fmtx_debuglist_entries(list: DebugList, texts: [string]) {
    let mutable i = 0
    while i < texts.length() {
        fmtx_debuglist_entry(list, texts[i])
        i = i + 1
    }
}

function fmtx_debuglist_finish(list: DebugList) -> string {
    return "[" + strings.join(list.items, ", ") + "]"
}

function fmtx_debuglist_finish_non_exhaustive(list: DebugList) -> string {
    if list.items.length() == 0 then { return "[..]" }
    return "[" + strings.join(list.items, ", ") + ", ..]"
}

function fmtx_debugset_new() -> DebugSet {
    let mutable items: [string] = []
    return DebugSet(items: items, non_exhaustive: false)
}

function fmtx_debugset_entry(set: DebugSet, text: string) {
    let mutable items = set.items
    items.push(text)
}

function fmtx_debugset_entry_with(set: DebugSet, text: string) {
    fmtx_debugset_entry(set, text)
}

function fmtx_debugset_entries(set: DebugSet, texts: [string]) {
    let mutable i = 0
    while i < texts.length() {
        fmtx_debugset_entry(set, texts[i])
        i = i + 1
    }
}

function fmtx_debugset_finish(set: DebugSet) -> string {
    return "{{" + strings.join(set.items, ", ") + "}}"
}

function fmtx_debugset_finish_non_exhaustive(set: DebugSet) -> string {
    if set.items.length() == 0 then { return "{{..}}" }
    return "{{" + strings.join(set.items, ", ") + ", ..}}"
}

function fmtx_debugtuple_new() -> DebugTuple {
    let mutable fields: [string] = []
    return DebugTuple(fields: fields, non_exhaustive: false)
}

function fmtx_debugtuple_field(tuple: DebugTuple, text: string) {
    let mutable fields = tuple.fields
    fields.push(text)
}

function fmtx_debugtuple_field_with(tuple: DebugTuple, text: string) {
    fmtx_debugtuple_field(tuple, text)
}

function fmtx_debugtuple_finish(tuple: DebugTuple) -> string {
    if tuple.fields.length() == 1 then { return "(" + tuple.fields[0] + ",)" }
    return "(" + strings.join(tuple.fields, ", ") + ")"
}

function fmtx_debugtuple_finish_non_exhaustive(tuple: DebugTuple) -> string {
    if tuple.fields.length() == 0 then { return "(..)" }
    return "(" + strings.join(tuple.fields, ", ") + ", ..)"
}

function fmtx_debugstruct_new(name: string) -> DebugStruct {
    let mutable fields: [string] = []
    return DebugStruct(name: name, fields: fields, non_exhaustive: false)
}

function fmtx_debugstruct_field(struct: DebugStruct, name: string, text: string) {
    let mutable fields = struct.fields
    fields.push(name + ": " + text)
}

function fmtx_debugstruct_field_with(struct: DebugStruct, name: string, text: string) {
    fmtx_debugstruct_field(struct, name, text)
}

function fmtx_debugstruct_finish(struct: DebugStruct) -> string {
    return struct.name + " {{ " + strings.join(struct.fields, ", ") + " }}"
}

function fmtx_debugstruct_finish_non_exhaustive(struct: DebugStruct) -> string {
    if struct.fields.length() == 0 then { return struct.name + " {{ .. }}" }
    return struct.name + " {{ " + strings.join(struct.fields, ", ") + ", .. }}"
}

function fmtx_debugmap_new() -> DebugMap {
    let mutable keys: [string] = []
    let mutable values: [string] = []
    return DebugMap(keys: keys, values: values, non_exhaustive: false)
}

function fmtx_debugmap_key(map: DebugMap, key: string) {
    let mutable keys = map.keys
    keys.push(key)
}

function fmtx_debugmap_key_with(map: DebugMap, key: string) {
    fmtx_debugmap_key(map, key)
}

function fmtx_debugmap_value(map: DebugMap, value: string) {
    let mutable values = map.values
    values.push(value)
}

function fmtx_debugmap_value_with(map: DebugMap, value: string) {
    fmtx_debugmap_value(map, value)
}

function fmtx_debugmap_entry(map: DebugMap, key: string, value: string) {
    fmtx_debugmap_key(map, key)
    fmtx_debugmap_value(map, value)
}

function fmtx_debugmap_finish(map: DebugMap) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < map.keys.length() and i < map.values.length() {
        parts.push(map.keys[i] + ": " + map.values[i])
        i = i + 1
    }
    return "{{" + strings.join(parts, ", ") + "}}"
}

function fmtx_debugmap_finish_non_exhaustive(map: DebugMap) -> string {
    let body = fmtx_debugmap_finish(map)
    if body == "{{}}" then { return "{{..}}" }
    return body[from 0 until body.length() - 1] + ", ..}}"
}

// ---- format trait helpers ----

function fmtx_display_integer(value: integer) -> string {
    return format.integer(value)
}

function fmtx_display_float(value: float) -> string {
    return strings.fixed(value, 6)
}

// Rust Debug text formatting escapes the same characters as string literal
// debug output: quote, backslash, and control characters.
function fmtx_debug_text(value: string) -> string {
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable index = 0
    while index < value.length() {
        let ch = value[index]
        let code = ch as integer
        if ch == '"' then {
            out.append("\\\"")
        } else if ch == '\\' then {
            out.append("\\\\")
        } else if ch == '\n' then {
            out.append("\\n")
        } else if ch == '\r' then {
            out.append("\\r")
        } else if ch == '\t' then {
            out.append("\\t")
        } else if code < 32 then {
            out.append("\\u{{")
            let hex = "0123456789abcdef"
            let mutable started = false
            let mutable shift = 12
            while shift >= 0 {
                let digit = (code >> shift) & 15
                if digit != 0 or started or shift == 0 then {
                    out.append_char(hex[digit])
                    started = true
                }
                shift -= 4
            }
            out.append_char('}')
        } else {
            out.append_char(ch)
        }
        index += 1
    }
    out.append_char('"')
    return out.to_string()
}

function fmtx_binary(value: integer) -> string {
    return format.integer(value, 2)
}

function fmtx_octal(value: integer) -> string {
    return format.integer(value, 8)
}

function fmtx_lower_hex(value: integer) -> string {
    return format.integer(value, 16)
}

function fmtx_upper_hex(value: integer) -> string {
    return strings.to_upper(format.integer(value, 16))
}

function fmtx_lower_exp(value: float, digits: integer) -> string {
    return strings.to_lower(format.scientific(value, digits))
}

function fmtx_upper_exp(value: float, digits: integer) -> string {
    return strings.to_upper(format.scientific(value, digits))
}

function fmtx_arguments_from_str(text: string) -> string {
    return text
}

function fmtx_arguments_as_str(text: string) -> string {
    return text
}
