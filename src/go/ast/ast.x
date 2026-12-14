// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package ast declares the types used to represent syntax trees for Go
// packages.
//
// Syntax trees may be constructed directly, but they are typically
// produced from Go source code by the parser; see the
// [go/parser.ParseFile] function.

// Translated from go1.27.5 src/go/ast/ast.go
module ast

import go.token
import strings

// All node types implement the Node interface.
export interface Node {
    function pos() -> token::Pos
    function end() -> token::Pos
}

// All expression nodes implement the Expr interface.
export interface Expr extends Node {
    private function expr_node()
}

// All statement nodes implement the Stmt interface.
export interface Stmt extends Node {
    private function stmt_node()
}

// All declaration nodes implement the Decl interface.
export interface Decl extends Node {
    private function decl_node()
}

// A Comment node represents a single //-style or /*-style comment.
// The Text field contains the comment text without carriage returns (\r) that
// may have been present in the source. Because a comment's end position is
// computed using Text.length(), the position reported by `Comment.end` does not match the
// true source end position for comments containing carriage returns.
export struct Comment {
    export slash: token::Pos,
    export text: string,
}

export function (c: &Comment).pos() -> token::Pos {
    return c.slash
}

export function (c: &Comment).end() -> token::Pos {
    return ((c.slash as integer) + c.text.length()) as token::Pos
}

// A CommentGroup represents a sequence of comments
// with no other tokens and no empty lines between.
export struct CommentGroup {
    export list: [&Comment],
}

export function (mutable g: &CommentGroup).pos() -> token::Pos {
    return g.list[0].pos()
}

export function (mutable g: &CommentGroup).end() -> token::Pos {
    return g.list[g.list.length() - 1].end()
}

function is_whitespace(ch: byte) -> boolean {
    return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r'
}

function strip_trailing_whitespace(s: string) -> string {
    let mutable i = s.length()
    while i > 0 and is_whitespace(s[i - 1]) {
        i -= 1
    }
    return s[0..<i]
}

// CommentGroup.text returns the text of the comment.
// Comment markers (//, /*, and */), the first space of a line comment, and
// leading and trailing empty lines are removed.
// Comment directives like "//line" and "//go:noinline" are also removed.
// Multiple empty lines are reduced to one, and trailing space on lines is trimmed.
// Unless the result is empty, it is newline-terminated.
export function (g: &CommentGroup).text() -> string {
    if g == nil {
        return ""
    }
    let mutable comments = ([string])::with_length(g.list.length())
    for (i, c) in g.list {
        comments[i] = c.text
    }
    let mutable lines = ([string])::with_capacity(10)
    for c in comments {
        when c[1] is {
            '/' => {
                c = c[2..]
                if c.length() == 0 {
                    break
                }
                if c[0] == ' ' {
                    c = c[1..]
                    break
                }
                if is_directive(c) {
                    continue
                }
            }
            '*' => {
                c = c[2..<c.length() - 2]
            }
        }
        let cl = strings::split_seq(c, "\n")
        for l in cl {
            lines = lines.appending(strip_trailing_whitespace(l))
        }
    }
    let mutable n = 0
    for line in lines {
        if line != "" or (n > 0 and lines[n - 1] != "") {
            lines[n] = line
            n += 1
        }
    }
    lines = lines[0..<n]
    if n > 0 and lines[n - 1] != "" {
        lines = lines.appending("")
    }
    return strings::join(lines, "\n")
}

// is_directive reports whether c is a comment directive.
// This code is also in go/printer.
function is_directive(c: string) -> boolean {
    if strings::has_prefix(c, "line ") or strings::has_prefix(c, "extern ") or strings::has_prefix(c, "export ") {
        return true
    }
    let colon = strings::index(c, ":")
    if colon <= 0 or colon + 1 >= c.length() {
        return false
    }
    {
        let mutable i = 0
        while i <= colon + 1 {
            if i == colon {
                i += 1
                continue
            }
            let b = c[i]
            if not (('a' <= b and b <= 'z') or ('0' <= b and b <= '9')) {
                return false
            }
            i += 1
        }
    }
    return true
}

// A Field represents a Field declaration list in a struct type,
// a method list in an interface type, or a parameter/result declaration
// in a signature.
// `Field.names` is nil for unnamed parameters (parameter lists which only contain types)
// and embedded struct fields. In the latter case, the field name is the type name.
export struct Field {
    export doc: &CommentGroup,
    export names: [&Ident],
    export type: Expr,
    export tag: &BasicLit,
    export comment: &CommentGroup,
}

