// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package constraint implements parsing and evaluation of build constraint lines.
// See https://golang.org/cmd/go/#hdr-Build_constraints for documentation about build constraints themselves.
//
// This package parses both the original “// +build” syntax and the “//go:build” syntax that was added in Go 1.17.
// See https://golang.org/design/draft-gobuild for details about the “//go:build” syntax.

// X 0.0.1 — src/go/build/constraint/expr.x
module constraint

import errors
import strings
import unicode
import unicode.utf8

// MAX_SIZE is a limit used to control the complexity of expressions, in order
// to prevent stack exhaustion issues due to recursion.
const MAX_SIZE = 1000

// An Expr is a build tag constraint expression.
// The underlying concrete type is *`AndExpr`, *`OrExpr`, *`NotExpr`, or *`TagExpr`.
export interface Expr {
    function string() -> string
    function eval(ok: (string) -> boolean) -> boolean
    private function is_expr()
}

// A TagExpr is an `Expr` for the single tag Tag.
export struct TagExpr {
    export tag: string,
}

function (x: &TagExpr).is_expr() {
}

export function (x: &TagExpr).eval(ok: (string) -> boolean) -> boolean {
    return ok(x.tag)
}

export function (x: &TagExpr).string() -> string {
    return x.tag
}

function tag(tag: string) -> Expr {
    return &TagExpr { tag: tag }
}

// A NotExpr represents the expression !X (the negation of X).
export struct NotExpr {
    export x: Expr,
}

function (x: &NotExpr).is_expr() {
}

export function (x: &NotExpr).eval(ok: (string) -> boolean) -> boolean {
    return not x.x.eval(ok)
}

export function (x: &NotExpr).string() -> string {
    let mutable s = x.x.string()
    when x.x is {
        &AndExpr | &OrExpr => {
            s = "(" + s + ")"
        }
    }
    return "!" + s
}

function negate(x: Expr) -> Expr {
    return &NotExpr { x: x }
}

// An AndExpr represents the expression X && Y.
export struct AndExpr {
    export x: Expr,
    export y: Expr,
}

function (x: &AndExpr).is_expr() {
}

export function (x: &AndExpr).eval(ok: (string) -> boolean) -> boolean {
    let xok = x.x.eval(ok)
    let yok = x.y.eval(ok)
    return xok and yok
}

export function (x: &AndExpr).string() -> string {
    return and_arg(x.x) + " && " + and_arg(x.y)
}

function and_arg(x: Expr) -> string {
    let mutable s = x.string()
    {
        let (_, ok) = try_as<&OrExpr>(x)
        if ok {
            s = "(" + s + ")"
        }
    }
    return s
}

function and_also(x: Expr, y: Expr) -> Expr {
    return &AndExpr { x: x, y: y }
}

// An OrExpr represents the expression X || Y.
export struct OrExpr {
    export x: Expr,
    export y: Expr,
}

function (x: &OrExpr).is_expr() {
}

export function (x: &OrExpr).eval(ok: (string) -> boolean) -> boolean {
    let xok = x.x.eval(ok)
    let yok = x.y.eval(ok)
    return xok or yok
}

export function (x: &OrExpr).string() -> string {
    return or_arg(x.x) + " || " + or_arg(x.y)
}

function or_arg(x: Expr) -> string {
    let mutable s = x.string()
    {
        let (_, ok) = try_as<&AndExpr>(x)
        if ok {
            s = "(" + s + ")"
        }
    }
    return s
}

function or_else(x: Expr, y: Expr) -> Expr {
    return &OrExpr { x: x, y: y }
}

// A SyntaxError reports a syntax error in a parsed build expression.
export struct SyntaxError {
    export offset: integer,
    export err: string,
}

export function (e: &SyntaxError).error() -> string {
    return e.err
}

let err_not_constraint = errors::new("not a build constraint")

// parse parses a single build constraint line of the form “//go:build ...” or “// +build ...”
// and returns the corresponding boolean expression.
export function parse(line: string) -> (Expr, Error) {
    {
        let (text, ok) = split_go_build(line)
        if ok {
            return parse_expr(text)
        }
    }
    {
        let (text, ok) = split_plus_build(line)
        if ok {
            return parse_plus_build_expr(text)
        }
    }
    return (nil, err_not_constraint)
}

