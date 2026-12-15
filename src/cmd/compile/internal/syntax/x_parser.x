// Copyright 2026 The X Language Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/syntax/x_parser.x
module syntax

import fmt
import io
import path
import strconv
import strings

struct XToken {
    tok: XTok,
    lit: string,
    bad: boolean,
    kind: LitKind,
    op: Operator,
    prec: integer,
    line: uint,
    col: uint,
}

struct XDirective {
    tok_idx: integer,
    line: uint,
    col: uint,
    text: string,
    blank: boolean,
}

struct XParser {
    file: &PosBase,
    base: &PosBase,
    errh: ErrorHandler,
    pragh: PragmaHandler,
    mode: Mode,
    first: Error,
    errcnt: integer,
    tokens: [XToken],
    idx: integer,
    directives: [XDirective],
    dir_idx: integer,
    pragma: Pragma,
    tok: XTok,
    lit: string,
    bad: boolean,
    kind: LitKind,
    op: Operator,
    prec: integer,
    line: uint,
    col: uint,
    fnest: integer,
    xnest: integer,
    speculative: integer,
    pending_gt: integer,
    angle_depth: integer,
    last_line: uint,
    synth_seq: integer,
    stop_at_pattern_or: boolean,
    has_skipped_targets: boolean,
}

function parse_x(base: &PosBase, src: io::Reader, errh: ErrorHandler, pragh: PragmaHandler, mode: Mode) -> (_: &File, mutable first: Error) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                {
                    let (err, ok) = try_as<ErrorValue>(r)
                    if ok {
                        first = err
                        return
                    }
                }
                panic(r)
            }
        }
    }()
    let mutable p = XParser {}
    p.init(base, src, errh, pragh, mode)
    let f = p.parse_file()
    if p.errcnt > 0 and p.first != nil and f != nil and f.pkg_name == nil {
        return (nil, p.first)
    }
    return (f, p.first)
}

function (mutable p: &XParser).init(base: &PosBase, src: io::Reader, errh: ErrorHandler, pragh: PragmaHandler, mode: Mode) {
    p.file = base
    p.base = base
    p.errh = errh
    p.pragh = pragh
    p.mode = mode
    let mutable sc = XScanner {}
    sc.init(src, function(line: uint, col: uint, msg: string) {
        p.error_at(p.pos_at(line, col), msg)
    }, function(line: uint, col: uint, text: string, blank: boolean) {
        p.directives = p.directives.appending(XDirective { tok_idx: p.tokens.length(), line: line, col: col, text: text, blank: blank })
    })
    loop {
        sc.next()
        let tok = XToken { tok: sc.tok, lit: sc.lit, bad: sc.bad, kind: sc.kind, op: sc.op, prec: sc.prec, line: sc.line, col: sc.col }
        p.tokens = p.tokens.appending(tok)
        if sc.tok == XT_EOF {
            break
        }
    }
    p.idx = 0
    p.dir_idx = 0
    p.sync_cur()
}

function (mutable p: &XParser).sync_cur() {
    if p.idx >= p.tokens.length() {
        let last = p.tokens[p.tokens.length() - 1]
        p.tok = XT_EOF
        p.lit = ""
        p.bad = false
        p.kind = 0
        p.op = 0
        p.prec = 0
        p.line = last.line
        p.col = last.col
        return
    }
    let t = p.tokens[p.idx]
    p.tok = t.tok
    p.lit = t.lit
    p.bad = t.bad
    p.kind = t.kind
    p.op = t.op
    p.prec = t.prec
    p.line = t.line
    p.col = t.col
}

function (mutable p: &XParser).consume_directives_up_to(tok_idx: integer) {
    if p.pragh == nil {
        return
    }
    while p.dir_idx < p.directives.length() and p.directives[p.dir_idx].tok_idx <= tok_idx {
        let d = p.directives[p.dir_idx]
        p.dir_idx += 1
        p.pragma = p.pragh(p.pos_at(d.line, d.col), d.blank, d.text, p.pragma)
    }
}

function (mutable p: &XParser).skip_directives_up_to(tok_idx: integer) {
    while p.dir_idx < p.directives.length() and p.directives[p.dir_idx].tok_idx <= tok_idx {
        p.dir_idx += 1
    }
    p.pragma = nil
}

function (mutable p: &XParser).consume_directives_up_to_cur() {
    p.consume_directives_up_to(p.idx)
}

function (mutable p: &XParser).next() {
    if p.idx < p.tokens.length() {
        p.last_line = p.tokens[p.idx].line
    }
    if p.idx < p.tokens.length() - 1 {
        p.idx += 1
    }
    p.sync_cur()
    if p.fnest > 0 or p.xnest > 0 {
        p.consume_directives_up_to_cur()
    }
}

struct XParserState {
    idx: integer,
    dir_idx: integer,
    pragma: Pragma,
    pending_gt: integer,
    angle_depth: integer,
    last_line: uint,
}

function (p: &XParser).save() -> XParserState {
    return XParserState {
        idx: p.idx,
        dir_idx: p.dir_idx,
        pragma: p.pragma,
        pending_gt: p.pending_gt,
        angle_depth: p.angle_depth,
        last_line: p.last_line,
    }
}

function (mutable p: &XParser).restore(st: XParserState) {
    p.idx = st.idx
    p.dir_idx = st.dir_idx
    p.pragma = st.pragma
    p.pending_gt = st.pending_gt
    p.angle_depth = st.angle_depth
    p.last_line = st.last_line
    p.sync_cur()
}

function (p: &XParser).at_closing_angle() -> boolean {
    return p.pending_gt > 0 or (p.tok == XT_OP and (p.op == GTR or p.op == SHR))
}

function (mutable p: &XParser).consume_closing_angle() -> boolean {
    if p.pending_gt > 0 {
        p.pending_gt -= 1
        return true
    }
    if p.tok == XT_OP and p.op == GTR {
        p.next()
        return true
    }
    if p.tok == XT_OP and p.op == SHR {
        p.next()
        p.pending_gt += 1
        return true
    }
    return false
}

function (p: &XParser).peek_tok(offset: integer) -> XToken {
    let mutable i = p.idx + offset
    if i < 0 {
        i = 0
    }
    if i >= p.tokens.length() {
        return p.tokens[p.tokens.length() - 1]
    }
    return p.tokens[i]
}

function (p: &XParser).pos_at(line: uint, col: uint) -> Pos {
    return make_pos(p.base, line, col)
}

function (mutable p: &XParser).pos() -> Pos {
    return p.pos_at(p.line, p.col)
}

function (mutable p: &XParser).error_at(pos: Pos, msg: string) {
    if p.speculative > 0 {
        p.errcnt += 1
        return
    }
    let err = ErrorValue { pos: pos, msg: msg }
    if p.first == nil {
        p.first = err
    }
    p.errcnt += 1
    if p.errh == nil {
        panic(p.first)
    }
    p.errh(err)
}

function (mutable p: &XParser).syntax_error(mutable msg: string) {
    let pos = p.pos()
    if p.tok == XT_EOF {
        msg = "syntax error: unexpected EOF"
    } else {
        msg = "syntax error: " + msg + " (got " + p.tok.string() + " " + fmt::sprintf("%q", p.lit) + ")"
    }
    p.error_at(pos, msg)
}

function (mutable p: &XParser).got(tok: XTok) -> boolean {
    if p.tok == tok {
        p.next()
        return true
    }
    return false
}

function (mutable p: &XParser).want(tok: XTok) {
    if not p.got(tok) {
        p.syntax_error("expected " + tok.string())
    }
}

function (mutable p: &XParser).got_assign() -> boolean {
    if p.tok == XT_ASSIGN {
        p.next()
        return true
    }
    return false
}

function (mutable p: &XParser).take_pragma() -> Pragma {
    p.consume_directives_up_to_cur()
    let prag = p.pragma
    p.pragma = nil
    return prag
}

function (mutable p: &XParser).clear_pragma() {
    if p.pragma != nil {
        if p.pragh != nil {
            p.pragh(p.pos(), false, "", p.pragma)
        }
        p.pragma = nil
    }
}

function (p: &XParser).new_name(pos: Pos, val: string) -> &Name {
    let mutable n = &Name {}
    n.expr.node.pos_field = pos
    n.value = val
    return n
}

function (mutable p: &XParser).synth_ident(prefix: string) -> string {
    p.synth_seq += 1
    return fmt::sprintf("__x_%s_%d", prefix, p.synth_seq)
}

function (mutable p: &XParser).advance(follow: [XTok]...) {
    while p.tok != XT_EOF {
        for f in follow {
            if p.tok == f {
                return
            }
        }
        p.next()
    }
}

// XParser.is_contextual_ident reports whether current token can be used as an identifier name.
function (p: &XParser).is_contextual_ident() -> boolean {
    when p.tok is {
        XT_NAME | XT_ALIAS | XT_AS | XT_IS | XT_IN | XT_WAIT | XT_LABEL_KW | XT_PUBLIC | XT_PRIVATE | XT_TYPE | XT_STRUCT | XT_INTERFACE | XT_EXTENDS | XT_RACE | XT_JUMP => {
            return true
        }
    }
    return false
}

function (p: &XParser).is_member_name() -> boolean {
    if p.tok == XT_NAME {
        return true
    }
    when p.tok is {
        XT_ALIAS | XT_AS | XT_IS | XT_IN | XT_WAIT | XT_LABEL_KW | XT_PUBLIC | XT_PRIVATE | XT_STRUCT | XT_INTERFACE | XT_EXTENDS | XT_RACE | XT_JUMP | XT_TYPE | XT_LOOP | XT_AND_KW | XT_OR_KW | XT_NOT_KW | XT_MODULE | XT_IMPORT | XT_EXPORT | XT_CONST | XT_FUNCTION | XT_DEFER | XT_RETURN | XT_BREAK | XT_CONTINUE | XT_IF | XT_ELSE | XT_WHEN | XT_WHILE | XT_FOR | XT_LET | XT_MUTABLE | XT_TRUE | XT_FALSE | XT_NIL | XT_EXTERN | XT_CONCURRENTLY => {
            return true
        }
    }
    return false
}

function (mutable p: &XParser).parse_ident(allow_ctx: boolean) -> &Name {
    let pos = p.pos()
    if p.tok == XT_NAME or (allow_ctx and p.is_contextual_ident()) {
        let val = p.lit
        p.next()
        return p.new_name(pos, val)
    }
    p.syntax_error("expected identifier")
    return p.new_name(pos, "_")
}

function (mutable p: &XParser).parse_member_ident() -> &Name {
    let pos = p.pos()
    if p.is_member_name() {
        let val = p.lit
        p.next()
        return p.new_name(pos, val)
    }
    p.syntax_error("expected member identifier")
    return p.new_name(pos, "_")
}

function (mutable p: &XParser).skip_semi() {
    while p.tok == XT_SEMI {
        p.next()
    }
}

function (mutable p: &XParser).expect_semi() {
    when p.tok is {
        XT_SEMI => {
            p.next()
        }
        XT_RBRACE | XT_RPAREN | XT_EOF => {
        }
        _ => {
            if p.line > p.last_line and p.last_line > 0 {
                return
            }
            p.syntax_error("expected semicolon or newline")
            p.advance(XT_SEMI, XT_RBRACE, XT_EOF)
            p.got(XT_SEMI)
        }
    }
}

function (mutable p: &XParser).parse_file() -> &File {
    let mutable f = &File {}
    f.is_x_file = true
    f.node.pos_field = p.pos()
    p.consume_directives_up_to_cur()
    p.skip_semi()
    if p.got(XT_MODULE) {
        f.pragma = p.take_pragma()
        let (_, pkg_name) = p.parse_module_path()
        f.pkg_name = p.new_name(p.pos(), pkg_name)
        p.expect_semi()
    } else {
        p.syntax_error("expected module declaration")
        return nil
    }
    p.skip_semi()
    while p.tok != XT_EOF {
        let prev_idx = p.idx
        let decls = p.parse_top_level_decl()
        f.decl_list = f.decl_list.extend(decls)
        p.skip_semi()
        if p.idx == prev_idx {
            p.next()
        }
    }
    p.consume_directives_up_to(p.tokens.length())
    p.clear_pragma()
    f.eof = p.pos()
    f.has_skipped_targets = p.has_skipped_targets
    return f
}

