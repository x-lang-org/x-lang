// X standard library: Go source parser (module goparser)
//
// Parses Go source text into goast syntax trees using goscanner tokens:
// package clause, imports, type/var/const/func declarations, function
// signatures, common types (ident, selector, pointer, slice, array, map,
// chan, func, struct, interface), statements (blocks, return, go, defer,
// assign/define/incdec, expression statements) and full expression grammar
// with operator precedence, calls, selectors, indexes and slices.
// Implements Go's go/parser Mode flags and ParseFile/ParseDir/ParseExpr/
// ParseExprFrom over X strings.

module goparser

import errors
import filesystem
import goast
import gotoken
import goscanner
import strings

alias GoParserMode = integer

constant GOPARSER_PACKAGECLAUSEONLY = 1
constant GOPARSER_IMPORTSONLY = 2
constant GOPARSER_PARSECOMMENTS = 4
constant GOPARSER_TRACE = 8
constant GOPARSER_DECLARATIONERRORS = 16
constant GOPARSER_SPURIOUSERRORS = 32
constant GOPARSER_SKIPOBJECTRESOLUTION = 64
constant GOPARSER_ALLERRORS = 32

record GoParserToken {
    tok: integer,
    lit: string,
    pos: integer,
}

record GoParserInput {
    tokens: [GoParserToken],
    comments: [GoCommentGroup],
}

record GoParserState {
    tokens: [GoParserToken],
    index: integer,
    failed: boolean,
    message: string,
}

function goparser_tokenize(text: string, scan_comments: boolean) -> GoParserInput {
    let mutable scanner = goscanner.new(text, scan_comments)
    let mutable tokens: [GoParserToken] = []
    let mutable comments: [GoCommentGroup] = []
    let mutable done = false
    while not done {
        let tok = goscanner.scan(scanner)
        if tok == gotoken.EOF then {
            done = true
        } else if tok == gotoken.COMMENT then {
            let mutable list: [GoComment] = []
            list.push(GoComment(Slash: scanner.token_pos, Text: scanner.literal))
            comments.push(GoCommentGroup(List: list))
        } else {
            tokens.push(GoParserToken(tok: tok, lit: scanner.literal, pos: scanner.token_pos))
        }
    }
    return GoParserInput(tokens: tokens, comments: comments)
}

function goparser_tok_at(p: GoParserState, offset: integer) -> integer {
    let idx = p.index + offset
    if idx < 0 or idx >= p.tokens.length() then { return gotoken.EOF }
    return p.tokens[idx].tok
}

function goparser_tok(p: GoParserState) -> integer {
    return goparser_tok_at(p, 0)
}

function goparser_lit_at(p: GoParserState, offset: integer) -> string {
    let idx = p.index + offset
    if idx < 0 or idx >= p.tokens.length() then { return "" }
    return p.tokens[idx].lit
}

function goparser_pos_at(p: GoParserState, offset: integer) -> integer {
    let idx = p.index + offset
    if idx < 0 or idx >= p.tokens.length() then { return 0 }
    return p.tokens[idx].pos
}

function goparser_advance(mutable p: GoParserState) -> GoParserToken {
    if p.index < p.tokens.length() then {
        let token = p.tokens[p.index]
        p.index += 1
        return token
    }
    p.index += 1
    return GoParserToken(tok: gotoken.EOF, lit: "", pos: 0)
}

function goparser_fail(mutable p: GoParserState, message: string) {
    if not p.failed then {
        p.failed = true
        p.message = message
    }
}

function goparser_expect(mutable p: GoParserState, tok: integer, what: string) -> GoParserToken {
    if goparser_tok(p) != tok then {
        let found = gotoken.token_string(goparser_tok(p))
        goparser_fail(p, "expected " + what + ", found " + found + " at offset " + string(goparser_pos_at(p, 0)))
        return GoParserToken(tok: tok, lit: "", pos: 0)
    }
    return goparser_advance(p)
}

