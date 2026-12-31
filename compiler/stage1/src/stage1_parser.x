// X stage1 self-hosting compiler: recursive-descent parser (module stage1_parser)
//
// A from-scratch X port of the core subset of compiler/lib/parser.ml.  It
// consumes the raw token stream from stage1_lexer, applies the stage1_layout
// pass (newline -> statement separator, `;`, brace/paren rules) and builds
// Stage1AstProgram values from stage1_ast.
//
// Public API:
//   stage1_parser_parse(source) -> Result<Stage1AstProgram, Stage1ParseError>
//   stage1_parser_parse_program_tokens(tokens) -> Stage1AstProgram
//
// Errors carry 1-based line and UTF-8 byte column (plus scalar offset) of the
// offending token and a stage0-style diagnostic message such as:
//   expected keyword `then` here, but found `{`
//
// Inline `asm(...)` / `naked_asm(...)` expressions and top-level `asm`
// declarations are parsed into the same shapes as OCaml parser.ml; string
// interpolation is parsed by recursively lexing/laying-out the fragment and
// offsetting its token positions.

module stage1_parser

import errors
import stage1_token
import stage1_lexer
import stage1_layout
import stage1_ast

record Stage1ParseError {
    message: string,
    line: integer,
    column: integer,
    offset: integer,
}

record Stage1ParserState {
    tokens: [Stage1Token],
    index: integer,
    stop_is: boolean,
}

record Stage1ParserTopDecl {
    decl: Stage1AstDecl,
    exported_name: Option<string>,
}

// ---------------------------------------------------------------- state and token helpers

function stage1_parser_fail_token(t: Stage1Token, message: string) {
    throw Stage1ParseError(message: message, line: t.line, column: t.column, offset: t.offset)
}

function stage1_parser_fail(p: Stage1ParserState, message: string) {
    stage1_parser_fail_token(stage1_parser_peek(p), message)
}

function stage1_parser_peek(p: Stage1ParserState) -> Stage1Token {
    let count = p.tokens.length()
    if count <= 0 then {
        return Stage1Token(kind: Stage1TokenKind.eof, line: 1, column: 1, offset: 0)
    }
    if p.index >= count then {
        return p.tokens[count - 1]
    }
    return p.tokens[p.index]
}

function stage1_parser_peek_n(p: Stage1ParserState, n: integer) -> Stage1Token {
    let count = p.tokens.length()
    if count <= 0 then {
        return Stage1Token(kind: Stage1TokenKind.eof, line: 1, column: 1, offset: 0)
    }
    let j = p.index + n
    if j < count then {
        return p.tokens[j]
    }
    return p.tokens[count - 1]
}

function stage1_parser_advance(mutable p: Stage1ParserState) -> Stage1Token {
    let t = stage1_parser_peek(p)
    let count = p.tokens.length()
    if p.index < count - 1 then {
        p.index += 1
    }
    return t
}

