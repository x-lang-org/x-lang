// X standard library: regular expression syntax tree and program helpers
// (module regsyntax)
//
// Implements the public data model of Go's regexp/syntax package: operator
// constants (Op*), instruction ops (Inst*), flags, empty-width assertions,
// error codes, Regexp AST nodes with String/Simplify/Equal/MaxCap/CapNames,
// and Inst match helpers over Unicode scalar values.

module regsyntax

import errors
import strings
import unicode
import unicode_casetables

constant REGSYNTAX_OP_NOMATCH = 1
constant REGSYNTAX_OP_EMPTY_MATCH = 2
constant REGSYNTAX_OP_LITERAL = 3
constant REGSYNTAX_OP_CHAR_CLASS = 4
constant REGSYNTAX_OP_ANY_CHAR_NOT_NL = 5
constant REGSYNTAX_OP_ANY_CHAR = 6
constant REGSYNTAX_OP_BEGIN_LINE = 7
constant REGSYNTAX_OP_END_LINE = 8
constant REGSYNTAX_OP_BEGIN_TEXT = 9
constant REGSYNTAX_OP_END_TEXT = 10
constant REGSYNTAX_OP_WORD_BOUNDARY = 11
constant REGSYNTAX_OP_NO_WORD_BOUNDARY = 12
constant REGSYNTAX_OP_CAPTURE = 13
constant REGSYNTAX_OP_STAR = 14
constant REGSYNTAX_OP_PLUS = 15
constant REGSYNTAX_OP_QUEST = 16
constant REGSYNTAX_OP_REPEAT = 17
constant REGSYNTAX_OP_CONCAT = 18
constant REGSYNTAX_OP_ALTERNATE = 19

constant REGSYNTAX_FLAG_FOLD_CASE = 1
constant REGSYNTAX_FLAG_LITERAL = 2
constant REGSYNTAX_FLAG_CLASS_NL = 4
constant REGSYNTAX_FLAG_DOT_NL = 8
constant REGSYNTAX_FLAG_ONE_LINE = 16
constant REGSYNTAX_FLAG_NON_GREEDY = 32
constant REGSYNTAX_FLAG_PERL_X = 64
constant REGSYNTAX_FLAG_UNICODE_GROUPS = 128
constant REGSYNTAX_FLAG_WAS_DOLLAR = 256
constant REGSYNTAX_FLAG_SIMPLE = 512
constant REGSYNTAX_FLAG_MATCH_NL = 12
constant REGSYNTAX_FLAG_PERL = 212
constant REGSYNTAX_FLAG_POSIX = 0

constant REGSYNTAX_INST_ALT = 0
constant REGSYNTAX_INST_ALT_MATCH = 1
constant REGSYNTAX_INST_CAPTURE = 2
constant REGSYNTAX_INST_EMPTY_WIDTH = 3
constant REGSYNTAX_INST_MATCH = 4
constant REGSYNTAX_INST_FAIL = 5
constant REGSYNTAX_INST_NOP = 6
constant REGSYNTAX_INST_RUNE = 7
constant REGSYNTAX_INST_RUNE1 = 8
constant REGSYNTAX_INST_RUNE_ANY = 9
constant REGSYNTAX_INST_RUNE_ANY_NOT_NL = 10

constant REGSYNTAX_EMPTY_BEGIN_LINE = 1
constant REGSYNTAX_EMPTY_END_LINE = 2
constant REGSYNTAX_EMPTY_BEGIN_TEXT = 4
constant REGSYNTAX_EMPTY_END_TEXT = 8
constant REGSYNTAX_EMPTY_WORD_BOUNDARY = 16
constant REGSYNTAX_EMPTY_NO_WORD_BOUNDARY = 32

constant REGSYNTAX_ERR_INTERNAL_ERROR = "regexp/syntax: internal error"
constant REGSYNTAX_ERR_INVALID_CHAR_CLASS = "invalid character class"
constant REGSYNTAX_ERR_INVALID_CHAR_RANGE = "invalid character class range"
constant REGSYNTAX_ERR_INVALID_ESCAPE = "invalid escape sequence"
constant REGSYNTAX_ERR_INVALID_NAMED_CAPTURE = "invalid named capture"
constant REGSYNTAX_ERR_INVALID_PERL_OP = "invalid or unsupported Perl syntax"
constant REGSYNTAX_ERR_INVALID_REPEAT_OP = "invalid nested repetition operator"
constant REGSYNTAX_ERR_INVALID_REPEAT_SIZE = "invalid repeat count"
constant REGSYNTAX_ERR_INVALID_UTF8 = "invalid UTF-8"
constant REGSYNTAX_ERR_MISSING_BRACKET = "missing closing ]"
constant REGSYNTAX_ERR_MISSING_PAREN = "missing closing )"
constant REGSYNTAX_ERR_MISSING_REPEAT_ARGUMENT = "missing argument to repetition operator"
constant REGSYNTAX_ERR_TRAILING_BACKSLASH = "trailing backslash at end of expression"
constant REGSYNTAX_ERR_UNEXPECTED_PAREN = "unexpected )"
constant REGSYNTAX_ERR_NESTING_DEPTH = "expression nests too deeply"
constant REGSYNTAX_ERR_LARGE = "expression too large"

