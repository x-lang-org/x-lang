// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements printing of AST nodes; specifically
// expressions, statements, declarations, and files. It uses
// the print functionality implemented in printer.go.

// Translated from go1.27.5 src/go/printer/nodes.go
module printer

import go.ast
import go.token
import strconv
import strings
import unicode
import unicode.utf8

// Print as many newlines as necessary (but at least min newlines) to get to
// the current line. ws is printed before the first line break. If newSection
// is set, the first line break is printed as formfeed. Returns 0 if no line
// breaks were printed, returns 1 if there was exactly one newline printed,
// and returns a value > 1 if there was a formfeed or more than one newline
// printed.
// TODO(gri): linebreak may add too many lines if the next statement at "line"
// is preceded by comments because the computation of n assumes
// the current position before the comment and the target position
// after the comment. Thus, after interspersing such comments, the
// space taken up by them is not considered to reduce the number of
// linebreaks. At the moment there is no easy way to know about
// future (not yet interspersed) comments in this function.
function (mutable p: &Printer).linebreak(line: integer, min: integer, ws: WhiteSpace, new_section: boolean) -> integer {
    let mutable nbreaks: integer = 0
    let mutable n = max(nlimit(line - p.pos.line), min)
    if n > 0 {
        p.print(ws)
        if new_section {
            p.print(FORMFEED)
            n -= 1
            nbreaks = 2
        }
        nbreaks += n
        while n > 0 {
            p.print(NEWLINE)
            n -= 1
        }
    }
    return nbreaks
}

// Printer.set_comment sets g as the next comment if g != nil and if node comments
// are enabled - this mode is used when printing source code fragments such
// as exports only. It assumes that there is no pending comment in p.comments
// and at most one pending comment in the p.comment cache.
function (mutable p: &Printer).set_comment(mutable g: &ast::CommentGroup) {
    if g == nil or not p.use_node_comments {
        return
    }
    if p.comments == nil {
        p.comments = ([&ast::CommentGroup])::with_length(1)
    } else if p.comment_info.cindex < p.comments.length() {
        p.flush(p.pos_for(g.list[0].pos()), token::ILLEGAL)
        p.comments = p.comments[0..<1]
        p.internal_error("setComment found pending comments")
    }
    p.comments[0] = g
    p.comment_info.cindex = 0
    if p.comment_info.comment_offset == INFINITY {
        p.next_comment()
    }
}

type ExprListMode = uint

const COMMA_TERM: ExprListMode = 1

const NO_INDENT: ExprListMode = 2

// If indent is set, a multi-line identifier list is indented after the
// first linebreak encountered.
function (mutable p: &Printer).ident_list(list: [&ast::Ident], indent: boolean) {
    let mutable xlist = ([ast::Expr])::with_length(list.length())
    for (i, x) in list {
        xlist[i] = x
    }
    let mutable mode: ExprListMode = 0
    if not indent {
        mode = NO_INDENT
    }
    p.expr_list(token::NO_POS, xlist, 1, mode, token::NO_POS, false)
}

const FILTERED_MSG = "contains filtered or unexported fields"

// Print a list of expressions. If the list spans multiple
// source lines, the original line breaks are respected between
// expressions.
// TODO(gri) Consider rewriting this to be independent of []ast.Expr
// so that we can use the algorithm for any kind of list
// (e.g., pass list via a channel over which to range).
function (mutable p: &Printer).expr_list(prev0: token::Pos, list: [ast::Expr], depth: integer, mode: ExprListMode, next0: token::Pos, is_incomplete: boolean) {
    if list.length() == 0 {
        if is_incomplete {
            let mutable prev = p.pos_for(prev0)
            let next = p.pos_for(next0)
            if prev.is_valid() and prev.line == next.line {
                p.print("/* " + FILTERED_MSG + " */")
            } else {
                p.print(NEWLINE)
                p.print(INDENT, "// " + FILTERED_MSG, UNINDENT, NEWLINE)
            }
        }
        return
    }
    let mutable prev = p.pos_for(prev0)
    let mutable next = p.pos_for(next0)
    let mutable line = p.line_for(list[0].pos())
    let end_line = p.line_for(list[list.length() - 1].end())
    if prev.is_valid() and prev.line == line and line == end_line {
        for (i, x) in list {
            if i > 0 {
                p.set_pos(x.pos())
                p.print(token::COMMA, BLANK)
            }
            p.expr0(x, depth)
        }
        if is_incomplete {
            p.print(token::COMMA, BLANK, "/* " + FILTERED_MSG + " */")
        }
        return
    }
    let mutable ws = IGNORE
    if mode & NO_INDENT == 0 {
        ws = INDENT
    }
    let mutable prev_break = -1
    if prev.is_valid() and prev.line < line and p.linebreak(line, 0, ws, true) > 0 {
        ws = IGNORE
        prev_break = 0
    }
    let mutable size = 0
    let mutable log2sum = 0.0
    let mutable count = 0
    let mutable prev_line = prev.line
    for (i, x) in list {
        line = p.line_for(x.pos())
        let mutable use_ff = true
        let prev_size = size
        const INFINITY = 1e6
        size = p.node_size(x, INFINITY)
        let (pair, is_pair) = try_as<&ast::KeyValueExpr>(x)
        if size <= INFINITY and prev.is_valid() and next.is_valid() {
            if is_pair {
                size = p.node_size(pair.key, INFINITY)
            }
        } else {
            size = 0
        }
        if prev_size > 0 and size > 0 {
            const SMALL_SIZE = 40
            if count == 0 or (prev_size <= SMALL_SIZE and size <= SMALL_SIZE) {
                use_ff = false
            } else {
                const R = 2.5
                let geomean = exp2ish(log2sum / (count as float))
                let ratio = (size as float) / geomean
                use_ff = R * ratio <= 1 or R <= ratio
            }
        }
        let needs_linebreak = 0 < prev_line and prev_line < line
        if i > 0 {
            if not needs_linebreak {
                p.set_pos(x.pos())
            }
            p.print(token::COMMA)
            let mutable needs_blank = true
            if needs_linebreak {
                let nbreaks = p.linebreak(line, 0, ws, use_ff or prev_break + 1 < i)
                if nbreaks > 0 {
                    ws = IGNORE
                    prev_break = i
                    needs_blank = false
                }
                if nbreaks > 1 {
                    log2sum = 0
                    count = 0
                }
            }
            if needs_blank {
                p.print(BLANK)
            }
        }
        if list.length() > 1 and is_pair and size > 0 and needs_linebreak {
            p.expr(pair.key)
            p.set_pos(pair.colon)
            p.print(token::COLON, VTAB)
            p.expr(pair.value)
        } else {
            p.expr0(x, depth)
        }
        if size > 0 {
            log2sum += log2ish(size as float)
            count += 1
        }
        prev_line = line
    }
    if mode & COMMA_TERM != 0 and next.is_valid() and p.pos.line < next.line {
        p.print(token::COMMA)
        if is_incomplete {
            p.print(NEWLINE)
            p.print("// " + FILTERED_MSG)
        }
        if ws == IGNORE and mode & NO_INDENT == 0 {
            p.print(UNINDENT)
        }
        p.print(FORMFEED)
        return
    }
    if is_incomplete {
        p.print(token::COMMA, NEWLINE)
        p.print("// " + FILTERED_MSG, NEWLINE)
    }
    if ws == IGNORE and mode & NO_INDENT == 0 {
        p.print(UNINDENT)
    }
}