function stage1_parser_token_is_op(t: Stage1Token, text: string) -> boolean {
    when t.kind is {
        Stage1TokenKind.operator(op) => { return op == text }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_kw(t: Stage1Token, word: string) -> boolean {
    when t.kind is {
        Stage1TokenKind.keyword(kw) => { return kw == word }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_ident(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.identifier(name: _) => { return true }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_sep(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.statement_separator => { return true }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_eof(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.eof => { return true }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_underscore(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.underscore => { return true }
        _ => { }
    }
    return false
}

function stage1_parser_token_ident_name(t: Stage1Token) -> Option<string> {
    when t.kind is {
        Stage1TokenKind.identifier(name: n) => { return Option.some(value: n) }
        _ => { }
    }
    return Option.none
}

function stage1_parser_token_member_name(t: Stage1Token) -> Option<string> {
    when t.kind is {
        Stage1TokenKind.identifier(name: n) => { return Option.some(value: n) }
        Stage1TokenKind.keyword(name: n) => { return Option.some(value: n) }
        _ => { }
    }
    return Option.none
}

function stage1_parser_peek_operator(p: Stage1ParserState) -> Option<string> {
    when stage1_parser_peek(p).kind is {
        Stage1TokenKind.operator(text: op) => { return Option.some(value: op) }
        _ => { }
    }
    return Option.none
}

function stage1_parser_token_literal_start(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.integer_literal(value: _) => { return true }
        Stage1TokenKind.float_literal(value: _) => { return true }
        Stage1TokenKind.character_literal(value: _) => { return true }
        Stage1TokenKind.string_literal(fragments: _) => { return true }
        Stage1TokenKind.raw_string_literal(value: _) => { return true }
        Stage1TokenKind.keyword(name: n) => {
            if n == "true" or n == "false" or n == "none" then { return true }
        }
        _ => { }
    }
    return false
}

function stage1_parser_token_is_loop_keyword(t: Stage1Token) -> boolean {
    when t.kind is {
        Stage1TokenKind.keyword(name: n) => {
            if n == "while" or n == "loop" or n == "for" then { return true }
        }
        _ => { }
    }
    return false
}

function stage1_parser_is_op(p: Stage1ParserState, text: string) -> boolean {
    return stage1_parser_token_is_op(stage1_parser_peek(p), text)
}

function stage1_parser_is_kw(p: Stage1ParserState, word: string) -> boolean {
    return stage1_parser_token_is_kw(stage1_parser_peek(p), word)
}

function stage1_parser_is_ident(p: Stage1ParserState) -> boolean {
    return stage1_parser_token_is_ident(stage1_parser_peek(p))
}

function stage1_parser_is_sep(p: Stage1ParserState) -> boolean {
    return stage1_parser_token_is_sep(stage1_parser_peek(p))
}

function stage1_parser_is_eof(p: Stage1ParserState) -> boolean {
    return stage1_parser_token_is_eof(stage1_parser_peek(p))
}

function stage1_parser_unexpected(p: Stage1ParserState, expected: string) {
    let t = stage1_parser_peek(p)
    stage1_parser_fail_token(t,
        "expected " + expected + " here, but found " + stage1_token_describe(t))
}

function stage1_parser_expect_op(mutable p: Stage1ParserState, text: string) {
    if stage1_parser_is_op(p, text) then {
        stage1_parser_advance(p)
    } else {
        stage1_parser_unexpected(p, "`" + text + "`")
    }
}

function stage1_parser_expect_kw(mutable p: Stage1ParserState, word: string) {
    if stage1_parser_is_kw(p, word) then {
        stage1_parser_advance(p)
    } else {
        stage1_parser_unexpected(p, "keyword `" + word + "`")
    }
}

function stage1_parser_expect_ident(mutable p: Stage1ParserState) -> string {
    when stage1_parser_peek(p).kind is {
        Stage1TokenKind.identifier(name: n) => {
            stage1_parser_advance(p)
            return n
        }
        _ => { }
    }
    stage1_parser_unexpected(p, "an identifier")
    return ""
}

function stage1_parser_expect_member_name(mutable p: Stage1ParserState) -> string {
    when stage1_parser_peek(p).kind is {
        Stage1TokenKind.identifier(name: n) => {
            stage1_parser_advance(p)
            return n
        }
        Stage1TokenKind.keyword(name: n) => {
            stage1_parser_advance(p)
            return n
        }
        _ => { }
    }
    stage1_parser_unexpected(p, "a member name")
    return ""
}

function stage1_parser_accept_op(mutable p: Stage1ParserState, text: string) -> boolean {
    if stage1_parser_is_op(p, text) then {
        stage1_parser_advance(p)
        return true
    }
    return false
}

function stage1_parser_accept_kw(mutable p: Stage1ParserState, word: string) -> boolean {
    if stage1_parser_is_kw(p, word) then {
        stage1_parser_advance(p)
        return true
    }
    return false
}

function stage1_parser_skip_seps(mutable p: Stage1ParserState) -> integer {
    let mutable n = 0
    while stage1_parser_token_is_sep(stage1_parser_peek(p)) {
        stage1_parser_advance(p)
        n += 1
    }
    return n
}

function stage1_parser_skip_seps_and_commas(mutable p: Stage1ParserState) {
    let mutable running = true
    while running {
        if stage1_parser_token_is_sep(stage1_parser_peek(p)) or stage1_parser_is_op(p, ",") then {
            stage1_parser_advance(p)
        } else {
            running = false
        }
    }
}

function stage1_parser_require_sep(mutable p: Stage1ParserState, what: string) {
    if stage1_parser_token_is_sep(stage1_parser_peek(p)) then {
        stage1_parser_skip_seps(p)
    } else if stage1_parser_token_is_eof(stage1_parser_peek(p)) then {
        // EOF acts as an implicit trailing separator.
    } else if stage1_parser_is_op(p, "}}") then {
        // `}` closes the enclosing block or declaration.
    } else {
        stage1_parser_unexpected(p, "a new line or `;` after " + what)
    }
}

function stage1_parser_pos_of_token(t: Stage1Token) -> Stage1AstPos {
    return stage1_ast_pos(t.line, t.column)
}

function stage1_parser_expect_gt(mutable p: Stage1ParserState) {
    if stage1_parser_is_op(p, ">") then {
        stage1_parser_advance(p)
    } else if stage1_parser_is_op(p, ">>") then {
        // Split `>>` by leaving one `>` in place for the enclosing type list.
        let t = stage1_parser_peek(p)
        p.tokens[p.index] = Stage1Token(
            kind: Stage1TokenKind.operator(text: ">"),
            line: t.line, column: t.column, offset: t.offset)
    } else if stage1_parser_is_op(p, ">=") then {
        stage1_parser_fail(p, "expected `>` to close the type arguments, found `>=`")
    } else {
        stage1_parser_unexpected(p, "`>` to close type arguments")
    }
}

// ---------------------------------------------------------------- string interpolation

function stage1_parser_adjusted_line(tok_line: integer, base_line: integer) -> integer {
    if tok_line == 1 then {
        return base_line
    }
    return base_line + tok_line - 1
}

function stage1_parser_adjusted_column(tok_line: integer, tok_column: integer, base_column: integer) -> integer {
    if tok_line == 1 then {
        return base_column + tok_column - 1
    }
    return tok_column
}

function stage1_parser_adjust_tokens(tokens: [Stage1Token], base_line: integer, base_column: integer, base_offset: integer) -> [Stage1Token] {
    let mutable out: [Stage1Token] = []
    let mutable i = 0
    while i < tokens.length() {
        let tok = tokens[i]
        let new_line = stage1_parser_adjusted_line(tok.line, base_line)
        let new_col = stage1_parser_adjusted_column(tok.line, tok.column, base_column)
        out.push(Stage1Token(kind: tok.kind, line: new_line, column: new_col, offset: base_offset + tok.offset))
        i += 1
    }
    return out
}

function stage1_parser_parse_interpolation(source: string, base_line: integer, base_column: integer, base_offset: integer) -> Stage1AstExpr {
    when stage1_lexer_tokenize(source) is {
        Result.ok(value: raw) => {
            let laid = stage1_layout_apply_layout(raw)
            let adjusted = stage1_parser_adjust_tokens(laid, base_line, base_column, base_offset)
            let mutable sub = Stage1ParserState(tokens: adjusted, index: 0, stop_is: false)
            stage1_parser_skip_seps(sub)
            let expr = stage1_parser_parse_expr(sub)
            stage1_parser_skip_seps(sub)
            if not stage1_parser_is_eof(sub) then {
                stage1_parser_unexpected(sub, "the end of the interpolated expression")
            }
            return expr
        }
        Result.error(problem: e) => {
            let new_line = stage1_parser_adjusted_line(e.line, base_line)
            let new_col = stage1_parser_adjusted_column(e.line, e.column, base_column)
            throw Stage1ParseError(
                message: e.message,
                line: new_line,
                column: new_col,
                offset: base_offset + e.offset)
        }
    }
    throw Stage1ParseError(message: "unreachable", line: base_line, column: base_column, offset: base_offset)
}

function stage1_parser_parse_string_frags(fragments: [Stage1StringFragment]) -> [Stage1AstStrFrag] {
    let mutable out: [Stage1AstStrFrag] = []
    let mutable i = 0
    while i < fragments.length() {
        when fragments[i] is {
            Stage1StringFragment.literal(text: text) => {
                out.push(Stage1AstStrFrag.str_lit(text: text))
            }
            Stage1StringFragment.interpolation(source: src, line: ln, column: col, offset: off) => {
                let expr = stage1_parser_parse_interpolation(src, ln, col, off)
                out.push(Stage1AstStrFrag.str_interp(expr: expr))
            }
        }
        i += 1
    }
    return out
}

function stage1_parser_parse_literal_token(t: Stage1Token) -> Stage1AstLiteral {
    when t.kind is {
        Stage1TokenKind.integer_literal(value: v) => {
            return Stage1AstLiteral.int_lit(value: v)
        }
        Stage1TokenKind.float_literal(value: v) => {
            return Stage1AstLiteral.float_lit(value: v)
        }
        Stage1TokenKind.character_literal(value: c) => {
            return Stage1AstLiteral.char_lit(value: c)
        }
        Stage1TokenKind.string_literal(fragments: fs) => {
            return Stage1AstLiteral.string_lit(fragments: stage1_parser_parse_string_frags(fs))
        }
        Stage1TokenKind.raw_string_literal(value: s) => {
            return Stage1AstLiteral.raw_string_lit(value: s)
        }
        Stage1TokenKind.keyword(name: k) => {
            if k == "true" then {
                return Stage1AstLiteral.bool_lit(value: true)
            }
            if k == "false" then {
                return Stage1AstLiteral.bool_lit(value: false)
            }
            if k == "none" then {
                return Stage1AstLiteral.none_lit
            }
        }
        _ => { }
    }
    throw Stage1ParseError(message: "expected a literal", line: t.line, column: t.column, offset: t.offset)
}

// ---------------------------------------------------------------- type expressions

function stage1_parser_is_basic_type(name: string) -> boolean {
    return name == "integer" or name == "float" or name == "boolean" or name == "character" or name == "string" or name == "unit"
}

function stage1_parser_parse_array_length(mutable p: Stage1ParserState) -> integer {
    when stage1_parser_peek(p).kind is {
        Stage1TokenKind.integer_literal(value: v) => {
            if v >= 0 then {
                stage1_parser_advance(p)
                return v
            }
        }
        _ => { }
    }
    stage1_parser_unexpected(p, "an integer array length")
    return 0
}

function stage1_parser_parse_type(mutable p: Stage1ParserState) -> Stage1AstTyp {
    let first = stage1_parser_parse_primary_type(p)
    let mutable items: [Stage1AstTyp] = [first]
    while stage1_parser_accept_op(p, "|") {
        items.push(stage1_parser_parse_primary_type(p))
    }
    if items.length() == 1 then {
        return items[0]
    }
    return Stage1AstTyp.union_of(items: items)
}

function stage1_parser_parse_type_list(mutable p: Stage1ParserState, closer: string) -> [Stage1AstTyp] {
    let mutable args: [Stage1AstTyp] = []
    if stage1_parser_is_op(p, closer) then {
        return args
    }
    let mutable running = true
    while running {
        args.push(stage1_parser_parse_type(p))
        if stage1_parser_accept_op(p, ",") then {
            if stage1_parser_is_op(p, closer) then {
                running = false
            }
        } else {
            running = false
        }
    }
    return args
}

function stage1_parser_parse_primary_type(mutable p: Stage1ParserState) -> Stage1AstTyp {
    if stage1_parser_is_kw(p, "function") then {
        stage1_parser_advance(p)
        stage1_parser_expect_op(p, "(")
        let args = stage1_parser_parse_type_list(p, ")")
        stage1_parser_expect_op(p, ")")
        let mutable ret: Stage1AstTyp = Stage1AstTyp.basic(name: "unit")
        if stage1_parser_accept_op(p, "->") then {
            ret = stage1_parser_parse_type(p)
        }
        return Stage1AstTyp.func_of(args: args, ret: ret)
    }
    if stage1_parser_is_op(p, "(") then {
        stage1_parser_advance(p)
        if stage1_parser_accept_op(p, ")") then {
            return Stage1AstTyp.basic(name: "unit")
        }
        let first = stage1_parser_parse_type(p)
        if stage1_parser_accept_op(p, ",") then {
            let mutable items: [Stage1AstTyp] = [first]
            let mutable running = true
            while running {
                if stage1_parser_is_op(p, ")") then {
                    running = false
                } else {
                    items.push(stage1_parser_parse_type(p))
                    if not stage1_parser_accept_op(p, ",") then {
                        running = false
                    }
                }
            }
            stage1_parser_expect_op(p, ")")
            return Stage1AstTyp.tuple_of(items: items)
        }
        stage1_parser_expect_op(p, ")")
        return first
    }
    if stage1_parser_is_op(p, "[") then {
        stage1_parser_advance(p)
        let elem = stage1_parser_parse_type(p)
        if stage1_parser_accept_op(p, ";") then {
            let length = stage1_parser_parse_array_length(p)
            stage1_parser_expect_op(p, "]")
            return Stage1AstTyp.array_of(elem: elem, length: length)
        }
        stage1_parser_expect_op(p, "]")
        return Stage1AstTyp.list_of(elem: elem)
    }
    if stage1_parser_is_op(p, "{{") then {
        stage1_parser_advance(p)
        let k = stage1_parser_parse_type(p)
        stage1_parser_expect_op(p, ":")
        let v = stage1_parser_parse_type(p)
        stage1_parser_expect_op(p, "}}")
        return Stage1AstTyp.map_of(key: k, value: v)
    }
    let mutable is_channel = false
    when stage1_parser_peek(p).kind is {
        Stage1TokenKind.identifier(name: n) => {
            if n == "Channel" and stage1_parser_token_is_op(stage1_parser_peek_n(p, 1), "<") then {
                is_channel = true
            }
        }
        _ => { }
    }
    if is_channel then {
        stage1_parser_advance(p)
        stage1_parser_expect_op(p, "<")
        let mutable dir: Option<string> = Option.none
        let a = stage1_parser_peek(p)
        let b = stage1_parser_peek_n(p, 1)
        let mutable has_dir = false
        when a.kind is {
            Stage1TokenKind.identifier(name: n) => {
                if (n == "send" or n == "receive") and stage1_parser_token_is_op(b, ":") then {
                    dir = Option.some(value: n)
                    has_dir = true
                }
            }
            _ => { }
        }
        if has_dir then {
            stage1_parser_advance(p)
            stage1_parser_advance(p)
        }
        let elem = stage1_parser_parse_type(p)
        stage1_parser_expect_gt(p)
        return Stage1AstTyp.channel_of(elem: elem, direction: dir)
    }
    if stage1_parser_is_kw(p, "any") then {
        stage1_parser_advance(p)
        return Stage1AstTyp.infer
    }
    let ident_opt = stage1_parser_token_ident_name(stage1_parser_peek(p))
    when ident_opt is {
        Option.some(value: base) => {
            stage1_parser_advance(p)
            let mutable out = new_string_builder()
            out.append(base)
            while stage1_parser_is_op(p, ".") {
                stage1_parser_advance(p)
                let seg = stage1_parser_expect_member_name(p)
                out.append_char('.')
                out.append(seg)
            }
            let full = out.to_string()
            let mutable args: [Stage1AstTyp] = []
            if stage1_parser_is_op(p, "<") then {
                stage1_parser_advance(p)
                args = stage1_parser_parse_type_list(p, ">")
                stage1_parser_expect_gt(p)
            }
            if stage1_parser_is_basic_type(base) and args.length() == 0 then {
                return Stage1AstTyp.basic(name: base)
            }
            return Stage1AstTyp.named(name: full, args: args)
        }
        Option.none => { }
    }
    stage1_parser_unexpected(p, "a type")
    return Stage1AstTyp.infer
}

function stage1_parser_parse_type_params(mutable p: Stage1ParserState) -> [string] {
    let mutable names: [string] = []
    if stage1_parser_accept_op(p, "<") then {
        let mutable running = true
        while running and not stage1_parser_is_op(p, ">") and not stage1_parser_is_op(p, ">>") {
            names.push(stage1_parser_expect_ident(p))
            if not stage1_parser_accept_op(p, ",") then {
                running = false
            }
        }
        stage1_parser_expect_gt(p)
    }
    return names
}

// Parses an optional `where T: Bound, U: Bound` clause and returns every
// constraint with the position of its parameter name (mirrors OCaml
// parser.ml `parse_where_clause`).
function stage1_parser_parse_where_clause(mutable p: Stage1ParserState) -> [Stage1AstWhereConstraint] {
    let mutable constraints: [Stage1AstWhereConstraint] = []
    if stage1_parser_accept_kw(p, "where") then {
        let mutable running = true
        while running {
            let cpos = stage1_parser_pos_of_token(stage1_parser_peek(p))
            let param = stage1_parser_expect_ident(p)
            stage1_parser_expect_op(p, ":")
            let bound = stage1_parser_parse_type(p)
            constraints.push(Stage1AstWhereConstraint(
                wc_param: param,
                wc_bound: bound,
                wc_pos: cpos))
            if stage1_parser_accept_op(p, ",") then {
                if stage1_parser_is_op(p, "{{") or stage1_parser_is_kw(p, "where") then {
                    running = false
                }
            } else {
                running = false
            }
        }
    }
    return constraints
}

// ---------------------------------------------------------------- expressions

function stage1_parser_make_binary(op: string, left: Stage1AstExpr, right: Stage1AstExpr) -> Stage1AstExpr {
    return Stage1AstExpr(
        desc: Stage1AstExprDesc.e_binary(op: op, left: left, right: right),
        pos: left.pos)
}

function stage1_parser_parse_expr(mutable p: Stage1ParserState) -> Stage1AstExpr {
    return stage1_parser_parse_or(p)
}

function stage1_parser_parse_or(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_and(p)
    while stage1_parser_accept_kw(p, "or") {
        let right = stage1_parser_parse_and(p)
        left = stage1_parser_make_binary("or", left, right)
    }
    return left
}

function stage1_parser_parse_and(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_not(p)
    while stage1_parser_accept_kw(p, "and") {
        let right = stage1_parser_parse_not(p)
        left = stage1_parser_make_binary("and", left, right)
    }
    return left
}

function stage1_parser_parse_not(mutable p: Stage1ParserState) -> Stage1AstExpr {
    if stage1_parser_is_kw(p, "not") then {
        let t = stage1_parser_advance(p)
        let operand = stage1_parser_parse_not(p)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_unary(op: "not", operand: operand),
            pos: stage1_parser_pos_of_token(t))
    }
    return stage1_parser_parse_comparison(p)
}

function stage1_parser_parse_comparison(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let left = stage1_parser_parse_range(p)
    if stage1_parser_is_kw(p, "is") and not p.stop_is then {
        stage1_parser_advance(p)
        let ty = stage1_parser_parse_type(p)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_is(value: left, ty: ty),
            pos: left.pos)
    }
    let t = stage1_parser_peek(p)
    let mutable cmp_op: Option<string> = Option.none
    when t.kind is {
        Stage1TokenKind.operator(text: text) => {
            if text == "==" or text == "!=" or text == "<" or text == "<=" or text == ">" or text == ">=" then {
                cmp_op = Option.some(value: text)
            }
        }
        _ => { }
    }
    when cmp_op is {
        Option.some(value: op) => {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_range(p)
            return stage1_parser_make_binary(op, left, right)
        }
        Option.none => { }
    }
    if stage1_parser_is_kw(p, "in") then {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_range(p)
        return stage1_parser_make_binary("in", left, right)
    }
    return left
}

function stage1_parser_parse_range(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let left = stage1_parser_parse_bitor(p)
    if stage1_parser_is_kw(p, "until") then {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_bitor(p)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_range(start: left, stop: right, inclusive: false),
            pos: left.pos)
    }
    if stage1_parser_is_kw(p, "through") then {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_bitor(p)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_range(start: left, stop: right, inclusive: true),
            pos: left.pos)
    }
    return left
}

function stage1_parser_parse_bitor(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_bitxor(p)
    while stage1_parser_is_op(p, "|") {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_bitxor(p)
        left = stage1_parser_make_binary("|", left, right)
    }
    return left
}

function stage1_parser_parse_bitxor(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_bitand(p)
    while stage1_parser_is_op(p, "^") {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_bitand(p)
        left = stage1_parser_make_binary("^", left, right)
    }
    return left
}

function stage1_parser_parse_bitand(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_shift(p)
    while stage1_parser_is_op(p, "&") {
        stage1_parser_advance(p)
        let right = stage1_parser_parse_shift(p)
        left = stage1_parser_make_binary("&", left, right)
    }
    return left
}

function stage1_parser_parse_shift(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_add(p)
    let mutable running = true
    while running {
        if stage1_parser_is_op(p, "<<") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_add(p)
            left = stage1_parser_make_binary("<<", left, right)
        } else if stage1_parser_is_op(p, ">>") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_add(p)
            left = stage1_parser_make_binary(">>", left, right)
        } else {
            running = false
        }
    }
    return left
}

