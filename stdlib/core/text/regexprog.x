// X standard library: regexp/syntax parser and RE2 bytecode compiler
// (module regexprog)
//
// Implements regexp/syntax.Parse, Compile, Prog (Prefix, StartCond, String)
// and Inst.String.  Patterns are parsed into the RegSyntaxRegexp AST via the
// capture-aware parser in regexcap, converted into RE2-style syntax nodes
// (Literal, CharClass, AnyCharNotNL, Capture, Star/Plus/Quest/Repeat,
// Concat, Alternate, anchors and word-boundary/empty-width assertions), and
// compiled to RE2 instructions with patch-list continuations, matching Go's
// compiler layout: Fail at index 0, Capture instructions for submatches,
// Rune1/RuneAny/RuneAnyNotNL specializations, Alt/Capture/Nop/EmptyWidth.

module regexprog

import regex
import regexcap
import regsyntax
import strings

constant REGEXPROG_MAX_RUNE = 1114111
constant REGEXPROG_FLAG_NON_GREEDY = 32
constant REGEXPROG_FLAG_ONE_LINE = 16

record GoRegexpProg {
    insts: [RegSyntaxInst],
    start: integer,
    num_cap: integer,
}

record RegexProgCompiler {
    insts: [RegSyntaxInst],
    num_cap: integer,
}

record RegexProgFrag {
    start: integer,
    patches: [integer],
    nullable: boolean,
}

function regexprog_fail_frag() -> RegexProgFrag {
    return RegexProgFrag(start: 0, patches: [], nullable: false)
}

function regexprog_inst(mutable c: RegexProgCompiler, op: integer) -> RegexProgFrag {
    let index = c.insts.length()
    c.insts.push(RegSyntaxInst(op: op, out: 0, arg: 0, rune: []))
    let mutable patches: [integer] = []
    patches.push(index * 2)
    return RegexProgFrag(start: index, patches: patches, nullable: true)
}

function regexprog_patch(mutable c: RegexProgCompiler, patches: [integer], target: integer) {
    let mutable i = 0
    while i < patches.length() {
        let code = patches[i]
        let pc = code / 2
        let which = code % 2
        if pc >= 0 and pc < c.insts.length() then {
            if which == 0 then {
                c.insts[pc].out = target
            } else {
                c.insts[pc].arg = target
            }
        }
        i += 1
    }
}

function regexprog_append_patches(a: [integer], b: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i])
        i += 1
    }
    i = 0
    while i < b.length() {
        out.push(b[i])
        i += 1
    }
    return out
}

function regexprog_concat_frag(mutable c: RegexProgCompiler, f1: RegexProgFrag, f2: RegexProgFrag) -> RegexProgFrag {
    if f1.start == 0 or f2.start == 0 then { return regexprog_fail_frag() }
    regexprog_patch(c, f1.patches, f2.start)
    return RegexProgFrag(start: f1.start, patches: f2.patches, nullable: f1.nullable and f2.nullable)
}

function regexprog_alt_frag(mutable c: RegexProgCompiler, f1: RegexProgFrag, f2: RegexProgFrag) -> RegexProgFrag {
    if f1.start == 0 then { return f2 }
    if f2.start == 0 then { return f1 }
    let index = c.insts.length()
    c.insts.push(RegSyntaxInst(op: regsyntax.INST_ALT, out: f1.start, arg: f2.start, rune: []))
    return RegexProgFrag(start: index, patches: regexprog_append_patches(f1.patches, f2.patches), nullable: f1.nullable or f2.nullable)
}

function regexprog_quest_frag(mutable c: RegexProgCompiler, f1: RegexProgFrag, nongreedy: boolean) -> RegexProgFrag {
    let index = c.insts.length()
    let mutable alt = RegSyntaxInst(op: regsyntax.INST_ALT, out: 0, arg: 0, rune: [])
    let mutable own_patches: [integer] = []
    if nongreedy then {
        alt.arg = f1.start
        own_patches.push(index * 2)
    } else {
        alt.out = f1.start
        own_patches.push(index * 2 + 1)
    }
    c.insts.push(alt)
    return RegexProgFrag(start: index, patches: regexprog_append_patches(own_patches, f1.patches), nullable: true)
}

