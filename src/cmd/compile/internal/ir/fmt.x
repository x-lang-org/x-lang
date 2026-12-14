// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/fmt.go
module ir

import bytes
import fmt
import go.constant
import io
import os
import path.filepath
import reflect
import strings
import unicode.utf8
import cmd.compile.internal.base
import cmd.compile.internal.types
import cmd.internal.src

export let op_names = [
    "", "", "", "", "", "", "+", "-", "|", "^", "+", "&", "&&", "append", "", "", "", "", "",
    "", "", "", "=", "=", "", "", "", "", "", "function call", "", "", "", "cap", "clear",
    "close", "", "", "", "", "", "", "", "", "", "", "copy", "", "", "delete", "", "", "", "",
    "", "", "", "==", "!=", "<", "<=", ">=", ">", "*", "", "", "", "", "len", "make", "", "",
    "", "", "*", "/", "%", "<<", ">>", "&", "&^", "new", "!", "^", "+", "-", "||", "panic",
    "print", "println", "", "<-", "", "", "", "", "", "", "", "recover", "<-", "", "", "min",
    "max", "real", "imag", "complex", "unsafe.Add", "unsafe.Slice", "unsafe.SliceData",
    "unsafe.String", "unsafe.StringData", "", "", "", "break", "case", "continue", "defer",
    "fallthrough", "for", "goto", "if", "", "", "range", "return", "select", "switch", "", "",
    "", "", "", "", "", "", "", "inlmark"
]

// Op.go_string returns the Go syntax for the Op, or else its name.
export function (o: Op).go_string() -> string {
    if o as integer < op_names.length() and op_names[o] != "" {
        return op_names[o]
    }
    return o.string()
}

// Op.format implements formatting for an Op.
// The valid formats are:
// %v	Go syntax ("+", "<-", "print")
// %+v	Debug syntax ("ADD", "RECV", "PRINT")
export function (o: Op).format(s: fmt::State, verb: character) {
    when verb is {
        'v' => {
            if s.flag('+') {
                io::write_string(s, o.string())
                return
            }
            io::write_string(s, o.go_string())
        }
        _ => {
            fmt::fprintf(s, "%%!%c(Op=%d)", verb, o as integer)
        }
    }
}

// fmt_node implements formatting for a Node n.
// Every Node implementation must define a Format method that calls fmtNode.
// The valid formats are:
// %v	Go syntax
// %L	Go syntax followed by " (type T)" if type is known.
// %+v	Debug syntax, as in Dump.
function fmt_node(n: Node, s: fmt::State, verb: character) {
    if s.flag('+') and verb == 'v' {
        dump_node(s, n, 1)
        return
    }
    if verb != 'v' and verb != 'S' and verb != 'L' {
        fmt::fprintf(s, "%%!%c(*Node=%p)", verb, n)
        return
    }
    if n == nil {
        fmt::fprint(s, "<nil>")
        return
    }
    let mutable t = n.type()
    if verb == 'L' and t != nil {
        if t.kind() == types::TNIL {
            fmt::fprint(s, "nil")
        } else if n.op() == ONAME and n.name().auto_temp() {
            fmt::fprintf(s, "%v value", t)
        } else {
            fmt::fprintf(s, "%v (type %v)", n, t)
        }
        return
    }
    if op_prec[n.op()] < 0 {
        stmt_fmt(n, s)
        return
    }
    expr_fmt(n, s, 0)
}

export let op_prec = [
    0, 8, 8, 8, 8, 8, 5, 5, 5, 5, 0, 7, 2, 8, 8, 0, 8, 8, 0, 8, 8, 8, -1, -1, -1, -1, -1, -1,
    -1, 8, 8, 8, 8, 8, 8, 8, 0, 8, 8, 8, 8, 8, 0, 8, 8, 8, 8, -1, 0, 8, 8, 8, 8, 8, 8, 8, 8, 4,
    4, 4, 4, 4, 4, 7, 8, 8, 0, 0, 8, 8, 0, 0, 8, 8, 6, 6, 6, 6, 6, 6, 6, 8, 7, 7, 7, 7, 1, 8,
    8, 8, 8, 3, 8, 8, 8, 8, 8, 8, 8, 0, 7, 8, 0, 8, 8, 0, 0, 0, 8, 8, 8, 8, 8, 8, 8, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 8, 0, 0
]