function (mutable p: &XParser).parse_module_path() -> (string, string) {
    let mutable import_path: string = ""
    let mutable segs: [string] = nil
    let read_seg = function() -> string {
        if p.is_member_name() or p.tok == XT_LIT {
            let s = p.lit
            p.next()
            return s
        }
        p.syntax_error("expected module path segment")
        return ""
    }
    segs = segs.appending(read_seg())
    loop {
        if p.got(XT_DOT) {
            segs = segs.appending(read_seg())
            continue
        }
        if p.tok == XT_LIT and strings::has_prefix(p.lit, ".") {
            segs = segs.appending(strings::trim_prefix(p.lit, "."))
            p.next()
            continue
        }
        break
    }
    if segs.length() == 2 and segs[0] == "std" and segs[1] == "unsafe" {
        return ("unsafe", "unsafe")
    }
    let mutable normalized: [string] = nil
    {
        let mutable i = 0
        while i < segs.length() {
            let seg = segs[i]
            if seg == "golang" and i + 1 < segs.length() and segs[i + 1] == "org" {
                normalized = normalized.appending("golang.org")
                i += 1
                i += 1
                continue
            }
            if seg.length() > 0 and seg[0] == 'v' and i + 1 < segs.length() and segs[i + 1].length() > 0 and is_decimal_rune(segs[i + 1][0] as character) {
                let mutable v = seg
                while i + 1 < segs.length() and segs[i + 1].length() > 0 and (is_decimal_rune(segs[i + 1][0] as character) or segs[i + 1][0] == '.') {
                    i += 1
                    if segs[i][0] == '.' {
                        v += segs[i]
                    } else {
                        v += "." + segs[i]
                    }
                }
                normalized = normalized.appending(v)
                i += 1
                continue
            }
            if seg.length() > 0 and seg[0] == '.' and normalized.length() > 0 {
                normalized[normalized.length() - 1] += seg
                i += 1
                continue
            }
            normalized = normalized.appending(seg)
            i += 1
        }
    }
    import_path = path::join(normalized...)
    let mutable last = normalized[normalized.length() - 1]
    last = strings::new_replacer(".", "_", "-", "_").replace(last)
    return (import_path, last)
}

function is_decimal_rune(r: character) -> boolean {
    return '0' <= r and r <= '9'
}

