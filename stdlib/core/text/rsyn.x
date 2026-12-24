// X standard library: regexp/syntax parser and compiler (module rsyn)
//
// Implements Parse, Compile and the Prog/Inst helpers of Go's regexp/syntax
// on top of the RegSyntaxRegexp data model in module regsyntax.  Parses the
// RE2 syntax subset (literals, classes, anchors, captures, alternation and
// greedy/lazy repetition) and compiles it to Thompson-style instructions.

module rsyn

import regsyntax
import strings

record RSynParser {
    pattern: string,
    pos: integer,
    flags: integer,
    cap: integer,
    err_code: string,
    err_expr: string,
}

record RSynFrag {
    entry: integer,
    exit_pcs: [integer],
    exit_kinds: [integer],
}

record RSynCompiler {
    insts: [RegSyntaxInst],
    num_cap: integer,
}

record RegSyntaxProg {
    inst: [RegSyntaxInst],
    start: integer,
    num_cap: integer,
}

function rsyn_new_re(op: integer, flags: integer) -> RegSyntaxRegexp {
    let mutable subs: [RegSyntaxRegexp] = []
    let mutable runes: [integer] = []
    return RegSyntaxRegexp(op: op, flags: flags, sub: subs, rune: runes, min: 0, max: 0, cap: 0, name: "")
}

function rsyn_set_error(mutable p: RSynParser, code: string) {
    if p.err_code.length() == 0 then {
        p.err_code = code
        p.err_expr = p.pattern
    }
}

function rsyn_is_digit(ch: character) -> boolean {
    let code = ch as integer
    return code >= 48 and code <= 57
}

function rsyn_parse_number(mutable p: RSynParser) -> integer {
    let mutable value = 0
    while p.pos < p.pattern.length() and rsyn_is_digit(p.pattern[p.pos]) {
        value = value * 10 + ((p.pattern[p.pos] as integer) - 48)
        p.pos += 1
    }
    return value
}

function rsyn_negate_ranges(ranges: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable cursor = 0
    let mutable i = 0
    while i + 1 < ranges.length() {
        let lo = ranges[i]
        let hi = ranges[i + 1]
        if cursor < lo then {
            out.push(cursor)
            out.push(lo - 1)
        }
        if hi + 1 > cursor then { cursor = hi + 1 }
        i += 2
    }
    if cursor <= 1114111 then {
        out.push(cursor)
        out.push(1114111)
    }
    return out
}

function rsyn_sort_merge_ranges(mutable ranges: [integer]) -> [integer] {
    let count = ranges.length() / 2
    let mutable i = 0
    while i < count {
        let mutable mut_j = i + 1
        let mutable mut_min = i
        while mut_j < count {
            if ranges[mut_j * 2] < ranges[mut_min * 2] then { mut_min = mut_j }
            mut_j += 1
        }
        if mut_min != i then {
            let lo = ranges[i * 2]
            let hi = ranges[i * 2 + 1]
            ranges[i * 2] = ranges[mut_min * 2]
            ranges[i * 2 + 1] = ranges[mut_min * 2 + 1]
            ranges[mut_min * 2] = lo
            ranges[mut_min * 2 + 1] = hi
        }
        i += 1
    }
    let mutable out: [integer] = []
    let mutable k = 0
    while k < count {
        let lo = ranges[k * 2]
        let hi = ranges[k * 2 + 1]
        if out.length() == 0 then {
            out.push(lo)
            out.push(hi)
        } else {
            let last = out.length() - 1
            if lo <= out[last] + 1 then {
                if hi > out[last] then { out[last] = hi }
            } else {
                out.push(lo)
                out.push(hi)
            }
        }
        k += 1
    }
    return out
}

function rsyn_shorthand_ranges(esc: character) -> [integer] {
    let mutable out: [integer] = []
    if esc == 'd' or esc == 'D' then {
        out.push(48)
        out.push(57)
        if esc == 'D' then { return rsyn_negate_ranges(out) }
        return out
    }
    if esc == 'w' or esc == 'W' then {
        out.push(48)
        out.push(57)
        out.push(65)
        out.push(90)
        out.push(95)
        out.push(95)
        out.push(97)
        out.push(122)
        out = rsyn_sort_merge_ranges(out)
        if esc == 'W' then { return rsyn_negate_ranges(out) }
        return out
    }
    out.push(9)
    out.push(13)
    out.push(32)
    out.push(32)
    out = rsyn_sort_merge_ranges(out)
    if esc == 'S' then { return rsyn_negate_ranges(out) }
    return out
}