function stage1_parser_parse_add(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_mul(p)
    let mutable running = true
    while running {
        if stage1_parser_is_op(p, "+") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_mul(p)
            left = stage1_parser_make_binary("+", left, right)
        } else if stage1_parser_is_op(p, "-") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_mul(p)
            left = stage1_parser_make_binary("-", left, right)
        } else {
            running = false
        }
    }
    return left
}

function stage1_parser_parse_mul(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable left = stage1_parser_parse_unary(p)
    let mutable running = true
    while running {
        if stage1_parser_is_op(p, "*") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_unary(p)
            left = stage1_parser_make_binary("*", left, right)
        } else if stage1_parser_is_op(p, "/") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_unary(p)
            left = stage1_parser_make_binary("/", left, right)
        } else if stage1_parser_is_op(p, "%") then {
            stage1_parser_advance(p)
            let right = stage1_parser_parse_unary(p)
            left = stage1_parser_make_binary("%", left, right)
        } else {
            running = false
        }
    }
    return left
}

function stage1_parser_parse_unary(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let op_opt = stage1_parser_peek_operator(p)
    when op_opt is {
        Option.some(value: op) => {
            if op == "-" or op == "+" or op == "~" then {
                let t = stage1_parser_advance(p)
                let operand = stage1_parser_parse_unary(p)
                return Stage1AstExpr(
                    desc: Stage1AstExprDesc.e_unary(op: op, operand: operand),
                    pos: stage1_parser_pos_of_token(t))
            }
        }
        Option.none => { }
    }
    return stage1_parser_parse_as(p)
}

function stage1_parser_parse_as(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable e = stage1_parser_parse_postfix(p)
    while stage1_parser_accept_kw(p, "as") {
        let ty = stage1_parser_parse_type(p)
        e = Stage1AstExpr(
            desc: Stage1AstExprDesc.e_as(value: e, ty: ty),
            pos: e.pos)
    }
    return e
}

function stage1_parser_parse_postfix(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let mutable e = stage1_parser_parse_primary(p)
    let mutable running = true
    while running {
        if stage1_parser_is_op(p, ".") then {
            stage1_parser_advance(p)
            let name = stage1_parser_expect_member_name(p)
            if stage1_parser_is_op(p, "(") then {
                let args = stage1_parser_parse_arg_list(p)
                e = Stage1AstExpr(
                    desc: Stage1AstExprDesc.e_method_call(receiver: e, name: name, args: args),
                    pos: e.pos)
            } else {
                e = Stage1AstExpr(
                    desc: Stage1AstExprDesc.e_member(receiver: e, name: name),
                    pos: e.pos)
            }
        } else if stage1_parser_is_op(p, "(") then {
            let args = stage1_parser_parse_arg_list(p)
            e = Stage1AstExpr(
                desc: Stage1AstExprDesc.e_call(callee: e, args: args),
                pos: e.pos)
        } else if stage1_parser_is_op(p, "[") then {
            stage1_parser_advance(p)
            e = stage1_parser_parse_index_or_slice(p, e)
        } else {
            running = false
        }
    }
    return e
}

function stage1_parser_parse_index_or_slice(mutable p: Stage1ParserState, target: Stage1AstExpr) -> Stage1AstExpr {
    if stage1_parser_is_op(p, ":") then {
        stage1_parser_advance(p)
        stage1_parser_expect_op(p, "]")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_slice(
                target: target,
                start_kind: Stage1AstSliceStart.slice_start_omitted,
                stop_kind: Stage1AstSliceStop.slice_stop_omitted),
            pos: target.pos)
    }
    if stage1_parser_is_kw(p, "from") then {
        stage1_parser_advance(p)
        let start_expr = stage1_parser_parse_bitor(p)
        let mutable stop: Stage1AstSliceStop = Stage1AstSliceStop.slice_stop_omitted
        if stage1_parser_accept_kw(p, "until") then {
            stop = Stage1AstSliceStop.slice_stop_until(value: stage1_parser_parse_bitor(p))
        } else if stage1_parser_accept_kw(p, "through") then {
            stop = Stage1AstSliceStop.slice_stop_through(value: stage1_parser_parse_bitor(p))
        }
        stage1_parser_expect_op(p, "]")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_slice(
                target: target,
                start_kind: Stage1AstSliceStart.slice_start_from(value: start_expr),
                stop_kind: stop),
            pos: target.pos)
    }
    if stage1_parser_is_kw(p, "until") then {
        stage1_parser_advance(p)
        let stop_expr = stage1_parser_parse_bitor(p)
        stage1_parser_expect_op(p, "]")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_slice(
                target: target,
                start_kind: Stage1AstSliceStart.slice_start_omitted,
                stop_kind: Stage1AstSliceStop.slice_stop_until(value: stop_expr)),
            pos: target.pos)
    }
    if stage1_parser_is_kw(p, "through") then {
        stage1_parser_advance(p)
        let stop_expr = stage1_parser_parse_bitor(p)
        stage1_parser_expect_op(p, "]")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_slice(
                target: target,
                start_kind: Stage1AstSliceStart.slice_start_omitted,
                stop_kind: Stage1AstSliceStop.slice_stop_through(value: stop_expr)),
            pos: target.pos)
    }
    let idx = stage1_parser_parse_bitor(p)
    stage1_parser_expect_op(p, "]")
    return Stage1AstExpr(
        desc: Stage1AstExprDesc.e_index(target: target, index: idx),
        pos: target.pos)
}