// stmt_with_init reports whether op is a statement with an explicit init list.
export function stmt_with_init(op: Op) -> boolean {
    when op is {
        OIF | OFOR | OSWITCH => {
            return true
        }
    }
    return false
}

function stmt_fmt(n: Node, s: fmt::State) {
    // NOTE(rsc): This code used to support the text-based
    // which was more aggressive about printing full Go syntax
    // (for example, an actual loop instead of "for loop").
    // The code is preserved for now in case we want to expand
    // any of those shortenings later. Or maybe we will delete
    // the code. But for now, keep it.
    const EXPORT_FORMAT = false
    let simpleinit = n.init().length() == 1 and n.init()[0].init().length() == 0 and stmt_with_init(n.op())
    let complexinit = n.init().length() != 0 and not simpleinit and EXPORT_FORMAT
    let extrablock = complexinit and stmt_with_init(n.op())
    if extrablock {
        fmt::fprint(s, "{")
    }
    if complexinit {
        fmt::fprintf(s, " %v; ", n.init())
    }
    when n.op() is {
        ODCL => {
            let mutable n = assert_as<&Decl>(n)
            fmt::fprintf(s, "var %v %v", n.x.sym(), n.x.mini_expr.type())
        }
        OAS => {
            let n = assert_as<&AssignStmt>(n)
            if n.def and not complexinit {
                fmt::fprintf(s, "%v := %v", n.x, n.y)
            } else {
                fmt::fprintf(s, "%v = %v", n.x, n.y)
            }
        }
        OASOP => {
            let n = assert_as<&AssignOpStmt>(n)
            if n.inc_dec {
                if n.as_op == OADD {
                    fmt::fprintf(s, "%v++", n.x)
                } else {
                    fmt::fprintf(s, "%v--", n.x)
                }
                break
            }
            fmt::fprintf(s, "%v %v= %v", n.x, n.as_op, n.y)
        }
        OAS2 | OAS2_DOTTYPE | OAS2_FUNC | OAS2_MAPR | OAS2_RECV => {
            let n = assert_as<&AssignListStmt>(n)
            if n.def and not complexinit {
                fmt::fprintf(s, "%.v := %.v", n.lhs, n.rhs)
            } else {
                fmt::fprintf(s, "%.v = %.v", n.lhs, n.rhs)
            }
        }
        OBLOCK => {
            let n = assert_as<&BlockStmt>(n)
            if n.list.length() != 0 {
                fmt::fprintf(s, "%v", n.list)
            }
        }
        ORETURN => {
            let n = assert_as<&ReturnStmt>(n)
            fmt::fprintf(s, "return %.v", n.results)
        }
        OTAILCALL => {
            let n = assert_as<&TailCallStmt>(n)
            fmt::fprintf(s, "tailcall %v", n.call)
        }
        OINLMARK => {
            let n = assert_as<&InlineMarkStmt>(n)
            fmt::fprintf(s, "inlmark %d", n.index)
        }
        OGO => {
            let n = assert_as<&GoDeferStmt>(n)
            fmt::fprintf(s, "go %v", n.call)
        }
        ODEFER => {
            let n = assert_as<&GoDeferStmt>(n)
            fmt::fprintf(s, "defer %v", n.call)
        }
        OIF => {
            let mutable n = assert_as<&IfStmt>(n)
            if simpleinit {
                fmt::fprintf(s, "if %v; %v { %v }", n.mini_stmt.init()[0], n.cond, n.body)
            } else {
                fmt::fprintf(s, "if %v { %v }", n.cond, n.body)
            }
            if n.else.length() != 0 {
                fmt::fprintf(s, " else { %v }", n.else)
            }
        }
        OFOR => {
            let mutable n = assert_as<&ForStmt>(n)
            if not EXPORT_FORMAT {
                fmt::fprintf(s, "for loop")
                break
            }
            fmt::fprint(s, "for")
            if n.distinct_vars {
                fmt::fprint(s, " /* distinct */")
            }
            if simpleinit {
                fmt::fprintf(s, " %v;", n.mini_stmt.init()[0])
            } else if n.post != nil {
                fmt::fprint(s, " ;")
            }
            if n.cond != nil {
                fmt::fprintf(s, " %v", n.cond)
            }
            if n.post != nil {
                fmt::fprintf(s, "; %v", n.post)
            } else if simpleinit {
                fmt::fprint(s, ";")
            }
            fmt::fprintf(s, " { %v }", n.body)
        }
        ORANGE => {
            let n = assert_as<&RangeStmt>(n)
            if not EXPORT_FORMAT {
                fmt::fprint(s, "for loop")
                break
            }
            fmt::fprint(s, "for")
            if n.key != nil {
                fmt::fprintf(s, " %v", n.key)
                if n.value != nil {
                    fmt::fprintf(s, ", %v", n.value)
                }
                fmt::fprint(s, " =")
            }
            fmt::fprintf(s, " range %v { %v }", n.x, n.body)
            if n.distinct_vars {
                fmt::fprint(s, " /* distinct vars */")
            }
        }
        OSELECT => {
            let mutable n = assert_as<&SelectStmt>(n)
            if not EXPORT_FORMAT {
                fmt::fprintf(s, "%v statement", n.mini_stmt.mini_node.op())
                break
            }
            fmt::fprintf(s, "select { %v }", n.cases)
        }
        OSWITCH => {
            let mutable n = assert_as<&SwitchStmt>(n)
            if not EXPORT_FORMAT {
                fmt::fprintf(s, "%v statement", n.mini_stmt.mini_node.op())
                break
            }
            fmt::fprintf(s, "switch")
            if simpleinit {
                fmt::fprintf(s, " %v;", n.mini_stmt.init()[0])
            }
            if n.tag != nil {
                fmt::fprintf(s, " %v ", n.tag)
            }
            fmt::fprintf(s, " { %v }", n.cases)
        }
        OCASE => {
            let n = assert_as<&CaseClause>(n)
            if n.list.length() != 0 {
                fmt::fprintf(s, "case %.v", n.list)
            } else {
                fmt::fprint(s, "default")
            }
            fmt::fprintf(s, ": %v", n.body)
        }
        OBREAK | OCONTINUE | OGOTO | OFALL => {
            let mutable n = assert_as<&BranchStmt>(n)
            if n.label != nil {
                fmt::fprintf(s, "%v %v", n.mini_stmt.mini_node.op(), n.label)
            } else {
                fmt::fprintf(s, "%v", n.mini_stmt.mini_node.op())
            }
        }
        OLABEL => {
            let n = assert_as<&LabelStmt>(n)
            fmt::fprintf(s, "%v: ", n.label)
        }
    }
    if extrablock {
        fmt::fprint(s, "}")
    }
}

