// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/ast/astutil/rewrite.go
module astutil

import fmt
import go.ast
import reflect
import sort
import go.token

// An ApplyFunc is invoked by Apply for each node n, even if n is nil,
// before and/or after the node's children, using a Cursor describing
// the current node and providing operations on it.
// The return value of ApplyFunc controls the syntax tree traversal.
// See Apply for details.
export type ApplyFunc = (&Cursor) -> boolean

// apply traverses a syntax tree recursively, starting with root,
// and calling pre and post for each node as described below.
// Apply returns the syntax tree, possibly modified.
// If pre is not nil, it is called for each node before the node's
// children are traversed (pre-order). If pre returns false, no
// children are traversed, and post is not called for that node.
// If post is not nil, and a prior call of pre didn't return false,
// post is called for each node after its children are traversed
// (post-order). If post returns false, traversal is terminated and
// Apply returns immediately.
// Only fields that refer to AST nodes are considered children;
// i.e., token.Pos, Scopes, Objects, and fields of basic types
// (strings, etc.) are ignored.
// Children are traversed in the order in which they appear in the
// respective node's struct definition. A package's files are
// traversed in the filenames' alphabetical order.
export function apply(root: ast::Node, pre: ApplyFunc, post: ApplyFunc) -> ast::Node {
    let mutable result: ast::Node = nil
    let parent = &Anon_rewrite_0 { node: root }
    defer function() {
        {
            let r = recover()
            if r != nil and r != abort {
                panic(r)
            }
        }
        result = parent.node
    }()
    let mutable a = &Application { pre: pre, post: post }
    a.apply(parent, "Node", nil, root)
    return result
}

let abort = &integer::zero()

// A Cursor describes a node encountered during Apply.
// Information about the node and its parent is available
// from the Node, Parent, Name, and Index methods.
// If p is a variable of type and value of the current parent node
// c.Parent(), and f is the field identifier with name c.Name(),
// the following invariants hold:
// p.f            == c.Node()  if c.Index() <  0
// p.f[c.Index()] == c.Node()  if c.Index() >= 0
// The methods Replace, Delete, InsertBefore, and InsertAfter
// can be used to change the AST without disrupting Apply.
// This type is not to be confused with [inspector.Cursor] from
// package [golang.org/x/tools/go/ast/inspector], which provides
// stateless navigation of immutable syntax trees.
export struct Cursor {
    parent_field: ast::Node,
    name_field: string,
    iter: &Iterator,
    node_field: ast::Node,
}

// Cursor.node returns the current Node.
export function (c: &Cursor).node() -> ast::Node {
    return c.node_field
}

// Cursor.parent returns the parent of the current Node.
export function (c: &Cursor).parent() -> ast::Node {
    return c.parent_field
}

// Cursor.name returns the name of the parent Node field that contains the current Node.
// If the parent is a *ast.Package and the current Node is a *ast.File, Name returns
// the filename for the current Node.
export function (c: &Cursor).name() -> string {
    return c.name_field
}

// Cursor.index reports the index >= 0 of the current Node in the slice of Nodes that
// contains it, or a value < 0 if the current Node is not part of a slice.
// The index of the current node changes if InsertBefore is called while
// processing the current node.
export function (c: &Cursor).index() -> integer {
    if c.iter != nil {
        return c.iter.index
    }
    return -1
}

// Cursor.field returns the current node's parent field value.
function (c: &Cursor).field() -> reflect::Value {
    return reflect::indirect(reflect::value_of(c.parent_field)).field_by_name(c.name_field)
}

// Cursor.replace replaces the current Node with n.
// The replacement node is not walked by Apply.
export function (mutable c: &Cursor).replace(n: ast::Node) {
    {
        let (_, ok) = try_as<&ast::File>(c.node_field)
        if ok {
            let (file, ok) = try_as<&ast::File>(n)
            if not ok {
                panic("attempt to replace *ast.File with non-*ast.File")
            }
            (assert_as<&ast::Package>(c.parent_field)).files[c.name_field] = file
            return
        }
    }
    let mutable v = c.field()
    {
        let i = c.index()
        if i >= 0 {
            v = v.index(i)
        }
    }
    v.set(reflect::value_of(n))
}

