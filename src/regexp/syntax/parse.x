// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/regexp/syntax/parse.x
module syntax

import sort
import strings
import sync
import unicode
import unicode.utf8

// An Error describes a failure to parse a regular expression
// and gives the offending expression.
export struct ErrorValue {
    export code: ErrorCode,
    export expr: string,
}

export function (e: &ErrorValue).error() -> string {
    return "error parsing regexp: " + e.code.string() + ": `" + e.expr + "`"
}

// An ErrorCode describes a failure to parse a regular expression.
export type ErrorCode = string

// Unexpected error
export const ERR_INTERNAL_ERROR: ErrorCode = "regexp/syntax: internal error"

// Parse errors
export const ERR_INVALID_CHAR_CLASS: ErrorCode = "invalid character class"

export const ERR_INVALID_CHAR_RANGE: ErrorCode = "invalid character class range"

export const ERR_INVALID_ESCAPE: ErrorCode = "invalid escape sequence"

export const ERR_INVALID_NAMED_CAPTURE: ErrorCode = "invalid named capture"

export const ERR_INVALID_PERL_OP: ErrorCode = "invalid or unsupported Perl syntax"

export const ERR_INVALID_REPEAT_OP: ErrorCode = "invalid nested repetition operator"

export const ERR_INVALID_REPEAT_SIZE: ErrorCode = "invalid repeat count"

export const ERR_INVALID_UTF8: ErrorCode = "invalid UTF-8"

export const ERR_MISSING_BRACKET: ErrorCode = "missing closing ]"

export const ERR_MISSING_PAREN: ErrorCode = "missing closing )"

export const ERR_MISSING_REPEAT_ARGUMENT: ErrorCode = "missing argument to repetition operator"

export const ERR_TRAILING_BACKSLASH: ErrorCode = "trailing backslash at end of expression"

export const ERR_UNEXPECTED_PAREN: ErrorCode = "unexpected )"

export const ERR_NESTING_DEPTH: ErrorCode = "expression nests too deeply"

export const ERR_LARGE: ErrorCode = "expression too large"

export function (e: ErrorCode).string() -> string {
    return e as string
}

// Flags control the behavior of the parser and record information about regexp context.
export type Flags = uint16

export const FOLD_CASE: Flags = 1

export const LITERAL: Flags = 2

export const CLASS_NL: Flags = 4

export const DOT_NL: Flags = 8

export const ONE_LINE: Flags = 16

export const NON_GREEDY: Flags = 32

export const PERL_X: Flags = 64

export const UNICODE_GROUPS: Flags = 128

export const WAS_DOLLAR: Flags = 256

export const SIMPLE: Flags = 512

export const MATCH_NL = CLASS_NL | DOT_NL

export const PERL = CLASS_NL | ONE_LINE | PERL_X | UNICODE_GROUPS

export const POSIX: Flags = 0

const OP_LEFT_PAREN: Op = 128

const OP_VERTICAL_BAR: Op = 129

// MAX_HEIGHT is the maximum height of a regexp parse tree.
// It is somewhat arbitrarily chosen, but the idea is to be large enough
// that no one will actually hit in real use but at the same time small enough
// that recursion on the Regexp tree will not hit the 1GB Go stack limit.
// The maximum amount of stack for a single recursive frame is probably
// closer to 1kB, so this could potentially be raised, but it seems unlikely
// that people have regexps nested even this deeply.
// We ran a test on Google's C++ code base and turned up only
// a single use case with depth > 100; it had depth 128.
// Using depth 1000 should be plenty of margin.
// As an optimization, we don't even bother calculating heights
// until we've allocated at least maxHeight Regexp structures.
const MAX_HEIGHT = 1000

const MAX_SIZE = (128 << 20) / INST_SIZE

const INST_SIZE = 5 * 8

const MAX_RUNES = (128 << 20) / RUNE_SIZE

const RUNE_SIZE = 4

struct Parser {
    flags: Flags,
    stack: [&Regexp],
    free: &Regexp,
    num_cap: integer,
    whole_regexp: string,
    tmp_class: [character],
    num_regexp: integer,
    num_runes: integer,
    repeats: int64,
    height: {&Regexp: integer},
    size: {&Regexp: int64},
}

function (mutable p: &Parser).new_regexp(op: Op) -> &Regexp {
    let mutable re = p.free
    if re != nil {
        p.free = re.sub0[0]
        *re = Regexp {}
    } else {
        re = &Regexp {}
        p.num_regexp += 1
    }
    re.op = op
    return re
}

function (mutable p: &Parser).reuse(mutable re: &Regexp) {
    if p.height != nil {
        p.height.remove(re)
    }
    re.sub0[0] = p.free
    p.free = re
}

function (mutable p: &Parser).check_limits(re: &Regexp) {
    if p.num_runes > MAX_RUNES {
        panic(ERR_LARGE)
    }
    p.check_size(re)
    p.check_height(re)
}

function (mutable p: &Parser).check_size(re: &Regexp) {
    if p.size == nil {
        if p.repeats == 0 {
            p.repeats = 1
        }
        if re.op == OP_REPEAT {
            let mutable n = re.max
            if n == -1 {
                n = re.min
            }
            if n <= 0 {
                n = 1
            }
            if n as int64 > MAX_SIZE / p.repeats {
                p.repeats = MAX_SIZE
            } else {
                p.repeats *= n as int64
            }
        }
        if p.num_regexp as int64 < MAX_SIZE / p.repeats {
            return
        }
        p.size = ({&Regexp: int64})::new()
        for re in p.stack {
            p.check_size(re)
        }
    }
    if p.calc_size(re, true) > MAX_SIZE {
        panic(ERR_LARGE)
    }
}

function (mutable p: &Parser).calc_size(re: &Regexp, force: boolean) -> int64 {
    if not force {
        {
            let (size, ok) = p.size[re]
            if ok {
                return size
            }
        }
    }
    let mutable size: int64 = 0
    when re.op is {
        OP_LITERAL => {
            size = re.rune.length() as int64
        }
        OP_CAPTURE | OP_STAR => {
            size = 2 + p.calc_size(re.sub[0], false)
        }
        OP_PLUS | OP_QUEST => {
            size = 1 + p.calc_size(re.sub[0], false)
        }
        OP_CONCAT => {
            for sub in re.sub {
                size += p.calc_size(sub, false)
            }
        }
        OP_ALTERNATE => {
            for sub in re.sub {
                size += p.calc_size(sub, false)
            }
            if re.sub.length() > 1 {
                size += (re.sub.length() as int64) - 1
            }
        }
        OP_REPEAT => {
            let sub = p.calc_size(re.sub[0], false)
            if re.max == -1 {
                if re.min == 0 {
                    size = 2 + sub
                } else {
                    size = 1 + (re.min as int64) * sub
                }
                break
            }
            size = (re.max as int64) * sub + ((re.max - re.min) as int64)
        }
    }
    size = max(1, size)
    p.size[re] = size
    return size
}

function (mutable p: &Parser).check_height(re: &Regexp) {
    if p.num_regexp < MAX_HEIGHT {
        return
    }
    if p.height == nil {
        p.height = ({&Regexp: integer})::new()
        for re in p.stack {
            p.check_height(re)
        }
    }
    if p.calc_height(re, true) > MAX_HEIGHT {
        panic(ERR_NESTING_DEPTH)
    }
}

function (mutable p: &Parser).calc_height(re: &Regexp, force: boolean) -> integer {
    if not force {
        {
            let (h, ok) = p.height[re]
            if ok {
                return h
            }
        }
    }
    let mutable h = 1
    for sub in re.sub {
        let hsub = p.calc_height(sub, false)
        if h < 1 + hsub {
            h = 1 + hsub
        }
    }
    p.height[re] = h
    return h
}