function regexprog_loop_frag(mutable c: RegexProgCompiler, f1: RegexProgFrag, nongreedy: boolean) -> RegexProgFrag {
    let index = c.insts.length()
    let mutable alt = RegSyntaxInst(op: regsyntax.INST_ALT, out: 0, arg: 0, rune: [])
    let mutable own_patches: [integer] = []
    if nongreedy then {
        alt.arg = f1.start
        own_patches.push(index * 2)
    } else {
        alt.out = f1.start
        own_patches.push(index * 2 + 1)
    }
    c.insts.push(alt)
    regexprog_patch(c, f1.patches, index)
    return RegexProgFrag(start: index, patches: own_patches, nullable: true)
}

function regexprog_star_frag(mutable c: RegexProgCompiler, f1: RegexProgFrag, nongreedy: boolean) -> RegexProgFrag {
    if f1.nullable then {
        return regexprog_quest_frag(c, regexprog_plus_frag(c, f1, nongreedy), nongreedy)
    }
    return regexprog_loop_frag(c, f1, nongreedy)
}

function regexprog_plus_frag(mutable c: RegexProgCompiler, f1: RegexProgFrag, nongreedy: boolean) -> RegexProgFrag {
    let loop_frag_result = regexprog_loop_frag(c, f1, nongreedy)
    return RegexProgFrag(start: f1.start, patches: loop_frag_result.patches, nullable: f1.nullable)
}

function regexprog_cap_frag(mutable c: RegexProgCompiler, arg: integer) -> RegexProgFrag {
    let f = regexprog_inst(c, regsyntax.INST_CAPTURE)
    c.insts[f.start].arg = arg
    if c.num_cap < arg + 1 then { c.num_cap = arg + 1 }
    return f
}

function regexprog_rune_frag(mutable c: RegexProgCompiler, runes: [integer], flags: integer) -> RegexProgFrag {
    let index = c.insts.length()
    let mutable eff_flags = flags & regsyntax.FLAG_FOLD_CASE
    if runes.length() != 1 then { eff_flags = 0 }
    c.insts.push(RegSyntaxInst(op: regsyntax.INST_RUNE, out: 0, arg: eff_flags, rune: runes))
    let mutable f = RegexProgFrag(start: index, patches: [index * 2], nullable: false)
    if eff_flags == 0 and (runes.length() == 1 or (runes.length() == 2 and runes[0] == runes[1])) then {
        c.insts[index].op = regsyntax.INST_RUNE1
    } else if runes.length() == 2 and runes[0] == 0 and runes[1] == REGEXPROG_MAX_RUNE then {
        c.insts[index].op = regsyntax.INST_RUNE_ANY
    } else if runes.length() == 4 and runes[0] == 0 and runes[1] == 9 and runes[2] == 11 and runes[3] == REGEXPROG_MAX_RUNE then {
        c.insts[index].op = regsyntax.INST_RUNE_ANY_NOT_NL
    }
    return f
}

function regexprog_single_rune_frag(mutable c: RegexProgCompiler, code: integer, flags: integer) -> RegexProgFrag {
    let mutable list: [integer] = []
    list.push(code)
    return regexprog_rune_frag(c, list, flags)
}