function goparser_precedence(tok: integer) -> integer {
    if tok == gotoken.LOR then { return 1 }
    if tok == gotoken.LAND then { return 2 }
    if tok == gotoken.EQL or tok == gotoken.NEQ or tok == gotoken.LSS or tok == gotoken.LEQ or tok == gotoken.GTR or tok == gotoken.GEQ then { return 3 }
    if tok == gotoken.ADD or tok == gotoken.SUB or tok == gotoken.OR or tok == gotoken.XOR then { return 4 }
    if tok == gotoken.MUL or tok == gotoken.QUO or tok == gotoken.REM or tok == gotoken.SHL or tok == gotoken.SHR or tok == gotoken.AND or tok == gotoken.AND_NOT then { return 5 }
    return 0
}

function goparser_parse_expr_prec(mutable p: GoParserState, min_prec: integer) -> GoAstNode {
    let mutable left = goparser_parse_unary(p)
    let mutable looping = not p.failed
    while looping {
        let tok = goparser_tok(p)
        let prec = goparser_precedence(tok)
        if prec == 0 or prec < min_prec then {
            looping = false
        } else {
            let op_pos = goparser_pos_at(p, 0)
            goparser_advance(p)
            let right = goparser_parse_expr_prec(p, prec + 1)
            left = GoAstNode.node_binaryExpr(value: GoBinaryExpr(X: left, OpPos: op_pos, Op: tok, Y: right))
            if p.failed then { looping = false }
        }
    }
    return left
}

function goparser_parse_unary(mutable p: GoParserState) -> GoAstNode {
    let tok = goparser_tok(p)
    let pos = goparser_pos_at(p, 0)
    if tok == gotoken.ADD or tok == gotoken.SUB or tok == gotoken.NOT or tok == gotoken.XOR or tok == gotoken.AND then {
        goparser_advance(p)
        let x = goparser_parse_unary(p)
        return GoAstNode.node_unaryExpr(value: GoUnaryExpr(OpPos: pos, Op: tok, X: x))
    }
    if tok == gotoken.MUL then {
        goparser_advance(p)
        let x = goparser_parse_unary(p)
        return GoAstNode.node_starExpr(value: GoStarExpr(Star: pos, X: x))
    }
    return goparser_parse_postfix(p)
}

function goparser_parse_arg_list(mutable p: GoParserState) -> [GoAstNode] {
    let mutable args: [GoAstNode] = []
    if goparser_tok(p) == gotoken.RPAREN then { return args }
    let mutable looping = true
    while looping and not p.failed {
        let arg = goparser_parse_expr_prec(p, 0)
        args.push(arg)
        if goparser_tok(p) == gotoken.ELLIPSIS then {
            goparser_advance(p)
        }
        if goparser_tok(p) == gotoken.COMMA then {
            goparser_advance(p)
            if goparser_tok(p) == gotoken.RPAREN then { looping = false }
        } else {
            looping = false
        }
    }
    return args
}

function goparser_parse_postfix(mutable p: GoParserState) -> GoAstNode {
    let mutable expr = goparser_parse_primary(p)
    let mutable looping = not p.failed
    while looping {
        let tok = goparser_tok(p)
        let pos = goparser_pos_at(p, 0)
        if tok == gotoken.PERIOD then {
            goparser_advance(p)
            let name_tok = goparser_expect(p, gotoken.IDENT, "identifier after .")
            let sel = GoIdent(NamePos: name_tok.pos, Name: name_tok.lit, Obj: Option.none)
            expr = GoAstNode.node_selectorExpr(value: GoSelectorExpr(X: expr, Sel: sel))
        } else if tok == gotoken.LPAREN then {
            goparser_advance(p)
            let args = goparser_parse_arg_list(p)
            let rparen = goparser_expect(p, gotoken.RPAREN, ")")
            expr = GoAstNode.node_callExpr(value: GoCallExpr(Fun: expr, Lparen: pos, Args: args, Ellipsis: 0, Rparen: rparen.pos))
        } else if tok == gotoken.LBRACK then {
            goparser_advance(p)
            let mutable low: Option<GoAstNode> = Option.none
            if goparser_tok(p) != gotoken.COLON then {
                if goparser_tok(p) != gotoken.RBRACK then {
                    low = Option.some(value: goparser_parse_expr_prec(p, 0))
                }
            }
            if goparser_tok(p) == gotoken.COLON then {
                goparser_advance(p)
                let mutable high: Option<GoAstNode> = Option.none
                let mutable max_val: Option<GoAstNode> = Option.none
                let mutable slice3 = false
                if goparser_tok(p) != gotoken.COLON and goparser_tok(p) != gotoken.RBRACK then {
                    high = Option.some(value: goparser_parse_expr_prec(p, 0))
                }
                if goparser_tok(p) == gotoken.COLON then {
                    slice3 = true
                    goparser_advance(p)
                    if goparser_tok(p) != gotoken.RBRACK then {
                        max_val = Option.some(value: goparser_parse_expr_prec(p, 0))
                    }
                }
                let rbrack = goparser_expect(p, gotoken.RBRACK, "]")
                expr = GoAstNode.node_sliceExpr(value: GoSliceExpr(X: expr, Lbrack: pos, Low: low, High: high, Max: max_val, Slice3: slice3, Rbrack: rbrack.pos))
            } else {
                let rbrack = goparser_expect(p, gotoken.RBRACK, "]")
                let mutable index_node = GoAstNode.node_ident(value: GoIdent(NamePos: pos, Name: "", Obj: Option.none))
                when low is {
                    Option.some(value: l) => { index_node = l }
                    Option.none => { }
                }
                expr = GoAstNode.node_indexExpr(value: GoIndexExpr(X: expr, Lbrack: pos, Index: index_node, Rbrack: rbrack.pos))
            }
        } else {
            looping = false
        }
        if p.failed then { looping = false }
    }
    return expr
}