// Cursor.delete deletes the current Node from its containing slice.
// If the current Node is not part of a slice, Delete panics.
// As a special case, if the current node is a package file,
// Delete removes it from the package's Files map.
export function (mutable c: &Cursor).delete() {
    {
        let (_, ok) = try_as<&ast::File>(c.node_field)
        if ok {
            (assert_as<&ast::Package>(c.parent_field)).files.remove(c.name_field)
            return
        }
    }
    let i = c.index()
    if i < 0 {
        panic("Delete node not contained in slice")
    }
    let v = c.field()
    let l = v.len()
    reflect::copy(v.slice(i, l), v.slice(i + 1, l))
    v.index(l - 1).set(reflect::zero(v.type().elem()))
    v.set_len(l - 1)
    c.iter.step -= 1
}

// Cursor.insert_after inserts n after the current Node in its containing slice.
// If the current Node is not part of a slice, InsertAfter panics.
// Apply does not walk n.
export function (mutable c: &Cursor).insert_after(n: ast::Node) {
    let i = c.index()
    if i < 0 {
        panic("InsertAfter node not contained in slice")
    }
    let v = c.field()
    v.set(reflect::append(v, reflect::zero(v.type().elem())))
    let l = v.len()
    reflect::copy(v.slice(i + 2, l), v.slice(i + 1, l))
    v.index(i + 1).set(reflect::value_of(n))
    c.iter.step += 1
}

// Cursor.insert_before inserts n before the current Node in its containing slice.
// If the current Node is not part of a slice, InsertBefore panics.
// Apply will not walk n.
export function (mutable c: &Cursor).insert_before(n: ast::Node) {
    let i = c.index()
    if i < 0 {
        panic("InsertBefore node not contained in slice")
    }
    let v = c.field()
    v.set(reflect::append(v, reflect::zero(v.type().elem())))
    let l = v.len()
    reflect::copy(v.slice(i + 1, l), v.slice(i, l))
    v.index(i).set(reflect::value_of(n))
    c.iter.index += 1
}

// Application carries all the shared data so we can pass it around cheaply.
struct Application {
    pre: ApplyFunc,
    post: ApplyFunc,
    cursor: Cursor,
    iter: Iterator,
}