function regexprog_compile_ast(mutable c: RegexProgCompiler, re: RegSyntaxRegexp) -> RegexProgFrag {
    let op = re.op
    if op == regsyntax.OP_NOMATCH then { return regexprog_fail_frag() }
    if op == regsyntax.OP_EMPTY_MATCH then {
        return regexprog_inst(c, regsyntax.INST_NOP)
    }
    if op == regsyntax.OP_LITERAL then {
        if re.rune.length() == 0 then { return regexprog_inst(c, regsyntax.INST_NOP) }
        let mutable result = regexprog_single_rune_frag(c, re.rune[0], re.flags)
        let mutable i = 1
        while i < re.rune.length() {
            let next = regexprog_single_rune_frag(c, re.rune[i], re.flags)
            result = regexprog_concat_frag(c, result, next)
            i += 1
        }
        return result
    }
    if op == regsyntax.OP_CHAR_CLASS then {
        return regexprog_rune_frag(c, re.rune, re.flags)
    }
    if op == regsyntax.OP_ANY_CHAR_NOT_NL then {
        let mutable ranges: [integer] = []
        ranges.push(0)
        ranges.push(9)
        ranges.push(11)
        ranges.push(REGEXPROG_MAX_RUNE)
        return regexprog_rune_frag(c, ranges, 0)
    }
    if op == regsyntax.OP_ANY_CHAR then {
        let mutable ranges: [integer] = []
        ranges.push(0)
        ranges.push(REGEXPROG_MAX_RUNE)
        return regexprog_rune_frag(c, ranges, 0)
    }
    if op == regsyntax.OP_BEGIN_LINE then { return regexprog_empty_frag(c, regsyntax.EMPTY_BEGIN_LINE) }
    if op == regsyntax.OP_END_LINE then { return regexprog_empty_frag(c, regsyntax.EMPTY_END_LINE) }
    if op == regsyntax.OP_BEGIN_TEXT then { return regexprog_empty_frag(c, regsyntax.EMPTY_BEGIN_TEXT) }
    if op == regsyntax.OP_END_TEXT then { return regexprog_empty_frag(c, regsyntax.EMPTY_END_TEXT) }
    if op == regsyntax.OP_WORD_BOUNDARY then { return regexprog_empty_frag(c, regsyntax.EMPTY_WORD_BOUNDARY) }
    if op == regsyntax.OP_NO_WORD_BOUNDARY then { return regexprog_empty_frag(c, regsyntax.EMPTY_NO_WORD_BOUNDARY) }
    if op == regsyntax.OP_CAPTURE then {
        let bra = regexprog_cap_frag(c, re.cap * 2)
        let sub = regexprog_compile_ast(c, re.sub[0])
        let ket = regexprog_cap_frag(c, re.cap * 2 + 1)
        return regexprog_concat_frag(c, regexprog_concat_frag(c, bra, sub), ket)
    }
    if op == regsyntax.OP_STAR then {
        let sub = regexprog_compile_ast(c, re.sub[0])
        return regexprog_star_frag(c, sub, (re.flags & REGEXPROG_FLAG_NON_GREEDY) != 0)
    }
    if op == regsyntax.OP_PLUS then {
        let sub = regexprog_compile_ast(c, re.sub[0])
        return regexprog_plus_frag(c, sub, (re.flags & REGEXPROG_FLAG_NON_GREEDY) != 0)
    }
    if op == regsyntax.OP_QUEST then {
        let sub = regexprog_compile_ast(c, re.sub[0])
        return regexprog_quest_frag(c, sub, (re.flags & REGEXPROG_FLAG_NON_GREEDY) != 0)
    }
    if op == regsyntax.OP_REPEAT then {
        if re.sub.length() == 0 then { return regexprog_inst(c, regsyntax.INST_NOP) }
        let mutable result = regexprog_fail_frag()
        let mutable count = 0
        while count < re.min {
            let piece = regexprog_compile_ast(c, re.sub[0])
            if count == 0 then {
                result = piece
            } else {
                result = regexprog_concat_frag(c, result, piece)
            }
            count += 1
        }
        if re.max < 0 then {
            let piece = regexprog_star_frag(c, regexprog_compile_ast(c, re.sub[0]), (re.flags & REGEXPROG_FLAG_NON_GREEDY) != 0)
            if re.min == 0 then {
                result = piece
            } else {
                result = regexprog_concat_frag(c, result, piece)
            }
        } else {
            let mutable extra = re.max - re.min
            while extra > 0 {
                let piece = regexprog_quest_frag(c, regexprog_compile_ast(c, re.sub[0]), (re.flags & REGEXPROG_FLAG_NON_GREEDY) != 0)
                if re.min == 0 and extra == re.max - re.min then {
                    result = piece
                } else {
                    result = regexprog_concat_frag(c, result, piece)
                }
                extra -= 1
            }
        }
        if result.start == 0 then { return regexprog_inst(c, regsyntax.INST_NOP) }
        return result
    }
    if op == regsyntax.OP_CONCAT then {
        if re.sub.length() == 0 then { return regexprog_inst(c, regsyntax.INST_NOP) }
        let mutable result = regexprog_compile_ast(c, re.sub[0])
        let mutable i = 1
        while i < re.sub.length() {
            result = regexprog_concat_frag(c, result, regexprog_compile_ast(c, re.sub[i]))
            i += 1
        }
        return result
    }
    if op == regsyntax.OP_ALTERNATE then {
        let mutable result = regexprog_fail_frag()
        let mutable i = 0
        while i < re.sub.length() {
            result = regexprog_alt_frag(c, result, regexprog_compile_ast(c, re.sub[i]))
            i += 1
        }
        return result
    }
    return regexprog_fail_frag()
}