record RegSyntaxError {
    code: string,
    expr: string,
}

record RegSyntaxRegexp {
    op: integer,
    flags: integer,
    sub: [RegSyntaxRegexp],
    rune: [integer],
    min: integer,
    max: integer,
    cap: integer,
    name: string,
}

record RegSyntaxInst {
    op: integer,
    out: integer,
    arg: integer,
    rune: [integer],
}

function regsyntax_error_string(e: RegSyntaxError) -> string {
    return "error parsing regexp: " + e.code + ": `" + e.expr + "`"
}

function regsyntax_empty_op_context(r1: integer, r2: integer) -> integer {
    let mutable op = REGSYNTAX_EMPTY_NO_WORD_BOUNDARY
    let mutable boundary = 0
    if regsyntax_is_word_char(r1) then {
        boundary = 1
    } else if r1 == 10 then {
        op = op | REGSYNTAX_EMPTY_BEGIN_LINE
    } else if r1 < 0 then {
        op = op | REGSYNTAX_EMPTY_BEGIN_TEXT | REGSYNTAX_EMPTY_BEGIN_LINE
    }
    if regsyntax_is_word_char(r2) then {
        boundary = boundary ^ 1
    } else if r2 == 10 then {
        op = op | REGSYNTAX_EMPTY_END_LINE
    } else if r2 < 0 then {
        op = op | REGSYNTAX_EMPTY_END_TEXT | REGSYNTAX_EMPTY_END_LINE
    }
    if boundary != 0 then {
        return op ^ (REGSYNTAX_EMPTY_WORD_BOUNDARY | REGSYNTAX_EMPTY_NO_WORD_BOUNDARY)
    }
    return op
}

function regsyntax_is_word_char(r: integer) -> boolean {
    return (r >= 97 and r <= 122) or (r >= 65 and r <= 90) or (r >= 48 and r <= 57) or r == 95
}

function regsyntax_op_string(op: integer) -> string {
    if op == REGSYNTAX_OP_NOMATCH then { return "NoMatch" }
    if op == REGSYNTAX_OP_EMPTY_MATCH then { return "EmptyMatch" }
    if op == REGSYNTAX_OP_LITERAL then { return "Literal" }
    if op == REGSYNTAX_OP_CHAR_CLASS then { return "CharClass" }
    if op == REGSYNTAX_OP_ANY_CHAR_NOT_NL then { return "AnyCharNotNL" }
    if op == REGSYNTAX_OP_ANY_CHAR then { return "AnyChar" }
    if op == REGSYNTAX_OP_BEGIN_LINE then { return "BeginLine" }
    if op == REGSYNTAX_OP_END_LINE then { return "EndLine" }
    if op == REGSYNTAX_OP_BEGIN_TEXT then { return "BeginText" }
    if op == REGSYNTAX_OP_END_TEXT then { return "EndText" }
    if op == REGSYNTAX_OP_WORD_BOUNDARY then { return "WordBoundary" }
    if op == REGSYNTAX_OP_NO_WORD_BOUNDARY then { return "NoWordBoundary" }
    if op == REGSYNTAX_OP_CAPTURE then { return "Capture" }
    if op == REGSYNTAX_OP_STAR then { return "Star" }
    if op == REGSYNTAX_OP_PLUS then { return "Plus" }
    if op == REGSYNTAX_OP_QUEST then { return "Quest" }
    if op == REGSYNTAX_OP_REPEAT then { return "Repeat" }
    if op == REGSYNTAX_OP_CONCAT then { return "Concat" }
    if op == REGSYNTAX_OP_ALTERNATE then { return "Alternate" }
    return "Op(" + string(op) + ")"
}