// is_go_build reports whether the line of text is a “//go:build” constraint.
// It only checks the prefix of the text, not that the expression itself parses.
export function is_go_build(line: string) -> boolean {
    let (_, ok) = split_go_build(line)
    return ok
}

// split_go_build splits apart the leading //go:build prefix in line from the build expression itself.
// It returns "", false if the input is not a //go:build line or if the input contains multiple lines.
function split_go_build(mutable line: string) -> (string, boolean) {
    if line.length() > 0 and line[line.length() - 1] == '\n' {
        line = line[..<line.length() - 1]
    }
    if strings::contains(line, "\n") {
        return ("", false)
    }
    let mutable prefix: string = ""
    when {
        strings::has_prefix(line, "//go:build") => {
            prefix = "//go:build"
        }
        strings::has_prefix(line, "//x:build") => {
            prefix = "//x:build"
        }
        _ => {
            return ("", false)
        }
    }
    line = strings::trim_space(line)
    line = line[prefix.length()..]
    let trim = strings::trim_space(line)
    if line.length() == trim.length() and line != "" {
        return ("", false)
    }
    return (trim, true)
}

// An exprParser holds state for parsing a build expression.
struct ExprParser {
    s: string,
    i: integer,
    tok: string,
    is_tag: boolean,
    pos: integer,
    size: integer,
}

// parse_expr parses a boolean build tag expression.
function parse_expr(text: string) -> (Expr, Error) {
    let mutable x: Expr = nil
    let mutable err: Error = nil
    _ = err
    defer function() {
        {
            let e = recover()
            if e != nil {
                {
                    let (e, ok) = try_as<&SyntaxError>(e)
                    if ok {
                        err = e
                        return
                    }
                }
                panic(e)
            }
        }
    }()
    let mutable p = &ExprParser { s: text }
    x = p.or()
    if p.tok != "" {
        panic(&SyntaxError { offset: p.pos, err: "unexpected token " + p.tok })
    }
    return (x, nil)
}

// ExprParser.or parses a sequence of || expressions.
// On entry, the next input token has not yet been lexed.
// On exit, the next input token has been lexed and is in p.tok.
function (mutable p: &ExprParser).or() -> Expr {
    let mutable x = p.and()
    while p.tok == "||" {
        x = or_else(x, p.and())
    }
    return x
}

// ExprParser.and parses a sequence of && expressions.
// On entry, the next input token has not yet been lexed.
// On exit, the next input token has been lexed and is in p.tok.
function (mutable p: &ExprParser).and() -> Expr {
    let mutable x = p.not()
    while p.tok == "&&" {
        x = and_also(x, p.not())
    }
    return x
}

// ExprParser.not parses a ! expression.
// On entry, the next input token has not yet been lexed.
// On exit, the next input token has been lexed and is in p.tok.
function (mutable p: &ExprParser).not() -> Expr {
    p.size += 1
    if p.size > MAX_SIZE {
        panic(&SyntaxError { offset: p.pos, err: "build expression too large" })
    }
    p.lex()
    if p.tok == "!" {
        p.lex()
        if p.tok == "!" {
            panic(&SyntaxError { offset: p.pos, err: "double negation not allowed" })
        }
        return negate(p.atom())
    }
    return p.atom()
}

// ExprParser.atom parses a tag or a parenthesized expression.
// On entry, the next input token HAS been lexed.
// On exit, the next input token has been lexed and is in p.tok.
function (mutable p: &ExprParser).atom() -> Expr {
    if p.tok == "(" {
        let pos = p.pos
        defer function() {
            {
                let e = recover()
                if e != nil {
                    {
                        let (mutable e, ok) = try_as<&SyntaxError>(e)
                        if ok and e.err == "unexpected end of expression" {
                            e.err = "missing close paren"
                        }
                    }
                    panic(e)
                }
            }
        }()
        let x = p.or()
        if p.tok != ")" {
            panic(&SyntaxError { offset: pos, err: "missing close paren" })
        }
        p.lex()
        return x
    }
    if not p.is_tag {
        if p.tok == "" {
            panic(&SyntaxError { offset: p.pos, err: "unexpected end of expression" })
        }
        panic(&SyntaxError { offset: p.pos, err: "unexpected token " + p.tok })
    }
    let tok = p.tok
    p.lex()
    return tag(tok)
}

