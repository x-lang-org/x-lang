// X standard library: capture-group capable regular expression matcher
// (module regexcap)
//
// Implements the submatch surface of Go's regexp package (Find*Submatch and
// FindAll*Submatch) with a real backtracking matcher carrying capture slots.
// Patterns are parsed into a capture-aware AST (groups, alternation,
// repetition, character classes via the core regex parser, anchors, \b/\B)
// and compiled to bytecode with SAVE_START/SAVE_END capture instructions.
// Matching is leftmost-first with greedy/non-greedy quantifiers.

module regexcap

import bytes
import goregexp
import regex
import strings

constant REGEXCAP_EMPTY = 0
constant REGEXCAP_SET = 1
constant REGEXCAP_CONCAT = 2
constant REGEXCAP_ALT = 3
constant REGEXCAP_GROUP = 4
constant REGEXCAP_REPEAT = 5
constant REGEXCAP_BOL = 6
constant REGEXCAP_EOL = 7
constant REGEXCAP_WORD_BOUNDARY = 8
constant REGEXCAP_NO_WORD_BOUNDARY = 9
constant REGEXCAP_MBOL = 10
constant REGEXCAP_MEOL = 11

constant REGEXCAP_OP_CHAR = 0
constant REGEXCAP_OP_SPLIT = 1
constant REGEXCAP_OP_JMP = 2
constant REGEXCAP_OP_SAVE_START = 3
constant REGEXCAP_OP_SAVE_END = 4
constant REGEXCAP_OP_BOL = 5
constant REGEXCAP_OP_EOL = 6
constant REGEXCAP_OP_MATCH = 7
constant REGEXCAP_OP_WORD_BOUNDARY = 8
constant REGEXCAP_OP_NO_WORD_BOUNDARY = 9
constant REGEXCAP_OP_MBOL = 10
constant REGEXCAP_OP_MEOL = 11

record CapNode {
    kind: integer,
    set: RegexSet,
    children: [CapNode],
    minimum: integer,
    maximum: integer,
    greedy: boolean,
    group: integer,
}

record CapParser {
    pattern: string,
    pos: integer,
    next_cap: integer,
    case_insensitive: boolean,
    multiline: boolean,
    dotall: boolean,
}

record CapInst {
    op: integer,
    set: RegexSet,
    x: integer,
    y: integer,
    arg: integer,
}

record CapProg {
    insts: [CapInst],
    start: integer,
    num_groups: integer,
}

record CapCompiler {
    insts: [CapInst],
    num_groups: integer,
}

record CapExec {
    prog: CapProg,
    text: string,
    steps: integer,
}

record CapResult {
    end: integer,
    caps: [integer],
}

record RegexCapFindState {
    prog: CapProg,
    text: string,
    pos: integer,
}

function regexcap_node(kind: integer) -> CapNode {
    return CapNode(kind: kind, set: regex.set_single(0), children: [], minimum: 0, maximum: -1, greedy: true, group: -1)
}

function regexcap_word_char(code: integer) -> boolean {
    if code >= 48 and code <= 57 then { return true }
    if code >= 65 and code <= 90 then { return true }
    if code >= 97 and code <= 122 then { return true }
    return code == 95
}

function regexcap_impossible_node() -> CapNode {
    let mutable mut_node = regexcap_node(REGEXCAP_SET)
    mut_node.set = regex.set_empty()
    return mut_node
}

function regexcap_fold_node(node: CapNode, case_insensitive: boolean) -> CapNode {
    if not case_insensitive then { return node }
    if node.kind == REGEXCAP_SET then {
        return CapNode(kind: REGEXCAP_SET, set: regex.fold_ascii_set(node.set), children: node.children, minimum: node.minimum, maximum: node.maximum, greedy: node.greedy, group: node.group)
    }
    return node
}