function stage1_parser_parse_arg_list(mutable p: Stage1ParserState) -> [Stage1AstCallArg] {
    stage1_parser_expect_op(p, "(")
    let mutable args: [Stage1AstCallArg] = []
    if not stage1_parser_is_op(p, ")") then {
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, ")") then {
                running = false
            } else {
                let mutable arg_name: Option<string> = Option.none
                let first = stage1_parser_peek(p)
                let second = stage1_parser_peek_n(p, 1)
                let label_opt = stage1_parser_token_member_name(first)
                when label_opt is {
                    Option.some(value: label) => {
                        if stage1_parser_token_is_op(second, ":") then {
                            arg_name = Option.some(value: label)
                            stage1_parser_advance(p)
                            stage1_parser_advance(p)
                        }
                    }
                    Option.none => { }
                }
                let value = stage1_parser_parse_expr(p)
                args.push(Stage1AstCallArg(arg_name: arg_name, arg_value: value))
                if stage1_parser_accept_op(p, ",") then {
                    if stage1_parser_is_op(p, ")") then {
                        running = false
                    }
                } else {
                    running = false
                }
            }
        }
    }
    stage1_parser_expect_op(p, ")")
    return args
}

// ---------------------------------------------------------------- inline asm

function stage1_parser_parse_asm_string(mutable p: Stage1ParserState) -> string {
    let t = stage1_parser_peek(p)
    when t.kind is {
        Stage1TokenKind.raw_string_literal(value: text) => {
            stage1_parser_advance(p)
            return text
        }
        Stage1TokenKind.string_literal(fragments: fs) => {
            stage1_parser_advance(p)
            let mutable out = new_string_builder()
            let mutable i = 0
            while i < fs.length() {
                when fs[i] is {
                    Stage1StringFragment.literal(text: part) => {
                        out.append(part)
                    }
                    Stage1StringFragment.interpolation(source: _s, line: _ln, column: _col, offset: _off) => {
                        stage1_parser_fail_token(t,
                            "an asm string literal cannot contain interpolation")
                    }
                }
                i += 1
            }
            return out.to_string()
        }
        _ => { }
    }
    stage1_parser_unexpected(p,
        "an assembly template string (backtick raw string or quoted string)")
    return ""
}

function stage1_parser_parse_asm_operands(mutable p: Stage1ParserState) -> [Stage1AstAsmOperand] {
    stage1_parser_expect_op(p, "[")
    let mutable ops: [Stage1AstAsmOperand] = []
    if not stage1_parser_is_op(p, "]") then {
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, "]") then {
                running = false
            } else {
                let opos = stage1_parser_pos_of_token(stage1_parser_peek(p))
                stage1_parser_expect_op(p, "[")
                let constraint_text = stage1_parser_parse_asm_string(p)
                stage1_parser_expect_op(p, ",")
                let value = stage1_parser_parse_expr(p)
                stage1_parser_expect_op(p, "]")
                ops.push(Stage1AstAsmOperand(
                    ao_constraint: constraint_text,
                    ao_expr: value,
                    ao_pos: opos))
                if stage1_parser_accept_op(p, ",") then {
                    if stage1_parser_is_op(p, "]") then {
                        running = false
                    }
                } else {
                    running = false
                }
            }
        }
    }
    stage1_parser_expect_op(p, "]")
    return ops
}

function stage1_parser_parse_asm_clobbers(mutable p: Stage1ParserState) -> [string] {
    stage1_parser_expect_op(p, "[")
    let mutable xs: [string] = []
    if not stage1_parser_is_op(p, "]") then {
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, "]") then {
                running = false
            } else {
                xs.push(stage1_parser_parse_asm_string(p))
                if stage1_parser_accept_op(p, ",") then {
                    if stage1_parser_is_op(p, "]") then {
                        running = false
                    }
                } else {
                    running = false
                }
            }
        }
    }
    stage1_parser_expect_op(p, "]")
    return xs
}

function stage1_parser_parse_inline_asm(
    mutable p: Stage1ParserState,
    is_naked: boolean,
    start_pos: Stage1AstPos) -> Stage1AstInlineAsm {
    stage1_parser_expect_op(p, "(")
    let template = stage1_parser_parse_asm_string(p)
    let mutable outputs: [Stage1AstAsmOperand] = []
    let mutable inputs: [Stage1AstAsmOperand] = []
    let mutable clobbers: [string] = []
    let mutable seen: [string] = []
    while stage1_parser_accept_op(p, ",") {
        if not stage1_parser_is_op(p, ")") then {
            let t = stage1_parser_peek(p)
            let second = stage1_parser_peek_n(p, 1)
            let mutable handled = false
            when t.kind is {
                Stage1TokenKind.identifier(name: name) => {
                    if stage1_parser_token_is_op(second, ":") and (name == "outputs" or name == "inputs" or name == "clobbers") then {
                        handled = true
                        stage1_parser_advance(p)
                        stage1_parser_advance(p)
                        let mutable duplicate = false
                        let mutable si = 0
                        while si < seen.length() {
                            if seen[si] == name then {
                                duplicate = true
                            }
                            si += 1
                        }
                        if duplicate then {
                            stage1_parser_fail(p,
                                "inline asm `" + name + "` is specified more than once")
                        }
                        seen.push(name)
                        if name == "outputs" then {
                            outputs = stage1_parser_parse_asm_operands(p)
                        } else if name == "inputs" then {
                            inputs = stage1_parser_parse_asm_operands(p)
                        } else {
                            clobbers = stage1_parser_parse_asm_clobbers(p)
                        }
                    }
                }
                _ => { }
            }
            if not handled then {
                stage1_parser_fail_token(t,
                    "expected `outputs:`, `inputs:`, or `clobbers:` in inline asm")
            }
        }
    }
    stage1_parser_expect_op(p, ")")
    return Stage1AstInlineAsm(
        ia_template: template,
        ia_outputs: outputs,
        ia_inputs: inputs,
        ia_clobbers: clobbers,
        ia_naked: is_naked,
        ia_pos: start_pos)
}

