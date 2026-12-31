// X standard library: streaming format-string parser and argument-state helpers
// matching std.fmt.Parser / std.fmt.ArgState (module zfmtalg).

module zfmtalg

import errors

record ZigFmtParser {
    bytes: string,
    index: integer,
}

record ZigFmtArgState {
    next_arg: integer,
    used_args: integer,
    // Indices >= 64 that have been marked used, stored sparsely so arbitrary
    // argument indices work without allocating a full bitset.
    used_high: [integer],
    args_len: integer,
}

record ZigFmtSpecifier {
    kind: string,
    name: string,
    number: integer,
}

function zfmtalg_parser_new(text: string) -> ZigFmtParser {
    return ZigFmtParser(bytes: text, index: 0)
}
function zfmtalg_parser_peek(p: ZigFmtParser, offset: integer) -> Option<integer> {
    let pos = p.index + offset
    if pos < 0 or pos >= p.bytes.length() then { return Option.none }
    return Option.some(value: p.bytes[from pos until pos + 1][0] as integer)
}
function zfmtalg_parser_maybe(p: ZigFmtParser, byte: integer) -> (boolean, ZigFmtParser) {
    when zfmtalg_parser_peek(p, 0) is {
        Option.some(value: got) => {
            if got == byte then {
                return (true, ZigFmtParser(bytes: p.bytes, index: p.index + 1))
            }
        }
        Option.none => { let ignored = 0 }
    }
    return (false, p)
}
function zfmtalg_parser_number(p: ZigFmtParser) -> (Option<integer>, ZigFmtParser) {
    let mutable result = 0
    let mutable mut_have = false
    let mutable mut_cur = p
    let mutable mut_go = true
    while mut_go {
        when zfmtalg_parser_peek(mut_cur, 0) is {
            Option.some(value: byte) => {
                if byte >= 48 and byte <= 57 then {
                    if not mut_have then { result = 0 }
                    mut_have = true
                    result = result * 10 + (byte - 48)
                    mut_cur = ZigFmtParser(bytes: mut_cur.bytes, index: mut_cur.index + 1)
                } else { mut_go = false }
            }
            Option.none => { mut_go = false }
        }
    }
    if mut_have then { return (Option.some(value: result), mut_cur) }
    return (Option.none, mut_cur)
}
function zfmtalg_parser_until(p: ZigFmtParser, delimiter: integer) -> (string, ZigFmtParser) {
    let start = p.index
    let mutable pos = start
    let mutable mut_found = false
    while pos < p.bytes.length() and not mut_found {
        let code = p.bytes[from pos until pos + 1][0] as integer
        if code == delimiter then { mut_found = true }
        else { pos = pos + 1 }
    }
    let piece = p.bytes[from start until pos]
    if mut_found then { return (piece, ZigFmtParser(bytes: p.bytes, index: pos + 1)) }
    return (piece, ZigFmtParser(bytes: p.bytes, index: p.bytes.length()))
}
function zfmtalg_parser_specifier(p: ZigFmtParser) -> (ZigFmtSpecifier, ZigFmtParser, string) {
    let (has_open, p1) = zfmtalg_parser_maybe(p, 91)
    if has_open then {
        let (name, p2) = zfmtalg_parser_until(p1, 93)
        return (ZigFmtSpecifier(kind: "named", name: name, number: 0), p2, "")
    }
    let (num, p3) = zfmtalg_parser_number(p1)
    when num is {
        Option.some(value: n) => {
            return (ZigFmtSpecifier(kind: "number", name: "", number: n), p3, "")
        }
        Option.none => {
            return (ZigFmtSpecifier(kind: "none", name: "", number: 0), p3, "")
        }
    }
}

function zfmtalg_arg_state_new(args_len: integer) -> ZigFmtArgState {
    let empty_high: [integer] = []
    return ZigFmtArgState(next_arg: 0, used_args: 0, used_high: empty_high, args_len: args_len)
}
function zfmtalg_popcount(value: integer) -> integer {
    let mutable v = value
    let mutable count = 0
    if v < 0 then {
        count = 1
        v = v & 9223372036854775807
    }
    while v != 0 {
        v = v & (v - 1)
        count = count + 1
    }
    return count
}
function zfmtalg_int_list_contains(items: [integer], target: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == target then { return true }
        i += 1
    }
    return false
}
function zfmtalg_arg_state_used_count(state: ZigFmtArgState) -> integer {
    let mutable total = zfmtalg_popcount(state.used_args)
    let mutable i = 0
    while i < state.used_high.length() {
        total += 1
        i += 1
    }
    return total
}
function zfmtalg_arg_state_has_unused_args(state: ZigFmtArgState) -> boolean {
    return zfmtalg_arg_state_used_count(state) != state.args_len
}
function zfmtalg_arg_state_next_arg(state: ZigFmtArgState, arg_index: Option<integer>) -> (Option<integer>, ZigFmtArgState) {
    let mutable mut_index = 0
    let mutable mut_next = state.next_arg
    when arg_index is {
        Option.some(value: idx) => { mut_index = idx }
        Option.none => {
            mut_index = state.next_arg
            mut_next = state.next_arg + 1
        }
    }
    if mut_index < 0 or mut_index >= state.args_len then {
        return (Option.none, ZigFmtArgState(next_arg: mut_next, used_args: state.used_args, used_high: state.used_high, args_len: state.args_len))
    }
    let mutable mut_mask = state.used_args
    let mutable mut_high = state.used_high
    if mut_index < 64 then {
        mut_mask = mut_mask | (1 << mut_index)
    } else if not zfmtalg_int_list_contains(state.used_high, mut_index) then {
        let mutable copied: [integer] = []
        let mutable i = 0
        while i < state.used_high.length() {
            copied.push(state.used_high[i])
            i += 1
        }
        copied.push(mut_index)
        mut_high = copied
    }
    return (Option.some(value: mut_index), ZigFmtArgState(next_arg: mut_next, used_args: mut_mask, used_high: mut_high, args_len: state.args_len))
}