function (mutable a: &Application).apply(parent: ast::Node, name: string, iter: &Iterator, mutable n: ast::Node) {
    {
        let v = reflect::value_of(n)
        if v.kind() == reflect::POINTER and v.is_nil() {
            n = nil
        }
    }
    let saved = a.cursor
    a.cursor.parent_field = parent
    a.cursor.name_field = name
    a.cursor.iter = iter
    a.cursor.node_field = n
    if a.pre != nil and not a.pre(&a.cursor) {
        a.cursor = saved
        return
    }
    {
        let n = n
        when n is {
            nil => {
            }
            &ast::Comment => {
            }
            &ast::CommentGroup as n => {
                if n != nil {
                    a.apply_list(n, "List")
                }
            }
            &ast::Field as n => {
                a.apply(n, "Doc", nil, n.doc)
                a.apply_list(n, "Names")
                a.apply(n, "Type", nil, n.type)
                a.apply(n, "Tag", nil, n.tag)
                a.apply(n, "Comment", nil, n.comment)
            }
            &ast::FieldList as n => {
                a.apply_list(n, "List")
            }
            &ast::BadExpr | &ast::Ident | &ast::BasicLit => {
            }
            &ast::Ellipsis as n => {
                a.apply(n, "Elt", nil, n.elt)
            }
            &ast::FuncLit as n => {
                a.apply(n, "Type", nil, n.type)
                a.apply(n, "Body", nil, n.body)
            }
            &ast::CompositeLit as n => {
                a.apply(n, "Type", nil, n.type)
                a.apply_list(n, "Elts")
            }
            &ast::ParenExpr as n => {
                a.apply(n, "X", nil, n.x)
            }
            &ast::SelectorExpr as n => {
                a.apply(n, "X", nil, n.x)
                a.apply(n, "Sel", nil, n.sel)
            }
            &ast::IndexExpr as n => {
                a.apply(n, "X", nil, n.x)
                a.apply(n, "Index", nil, n.index)
            }
            &ast::IndexListExpr as n => {
                a.apply(n, "X", nil, n.x)
                a.apply_list(n, "Indices")
            }
            &ast::SliceExpr as n => {
                a.apply(n, "X", nil, n.x)
                a.apply(n, "Low", nil, n.low)
                a.apply(n, "High", nil, n.high)
                a.apply(n, "Max", nil, n.max)
            }
            &ast::TypeAssertExpr as n => {
                a.apply(n, "X", nil, n.x)
                a.apply(n, "Type", nil, n.type)
            }
            &ast::CallExpr as n => {
                a.apply(n, "Fun", nil, n.fun)
                a.apply_list(n, "Args")
            }
            &ast::StarExpr as n => {
                a.apply(n, "X", nil, n.x)
            }
            &ast::UnaryExpr as n => {
                a.apply(n, "X", nil, n.x)
            }
            &ast::BinaryExpr as n => {
                a.apply(n, "X", nil, n.x)
                a.apply(n, "Y", nil, n.y)
            }
            &ast::KeyValueExpr as n => {
                a.apply(n, "Key", nil, n.key)
                a.apply(n, "Value", nil, n.value)
            }
            &ast::ArrayType as n => {
                a.apply(n, "Len", nil, n.len)
                a.apply(n, "Elt", nil, n.elt)
            }
            &ast::StructType as n => {
                a.apply(n, "Fields", nil, n.fields)
            }
            &ast::FuncType as n => {
                {
                    let tparams = n.type_params
                    if tparams != nil {
                        a.apply(n, "TypeParams", nil, tparams)
                    }
                }
                a.apply(n, "Params", nil, n.params)
                a.apply(n, "Results", nil, n.results)
            }
            &ast::InterfaceType as n => {
                a.apply(n, "Methods", nil, n.methods)
            }
            &ast::MapType as n => {
                a.apply(n, "Key", nil, n.key)
                a.apply(n, "Value", nil, n.value)
            }
            &ast::ChanType as n => {
                a.apply(n, "Value", nil, n.value)
            }
            &ast::BadStmt => {
            }
            &ast::DeclStmt as n => {
                a.apply(n, "Decl", nil, n.decl)
            }
            &ast::EmptyStmt => {
            }
            &ast::LabeledStmt as n => {
                a.apply(n, "Label", nil, n.label)
                a.apply(n, "Stmt", nil, n.stmt)
            }
            &ast::ExprStmt as n => {
                a.apply(n, "X", nil, n.x)
            }
            &ast::SendStmt as n => {
                a.apply(n, "Chan", nil, n.chan)
                a.apply(n, "Value", nil, n.value)
            }
            &ast::IncDecStmt as n => {
                a.apply(n, "X", nil, n.x)
            }
            &ast::AssignStmt as n => {
                a.apply_list(n, "Lhs")
                a.apply_list(n, "Rhs")
            }
            &ast::GoStmt as n => {
                a.apply(n, "Call", nil, n.call)
            }
            &ast::DeferStmt as n => {
                a.apply(n, "Call", nil, n.call)
            }
            &ast::ReturnStmt as n => {
                a.apply_list(n, "Results")
            }
            &ast::BranchStmt as n => {
                a.apply(n, "Label", nil, n.label)
            }
            &ast::BlockStmt as n => {
                a.apply_list(n, "List")
            }
            &ast::IfStmt as n => {
                a.apply(n, "Init", nil, n.init)
                a.apply(n, "Cond", nil, n.cond)
                a.apply(n, "Body", nil, n.body)
                a.apply(n, "Else", nil, n.else)
            }
            &ast::CaseClause as n => {
                a.apply_list(n, "List")
                a.apply_list(n, "Body")
            }
            &ast::SwitchStmt as n => {
                a.apply(n, "Init", nil, n.init)
                a.apply(n, "Tag", nil, n.tag)
                a.apply(n, "Body", nil, n.body)
            }
            &ast::TypeSwitchStmt as n => {
                a.apply(n, "Init", nil, n.init)
                a.apply(n, "Assign", nil, n.assign)
                a.apply(n, "Body", nil, n.body)
            }
            &ast::CommClause as n => {
                a.apply(n, "Comm", nil, n.comm)
                a.apply_list(n, "Body")
            }
            &ast::SelectStmt as n => {
                a.apply(n, "Body", nil, n.body)
            }
            &ast::ForStmt as n => {
                a.apply(n, "Init", nil, n.init)
                a.apply(n, "Cond", nil, n.cond)
                a.apply(n, "Post", nil, n.post)
                a.apply(n, "Body", nil, n.body)
            }
            &ast::RangeStmt as n => {
                a.apply(n, "Key", nil, n.key)
                a.apply(n, "Value", nil, n.value)
                a.apply(n, "X", nil, n.x)
                a.apply(n, "Body", nil, n.body)
            }
            &ast::ImportSpec as n => {
                a.apply(n, "Doc", nil, n.doc)
                a.apply(n, "Name", nil, n.name)
                a.apply(n, "Path", nil, n.path)
                a.apply(n, "Comment", nil, n.comment)
            }
            &ast::ValueSpec as n => {
                a.apply(n, "Doc", nil, n.doc)
                a.apply_list(n, "Names")
                a.apply(n, "Type", nil, n.type)
                a.apply_list(n, "Values")
                a.apply(n, "Comment", nil, n.comment)
            }
            &ast::TypeSpec as n => {
                a.apply(n, "Doc", nil, n.doc)
                a.apply(n, "Name", nil, n.name)
                {
                    let tparams = n.type_params
                    if tparams != nil {
                        a.apply(n, "TypeParams", nil, tparams)
                    }
                }
                a.apply(n, "Type", nil, n.type)
                a.apply(n, "Comment", nil, n.comment)
            }
            &ast::BadDecl => {
            }
            &ast::GenDecl as n => {
                a.apply(n, "Doc", nil, n.doc)
                a.apply_list(n, "Specs")
            }
            &ast::FuncDecl as n => {
                a.apply(n, "Doc", nil, n.doc)
                a.apply(n, "Recv", nil, n.recv)
                a.apply(n, "Name", nil, n.name)
                a.apply(n, "Type", nil, n.type)
                a.apply(n, "Body", nil, n.body)
            }
            &ast::File as n => {
                a.apply(n, "Doc", nil, n.doc)
                a.apply(n, "Name", nil, n.name)
                a.apply_list(n, "Decls")
            }
            &ast::Package as n => {
                let mutable names: [string] = nil
                for name in n.files.keys() {
                    names = names.appending(name)
                }
                sort::strings(names)
                for name in names {
                    a.apply(n, name, nil, n.files[name])
                }
            }
            _ => {
                panic(fmt::sprintf("Apply: unexpected node type %T", n))
            }
        }
    }
    if a.post != nil and not a.post(&a.cursor) {
        panic(abort)
    }
    a.cursor = saved
}

// An iterator controls iteration over a slice of nodes.
struct Iterator {
    index: integer,
    step: integer,
}

function (mutable a: &Application).apply_list(parent: ast::Node, name: string) {
    let saved = a.iter
    a.iter.index = 0
    loop {
        let v = reflect::indirect(reflect::value_of(parent)).field_by_name(name)
        if a.iter.index >= v.len() {
            break
        }
        let mutable x: ast::Node = nil
        {
            let e = v.index(a.iter.index)
            if e.is_valid() {
                x = assert_as<ast::Node>(e.interface())
            }
        }
        a.iter.step = 1
        a.apply(parent, name, &a.iter, x)
        a.iter.index += a.iter.step
    }
    a.iter = saved
}

struct Anon_rewrite_0 {
    export node: ast::Node,
}

export function (self_recv: Anon_rewrite_0).end() -> token::Pos {
    return self_recv.node.end()
}

export function (self_recv: Anon_rewrite_0).pos() -> token::Pos {
    return self_recv.node.pos()
}