export function (mutable f: &Field).pos() -> token::Pos {
    if f.names.length() > 0 {
        return f.names[0].pos()
    }
    if f.type != nil {
        return f.type.pos()
    }
    return token::NO_POS
}

export function (mutable f: &Field).end() -> token::Pos {
    if f.tag != nil {
        return f.tag.end()
    }
    if f.type != nil {
        return f.type.end()
    }
    if f.names.length() > 0 {
        return f.names[f.names.length() - 1].end()
    }
    return token::NO_POS
}

// A FieldList represents a list of Fields, enclosed by parentheses,
// curly braces, or square brackets.
export struct FieldList {
    export opening: token::Pos,
    export list: [&Field],
    export closing: token::Pos,
}

export function (mutable f: &FieldList).pos() -> token::Pos {
    if f.opening.is_valid() {
        return f.opening
    }
    if f.list.length() > 0 {
        return f.list[0].pos()
    }
    return token::NO_POS
}

export function (mutable f: &FieldList).end() -> token::Pos {
    if f.closing.is_valid() {
        return f.closing + 1
    }
    {
        let n = f.list.length()
        if n > 0 {
            return f.list[n - 1].end()
        }
    }
    return token::NO_POS
}

// FieldList.num_fields returns the number of parameters or struct fields represented by a `FieldList`.
export function (f: &FieldList).num_fields() -> integer {
    let mutable n = 0
    if f != nil {
        for g in f.list {
            let mutable m = g.names.length()
            if m == 0 {
                m = 1
            }
            n += m
        }
    }
    return n
}

// A BadExpr node is a placeholder for an expression containing
// syntax errors for which a correct expression node cannot be
// created.
export struct BadExpr {
    export from: token::Pos,
    export to: token::Pos,
}

// An Ident node represents an identifier.
export struct Ident {
    export name_pos: token::Pos,
    export name: string,
    export obj: &Object,
}

// An Ellipsis node stands for the "..." type in a
// parameter list or the "..." length in an array type.
export struct Ellipsis {
    export ellipsis: token::Pos,
    export elt: Expr,
}

// A BasicLit node represents a literal of basic type.
// Note that for the CHAR and STRING kinds, the literal is stored
// with its quotes. For example, for a double-quoted STRING, the
// first and the last character in the Value field will be ". The
// `strconv::unquote` and `strconv::unquote_char` functions can be
// used to unquote STRING and CHAR values, respectively.
// For raw string literals (Kind == token.STRING && Value[0] == '`'),
// the Value field contains the string text without carriage returns (\r) that
// may have been present in the source.
export struct BasicLit {
    export value_pos: token::Pos,
    export value_end: token::Pos,
    export kind: token::Token,
    export value: string,
}

// A FuncLit node represents a function literal.
export struct FuncLit {
    export type: &FuncType,
    export body: &BlockStmt,
}

// A CompositeLit node represents a composite literal.
export struct CompositeLit {
    export type: Expr,
    export lbrace: token::Pos,
    export elts: [Expr],
    export rbrace: token::Pos,
    export incomplete: boolean,
}

// A ParenExpr node represents a parenthesized expression.
export struct ParenExpr {
    export lparen: token::Pos,
    export x: Expr,
    export rparen: token::Pos,
}

// A SelectorExpr node represents an expression followed by a selector.
export struct SelectorExpr {
    export x: Expr,
    export sel: &Ident,
}

// An IndexExpr node represents an expression followed by an index.
export struct IndexExpr {
    export x: Expr,
    export lbrack: token::Pos,
    export index: Expr,
    export rbrack: token::Pos,
}

// An IndexListExpr node represents an expression followed by multiple
// indices.
export struct IndexListExpr {
    export x: Expr,
    export lbrack: token::Pos,
    export indices: [Expr],
    export rbrack: token::Pos,
}

// A SliceExpr node represents an expression followed by slice indices.
export struct SliceExpr {
    export x: Expr,
    export lbrack: token::Pos,
    export low: Expr,
    export high: Expr,
    export max: Expr,
    export slice3: boolean,
    export rbrack: token::Pos,
}