function rsyn_parse_escape_char(mutable p: RSynParser) -> integer {
    let pattern = p.pattern
    if p.pos >= pattern.length() then { return 92 }
    let esc = pattern[p.pos]
    p.pos += 1
    if esc == 'n' then { return 10 }
    if esc == 'r' then { return 13 }
    if esc == 't' then { return 9 }
    if esc == 'f' then { return 12 }
    if esc == 'v' then { return 11 }
    if esc == 'a' then { return 7 }
    if esc == 'x' then {
        if p.pos < pattern.length() and pattern[p.pos] == '{' then {
            p.pos += 1
            let mutable value = 0
            while p.pos < pattern.length() and pattern[p.pos] != '}' {
                let ch = pattern[p.pos]
                let code = ch as integer
                let mutable digit = -1
                if code >= 48 and code <= 57 then { digit = code - 48 }
                else if code >= 97 and code <= 102 then { digit = code - 87 }
                else if code >= 65 and code <= 70 then { digit = code - 55 }
                if digit >= 0 then { value = value * 16 + digit }
                p.pos += 1
            }
            if p.pos < pattern.length() then { p.pos += 1 }
            return value
        }
        let mutable value = 0
        let mutable count = 0
        while count < 2 and p.pos < pattern.length() {
            let ch = pattern[p.pos]
            let code = ch as integer
            let mutable digit = -1
            if code >= 48 and code <= 57 then { digit = code - 48 }
            else if code >= 97 and code <= 102 then { digit = code - 87 }
            else if code >= 65 and code <= 70 then { digit = code - 55 }
            if digit < 0 then { count = 2 } else {
                value = value * 16 + digit
                p.pos += 1
                count += 1
            }
        }
        return value
    }
    return esc as integer
}

function rsyn_parse_class(mutable p: RSynParser) -> RegSyntaxRegexp {
    let pattern = p.pattern
    let total = pattern.length()
    p.pos += 1
    let mutable negated = false
    if p.pos < total and pattern[p.pos] == '^' then {
        negated = true
        p.pos += 1
    }
    let mutable ranges: [integer] = []
    let mutable first = true
    let mutable closed = false
    while p.pos < total {
        let ch = pattern[p.pos]
        if ch == ']' and not first then {
            p.pos += 1
            closed = true
            break
        }
        first = false
        let mutable lo = 0
        let mutable hi = 0
        let mutable shorthand = false
        if ch == '\\' then {
            p.pos += 1
            if p.pos < total and (pattern[p.pos] == 'd' or pattern[p.pos] == 'D' or pattern[p.pos] == 'w' or pattern[p.pos] == 'W' or pattern[p.pos] == 's' or pattern[p.pos] == 'S') then {
                let esc = pattern[p.pos]
                p.pos += 1
                let sub = rsyn_shorthand_ranges(esc)
                let mutable si = 0
                while si < sub.length() {
                    ranges.push(sub[si])
                    si += 1
                }
                shorthand = true
            } else {
                let value = rsyn_parse_escape_char(p)
                lo = value
                hi = value
            }
        } else {
            lo = ch as integer
            hi = lo
            p.pos += 1
        }
        if shorthand then { continue }
        if p.pos + 1 < total and pattern[p.pos] == '-' and pattern[p.pos + 1] != ']' then {
            p.pos += 1
            let second = pattern[p.pos]
            let mutable end_value = 0
            if second == '\\' then {
                p.pos += 1
                end_value = rsyn_parse_escape_char(p)
            } else {
                end_value = second as integer
                p.pos += 1
            }
            if end_value < lo then {
                rsyn_set_error(p, REGSYNTAX_ERR_INVALID_CHAR_RANGE)
            } else {
                hi = end_value
            }
        }
        ranges.push(lo)
        ranges.push(hi)
    }
    if not closed then {
        rsyn_set_error(p, REGSYNTAX_ERR_MISSING_BRACKET)
        return rsyn_new_re(REGSYNTAX_OP_NOMATCH, p.flags)
    }
    ranges = rsyn_sort_merge_ranges(ranges)
    if negated then { ranges = rsyn_negate_ranges(ranges) }
    let mutable node = rsyn_new_re(REGSYNTAX_OP_CHAR_CLASS, p.flags)
    node.rune = ranges
    return node
}