function goparser_parse_primary(mutable p: GoParserState) -> GoAstNode {
    let tok = goparser_tok(p)
    let pos = goparser_pos_at(p, 0)
    let lit = goparser_lit_at(p, 0)
    if tok == gotoken.IDENT then {
        goparser_advance(p)
        return GoAstNode.node_ident(value: GoIdent(NamePos: pos, Name: lit, Obj: Option.none))
    }
    if tok == gotoken.INT or tok == gotoken.FLOAT or tok == gotoken.IMAG or tok == gotoken.CHAR or tok == gotoken.STRING then {
        goparser_advance(p)
        return GoAstNode.node_basicLit(value: GoBasicLit(ValuePos: pos, Kind: tok, Value: lit, ValueEnd: pos + lit.length()))
    }
    if tok == gotoken.LPAREN then {
        goparser_advance(p)
        let inner = goparser_parse_expr_prec(p, 0)
        let rparen = goparser_expect(p, gotoken.RPAREN, ")")
        return GoAstNode.node_parenExpr(value: GoParenExpr(Lparen: pos, X: inner, Rparen: rparen.pos))
    }
    goparser_fail(p, "expected expression, found " + gotoken.token_string(tok))
    return GoAstNode.node_ident(value: GoIdent(NamePos: pos, Name: "_", Obj: Option.none))
}

function goparser_expr_list(mutable p: GoParserState) -> [GoAstNode] {
    let mutable out: [GoAstNode] = []
    out.push(goparser_parse_expr_prec(p, 0))
    while goparser_tok(p) == gotoken.COMMA and not p.failed {
        goparser_advance(p)
        out.push(goparser_parse_expr_prec(p, 0))
    }
    return out
}

function goparser_type_start(tok: integer) -> boolean {
    return tok == gotoken.IDENT or tok == gotoken.MUL or tok == gotoken.LBRACK or tok == gotoken.MAP or tok == gotoken.CHAN or tok == gotoken.FUNC or tok == gotoken.STRUCT or tok == gotoken.INTERFACE
}