type ParamMode = integer

const FUNC_PARAM: ParamMode = 0

const FUNC_T_PARAM: ParamMode = 1

const TYPE_T_PARAM: ParamMode = 2

function (mutable p: &Printer).parameters(mutable fields: &ast::FieldList, mode: ParamMode) {
    let mutable open_tok = token::LPAREN
    let mutable close_tok = token::RPAREN
    if mode != FUNC_PARAM {
        (open_tok, close_tok) = (token::LBRACK, token::RBRACK)
    }
    p.set_pos(fields.opening)
    p.print(open_tok)
    if fields.list.length() > 0 {
        let mutable prev_line = p.line_for(fields.opening)
        let mutable ws = INDENT
        for (i, par) in fields.list {
            let par_line_beg = p.line_for(par.pos())
            let par_line_end = p.line_for(par.end())
            let needs_linebreak = 0 < prev_line and prev_line < par_line_beg
            if i > 0 {
                if not needs_linebreak {
                    p.set_pos(par.pos())
                }
                p.print(token::COMMA)
            }
            if needs_linebreak and p.linebreak(par_line_beg, 0, ws, true) > 0 {
                ws = IGNORE
            } else if i > 0 {
                p.print(BLANK)
            }
            if par.names.length() > 0 {
                p.ident_list(par.names, ws == INDENT)
                p.print(BLANK)
            }
            p.expr(strip_parens_always(par.type))
            prev_line = par_line_end
        }
        {
            let closing = p.line_for(fields.closing)
            if 0 < prev_line and prev_line < closing {
                p.print(token::COMMA)
                p.linebreak(closing, 0, IGNORE, true)
            } else if mode == TYPE_T_PARAM and fields.num_fields() == 1 and combines_with_name(strip_parens_always(fields.list[0].type)) {
                p.print(token::COMMA)
            }
        }
        if ws == IGNORE {
            p.print(UNINDENT)
        }
    }
    p.set_pos(fields.closing)
    p.print(close_tok)
}

// combines_with_name reports whether a name followed by the expression x
// syntactically combines to another valid (value) expression. For instance
// using *T for x, "name *T" syntactically appears as the expression x*T.
// On the other hand, using  P|Q or *P|~Q for x, "name P|Q" or "name *P|~Q"
// cannot be combined into a valid (value) expression.
function combines_with_name(x: ast::Expr) -> boolean {
    when x is {
        &ast::StarExpr as x => {
            return not is_type_elem(x.x)
        }
        &ast::BinaryExpr as x => {
            return combines_with_name(x.x) and not is_type_elem(x.y)
        }
        &ast::ParenExpr as x => {
            return not is_type_elem(x.x)
        }
    }
    return false
}

// is_type_elem reports whether x is a (possibly parenthesized) type element expression.
// The result is false if x could be a type element OR an ordinary (value) expression.
function is_type_elem(x: ast::Expr) -> boolean {
    when x is {
        &ast::ArrayType | &ast::StructType | &ast::FuncType | &ast::InterfaceType | &ast::MapType | &ast::ChanType => {
            return true
        }
        &ast::UnaryExpr as x => {
            return x.op == token::TILDE
        }
        &ast::BinaryExpr as x => {
            return is_type_elem(x.x) or is_type_elem(x.y)
        }
        &ast::ParenExpr as x => {
            return is_type_elem(x.x)
        }
    }
    return false
}

function (mutable p: &Printer).signature(sig: &ast::FuncType) {
    if sig.type_params != nil {
        p.parameters(sig.type_params, FUNC_T_PARAM)
    }
    if sig.params != nil {
        p.parameters(sig.params, FUNC_PARAM)
    } else {
        p.print(token::LPAREN, token::RPAREN)
    }
    let mutable res = sig.results
    let n = res.num_fields()
    if n > 0 {
        p.print(BLANK)
        if n == 1 and res.list[0].names == nil {
            p.expr(strip_parens_always(res.list[0].type))
            return
        }
        p.parameters(res, FUNC_PARAM)
    }
}

function ident_list_size(list: [&ast::Ident], max_size: integer) -> integer {
    let mutable size: integer = 0
    for (i, x) in list {
        if i > 0 {
            size += ", ".length()
        }
        size += utf8::rune_count_in_string(x.name)
        if size >= max_size {
            break
        }
    }
    return size
}

function (mutable p: &Printer).is_one_line_field_list(list: [&ast::Field]) -> boolean {
    if list.length() != 1 {
        return false
    }
    let f = list[0]
    if f.tag != nil or f.comment != nil {
        return false
    }
    // only name(s) and type
    const MAX_SIZE = 30
    let mutable names_size = ident_list_size(f.names, MAX_SIZE)
    if names_size > 0 {
        names_size = 1
    }
    let type_size = p.node_size(f.type, MAX_SIZE)
    return names_size + type_size <= MAX_SIZE
}

function (mutable p: &Printer).set_line_comment(text: string) {
    p.set_comment(&ast::CommentGroup { list: [&ast::Comment { slash: token::NO_POS, text: text }] })
}