// A TypeAssertExpr node represents an expression followed by a
// type assertion.
export struct TypeAssertExpr {
    export x: Expr,
    export lparen: token::Pos,
    export type: Expr,
    export rparen: token::Pos,
}

// A CallExpr node represents an expression followed by an argument list.
export struct CallExpr {
    export fun: Expr,
    export lparen: token::Pos,
    export args: [Expr],
    export ellipsis: token::Pos,
    export rparen: token::Pos,
}

// A StarExpr node represents an expression of the form "*" Expression.
// Semantically it could be a unary "*" expression, or a pointer type.
export struct StarExpr {
    export star: token::Pos,
    export x: Expr,
}

// A UnaryExpr node represents a unary expression.
// Unary "*" expressions are represented via StarExpr nodes.
export struct UnaryExpr {
    export op_pos: token::Pos,
    export op: token::Token,
    export x: Expr,
}

// A BinaryExpr node represents a binary expression.
export struct BinaryExpr {
    export x: Expr,
    export op_pos: token::Pos,
    export op: token::Token,
    export y: Expr,
}

// A KeyValueExpr node represents (key : value) pairs
// in composite literals.
export struct KeyValueExpr {
    export key: Expr,
    export colon: token::Pos,
    export value: Expr,
}

// The direction of a channel type is indicated by a bit
// mask including one or both of the following constants.
export type ChanDir = integer

export const SEND: ChanDir = 1

export const RECV: ChanDir = 2

// An ArrayType node represents an array or slice type.
export struct ArrayType {
    export lbrack: token::Pos,
    export len: Expr,
    export elt: Expr,
}

// A StructType node represents a struct type.
export struct StructType {
    export struct: token::Pos,
    export fields: &FieldList,
    export incomplete: boolean,
}

// A FuncType node represents a function type.
export struct FuncType {
    export func: token::Pos,
    export type_params: &FieldList,
    export params: &FieldList,
    export results: &FieldList,
}

// An InterfaceType node represents an interface type.
export struct InterfaceType {
    export interface: token::Pos,
    export methods: &FieldList,
    export incomplete: boolean,
}

// A MapType node represents a map type.
export struct MapType {
    export map: token::Pos,
    export key: Expr,
    export value: Expr,
}

// A ChanType node represents a channel type.
export struct ChanType {
    export begin: token::Pos,
    export arrow: token::Pos,
    export dir: ChanDir,
    export value: Expr,
}

export function (x: &BadExpr).pos() -> token::Pos {
    return x.from
}

export function (x: &Ident).pos() -> token::Pos {
    return x.name_pos
}

export function (x: &Ellipsis).pos() -> token::Pos {
    return x.ellipsis
}

export function (x: &BasicLit).pos() -> token::Pos {
    return x.value_pos
}

export function (mutable x: &FuncLit).pos() -> token::Pos {
    return x.type.pos()
}

export function (x: &CompositeLit).pos() -> token::Pos {
    if x.type != nil {
        return x.type.pos()
    }
    return x.lbrace
}

export function (x: &ParenExpr).pos() -> token::Pos {
    return x.lparen
}

export function (x: &SelectorExpr).pos() -> token::Pos {
    return x.x.pos()
}

export function (x: &IndexExpr).pos() -> token::Pos {
    return x.x.pos()
}

export function (x: &IndexListExpr).pos() -> token::Pos {
    return x.x.pos()
}

export function (x: &SliceExpr).pos() -> token::Pos {
    return x.x.pos()
}

export function (x: &TypeAssertExpr).pos() -> token::Pos {
    return x.x.pos()
}

export function (x: &CallExpr).pos() -> token::Pos {
    return x.fun.pos()
}

export function (x: &StarExpr).pos() -> token::Pos {
    return x.star
}

export function (x: &UnaryExpr).pos() -> token::Pos {
    return x.op_pos
}

export function (x: &BinaryExpr).pos() -> token::Pos {
    return x.x.pos()
}

export function (x: &KeyValueExpr).pos() -> token::Pos {
    return x.key.pos()
}

export function (x: &ArrayType).pos() -> token::Pos {
    return x.lbrack
}

export function (x: &StructType).pos() -> token::Pos {
    return x.struct
}

export function (mutable x: &FuncType).pos() -> token::Pos {
    if x.func.is_valid() or x.params == nil {
        return x.func
    }
    return x.params.pos()
}