function regsyntax_inst_op_string(op: integer) -> string {
    if op == REGSYNTAX_INST_ALT then { return "Alt" }
    if op == REGSYNTAX_INST_ALT_MATCH then { return "AltMatch" }
    if op == REGSYNTAX_INST_CAPTURE then { return "Capture" }
    if op == REGSYNTAX_INST_EMPTY_WIDTH then { return "EmptyWidth" }
    if op == REGSYNTAX_INST_MATCH then { return "Match" }
    if op == REGSYNTAX_INST_FAIL then { return "Fail" }
    if op == REGSYNTAX_INST_NOP then { return "Nop" }
    if op == REGSYNTAX_INST_RUNE then { return "Rune" }
    if op == REGSYNTAX_INST_RUNE1 then { return "Rune1" }
    if op == REGSYNTAX_INST_RUNE_ANY then { return "RuneAny" }
    if op == REGSYNTAX_INST_RUNE_ANY_NOT_NL then { return "RuneAnyNotNL" }
    return "InstOp(" + string(op) + ")"
}

function regsyntax_regexp_is_literal(re: RegSyntaxRegexp) -> boolean {
    return re.op == REGSYNTAX_OP_LITERAL
}

function regsyntax_regexp_max_cap(re: RegSyntaxRegexp) -> integer {
    let mutable m = 0
    if re.op == REGSYNTAX_OP_CAPTURE then {
        m = re.cap
    }
    let mutable i = 0
    while i < re.sub.length() {
        let n = regsyntax_regexp_max_cap(re.sub[i])
        if n > m then { m = n }
        i += 1
    }
    return m
}

function regsyntax_regexp_cap_names(re: RegSyntaxRegexp) -> [string] {
    let mutable names: [string] = []
    let mutable i = 0
    while i <= regsyntax_regexp_max_cap(re) {
        names.push("")
        i += 1
    }
    regsyntax_collect_cap_names(re, names)
    return names
}

function regsyntax_collect_cap_names(re: RegSyntaxRegexp, mutable names: [string]) {
    if re.op == REGSYNTAX_OP_CAPTURE and re.cap >= 0 and re.cap < names.length() then {
        names[re.cap] = re.name
    }
    let mutable i = 0
    while i < re.sub.length() {
        regsyntax_collect_cap_names(re.sub[i], names)
        i += 1
    }
}

function regsyntax_regexp_equal(a: RegSyntaxRegexp, b: RegSyntaxRegexp) -> boolean {
    if a.op != b.op then { return false }
    if a.flags != b.flags then { return false }
    if a.min != b.min or a.max != b.max then { return false }
    if a.cap != b.cap or a.name != b.name then { return false }
    if a.rune.length() != b.rune.length() then { return false }
    let mutable i = 0
    while i < a.rune.length() {
        if a.rune[i] != b.rune[i] then { return false }
        i += 1
    }
    if a.sub.length() != b.sub.length() then { return false }
    i = 0
    while i < a.sub.length() {
        if not regsyntax_regexp_equal(a.sub[i], b.sub[i]) then { return false }
        i += 1
    }
    return true
}

function regsyntax_escape_rune(r: integer) -> string {
    let ch = r as character
    if unicode.is_printable(ch) then {
        if ch == '\\' or ch == '.' or ch == '+' or ch == '*' or ch == '?' or ch == '(' or ch == ')' or ch == '|' or ch == '[' or ch == ']' or ch == '{' or ch == '}' or ch == '^' or ch == '$' then {
            return "\\" + string(ch)
        }
        return string(ch)
    }
    if r == 7 then { return "\\a" }
    if r == 12 then { return "\\f" }
    if r == 10 then { return "\\n" }
    if r == 13 then { return "\\r" }
    if r == 9 then { return "\\t" }
    if r == 11 then { return "\\v" }
    if r < 256 then {
        return "\\x0" + regsyntax_hex(r)
    }
    return "\\x{{" + regsyntax_hex(r) + "}}"
}

function regsyntax_hex(r: integer) -> string {
    let digits = "0123456789abcdef"
    let mutable value = r
    let mutable out = ""
    if value == 0 then { return "0" }
    while value > 0 {
        out = string(digits[value & 15]) + out
        value = value >> 4
    }
    return out
}

function regsyntax_regexp_string(re: RegSyntaxRegexp) -> string {
    return regsyntax_write_regexp(re, 0, 0)
}

function regsyntax_precedence(op: integer) -> integer {
    if op == REGSYNTAX_OP_ALTERNATE then { return 1 }
    if op == REGSYNTAX_OP_CONCAT then { return 2 }
    if op == REGSYNTAX_OP_STAR or op == REGSYNTAX_OP_PLUS or op == REGSYNTAX_OP_QUEST or op == REGSYNTAX_OP_REPEAT then { return 3 }
    return 4
}