function (mutable p: &Printer).field_list(fields: &ast::FieldList, is_struct: boolean, is_incomplete: boolean) {
    let lbrace = fields.opening
    let list = fields.list
    let rbrace = fields.closing
    let has_comments = is_incomplete or p.comment_before(p.pos_for(rbrace))
    let src_is_one_line = lbrace.is_valid() and rbrace.is_valid() and p.line_for(lbrace) == p.line_for(rbrace)
    if not has_comments and src_is_one_line {
        if list.length() == 0 {
            p.set_pos(lbrace)
            p.print(token::LBRACE)
            p.set_pos(rbrace)
            p.print(token::RBRACE)
            return
        } else if p.is_one_line_field_list(list) {
            p.set_pos(lbrace)
            p.print(token::LBRACE, BLANK)
            let f = list[0]
            if is_struct {
                for (i, x) in f.names {
                    if i > 0 {
                        p.print(token::COMMA, BLANK)
                    }
                    p.expr(x)
                }
                if f.names.length() > 0 {
                    p.print(BLANK)
                }
                p.expr(f.type)
            } else {
                if f.names.length() > 0 {
                    let name = f.names[0]
                    p.expr(name)
                    p.signature(assert_as<&ast::FuncType>(f.type))
                } else {
                    p.expr(f.type)
                }
            }
            p.print(BLANK)
            p.set_pos(rbrace)
            p.print(token::RBRACE)
            return
        }
    }
    p.print(BLANK)
    p.set_pos(lbrace)
    p.print(token::LBRACE, INDENT)
    if has_comments or list.length() > 0 {
        p.print(FORMFEED)
    }
    if is_struct {
        let mutable sep = VTAB
        if list.length() == 1 {
            sep = BLANK
        }
        let mutable line: integer = 0
        for (i, f) in list {
            if i > 0 {
                p.linebreak(p.line_for(f.pos()), 1, IGNORE, p.lines_from(line) > 0)
            }
            let mutable extra_tabs = 0
            p.set_comment(f.doc)
            p.record_line(&line)
            if f.names.length() > 0 {
                p.ident_list(f.names, false)
                p.print(sep)
                p.expr(f.type)
                extra_tabs = 1
            } else {
                p.expr(f.type)
                extra_tabs = 2
            }
            if f.tag != nil {
                if f.names.length() > 0 and sep == VTAB {
                    p.print(sep)
                }
                p.print(sep)
                p.expr(f.tag)
                extra_tabs = 0
            }
            if f.comment != nil {
                while extra_tabs > 0 {
                    p.print(sep)
                    extra_tabs -= 1
                }
                p.set_comment(f.comment)
            }
        }
        if is_incomplete {
            if list.length() > 0 {
                p.print(FORMFEED)
            }
            p.flush(p.pos_for(rbrace), token::RBRACE)
            p.set_line_comment("// " + FILTERED_MSG)
        }
    } else {
        let mutable line: integer = 0
        let mutable prev: &ast::Ident = nil
        for (i, f) in list {
            let mutable name: &ast::Ident = nil
            if f.names.length() > 0 {
                name = f.names[0]
            }
            if i > 0 {
                let mutable min = 1
                if prev != nil and name == prev {
                    min = 0
                }
                p.linebreak(p.line_for(f.pos()), min, IGNORE, p.lines_from(line) > 0)
            }
            p.set_comment(f.doc)
            p.record_line(&line)
            if name != nil {
                p.expr(name)
                p.signature(assert_as<&ast::FuncType>(f.type))
                prev = nil
            } else {
                p.expr(f.type)
                prev = nil
            }
            p.set_comment(f.comment)
        }
        if is_incomplete {
            if list.length() > 0 {
                p.print(FORMFEED)
            }
            p.flush(p.pos_for(rbrace), token::RBRACE)
            p.set_line_comment("// contains filtered or unexported methods")
        }
    }
    p.print(UNINDENT, FORMFEED)
    p.set_pos(rbrace)
    p.print(token::RBRACE)
}

function walk_binary(e: &ast::BinaryExpr) -> (boolean, boolean, integer) {
    let mutable has4: boolean = false
    let mutable has5: boolean = false
    let mutable max_problem: integer = 0
    when e.op.precedence() is {
        4 => {
            has4 = true
        }
        5 => {
            has5 = true
        }
    }
    when e.x is {
        &ast::BinaryExpr as l => {
            if l.op.precedence() < e.op.precedence() {
                break
            }
            let (h4, h5, mp) = walk_binary(l)
            has4 = has4 or h4
            has5 = has5 or h5
            max_problem = max(max_problem, mp)
        }
    }
    when e.y is {
        &ast::BinaryExpr as r => {
            if r.op.precedence() <= e.op.precedence() {
                break
            }
            let (h4, h5, mp) = walk_binary(r)
            has4 = has4 or h4
            has5 = has5 or h5
            max_problem = max(max_problem, mp)
        }
        &ast::StarExpr => {
            if e.op == token::QUO {
                max_problem = 5
            }
        }
        &ast::UnaryExpr as r => {
            when e.op.string() + r.op.string() is {
                "/*" | "&&" | "&^" => {
                    max_problem = 5
                }
                "++" | "--" => {
                    max_problem = max(max_problem, 4)
                }
            }
        }
    }
    return (has4, has5, max_problem)
}

function cutoff(e: &ast::BinaryExpr, depth: integer) -> integer {
    let (has4, has5, max_problem) = walk_binary(e)
    if max_problem > 0 {
        return max_problem + 1
    }
    if has4 and has5 {
        if depth == 1 {
            return 5
        }
        return 4
    }
    if depth == 1 {
        return 6
    }
    return 4
}

function diff_prec(expr: ast::Expr, prec: integer) -> integer {
    let (x, ok) = try_as<&ast::BinaryExpr>(expr)
    if not ok or prec != x.op.precedence() {
        return 1
    }
    return 0
}

function reduce_depth(mutable depth: integer) -> integer {
    depth -= 1
    if depth < 1 {
        depth = 1
    }
    return depth
}

// Format the binary expression: decide the cutoff and then format.
// Let's call depth == 1 Normal mode, and depth > 1 Compact mode.
// (Algorithm suggestion by Russ Cox.)
// The precedences are:
// 5             *  /  %  <<  >>  &  &^
// 4             +  -  |  ^
// 3             ==  !=  <  <=  >  >=
// 2             &&
// 1             ||
// The only decision is whether there will be spaces around levels 4 and 5.
// There are never spaces at level 6 (unary), and always spaces at levels 3 and below.
// To choose the cutoff, look at the whole expression but excluding primary
// expressions (function calls, parenthesized exprs), and apply these rules:
// 1. If there is a binary operator with a right side unary operand
// that would clash without a space, the cutoff must be (in order):
// /*	6
// &&	6
// &^	6
// ++	5
// --	5
// (Comparison operators always have spaces around them.)
// 2. If there is a mix of level 5 and level 4 operators, then the cutoff
// is 5 (use spaces to distinguish precedence) in Normal mode
// and 4 (never use spaces) in Compact mode.
// 3. If there are no level 4 operators or no level 5 operators, then the
// cutoff is 6 (always use spaces) in Normal mode
// and 4 (never use spaces) in Compact mode.
function (mutable p: &Printer).binary_expr(x: &ast::BinaryExpr, prec1: integer, cutoff: integer, depth: integer) {
    let prec = x.op.precedence()
    if prec < prec1 {
        p.print(token::LPAREN)
        p.expr0(x, reduce_depth(depth))
        p.print(token::RPAREN)
        return
    }
    let mutable print_blank = prec < cutoff
    let mutable ws = INDENT
    p.expr1(x.x, prec, depth + diff_prec(x.x, prec))
    if print_blank {
        p.print(BLANK)
    }
    let xline = p.pos.line
    let yline = p.line_for(x.y.pos())
    p.set_pos(x.op_pos)
    p.print(x.op)
    if xline != yline and xline > 0 and yline > 0 {
        if p.linebreak(yline, 1, ws, true) > 0 {
            ws = IGNORE
            print_blank = false
        }
    }
    if print_blank {
        p.print(BLANK)
    }
    p.expr1(x.y, prec + 1, depth + 1)
    if ws == IGNORE {
        p.print(UNINDENT)
    }
}

