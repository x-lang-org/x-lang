// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/ast/astutil/enclosing.go
module astutil

import fmt
import go.ast
import go.token
import sort

// path_enclosing_interval returns the node that encloses the source
// interval [start, end), and all its ancestors up to the AST root.
// The definition of "enclosing" used by this function considers
// additional whitespace abutting a node to be enclosed by it.
// In this example:
// z := x + y // add them
// <-A->
// <----B----->
// the ast.BinaryExpr(+) node is considered to enclose interval B
// even though its [Pos()..End()) is actually only interval A.
// This behaviour makes user interfaces more tolerant of imperfect
// input.
// This function treats tokens as nodes, though they are not included
// in the result. e.g. PathEnclosingInterval("+") returns the
// enclosing ast.BinaryExpr("x + y").
// If start==end, the 1-char interval following start is used instead.
// The 'exact' result is true if the interval contains only path[0]
// and perhaps some adjacent whitespace.  It is false if the interval
// overlaps multiple children of path[0], or if it contains only
// interior whitespace of path[0].
// In this example:
// z := x + y // add them
// <--C-->     <---E-->
// ^
// D
// intervals C, D and E are inexact.  C is contained by the
// z-assignment statement, because it spans three of its children (:=,
// x, +).  So too is the 1-char interval D, because it contains only
// interior whitespace of the assignment.  E is considered interior
// whitespace of the BlockStmt containing the assignment.
// The resulting path is never empty; it always contains at least the
// 'root' *ast.File.  Ideally PathEnclosingInterval would reject
// intervals that lie wholly or partially outside the range of the
// file, but unfortunately ast.File records only the token.Pos of
// the 'package' keyword, but not of the start of the file itself.
export function path_enclosing_interval(mutable root: &ast::File, mutable start: token::Pos, mutable end: token::Pos) -> ([ast::Node], boolean) {
    let mutable path: [ast::Node] = nil
    let mutable exact: boolean = false
    let mutable visit: (ast::Node) -> boolean = nil
    visit = function(node: ast::Node) -> boolean {
        path = path.appending(node)
        let node_pos = node.pos()
        let node_end = node.end()
        if start < node_pos {
            start = node_pos
        }
        if end > node_end {
            end = node_end
        }
        let children = children_of(node)
        let l = children.length()
        for (i, child) in children {
            let child_pos = child.pos()
            let child_end = child.end()
            let mutable aug_pos = child_pos
            let mutable aug_end = child_end
            if i > 0 {
                aug_pos = children[i - 1].end()
            }
            if i < l - 1 {
                let next_child_pos = children[i + 1].pos()
                if start >= aug_end and end <= next_child_pos {
                    return false
                }
                aug_end = next_child_pos
            }
            if aug_pos <= start and end <= aug_end {
                if is<TokenNode>(child) {
                    return true
                }
                {
                    let (decl, ok) = try_as<&ast::FuncDecl>(node)
                    if ok {
                        {
                            let (fields, ok) = try_as<&ast::FieldList>(child)
                            if ok and fields != decl.recv {
                                path = path.appending(decl.type)
                            }
                        }
                    }
                }
                return visit(child)
            }
            if start < child_end and end > aug_end {
                break
            }
        }
        if start == node_pos and end == node_end {
            return true
        }
        return false
    }
    if start > end {
        (start, end) = (end, start)
    }
    if start < root.end() and end > root.pos() {
        if start == end {
            end = start + 1
        }
        exact = visit(root)
        {
            let mutable i = 0
            let l = path.length()
            while i < l / 2 {
                (path[i], path[l - 1 - i]) = (path[l - 1 - i], path[i])
                i += 1
            }
        }
    } else {
        path = path.appending(root)
    }
    return (path, exact)
}

// TokenNode is a dummy implementation of ast.Node for a single token.
// They are used transiently by PathEnclosingInterval but never escape
// this package.
struct TokenNode {
    pos_field: token::Pos,
    end_field: token::Pos,
}

export function (n: TokenNode).pos() -> token::Pos {
    return n.pos_field
}

export function (n: TokenNode).end() -> token::Pos {
    return n.end_field
}

function tok(pos: token::Pos, len: integer) -> ast::Node {
    return TokenNode { pos_field: pos, end_field: pos + (len as token::Pos) }
}