function rsyn_parse_atom(mutable p: RSynParser) -> RegSyntaxRegexp {
    let pattern = p.pattern
    let total = pattern.length()
    if p.pos >= total then { return rsyn_new_re(REGSYNTAX_OP_EMPTY_MATCH, p.flags) }
    let ch = pattern[p.pos]
    if ch == '(' then {
        p.pos += 1
        let mutable capture_index = 0
        let mutable capture_name = ""
        if p.pos < total and pattern[p.pos] == '?' then {
            p.pos += 1
            if p.pos < total and pattern[p.pos] == ':' then {
                p.pos += 1
            } else if p.pos + 1 < total and pattern[p.pos] == 'P' and pattern[p.pos + 1] == '<' then {
                p.pos += 2
                let mutable builder = new_string_builder()
                while p.pos < total and pattern[p.pos] != '>' {
                    builder.append_char(pattern[p.pos])
                    p.pos += 1
                }
                if p.pos < total then { p.pos += 1 }
                capture_name = builder.to_string()
                p.cap += 1
                capture_index = p.cap
            } else {
                let mutable local_flags = p.flags
                let mutable reading = true
                while p.pos < total and reading {
                    let flag_ch = pattern[p.pos]
                    if flag_ch == 'i' then { local_flags = local_flags | REGSYNTAX_FLAG_FOLD_CASE; p.pos += 1 }
                    else if flag_ch == 'm' then { local_flags = local_flags & 65519; p.pos += 1 }
                    else if flag_ch == 's' then { local_flags = local_flags | REGSYNTAX_FLAG_DOT_NL; p.pos += 1 }
                    else if flag_ch == 'U' then { local_flags = local_flags | REGSYNTAX_FLAG_NON_GREEDY; p.pos += 1 }
                    else if flag_ch == '-' then {
                        p.pos += 1
                        if p.pos < total then {
                            let off = pattern[p.pos]
                            if off == 'i' then { local_flags = local_flags & 65534; p.pos += 1 }
                            else if off == 'm' then { local_flags = local_flags | REGSYNTAX_FLAG_ONE_LINE; p.pos += 1 }
                            else if off == 's' then { local_flags = local_flags & 65527; p.pos += 1 }
                            else if off == 'U' then { local_flags = local_flags & 65503; p.pos += 1 }
                            else { rsyn_set_error(p, REGSYNTAX_ERR_INVALID_PERL_OP); reading = false }
                        }
                    } else if flag_ch == ':' then {
                        p.pos += 1
                        p.flags = local_flags
                        reading = false
                    } else if flag_ch == ')' then {
                        p.pos += 1
                        p.flags = local_flags
                        return rsyn_new_re(REGSYNTAX_OP_EMPTY_MATCH, p.flags)
                    } else {
                        rsyn_set_error(p, REGSYNTAX_ERR_INVALID_PERL_OP)
                        reading = false
                    }
                }
            }
        } else {
            p.cap += 1
            capture_index = p.cap
        }
        let inner = rsyn_parse_alternation(p)
        if p.pos < total and pattern[p.pos] == ')' then {
            p.pos += 1
        } else {
            rsyn_set_error(p, REGSYNTAX_ERR_MISSING_PAREN)
        }
        if capture_index > 0 then {
            let mutable node = rsyn_new_re(REGSYNTAX_OP_CAPTURE, p.flags)
            node.cap = capture_index
            node.name = capture_name
            let mutable subs: [RegSyntaxRegexp] = [inner]
            node.sub = subs
            return node
        }
        return inner
    }
    if ch == '[' then {
        return rsyn_parse_class(p)
    }
    if ch == '.' then {
        p.pos += 1
        if (p.flags & REGSYNTAX_FLAG_DOT_NL) != 0 then {
            return rsyn_new_re(REGSYNTAX_OP_ANY_CHAR, p.flags)
        }
        return rsyn_new_re(REGSYNTAX_OP_ANY_CHAR_NOT_NL, p.flags)
    }
    if ch == '^' then {
        p.pos += 1
        if (p.flags & REGSYNTAX_FLAG_ONE_LINE) != 0 then {
            return rsyn_new_re(REGSYNTAX_OP_BEGIN_TEXT, p.flags)
        }
        return rsyn_new_re(REGSYNTAX_OP_BEGIN_LINE, p.flags)
    }
    if ch == '$' then {
        p.pos += 1
        if (p.flags & REGSYNTAX_FLAG_ONE_LINE) != 0 then {
            return rsyn_new_re(REGSYNTAX_OP_END_TEXT, p.flags)
        }
        return rsyn_new_re(REGSYNTAX_OP_END_LINE, p.flags)
    }
    if ch == '\\' then {
        p.pos += 1
        if p.pos >= total then {
            rsyn_set_error(p, REGSYNTAX_ERR_TRAILING_BACKSLASH)
            return rsyn_new_re(REGSYNTAX_OP_NOMATCH, p.flags)
        }
        let esc = pattern[p.pos]
        if esc == 'b' then {
            p.pos += 1
            return rsyn_new_re(REGSYNTAX_OP_WORD_BOUNDARY, p.flags)
        }
        if esc == 'B' then {
            p.pos += 1
            return rsyn_new_re(REGSYNTAX_OP_NO_WORD_BOUNDARY, p.flags)
        }
        if esc == 'A' then {
            p.pos += 1
            return rsyn_new_re(REGSYNTAX_OP_BEGIN_TEXT, p.flags)
        }
        if esc == 'z' then {
            p.pos += 1
            return rsyn_new_re(REGSYNTAX_OP_END_TEXT, p.flags)
        }
        if esc == 'd' or esc == 'D' or esc == 'w' or esc == 'W' or esc == 's' or esc == 'S' then {
            p.pos += 1
            let mutable node = rsyn_new_re(REGSYNTAX_OP_CHAR_CLASS, p.flags)
            node.rune = rsyn_shorthand_ranges(esc)
            return node
        }
        let value = rsyn_parse_escape_char(p)
        let mutable node = rsyn_new_re(REGSYNTAX_OP_LITERAL, p.flags)
        let mutable runes: [integer] = [value]
        node.rune = runes
        return node
    }
    if ch == ')' or ch == '|' then {
        return rsyn_new_re(REGSYNTAX_OP_EMPTY_MATCH, p.flags)
    }
    p.pos += 1
    let mutable node = rsyn_new_re(REGSYNTAX_OP_LITERAL, p.flags)
    let mutable runes: [integer] = [ch as integer]
    node.rune = runes
    return node
}