function is_binary(expr: ast::Expr) -> boolean {
    let (_, ok) = try_as<&ast::BinaryExpr>(expr)
    return ok
}

function (mutable p: &Printer).expr1(expr: ast::Expr, prec1: integer, mutable depth: integer) {
    p.set_pos(expr.pos())
    when expr is {
        &ast::BadExpr => {
            p.print("BadExpr")
        }
        &ast::Ident as x => {
            p.print(x)
        }
        &ast::BinaryExpr as x => {
            if depth < 1 {
                p.internal_error("depth < 1:", depth)
                depth = 1
            }
            p.binary_expr(x, prec1, cutoff(x, depth), depth)
        }
        &ast::KeyValueExpr as x => {
            p.expr(x.key)
            p.set_pos(x.colon)
            p.print(token::COLON, BLANK)
            p.expr(x.value)
        }
        &ast::StarExpr as x => {
            const PREC = token::UNARY_PREC
            if PREC < prec1 {
                p.print(token::LPAREN)
                p.print(token::MUL)
                p.expr(x.x)
                p.print(token::RPAREN)
            } else {
                p.print(token::MUL)
                p.expr(x.x)
            }
        }
        &ast::UnaryExpr as x => {
            const PREC = token::UNARY_PREC
            if PREC < prec1 {
                p.print(token::LPAREN)
                p.expr(x)
                p.print(token::RPAREN)
            } else {
                p.print(x.op)
                if x.op == token::RANGE {
                    p.print(BLANK)
                }
                p.expr1(x.x, PREC, depth)
            }
        }
        &ast::BasicLit as x => {
            if p.config.mode & NORMALIZE_NUMBERS != 0 {
                x = normalized_number(x)
            }
            p.print(x)
        }
        &ast::FuncLit as x => {
            p.set_pos(x.type.pos())
            p.print(token::FUNC)
            let start_col = p.out.column - "func".length()
            p.signature(x.type)
            p.func_body(p.distance_from(x.type.pos(), start_col), BLANK, x.body)
        }
        &ast::ParenExpr as x => {
            {
                let (_, has_parens) = try_as<&ast::ParenExpr>(x.x)
                if has_parens {
                    p.expr0(x.x, depth)
                } else {
                    p.print(token::LPAREN)
                    p.expr0(x.x, reduce_depth(depth))
                    p.set_pos(x.rparen)
                    p.print(token::RPAREN)
                }
            }
        }
        &ast::SelectorExpr as x => {
            p.selector_expr(x, depth, false)
        }
        &ast::TypeAssertExpr as x => {
            p.expr1(x.x, token::HIGHEST_PREC, depth)
            p.print(token::PERIOD)
            p.set_pos(x.lparen)
            p.print(token::LPAREN)
            if x.type != nil {
                p.expr(x.type)
            } else {
                p.print(token::TYPE)
            }
            p.set_pos(x.rparen)
            p.print(token::RPAREN)
        }
        &ast::IndexExpr as x => {
            p.expr1(x.x, token::HIGHEST_PREC, 1)
            p.set_pos(x.lbrack)
            p.print(token::LBRACK)
            p.expr0(x.index, depth + 1)
            p.set_pos(x.rbrack)
            p.print(token::RBRACK)
        }
        &ast::IndexListExpr as x => {
            p.expr1(x.x, token::HIGHEST_PREC, 1)
            p.set_pos(x.lbrack)
            p.print(token::LBRACK)
            p.expr_list(x.lbrack, x.indices, depth + 1, COMMA_TERM, x.rbrack, false)
            p.set_pos(x.rbrack)
            p.print(token::RBRACK)
        }
        &ast::SliceExpr as x => {
            p.expr1(x.x, token::HIGHEST_PREC, 1)
            p.set_pos(x.lbrack)
            p.print(token::LBRACK)
            let mutable indices: [ast::Expr] = [x.low, x.high]
            if x.max != nil {
                indices = indices.appending(x.max)
            }
            let mutable needs_blanks: boolean = false
            if depth <= 1 {
                let mutable index_count: integer = 0
                let mutable has_binaries: boolean = false
                for x in indices {
                    if x != nil {
                        index_count += 1
                        if is_binary(x) {
                            has_binaries = true
                        }
                    }
                }
                if index_count > 1 and has_binaries {
                    needs_blanks = true
                }
            }
            for (i, x) in indices {
                if i > 0 {
                    if indices[i - 1] != nil and needs_blanks {
                        p.print(BLANK)
                    }
                    p.print(token::COLON)
                    if x != nil and needs_blanks {
                        p.print(BLANK)
                    }
                }
                if x != nil {
                    p.expr0(x, depth + 1)
                }
            }
            p.set_pos(x.rbrack)
            p.print(token::RBRACK)
        }
        &ast::CallExpr as x => {
            if x.args.length() > 1 {
                depth += 1
            }
            let mutable paren = false
            when x.fun is {
                &ast::FuncType => {
                    paren = true
                }
                &ast::ChanType as t => {
                    paren = t.dir == ast::RECV
                }
            }
            if paren {
                p.print(token::LPAREN)
            }
            let was_indented = p.possible_selector_expr(x.fun, token::HIGHEST_PREC, depth)
            if paren {
                p.print(token::RPAREN)
            }
            p.set_pos(x.lparen)
            p.print(token::LPAREN)
            if x.ellipsis.is_valid() {
                p.expr_list(x.lparen, x.args, depth, 0, x.ellipsis, false)
                p.set_pos(x.ellipsis)
                p.print(token::ELLIPSIS)
                if x.rparen.is_valid() and p.line_for(x.ellipsis) < p.line_for(x.rparen) {
                    p.print(token::COMMA, FORMFEED)
                }
            } else {
                p.expr_list(x.lparen, x.args, depth, COMMA_TERM, x.rparen, false)
            }
            p.set_pos(x.rparen)
            p.print(token::RPAREN)
            if was_indented {
                p.print(UNINDENT)
            }
        }
        &ast::CompositeLit as x => {
            if x.type != nil {
                p.expr1(x.type, token::HIGHEST_PREC, depth)
            }
            p.level += 1
            p.set_pos(x.lbrace)
            p.print(token::LBRACE)
            p.expr_list(x.lbrace, x.elts, 1, COMMA_TERM, x.rbrace, x.incomplete)
            let mutable mode = NO_EXTRA_LINEBREAK
            if x.elts.length() > 0 {
                mode |= NO_EXTRA_BLANK
            }
            p.print(INDENT, UNINDENT, mode)
            p.set_pos(x.rbrace)
            p.print(token::RBRACE, mode)
            p.level -= 1
        }
        &ast::Ellipsis as x => {
            p.print(token::ELLIPSIS)
            if x.elt != nil {
                p.expr(x.elt)
            }
        }
        &ast::ArrayType as x => {
            p.print(token::LBRACK)
            if x.len != nil {
                p.expr(x.len)
            }
            p.print(token::RBRACK)
            p.expr(x.elt)
        }
        &ast::StructType as x => {
            p.print(token::STRUCT)
            p.field_list(x.fields, true, x.incomplete)
        }
        &ast::FuncType as x => {
            p.print(token::FUNC)
            p.signature(x)
        }
        &ast::InterfaceType as x => {
            p.print(token::INTERFACE)
            p.field_list(x.methods, false, x.incomplete)
        }
        &ast::MapType as x => {
            p.print(token::MAP, token::LBRACK)
            p.expr(x.key)
            p.print(token::RBRACK)
            p.expr(x.value)
        }
        &ast::ChanType as x => {
            when x.dir is {
                (ast::SEND | ast::RECV) => {
                    p.print(token::CHAN)
                }
                ast::RECV => {
                    p.print(token::ARROW, token::CHAN)
                }
                ast::SEND => {
                    p.print(token::CHAN)
                    p.set_pos(x.arrow)
                    p.print(token::ARROW)
                }
            }
            p.print(BLANK)
            p.expr(x.value)
        }
        _ => {
            panic("unreachable")
        }
    }
}