// children_of returns the direct non-nil children of ast.Node n.
// It may include fake ast.Node implementations for bare tokens.
// it is not safe to call (e.g.) ast.Walk on such nodes.
function children_of(n: ast::Node) -> [ast::Node] {
    let mutable children: [ast::Node] = nil
    ast::inspect(n, function(node: ast::Node) -> boolean {
        if node == n {
            return true
        }
        if node != nil {
            children = children.appending(node)
        }
        return false
    })
    when n is {
        &ast::ArrayType as n => {
            children = children.appending_all([tok(n.lbrack, "[".length()), tok(n.elt.end(), "]".length())])
        }
        &ast::AssignStmt as n => {
            children = children.appending(tok(n.tok_pos, n.tok.string().length()))
        }
        &ast::BasicLit as n => {
            children = children.appending(tok(n.value_pos, n.value.length()))
        }
        &ast::BinaryExpr as n => {
            children = children.appending(tok(n.op_pos, n.op.string().length()))
        }
        &ast::BlockStmt as n => {
            if n.lbrace.is_valid() {
                children = children.appending(tok(n.lbrace, "{".length()))
            }
            if n.rbrace.is_valid() {
                children = children.appending(tok(n.rbrace, "}".length()))
            }
        }
        &ast::BranchStmt as n => {
            children = children.appending(tok(n.tok_pos, n.tok.string().length()))
        }
        &ast::CallExpr as n => {
            children = children.appending_all([tok(n.lparen, "(".length()), tok(n.rparen, ")".length())])
            if n.ellipsis != 0 {
                children = children.appending(tok(n.ellipsis, "...".length()))
            }
        }
        &ast::CaseClause as n => {
            if n.list == nil {
                children = children.appending(tok(n.case, "default".length()))
            } else {
                children = children.appending(tok(n.case, "case".length()))
            }
            children = children.appending(tok(n.colon, ":".length()))
        }
        &ast::ChanType as n => {
            when n.dir is {
                ast::RECV => {
                    children = children.appending(tok(n.begin, "<-chan".length()))
                }
                ast::SEND => {
                    children = children.appending(tok(n.begin, "chan<-".length()))
                }
                (ast::RECV | ast::SEND) => {
                    children = children.appending(tok(n.begin, "chan".length()))
                }
            }
        }
        &ast::CommClause as n => {
            if n.comm == nil {
                children = children.appending(tok(n.case, "default".length()))
            } else {
                children = children.appending(tok(n.case, "case".length()))
            }
            children = children.appending(tok(n.colon, ":".length()))
        }
        &ast::Comment => {
        }
        &ast::CommentGroup => {
        }
        &ast::CompositeLit as n => {
            children = children.appending_all([tok(n.lbrace, "{".length()), tok(n.rbrace, "{".length())])
        }
        &ast::DeclStmt => {
        }
        &ast::DeferStmt as n => {
            children = children.appending(tok(n.defer, "defer".length()))
        }
        &ast::Ellipsis as n => {
            children = children.appending(tok(n.ellipsis, "...".length()))
        }
        &ast::EmptyStmt => {
        }
        &ast::ExprStmt => {
        }
        &ast::Field => {
        }
        &ast::FieldList as n => {
            if n.opening.is_valid() {
                children = children.appending(tok(n.opening, "(".length()))
            }
            if n.closing.is_valid() {
                children = children.appending(tok(n.closing, ")".length()))
            }
        }
        &ast::File as n => {
            children = children.appending(tok(n.package, "package".length()))
        }
        &ast::ForStmt as n => {
            children = children.appending(tok(n.for, "for".length()))
        }
        &ast::FuncDecl as n => {
            children = nil
            children = children.appending(tok(n.type.func, "func".length()))
            if n.recv != nil {
                children = children.appending(n.recv)
            }
            children = children.appending(n.name)
            {
                let tparams = n.type.type_params
                if tparams != nil {
                    children = children.appending(tparams)
                }
            }
            if n.type.params != nil {
                children = children.appending(n.type.params)
            }
            if n.type.results != nil {
                children = children.appending(n.type.results)
            }
            if n.body != nil {
                children = children.appending(n.body)
            }
        }
        &ast::FuncLit => {
        }
        &ast::FuncType as n => {
            if n.func != 0 {
                children = children.appending(tok(n.func, "func".length()))
            }
        }
        &ast::GenDecl as n => {
            children = children.appending(tok(n.tok_pos, n.tok.string().length()))
            if n.lparen != 0 {
                children = children.appending_all([tok(n.lparen, "(".length()), tok(n.rparen, ")".length())])
            }
        }
        &ast::GoStmt as n => {
            children = children.appending(tok(n.go, "go".length()))
        }
        &ast::Ident as n => {
            children = children.appending(tok(n.name_pos, n.name.length()))
        }
        &ast::IfStmt as n => {
            children = children.appending(tok(n.if, "if".length()))
        }
        &ast::ImportSpec => {
        }
        &ast::IncDecStmt as n => {
            children = children.appending(tok(n.tok_pos, n.tok.string().length()))
        }
        &ast::IndexExpr as n => {
            children = children.appending_all([tok(n.lbrack, "[".length()), tok(n.rbrack, "]".length())])
        }
        &ast::IndexListExpr as n => {
            children = children.appending_all([tok(n.lbrack, "[".length()), tok(n.rbrack, "]".length())])
        }
        &ast::InterfaceType as n => {
            children = children.appending(tok(n.interface, "interface".length()))
        }
        &ast::KeyValueExpr as n => {
            children = children.appending(tok(n.colon, ":".length()))
        }
        &ast::LabeledStmt as n => {
            children = children.appending(tok(n.colon, ":".length()))
        }
        &ast::MapType as n => {
            children = children.appending(tok(n.map, "map".length()))
        }
        &ast::ParenExpr as n => {
            children = children.appending_all([tok(n.lparen, "(".length()), tok(n.rparen, ")".length())])
        }
        &ast::RangeStmt as n => {
            children = children.appending_all([tok(n.for, "for".length()), tok(n.tok_pos, n.tok.string().length())])
        }
        &ast::ReturnStmt as n => {
            children = children.appending(tok(n.return, "return".length()))
        }
        &ast::SelectStmt as n => {
            children = children.appending(tok(n.select, "select".length()))
        }
        &ast::SelectorExpr => {
        }
        &ast::SendStmt as n => {
            children = children.appending(tok(n.arrow, "<-".length()))
        }
        &ast::SliceExpr as n => {
            children = children.appending_all([tok(n.lbrack, "[".length()), tok(n.rbrack, "]".length())])
        }
        &ast::StarExpr as n => {
            children = children.appending(tok(n.star, "*".length()))
        }
        &ast::StructType as n => {
            children = children.appending(tok(n.struct, "struct".length()))
        }
        &ast::SwitchStmt as n => {
            children = children.appending(tok(n.switch, "switch".length()))
        }
        &ast::TypeAssertExpr as n => {
            children = children.appending_all([tok(n.lparen - 1, ".".length()), tok(n.lparen, "(".length()), tok(n.rparen, ")".length())])
        }
        &ast::TypeSpec => {
        }
        &ast::TypeSwitchStmt as n => {
            children = children.appending(tok(n.switch, "switch".length()))
        }
        &ast::UnaryExpr as n => {
            children = children.appending(tok(n.op_pos, n.op.string().length()))
        }
        &ast::ValueSpec => {
        }
        &ast::BadDecl | &ast::BadExpr | &ast::BadStmt => {
        }
    }
    sort::sort(children as ByPos)
    return children
}