function expr_fmt(mutable n: Node, s: fmt::State, prec: integer) {
    // NOTE(rsc): This code used to support the text-based
    // which was more aggressive about printing full Go syntax
    // (for example, an actual loop instead of "for loop").
    // The code is preserved for now in case we want to expand
    // any of those shortenings later. Or maybe we will delete
    // the code. But for now, keep it.
    const EXPORT_FORMAT = false
    loop {
        if n == nil {
            fmt::fprint(s, "<nil>")
            return
        }
        {
            let nn = n
            when nn.op() is {
                OADDR => {
                    let mutable nn = assert_as<&AddrExpr>(nn)
                    if nn.implicit() {
                        n = nn.x
                        continue
                    }
                }
                ODEREF => {
                    let mutable nn = assert_as<&StarExpr>(nn)
                    if nn.implicit() {
                        n = nn.x
                        continue
                    }
                }
                OCONV | OCONVNOP | OCONVIFACE => {
                    let mutable nn = assert_as<&ConvExpr>(nn)
                    if nn.implicit() {
                        n = nn.x
                        continue
                    }
                }
            }
        }
        break
    }
    let mutable nprec = op_prec[n.op()]
    if n.op() == OTYPE and n.type() != nil and n.type().is_ptr() {
        nprec = op_prec[ODEREF]
    }
    if prec > nprec {
        fmt::fprintf(s, "(%v)", n)
        return
    }
    when n.op() is {
        OPAREN => {
            let n = assert_as<&ParenExpr>(n)
            fmt::fprintf(s, "(%v)", n.x)
        }
        ONIL => {
            fmt::fprint(s, "nil")
        }
        OLITERAL => {
            if n.sym() != nil {
                fmt::fprint(s, n.sym())
                return
            }
            let typ = n.type()
            let val = n.val()
            if typ == types::rune_type or typ == types::untyped_rune {
                {
                    let (x, ok) = constant::uint64_val(val)
                    if ok and x <= utf8::MAX_RUNE {
                        fmt::fprintf(s, "%q", x as character)
                        return
                    }
                }
            }
            {
                let k = val.kind()
                if typ == types::types[types::default_kinds[k]] or typ == types::untyped_types[k] {
                    fmt::fprint(s, val)
                } else {
                    fmt::fprintf(s, "%v(%v)", typ, val)
                }
            }
        }
        ODCLFUNC => {
            let mutable n = assert_as<&Func>(n)
            {
                let sym = n.sym()
                if sym != nil {
                    fmt::fprint(s, sym)
                    return
                }
            }
            fmt::fprintf(s, "<unnamed Func>")
        }
        ONAME => {
            let mutable n = assert_as<&Name>(n)
            if not EXPORT_FORMAT and n.sym() != nil and n.sym().name[0] == '~' and n.sym().name[1] == 'b' {
                fmt::fprint(s, "_")
                return
            }
            {
                fmt::fprint(s, n.sym())
            }
        }
        ONONAME => {
            fmt::fprint(s, n.sym())
        }
        OLINKSYMOFFSET => {
            let mutable n = assert_as<&LinksymOffsetExpr>(n)
            fmt::fprintf(s, "(%v)(%s@%d)", n.mini_expr.type(), n.linksym.name, n.offset_)
        }
        OTYPE => {
            if n.type() == nil and n.sym() != nil {
                fmt::fprint(s, n.sym())
                return
            }
            fmt::fprintf(s, "%v", n.type())
        }
        OCLOSURE => {
            let mutable n = assert_as<&ClosureExpr>(n)
            if not EXPORT_FORMAT {
                fmt::fprint(s, "func literal")
                return
            }
            fmt::fprintf(s, "%v { %v }", n.mini_expr.type(), n.func.body)
        }
        OPTRLIT => {
            let n = assert_as<&AddrExpr>(n)
            fmt::fprintf(s, "&%v", n.x)
        }
        OCOMPLIT | OSTRUCTLIT | OARRAYLIT | OSLICELIT | OMAPLIT => {
            let mutable n = assert_as<&CompLitExpr>(n)
            if n.implicit() {
                fmt::fprintf(s, "... argument")
                return
            }
            fmt::fprintf(s, "%v{%s}", n.mini_expr.type(), ellipsis_if(n.list.length() != 0))
        }
        OKEY => {
            let n = assert_as<&KeyExpr>(n)
            if n.key != nil and n.value != nil {
                fmt::fprintf(s, "%v:%v", n.key, n.value)
                return
            }
            if n.key == nil and n.value != nil {
                fmt::fprintf(s, ":%v", n.value)
                return
            }
            if n.key != nil and n.value == nil {
                fmt::fprintf(s, "%v:", n.key)
                return
            }
            fmt::fprint(s, ":")
        }
        OSTRUCTKEY => {
            let n = assert_as<&StructKeyExpr>(n)
            fmt::fprintf(s, "%v:%v", n.field, n.value)
        }
        OXDOT | ODOT | ODOTPTR | ODOTINTER | ODOTMETH | OMETHVALUE | OMETHEXPR => {
            let n = assert_as<&SelectorExpr>(n)
            expr_fmt(n.x, s, nprec)
            if n.sel == nil {
                fmt::fprint(s, ".<nil>")
                return
            }
            fmt::fprintf(s, ".%s", n.sel.name)
        }
        ODOTTYPE | ODOTTYPE2 => {
            let mutable n = assert_as<&TypeAssertExpr>(n)
            expr_fmt(n.x, s, nprec)
            fmt::fprintf(s, ".(%v)", n.mini_expr.type())
        }
        OINDEX | OINDEXMAP => {
            let n = assert_as<&IndexExpr>(n)
            expr_fmt(n.x, s, nprec)
            fmt::fprintf(s, "[%v]", n.index)
        }
        OSLICE | OSLICESTR | OSLICEARR | OSLICE3 | OSLICE3_ARR => {
            let mutable n = assert_as<&SliceExpr>(n)
            expr_fmt(n.x, s, nprec)
            fmt::fprint(s, "[")
            if n.low != nil {
                fmt::fprint(s, n.low)
            }
            fmt::fprint(s, ":")
            if n.high != nil {
                fmt::fprint(s, n.high)
            }
            if n.mini_expr.mini_node.op().is_slice3() {
                fmt::fprint(s, ":")
                if n.max != nil {
                    fmt::fprint(s, n.max)
                }
            }
            fmt::fprint(s, "]")
        }
        OSLICEHEADER => {
            let n = assert_as<&SliceHeaderExpr>(n)
            fmt::fprintf(s, "sliceheader{%v,%v,%v}", n.ptr, n.len, n.cap)
        }
        OCOMPLEX | OCOPY | OUNSAFEADD | OUNSAFESLICE => {
            let mutable n = assert_as<&BinaryExpr>(n)
            fmt::fprintf(s, "%v(%v, %v)", n.mini_expr.mini_node.op(), n.x, n.y)
        }
        OCONV | OCONVIFACE | OCONVNOP | OBYTES2_STR | ORUNES2_STR | OSTR2_BYTES | OSTR2_RUNES | ORUNESTR | OSLICE2_ARR | OSLICE2_ARRPTR => {
            let mutable n = assert_as<&ConvExpr>(n)
            if n.mini_expr.type() == nil or n.mini_expr.type().sym() == nil {
                fmt::fprintf(s, "(%v)", n.mini_expr.type())
            } else {
                fmt::fprintf(s, "%v", n.mini_expr.type())
            }
            fmt::fprintf(s, "(%v)", n.x)
        }
        OREAL | OIMAG | OCAP | OCLEAR | OCLOSE | OLEN | ONEW | OPANIC => {
            let mutable n = assert_as<&UnaryExpr>(n)
            fmt::fprintf(s, "%v(%v)", n.mini_expr.mini_node.op(), n.x)
        }
        OAPPEND | ODELETE | OMAKE | OMAX | OMIN | ORECOVER | OPRINT | OPRINTLN => {
            let mutable n = assert_as<&CallExpr>(n)
            if n.is_ddd {
                fmt::fprintf(s, "%v(%.v...)", n.mini_expr.mini_node.op(), n.args)
                return
            }
            fmt::fprintf(s, "%v(%.v)", n.mini_expr.mini_node.op(), n.args)
        }
        OCALL | OCALLFUNC | OCALLINTER | OCALLMETH | OGETG => {
            let n = assert_as<&CallExpr>(n)
            expr_fmt(n.fun, s, nprec)
            if n.is_ddd {
                fmt::fprintf(s, "(%.v...)", n.args)
                return
            }
            fmt::fprintf(s, "(%.v)", n.args)
        }
        OINLCALL => {
            let n = assert_as<&InlinedCallExpr>(n)
            if n.return_vars.length() == 1 {
                fmt::fprintf(s, "%v", n.return_vars[0])
                return
            }
            fmt::fprintf(s, "(.%v)", n.return_vars)
        }
        OMAKEMAP | OMAKECHAN | OMAKESLICE => {
            let mutable n = assert_as<&MakeExpr>(n)
            if n.cap != nil {
                fmt::fprintf(s, "make(%v, %v, %v)", n.mini_expr.type(), n.len, n.cap)
                return
            }
            if n.len != nil and (n.mini_expr.mini_node.op() == OMAKESLICE or not n.len.type().is_untyped()) {
                fmt::fprintf(s, "make(%v, %v)", n.mini_expr.type(), n.len)
                return
            }
            fmt::fprintf(s, "make(%v)", n.mini_expr.type())
        }
        OMAKESLICECOPY => {
            let mutable n = assert_as<&MakeExpr>(n)
            fmt::fprintf(s, "makeslicecopy(%v, %v, %v)", n.mini_expr.type(), n.len, n.cap)
        }
        OPLUS | ONEG | OBITNOT | ONOT | ORECV => {
            let mutable n = assert_as<&UnaryExpr>(n)
            fmt::fprintf(s, "%v", n.mini_expr.mini_node.op())
            if n.x != nil and n.x.op() == n.mini_expr.mini_node.op() {
                fmt::fprint(s, " ")
            }
            expr_fmt(n.x, s, nprec + 1)
        }
        OADDR => {
            let mutable n = assert_as<&AddrExpr>(n)
            fmt::fprintf(s, "%v", n.mini_expr.mini_node.op())
            if n.x != nil and n.x.op() == n.mini_expr.mini_node.op() {
                fmt::fprint(s, " ")
            }
            expr_fmt(n.x, s, nprec + 1)
        }
        ODEREF => {
            let mutable n = assert_as<&StarExpr>(n)
            fmt::fprintf(s, "%v", n.mini_expr.mini_node.op())
            expr_fmt(n.x, s, nprec + 1)
        }
        OADD | OAND | OANDNOT | ODIV | OEQ | OGE | OGT | OLE | OLT | OLSH | OMOD | OMUL | ONE | OOR | ORSH | OSUB | OXOR => {
            let mutable n = assert_as<&BinaryExpr>(n)
            expr_fmt(n.x, s, nprec)
            fmt::fprintf(s, " %v ", n.mini_expr.mini_node.op())
            expr_fmt(n.y, s, nprec + 1)
        }
        OANDAND | OOROR => {
            let mutable n = assert_as<&LogicalExpr>(n)
            expr_fmt(n.x, s, nprec)
            fmt::fprintf(s, " %v ", n.mini_expr.mini_node.op())
            expr_fmt(n.y, s, nprec + 1)
        }
        OSEND => {
            let n = assert_as<&SendStmt>(n)
            expr_fmt(n.chan, s, nprec)
            fmt::fprintf(s, " <- ")
            expr_fmt(n.value, s, nprec + 1)
        }
        OADDSTR => {
            let n = assert_as<&AddStringExpr>(n)
            for (i, n1) in n.list {
                if i != 0 {
                    fmt::fprint(s, " + ")
                }
                expr_fmt(n1, s, nprec)
            }
        }
        _ => {
            fmt::fprintf(s, "<node %v>", n.op())
        }
    }
}