export function (x: &InterfaceType).pos() -> token::Pos {
    return x.interface
}

export function (x: &MapType).pos() -> token::Pos {
    return x.map
}

export function (x: &ChanType).pos() -> token::Pos {
    return x.begin
}

export function (x: &BadExpr).end() -> token::Pos {
    return x.to
}

export function (x: &Ident).end() -> token::Pos {
    return ((x.name_pos as integer) + x.name.length()) as token::Pos
}

export function (x: &Ellipsis).end() -> token::Pos {
    if x.elt != nil {
        return x.elt.end()
    }
    return x.ellipsis + 3
}

export function (x: &BasicLit).end() -> token::Pos {
    if not x.value_end.is_valid() {
        return ((x.value_pos as integer) + x.value.length()) as token::Pos
    }
    return x.value_end
}

export function (mutable x: &FuncLit).end() -> token::Pos {
    return x.body.end()
}

export function (x: &CompositeLit).end() -> token::Pos {
    return x.rbrace + 1
}

export function (x: &ParenExpr).end() -> token::Pos {
    return x.rparen + 1
}

export function (mutable x: &SelectorExpr).end() -> token::Pos {
    return x.sel.end()
}

export function (x: &IndexExpr).end() -> token::Pos {
    return x.rbrack + 1
}

export function (x: &IndexListExpr).end() -> token::Pos {
    return x.rbrack + 1
}

export function (x: &SliceExpr).end() -> token::Pos {
    return x.rbrack + 1
}

export function (x: &TypeAssertExpr).end() -> token::Pos {
    return x.rparen + 1
}

export function (x: &CallExpr).end() -> token::Pos {
    return x.rparen + 1
}

export function (x: &StarExpr).end() -> token::Pos {
    return x.x.end()
}

export function (x: &UnaryExpr).end() -> token::Pos {
    return x.x.end()
}

export function (x: &BinaryExpr).end() -> token::Pos {
    return x.y.end()
}

export function (x: &KeyValueExpr).end() -> token::Pos {
    return x.value.end()
}

export function (x: &ArrayType).end() -> token::Pos {
    return x.elt.end()
}

export function (mutable x: &StructType).end() -> token::Pos {
    return x.fields.end()
}

export function (mutable x: &FuncType).end() -> token::Pos {
    if x.results != nil {
        return x.results.end()
    }
    return x.params.end()
}

export function (mutable x: &InterfaceType).end() -> token::Pos {
    return x.methods.end()
}

export function (x: &MapType).end() -> token::Pos {
    return x.value.end()
}

export function (x: &ChanType).end() -> token::Pos {
    return x.value.end()
}

// exprNode() ensures that only expression/type nodes can be
// assigned to an Expr.
function (&BadExpr).expr_node() {
}

function (&Ident).expr_node() {
}

function (&Ellipsis).expr_node() {
}

function (&BasicLit).expr_node() {
}

function (&FuncLit).expr_node() {
}

function (&CompositeLit).expr_node() {
}

function (&ParenExpr).expr_node() {
}

function (&SelectorExpr).expr_node() {
}

function (&IndexExpr).expr_node() {
}

function (&IndexListExpr).expr_node() {
}

function (&SliceExpr).expr_node() {
}

function (&TypeAssertExpr).expr_node() {
}

function (&CallExpr).expr_node() {
}

function (&StarExpr).expr_node() {
}

function (&UnaryExpr).expr_node() {
}

function (&BinaryExpr).expr_node() {
}

function (&KeyValueExpr).expr_node() {
}

function (&ArrayType).expr_node() {
}

function (&StructType).expr_node() {
}

function (&FuncType).expr_node() {
}

function (&InterfaceType).expr_node() {
}

function (&MapType).expr_node() {
}

function (&ChanType).expr_node() {
}

// new_ident creates a new `Ident` without position.
// Useful for ASTs generated by code other than the Go parser.
export function new_ident(name: string) -> &Ident {
    return &Ident { name_pos: token::NO_POS, name: name, obj: nil }
}

// is_exported reports whether name starts with an upper-case letter.
export function is_exported(name: string) -> boolean {
    return token::is_exported(name)
}

// Ident.is_exported reports whether id starts with an upper-case letter.
export function (id: &Ident).is_exported() -> boolean {
    return token::is_exported(id.name)
}