// ExprParser.lex finds and consumes the next token in the input stream.
// On return, p.tok is set to the token text,
// p.isTag reports whether the token was a tag,
// and p.pos records the byte offset of the start of the token in the input stream.
// If lex reaches the end of the input, p.tok is set to the empty string.
// For any other syntax error, lex panics with a SyntaxError.
function (mutable p: &ExprParser).lex() {
    p.is_tag = false
    while p.i < p.s.length() and (p.s[p.i] == ' ' or p.s[p.i] == '\t') {
        p.i += 1
    }
    if p.i >= p.s.length() {
        p.tok = ""
        p.pos = p.i
        return
    }
    when p.s[p.i] is {
        '(' | ')' | '!' => {
            p.pos = p.i
            p.i += 1
            p.tok = p.s[p.pos..<p.i]
            return
        }
        '&' | '|' => {
            if p.i + 1 >= p.s.length() or p.s[p.i + 1] != p.s[p.i] {
                panic(&SyntaxError { offset: p.i, err: "invalid syntax at " + (p.s[p.i] as character as string) })
            }
            p.pos = p.i
            p.i += 2
            p.tok = p.s[p.pos..<p.i]
            return
        }
    }
    let mutable tag = p.s[p.i..]
    for (i, c) in tag {
        if not unicode::is_letter(c) and not unicode::is_digit(c) and c != '_' and c != '.' {
            tag = tag[..<i]
            break
        }
    }
    if tag == "" {
        let (c, _) = utf8::decode_rune_in_string(p.s[p.i..])
        panic(&SyntaxError { offset: p.i, err: "invalid syntax at " + (c as string) })
    }
    p.pos = p.i
    p.i += tag.length()
    p.tok = p.s[p.pos..<p.i]
    p.is_tag = true
}

// is_plus_build reports whether the line of text is a “// +build” constraint.
// It only checks the prefix of the text, not that the expression itself parses.
export function is_plus_build(line: string) -> boolean {
    let (_, ok) = split_plus_build(line)
    return ok
}

// split_plus_build splits apart the leading // +build prefix in line from the build expression itself.
// It returns "", false if the input is not a // +build line or if the input contains multiple lines.
function split_plus_build(mutable line: string) -> (string, boolean) {
    if line.length() > 0 and line[line.length() - 1] == '\n' {
        line = line[..<line.length() - 1]
    }
    if strings::contains(line, "\n") {
        return ("", false)
    }
    if not strings::has_prefix(line, "//") {
        return ("", false)
    }
    line = line["//".length()..]
    line = strings::trim_space(line)
    if not strings::has_prefix(line, "+build") {
        return ("", false)
    }
    line = line["+build".length()..]
    let trim = strings::trim_space(line)
    if line.length() == trim.length() and line != "" {
        return ("", false)
    }
    return (trim, true)
}

// parse_plus_build_expr parses a legacy build tag expression (as used with “// +build”).
function parse_plus_build_expr(text: string) -> (Expr, Error) {
    // Only allow up to 100 AND/OR operators for "old" syntax.
    // This is much less than the limit for "new" syntax,
    // but uses of old syntax were always very simple.
    const MAX_OLD_SIZE = 100
    let mutable size = 0
    let mutable x: Expr = nil
    for clause in strings::fields_seq(text) {
        let mutable y: Expr = nil
        for lit in strings::split_seq(clause, ",") {
            let mutable z: Expr = nil
            let mutable neg: boolean = false
            if strings::has_prefix(lit, "!!") or lit == "!" {
                z = tag("ignore")
            } else {
                if strings::has_prefix(lit, "!") {
                    neg = true
                    lit = lit["!".length()..]
                }
                if is_valid_tag(lit) {
                    z = tag(lit)
                } else {
                    z = tag("ignore")
                }
                if neg {
                    z = negate(z)
                }
            }
            if y == nil {
                y = z
            } else {
                {
                    size += 1
                    if size > MAX_OLD_SIZE {
                        return (nil, err_complex)
                    }
                }
                y = and_also(y, z)
            }
        }
        if x == nil {
            x = y
        } else {
            {
                size += 1
                if size > MAX_OLD_SIZE {
                    return (nil, err_complex)
                }
            }
            x = or_else(x, y)
        }
    }
    if x == nil {
        x = tag("ignore")
    }
    return (x, nil)
}

