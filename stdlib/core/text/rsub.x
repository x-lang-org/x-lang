// X standard library: capture-group regular expression matcher (module regexsub)
//
// Backtracking regex engine with numbered capture groups used for the Go
// regexp FindSubmatch / FindStringSubmatch family.  Supports literals, .,
// character classes, escapes \d \w \s (and negations), anchors ^ $,
// alternation, grouping including (?:...) and (?P<name>...), and greedy or
// lazy quantifiers * + ? {m} {m,} {m,n}.

module rsub

import bytes
import errors
import goregexp
import regex
import strings

choice RSubExpr {
    rsub_empty,
    rsub_set(set: RegexSet),
    rsub_bol,
    rsub_eol,
    rsub_mbol,
    rsub_meol,
    rsub_seq(parts: [RSubExpr]),
    rsub_alt(parts: [RSubExpr]),
    rsub_repeat(child: RSubExpr, minimum: integer, maximum: integer, lazy: boolean),
    rsub_capture(index: integer, child: RSubExpr),
}

record RSubParser {
    pattern: string,
    pos: integer,
    groups: integer,
    case_insensitive: boolean,
    multiline: boolean,
    dotall: boolean,
}

record RSubInst {
    op: integer,
    set: RegexSet,
    arg1: integer,
    arg2: integer,
    loop_id: integer,
}

record RSubProgram {
    insts: [RSubInst],
    groups: integer,
    loop_count: integer,
}

record RSubCompiler {
    insts: [RSubInst],
    next_loop: integer,
}

constant RSUB_OP_CHAR = 0
constant RSUB_OP_SPLIT = 1
constant RSUB_OP_JUMP = 2
constant RSUB_OP_SAVE = 3
constant RSUB_OP_BOL = 4
constant RSUB_OP_EOL = 5
constant RSUB_OP_MARK = 6
constant RSUB_OP_CHECK = 7
constant RSUB_OP_MATCH = 8
constant RSUB_OP_MBOL = 9
constant RSUB_OP_MEOL = 10

function rsub_dummy_set() -> RegexSet {
    return regex.set_single(0)
}

function rsub_emit(mutable comp: RSubCompiler, op: integer, set: RegexSet, arg1: integer, arg2: integer, loop_id: integer) -> integer {
    comp.insts.push(RSubInst(op: op, set: set, arg1: arg1, arg2: arg2, loop_id: loop_id))
    return comp.insts.length() - 1
}

function rsub_patch_first(mutable comp: RSubCompiler, index: integer, value: integer) {
    let inst = comp.insts[index]
    comp.insts[index] = RSubInst(op: inst.op, set: inst.set, arg1: value, arg2: inst.arg2, loop_id: inst.loop_id)
}

function rsub_patch_second(mutable comp: RSubCompiler, index: integer, value: integer) {
    let inst = comp.insts[index]
    comp.insts[index] = RSubInst(op: inst.op, set: inst.set, arg1: inst.arg1, arg2: value, loop_id: inst.loop_id)
}

