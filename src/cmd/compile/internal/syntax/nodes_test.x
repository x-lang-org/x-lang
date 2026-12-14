// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/nodes_test.go
module syntax

import fmt
import strings
import testing

// A test is a source code snippet of a particular node type.
// In the snippet, a '@' indicates the position recorded by
// the parser when creating the respective node.
struct Test {
    nodetyp: string,
    snippet: string,
}

let decls: [Test] = [
    Test { nodetyp: "ImportDecl", snippet: "import @\"math\"" },
    Test { nodetyp: "ImportDecl", snippet: "import @mymath \"math\"" },
    Test { nodetyp: "ImportDecl", snippet: "import @. \"math\"" },
    Test { nodetyp: "ImportDecl", snippet: "import (@\"math\")" },
    Test { nodetyp: "ImportDecl", snippet: "import (@mymath \"math\")" },
    Test { nodetyp: "ImportDecl", snippet: "import (@. \"math\")" },
    Test { nodetyp: "ConstDecl", snippet: "const @x" },
    Test { nodetyp: "ConstDecl", snippet: "const @x = 0" },
    Test { nodetyp: "ConstDecl", snippet: "const @x, y, z = 0, 1, 2" },
    Test { nodetyp: "ConstDecl", snippet: "const (@x)" },
    Test { nodetyp: "ConstDecl", snippet: "const (@x = 0)" },
    Test { nodetyp: "ConstDecl", snippet: "const (@x, y, z = 0, 1, 2)" },
    Test { nodetyp: "TypeDecl", snippet: "type @T int" },
    Test { nodetyp: "TypeDecl", snippet: "type @T = int" },
    Test { nodetyp: "TypeDecl", snippet: "type (@T int)" },
    Test { nodetyp: "TypeDecl", snippet: "type (@T = int)" },
    Test { nodetyp: "VarDecl", snippet: "var @x int" },
    Test { nodetyp: "VarDecl", snippet: "var @x, y, z int" },
    Test { nodetyp: "VarDecl", snippet: "var @x int = 0" },
    Test { nodetyp: "VarDecl", snippet: "var @x, y, z int = 1, 2, 3" },
    Test { nodetyp: "VarDecl", snippet: "var @x = 0" },
    Test { nodetyp: "VarDecl", snippet: "var @x, y, z = 1, 2, 3" },
    Test { nodetyp: "VarDecl", snippet: "var (@x int)" },
    Test { nodetyp: "VarDecl", snippet: "var (@x, y, z int)" },
    Test { nodetyp: "VarDecl", snippet: "var (@x int = 0)" },
    Test { nodetyp: "VarDecl", snippet: "var (@x, y, z int = 1, 2, 3)" },
    Test { nodetyp: "VarDecl", snippet: "var (@x = 0)" },
    Test { nodetyp: "VarDecl", snippet: "var (@x, y, z = 1, 2, 3)" },
    Test { nodetyp: "FuncDecl", snippet: "func @f() {}" },
    Test { nodetyp: "FuncDecl", snippet: "func @(T) f() {}" },
    Test { nodetyp: "FuncDecl", snippet: "func @(x T) f() {}" }
]