// normalized_number rewrites base prefixes and exponents
// of numbers to use lower-case letters (0X123 to 0x123 and 1.2E3 to 1.2e3),
// and removes leading 0's from integer imaginary literals (0765i to 765i).
// It leaves hexadecimal digits alone.
// normalizedNumber doesn't modify the ast.BasicLit value lit points to.
// If lit is not a number or a number in canonical format already,
// lit is returned as is. Otherwise a new ast.BasicLit is created.
function normalized_number(lit: &ast::BasicLit) -> &ast::BasicLit {
    if lit.kind != token::INT and lit.kind != token::FLOAT and lit.kind != token::IMAG {
        return lit
    }
    if lit.value.length() < 2 {
        return lit
    }
    let mutable x = lit.value
    when x[..<2] is {
        "0X" => {
            x = "0x" + x[2..]
            {
                let i = strings::last_index_byte(x, 'P')
                if i >= 0 {
                    x = x[..<i] + "p" + x[i + 1..]
                }
            }
        }
        "0x" => {
            let i = strings::last_index_byte(x, 'P')
            if i == -1 {
                return lit
            }
            x = x[..<i] + "p" + x[i + 1..]
        }
        "0O" => {
            x = "0o" + x[2..]
        }
        "0o" => {
            return lit
        }
        "0B" => {
            x = "0b" + x[2..]
        }
        "0b" => {
            return lit
        }
        _ => {
            {
                let i = strings::last_index_byte(x, 'E')
                if i >= 0 {
                    x = x[..<i] + "e" + x[i + 1..]
                    break
                }
            }
            if x[x.length() - 1] == 'i' and not strings::contains_any(x, ".e") {
                x = strings::trim_left(x, "0_")
                if x == "i" {
                    x = "0i"
                }
            }
        }
    }
    return &ast::BasicLit { value_pos: lit.value_pos, kind: lit.kind, value: x }
}

function (mutable p: &Printer).possible_selector_expr(expr: ast::Expr, prec1: integer, depth: integer) -> boolean {
    {
        let (x, ok) = try_as<&ast::SelectorExpr>(expr)
        if ok {
            return p.selector_expr(x, depth, true)
        }
    }
    p.expr1(expr, prec1, depth)
    return false
}

// Printer.selector_expr handles an *ast.SelectorExpr node and reports whether x spans
// multiple lines.
function (mutable p: &Printer).selector_expr(mutable x: &ast::SelectorExpr, depth: integer, is_method: boolean) -> boolean {
    p.expr1(x.x, token::HIGHEST_PREC, depth)
    p.print(token::PERIOD)
    {
        let line = p.line_for(x.sel.pos())
        if p.pos.is_valid() and p.pos.line < line {
            p.print(INDENT, NEWLINE)
            p.set_pos(x.sel.pos())
            p.print(x.sel)
            if not is_method {
                p.print(UNINDENT)
            }
            return true
        }
    }
    p.set_pos(x.sel.pos())
    p.print(x.sel)
    return false
}

function (mutable p: &Printer).expr0(x: ast::Expr, depth: integer) {
    p.expr1(x, token::LOWEST_PREC, depth)
}

function (mutable p: &Printer).expr(x: ast::Expr) {
    const DEPTH = 1
    p.expr1(x, token::LOWEST_PREC, DEPTH)
}

// Print the statement list indented, but without a newline after the last statement.
// Extra line breaks between statements in the source are respected but at most one
// empty line is printed between statements.
function (mutable p: &Printer).stmt_list(list: [ast::Stmt], nindent: integer, next_is_r_brace: boolean) {
    if nindent > 0 {
        p.print(INDENT)
    }
    let mutable line: integer = 0
    let mutable i = 0
    for s in list {
        {
            let (_, is_empty) = try_as<&ast::EmptyStmt>(s)
            if not is_empty {
                if p.output.length() > 0 {
                    p.linebreak(p.line_for(s.pos()), 1, IGNORE, i == 0 or nindent == 0 or p.lines_from(line) > 0)
                }
                p.record_line(&line)
                p.stmt(s, next_is_r_brace and i == list.length() - 1)
                {
                    let mutable t = s
                    loop {
                        let (lt, _) = try_as<&ast::LabeledStmt>(t)
                        if lt == nil {
                            break
                        }
                        line += 1
                        t = lt.stmt
                    }
                }
                i += 1
            }
        }
    }
    if nindent > 0 {
        p.print(UNINDENT)
    }
}

// Printer.block prints an *ast.BlockStmt; it always spans at least two lines.
function (mutable p: &Printer).block(b: &ast::BlockStmt, nindent: integer) {
    p.set_pos(b.lbrace)
    p.print(token::LBRACE)
    p.stmt_list(b.list, nindent, true)
    p.linebreak(p.line_for(b.rbrace), 1, IGNORE, true)
    p.set_pos(b.rbrace)
    p.print(token::RBRACE)
}

function is_type_name(x: ast::Expr) -> boolean {
    when x is {
        &ast::Ident => {
            return true
        }
        &ast::SelectorExpr as t => {
            return is_type_name(t.x)
        }
    }
    return false
}

function strip_parens(x: ast::Expr) -> ast::Expr {
    {
        let (px, mutable strip) = try_as<&ast::ParenExpr>(x)
        if strip {
            ast::inspect(px.x, function(node: ast::Node) -> boolean {
                when node is {
                    &ast::ParenExpr => {
                        return false
                    }
                    &ast::CompositeLit as x => {
                        if is_type_name(x.type) {
                            strip = false
                        }
                        return false
                    }
                }
                return true
            })
            if strip {
                return strip_parens(px.x)
            }
        }
    }
    return x
}