export function (id: &Ident).string() -> string {
    if id != nil {
        return id.name
    }
    return "<nil>"
}

// A BadStmt node is a placeholder for statements containing
// syntax errors for which no correct statement nodes can be
// created.
export struct BadStmt {
    export from: token::Pos,
    export to: token::Pos,
}

// A DeclStmt node represents a declaration in a statement list.
export struct DeclStmt {
    export decl: Decl,
}

// An EmptyStmt node represents an empty statement.
// The "position" of the empty statement is the position
// of the immediately following (explicit or implicit) semicolon.
export struct EmptyStmt {
    export semicolon: token::Pos,
    export implicit: boolean,
}

// A LabeledStmt node represents a labeled statement.
export struct LabeledStmt {
    export label: &Ident,
    export colon: token::Pos,
    export stmt: Stmt,
}

// An ExprStmt node represents a (stand-alone) expression
// in a statement list.
export struct ExprStmt {
    export x: Expr,
}

// A SendStmt node represents a send statement.
export struct SendStmt {
    export chan: Expr,
    export arrow: token::Pos,
    export value: Expr,
}

// An IncDecStmt node represents an increment or decrement statement.
export struct IncDecStmt {
    export x: Expr,
    export tok_pos: token::Pos,
    export tok: token::Token,
}

// An AssignStmt node represents an assignment or
// a short variable declaration.
export struct AssignStmt {
    export lhs: [Expr],
    export tok_pos: token::Pos,
    export tok: token::Token,
    export rhs: [Expr],
}

// A GoStmt node represents a go statement.
export struct GoStmt {
    export go: token::Pos,
    export call: &CallExpr,
}

// A DeferStmt node represents a defer statement.
export struct DeferStmt {
    export defer: token::Pos,
    export call: &CallExpr,
}

// A ReturnStmt node represents a return statement.
export struct ReturnStmt {
    export return: token::Pos,
    export results: [Expr],
}

// A BranchStmt node represents a break, continue, goto,
// or fallthrough statement.
export struct BranchStmt {
    export tok_pos: token::Pos,
    export tok: token::Token,
    export label: &Ident,
}

// A BlockStmt node represents a braced statement list.
export struct BlockStmt {
    export lbrace: token::Pos,
    export list: [Stmt],
    export rbrace: token::Pos,
}

// An IfStmt node represents an if statement.
export struct IfStmt {
    export if: token::Pos,
    export init: Stmt,
    export cond: Expr,
    export body: &BlockStmt,
    export else: Stmt,
}

// A CaseClause represents a case of an expression or type switch statement.
export struct CaseClause {
    export case: token::Pos,
    export list: [Expr],
    export colon: token::Pos,
    export body: [Stmt],
}

// A SwitchStmt node represents an expression switch statement.
export struct SwitchStmt {
    export switch: token::Pos,
    export init: Stmt,
    export tag: Expr,
    export body: &BlockStmt,
}

// A TypeSwitchStmt node represents a type switch statement.
export struct TypeSwitchStmt {
    export switch: token::Pos,
    export init: Stmt,
    export assign: Stmt,
    export body: &BlockStmt,
}

// A CommClause node represents a case of a select statement.
export struct CommClause {
    export case: token::Pos,
    export comm: Stmt,
    export colon: token::Pos,
    export body: [Stmt],
}

// A SelectStmt node represents a select statement.
export struct SelectStmt {
    export select: token::Pos,
    export body: &BlockStmt,
}

// A ForStmt represents a for statement.
export struct ForStmt {
    export for: token::Pos,
    export init: Stmt,
    export cond: Expr,
    export post: Stmt,
    export body: &BlockStmt,
}

// A RangeStmt represents a for statement with a range clause.
export struct RangeStmt {
    export for: token::Pos,
    export key: Expr,
    export value: Expr,
    export tok_pos: token::Pos,
    export tok: token::Token,
    export range: token::Pos,
    export x: Expr,
    export body: &BlockStmt,
}

export function (s: &BadStmt).pos() -> token::Pos {
    return s.from
}

export function (s: &DeclStmt).pos() -> token::Pos {
    return s.decl.pos()
}

export function (s: &EmptyStmt).pos() -> token::Pos {
    return s.semicolon
}

export function (mutable s: &LabeledStmt).pos() -> token::Pos {
    return s.label.pos()
}

