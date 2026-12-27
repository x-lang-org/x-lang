// X standard library: regexp/syntax parser and RE2 bytecode compiler
// (module regexprog)
//
// Implements regexp/syntax.Parse, Compile, Prog (Prefix, StartCond, String)
// and Inst.String.  Patterns are parsed directly into the RegSyntaxRegexp AST
// (Literal, CharClass, AnyChar/AnyCharNotNL, Capture, Star/Plus/Quest/Repeat,
// Concat, Alternate, anchors and word-boundary/empty-width assertions) with
// Go-compatible validation for the supported subset: Go escapes, character
// classes and ranges, groups (capturing, non-capturing, named), alternation,
// repetition and inline i/m/s/U flags.  Unsupported constructs (look-around,
// backreferences, Unicode and POSIX classes, Q-quoting) are rejected with
// explicit RegSyntaxError codes.  The AST is compiled to RE2 instructions
// with patch-list continuations, matching Go's compiler layout: Fail at
// index 0, Capture instructions for submatches, Rune1/RuneAny/RuneAnyNotNL
// specializations, Alt/Capture/Nop/EmptyWidth.

module regexprog

import regex
import regsyntax
import strings
import unicode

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
//
// The parser mirrors Go's regexp/syntax for the syntax supported by this
// engine: literals and Go escapes, '.', character classes (including ranges,
// shorthand classes and negation), anchors, word boundaries, capturing,
// non-capturing and named groups, alternation, greedy/lazy repetition, and
// inline i/m/s/U flags.  Unsupported constructs (Unicode classes, POSIX
// classes, Q-escaped quoting, look-around and backreferences) are rejected
// with explicit syntax errors instead of being silently treated as literals.

record RegexProgParser {
    pattern: string,
    pos: integer,
    flags: integer,
    cap: integer,
    depth: integer,
    err_code: string,
    err_expr: string,
}

record RegexProgBrace {
    kind: integer,
    minimum: integer,
    maximum: integer,
    next_pos: integer,
    err_code: string,
}

record RegexProgClassItem {
    is_set: boolean,
    code: integer,
    set: RegexSet,
    next_pos: integer,
    err_code: string,
}

record RegexProgEscape {
    code: integer,
    next_pos: integer,
    err_code: string,
}

record RegexProgParseOutput {
    node: RegSyntaxRegexp,
    err_code: string,
}

function regexprog_make_re(op: integer, flags: integer, sub: [RegSyntaxRegexp], rune: [integer], minimum: integer, maximum: integer, cap: integer, name: string) -> RegSyntaxRegexp {
    return RegSyntaxRegexp(op: op, flags: flags, sub: sub, rune: rune, min: minimum, max: maximum, cap: cap, name: name)
}

function regexprog_fold_rune(code: integer) -> integer {
    let ch = code as character
    let mutable best = code
    let lower = unicode.to_lower(ch) as integer
    if lower < best then { best = lower }
    let upper = unicode.to_upper(ch) as integer
    if upper < best then { best = upper }
    let folded = unicode.simple_fold(ch) as integer
    if folded < best then { best = folded }
    return best
}

function regexprog_parser_error(mutable p: RegexProgParser, code: string) {
    if p.err_code.length() == 0 then {
        p.err_code = code
        p.err_expr = p.pattern
    }
}

function regexprog_blank_flags() -> [boolean] {
    let mutable flags: [boolean] = []
    let mutable i = 0
    while i < 256 {
        flags.push(false)
        i += 1
    }
    return flags
}

function regexprog_hex_value(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 65 and code <= 70 then { return code - 55 }
    if code >= 97 and code <= 102 then { return code - 87 }
    return -1
}

function regexprog_is_ascii_alnum(code: integer) -> boolean {
    if code >= 48 and code <= 57 then { return true }
    if code >= 65 and code <= 90 then { return true }
    if code >= 97 and code <= 122 then { return true }
    return false
}

function regexprog_is_word_code(code: integer) -> boolean {
    return regexprog_is_ascii_alnum(code) or code == 95
}

function regexprog_is_digit(ch: character) -> boolean {
    let code = ch as integer
    return code >= 48 and code <= 57
}

function regexprog_merge_ranges(ranges: [integer]) -> [integer] {
    let count = ranges.length() / 2
    let mutable work: [integer] = []
    let mutable i = 0
    while i < ranges.length() {
        work.push(ranges[i])
        i += 1
    }
    let mutable a = 0
    while a < count {
        let mutable best = a
        let mutable b = a + 1
        while b < count {
            if work[b * 2] < work[best * 2] then { best = b }
            b += 1
        }
        if best != a then {
            let lo = work[a * 2]
            let hi = work[a * 2 + 1]
            work[a * 2] = work[best * 2]
            work[a * 2 + 1] = work[best * 2 + 1]
            work[best * 2] = lo
            work[best * 2 + 1] = hi
        }
        a += 1
    }
    let mutable out: [integer] = []
    let mutable k = 0
    while k < count {
        let lo = work[k * 2]
        let hi = work[k * 2 + 1]
        if lo <= hi then {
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
        }
        k += 1
    }
    return out
}