function rsyn_parse_repeat(mutable p: RSynParser) -> RegSyntaxRegexp {
    let atom = rsyn_parse_atom(p)
    let pattern = p.pattern
    let total = pattern.length()
    if p.pos >= total then { return atom }
    let ch = pattern[p.pos]
    let mutable minimum = -1
    let mutable maximum = -1
    let mutable op = 0
    if ch == '*' then {
        minimum = 0
        maximum = -1
        op = REGSYNTAX_OP_STAR
        p.pos += 1
    } else if ch == '+' then {
        minimum = 1
        maximum = -1
        op = REGSYNTAX_OP_PLUS
        p.pos += 1
    } else if ch == '?' then {
        minimum = 0
        maximum = 1
        op = REGSYNTAX_OP_QUEST
        p.pos += 1
    } else if ch == '{' then {
        let saved = p.pos
        p.pos += 1
        let low = rsyn_parse_number(p)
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
                let high = rsyn_parse_number(p)
                if p.pos < total and pattern[p.pos] == '}' then {
                    p.pos += 1
                    minimum = low
                    maximum = high
                }
            }
        }
        if minimum < 0 then {
            p.pos = saved
        } else {
            op = REGSYNTAX_OP_REPEAT
        }
    }
    if minimum < 0 then { return atom }
    if minimum > 1000 or maximum > 1000 then {
        rsyn_set_error(p, REGSYNTAX_ERR_INVALID_REPEAT_SIZE)
        return rsyn_new_re(REGSYNTAX_OP_NOMATCH, p.flags)
    }
    if maximum >= 0 and maximum < minimum then {
        rsyn_set_error(p, REGSYNTAX_ERR_INVALID_REPEAT_SIZE)
        return rsyn_new_re(REGSYNTAX_OP_NOMATCH, p.flags)
    }
    let mutable node_flags = p.flags
    if p.pos < total and pattern[p.pos] == '?' then {
        node_flags = node_flags | REGSYNTAX_FLAG_NON_GREEDY
        p.pos += 1
    }
    let mutable node = rsyn_new_re(op, node_flags)
    node.min = minimum
    node.max = maximum
    let mutable subs: [RegSyntaxRegexp] = [atom]
    node.sub = subs
    return node
}

function rsyn_parse_sequence(mutable p: RSynParser) -> RegSyntaxRegexp {
    let pattern = p.pattern
    let total = pattern.length()
    let mutable parts: [RegSyntaxRegexp] = []
    while p.pos < total {
        let ch = pattern[p.pos]
        if ch == ')' or ch == '|' then { break }
        let item = rsyn_parse_repeat(p)
        if parts.length() > 0 and parts[parts.length() - 1].op == REGSYNTAX_OP_LITERAL and item.op == REGSYNTAX_OP_LITERAL then {
            let mutable prev = parts[parts.length() - 1]
            let mutable runes: [integer] = prev.rune
            let mutable ri = 0
            while ri < item.rune.length() {
                runes.push(item.rune[ri])
                ri += 1
            }
            prev.rune = runes
            parts[parts.length() - 1] = prev
        } else {
            parts.push(item)
        }
    }
    if parts.length() == 0 then { return rsyn_new_re(REGSYNTAX_OP_EMPTY_MATCH, p.flags) }
    if parts.length() == 1 then { return parts[0] }
    let mutable node = rsyn_new_re(REGSYNTAX_OP_CONCAT, p.flags)
    node.sub = parts
    return node
}

function rsyn_parse_alternation(mutable p: RSynParser) -> RegSyntaxRegexp {
    let pattern = p.pattern
    let mutable parts: [RegSyntaxRegexp] = []
    parts.push(rsyn_parse_sequence(p))
    while p.pos < pattern.length() and pattern[p.pos] == '|' {
        p.pos += 1
        parts.push(rsyn_parse_sequence(p))
    }
    if parts.length() == 1 then { return parts[0] }
    let mutable node = rsyn_new_re(REGSYNTAX_OP_ALTERNATE, p.flags)
    node.sub = parts
    return node
}

function rsyn_parse(pattern: string, flags: integer = 212) -> Result<RegSyntaxRegexp, RegSyntaxError> {
    let mutable parser = RSynParser(pattern: pattern, pos: 0, flags: flags, cap: 0, err_code: "", err_expr: "")
    let node = rsyn_parse_alternation(parser)
    if parser.pos < parser.pattern.length() and parser.pattern[parser.pos] == ')' then {
        rsyn_set_error(parser, REGSYNTAX_ERR_UNEXPECTED_PAREN)
    }
    if parser.err_code.length() > 0 then {
        return Result.error(problem: RegSyntaxError(code: parser.err_code, expr: parser.err_expr))
    }
    return Result.ok(value: node)
}