function regexprog_empty_frag(mutable c: RegexProgCompiler, op: integer) -> RegexProgFrag {
    let f = regexprog_inst(c, regsyntax.INST_EMPTY_WIDTH)
    c.insts[f.start].arg = op
    return f
}

function regexprog_compile(re: RegSyntaxRegexp) -> Result<GoRegexpProg, RegSyntaxError> {
    let mutable initial: [RegSyntaxInst] = []
    initial.push(RegSyntaxInst(op: regsyntax.INST_FAIL, out: 0, arg: 0, rune: []))
    let mutable c = RegexProgCompiler(insts: initial, num_cap: 2)
    let frag = regexprog_compile_ast(c, re)
    let match_pc = c.insts.length()
    c.insts.push(RegSyntaxInst(op: regsyntax.INST_MATCH, out: 0, arg: 0, rune: []))
    regexprog_patch(c, frag.patches, match_pc)
    let start = frag.start
    return Result.ok(value: GoRegexpProg(insts: c.insts, start: start, num_cap: c.num_cap))
}

// --- pattern parsing to RegSyntaxRegexp ---

function regexprog_set_is_single_char(set: RegexSet) -> integer {
    if set.negated then { return -1 }
    if set.specials.length() > 0 then { return -1 }
    let mutable found = -1
    let mutable count = 0
    let mutable code = 0
    while code < 256 {
        if set.table[code] then {
            count += 1
            found = code
        }
        code += 1
    }
    if count == 1 then { return found }
    return -1
}

function regexprog_set_is_dot(set: RegexSet) -> boolean {
    if not set.negated then { return false }
    if set.specials.length() > 0 then { return false }
    let mutable code = 0
    while code < 256 {
        let expected = code != 10
        let actual = set.table[code]
        if expected != actual then { return false }
        code += 1
    }
    return true
}

function regexprog_set_ranges(set: RegexSet) -> [integer] {
    let mutable out: [integer] = []
    let mutable code = 0
    let mutable in_run = false
    let mutable run_start = 0
    while code < 256 {
        let matched = regex.set_matches(set, code)
        if matched and not in_run then {
            in_run = true
            run_start = code
        } else if not matched and in_run then {
            in_run = false
            out.push(run_start)
            out.push(code - 1)
        }
        code += 1
    }
    if in_run then {
        out.push(run_start)
        out.push(255)
    }
    if not set.negated then {
        let mutable i = 0
        while i + 1 < set.specials.length() {
            out.push(set.specials[i])
            out.push(set.specials[i + 1])
            i += 2
        }
    }
    return out
}

function regexprog_make_re(op: integer, flags: integer, sub: [RegSyntaxRegexp], rune: [integer], minimum: integer, maximum: integer, cap: integer, name: string) -> RegSyntaxRegexp {
    return RegSyntaxRegexp(op: op, flags: flags, sub: sub, rune: rune, min: minimum, max: maximum, cap: cap, name: name)
}