function (mutable p: &XParser).parse_top_level_decl() -> [Decl] {
    if p.tok == XT_IMPORT {
        p.consume_directives_up_to_cur()
        p.next()
        let prag = p.take_pragma()
        let pos = p.pos()
        let mutable imp_path: string = ""
        if p.tok == XT_LIT and p.kind == STRING_LIT {
            {
                let (uq, err) = strconv::unquote(p.lit)
                if err == nil {
                    imp_path = uq
                } else {
                    imp_path = p.lit
                }
            }
            p.next()
        } else {
            (imp_path, _) = p.parse_module_path()
        }
        let mutable local: &Name = nil
        if p.got(XT_AS) {
            if p.tok == XT_DOT {
                local = p.new_name(p.pos(), ".")
                p.next()
            } else {
                local = p.parse_ident(true)
            }
        }
        p.expect_semi()
        let mutable d = &ImportDecl {}
        d.decl.node.pos_field = pos
        d.pragma = prag
        d.local_pkg_name = local
        d.path = &BasicLit { value: strconv::quote(imp_path), kind: STRING_LIT, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        return [d]
    }
    let mutable keep_target = true
    while p.tok == XT_AT {
        if not p.parse_attribute() {
            keep_target = false
        }
        p.skip_semi()
    }
    if keep_target {
        p.consume_directives_up_to_cur()
    } else {
        p.skip_directives_up_to(p.idx)
    }
    let mutable exported = false
    if p.got(XT_EXPORT) {
        exported = true
    }
    if not keep_target {
        p.has_skipped_targets = true
        p.pragma = nil
        _ = p.parse_after_export_decl(exported, true)
        p.skip_directives_up_to(p.idx)
        return nil
    }
    return p.parse_after_export_decl(exported, true)
}

function (mutable p: &XParser).parse_attribute() -> boolean {
    p.want(XT_AT)
    let name = p.parse_ident(true)
    let mutable keep = true
    if p.got(XT_LPAREN) {
        if name.value == "target" {
            keep = p.parse_and_eval_target_attr()
        } else {
            let mutable depth = 1
            while p.tok != XT_EOF and depth > 0 {
                if p.tok == XT_LPAREN {
                    depth += 1
                } else if p.tok == XT_RPAREN {
                    depth -= 1
                }
                p.next()
            }
        }
    }
    return keep
}

function (mutable p: &XParser).parse_after_export_decl(exported: boolean, top_level: boolean) -> [Decl] {
    let mutable flag = EXPORT_PRIVATE
    if not top_level {
        flag = EXPORT_DEFAULT
    } else if exported {
        flag = EXPORT_PUBLIC
    }
    when p.tok is {
        XT_STRUCT => {
            return [p.parse_struct_decl(flag)]
        }
        XT_INTERFACE => {
            return [p.parse_interface_decl(flag)]
        }
        XT_TYPE => {
            return [p.parse_type_decl(flag, false)]
        }
        XT_ALIAS => {
            return [p.parse_type_decl(flag, true)]
        }
        XT_CONST => {
            return [p.parse_const_decl(flag)]
        }
        XT_LET => {
            return [p.parse_var_decl(flag, top_level)]
        }
        XT_EXTERN => {
            p.next()
            p.want(XT_FUNCTION)
            return [p.parse_func_decl(flag, true)]
        }
        XT_FUNCTION => {
            p.next()
            return [p.parse_func_decl(flag, false)]
        }
        _ => {
            p.syntax_error("expected declaration")
            p.advance(XT_SEMI, XT_RBRACE, XT_EOF)
            p.clear_pragma()
            return nil
        }
    }
}

function (mutable p: &XParser).parse_type_parameters() -> [&Field] {
    if p.tok != XT_OP or p.op != LSS {
        return nil
    }
    p.next()
    p.angle_depth += 1
    defer function() {
        p.angle_depth -= 1
    }()
    let mutable params: [&Field] = nil
    while p.tok != XT_EOF and not p.at_closing_angle() {
        let pos = p.pos()
        let name = p.parse_ident(true)
        let mutable typ: Expr = nil
        if p.got(XT_COLON) {
            typ = p.parse_constraint_type()
        } else {
            typ = p.new_name(pos, "any")
        }
        params = params.appending(&Field { name: name, type: typ, node: Node_inner { pos_field: pos } })
        if p.pending_gt > 0 or not p.got(XT_COMMA) {
            break
        }
    }
    if not p.consume_closing_angle() {
        p.syntax_error("expected '>' after type parameters")
    }
    return params
}

function (mutable p: &XParser).maybe_type_parameters() -> [&Field] {
    if p.tok == XT_OP and p.op == LSS {
        return p.parse_type_parameters()
    }
    return nil
}

// XParser.wrap_constraint_term wraps primitive Go basic types and unnamed composite types
// in `~T` inside union constraints / type parameter constraints so named
// X newtypes (`type MyInt = integer`) satisfy `Ordered` / `<S: [E]>`.
function (mutable p: &XParser).wrap_constraint_term(e: Expr) -> Expr {
    when e is {
        &Operation as t => {
            if t.op == OR {
                t.x = p.wrap_constraint_term(t.x)
                t.y = p.wrap_constraint_term(t.y)
                return t
            }
            return t
        }
        &SliceType | &ArrayType | &MapType | &ChanType | &FuncType | &StructType => {
            return &Operation { op: TILDE, x: e, expr: Expr_inner { node: Node_inner { pos_field: start_pos(e) } } }
        }
        &Name as t => {
            when t.value is {
                "int" | "int8" | "int16" | "int32" | "int64" | "uint" | "uint8" | "uint16" | "uint32" | "uint64" | "uintptr" | "float32" | "float64" | "complex64" | "complex128" | "bool" | "byte" | "rune" | "string" => {
                    return &Operation { op: TILDE, x: e, expr: Expr_inner { node: Node_inner { pos_field: start_pos(e) } } }
                }
            }
        }
    }
    return e
}

function (mutable p: &XParser).parse_constraint_type() -> Expr {
    let t = p.parse_type()
    return p.wrap_constraint_term(t)
}

function (mutable p: &XParser).parse_struct_decl(flag: uint8) -> &TypeDecl {
    let pos = p.pos()
    let prag = p.take_pragma()
    p.want(XT_STRUCT)
    let mutable name = p.parse_ident(true)
    name.export_flag = flag
    let tparams = p.maybe_type_parameters()
    let st = p.parse_struct_body()
    p.expect_semi()
    return &TypeDecl {
        pragma: prag,
        name: name,
        t_param_list: tparams,
        type: st,
        decl: Decl_inner { node: Node_inner { pos_field: pos } },
    }
}

function (mutable p: &XParser).parse_struct_body() -> &StructType {
    let pos = p.pos()
    p.want(XT_LBRACE)
    let mutable st = &StructType {}
    st.expr.node.pos_field = pos
    p.skip_semi()
    while p.tok != XT_RBRACE and p.tok != XT_EOF {
        let fpos = p.pos()
        let mutable fflag = EXPORT_PRIVATE
        if p.peek_tok(1).tok != XT_COLON {
            when {
                p.got(XT_EXPORT) | p.got(XT_PUBLIC) => {
                    fflag = EXPORT_PUBLIC
                }
                p.got(XT_PRIVATE) => {
                    fflag = EXPORT_PRIVATE
                }
            }
        }
        let mutable fname = p.parse_member_ident()
        fname.export_flag = fflag
        p.want(XT_COLON)
        let ftype = p.parse_type()
        let mutable tag: &BasicLit = nil
        if p.tok == XT_LIT and p.kind == STRING_LIT {
            tag = &BasicLit { value: p.lit, kind: STRING_LIT, bad: p.bad, expr: Expr_inner { node: Node_inner { pos_field: p.pos() } } }
            p.next()
        }
        st.field_list = st.field_list.appending(&Field { name: fname, type: ftype, node: Node_inner { pos_field: fpos } })
        if tag != nil {
            while st.tag_list.length() < st.field_list.length() - 1 {
                st.tag_list = st.tag_list.appending(nil)
            }
            st.tag_list = st.tag_list.appending(tag)
        }
        if p.tok == XT_COMMA or p.tok == XT_SEMI {
            p.next()
            p.skip_semi()
        } else {
            break
        }
    }
    p.want(XT_RBRACE)
    return st
}

function (mutable p: &XParser).parse_interface_decl(flag: uint8) -> &TypeDecl {
    let pos = p.pos()
    let prag = p.take_pragma()
    p.want(XT_INTERFACE)
    let mutable name = p.parse_ident(true)
    name.export_flag = flag
    let tparams = p.maybe_type_parameters()
    let mutable it = &InterfaceType {}
    it.expr.node.pos_field = p.pos()
    if p.got(XT_ASSIGN) {
        let rhs = p.parse_constraint_type()
        it.method_list = it.method_list.appending(&Field { name: nil, type: rhs, node: Node_inner { pos_field: start_pos(rhs) } })
        p.expect_semi()
        return &TypeDecl {
            pragma: prag,
            name: name,
            t_param_list: tparams,
            type: it,
            decl: Decl_inner { node: Node_inner { pos_field: pos } },
        }
    }
    if p.got(XT_EXTENDS) {
        loop {
            let epos = p.pos()
            let etyp = p.parse_constraint_type()
            it.method_list = it.method_list.appending(&Field { name: nil, type: etyp, node: Node_inner { pos_field: epos } })
            if not p.got(XT_COMMA) {
                break
            }
        }
    }
    p.parse_interface_methods_into(it)
    p.expect_semi()
    return &TypeDecl {
        pragma: prag,
        name: name,
        t_param_list: tparams,
        type: it,
        decl: Decl_inner { node: Node_inner { pos_field: pos } },
    }
}

function (mutable p: &XParser).parse_interface_methods_into(mutable it: &InterfaceType) {
    p.want(XT_LBRACE)
    p.skip_semi()
    while p.tok != XT_RBRACE and p.tok != XT_EOF {
        let prev_idx = p.idx
        let mutable mflag = EXPORT_PUBLIC
        if p.peek_tok(1).tok == XT_FUNCTION {
            when {
                p.got(XT_EXPORT) | p.got(XT_PUBLIC) => {
                    mflag = EXPORT_PUBLIC
                }
                p.got(XT_PRIVATE) => {
                    mflag = EXPORT_PRIVATE
                }
            }
        }
        if p.got(XT_FUNCTION) {
            let mpos = p.pos()
            let mutable mname = p.parse_member_ident()
            mname.export_flag = mflag
            let ft = p.parse_func_signature()
            it.method_list = it.method_list.appending(&Field { name: mname, type: ft, node: Node_inner { pos_field: mpos } })
        } else {
            let epos = p.pos()
            let etyp = p.parse_constraint_type()
            it.method_list = it.method_list.appending(&Field { name: nil, type: etyp, node: Node_inner { pos_field: epos } })
        }
        if p.tok == XT_COMMA or p.tok == XT_SEMI {
            p.next()
            p.skip_semi()
        } else if p.idx == prev_idx {
            p.next()
        }
    }
    p.want(XT_RBRACE)
}

function (mutable p: &XParser).parse_type_decl(flag: uint8, is_alias: boolean) -> &TypeDecl {
    let pos = p.pos()
    let prag = p.take_pragma()
    p.next()
    let mutable name = p.parse_ident(true)
    name.export_flag = flag
    let tparams = p.maybe_type_parameters()
    p.want(XT_ASSIGN)
    let typ = p.parse_type()
    p.expect_semi()
    return &TypeDecl {
        pragma: prag,
        name: name,
        t_param_list: tparams,
        alias: is_alias,
        type: typ,
        decl: Decl_inner { node: Node_inner { pos_field: pos } },
    }
}

function (mutable p: &XParser).parse_const_decl(flag: uint8) -> &ConstDecl {
    let pos = p.pos()
    let prag = p.take_pragma()
    p.want(XT_CONST)
    let mutable name = p.parse_ident(true)
    name.export_flag = flag
    let mutable typ: Expr = nil
    if p.got(XT_COLON) {
        typ = p.parse_type()
    }
    p.want(XT_ASSIGN)
    let val = p.parse_expr()
    p.expect_semi()
    return &ConstDecl {
        pragma: prag,
        name_list: [name],
        type: typ,
        values: val,
        decl: Decl_inner { node: Node_inner { pos_field: pos } },
    }
}

function (mutable p: &XParser).parse_var_decl(flag: uint8, top_level: boolean) -> &VarDecl {
    let pos = p.pos()
    let prag = p.take_pragma()
    p.want(XT_LET)
    if p.got(XT_LPAREN) {
        let mutable names: [&Name] = nil
        while p.tok != XT_RPAREN and p.tok != XT_EOF {
            let mut = p.got(XT_MUTABLE)
            let mutable nm = p.parse_ident(true)
            nm.export_flag = flag
            nm.mutable = mut
            names = names.appending(nm)
            if not p.got(XT_COMMA) {
                break
            }
        }
        p.want(XT_RPAREN)
        let mutable val: Expr = nil
        if p.got_assign() {
            val = p.parse_expr_list_or_tuple()
        }
        p.expect_semi()
        return &VarDecl { pragma: prag, name_list: names, values: val, decl: Decl_inner { node: Node_inner { pos_field: pos } } }
    }
    let mut = p.got(XT_MUTABLE)
    let mutable name = p.parse_ident(true)
    name.export_flag = flag
    name.mutable = mut
    let mutable typ: Expr = nil
    if p.got(XT_COLON) {
        typ = p.parse_type()
    }
    let mutable val: Expr = nil
    if p.got_assign() {
        val = p.parse_expr()
    }
    if not top_level and typ == nil and val == nil {
        p.syntax_error("local let declaration needs type or initializer")
    }
    p.expect_semi()
    return &VarDecl {
        pragma: prag,
        name_list: [name],
        type: typ,
        values: val,
        decl: Decl_inner { node: Node_inner { pos_field: pos } },
    }
}

function (mutable p: &XParser).parse_func_decl(flag: uint8, is_extern: boolean) -> &FuncDecl {
    let pos = p.pos()
    let prag = p.take_pragma()
    let mutable recv: &Field = nil
    if p.tok == XT_LPAREN {
        recv = p.parse_receiver()
        p.want(XT_DOT)
    }
    let mutable name = p.parse_member_ident()
    if recv == nil {
        name.export_flag = flag
    } else {
        name.export_flag = flag
    }
    let tparams = p.maybe_type_parameters()
    let ft = p.parse_func_signature()
    let mutable body: &BlockStmt = nil
    if is_extern {
        p.expect_semi()
    } else {
        p.fnest += 1
        body = p.parse_block_stmt()
        p.fnest -= 1
        if p.mode & CHECK_BRANCHES != 0 and body != nil and p.errcnt == 0 {
            check_branches(body, p.errh)
        }
        p.expect_semi()
    }
    return &FuncDecl {
        pragma: prag,
        recv: recv,
        name: name,
        t_param_list: tparams,
        type: ft,
        body: body,
        decl: Decl_inner { node: Node_inner { pos_field: pos } },
    }
}

function (mutable p: &XParser).parse_receiver() -> &Field {
    let pos = p.pos()
    p.want(XT_LPAREN)
    let mut = p.got(XT_MUTABLE)
    if p.is_contextual_ident() and p.peek_tok(1).tok == XT_COLON {
        let mutable rname = p.parse_ident(true)
        rname.mutable = mut
        p.want(XT_COLON)
        let rtyp = p.parse_type()
        p.want(XT_RPAREN)
        return &Field { name: rname, type: rtyp, node: Node_inner { pos_field: pos } }
    }
    let rtyp = p.parse_type()
    p.want(XT_RPAREN)
    return &Field { name: nil, type: rtyp, node: Node_inner { pos_field: pos } }
}

function (mutable p: &XParser).parse_func_signature() -> &FuncType {
    let pos = p.pos()
    let params = p.parse_param_list()
    let mutable results: [&Field] = nil
    if p.got(XT_ARROW) {
        results = p.parse_return_types()
    }
    return &FuncType { param_list: params, result_list: results, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
}

function (mutable p: &XParser).parse_param_list() -> [&Field] {
    p.want(XT_LPAREN)
    let mutable params: [&Field] = nil
    while p.tok != XT_RPAREN and p.tok != XT_EOF {
        let ppos = p.pos()
        let mut = p.got(XT_MUTABLE)
        let mutable pname: &Name = nil
        let mutable ptyp: Expr = nil
        if p.is_contextual_ident() and p.peek_tok(1).tok == XT_COLON {
            pname = p.parse_ident(true)
            pname.mutable = mut
            p.want(XT_COLON)
            ptyp = p.parse_type()
        } else {
            ptyp = p.parse_type()
        }
        if p.got(XT_DOTS) {
            {
                let (sl, ok) = try_as<&SliceType>(ptyp)
                if ok {
                    ptyp = &DotsType { elem: sl.elem, expr: Expr_inner { node: Node_inner { pos_field: sl.expr.node.pos_field } } }
                } else {
                    ptyp = &DotsType { elem: ptyp, expr: Expr_inner { node: Node_inner { pos_field: start_pos(ptyp) } } }
                }
            }
        }
        params = params.appending(&Field { name: pname, type: ptyp, node: Node_inner { pos_field: ppos } })
        if not p.got(XT_COMMA) {
            break
        }
    }
    p.want(XT_RPAREN)
    return params
}

function (mutable p: &XParser).parse_return_types() -> [&Field] {
    if p.tok == XT_LPAREN {
        let st = p.save()
        p.next()
        p.speculative += 1
        let save_err = p.errcnt
        let mutable fields: [&Field] = nil
        while p.tok != XT_RPAREN and p.tok != XT_EOF {
            let fpos = p.pos()
            let mutable fname: &Name = nil
            if p.got(XT_MUTABLE) {
                fname = p.parse_ident(true)
                fname.mutable = true
                p.want(XT_COLON)
            } else if p.is_contextual_ident() and p.peek_tok(1).tok == XT_COLON {
                fname = p.parse_ident(true)
                fname.mutable = true
                p.want(XT_COLON)
            }
            let ftyp = p.parse_type()
            fields = fields.appending(&Field { name: fname, type: ftyp, node: Node_inner { pos_field: fpos } })
            if not p.got(XT_COMMA) {
                break
            }
        }
        let matched = p.errcnt == save_err and p.got(XT_RPAREN) and p.tok != XT_ARROW
        p.speculative -= 1
        if matched {
            return fields
        }
        p.errcnt = save_err
        p.restore(st)
    }
    if p.tok == XT_NAME and p.lit == "unit" and p.peek_tok(1).tok != XT_COLON_COLON {
        p.next()
        return nil
    }
    let tpos = p.pos()
    let rt = p.parse_type()
    return [&Field { type: rt, node: Node_inner { pos_field: tpos } }]
}

let x_builtin_type_map: {string: string} = {
    "integer": "int",
    "boolean": "bool",
    "character": "rune",
    "float": "float64",
    "complex32": "complex64",
    "complex64": "complex128",
    "Comparable": "comparable",
}

function map_unsafe_member(m: string) -> string {
    when m is {
        "sizeof" | "size_of" => {
            return "Sizeof"
        }
        "offsetof" | "offset_of" => {
            return "Offsetof"
        }
        "alignof" | "align_of" => {
            return "Alignof"
        }
        "add" => {
            return "Add"
        }
        "slice" => {
            return "Slice"
        }
        "slice_data" => {
            return "SliceData"
        }
        "string" => {
            return "String"
        }
        "string_data" => {
            return "StringData"
        }
        "Pointer" => {
            return "Pointer"
        }
        _ => {
            return m
        }
    }
}

function (mutable p: &XParser).parse_type() -> Expr {
    let mutable t = p.parse_non_union_type()
    while p.tok == XT_OP and p.op == OR {
        let pos = p.pos()
        p.next()
        let rhs = p.parse_non_union_type()
        t = &Operation { op: OR, x: t, y: rhs, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
    }
    return t
}

function (mutable p: &XParser).parse_non_union_type() -> Expr {
    when p.tok is {
        XT_AND => {
            let pos = p.pos()
            p.next()
            _ = p.got(XT_MUTABLE)
            let elem = p.parse_non_union_type()
            return &Operation { op: MUL, x: elem, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_OP => {
            if p.op == MUL {
                let pos = p.pos()
                p.next()
                let elem = p.parse_non_union_type()
                return &Operation { op: MUL, x: elem, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
            }
        }
        XT_STAR => {
            let pos = p.pos()
            p.next()
            let elem = p.parse_non_union_type()
            return &Operation { op: MUL, x: elem, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_TILDE => {
            let pos = p.pos()
            p.next()
            let elem = p.parse_non_union_type()
            return &Operation { op: TILDE, x: elem, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_LBRACK => {
            let pos = p.pos()
            p.next()
            let elem = p.parse_type()
            if p.got(XT_SEMI) {
                let length = p.parse_expr()
                p.want(XT_RBRACK)
                return &ArrayType { len: length, elem: elem, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
            }
            p.want(XT_RBRACK)
            return &SliceType { elem: elem, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_LBRACE => {
            let pos = p.pos()
            p.next()
            let key = p.parse_type()
            p.want(XT_COLON)
            let val = p.parse_type()
            p.want(XT_RBRACE)
            return &MapType { key: key, value: val, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_STRUCT => {
            p.next()
            return p.parse_struct_body()
        }
        XT_INTERFACE => {
            let pos = p.pos()
            p.next()
            let mutable it = &InterfaceType {}
            it.expr.node.pos_field = pos
            p.parse_interface_methods_into(it)
            return it
        }
        XT_FUNCTION => {
            p.next()
            return p.parse_func_signature()
        }
        XT_LPAREN => {
            return p.parse_paren_or_func_type()
        }
    }
    if p.tok == XT_NAME or p.is_contextual_ident() {
        let pos = p.pos()
        let name = p.lit
        p.next()
        if name == "unit" and p.tok != XT_COLON_COLON and not (p.tok == XT_OP and p.op == LSS) {
            return &StructType { expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
        if name == "Channel" and p.tok == XT_OP and p.op == LSS {
            p.next()
            p.angle_depth += 1
            let mutable dir = 0 as ChanDir
            if p.tok == XT_IN {
                p.next()
                dir = SEND_ONLY
            } else if p.tok == XT_NAME and p.lit == "out" {
                p.next()
                dir = RECV_ONLY
            }
            let elem = p.parse_type()
            p.angle_depth -= 1
            if not p.consume_closing_angle() {
                p.syntax_error("expected '>' in Channel<T>")
            }
            return &ChanType { dir: dir, elem: elem, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
        let mutable base: Expr = nil
        {
            let (mapped, ok) = x_builtin_type_map[name]
            if ok {
                base = p.new_name(pos, mapped)
            } else {
                base = p.new_name(pos, name)
            }
        }
        while p.got(XT_COLON_COLON) {
            let mpos = p.pos()
            let mutable member = p.parse_member_ident()
            {
                let (bn, ok) = try_as<&Name>(base)
                if ok and bn.value == "unsafe" {
                    member.value = map_unsafe_member(member.value)
                }
            }
            base = &SelectorExpr { x: base, sel: member, expr: Expr_inner { node: Node_inner { pos_field: mpos } } }
        }
        if p.tok == XT_OP and p.op == LSS {
            {
                let (targs, ok) = p.try_parse_type_args(p.angle_depth > 0)
                if ok {
                    if targs.length() == 1 {
                        base = &IndexExpr { x: base, index: targs[0], expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                    } else if targs.length() > 1 {
                        base = &IndexExpr { x: base, index: &ListExpr { elem_list: targs, expr: Expr_inner { node: Node_inner { pos_field: start_pos(targs[0]) } } }, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                    }
                }
            }
        }
        return base
    }
    p.syntax_error("expected type")
    p.next()
    return &BadExpr { expr: Expr_inner { node: Node_inner { pos_field: p.pos() } } }
}

function (mutable p: &XParser).parse_paren_or_func_type() -> Expr {
    let pos = p.pos()
    let st = p.save()
    p.want(XT_LPAREN)
    if p.got(XT_RPAREN) {
        p.want(XT_ARROW)
        let mutable results: [&Field] = nil
        let rt = p.parse_return_types()
        results = rt
        return &FuncType { result_list: results, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
    }
    p.speculative += 1
    let save_err = p.errcnt
    let mutable params: [&Field] = nil
    while p.tok != XT_RPAREN and p.tok != XT_EOF {
        let fpos = p.pos()
        _ = p.got(XT_MUTABLE)
        let mutable pname: &Name = nil
        if p.is_contextual_ident() and p.peek_tok(1).tok == XT_COLON {
            pname = p.parse_ident(true)
            p.want(XT_COLON)
        }
        let mutable ptyp = p.parse_type()
        if p.got(XT_DOTS) {
            {
                let (sl, ok) = try_as<&SliceType>(ptyp)
                if ok {
                    ptyp = &DotsType { elem: sl.elem, expr: Expr_inner { node: Node_inner { pos_field: sl.expr.node.pos_field } } }
                } else {
                    ptyp = &DotsType { elem: ptyp, expr: Expr_inner { node: Node_inner { pos_field: start_pos(ptyp) } } }
                }
            }
        }
        params = params.appending(&Field { name: pname, type: ptyp, node: Node_inner { pos_field: fpos } })
        if not p.got(XT_COMMA) {
            break
        }
    }
    let matched = p.errcnt == save_err and p.got(XT_RPAREN) and p.got(XT_ARROW)
    p.speculative -= 1
    if matched {
        let results = p.parse_return_types()
        return &FuncType { param_list: params, result_list: results, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
    }
    p.errcnt = save_err
    p.restore(st)
    p.want(XT_LPAREN)
    let inner = p.parse_type()
    p.want(XT_RPAREN)
    return &ParenExpr { x: inner, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
}

function (mutable p: &XParser).parse_type_arguments() -> [Expr] {
    p.next()
    let base_gt = p.pending_gt
    p.angle_depth += 1
    defer function() {
        p.angle_depth -= 1
    }()
    let mutable args: [Expr] = nil
    while p.tok != XT_EOF and not p.at_closing_angle() {
        args = args.appending(p.parse_type())
        if p.pending_gt > base_gt or not p.got(XT_COMMA) {
            break
        }
    }
    if not p.consume_closing_angle() {
        p.syntax_error("expected '>' after type arguments")
    }
    return args
}

function (mutable p: &XParser).try_parse_expr_type_args() -> ([Expr], boolean) {
    return p.try_parse_type_args(false)
}

// XParser.try_parse_type_args tries to parse `<T1, T2, ...>` as generic type arguments,
// backtracking cleanly if it's actually a `<` comparison.
// When allowPendingGt is true (inside enclosing `<...>`), closing `>>` may
// leave an extra `>` pending for the outer angle bracket.
function (mutable p: &XParser).try_parse_type_args(allow_pending_gt: boolean) -> ([Expr], boolean) {
    if p.tok != XT_OP or p.op != LSS {
        return (nil, false)
    }
    let st = p.save()
    p.next()
    p.angle_depth += 1
    let mutable args: [Expr] = nil
    p.speculative += 1
    let before_err = p.errcnt
    while p.tok != XT_EOF and not p.at_closing_angle() {
        when p.tok is {
            XT_NAME | XT_AND | XT_LBRACK | XT_LBRACE | XT_LPAREN | XT_STRUCT | XT_INTERFACE | XT_FUNCTION | XT_TILDE | XT_STAR => {
            }
            _ => {
                if not p.is_contextual_ident() {
                    p.speculative -= 1
                    p.restore(st)
                    return (nil, false)
                }
            }
        }
        let t = p.parse_type()
        if p.errcnt != before_err {
            p.errcnt = before_err
            p.speculative -= 1
            p.restore(st)
            return (nil, false)
        }
        args = args.appending(t)
        if p.pending_gt > st.pending_gt or not p.got(XT_COMMA) {
            break
        }
    }
    if args.length() == 0 or not p.consume_closing_angle() or (not allow_pending_gt and p.pending_gt != st.pending_gt) {
        p.errcnt = before_err
        p.speculative -= 1
        p.restore(st)
        return (nil, false)
    }
    p.angle_depth -= 1
    p.speculative -= 1
    if p.pending_gt == st.pending_gt {
        when p.tok is {
            XT_NAME | XT_LIT | XT_TRUE | XT_FALSE | XT_NIL | XT_NOT_KW | XT_TILDE | XT_AND => {
                p.restore(st)
                return (nil, false)
            }
            XT_LBRACE => {
                if not p.can_parse_composite_brace() {
                    p.restore(st)
                    return (nil, false)
                }
            }
        }
    }
    return (args, true)
}

function (mutable p: &XParser).parse_block_stmt() -> &BlockStmt {
    let pos = p.pos()
    p.want(XT_LBRACE)
    let mutable b = &BlockStmt {}
    b.stmt.node.pos_field = pos
    p.skip_semi()
    while p.tok != XT_RBRACE and p.tok != XT_EOF {
        {
            let st = p.parse_stmt()
            if st != nil {
                b.list = b.list.appending(st)
            }
        }
        p.skip_semi()
    }
    b.rbrace = p.pos()
    p.want(XT_RBRACE)
    return b
}

function (mutable p: &XParser).parse_stmt() -> Stmt {
    when p.tok is {
        XT_LBRACE => {
            let s = p.parse_block_stmt()
            p.expect_semi()
            return s
        }
        XT_LET => {
            return p.parse_let_stmt()
        }
        XT_STRUCT | XT_INTERFACE | XT_CONST => {
            let decls = p.parse_after_export_decl(false, false)
            return &DeclStmt { decl_list: decls, stmt: Stmt_inner { node: Node_inner { pos_field: decls[0].pos() } } }
        }
        XT_TYPE | XT_ALIAS => {
            let t1 = p.peek_tok(1).tok
            let t2 = p.peek_tok(2).tok
            if t1 == XT_NAME and (t2 == XT_ASSIGN or (t2 == XT_OP and p.peek_tok(2).op == LSS)) {
                let decls = p.parse_after_export_decl(false, false)
                return &DeclStmt { decl_list: decls, stmt: Stmt_inner { node: Node_inner { pos_field: decls[0].pos() } } }
            }
            let s = p.parse_simple_stmt()
            p.expect_semi()
            return s
        }
        XT_RETURN => {
            let pos = p.pos()
            p.next()
            let mutable res: Expr = nil
            if p.tok != XT_SEMI and p.tok != XT_RBRACE and p.tok != XT_EOF {
                res = p.parse_return_expr_list()
            }
            p.expect_semi()
            return &ReturnStmt { results: res, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_IF => {
            return p.parse_if_stmt()
        }
        XT_WHEN => {
            return p.parse_when_stmt()
        }
        XT_WHILE => {
            let pos = p.pos()
            p.next()
            let cond = p.parse_header_expr()
            let body = p.parse_block_stmt()
            p.expect_semi()
            return &ForStmt { cond: cond, body: body, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_LOOP => {
            let pos = p.pos()
            p.next()
            let body = p.parse_block_stmt()
            p.expect_semi()
            return &ForStmt { body: body, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_FOR => {
            return p.parse_for_stmt()
        }
        XT_BREAK => {
            let pos = p.pos()
            p.next()
            let mutable lbl: &Name = nil
            if p.tok == XT_LABEL {
                lbl = p.new_name(p.pos(), p.lit)
                p.next()
            }
            p.expect_semi()
            return &BranchStmt { tok: BREAK, label: lbl, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_CONTINUE => {
            let pos = p.pos()
            p.next()
            let mutable lbl: &Name = nil
            if p.tok == XT_LABEL {
                lbl = p.new_name(p.pos(), p.lit)
                p.next()
            }
            p.expect_semi()
            return &BranchStmt { tok: CONTINUE, label: lbl, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_LABEL_KW => {
            if p.peek_tok(1).tok != XT_LABEL and p.peek_tok(2).tok != XT_COLON {
                let s = p.parse_simple_stmt()
                p.expect_semi()
                return s
            }
            let pos = p.pos()
            p.next()
            let mutable lbl: &Name = nil
            if p.tok == XT_LABEL {
                lbl = p.new_name(p.pos(), p.lit)
                p.next()
            } else {
                lbl = p.parse_ident(true)
            }
            p.want(XT_COLON)
            p.skip_semi()
            let mutable target: Stmt = &EmptyStmt { simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: p.pos() } } } }
            if p.tok != XT_RBRACE and p.tok != XT_EOF {
                target = p.parse_stmt()
                if p.tok == XT_WHILE or p.tok == XT_LOOP or p.tok == XT_FOR {
                    let mutable init_stmt: SimpleStmt = nil
                    when target is {
                        &DeclStmt as t => {
                            if t.decl_list.length() == 1 {
                                {
                                    let (vd, ok) = try_as<&VarDecl>(t.decl_list[0])
                                    if ok and vd.type == nil and vd.values != nil and vd.name_list.length() == 1 {
                                        init_stmt = &AssignStmt {
                                            op: DEF,
                                            lhs: vd.name_list[0],
                                            rhs: vd.values,
                                            simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: vd.decl.node.pos_field } } },
                                        }
                                    }
                                }
                            }
                        }
                        &AssignStmt as t => {
                            init_stmt = t
                        }
                    }
                    if init_stmt != nil {
                        p.skip_semi()
                        {
                            let (mutable fs, ok) = try_as<&ForStmt>(p.parse_stmt())
                            if ok and fs.init == nil {
                                fs.init = init_stmt
                                target = fs
                            }
                        }
                    }
                }
            }
            return &LabeledStmt { label: lbl, stmt: target, stmt_2: Stmt_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_JUMP => {
            let pos = p.pos()
            p.next()
            let mutable lbl: &Name = nil
            if p.tok == XT_LABEL {
                lbl = p.new_name(p.pos(), p.lit)
                p.next()
            } else {
                lbl = p.parse_ident(true)
            }
            p.expect_semi()
            return &BranchStmt { tok: GOTO, label: lbl, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_DEFER => {
            let pos = p.pos()
            p.next()
            let e = p.parse_expr()
            p.expect_semi()
            return &CallStmt { tok: DEFER, call: e, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_CONCURRENTLY => {
            let pos = p.pos()
            p.next()
            let body = p.parse_block_stmt()
            p.expect_semi()
            if body.list.length() == 1 {
                {
                    let (es, ok) = try_as<&ExprStmt>(body.list[0])
                    if ok {
                        {
                            let (call, ok) = try_as<&CallExpr>(es.x)
                            if ok {
                                return &CallStmt { tok: GO, call: call, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
                            }
                        }
                    }
                }
            }
            let fn = &FuncLit { type: &FuncType { expr: Expr_inner { node: Node_inner { pos_field: pos } } }, body: body, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
            return &CallStmt { tok: GO, call: &CallExpr { fun: fn, expr: Expr_inner { node: Node_inner { pos_field: pos } } }, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_WAIT => {
            if p.peek_tok(1).tok != XT_RACE {
                let s = p.parse_simple_stmt()
                p.expect_semi()
                return s
            }
            return p.parse_wait_race_stmt()
        }
        XT_SEMI => {
            let pos = p.pos()
            p.next()
            return &EmptyStmt { simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: pos } } } }
        }
        _ => {
            let s = p.parse_simple_stmt()
            p.expect_semi()
            return s
        }
    }
}

function (mutable p: &XParser).parse_header_expr() -> Expr {
    let saved = p.xnest
    p.xnest = -1
    let e = p.parse_expr()
    p.xnest = saved
    return e
}

function (mutable p: &XParser).parse_let_stmt() -> Stmt {
    let pos = p.pos()
    if p.peek_tok(1).tok == XT_LPAREN {
        p.next()
        p.want(XT_LPAREN)
        let mutable lhs: [Expr] = nil
        while p.tok != XT_RPAREN and p.tok != XT_EOF {
            let mut = p.got(XT_MUTABLE)
            let mutable nm = p.parse_ident(true)
            nm.mutable = mut
            lhs = lhs.appending(nm)
            if not p.got(XT_COMMA) {
                break
            }
        }
        p.want(XT_RPAREN)
        p.want(XT_ASSIGN)
        let rhs = p.parse_expr_list_or_tuple()
        p.expect_semi()
        let mutable lhs_expr: Expr = nil
        if lhs.length() == 1 {
            lhs_expr = lhs[0]
        } else {
            lhs_expr = &ListExpr { elem_list: lhs, expr: Expr_inner { node: Node_inner { pos_field: lhs[0].pos() } } }
        }
        return &AssignStmt {
            op: DEF,
            lhs: lhs_expr,
            rhs: rhs,
            simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: pos } } },
        }
    }
    let d = p.parse_var_decl(EXPORT_DEFAULT, false)
    return &DeclStmt { decl_list: [d], stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
}

function (mutable p: &XParser).parse_simple_stmt() -> SimpleStmt {
    let lhs = p.parse_expr_or_paren_tuple()
    when {
        p.got_assign() => {
            let rhs = p.parse_expr_list_or_tuple()
            return &AssignStmt {
                op: 0,
                lhs: unwrap_paren_tuple(lhs),
                rhs: rhs,
                simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: start_pos(lhs) } } },
            }
        }
        p.tok == XT_ASSIGN_OP => {
            let op = p.op
            p.next()
            let rhs = p.parse_expr()
            return &AssignStmt {
                op: op,
                lhs: lhs,
                rhs: rhs,
                simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: start_pos(lhs) } } },
            }
        }
    }
    return &ExprStmt { x: lhs, simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: start_pos(lhs) } } } }
}

function unwrap_paren_tuple(e: Expr) -> Expr {
    {
        let (le, ok) = try_as<&ListExpr>(e)
        if ok {
            return le
        }
    }
    return e
}

// XParser.parse_expr_or_paren_tuple parses an expression; if it's a parenthesized tuple
// `(a, b, ...)` (top-level), returns *ListExpr directly so assignments can use it.
function (mutable p: &XParser).parse_expr_or_paren_tuple() -> Expr {
    if p.tok == XT_LPAREN {
        let st = p.save()
        p.speculative += 1
        let save_err = p.errcnt
        p.next()
        let first = p.parse_expr()
        if p.errcnt == save_err and p.got(XT_COMMA) {
            let mutable elems: [Expr] = [first]
            while p.tok != XT_RPAREN and p.tok != XT_EOF {
                elems = elems.appending(p.parse_expr())
                if not p.got(XT_COMMA) {
                    break
                }
            }
            if p.errcnt == save_err and p.got(XT_RPAREN) and (p.tok == XT_ASSIGN or p.tok == XT_SEMI or p.tok == XT_RBRACE or p.tok == XT_EOF) {
                p.speculative -= 1
                return &ListExpr { elem_list: elems, expr: Expr_inner { node: Node_inner { pos_field: first.pos() } } }
            }
        }
        p.speculative -= 1
        p.errcnt = save_err
        p.restore(st)
    }
    return p.parse_expr()
}

function (mutable p: &XParser).parse_expr_list_or_tuple() -> Expr {
    let e = p.parse_expr()
    {
        let (le, ok) = try_as<&ListExpr>(e)
        if ok {
            return le
        }
    }
    return e
}

function (mutable p: &XParser).parse_return_expr_list() -> Expr {
    if p.tok == XT_LPAREN {
        let st = p.save()
        p.speculative += 1
        let save_err = p.errcnt
        p.next()
        let first = p.parse_expr()
        if p.errcnt == save_err and p.got(XT_COMMA) {
            let mutable elems: [Expr] = [first]
            while p.tok != XT_RPAREN and p.tok != XT_EOF {
                elems = elems.appending(p.parse_expr())
                if not p.got(XT_COMMA) {
                    break
                }
            }
            if p.errcnt == save_err and p.got(XT_RPAREN) and (p.tok == XT_SEMI or p.tok == XT_RBRACE or p.tok == XT_EOF) {
                p.speculative -= 1
                return &ListExpr { elem_list: elems, expr: Expr_inner { node: Node_inner { pos_field: first.pos() } } }
            }
        }
        p.speculative -= 1
        p.errcnt = save_err
        p.restore(st)
    }
    return p.parse_expr()
}

function (mutable p: &XParser).parse_if_stmt() -> &IfStmt {
    let pos = p.pos()
    p.want(XT_IF)
    let mutable init_stmt: SimpleStmt = nil
    let saved = p.xnest
    p.xnest = -1
    let mutable cond: Expr = nil
    if p.tok == XT_LET {
        init_stmt = assert_as<SimpleStmt>(p.parse_let_stmt())
        cond = p.parse_expr()
    } else {
        cond = p.parse_expr()
    }
    p.xnest = saved
    let then_blk = p.parse_block_stmt()
    let mutable els: Stmt = nil
    if p.got(XT_ELSE) {
        if p.tok == XT_IF {
            els = p.parse_if_stmt()
        } else {
            els = p.parse_block_stmt()
            p.expect_semi()
        }
    } else {
        p.expect_semi()
    }
    return &IfStmt {
        init: init_stmt,
        cond: cond,
        then: then_blk,
        else: els,
        stmt: Stmt_inner { node: Node_inner { pos_field: pos } },
    }
}

function (mutable p: &XParser).parse_for_stmt() -> &ForStmt {
    let pos = p.pos()
    p.want(XT_FOR)
    let mutable bindings: [&Name] = nil
    if p.got(XT_LPAREN) {
        while p.tok != XT_RPAREN and p.tok != XT_EOF {
            bindings = bindings.appending(p.parse_ident(true))
            if not p.got(XT_COMMA) {
                break
            }
        }
        p.want(XT_RPAREN)
    } else {
        bindings = bindings.appending(p.parse_ident(true))
    }
    p.want(XT_IN)
    let saved = p.xnest
    p.xnest = -1
    let (mutable start_expr, end_expr, is_range) = p.parse_for_iterable()
    p.xnest = saved
    let body = p.parse_block_stmt()
    p.expect_semi()
    if is_range {
        {
            let (lit, is_lit) = try_as<&BasicLit>(start_expr)
            if is_lit and lit.kind == INT_LIT and lit.value == "0" {
                start_expr = end_expr
            } else {
                let mutable loop_var = bindings[0]
                if loop_var.value == "_" {
                    loop_var = p.new_name(loop_var.expr.node.pos_field, p.synth_ident("for"))
                }
                let loop_var_use1 = p.new_name(loop_var.expr.node.pos_field, loop_var.value)
                let loop_var_use2 = p.new_name(loop_var.expr.node.pos_field, loop_var.value)
                return &ForStmt {
                    init: &AssignStmt {
                        op: DEF,
                        lhs: loop_var,
                        rhs: start_expr,
                        simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: loop_var.expr.node.pos_field } } },
                    },
                    cond: &Operation {
                        op: LSS,
                        x: loop_var_use1,
                        y: end_expr,
                        expr: Expr_inner { node: Node_inner { pos_field: end_expr.pos() } },
                    },
                    post: &AssignStmt {
                        op: ADD,
                        lhs: loop_var_use2,
                        rhs: nil,
                        simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: loop_var.expr.node.pos_field } } },
                    },
                    body: body,
                    stmt: Stmt_inner { node: Node_inner { pos_field: pos } },
                }
            }
        }
    }
    let mutable lhs: Expr = nil
    let mutable def = false
    if bindings.length() == 1 {
        if bindings[0].value != "_" {
            lhs = bindings[0]
            def = true
        }
    } else {
        if bindings[0].value != "_" or bindings[1].value != "_" {
            def = true
        }
        lhs = &ListExpr { elem_list: [bindings[0], bindings[1]], expr: Expr_inner { node: Node_inner { pos_field: bindings[0].expr.node.pos_field } } }
    }
    return &ForStmt { init: &RangeClause {
        lhs: lhs,
        def: def,
        x: start_expr,
        simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: pos } } },
    }, body: body, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
}

function (mutable p: &XParser).parse_for_iterable() -> (Expr, Expr, boolean) {
    let mutable start: Expr = nil
    let mutable end: Expr = nil
    start = p.parse_expr()
    if p.got(XT_RANGE) {
        end = p.parse_expr()
        return (start, end, true)
    }
    return (start, nil, false)
}

struct XWhenArmRaw {
    pos: Pos,
    is_default: boolean,
    bind_var: &Name,
    pat_start: integer,
    pat_end: integer,
    pats_expr: [Expr],
    pats_type: [Expr],
    looks_type_switch: boolean,
    body: &BlockStmt,
}

function (mutable p: &XParser).parse_when_stmt() -> &SwitchStmt {
    let pos = p.pos()
    p.want(XT_WHEN)
    let mutable tag: Expr = nil
    let mutable has_tag = false
    if p.tok != XT_LBRACE {
        let saved = p.xnest
        p.xnest = -1
        tag = p.parse_expr()
        p.xnest = saved
        p.want(XT_IS)
        has_tag = true
    }
    p.want(XT_LBRACE)
    p.skip_semi()
    let mutable arms: [XWhenArmRaw] = nil
    let mutable is_type_switch = false
    while p.tok != XT_RBRACE and p.tok != XT_EOF {
        let arm_pos = p.pos()
        let pat_start = p.idx
        let mutable depth = 0
        let mutable arrow_idx = -1
        let mutable as_idx = -1
        {
            let mutable i = p.idx
            while i < p.tokens.length() {
                let t = p.tokens[i].tok
                if t == XT_EOF {
                    break
                }
                when t is {
                    XT_LPAREN | XT_LBRACK | XT_LBRACE => {
                        depth += 1
                    }
                    XT_RPAREN | XT_RBRACK | XT_RBRACE => {
                        if depth > 0 {
                            depth -= 1
                        }
                    }
                    XT_FAT_ARROW => {
                        if depth == 0 {
                            arrow_idx = i
                            jump 'found_arrow
                        }
                    }
                    XT_AS => {
                        if depth == 0 {
                            as_idx = i
                        }
                    }
                }
                i += 1
            }
        }
        label 'found_arrow:
        if arrow_idx < 0 {
            p.syntax_error("expected '=>' in when arm")
            p.advance(XT_RBRACE, XT_EOF)
            break
        }
        let mutable bind_var: &Name = nil
        let mutable pat_end = arrow_idx
        if has_tag and as_idx >= 0 and as_idx + 2 == arrow_idx and p.tokens[as_idx + 1].tok == XT_NAME {
            let rhs_name = p.tokens[as_idx + 1].lit
            if not is_x_builtin_type_name(rhs_name) {
                bind_var = p.new_name(p.pos_at(p.tokens[as_idx + 1].line, p.tokens[as_idx + 1].col), rhs_name)
                pat_end = as_idx
                is_type_switch = true
            }
        }
        let mutable arm = XWhenArmRaw {}
        arm.pos = arm_pos
        arm.bind_var = bind_var
        arm.pat_start = pat_start
        arm.pat_end = pat_end
        if pat_end == pat_start + 1 and p.tokens[pat_start].tok == XT_NAME and p.tokens[pat_start].lit == "_" {
            arm.is_default = true
            p.idx = arrow_idx
            p.sync_cur()
        } else {
            if has_tag {
                if p.arm_looks_like_type_switch(pat_start, pat_end) {
                    is_type_switch = true
                }
            }
            p.idx = arrow_idx
            p.sync_cur()
        }
        p.want(XT_FAT_ARROW)
        arm.body = p.parse_block_stmt()
        arms = arms.appending(arm)
        p.skip_semi()
    }
    let rbrace = p.pos()
    p.want(XT_RBRACE)
    p.expect_semi()
    let mutable has_literal_arm = false
    let mutable has_bind_var = false
    let mutable has_type_pattern = false
    for arm in arms {
        if arm.bind_var != nil {
            has_bind_var = true
        }
        if not arm.is_default {
            if p.arm_has_literal(arm.pat_start, arm.pat_end) {
                has_literal_arm = true
            }
            if p.arm_looks_like_type_switch(arm.pat_start, arm.pat_end) {
                has_type_pattern = true
            }
        }
    }
    is_type_switch = has_bind_var or (has_tag and not has_literal_arm and has_type_pattern)
    let mutable clauses: [&CaseClause] = nil
    let mutable sw_var: &Name = nil
    let need_sw_var = has_bind_var
    if is_type_switch {
        if need_sw_var {
            sw_var = p.new_name(pos, p.synth_ident("sw"))
        }
        tag = &TypeSwitchGuard { lhs: sw_var, x: tag, expr: Expr_inner { node: Node_inner { pos_field: start_pos(tag) } } }
    }
    let st = p.save()
    for arm in arms {
        let mutable cases: Expr = nil
        let mutable stmts = arm.body.list
        if not arm.is_default {
            p.idx = arm.pat_start
            p.sync_cur()
            let mutable pats: [Expr] = nil
            while p.idx < arm.pat_end {
                if is_type_switch {
                    if p.tok == XT_NIL {
                        pats = pats.appending(p.new_name(p.pos(), "nil"))
                        p.next()
                    } else {
                        pats = pats.appending(p.parse_non_union_type())
                    }
                } else {
                    let saved_stop = p.stop_at_pattern_or
                    p.stop_at_pattern_or = true
                    pats = pats.appending(p.parse_expr())
                    p.stop_at_pattern_or = saved_stop
                }
                if p.idx < arm.pat_end and ((p.tok == XT_OP and p.op == OR) or p.tok == XT_COMMA) {
                    p.next()
                } else {
                    break
                }
            }
            if pats.length() == 1 {
                cases = pats[0]
            } else if pats.length() > 1 {
                cases = &ListExpr { elem_list: pats, expr: Expr_inner { node: Node_inner { pos_field: start_pos(pats[0]) } } }
            }
            if is_type_switch and arm.bind_var != nil {
                let bind_decl = &AssignStmt {
                    op: DEF,
                    lhs: arm.bind_var,
                    rhs: p.new_name(arm.bind_var.expr.node.pos_field, sw_var.value),
                    simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: arm.bind_var.expr.node.pos_field } } },
                }
                stmts = ([Stmt]) { bind_decl }.extend(stmts)
            }
        }
        clauses = clauses.appending(&CaseClause { cases: cases, body: stmts, colon: arm.pos, node: Node_inner { pos_field: arm.pos } })
    }
    p.restore(st)
    return &SwitchStmt { tag: tag, body: clauses, rbrace: rbrace, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
}

function is_x_builtin_type_name(s: string) -> boolean {
    {
        let (_, ok) = x_builtin_type_map[s]
        if ok {
            return true
        }
    }
    when s is {
        "int8" | "int16" | "int32" | "int64" | "uint" | "uint8" | "uint16" | "uint32" | "uint64" | "uintptr" | "byte" | "float32" | "string" | "any" | "unit" | "Error" | "Channel" => {
            return true
        }
    }
    return false
}

function (mutable p: &XParser).arm_looks_like_type_switch(pat_start: integer, pat_end: integer) -> boolean {
    let mutable depth = 0
    let mutable seg_start = pat_start
    {
        let mutable i = pat_start
        while i <= pat_end {
            let at_end = i == pat_end
            let mutable is_sep = false
            if not at_end {
                let t = p.tokens[i].tok
                when t is {
                    XT_LPAREN | XT_LBRACK | XT_LBRACE => {
                        depth += 1
                    }
                    XT_RPAREN | XT_RBRACK | XT_RBRACE => {
                        if depth > 0 {
                            depth -= 1
                        }
                    }
                    XT_OP => {
                        if depth == 0 and p.tokens[i].op == OR {
                            is_sep = true
                        }
                    }
                }
            }
            if at_end or is_sep {
                if p.segment_is_type_pattern(seg_start, i) {
                    return true
                }
                seg_start = i + 1
            }
            i += 1
        }
    }
    return false
}

function (p: &XParser).arm_has_literal(pat_start: integer, pat_end: integer) -> boolean {
    {
        let mutable i = pat_start
        while i < pat_end {
            when p.tokens[i].tok is {
                XT_LIT | XT_TRUE | XT_FALSE => {
                    return true
                }
            }
            i += 1
        }
    }
    return false
}

function (p: &XParser).is_camel_case(mutable s: string) -> boolean {
    {
        let idx = strings::last_index(s, "_inner")
        if idx > 0 {
            let rest = s[idx + "_inner".length()..]
            let mutable all_digits = true
            {
                let mutable j = 0
                while j < rest.length() {
                    if rest[j] != '_' and (rest[j] < '0' or rest[j] > '9') {
                        all_digits = false
                        break
                    }
                    j += 1
                }
            }
            if all_digits {
                s = s[..<idx]
            }
        }
    }
    if s.length() < 2 or s[0] < 'A' or s[0] > 'Z' {
        return false
    }
    {
        let mutable i = 1
        while i < s.length() {
            if 'a' <= s[i] and s[i] <= 'z' {
                return true
            }
            i += 1
        }
    }
    return false
}

function (mutable p: &XParser).segment_is_type_pattern(s: integer, e: integer) -> boolean {
    if s >= e {
        return false
    }
    let t0 = p.tokens[s]
    when t0.tok is {
        XT_STRUCT | XT_INTERFACE | XT_FUNCTION => {
            return true
        }
        XT_AND => {
            if s + 1 < e and p.tokens[s + 1].tok == XT_NAME {
                let nm = p.tokens[s + 1].lit
                if not is_x_builtin_type_name(nm) and nm.length() > 0 and nm[0] >= 'a' and nm[0] <= 'z' and not (s + 2 < e and p.tokens[s + 2].tok == XT_COLON_COLON) {
                    return false
                }
            }
            return p.tokens_can_parse_as_type_only(s, e)
        }
        XT_LBRACK => {
            let mutable d = 0
            let mutable has_comma = false
            {
                let mutable i = s
                while i < e {
                    if p.tokens[i].tok == XT_LBRACK {
                        d += 1
                    } else if p.tokens[i].tok == XT_RBRACK {
                        d -= 1
                        if d == 0 {
                            return not has_comma and i + 1 == e
                        }
                    } else if d == 1 and p.tokens[i].tok == XT_COMMA {
                        has_comma = true
                    }
                    i += 1
                }
            }
        }
        XT_NAME => {
            if is_x_builtin_type_name(t0.lit) and s + 1 == e {
                return true
            }
            if s + 1 == e and p.is_camel_case(t0.lit) {
                return true
            }
            if p.tokens_can_parse_as_type_only(s, e) {
                if s + 3 == e and p.tokens[s + 1].tok == XT_COLON_COLON and p.is_camel_case(p.tokens[s + 2].lit) {
                    return true
                }
                {
                    let mutable i = s
                    while i < e {
                        if p.tokens[i].tok == XT_OP and p.tokens[i].op == LSS {
                            return true
                        }
                        i += 1
                    }
                }
            }
        }
    }
    return false
}

function (mutable p: &XParser).tokens_can_parse_as_type_only(s: integer, e: integer) -> boolean {
    let st = p.save()
    p.speculative += 1
    let save_err = p.errcnt
    p.idx = s
    p.sync_cur()
    _ = p.parse_type()
    let ok = p.errcnt == save_err and p.idx == e
    p.speculative -= 1
    p.errcnt = save_err
    p.restore(st)
    return ok
}

function (mutable p: &XParser).parse_wait_race_stmt() -> &SelectStmt {
    let pos = p.pos()
    p.want(XT_WAIT)
    p.want(XT_RACE)
    p.want(XT_LBRACE)
    p.skip_semi()
    let mutable body: [&CommClause] = nil
    while p.tok != XT_RBRACE and p.tok != XT_EOF {
        let cpos = p.pos()
        let mutable comm: SimpleStmt = nil
        if p.tok == XT_NAME and p.lit == "_" and p.peek_tok(1).tok == XT_FAT_ARROW {
            p.next()
        } else {
            comm = p.parse_select_comm()
        }
        p.want(XT_FAT_ARROW)
        let blk = p.parse_block_stmt()
        body = body.appending(&CommClause { comm: comm, body: blk.list, colon: cpos, node: Node_inner { pos_field: cpos } })
        p.skip_semi()
    }
    let rbrace = p.pos()
    p.want(XT_RBRACE)
    p.expect_semi()
    return &SelectStmt { body: body, rbrace: rbrace, stmt: Stmt_inner { node: Node_inner { pos_field: pos } } }
}

function (mutable p: &XParser).parse_select_comm() -> SimpleStmt {
    let pos = p.pos()
    if p.got(XT_LET) {
        let mutable lhs: Expr = nil
        if p.got(XT_LPAREN) {
            let mutable names: [Expr] = nil
            while p.tok != XT_RPAREN and p.tok != XT_EOF {
                _ = p.got(XT_MUTABLE)
                names = names.appending(p.parse_ident(true))
                if not p.got(XT_COMMA) {
                    break
                }
            }
            p.want(XT_RPAREN)
            lhs = &ListExpr { elem_list: names, expr: Expr_inner { node: Node_inner { pos_field: names[0].pos() } } }
        } else {
            _ = p.got(XT_MUTABLE)
            lhs = p.parse_ident(true)
        }
        p.want(XT_ASSIGN)
        let rhs = p.convert_chan_recv(p.parse_header_expr())
        return &AssignStmt {
            op: DEF,
            lhs: lhs,
            rhs: rhs,
            simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: pos } } },
        }
    }
    let e = p.parse_expr_or_paren_tuple()
    if p.got_assign() {
        let rhs = p.convert_chan_recv(p.parse_header_expr())
        return &AssignStmt {
            op: 0,
            lhs: e,
            rhs: rhs,
            simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: pos } } },
        }
    }
    {
        let send = p.try_convert_chan_send(e)
        if send != nil {
            return send
        }
    }
    return &ExprStmt { x: p.convert_chan_recv(e), simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: pos } } } }
}

function (p: &XParser).convert_chan_recv(e: Expr) -> Expr {
    {
        let (call, ok) = try_as<&CallExpr>(e)
        if ok and call.arg_list.length() == 0 {
            {
                let (sel, ok) = try_as<&SelectorExpr>(call.fun)
                if ok and sel.sel.value == "receive" {
                    return &Operation { op: RECV, x: sel.x, expr: Expr_inner { node: Node_inner { pos_field: call.expr.node.pos_field } } }
                }
            }
        }
    }
    return e
}

function (p: &XParser).try_convert_chan_send(e: Expr) -> &SendStmt {
    {
        let (call, ok) = try_as<&CallExpr>(e)
        if ok and call.arg_list.length() == 1 {
            {
                let (sel, ok) = try_as<&SelectorExpr>(call.fun)
                if ok and sel.sel.value == "send" {
                    return &SendStmt { chan: sel.x, value: call.arg_list[0], simple_stmt: SimpleStmt_inner { stmt: Stmt_inner { node: Node_inner { pos_field: call.expr.node.pos_field } } } }
                }
            }
        }
    }
    return nil
}

function (mutable p: &XParser).parse_expr() -> Expr {
    return p.parse_binary_expr(1)
}

// XParser.parse_expr_precedence stops before binary ops with precedence <= stopPrec.
// Used to avoid consuming `|` pattern separators in `when` value-switch arms!
function (mutable p: &XParser).parse_expr_precedence(stop_prec: integer) -> Expr {
    return p.parse_binary_expr(stop_prec + 1)
}

function (p: &XParser).cur_binary_op() -> (Operator, integer, boolean) {
    when p.tok is {
        XT_OR_KW => {
            return (OR_OR, 1, true)
        }
        XT_AND_KW => {
            return (AND_AND, 2, true)
        }
        XT_AND => {
            return (AND, 6, true)
        }
        XT_STAR => {
            return (MUL, 9, true)
        }
        XT_OP => {
            when p.op is {
                EQL | NEQ | LSS | LEQ | GTR | GEQ => {
                    return (p.op, 3, true)
                }
                OR => {
                    if p.stop_at_pattern_or {
                        return (0, 0, false)
                    }
                    return (OR, 4, true)
                }
                XOR => {
                    return (XOR, 5, true)
                }
                SHL | SHR => {
                    return (p.op, 7, true)
                }
                ADD | SUB => {
                    return (p.op, 8, true)
                }
                DIV | REM => {
                    return (p.op, 9, true)
                }
            }
        }
    }
    return (0, 0, false)
}

function (mutable p: &XParser).parse_binary_expr(min_prec: integer) -> Expr {
    let mutable lhs = p.parse_cast_expr()
    loop {
        let (op, prec, ok) = p.cur_binary_op()
        if not ok or prec < min_prec {
            break
        }
        let pos = p.pos()
        p.next()
        let rhs = p.parse_binary_expr(prec + 1)
        lhs = &Operation { op: op, x: lhs, y: rhs, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
    }
    return lhs
}

function (mutable p: &XParser).parse_cast_expr() -> Expr {
    let mutable e = p.parse_unary_expr()
    while p.tok == XT_AS {
        let pos = p.pos()
        p.next()
        let typ = p.parse_type()
        e = &CallExpr { fun: typ, arg_list: [e], expr: Expr_inner { node: Node_inner { pos_field: pos } } }
    }
    return e
}

function (mutable p: &XParser).parse_unary_expr() -> Expr {
    when p.tok is {
        XT_OP => {
            if p.op == ADD or p.op == SUB or p.op == NOT {
                let pos = p.pos()
                let op = p.op
                p.next()
                let x = p.parse_unary_expr()
                return &Operation { op: op, x: x, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
            }
        }
        XT_NOT_KW => {
            let pos = p.pos()
            p.next()
            let x = p.parse_unary_expr()
            return &Operation { op: NOT, x: x, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_TILDE => {
            let pos = p.pos()
            p.next()
            let x = p.parse_unary_expr()
            return &Operation { op: XOR, x: x, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_AND => {
            let pos = p.pos()
            p.next()
            _ = p.got(XT_MUTABLE)
            let x = p.parse_unary_expr()
            {
                let (op, ok) = try_as<&Operation>(x)
                if ok and op.op == MUL {
                    {
                        let (call, ok) = try_as<&CallExpr>(op.x)
                        if ok {
                            {
                                let (nm, ok) = try_as<&Name>(call.fun)
                                if ok and (nm.value == "new" or nm.value == "__x_new__") {
                                    return call
                                }
                            }
                        }
                    }
                }
            }
            return &Operation { op: AND, x: x, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_STAR => {
            let pos = p.pos()
            p.next()
            let x = p.parse_unary_expr()
            return &Operation { op: MUL, x: x, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
    }
    return p.parse_postfix_expr()
}

function (mutable p: &XParser).parse_postfix_expr() -> Expr {
    let mutable e = p.parse_atom()
    loop {
        when {
            p.tok == XT_DOT => {
                let pos = p.pos()
                p.next()
                let sel = p.parse_member_ident()
                {
                    let (mutable se, ok) = try_as<&SliceExpr>(e)
                    if ok and p.tok == XT_LPAREN {
                        if sel.value == "clip" {
                            p.next()
                            p.want(XT_RPAREN)
                            se.full = true
                            se.index[2] = se.index[1]
                            e = se
                            continue
                        }
                        if sel.value == "with_max_capacity" {
                            p.next()
                            let max_arg = p.parse_expr()
                            p.want(XT_RPAREN)
                            se.full = true
                            se.index[2] = max_arg
                            e = se
                            continue
                        }
                    }
                }
                e = &SelectorExpr { x: e, sel: sel, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
            }
            p.tok == XT_LPAREN => {
                let pos = p.pos()
                {
                    let (ie, ok) = try_as<&IndexExpr>(e)
                    if ok {
                        {
                            let (nm, ok) = try_as<&Name>(ie.x)
                            if ok and (nm.value == "try_as" or nm.value == "assert_as") {
                                let (args, has_dots) = p.parse_arg_list()
                                if not has_dots and args.length() == 1 {
                                    e = &AssertExpr { x: args[0], type: ie.index, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                                    continue
                                }
                            }
                        }
                    }
                }
                let (args, has_dots) = p.parse_arg_list()
                e = &CallExpr { fun: e, arg_list: args, has_dots: has_dots, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
            }
            p.tok == XT_OP and p.op == LSS => {
                {
                    let (targs, ok) = p.try_parse_expr_type_args()
                    if ok {
                        let pos = e.pos()
                        if targs.length() == 1 {
                            e = &IndexExpr { x: e, index: targs[0], expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                        } else {
                            e = &IndexExpr { x: e, index: &ListExpr { elem_list: targs, expr: Expr_inner { node: Node_inner { pos_field: start_pos(targs[0]) } } }, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                        }
                        continue
                    }
                }
                return e
            }
            p.tok == XT_LBRACK => {
                e = p.parse_index_or_slice(e)
            }
            p.tok == XT_LBRACE and p.can_parse_composite_brace() => {
                when e is {
                    &Name | &SelectorExpr | &IndexExpr | &StructType | &SliceType | &ArrayType | &MapType => {
                        e = p.parse_composite_lit(e)
                        continue
                    }
                }
                return e
            }
            _ => {
                return e
            }
        }
    }
}

function (mutable p: &XParser).parse_index_or_slice(base: Expr) -> Expr {
    let pos = p.pos()
    p.want(XT_LBRACK)
    let saved = p.xnest
    if saved < 0 {
        p.xnest = 0
    }
    let saved_stop = p.stop_at_pattern_or
    p.stop_at_pattern_or = false
    defer function() {
        p.xnest = saved
        p.stop_at_pattern_or = saved_stop
    }()
    if p.got(XT_RANGE) or p.got(XT_DOT_DOT) {
        let mutable hi: Expr = nil
        if p.tok != XT_RBRACK {
            hi = p.parse_expr()
        }
        p.want(XT_RBRACK)
        return &SliceExpr { x: base, index: ([Expr; 3]) { nil, hi, nil }, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
    }
    let first = p.parse_expr()
    if p.got(XT_RANGE) or p.got(XT_DOT_DOT) {
        let mutable hi: Expr = nil
        if p.tok != XT_RBRACK {
            hi = p.parse_expr()
        }
        p.want(XT_RBRACK)
        return &SliceExpr { x: base, index: ([Expr; 3]) { first, hi, nil }, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
    }
    p.want(XT_RBRACK)
    return &IndexExpr { x: base, index: first, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
}

function (mutable p: &XParser).parse_arg_list() -> ([Expr], boolean) {
    p.want(XT_LPAREN)
    let saved = p.xnest
    if saved < 0 {
        p.xnest = 0
    }
    let saved_stop = p.stop_at_pattern_or
    p.stop_at_pattern_or = false
    defer function() {
        p.xnest = saved
        p.stop_at_pattern_or = saved_stop
    }()
    let mutable args: [Expr] = nil
    let mutable has_dots = false
    while p.tok != XT_RPAREN and p.tok != XT_EOF {
        args = args.appending(p.parse_expr())
        if p.got(XT_DOTS) {
            has_dots = true
        }
        if not p.got(XT_COMMA) {
            break
        }
    }
    p.want(XT_RPAREN)
    return (args, has_dots)
}

function (mutable p: &XParser).parse_atom() -> Expr {
    when p.tok is {
        XT_LIT => {
            let pos = p.pos()
            let lit = &BasicLit { value: p.lit, kind: p.kind, bad: p.bad, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
            p.next()
            return lit
        }
        XT_TRUE | XT_FALSE | XT_NIL => {
            let pos = p.pos()
            let nm = p.new_name(pos, p.lit)
            p.next()
            return nm
        }
        XT_FUNCTION => {
            let pos = p.pos()
            p.next()
            let ft = p.parse_func_signature()
            p.fnest += 1
            let body = p.parse_block_stmt()
            p.fnest -= 1
            if p.mode & CHECK_BRANCHES != 0 and body != nil and p.errcnt == 0 {
                check_branches(body, p.errh)
            }
            return &FuncLit { type: ft, body: body, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
        XT_STRUCT => {
            p.next()
            let st = p.parse_struct_body()
            if p.tok == XT_LBRACE and p.xnest >= 0 {
                return p.parse_composite_lit(st)
            }
            return &CompositeLit { type: st, rbrace: st.expr.node.pos_field, expr: Expr_inner { node: Node_inner { pos_field: st.expr.node.pos_field } } }
        }
        XT_LBRACK => {
            return p.parse_array_literal()
        }
        XT_LBRACE => {
            return p.parse_map_literal()
        }
        XT_LPAREN => {
            return p.parse_paren_or_type_method_atom()
        }
        _ => {
            if p.tok == XT_NAME or p.is_contextual_ident() {
                return p.parse_ident_or_static_path()
            }
            p.syntax_error("expected expression")
            let pos = p.pos()
            p.next()
            return &BadExpr { expr: Expr_inner { node: Node_inner { pos_field: pos } } }
        }
    }
}

function (mutable p: &XParser).parse_ident_or_static_path() -> Expr {
    let pos = p.pos()
    let name = p.parse_ident(true).value
    if name == "Channel" and p.tok == XT_OP and p.op == LSS {
        let st = p.save()
        p.idx -= 1
        p.sync_cur()
        p.speculative += 1
        let save_err = p.errcnt
        let ct = p.parse_non_union_type()
        if p.errcnt == save_err and p.got(XT_COLON_COLON) {
            p.speculative -= 1
            return p.finish_type_method_call(pos, ct)
        }
        p.speculative -= 1
        p.errcnt = save_err
        p.restore(st)
    }
    let mutable cur: Expr = nil
    {
        let (mapped, ok) = x_builtin_type_map[name]
        if ok {
            cur = p.new_name(pos, mapped)
        } else {
            cur = p.new_name(pos, name)
        }
    }
    if p.tok == XT_COLON_COLON {
        while p.got(XT_COLON_COLON) {
            let mpos = p.pos()
            let mutable member = p.parse_member_ident()
            let mutable is_unsafe = false
            {
                let (bn, ok) = try_as<&Name>(cur)
                if ok and bn.value == "unsafe" {
                    is_unsafe = true
                    member.value = map_unsafe_member(member.value)
                }
            }
            if not is_unsafe and member.value == "zero" and p.tok == XT_LPAREN and p.peek_tok(1).tok == XT_RPAREN {
                p.next()
                p.next()
                return p.lower_zero_call(pos, cur)
            }
            cur = &SelectorExpr { x: cur, sel: member, expr: Expr_inner { node: Node_inner { pos_field: mpos } } }
        }
        if p.tok == XT_OP and p.op == LSS {
            {
                let (targs, ok) = p.try_parse_expr_type_args()
                if ok {
                    if targs.length() == 1 {
                        cur = &IndexExpr { x: cur, index: targs[0], expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                    } else {
                        cur = &IndexExpr { x: cur, index: &ListExpr { elem_list: targs, expr: Expr_inner { node: Node_inner { pos_field: start_pos(targs[0]) } } }, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                    }
                    if p.got(XT_COLON_COLON) {
                        return p.finish_type_method_call(pos, cur)
                    }
                }
            }
        }
        return cur
    }
    if p.tok == XT_OP and p.op == LSS {
        {
            let (targs, ok) = p.try_parse_expr_type_args()
            if ok {
                if targs.length() == 1 {
                    cur = &IndexExpr { x: cur, index: targs[0], expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                } else {
                    cur = &IndexExpr { x: cur, index: &ListExpr { elem_list: targs, expr: Expr_inner { node: Node_inner { pos_field: start_pos(targs[0]) } } }, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                }
                if p.got(XT_COLON_COLON) {
                    return p.finish_type_method_call(pos, cur)
                }
                return cur
            }
        }
    }
    return cur
}

function (mutable p: &XParser).finish_type_method_call(pos: Pos, ty: Expr) -> Expr {
    let method = p.parse_member_ident()
    if method.value == "zero" and p.tok == XT_LPAREN and p.peek_tok(1).tok == XT_RPAREN {
        p.next()
        p.next()
        return p.lower_zero_call(pos, ty)
    }
    if p.tok == XT_LPAREN {
        let (args, has_dots) = p.parse_arg_list()
        {
            let lowered = p.try_lower_type_make_call(pos, ty, method.value, args)
            if lowered != nil {
                return lowered
            }
        }
        return &CallExpr {
            fun: &SelectorExpr { x: ty, sel: method, expr: Expr_inner { node: Node_inner { pos_field: method.expr.node.pos_field } } },
            arg_list: args,
            has_dots: has_dots,
            expr: Expr_inner { node: Node_inner { pos_field: pos } },
        }
    }
    return &SelectorExpr { x: ty, sel: method, expr: Expr_inner { node: Node_inner { pos_field: method.expr.node.pos_field } } }
}

function (mutable p: &XParser).lower_zero_call(pos: Pos, ty: Expr) -> Expr {
    return &Operation { op: MUL, x: &CallExpr { fun: p.new_name(pos, "__x_new__"), arg_list: [ty], expr: Expr_inner { node: Node_inner { pos_field: pos } } }, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
}

function (mutable p: &XParser).try_lower_type_make_call(pos: Pos, ty: Expr, method: string, args: [Expr]) -> Expr {
    when method is {
        "with_length" => {
            if args.length() == 1 {
                return &CallExpr { fun: p.new_name(pos, "__x_make__"), arg_list: [ty, args[0]], expr: Expr_inner { node: Node_inner { pos_field: pos } } }
            }
        }
        "with_capacity" => {
            when ty is {
                &SliceType => {
                    if args.length() == 1 {
                        let zero = &BasicLit { value: "0", kind: INT_LIT, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                        return &CallExpr { fun: p.new_name(pos, "__x_make__"), arg_list: [ty, zero, args[0]], expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                    }
                }
                &MapType => {
                    if args.length() == 1 {
                        return &CallExpr { fun: p.new_name(pos, "__x_make__"), arg_list: [ty, args[0]], expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                    }
                }
            }
        }
        "with_length_and_capacity" => {
            if args.length() == 2 {
                return &CallExpr { fun: p.new_name(pos, "__x_make__"), arg_list: [ty, args[0], args[1]], expr: Expr_inner { node: Node_inner { pos_field: pos } } }
            }
        }
        "new" => {
            when ty is {
                &MapType | &ChanType | &SliceType => {
                    let make_args = ([Expr]) { ty }.extend(args)
                    return &CallExpr { fun: p.new_name(pos, "__x_make__"), arg_list: make_args, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
                }
            }
        }
    }
    return nil
}

function (mutable p: &XParser).parse_paren_or_type_method_atom() -> Expr {
    let pos = p.pos()
    let st = p.save()
    p.next()
    let saved_x = p.xnest
    p.xnest = 0
    p.speculative += 1
    let save_err = p.errcnt
    let ty = p.parse_type()
    if p.errcnt == save_err and p.got(XT_RPAREN) {
        if p.got(XT_COLON_COLON) {
            p.speculative -= 1
            p.xnest = saved_x
            return p.finish_type_method_call(pos, ty)
        }
        if p.tok == XT_LBRACE {
            when ty is {
                &ArrayType | &SliceType | &MapType => {
                    p.speculative -= 1
                    p.xnest = saved_x
                    return p.parse_composite_lit(ty)
                }
                &StructType => {
                    if p.can_parse_composite_brace() {
                        p.speculative -= 1
                        p.xnest = saved_x
                        return p.parse_composite_lit(ty)
                    }
                }
            }
        }
    }
    p.speculative -= 1
    p.errcnt = save_err
    p.xnest = saved_x
    p.restore(st)
    p.want(XT_LPAREN)
    let saved = p.xnest
    let saved_stop = p.stop_at_pattern_or
    p.xnest = 0
    p.stop_at_pattern_or = false
    let first = p.parse_expr()
    if p.got(XT_COMMA) {
        let mutable elems: [Expr] = [first]
        while p.tok != XT_RPAREN and p.tok != XT_EOF {
            elems = elems.appending(p.parse_expr())
            if not p.got(XT_COMMA) {
                break
            }
        }
        p.xnest = saved
        p.stop_at_pattern_or = saved_stop
        p.want(XT_RPAREN)
        return &ListExpr { elem_list: elems, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
    }
    p.xnest = saved
    p.stop_at_pattern_or = saved_stop
    p.want(XT_RPAREN)
    return &ParenExpr { x: first, expr: Expr_inner { node: Node_inner { pos_field: pos } } }
}

function (mutable p: &XParser).can_parse_composite_brace() -> boolean {
    if p.xnest >= 0 {
        return true
    }
    if p.tok != XT_LBRACE {
        return false
    }
    if p.peek_tok(1).tok == XT_RBRACE {
        when p.peek_tok(2).tok is {
            XT_LBRACE | XT_IS | XT_AND_KW | XT_OR_KW | XT_OP | XT_DOT | XT_RPAREN | XT_RBRACK | XT_COMMA | XT_COLON | XT_ARROW => {
                return true
            }
        }
        return false
    }
    if p.peek_tok(2).tok == XT_COLON {
        return true
    }
    return false
}

function (mutable p: &XParser).parse_composite_lit(typ: Expr) -> &CompositeLit {
    let lpos = p.pos()
    p.want(XT_LBRACE)
    let saved = p.xnest
    p.xnest = 0
    defer function() {
        p.xnest = saved
    }()
    let mutable cl = &CompositeLit {}
    if typ != nil {
        cl.expr.node.pos_field = start_pos(typ)
    } else {
        cl.expr.node.pos_field = lpos
    }
    cl.type = typ
    p.skip_semi()
    while p.tok != XT_RBRACE and p.tok != XT_EOF {
        let elem = p.parse_composite_elem()
        {
            let (_, is_kv) = try_as<&KeyValueExpr>(elem)
            if is_kv {
                cl.n_keys += 1
            }
        }
        cl.elem_list = cl.elem_list.appending(elem)
        if p.tok == XT_COMMA or p.tok == XT_SEMI {
            p.next()
            p.skip_semi()
        } else {
            break
        }
    }
    cl.rbrace = p.pos()
    p.want(XT_RBRACE)
    return cl
}

function (mutable p: &XParser).parse_composite_elem() -> Expr {
    if p.is_member_name() and p.peek_tok(1).tok == XT_COLON {
        let kpos = p.pos()
        let key = p.parse_member_ident()
        p.want(XT_COLON)
        let val = p.parse_composite_value()
        return &KeyValueExpr { key: key, value: val, expr: Expr_inner { node: Node_inner { pos_field: kpos } } }
    }
    let expr_or_key = p.parse_composite_value()
    if p.got(XT_COLON) {
        let val = p.parse_composite_value()
        return &KeyValueExpr { key: expr_or_key, value: val, expr: Expr_inner { node: Node_inner { pos_field: start_pos(expr_or_key) } } }
    }
    return expr_or_key
}

function (mutable p: &XParser).parse_composite_value() -> Expr {
    if p.tok == XT_LBRACE {
        return p.parse_composite_lit(nil)
    }
    return p.parse_expr()
}

function (mutable p: &XParser).parse_array_literal() -> &CompositeLit {
    let pos = p.pos()
    p.want(XT_LBRACK)
    let saved = p.xnest
    p.xnest = 0
    defer function() {
        p.xnest = saved
    }()
    let mutable cl = &CompositeLit {}
    cl.expr.node.pos_field = pos
    p.skip_semi()
    while p.tok != XT_RBRACK and p.tok != XT_EOF {
        let elem = p.parse_composite_elem()
        {
            let (_, is_kv) = try_as<&KeyValueExpr>(elem)
            if is_kv {
                cl.n_keys += 1
            }
        }
        cl.elem_list = cl.elem_list.appending(elem)
        if p.tok == XT_COMMA or p.tok == XT_SEMI {
            p.next()
            p.skip_semi()
        } else {
            break
        }
    }
    cl.rbrace = p.pos()
    p.want(XT_RBRACK)
    return cl
}

function (mutable p: &XParser).parse_map_literal() -> &CompositeLit {
    let pos = p.pos()
    p.want(XT_LBRACE)
    let saved = p.xnest
    p.xnest = 0
    defer function() {
        p.xnest = saved
    }()
    let mutable cl = &CompositeLit {}
    cl.expr.node.pos_field = pos
    p.skip_semi()
    while p.tok != XT_RBRACE and p.tok != XT_EOF {
        let k = p.parse_composite_value()
        p.want(XT_COLON)
        let v = p.parse_composite_value()
        cl.n_keys += 1
        cl.elem_list = cl.elem_list.appending(&KeyValueExpr { key: k, value: v, expr: Expr_inner { node: Node_inner { pos_field: start_pos(k) } } })
        if p.tok == XT_COMMA or p.tok == XT_SEMI {
            p.next()
            p.skip_semi()
        } else {
            break
        }
    }
    cl.rbrace = p.pos()
    p.want(XT_RBRACE)
    return cl
}