function stage1_parser_parse_primary(mutable p: Stage1ParserState) -> Stage1AstExpr {
    let t = stage1_parser_peek(p)
    if stage1_parser_token_literal_start(t) then {
        stage1_parser_advance(p)
        let lit = stage1_parser_parse_literal_token(t)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_lit(lit: lit),
            pos: stage1_parser_pos_of_token(t))
    }
    let mutable is_channel_new = false
    when t.kind is {
        Stage1TokenKind.identifier(name: n) => {
            if n == "Channel" and stage1_parser_token_is_op(stage1_parser_peek_n(p, 1), "<") then {
                is_channel_new = true
            }
        }
        _ => { }
    }
    if is_channel_new then {
        stage1_parser_advance(p)
        stage1_parser_expect_op(p, "<")
        let mutable dir: Option<string> = Option.none
        let a = stage1_parser_peek(p)
        let b = stage1_parser_peek_n(p, 1)
        let mutable has_dir = false
        when a.kind is {
            Stage1TokenKind.identifier(name: n) => {
                if (n == "send" or n == "receive") and stage1_parser_token_is_op(b, ":") then {
                    dir = Option.some(value: n)
                    has_dir = true
                }
            }
            _ => { }
        }
        if has_dir then {
            stage1_parser_advance(p)
            stage1_parser_advance(p)
        }
        let elem = stage1_parser_parse_type(p)
        stage1_parser_expect_gt(p)
        stage1_parser_expect_op(p, "(")
        stage1_parser_expect_op(p, ")")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_channel_new(elem: elem, direction: dir),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_ident(p) then {
        let name = stage1_parser_expect_ident(p)
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_var(name: name),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "self") then {
        stage1_parser_advance(p)
        return Stage1AstExpr(desc: Stage1AstExprDesc.e_self, pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_op(p, "(") then {
        stage1_parser_advance(p)
        if stage1_parser_accept_op(p, ")") then {
            return Stage1AstExpr(desc: Stage1AstExprDesc.e_unit, pos: stage1_parser_pos_of_token(t))
        }
        let saved_stop = p.stop_is
        p.stop_is = false
        let first = stage1_parser_parse_expr(p)
        p.stop_is = saved_stop
        if stage1_parser_accept_op(p, ",") then {
            if stage1_parser_is_op(p, ")") then {
                stage1_parser_fail(p, "a one-element tuple with a trailing comma is not part of X; use plain parentheses `(x)` for grouping")
            }
            let mutable items: [Stage1AstExpr] = [first]
            let mutable running = true
            while running {
                if stage1_parser_is_op(p, ")") then {
                    running = false
                } else {
                    items.push(stage1_parser_parse_expr(p))
                    if not stage1_parser_accept_op(p, ",") then {
                        running = false
                    }
                }
            }
            stage1_parser_expect_op(p, ")")
            return Stage1AstExpr(
                desc: Stage1AstExprDesc.e_tuple(items: items),
                pos: stage1_parser_pos_of_token(t))
        }
        stage1_parser_expect_op(p, ")")
        return first
    }
    if stage1_parser_is_op(p, "[") then {
        stage1_parser_advance(p)
        let mutable items: [Stage1AstExpr] = []
        if not stage1_parser_is_op(p, "]") then {
            let mutable running = true
            while running {
                if stage1_parser_is_op(p, "]") then {
                    running = false
                } else {
                    items.push(stage1_parser_parse_expr(p))
                    if stage1_parser_accept_op(p, ",") then {
                        if stage1_parser_is_op(p, "]") then {
                            running = false
                        }
                    } else {
                        running = false
                    }
                }
            }
        }
        stage1_parser_expect_op(p, "]")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_list(items: items),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_op(p, "{{") then {
        stage1_parser_advance(p)
        let mutable entries: [Stage1AstMapEntry] = []
        stage1_parser_skip_seps(p)
        if not stage1_parser_is_op(p, "}}") then {
            let mutable running = true
            while running {
                if stage1_parser_is_op(p, "}}") then {
                    running = false
                } else {
                    let k = stage1_parser_parse_expr(p)
                    stage1_parser_expect_op(p, ":")
                    let v = stage1_parser_parse_expr(p)
                    entries.push(Stage1AstMapEntry(map_key: k, map_value: v))
                    stage1_parser_skip_seps(p)
                    if stage1_parser_accept_op(p, ",") then {
                        stage1_parser_skip_seps(p)
                    } else {
                        running = false
                    }
                }
            }
        }
        stage1_parser_expect_op(p, "}}")
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_map(entries: entries),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "function") then {
        stage1_parser_advance(p)
        let no_type_params: [string] = []
        let fd = stage1_parser_parse_function_tail(
            p, "<anonymous>", no_type_params, false, false, false, stage1_parser_pos_of_token(t))
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_anon_func(value: fd),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "asm") or stage1_parser_is_kw(p, "naked_asm") then {
        let is_naked = stage1_parser_is_kw(p, "naked_asm")
        stage1_parser_advance(p)
        let ia = stage1_parser_parse_inline_asm(
            p, is_naked, stage1_parser_pos_of_token(t))
        return Stage1AstExpr(
            desc: Stage1AstExprDesc.e_inline_asm(value: ia),
            pos: stage1_parser_pos_of_token(t))
    }
    stage1_parser_unexpected(p, "an expression")
    return Stage1AstExpr(
        desc: Stage1AstExprDesc.e_unit,
        pos: stage1_parser_pos_of_token(t))
}

// ---------------------------------------------------------------- bindings and patterns

function stage1_parser_parse_binding(mutable p: Stage1ParserState) -> Stage1AstBinding {
    if stage1_parser_is_ident(p) then {
        let name = stage1_parser_expect_ident(p)
        return Stage1AstBinding.b_name(name: name)
    }
    if stage1_parser_token_is_underscore(stage1_parser_peek(p)) then {
        stage1_parser_advance(p)
        return Stage1AstBinding.b_wild
    }
    if stage1_parser_is_op(p, "(") then {
        stage1_parser_advance(p)
        if stage1_parser_accept_op(p, ")") then {
            stage1_parser_fail(p, "a tuple binding needs at least one name")
        }
        let first = stage1_parser_parse_binding(p)
        if not stage1_parser_accept_op(p, ",") then {
            stage1_parser_expect_op(p, ")")
            return first
        }
        let mutable items: [Stage1AstBinding] = [first]
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, ")") then {
                running = false
            } else {
                items.push(stage1_parser_parse_binding(p))
                if not stage1_parser_accept_op(p, ",") then {
                    running = false
                }
            }
        }
        stage1_parser_expect_op(p, ")")
        return Stage1AstBinding.b_tuple(items: items)
    }
    stage1_parser_unexpected(p, "a binding name")
    return Stage1AstBinding.b_wild
}

function stage1_parser_parse_pattern_args(mutable p: Stage1ParserState) -> [Stage1AstPatArg] {
    stage1_parser_expect_op(p, "(")
    let mutable args: [Stage1AstPatArg] = []
    if not stage1_parser_is_op(p, ")") then {
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, ")") then {
                running = false
            } else {
                let mutable pat_name: Option<string> = Option.none
                let first = stage1_parser_peek(p)
                let second = stage1_parser_peek_n(p, 1)
                let label_opt = stage1_parser_token_member_name(first)
                when label_opt is {
                    Option.some(value: label) => {
                        if stage1_parser_token_is_op(second, ":") then {
                            pat_name = Option.some(value: label)
                            stage1_parser_advance(p)
                            stage1_parser_advance(p)
                        }
                    }
                    Option.none => { }
                }
                let pat = stage1_parser_parse_pattern(p)
                args.push(Stage1AstPatArg(pat_name: pat_name, pat_value: pat))
                if stage1_parser_accept_op(p, ",") then {
                    if stage1_parser_is_op(p, ")") then {
                        running = false
                    }
                } else {
                    running = false
                }
            }
        }
    }
    stage1_parser_expect_op(p, ")")
    return args
}

function stage1_parser_parse_pattern(mutable p: Stage1ParserState) -> Stage1AstPattern {
    let t = stage1_parser_peek(p)
    if stage1_parser_token_is_underscore(t) then {
        stage1_parser_advance(p)
        return Stage1AstPattern.p_wild
    }
    if stage1_parser_token_literal_start(t) then {
        stage1_parser_advance(p)
        let lit = stage1_parser_parse_literal_token(t)
        return Stage1AstPattern.p_lit(lit: lit)
    }
    if stage1_parser_is_kw(p, "type") then {
        stage1_parser_advance(p)
        let ty = stage1_parser_parse_type(p)
        let mutable name_opt: Option<string> = Option.none
        if stage1_parser_accept_kw(p, "named") then {
            name_opt = Option.some(value: stage1_parser_expect_ident(p))
        }
        return Stage1AstPattern.p_type(ty: ty, name: name_opt)
    }
    if stage1_parser_is_op(p, "(") then {
        stage1_parser_advance(p)
        if stage1_parser_accept_op(p, ")") then {
            stage1_parser_fail(p, "an empty pattern `()` is not supported")
        }
        let first = stage1_parser_parse_pattern(p)
        let mutable items: [Stage1AstPattern] = [first]
        if not stage1_parser_accept_op(p, ",") then {
            stage1_parser_expect_op(p, ")")
            return first
        }
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, ")") then {
                running = false
            } else {
                items.push(stage1_parser_parse_pattern(p))
                if not stage1_parser_accept_op(p, ",") then {
                    running = false
                }
            }
        }
        stage1_parser_expect_op(p, ")")
        return Stage1AstPattern.p_tuple(items: items)
    }
    if stage1_parser_token_is_ident(t) then {
        let first = stage1_parser_expect_ident(p)
        if stage1_parser_is_op(p, ".") then {
            let mutable segs: [string] = [first]
            while stage1_parser_accept_op(p, ".") {
                segs.push(stage1_parser_expect_member_name(p))
            }
            let mutable args_opt: Option<[Stage1AstPatArg]> = Option.none
            if stage1_parser_is_op(p, "(") then {
                args_opt = Option.some(value: stage1_parser_parse_pattern_args(p))
            }
            return Stage1AstPattern.p_qual(segments: segs, args: args_opt)
        }
        if stage1_parser_is_op(p, "(") then {
            let args = stage1_parser_parse_pattern_args(p)
            let segs: [string] = [first]
            return Stage1AstPattern.p_qual(segments: segs, args: Option.some(value: args))
        }
        return Stage1AstPattern.p_var(name: first)
    }
    stage1_parser_unexpected(p, "a pattern")
    return Stage1AstPattern.p_wild
}

// ---------------------------------------------------------------- blocks and statements

function stage1_parser_parse_block(mutable p: Stage1ParserState) -> [Stage1AstStmt] {
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps(p)
    let mutable stmts: [Stage1AstStmt] = []
    let mutable running = true
    while running {
        if stage1_parser_accept_op(p, "}}") then {
            running = false
        } else if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this block is not closed; add `}}`")
        } else {
            let s = stage1_parser_parse_stmt(p)
            stmts.push(s)
            if stage1_parser_is_op(p, "}}") or stage1_parser_is_eof(p) then {
                // The next iteration closes the block or reports the error.
            } else {
                let n = stage1_parser_skip_seps(p)
                if n == 0 then {
                    stage1_parser_unexpected(p, "a new line, `;`, or `}}` after this statement")
                }
            }
        }
    }
    return stmts
}

function stage1_parser_assign_op(t: Stage1Token) -> Option<string> {
    when t.kind is {
        Stage1TokenKind.operator(text: op) => {
            if op == "=" or op == "+=" or op == "-=" or op == "*=" or op == "/=" or op == "%=" then {
                return Option.some(value: op)
            }
            if op == "&=" or op == "|=" or op == "^=" or op == "<<=" or op == ">>=" then {
                return Option.some(value: op)
            }
        }
        _ => { }
    }
    return Option.none
}

function stage1_parser_parse_expr_stmt(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    let e = stage1_parser_parse_expr(p)
    let op_opt = stage1_parser_assign_op(stage1_parser_peek(p))
    when op_opt is {
        Option.some(value: op) => {
            stage1_parser_advance(p)
            let value = stage1_parser_parse_expr(p)
            return Stage1AstStmt(
                desc: Stage1AstStmtDesc.s_assign(target: e, op: op, value: value),
                pos: stage1_parser_pos_of_token(t))
        }
        Option.none => { }
    }
    return Stage1AstStmt(
        desc: Stage1AstStmtDesc.s_expr(value: e),
        pos: stage1_parser_pos_of_token(t))
}

function stage1_parser_parse_if(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "if")
    let cond = stage1_parser_parse_expr(p)
    stage1_parser_expect_kw(p, "then")
    let then_block = stage1_parser_parse_block(p)
    let mutable else_block: Option<[Stage1AstStmt]> = Option.none
    if stage1_parser_accept_kw(p, "else") then {
        if stage1_parser_is_kw(p, "if") then {
            let nested = stage1_parser_parse_if(p)
            let items: [Stage1AstStmt] = [nested]
            else_block = Option.some(value: items)
        } else {
            else_block = Option.some(value: stage1_parser_parse_block(p))
        }
    }
    return Stage1AstStmt(
        desc: Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block),
        pos: stage1_parser_pos_of_token(t))
}