export function (s: &ExprStmt).pos() -> token::Pos {
    return s.x.pos()
}

export function (s: &SendStmt).pos() -> token::Pos {
    return s.chan.pos()
}

export function (s: &IncDecStmt).pos() -> token::Pos {
    return s.x.pos()
}

export function (s: &AssignStmt).pos() -> token::Pos {
    return s.lhs[0].pos()
}

export function (s: &GoStmt).pos() -> token::Pos {
    return s.go
}

export function (s: &DeferStmt).pos() -> token::Pos {
    return s.defer
}

export function (s: &ReturnStmt).pos() -> token::Pos {
    return s.return
}

export function (s: &BranchStmt).pos() -> token::Pos {
    return s.tok_pos
}

export function (s: &BlockStmt).pos() -> token::Pos {
    return s.lbrace
}

export function (s: &IfStmt).pos() -> token::Pos {
    return s.if
}

export function (s: &CaseClause).pos() -> token::Pos {
    return s.case
}

export function (s: &SwitchStmt).pos() -> token::Pos {
    return s.switch
}

export function (s: &TypeSwitchStmt).pos() -> token::Pos {
    return s.switch
}

export function (s: &CommClause).pos() -> token::Pos {
    return s.case
}

export function (s: &SelectStmt).pos() -> token::Pos {
    return s.select
}

export function (s: &ForStmt).pos() -> token::Pos {
    return s.for
}

export function (s: &RangeStmt).pos() -> token::Pos {
    return s.for
}

export function (s: &BadStmt).end() -> token::Pos {
    return s.to
}

export function (s: &DeclStmt).end() -> token::Pos {
    return s.decl.end()
}

export function (s: &EmptyStmt).end() -> token::Pos {
    if s.implicit {
        return s.semicolon
    }
    return s.semicolon + 1
}

export function (s: &LabeledStmt).end() -> token::Pos {
    return s.stmt.end()
}

export function (s: &ExprStmt).end() -> token::Pos {
    return s.x.end()
}

export function (s: &SendStmt).end() -> token::Pos {
    return s.value.end()
}

export function (s: &IncDecStmt).end() -> token::Pos {
    return s.tok_pos + 2
}

export function (s: &AssignStmt).end() -> token::Pos {
    return s.rhs[s.rhs.length() - 1].end()
}

export function (mutable s: &GoStmt).end() -> token::Pos {
    return s.call.end()
}

export function (mutable s: &DeferStmt).end() -> token::Pos {
    return s.call.end()
}

export function (s: &ReturnStmt).end() -> token::Pos {
    {
        let n = s.results.length()
        if n > 0 {
            return s.results[n - 1].end()
        }
    }
    return s.return + 6
}

export function (mutable s: &BranchStmt).end() -> token::Pos {
    if s.label != nil {
        return s.label.end()
    }
    return ((s.tok_pos as integer) + s.tok.string().length()) as token::Pos
}

export function (s: &BlockStmt).end() -> token::Pos {
    if s.rbrace.is_valid() {
        return s.rbrace + 1
    }
    {
        let n = s.list.length()
        if n > 0 {
            return s.list[n - 1].end()
        }
    }
    return s.lbrace + 1
}

export function (mutable s: &IfStmt).end() -> token::Pos {
    if s.else != nil {
        return s.else.end()
    }
    return s.body.end()
}

export function (s: &CaseClause).end() -> token::Pos {
    {
        let n = s.body.length()
        if n > 0 {
            return s.body[n - 1].end()
        }
    }
    return s.colon + 1
}

export function (mutable s: &SwitchStmt).end() -> token::Pos {
    return s.body.end()
}

export function (mutable s: &TypeSwitchStmt).end() -> token::Pos {
    return s.body.end()
}

export function (s: &CommClause).end() -> token::Pos {
    {
        let n = s.body.length()
        if n > 0 {
            return s.body[n - 1].end()
        }
    }
    return s.colon + 1
}

export function (mutable s: &SelectStmt).end() -> token::Pos {
    return s.body.end()
}

export function (mutable s: &ForStmt).end() -> token::Pos {
    return s.body.end()
}

export function (mutable s: &RangeStmt).end() -> token::Pos {
    return s.body.end()
}

// stmtNode() ensures that only statement nodes can be
// assigned to a Stmt.
function (&BadStmt).stmt_node() {
}

function (&DeclStmt).stmt_node() {
}