function rsub_emit_node(mutable comp: RSubCompiler, node: RSubExpr) {
    let dummy = rsub_dummy_set()
    when node is {
        RSubExpr.rsub_empty => { }
        RSubExpr.rsub_bol => {
            rsub_emit(comp, RSUB_OP_BOL, dummy, 0, 0, 0)
        }
        RSubExpr.rsub_eol => {
            rsub_emit(comp, RSUB_OP_EOL, dummy, 0, 0, 0)
        }
        RSubExpr.rsub_mbol => {
            rsub_emit(comp, RSUB_OP_MBOL, dummy, 0, 0, 0)
        }
        RSubExpr.rsub_meol => {
            rsub_emit(comp, RSUB_OP_MEOL, dummy, 0, 0, 0)
        }
        RSubExpr.rsub_set(set) => {
            rsub_emit(comp, RSUB_OP_CHAR, set, 0, 0, 0)
        }
        RSubExpr.rsub_seq(parts) => {
            let mutable i = 0
            while i < parts.length() {
                rsub_emit_node(comp, parts[i])
                i += 1
            }
        }
        RSubExpr.rsub_alt(parts) => {
            if parts.length() == 1 then {
                rsub_emit_node(comp, parts[0])
            } else if parts.length() > 1 then {
                let mutable jumps: [integer] = []
                let mutable i = 0
                while i < parts.length() {
                    if i + 1 < parts.length() then {
                        let split_pc = rsub_emit(comp, RSUB_OP_SPLIT, dummy, 0, 0, 0)
                        rsub_patch_first(comp, split_pc, comp.insts.length())
                        rsub_emit_node(comp, parts[i])
                        let jump_pc = rsub_emit(comp, RSUB_OP_JUMP, dummy, 0, 0, 0)
                        jumps.push(jump_pc)
                        rsub_patch_second(comp, split_pc, comp.insts.length())
                    } else {
                        rsub_emit_node(comp, parts[i])
                    }
                    i += 1
                }
                let end_pc = comp.insts.length()
                let mutable j = 0
                while j < jumps.length() {
                    rsub_patch_first(comp, jumps[j], end_pc)
                    j += 1
                }
            }
        }
        RSubExpr.rsub_capture(index, child) => {
            rsub_emit(comp, RSUB_OP_SAVE, dummy, index * 2, 0, 0)
            rsub_emit_node(comp, child)
            rsub_emit(comp, RSUB_OP_SAVE, dummy, index * 2 + 1, 0, 0)
        }
        RSubExpr.rsub_repeat(child, minimum, maximum, lazy) => {
            let mutable copied = 0
            while copied < minimum {
                rsub_emit_node(comp, child)
                copied += 1
            }
            if maximum < 0 then {
                let loop_id = comp.next_loop
                comp.next_loop = loop_id + 1
                let loop_start = comp.insts.length()
                let split_pc = rsub_emit(comp, RSUB_OP_SPLIT, dummy, 0, 0, 0)
                let body_start = comp.insts.length()
                rsub_emit(comp, RSUB_OP_MARK, dummy, 0, 0, loop_id)
                rsub_emit_node(comp, child)
                rsub_emit(comp, RSUB_OP_CHECK, dummy, 0, 0, loop_id)
                rsub_emit(comp, RSUB_OP_JUMP, dummy, loop_start, 0, 0)
                let after = comp.insts.length()
                if lazy then {
                    rsub_patch_first(comp, split_pc, after)
                    rsub_patch_second(comp, split_pc, body_start)
                } else {
                    rsub_patch_first(comp, split_pc, body_start)
                    rsub_patch_second(comp, split_pc, after)
                }
            } else {
                let mutable optionals = maximum - minimum
                while optionals > 0 {
                    let split_pc = rsub_emit(comp, RSUB_OP_SPLIT, dummy, 0, 0, 0)
                    let body_start = comp.insts.length()
                    rsub_emit_node(comp, child)
                    let after = comp.insts.length()
                    if lazy then {
                        rsub_patch_first(comp, split_pc, after)
                        rsub_patch_second(comp, split_pc, body_start)
                    } else {
                        rsub_patch_first(comp, split_pc, body_start)
                        rsub_patch_second(comp, split_pc, after)
                    }
                    optionals -= 1
                }
            }
        }
    }
}

function rsub_compile_ast(node: RSubExpr, groups: integer) -> RSubProgram {
    let mutable insts: [RSubInst] = []
    let mutable comp = RSubCompiler(insts: insts, next_loop: 0)
    let dummy = rsub_dummy_set()
    rsub_emit(comp, RSUB_OP_SAVE, dummy, 0, 0, 0)
    rsub_emit_node(comp, node)
    rsub_emit(comp, RSUB_OP_SAVE, dummy, 1, 0, 0)
    rsub_emit(comp, RSUB_OP_MATCH, dummy, 0, 0, 0)
    return RSubProgram(insts: comp.insts, groups: groups, loop_count: comp.next_loop)
}

