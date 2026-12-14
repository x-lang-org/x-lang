// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cfg constructs a simple control-flow graph (CFG) of the
// statements and expressions within a single function.
//
// Use cfg.New to construct the CFG for a function body.
//
// The blocks of the CFG contain all the function's non-control
// statements.  The CFG does not contain control statements such as If,
// Switch, Select, and Branch, but does contain their subexpressions;
// also, each block records the control statement (Block.Stmt) that
// gave rise to it and its relationship (Block.Kind) to that statement.
//
// For example, this source code:
//
//	if x := f(); x != nil {
//		T()
//	} else {
//		F()
//	}
//
// produces this CFG:
//
//	1:  x := f()		Body
//	    x != nil
//	    succs: 2, 3
//	2:  T()			IfThen
//	    succs: 4
//	3:  F()			IfElse
//	    succs: 4
//	4:			IfDone
//
// The CFG does contain Return statements; even implicit returns are
// materialized (at the position of the function's closing brace).
//
// The CFG does not record conditions associated with conditional branch
// edges, nor the short-circuit semantics of the && and || operators,
// nor abnormal control flow caused by panic.  If you need this
// information, use golang.org/x/tools/go/ssa instead.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/cfg/cfg.go
module cfg

import bytes
import fmt
import go.ast
import go.format
import go.token

// A CFG represents the control-flow graph of a single function.
// The entry point is Blocks[0]; there may be multiple return blocks.
export struct CFG {
    export blocks: [&Block],
    noreturn: boolean,
}

// CFG.no_return reports whether the function has no reachable return.
export function (cfg: &CFG).no_return() -> boolean {
    return cfg.noreturn
}

// A Block represents a basic block: a list of statements and
// expressions that are always evaluated sequentially.
// A block may have 0-2 successors: zero for a return block or a block
// that calls a function such as panic that never returns; one for a
// normal (jump) block; and two for a conditional (if) block.
// In a conditional block, the last entry in Nodes is the condition and always
// an `ast::Expr`, Succs[0] is the successor if the condition is true, and
// Succs[1] is the successor if the condition is false.
export struct Block {
    export nodes: [ast::Node],
    export succs: [&Block],
    export index: int32,
    export live: boolean,
    returns: boolean,
    export kind: BlockKind,
    export stmt: ast::Stmt,
    succs2: [&Block; 2],
}

// A BlockKind identifies the purpose of a block.
// It also determines the possible types of its Stmt field.
export type BlockKind = uint8

export const KIND_INVALID: BlockKind = 0

export const KIND_UNREACHABLE: BlockKind = 1

export const KIND_BODY: BlockKind = 2

export const KIND_FOR_BODY: BlockKind = 3

export const KIND_FOR_DONE: BlockKind = 4

export const KIND_FOR_LOOP: BlockKind = 5

export const KIND_FOR_POST: BlockKind = 6

export const KIND_IF_DONE: BlockKind = 7

export const KIND_IF_ELSE: BlockKind = 8

export const KIND_IF_THEN: BlockKind = 9

export const KIND_LABEL: BlockKind = 10

export const KIND_RANGE_BODY: BlockKind = 11

export const KIND_RANGE_DONE: BlockKind = 12

export const KIND_RANGE_LOOP: BlockKind = 13

export const KIND_SELECT_CASE_BODY: BlockKind = 14

export const KIND_SELECT_DONE: BlockKind = 15

export const KIND_SELECT_AFTER_CASE: BlockKind = 16

export const KIND_SWITCH_CASE_BODY: BlockKind = 17

export const KIND_SWITCH_DONE: BlockKind = 18

export const KIND_SWITCH_NEXT_CASE: BlockKind = 19

export function (kind: BlockKind).string() -> string {
    return [
        "Invalid", "Unreachable", "Body", "ForBody", "ForDone", "ForLoop", "ForPost", "IfDone",
        "IfElse", "IfThen", "Label", "RangeBody", "RangeDone", "RangeLoop", "SelectCaseBody",
        "SelectDone", "SelectAfterCase", "SwitchCaseBody", "SwitchDone", "SwitchNextCase"
    ][kind]
}