function (&EmptyStmt).stmt_node() {
}

function (&LabeledStmt).stmt_node() {
}

function (&ExprStmt).stmt_node() {
}

function (&SendStmt).stmt_node() {
}

function (&IncDecStmt).stmt_node() {
}

function (&AssignStmt).stmt_node() {
}

function (&GoStmt).stmt_node() {
}

function (&DeferStmt).stmt_node() {
}

function (&ReturnStmt).stmt_node() {
}

function (&BranchStmt).stmt_node() {
}

function (&BlockStmt).stmt_node() {
}

function (&IfStmt).stmt_node() {
}

function (&CaseClause).stmt_node() {
}

function (&SwitchStmt).stmt_node() {
}

function (&TypeSwitchStmt).stmt_node() {
}

function (&CommClause).stmt_node() {
}

function (&SelectStmt).stmt_node() {
}

function (&ForStmt).stmt_node() {
}

function (&RangeStmt).stmt_node() {
}

// The Spec type stands for any of *ImportSpec, *ValueSpec, and *TypeSpec.
export interface Spec extends Node {
    private function spec_node()
}

// An ImportSpec node represents a single package import.
export struct ImportSpec {
    export doc: &CommentGroup,
    export name: &Ident,
    export path: &BasicLit,
    export comment: &CommentGroup,
    export end_pos: token::Pos,
}

// A ValueSpec node represents a constant or variable declaration
// (ConstSpec or VarSpec production).
export struct ValueSpec {
    export doc: &CommentGroup,
    export names: [&Ident],
    export type: Expr,
    export values: [Expr],
    export comment: &CommentGroup,
}

// A TypeSpec node represents a type declaration (TypeSpec production).
export struct TypeSpec {
    export doc: &CommentGroup,
    export name: &Ident,
    export type_params: &FieldList,
    export assign: token::Pos,
    export type: Expr,
    export comment: &CommentGroup,
}

export function (mutable s: &ImportSpec).pos() -> token::Pos {
    if s.name != nil {
        return s.name.pos()
    }
    return s.path.pos()
}

export function (mutable s: &ValueSpec).pos() -> token::Pos {
    return s.names[0].pos()
}

export function (mutable s: &TypeSpec).pos() -> token::Pos {
    return s.name.pos()
}

export function (mutable s: &ImportSpec).end() -> token::Pos {
    if s.end_pos != 0 {
        return s.end_pos
    }
    return s.path.end()
}

export function (mutable s: &ValueSpec).end() -> token::Pos {
    {
        let n = s.values.length()
        if n > 0 {
            return s.values[n - 1].end()
        }
    }
    if s.type != nil {
        return s.type.end()
    }
    return s.names[s.names.length() - 1].end()
}

export function (s: &TypeSpec).end() -> token::Pos {
    return s.type.end()
}

// specNode() ensures that only spec nodes can be
// assigned to a Spec.
function (&ImportSpec).spec_node() {
}

function (&ValueSpec).spec_node() {
}

function (&TypeSpec).spec_node() {
}

// A BadDecl node is a placeholder for a declaration containing
// syntax errors for which a correct declaration node cannot be
// created.
export struct BadDecl {
    export from: token::Pos,
    export to: token::Pos,
}

// A GenDecl node (generic declaration node) represents an import,
// constant, type or variable declaration. A valid Lparen position
// (Lparen.IsValid()) indicates a parenthesized declaration.
// Relationship between Tok value and Specs element type:
// token.IMPORT  *ImportSpec
// token.CONST   *ValueSpec
// token.TYPE    *TypeSpec
// token.VAR     *ValueSpec
export struct GenDecl {
    export doc: &CommentGroup,
    export tok_pos: token::Pos,
    export tok: token::Token,
    export lparen: token::Pos,
    export specs: [Spec],
    export rparen: token::Pos,
}

// A FuncDecl node represents a function declaration.
export struct FuncDecl {
    export doc: &CommentGroup,
    export recv: &FieldList,
    export name: &Ident,
    export type: &FuncType,
    export body: &BlockStmt,
}

export function (d: &BadDecl).pos() -> token::Pos {
    return d.from
}

export function (d: &GenDecl).pos() -> token::Pos {
    return d.tok_pos
}

export function (mutable d: &FuncDecl).pos() -> token::Pos {
    return d.type.pos()
}