function rsyn_emit(mutable comp: RSynCompiler, op: integer, out: integer, arg: integer, runes: [integer]) -> integer {
    comp.insts.push(RegSyntaxInst(op: op, out: out, arg: arg, rune: runes))
    return comp.insts.length() - 1
}

function rsyn_patch(mutable comp: RSynCompiler, pc: integer, kind: integer, target: integer) {
    let inst = comp.insts[pc]
    if kind == 0 then {
        comp.insts[pc] = RegSyntaxInst(op: inst.op, out: target, arg: inst.arg, rune: inst.rune)
    } else {
        comp.insts[pc] = RegSyntaxInst(op: inst.op, out: inst.out, arg: target, rune: inst.rune)
    }
}

function rsyn_patch_frag(mutable comp: RSynCompiler, frag: RSynFrag, target: integer) {
    let mutable i = 0
    while i < frag.exit_pcs.length() {
        rsyn_patch(comp, frag.exit_pcs[i], frag.exit_kinds[i], target)
        i += 1
    }
}

function rsyn_single_frag(pc: integer) -> RSynFrag {
    let mut_pcs: [integer] = [pc]
    let mut_kinds: [integer] = [0]
    return RSynFrag(entry: pc, exit_pcs: mut_pcs, exit_kinds: mut_kinds)
}

function rsyn_concat_frags(mutable comp: RSynCompiler, first: RSynFrag, second: RSynFrag) -> RSynFrag {
    rsyn_patch_frag(comp, first, second.entry)
    return RSynFrag(entry: first.entry, exit_pcs: second.exit_pcs, exit_kinds: second.exit_kinds)
}

function rsyn_append_exits(frag: RSynFrag, mutable pcs: [integer], mutable kinds: [integer]) {
    let mutable i = 0
    while i < frag.exit_pcs.length() {
        pcs.push(frag.exit_pcs[i])
        kinds.push(frag.exit_kinds[i])
        i += 1
    }
}

function rsyn_rune_frag(mutable comp: RSynCompiler, runes: [integer], flags: integer) -> RSynFrag {
    let mutable fold = flags & REGSYNTAX_FLAG_FOLD_CASE
    let n = runes.length()
    let mutable mut_op = REGSYNTAX_INST_RUNE
    if fold == 0 and (n == 1 or (n == 2 and runes[0] == runes[1])) then {
        mut_op = REGSYNTAX_INST_RUNE1
    } else if n == 2 and runes[0] == 0 and runes[1] == 1114111 then {
        mut_op = REGSYNTAX_INST_RUNE_ANY
    } else if n == 4 and runes[0] == 0 and runes[1] == 9 and runes[2] == 11 and runes[3] == 1114111 then {
        mut_op = REGSYNTAX_INST_RUNE_ANY_NOT_NL
    }
    let pc = rsyn_emit(comp, mut_op, 0, fold, runes)
    return rsyn_single_frag(pc)
}

function rsyn_empty_frag(mutable comp: RSynCompiler, op: integer) -> RSynFrag {
    let dummy: [integer] = []
    let pc = rsyn_emit(comp, REGSYNTAX_INST_EMPTY_WIDTH, 0, op, dummy)
    return rsyn_single_frag(pc)
}

function rsyn_nop_frag(mutable comp: RSynCompiler) -> RSynFrag {
    let dummy: [integer] = []
    let pc = rsyn_emit(comp, REGSYNTAX_INST_NOP, 0, 0, dummy)
    return rsyn_single_frag(pc)
}

function rsyn_fail_frag(mutable comp: RSynCompiler) -> RSynFrag {
    let dummy: [integer] = []
    let pc = rsyn_emit(comp, REGSYNTAX_INST_FAIL, 0, 0, dummy)
    return RSynFrag(entry: pc, exit_pcs: [], exit_kinds: [])
}

function rsyn_compile_star_like(mutable comp: RSynCompiler, child: RegSyntaxRegexp, nongreedy: boolean, plus: boolean) -> RSynFrag {
    let sub = rsyn_compile_node(comp, child)
    let dummy: [integer] = []
    let alt_pc = rsyn_emit(comp, REGSYNTAX_INST_ALT, 0, 0, dummy)
    if nongreedy then {
        rsyn_patch(comp, alt_pc, 1, sub.entry)
    } else {
        rsyn_patch(comp, alt_pc, 0, sub.entry)
    }
    rsyn_patch_frag(comp, sub, alt_pc)
    let mutable pcs: [integer] = [alt_pc]
    let mutable kinds: [integer] = []
    if nongreedy then { kinds.push(0) } else { kinds.push(1) }
    if plus then {
        return RSynFrag(entry: sub.entry, exit_pcs: pcs, exit_kinds: kinds)
    }
    return RSynFrag(entry: alt_pc, exit_pcs: pcs, exit_kinds: kinds)
}