function ellipsis_if(b: boolean) -> string {
    if b {
        return "..."
    }
    return ""
}

// Nodes.format implements formatting for a Nodes.
// The valid formats are:
// %v	Go syntax, semicolon-separated
// %.v	Go syntax, comma-separated
// %+v	Debug syntax, as in DumpList.
export function (l: Nodes).format(s: fmt::State, verb: character) {
    if s.flag('+') and verb == 'v' {
        dump_nodes(s, l, 1)
        return
    }
    if verb != 'v' {
        fmt::fprintf(s, "%%!%c(Nodes)", verb)
        return
    }
    let mutable sep = "; "
    {
        let (_, ok) = s.precision()
        if ok {
            sep = ", "
        }
    }
    for (i, n) in l {
        fmt::fprint(s, n)
        if i + 1 < l.length() {
            fmt::fprint(s, sep)
        }
    }
}

// dump prints the message s followed by a debug dump of n.
// This includes all the recursive structure under n.
export function dump(s: string, n: Node) {
    fmt::printf("%s%+v\n", s, n)
}

// f_dump prints to w the message s followed by a debug dump of n.
// This includes all the recursive structure under n.
export function f_dump(w: io::Writer, s: string, n: Node) {
    fmt::fprintf(w, "%s%+v\n", s, n)
}