function regexprog_from_cap(node: CapNode, flags: integer) -> RegSyntaxRegexp {
    let kind = node.kind
    if kind == regexcap.EMPTY then {
        return regexprog_make_re(regsyntax.OP_EMPTY_MATCH, flags, [], [], 0, 0, 0, "")
    }
    if kind == regexcap.SET then {
        if regexprog_set_is_dot(node.set) then {
            return regexprog_make_re(regsyntax.OP_ANY_CHAR_NOT_NL, flags, [], [], 0, 0, 0, "")
        }
        let single = regexprog_set_is_single_char(node.set)
        if single >= 0 then {
            let mutable mut_runes: [integer] = []
            mut_runes.push(single)
            return regexprog_make_re(regsyntax.OP_LITERAL, flags, [], mut_runes, 0, 0, 0, "")
        }
        let ranges = regexprog_set_ranges(node.set)
        return regexprog_make_re(regsyntax.OP_CHAR_CLASS, flags, [], ranges, 0, 0, 0, "")
    }
    if kind == regexcap.BOL then {
        if (flags & REGEXPROG_FLAG_ONE_LINE) != 0 then {
            return regexprog_make_re(regsyntax.OP_BEGIN_TEXT, flags, [], [], 0, 0, 0, "")
        }
        return regexprog_make_re(regsyntax.OP_BEGIN_LINE, flags, [], [], 0, 0, 0, "")
    }
    if kind == regexcap.EOL then {
        if (flags & REGEXPROG_FLAG_ONE_LINE) != 0 then {
            return regexprog_make_re(regsyntax.OP_END_TEXT, flags, [], [], 0, 0, 0, "")
        }
        return regexprog_make_re(regsyntax.OP_END_LINE, flags, [], [], 0, 0, 0, "")
    }
    if kind == regexcap.WORD_BOUNDARY then {
        return regexprog_make_re(regsyntax.OP_WORD_BOUNDARY, flags, [], [], 0, 0, 0, "")
    }
    if kind == regexcap.NO_WORD_BOUNDARY then {
        return regexprog_make_re(regsyntax.OP_NO_WORD_BOUNDARY, flags, [], [], 0, 0, 0, "")
    }
    if kind == regexcap.GROUP then {
        let mutable subs: [RegSyntaxRegexp] = []
        subs.push(regexprog_from_cap(node.children[0], flags))
        return regexprog_make_re(regsyntax.OP_CAPTURE, flags, subs, [], 0, 0, node.group, "")
    }
    if kind == regexcap.REPEAT then {
        let child = regexprog_from_cap(node.children[0], flags)
        let mutable subs: [RegSyntaxRegexp] = []
        subs.push(child)
        let mutable mut_flags = flags
        if not node.greedy then { mut_flags = mut_flags | REGEXPROG_FLAG_NON_GREEDY }
        if (flags & REGEXPROG_FLAG_NON_GREEDY) != 0 and node.greedy then { mut_flags = mut_flags | REGEXPROG_FLAG_NON_GREEDY }
        if node.minimum == 0 and node.maximum < 0 then {
            let mutable mut_flags2 = flags
            if not node.greedy then { mut_flags2 = mut_flags2 | REGEXPROG_FLAG_NON_GREEDY }
            return regexprog_make_re(regsyntax.OP_STAR, mut_flags2, subs, [], 0, -1, 0, "")
        }
        if node.minimum == 1 and node.maximum < 0 then {
            let mutable mut_flags2 = flags
            if not node.greedy then { mut_flags2 = mut_flags2 | REGEXPROG_FLAG_NON_GREEDY }
            return regexprog_make_re(regsyntax.OP_PLUS, mut_flags2, subs, [], 0, -1, 0, "")
        }
        if node.minimum == 0 and node.maximum == 1 then {
            let mutable mut_flags2 = flags
            if not node.greedy then { mut_flags2 = mut_flags2 | REGEXPROG_FLAG_NON_GREEDY }
            return regexprog_make_re(regsyntax.OP_QUEST, mut_flags2, subs, [], 0, 0, 0, "")
        }
        return regexprog_make_re(regsyntax.OP_REPEAT, mut_flags, subs, [], node.minimum, node.maximum, 0, "")
    }
    if kind == regexcap.CONCAT then {
        let mutable converted: [RegSyntaxRegexp] = []
        let mutable literal_runes: [integer] = []
        let mutable i = 0
        while i < node.children.length() {
            let child = regexprog_from_cap(node.children[i], flags)
            if child.op == regsyntax.OP_LITERAL then {
                let mutable k = 0
                while k < child.rune.length() {
                    literal_runes.push(child.rune[k])
                    k += 1
                }
            } else {
                if literal_runes.length() > 0 then {
                    let lit = regexprog_make_re(regsyntax.OP_LITERAL, flags, [], literal_runes, 0, 0, 0, "")
                    converted.push(lit)
                    let mutable fresh: [integer] = []
                    literal_runes = fresh
                }
                converted.push(child)
            }
            i += 1
        }
        if literal_runes.length() > 0 then {
            let lit = regexprog_make_re(regsyntax.OP_LITERAL, flags, [], literal_runes, 0, 0, 0, "")
            converted.push(lit)
        }
        if converted.length() == 0 then {
            return regexprog_make_re(regsyntax.OP_EMPTY_MATCH, flags, [], [], 0, 0, 0, "")
        }
        if converted.length() == 1 then { return converted[0] }
        return regexprog_make_re(regsyntax.OP_CONCAT, flags, converted, [], 0, 0, 0, "")
    }
    if kind == regexcap.ALT then {
        let mutable converted: [RegSyntaxRegexp] = []
        let mutable i = 0
        while i < node.children.length() {
            converted.push(regexprog_from_cap(node.children[i], flags))
            i += 1
        }
        if converted.length() == 1 then { return converted[0] }
        return regexprog_make_re(regsyntax.OP_ALTERNATE, flags, converted, [], 0, 0, 0, "")
    }
    return regexprog_make_re(regsyntax.OP_EMPTY_MATCH, flags, [], [], 0, 0, 0, "")
}