function rsyn_compile_quest(mutable comp: RSynCompiler, child: RegSyntaxRegexp, nongreedy: boolean) -> RSynFrag {
    let sub = rsyn_compile_node(comp, child)
    let dummy: [integer] = []
    let alt_pc = rsyn_emit(comp, REGSYNTAX_INST_ALT, 0, 0, dummy)
    if nongreedy then {
        rsyn_patch(comp, alt_pc, 1, sub.entry)
    } else {
        rsyn_patch(comp, alt_pc, 0, sub.entry)
    }
    let mutable pcs: [integer] = []
    let mutable kinds: [integer] = []
    if nongreedy then {
        pcs.push(alt_pc)
        kinds.push(0)
    } else {
        pcs.push(alt_pc)
        kinds.push(1)
    }
    rsyn_append_exits(sub, pcs, kinds)
    return RSynFrag(entry: alt_pc, exit_pcs: pcs, exit_kinds: kinds)
}

function rsyn_compile_node(mutable comp: RSynCompiler, re: RegSyntaxRegexp) -> RSynFrag {
    let op = re.op
    if op == REGSYNTAX_OP_NOMATCH then {
        return rsyn_fail_frag(comp)
    }
    if op == REGSYNTAX_OP_EMPTY_MATCH then {
        return rsyn_nop_frag(comp)
    }
    if op == REGSYNTAX_OP_LITERAL then {
        if re.rune.length() == 0 then { return rsyn_nop_frag(comp) }
        let mutable f = rsyn_nop_frag(comp)
        let mutable first = true
        let mutable i = 0
        while i < re.rune.length() {
            let mut_one: [integer] = [re.rune[i]]
            let f1 = rsyn_rune_frag(comp, mut_one, re.flags)
            if first then {
                f = f1
                first = false
            } else {
                f = rsyn_concat_frags(comp, f, f1)
            }
            i += 1
        }
        return f
    }
    if op == REGSYNTAX_OP_CHAR_CLASS then {
        return rsyn_rune_frag(comp, re.rune, re.flags)
    }
    if op == REGSYNTAX_OP_ANY_CHAR_NOT_NL then {
        let ranges: [integer] = [0, 9, 11, 1114111]
        return rsyn_rune_frag(comp, ranges, 0)
    }
    if op == REGSYNTAX_OP_ANY_CHAR then {
        let ranges: [integer] = [0, 1114111]
        return rsyn_rune_frag(comp, ranges, 0)
    }
    if op == REGSYNTAX_OP_BEGIN_LINE then { return rsyn_empty_frag(comp, REGSYNTAX_EMPTY_BEGIN_LINE) }
    if op == REGSYNTAX_OP_END_LINE then { return rsyn_empty_frag(comp, REGSYNTAX_EMPTY_END_LINE) }
    if op == REGSYNTAX_OP_BEGIN_TEXT then { return rsyn_empty_frag(comp, REGSYNTAX_EMPTY_BEGIN_TEXT) }
    if op == REGSYNTAX_OP_END_TEXT then { return rsyn_empty_frag(comp, REGSYNTAX_EMPTY_END_TEXT) }
    if op == REGSYNTAX_OP_WORD_BOUNDARY then { return rsyn_empty_frag(comp, REGSYNTAX_EMPTY_WORD_BOUNDARY) }
    if op == REGSYNTAX_OP_NO_WORD_BOUNDARY then { return rsyn_empty_frag(comp, REGSYNTAX_EMPTY_NO_WORD_BOUNDARY) }
    if op == REGSYNTAX_OP_CAPTURE then {
        let dummy: [integer] = []
        let bra = rsyn_emit(comp, REGSYNTAX_INST_CAPTURE, 0, re.cap * 2, dummy)
        if comp.num_cap < re.cap * 2 + 2 then { comp.num_cap = re.cap * 2 + 2 }
        let mutable inner = rsyn_nop_frag(comp)
        if re.sub.length() > 0 then {
            inner = rsyn_compile_node(comp, re.sub[0])
        }
        rsyn_patch(comp, bra, 0, inner.entry)
        let ket = rsyn_emit(comp, REGSYNTAX_INST_CAPTURE, 0, re.cap * 2 + 1, dummy)
        rsyn_patch_frag(comp, inner, ket)
        return rsyn_single_frag(ket)
    }
    if op == REGSYNTAX_OP_CONCAT then {
        if re.sub.length() == 0 then { return rsyn_nop_frag(comp) }
        let mutable f = rsyn_compile_node(comp, re.sub[0])
        let mutable i = 1
        while i < re.sub.length() {
            let f2 = rsyn_compile_node(comp, re.sub[i])
            f = rsyn_concat_frags(comp, f, f2)
            i += 1
        }
        return f
    }
    if op == REGSYNTAX_OP_ALTERNATE then {
        if re.sub.length() == 0 then { return rsyn_fail_frag(comp) }
        let mutable f = rsyn_compile_node(comp, re.sub[0])
        let mutable i = 1
        while i < re.sub.length() {
            let f2 = rsyn_compile_node(comp, re.sub[i])
            let dummy: [integer] = []
            let alt_pc = rsyn_emit(comp, REGSYNTAX_INST_ALT, f.entry, f2.entry, dummy)
            let mutable pcs: [integer] = []
            let mutable kinds: [integer] = []
            rsyn_append_exits(f, pcs, kinds)
            rsyn_append_exits(f2, pcs, kinds)
            f = RSynFrag(entry: alt_pc, exit_pcs: pcs, exit_kinds: kinds)
            i += 1
        }
        return f
    }
    if op == REGSYNTAX_OP_STAR then {
        let mutable nongreedy = (re.flags & REGSYNTAX_FLAG_NON_GREEDY) != 0
        if re.sub.length() == 0 then { return rsyn_nop_frag(comp) }
        return rsyn_compile_star_like(comp, re.sub[0], nongreedy, false)
    }
    if op == REGSYNTAX_OP_PLUS then {
        let mut_nongreedy = (re.flags & REGSYNTAX_FLAG_NON_GREEDY) != 0
        if re.sub.length() == 0 then { return rsyn_nop_frag(comp) }
        return rsyn_compile_star_like(comp, re.sub[0], mut_nongreedy, true)
    }
    if op == REGSYNTAX_OP_QUEST then {
        let mut_nongreedy = (re.flags & REGSYNTAX_FLAG_NON_GREEDY) != 0
        if re.sub.length() == 0 then { return rsyn_nop_frag(comp) }
        return rsyn_compile_quest(comp, re.sub[0], mut_nongreedy)
    }
    if op == REGSYNTAX_OP_REPEAT then {
        if re.sub.length() == 0 then { return rsyn_nop_frag(comp) }
        let child = re.sub[0]
        let mutable nongreedy = (re.flags & REGSYNTAX_FLAG_NON_GREEDY) != 0
        let mutable have = false
        let mutable f = rsyn_nop_frag(comp)
        let mutable count = 0
        while count < re.min {
            let f1 = rsyn_compile_node(comp, child)
            if not have then {
                f = f1
                have = true
            } else {
                f = rsyn_concat_frags(comp, f, f1)
            }
            count += 1
        }
        if re.max < 0 then {
            let f1 = rsyn_compile_star_like(comp, child, nongreedy, false)
            if not have then {
                f = f1
                have = true
            } else {
                f = rsyn_concat_frags(comp, f, f1)
            }
        } else {
            let mutable extra = re.max - re.min
            while extra > 0 {
                let f1 = rsyn_compile_quest(comp, child, nongreedy)
                if not have then {
                    f = f1
                    have = true
                } else {
                    f = rsyn_concat_frags(comp, f, f1)
                }
                extra -= 1
            }
        }
        if not have then { return rsyn_nop_frag(comp) }
        return f
    }
    return rsyn_nop_frag(comp)
}