// new returns a new control-flow graph for the specified function body,
// which must be non-nil.
// The CFG builder calls mayReturn to determine whether a given function
// call may return.  For example, calls to panic, os.Exit, and log.Fatal
// do not return, so the builder can remove infeasible graph edges
// following such calls.  The builder calls mayReturn only for a
// CallExpr beneath an ExprStmt.
export function new(mutable body: &ast::BlockStmt, may_return: (&ast::CallExpr) -> boolean) -> &CFG {
    let mutable b = Builder { may_return: may_return }
    b.current = b.new_block(KIND_BODY, body)
    b.stmt(body)
    let mutable q = ([&Block])::with_capacity(b.blocks.length())
    q = q.appending(b.blocks[0])
    while q.length() > 0 {
        let mutable b = q[q.length() - 1]
        q = q[..<q.length() - 1]
        if not b.live {
            b.live = true
            q = q.extend(b.succs)
        }
    }
    if b.current != nil and b.current.live {
        b.current.returns = true
        b.add(&ast::ReturnStmt { return: body.end() - 1 })
    }
    let mutable noreturn = true
    for bl in b.blocks {
        if bl.live and bl.returns {
            noreturn = false
            break
        }
    }
    return &CFG { blocks: b.blocks, noreturn: noreturn }
}

export function (mutable b: &Block).string() -> string {
    return fmt::sprintf("block %d (%s)", b.index, b.comment(nil))
}

function (b: &Block).comment(mutable fset: &token::FileSet) -> string {
    let mutable s = b.kind.string()
    if fset != nil and b.stmt != nil {
        s = fmt::sprintf("%s@L%d", s, fset.position(b.stmt.pos()).line)
    }
    return s
}

// Block.return returns the return statement at the end of this block if present, nil
// otherwise.
// When control falls off the end of the function, the ReturnStmt is synthetic
// and its [ast.Node.End] position may be beyond the end of the file.
// A function that contains no return statement (explicit or implied)
// may yet return normally, and may even return a nonzero value. For example:
// func() (res any) {
// defer func() { res = recover() }()
// panic(123)
// }
export function (b: &Block).return() -> &ast::ReturnStmt {
    let mutable ret: &ast::ReturnStmt = nil
    if b.nodes.length() > 0 {
        (ret, _) = try_as<&ast::ReturnStmt>(b.nodes[b.nodes.length() - 1])
    }
    return ret
}

// CFG.format formats the control-flow graph for ease of debugging.
export function (g: &CFG).format(fset: &token::FileSet) -> string {
    let mutable buf = bytes::Buffer {}
    for b in g.blocks {
        fmt::fprintf(&buf, ".%d: # %s\n", b.index, b.comment(fset))
        for n in b.nodes {
            fmt::fprintf(&buf, "\t%s\n", format_node(fset, n))
        }
        if b.succs.length() > 0 {
            fmt::fprintf(&buf, "\tsuccs:")
            for succ in b.succs {
                fmt::fprintf(&buf, " %d", succ.index)
            }
            buf.write_byte('\n')
        }
        buf.write_byte('\n')
    }
    return buf.string()
}

// CFG.dot returns the control-flow graph in the [Dot graph description language].
// Use a command such as 'dot -Tsvg' to render it in a form viewable in a browser.
// This method is provided as a debugging aid; the details of the
// output are unspecified and may change.
// [Dot graph description language]: ​​https://en.wikipedia.org/wiki/DOT_(graph_description_language)
export function (g: &CFG).dot(fset: &token::FileSet) -> string {
    let mutable buf = bytes::Buffer {}
    buf.write_string("digraph CFG {\n")
    buf.write_string("  node [shape=box];\n")
    for b in g.blocks {
        let mutable text = bytes::Buffer {}
        text.write_string(b.comment(fset))
        for n in b.nodes {
            fmt::fprintf(&text, "\n%s", format_node(fset, n))
        }
        fmt::fprintf(&buf, "  n%d [label=%q];\n", b.index, &text)
        for succ in b.succs {
            fmt::fprintf(&buf, "  n%d -> n%d;\n", b.index, succ.index)
        }
    }
    buf.write_string("}\n")
    return buf.string()
}

function format_node(fset: &token::FileSet, n: ast::Node) -> string {
    let mutable buf = bytes::Buffer {}
    format::node(&buf, fset, n)
    return bytes::replace(buf.bytes(), "\n" as [byte], "\n\t" as [byte], -1) as string
}