function stage1_parser_parse_when_stmt(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "when")
    let saved_stop = p.stop_is
    p.stop_is = true
    let subject = stage1_parser_parse_expr(p)
    p.stop_is = saved_stop
    stage1_parser_expect_kw(p, "is")
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps(p)
    let mutable arms: [Stage1AstWhenArm] = []
    let mutable running = true
    while running {
        if stage1_parser_accept_op(p, "}}") then {
            running = false
        } else if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this `when` block is not closed; add `}}`")
        } else {
            let arm_tok = stage1_parser_peek(p)
            let mutable patterns: [Stage1AstPattern] = [stage1_parser_parse_pattern(p)]
            let mutable pat_running = true
            while pat_running and stage1_parser_accept_op(p, ",") {
                if stage1_parser_is_kw(p, "if") or stage1_parser_is_op(p, "=>") then {
                    pat_running = false
                } else {
                    patterns.push(stage1_parser_parse_pattern(p))
                }
            }
            let mutable guard: Option<Stage1AstExpr> = Option.none
            if stage1_parser_accept_kw(p, "if") then {
                guard = Option.some(value: stage1_parser_parse_expr(p))
            }
            stage1_parser_expect_op(p, "=>")
            let body = stage1_parser_parse_block(p)
            arms.push(Stage1AstWhenArm(
                arm_patterns: patterns,
                arm_guard: guard,
                arm_body: body,
                arm_pos: stage1_parser_pos_of_token(arm_tok)))
            if stage1_parser_is_op(p, "}}") or stage1_parser_is_eof(p) then {
                // The next iteration closes the when block or reports the error.
            } else {
                let n = stage1_parser_skip_seps(p)
                if n == 0 then {
                    stage1_parser_unexpected(p, "a new line, `;`, or `}}` after this `when` branch")
                }
            }
        }
    }
    return Stage1AstStmt(
        desc: Stage1AstStmtDesc.s_when(subject: subject, arms: arms),
        pos: stage1_parser_pos_of_token(t))
}

function stage1_parser_parse_try_stmt(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "try")
    let body = stage1_parser_parse_block(p)
    let mutable catches: [Stage1AstCatchClause] = []
    let mutable finally_opt: Option<[Stage1AstStmt]> = Option.none
    let mutable running = true
    while running {
        if stage1_parser_is_kw(p, "catch") then {
            let cpos_tok = stage1_parser_peek(p)
            stage1_parser_advance(p)
            let mutable catch_name: Option<string> = Option.none
            let mutable catch_type: Option<Stage1AstTyp> = Option.none
            if not stage1_parser_is_op(p, "{{") then {
                if stage1_parser_is_ident(p) then {
                    catch_name = Option.some(value: stage1_parser_expect_ident(p))
                } else if stage1_parser_token_is_underscore(stage1_parser_peek(p)) then {
                    stage1_parser_advance(p)
                }
                if stage1_parser_accept_op(p, ":") then {
                    catch_type = Option.some(value: stage1_parser_parse_type(p))
                }
            }
            let cb = stage1_parser_parse_block(p)
            catches.push(Stage1AstCatchClause(
                catch_name: catch_name,
                catch_type: catch_type,
                catch_body: cb,
                catch_pos: stage1_parser_pos_of_token(cpos_tok)))
        } else if stage1_parser_is_kw(p, "finally") then {
            stage1_parser_advance(p)
            finally_opt = Option.some(value: stage1_parser_parse_block(p))
            running = false
        } else {
            running = false
        }
    }
    return Stage1AstStmt(
        desc: Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_opt),
        pos: stage1_parser_pos_of_token(t))
}

function stage1_parser_parse_wait_stmt(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "wait")
    stage1_parser_expect_kw(p, "for")
    stage1_parser_expect_kw(p, "any")
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps(p)
    let mutable clauses: [Stage1AstWaitClause] = []
    let mutable running = true
    while running {
        if stage1_parser_accept_op(p, "}}") then {
            running = false
        } else if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this `wait for any` block is not closed; add `}}`")
        } else {
            let cpos_tok = stage1_parser_peek(p)
            let mutable binding: Option<Stage1AstPattern> = Option.none
            if stage1_parser_accept_kw(p, "let") then {
                let pat = stage1_parser_parse_pattern(p)
                stage1_parser_expect_op(p, "=")
                binding = Option.some(value: pat)
            }
            let expr = stage1_parser_parse_expr(p)
            stage1_parser_expect_op(p, "=>")
            let body = stage1_parser_parse_block(p)
            clauses.push(Stage1AstWaitClause(
                wait_binding: binding,
                wait_expr: expr,
                wait_body: body,
                wait_pos: stage1_parser_pos_of_token(cpos_tok)))
            if stage1_parser_is_op(p, "}}") or stage1_parser_is_eof(p) then {
                // The next iteration closes the block or reports the error.
            } else {
                let n = stage1_parser_skip_seps(p)
                if n == 0 then {
                    stage1_parser_unexpected(p, "a new line, `;`, or `}}` after this wait clause")
                }
            }
        }
    }
    return Stage1AstStmt(
        desc: Stage1AstStmtDesc.s_wait_any(clauses: clauses),
        pos: stage1_parser_pos_of_token(t))
}