function rsub_is_digit(ch: character) -> boolean {
    let code = ch as integer
    return code >= 48 and code <= 57
}

function rsub_parse_number(mutable p: RSubParser) -> integer {
    let mutable value = 0
    let pattern = p.pattern
    while p.pos < pattern.length() and rsub_is_digit(pattern[p.pos]) {
        value = value * 10 + ((pattern[p.pos] as integer) - 48)
        p.pos += 1
    }
    return value
}

function rsub_parse_atom(mutable p: RSubParser) -> RSubExpr {
    let pattern = p.pattern
    let total = pattern.length()
    if p.pos >= total then { return RSubExpr.rsub_empty }
    let ch = pattern[p.pos]
    if ch == '(' then {
        p.pos += 1
        let mutable capture_index = -1
        let mutable scoped = false
        let saved_ci = p.case_insensitive
        let saved_ml = p.multiline
        let saved_dot = p.dotall
        if p.pos < total and pattern[p.pos] == '?' then {
            p.pos += 1
            if p.pos >= total then { return RSubExpr.rsub_set(set: regex.set_empty()) }
            let kind = pattern[p.pos]
            if kind == ':' then {
                p.pos += 1
            } else if kind == 'P' and p.pos + 1 < total and pattern[p.pos + 1] == '<' then {
                p.pos += 2
                while p.pos < total and pattern[p.pos] != '>' {
                    p.pos += 1
                }
                if p.pos < total then { p.pos += 1 }
                p.groups += 1
                capture_index = p.groups
            } else if kind == '=' or kind == '!' or kind == '>' or kind == '#' or (kind == '<' and p.pos + 1 < total and (pattern[p.pos + 1] == '=' or pattern[p.pos + 1] == '!')) then {
                let mutable depth = 1
                while p.pos < total and depth > 0 {
                    if pattern[p.pos] == '\\' and p.pos + 1 < total then {
                        p.pos += 2
                        continue
                    }
                    if pattern[p.pos] == '(' then { depth += 1 }
                    else if pattern[p.pos] == ')' then {
                        depth -= 1
                        if depth == 0 then { p.pos += 1; break }
                    }
                    p.pos += 1
                }
                return RSubExpr.rsub_set(set: regex.set_empty())
            } else {
                let mutable negate = false
                let mutable scanning = true
                while p.pos < total and scanning {
                    let flag = pattern[p.pos]
                    if flag == ':' then {
                        p.pos += 1
                        scoped = true
                        scanning = false
                    } else if flag == ')' then {
                        p.pos += 1
                        return RSubExpr.rsub_empty
                    } else if flag == '-' then {
                        negate = true
                        p.pos += 1
                    } else if flag == 'i' then {
                        p.case_insensitive = not negate
                        p.pos += 1
                    } else if flag == 'm' then {
                        p.multiline = not negate
                        p.pos += 1
                    } else if flag == 's' then {
                        p.dotall = not negate
                        p.pos += 1
                    } else if flag == 'U' or flag == 'u' then {
                        p.pos += 1
                    } else {
                        return RSubExpr.rsub_set(set: regex.set_empty())
                    }
                }
            }
        } else {
            p.groups += 1
            capture_index = p.groups
        }
        let inner = rsub_parse_alternation(p)
        if p.pos < total and pattern[p.pos] == ')' then {
            p.pos += 1
        }
        if scoped then {
            p.case_insensitive = saved_ci
            p.multiline = saved_ml
            p.dotall = saved_dot
        }
        if capture_index >= 0 then {
            return RSubExpr.rsub_capture(index: capture_index, child: inner)
        }
        return inner
    }
    if ch == '[' then {
        let parsed = regex.parse_class(pattern, p.pos)
        p.pos = parsed.next_pos
        let mutable set = parsed.set
        if p.case_insensitive then { set = regex.fold_ascii_set(set) }
        return RSubExpr.rsub_set(set: set)
    }
    if ch == '.' then {
        p.pos += 1
        if p.dotall then { return RSubExpr.rsub_set(set: regex.set_all_scalars()) }
        return RSubExpr.rsub_set(set: regex.set_dot())
    }
    if ch == '^' then {
        p.pos += 1
        if p.multiline then { return RSubExpr.rsub_mbol }
        return RSubExpr.rsub_bol
    }
    if ch == '$' then {
        p.pos += 1
        if p.multiline then { return RSubExpr.rsub_meol }
        return RSubExpr.rsub_eol
    }
    if ch == '\\' then {
        p.pos += 1
        if p.pos >= total then {
            return RSubExpr.rsub_set(set: regex.set_single(92))
        }
        let esc = pattern[p.pos]
        if esc == 'p' or esc == 'P' then {
            let parsed = regex.parse_property_escape(pattern, p.pos + 1, esc == 'P')
            p.pos = parsed.next_pos
            when parsed.node is {
                RegexNode.regex_set_node(set) => {
                    let mutable out_set = set
                    if p.case_insensitive then { out_set = regex.fold_ascii_set(out_set) }
                    return RSubExpr.rsub_set(set: out_set)
                }
                _ => { return RSubExpr.rsub_set(set: regex.set_empty()) }
            }
        }
        if esc >= '1' and esc <= '9' then {
            p.pos += 1
            return RSubExpr.rsub_set(set: regex.set_empty())
        }
        p.pos += 1
        if esc == 'd' or esc == 'D' or esc == 'w' or esc == 'W' or esc == 's' or esc == 'S' then {
            let mutable set = regex.set_shorthand(esc)
            if p.case_insensitive then { set = regex.fold_ascii_set(set) }
            return RSubExpr.rsub_set(set: set)
        }
        if esc == 'n' then { return RSubExpr.rsub_set(set: regex.set_single(10)) }
        if esc == 'r' then { return RSubExpr.rsub_set(set: regex.set_single(13)) }
        if esc == 't' then { return RSubExpr.rsub_set(set: regex.set_single(9)) }
        if esc == 'f' then { return RSubExpr.rsub_set(set: regex.set_single(12)) }
        if esc == 'v' then { return RSubExpr.rsub_set(set: regex.set_single(11)) }
        let mutable set = regex.set_single(esc as integer)
        if p.case_insensitive then { set = regex.fold_ascii_set(set) }
        return RSubExpr.rsub_set(set: set)
    }
    if ch == ')' or ch == '|' then {
        return RSubExpr.rsub_empty
    }
    p.pos += 1
    let mutable set = regex.set_single(ch as integer)
    if p.case_insensitive then { set = regex.fold_ascii_set(set) }
    return RSubExpr.rsub_set(set: set)
}