function regsyntax_node_string(re: RegSyntaxRegexp) -> string {
    if re.op == REGSYNTAX_OP_NOMATCH then { return "[^\\x00-\\x{{10FFFF}}]" }
    if re.op == REGSYNTAX_OP_EMPTY_MATCH then { return "" }
    if re.op == REGSYNTAX_OP_LITERAL then {
        let mutable s = ""
        let mutable i = 0
        while i < re.rune.length() {
            s = s + regsyntax_escape_rune(re.rune[i])
            i += 1
        }
        return s
    }
    if re.op == REGSYNTAX_OP_CHAR_CLASS then {
        let mutable s = "["
        let mutable i = 0
        while i + 1 < re.rune.length() {
            let lo = re.rune[i]
            let hi = re.rune[i + 1]
            if lo == hi then {
                s = s + regsyntax_escape_rune(lo)
            } else {
                s = s + regsyntax_escape_rune(lo) + "-" + regsyntax_escape_rune(hi)
            }
            i += 2
        }
        return s + "]"
    }
    if re.op == REGSYNTAX_OP_ANY_CHAR_NOT_NL then { return "." }
    if re.op == REGSYNTAX_OP_ANY_CHAR then { return "(?s:.)" }
    if re.op == REGSYNTAX_OP_BEGIN_LINE then { return "^" }
    if re.op == REGSYNTAX_OP_END_LINE then { return "$" }
    if re.op == REGSYNTAX_OP_BEGIN_TEXT then { return "\\A" }
    if re.op == REGSYNTAX_OP_END_TEXT then {
        if (re.flags & REGSYNTAX_FLAG_WAS_DOLLAR) != 0 then { return "$" }
        return "\\z"
    }
    if re.op == REGSYNTAX_OP_WORD_BOUNDARY then { return "\\b" }
    if re.op == REGSYNTAX_OP_NO_WORD_BOUNDARY then { return "\\B" }
    if re.op == REGSYNTAX_OP_CAPTURE then {
        let mutable open = "("
        if re.name.length() > 0 then {
            open = "(?P<" + re.name + ">"
        }
        return open + regsyntax_write_regexp(re.sub[0], 0, 0) + ")"
    }
    if re.op == REGSYNTAX_OP_STAR or re.op == REGSYNTAX_OP_PLUS or re.op == REGSYNTAX_OP_QUEST then {
        let inner = regsyntax_write_regexp(re.sub[0], 3, 0)
        if re.op == REGSYNTAX_OP_STAR then { return inner + "*" }
        if re.op == REGSYNTAX_OP_PLUS then { return inner + "+" }
        return inner + "?"
    }
    if re.op == REGSYNTAX_OP_REPEAT then {
        let inner = regsyntax_write_regexp(re.sub[0], 3, 0)
        if re.max < 0 then {
            return inner + "{{" + string(re.min) + ",}}"
        }
        if re.max == re.min then {
            return inner + "{{" + string(re.min) + "}}"
        }
        return inner + "{{" + string(re.min) + "," + string(re.max) + "}}"
    }
    if re.op == REGSYNTAX_OP_CONCAT then {
        let mutable s = ""
        let mutable i = 0
        while i < re.sub.length() {
            s = s + regsyntax_write_regexp(re.sub[i], 2, 0)
            i += 1
        }
        return s
    }
    // Alternate
    let mutable s = ""
    let mutable i = 0
    while i < re.sub.length() {
        if i > 0 then { s = s + "|" }
        s = s + regsyntax_write_regexp(re.sub[i], 1, 0)
        i += 1
    }
    return s
}

function regsyntax_write_regexp(re: RegSyntaxRegexp, outer_prec: integer, pad: integer) -> string {
    let s = regsyntax_node_string(re)
    let prec = regsyntax_precedence(re.op)
    if prec < outer_prec then {
        return "(" + s + ")"
    }
    return s
}

function regsyntax_inst_match_empty_width(inst: RegSyntaxInst, before: integer, after: integer) -> boolean {
    if inst.arg == REGSYNTAX_EMPTY_BEGIN_LINE then {
        return before == 10 or before == -1
    }
    if inst.arg == REGSYNTAX_EMPTY_END_LINE then {
        return after == 10 or after == -1
    }
    if inst.arg == REGSYNTAX_EMPTY_BEGIN_TEXT then {
        return before == -1
    }
    if inst.arg == REGSYNTAX_EMPTY_END_TEXT then {
        return after == -1
    }
    if inst.arg == REGSYNTAX_EMPTY_WORD_BOUNDARY then {
        return regsyntax_is_word_char(before) != regsyntax_is_word_char(after)
    }
    if inst.arg == REGSYNTAX_EMPTY_NO_WORD_BOUNDARY then {
        return regsyntax_is_word_char(before) == regsyntax_is_word_char(after)
    }
    return false
}