function stage1_parser_parse_stmt(mutable p: Stage1ParserState) -> Stage1AstStmt {
    let t = stage1_parser_peek(p)
    if stage1_parser_is_kw(p, "let") then {
        stage1_parser_advance(p)
        let is_mutable = stage1_parser_accept_kw(p, "mutable")
        let binding = stage1_parser_parse_binding(p)
        let mutable ty_opt: Option<Stage1AstTyp> = Option.none
        if stage1_parser_accept_op(p, ":") then {
            ty_opt = Option.some(value: stage1_parser_parse_type(p))
        }
        stage1_parser_expect_op(p, "=")
        let value = stage1_parser_parse_expr(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_let(is_mutable: is_mutable, binding: binding, ty: ty_opt, value: value),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "if") then {
        return stage1_parser_parse_if(p)
    }
    if stage1_parser_is_kw(p, "while") then {
        stage1_parser_advance(p)
        let cond = stage1_parser_parse_expr(p)
        let body = stage1_parser_parse_block(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_while(cond: cond, body: body),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "loop") then {
        stage1_parser_advance(p)
        let body = stage1_parser_parse_block(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_loop(body: body),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "for") then {
        stage1_parser_advance(p)
        let first = stage1_parser_parse_for_name(p)
        let mutable bindings: [string] = [first]
        if stage1_parser_accept_op(p, ",") then {
            bindings.push(stage1_parser_parse_for_name(p))
        }
        stage1_parser_expect_kw(p, "in")
        let iterable = stage1_parser_parse_expr(p)
        let body = stage1_parser_parse_block(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "when") then {
        return stage1_parser_parse_when_stmt(p)
    }
    if stage1_parser_is_kw(p, "break") then {
        stage1_parser_advance(p)
        let mutable label: Option<string> = Option.none
        if stage1_parser_is_ident(p) then {
            label = Option.some(value: stage1_parser_expect_ident(p))
        }
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_break(label: label),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "continue") then {
        stage1_parser_advance(p)
        let mutable label: Option<string> = Option.none
        if stage1_parser_is_ident(p) then {
            label = Option.some(value: stage1_parser_expect_ident(p))
        }
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_continue(label: label),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "return") then {
        stage1_parser_advance(p)
        let mutable value: Option<Stage1AstExpr> = Option.none
        if not (stage1_parser_is_sep(p) or stage1_parser_is_op(p, "}}") or stage1_parser_is_eof(p)) then {
            value = Option.some(value: stage1_parser_parse_expr(p))
        }
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_return(value: value),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "throw") then {
        stage1_parser_advance(p)
        let value = stage1_parser_parse_expr(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_throw(value: value),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "try") then {
        return stage1_parser_parse_try_stmt(p)
    }
    if stage1_parser_is_kw(p, "concurrently") then {
        stage1_parser_advance(p)
        let body = stage1_parser_parse_block(p)
        return Stage1AstStmt(
            desc: Stage1AstStmtDesc.s_concurrently(body: body),
            pos: stage1_parser_pos_of_token(t))
    }
    if stage1_parser_is_kw(p, "wait") then {
        return stage1_parser_parse_wait_stmt(p)
    }
    // Labeled loop: Ident `:` while/loop/for ...
    let first_ident = stage1_parser_token_ident_name(t)
    let second = stage1_parser_peek_n(p, 1)
    let third = stage1_parser_peek_n(p, 2)
    let mutable has_label_colon = false
    when first_ident is {
        Option.some(value: _label) => {
            if stage1_parser_token_is_op(second, ":") then {
                has_label_colon = true
            }
        }
        Option.none => { }
    }
    if has_label_colon then {
        if stage1_parser_token_is_loop_keyword(third) then {
            let name = stage1_parser_expect_ident(p)
            stage1_parser_expect_op(p, ":")
            let inner = stage1_parser_parse_stmt(p)
            return Stage1AstStmt(
                desc: Stage1AstStmtDesc.s_labeled(label: name, inner: inner),
                pos: stage1_parser_pos_of_token(t))
        }
        stage1_parser_fail_token(t, "labels belong only before `while`, `loop`, or `for` loops")
    }
    return stage1_parser_parse_expr_stmt(p)
}

function stage1_parser_parse_for_name(mutable p: Stage1ParserState) -> string {
    if stage1_parser_is_ident(p) then {
        return stage1_parser_expect_ident(p)
    }
    if stage1_parser_token_is_underscore(stage1_parser_peek(p)) then {
        stage1_parser_advance(p)
        return "_"
    }
    stage1_parser_unexpected(p, "a loop binding name")
    return ""
}

// ---------------------------------------------------------------- declaration tails

function stage1_parser_parse_param_list(mutable p: Stage1ParserState) -> [Stage1AstParam] {
    stage1_parser_expect_op(p, "(")
    let mutable params: [Stage1AstParam] = []
    if not stage1_parser_is_op(p, ")") then {
        let mutable running = true
        while running {
            if stage1_parser_is_op(p, ")") then {
                running = false
            } else {
                let ppos_tok = stage1_parser_peek(p)
                let ppos = stage1_parser_pos_of_token(ppos_tok)
                let is_mutable = stage1_parser_accept_kw(p, "mutable")
                if stage1_parser_accept_kw(p, "self") then {
                    params.push(Stage1AstParam(
                        pname: "self",
                        ptype: Stage1AstTyp.infer,
                        pdefault: Option.none,
                        pmutable: is_mutable,
                        pself: true,
                        ppos: ppos))
                } else {
                    let name = stage1_parser_expect_ident(p)
                    stage1_parser_expect_op(p, ":")
                    let ty = stage1_parser_parse_type(p)
                    let mutable default_opt: Option<Stage1AstExpr> = Option.none
                    if stage1_parser_accept_op(p, "=") then {
                        default_opt = Option.some(value: stage1_parser_parse_expr(p))
                    }
                    params.push(Stage1AstParam(
                        pname: name,
                        ptype: ty,
                        pdefault: default_opt,
                        pmutable: is_mutable,
                        pself: false,
                        ppos: ppos))
                }
                if stage1_parser_accept_op(p, ",") then {
                    if stage1_parser_is_op(p, ")") then {
                        running = false
                    }
                } else {
                    running = false
                }
            }
        }
    }
    stage1_parser_expect_op(p, ")")
    return params
}

function stage1_parser_parse_function_tail(mutable p: Stage1ParserState, name: string, type_params: [string], is_exported: boolean, is_method: boolean, is_naked: boolean, start_pos: Stage1AstPos) -> Stage1AstFuncDecl {
    let params = stage1_parser_parse_param_list(p)
    let mutable ret: Option<Stage1AstTyp> = Option.none
    if stage1_parser_accept_op(p, "->") then {
        ret = Option.some(value: stage1_parser_parse_type(p))
    }
    let where_clause = stage1_parser_parse_where_clause(p)
    let body = stage1_parser_parse_block(p)
    return Stage1AstFuncDecl(
        fname: name,
        ftype_params: type_params,
        fwhere: where_clause,
        fparams: params,
        fret: ret,
        fbody: body,
        fmethod: is_method,
        fexport: is_exported,
        fnaked: is_naked,
        fpos: start_pos,
        fmodule: Option.none)
}

function stage1_parser_parse_function_decl(mutable p: Stage1ParserState, is_exported: boolean, is_naked: boolean) -> Stage1AstFuncDecl {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "function")
    let name = stage1_parser_expect_member_name(p)
    let type_params = stage1_parser_parse_type_params(p)
    return stage1_parser_parse_function_tail(
        p, name, type_params, is_exported, false, is_naked, stage1_parser_pos_of_token(t))
}

function stage1_parser_make_method(fd: Stage1AstFuncDecl) -> Stage1AstFuncDecl {
    return Stage1AstFuncDecl(
        fname: fd.fname,
        ftype_params: fd.ftype_params,
        fwhere: fd.fwhere,
        fparams: fd.fparams,
        fret: fd.fret,
        fbody: fd.fbody,
        fmethod: true,
        fexport: fd.fexport,
        fnaked: fd.fnaked,
        fpos: fd.fpos,
        fmodule: fd.fmodule)
}

function stage1_parser_parse_record_decl(mutable p: Stage1ParserState, is_exported: boolean) -> Stage1AstRecordDecl {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "record")
    let name = stage1_parser_expect_ident(p)
    let type_params = stage1_parser_parse_type_params(p)
    let where_clause = stage1_parser_parse_where_clause(p)
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps_and_commas(p)
    let mutable fields: [Stage1AstFieldDecl] = []
    let mutable methods: [Stage1AstFuncDecl] = []
    let mutable running = true
    while running {
        if stage1_parser_accept_op(p, "}}") then {
            running = false
        } else if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this record declaration is not closed; add `}}`")
        } else if stage1_parser_is_kw(p, "function") then {
            let m = stage1_parser_parse_function_decl(p, false, false)
            methods.push(stage1_parser_make_method(m))
            stage1_parser_skip_seps_and_commas(p)
        } else {
            let fpos_tok = stage1_parser_peek(p)
            let fname = stage1_parser_expect_member_name(p)
            stage1_parser_expect_op(p, ":")
            let fty = stage1_parser_parse_type(p)
            fields.push(Stage1AstFieldDecl(
                fld_name: fname,
                fld_type: fty,
                fld_pos: stage1_parser_pos_of_token(fpos_tok)))
            stage1_parser_skip_seps_and_commas(p)
        }
    }
    return Stage1AstRecordDecl(
        rec_name: name,
        rec_type_params: type_params,
        rec_where: where_clause,
        rec_fields: fields,
        rec_methods: methods,
        rec_pos: stage1_parser_pos_of_token(t),
        rec_export: is_exported)
}

function stage1_parser_parse_variant_fields(mutable p: Stage1ParserState) -> [Stage1AstFieldDecl] {
    stage1_parser_expect_op(p, "(")
    let mutable fields: [Stage1AstFieldDecl] = []
    stage1_parser_skip_seps_and_commas(p)
    while not stage1_parser_is_op(p, ")") {
        if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this variant field list is not closed; add `)`")
        }
        let fpos_tok = stage1_parser_peek(p)
        let fname = stage1_parser_expect_member_name(p)
        stage1_parser_expect_op(p, ":")
        let fty = stage1_parser_parse_type(p)
        fields.push(Stage1AstFieldDecl(
            fld_name: fname,
            fld_type: fty,
            fld_pos: stage1_parser_pos_of_token(fpos_tok)))
        stage1_parser_skip_seps_and_commas(p)
    }
    stage1_parser_expect_op(p, ")")
    return fields
}

function stage1_parser_parse_choice_decl(mutable p: Stage1ParserState, is_exported: boolean) -> Stage1AstChoiceDecl {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "choice")
    let name = stage1_parser_expect_ident(p)
    let type_params = stage1_parser_parse_type_params(p)
    let where_clause = stage1_parser_parse_where_clause(p)
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps_and_commas(p)
    let mutable variants: [Stage1AstVariantDecl] = []
    let mutable running = true
    while running {
        if stage1_parser_accept_op(p, "}}") then {
            running = false
        } else if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this choice declaration is not closed; add `}}`")
        } else {
            let vpos_tok = stage1_parser_peek(p)
            let vname = stage1_parser_expect_member_name(p)
            let mutable vfields: [Stage1AstFieldDecl] = []
            if stage1_parser_is_op(p, "(") then {
                vfields = stage1_parser_parse_variant_fields(p)
            }
            variants.push(Stage1AstVariantDecl(
                var_name: vname,
                var_fields: vfields,
                var_pos: stage1_parser_pos_of_token(vpos_tok)))
            stage1_parser_skip_seps_and_commas(p)
        }
    }
    return Stage1AstChoiceDecl(
        choice_name: name,
        choice_type_params: type_params,
        choice_where: where_clause,
        choice_variants: variants,
        choice_pos: stage1_parser_pos_of_token(t),
        choice_export: is_exported)
}

function stage1_parser_parse_interface_decl(mutable p: Stage1ParserState, is_exported: boolean) -> Stage1AstInterfaceDecl {
    let t = stage1_parser_peek(p)
    stage1_parser_expect_kw(p, "interface")
    let name = stage1_parser_expect_ident(p)
    let type_params = stage1_parser_parse_type_params(p)
    let where_clause = stage1_parser_parse_where_clause(p)
    stage1_parser_expect_op(p, "{{")
    stage1_parser_skip_seps_and_commas(p)
    let mutable methods: [(Stage1AstFuncDecl, Stage1AstPos)] = []
    while not stage1_parser_is_op(p, "}}") {
        if stage1_parser_is_eof(p) then {
            stage1_parser_fail(p, "this interface declaration is not closed; add `}}`")
        }
        let mpos_tok = stage1_parser_peek(p)
        let mpos = stage1_parser_pos_of_token(mpos_tok)
        stage1_parser_expect_kw(p, "function")
        let mname = stage1_parser_expect_member_name(p)
        let mtps = stage1_parser_parse_type_params(p)
        let params = stage1_parser_parse_param_list(p)
        let mutable ret: Option<Stage1AstTyp> = Option.none
        if stage1_parser_accept_op(p, "->") then {
            ret = Option.some(value: stage1_parser_parse_type(p))
        }
        let mwhere = stage1_parser_parse_where_clause(p)
        let empty_body: [Stage1AstStmt] = []
        let m = Stage1AstFuncDecl(
            fname: mname,
            ftype_params: mtps,
            fwhere: mwhere,
            fparams: params,
            fret: ret,
            fbody: empty_body,
            fmethod: true,
            fexport: false,
            fnaked: false,
            fpos: mpos,
            fmodule: Option.none)
        methods.push((m, mpos))
        stage1_parser_skip_seps_and_commas(p)
    }
    stage1_parser_expect_op(p, "}}")
    return Stage1AstInterfaceDecl(
        iface_name: name,
        iface_type_params: type_params,
        iface_where: where_clause,
        iface_methods: methods,
        iface_pos: stage1_parser_pos_of_token(t),
        iface_export: is_exported)
}

// ---------------------------------------------------------------- top-level declarations

function stage1_parser_option_name(flag: boolean, name: string) -> Option<string> {
    if flag then {
        return Option.some(value: name)
    }
    return Option.none
}