function rsub_parse_repeat(mutable p: RSubParser) -> RSubExpr {
    let atom = rsub_parse_atom(p)
    let pattern = p.pattern
    let total = pattern.length()
    if p.pos >= total then { return atom }
    let ch = pattern[p.pos]
    let mutable minimum = -1
    let mutable maximum = -1
    if ch == '*' then {
        minimum = 0
        maximum = -1
        p.pos += 1
    } else if ch == '+' then {
        minimum = 1
        maximum = -1
        p.pos += 1
    } else if ch == '?' then {
        minimum = 0
        maximum = 1
        p.pos += 1
    } else if ch == '{' then {
        let saved = p.pos
        p.pos += 1
        let low = rsub_parse_number(p)
        if p.pos < total and pattern[p.pos] == '}' then {
            p.pos += 1
            minimum = low
            maximum = low
        } else if p.pos < total and pattern[p.pos] == ',' then {
            p.pos += 1
            if p.pos < total and pattern[p.pos] == '}' then {
                p.pos += 1
                minimum = low
                maximum = -1
            } else {
                let high = rsub_parse_number(p)
                if p.pos < total and pattern[p.pos] == '}' then {
                    p.pos += 1
                    minimum = low
                    maximum = high
                }
            }
        }
        if minimum < 0 then {
            p.pos = saved
        }
    }
    if minimum < 0 then { return atom }
    let mutable lazy = false
    if p.pos < total and pattern[p.pos] == '?' then {
        lazy = true
        p.pos += 1
    }
    return RSubExpr.rsub_repeat(child: atom, minimum: minimum, maximum: maximum, lazy: lazy)
}