type ByPos = [ast::Node]

export function (sl: ByPos).len() -> integer {
    return sl.length()
}

export function (sl: ByPos).less(i: integer, j: integer) -> boolean {
    return sl[i].pos() < sl[j].pos()
}

export function (mutable sl: ByPos).swap(i: integer, j: integer) {
    (sl[i], sl[j]) = (sl[j], sl[i])
}

// node_description returns a description of the concrete type of n suitable
// for a user interface.
// TODO(adonovan): in some cases (e.g. Field, FieldList, Ident,
// StarExpr) we could be much more specific given the path to the AST
// root.  Perhaps we should do that.
export function node_description(n: ast::Node) -> string {
    when n is {
        &ast::ArrayType => {
            return "array type"
        }
        &ast::AssignStmt => {
            return "assignment"
        }
        &ast::BadDecl => {
            return "bad declaration"
        }
        &ast::BadExpr => {
            return "bad expression"
        }
        &ast::BadStmt => {
            return "bad statement"
        }
        &ast::BasicLit => {
            return "basic literal"
        }
        &ast::BinaryExpr as n => {
            return fmt::sprintf("binary %s operation", n.op)
        }
        &ast::BlockStmt => {
            return "block"
        }
        &ast::BranchStmt as n => {
            when n.tok is {
                token::BREAK => {
                    return "break statement"
                }
                token::CONTINUE => {
                    return "continue statement"
                }
                token::GOTO => {
                    return "goto statement"
                }
                token::FALLTHROUGH => {
                    return "fall-through statement"
                }
            }
        }
        &ast::CallExpr as n => {
            if n.args.length() == 1 and not n.ellipsis.is_valid() {
                return "function call (or conversion)"
            }
            return "function call"
        }
        &ast::CaseClause => {
            return "case clause"
        }
        &ast::ChanType => {
            return "channel type"
        }
        &ast::CommClause => {
            return "communication clause"
        }
        &ast::Comment => {
            return "comment"
        }
        &ast::CommentGroup => {
            return "comment group"
        }
        &ast::CompositeLit => {
            return "composite literal"
        }
        &ast::DeclStmt as n => {
            return node_description(n.decl) + " statement"
        }
        &ast::DeferStmt => {
            return "defer statement"
        }
        &ast::Ellipsis => {
            return "ellipsis"
        }
        &ast::EmptyStmt => {
            return "empty statement"
        }
        &ast::ExprStmt => {
            return "expression statement"
        }
        &ast::Field => {
            return "field/method/parameter"
        }
        &ast::FieldList => {
            return "field/method/parameter list"
        }
        &ast::File => {
            return "source file"
        }
        &ast::ForStmt => {
            return "for loop"
        }
        &ast::FuncDecl => {
            return "function declaration"
        }
        &ast::FuncLit => {
            return "function literal"
        }
        &ast::FuncType => {
            return "function type"
        }
        &ast::GenDecl as n => {
            when n.tok is {
                token::IMPORT => {
                    return "import declaration"
                }
                token::CONST => {
                    return "constant declaration"
                }
                token::TYPE => {
                    return "type declaration"
                }
                token::VAR => {
                    return "variable declaration"
                }
            }
        }
        &ast::GoStmt => {
            return "go statement"
        }
        &ast::Ident => {
            return "identifier"
        }
        &ast::IfStmt => {
            return "if statement"
        }
        &ast::ImportSpec => {
            return "import specification"
        }
        &ast::IncDecStmt as n => {
            if n.tok == token::INC {
                return "increment statement"
            }
            return "decrement statement"
        }
        &ast::IndexExpr => {
            return "index expression"
        }
        &ast::IndexListExpr => {
            return "index list expression"
        }
        &ast::InterfaceType => {
            return "interface type"
        }
        &ast::KeyValueExpr => {
            return "key/value association"
        }
        &ast::LabeledStmt => {
            return "statement label"
        }
        &ast::MapType => {
            return "map type"
        }
        &ast::Package => {
            return "package"
        }
        &ast::ParenExpr as n => {
            return "parenthesized " + node_description(n.x)
        }
        &ast::RangeStmt => {
            return "range loop"
        }
        &ast::ReturnStmt => {
            return "return statement"
        }
        &ast::SelectStmt => {
            return "select statement"
        }
        &ast::SelectorExpr => {
            return "selector"
        }
        &ast::SendStmt => {
            return "channel send"
        }
        &ast::SliceExpr => {
            return "slice expression"
        }
        &ast::StarExpr => {
            return "*-operation"
        }
        &ast::StructType => {
            return "struct type"
        }
        &ast::SwitchStmt => {
            return "switch statement"
        }
        &ast::TypeAssertExpr => {
            return "type assertion"
        }
        &ast::TypeSpec => {
            return "type specification"
        }
        &ast::TypeSwitchStmt => {
            return "type switch"
        }
        &ast::UnaryExpr as n => {
            return fmt::sprintf("unary %s operation", n.op)
        }
        &ast::ValueSpec => {
            return "value specification"
        }
    }
    panic(fmt::sprintf("unexpected node type: %T", n))
}

function is<T>(x: any) -> boolean {
    let (_, ok) = try_as<T>(x)
    return ok
}