function regexcap_parse_atom(mutable p: CapParser) -> CapNode {
    let pattern = p.pattern
    let length = pattern.length()
    let ch = pattern[p.pos]
    if ch == '(' then {
        p.pos += 1
        let mutable capture = true
        let mutable empty_group = false
        let mutable scoped = false
        let saved_ci = p.case_insensitive
        let saved_ml = p.multiline
        let saved_dot = p.dotall
        if p.pos < length and pattern[p.pos] == '?' then {
            p.pos += 1
            if p.pos >= length then { return regexcap_impossible_node() }
            let kind = pattern[p.pos]
            if kind == ':' then {
                p.pos += 1
                capture = false
            } else if kind == 'P' and p.pos + 1 < length and pattern[p.pos + 1] == '<' then {
                let mutable gt = p.pos + 2
                while gt < length and pattern[gt] != '>' {
                    gt += 1
                }
                if gt < length then { p.pos = gt + 1 }
                capture = true
            } else if kind == '=' or kind == '!' or kind == '>' or kind == '#' or (kind == '<' and p.pos + 1 < length and (pattern[p.pos + 1] == '=' or pattern[p.pos + 1] == '!')) then {
                // Look-around, atomic groups and comments are not part of
                // RE2/Go regexp; consume the group and make it never match.
                let mutable depth = 1
                while p.pos < length and depth > 0 {
                    if pattern[p.pos] == '\\' and p.pos + 1 < length then {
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
                return regexcap_impossible_node()
            } else {
                // Inline flags such as (?i), (?m), (?i:...) and (?-i).
                let mutable negate = false
                let mutable scanning = true
                while p.pos < length and scanning {
                    let flag = pattern[p.pos]
                    if flag == ':' then {
                        p.pos += 1
                        capture = false
                        scoped = true
                        scanning = false
                    } else if flag == ')' then {
                        p.pos += 1
                        empty_group = true
                        scanning = false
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
                        // Unknown flag/group form: make it never match.
                        return regexcap_impossible_node()
                    }
                }
            }
        }
        if empty_group then { return regexcap_node(REGEXCAP_EMPTY) }
        let mutable group_index = -1
        if capture then {
            group_index = p.next_cap
            p.next_cap += 1
        }
        let child = regexcap_parse_alt(p)
        if p.pos < length and pattern[p.pos] == ')' then { p.pos += 1 }
        if scoped then {
            p.case_insensitive = saved_ci
            p.multiline = saved_ml
            p.dotall = saved_dot
        }
        if capture then {
            let mutable parts: [CapNode] = []
            parts.push(child)
            return CapNode(kind: REGEXCAP_GROUP, set: regex.set_single(0), children: parts, minimum: 0, maximum: -1, greedy: true, group: group_index)
        }
        return child
    }
    if ch == '[' then {
        let parsed = regex.parse_class(pattern, p.pos)
        p.pos = parsed.next_pos
        let mutable node = regexcap_node(REGEXCAP_SET)
        node.set = parsed.set
        if p.case_insensitive then { node.set = regex.fold_ascii_set(node.set) }
        return node
    }
    if ch == '.' then {
        p.pos += 1
        let mutable node = regexcap_node(REGEXCAP_SET)
        if p.dotall then { node.set = regex.set_all_scalars() } else { node.set = regex.set_dot() }
        return node
    }
    if ch == '^' then {
        p.pos += 1
        if p.multiline then { return regexcap_node(REGEXCAP_MBOL) }
        return regexcap_node(REGEXCAP_BOL)
    }
    if ch == '$' then {
        p.pos += 1
        if p.multiline then { return regexcap_node(REGEXCAP_MEOL) }
        return regexcap_node(REGEXCAP_EOL)
    }
    if ch == '\\' then {
        if p.pos + 1 < length then {
            let next = pattern[p.pos + 1]
            if next == 'b' then {
                p.pos += 2
                return regexcap_node(REGEXCAP_WORD_BOUNDARY)
            }
            if next == 'B' then {
                p.pos += 2
                return regexcap_node(REGEXCAP_NO_WORD_BOUNDARY)
            }
            if next == 'A' then {
                p.pos += 2
                return regexcap_node(REGEXCAP_BOL)
            }
            if next == 'z' then {
                p.pos += 2
                return regexcap_node(REGEXCAP_EOL)
            }
            if next == 'p' or next == 'P' then {
                let parsed = regex.parse_property_escape(pattern, p.pos + 2, next == 'P')
                p.pos = parsed.next_pos
                when parsed.node is {
                    RegexNode.regex_set_node(set) => {
                        let mutable mut_node = regexcap_node(REGEXCAP_SET)
                        mut_node.set = set
                        return regexcap_fold_node(mut_node, p.case_insensitive)
                    }
                    _ => { return regexcap_impossible_node() }
                }
            }
            if next >= '1' and next <= '9' then {
                p.pos += 2
                return regexcap_impossible_node()
            }
        }
        let parsed = regex.parse_escape_node(pattern, p.pos + 1)
        p.pos = parsed.next_pos
        let node = parsed.node
        when node is {
            RegexNode.regex_set_node(set) => {
                let mutable mut_out = regexcap_node(REGEXCAP_SET)
                mut_out.set = set
                return regexcap_fold_node(mut_out, p.case_insensitive)
            }
            RegexNode.regex_bol_node => { return regexcap_node(REGEXCAP_BOL) }
            RegexNode.regex_eol_node => { return regexcap_node(REGEXCAP_EOL) }
            _ => {
                let mutable mut_out = regexcap_node(REGEXCAP_SET)
                mut_out.set = regex.set_single(92)
                return mut_out
            }
        }
    }
    p.pos += 1
    let mutable mut_node = regexcap_node(REGEXCAP_SET)
    mut_node.set = regex.set_single(ch as integer)
    return regexcap_fold_node(mut_node, p.case_insensitive)
}

function regexcap_parse_quantified(mutable p: CapParser) -> CapNode {
    let length = p.pattern.length()
    let atom = regexcap_parse_atom(p)
    if p.pos >= length then { return atom }
    let ch = p.pattern[p.pos]
    let mutable minimum = 0
    let mutable maximum = -1
    let mutable matched = true
    if ch == '*' then {
        p.pos += 1
        minimum = 0
        maximum = -1
    } else if ch == '+' then {
        p.pos += 1
        minimum = 1
        maximum = -1
    } else if ch == '?' then {
        p.pos += 1
        minimum = 0
        maximum = 1
    } else if ch == '{' then {
        let braces = regex.parse_braces(p.pattern, p.pos)
        if braces.valid then {
            minimum = braces.minimum
            maximum = braces.maximum
            p.pos = braces.next_pos
        } else {
            matched = false
        }
    } else {
        matched = false
    }
    if not matched then { return atom }
    let mutable greedy = true
    if p.pos < length and p.pattern[p.pos] == '?' then {
        greedy = false
        p.pos += 1
    }
    let mutable parts: [CapNode] = []
    parts.push(atom)
    return CapNode(kind: REGEXCAP_REPEAT, set: regex.set_single(0), children: parts, minimum: minimum, maximum: maximum, greedy: greedy, group: -1)
}

function regexcap_parse_sequence(mutable p: CapParser) -> CapNode {
    let length = p.pattern.length()
    let mutable parts: [CapNode] = []
    while p.pos < length {
        let ch = p.pattern[p.pos]
        if ch == '|' or ch == ')' then {
            break
        }
        let part = regexcap_parse_quantified(p)
        parts.push(part)
    }
    if parts.length() == 1 then { return parts[0] }
    if parts.length() == 0 then { return regexcap_node(REGEXCAP_EMPTY) }
    return CapNode(kind: REGEXCAP_CONCAT, set: regex.set_single(0), children: parts, minimum: 0, maximum: -1, greedy: true, group: -1)
}

function regexcap_parse_alt(mutable p: CapParser) -> CapNode {
    let length = p.pattern.length()
    let mutable branches: [CapNode] = []
    branches.push(regexcap_parse_sequence(p))
    while p.pos < length and p.pattern[p.pos] == '|' {
        p.pos += 1
        branches.push(regexcap_parse_sequence(p))
    }
    if branches.length() == 1 then { return branches[0] }
    return CapNode(kind: REGEXCAP_ALT, set: regex.set_single(0), children: branches, minimum: 0, maximum: -1, greedy: true, group: -1)
}

function regexcap_parse(pattern: string) -> CapNode {
    let mutable p = CapParser(pattern: pattern, pos: 0, next_cap: 1, case_insensitive: false, multiline: false, dotall: false)
    let node = regexcap_parse_alt(p)
    if p.pos < pattern.length() then {
        // Trailing unmatched ')' is ignored like an empty tail.
    }
    return node
}

function regexcap_parse_group_count(pattern: string) -> integer {
    let mutable p = CapParser(pattern: pattern, pos: 0, next_cap: 1, case_insensitive: false, multiline: false, dotall: false)
    let node = regexcap_parse_alt(p)
    return p.next_cap
}

function regexcap_emit(mutable c: CapCompiler, op: integer, set: RegexSet, x: integer, y: integer, arg: integer) -> integer {
    let index = c.insts.length()
    c.insts.push(CapInst(op: op, set: set, x: x, y: y, arg: arg))
    return index
}

function regexcap_patch_x(mutable c: CapCompiler, index: integer, value: integer) {
    c.insts[index].x = value
}

function regexcap_patch_y(mutable c: CapCompiler, index: integer, value: integer) {
    c.insts[index].y = value
}

function regexcap_compile_node(mutable c: CapCompiler, node: CapNode) {
    let dummy = regex.set_single(0)
    if node.kind == REGEXCAP_EMPTY then { return }
    if node.kind == REGEXCAP_SET then {
        regexcap_emit(c, REGEXCAP_OP_CHAR, node.set, 0, 0, 0)
        return
    }
    if node.kind == REGEXCAP_BOL then {
        regexcap_emit(c, REGEXCAP_OP_BOL, dummy, 0, 0, 0)
        return
    }
    if node.kind == REGEXCAP_EOL then {
        regexcap_emit(c, REGEXCAP_OP_EOL, dummy, 0, 0, 0)
        return
    }
    if node.kind == REGEXCAP_MBOL then {
        regexcap_emit(c, REGEXCAP_OP_MBOL, dummy, 0, 0, 0)
        return
    }
    if node.kind == REGEXCAP_MEOL then {
        regexcap_emit(c, REGEXCAP_OP_MEOL, dummy, 0, 0, 0)
        return
    }
    if node.kind == REGEXCAP_WORD_BOUNDARY then {
        regexcap_emit(c, REGEXCAP_OP_WORD_BOUNDARY, dummy, 0, 0, 0)
        return
    }
    if node.kind == REGEXCAP_NO_WORD_BOUNDARY then {
        regexcap_emit(c, REGEXCAP_OP_NO_WORD_BOUNDARY, dummy, 0, 0, 0)
        return
    }
    if node.kind == REGEXCAP_CONCAT then {
        let mutable i = 0
        while i < node.children.length() {
            regexcap_compile_node(c, node.children[i])
            i += 1
        }
        return
    }
    if node.kind == REGEXCAP_GROUP then {
        regexcap_emit(c, REGEXCAP_OP_SAVE_START, dummy, 0, 0, node.group)
        let mutable i = 0
        while i < node.children.length() {
            regexcap_compile_node(c, node.children[i])
            i += 1
        }
        regexcap_emit(c, REGEXCAP_OP_SAVE_END, dummy, 0, 0, node.group)
        return
    }
    if node.kind == REGEXCAP_ALT then {
        let mutable jump_pcs: [integer] = []
        let mutable i = 0
        while i < node.children.length() {
            if i + 1 < node.children.length() then {
                let split_pc = regexcap_emit(c, REGEXCAP_OP_SPLIT, dummy, 0, 0, 0)
                regexcap_patch_x(c, split_pc, c.insts.length())
                regexcap_compile_node(c, node.children[i])
                let jump_pc = regexcap_emit(c, REGEXCAP_OP_JMP, dummy, 0, 0, 0)
                jump_pcs.push(jump_pc)
                regexcap_patch_y(c, split_pc, c.insts.length())
            } else {
                regexcap_compile_node(c, node.children[i])
            }
            i += 1
        }
        let end_pc = c.insts.length()
        let mutable j = 0
        while j < jump_pcs.length() {
            regexcap_patch_x(c, jump_pcs[j], end_pc)
            j += 1
        }
        return
    }
    if node.kind == REGEXCAP_REPEAT then {
        if node.children.length() == 0 then { return }
        let child = node.children[0]
        let mutable copies = 0
        while copies < node.minimum {
            regexcap_compile_node(c, child)
            copies += 1
        }
        if node.maximum < 0 then {
            let split_pc = regexcap_emit(c, REGEXCAP_OP_SPLIT, dummy, 0, 0, 0)
            let body_pc = c.insts.length()
            regexcap_compile_node(c, child)
            let jump_pc = regexcap_emit(c, REGEXCAP_OP_JMP, dummy, split_pc, 0, 0)
            let after_pc = c.insts.length()
            if node.greedy then {
                regexcap_patch_x(c, split_pc, body_pc)
                regexcap_patch_y(c, split_pc, after_pc)
            } else {
                regexcap_patch_x(c, split_pc, after_pc)
                regexcap_patch_y(c, split_pc, body_pc)
            }
        } else {
            let mutable optionals = node.maximum - node.minimum
            while optionals > 0 {
                let split_pc = regexcap_emit(c, REGEXCAP_OP_SPLIT, dummy, 0, 0, 0)
                let body_pc = c.insts.length()
                regexcap_compile_node(c, child)
                let after_pc = c.insts.length()
                if node.greedy then {
                    regexcap_patch_x(c, split_pc, body_pc)
                    regexcap_patch_y(c, split_pc, after_pc)
                } else {
                    regexcap_patch_x(c, split_pc, after_pc)
                    regexcap_patch_y(c, split_pc, body_pc)
                }
                optionals -= 1
            }
        }
        return
    }
}

function regexcap_compile_prog(pattern: string) -> CapProg {
    let mutable parser = CapParser(pattern: pattern, pos: 0, next_cap: 1, case_insensitive: false, multiline: false, dotall: false)
    let root = regexcap_parse_alt(parser)
    let num_groups = parser.next_cap
    let dummy = regex.set_single(0)
    let mutable insts: [CapInst] = []
    let mutable comp = CapCompiler(insts: insts, num_groups: num_groups)
    regexcap_emit(comp, REGEXCAP_OP_SAVE_START, dummy, 0, 0, 0)
    regexcap_compile_node(comp, root)
    regexcap_emit(comp, REGEXCAP_OP_SAVE_END, dummy, 0, 0, 0)
    regexcap_emit(comp, REGEXCAP_OP_MATCH, dummy, 0, 0, 0)
    return CapProg(insts: comp.insts, start: 0, num_groups: num_groups)
}

function regexcap_copy_ints(src: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < src.length() {
        out.push(src[i])
        i += 1
    }
    return out
}

function regexcap_exec_pc(mutable ex: CapExec, pc: integer, pos: integer, caps: [integer]) -> Option<CapResult> {
    ex.steps += 1
    if ex.steps > 2000000 then { return Option.none }
    if pc < 0 or pc >= ex.prog.insts.length() then { return Option.none }
    let inst = ex.prog.insts[pc]
    let op = inst.op
    if op == REGEXCAP_OP_MATCH then {
        return Option.some(value: CapResult(end: pos, caps: caps))
    }
    if op == REGEXCAP_OP_CHAR then {
        if pos < ex.text.length() then {
            let code = ex.text[pos] as integer
            if regex.set_matches(inst.set, code) then {
                return regexcap_exec_pc(ex, pc + 1, pos + 1, caps)
            }
        }
        return Option.none
    }
    if op == REGEXCAP_OP_JMP then {
        return regexcap_exec_pc(ex, inst.x, pos, caps)
    }
    if op == REGEXCAP_OP_SPLIT then {
        let first = regexcap_exec_pc(ex, inst.x, pos, caps)
        when first is {
            Option.some(value: _) => { return first }
            Option.none => { }
        }
        return regexcap_exec_pc(ex, inst.y, pos, caps)
    }
    if op == REGEXCAP_OP_SAVE_START or op == REGEXCAP_OP_SAVE_END then {
        let mutable updated = regexcap_copy_ints(caps)
        let mutable slot = inst.arg * 2
        if op == REGEXCAP_OP_SAVE_END then { slot += 1 }
        if slot >= 0 and slot < updated.length() then {
            updated[slot] = pos
        }
        return regexcap_exec_pc(ex, pc + 1, pos, updated)
    }
    if op == REGEXCAP_OP_BOL then {
        if pos == 0 then { return regexcap_exec_pc(ex, pc + 1, pos, caps) }
        return Option.none
    }
    if op == REGEXCAP_OP_EOL then {
        if pos == ex.text.length() then { return regexcap_exec_pc(ex, pc + 1, pos, caps) }
        return Option.none
    }
    if op == REGEXCAP_OP_MBOL then {
        if pos == 0 or ex.text[pos - 1] == '\n' then { return regexcap_exec_pc(ex, pc + 1, pos, caps) }
        return Option.none
    }
    if op == REGEXCAP_OP_MEOL then {
        if pos == ex.text.length() or ex.text[pos] == '\n' then { return regexcap_exec_pc(ex, pc + 1, pos, caps) }
        return Option.none
    }
    if op == REGEXCAP_OP_WORD_BOUNDARY or op == REGEXCAP_OP_NO_WORD_BOUNDARY then {
        let mutable before = false
        let mutable after = false
        if pos > 0 then { before = regexcap_word_char(ex.text[pos - 1] as integer) }
        if pos < ex.text.length() then { after = regexcap_word_char(ex.text[pos] as integer) }
        let boundary = before != after
        if (op == REGEXCAP_OP_WORD_BOUNDARY and boundary) or (op == REGEXCAP_OP_NO_WORD_BOUNDARY and not boundary) then {
            return regexcap_exec_pc(ex, pc + 1, pos, caps)
        }
        return Option.none
    }
    return Option.none
}

function regexcap_find_from_prog(prog: CapProg, text: string, start: integer) -> Option<CapResult> {
    let mutable s = start
    if s < 0 then { s = 0 }
    while s <= text.length() {
        let mutable caps: [integer] = []
        let mutable k = 0
        while k < prog.num_groups * 2 {
            caps.push(-1)
            k += 1
        }
        let mutable ex = CapExec(prog: prog, text: text, steps: 0)
        let result = regexcap_exec_pc(ex, prog.start, s, caps)
        when result is {
            Option.some(value: _) => { return result }
            Option.none => { }
        }
        s += 1
    }
    return Option.none
}

function regexcap_group_string(text: string, caps: [integer], group: integer) -> string {
    let slot = group * 2
    if slot + 1 >= caps.length() then { return "" }
    let start = caps[slot]
    let end = caps[slot + 1]
    if start < 0 or end < 0 or end < start or end > text.length() then { return "" }
    return text[from start until end]
}

function regexcap_group_index(caps: [integer], group: integer) -> integer {
    let slot = group * 2
    if slot + 1 >= caps.length() then { return -1 }
    return caps[slot]
}

function regexcap_group_index_end(caps: [integer], group: integer) -> integer {
    let slot = group * 2 + 1
    if slot >= caps.length() then { return -1 }
    return caps[slot]
}

function regexcap_result_strings(prog: CapProg, text: string, result: CapResult) -> [string] {
    let mutable out: [string] = []
    let mutable g = 0
    while g < prog.num_groups {
        out.push(regexcap_group_string(text, result.caps, g))
        g += 1
    }
    return out
}

function regexcap_result_indices(prog: CapProg, result: CapResult) -> [integer] {
    let mutable out: [integer] = []
    let mutable g = 0
    while g < prog.num_groups {
        out.push(regexcap_group_index(result.caps, g))
        out.push(regexcap_group_index_end(result.caps, g))
        g += 1
    }
    return out
}

function regexcap_bytes_to_text(data: Bytes) -> string {
    when bytes.to_string(data) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function regexcap_strings_to_bytes(groups: [string]) -> [Bytes] {
    let mutable out: [Bytes] = []
    let mutable i = 0
    while i < groups.length() {
        out.push(bytes.from_string(groups[i]))
        i += 1
    }
    return out
}

// --- public Go regexp.Regexp submatch methods ---

function regexcap_find_string_submatch(r: Regexp2, text: string) -> [string] {
    let prog = regexcap_compile_prog(r.pattern)
    let found = regexcap_find_from_prog(prog, text, 0)
    when found is {
        Option.some(value: result) => { return regexcap_result_strings(prog, text, result) }
        Option.none => { return [] }
    }
    return []
}

function regexcap_find_string_submatch_index(r: Regexp2, text: string) -> [integer] {
    let prog = regexcap_compile_prog(r.pattern)
    let found = regexcap_find_from_prog(prog, text, 0)
    when found is {
        Option.some(value: result) => { return regexcap_result_indices(prog, result) }
        Option.none => { return [] }
    }
    return []
}

function regexcap_find_submatch(r: Regexp2, data: Bytes) -> [Bytes] {
    let text = regexcap_bytes_to_text(data)
    let groups = regexcap_find_string_submatch(r, text)
    return regexcap_strings_to_bytes(groups)
}

function regexcap_find_submatch_index(r: Regexp2, data: Bytes) -> [integer] {
    return regexcap_find_string_submatch_index(r, regexcap_bytes_to_text(data))
}

function regexcap_find_all_string_submatch(r: Regexp2, text: string, n: integer) -> [[string]] {
    let mutable out: [[string]] = []
    if n == 0 then { return out }
    let prog = regexcap_compile_prog(r.pattern)
    let mutable pos = 0
    let mutable continuing = true
    while continuing and pos <= text.length() {
        if n > 0 and out.length() >= n then { continuing = false }
        else {
            let found = regexcap_find_from_prog(prog, text, pos)
            when found is {
                Option.some(value: result) => {
                    out.push(regexcap_result_strings(prog, text, result))
                    let start = regexcap_group_index(result.caps, 0)
                    let end = regexcap_group_index_end(result.caps, 0)
                    if end == start then {
                        pos = start + 1
                    } else {
                        pos = end
                    }
                }
                Option.none => { continuing = false }
            }
        }
    }
    return out
}

function regexcap_find_all_string_submatch_index(r: Regexp2, text: string, n: integer) -> [[integer]] {
    let mutable out: [[integer]] = []
    if n == 0 then { return out }
    let prog = regexcap_compile_prog(r.pattern)
    let mutable pos = 0
    let mutable continuing = true
    while continuing and pos <= text.length() {
        if n > 0 and out.length() >= n then { continuing = false }
        else {
            let found = regexcap_find_from_prog(prog, text, pos)
            when found is {
                Option.some(value: result) => {
                    out.push(regexcap_result_indices(prog, result))
                    let start = regexcap_group_index(result.caps, 0)
                    let end = regexcap_group_index_end(result.caps, 0)
                    if end == start then {
                        pos = start + 1
                    } else {
                        pos = end
                    }
                }
                Option.none => { continuing = false }
            }
        }
    }
    return out
}

function regexcap_find_all_submatch(r: Regexp2, data: Bytes, n: integer) -> [[Bytes]] {
    let text = regexcap_bytes_to_text(data)
    let rows = regexcap_find_all_string_submatch(r, text, n)
    let mutable out: [[Bytes]] = []
    let mutable i = 0
    while i < rows.length() {
        out.push(regexcap_strings_to_bytes(rows[i]))
        i += 1
    }
    return out
}

function regexcap_find_all_submatch_index(r: Regexp2, data: Bytes, n: integer) -> [[integer]] {
    return regexcap_find_all_string_submatch_index(r, regexcap_bytes_to_text(data), n)
}

function regexcap_num_subexp(r: Regexp2) -> integer {
    return regexcap_parse_group_count(r.pattern) - 1
}