function rsub_parse_sequence(mutable p: RSubParser) -> RSubExpr {
    let pattern = p.pattern
    let total = pattern.length()
    let mutable parts: [RSubExpr] = []
    while p.pos < total {
        let ch = pattern[p.pos]
        if ch == ')' or ch == '|' then {
            break
        }
        parts.push(rsub_parse_repeat(p))
    }
    if parts.length() == 0 then { return RSubExpr.rsub_empty }
    if parts.length() == 1 then { return parts[0] }
    return RSubExpr.rsub_seq(parts: parts)
}

function rsub_parse_alternation(mutable p: RSubParser) -> RSubExpr {
    let pattern = p.pattern
    let mutable parts: [RSubExpr] = []
    parts.push(rsub_parse_sequence(p))
    while p.pos < pattern.length() and pattern[p.pos] == '|' {
        p.pos += 1
        parts.push(rsub_parse_sequence(p))
    }
    if parts.length() == 1 then { return parts[0] }
    return RSubExpr.rsub_alt(parts: parts)
}

function rsub_compile_pattern(pattern: string) -> RSubProgram {
    let mutable parser = RSubParser(pattern: pattern, pos: 0, groups: 0, case_insensitive: false, multiline: false, dotall: false)
    let node = rsub_parse_alternation(parser)
    return rsub_compile_ast(node, parser.groups)
}

function rsub_run_at(program: RSubProgram, text: string, text_length: integer, start_pos: integer) -> Option<[integer]> {
    let insts = program.insts
    let cap_count = (program.groups + 1) * 2
    let mutable captures: [integer] = []
    let mutable ci = 0
    while ci < cap_count {
        captures.push(-1)
        ci += 1
    }
    let mutable loop_pos: [integer] = []
    let mutable li = 0
    while li < program.loop_count {
        loop_pos.push(-1)
        li += 1
    }
    let mutable stack_pc: [integer] = []
    let mutable stack_pos: [integer] = []
    let mutable stack_trail: [integer] = []
    let mutable trail_kind: [integer] = []
    let mutable trail_index: [integer] = []
    let mutable trail_old: [integer] = []
    let mutable pc = 0
    let mutable pos = start_pos
    loop {
        let mutable failed = false
        while not failed {
            let inst = insts[pc]
            let op = inst.op
            if op == RSUB_OP_MATCH then {
                return Option.some(value: captures)
            } else if op == RSUB_OP_CHAR then {
                if pos < text_length and regex.set_matches(inst.set, text[pos] as integer) then {
                    pos += 1
                    pc += 1
                } else {
                    failed = true
                }
            } else if op == RSUB_OP_SPLIT then {
                stack_pc.push(inst.arg2)
                stack_pos.push(pos)
                stack_trail.push(trail_index.length())
                pc = inst.arg1
            } else if op == RSUB_OP_JUMP then {
                pc = inst.arg1
            } else if op == RSUB_OP_SAVE then {
                trail_kind.push(0)
                trail_index.push(inst.arg1)
                trail_old.push(captures[inst.arg1])
                captures[inst.arg1] = pos
                pc += 1
            } else if op == RSUB_OP_BOL then {
                if pos == 0 then { pc += 1 } else { failed = true }
            } else if op == RSUB_OP_EOL then {
                if pos == text_length then { pc += 1 } else { failed = true }
            } else if op == RSUB_OP_MBOL then {
                if pos == 0 or text[pos - 1] == '\n' then { pc += 1 } else { failed = true }
            } else if op == RSUB_OP_MEOL then {
                if pos == text_length or text[pos] == '\n' then { pc += 1 } else { failed = true }
            } else if op == RSUB_OP_MARK then {
                trail_kind.push(1)
                trail_index.push(inst.loop_id)
                trail_old.push(loop_pos[inst.loop_id])
                loop_pos[inst.loop_id] = pos
                pc += 1
            } else if op == RSUB_OP_CHECK then {
                if pos == loop_pos[inst.loop_id] then {
                    failed = true
                } else {
                    pc += 1
                }
            } else {
                failed = true
            }
        }
        let mutable found = false
        let mutable next_pc = 0
        let mutable next_pos = 0
        while stack_pc.length() > 0 and not found {
            next_pc = stack_pc.pop()
            next_pos = stack_pos.pop()
            let frame_trail = stack_trail.pop()
            while trail_index.length() > frame_trail {
                let kind = trail_kind.pop()
                let idx = trail_index.pop()
                let old = trail_old.pop()
                if kind == 0 then {
                    captures[idx] = old
                } else {
                    loop_pos[idx] = old
                }
            }
            found = true
        }
        if not found then {
            return Option.none
        }
        pc = next_pc
        pos = next_pos
    }
}