function goparser_parse_type(mutable p: GoParserState) -> GoAstNode {
    let tok = goparser_tok(p)
    let pos = goparser_pos_at(p, 0)
    if tok == gotoken.IDENT then {
        let name_tok = goparser_advance(p)
        let mutable node = GoAstNode.node_ident(value: GoIdent(NamePos: pos, Name: name_tok.lit, Obj: Option.none))
        if goparser_tok(p) == gotoken.PERIOD then {
            goparser_advance(p)
            let sel_tok = goparser_expect(p, gotoken.IDENT, "identifier")
            node = GoAstNode.node_selectorExpr(value: GoSelectorExpr(X: node, Sel: GoIdent(NamePos: sel_tok.pos, Name: sel_tok.lit, Obj: Option.none)))
        }
        return node
    }
    if tok == gotoken.MUL then {
        goparser_advance(p)
        let x = goparser_parse_type(p)
        return GoAstNode.node_starExpr(value: GoStarExpr(Star: pos, X: x))
    }
    if tok == gotoken.LBRACK then {
        goparser_advance(p)
        let mutable length: Option<GoAstNode> = Option.none
        if goparser_tok(p) != gotoken.RBRACK then {
            length = Option.some(value: goparser_parse_expr_prec(p, 0))
        }
        let rbrack = goparser_expect(p, gotoken.RBRACK, "]")
        let elt = goparser_parse_type(p)
        return GoAstNode.node_arrayType(value: GoArrayType(Lbrack: pos, Len: length, Elt: elt))
    }
    if tok == gotoken.MAP then {
        goparser_advance(p)
        let lbrack = goparser_expect(p, gotoken.LBRACK, "[")
        let key = goparser_parse_type(p)
        let rbrack = goparser_expect(p, gotoken.RBRACK, "]")
        let value = goparser_parse_type(p)
        return GoAstNode.node_mapType(value: GoMapType(Map: pos, Key: key, Value: value))
    }
    if tok == gotoken.CHAN then {
        goparser_advance(p)
        let mutable dir = 0
        if goparser_tok(p) == gotoken.ARROW then {
            dir = GOAST_SEND
            goparser_advance(p)
        }
        let value = goparser_parse_type(p)
        return GoAstNode.node_chanType(value: GoChanType(Begin: pos, Arrow: pos, Dir: dir, Value: value))
    }
    if tok == gotoken.FUNC then {
        goparser_advance(p)
        let params = goparser_parse_params(p)
        let results = goparser_parse_results(p)
        return GoAstNode.node_funcType(value: GoFuncType(Func: pos, TypeParams: Option.none, Params: params, Results: results))
    }
    if tok == gotoken.STRUCT then {
        goparser_advance(p)
        let lbrace = goparser_expect(p, gotoken.LBRACE, "{{")
        let mutable fields: [GoField] = []
        while goparser_tok(p) != gotoken.RBRACE and goparser_tok(p) != gotoken.EOF and not p.failed {
            if goparser_tok(p) == gotoken.SEMICOLON then {
                goparser_advance(p)
            } else {
                let mutable names: [GoIdent] = []
                if goparser_tok(p) == gotoken.IDENT and goparser_type_start(goparser_tok_at(p, 1)) then {
                    let ntok = goparser_advance(p)
                    names.push(GoIdent(NamePos: ntok.pos, Name: ntok.lit, Obj: Option.none))
                }
                let field_type = goparser_parse_type(p)
                fields.push(GoField(Doc: Option.none, Names: names, Type: Option.some(value: field_type), Tag: Option.none, Comment: Option.none))
                if goparser_tok(p) == gotoken.SEMICOLON then { goparser_advance(p) }
            }
        }
        let rbrace = goparser_expect(p, gotoken.RBRACE, "}}")
        return GoAstNode.node_structType(value: GoStructType(Struct: pos, Fields: GoFieldList(Opening: lbrace.pos, List: fields, Closing: rbrace.pos), Incomplete: false))
    }
    if tok == gotoken.INTERFACE then {
        goparser_advance(p)
        let lbrace = goparser_expect(p, gotoken.LBRACE, "{{")
        let mutable methods: [GoField] = []
        while goparser_tok(p) != gotoken.RBRACE and goparser_tok(p) != gotoken.EOF and not p.failed {
            if goparser_tok(p) == gotoken.SEMICOLON then {
                goparser_advance(p)
            } else {
                let ntok = goparser_expect(p, gotoken.IDENT, "method name")
                let params = goparser_parse_params(p)
                let results = goparser_parse_results(p)
                let ft = GoAstNode.node_funcType(value: GoFuncType(Func: ntok.pos, TypeParams: Option.none, Params: params, Results: results))
                let mutable names: [GoIdent] = []
                names.push(GoIdent(NamePos: ntok.pos, Name: ntok.lit, Obj: Option.none))
                methods.push(GoField(Doc: Option.none, Names: names, Type: Option.some(value: ft), Tag: Option.none, Comment: Option.none))
                if goparser_tok(p) == gotoken.SEMICOLON then { goparser_advance(p) }
            }
        }
        let rbrace = goparser_expect(p, gotoken.RBRACE, "}}")
        return GoAstNode.node_interfaceType(value: GoInterfaceType(Interface: pos, Methods: GoFieldList(Opening: lbrace.pos, List: methods, Closing: rbrace.pos), Incomplete: false))
    }
    goparser_fail(p, "expected type, found " + gotoken.token_string(tok))
    return GoAstNode.node_ident(value: GoIdent(NamePos: pos, Name: "int", Obj: Option.none))
}

