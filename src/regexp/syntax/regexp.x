// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/regexp/syntax/regexp.go
module syntax

import slices
import strconv
import strings
import unicode

// A Regexp is a node in a regular expression syntax tree.
export struct Regexp {
    export op: Op,
    export flags: Flags,
    export sub: [&Regexp],
    export sub0: [&Regexp; 1],
    export rune: [character],
    export rune0: [character; 2],
    export min: integer,
    export max: integer,
    export cap: integer,
    export name: string,
}

// An Op is a single regular expression operator.
export type Op = uint8

export const OP_NO_MATCH: Op = 1

export const OP_EMPTY_MATCH: Op = 2

export const OP_LITERAL: Op = 3

export const OP_CHAR_CLASS: Op = 4

export const OP_ANY_CHAR_NOT_NL: Op = 5

export const OP_ANY_CHAR: Op = 6

export const OP_BEGIN_LINE: Op = 7

export const OP_END_LINE: Op = 8

export const OP_BEGIN_TEXT: Op = 9

export const OP_END_TEXT: Op = 10

export const OP_WORD_BOUNDARY: Op = 11

export const OP_NO_WORD_BOUNDARY: Op = 12

export const OP_CAPTURE: Op = 13

export const OP_STAR: Op = 14

export const OP_PLUS: Op = 15

export const OP_QUEST: Op = 16

export const OP_REPEAT: Op = 17

export const OP_CONCAT: Op = 18

export const OP_ALTERNATE: Op = 19

const OP_PSEUDO: Op = 128

// Regexp.equal reports whether x and y have identical structure.
export function (mutable x: &Regexp).equal(y: &Regexp) -> boolean {
    if x == nil or y == nil {
        return x == y
    }
    if x.op != y.op {
        return false
    }
    when x.op is {
        OP_END_TEXT => {
            if x.flags & WAS_DOLLAR != y.flags & WAS_DOLLAR {
                return false
            }
        }
        OP_LITERAL | OP_CHAR_CLASS => {
            return x.flags & FOLD_CASE == y.flags & FOLD_CASE and slices::equal(x.rune, y.rune)
        }
        OP_ALTERNATE | OP_CONCAT => {
            return slices::equal_func(x.sub, y.sub, (&Regexp)::equal)
        }
        OP_STAR | OP_PLUS | OP_QUEST => {
            if x.flags & NON_GREEDY != y.flags & NON_GREEDY or not x.sub[0].equal(y.sub[0]) {
                return false
            }
        }
        OP_REPEAT => {
            if x.flags & NON_GREEDY != y.flags & NON_GREEDY or x.min != y.min or x.max != y.max or not x.sub[0].equal(y.sub[0]) {
                return false
            }
        }
        OP_CAPTURE => {
            if x.cap != y.cap or x.name != y.name or not x.sub[0].equal(y.sub[0]) {
                return false
            }
        }
    }
    return true
}

// PrintFlags is a bit set indicating which flags (including non-capturing parens) to print around a regexp.
type PrintFlags = uint8

const FLAG_I: PrintFlags = 1

const FLAG_M: PrintFlags = 2

const FLAG_S: PrintFlags = 4

const FLAG_OFF: PrintFlags = 8

const FLAG_PREC: PrintFlags = 16

const NEG_SHIFT = 5

// add_span enables the flags f around start..last,
// by setting flags[start] = f and flags[last] = flagOff.
function add_span(start: &Regexp, last: &Regexp, f: PrintFlags, mutable flags: &{&Regexp: PrintFlags}) {
    if *flags == nil {
        *flags = ({&Regexp: PrintFlags})::new()
    }
    (*flags)[start] = f
    (*flags)[last] |= FLAG_OFF
}