function strip_parens_always(x: ast::Expr) -> ast::Expr {
    {
        let (x, ok) = try_as<&ast::ParenExpr>(x)
        if ok {
            return strip_parens_always(x.x)
        }
    }
    return x
}

function (mutable p: &Printer).control_clause(is_for_stmt: boolean, init: ast::Stmt, expr: ast::Expr, post: ast::Stmt) {
    p.print(BLANK)
    let mutable needs_blank = false
    if init == nil and post == nil {
        if expr != nil {
            p.expr(strip_parens(expr))
            needs_blank = true
        }
    } else {
        if init != nil {
            p.stmt(init, false)
        }
        p.print(token::SEMICOLON, BLANK)
        if expr != nil {
            p.expr(strip_parens(expr))
            needs_blank = true
        }
        if is_for_stmt {
            p.print(token::SEMICOLON, BLANK)
            needs_blank = false
            if post != nil {
                p.stmt(post, false)
                needs_blank = true
            }
        }
    }
    if needs_blank {
        p.print(BLANK)
    }
}

// is_composite_lit_like reports whether x is a composite literal or an expression
// whose core is a composite literal (e.g. &T{...}), ignoring parentheses.
function is_composite_lit_like(x: ast::Expr) -> boolean {
    when strip_parens_always(x) is {
        &ast::CompositeLit => {
            return true
        }
        &ast::UnaryExpr as x => {
            let (_, ok) = try_as<&ast::CompositeLit>(strip_parens_always(x.x))
            return x.op == token::AND and ok
        }
    }
    return false
}

// Printer.indent_list reports whether an expression list would look better if it
// were indented wholesale (starting with the very first element, rather
// than starting at the first line break).
// Currently this function is only used to improve formatting of return
// statements.
function (mutable p: &Printer).indent_list(list: [ast::Expr]) -> boolean {
    if list.length() >= 2 {
        let b = p.line_for(list[0].pos())
        let e = p.line_for(list[list.length() - 1].end())
        if 0 < b and b < e {
            let mutable n = 0
            let mutable line = b
            for x in list {
                let xb = p.line_for(x.pos())
                let xe = p.line_for(x.end())
                if line < xb {
                    return true
                }
                if xb < xe and not is_composite_lit_like(x) {
                    n += 1
                }
                line = xe
            }
            return n > 1
        }
    }
    return false
}

function (mutable p: &Printer).stmt(stmt: ast::Stmt, next_is_r_brace: boolean) {
    p.set_pos(stmt.pos())
    when stmt is {
        &ast::BadStmt => {
            p.print("BadStmt")
        }
        &ast::DeclStmt as s => {
            p.decl(s.decl)
        }
        &ast::EmptyStmt => {
        }
        &ast::LabeledStmt as s => {
            p.print(UNINDENT)
            p.expr(s.label)
            p.set_pos(s.colon)
            p.print(token::COLON, INDENT)
            {
                let (mutable e, is_empty) = try_as<&ast::EmptyStmt>(s.stmt)
                if is_empty {
                    if not next_is_r_brace {
                        p.print(NEWLINE)
                        p.set_pos(e.pos())
                        p.print(token::SEMICOLON)
                        break
                    }
                } else {
                    p.linebreak(p.line_for(s.stmt.pos()), 1, IGNORE, true)
                }
            }
            p.stmt(s.stmt, next_is_r_brace)
        }
        &ast::ExprStmt as s => {
            const DEPTH = 1
            p.expr0(s.x, DEPTH)
        }
        &ast::SendStmt as s => {
            const DEPTH = 1
            p.expr0(s.chan, DEPTH)
            p.print(BLANK)
            p.set_pos(s.arrow)
            p.print(token::ARROW, BLANK)
            p.expr0(s.value, DEPTH)
        }
        &ast::IncDecStmt as s => {
            const DEPTH = 1
            p.expr0(s.x, DEPTH + 1)
            p.set_pos(s.tok_pos)
            p.print(s.tok)
        }
        &ast::AssignStmt as s => {
            let mutable depth = 1
            if s.lhs.length() > 1 and s.rhs.length() > 1 {
                depth += 1
            }
            p.expr_list(s.pos(), s.lhs, depth, 0, s.tok_pos, false)
            p.print(BLANK)
            p.set_pos(s.tok_pos)
            p.print(s.tok, BLANK)
            p.expr_list(s.tok_pos, s.rhs, depth, 0, token::NO_POS, false)
        }
        &ast::GoStmt as s => {
            p.print(token::GO, BLANK)
            p.expr(s.call)
        }
        &ast::DeferStmt as s => {
            p.print(token::DEFER, BLANK)
            p.expr(s.call)
        }
        &ast::ReturnStmt as s => {
            p.print(token::RETURN)
            if s.results != nil {
                p.print(BLANK)
                if p.indent_list(s.results) {
                    p.print(INDENT)
                    p.expr_list(token::NO_POS, s.results, 1, NO_INDENT, token::NO_POS, false)
                    p.print(UNINDENT)
                } else {
                    p.expr_list(token::NO_POS, s.results, 1, 0, token::NO_POS, false)
                }
            }
        }
        &ast::BranchStmt as s => {
            p.print(s.tok)
            if s.label != nil {
                p.print(BLANK)
                p.expr(s.label)
            }
        }
        &ast::BlockStmt as s => {
            p.block(s, 1)
        }
        &ast::IfStmt as s => {
            p.print(token::IF)
            p.control_clause(false, s.init, s.cond, nil)
            p.block(s.body, 1)
            if s.else != nil {
                p.print(BLANK, token::ELSE, BLANK)
                when s.else is {
                    &ast::BlockStmt | &ast::IfStmt => {
                        p.stmt(s.else, next_is_r_brace)
                    }
                    _ => {
                        p.print(token::LBRACE, INDENT, FORMFEED)
                        p.stmt(s.else, true)
                        p.print(UNINDENT, FORMFEED, token::RBRACE)
                    }
                }
            }
        }
        &ast::CaseClause as s => {
            if s.list != nil {
                p.print(token::CASE, BLANK)
                p.expr_list(s.pos(), s.list, 1, 0, s.colon, false)
            } else {
                p.print(token::DEFAULT)
            }
            p.set_pos(s.colon)
            p.print(token::COLON)
            p.stmt_list(s.body, 1, next_is_r_brace)
        }
        &ast::SwitchStmt as s => {
            p.print(token::SWITCH)
            p.control_clause(false, s.init, s.tag, nil)
            p.block(s.body, 0)
        }
        &ast::TypeSwitchStmt as s => {
            p.print(token::SWITCH)
            if s.init != nil {
                p.print(BLANK)
                p.stmt(s.init, false)
                p.print(token::SEMICOLON)
            }
            p.print(BLANK)
            p.stmt(s.assign, false)
            p.print(BLANK)
            p.block(s.body, 0)
        }
        &ast::CommClause as s => {
            if s.comm != nil {
                p.print(token::CASE, BLANK)
                p.stmt(s.comm, false)
            } else {
                p.print(token::DEFAULT)
            }
            p.set_pos(s.colon)
            p.print(token::COLON)
            p.stmt_list(s.body, 1, next_is_r_brace)
        }
        &ast::SelectStmt as s => {
            p.print(token::SELECT, BLANK)
            let body = s.body
            if body.list.length() == 0 and not p.comment_before(p.pos_for(body.rbrace)) {
                p.set_pos(body.lbrace)
                p.print(token::LBRACE)
                p.set_pos(body.rbrace)
                p.print(token::RBRACE)
            } else {
                p.block(body, 0)
            }
        }
        &ast::ForStmt as s => {
            p.print(token::FOR)
            p.control_clause(true, s.init, s.cond, s.post)
            p.block(s.body, 1)
        }
        &ast::RangeStmt as s => {
            p.print(token::FOR, BLANK)
            if s.key != nil {
                p.expr(s.key)
                if s.value != nil {
                    p.set_pos(s.value.pos())
                    p.print(token::COMMA, BLANK)
                    p.expr(s.value)
                }
                p.print(BLANK)
                p.set_pos(s.tok_pos)
                p.print(s.tok, BLANK)
            }
            p.print(token::RANGE, BLANK)
            p.expr(strip_parens(s.x))
            p.print(BLANK)
            p.block(s.body, 1)
        }
        _ => {
            panic("unreachable")
        }
    }
}