function regsyntax_inst_match_rune_pos(inst: RegSyntaxInst, r: integer) -> integer {
    let n = inst.rune.length()
    if n == 0 then { return -1 }
    if n == 1 then {
        let r0 = inst.rune[0]
        if r == r0 then { return 0 }
        if (inst.arg & REGSYNTAX_FLAG_FOLD_CASE) != 0 then {
            let mutable folded = unicode.simple_fold(r0 as character) as integer
            let mutable steps = 0
            while folded != r0 and steps < 64 {
                if r == folded then { return 0 }
                let next = unicode.simple_fold(folded as character) as integer
                if next == folded then { break }
                folded = next
                steps += 1
            }
        }
        return -1
    }
    let mutable i = 0
    while i + 1 < n {
        let lo = inst.rune[i]
        let hi = inst.rune[i + 1]
        if lo <= r and r <= hi then {
            return i
        }
        i += 2
    }
    if (inst.arg & REGSYNTAX_FLAG_FOLD_CASE) != 0 then {
        let folded = unicode.simple_fold(r as character) as integer
        i = 0
        while i + 1 < n {
            let lo = inst.rune[i]
            let hi = inst.rune[i + 1]
            if lo <= folded and folded <= hi then {
                return i
            }
            i += 2
        }
    }
    return -1
}

function regsyntax_inst_match_rune(inst: RegSyntaxInst, r: integer) -> boolean {
    return regsyntax_inst_match_rune_pos(inst, r) >= 0
}

function regsyntax_simplify(re: RegSyntaxRegexp) -> RegSyntaxRegexp {
    if re.op == REGSYNTAX_OP_CAPTURE or re.op == REGSYNTAX_OP_STAR or re.op == REGSYNTAX_OP_PLUS or re.op == REGSYNTAX_OP_QUEST or re.op == REGSYNTAX_OP_REPEAT then {
        let mutable out_re = re
        let inner = regsyntax_simplify(re.sub[0])
        let mutable subs: [RegSyntaxRegexp] = [inner]
        out_re.sub = subs
        if re.op == REGSYNTAX_OP_REPEAT then {
            let mutable zero = out_re
            if re.min == 0 and re.max == 0 then {
                zero.op = REGSYNTAX_OP_EMPTY_MATCH
                let mutable no_subs: [RegSyntaxRegexp] = []
                zero.sub = no_subs
                return zero
            }
            if re.min == 1 and re.max == 1 then {
                return inner
            }
            if re.max == -1 then {
                if re.min == 0 then {
                    zero.op = REGSYNTAX_OP_STAR
                    return zero
                }
                if re.min == 1 then {
                    zero.op = REGSYNTAX_OP_PLUS
                    return zero
                }
            }
        }
        return out_re
    }
    if re.op == REGSYNTAX_OP_CONCAT or re.op == REGSYNTAX_OP_ALTERNATE then {
        let mutable subs: [RegSyntaxRegexp] = []
        let mutable i = 0
        while i < re.sub.length() {
            let s = regsyntax_simplify(re.sub[i])
            if re.op == REGSYNTAX_OP_CONCAT and s.op == REGSYNTAX_OP_EMPTY_MATCH then {
                i += 1
                continue
            }
            if re.op == REGSYNTAX_OP_ALTERNATE and s.op == REGSYNTAX_OP_NOMATCH then {
                i += 1
                continue
            }
            subs.push(s)
            i += 1
        }
        if re.op == REGSYNTAX_OP_CONCAT then {
            if subs.length() == 0 then {
                let mutable empty = re
                empty.op = REGSYNTAX_OP_EMPTY_MATCH
                let mutable none_list: [RegSyntaxRegexp] = []
                empty.sub = none_list
                return empty
            }
            if subs.length() == 1 then {
                return subs[0]
            }
        }
        if re.op == REGSYNTAX_OP_ALTERNATE then {
            if subs.length() == 0 then {
                let mutable none_re = re
                none_re.op = REGSYNTAX_OP_NOMATCH
                let mutable none_list: [RegSyntaxRegexp] = []
                none_re.sub = none_list
                return none_re
            }
            if subs.length() == 1 then {
                return subs[0]
            }
        }
        let mutable out_re = re
        out_re.sub = subs
        return out_re
    }
    return re
}