// calc_flags calculates the flags to print around each subexpression in re,
// storing that information in (*flags)[sub] for each affected subexpression.
// The first time an entry needs to be written to *flags, calcFlags allocates the map.
// calcFlags also calculates the flags that must be active or can't be active
// around re and returns those flags.
function calc_flags(re: &Regexp, flags: &{&Regexp: PrintFlags}) -> (PrintFlags, PrintFlags) {
    when re.op is {
        OP_LITERAL => {
            for r in re.rune {
                if MIN_FOLD <= r and r <= MAX_FOLD and unicode::simple_fold(r) != r {
                    if re.flags & FOLD_CASE != 0 {
                        return (FLAG_I, 0)
                    } else {
                        return (0, FLAG_I)
                    }
                }
            }
            return (0, 0)
        }
        OP_CHAR_CLASS => {
            {
                let mutable i = 0
                while i < re.rune.length() {
                    let lo = max(MIN_FOLD, re.rune[i])
                    let hi = min(MAX_FOLD, re.rune[i + 1])
                    {
                        let mutable r = lo
                        while r <= hi {
                            {
                                let mutable f = unicode::simple_fold(r)
                                while f != r {
                                    if not (lo <= f and f <= hi) and not in_char_class(f, re.rune) {
                                        return (0, FLAG_I)
                                    }
                                    f = unicode::simple_fold(f)
                                }
                            }
                            r += 1
                        }
                    }
                    i += 2
                }
            }
            return (0, 0)
        }
        OP_ANY_CHAR_NOT_NL => {
            return (0, FLAG_S)
        }
        OP_ANY_CHAR => {
            return (FLAG_S, 0)
        }
        OP_BEGIN_LINE | OP_END_LINE => {
            return (FLAG_M, 0)
        }
        OP_END_TEXT => {
            if re.flags & WAS_DOLLAR != 0 {
                return (0, FLAG_M)
            }
            return (0, 0)
        }
        OP_CAPTURE | OP_STAR | OP_PLUS | OP_QUEST | OP_REPEAT => {
            return calc_flags(re.sub[0], flags)
        }
        OP_CONCAT | OP_ALTERNATE => {
            let mutable must: PrintFlags = 0
            let mutable cant: PrintFlags = 0
            let mutable all_cant: PrintFlags = 0
            let mutable start = 0
            let mutable last = 0
            let mutable did = false
            for (i, sub) in re.sub {
                let (sub_must, sub_cant) = calc_flags(sub, flags)
                if must & sub_cant != 0 or sub_must & cant != 0 {
                    if must != 0 {
                        add_span(re.sub[start], re.sub[last], must, flags)
                    }
                    must = 0
                    cant = 0
                    start = i
                    did = true
                }
                must |= sub_must
                cant |= sub_cant
                all_cant |= sub_cant
                if sub_must != 0 {
                    last = i
                }
                if must == 0 and start == i {
                    start += 1
                }
            }
            if not did {
                return (must, cant)
            }
            if must != 0 {
                add_span(re.sub[start], re.sub[last], must, flags)
            }
            return (0, all_cant)
        }
        _ => {
            return (0, 0)
        }
    }
}

// write_regexp writes the Perl syntax for the regular expression re to b.
function write_regexp(mutable b: &strings::Builder, re: &Regexp, mutable f: PrintFlags, flags: {&Regexp: PrintFlags}) {
    f |= flags[re]
    if f & FLAG_PREC != 0 and f & ~((FLAG_OFF | FLAG_PREC) as PrintFlags) != 0 and f & FLAG_OFF != 0 {
        f &= ~(FLAG_PREC as PrintFlags)
    }
    if f & ~((FLAG_OFF | FLAG_PREC) as PrintFlags) != 0 {
        b.write_string("(?")
        if f & FLAG_I != 0 {
            b.write_string("i")
        }
        if f & FLAG_M != 0 {
            b.write_string("m")
        }
        if f & FLAG_S != 0 {
            b.write_string("s")
        }
        if f & ((FLAG_M | FLAG_S) << NEG_SHIFT) != 0 {
            b.write_string("-")
            if f & (FLAG_M << NEG_SHIFT) != 0 {
                b.write_string("m")
            }
            if f & (FLAG_S << NEG_SHIFT) != 0 {
                b.write_string("s")
            }
        }
        b.write_string(":")
    }
    if f & FLAG_OFF != 0 {
        defer b.write_string(")")
    }
    if f & FLAG_PREC != 0 {
        b.write_string("(?:")
        defer b.write_string(")")
    }
    when re.op is {
        OP_NO_MATCH => {
            b.write_string("[^\\x00-\\x{10FFFF}]")
        }
        OP_EMPTY_MATCH => {
            b.write_string("(?:)")
        }
        OP_LITERAL => {
            for r in re.rune {
                escape(b, r, false)
            }
        }
        OP_CHAR_CLASS => {
            if re.rune.length() % 2 != 0 {
                b.write_string("[invalid char class]")
                break
            }
            b.write_rune('[')
            if re.rune.length() == 0 {
                b.write_string("^\\x00-\\x{10FFFF}")
            } else if re.rune[0] == 0 and re.rune[re.rune.length() - 1] == unicode::MAX_RUNE and re.rune.length() > 2 {
                b.write_rune('^')
                {
                    let mutable i = 1
                    while i < re.rune.length() - 1 {
                        let lo = re.rune[i] + 1
                        let hi = re.rune[i + 1] - 1
                        escape(b, lo, lo == '-')
                        if lo != hi {
                            if hi != lo + 1 {
                                b.write_rune('-')
                            }
                            escape(b, hi, hi == '-')
                        }
                        i += 2
                    }
                }
            } else {
                {
                    let mutable i = 0
                    while i < re.rune.length() {
                        let lo = re.rune[i]
                        let hi = re.rune[i + 1]
                        escape(b, lo, lo == '-')
                        if lo != hi {
                            if hi != lo + 1 {
                                b.write_rune('-')
                            }
                            escape(b, hi, hi == '-')
                        }
                        i += 2
                    }
                }
            }
            b.write_rune(']')
        }
        OP_ANY_CHAR_NOT_NL | OP_ANY_CHAR => {
            b.write_string(".")
        }
        OP_BEGIN_LINE => {
            b.write_string("^")
        }
        OP_END_LINE => {
            b.write_string("$")
        }
        OP_BEGIN_TEXT => {
            b.write_string("\\A")
        }
        OP_END_TEXT => {
            if re.flags & WAS_DOLLAR != 0 {
                b.write_string("$")
            } else {
                b.write_string("\\z")
            }
        }
        OP_WORD_BOUNDARY => {
            b.write_string("\\b")
        }
        OP_NO_WORD_BOUNDARY => {
            b.write_string("\\B")
        }
        OP_CAPTURE => {
            if re.name != "" {
                b.write_string("(?P<")
                b.write_string(re.name)
                b.write_rune('>')
            } else {
                b.write_rune('(')
            }
            if re.sub[0].op != OP_EMPTY_MATCH {
                write_regexp(b, re.sub[0], flags[re.sub[0]], flags)
            }
            b.write_rune(')')
        }
        OP_STAR | OP_PLUS | OP_QUEST | OP_REPEAT => {
            let mutable p = 0 as PrintFlags
            let sub = re.sub[0]
            if sub.op > OP_CAPTURE or (sub.op == OP_LITERAL and sub.rune.length() > 1) {
                p = FLAG_PREC
            }
            write_regexp(b, sub, p, flags)
            when re.op is {
                OP_STAR => {
                    b.write_rune('*')
                }
                OP_PLUS => {
                    b.write_rune('+')
                }
                OP_QUEST => {
                    b.write_rune('?')
                }
                OP_REPEAT => {
                    b.write_rune('{')
                    b.write_string(strconv::itoa(re.min))
                    if re.max != re.min {
                        b.write_rune(',')
                        if re.max >= 0 {
                            b.write_string(strconv::itoa(re.max))
                        }
                    }
                    b.write_rune('}')
                }
            }
            if re.flags & NON_GREEDY != 0 {
                b.write_rune('?')
            }
        }
        OP_CONCAT => {
            for sub in re.sub {
                let mutable p = 0 as PrintFlags
                if sub.op == OP_ALTERNATE {
                    p = FLAG_PREC
                }
                write_regexp(b, sub, p, flags)
            }
        }
        OP_ALTERNATE => {
            for (i, sub) in re.sub {
                if i > 0 {
                    b.write_rune('|')
                }
                write_regexp(b, sub, 0, flags)
            }
        }
        _ => {
            b.write_string("<invalid op" + strconv::itoa(re.op as integer) + ">")
        }
    }
}