function rsyn_compile(re: RegSyntaxRegexp) -> Result<RegSyntaxProg, RegSyntaxError> {
    let mutable insts: [RegSyntaxInst] = []
    let mutable comp = RSynCompiler(insts: insts, num_cap: 2)
    let root = rsyn_compile_node(comp, re)
    let dummy: [integer] = []
    let match_pc = rsyn_emit(comp, REGSYNTAX_INST_MATCH, 0, 0, dummy)
    rsyn_patch_frag(comp, root, match_pc)
    return Result.ok(value: RegSyntaxProg(inst: comp.insts, start: root.entry, num_cap: comp.num_cap))
}

function rsyn_quote_runes(runes: [integer]) -> string {
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable i = 0
    while i < runes.length() {
        let code = runes[i]
        if code == 34 then { out.append("\\\"") }
        else if code == 92 then { out.append("\\\\") }
        else if code == 10 then { out.append("\\n") }
        else if code == 13 then { out.append("\\r") }
        else if code == 9 then { out.append("\\t") }
        else if code >= 32 and code < 127 then { out.append_char(code as character) }
        else { out.append("\\u{{" + regsyntax.hex(code) + "}}") }
        i += 1
    }
    out.append_char('"')
    return out.to_string()
}

function rsyn_inst_string(inst: RegSyntaxInst) -> string {
    let op = inst.op
    if op == REGSYNTAX_INST_ALT then { return "alt -> " + string(inst.out) + ", " + string(inst.arg) }
    if op == REGSYNTAX_INST_ALT_MATCH then { return "altmatch -> " + string(inst.out) + ", " + string(inst.arg) }
    if op == REGSYNTAX_INST_CAPTURE then { return "cap " + string(inst.arg) + " -> " + string(inst.out) }
    if op == REGSYNTAX_INST_EMPTY_WIDTH then { return "empty " + string(inst.arg) + " -> " + string(inst.out) }
    if op == REGSYNTAX_INST_MATCH then { return "match" }
    if op == REGSYNTAX_INST_FAIL then { return "fail" }
    if op == REGSYNTAX_INST_NOP then { return "nop -> " + string(inst.out) }
    if op == REGSYNTAX_INST_RUNE then {
        let suffix = ""
        let mutable fold = ""
        if (inst.arg & REGSYNTAX_FLAG_FOLD_CASE) != 0 then { fold = "/i" }
        return "rune " + rsyn_quote_runes(inst.rune) + fold + " -> " + string(inst.out)
    }
    if op == REGSYNTAX_INST_RUNE1 then { return "rune1 " + rsyn_quote_runes(inst.rune) + " -> " + string(inst.out) }
    if op == REGSYNTAX_INST_RUNE_ANY then { return "any -> " + string(inst.out) }
    if op == REGSYNTAX_INST_RUNE_ANY_NOT_NL then { return "anynotnl -> " + string(inst.out) }
    return regsyntax.inst_op_string(op)
}