// Parser.push pushes the regexp re onto the parse stack and returns the regexp.
function (mutable p: &Parser).push(mutable re: &Regexp) -> &Regexp {
    p.num_runes += re.rune.length()
    if re.op == OP_CHAR_CLASS and re.rune.length() == 2 and re.rune[0] == re.rune[1] {
        if p.maybe_concat(re.rune[0], p.flags & ~(FOLD_CASE as Flags)) {
            return nil
        }
        re.op = OP_LITERAL
        re.rune = re.rune[..<1]
        re.flags = p.flags & ~(FOLD_CASE as Flags)
    } else if (re.op == OP_CHAR_CLASS and re.rune.length() == 4 and re.rune[0] == re.rune[1] and re.rune[2] == re.rune[3] and unicode::simple_fold(re.rune[0]) == re.rune[2] and unicode::simple_fold(re.rune[2]) == re.rune[0]) or (re.op == OP_CHAR_CLASS and re.rune.length() == 2 and re.rune[0] + 1 == re.rune[1] and unicode::simple_fold(re.rune[0]) == re.rune[1] and unicode::simple_fold(re.rune[1]) == re.rune[0]) {
        if p.maybe_concat(re.rune[0], p.flags | FOLD_CASE) {
            return nil
        }
        re.op = OP_LITERAL
        re.rune = re.rune[..<1]
        re.flags = p.flags | FOLD_CASE
    } else {
        p.maybe_concat(-1, 0)
    }
    p.stack = p.stack.appending(re)
    p.check_limits(re)
    return re
}

// Parser.maybe_concat implements incremental concatenation
// of literal characters into string nodes. The parser calls this
// before each push, so only the top fragment of the stack
// might need processing. Since this is called before a push,
// the topmost literal is no longer subject to operators like *
// (Otherwise ab* would turn into (ab)*.)
// If r >= 0 and there's a node left over, maybeConcat uses it
// to push r with the given flags.
// maybeConcat reports whether r was pushed.
function (mutable p: &Parser).maybe_concat(r: character, flags: Flags) -> boolean {
    let n = p.stack.length()
    if n < 2 {
        return false
    }
    let mutable re1 = p.stack[n - 1]
    let mutable re2 = p.stack[n - 2]
    if re1.op != OP_LITERAL or re2.op != OP_LITERAL or re1.flags & FOLD_CASE != re2.flags & FOLD_CASE {
        return false
    }
    re2.rune = re2.rune.extend(re1.rune)
    if r >= 0 {
        re1.rune = re1.rune0[..<1]
        re1.rune[0] = r
        re1.flags = flags
        return true
    }
    p.stack = p.stack[..<n - 1]
    p.reuse(re1)
    return false
}

// Parser.literal pushes a literal regexp for the character r on the stack.
function (mutable p: &Parser).literal(mutable r: character) {
    let mutable re = p.new_regexp(OP_LITERAL)
    re.flags = p.flags
    if p.flags & FOLD_CASE != 0 {
        r = min_fold_rune(r)
    }
    re.rune0[0] = r
    re.rune = re.rune0[..<1]
    p.push(re)
}

// min_fold_rune returns the minimum character fold-equivalent to r.
function min_fold_rune(mutable r: character) -> character {
    if r < MIN_FOLD or r > MAX_FOLD {
        return r
    }
    let mutable m = r
    let r0 = r
    {
        r = unicode::simple_fold(r)
        while r != r0 {
            m = min(m, r)
            r = unicode::simple_fold(r)
        }
    }
    return m
}

// Parser.op_inner pushes a regexp with the given op onto the stack
// and returns that regexp.
function (mutable p: &Parser).op_inner(op: Op) -> &Regexp {
    let mutable re = p.new_regexp(op)
    re.flags = p.flags
    return p.push(re)
}

// Parser.repeat replaces the top stack element with itself repeated according to op, min, max.
// before is the regexp suffix starting at the repetition operator.
// after is the regexp suffix following after the repetition operator.
// repeat returns an updated 'after' and an error, if any.
function (mutable p: &Parser).repeat(op: Op, min: integer, max: integer, before: string, mutable after: string, last_repeat: string) -> (string, Error) {
    let mutable flags = p.flags
    if p.flags & PERL_X != 0 {
        if after.length() > 0 and after[0] == '?' {
            after = after[1..]
            flags ^= NON_GREEDY
        }
        if last_repeat != "" {
            return ("", &ErrorValue { code: ERR_INVALID_REPEAT_OP, expr: last_repeat[..<last_repeat.length() - after.length()] })
        }
    }
    let n = p.stack.length()
    if n == 0 {
        return ("", &ErrorValue { code: ERR_MISSING_REPEAT_ARGUMENT, expr: before[..<before.length() - after.length()] })
    }
    let sub = p.stack[n - 1]
    if sub.op >= OP_PSEUDO {
        return ("", &ErrorValue { code: ERR_MISSING_REPEAT_ARGUMENT, expr: before[..<before.length() - after.length()] })
    }
    let mutable re = p.new_regexp(op)
    re.min = min
    re.max = max
    re.flags = flags
    re.sub = re.sub0[..<1]
    re.sub[0] = sub
    p.stack[n - 1] = re
    p.check_limits(re)
    if op == OP_REPEAT and (min >= 2 or max >= 2) and not repeat_is_valid(re, 1000) {
        return ("", &ErrorValue { code: ERR_INVALID_REPEAT_SIZE, expr: before[..<before.length() - after.length()] })
    }
    return (after, nil)
}

// repeat_is_valid reports whether the repetition re is valid.
// Valid means that the combination of the top-level repetition
// and any inner repetitions does not exceed n copies of the
// innermost thing.
// This function rewalks the regexp tree and is called for every repetition,
// so we have to worry about inducing quadratic behavior in the parser.
// We avoid this by only calling repeatIsValid when min or max >= 2.
// In that case the depth of any >= 2 nesting can only get to 9 without
// triggering a parse error, so each subtree can only be rewalked 9 times.
function repeat_is_valid(re: &Regexp, mutable n: integer) -> boolean {
    if re.op == OP_REPEAT {
        let mutable m = re.max
        if m == 0 {
            return true
        }
        if m < 0 {
            m = re.min
        }
        if m > n {
            return false
        }
        if m > 0 {
            n /= m
        }
    }
    for sub in re.sub {
        if not repeat_is_valid(sub, n) {
            return false
        }
    }
    return true
}

// Parser.concat replaces the top of the stack (above the topmost '|' or '(') with its concatenation.
function (mutable p: &Parser).concat() -> &Regexp {
    p.maybe_concat(-1, 0)
    let mutable i = p.stack.length()
    while i > 0 and p.stack[i - 1].op < OP_PSEUDO {
        i -= 1
    }
    let subs = p.stack[i..]
    p.stack = p.stack[..<i]
    if subs.length() == 0 {
        return p.push(p.new_regexp(OP_EMPTY_MATCH))
    }
    return p.push(p.collapse(subs, OP_CONCAT))
}

// Parser.alternate replaces the top of the stack (above the topmost '(') with its alternation.
function (mutable p: &Parser).alternate() -> &Regexp {
    let mutable i = p.stack.length()
    while i > 0 and p.stack[i - 1].op < OP_PSEUDO {
        i -= 1
    }
    let subs = p.stack[i..]
    p.stack = p.stack[..<i]
    if subs.length() > 0 {
        clean_alt(subs[subs.length() - 1])
    }
    if subs.length() == 0 {
        return p.push(p.new_regexp(OP_NO_MATCH))
    }
    return p.push(p.collapse(subs, OP_ALTERNATE))
}

// clean_alt cleans re for eventual inclusion in an alternation.
function clean_alt(mutable re: &Regexp) {
    when re.op is {
        OP_CHAR_CLASS => {
            re.rune = clean_class(&re.rune)
            if re.rune.length() == 2 and re.rune[0] == 0 and re.rune[1] == unicode::MAX_RUNE {
                re.rune = nil
                re.op = OP_ANY_CHAR
                return
            }
            if re.rune.length() == 4 and re.rune[0] == 0 and re.rune[1] == '\n' - 1 and re.rune[2] == '\n' + 1 and re.rune[3] == unicode::MAX_RUNE {
                re.rune = nil
                re.op = OP_ANY_CHAR_NOT_NL
                return
            }
            if re.rune.capacity() - re.rune.length() > 100 {
                re.rune = re.rune0[..<0].extend(re.rune)
            }
        }
    }
}