let exprs: [Test] = [
    Test { nodetyp: "Name", snippet: "@x" }, Test { nodetyp: "BasicLit", snippet: "@0" },
    Test { nodetyp: "BasicLit", snippet: "@0x123" },
    Test { nodetyp: "BasicLit", snippet: "@3.1415" },
    Test { nodetyp: "BasicLit", snippet: "@.2718" },
    Test { nodetyp: "BasicLit", snippet: "@1i" },
    Test { nodetyp: "BasicLit", snippet: "@'a'" },
    Test { nodetyp: "BasicLit", snippet: "@\"abc\"" },
    Test { nodetyp: "BasicLit", snippet: "@`abc`" },
    Test { nodetyp: "CompositeLit", snippet: "@{}" },
    Test { nodetyp: "CompositeLit", snippet: "T@{}" },
    Test { nodetyp: "CompositeLit", snippet: "struct{x, y int}@{}" },
    Test { nodetyp: "KeyValueExpr", snippet: "\"foo\"@: true" },
    Test { nodetyp: "KeyValueExpr", snippet: "\"a\"@: b" },
    Test { nodetyp: "FuncLit", snippet: "@func (){}" },
    Test { nodetyp: "ParenExpr", snippet: "@(x)" },
    Test { nodetyp: "SelectorExpr", snippet: "a@.b" },
    Test { nodetyp: "IndexExpr", snippet: "a@[i]" },
    Test { nodetyp: "SliceExpr", snippet: "a@[:]" },
    Test { nodetyp: "SliceExpr", snippet: "a@[i:]" },
    Test { nodetyp: "SliceExpr", snippet: "a@[:j]" },
    Test { nodetyp: "SliceExpr", snippet: "a@[i:j]" },
    Test { nodetyp: "SliceExpr", snippet: "a@[i:j:k]" },
    Test { nodetyp: "AssertExpr", snippet: "x@.(T)" },
    Test { nodetyp: "Operation", snippet: "@*b" },
    Test { nodetyp: "Operation", snippet: "@+b" },
    Test { nodetyp: "Operation", snippet: "@-b" },
    Test { nodetyp: "Operation", snippet: "@!b" },
    Test { nodetyp: "Operation", snippet: "@^b" },
    Test { nodetyp: "Operation", snippet: "@&b" },
    Test { nodetyp: "Operation", snippet: "@<-b" },
    Test { nodetyp: "Operation", snippet: "a @|| b" },
    Test { nodetyp: "Operation", snippet: "a @&& b" },
    Test { nodetyp: "Operation", snippet: "a @== b" },
    Test { nodetyp: "Operation", snippet: "a @+ b" },
    Test { nodetyp: "Operation", snippet: "a @* b" },
    Test { nodetyp: "CallExpr", snippet: "f@()" },
    Test { nodetyp: "CallExpr", snippet: "f@(x, y, z)" },
    Test { nodetyp: "CallExpr", snippet: "obj.f@(1, 2, 3)" },
    Test { nodetyp: "CallExpr", snippet: "func(x int) int { return x + 1 }@(y)" }
]

let types: [Test] = [
    Test { nodetyp: "Operation", snippet: "@*T" },
    Test { nodetyp: "Operation", snippet: "@*struct{}" },
    Test { nodetyp: "ArrayType", snippet: "@[10]T" },
    Test { nodetyp: "ArrayType", snippet: "@[...]T" },
    Test { nodetyp: "SliceType", snippet: "@[]T" },
    Test { nodetyp: "DotsType", snippet: "@...T" },
    Test { nodetyp: "StructType", snippet: "@struct{}" },
    Test { nodetyp: "InterfaceType", snippet: "@interface{}" },
    Test { nodetyp: "FuncType", snippet: "func@()" },
    Test { nodetyp: "MapType", snippet: "@map[T]T" },
    Test { nodetyp: "ChanType", snippet: "@chan T" },
    Test { nodetyp: "ChanType", snippet: "@chan<- T" },
    Test { nodetyp: "ChanType", snippet: "@<-chan T" }
]

let fields: [Test] = [
    Test { nodetyp: "Field", snippet: "@T" }, Test { nodetyp: "Field", snippet: "@(T)" },
    Test { nodetyp: "Field", snippet: "@x T" }, Test { nodetyp: "Field", snippet: "@x *(T)" },
    Test { nodetyp: "Field", snippet: "@x, y, z T" },
    Test { nodetyp: "Field", snippet: "@x, y, z (*T)" }
]