function rsub_find_captures(pattern: string, text: string) -> Option<[integer]> {
    let program = rsub_compile_pattern(pattern)
    let total = text.length()
    let mutable start = 0
    while start <= total {
        let result = rsub_run_at(program, text, total, start)
        when result is {
            Option.some(value: caps) => { return Option.some(value: caps) }
            Option.none => { }
        }
        start += 1
    }
    return Option.none
}

function rsub_find_string_submatch_index(r: Regexp2, text: string) -> [integer] {
    let found = rsub_find_captures(r.pattern, text)
    when found is {
        Option.some(value: caps) => { return caps }
        Option.none => { return [] }
    }
}

function rsub_find_string_submatch(r: Regexp2, text: string) -> [string] {
    let found = rsub_find_captures(r.pattern, text)
    when found is {
        Option.some(value: caps) => {
            let mutable out: [string] = []
            let mutable group = 0
            while group * 2 + 1 < caps.length() {
                let start = caps[group * 2]
                let end = caps[group * 2 + 1]
                if start >= 0 and end >= start and end <= text.length() then {
                    out.push(text[from start until end])
                } else {
                    out.push("")
                }
                group += 1
            }
            return out
        }
        Option.none => { return [] }
    }
}

function rsub_find_submatch_index(r: Regexp2, data: Bytes) -> [integer] {
    when bytes.to_string(data) is {
        Result.ok(value: text) => { return rsub_find_string_submatch_index(r, text) }
        Result.error(problem: e) => { return [] }
    }
}

function rsub_find_submatch(r: Regexp2, data: Bytes) -> [Bytes] {
    when bytes.to_string(data) is {
        Result.ok(value: text) => {
            let found = rsub_find_captures(r.pattern, text)
            when found is {
                Option.some(value: caps) => {
                    let mutable out: [Bytes] = []
                    let mutable group = 0
                    while group * 2 + 1 < caps.length() {
                        let start = caps[group * 2]
                        let end = caps[group * 2 + 1]
                        let mutable piece = bytes.new()
                        if start >= 0 and end >= start and end <= text.length() then {
                            piece = bytes.copy(data)
                            piece = bytes.slice(piece, start, end)
                        }
                        out.push(piece)
                        group += 1
                    }
                    return out
                }
                Option.none => { return [] }
            }
        }
        Result.error(problem: e) => { return [] }
    }
}