function rsyn_prog_start_cond(prog: RegSyntaxProg) -> integer {
    let mutable flag = 0
    let mutable pc = prog.start
    let mutable running = pc >= 0 and pc < prog.inst.length()
    let mutable guard = 0
    while running and guard < 10000 {
        let inst = prog.inst[pc]
        if inst.op == REGSYNTAX_INST_EMPTY_WIDTH then {
            flag = flag | inst.arg
            pc = inst.out
            guard += 1
        } else if inst.op == REGSYNTAX_INST_FAIL then {
            return 255
        } else if inst.op == REGSYNTAX_INST_CAPTURE or inst.op == REGSYNTAX_INST_NOP then {
            pc = inst.out
            guard += 1
        } else {
            running = false
        }
        if pc < 0 or pc >= prog.inst.length() then { running = false }
    }
    return flag
}

function rsyn_prog_prefix(prog: RegSyntaxProg) -> (string, boolean) {
    let mutable pc = prog.start
    let mutable guard = 0
    while pc >= 0 and pc < prog.inst.length() and guard < 10000 {
        let inst = prog.inst[pc]
        if inst.op == REGSYNTAX_INST_NOP or inst.op == REGSYNTAX_INST_CAPTURE then {
            pc = inst.out
            guard += 1
        } else {
            break
        }
    }
    if pc < 0 or pc >= prog.inst.length() then { return ("", false) }
    let inst = prog.inst[pc]
    if inst.op != REGSYNTAX_INST_RUNE and inst.op != REGSYNTAX_INST_RUNE1 then {
        return ("", inst.op == REGSYNTAX_INST_MATCH)
    }
    if inst.rune.length() != 1 or (inst.arg & REGSYNTAX_FLAG_FOLD_CASE) != 0 then {
        return ("", false)
    }
    let mutable out = new_string_builder()
    let mutable current = inst
    let mutable running = true
    let mutable steps = 0
    while running and steps < 10000 {
        if current.op == REGSYNTAX_INST_RUNE or current.op == REGSYNTAX_INST_RUNE1 then {
            if current.rune.length() == 1 and (current.arg & REGSYNTAX_FLAG_FOLD_CASE) == 0 then {
                out.append_char(current.rune[0] as character)
                let mutable next_pc = current.out
                let mutable guard = 0
                while next_pc >= 0 and next_pc < prog.inst.length() and guard < 10000 {
                    let ni = prog.inst[next_pc]
                    if ni.op == REGSYNTAX_INST_NOP or ni.op == REGSYNTAX_INST_CAPTURE then {
                        next_pc = ni.out
                        guard += 1
                    } else {
                        break
                    }
                }
                if next_pc >= 0 and next_pc < prog.inst.length() then {
                    current = prog.inst[next_pc]
                } else {
                    running = false
                }
            } else {
                running = false
            }
        } else {
            running = false
        }
        steps += 1
    }
    let complete = current.op == REGSYNTAX_INST_MATCH
    return (out.to_string(), complete)
}

function rsyn_prog_string(prog: RegSyntaxProg) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < prog.inst.length() {
        let pc_text = string(i)
        let mutable prefix = ""
        let mutable pad = 3 - pc_text.length()
        while pad > 0 {
            prefix = prefix + " "
            pad -= 1
        }
        if i == prog.start then { prefix = prefix + pc_text + "*" } else { prefix = prefix + pc_text }
        out.append(prefix + "\t" + rsyn_inst_string(prog.inst[i]) + "\n")
        i += 1
    }
    return out.to_string()
}

function rsyn_regexp_rune0(re: RegSyntaxRegexp) -> [integer] {
    let mutable out: [integer] = []
    if re.op == REGSYNTAX_OP_LITERAL or re.op == REGSYNTAX_OP_CHAR_CLASS then {
        if re.rune.length() > 0 then { out.push(re.rune[0]) }
        if re.rune.length() > 1 then { out.push(re.rune[1]) }
    }
    return out
}

function rsyn_regexp_sub0(re: RegSyntaxRegexp) -> Option<RegSyntaxRegexp> {
    if re.sub.length() > 0 then { return Option.some(value: re.sub[0]) }
    return Option.none
}