// dump_list prints the message s followed by a debug dump of each node in the list.
// This includes all the recursive structure under each node in the list.
export function dump_list(s: string, list: Nodes) {
    let mutable buf = bytes::Buffer {}
    f_dump_list(&buf, s, list)
    os::stdout.write(buf.bytes())
}

// f_dump_list prints to w the message s followed by a debug dump of each node in the list.
// This includes all the recursive structure under each node in the list.
export function f_dump_list(w: io::Writer, s: string, list: Nodes) {
    io::write_string(w, s)
    dump_nodes(w, list, 1)
    io::write_string(w, "\n")
}

// indent prints indentation to w.
function indent(w: io::Writer, depth: integer) {
    fmt::fprint(w, "\n")
    {
        let mutable i = 0
        while i < depth {
            fmt::fprint(w, ".   ")
            i += 1
        }
    }
}

// esc_fmt is set by the escape analysis code to add escape analysis details to the node print.
export let mutable esc_fmt: (Node) -> string = nil

// dump_node_header prints the debug-format node header line to w.
function dump_node_header(w: io::Writer, n: Node) {
    if base::debug.dump_ptrs != 0 {
        fmt::fprintf(w, " p(%p)", n)
    }
    if base::debug.dump_ptrs != 0 and n.name() != nil and n.name().defn != nil {
        fmt::fprintf(w, " defn(%p)", n.name().defn)
    }
    if base::debug.dump_ptrs != 0 and n.name() != nil and n.name().curfn != nil {
        fmt::fprintf(w, " curfn(%p)", n.name().curfn)
    }
    if base::debug.dump_ptrs != 0 and n.name() != nil and n.name().outer != nil {
        fmt::fprintf(w, " outer(%p)", n.name().outer)
    }
    if esc_fmt != nil {
        {
            let esc = esc_fmt(n)
            if esc != "" {
                fmt::fprintf(w, " %s", esc)
            }
        }
    }
    if n.sym() != nil and n.op() != ONAME and n.op() != ONONAME and n.op() != OTYPE {
        fmt::fprintf(w, " %+v", n.sym())
    }
    let mutable v = reflect::value_of(n).elem()
    let mutable t = v.type()
    let nf = t.num_field()
    {
        let mutable i = 0
        while i < nf {
            let tf = t.field(i)
            if tf.pkg_path != "" {
                i += 1
                continue
            }
            let k = tf.type.kind()
            if reflect::BOOL <= k and k <= reflect::COMPLEX128 {
                let name = strings::trim_suffix(tf.name, "_")
                let vf = v.field(i)
                let vfi = vf.interface()
                if (name == "Offset" and vfi == types::BADWIDTH) or (name != "Offset" and vf.is_zero()) {
                    i += 1
                    continue
                }
                if vfi == true {
                    fmt::fprintf(w, " %s", name)
                } else {
                    fmt::fprintf(w, " %s:%+v", name, vf.interface())
                }
            }
            i += 1
        }
    }
    v = reflect::value_of(n)
    t = v.type()
    let nm = t.num_method()
    {
        let mutable i = 0
        while i < nm {
            let tm = t.method(i)
            if tm.pkg_path != "" {
                i += 1
                continue
            }
            let m = v.method(i)
            let mt = m.type()
            if mt.num_in() == 0 and mt.num_out() == 1 and mt.out(0).kind() == reflect::BOOL {
                function() {
                    defer function() {
                        recover()
                    }()
                    if m.call(nil)[0].bool() {
                        let name = strings::trim_suffix(tm.name, "_")
                        fmt::fprintf(w, " %s", name)
                    }
                }()
            }
            i += 1
        }
    }
    if n.op() == OCLOSURE {
        let n = assert_as<&ClosureExpr>(n)
        {
            let mutable fn = n.func
            if fn != nil and fn.nname.sym() != nil {
                fmt::fprintf(w, " fnName(%+v)", fn.nname.sym())
            }
        }
    }
    if n.type() != nil {
        if n.op() == OTYPE {
            fmt::fprintf(w, " type")
        }
        fmt::fprintf(w, " %+v", n.type())
    }
    if n.typecheck() != 0 {
        fmt::fprintf(w, " tc(%d)", n.typecheck())
    }
    if n.pos().is_known() {
        fmt::fprint(w, " # ")
        when n.pos().lico.is_stmt() is {
            src::POS_NOT_STMT => {
                fmt::fprint(w, "_")
            }
            src::POS_IS_STMT => {
                fmt::fprint(w, "+")
            }
        }
        let mutable sep = ""
        base::ctxt.all_pos(n.pos(), function(pos: src::Pos) {
            fmt::fprint(w, sep)
            sep = " "
            let file = filepath::base(pos.filename())
            fmt::fprintf(w, "%s:%d:%d", file, pos.lico.line(), pos.lico.col())
        })
    }
}