export function (d: &BadDecl).end() -> token::Pos {
    return d.to
}

export function (d: &GenDecl).end() -> token::Pos {
    if d.rparen.is_valid() {
        return d.rparen + 1
    }
    return d.specs[0].end()
}

export function (mutable d: &FuncDecl).end() -> token::Pos {
    if d.body != nil {
        return d.body.end()
    }
    return d.type.end()
}

// declNode() ensures that only declaration nodes can be
// assigned to a Decl.
function (&BadDecl).decl_node() {
}

function (&GenDecl).decl_node() {
}

function (&FuncDecl).decl_node() {
}

// A File node represents a Go source file.
// The Comments list contains all comments in the source file in order of
// appearance, including the comments that are pointed to from other nodes
// via Doc and Comment fields.
// For correct printing of source code containing comments (using packages
// go/format and go/printer), special care must be taken to update comments
// when a File's syntax tree is modified: For printing, comments are interspersed
// between tokens based on their position. If syntax tree nodes are
// removed or moved, relevant comments in their vicinity must also be removed
// (from the `File.comments` list) or moved accordingly (by updating their
// positions). A `CommentMap` may be used to facilitate some of these operations.
// Whether and how a comment is associated with a node depends on the
// interpretation of the syntax tree by the manipulating program: except for Doc
// and `Comment` comments directly associated with nodes, the remaining comments
// are "free-floating" (see also issues [#18593], [#20744]).
// [#18593]: https://go.dev/issue/18593
// [#20744]: https://go.dev/issue/20744
export struct File {
    export doc: &CommentGroup,
    export package: token::Pos,
    export name: &Ident,
    export decls: [Decl],
    export file_start: token::Pos,
    export file_end: token::Pos,
    export scope: &Scope,
    export imports: [&ImportSpec],
    export unresolved: [&Ident],
    export comments: [&CommentGroup],
    export go_version: string,
}

// File.pos returns the position of the package declaration.
// It may be invalid, for example in an empty file.
// (Use FileStart for the start of the entire file. It is always valid.)
export function (f: &File).pos() -> token::Pos {
    return f.package
}

// File.end returns the end of the last declaration in the file.
// It may be invalid, for example in an empty file.
// (Use FileEnd for the end of the entire file. It is always valid.)
export function (mutable f: &File).end() -> token::Pos {
    {
        let n = f.decls.length()
        if n > 0 {
            return f.decls[n - 1].end()
        }
    }
    return f.name.end()
}

// A Package node represents a set of source files
// collectively building a Go package.
// Deprecated: use the type checker [go/types] instead; see `Object`.
export struct Package {
    export name: string,
    export scope: &Scope,
    export imports: {string: &Object},
    export files: {string: &File},
}

export function (p: &Package).pos() -> token::Pos {
    return token::NO_POS
}

export function (p: &Package).end() -> token::Pos {
    return token::NO_POS
}

// is_generated reports whether the file was generated by a program,
// not handwritten, by detecting the special comment described
// at https://go.dev/s/generatedcode.
// The syntax tree must have been parsed with the [go/parser.ParseComments] flag.
// Example:
// f, err := parser.ParseFile(fset, filename, src, parser.ParseComments|parser.PackageClauseOnly|parser.SkipObjectResolution)
// if err != nil { ... }
// gen := ast.IsGenerated(f)
export function is_generated(file: &File) -> boolean {
    let (_, ok) = generator(file)
    return ok
}

function generator(file: &File) -> (string, boolean) {
    for group in file.comments {
        for comment in group.list {
            if comment.pos() > file.package {
                break
            }
            // opt: check Contains first to avoid unnecessary array allocation in Split.
            const PREFIX = "// Code generated "
            if strings::contains(comment.text, PREFIX) {
                for line in strings::split_seq(comment.text, "\n") {
                    {
                        let (rest, ok) = strings::cut_prefix(line, PREFIX)
                        if ok {
                            {
                                let (gen, ok) = strings::cut_suffix(rest, " DO NOT EDIT.")
                                if ok {
                                    return (gen, true)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return ("", false)
}

// unparen returns the expression with any enclosing parentheses removed.
export function unparen(mutable e: Expr) -> Expr {
    loop {
        let (paren, ok) = try_as<&ParenExpr>(e)
        if not ok {
            return e
        }
        e = paren.x
    }
}