// is_valid_tag reports whether the word is a valid build tag.
// Tags must be letters, digits, underscores or dots.
// Unlike in Go identifiers, all digits are fine (e.g., "386").
function is_valid_tag(word: string) -> boolean {
    if word == "" {
        return false
    }
    for c in word {
        if not unicode::is_letter(c) and not unicode::is_digit(c) and c != '_' and c != '.' {
            return false
        }
    }
    return true
}

let err_complex = errors::new("expression too complex for // +build lines")

// plus_build_lines returns a sequence of “// +build” lines that evaluate to the build expression x.
// If the expression is too complex to convert directly to “// +build” lines, PlusBuildLines returns an error.
export function plus_build_lines(mutable x: Expr) -> ([string], Error) {
    x = push_not(x, false)
    let mutable split: [[[Expr]]] = nil
    for or_else in append_split_and(nil, x) {
        let mutable ands: [[Expr]] = nil
        for and_also in append_split_or(nil, or_else) {
            let mutable lits: [Expr] = nil
            for lit in append_split_and(nil, and_also) {
                when lit is {
                    &TagExpr | &NotExpr => {
                        lits = lits.appending(lit)
                    }
                    _ => {
                        return (nil, err_complex)
                    }
                }
            }
            ands = ands.appending(lits)
        }
        split = split.appending(ands)
    }
    let mutable max_or = 0
    for or_else in split {
        if max_or < or_else.length() {
            max_or = or_else.length()
        }
    }
    if max_or == 1 {
        let mutable lits: [Expr] = nil
        for or_else in split {
            lits = lits.extend(or_else[0])
        }
        split = [[lits]]
    }
    let mutable lines: [string] = nil
    for or_else in split {
        let mutable line = strings::Builder {}
        line.write_string("// +build")
        for and_also in or_else {
            line.write_string(" ")
            for (i, lit) in and_also {
                if i > 0 {
                    line.write_string(",")
                }
                line.write_string(lit.string())
            }
        }
        lines = lines.appending(line.string())
    }
    return (lines, nil)
}

// push_not applies DeMorgan's law to push negations down the expression,
// so that only tags are negated in the result.
// (It applies the rewrites !(X && Y) => (!X || !Y) and !(X || Y) => (!X && !Y).)
function push_not(x: Expr, negate: boolean) -> Expr {
    {
        let x = x
        when x is {
            _ => {
                return x
            }
            &NotExpr as x => {
                {
                    let (_, ok) = try_as<&TagExpr>(x.x)
                    if ok and not negate {
                        return x
                    }
                }
                return push_not(x.x, not negate)
            }
            &TagExpr as x => {
                if negate {
                    return &NotExpr { x: x }
                }
                return x
            }
            &AndExpr as x => {
                let x1 = push_not(x.x, negate)
                let y1 = push_not(x.y, negate)
                if negate {
                    return or_else(x1, y1)
                }
                if x1 == x.x and y1 == x.y {
                    return x
                }
                return and_also(x1, y1)
            }
            &OrExpr as x => {
                let x1 = push_not(x.x, negate)
                let y1 = push_not(x.y, negate)
                if negate {
                    return and_also(x1, y1)
                }
                if x1 == x.x and y1 == x.y {
                    return x
                }
                return or_else(x1, y1)
            }
        }
    }
}

// append_split_and appends x to list while splitting apart any top-level && expressions.
// For example, appendSplitAnd({W}, X && Y && Z) = {W, X, Y, Z}.
function append_split_and(mutable list: [Expr], x: Expr) -> [Expr] {
    {
        let (x, ok) = try_as<&AndExpr>(x)
        if ok {
            list = append_split_and(list, x.x)
            list = append_split_and(list, x.y)
            return list
        }
    }
    return list.appending(x)
}

// append_split_or appends x to list while splitting apart any top-level || expressions.
// For example, appendSplitOr({W}, X || Y || Z) = {W, X, Y, Z}.
function append_split_or(mutable list: [Expr], x: Expr) -> [Expr] {
    {
        let (x, ok) = try_as<&OrExpr>(x)
        if ok {
            list = append_split_or(list, x.x)
            list = append_split_or(list, x.y)
            return list
        }
    }
    return list.appending(x)
}