function dump_node(w: io::Writer, n: Node, depth: integer) {
    indent(w, depth)
    if depth > 40 {
        fmt::fprint(w, "...")
        return
    }
    if n == nil {
        fmt::fprint(w, "NilIrNode")
        return
    }
    if n.init().length() != 0 {
        fmt::fprintf(w, "%+v-init", n.op())
        dump_nodes(w, n.init(), depth + 1)
        indent(w, depth)
    }
    when n.op() is {
        OLITERAL => {
            fmt::fprintf(w, "%+v-%v", n.op(), n.val())
            dump_node_header(w, n)
            return
        }
        ONAME | ONONAME => {
            if n.sym() != nil {
                fmt::fprintf(w, "%+v-%+v", n.op(), n.sym())
            } else {
                fmt::fprintf(w, "%+v", n.op())
            }
            dump_node_header(w, n)
            return
        }
        OLINKSYMOFFSET => {
            let mutable n = assert_as<&LinksymOffsetExpr>(n)
            fmt::fprintf(w, "%+v-%v", n.mini_expr.mini_node.op(), n.linksym)
            if n.offset_ != 0 {
                fmt::fprintf(w, "%+v", n.offset_)
            }
            dump_node_header(w, n)
        }
        OASOP => {
            let mutable n = assert_as<&AssignOpStmt>(n)
            fmt::fprintf(w, "%+v-%+v", n.mini_stmt.mini_node.op(), n.as_op)
            dump_node_header(w, n)
        }
        OTYPE => {
            fmt::fprintf(w, "%+v %+v", n.op(), n.sym())
            dump_node_header(w, n)
            return
        }
        OCLOSURE => {
            fmt::fprintf(w, "%+v", n.op())
            dump_node_header(w, n)
        }
        ODCLFUNC => {
            let mutable n = assert_as<&Func>(n)
            fmt::fprintf(w, "%+v", n.mini_node.op())
            dump_node_header(w, n)
            let fn = n
            if fn.dcl.length() > 0 {
                indent(w, depth)
                fmt::fprintf(w, "%+v-Dcl", n.mini_node.op())
                for dcl in n.dcl {
                    dump_node(w, dcl, depth + 1)
                }
            }
            if fn.closure_vars.length() > 0 {
                indent(w, depth)
                fmt::fprintf(w, "%+v-ClosureVars", n.mini_node.op())
                for cv in fn.closure_vars {
                    dump_node(w, cv, depth + 1)
                }
            }
            if fn.body.length() > 0 {
                indent(w, depth)
                fmt::fprintf(w, "%+v-body", n.mini_node.op())
                dump_nodes(w, fn.body, depth + 1)
            }
            return
        }
        _ => {
            fmt::fprintf(w, "%+v", n.op())
            dump_node_header(w, n)
        }
    }
    let v = reflect::value_of(n).elem()
    let t = reflect::type_of(n).elem()
    let nf = t.num_field()
    {
        let mutable i = 0
        while i < nf {
            let tf = t.field(i)
            let vf = v.field(i)
            if tf.pkg_path != "" {
                i += 1
                continue
            }
            when tf.type.kind() is {
                reflect::INTERFACE | reflect::PTR | reflect::SLICE => {
                    if vf.is_nil() {
                        i += 1
                        continue
                    }
                }
            }
            let mutable name = strings::trim_suffix(tf.name, "_")
            when name is {
                "X" | "Y" | "Index" | "Chan" | "Value" | "Call" => {
                    name = ""
                }
            }
            when vf.interface() is {
                Node as val => {
                    if name != "" {
                        indent(w, depth)
                        fmt::fprintf(w, "%+v-%s", n.op(), name)
                    }
                    dump_node(w, val, depth + 1)
                }
                Nodes as val => {
                    if val.length() == 0 {
                        i += 1
                        continue
                    }
                    if name != "" {
                        indent(w, depth)
                        fmt::fprintf(w, "%+v-%s", n.op(), name)
                    }
                    dump_nodes(w, val, depth + 1)
                }
                _ => {
                    if vf.kind() == reflect::SLICE and vf.type().elem().implements(node_type) {
                        if vf.len() == 0 {
                            i += 1
                            continue
                        }
                        if name != "" {
                            indent(w, depth)
                            fmt::fprintf(w, "%+v-%s", n.op(), name)
                        }
                        {
                            let mutable i = 0
                            let n = vf.len()
                            while i < n {
                                dump_node(w, assert_as<Node>(vf.index(i).interface()), depth + 1)
                                i += 1
                            }
                        }
                    }
                }
            }
            i += 1
        }
    }
}

let node_type = reflect::type_for<Node>()

function dump_nodes(w: io::Writer, list: Nodes, depth: integer) {
    if list.length() == 0 {
        fmt::fprintf(w, " <nil>")
        return
    }
    for n in list {
        dump_node(w, n, depth)
    }
}