function regexprog_validate(pattern: string) -> string {
    let mutable i = 0
    let mutable parens = 0
    let mutable in_class = false
    let mutable escaped = false
    while i < pattern.length() {
        let ch = pattern[i]
        if escaped then {
            escaped = false
        } else if ch == '\\' then {
            escaped = true
        } else if in_class then {
            if ch == ']' then { in_class = false }
        } else if ch == '[' then {
            in_class = true
        } else if ch == '(' then {
            parens += 1
        } else if ch == ')' then {
            if parens == 0 then { return regsyntax.ERR_UNEXPECTED_PAREN }
            parens -= 1
        }
        i += 1
    }
    if escaped then { return regsyntax.ERR_TRAILING_BACKSLASH }
    if in_class then { return regsyntax.ERR_MISSING_BRACKET }
    if parens > 0 then { return regsyntax.ERR_MISSING_PAREN }
    return ""
}

function regexprog_parse(s: string, flags: integer) -> Result<RegSyntaxRegexp, RegSyntaxError> {
    let err = regexprog_validate(s)
    if err.length() > 0 then {
        return Result.error(problem: RegSyntaxError(code: err, expr: s))
    }
    if (flags & regsyntax.FLAG_LITERAL) != 0 then {
        let mutable runes: [integer] = []
        let mutable i = 0
        while i < s.length() {
            runes.push(s[i] as integer)
            i += 1
        }
        return Result.ok(value: regexprog_make_re(regsyntax.OP_LITERAL, flags, [], runes, 0, 0, 0, ""))
    }
    let node = regexcap.parse(s)
    let ast = regexprog_from_cap(node, flags)
    return Result.ok(value: ast)
}

// --- Prog helpers ---

function regexprog_skip_nop(p: GoRegexpProg, start_pc: integer) -> integer {
    let mutable pc = start_pc
    let mutable guard = 0
    while pc >= 0 and pc < p.insts.length() and guard < p.insts.length() + 5 {
        let op = p.insts[pc].op
        if op == regsyntax.INST_NOP or op == regsyntax.INST_CAPTURE then {
            pc = p.insts[pc].out
        } else {
            return pc
        }
        guard += 1
    }
    if pc < 0 or pc >= p.insts.length() then { return -1 }
    return pc
}

function regexprog_inst_op_normalized(inst: RegSyntaxInst) -> integer {
    if inst.op == regsyntax.INST_RUNE1 or inst.op == regsyntax.INST_RUNE_ANY or inst.op == regsyntax.INST_RUNE_ANY_NOT_NL then {
        return regsyntax.INST_RUNE
    }
    return inst.op
}

function regexprog_prefix(p: GoRegexpProg) -> (string, boolean) {
    let first = regexprog_skip_nop(p, p.start)
    if first < 0 then { return ("", false) }
    let first_inst = p.insts[first]
    let first_op = regexprog_inst_op_normalized(first_inst)
    if first_op != regsyntax.INST_RUNE or first_inst.rune.length() != 1 then {
        return ("", first_inst.op == regsyntax.INST_MATCH)
    }
    let mutable out = new_string_builder()
    let mutable pc = first
    let mutable continuing = true
    while continuing and pc >= 0 and pc < p.insts.length() {
        let inst = p.insts[pc]
        let op = regexprog_inst_op_normalized(inst)
        if op == regsyntax.INST_RUNE and inst.rune.length() == 1 and (inst.arg & regsyntax.FLAG_FOLD_CASE) == 0 then {
            out.append((inst.rune[0] as character) as string)
            pc = regexprog_skip_nop(p, inst.out)
        } else {
            continuing = false
        }
    }
    let mutable complete = false
    if pc >= 0 and pc < p.insts.length() then {
        complete = p.insts[pc].op == regsyntax.INST_MATCH
    }
    return (out.to_string(), complete)
}