let stmts: [Test] = [
    Test { nodetyp: "EmptyStmt", snippet: "@" },
    Test { nodetyp: "LabeledStmt", snippet: "L@:" },
    Test { nodetyp: "LabeledStmt", snippet: "L@: ;" },
    Test { nodetyp: "LabeledStmt", snippet: "L@: f()" },
    Test { nodetyp: "BlockStmt", snippet: "@{}" },
    Test { nodetyp: "ExprStmt", snippet: "@<-ch" },
    Test { nodetyp: "ExprStmt", snippet: "f@()" },
    Test { nodetyp: "ExprStmt", snippet: "append@(s, 1, 2, 3)" },
    Test { nodetyp: "SendStmt", snippet: "ch @<- x" },
    Test { nodetyp: "DeclStmt", snippet: "@const x = 0" },
    Test { nodetyp: "DeclStmt", snippet: "@const (x = 0)" },
    Test { nodetyp: "DeclStmt", snippet: "@type T int" },
    Test { nodetyp: "DeclStmt", snippet: "@type T = int" },
    Test { nodetyp: "DeclStmt", snippet: "@type (T1 = int; T2 = float32)" },
    Test { nodetyp: "DeclStmt", snippet: "@var x = 0" },
    Test { nodetyp: "DeclStmt", snippet: "@var x, y, z int" },
    Test { nodetyp: "DeclStmt", snippet: "@var (a, b = 1, 2)" },
    Test { nodetyp: "AssignStmt", snippet: "x @= y" },
    Test { nodetyp: "AssignStmt", snippet: "a, b, x @= 1, 2, 3" },
    Test { nodetyp: "AssignStmt", snippet: "x @+= y" },
    Test { nodetyp: "AssignStmt", snippet: "x @:= y" },
    Test { nodetyp: "AssignStmt", snippet: "x, ok @:= f()" },
    Test { nodetyp: "AssignStmt", snippet: "x@++" },
    Test { nodetyp: "AssignStmt", snippet: "a[i]@--" },
    Test { nodetyp: "BranchStmt", snippet: "@break" },
    Test { nodetyp: "BranchStmt", snippet: "@break L" },
    Test { nodetyp: "BranchStmt", snippet: "@continue" },
    Test { nodetyp: "BranchStmt", snippet: "@continue L" },
    Test { nodetyp: "BranchStmt", snippet: "@fallthrough" },
    Test { nodetyp: "BranchStmt", snippet: "@goto L" },
    Test { nodetyp: "CallStmt", snippet: "@defer f()" },
    Test { nodetyp: "CallStmt", snippet: "@go f()" },
    Test { nodetyp: "ReturnStmt", snippet: "@return" },
    Test { nodetyp: "ReturnStmt", snippet: "@return x" },
    Test { nodetyp: "ReturnStmt", snippet: "@return a, b, a + b*f(1, 2, 3)" },
    Test { nodetyp: "IfStmt", snippet: "@if cond {}" },
    Test { nodetyp: "IfStmt", snippet: "@if cond { f() } else {}" },
    Test { nodetyp: "IfStmt", snippet: "@if cond { f() } else { g(); h() }" },
    Test { nodetyp: "ForStmt", snippet: "@for {}" },
    Test { nodetyp: "ForStmt", snippet: "@for { f() }" },
    Test { nodetyp: "SwitchStmt", snippet: "@switch {}" },
    Test { nodetyp: "SwitchStmt", snippet: "@switch { default: }" },
    Test { nodetyp: "SwitchStmt", snippet: "@switch { default: x++ }" },
    Test { nodetyp: "SelectStmt", snippet: "@select {}" },
    Test { nodetyp: "SelectStmt", snippet: "@select { default: }" },
    Test { nodetyp: "SelectStmt", snippet: "@select { default: ch <- false }" }
]

let ranges: [Test] = [
    Test { nodetyp: "RangeClause", snippet: "@range s" },
    Test { nodetyp: "RangeClause", snippet: "i = @range s" },
    Test { nodetyp: "RangeClause", snippet: "i := @range s" },
    Test { nodetyp: "RangeClause", snippet: "_, x = @range s" },
    Test { nodetyp: "RangeClause", snippet: "i, x = @range s" },
    Test { nodetyp: "RangeClause", snippet: "_, x := @range s.f" },
    Test { nodetyp: "RangeClause", snippet: "i, x := @range f(i)" }
]

let guards: [Test] = [Test { nodetyp: "TypeSwitchGuard", snippet: "x@.(type)" }, Test { nodetyp: "TypeSwitchGuard", snippet: "x := x@.(type)" }]

let cases: [Test] = [Test { nodetyp: "CaseClause", snippet: "@case x:" }, Test { nodetyp: "CaseClause", snippet: "@case x, y, z:" }, Test { nodetyp: "CaseClause", snippet: "@case x == 1, y == 2:" }, Test { nodetyp: "CaseClause", snippet: "@default:" }]