function goparser_parse_params(mutable p: GoParserState) -> GoFieldList {
    let lparen = goparser_expect(p, gotoken.LPAREN, "(")
    let mutable fields: [GoField] = []
    while goparser_tok(p) != gotoken.RPAREN and goparser_tok(p) != gotoken.EOF and not p.failed {
        let mutable names: [GoIdent] = []
        if goparser_tok(p) == gotoken.IDENT and goparser_type_start(goparser_tok_at(p, 1)) then {
            let ntok = goparser_advance(p)
            names.push(GoIdent(NamePos: ntok.pos, Name: ntok.lit, Obj: Option.none))
        }
        if goparser_tok(p) == gotoken.ELLIPSIS then {
            let epos = goparser_pos_at(p, 0)
            goparser_advance(p)
            let elt = goparser_parse_type(p)
            let ell = GoAstNode.node_ellipsis(value: GoEllipsis(Ellipsis: epos, Elt: Option.some(value: elt)))
            fields.push(GoField(Doc: Option.none, Names: names, Type: Option.some(value: ell), Tag: Option.none, Comment: Option.none))
        } else {
            let t = goparser_parse_type(p)
            fields.push(GoField(Doc: Option.none, Names: names, Type: Option.some(value: t), Tag: Option.none, Comment: Option.none))
        }
        if goparser_tok(p) == gotoken.COMMA then {
            goparser_advance(p)
        }
    }
    let rparen = goparser_expect(p, gotoken.RPAREN, ")")
    return GoFieldList(Opening: lparen.pos, List: fields, Closing: rparen.pos)
}

function goparser_parse_results(mutable p: GoParserState) -> Option<GoFieldList> {
    if goparser_tok(p) == gotoken.LPAREN then {
        return Option.some(value: goparser_parse_params(p))
    }
    if goparser_type_start(goparser_tok(p)) then {
        let t = goparser_parse_type(p)
        let mutable fields: [GoField] = []
        fields.push(GoField(Doc: Option.none, Names: [], Type: Option.some(value: t), Tag: Option.none, Comment: Option.none))
        return Option.some(value: GoFieldList(Opening: 0, List: fields, Closing: 0))
    }
    return Option.none
}

function goparser_parse_block(mutable p: GoParserState) -> GoBlockStmt {
    let lbrace = goparser_expect(p, gotoken.LBRACE, "{{")
    let mutable stmts: [GoAstNode] = []
    while goparser_tok(p) != gotoken.RBRACE and goparser_tok(p) != gotoken.EOF and not p.failed {
        if goparser_tok(p) == gotoken.SEMICOLON then {
            goparser_advance(p)
        } else {
            let stmt = goparser_parse_stmt(p)
            stmts.push(stmt)
        }
    }
    let rbrace = goparser_expect(p, gotoken.RBRACE, "}}")
    return GoBlockStmt(Lbrace: lbrace.pos, List: stmts, Rbrace: rbrace.pos)
}

function goparser_is_assign_op(tok: integer) -> boolean {
    return tok == gotoken.ASSIGN or tok == gotoken.DEFINE or tok == gotoken.ADD_ASSIGN or tok == gotoken.SUB_ASSIGN or tok == gotoken.MUL_ASSIGN or tok == gotoken.QUO_ASSIGN or tok == gotoken.REM_ASSIGN or tok == gotoken.AND_ASSIGN or tok == gotoken.OR_ASSIGN or tok == gotoken.XOR_ASSIGN or tok == gotoken.SHL_ASSIGN or tok == gotoken.SHR_ASSIGN or tok == gotoken.AND_NOT_ASSIGN
}