export function (re: &Regexp).string() -> string {
    let mutable b = strings::Builder {}
    let mutable flags: {&Regexp: PrintFlags} = nil
    let (mutable must, cant) = calc_flags(re, &flags)
    must |= (cant & ~(FLAG_I as PrintFlags)) << NEG_SHIFT
    if must != 0 {
        must |= FLAG_OFF
    }
    write_regexp(&b, re, must, flags)
    return b.string()
}

const META = "\\.+*?()|[]{}^$"

function escape(mutable b: &strings::Builder, r: character, force: boolean) {
    if unicode::is_print(r) {
        if strings::contains_rune(META, r) or force {
            b.write_rune('\\')
        }
        b.write_rune(r)
        return
    }
    when r is {
        '\a' => {
            b.write_string("\\a")
        }
        '\f' => {
            b.write_string("\\f")
        }
        '\n' => {
            b.write_string("\\n")
        }
        '\r' => {
            b.write_string("\\r")
        }
        '\t' => {
            b.write_string("\\t")
        }
        '\v' => {
            b.write_string("\\v")
        }
        _ => {
            if r < 0x100 {
                b.write_string("\\x")
                let s = strconv::format_int(r as int64, 16)
                if s.length() == 1 {
                    b.write_rune('0')
                }
                b.write_string(s)
                break
            }
            b.write_string("\\x{")
            b.write_string(strconv::format_int(r as int64, 16))
            b.write_string("}")
        }
    }
}

// Regexp.max_cap walks the regexp to find the maximum capture index.
export function (re: &Regexp).max_cap() -> integer {
    let mutable m = 0
    if re.op == OP_CAPTURE {
        m = re.cap
    }
    for sub in re.sub {
        {
            let n = sub.max_cap()
            if m < n {
                m = n
            }
        }
    }
    return m
}

// Regexp.cap_names walks the regexp to find the names of capturing groups.
export function (mutable re: &Regexp).cap_names() -> [string] {
    let names = ([string])::with_length(re.max_cap() + 1)
    re.cap_names_inner(names)
    return names
}

function (re: &Regexp).cap_names_inner(mutable names: [string]) {
    if re.op == OP_CAPTURE {
        names[re.cap] = re.name
    }
    for sub in re.sub {
        sub.cap_names_inner(names)
    }
}