let comms: [Test] = [
    Test { nodetyp: "CommClause", snippet: "@case <-ch:" },
    Test { nodetyp: "CommClause", snippet: "@case x <- ch:" },
    Test { nodetyp: "CommClause", snippet: "@case x = <-ch:" },
    Test { nodetyp: "CommClause", snippet: "@case x := <-ch:" },
    Test { nodetyp: "CommClause", snippet: "@case x, ok = <-ch: f(1, 2, 3)" },
    Test { nodetyp: "CommClause", snippet: "@case x, ok := <-ch: x++" },
    Test { nodetyp: "CommClause", snippet: "@default:" },
    Test { nodetyp: "CommClause", snippet: "@default: ch <- true" }
]

export function test_pos(t: &testing::T) {
    test_pos_inner(t, decls, "package p; ", "", function(f: &File) -> Node {
        return f.decl_list[0]
    })
    test_pos_inner(t, exprs, "package p; var _ = T{ ", " }", function(f: &File) -> Node {
        return (assert_as<&CompositeLit>((assert_as<&VarDecl>(f.decl_list[0])).values)).elem_list[0]
    })
    test_pos_inner(t, types, "package p; func f(", ")", function(f: &File) -> Node {
        return (assert_as<&FuncDecl>(f.decl_list[0])).type.param_list[0].type
    })
    test_pos_inner(t, fields, "package p; func f(", ")", function(f: &File) -> Node {
        return (assert_as<&FuncDecl>(f.decl_list[0])).type.param_list[0]
    })
    test_pos_inner(t, stmts, "package p; func _() { ", "; }", function(f: &File) -> Node {
        return (assert_as<&FuncDecl>(f.decl_list[0])).body.list[0]
    })
    test_pos_inner(t, ranges, "package p; func _() { for ", " {} }", function(f: &File) -> Node {
        return assert_as<&RangeClause>((assert_as<&ForStmt>((assert_as<&FuncDecl>(f.decl_list[0])).body.list[0])).init)
    })
    test_pos_inner(t, guards, "package p; func _() { switch ", " {} }", function(f: &File) -> Node {
        return assert_as<&TypeSwitchGuard>((assert_as<&SwitchStmt>((assert_as<&FuncDecl>(f.decl_list[0])).body.list[0])).tag)
    })
    test_pos_inner(t, cases, "package p; func _() { switch { ", " } }", function(f: &File) -> Node {
        return (assert_as<&SwitchStmt>((assert_as<&FuncDecl>(f.decl_list[0])).body.list[0])).body[0]
    })
    test_pos_inner(t, comms, "package p; func _() { select { ", " } }", function(f: &File) -> Node {
        return (assert_as<&SelectStmt>((assert_as<&FuncDecl>(f.decl_list[0])).body.list[0])).body[0]
    })
}

function test_pos_inner(mutable t: &testing::T, list: [Test], prefix: string, suffix: string, extract: (&File) -> Node) {
    for test in list {
        let (src, index) = strip_at(prefix + test.snippet + suffix)
        if index < 0 {
            t.common.errorf("missing @: %s (%s)", src, test.nodetyp)
            continue
        }
        let (file, err) = parse(nil, strings::new_reader(src), nil, nil, 0)
        if err != nil {
            t.common.errorf("parse error: %s: %v (%s)", src, err, test.nodetyp)
            continue
        }
        let node = extract(file)
        {
            let typ = type_of(node)
            if typ != test.nodetyp {
                t.common.errorf("type error: %s: type = %s, want %s", src, typ, test.nodetyp)
                continue
            }
        }
        {
            let pos = node.pos().col() as integer
            if pos != index + COLBASE {
                t.common.errorf("pos error: %s: pos = %d, want %d (%s)", src, pos, index + COLBASE, test.nodetyp)
                continue
            }
        }
    }
}

function strip_at(s: string) -> (string, integer) {
    {
        let i = strings::index(s, "@")
        if i >= 0 {
            return (s[..<i] + s[i + 1..], i)
        }
    }
    return (s, -1)
}

function type_of(n: Node) -> string {
    const PREFIX = "*syntax."
    let k = fmt::sprintf("%T", n)
    return strings::trim_prefix(k, PREFIX)
}