// The keepTypeColumn function determines if the type column of a series of
// consecutive const or var declarations must be kept, or if initialization
// values (V) can be placed in the type column (T) instead. The i'th entry
// in the result slice is true if the type column in spec[i] must be kept.
// For example, the declaration:
// const (
// foobar int = 42 // comment
// x          = 7  // comment
// foo
// bar = 991
// )
// leads to the type/values matrix below. A run of value columns (V) can
// be moved into the type column if there is no type for any of the values
// in that column (we only move entire columns so that they align properly).
// matrix        formatted     result
// matrix
// T  V    ->    T  V     ->   true      there is a T and so the type
// -  V          -  V          true      column must be kept
// -  -          -  -          false
// -  V          V  -          false     V is moved into T column
function keep_type_column(specs: [ast::Spec]) -> [boolean] {
    let mutable m = ([boolean])::with_length(specs.length())
    let populate = function(mutable i: integer, j: integer, keep_type: boolean) {
        if keep_type {
            while i < j {
                m[i] = true
                i += 1
            }
        }
    }
    let mutable i0 = -1
    let mutable keep_type: boolean = false
    for (i, s) in specs {
        let t = assert_as<&ast::ValueSpec>(s)
        if t.values != nil {
            if i0 < 0 {
                i0 = i
                keep_type = false
            }
        } else {
            if i0 >= 0 {
                populate(i0, i, keep_type)
                i0 = -1
            }
        }
        if t.type != nil {
            keep_type = true
        }
    }
    if i0 >= 0 {
        populate(i0, specs.length(), keep_type)
    }
    return m
}

function (mutable p: &Printer).value_spec(s: &ast::ValueSpec, keep_type: boolean) {
    p.set_comment(s.doc)
    p.ident_list(s.names, false)
    let mutable extra_tabs = 3
    if s.type != nil or keep_type {
        p.print(VTAB)
        extra_tabs -= 1
    }
    if s.type != nil {
        p.expr(s.type)
    }
    if s.values != nil {
        p.print(VTAB, token::ASSIGN, BLANK)
        p.expr_list(token::NO_POS, s.values, 1, 0, token::NO_POS, false)
        extra_tabs -= 1
    }
    if s.comment != nil {
        while extra_tabs > 0 {
            p.print(VTAB)
            extra_tabs -= 1
        }
        p.set_comment(s.comment)
    }
}

function sanitize_import_path(lit: &ast::BasicLit) -> &ast::BasicLit {
    if lit.kind != token::STRING {
        return lit
    }
    let (mutable s, err) = strconv::unquote(lit.value)
    if err != nil {
        return lit
    }
    if s == "" {
        return lit
    }
    const ILLEGAL_CHARS = "!\"#$%&'()*,:;<=>?[\\]^{|}" + "`\uFFFD"
    for r in s {
        if not unicode::is_graphic(r) or unicode::is_space(r) or strings::contains_rune(ILLEGAL_CHARS, r) {
            return lit
        }
    }
    s = strconv::quote(s)
    if s == lit.value {
        return lit
    }
    return &ast::BasicLit { value_pos: lit.value_pos, kind: token::STRING, value: s }
}

// The parameter n is the number of specs in the group. If doIndent is set,
// multi-line identifier lists in the spec are indented when the first
// linebreak is encountered.
function (mutable p: &Printer).spec(spec: ast::Spec, n: integer, do_indent: boolean) {
    when spec is {
        &ast::ImportSpec as s => {
            p.set_comment(s.doc)
            if s.name != nil {
                p.expr(s.name)
                p.print(BLANK)
            }
            p.expr(sanitize_import_path(s.path))
            p.set_comment(s.comment)
            p.set_pos(s.end_pos)
        }
        &ast::ValueSpec as s => {
            if n != 1 {
                p.internal_error("expected n = 1; got", n)
            }
            p.set_comment(s.doc)
            p.ident_list(s.names, do_indent)
            if s.type != nil {
                p.print(BLANK)
                p.expr(s.type)
            }
            if s.values != nil {
                p.print(BLANK, token::ASSIGN, BLANK)
                p.expr_list(token::NO_POS, s.values, 1, 0, token::NO_POS, false)
            }
            p.set_comment(s.comment)
        }
        &ast::TypeSpec as s => {
            p.set_comment(s.doc)
            p.expr(s.name)
            if s.type_params != nil {
                p.parameters(s.type_params, TYPE_T_PARAM)
            }
            if n == 1 {
                p.print(BLANK)
            } else {
                p.print(VTAB)
            }
            if s.assign.is_valid() {
                p.print(token::ASSIGN, BLANK)
            }
            p.expr(s.type)
            p.set_comment(s.comment)
        }
        _ => {
            panic("unreachable")
        }
    }
}

function (mutable p: &Printer).gen_decl(mutable d: &ast::GenDecl) {
    p.set_comment(d.doc)
    p.set_pos(d.pos())
    p.print(d.tok, BLANK)
    if d.lparen.is_valid() or d.specs.length() != 1 {
        p.set_pos(d.lparen)
        p.print(token::LPAREN)
        {
            let n = d.specs.length()
            if n > 0 {
                p.print(INDENT, FORMFEED)
                if n > 1 and (d.tok == token::CONST or d.tok == token::VAR) {
                    let keep_type = keep_type_column(d.specs)
                    let mutable line: integer = 0
                    for (i, s) in d.specs {
                        if i > 0 {
                            p.linebreak(p.line_for(s.pos()), 1, IGNORE, p.lines_from(line) > 0)
                        }
                        p.record_line(&line)
                        p.value_spec(assert_as<&ast::ValueSpec>(s), keep_type[i])
                    }
                } else {
                    let mutable line: integer = 0
                    for (i, s) in d.specs {
                        if i > 0 {
                            p.linebreak(p.line_for(s.pos()), 1, IGNORE, p.lines_from(line) > 0)
                        }
                        p.record_line(&line)
                        p.spec(s, n, false)
                    }
                }
                p.print(UNINDENT, FORMFEED)
            }
        }
        p.set_pos(d.rparen)
        p.print(token::RPAREN)
    } else if d.specs.length() > 0 {
        p.spec(d.specs[0], 1, true)
    }
}

