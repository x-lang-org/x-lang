// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/ast/walk.go
module ast

import fmt
import iter

// A Visitor's Visit method is invoked for each node encountered by `walk`.
// If the result visitor w is not nil, `walk` visits each of the children
// of node with the visitor w, followed by a call of w.Visit(nil).
export interface Visitor {
    function visit(node: Node) -> Visitor
}

function walk_list<N: Node>(v: Visitor, list: [N]) {
    for node in list {
        walk(v, node)
    }
}

// walk traverses an AST in depth-first order: It starts by calling
// v.Visit(node); node must not be nil. If the visitor w returned by
// v.Visit(node) is not nil, Walk is invoked recursively with visitor
// w for each of the non-nil children of node, followed by a call of
// w.Visit(nil).
export function walk(mutable v: Visitor, node: Node) {
    {
        v = v.visit(node)
        if v == nil {
            return
        }
    }
    {
        let n = node
        when n is {
            &Comment => {
            }
            &CommentGroup as n => {
                walk_list(v, n.list)
            }
            &Field as n => {
                if n.doc != nil {
                    walk(v, n.doc)
                }
                walk_list(v, n.names)
                if n.type != nil {
                    walk(v, n.type)
                }
                if n.tag != nil {
                    walk(v, n.tag)
                }
                if n.comment != nil {
                    walk(v, n.comment)
                }
            }
            &FieldList as n => {
                walk_list(v, n.list)
            }
            &BadExpr | &Ident | &BasicLit => {
            }
            &Ellipsis as n => {
                if n.elt != nil {
                    walk(v, n.elt)
                }
            }
            &FuncLit as n => {
                walk(v, n.type)
                walk(v, n.body)
            }
            &CompositeLit as n => {
                if n.type != nil {
                    walk(v, n.type)
                }
                walk_list(v, n.elts)
            }
            &ParenExpr as n => {
                walk(v, n.x)
            }
            &SelectorExpr as n => {
                walk(v, n.x)
                walk(v, n.sel)
            }
            &IndexExpr as n => {
                walk(v, n.x)
                walk(v, n.index)
            }
            &IndexListExpr as n => {
                walk(v, n.x)
                walk_list(v, n.indices)
            }
            &SliceExpr as n => {
                walk(v, n.x)
                if n.low != nil {
                    walk(v, n.low)
                }
                if n.high != nil {
                    walk(v, n.high)
                }
                if n.max != nil {
                    walk(v, n.max)
                }
            }
            &TypeAssertExpr as n => {
                walk(v, n.x)
                if n.type != nil {
                    walk(v, n.type)
                }
            }
            &CallExpr as n => {
                walk(v, n.fun)
                walk_list(v, n.args)
            }
            &StarExpr as n => {
                walk(v, n.x)
            }
            &UnaryExpr as n => {
                walk(v, n.x)
            }
            &BinaryExpr as n => {
                walk(v, n.x)
                walk(v, n.y)
            }
            &KeyValueExpr as n => {
                walk(v, n.key)
                walk(v, n.value)
            }
            &ArrayType as n => {
                if n.len != nil {
                    walk(v, n.len)
                }
                walk(v, n.elt)
            }
            &StructType as n => {
                walk(v, n.fields)
            }
            &FuncType as n => {
                if n.type_params != nil {
                    walk(v, n.type_params)
                }
                if n.params != nil {
                    walk(v, n.params)
                }
                if n.results != nil {
                    walk(v, n.results)
                }
            }
            &InterfaceType as n => {
                walk(v, n.methods)
            }
            &MapType as n => {
                walk(v, n.key)
                walk(v, n.value)
            }
            &ChanType as n => {
                walk(v, n.value)
            }
            &BadStmt => {
            }
            &DeclStmt as n => {
                walk(v, n.decl)
            }
            &EmptyStmt => {
            }
            &LabeledStmt as n => {
                walk(v, n.label)
                walk(v, n.stmt)
            }
            &ExprStmt as n => {
                walk(v, n.x)
            }
            &SendStmt as n => {
                walk(v, n.chan)
                walk(v, n.value)
            }
            &IncDecStmt as n => {
                walk(v, n.x)
            }
            &AssignStmt as n => {
                walk_list(v, n.lhs)
                walk_list(v, n.rhs)
            }
            &GoStmt as n => {
                walk(v, n.call)
            }
            &DeferStmt as n => {
                walk(v, n.call)
            }
            &ReturnStmt as n => {
                walk_list(v, n.results)
            }
            &BranchStmt as n => {
                if n.label != nil {
                    walk(v, n.label)
                }
            }
            &BlockStmt as n => {
                walk_list(v, n.list)
            }
            &IfStmt as n => {
                if n.init != nil {
                    walk(v, n.init)
                }
                walk(v, n.cond)
                walk(v, n.body)
                if n.else != nil {
                    walk(v, n.else)
                }
            }
            &CaseClause as n => {
                walk_list(v, n.list)
                walk_list(v, n.body)
            }
            &SwitchStmt as n => {
                if n.init != nil {
                    walk(v, n.init)
                }
                if n.tag != nil {
                    walk(v, n.tag)
                }
                walk(v, n.body)
            }
            &TypeSwitchStmt as n => {
                if n.init != nil {
                    walk(v, n.init)
                }
                walk(v, n.assign)
                walk(v, n.body)
            }
            &CommClause as n => {
                if n.comm != nil {
                    walk(v, n.comm)
                }
                walk_list(v, n.body)
            }
            &SelectStmt as n => {
                walk(v, n.body)
            }
            &ForStmt as n => {
                if n.init != nil {
                    walk(v, n.init)
                }
                if n.cond != nil {
                    walk(v, n.cond)
                }
                if n.post != nil {
                    walk(v, n.post)
                }
                walk(v, n.body)
            }
            &RangeStmt as n => {
                if n.key != nil {
                    walk(v, n.key)
                }
                if n.value != nil {
                    walk(v, n.value)
                }
                walk(v, n.x)
                walk(v, n.body)
            }
            &ImportSpec as n => {
                if n.doc != nil {
                    walk(v, n.doc)
                }
                if n.name != nil {
                    walk(v, n.name)
                }
                walk(v, n.path)
                if n.comment != nil {
                    walk(v, n.comment)
                }
            }
            &ValueSpec as n => {
                if n.doc != nil {
                    walk(v, n.doc)
                }
                walk_list(v, n.names)
                if n.type != nil {
                    walk(v, n.type)
                }
                walk_list(v, n.values)
                if n.comment != nil {
                    walk(v, n.comment)
                }
            }
            &TypeSpec as n => {
                if n.doc != nil {
                    walk(v, n.doc)
                }
                walk(v, n.name)
                if n.type_params != nil {
                    walk(v, n.type_params)
                }
                walk(v, n.type)
                if n.comment != nil {
                    walk(v, n.comment)
                }
            }
            &BadDecl => {
            }
            &GenDecl as n => {
                if n.doc != nil {
                    walk(v, n.doc)
                }
                walk_list(v, n.specs)
            }
            &FuncDecl as n => {
                if n.doc != nil {
                    walk(v, n.doc)
                }
                if n.recv != nil {
                    walk(v, n.recv)
                }
                walk(v, n.name)
                walk(v, n.type)
                if n.body != nil {
                    walk(v, n.body)
                }
            }
            &File as n => {
                if n.doc != nil {
                    walk(v, n.doc)
                }
                walk(v, n.name)
                walk_list(v, n.decls)
            }
            &Package as n => {
                for f in n.files.values() {
                    walk(v, f)
                }
            }
            _ => {
                panic(fmt::sprintf("ast.Walk: unexpected node type %T", n))
            }
        }
    }
    v.visit(nil)
}