function goparser_parse_stmt(mutable p: GoParserState) -> GoAstNode {
    let tok = goparser_tok(p)
    let pos = goparser_pos_at(p, 0)
    if tok == gotoken.RETURN then {
        goparser_advance(p)
        let mutable results: [GoAstNode] = []
        if goparser_tok(p) != gotoken.SEMICOLON and goparser_tok(p) != gotoken.RBRACE and goparser_tok(p) != gotoken.EOF then {
            results = goparser_expr_list(p)
        }
        return GoAstNode.node_returnStmt(value: GoReturnStmt(Return: pos, Results: results))
    }
    if tok == gotoken.LBRACE then {
        let block = goparser_parse_block(p)
        return GoAstNode.node_blockStmt(value: block)
    }
    if tok == gotoken.GO then {
        goparser_advance(p)
        let call = goparser_parse_expr_prec(p, 0)
        return GoAstNode.node_goStmt(value: GoGoStmt(Go: pos, Call: call))
    }
    if tok == gotoken.DEFER then {
        goparser_advance(p)
        let call = goparser_parse_expr_prec(p, 0)
        return GoAstNode.node_deferStmt(value: GoDeferStmt(Defer: pos, Call: call))
    }
    let first = goparser_parse_expr_prec(p, 0)
    let mutable lhs: [GoAstNode] = [first]
    while goparser_tok(p) == gotoken.COMMA and not p.failed {
        goparser_advance(p)
        lhs.push(goparser_parse_expr_prec(p, 0))
    }
    let next = goparser_tok(p)
    if goparser_is_assign_op(next) then {
        let op_pos = goparser_pos_at(p, 0)
        goparser_advance(p)
        let rhs = goparser_expr_list(p)
        return GoAstNode.node_assignStmt(value: GoAssignStmt(Lhs: lhs, TokPos: op_pos, Tok: next, Rhs: rhs))
    }
    if next == gotoken.INC or next == gotoken.DEC then {
        let op_pos = goparser_pos_at(p, 0)
        goparser_advance(p)
        return GoAstNode.node_incDecStmt(value: GoIncDecStmt(X: first, TokPos: op_pos, Tok: next))
    }
    return GoAstNode.node_exprStmt(value: GoExprStmt(X: first))
}

function goparser_parse_import_spec(mutable p: GoParserState) -> GoAstNode {
    let mutable alias_name: Option<GoIdent> = Option.none
    if goparser_tok(p) == gotoken.IDENT then {
        let t = goparser_advance(p)
        alias_name = Option.some(value: GoIdent(NamePos: t.pos, Name: t.lit, Obj: Option.none))
    } else if goparser_tok(p) == gotoken.PERIOD then {
        let t = goparser_advance(p)
        alias_name = Option.some(value: GoIdent(NamePos: t.pos, Name: ".", Obj: Option.none))
    }
    let path_tok = goparser_expect(p, gotoken.STRING, "import path")
    let path_lit = GoBasicLit(ValuePos: path_tok.pos, Kind: gotoken.STRING, Value: path_tok.lit, ValueEnd: path_tok.pos + path_tok.lit.length())
    return GoAstNode.node_importSpec(value: GoImportSpec(Doc: Option.none, Name: alias_name, Path: path_lit, Comment: Option.none, EndPos: path_tok.pos + path_tok.lit.length()))
}

function goparser_parse_func_decl(mutable p: GoParserState, func_pos: integer) -> GoAstNode {
    let mutable recv: Option<GoFieldList> = Option.none
    if goparser_tok(p) == gotoken.LPAREN then {
        recv = Option.some(value: goparser_parse_params(p))
    }
    let name_tok = goparser_expect(p, gotoken.IDENT, "function name")
    let params = goparser_parse_params(p)
    let results = goparser_parse_results(p)
    let mutable body: Option<GoBlockStmt> = Option.none
    if goparser_tok(p) == gotoken.LBRACE then {
        body = Option.some(value: goparser_parse_block(p))
    }
    let ft = GoFuncType(Func: func_pos, TypeParams: Option.none, Params: params, Results: results)
    return GoAstNode.node_funcDecl(value: GoFuncDecl(Doc: Option.none, Recv: recv, Name: GoIdent(NamePos: name_tok.pos, Name: name_tok.lit, Obj: Option.none), Type: ft, Body: body))
}