function regexprog_start_cond(p: GoRegexpProg) -> integer {
    let mutable flag = 0
    let mutable pc = p.start
    let mutable steps = 0
    while pc >= 0 and pc < p.insts.length() and steps < p.insts.length() + 5 {
        let inst = p.insts[pc]
        if inst.op == regsyntax.INST_EMPTY_WIDTH then {
            flag = flag | inst.arg
            pc = inst.out
        } else if inst.op == regsyntax.INST_FAIL then {
            return 255
        } else if inst.op == regsyntax.INST_CAPTURE or inst.op == regsyntax.INST_NOP then {
            pc = inst.out
        } else {
            steps = p.insts.length() + 10
        }
        steps += 1
    }
    return flag
}

function regexprog_quote_runes(runes: [integer]) -> string {
    let mutable out = "\""
    let mutable i = 0
    while i < runes.length() {
        let code = runes[i]
        if code == 10 then { out = out + "\\n" }
        else if code == 13 then { out = out + "\\r" }
        else if code == 9 then { out = out + "\\t" }
        else if code == 34 then { out = out + "\\\"" }
        else if code == 92 then { out = out + "\\\\" }
        else if code >= 32 and code < 127 then { out = out + ((code as character) as string) }
        else if code < 32 then {
            let hi = regsyntax.hex((code >> 4) & 15)
            let lo = regsyntax.hex(code & 15)
            out = out + "\\x" + hi + lo
        }
        else { out = out + ((code as character) as string) }
        i += 1
    }
    return out + "\""
}

function regexprog_dump_inst(inst: RegSyntaxInst) -> string {
    let op = inst.op
    if op == regsyntax.INST_ALT then {
        return "alt -> " + string(inst.out) + ", " + string(inst.arg)
    }
    if op == regsyntax.INST_ALT_MATCH then {
        return "altmatch -> " + string(inst.out) + ", " + string(inst.arg)
    }
    if op == regsyntax.INST_CAPTURE then {
        return "cap " + string(inst.arg) + " -> " + string(inst.out)
    }
    if op == regsyntax.INST_EMPTY_WIDTH then {
        return "empty " + string(inst.arg) + " -> " + string(inst.out)
    }
    if op == regsyntax.INST_MATCH then { return "match" }
    if op == regsyntax.INST_FAIL then { return "fail" }
    if op == regsyntax.INST_NOP then {
        return "nop -> " + string(inst.out)
    }
    if op == regsyntax.INST_RUNE then {
        let mutable mut_s = "rune " + regexprog_quote_runes(inst.rune)
        if (inst.arg & regsyntax.FLAG_FOLD_CASE) != 0 then { mut_s = mut_s + "/i" }
        return mut_s + " -> " + string(inst.out)
    }
    if op == regsyntax.INST_RUNE1 then {
        return "rune1 " + regexprog_quote_runes(inst.rune) + " -> " + string(inst.out)
    }
    if op == regsyntax.INST_RUNE_ANY then {
        return "any -> " + string(inst.out)
    }
    if op == regsyntax.INST_RUNE_ANY_NOT_NL then {
        return "anynotnl -> " + string(inst.out)
    }
    return ""
}

function regexprog_inst_string(inst: RegSyntaxInst) -> string {
    return regexprog_dump_inst(inst)
}

function regexprog_prog_string(p: GoRegexpProg) -> string {
    let mutable out = new_string_builder()
    let mutable j = 0
    while j < p.insts.length() {
        let pc_text = string(j)
        let mutable pad = ""
        if pc_text.length() < 3 then {
            pad = strings.repeat(" ", 3 - pc_text.length())
        }
        let mutable label = pad + pc_text
        if j == p.start then { label = label + "*" }
        out.append(label)
        out.append("\t")
        out.append(regexprog_dump_inst(p.insts[j]))
        out.append("\n")
        j += 1
    }
    return out.to_string()
}