// Parser.collapse returns the result of applying op to sub.
// If sub contains op nodes, they all get hoisted up
// so that there is never a concat of a concat or an
// alternate of an alternate.
function (mutable p: &Parser).collapse(subs: [&Regexp], op: Op) -> &Regexp {
    if subs.length() == 1 {
        return subs[0]
    }
    let mutable re = p.new_regexp(op)
    re.sub = re.sub0[..<0]
    for sub in subs {
        if sub.op == op {
            re.sub = re.sub.extend(sub.sub)
            p.reuse(sub)
        } else {
            re.sub = re.sub.appending(sub)
        }
    }
    if op == OP_ALTERNATE {
        re.sub = p.factor(re.sub)
        if re.sub.length() == 1 {
            let old = re
            re = re.sub[0]
            p.reuse(old)
        }
    }
    return re
}

// Parser.factor factors common prefixes from the alternation list sub.
// It returns a replacement list that reuses the same storage and
// frees (passes to p.reuse) any removed *Regexps.
// For example,
// ABC|ABD|AEF|BCX|BCY
// simplifies by literal prefix extraction to
// A(B(C|D)|EF)|BC(X|Y)
// which simplifies by character class introduction to
// A(B[CD]|EF)|BC[XY]
function (mutable p: &Parser).factor(mutable sub: [&Regexp]) -> [&Regexp] {
    if sub.length() < 2 {
        return sub
    }
    let mutable str: [character] = nil
    let mutable strflags: Flags = 0
    let mutable start = 0
    let mutable out = sub[..<0]
    {
        let mutable i = 0
        while i <= sub.length() {
            let mutable istr: [character] = nil
            let mutable iflags: Flags = 0
            if i < sub.length() {
                (istr, iflags) = p.leading_string(sub[i])
                if iflags == strflags {
                    let mutable same = 0
                    while same < str.length() and same < istr.length() and str[same] == istr[same] {
                        same += 1
                    }
                    if same > 0 {
                        str = str[..<same]
                        i += 1
                        continue
                    }
                }
            }
            if i == start {
            } else if i == start + 1 {
                out = out.appending(sub[start])
            } else {
                let mutable prefix = p.new_regexp(OP_LITERAL)
                prefix.flags = strflags
                prefix.rune = prefix.rune[..<0].extend(str)
                {
                    let mutable j = start
                    while j < i {
                        sub[j] = p.remove_leading_string(sub[j], str.length())
                        p.check_limits(sub[j])
                        j += 1
                    }
                }
                let suffix = p.collapse(sub[start..<i], OP_ALTERNATE)
                let mutable re = p.new_regexp(OP_CONCAT)
                re.sub = re.sub[..<0].appending_all([prefix, suffix])
                out = out.appending(re)
            }
            start = i
            str = istr
            strflags = iflags
            i += 1
        }
    }
    sub = out
    start = 0
    out = sub[..<0]
    let mutable first: &Regexp = nil
    {
        let mutable i = 0
        while i <= sub.length() {
            let mutable ifirst: &Regexp = nil
            if i < sub.length() {
                ifirst = p.leading_regexp(sub[i])
                if first != nil and first.equal(ifirst) and (is_char_class(first) or (first.op == OP_REPEAT and first.min == first.max and is_char_class(first.sub[0]))) {
                    i += 1
                    continue
                }
            }
            if i == start {
            } else if i == start + 1 {
                out = out.appending(sub[start])
            } else {
                let prefix = first
                {
                    let mutable j = start
                    while j < i {
                        let reuse = j != start
                        sub[j] = p.remove_leading_regexp(sub[j], reuse)
                        p.check_limits(sub[j])
                        j += 1
                    }
                }
                let suffix = p.collapse(sub[start..<i], OP_ALTERNATE)
                let mutable re = p.new_regexp(OP_CONCAT)
                re.sub = re.sub[..<0].appending_all([prefix, suffix])
                out = out.appending(re)
            }
            start = i
            first = ifirst
            i += 1
        }
    }
    sub = out
    start = 0
    out = sub[..<0]
    {
        let mutable i = 0
        while i <= sub.length() {
            if i < sub.length() and is_char_class(sub[i]) {
                i += 1
                continue
            }
            if i == start {
            } else if i == start + 1 {
                out = out.appending(sub[start])
            } else {
                let mutable max = start
                {
                    let mutable j = start + 1
                    while j < i {
                        if sub[max].op < sub[j].op or (sub[max].op == sub[j].op and sub[max].rune.length() < sub[j].rune.length()) {
                            max = j
                        }
                        j += 1
                    }
                }
                (sub[start], sub[max]) = (sub[max], sub[start])
                {
                    let mutable j = start + 1
                    while j < i {
                        merge_char_class(sub[start], sub[j])
                        p.reuse(sub[j])
                        j += 1
                    }
                }
                clean_alt(sub[start])
                out = out.appending(sub[start])
            }
            if i < sub.length() {
                out = out.appending(sub[i])
            }
            start = i + 1
            i += 1
        }
    }
    sub = out
    start = 0
    out = sub[..<0]
    for i in 0..<sub.length() {
        if i + 1 < sub.length() and sub[i].op == OP_EMPTY_MATCH and sub[i + 1].op == OP_EMPTY_MATCH {
            continue
        }
        out = out.appending(sub[i])
    }
    sub = out
    return sub
}

// Parser.leading_string returns the leading literal string that re begins with.
// The string refers to storage in re or its children.
function (p: &Parser).leading_string(mutable re: &Regexp) -> ([character], Flags) {
    if re.op == OP_CONCAT and re.sub.length() > 0 {
        re = re.sub[0]
    }
    if re.op != OP_LITERAL {
        return (nil, 0)
    }
    return (re.rune, re.flags & FOLD_CASE)
}

// Parser.remove_leading_string removes the first n leading characters
// from the beginning of re. It returns the replacement for re.
function (mutable p: &Parser).remove_leading_string(mutable re: &Regexp, n: integer) -> &Regexp {
    if re.op == OP_CONCAT and re.sub.length() > 0 {
        let mutable sub = re.sub[0]
        sub = p.remove_leading_string(sub, n)
        re.sub[0] = sub
        if sub.op == OP_EMPTY_MATCH {
            p.reuse(sub)
            when re.sub.length() is {
                0 | 1 => {
                    re.op = OP_EMPTY_MATCH
                    re.sub = nil
                }
                2 => {
                    let old = re
                    re = re.sub[1]
                    p.reuse(old)
                }
                _ => {
                    re.sub.copy_from(re.sub[1..])
                    re.sub = re.sub[..<re.sub.length() - 1]
                }
            }
        }
        return re
    }
    if re.op == OP_LITERAL {
        re.rune = re.rune[..<re.rune.copy_from(re.rune[n..])]
        if re.rune.length() == 0 {
            re.op = OP_EMPTY_MATCH
        }
    }
    return re
}

// Parser.leading_regexp returns the leading regexp that re begins with.
// The regexp refers to storage in re or its children.
function (p: &Parser).leading_regexp(re: &Regexp) -> &Regexp {
    if re.op == OP_EMPTY_MATCH {
        return nil
    }
    if re.op == OP_CONCAT and re.sub.length() > 0 {
        let sub = re.sub[0]
        if sub.op == OP_EMPTY_MATCH {
            return nil
        }
        return sub
    }
    return re
}

// Parser.remove_leading_regexp removes the leading regexp in re.
// It returns the replacement for re.
// If reuse is true, it passes the removed regexp (if no longer needed) to p.reuse.
function (mutable p: &Parser).remove_leading_regexp(mutable re: &Regexp, reuse: boolean) -> &Regexp {
    if re.op == OP_CONCAT and re.sub.length() > 0 {
        if reuse {
            p.reuse(re.sub[0])
        }
        re.sub = re.sub[..<re.sub.copy_from(re.sub[1..])]
        when re.sub.length() is {
            0 => {
                re.op = OP_EMPTY_MATCH
                re.sub = nil
            }
            1 => {
                let old = re
                re = re.sub[0]
                p.reuse(old)
            }
        }
        return re
    }
    if reuse {
        p.reuse(re)
    }
    return p.new_regexp(OP_EMPTY_MATCH)
}