type Inspector = (Node) -> boolean

export function (f: Inspector).visit(node: Node) -> Visitor {
    if f(node) {
        return f
    }
    return nil
}

// inspect traverses an AST in depth-first order: It starts by calling
// f(node); node must not be nil. If f returns true, Inspect invokes f
// recursively for each of the non-nil children of node, followed by a
// call of f(nil).
// In many cases it may be more convenient to use `preorder`, which
// returns an iterator over the sequence of nodes, or `preorder_stack`,
// which (like `inspect`) provides control over descent into subtrees,
// but additionally reports the stack of enclosing nodes.
export function inspect(node: Node, f: (Node) -> boolean) {
    walk(f as Inspector, node)
}

// preorder returns an iterator over all the nodes of the syntax tree
// beneath (and including) the specified root, in depth-first
// preorder.
// For greater control over the traversal of each subtree, use
// `inspect` or `preorder_stack`.
export function preorder(root: Node) -> iter::Seq<Node> {
    return function(yield: (Node) -> boolean) {
        let mutable ok = true
        inspect(root, function(n: Node) -> boolean {
            if n != nil {
                ok = ok and yield(n)
            }
            return ok
        })
    }
}

// preorder_stack traverses the tree rooted at root,
// calling f before visiting each node.
// Each call to f provides the current node and traversal stack,
// consisting of the original value of stack appended with all nodes
// from root to n, excluding n itself. (This design allows calls
// to PreorderStack to be nested without double counting.)
// If f returns false, the traversal skips over that subtree. Unlike
// `inspect`, no second call to f is made after visiting node n.
// (In practice, the second call is nearly always used only to pop the
// stack, and it is surprisingly tricky to do this correctly.)
export function preorder_stack(root: Node, mutable stack: [Node], f: (Node, [Node]) -> boolean) {
    let before = stack.length()
    inspect(root, function(n: Node) -> boolean {
        if n != nil {
            if not f(n, stack) {
                return false
            }
            stack = stack.appending(n)
        } else {
            stack = stack[..<stack.length() - 1]
        }
        return true
    })
    if stack.length() != before {
        panic("push/pop mismatch")
    }
}