// SizeCounter is an io.Writer which counts the number of bytes written,
// as well as whether a newline character was seen.
struct SizeCounter {
    has_newline: boolean,
    size: integer,
}

export function (mutable c: &SizeCounter).write(p: [byte]) -> (integer, Error) {
    if not c.has_newline {
        for b in p {
            if b == '\n' or b == '\f' {
                c.has_newline = true
                break
            }
        }
    }
    c.size += p.length()
    return (p.length(), nil)
}

// Printer.node_size determines the size of n in chars after formatting.
// The result is <= maxSize if the node fits on one line with at
// most maxSize chars and the formatted output doesn't contain
// any control chars. Otherwise, the result is > maxSize.
function (mutable p: &Printer).node_size(n: ast::Node, max_size: integer) -> integer {
    let mutable size: integer = 0
    {
        let (size, found) = p.node_sizes[n]
        if found {
            return size
        }
    }
    size = max_size + 1
    p.node_sizes[n] = size
    let mutable cfg = Config { mode: RAW_FORMAT }
    let mutable counter = SizeCounter {}
    {
        let err = cfg.fprint_inner(&counter, p.fset, n, p.node_sizes)
        if err != nil {
            return size
        }
    }
    if counter.size <= max_size and not counter.has_newline {
        size = counter.size
        p.node_sizes[n] = size
    }
    return size
}

// Printer.num_lines returns the number of lines spanned by node n in the original source.
function (mutable p: &Printer).num_lines(n: ast::Node) -> integer {
    {
        let from = n.pos()
        if from.is_valid() {
            {
                let to = n.end()
                if to.is_valid() {
                    return p.line_for(to) - p.line_for(from) + 1
                }
            }
        }
    }
    return INFINITY
}

// Printer.body_size is like nodeSize but it is specialized for *ast.BlockStmt's.
function (mutable p: &Printer).body_size(mutable b: &ast::BlockStmt, max_size: integer) -> integer {
    let pos1 = b.pos()
    let pos2 = b.rbrace
    if pos1.is_valid() and pos2.is_valid() and p.line_for(pos1) != p.line_for(pos2) {
        return max_size + 1
    }
    if b.list.length() > 5 {
        return max_size + 1
    }
    let mutable body_size = p.comment_size_before(p.pos_for(pos2))
    for (i, s) in b.list {
        if body_size > max_size {
            break
        }
        if i > 0 {
            body_size += 2
        }
        body_size += p.node_size(s, max_size)
    }
    return body_size
}

// Printer.func_body prints a function body following a function header of given headerSize.
// If the header's and block's size are "small enough" and the block is "simple enough",
// the block is printed on the current line, without line breaks, spaced from the header
// by sep. Otherwise the block's opening "{" is printed on the current line, followed by
// lines for the block's statements and its closing "}".
function (mutable p: &Printer).func_body(header_size: integer, sep: WhiteSpace, b: &ast::BlockStmt) {
    if b == nil {
        return
    }
    defer function(level: integer) {
        p.level = level
    }(p.level)
    p.level = 0
    const MAX_SIZE = 100
    if header_size + p.body_size(b, MAX_SIZE) <= MAX_SIZE {
        p.print(sep)
        p.set_pos(b.lbrace)
        p.print(token::LBRACE)
        if b.list.length() > 0 {
            p.print(BLANK)
            for (i, s) in b.list {
                if i > 0 {
                    p.print(token::SEMICOLON, BLANK)
                }
                p.stmt(s, i == b.list.length() - 1)
            }
            p.print(BLANK)
        }
        p.print(NO_EXTRA_LINEBREAK)
        p.set_pos(b.rbrace)
        p.print(token::RBRACE, NO_EXTRA_LINEBREAK)
        return
    }
    if sep != IGNORE {
        p.print(BLANK)
    }
    p.block(b, 1)
}

// Printer.distance_from returns the column difference between p.out (the current output
// position) and startOutCol. If the start position is on a different line from
// the current position (or either is unknown), the result is infinity.
function (mutable p: &Printer).distance_from(start_pos: token::Pos, start_out_col: integer) -> integer {
    if start_pos.is_valid() and p.pos.is_valid() and p.pos_for(start_pos).line == p.pos.line {
        return p.out.column - start_out_col
    }
    return INFINITY
}

function (mutable p: &Printer).func_decl(mutable d: &ast::FuncDecl) {
    p.set_comment(d.doc)
    p.set_pos(d.pos())
    p.print(token::FUNC, BLANK)
    let start_col = p.out.column - "func ".length()
    if d.recv != nil {
        p.parameters(d.recv, FUNC_PARAM)
        p.print(BLANK)
    }
    p.expr(d.name)
    p.signature(d.type)
    p.func_body(p.distance_from(d.pos(), start_col), VTAB, d.body)
}

function (mutable p: &Printer).decl(decl: ast::Decl) {
    when decl is {
        &ast::BadDecl as d => {
            p.set_pos(d.pos())
            p.print("BadDecl")
        }
        &ast::GenDecl as d => {
            p.gen_decl(d)
        }
        &ast::FuncDecl as d => {
            p.func_decl(d)
        }
        _ => {
            panic("unreachable")
        }
    }
}

function decl_token(decl: ast::Decl) -> token::Token {
    let mutable tok: token::Token = 0
    tok = token::ILLEGAL
    when decl is {
        &ast::GenDecl as d => {
            tok = d.tok
        }
        &ast::FuncDecl => {
            tok = token::FUNC
        }
    }
    return tok
}

function (mutable p: &Printer).decl_list(list: [ast::Decl]) {
    let mutable tok = token::ILLEGAL
    for d in list {
        let prev = tok
        tok = decl_token(d)
        if p.output.length() > 0 {
            let mutable min = 1
            if prev != tok or get_doc(d) != nil {
                min = 2
            }
            p.linebreak(p.line_for(d.pos()), min, IGNORE, tok == token::FUNC and p.num_lines(d) > 1)
        }
        p.decl(d)
    }
}

function (mutable p: &Printer).file(mutable src: &ast::File) {
    p.set_comment(src.doc)
    p.set_pos(src.pos())
    p.print(token::PACKAGE, BLANK)
    p.expr(src.name)
    p.decl_list(src.decls)
    p.print(NEWLINE)
}