function regexprog_parse_brace_at(pattern: string, start: integer) -> RegexProgBrace {
    let plen = pattern.length()
    let mutable pos = start + 1
    let mutable minimum = 0
    let mutable min_digits = 0
    let mutable min_overflow = false
    while pos < plen and regexprog_is_digit(pattern[pos]) {
        if minimum <= 1000 then {
            minimum = minimum * 10 + ((pattern[pos] as integer) - 48)
            if minimum > 1000 then { min_overflow = true }
        }
        min_digits += 1
        pos += 1
    }
    if min_digits == 0 then {
        return RegexProgBrace(kind: 0, minimum: 0, maximum: 0, next_pos: start, err_code: "")
    }
    // Go rejects leading zeros in repeat counts by treating the brace literally.
    if (pattern[start + 1] as integer) == 48 and min_digits > 1 then {
        return RegexProgBrace(kind: 0, minimum: 0, maximum: 0, next_pos: start, err_code: "")
    }
    if pos < plen and pattern[pos] == '}' then {
        if min_overflow or minimum > 1000 then {
            return RegexProgBrace(kind: 2, minimum: minimum, maximum: minimum, next_pos: pos + 1, err_code: regsyntax.ERR_INVALID_REPEAT_SIZE)
        }
        return RegexProgBrace(kind: 1, minimum: minimum, maximum: minimum, next_pos: pos + 1, err_code: "")
    }
    if pos >= plen or pattern[pos] != ',' then {
        return RegexProgBrace(kind: 0, minimum: 0, maximum: 0, next_pos: start, err_code: "")
    }
    pos += 1
    if pos < plen and pattern[pos] == '}' then {
        if min_overflow or minimum > 1000 then {
            return RegexProgBrace(kind: 2, minimum: minimum, maximum: -1, next_pos: pos + 1, err_code: regsyntax.ERR_INVALID_REPEAT_SIZE)
        }
        return RegexProgBrace(kind: 1, minimum: minimum, maximum: -1, next_pos: pos + 1, err_code: "")
    }
    let max_start = pos
    let mutable maximum = 0
    let mutable max_digits = 0
    let mutable max_overflow = false
    while pos < plen and regexprog_is_digit(pattern[pos]) {
        if maximum <= 1000 then {
            maximum = maximum * 10 + ((pattern[pos] as integer) - 48)
            if maximum > 1000 then { max_overflow = true }
        }
        max_digits += 1
        pos += 1
    }
    if max_digits == 0 then {
        return RegexProgBrace(kind: 0, minimum: 0, maximum: 0, next_pos: start, err_code: "")
    }
    if (pattern[max_start] as integer) == 48 and max_digits > 1 then {
        return RegexProgBrace(kind: 0, minimum: 0, maximum: 0, next_pos: start, err_code: "")
    }
    if pos >= plen or pattern[pos] != '}' then {
        return RegexProgBrace(kind: 0, minimum: 0, maximum: 0, next_pos: start, err_code: "")
    }
    if min_overflow or max_overflow or minimum > 1000 or maximum > 1000 or maximum < minimum then {
        return RegexProgBrace(kind: 2, minimum: minimum, maximum: maximum, next_pos: pos + 1, err_code: regsyntax.ERR_INVALID_REPEAT_SIZE)
    }
    return RegexProgBrace(kind: 1, minimum: minimum, maximum: maximum, next_pos: pos + 1, err_code: "")
}