function stage1_parser_old_keyword_hint(word: string) -> string {
    if word == "package" then { return "use `module`" }
    if word == "struct" then { return "use `record`" }
    if word == "func" then { return "use `function`" }
    if word == "const" then { return "use `constant`" }
    if word == "public" or word == "private" then {
        return "use `export` when a declaration should be visible outside the module"
    }
    if word == "switch" then { return "use `when value is {{ ... }}`" }
    if word == "class" then { return "use the X declaration forms" }
    return ""
}

function stage1_parser_parse_top_level_decl(mutable p: Stage1ParserState) -> Stage1ParserTopDecl {
    let t = stage1_parser_peek(p)
    let is_exported = stage1_parser_accept_kw(p, "export")
    let is_naked = stage1_parser_accept_kw(p, "naked")
    if is_naked then {
        if not stage1_parser_is_kw(p, "function") then {
            stage1_parser_fail_token(t, "`naked` applies only to function declarations")
        }
        let fd = stage1_parser_parse_function_decl(p, is_exported, true)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_function(value: fd),
            exported_name: stage1_parser_option_name(is_exported, fd.fname))
    }
    if stage1_parser_is_kw(p, "module") then {
        if is_exported then {
            stage1_parser_fail_token(t, "`module` cannot be exported")
        }
        stage1_parser_advance(p)
        let name = stage1_parser_expect_ident(p)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_module(name: name, pos: stage1_parser_pos_of_token(t)),
            exported_name: Option.none)
    }
    if stage1_parser_is_kw(p, "import") then {
        if is_exported then {
            stage1_parser_fail_token(t, "`import` cannot be exported")
        }
        stage1_parser_advance(p)
        let first = stage1_parser_peek(p)
        let mutable path = ""
        let mutable got_path = false
        when first.kind is {
            Stage1TokenKind.identifier(name: n) => {
                stage1_parser_advance(p)
                let mutable out = new_string_builder()
                out.append(n)
                while stage1_parser_is_op(p, ".") or stage1_parser_is_op(p, "/") {
                    let mutable sep = '/'
                    if stage1_parser_is_op(p, ".") then {
                        sep = '.'
                    }
                    stage1_parser_advance(p)
                    let seg = stage1_parser_expect_member_name(p)
                    out.append_char(sep)
                    out.append(seg)
                }
                path = out.to_string()
                got_path = true
            }
            Stage1TokenKind.string_literal(fragments: fs) => {
                stage1_parser_advance(p)
                let mutable has_expr = false
                let mutable out = new_string_builder()
                let mutable i = 0
                while i < fs.length() {
                    when fs[i] is {
                        Stage1StringFragment.literal(text: txt) => {
                            out.append(txt)
                        }
                        Stage1StringFragment.interpolation(source: _, line: _, column: _, offset: _) => {
                            has_expr = true
                        }
                    }
                    i += 1
                }
                if has_expr then {
                    stage1_parser_fail_token(t, "an import path string cannot contain interpolation")
                }
                path = out.to_string()
                got_path = true
            }
            _ => { }
        }
        if not got_path then {
            stage1_parser_unexpected(p, "an import path (a module name or a quoted path)")
        }
        let mutable alias_opt: Option<string> = Option.none
        if stage1_parser_accept_kw(p, "as") then {
            alias_opt = Option.some(value: stage1_parser_expect_member_name(p))
        }
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_import(path: path, alias_name: alias_opt, pos: stage1_parser_pos_of_token(t)),
            exported_name: Option.none)
    }
    if stage1_parser_is_kw(p, "function") then {
        let fd = stage1_parser_parse_function_decl(p, is_exported, false)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_function(value: fd),
            exported_name: stage1_parser_option_name(is_exported, fd.fname))
    }
    if stage1_parser_is_kw(p, "record") then {
        let rd = stage1_parser_parse_record_decl(p, is_exported)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_record(value: rd),
            exported_name: stage1_parser_option_name(is_exported, rd.rec_name))
    }
    if stage1_parser_is_kw(p, "choice") then {
        let cd = stage1_parser_parse_choice_decl(p, is_exported)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_choice(value: cd),
            exported_name: stage1_parser_option_name(is_exported, cd.choice_name))
    }
    if stage1_parser_is_kw(p, "interface") then {
        let idf = stage1_parser_parse_interface_decl(p, is_exported)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_interface(value: idf),
            exported_name: stage1_parser_option_name(is_exported, idf.iface_name))
    }
    if stage1_parser_is_kw(p, "newtype") then {
        stage1_parser_advance(p)
        let name = stage1_parser_expect_ident(p)
        let tps = stage1_parser_parse_type_params(p)
        stage1_parser_expect_op(p, "=")
        let ty = stage1_parser_parse_type(p)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_newtype(name: name, type_params: tps, ty: ty, pos: stage1_parser_pos_of_token(t)),
            exported_name: stage1_parser_option_name(is_exported, name))
    }
    if stage1_parser_is_kw(p, "alias") then {
        stage1_parser_advance(p)
        let name = stage1_parser_expect_ident(p)
        let tps = stage1_parser_parse_type_params(p)
        stage1_parser_expect_op(p, "=")
        let ty = stage1_parser_parse_type(p)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_alias(name: name, type_params: tps, ty: ty, pos: stage1_parser_pos_of_token(t)),
            exported_name: stage1_parser_option_name(is_exported, name))
    }
    if stage1_parser_is_kw(p, "constant") then {
        stage1_parser_advance(p)
        let name = stage1_parser_expect_ident(p)
        let mutable ty_opt: Option<Stage1AstTyp> = Option.none
        if stage1_parser_accept_op(p, ":") then {
            ty_opt = Option.some(value: stage1_parser_parse_type(p))
        }
        stage1_parser_expect_op(p, "=")
        let value = stage1_parser_parse_expr(p)
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_constant(name: name, ty: ty_opt, value: value, pos: stage1_parser_pos_of_token(t)),
            exported_name: stage1_parser_option_name(is_exported, name))
    }
    if stage1_parser_is_kw(p, "asm") then {
        if is_exported then {
            stage1_parser_fail_token(t, "`asm` cannot be exported")
        }
        stage1_parser_advance(p)
        stage1_parser_expect_op(p, "(")
        let template = stage1_parser_parse_asm_string(p)
        if stage1_parser_accept_op(p, ",") then {
            stage1_parser_fail(p, "global asm accepts only a template string")
        }
        stage1_parser_expect_op(p, ")")
        return Stage1ParserTopDecl(
            decl: Stage1AstDecl.d_global_asm(
                template: template,
                pos: stage1_parser_pos_of_token(t)),
            exported_name: Option.none)
    }
    if stage1_parser_is_kw(p, "if") and stage1_parser_token_is_kw(stage1_parser_peek_n(p, 1), "let") then {
        stage1_parser_fail_token(t, "X does not provide `if let`; use `when` with explicit patterns instead")
    }
    let ident_opt = stage1_parser_token_ident_name(stage1_parser_peek(p))
    when ident_opt is {
        Option.some(value: word) => {
            let hint = stage1_parser_old_keyword_hint(word)
            if hint != "" then {
                stage1_parser_fail_token(t, "`" + word + "` is old X syntax; " + hint)
            }
        }
        Option.none => { }
    }
    stage1_parser_unexpected(p, "a top-level declaration")
    return Stage1ParserTopDecl(
        decl: Stage1AstDecl.d_module(name: "", pos: stage1_parser_pos_of_token(t)),
        exported_name: Option.none)
}

// ---------------------------------------------------------------- entry points

function stage1_parser_parse_program_tokens(tokens: [Stage1Token]) -> Stage1AstProgram {
    let mutable p = Stage1ParserState(tokens: tokens, index: 0, stop_is: false)
    stage1_parser_skip_seps(p)
    let mutable module_name: Option<string> = Option.none
    if stage1_parser_is_kw(p, "module") then {
        stage1_parser_advance(p)
        let n = stage1_parser_expect_ident(p)
        stage1_parser_require_sep(p, "the module declaration")
        module_name = Option.some(value: n)
    }
    let mutable decls: [Stage1AstDecl] = []
    let mutable exports: [string] = []
    stage1_parser_skip_seps(p)
    while not stage1_parser_is_eof(p) {
        if stage1_parser_is_kw(p, "module") then {
            stage1_parser_fail(p, "a `module` line belongs at the top of the file, before imports and declarations")
        }
        let res = stage1_parser_parse_top_level_decl(p)
        decls.push(res.decl)
        when res.exported_name is {
            Option.some(value: n) => { exports.push(n) }
            Option.none => { }
        }
        if not stage1_parser_is_eof(p) then {
            stage1_parser_require_sep(p, "this declaration")
        }
        stage1_parser_skip_seps(p)
    }
    return Stage1AstProgram(
        module_name: module_name,
        declarations: decls,
        module_imports: [],
        constant_modules: [],
        decl_exports: exports,
        module_exports: [],
        module_symbols: [])
}

// Public API: tokenize, layout, and parse `source`.  Lexical and layout
// failures and parser diagnostics are all returned as Result.error with the
// 1-based line / UTF-8 byte column position.
function stage1_parser_parse(source: string) -> Result<Stage1AstProgram, Stage1ParseError> {
    try {
        when stage1_lexer_tokenize(source) is {
            Result.ok(value: raw) => {
                let laid = stage1_layout_apply_layout(raw)
                let program = stage1_parser_parse_program_tokens(laid)
                return Result.ok(value: program)
            }
            Result.error(problem: lex_err) => {
                return Result.error(problem: Stage1ParseError(
                    message: lex_err.message,
                    line: lex_err.line,
                    column: lex_err.column,
                    offset: lex_err.offset))
            }
        }
        return Result.error(problem: Stage1ParseError(message: "unreachable", line: 0, column: 0, offset: 0))
    } catch err: Stage1ParseError {
        return Result.error(problem: err)
    }
    return Result.error(problem: Stage1ParseError(message: "unreachable", line: 0, column: 0, offset: 0))
}