function literal_regexp(s: string, flags: Flags) -> &Regexp {
    let mutable re = &Regexp { op: OP_LITERAL }
    re.flags = flags
    re.rune = re.rune0[..<0]
    for c in s {
        if re.rune.length() >= re.rune.capacity() {
            re.rune = s as [character]
            break
        }
        re.rune = re.rune.appending(c)
    }
    return re
}

// parse parses a regular expression string s, controlled by the specified
// Flags, and returns a regular expression parse tree. The syntax is
// described in the top-level comment.
export function parse(s: string, flags: Flags) -> (&Regexp, Error) {
    return parse_inner(s, flags)
}

function parse_inner(s: string, flags: Flags) -> (_: &Regexp, mutable err: Error) {
    defer function() {
        {
            let r = recover()
            when r is {
                nil => {
                }
                ERR_LARGE => {
                    err = &ErrorValue { code: ERR_LARGE, expr: s }
                }
                ERR_NESTING_DEPTH => {
                    err = &ErrorValue { code: ERR_NESTING_DEPTH, expr: s }
                }
                _ => {
                    panic(r)
                }
            }
        }
    }()
    if flags & LITERAL != 0 {
        {
            let err = check_utf8(s)
            if err != nil {
                return (nil, err)
            }
        }
        return (literal_regexp(s, flags), nil)
    }
    let mutable p = Parser {}
    let mutable c: character = '\0'
    let mutable op: Op = 0
    let mutable last_repeat: string = ""
    p.flags = flags
    p.whole_regexp = s
    let mutable t = s
    while t != "" {
        let mutable repeat = ""
        label 'big_switch:
        when t[0] is {
            '(' => {
                if p.flags & PERL_X != 0 and t.length() >= 2 and t[1] == '?' {
                    {
                        (t, err) = p.parse_perl_flags(t)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    break
                }
                p.num_cap += 1
                p.op_inner(OP_LEFT_PAREN).cap = p.num_cap
                t = t[1..]
            }
            '|' => {
                p.parse_vertical_bar()
                t = t[1..]
            }
            ')' => {
                {
                    err = p.parse_right_paren()
                    if err != nil {
                        return (nil, err)
                    }
                }
                t = t[1..]
            }
            '^' => {
                if p.flags & ONE_LINE != 0 {
                    p.op_inner(OP_BEGIN_TEXT)
                } else {
                    p.op_inner(OP_BEGIN_LINE)
                }
                t = t[1..]
            }
            '$' => {
                if p.flags & ONE_LINE != 0 {
                    p.op_inner(OP_END_TEXT).flags |= WAS_DOLLAR
                } else {
                    p.op_inner(OP_END_LINE)
                }
                t = t[1..]
            }
            '.' => {
                if p.flags & DOT_NL != 0 {
                    p.op_inner(OP_ANY_CHAR)
                } else {
                    p.op_inner(OP_ANY_CHAR_NOT_NL)
                }
                t = t[1..]
            }
            '[' => {
                {
                    (t, err) = p.parse_class(t)
                    if err != nil {
                        return (nil, err)
                    }
                }
            }
            '*' | '+' | '?' => {
                let before = t
                when t[0] is {
                    '*' => {
                        op = OP_STAR
                    }
                    '+' => {
                        op = OP_PLUS
                    }
                    '?' => {
                        op = OP_QUEST
                    }
                }
                let mutable after = t[1..]
                {
                    (after, err) = p.repeat(op, 0, 0, before, after, last_repeat)
                    if err != nil {
                        return (nil, err)
                    }
                }
                repeat = before
                t = after
            }
            '{' => {
                op = OP_REPEAT
                let before = t
                let (min, max, mutable after, ok) = p.parse_repeat(t)
                if not ok {
                    p.literal('{')
                    t = t[1..]
                    break
                }
                if min < 0 or min > 1000 or max > 1000 or (max >= 0 and min > max) {
                    return (nil, &ErrorValue { code: ERR_INVALID_REPEAT_SIZE, expr: before[..<before.length() - after.length()] })
                }
                {
                    (after, err) = p.repeat(op, min, max, before, after, last_repeat)
                    if err != nil {
                        return (nil, err)
                    }
                }
                repeat = before
                t = after
            }
            '\\' => {
                if p.flags & PERL_X != 0 and t.length() >= 2 {
                    when t[1] is {
                        'A' => {
                            p.op_inner(OP_BEGIN_TEXT)
                            t = t[2..]
                            break 'big_switch
                        }
                        'b' => {
                            p.op_inner(OP_WORD_BOUNDARY)
                            t = t[2..]
                            break 'big_switch
                        }
                        'B' => {
                            p.op_inner(OP_NO_WORD_BOUNDARY)
                            t = t[2..]
                            break 'big_switch
                        }
                        'C' => {
                            return (nil, &ErrorValue { code: ERR_INVALID_ESCAPE, expr: t[..<2] })
                        }
                        'Q' => {
                            let mutable lit: string = ""
                            (lit, t, _) = strings::cut(t[2..], "\\E")
                            while lit != "" {
                                let (c, rest, err) = next_rune(lit)
                                if err != nil {
                                    return (nil, err)
                                }
                                p.literal(c)
                                lit = rest
                            }
                            break 'big_switch
                        }
                        'z' => {
                            p.op_inner(OP_END_TEXT)
                            t = t[2..]
                            break 'big_switch
                        }
                    }
                }
                let mutable re = p.new_regexp(OP_CHAR_CLASS)
                re.flags = p.flags
                if t.length() >= 2 and (t[1] == 'p' or t[1] == 'P') {
                    let (r, rest, err) = p.parse_unicode_class(t, re.rune0[..<0])
                    if err != nil {
                        return (nil, err)
                    }
                    if r != nil {
                        re.rune = r
                        t = rest
                        p.push(re)
                        break 'big_switch
                    }
                }
                {
                    let (r, rest) = p.parse_perl_class_escape(t, re.rune0[..<0])
                    if r != nil {
                        re.rune = r
                        t = rest
                        p.push(re)
                        break 'big_switch
                    }
                }
                p.reuse(re)
                {
                    (c, t, err) = p.parse_escape(t)
                    if err != nil {
                        return (nil, err)
                    }
                }
                p.literal(c)
            }
            _ => {
                {
                    (c, t, err) = next_rune(t)
                    if err != nil {
                        return (nil, err)
                    }
                }
                p.literal(c)
            }
        }
        last_repeat = repeat
    }
    p.concat()
    if p.swap_vertical_bar() {
        p.stack = p.stack[..<p.stack.length() - 1]
    }
    p.alternate()
    let n = p.stack.length()
    if n != 1 {
        return (nil, &ErrorValue { code: ERR_MISSING_PAREN, expr: s })
    }
    return (p.stack[0], nil)
}

// Parser.parse_repeat parses {min} (max=min) or {min,} (max=-1) or {min,max}.
// If s is not of that form, it returns ok == false.
// If s has the right form but the values are too big, it returns min == -1, ok == true.
function (mutable p: &Parser).parse_repeat(mutable s: string) -> (integer, integer, string, boolean) {
    let mutable min: integer = 0
    let mutable max: integer = 0
    let mutable rest: string = ""
    let mutable ok: boolean = false
    if s == "" or s[0] != '{' {
        return (min, max, rest, ok)
    }
    s = s[1..]
    let mutable ok1: boolean = false
    {
        (min, s, ok1) = p.parse_int(s)
        if not ok1 {
            return (min, max, rest, ok)
        }
    }
    if s == "" {
        return (min, max, rest, ok)
    }
    if s[0] != ',' {
        max = min
    } else {
        s = s[1..]
        if s == "" {
            return (min, max, rest, ok)
        }
        if s[0] == '}' {
            max = -1
        } else {
            {
                (max, s, ok1) = p.parse_int(s)
                if not ok1 {
                    return (min, max, rest, ok)
                } else if max < 0 {
                    min = -1
                }
            }
        }
    }
    if s == "" or s[0] != '}' {
        return (min, max, rest, ok)
    }
    rest = s[1..]
    ok = true
    return (min, max, rest, ok)
}

// Parser.parse_perl_flags parses a Perl flag setting or non-capturing group or both,
// like (?i) or (?: or (?i:.  It removes the prefix from s and updates the parse state.
// The caller must have ensured that s begins with "(?".
function (mutable p: &Parser).parse_perl_flags(s: string) -> (string, Error) {
    let mutable err: Error = nil
    let mutable t = s
    let starts_with_p = t.length() > 4 and t[2] == 'P' and t[3] == '<'
    let starts_with_name = t.length() > 3 and t[2] == '<'
    if starts_with_p or starts_with_name {
        let mutable expr_start_pos = 4
        if starts_with_name {
            expr_start_pos = 3
        }
        let end = strings::index_rune(t, '>')
        if end < 0 {
            {
                err = check_utf8(t)
                if err != nil {
                    return ("", err)
                }
            }
            return ("", &ErrorValue { code: ERR_INVALID_NAMED_CAPTURE, expr: s })
        }
        let capture = t[..<end + 1]
        let name = t[expr_start_pos..<end]
        {
            err = check_utf8(name)
            if err != nil {
                return ("", err)
            }
        }
        if not is_valid_capture_name(name) {
            return ("", &ErrorValue { code: ERR_INVALID_NAMED_CAPTURE, expr: capture })
        }
        p.num_cap += 1
        let mutable re = p.op_inner(OP_LEFT_PAREN)
        re.cap = p.num_cap
        re.name = name
        return (t[end + 1..], nil)
    }
    let mutable c: character = '\0'
    t = t[2..]
    let mutable flags = p.flags
    let mutable sign = +1
    let mutable saw_flag = false
    label 'loop:
    while t != "" {
        {
            (c, t, err) = next_rune(t)
            if err != nil {
                return ("", err)
            }
        }
        when c is {
            'i' => {
                flags |= FOLD_CASE
                saw_flag = true
            }
            'm' => {
                flags &= ~(ONE_LINE as Flags)
                saw_flag = true
            }
            's' => {
                flags |= DOT_NL
                saw_flag = true
            }
            'U' => {
                flags |= NON_GREEDY
                saw_flag = true
            }
            '-' => {
                if sign < 0 {
                    break 'loop
                }
                sign = -1
                flags = ~flags
                saw_flag = false
            }
            ':' | ')' => {
                if sign < 0 {
                    if not saw_flag {
                        break 'loop
                    }
                    flags = ~flags
                }
                if c == ':' {
                    p.op_inner(OP_LEFT_PAREN)
                }
                p.flags = flags
                return (t, nil)
            }
            _ => {
                break 'loop
            }
        }
    }
    return ("", &ErrorValue { code: ERR_INVALID_PERL_OP, expr: s[..<s.length() - t.length()] })
}

// is_valid_capture_name reports whether name
// is a valid capture name: [A-Za-z0-9_]+.
// PCRE limits names to 32 bytes.
// Python rejects names starting with digits.
// We don't enforce either of those.
function is_valid_capture_name(name: string) -> boolean {
    if name == "" {
        return false
    }
    for c in name {
        if c != '_' and not isalnum(c) {
            return false
        }
    }
    return true
}

// Parser.parse_int parses a decimal integer.
function (p: &Parser).parse_int(mutable s: string) -> (integer, string, boolean) {
    let mutable n: integer = 0
    let mutable rest: string = ""
    let mutable ok: boolean = false
    if s == "" or s[0] < '0' or '9' < s[0] {
        return (n, rest, ok)
    }
    if s.length() >= 2 and s[0] == '0' and '0' <= s[1] and s[1] <= '9' {
        return (n, rest, ok)
    }
    let mutable t = s
    while s != "" and '0' <= s[0] and s[0] <= '9' {
        s = s[1..]
    }
    rest = s
    ok = true
    t = t[..<t.length() - s.length()]
    {
        let mutable i = 0
        while i < t.length() {
            if n >= 1e8 {
                n = -1
                break
            }
            n = n * 10 + (t[i] as integer) - '0'
            i += 1
        }
    }
    return (n, rest, ok)
}

// can this be represented as a character class?
// single-character literal string, char class, ., and .|\n.
function is_char_class(re: &Regexp) -> boolean {
    return (re.op == OP_LITERAL and re.rune.length() == 1) or re.op == OP_CHAR_CLASS or re.op == OP_ANY_CHAR_NOT_NL or re.op == OP_ANY_CHAR
}

// does re match r?
function match_rune(re: &Regexp, r: character) -> boolean {
    when re.op is {
        OP_LITERAL => {
            return re.rune.length() == 1 and re.rune[0] == r
        }
        OP_CHAR_CLASS => {
            {
                let mutable i = 0
                while i < re.rune.length() {
                    if re.rune[i] <= r and r <= re.rune[i + 1] {
                        return true
                    }
                    i += 2
                }
            }
            return false
        }
        OP_ANY_CHAR_NOT_NL => {
            return r != '\n'
        }
        OP_ANY_CHAR => {
            return true
        }
    }
    return false
}

// Parser.parse_vertical_bar handles a | in the input.
function (mutable p: &Parser).parse_vertical_bar() {
    p.concat()
    if not p.swap_vertical_bar() {
        p.op_inner(OP_VERTICAL_BAR)
    }
}

// merge_char_class makes dst = dst|src.
// The caller must ensure that dst.Op >= src.Op,
// to reduce the amount of copying.
function merge_char_class(mutable dst: &Regexp, src: &Regexp) {
    when dst.op is {
        OP_ANY_CHAR => {
        }
        OP_ANY_CHAR_NOT_NL => {
            if match_rune(src, '\n') {
                dst.op = OP_ANY_CHAR
            }
        }
        OP_CHAR_CLASS => {
            if src.op == OP_LITERAL {
                dst.rune = append_literal(dst.rune, src.rune[0], src.flags)
            } else {
                dst.rune = append_class(dst.rune, src.rune)
            }
        }
        OP_LITERAL => {
            if src.rune[0] == dst.rune[0] and src.flags == dst.flags {
                break
            }
            dst.op = OP_CHAR_CLASS
            dst.rune = append_literal(dst.rune[..<0], dst.rune[0], dst.flags)
            dst.rune = append_literal(dst.rune, src.rune[0], src.flags)
        }
    }
}

// If the top of the stack is an element followed by an opVerticalBar
// swapVerticalBar swaps the two and returns true.
// Otherwise it returns false.
function (mutable p: &Parser).swap_vertical_bar() -> boolean {
    let n = p.stack.length()
    if n >= 3 and p.stack[n - 2].op == OP_VERTICAL_BAR and is_char_class(p.stack[n - 1]) and is_char_class(p.stack[n - 3]) {
        let mutable re1 = p.stack[n - 1]
        let mutable re3 = p.stack[n - 3]
        if re1.op > re3.op {
            (re1, re3) = (re3, re1)
            p.stack[n - 3] = re3
        }
        merge_char_class(re3, re1)
        p.reuse(re1)
        p.stack = p.stack[..<n - 1]
        return true
    }
    if n >= 2 {
        let re1 = p.stack[n - 1]
        let re2 = p.stack[n - 2]
        if re2.op == OP_VERTICAL_BAR {
            if n >= 3 {
                clean_alt(p.stack[n - 3])
            }
            p.stack[n - 2] = re1
            p.stack[n - 1] = re2
            return true
        }
    }
    return false
}

// Parser.parse_right_paren handles a ) in the input.
function (mutable p: &Parser).parse_right_paren() -> Error {
    p.concat()
    if p.swap_vertical_bar() {
        p.stack = p.stack[..<p.stack.length() - 1]
    }
    p.alternate()
    let n = p.stack.length()
    if n < 2 {
        return &ErrorValue { code: ERR_UNEXPECTED_PAREN, expr: p.whole_regexp }
    }
    let re1 = p.stack[n - 1]
    let mutable re2 = p.stack[n - 2]
    p.stack = p.stack[..<n - 2]
    if re2.op != OP_LEFT_PAREN {
        return &ErrorValue { code: ERR_UNEXPECTED_PAREN, expr: p.whole_regexp }
    }
    p.flags = re2.flags
    if re2.cap == 0 {
        p.push(re1)
    } else {
        re2.op = OP_CAPTURE
        re2.sub = re2.sub0[..<1]
        re2.sub[0] = re1
        p.push(re2)
    }
    return nil
}

// Parser.parse_escape parses an escape sequence at the beginning of s
// and returns the character.
function (p: &Parser).parse_escape(s: string) -> (character, string, Error) {
    let mutable r: character = '\0'
    let mutable err: Error = nil
    let mutable t = s[1..]
    if t == "" {
        return (0, "", &ErrorValue { code: ERR_TRAILING_BACKSLASH, expr: "" })
    }
    let (mutable c, _re_0_1, _re_1_2) = next_rune(t)
    t = _re_0_1
    err = _re_1_2
    if err != nil {
        return (0, "", err)
    }
    label 'switch:
    when c is {
        '1' | '2' | '3' | '4' | '5' | '6' | '7' => {
            if t == "" or t[0] < '0' or t[0] > '7' {
                break
            }
            {
                r = c - '0'
                {
                    let mutable i = 1
                    while i < 3 {
                        if t == "" or t[0] < '0' or t[0] > '7' {
                            break
                        }
                        r = r * 8 + (t[0] as character) - '0'
                        t = t[1..]
                        i += 1
                    }
                }
                return (r, t, nil)
            }
        }
        '0' => {
            r = c - '0'
            {
                let mutable i = 1
                while i < 3 {
                    if t == "" or t[0] < '0' or t[0] > '7' {
                        break
                    }
                    r = r * 8 + (t[0] as character) - '0'
                    t = t[1..]
                    i += 1
                }
            }
            return (r, t, nil)
        }
        'x' => {
            if t == "" {
                break
            }
            {
                (c, t, err) = next_rune(t)
                if err != nil {
                    return (0, "", err)
                }
            }
            if c == '{' {
                let mutable nhex = 0
                r = 0
                loop {
                    if t == "" {
                        break 'switch
                    }
                    {
                        (c, t, err) = next_rune(t)
                        if err != nil {
                            return (0, "", err)
                        }
                    }
                    if c == '}' {
                        break
                    }
                    let v = unhex(c)
                    if v < 0 {
                        break 'switch
                    }
                    r = r * 16 + v
                    if r > unicode::MAX_RUNE {
                        break 'switch
                    }
                    nhex += 1
                }
                if nhex == 0 {
                    break 'switch
                }
                return (r, t, nil)
            }
            let x = unhex(c)
            {
                (c, t, err) = next_rune(t)
                if err != nil {
                    return (0, "", err)
                }
            }
            let y = unhex(c)
            if x < 0 or y < 0 {
                break
            }
            return (x * 16 + y, t, nil)
        }
        'a' => {
            return ('\a', t, err)
        }
        'f' => {
            return ('\f', t, err)
        }
        'n' => {
            return ('\n', t, err)
        }
        'r' => {
            return ('\r', t, err)
        }
        't' => {
            return ('\t', t, err)
        }
        'v' => {
            return ('\v', t, err)
        }
        _ => {
            if c < utf8::RUNE_SELF and not isalnum(c) {
                return (c, t, nil)
            }
        }
    }
    return (0, "", &ErrorValue { code: ERR_INVALID_ESCAPE, expr: s[..<s.length() - t.length()] })
}

// Parser.parse_class_char parses a character class character at the beginning of s
// and returns it.
function (mutable p: &Parser).parse_class_char(s: string, whole_class: string) -> (character, string, Error) {
    if s == "" {
        return (0, "", &ErrorValue { code: ERR_MISSING_BRACKET, expr: whole_class })
    }
    if s[0] == '\\' {
        return p.parse_escape(s)
    }
    return next_rune(s)
}

struct CharGroup {
    sign: integer,
    class: [character],
}

// Parser.parse_perl_class_escape parses a leading Perl character class escape like \d
// from the beginning of s. If one is present, it appends the characters to r
// and returns the new slice r and the remainder of the string.
function (mutable p: &Parser).parse_perl_class_escape(s: string, r: [character]) -> ([character], string) {
    let out: [character] = nil
    let rest: string = ""
    if p.flags & PERL_X == 0 or s.length() < 2 or s[0] != '\\' {
        return (out, rest)
    }
    let g = perl_group[s[0..<2]]
    if g.sign == 0 {
        return (out, rest)
    }
    return (p.append_group(r, g), s[2..])
}

// Parser.parse_named_class parses a leading POSIX named character class like [:alnum:]
// from the beginning of s. If one is present, it appends the characters to r
// and returns the new slice r and the remainder of the string.
function (mutable p: &Parser).parse_named_class(mutable s: string, r: [character]) -> ([character], string, Error) {
    let out: [character] = nil
    let rest: string = ""
    let err: Error = nil
    if s.length() < 2 or s[0] != '[' or s[1] != ':' {
        return (out, rest, err)
    }
    let mutable i = strings::index(s[2..], ":]")
    if i < 0 {
        return (out, rest, err)
    }
    i += 2
    let mutable name: string = ""
    (name, s) = (s[0..<i + 2], s[i + 2..])
    let g = posix_group[name]
    if g.sign == 0 {
        return (nil, "", &ErrorValue { code: ERR_INVALID_CHAR_RANGE, expr: name })
    }
    return (p.append_group(r, g), s, nil)
}

function (mutable p: &Parser).append_group(mutable r: [character], g: CharGroup) -> [character] {
    if p.flags & FOLD_CASE == 0 {
        if g.sign < 0 {
            r = append_negated_class(r, g.class)
        } else {
            r = append_class(r, g.class)
        }
    } else {
        let mutable tmp = p.tmp_class[..<0]
        tmp = append_folded_class(tmp, g.class)
        p.tmp_class = tmp
        tmp = clean_class(&p.tmp_class)
        if g.sign < 0 {
            r = append_negated_class(r, tmp)
        } else {
            r = append_class(r, tmp)
        }
    }
    return r
}

let any_table = &unicode::RangeTable { r16: [unicode::Range16 { lo: 0, hi: (1 << 16) - 1, stride: 1 }], r32: [unicode::Range32 { lo: 1 << 16, hi: unicode::MAX_RUNE, stride: 1 }] }

let ascii_table = &unicode::RangeTable { r16: [unicode::Range16 { lo: 0, hi: 0x7F, stride: 1 }] }

let ascii_fold_table = &unicode::RangeTable { r16: [unicode::Range16 { lo: 0, hi: 0x7F, stride: 1 }, unicode::Range16 { lo: 0x017F, hi: 0x017F, stride: 1 }, unicode::Range16 { lo: 0x212A, hi: 0x212A, stride: 1 }] }

// aliases is a lazily constructed copy of unicode.CategoryAliases and unicode.Scripts
// but with the keys passed through canonicalName, to support inexact matches.
let mutable aliases: struct { once: sync::Once, categories: {string: string}, scripts: {string: string} }

// init_aliases initializes categoryAliases by canonicalizing unicode.CategoryAliases.
function init_aliases() {
    aliases.categories = ({string: string})::new()
    aliases.scripts = ({string: string})::new()
    for (name, actual) in unicode::category_aliases {
        aliases.categories[canonical_name(name)] = actual
    }
    for name in unicode::scripts.keys() {
        aliases.scripts[canonical_name(name)] = name
    }
}

// canonical_name returns the canonical lookup string for name.
// The canonical name has a leading uppercase letter and then lowercase letters,
// and it omits all underscores, spaces, and hyphens.
// (We could have used all lowercase, but this way most package unicode
// map keys are already canonical.)
function canonical_name(name: string) -> string {
    let mutable b: [byte] = nil
    let mutable first = true
    for i in 0..<name.length() {
        let mutable c = name[i]
        when {
            c == '_' or c == '-' or c == ' ' => {
                c = ' '
            }
            first => {
                if 'a' <= c and c <= 'z' {
                    c -= 'a' - 'A'
                }
                first = false
            }
            _ => {
                if 'A' <= c and c <= 'Z' {
                    c += 'a' - 'A'
                }
            }
        }
        if b == nil {
            if c == name[i] and c != ' ' {
                continue
            }
            b = ([byte])::with_length_and_capacity(i, name.length())
            b.copy_from(name[..<i])
        }
        if c == ' ' {
            continue
        }
        b = b.appending(c)
    }
    if b == nil {
        return name
    }
    return b as string
}

// unicode_table returns the unicode.RangeTable identified by name
// and the table of additional fold-equivalent code points.
// If sign < 0, the result should be inverted.
function unicode_table(mutable name: string) -> (&unicode::RangeTable, &unicode::RangeTable, integer) {
    name = canonical_name(name)
    when name is {
        "Any" => {
            return (any_table, any_table, +1)
        }
        "Assigned" => {
            return (unicode::cn, unicode::cn, -1)
        }
        "Ascii" => {
            return (ascii_table, ascii_fold_table, +1)
        }
        "Lc" => {
            return (unicode::categories["LC"], unicode::fold_category["LC"], +1)
        }
    }
    {
        let t = unicode::categories[name]
        if t != nil {
            return (t, unicode::fold_category[name], +1)
        }
    }
    {
        let t = unicode::scripts[name]
        if t != nil {
            return (t, unicode::fold_script[name], +1)
        }
    }
    aliases.once.do(init_aliases)
    {
        let actual = aliases.categories[name]
        if actual != "" {
            let t = unicode::categories[actual]
            return (t, unicode::fold_category[actual], +1)
        }
    }
    {
        let actual = aliases.scripts[name]
        if actual != "" {
            let t = unicode::scripts[actual]
            return (t, unicode::fold_script[actual], +1)
        }
    }
    return (nil, nil, 0)
}

// Parser.parse_unicode_class parses a leading Unicode character class like \p{Han}
// from the beginning of s. If one is present, it appends the characters to r
// and returns the new slice r and the remainder of the string.
function (mutable p: &Parser).parse_unicode_class(s: string, mutable r: [character]) -> ([character], string, Error) {
    let out: [character] = nil
    let rest: string = ""
    let mutable err: Error = nil
    if p.flags & UNICODE_GROUPS == 0 or s.length() < 2 or s[0] != '\\' or (s[1] != 'p' and s[1] != 'P') {
        return (out, rest, err)
    }
    let mutable sign = +1
    if s[1] == 'P' {
        sign = -1
    }
    let mutable t = s[2..]
    let (c, _re_2_1, _re_3_2) = next_rune(t)
    t = _re_2_1
    err = _re_3_2
    if err != nil {
        return (out, rest, err)
    }
    let mutable seq: string = ""
    let mutable name: string = ""
    if c != '{' {
        seq = s[..<s.length() - t.length()]
        name = seq[2..]
    } else {
        let end = strings::index_rune(s, '}')
        if end < 0 {
            {
                err = check_utf8(s)
                if err != nil {
                    return (out, rest, err)
                }
            }
            return (nil, "", &ErrorValue { code: ERR_INVALID_CHAR_RANGE, expr: s })
        }
        (seq, t) = (s[..<end + 1], s[end + 1..])
        name = s[3..<end]
        {
            err = check_utf8(name)
            if err != nil {
                return (out, rest, err)
            }
        }
    }
    if name != "" and name[0] == '^' {
        sign = -sign
        name = name[1..]
    }
    let (tab, fold, tsign) = unicode_table(name)
    if tab == nil {
        return (nil, "", &ErrorValue { code: ERR_INVALID_CHAR_RANGE, expr: seq })
    }
    if tsign < 0 {
        sign = -sign
    }
    if p.flags & FOLD_CASE == 0 or fold == nil {
        if sign > 0 {
            r = append_table(r, tab)
        } else {
            r = append_negated_table(r, tab)
        }
    } else {
        let mutable tmp = p.tmp_class[..<0]
        tmp = append_table(tmp, tab)
        tmp = append_table(tmp, fold)
        p.tmp_class = tmp
        tmp = clean_class(&p.tmp_class)
        if sign > 0 {
            r = append_class(r, tmp)
        } else {
            r = append_negated_class(r, tmp)
        }
    }
    return (r, t, nil)
}

// Parser.parse_class parses a character class at the beginning of s
// and pushes it onto the parse stack.
function (mutable p: &Parser).parse_class(s: string) -> (string, Error) {
    let mutable t = s[1..]
    let mutable re = p.new_regexp(OP_CHAR_CLASS)
    re.flags = p.flags
    re.rune = re.rune0[..<0]
    let mutable sign = +1
    if t != "" and t[0] == '^' {
        sign = -1
        t = t[1..]
        if p.flags & CLASS_NL == 0 {
            re.rune = re.rune.appending_all(['\n', '\n'])
        }
    }
    let mutable class_val = re.rune
    let mutable first = true
    while t == "" or t[0] != ']' or first {
        if t != "" and t[0] == '-' and p.flags & PERL_X == 0 and not first and (t.length() == 1 or t[1] != ']') {
            let (_, size) = utf8::decode_rune_in_string(t[1..])
            return ("", &ErrorValue { code: ERR_INVALID_CHAR_RANGE, expr: t[..<1 + size] })
        }
        first = false
        if t.length() > 2 and t[0] == '[' and t[1] == ':' {
            let (nclass, nt, err) = p.parse_named_class(t, class_val)
            if err != nil {
                return ("", err)
            }
            if nclass != nil {
                (class_val, t) = (nclass, nt)
                continue
            }
        }
        let (nclass, nt, mutable err) = p.parse_unicode_class(t, class_val)
        if err != nil {
            return ("", err)
        }
        if nclass != nil {
            (class_val, t) = (nclass, nt)
            continue
        }
        {
            let (nclass, nt) = p.parse_perl_class_escape(t, class_val)
            if nclass != nil {
                (class_val, t) = (nclass, nt)
                continue
            }
        }
        let mutable rng = t
        let mutable lo: character = '\0'
        let mutable hi: character = '\0'
        {
            (lo, t, err) = p.parse_class_char(t, s)
            if err != nil {
                return ("", err)
            }
        }
        hi = lo
        if t.length() >= 2 and t[0] == '-' and t[1] != ']' {
            t = t[1..]
            {
                (hi, t, err) = p.parse_class_char(t, s)
                if err != nil {
                    return ("", err)
                }
            }
            if hi < lo {
                rng = rng[..<rng.length() - t.length()]
                return ("", &ErrorValue { code: ERR_INVALID_CHAR_RANGE, expr: rng })
            }
        }
        if p.flags & FOLD_CASE == 0 {
            class_val = append_range(class_val, lo, hi)
        } else {
            class_val = append_folded_range(class_val, lo, hi)
        }
    }
    t = t[1..]
    re.rune = class_val
    class_val = clean_class(&re.rune)
    if sign < 0 {
        class_val = negate_class(class_val)
    }
    re.rune = class_val
    p.push(re)
    return (t, nil)
}

// clean_class sorts the ranges (pairs of elements of r),
// merges them, and eliminates duplicates.
function clean_class(rp: &[character]) -> [character] {
    sort::sort(Ranges { p: rp })
    let mutable r = *rp
    if r.length() < 2 {
        return r
    }
    let mutable w = 2
    {
        let mutable i = 2
        while i < r.length() {
            let lo = r[i]
            let hi = r[i + 1]
            if lo <= r[w - 1] + 1 {
                if hi > r[w - 1] {
                    r[w - 1] = hi
                }
                i += 2
                continue
            }
            r[w] = lo
            r[w + 1] = hi
            w += 2
            i += 2
        }
    }
    return r[..<w]
}

// in_char_class reports whether r is in the class.
// It assumes the class has been cleaned by cleanClass.
function in_char_class(r: character, class_val: [character]) -> boolean {
    let (_, ok) = sort::find(class_val.length() / 2, function(i: integer) -> integer {
        let lo = class_val[2 * i]
        let hi = class_val[2 * i + 1]
        if r > hi {
            return +1
        }
        if r < lo {
            return -1
        }
        return 0
    })
    return ok
}

// append_literal returns the result of appending the literal x to the class r.
function append_literal(r: [character], x: character, flags: Flags) -> [character] {
    if flags & FOLD_CASE != 0 {
        return append_folded_range(r, x, x)
    }
    return append_range(r, x, x)
}

// append_range returns the result of appending the range lo-hi to the class r.
function append_range(mutable r: [character], lo: character, hi: character) -> [character] {
    let n = r.length()
    {
        let mutable i = 2
        while i <= 4 {
            if n >= i {
                let rlo = r[n - i]
                let rhi = r[n - i + 1]
                if lo <= rhi + 1 and rlo <= hi + 1 {
                    if lo < rlo {
                        r[n - i] = lo
                    }
                    if hi > rhi {
                        r[n - i + 1] = hi
                    }
                    return r
                }
            }
            i += 2
        }
    }
    return r.appending_all([lo, hi])
}

// minimum and maximum characters involved in folding.
// checked during test.
const MIN_FOLD = 0x0041

const MAX_FOLD = 0x1e943

// append_folded_range returns the result of appending the range lo-hi
// and its case folding-equivalent characters to the class r.
function append_folded_range(mutable r: [character], mutable lo: character, mutable hi: character) -> [character] {
    if lo <= MIN_FOLD and hi >= MAX_FOLD {
        return append_range(r, lo, hi)
    }
    if hi < MIN_FOLD or lo > MAX_FOLD {
        return append_range(r, lo, hi)
    }
    if lo < MIN_FOLD {
        r = append_range(r, lo, MIN_FOLD - 1)
        lo = MIN_FOLD
    }
    if hi > MAX_FOLD {
        r = append_range(r, MAX_FOLD + 1, hi)
        hi = MAX_FOLD
    }
    {
        let mutable c = lo
        while c <= hi {
            r = append_range(r, c, c)
            let mutable f = unicode::simple_fold(c)
            while f != c {
                r = append_range(r, f, f)
                f = unicode::simple_fold(f)
            }
            c += 1
        }
    }
    return r
}

// append_class returns the result of appending the class x to the class r.
// It assume x is clean.
function append_class(mutable r: [character], x: [character]) -> [character] {
    {
        let mutable i = 0
        while i < x.length() {
            r = append_range(r, x[i], x[i + 1])
            i += 2
        }
    }
    return r
}

// append_folded_class returns the result of appending the case folding of the class x to the class r.
function append_folded_class(mutable r: [character], x: [character]) -> [character] {
    {
        let mutable i = 0
        while i < x.length() {
            r = append_folded_range(r, x[i], x[i + 1])
            i += 2
        }
    }
    return r
}

// append_negated_class returns the result of appending the negation of the class x to the class r.
// It assumes x is clean.
function append_negated_class(mutable r: [character], x: [character]) -> [character] {
    let mutable next_lo = '\u0000'
    {
        let mutable i = 0
        while i < x.length() {
            let lo = x[i]
            let hi = x[i + 1]
            if next_lo <= lo - 1 {
                r = append_range(r, next_lo, lo - 1)
            }
            next_lo = hi + 1
            i += 2
        }
    }
    if next_lo <= unicode::MAX_RUNE {
        r = append_range(r, next_lo, unicode::MAX_RUNE)
    }
    return r
}

// append_table returns the result of appending x to the class r.
function append_table(mutable r: [character], x: &unicode::RangeTable) -> [character] {
    for xr in x.r16 {
        let lo = xr.lo as character
        let hi = xr.hi as character
        let stride = xr.stride as character
        if stride == 1 {
            r = append_range(r, lo, hi)
            continue
        }
        {
            let mutable c = lo
            while c <= hi {
                r = append_range(r, c, c)
                c += stride
            }
        }
    }
    for xr in x.r32 {
        let lo = xr.lo as character
        let hi = xr.hi as character
        let stride = xr.stride as character
        if stride == 1 {
            r = append_range(r, lo, hi)
            continue
        }
        {
            let mutable c = lo
            while c <= hi {
                r = append_range(r, c, c)
                c += stride
            }
        }
    }
    return r
}

// append_negated_table returns the result of appending the negation of x to the class r.
function append_negated_table(mutable r: [character], x: &unicode::RangeTable) -> [character] {
    let mutable next_lo = '\u0000'
    for xr in x.r16 {
        let lo = xr.lo as character
        let hi = xr.hi as character
        let stride = xr.stride as character
        if stride == 1 {
            if next_lo <= lo - 1 {
                r = append_range(r, next_lo, lo - 1)
            }
            next_lo = hi + 1
            continue
        }
        {
            let mutable c = lo
            while c <= hi {
                if next_lo <= c - 1 {
                    r = append_range(r, next_lo, c - 1)
                }
                next_lo = c + 1
                c += stride
            }
        }
    }
    for xr in x.r32 {
        let lo = xr.lo as character
        let hi = xr.hi as character
        let stride = xr.stride as character
        if stride == 1 {
            if next_lo <= lo - 1 {
                r = append_range(r, next_lo, lo - 1)
            }
            next_lo = hi + 1
            continue
        }
        {
            let mutable c = lo
            while c <= hi {
                if next_lo <= c - 1 {
                    r = append_range(r, next_lo, c - 1)
                }
                next_lo = c + 1
                c += stride
            }
        }
    }
    if next_lo <= unicode::MAX_RUNE {
        r = append_range(r, next_lo, unicode::MAX_RUNE)
    }
    return r
}

// negate_class overwrites r and returns r's negation.
// It assumes the class r is already clean.
function negate_class(mutable r: [character]) -> [character] {
    let mutable next_lo = '\u0000'
    let mutable w = 0
    {
        let mutable i = 0
        while i < r.length() {
            let lo = r[i]
            let hi = r[i + 1]
            if next_lo <= lo - 1 {
                r[w] = next_lo
                r[w + 1] = lo - 1
                w += 2
            }
            next_lo = hi + 1
            i += 2
        }
    }
    r = r[..<w]
    if next_lo <= unicode::MAX_RUNE {
        r = r.appending_all([next_lo, unicode::MAX_RUNE])
    }
    return r
}

// Ranges implements sort.Interface on a []character.
// The choice of receiver type definition is strange
// but avoids an allocation since we already have
// a *[]character.
struct Ranges {
    p: &[character],
}

export function (ra: Ranges).less(mutable i: integer, mutable j: integer) -> boolean {
    let p = *ra.p
    i *= 2
    j *= 2
    return p[i] < p[j] or (p[i] == p[j] and p[i + 1] > p[j + 1])
}

export function (ra: Ranges).len() -> integer {
    return (*ra.p).length() / 2
}

export function (ra: Ranges).swap(mutable i: integer, mutable j: integer) {
    let mutable p = *ra.p
    i *= 2
    j *= 2
    (p[i], p[i + 1], p[j], p[j + 1]) = (p[j], p[j + 1], p[i], p[i + 1])
}

function check_utf8(mutable s: string) -> Error {
    while s != "" {
        let (rune_val, size) = utf8::decode_rune_in_string(s)
        if rune_val == utf8::RUNE_ERROR and size == 1 {
            return &ErrorValue { code: ERR_INVALID_UTF8, expr: s }
        }
        s = s[size..]
    }
    return nil
}

function next_rune(s: string) -> (character, string, Error) {
    let mutable c: character = '\0'
    let (_re_4_0, size) = utf8::decode_rune_in_string(s)
    c = _re_4_0
    if c == utf8::RUNE_ERROR and size == 1 {
        return (0, "", &ErrorValue { code: ERR_INVALID_UTF8, expr: s })
    }
    return (c, s[size..], nil)
}

function isalnum(c: character) -> boolean {
    return ('0' <= c and c <= '9') or ('A' <= c and c <= 'Z') or ('a' <= c and c <= 'z')
}

function unhex(c: character) -> character {
    if '0' <= c and c <= '9' {
        return c - '0'
    }
    if 'a' <= c and c <= 'f' {
        return c - 'a' + 10
    }
    if 'A' <= c and c <= 'F' {
        return c - 'A' + 10
    }
    return -1
}