function regexprog_parse_escape_code(pattern: string, start: integer) -> RegexProgEscape {
    let plen = pattern.length()
    if start >= plen then {
        return RegexProgEscape(code: 0, next_pos: start, err_code: regsyntax.ERR_TRAILING_BACKSLASH)
    }
    let ch = pattern[start]
    let code = ch as integer
    if code == 110 then { return RegexProgEscape(code: 10, next_pos: start + 1, err_code: "") }
    if code == 114 then { return RegexProgEscape(code: 13, next_pos: start + 1, err_code: "") }
    if code == 116 then { return RegexProgEscape(code: 9, next_pos: start + 1, err_code: "") }
    if code == 97 then { return RegexProgEscape(code: 7, next_pos: start + 1, err_code: "") }
    if code == 102 then { return RegexProgEscape(code: 12, next_pos: start + 1, err_code: "") }
    if code == 118 then { return RegexProgEscape(code: 11, next_pos: start + 1, err_code: "") }
    if code == 120 then {
        if start + 1 < plen and pattern[start + 1] == '{' then {
            let mutable pos = start + 2
            let mutable value = 0
            let mutable digits = 0
            let mutable overflow = false
            while pos < plen and pattern[pos] != '}' {
                let digit = regexprog_hex_value(pattern[pos])
                if digit < 0 then {
                    return RegexProgEscape(code: 0, next_pos: pos, err_code: regsyntax.ERR_INVALID_ESCAPE)
                }
                if value <= REGEXPROG_MAX_RUNE then {
                    value = value * 16 + digit
                    if value > REGEXPROG_MAX_RUNE then { overflow = true }
                }
                digits += 1
                pos += 1
            }
            if pos >= plen or digits == 0 or overflow or value > REGEXPROG_MAX_RUNE then {
                return RegexProgEscape(code: 0, next_pos: pos, err_code: regsyntax.ERR_INVALID_ESCAPE)
            }
            return RegexProgEscape(code: value, next_pos: pos + 1, err_code: "")
        }
        if start + 2 < plen then {
            let hi = regexprog_hex_value(pattern[start + 1])
            let lo = regexprog_hex_value(pattern[start + 2])
            if hi >= 0 and lo >= 0 then {
                return RegexProgEscape(code: hi * 16 + lo, next_pos: start + 3, err_code: "")
            }
        }
        return RegexProgEscape(code: 0, next_pos: start + 1, err_code: regsyntax.ERR_INVALID_ESCAPE)
    }
    if code >= 48 and code <= 57 then {
        if code == 48 then {
            let mutable value = 0
            let mutable pos = start
            let mutable count = 0
            let mutable scanning = true
            while scanning and count < 3 and pos < plen {
                let digit = pattern[pos] as integer
                if digit >= 48 and digit <= 55 then {
                    value = value * 8 + (digit - 48)
                    pos += 1
                    count += 1
                } else {
                    scanning = false
                }
            }
            return RegexProgEscape(code: value, next_pos: pos, err_code: "")
        }
        if code >= 49 and code <= 55 then {
            if start + 1 >= plen then {
                return RegexProgEscape(code: 0, next_pos: start + 1, err_code: regsyntax.ERR_INVALID_ESCAPE)
            }
            let second = pattern[start + 1] as integer
            if second < 48 or second > 55 then {
                return RegexProgEscape(code: 0, next_pos: start + 1, err_code: regsyntax.ERR_INVALID_ESCAPE)
            }
            let mutable value = code - 48
            let mutable pos = start + 1
            let mutable count = 1
            let mutable scanning = true
            while scanning and count < 3 and pos < plen {
                let digit = pattern[pos] as integer
                if digit >= 48 and digit <= 55 then {
                    value = value * 8 + (digit - 48)
                    pos += 1
                    count += 1
                } else {
                    scanning = false
                }
            }
            return RegexProgEscape(code: value, next_pos: pos, err_code: "")
        }
        return RegexProgEscape(code: 0, next_pos: start + 1, err_code: regsyntax.ERR_INVALID_ESCAPE)
    }
    let is_letter = (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
    if code < 128 and not is_letter and not regexprog_is_ascii_alnum(code) then {
        return RegexProgEscape(code: code, next_pos: start + 1, err_code: "")
    }
    return RegexProgEscape(code: 0, next_pos: start + 1, err_code: regsyntax.ERR_INVALID_ESCAPE)
}

function regexprog_shorthand_set(ch: character) -> RegexSet {
    let code = ch as integer
    let mutable flags = regexprog_blank_flags()
    if code == 100 or code == 68 then {
        let mutable d = 48
        while d <= 57 {
            flags[d] = true
            d += 1
        }
    } else if code == 119 or code == 87 then {
        let mutable d = 48
        while d <= 57 {
            flags[d] = true
            d += 1
        }
        d = 65
        while d <= 90 {
            flags[d] = true
            d += 1
        }
        flags[95] = true
        d = 97
        while d <= 122 {
            flags[d] = true
            d += 1
        }
    } else {
        flags[9] = true
        flags[10] = true
        flags[12] = true
        flags[13] = true
        flags[32] = true
    }
    let negated = code == 68 or code == 87 or code == 83
    return regex.build_set(flags, [], negated, negated)
}

function regexprog_add_high_range(mutable specials: [integer], lo: integer, hi: integer) {
    if hi < 256 then { return }
    let mutable low = lo
    if low < 256 then { low = 256 }
    specials.push(low)
    specials.push(hi)
}

function regexprog_class_add_range(mutable flags: [boolean], mutable specials: [integer], lo: integer, hi: integer) {
    let mutable code = lo
    if code < 0 then { code = 0 }
    while code <= hi and code < 256 {
        flags[code] = true
        code += 1
    }
    regexprog_add_high_range(specials, lo, hi)
}

function regexprog_parse_class_item(pattern: string, start: integer) -> RegexProgClassItem {
    let plen = pattern.length()
    if start >= plen then {
        return RegexProgClassItem(is_set: false, code: 0, set: regex.set_single(0), next_pos: start, err_code: regsyntax.ERR_MISSING_BRACKET)
    }
    let ch = pattern[start]
    if ch == '\\' then {
        if start + 1 >= plen then {
            return RegexProgClassItem(is_set: false, code: 0, set: regex.set_single(0), next_pos: start + 1, err_code: regsyntax.ERR_TRAILING_BACKSLASH)
        }
        let esc = pattern[start + 1]
        let ecode = esc as integer
        if ecode == 100 or ecode == 68 or ecode == 119 or ecode == 87 or ecode == 115 or ecode == 83 then {
            return RegexProgClassItem(is_set: true, code: 0, set: regexprog_shorthand_set(esc), next_pos: start + 2, err_code: "")
        }
        if ecode == 98 or ecode == 66 or ecode == 65 or ecode == 122 then {
            return RegexProgClassItem(is_set: false, code: 0, set: regex.set_single(0), next_pos: start + 2, err_code: regsyntax.ERR_INVALID_ESCAPE)
        }
        if ecode == 112 or ecode == 80 then {
            return RegexProgClassItem(is_set: false, code: 0, set: regex.set_single(0), next_pos: start + 2, err_code: regsyntax.ERR_INVALID_PERL_OP)
        }
        if ecode == 81 or ecode == 69 then {
            return RegexProgClassItem(is_set: false, code: 0, set: regex.set_single(0), next_pos: start + 2, err_code: regsyntax.ERR_INVALID_ESCAPE)
        }
        let parsed = regexprog_parse_escape_code(pattern, start + 1)
        if parsed.err_code.length() > 0 then {
            return RegexProgClassItem(is_set: false, code: 0, set: regex.set_single(0), next_pos: parsed.next_pos, err_code: parsed.err_code)
        }
        return RegexProgClassItem(is_set: false, code: parsed.code, set: regex.set_single(parsed.code), next_pos: parsed.next_pos, err_code: "")
    }
    if ch == '[' and start + 1 < plen and pattern[start + 1] == ':' then {
        return RegexProgClassItem(is_set: false, code: 0, set: regex.set_single(0), next_pos: start + 2, err_code: regsyntax.ERR_INVALID_CHAR_CLASS)
    }
    return RegexProgClassItem(is_set: false, code: ch as integer, set: regex.set_single(ch as integer), next_pos: start + 1, err_code: "")
}

function regexprog_set_intervals(set: RegexSet) -> [integer] {
    let mutable intervals: [integer] = []
    let mutable code = 0
    let mutable in_run = false
    let mutable run_start = 0
    while code < 256 {
        let matched = set.table[code]
        if matched and not in_run then {
            in_run = true
            run_start = code
        } else if not matched and in_run then {
            in_run = false
            intervals.push(run_start)
            intervals.push(code - 1)
        }
        code += 1
    }
    if in_run then {
        intervals.push(run_start)
        intervals.push(255)
    }
    let merged = regexprog_merge_ranges(set.specials)
    if set.negated then {
        let mutable cursor = 256
        let mutable i = 0
        while i + 1 < merged.length() {
            let lo = merged[i]
            let hi = merged[i + 1]
            if hi >= 256 then {
                let mutable low = lo
                if low < 256 then { low = 256 }
                if low > cursor then {
                    intervals.push(cursor)
                    intervals.push(low - 1)
                }
                if hi + 1 > cursor then { cursor = hi + 1 }
            }
            i += 2
        }
        if cursor <= REGEXPROG_MAX_RUNE then {
            intervals.push(cursor)
            intervals.push(REGEXPROG_MAX_RUNE)
        }
    } else {
        let mutable i = 0
        while i + 1 < merged.length() {
            let lo = merged[i]
            let hi = merged[i + 1]
            if hi >= 256 then {
                let mutable low = lo
                if low < 256 then { low = 256 }
                intervals.push(low)
                intervals.push(hi)
            }
            i += 2
        }
    }
    return regexprog_merge_ranges(intervals)
}

function regexprog_class_node(set: RegexSet, flags: integer) -> RegSyntaxRegexp {
    let ranges = regexprog_set_intervals(set)
    if ranges.length() == 0 then {
        return regexprog_make_re(regsyntax.OP_NOMATCH, flags, [], [], 0, 0, 0, "")
    }
    if ranges.length() == 2 and ranges[0] == ranges[1] then {
        let mutable single = ranges[0]
        if (flags & regsyntax.FLAG_FOLD_CASE) != 0 then { single = regexprog_fold_rune(single) }
        let mutable runes: [integer] = []
        runes.push(single)
        return regexprog_make_re(regsyntax.OP_LITERAL, flags, [], runes, 0, 0, 0, "")
    }
    if ranges.length() == 4 and ranges[0] == 0 and ranges[1] == 9 and ranges[2] == 11 and ranges[3] == REGEXPROG_MAX_RUNE then {
        return regexprog_make_re(regsyntax.OP_ANY_CHAR_NOT_NL, flags, [], [], 0, 0, 0, "")
    }
    if ranges.length() == 2 and ranges[0] == 0 and ranges[1] == REGEXPROG_MAX_RUNE then {
        return regexprog_make_re(regsyntax.OP_ANY_CHAR, flags, [], [], 0, 0, 0, "")
    }
    return regexprog_make_re(regsyntax.OP_CHAR_CLASS, flags, [], ranges, 0, 0, 0, "")
}

function regexprog_parse_class(mutable p: RegexProgParser) -> RegSyntaxRegexp {
    let pattern = p.pattern
    let plen = pattern.length()
    let mutable pos = p.pos + 1
    let mutable negated = false
    if pos < plen and pattern[pos] == '^' then {
        negated = true
        pos += 1
    }
    let mutable flags = regexprog_blank_flags()
    let mutable specials: [integer] = []
    let mutable high_all: [boolean] = [false]
    let mutable first = true
    let mutable closed = false
    while pos < plen and p.err_code.length() == 0 {
        if pattern[pos] == ']' and not first then {
            pos += 1
            closed = true
            break
        }
        let item = regexprog_parse_class_item(pattern, pos)
        if item.err_code.length() > 0 then {
            regexprog_parser_error(p, item.err_code)
            break
        }
        pos = item.next_pos
        first = false
        if item.is_set then {
            let mutable code = 0
            while code < 256 {
                if regex.set_matches(item.set, code) then { flags[code] = true }
                code += 1
            }
            if item.set.negated then {
                high_all[0] = true
            } else {
                let mutable si = 0
                while si + 1 < item.set.specials.length() {
                    regexprog_add_high_range(specials, item.set.specials[si], item.set.specials[si + 1])
                    si += 2
                }
            }
        } else {
            let mutable is_range = false
            if pos < plen and pattern[pos] == '-' and not (pos + 1 < plen and pattern[pos + 1] == ']') then {
                is_range = true
            }
            if is_range then {
                if pos + 1 >= plen then {
                    regexprog_parser_error(p, regsyntax.ERR_MISSING_BRACKET)
                    break
                }
                if pattern[pos + 1] == '[' and pos + 2 < plen and pattern[pos + 2] == ':' then {
                    regexprog_parser_error(p, regsyntax.ERR_INVALID_CHAR_RANGE)
                    break
                }
                pos += 1
                let end_item = regexprog_parse_class_item(pattern, pos)
                if end_item.err_code.length() > 0 then {
                    regexprog_parser_error(p, end_item.err_code)
                    break
                }
                pos = end_item.next_pos
                if end_item.is_set then {
                    regexprog_parser_error(p, regsyntax.ERR_INVALID_ESCAPE)
                    break
                }
                if end_item.code < item.code then {
                    regexprog_parser_error(p, regsyntax.ERR_INVALID_CHAR_RANGE)
                    break
                }
                regexprog_class_add_range(flags, specials, item.code, end_item.code)
            } else {
                if item.code >= 0 and item.code < 256 then {
                    flags[item.code] = true
                } else if item.code >= 256 then {
                    specials.push(item.code)
                    specials.push(item.code)
                }
            }
        }
    }
    if p.err_code.length() > 0 then {
        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
    }
    if not closed then {
        regexprog_parser_error(p, regsyntax.ERR_MISSING_BRACKET)
        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
    }
    p.pos = pos
    if negated and (p.flags & regsyntax.FLAG_CLASS_NL) == 0 then {
        // Without ClassNL, negated classes do not match newline.
        flags[10] = true
    }
    if (p.flags & regsyntax.FLAG_FOLD_CASE) != 0 then {
        let mutable code = 65
        while code <= 90 {
            if flags[code] or flags[code + 32] then {
                flags[code] = true
                flags[code + 32] = true
            }
            code += 1
        }
    }
    let mutable merged: [integer] = []
    if not high_all[0] then {
        merged = regexprog_merge_ranges(specials)
    }
    let mutable high_negated = negated
    if high_all[0] then { high_negated = not negated }
    let set = regex.build_set(flags, merged, negated, high_negated)
    return regexprog_class_node(set, p.flags)
}

function regexprog_parse_escape_atom(mutable p: RegexProgParser) -> RegSyntaxRegexp {
    let pattern = p.pattern
    let plen = pattern.length()
    if p.pos + 1 >= plen then {
        regexprog_parser_error(p, regsyntax.ERR_TRAILING_BACKSLASH)
        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
    }
    let esc = pattern[p.pos + 1]
    let code = esc as integer
    if code == 98 then {
        p.pos += 2
        return regexprog_make_re(regsyntax.OP_WORD_BOUNDARY, p.flags, [], [], 0, 0, 0, "")
    }
    if code == 66 then {
        p.pos += 2
        return regexprog_make_re(regsyntax.OP_NO_WORD_BOUNDARY, p.flags, [], [], 0, 0, 0, "")
    }
    if code == 65 then {
        p.pos += 2
        return regexprog_make_re(regsyntax.OP_BEGIN_TEXT, p.flags, [], [], 0, 0, 0, "")
    }
    if code == 122 then {
        p.pos += 2
        return regexprog_make_re(regsyntax.OP_END_TEXT, p.flags, [], [], 0, 0, 0, "")
    }
    if code == 100 or code == 68 or code == 119 or code == 87 or code == 115 or code == 83 then {
        p.pos += 2
        return regexprog_class_node(regexprog_shorthand_set(esc), p.flags)
    }
    if code == 112 or code == 80 or code == 81 or code == 69 then {
        regexprog_parser_error(p, regsyntax.ERR_INVALID_PERL_OP)
        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
    }
    let parsed = regexprog_parse_escape_code(pattern, p.pos + 1)
    if parsed.err_code.length() > 0 then {
        regexprog_parser_error(p, parsed.err_code)
        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
    }
    p.pos = parsed.next_pos
    let mutable code_value = parsed.code
    if (p.flags & regsyntax.FLAG_FOLD_CASE) != 0 then { code_value = regexprog_fold_rune(code_value) }
    let mutable runes: [integer] = []
    runes.push(code_value)
    return regexprog_make_re(regsyntax.OP_LITERAL, p.flags, [], runes, 0, 0, 0, "")
}

function regexprog_parse_capture_name(mutable p: RegexProgParser) -> string {
    let pattern = p.pattern
    let plen = pattern.length()
    let start = p.pos
    let mutable pos = p.pos
    while pos < plen and pattern[pos] != '>' {
        let code = pattern[pos] as integer
        if not regexprog_is_word_code(code) then {
            regexprog_parser_error(p, regsyntax.ERR_INVALID_NAMED_CAPTURE)
            return ""
        }
        pos += 1
    }
    if pos >= plen or pos == start then {
        regexprog_parser_error(p, regsyntax.ERR_INVALID_NAMED_CAPTURE)
        return ""
    }
    p.pos = pos + 1
    return pattern[from start until pos]
}

function regexprog_parse_group(mutable p: RegexProgParser) -> RegSyntaxRegexp {
    let pattern = p.pattern
    let plen = pattern.length()
    p.pos += 1
    p.depth += 1
    if p.depth > 1000 then {
        regexprog_parser_error(p, regsyntax.ERR_NESTING_DEPTH)
        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
    }
    let old_flags = p.flags
    let mutable capture = true
    let mutable capture_name = ""
    if p.pos < plen and pattern[p.pos] == '?' then {
        p.pos += 1
        if p.pos >= plen then {
            regexprog_parser_error(p, regsyntax.ERR_INVALID_PERL_OP)
            return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
        }
        let kind = pattern[p.pos]
        let kind_code = kind as integer
        if kind_code == 58 then {
            p.pos += 1
            capture = false
        } else if kind_code == 80 then {
            p.pos += 1
            if p.pos < plen and pattern[p.pos] == '<' then {
                p.pos += 1
                capture_name = regexprog_parse_capture_name(p)
                if p.err_code.length() > 0 then {
                    return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
                }
            } else if p.pos < plen and pattern[p.pos] == '=' then {
                regexprog_parser_error(p, regsyntax.ERR_INVALID_PERL_OP)
                return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
            } else {
                regexprog_parser_error(p, regsyntax.ERR_INVALID_PERL_OP)
                return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
            }
        } else if kind_code == 60 then {
            p.pos += 1
            capture_name = regexprog_parse_capture_name(p)
            if p.err_code.length() > 0 then {
                return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
            }
        } else if kind_code == 61 or kind_code == 33 or kind_code == 62 or kind_code == 35 then {
            regexprog_parser_error(p, regsyntax.ERR_INVALID_PERL_OP)
            return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
        } else {
            let mutable local = p.flags
            let mutable clearing = false
            let mutable after_dash = false
            let mutable done = false
            let mutable flags_only = false
            while p.pos < plen and not done and p.err_code.length() == 0 {
                let flag_ch = pattern[p.pos]
                let flag_code = flag_ch as integer
                if flag_code == 58 then {
                    p.pos += 1
                    if clearing and not after_dash then {
                        regexprog_parser_error(p, regsyntax.ERR_INVALID_PERL_OP)
                        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
                    }
                    done = true
                } else if flag_code == 41 then {
                    p.pos += 1
                    if clearing and not after_dash then {
                        regexprog_parser_error(p, regsyntax.ERR_INVALID_PERL_OP)
                        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
                    }
                    flags_only = true
                    done = true
                } else if flag_code == 45 then {
                    if clearing then {
                        regexprog_parser_error(p, regsyntax.ERR_INVALID_PERL_OP)
                        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
                    }
                    clearing = true
                    after_dash = false
                    p.pos += 1
                } else if flag_code == 105 or flag_code == 109 or flag_code == 115 or flag_code == 85 then {
                    if clearing then {
                        after_dash = true
                        if flag_code == 105 then { local = local & 65534 }
                        else if flag_code == 109 then { local = local | regsyntax.FLAG_ONE_LINE }
                        else if flag_code == 115 then { local = local & 65527 }
                        else { local = local & 65503 }
                    } else {
                        if flag_code == 105 then { local = local | regsyntax.FLAG_FOLD_CASE }
                        else if flag_code == 109 then { local = local & 65519 }
                        else if flag_code == 115 then { local = local | regsyntax.FLAG_DOT_NL }
                        else { local = local | regsyntax.FLAG_NON_GREEDY }
                    }
                    p.pos += 1
                } else {
                    regexprog_parser_error(p, regsyntax.ERR_INVALID_PERL_OP)
                    return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
                }
            }
            if p.err_code.length() > 0 then {
                return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
            }
            if not done then {
                regexprog_parser_error(p, regsyntax.ERR_INVALID_PERL_OP)
                return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
            }
            if flags_only then {
                p.flags = local
                p.depth -= 1
                return regexprog_make_re(-1, 0, [], [], 0, 0, 0, "")
            }
            p.flags = local
            capture = false
        }
    }
    let mutable capture_index = 0
    if capture then {
        capture_index = p.cap
        p.cap += 1
    }
    let body = regexprog_parse_alt(p)
    if p.err_code.length() > 0 then {
        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
    }
    if p.pos < plen and pattern[p.pos] == ')' then {
        p.pos += 1
    } else {
        regexprog_parser_error(p, regsyntax.ERR_MISSING_PAREN)
        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
    }
    let end_flags = p.flags
    p.flags = old_flags
    p.depth -= 1
    if capture then {
        let mutable subs: [RegSyntaxRegexp] = []
        subs.push(body)
        return regexprog_make_re(regsyntax.OP_CAPTURE, end_flags, subs, [], 0, 0, capture_index, capture_name)
    }
    return body
}

function regexprog_parse_atom(mutable p: RegexProgParser) -> RegSyntaxRegexp {
    if p.err_code.length() > 0 then {
        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
    }
    let pattern = p.pattern
    let plen = pattern.length()
    if p.pos >= plen then {
        return regexprog_make_re(regsyntax.OP_EMPTY_MATCH, 0, [], [], 0, 0, 0, "")
    }
    let ch = pattern[p.pos]
    let code = ch as integer
    if ch == '(' then { return regexprog_parse_group(p) }
    if ch == '[' then { return regexprog_parse_class(p) }
    if ch == '.' then {
        p.pos += 1
        if (p.flags & regsyntax.FLAG_DOT_NL) != 0 then {
            return regexprog_make_re(regsyntax.OP_ANY_CHAR, p.flags, [], [], 0, 0, 0, "")
        }
        return regexprog_make_re(regsyntax.OP_ANY_CHAR_NOT_NL, p.flags, [], [], 0, 0, 0, "")
    }
    if ch == '^' then {
        p.pos += 1
        if (p.flags & regsyntax.FLAG_ONE_LINE) != 0 then {
            return regexprog_make_re(regsyntax.OP_BEGIN_TEXT, p.flags, [], [], 0, 0, 0, "")
        }
        return regexprog_make_re(regsyntax.OP_BEGIN_LINE, p.flags, [], [], 0, 0, 0, "")
    }
    if ch == '$' then {
        p.pos += 1
        if (p.flags & regsyntax.FLAG_ONE_LINE) != 0 then {
            return regexprog_make_re(regsyntax.OP_END_TEXT, p.flags | regsyntax.FLAG_WAS_DOLLAR, [], [], 0, 0, 0, "")
        }
        return regexprog_make_re(regsyntax.OP_END_LINE, p.flags, [], [], 0, 0, 0, "")
    }
    if ch == '\\' then { return regexprog_parse_escape_atom(p) }
    if code == 42 or code == 43 or code == 63 then {
        regexprog_parser_error(p, regsyntax.ERR_MISSING_REPEAT_ARGUMENT)
        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
    }
    if code == 123 then {
        let brace = regexprog_parse_brace_at(pattern, p.pos)
        if brace.kind == 2 then {
            regexprog_parser_error(p, brace.err_code)
            return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
        }
        if brace.kind == 1 then {
            regexprog_parser_error(p, regsyntax.ERR_MISSING_REPEAT_ARGUMENT)
            return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
        }
    }
    p.pos += 1
    let mutable literal_code = code
    if (p.flags & regsyntax.FLAG_FOLD_CASE) != 0 then { literal_code = regexprog_fold_rune(literal_code) }
    let mutable runes: [integer] = []
    runes.push(literal_code)
    return regexprog_make_re(regsyntax.OP_LITERAL, p.flags, [], runes, 0, 0, 0, "")
}

function regexprog_parse_quantified(mutable p: RegexProgParser) -> RegSyntaxRegexp {
    let atom = regexprog_parse_atom(p)
    if p.err_code.length() > 0 then { return atom }
    let pattern = p.pattern
    let plen = pattern.length()
    if atom.op == -1 then {
        if p.pos < plen then {
            let ch = pattern[p.pos]
            let code = ch as integer
            if code == 42 or code == 43 or code == 63 then {
                regexprog_parser_error(p, regsyntax.ERR_MISSING_REPEAT_ARGUMENT)
            } else if code == 123 then {
                let brace = regexprog_parse_brace_at(pattern, p.pos)
                if brace.kind == 2 then {
                    regexprog_parser_error(p, brace.err_code)
                } else if brace.kind == 1 then {
                    regexprog_parser_error(p, regsyntax.ERR_MISSING_REPEAT_ARGUMENT)
                }
            }
        }
        return atom
    }
    if p.pos >= plen then { return atom }
    let ch = pattern[p.pos]
    let code = ch as integer
    let mutable kind = 0
    let mutable minimum = 0
    let mutable maximum = 0
    if code == 42 then {
        kind = 1
        p.pos += 1
    } else if code == 43 then {
        kind = 2
        p.pos += 1
    } else if code == 63 then {
        kind = 3
        p.pos += 1
    } else if code == 123 then {
        let brace = regexprog_parse_brace_at(pattern, p.pos)
        if brace.kind == 2 then {
            regexprog_parser_error(p, brace.err_code)
            return atom
        }
        if brace.kind == 0 then { return atom }
        kind = 4
        minimum = brace.minimum
        maximum = brace.maximum
        p.pos = brace.next_pos
    } else {
        return atom
    }
    let mutable lazy = false
    if p.pos < plen and pattern[p.pos] == '?' then {
        lazy = true
        p.pos += 1
    }
    if p.pos < plen then {
        let next_ch = pattern[p.pos]
        let next_code = next_ch as integer
        if next_code == 42 or next_code == 43 or next_code == 63 then {
            regexprog_parser_error(p, regsyntax.ERR_INVALID_REPEAT_OP)
            return atom
        }
        if next_code == 123 then {
            let brace = regexprog_parse_brace_at(pattern, p.pos)
            if brace.kind == 2 then {
                regexprog_parser_error(p, brace.err_code)
                return atom
            }
            if brace.kind == 1 then {
                regexprog_parser_error(p, regsyntax.ERR_INVALID_REPEAT_OP)
                return atom
            }
        }
    }
    let base = p.flags
    let mutable node_flags = base
    if lazy then {
        if (base & regsyntax.FLAG_NON_GREEDY) != 0 then {
            node_flags = base - regsyntax.FLAG_NON_GREEDY
        } else {
            node_flags = base | regsyntax.FLAG_NON_GREEDY
        }
    }
    let mutable subs: [RegSyntaxRegexp] = []
    subs.push(atom)
    if kind == 1 then {
        return regexprog_make_re(regsyntax.OP_STAR, node_flags, subs, [], 0, 0, 0, "")
    }
    if kind == 2 then {
        return regexprog_make_re(regsyntax.OP_PLUS, node_flags, subs, [], 0, 0, 0, "")
    }
    if kind == 3 then {
        return regexprog_make_re(regsyntax.OP_QUEST, node_flags, subs, [], 0, 0, 0, "")
    }
    return regexprog_make_re(regsyntax.OP_REPEAT, node_flags, subs, [], minimum, maximum, 0, "")
}

function regexprog_append_part(mutable parts: [RegSyntaxRegexp], node: RegSyntaxRegexp) {
    if node.op == regsyntax.OP_LITERAL and parts.length() > 0 then {
        let index = parts.length() - 1
        let mutable prev = parts[index]
        if prev.op == regsyntax.OP_LITERAL and prev.flags == node.flags then {
            let mutable runes: [integer] = prev.rune
            let mutable i = 0
            while i < node.rune.length() {
                runes.push(node.rune[i])
                i += 1
            }
            prev.rune = runes
            parts[index] = prev
            return
        }
    }
    parts.push(node)
}

function regexprog_parse_sequence(mutable p: RegexProgParser) -> RegSyntaxRegexp {
    let pattern = p.pattern
    let plen = pattern.length()
    let mutable parts: [RegSyntaxRegexp] = []
    while p.pos < plen and p.err_code.length() == 0 {
        let ch = pattern[p.pos]
        if ch == '|' or ch == ')' then { break }
        let part = regexprog_parse_quantified(p)
        if p.err_code.length() > 0 then { break }
        if part.op != -1 then {
            regexprog_append_part(parts, part)
        }
    }
    if parts.length() == 0 then {
        return regexprog_make_re(regsyntax.OP_EMPTY_MATCH, 0, [], [], 0, 0, 0, "")
    }
    if parts.length() == 1 then { return parts[0] }
    return regexprog_make_re(regsyntax.OP_CONCAT, 0, parts, [], 0, 0, 0, "")
}

function regexprog_parse_alt(mutable p: RegexProgParser) -> RegSyntaxRegexp {
    let pattern = p.pattern
    let mutable branches: [RegSyntaxRegexp] = []
    branches.push(regexprog_parse_sequence(p))
    while p.err_code.length() == 0 and p.pos < pattern.length() and pattern[p.pos] == '|' {
        p.pos += 1
        branches.push(regexprog_parse_sequence(p))
    }
    if p.err_code.length() > 0 then {
        return regexprog_make_re(regsyntax.OP_NOMATCH, p.flags, [], [], 0, 0, 0, "")
    }
    if branches.length() == 1 then { return branches[0] }
    let mutable all_empty = true
    let mutable i = 0
    while i < branches.length() {
        if branches[i].op != regsyntax.OP_EMPTY_MATCH then { all_empty = false }
        i += 1
    }
    if all_empty then {
        return regexprog_make_re(regsyntax.OP_EMPTY_MATCH, 0, [], [], 0, 0, 0, "")
    }
    return regexprog_make_re(regsyntax.OP_ALTERNATE, 0, branches, [], 0, 0, 0, "")
}

function regexprog_parse_internal(pattern: string, flags: integer) -> RegexProgParseOutput {
    let mutable p = RegexProgParser(pattern: pattern, pos: 0, flags: flags, cap: 1, depth: 0, err_code: "", err_expr: "")
    let node = regexprog_parse_alt(p)
    if p.err_code.length() == 0 and p.pos < pattern.length() then {
        if pattern[p.pos] == ')' then {
            regexprog_parser_error(p, regsyntax.ERR_UNEXPECTED_PAREN)
        } else {
            regexprog_parser_error(p, regsyntax.ERR_INTERNAL_ERROR)
        }
    }
    if p.err_code.length() > 0 then {
        return RegexProgParseOutput(node: regexprog_make_re(regsyntax.OP_NOMATCH, flags, [], [], 0, 0, 0, ""), err_code: p.err_code)
    }
    return RegexProgParseOutput(node: node, err_code: "")
}

function regexprog_validate(pattern: string) -> string {
    let parsed = regexprog_parse_internal(pattern, regsyntax.FLAG_PERL)
    return parsed.err_code
}

function regexprog_parse(s: string, flags: integer) -> Result<RegSyntaxRegexp, RegSyntaxError> {
    if (flags & regsyntax.FLAG_LITERAL) != 0 then {
        let mutable runes: [integer] = []
        let mutable i = 0
        while i < s.length() {
            runes.push(s[i] as integer)
            i += 1
        }
        return Result.ok(value: regexprog_make_re(regsyntax.OP_LITERAL, flags, [], runes, 0, 0, 0, ""))
    }
    let parsed = regexprog_parse_internal(s, flags)
    if parsed.err_code.length() > 0 then {
        return Result.error(problem: RegSyntaxError(code: parsed.err_code, expr: s))
    }
    return Result.ok(value: parsed.node)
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