function goparser_parse_file(fset: integer, filename: string, src: string, mode: integer) -> Result<GoAstFile, Error> {
    let scan_comments = (mode & GOPARSER_PARSECOMMENTS) != 0
    let input = goparser_tokenize(src, scan_comments)
    let mutable p = GoParserState(tokens: input.tokens, index: 0, failed: false, message: "")
    let mutable file = GoAstFile(Doc: Option.none, Package: 0, Name: GoIdent(NamePos: 0, Name: "", Obj: Option.none), Decls: [], FileStart: 0, FileEnd: src.length(), Scope: Option.none, Imports: [], Unresolved: [], Comments: input.comments, GoVersion: "")
    let pkg_tok = goparser_expect(p, gotoken.PACKAGE, "package")
    let name_tok = goparser_expect(p, gotoken.IDENT, "package name")
    file.Package = pkg_tok.pos
    file.Name = GoIdent(NamePos: name_tok.pos, Name: name_tok.lit, Obj: Option.none)
    if (mode & GOPARSER_PACKAGECLAUSEONLY) != 0 then {
        if p.failed then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "parser: " + p.message))
        }
        return Result.ok(value: file)
    }
    while goparser_tok(p) == gotoken.SEMICOLON {
        goparser_advance(p)
    }
    while goparser_tok(p) == gotoken.IMPORT and not p.failed {
        let import_pos = goparser_pos_at(p, 0)
        goparser_advance(p)
        let mutable specs: [GoAstNode] = []
        let mutable lparen_pos = 0
        let mutable rparen_pos = 0
        if goparser_tok(p) == gotoken.LPAREN then {
            lparen_pos = goparser_pos_at(p, 0)
            goparser_advance(p)
            while goparser_tok(p) != gotoken.RPAREN and goparser_tok(p) != gotoken.EOF and not p.failed {
                if goparser_tok(p) == gotoken.SEMICOLON then {
                    goparser_advance(p)
                } else {
                    let spec = goparser_parse_import_spec(p)
                    specs.push(spec)
                    file.Imports.push(spec)
                    if goparser_tok(p) == gotoken.SEMICOLON then { goparser_advance(p) }
                }
            }
            let rp = goparser_expect(p, gotoken.RPAREN, ")")
            rparen_pos = rp.pos
        } else {
            let spec = goparser_parse_import_spec(p)
            specs.push(spec)
            file.Imports.push(spec)
        }
        let decl = GoAstNode.node_genDecl(value: GoGenDecl(Doc: Option.none, TokPos: import_pos, Tok: gotoken.IMPORT, Lparen: lparen_pos, Specs: specs, Rparen: rparen_pos))
        file.Decls.push(decl)
        while goparser_tok(p) == gotoken.SEMICOLON {
            goparser_advance(p)
        }
    }
    if (mode & GOPARSER_IMPORTSONLY) != 0 then {
        if p.failed then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "parser: " + p.message))
        }
        return Result.ok(value: file)
    }
    while goparser_tok(p) != gotoken.EOF and not p.failed {
        let tok = goparser_tok(p)
        let pos = goparser_pos_at(p, 0)
        if tok == gotoken.SEMICOLON then {
            goparser_advance(p)
        } else if tok == gotoken.FUNC then {
            goparser_advance(p)
            let decl = goparser_parse_func_decl(p, pos)
            file.Decls.push(decl)
        } else if tok == gotoken.TYPE then {
            goparser_advance(p)
            let name_tok = goparser_expect(p, gotoken.IDENT, "type name")
            let mutable assign_pos = 0
            if goparser_tok(p) == gotoken.ASSIGN then {
                assign_pos = goparser_pos_at(p, 0)
                goparser_advance(p)
            }
            let t = goparser_parse_type(p)
            let spec = GoAstNode.node_typeSpec(value: GoTypeSpec(Doc: Option.none, Name: GoIdent(NamePos: name_tok.pos, Name: name_tok.lit, Obj: Option.none), TypeParams: Option.none, Assign: assign_pos, Type: t, Comment: Option.none))
            let mutable specs: [GoAstNode] = []
            specs.push(spec)
            file.Decls.push(GoAstNode.node_genDecl(value: GoGenDecl(Doc: Option.none, TokPos: pos, Tok: gotoken.TYPE, Lparen: 0, Specs: specs, Rparen: 0)))
        } else if tok == gotoken.VAR or tok == gotoken.CONST then {
            goparser_advance(p)
            let mutable names: [GoIdent] = []
            let first_name = goparser_expect(p, gotoken.IDENT, "name")
            names.push(GoIdent(NamePos: first_name.pos, Name: first_name.lit, Obj: Option.none))
            while goparser_tok(p) == gotoken.COMMA and not p.failed {
                goparser_advance(p)
                let n = goparser_expect(p, gotoken.IDENT, "name")
                names.push(GoIdent(NamePos: n.pos, Name: n.lit, Obj: Option.none))
            }
            let mutable typ: Option<GoAstNode> = Option.none
            if goparser_type_start(goparser_tok(p)) then {
                typ = Option.some(value: goparser_parse_type(p))
            }
            let mutable values: [GoAstNode] = []
            if goparser_tok(p) == gotoken.ASSIGN then {
                goparser_advance(p)
                values = goparser_expr_list(p)
            }
            let spec = GoAstNode.node_valueSpec(value: GoValueSpec(Doc: Option.none, Names: names, Type: typ, Values: values, Comment: Option.none))
            let mutable specs: [GoAstNode] = []
            specs.push(spec)
            file.Decls.push(GoAstNode.node_genDecl(value: GoGenDecl(Doc: Option.none, TokPos: pos, Tok: tok, Lparen: 0, Specs: specs, Rparen: 0)))
        } else {
            goparser_fail(p, "expected declaration, found " + gotoken.token_string(tok) + " at offset " + string(pos))
        }
        while goparser_tok(p) == gotoken.SEMICOLON {
            goparser_advance(p)
        }
    }
    if p.failed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "parser: " + p.message))
    }
    return Result.ok(value: file)
}

function goparser_parse_expr_from(fset: integer, filename: string, src: string, mode: integer) -> Result<GoAstNode, Error> {
    let input = goparser_tokenize(src, false)
    let mutable p = GoParserState(tokens: input.tokens, index: 0, failed: false, message: "")
    let node = goparser_parse_expr_prec(p, 0)
    if not p.failed and goparser_tok(p) != gotoken.EOF then {
        goparser_fail(p, "unexpected token " + gotoken.token_string(goparser_tok(p)) + " after expression")
    }
    if p.failed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "parser: " + p.message))
    }
    return Result.ok(value: node)
}

function goparser_parse_expr(src: string) -> Result<GoAstNode, Error> {
    return goparser_parse_expr_from(0, "", src, 0)
}

function goparser_parse_dir(dir: string, filter: function(string) -> boolean, mode: integer) -> Result<GoPackage, Error> {
    let listed = filesystem.list_directory(dir)
    let mutable entries: [DirEntry] = []
    when listed is {
        Result.ok(value: items) => { entries = items }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable files: [GoAstNode] = []
    let mutable package_name = ""
    let mutable i = 0
    while i < entries.length() {
        let name = entries[i].name
        if entries[i].is_file and strings.ends_with(name, ".go") then {
            let mutable include = true
            if filter(name) == false then { include = false }
            if include then {
                let full = dir + "/" + name
                let content = filesystem.read_text(full)
                when content is {
                    Result.ok(value: text) => {
                        let parsed = goparser_parse_file(0, name, text, mode)
                        when parsed is {
                            Result.ok(value: file) => {
                                if package_name.length() == 0 then { package_name = file.Name.Name }
                                files.push(GoAstNode.node_file(value: file))
                            }
                            Result.error(problem: e) => { return Result.error(problem: e) }
                        }
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
        }
        i += 1
    }
    let pkg = GoPackage(Name: package_name, Scope: GoScope(Outer: Option.none, Objects: []), Imports: [], Files: files)
    return Result.ok(value: pkg)
}
