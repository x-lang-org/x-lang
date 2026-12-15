// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/github.com/ianlancetaylor/demangle/ast.x
module demangle

import fmt
import strings

// AST is an abstract syntax tree representing a C++ declaration.
// This is sufficient for the demangler but is by no means a general C++ AST.
// This abstract syntax tree is only used for C++ symbols, not Rust symbols.
export interface AST {
    private function print(_: &PrintState)
    function traverse(_: (AST) -> boolean)
    function copy(copy: (AST) -> AST, skip: (AST) -> boolean) -> AST
    function go_string() -> string
    private function go_string_inner(indent: integer, field: string) -> string
}

// ast_to_string returns the demangled name of the AST.
export function ast_to_string(a: AST, options: [Option]...) -> string {
    let mutable tparams = true
    let mutable enclosing_params = true
    let mutable llvm_style = false
    let mutable max = 0
    for o in options {
        when {
            o == NO_TEMPLATE_PARAMS => {
                tparams = false
            }
            o == NO_ENCLOSING_PARAMS => {
                enclosing_params = false
            }
            o == LLVM_STYLE => {
                llvm_style = true
            }
            is_max_length(o) => {
                max = max_length_inner(o)
            }
        }
    }
    let mutable ps = PrintState { tparams: tparams, enclosing_params: enclosing_params, llvm_style: llvm_style, max: max, scopes: 1 }
    a.print(&ps)
    let mutable s = ps.buf.string()
    if max > 0 and s.length() > max {
        s = s[..<max]
    }
    return s
}

// The printState type holds information needed to print an AST.
struct PrintState {
    tparams: boolean,
    enclosing_params: boolean,
    llvm_style: boolean,
    max: integer,
    scopes: integer,
    buf: strings::Builder,
    last: byte,
    inner: [AST],
    printing: [AST],
}

// PrintState.write_byte adds a byte to the string being printed.
function (mutable ps: &PrintState).write_byte(b: byte) {
    ps.last = b
    ps.buf.write_byte(b)
}

// PrintState.write_string adds a string to the string being printed.
function (mutable ps: &PrintState).write_string(s: string) {
    if s.length() > 0 {
        ps.last = s[s.length() - 1]
    }
    ps.buf.write_string(s)
}

// Print an AST.
function (mutable ps: &PrintState).print(a: AST) {
    if ps.max > 0 and ps.buf.len() > ps.max {
        return
    }
    let mutable c = 0
    for v in ps.printing {
        if v == a {
            c += 1
            if c > 1 {
                return
            }
        }
    }
    ps.printing = ps.printing.appending(a)
    a.print(ps)
    ps.printing = ps.printing[..<ps.printing.length() - 1]
}

// PrintState.print_list prints a list of AST values separated by commas,
// optionally skipping some.
function (mutable ps: &PrintState).print_list(args: [AST], skip: (AST) -> boolean) {
    let mutable first = true
    for a in args {
        if skip != nil and skip(a) {
            continue
        }
        if not first {
            ps.write_string(", ")
        }
        let mutable needs_paren = false
        if ps.llvm_style {
            {
                let (p, ok) = try_as<HasPrec>(a)
                if ok {
                    if p.prec() >= PREC_COMMA {
                        needs_paren = true
                    }
                }
            }
        }
        if needs_paren {
            ps.start_scope('(')
        }
        ps.print(a)
        if needs_paren {
            ps.end_scope(')')
        }
        first = false
    }
}

// PrintState.start_scope starts a scope. This is used to decide whether we need
// to parenthesize an expression using > or >>.
function (mutable ps: &PrintState).start_scope(b: byte) {
    ps.scopes += 1
    ps.write_byte(b)
}

// PrintState.end_scope closes a scope.
function (mutable ps: &PrintState).end_scope(b: byte) {
    ps.scopes -= 1
    ps.write_byte(b)
}

// Precedence is used for operator precedence. This is used to avoid
// unnecessary parentheses when printing expressions in the LLVM style.
type Precedence = integer

const PREC_PRIMARY: Precedence = 0

const PREC_POSTFIX: Precedence = 1

const PREC_UNARY: Precedence = 2

const PREC_CAST: Precedence = 3

const PREC_PTR_MEM: Precedence = 4

const PREC_MUL: Precedence = 5

const PREC_ADD: Precedence = 6

const PREC_SHIFT: Precedence = 7

const PREC_SPACESHIP: Precedence = 8

const PREC_REL: Precedence = 9

const PREC_EQUAL: Precedence = 10

const PREC_AND: Precedence = 11

const PREC_XOR: Precedence = 12

const PREC_OR: Precedence = 13

const PREC_LOGICAL_AND: Precedence = 14

const PREC_LOGICAL_OR: Precedence = 15

const PREC_COND: Precedence = 16

const PREC_ASSIGN: Precedence = 17

const PREC_COMMA: Precedence = 18

const PREC_DEFAULT: Precedence = 19

// HasPrec matches the AST nodes that have a prec method that returns
// the node's precedence.
interface HasPrec {
    private function prec() -> Precedence
}

// Name is an unqualified name.
export struct Name {
    export name: string,
}

function (n: &Name).print(mutable ps: &PrintState) {
    ps.write_string(n.name)
}

export function (n: &Name).traverse(fn: (AST) -> boolean) {
    fn(n)
}

export function (n: &Name).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(n) {
        return nil
    }
    return fn(n)
}

export function (mutable n: &Name).go_string() -> string {
    return n.go_string_inner(0, "Name: ")
}

function (n: &Name).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%s%s", indent, "", field, n.name)
}

function (n: &Name).prec() -> Precedence {
    return PREC_PRIMARY
}

// Typed is a typed name.
export struct Typed {
    export name: AST,
    export type: AST,
}

function (t: &Typed).print(mutable ps: &PrintState) {
    let hold_inner = ps.inner
    defer function() {
        ps.inner = hold_inner
    }()
    ps.inner = [t]
    ps.print(t.type)
    if ps.inner.length() > 0 {
        ps.write_byte(' ')
        ps.print(t.name)
    }
}

function (t: &Typed).print_inner(mutable ps: &PrintState) {
    ps.print(t.name)
}

export function (t: &Typed).traverse(fn: (AST) -> boolean) {
    if fn(t) {
        t.name.traverse(fn)
        t.type.traverse(fn)
    }
}

export function (mutable t: &Typed).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(t) {
        return nil
    }
    let mutable name = t.name.copy(fn, skip)
    let mutable typ = t.type.copy(fn, skip)
    if name == nil and typ == nil {
        return fn(t)
    }
    if name == nil {
        name = t.name
    }
    if typ == nil {
        typ = t.type
    }
    t = &Typed { name: name, type: typ }
    {
        let r = fn(t)
        if r != nil {
            return r
        }
    }
    return t
}

export function (mutable t: &Typed).go_string() -> string {
    return t.go_string_inner(0, "")
}

function (t: &Typed).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sTyped:\n%s\n%s", indent, "", field, t.name.go_string_inner(indent + 2, "Name: "), t.type.go_string_inner(indent + 2, "Type: "))
}

// Qualified is a name in a scope.
export struct Qualified {
    export scope: AST,
    export name: AST,
    export local_name: boolean,
}

function (q: &Qualified).print(mutable ps: &PrintState) {
    ps.print(q.scope)
    ps.write_string("::")
    ps.print(q.name)
}

export function (q: &Qualified).traverse(fn: (AST) -> boolean) {
    if fn(q) {
        q.scope.traverse(fn)
        q.name.traverse(fn)
    }
}

export function (mutable q: &Qualified).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(q) {
        return nil
    }
    let mutable scope = q.scope.copy(fn, skip)
    let mutable name = q.name.copy(fn, skip)
    if scope == nil and name == nil {
        return fn(q)
    }
    if scope == nil {
        scope = q.scope
    }
    if name == nil {
        name = q.name
    }
    q = &Qualified { scope: scope, name: name, local_name: q.local_name }
    {
        let r = fn(q)
        if r != nil {
            return r
        }
    }
    return q
}

export function (mutable q: &Qualified).go_string() -> string {
    return q.go_string_inner(0, "")
}

function (q: &Qualified).go_string_inner(indent: integer, field: string) -> string {
    let mutable s = ""
    if q.local_name {
        s = " LocalName: true"
    }
    return fmt::sprintf("%*s%sQualified:%s\n%s\n%s", indent, "", field, s, q.scope.go_string_inner(indent + 2, "Scope: "), q.name.go_string_inner(indent + 2, "Name: "))
}

function (q: &Qualified).prec() -> Precedence {
    return PREC_PRIMARY
}

// Template is a template with arguments.
export struct Template {
    export name: AST,
    export args: [AST],
}

function (t: &Template).print(mutable ps: &PrintState) {
    let hold_inner = ps.inner
    defer function() {
        ps.inner = hold_inner
    }()
    ps.inner = nil
    ps.print(t.name)
    if not ps.tparams {
        return
    }
    if ps.last == '<' {
        ps.write_byte(' ')
    }
    let scopes = ps.scopes
    ps.scopes = 0
    ps.write_byte('<')
    ps.print_list(t.args, ps.is_empty)
    if ps.last == '>' and not ps.llvm_style {
        ps.write_byte(' ')
    }
    ps.write_byte('>')
    ps.scopes = scopes
}

export function (t: &Template).traverse(fn: (AST) -> boolean) {
    if fn(t) {
        t.name.traverse(fn)
        for a in t.args {
            a.traverse(fn)
        }
    }
}

export function (mutable t: &Template).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(t) {
        return nil
    }
    let mutable name = t.name.copy(fn, skip)
    let mutable changed = name != nil
    let mutable args = ([AST])::with_length(t.args.length())
    for (i, a) in t.args {
        let ac = a.copy(fn, skip)
        if ac == nil {
            args[i] = a
        } else {
            args[i] = ac
            changed = true
        }
    }
    if not changed {
        return fn(t)
    }
    if name == nil {
        name = t.name
    }
    t = &Template { name: name, args: args }
    {
        let r = fn(t)
        if r != nil {
            return r
        }
    }
    return t
}

export function (mutable t: &Template).go_string() -> string {
    return t.go_string_inner(0, "")
}

function (t: &Template).go_string_inner(indent: integer, field: string) -> string {
    let mutable args: string = ""
    if t.args.length() == 0 {
        args = fmt::sprintf("%*sArgs: nil", indent + 2, "")
    } else {
        args = fmt::sprintf("%*sArgs:", indent + 2, "")
        for (i, a) in t.args {
            args += "\n"
            args += a.go_string_inner(indent + 4, fmt::sprintf("%d: ", i))
        }
    }
    return fmt::sprintf("%*s%sTemplate (%p):\n%s\n%s", indent, "", field, t, t.name.go_string_inner(indent + 2, "Name: "), args)
}

// TemplateParam is a template parameter.  The Template field is
// filled in while parsing the demangled string.  We don't normally
// see these while printing--they are replaced by the simplify
// function.
export struct TemplateParam {
    export index: integer,
    export template: &Template,
}

function (tp: &TemplateParam).print(mutable ps: &PrintState) {
    if tp.template == nil {
        panic("TemplateParam Template field is nil")
    }
    if tp.index >= tp.template.args.length() {
        panic("TemplateParam Index out of bounds")
    }
    ps.print(tp.template.args[tp.index])
}

export function (tp: &TemplateParam).traverse(fn: (AST) -> boolean) {
    fn(tp)
}

export function (tp: &TemplateParam).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(tp) {
        return nil
    }
    return fn(tp)
}

export function (mutable tp: &TemplateParam).go_string() -> string {
    return tp.go_string_inner(0, "")
}

function (tp: &TemplateParam).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sTemplateParam: Template: %p; Index %d", indent, "", field, tp.template, tp.index)
}

// LambdaAuto is a lambda auto parameter.
export struct LambdaAuto {
    export index: integer,
}

function (la: &LambdaAuto).print(mutable ps: &PrintState) {
    if ps.llvm_style {
        ps.write_string("auto")
    } else {
        fmt::fprintf(&ps.buf, "auto:%d", la.index + 1)
    }
}

export function (la: &LambdaAuto).traverse(fn: (AST) -> boolean) {
    fn(la)
}

export function (la: &LambdaAuto).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(la) {
        return nil
    }
    return fn(la)
}

export function (mutable la: &LambdaAuto).go_string() -> string {
    return la.go_string_inner(0, "")
}

function (la: &LambdaAuto).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sLambdaAuto: Index %d", indent, "", field, la.index)
}

// TemplateParamQualifiedArg is used when the mangled name includes
// both the template parameter declaration and the template argument.
// See https://github.com/itanium-cxx-abi/cxx-abi/issues/47.
export struct TemplateParamQualifiedArg {
    export param: AST,
    export arg: AST,
}

function (tpqa: &TemplateParamQualifiedArg).print(mutable ps: &PrintState) {
    ps.print(tpqa.arg)
}

export function (tpqa: &TemplateParamQualifiedArg).traverse(fn: (AST) -> boolean) {
    if fn(tpqa) {
        tpqa.param.traverse(fn)
        tpqa.arg.traverse(fn)
    }
}

export function (mutable tpqa: &TemplateParamQualifiedArg).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(tpqa) {
        return nil
    }
    let mutable param = tpqa.param.copy(fn, skip)
    let mutable arg = tpqa.arg.copy(fn, skip)
    if param == nil and arg == nil {
        return fn(tpqa)
    }
    if param == nil {
        param = tpqa.param
    }
    if arg == nil {
        arg = tpqa.arg
    }
    tpqa = &TemplateParamQualifiedArg { param: param, arg: arg }
    {
        let r = fn(tpqa)
        if r != nil {
            return r
        }
    }
    return tpqa
}

export function (mutable tpqa: &TemplateParamQualifiedArg).go_string() -> string {
    return tpqa.go_string_inner(0, "")
}

function (tpqa: &TemplateParamQualifiedArg).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sTemplateParamQualifiedArg:\n%s\n%s", indent, "", field, tpqa.param.go_string_inner(indent + 2, "Param: "), tpqa.arg.go_string_inner(indent + 2, "Arg: "))
}

// Qualifiers is an ordered list of type qualifiers.
export struct Qualifiers {
    export qualifiers: [AST],
}

function (qs: &Qualifiers).print(mutable ps: &PrintState) {
    let mutable first = true
    for q in qs.qualifiers {
        if not first {
            ps.write_byte(' ')
        }
        q.print(ps)
        first = false
    }
}

export function (qs: &Qualifiers).traverse(fn: (AST) -> boolean) {
    if fn(qs) {
        for q in qs.qualifiers {
            q.traverse(fn)
        }
    }
}

export function (mutable qs: &Qualifiers).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(qs) {
        return nil
    }
    let mutable changed = false
    let mutable qualifiers = ([AST])::with_length(qs.qualifiers.length())
    for (i, q) in qs.qualifiers {
        let qc = q.copy(fn, skip)
        if qc == nil {
            qualifiers[i] = q
        } else {
            qualifiers[i] = qc
            changed = true
        }
    }
    if not changed {
        return fn(qs)
    }
    qs = &Qualifiers { qualifiers: qualifiers }
    {
        let r = fn(qs)
        if r != nil {
            return r
        }
    }
    return qs
}

export function (mutable qs: &Qualifiers).go_string() -> string {
    return qs.go_string_inner(0, "")
}

function (qs: &Qualifiers).go_string_inner(indent: integer, field: string) -> string {
    let mutable quals = fmt::sprintf("%*s%s", indent, "", field)
    for q in qs.qualifiers {
        quals += "\n"
        quals += q.go_string_inner(indent + 2, "")
    }
    return quals
}

// Qualifier is a single type qualifier.
export struct Qualifier {
    export name: string,
    export exprs: [AST],
}

function (q: &Qualifier).print(mutable ps: &PrintState) {
    ps.write_string(q.name)
    if q.exprs.length() > 0 {
        ps.start_scope('(')
        let mutable first = true
        for e in q.exprs {
            {
                let (el, ok) = try_as<&ExprList>(e)
                if ok and el.exprs.length() == 0 {
                    continue
                }
            }
            if not first {
                ps.write_string(", ")
            }
            ps.print(e)
            first = false
        }
        ps.end_scope(')')
    }
}

export function (q: &Qualifier).traverse(fn: (AST) -> boolean) {
    if fn(q) {
        for e in q.exprs {
            e.traverse(fn)
        }
    }
}

export function (mutable q: &Qualifier).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(q) {
        return nil
    }
    let mutable exprs = ([AST])::with_length(q.exprs.length())
    let mutable changed = false
    for (i, e) in q.exprs {
        let ec = e.copy(fn, skip)
        if ec == nil {
            exprs[i] = e
        } else {
            exprs[i] = ec
            changed = true
        }
    }
    if not changed {
        return fn(q)
    }
    q = &Qualifier { name: q.name, exprs: exprs }
    {
        let r = fn(q)
        if r != nil {
            return r
        }
    }
    return q
}

export function (mutable q: &Qualifier).go_string() -> string {
    return q.go_string_inner(0, "Qualifier: ")
}

function (q: &Qualifier).go_string_inner(indent: integer, field: string) -> string {
    let mutable qs = fmt::sprintf("%*s%s%s", indent, "", field, q.name)
    if q.exprs.length() > 0 {
        for (i, e) in q.exprs {
            qs += "\n"
            qs += e.go_string_inner(indent + 2, fmt::sprintf("%d: ", i))
        }
    }
    return qs
}

// TypeWithQualifiers is a type with standard qualifiers.
export struct TypeWithQualifiers {
    export base: AST,
    export qualifiers: AST,
}

function (twq: &TypeWithQualifiers).print(mutable ps: &PrintState) {
    ps.inner = ps.inner.appending(twq)
    ps.print(twq.base)
    if ps.inner.length() > 0 {
        ps.write_byte(' ')
        ps.print(twq.qualifiers)
        ps.inner = ps.inner[..<ps.inner.length() - 1]
    }
}

// Print qualifiers as an inner type by just printing the qualifiers.
function (twq: &TypeWithQualifiers).print_inner(mutable ps: &PrintState) {
    ps.write_byte(' ')
    ps.print(twq.qualifiers)
}

export function (twq: &TypeWithQualifiers).traverse(fn: (AST) -> boolean) {
    if fn(twq) {
        twq.base.traverse(fn)
    }
}

export function (mutable twq: &TypeWithQualifiers).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(twq) {
        return nil
    }
    let mutable base = twq.base.copy(fn, skip)
    let mutable quals = twq.qualifiers.copy(fn, skip)
    if base == nil and quals == nil {
        return fn(twq)
    }
    if base == nil {
        base = twq.base
    }
    if quals == nil {
        quals = twq.qualifiers
    }
    twq = &TypeWithQualifiers { base: base, qualifiers: quals }
    {
        let r = fn(twq)
        if r != nil {
            return r
        }
    }
    return twq
}

export function (mutable twq: &TypeWithQualifiers).go_string() -> string {
    return twq.go_string_inner(0, "")
}

function (twq: &TypeWithQualifiers).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sTypeWithQualifiers:\n%s\n%s", indent, "", field, twq.qualifiers.go_string_inner(indent + 2, "Qualifiers: "), twq.base.go_string_inner(indent + 2, "Base: "))
}

// MethodWithQualifiers is a method with qualifiers.
export struct MethodWithQualifiers {
    export method: AST,
    export qualifiers: AST,
    export ref_qualifier: string,
}

function (mwq: &MethodWithQualifiers).print(mutable ps: &PrintState) {
    ps.inner = ps.inner.appending(mwq)
    ps.print(mwq.method)
    if ps.inner.length() > 0 {
        if mwq.qualifiers != nil {
            ps.write_byte(' ')
            ps.print(mwq.qualifiers)
        }
        if mwq.ref_qualifier != "" {
            ps.write_byte(' ')
            ps.write_string(mwq.ref_qualifier)
        }
        ps.inner = ps.inner[..<ps.inner.length() - 1]
    }
}

function (mwq: &MethodWithQualifiers).print_inner(mutable ps: &PrintState) {
    if mwq.qualifiers != nil {
        ps.write_byte(' ')
        ps.print(mwq.qualifiers)
    }
    if mwq.ref_qualifier != "" {
        ps.write_byte(' ')
        ps.write_string(mwq.ref_qualifier)
    }
}

export function (mwq: &MethodWithQualifiers).traverse(fn: (AST) -> boolean) {
    if fn(mwq) {
        mwq.method.traverse(fn)
    }
}

export function (mutable mwq: &MethodWithQualifiers).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(mwq) {
        return nil
    }
    let mutable method = mwq.method.copy(fn, skip)
    let mutable quals: AST = nil
    if mwq.qualifiers != nil {
        quals = mwq.qualifiers.copy(fn, skip)
    }
    if method == nil and quals == nil {
        return fn(mwq)
    }
    if method == nil {
        method = mwq.method
    }
    if quals == nil {
        quals = mwq.qualifiers
    }
    mwq = &MethodWithQualifiers { method: method, qualifiers: quals, ref_qualifier: mwq.ref_qualifier }
    {
        let r = fn(mwq)
        if r != nil {
            return r
        }
    }
    return mwq
}

export function (mutable mwq: &MethodWithQualifiers).go_string() -> string {
    return mwq.go_string_inner(0, "")
}

function (mwq: &MethodWithQualifiers).go_string_inner(indent: integer, field: string) -> string {
    let mutable q: string = ""
    if mwq.qualifiers != nil {
        q += "\n" + mwq.qualifiers.go_string_inner(indent + 2, "Qualifiers: ")
    }
    if mwq.ref_qualifier != "" {
        if q != "" {
            q += "\n"
        }
        q += fmt::sprintf("%*s%s%s", indent + 2, "", "RefQualifier: ", mwq.ref_qualifier)
    }
    return fmt::sprintf("%*s%sMethodWithQualifiers:%s\n%s", indent, "", field, q, mwq.method.go_string_inner(indent + 2, "Method: "))
}

// BuiltinType is a builtin type, like "int".
export struct BuiltinType {
    export name: string,
}

function (bt: &BuiltinType).print(mutable ps: &PrintState) {
    let mutable name = bt.name
    if ps.llvm_style and name == "decltype(nullptr)" {
        name = "std::nullptr_t"
    }
    ps.write_string(name)
}

export function (bt: &BuiltinType).traverse(fn: (AST) -> boolean) {
    fn(bt)
}

export function (bt: &BuiltinType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(bt) {
        return nil
    }
    return fn(bt)
}

export function (mutable bt: &BuiltinType).go_string() -> string {
    return bt.go_string_inner(0, "")
}

function (bt: &BuiltinType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sBuiltinType: %s", indent, "", field, bt.name)
}

function (bt: &BuiltinType).prec() -> Precedence {
    return PREC_PRIMARY
}

// print_base is common print code for types that are printed with a
// simple suffix.
function print_base(mutable ps: &PrintState, qual: AST, base: AST) {
    ps.inner = ps.inner.appending(qual)
    ps.print(base)
    if ps.inner.length() > 0 {
        (assert_as<InnerPrinter>(qual)).print_inner(ps)
        ps.inner = ps.inner[..<ps.inner.length() - 1]
    }
}

// PointerType is a pointer type.
export struct PointerType {
    export base: AST,
}

function (pt: &PointerType).print(ps: &PrintState) {
    print_base(ps, pt, pt.base)
}

function (pt: &PointerType).print_inner(mutable ps: &PrintState) {
    ps.write_string("*")
}

export function (pt: &PointerType).traverse(fn: (AST) -> boolean) {
    if fn(pt) {
        pt.base.traverse(fn)
    }
}

export function (mutable pt: &PointerType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(pt) {
        return nil
    }
    let base = pt.base.copy(fn, skip)
    if base == nil {
        return fn(pt)
    }
    pt = &PointerType { base: base }
    {
        let r = fn(pt)
        if r != nil {
            return r
        }
    }
    return pt
}

export function (mutable pt: &PointerType).go_string() -> string {
    return pt.go_string_inner(0, "")
}

function (pt: &PointerType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sPointerType:\n%s", indent, "", field, pt.base.go_string_inner(indent + 2, ""))
}

// ReferenceType is a reference type.
export struct ReferenceType {
    export base: AST,
}

function (rt: &ReferenceType).print(ps: &PrintState) {
    print_base(ps, rt, rt.base)
}

function (rt: &ReferenceType).print_inner(mutable ps: &PrintState) {
    ps.write_string("&")
}

export function (rt: &ReferenceType).traverse(fn: (AST) -> boolean) {
    if fn(rt) {
        rt.base.traverse(fn)
    }
}

export function (mutable rt: &ReferenceType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(rt) {
        return nil
    }
    let base = rt.base.copy(fn, skip)
    if base == nil {
        return fn(rt)
    }
    rt = &ReferenceType { base: base }
    {
        let r = fn(rt)
        if r != nil {
            return r
        }
    }
    return rt
}

export function (mutable rt: &ReferenceType).go_string() -> string {
    return rt.go_string_inner(0, "")
}

function (rt: &ReferenceType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sReferenceType:\n%s", indent, "", field, rt.base.go_string_inner(indent + 2, ""))
}

// RvalueReferenceType is an rvalue reference type.
export struct RvalueReferenceType {
    export base: AST,
}

function (rt: &RvalueReferenceType).print(ps: &PrintState) {
    print_base(ps, rt, rt.base)
}

function (rt: &RvalueReferenceType).print_inner(mutable ps: &PrintState) {
    ps.write_string("&&")
}

export function (rt: &RvalueReferenceType).traverse(fn: (AST) -> boolean) {
    if fn(rt) {
        rt.base.traverse(fn)
    }
}

export function (mutable rt: &RvalueReferenceType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(rt) {
        return nil
    }
    let base = rt.base.copy(fn, skip)
    if base == nil {
        return fn(rt)
    }
    rt = &RvalueReferenceType { base: base }
    {
        let r = fn(rt)
        if r != nil {
            return r
        }
    }
    return rt
}

export function (mutable rt: &RvalueReferenceType).go_string() -> string {
    return rt.go_string_inner(0, "")
}

function (rt: &RvalueReferenceType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sRvalueReferenceType:\n%s", indent, "", field, rt.base.go_string_inner(indent + 2, ""))
}

// ComplexType is a complex type.
export struct ComplexType {
    export base: AST,
}

function (ct: &ComplexType).print(ps: &PrintState) {
    print_base(ps, ct, ct.base)
}

function (ct: &ComplexType).print_inner(mutable ps: &PrintState) {
    ps.write_string(" _Complex")
}

export function (ct: &ComplexType).traverse(fn: (AST) -> boolean) {
    if fn(ct) {
        ct.base.traverse(fn)
    }
}

export function (mutable ct: &ComplexType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(ct) {
        return nil
    }
    let base = ct.base.copy(fn, skip)
    if base == nil {
        return fn(ct)
    }
    ct = &ComplexType { base: base }
    {
        let r = fn(ct)
        if r != nil {
            return r
        }
    }
    return ct
}

export function (mutable ct: &ComplexType).go_string() -> string {
    return ct.go_string_inner(0, "")
}

function (ct: &ComplexType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sComplexType:\n%s", indent, "", field, ct.base.go_string_inner(indent + 2, ""))
}

// ImaginaryType is an imaginary type.
export struct ImaginaryType {
    export base: AST,
}

function (it: &ImaginaryType).print(ps: &PrintState) {
    print_base(ps, it, it.base)
}

function (it: &ImaginaryType).print_inner(mutable ps: &PrintState) {
    ps.write_string(" _Imaginary")
}

export function (it: &ImaginaryType).traverse(fn: (AST) -> boolean) {
    if fn(it) {
        it.base.traverse(fn)
    }
}

export function (mutable it: &ImaginaryType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(it) {
        return nil
    }
    let base = it.base.copy(fn, skip)
    if base == nil {
        return fn(it)
    }
    it = &ImaginaryType { base: base }
    {
        let r = fn(it)
        if r != nil {
            return r
        }
    }
    return it
}

export function (mutable it: &ImaginaryType).go_string() -> string {
    return it.go_string_inner(0, "")
}

function (it: &ImaginaryType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sImaginaryType:\n%s", indent, "", field, it.base.go_string_inner(indent + 2, ""))
}

// SuffixType is an type with an arbitrary suffix.
export struct SuffixType {
    export base: AST,
    export suffix: string,
}

function (st: &SuffixType).print(ps: &PrintState) {
    print_base(ps, st, st.base)
}

function (st: &SuffixType).print_inner(mutable ps: &PrintState) {
    ps.write_byte(' ')
    ps.write_string(st.suffix)
}

export function (st: &SuffixType).traverse(fn: (AST) -> boolean) {
    if fn(st) {
        st.base.traverse(fn)
    }
}

export function (mutable st: &SuffixType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(st) {
        return nil
    }
    let base = st.base.copy(fn, skip)
    if base == nil {
        return fn(st)
    }
    st = &SuffixType { base: base, suffix: st.suffix }
    {
        let r = fn(st)
        if r != nil {
            return r
        }
    }
    return st
}

export function (mutable st: &SuffixType).go_string() -> string {
    return st.go_string_inner(0, "")
}

function (st: &SuffixType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sSuffixType: %s\n%s", indent, "", field, st.suffix, st.base.go_string_inner(indent + 2, "Base: "))
}

// TransformedType is a builtin type with a template argument.
export struct TransformedType {
    export name: string,
    export base: AST,
}

function (tt: &TransformedType).print(mutable ps: &PrintState) {
    ps.write_string(tt.name)
    ps.start_scope('(')
    ps.print(tt.base)
    ps.end_scope(')')
}

export function (tt: &TransformedType).traverse(fn: (AST) -> boolean) {
    if fn(tt) {
        tt.base.traverse(fn)
    }
}

export function (mutable tt: &TransformedType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(tt) {
        return nil
    }
    let base = tt.base.copy(fn, skip)
    if base == nil {
        return fn(tt)
    }
    tt = &TransformedType { name: tt.name, base: base }
    {
        let r = fn(tt)
        if r != nil {
            return r
        }
    }
    return tt
}

export function (mutable tt: &TransformedType).go_string() -> string {
    return tt.go_string_inner(0, "")
}

function (tt: &TransformedType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sTransformedType: %s\n%s", indent, "", field, tt.name, tt.base.go_string_inner(indent + 2, "Base: "))
}

// VendorQualifier is a type qualified by a vendor-specific qualifier.
export struct VendorQualifier {
    export qualifier: AST,
    export type: AST,
}

function (mutable vq: &VendorQualifier).print(mutable ps: &PrintState) {
    if ps.llvm_style {
        ps.print(vq.type)
        vq.print_inner(ps)
    } else {
        ps.inner = ps.inner.appending(vq)
        ps.print(vq.type)
        if ps.inner.length() > 0 {
            ps.print_one_inner(nil)
        }
    }
}

function (vq: &VendorQualifier).print_inner(mutable ps: &PrintState) {
    ps.write_byte(' ')
    ps.print(vq.qualifier)
}

export function (vq: &VendorQualifier).traverse(fn: (AST) -> boolean) {
    if fn(vq) {
        vq.qualifier.traverse(fn)
        vq.type.traverse(fn)
    }
}

export function (mutable vq: &VendorQualifier).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(vq) {
        return nil
    }
    let mutable qualifier = vq.qualifier.copy(fn, skip)
    let mutable typ = vq.type.copy(fn, skip)
    if qualifier == nil and typ == nil {
        return fn(vq)
    }
    if qualifier == nil {
        qualifier = vq.qualifier
    }
    if typ == nil {
        typ = vq.type
    }
    vq = &VendorQualifier { qualifier: qualifier, type: vq.type }
    {
        let r = fn(vq)
        if r != nil {
            return r
        }
    }
    return vq
}

export function (mutable vq: &VendorQualifier).go_string() -> string {
    return vq.go_string_inner(0, "")
}

function (vq: &VendorQualifier).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sVendorQualifier:\n%s\n%s", indent, "", field, vq.qualifier.go_string_inner(indent + 2, "Qualifier: "), vq.type.go_string_inner(indent + 2, "Type: "))
}

// ArrayType is an array type.
export struct ArrayType {
    export dimension: AST,
    export element: AST,
}

function (mutable at: &ArrayType).print(mutable ps: &PrintState) {
    ps.inner = ps.inner.appending(at)
    ps.print(at.element)
    {
        let ln = ps.inner.length()
        if ln > 0 {
            ps.inner = ps.inner[..<ln - 1]
            at.print_dimension(ps)
        }
    }
}

function (mutable at: &ArrayType).print_inner(ps: &PrintState) {
    at.print_dimension(ps)
}

// Print the array dimension.
function (at: &ArrayType).print_dimension(mutable ps: &PrintState) {
    let mutable space = " "
    while ps.inner.length() > 0 {
        let mutable in = ps.inner[ps.inner.length() - 1]
        {
            let (twq, ok) = try_as<&TypeWithQualifiers>(in)
            if ok {
                in = twq.base
            }
        }
        {
            let (_, ok) = try_as<&ArrayType>(in)
            if ok {
                if in == ps.inner[ps.inner.length() - 1] {
                    space = ""
                }
                ps.print_one_inner(nil)
            } else {
                ps.write_byte(' ')
                ps.start_scope('(')
                ps.print_inner(false)
                ps.end_scope(')')
            }
        }
    }
    ps.write_string(space)
    ps.write_byte('[')
    ps.print(at.dimension)
    ps.write_byte(']')
}

export function (at: &ArrayType).traverse(fn: (AST) -> boolean) {
    if fn(at) {
        at.dimension.traverse(fn)
        at.element.traverse(fn)
    }
}

export function (mutable at: &ArrayType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(at) {
        return nil
    }
    let mutable dimension = at.dimension.copy(fn, skip)
    let mutable element = at.element.copy(fn, skip)
    if dimension == nil and element == nil {
        return fn(at)
    }
    if dimension == nil {
        dimension = at.dimension
    }
    if element == nil {
        element = at.element
    }
    at = &ArrayType { dimension: dimension, element: element }
    {
        let r = fn(at)
        if r != nil {
            return r
        }
    }
    return at
}

export function (mutable at: &ArrayType).go_string() -> string {
    return at.go_string_inner(0, "")
}

function (at: &ArrayType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sArrayType:\n%s\n%s", indent, "", field, at.dimension.go_string_inner(indent + 2, "Dimension: "), at.element.go_string_inner(indent + 2, "Element: "))
}

// FunctionType is a function type.
export struct FunctionType {
    export return: AST,
    export args: [AST],
    export for_local_name: boolean,
}

function (mutable ft: &FunctionType).print(mutable ps: &PrintState) {
    let mutable ret_type = ft.return
    if ft.for_local_name and (not ps.enclosing_params or not ps.llvm_style) {
        ret_type = nil
    }
    if ret_type != nil {
        ps.inner = ps.inner.appending(ft)
        ps.print(ret_type)
        if ps.inner.length() == 0 {
            return
        }
        ps.inner = ps.inner[..<ps.inner.length() - 1]
        ps.write_byte(' ')
    }
    ft.print_args(ps)
}

function (mutable ft: &FunctionType).print_inner(ps: &PrintState) {
    ft.print_args(ps)
}

// FunctionType.print_args prints the arguments of a function type.  It looks at the
// inner types for spacing.
function (ft: &FunctionType).print_args(mutable ps: &PrintState) {
    let mutable paren = false
    let mutable space = false
    {
        let mutable i = ps.inner.length() - 1
        while i >= 0 {
            when ps.inner[i] is {
                &PointerType | &ReferenceType | &RvalueReferenceType => {
                    paren = true
                }
                &TypeWithQualifiers | &ComplexType | &ImaginaryType | &PtrMem => {
                    space = true
                    paren = true
                }
            }
            if paren {
                break
            }
            i -= 1
        }
    }
    if paren {
        if not space and (ps.last != '(' and ps.last != '*') {
            space = true
        }
        if space and ps.last != ' ' {
            ps.write_byte(' ')
        }
        ps.start_scope('(')
    }
    let save = ps.print_inner(true)
    if paren {
        ps.end_scope(')')
    }
    ps.start_scope('(')
    if not ft.for_local_name or ps.enclosing_params {
        let mutable first = true
        for a in ft.args {
            if ps.is_empty(a) {
                continue
            }
            if not first {
                ps.write_string(", ")
            }
            ps.print(a)
            first = false
        }
    }
    ps.end_scope(')')
    ps.inner = save
    ps.print_inner(false)
}

export function (ft: &FunctionType).traverse(fn: (AST) -> boolean) {
    if fn(ft) {
        if ft.return != nil {
            ft.return.traverse(fn)
        }
        for a in ft.args {
            a.traverse(fn)
        }
    }
}

export function (mutable ft: &FunctionType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(ft) {
        return nil
    }
    let mutable changed = false
    let mutable ret: AST = nil
    if ft.return != nil {
        ret = ft.return.copy(fn, skip)
        if ret == nil {
            ret = ft.return
        } else {
            changed = true
        }
    }
    let mutable args = ([AST])::with_length(ft.args.length())
    for (i, a) in ft.args {
        let ac = a.copy(fn, skip)
        if ac == nil {
            args[i] = a
        } else {
            args[i] = ac
            changed = true
        }
    }
    if not changed {
        return fn(ft)
    }
    ft = &FunctionType { return: ret, args: args, for_local_name: ft.for_local_name }
    {
        let r = fn(ft)
        if r != nil {
            return r
        }
    }
    return ft
}

export function (mutable ft: &FunctionType).go_string() -> string {
    return ft.go_string_inner(0, "")
}

function (ft: &FunctionType).go_string_inner(indent: integer, field: string) -> string {
    let mutable for_local_name: string = ""
    if ft.for_local_name {
        for_local_name = " ForLocalName: true"
    }
    let mutable r: string = ""
    if ft.return == nil {
        r = fmt::sprintf("%*sReturn: nil", indent + 2, "")
    } else {
        r = ft.return.go_string_inner(indent + 2, "Return: ")
    }
    let mutable args: string = ""
    if ft.args.length() == 0 {
        args = fmt::sprintf("%*sArgs: nil", indent + 2, "")
    } else {
        args = fmt::sprintf("%*sArgs:", indent + 2, "")
        for (i, a) in ft.args {
            args += "\n"
            args += a.go_string_inner(indent + 4, fmt::sprintf("%d: ", i))
        }
    }
    return fmt::sprintf("%*s%sFunctionType:%s\n%s\n%s", indent, "", field, for_local_name, r, args)
}

// FunctionParam is a parameter of a function, used for last-specified
// return type in a closure.
export struct FunctionParam {
    export index: integer,
}

function (fp: &FunctionParam).print(mutable ps: &PrintState) {
    if fp.index == 0 {
        ps.write_string("this")
    } else if ps.llvm_style {
        if fp.index == 1 {
            ps.write_string("fp")
        } else {
            fmt::fprintf(&ps.buf, "fp%d", fp.index - 2)
        }
    } else {
        fmt::fprintf(&ps.buf, "{parm#%d}", fp.index)
    }
}

export function (fp: &FunctionParam).traverse(fn: (AST) -> boolean) {
    fn(fp)
}

export function (fp: &FunctionParam).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(fp) {
        return nil
    }
    return fn(fp)
}

export function (mutable fp: &FunctionParam).go_string() -> string {
    return fp.go_string_inner(0, "")
}

function (fp: &FunctionParam).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sFunctionParam: %d", indent, "", field, fp.index)
}

function (fp: &FunctionParam).prec() -> Precedence {
    return PREC_PRIMARY
}

// PtrMem is a pointer-to-member expression.
export struct PtrMem {
    export class: AST,
    export member: AST,
}

function (pm: &PtrMem).print(mutable ps: &PrintState) {
    ps.inner = ps.inner.appending(pm)
    ps.print(pm.member)
    if ps.inner.length() > 0 {
        ps.print_one_inner(nil)
    }
}

function (pm: &PtrMem).print_inner(mutable ps: &PrintState) {
    if ps.last != '(' {
        ps.write_byte(' ')
    }
    ps.print(pm.class)
    ps.write_string("::*")
}

export function (pm: &PtrMem).traverse(fn: (AST) -> boolean) {
    if fn(pm) {
        pm.class.traverse(fn)
        pm.member.traverse(fn)
    }
}

export function (mutable pm: &PtrMem).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(pm) {
        return nil
    }
    let mutable class_val = pm.class.copy(fn, skip)
    let mutable member = pm.member.copy(fn, skip)
    if class_val == nil and member == nil {
        return fn(pm)
    }
    if class_val == nil {
        class_val = pm.class
    }
    if member == nil {
        member = pm.member
    }
    pm = &PtrMem { class: class_val, member: member }
    {
        let r = fn(pm)
        if r != nil {
            return r
        }
    }
    return pm
}

export function (mutable pm: &PtrMem).go_string() -> string {
    return pm.go_string_inner(0, "")
}

function (pm: &PtrMem).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sPtrMem:\n%s\n%s", indent, "", field, pm.class.go_string_inner(indent + 2, "Class: "), pm.member.go_string_inner(indent + 2, "Member: "))
}

// FixedType is a fixed numeric type of unknown size.
export struct FixedType {
    export base: AST,
    export accum: boolean,
    export sat: boolean,
}

function (ft: &FixedType).print(mutable ps: &PrintState) {
    if ft.sat {
        ps.write_string("_Sat ")
    }
    {
        let (bt, ok) = try_as<&BuiltinType>(ft.base)
        if ok and bt.name == "int" {
        } else {
            ps.print(ft.base)
            ps.write_byte(' ')
        }
    }
    if ft.accum {
        ps.write_string("_Accum")
    } else {
        ps.write_string("_Fract")
    }
}

export function (ft: &FixedType).traverse(fn: (AST) -> boolean) {
    if fn(ft) {
        ft.base.traverse(fn)
    }
}

export function (mutable ft: &FixedType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(ft) {
        return nil
    }
    let base = ft.base.copy(fn, skip)
    if base == nil {
        return fn(ft)
    }
    ft = &FixedType { base: base, accum: ft.accum, sat: ft.sat }
    {
        let r = fn(ft)
        if r != nil {
            return r
        }
    }
    return ft
}

export function (mutable ft: &FixedType).go_string() -> string {
    return ft.go_string_inner(0, "")
}

function (ft: &FixedType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sFixedType: Accum: %t; Sat: %t\n%s", indent, "", field, ft.accum, ft.sat, ft.base.go_string_inner(indent + 2, "Base: "))
}

// BinaryFP is a binary floating-point type.
export struct BinaryFP {
    export bits: integer,
}

function (bfp: &BinaryFP).print(mutable ps: &PrintState) {
    fmt::fprintf(&ps.buf, "_Float%d", bfp.bits)
}

export function (bfp: &BinaryFP).traverse(fn: (AST) -> boolean) {
    fn(bfp)
}

export function (bfp: &BinaryFP).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(bfp) {
        return nil
    }
    return fn(bfp)
}

export function (mutable bfp: &BinaryFP).go_string() -> string {
    return bfp.go_string_inner(0, "")
}

function (bfp: &BinaryFP).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sBinaryFP: %d", indent, "", field, bfp.bits)
}

// BitIntType is the C++23 _BitInt(N) type.
export struct BitIntType {
    export size: AST,
    export signed: boolean,
}

function (bt: &BitIntType).print(mutable ps: &PrintState) {
    if not bt.signed {
        ps.write_string("unsigned ")
    }
    ps.write_string("_BitInt")
    ps.start_scope('(')
    ps.print(bt.size)
    ps.end_scope(')')
}

export function (bt: &BitIntType).traverse(fn: (AST) -> boolean) {
    if fn(bt) {
        bt.size.traverse(fn)
    }
}

export function (mutable bt: &BitIntType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(bt) {
        return nil
    }
    let size = bt.size.copy(fn, skip)
    if size == nil {
        return fn(bt)
    }
    bt = &BitIntType { size: size, signed: bt.signed }
    {
        let r = fn(bt)
        if r != nil {
            return r
        }
    }
    return bt
}

export function (mutable bt: &BitIntType).go_string() -> string {
    return bt.go_string_inner(0, "")
}

function (bt: &BitIntType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sBitIntType: Signed: %t\n%s", indent, "", field, bt.signed, bt.size.go_string_inner(indent + 2, "Size: "))
}

// VectorType is a vector type.
export struct VectorType {
    export dimension: AST,
    export base: AST,
}

function (vt: &VectorType).print(mutable ps: &PrintState) {
    ps.inner = ps.inner.appending(vt)
    ps.print(vt.base)
    if ps.inner.length() > 0 {
        ps.print_one_inner(nil)
    }
}

function (vt: &VectorType).print_inner(mutable ps: &PrintState) {
    let mutable end = ')' as byte
    if ps.llvm_style {
        ps.write_string(" vector[")
        end = ']'
    } else {
        ps.write_string(" __vector(")
    }
    ps.print(vt.dimension)
    ps.write_byte(end)
}

export function (vt: &VectorType).traverse(fn: (AST) -> boolean) {
    if fn(vt) {
        vt.dimension.traverse(fn)
        vt.base.traverse(fn)
    }
}

export function (mutable vt: &VectorType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(vt) {
        return nil
    }
    let mutable dimension = vt.dimension.copy(fn, skip)
    let mutable base = vt.base.copy(fn, skip)
    if dimension == nil and base == nil {
        return fn(vt)
    }
    if dimension == nil {
        dimension = vt.dimension
    }
    if base == nil {
        base = vt.base
    }
    vt = &VectorType { dimension: dimension, base: base }
    {
        let r = fn(vt)
        if r != nil {
            return r
        }
    }
    return vt
}

export function (mutable vt: &VectorType).go_string() -> string {
    return vt.go_string_inner(0, "")
}

function (vt: &VectorType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sVectorType:\n%s\n%s", indent, "", field, vt.dimension.go_string_inner(indent + 2, "Dimension: "), vt.base.go_string_inner(indent + 2, "Base: "))
}

// ElaboratedType is an elaborated struct/union/enum type.
export struct ElaboratedType {
    export kind: string,
    export type: AST,
}

function (et: &ElaboratedType).print(mutable ps: &PrintState) {
    ps.write_string(et.kind)
    ps.write_string(" ")
    et.type.print(ps)
}

export function (et: &ElaboratedType).traverse(fn: (AST) -> boolean) {
    if fn(et) {
        et.type.traverse(fn)
    }
}

export function (mutable et: &ElaboratedType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(et) {
        return nil
    }
    let typ = et.type.copy(fn, skip)
    if typ == nil {
        return fn(et)
    }
    et = &ElaboratedType { kind: et.kind, type: typ }
    {
        let r = fn(et)
        if r != nil {
            return r
        }
    }
    return et
}

export function (mutable et: &ElaboratedType).go_string() -> string {
    return et.go_string_inner(0, "")
}

function (et: &ElaboratedType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sElaboratedtype: Kind: %s\n%s", indent, "", field, et.kind, et.type.go_string_inner(indent + 2, "Expr: "))
}

// Decltype is the decltype operator.
export struct Decltype {
    export expr: AST,
}

function (dt: &Decltype).print(mutable ps: &PrintState) {
    ps.write_string("decltype")
    if not ps.llvm_style {
        ps.write_string(" ")
    }
    ps.start_scope('(')
    ps.print(dt.expr)
    ps.end_scope(')')
}

export function (dt: &Decltype).traverse(fn: (AST) -> boolean) {
    if fn(dt) {
        dt.expr.traverse(fn)
    }
}

export function (mutable dt: &Decltype).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(dt) {
        return nil
    }
    let expr = dt.expr.copy(fn, skip)
    if expr == nil {
        return fn(dt)
    }
    dt = &Decltype { expr: expr }
    {
        let r = fn(dt)
        if r != nil {
            return r
        }
    }
    return dt
}

export function (mutable dt: &Decltype).go_string() -> string {
    return dt.go_string_inner(0, "")
}

function (dt: &Decltype).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sDecltype:\n%s", indent, "", field, dt.expr.go_string_inner(indent + 2, "Expr: "))
}

// Operator is an operator.
export struct Operator {
    export name: string,
    precedence: Precedence,
}

function (op: &Operator).print(mutable ps: &PrintState) {
    ps.write_string("operator")
    if is_lower(op.name[0]) {
        ps.write_byte(' ')
    }
    let mutable n = op.name
    n = strings::trim_suffix(n, " ")
    ps.write_string(n)
}

export function (op: &Operator).traverse(fn: (AST) -> boolean) {
    fn(op)
}

export function (op: &Operator).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(op) {
        return nil
    }
    return fn(op)
}

export function (mutable op: &Operator).go_string() -> string {
    return op.go_string_inner(0, "")
}

function (op: &Operator).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sOperator: %s", indent, "", field, op.name)
}

function (op: &Operator).prec() -> Precedence {
    return op.precedence
}

// Constructor is a constructor.
export struct Constructor {
    export name: AST,
    export base: AST,
}

function (c: &Constructor).print(mutable ps: &PrintState) {
    ps.print(c.name)
}

export function (c: &Constructor).traverse(fn: (AST) -> boolean) {
    if fn(c) {
        c.name.traverse(fn)
        if c.base != nil {
            c.base.traverse(fn)
        }
    }
}

export function (mutable c: &Constructor).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(c) {
        return nil
    }
    let mutable name = c.name.copy(fn, skip)
    let mutable base: AST = nil
    if c.base != nil {
        base = c.base.copy(fn, skip)
    }
    if name == nil and base == nil {
        return fn(c)
    }
    if name == nil {
        name = c.name
    }
    if base == nil {
        base = c.base
    }
    c = &Constructor { name: name, base: base }
    {
        let r = fn(c)
        if r != nil {
            return r
        }
    }
    return c
}

export function (mutable c: &Constructor).go_string() -> string {
    return c.go_string_inner(0, "")
}

function (c: &Constructor).go_string_inner(indent: integer, field: string) -> string {
    let mutable sb = strings::Builder {}
    fmt::fprintf(&sb, "%*s%sConstructor:\n", indent, "", field)
    if c.base != nil {
        fmt::fprintf(&sb, "%s\n", c.base.go_string_inner(indent + 2, "Base: "))
    }
    fmt::fprintf(&sb, "%s", c.name.go_string_inner(indent + 2, "Name: "))
    return sb.string()
}

// Destructor is a destructor.
export struct Destructor {
    export name: AST,
}

function (d: &Destructor).print(mutable ps: &PrintState) {
    ps.write_byte('~')
    ps.print(d.name)
}

export function (d: &Destructor).traverse(fn: (AST) -> boolean) {
    if fn(d) {
        d.name.traverse(fn)
    }
}

export function (mutable d: &Destructor).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(d) {
        return nil
    }
    let name = d.name.copy(fn, skip)
    if name == nil {
        return fn(d)
    }
    d = &Destructor { name: name }
    {
        let r = fn(d)
        if r != nil {
            return r
        }
    }
    return d
}

export function (mutable d: &Destructor).go_string() -> string {
    return d.go_string_inner(0, "")
}

function (d: &Destructor).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sDestructor:\n%s", indent, "", field, d.name.go_string_inner(indent + 2, "Name: "))
}

// GlobalCDtor is a global constructor or destructor.
export struct GlobalCDtor {
    export ctor: boolean,
    export key: AST,
}

function (gcd: &GlobalCDtor).print(mutable ps: &PrintState) {
    ps.write_string("global ")
    if gcd.ctor {
        ps.write_string("constructors")
    } else {
        ps.write_string("destructors")
    }
    ps.write_string(" keyed to ")
    ps.print(gcd.key)
}

export function (gcd: &GlobalCDtor).traverse(fn: (AST) -> boolean) {
    if fn(gcd) {
        gcd.key.traverse(fn)
    }
}

export function (mutable gcd: &GlobalCDtor).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(gcd) {
        return nil
    }
    let key = gcd.key.copy(fn, skip)
    if key == nil {
        return fn(gcd)
    }
    gcd = &GlobalCDtor { ctor: gcd.ctor, key: key }
    {
        let r = fn(gcd)
        if r != nil {
            return r
        }
    }
    return gcd
}

export function (mutable gcd: &GlobalCDtor).go_string() -> string {
    return gcd.go_string_inner(0, "")
}

function (gcd: &GlobalCDtor).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sGlobalCDtor: Ctor: %t\n%s", indent, "", field, gcd.ctor, gcd.key.go_string_inner(indent + 2, "Key: "))
}

// TaggedName is a name with an ABI tag.
export struct TaggedName {
    export name: AST,
    export tag: AST,
}

function (t: &TaggedName).print(mutable ps: &PrintState) {
    ps.print(t.name)
    ps.write_string("[abi:")
    ps.print(t.tag)
    ps.write_byte(']')
}

export function (t: &TaggedName).traverse(fn: (AST) -> boolean) {
    if fn(t) {
        t.name.traverse(fn)
        t.tag.traverse(fn)
    }
}

export function (mutable t: &TaggedName).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(t) {
        return nil
    }
    let mutable name = t.name.copy(fn, skip)
    let mutable tag = t.tag.copy(fn, skip)
    if name == nil and tag == nil {
        return fn(t)
    }
    if name == nil {
        name = t.name
    }
    if tag == nil {
        tag = t.tag
    }
    t = &TaggedName { name: name, tag: tag }
    {
        let r = fn(t)
        if r != nil {
            return r
        }
    }
    return t
}

export function (mutable t: &TaggedName).go_string() -> string {
    return t.go_string_inner(0, "")
}

function (t: &TaggedName).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sTaggedName:\n%s\n%s", indent, "", field, t.name.go_string_inner(indent + 2, "Name: "), t.tag.go_string_inner(indent + 2, "Tag: "))
}

// PackExpansion is a pack expansion.  The Pack field may be nil.
export struct PackExpansion {
    export base: AST,
    export pack: &ArgumentPack,
}

function (pe: &PackExpansion).print(mutable ps: &PrintState) {
    if pe.pack == nil {
        if ps.llvm_style {
            ps.print(pe.base)
        } else {
            parenthesize(ps, pe.base)
            ps.write_string("...")
        }
    } else {
        ps.print(pe.base)
    }
}

export function (pe: &PackExpansion).traverse(fn: (AST) -> boolean) {
    if fn(pe) {
        pe.base.traverse(fn)
    }
}

export function (mutable pe: &PackExpansion).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(pe) {
        return nil
    }
    let base = pe.base.copy(fn, skip)
    if base == nil {
        return fn(pe)
    }
    pe = &PackExpansion { base: base, pack: pe.pack }
    {
        let r = fn(pe)
        if r != nil {
            return r
        }
    }
    return pe
}

export function (mutable pe: &PackExpansion).go_string() -> string {
    return pe.go_string_inner(0, "")
}

function (pe: &PackExpansion).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sPackExpansion: Pack: %p\n%s", indent, "", field, pe.pack, pe.base.go_string_inner(indent + 2, "Base: "))
}

// ArgumentPack is an argument pack.
export struct ArgumentPack {
    export args: [AST],
}

function (ap: &ArgumentPack).print(mutable ps: &PrintState) {
    for (i, a) in ap.args {
        if i > 0 {
            ps.write_string(", ")
        }
        ps.print(a)
    }
}

export function (ap: &ArgumentPack).traverse(fn: (AST) -> boolean) {
    if fn(ap) {
        for a in ap.args {
            a.traverse(fn)
        }
    }
}

export function (mutable ap: &ArgumentPack).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(ap) {
        return nil
    }
    let mutable args = ([AST])::with_length(ap.args.length())
    let mutable changed = false
    for (i, a) in ap.args {
        let ac = a.copy(fn, skip)
        if ac == nil {
            args[i] = a
        } else {
            args[i] = ac
            changed = true
        }
    }
    if not changed {
        return fn(ap)
    }
    ap = &ArgumentPack { args: args }
    {
        let r = fn(ap)
        if r != nil {
            return r
        }
    }
    return ap
}

export function (mutable ap: &ArgumentPack).go_string() -> string {
    return ap.go_string_inner(0, "")
}

function (ap: &ArgumentPack).go_string_inner(indent: integer, field: string) -> string {
    if ap.args.length() == 0 {
        return fmt::sprintf("%*s%sArgumentPack: nil", indent, "", field)
    }
    let mutable s = fmt::sprintf("%*s%sArgumentPack:", indent, "", field)
    for (i, a) in ap.args {
        s += "\n"
        s += a.go_string_inner(indent + 2, fmt::sprintf("%d: ", i))
    }
    return s
}

// SizeofPack is the sizeof operator applied to an argument pack.
export struct SizeofPack {
    export pack: &ArgumentPack,
}

function (sp: &SizeofPack).print(mutable ps: &PrintState) {
    if ps.llvm_style {
        ps.write_string("sizeof...")
        ps.start_scope('(')
        ps.print(sp.pack)
        ps.end_scope(')')
    } else {
        ps.write_string(fmt::sprintf("%d", sp.pack.args.length()))
    }
}

export function (sp: &SizeofPack).traverse(fn: (AST) -> boolean) {
    fn(sp)
}

export function (mutable sp: &SizeofPack).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(sp) {
        return nil
    }
    sp = &SizeofPack { pack: sp.pack }
    {
        let r = fn(sp)
        if r != nil {
            return r
        }
    }
    return sp
}

export function (mutable sp: &SizeofPack).go_string() -> string {
    return sp.go_string_inner(0, "")
}

function (sp: &SizeofPack).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sSizeofPack: Pack: %p", indent, "", field, sp.pack)
}

// SizeofArgs is the size of a captured template parameter pack from
// an alias template.
export struct SizeofArgs {
    export args: [AST],
}

function (sa: &SizeofArgs).print(mutable ps: &PrintState) {
    let mutable c = 0
    for a in sa.args {
        {
            let (ap, ok) = try_as<&ArgumentPack>(a)
            if ok {
                c += ap.args.length()
            } else {
                {
                    let (el, ok) = try_as<&ExprList>(a)
                    if ok {
                        c += el.exprs.length()
                    } else {
                        c += 1
                    }
                }
            }
        }
    }
    ps.write_string(fmt::sprintf("%d", c))
}

export function (sa: &SizeofArgs).traverse(fn: (AST) -> boolean) {
    if fn(sa) {
        for a in sa.args {
            a.traverse(fn)
        }
    }
}

export function (mutable sa: &SizeofArgs).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(sa) {
        return nil
    }
    let mutable changed = false
    let mutable args = ([AST])::with_length(sa.args.length())
    for (i, a) in sa.args {
        let ac = a.copy(fn, skip)
        if ac == nil {
            args[i] = a
        } else {
            args[i] = ac
            changed = true
        }
    }
    if not changed {
        return fn(sa)
    }
    sa = &SizeofArgs { args: args }
    {
        let r = fn(sa)
        if r != nil {
            return r
        }
    }
    return sa
}

export function (mutable sa: &SizeofArgs).go_string() -> string {
    return sa.go_string_inner(0, "")
}

function (sa: &SizeofArgs).go_string_inner(indent: integer, field: string) -> string {
    let mutable args: string = ""
    if sa.args.length() == 0 {
        args = fmt::sprintf("%*sArgs: nil", indent + 2, "")
    } else {
        args = fmt::sprintf("%*sArgs:", indent + 2, "")
        for (i, a) in sa.args {
            args += "\n"
            args += a.go_string_inner(indent + 4, fmt::sprintf("%d: ", i))
        }
    }
    return fmt::sprintf("%*s%sSizeofArgs:\n%s", indent, "", field, args)
}

// TemplateParamName is the name of a template parameter that the
// demangler introduced for a lambda that has explicit template
// parameters.  This is a prefix with an index.
export struct TemplateParamName {
    export prefix: string,
    export index: integer,
}

function (tpn: &TemplateParamName).print(mutable ps: &PrintState) {
    ps.write_string(tpn.prefix)
    if tpn.index > 0 {
        ps.write_string(fmt::sprintf("%d", tpn.index - 1))
    }
}

export function (tpn: &TemplateParamName).traverse(fn: (AST) -> boolean) {
    fn(tpn)
}

export function (tpn: &TemplateParamName).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(tpn) {
        return nil
    }
    return fn(tpn)
}

export function (mutable tpn: &TemplateParamName).go_string() -> string {
    return tpn.go_string_inner(0, "")
}

function (tpn: &TemplateParamName).go_string_inner(indent: integer, field: string) -> string {
    let mutable name = tpn.prefix
    if tpn.index > 0 {
        name += fmt::sprintf("%d", tpn.index - 1)
    }
    return fmt::sprintf("%*s%sTemplateParamName: %s", indent, "", field, name)
}

// TypeTemplateParam is a type template parameter that appears in a
// lambda with explicit template parameters.
export struct TypeTemplateParam {
    export name: AST,
}

function (ttp: &TypeTemplateParam).print(mutable ps: &PrintState) {
    ps.write_string("typename ")
    ps.print_inner(false)
    ps.print(ttp.name)
}

export function (ttp: &TypeTemplateParam).traverse(fn: (AST) -> boolean) {
    if fn(ttp) {
        ttp.name.traverse(fn)
    }
}

export function (mutable ttp: &TypeTemplateParam).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(ttp) {
        return nil
    }
    let name = ttp.name.copy(fn, skip)
    if name == nil {
        return fn(ttp)
    }
    ttp = &TypeTemplateParam { name: name }
    {
        let r = fn(ttp)
        if r != nil {
            return r
        }
    }
    return ttp
}

export function (mutable ttp: &TypeTemplateParam).go_string() -> string {
    return ttp.go_string_inner(0, "")
}

function (ttp: &TypeTemplateParam).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sTypeTemplateParam:\n%s", indent, "", field, ttp.name.go_string_inner(indent + 2, "Name"))
}

// NonTypeTemplateParam is a non-type template parameter that appears
// in a lambda with explicit template parameters.
export struct NonTypeTemplateParam {
    export name: AST,
    export type: AST,
}

function (nttp: &NonTypeTemplateParam).print(mutable ps: &PrintState) {
    ps.inner = ps.inner.appending(nttp)
    ps.print(nttp.type)
    if ps.inner.length() > 0 {
        ps.write_byte(' ')
        ps.print(nttp.name)
        ps.inner = ps.inner[..<ps.inner.length() - 1]
    }
}

function (nttp: &NonTypeTemplateParam).print_inner(mutable ps: &PrintState) {
    ps.print(nttp.name)
}

export function (nttp: &NonTypeTemplateParam).traverse(fn: (AST) -> boolean) {
    if fn(nttp) {
        nttp.name.traverse(fn)
        nttp.type.traverse(fn)
    }
}

export function (mutable nttp: &NonTypeTemplateParam).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(nttp) {
        return nil
    }
    let mutable name = nttp.name.copy(fn, skip)
    let mutable typ = nttp.type.copy(fn, skip)
    if name == nil and typ == nil {
        return fn(nttp)
    }
    if name == nil {
        name = nttp.name
    }
    if typ == nil {
        typ = nttp.type
    }
    nttp = &NonTypeTemplateParam { name: name, type: typ }
    {
        let r = fn(nttp)
        if r != nil {
            return r
        }
    }
    return nttp
}

export function (mutable nttp: &NonTypeTemplateParam).go_string() -> string {
    return nttp.go_string_inner(0, "")
}

function (nttp: &NonTypeTemplateParam).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sNonTypeTemplateParam:\n%s\n%s", indent, "", field, nttp.name.go_string_inner(indent + 2, "Name: "), nttp.type.go_string_inner(indent + 2, "Type: "))
}

// TemplateTemplateParam is a template template parameter that appears
// in a lambda with explicit template parameters.
export struct TemplateTemplateParam {
    export name: AST,
    export params: [AST],
    export constraint: AST,
}

function (ttp: &TemplateTemplateParam).print(mutable ps: &PrintState) {
    let scopes = ps.scopes
    ps.scopes = 0
    ps.write_string("template<")
    ps.print_list(ttp.params, nil)
    ps.write_string("> typename ")
    ps.scopes = scopes
    ps.print(ttp.name)
    if ttp.constraint != nil {
        ps.write_string(" requires ")
        ps.print(ttp.constraint)
    }
}

export function (ttp: &TemplateTemplateParam).traverse(fn: (AST) -> boolean) {
    if fn(ttp) {
        ttp.name.traverse(fn)
        for param in ttp.params {
            param.traverse(fn)
        }
        if ttp.constraint != nil {
            ttp.constraint.traverse(fn)
        }
    }
}

export function (mutable ttp: &TemplateTemplateParam).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(ttp) {
        return nil
    }
    let mutable changed = false
    let mutable name = ttp.name.copy(fn, skip)
    if name == nil {
        name = ttp.name
    } else {
        changed = true
    }
    let mutable params = ([AST])::with_length(ttp.params.length())
    for (i, p) in ttp.params {
        let pc = p.copy(fn, skip)
        if pc == nil {
            params[i] = p
        } else {
            params[i] = pc
            changed = true
        }
    }
    let mutable constraint: AST = nil
    if ttp.constraint != nil {
        constraint = ttp.constraint.copy(fn, skip)
        if constraint == nil {
            constraint = ttp.constraint
        } else {
            changed = true
        }
    }
    if not changed {
        return fn(ttp)
    }
    ttp = &TemplateTemplateParam { name: name, params: params, constraint: constraint }
    {
        let r = fn(ttp)
        if r != nil {
            return r
        }
    }
    return ttp
}

export function (mutable ttp: &TemplateTemplateParam).go_string() -> string {
    return ttp.go_string_inner(0, "")
}

function (ttp: &TemplateTemplateParam).go_string_inner(indent: integer, field: string) -> string {
    let mutable params = strings::Builder {}
    fmt::fprintf(&params, "%*sParams:", indent + 2, "")
    for (i, p) in ttp.params {
        params.write_byte('\n')
        params.write_string(p.go_string_inner(indent + 4, fmt::sprintf("%d: ", i)))
    }
    let mutable constraint: string = ""
    if ttp.constraint == nil {
        constraint = fmt::sprintf("%*sConstraint: nil", indent + 2, "")
    } else {
        constraint = ttp.constraint.go_string_inner(indent + 2, "Constraint: ")
    }
    return fmt::sprintf("%*s%sTemplateTemplateParam:\n%s\n%s\n%s", indent, "", field, ttp.name.go_string_inner(indent + 2, "Name: "), params.string(), constraint)
}

// ConstrainedTypeTemplateParam is a constrained template type
// parameter declaration.
export struct ConstrainedTypeTemplateParam {
    export name: AST,
    export constraint: AST,
}

function (cttp: &ConstrainedTypeTemplateParam).print(mutable ps: &PrintState) {
    ps.inner = ps.inner.appending(cttp)
    ps.print(cttp.constraint)
    if ps.inner.length() > 0 {
        ps.write_byte(' ')
        ps.print(cttp.name)
        ps.inner = ps.inner[..<ps.inner.length() - 1]
    }
}

function (cttp: &ConstrainedTypeTemplateParam).print_inner(mutable ps: &PrintState) {
    ps.print(cttp.name)
}

export function (cttp: &ConstrainedTypeTemplateParam).traverse(fn: (AST) -> boolean) {
    if fn(cttp) {
        cttp.name.traverse(fn)
        cttp.constraint.traverse(fn)
    }
}

export function (mutable cttp: &ConstrainedTypeTemplateParam).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(cttp) {
        return nil
    }
    let mutable name = cttp.name.copy(fn, skip)
    let mutable constraint = cttp.constraint.copy(fn, skip)
    if name == nil and constraint == nil {
        return fn(cttp)
    }
    if name == nil {
        name = cttp.name
    }
    if constraint == nil {
        constraint = cttp.constraint
    }
    cttp = &ConstrainedTypeTemplateParam { name: name, constraint: constraint }
    {
        let r = fn(cttp)
        if r != nil {
            return r
        }
    }
    return cttp
}

export function (mutable cttp: &ConstrainedTypeTemplateParam).go_string() -> string {
    return cttp.go_string_inner(0, "")
}

function (cttp: &ConstrainedTypeTemplateParam).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sConstrainedTypeTemplateParam\n%s\n%s", indent, "", field, cttp.name.go_string_inner(indent + 2, "Name: "), cttp.constraint.go_string_inner(indent + 2, "Constraint: "))
}

// TemplateParamPack is a template parameter pack that appears in a
// lambda with explicit template parameters.
export struct TemplateParamPack {
    export param: AST,
}

function (tpp: &TemplateParamPack).print(mutable ps: &PrintState) {
    let hold_inner = ps.inner
    defer function() {
        ps.inner = hold_inner
    }()
    ps.inner = [tpp]
    {
        let (nttp, ok) = try_as<&NonTypeTemplateParam>(tpp.param)
        if ok {
            ps.print(nttp.type)
        } else {
            ps.print(tpp.param)
        }
    }
    if ps.inner.length() > 0 {
        ps.write_string("...")
    }
}

function (tpp: &TemplateParamPack).print_inner(mutable ps: &PrintState) {
    ps.write_string("...")
    {
        let (nttp, ok) = try_as<&NonTypeTemplateParam>(tpp.param)
        if ok {
            ps.print(nttp.name)
        }
    }
}

export function (tpp: &TemplateParamPack).traverse(fn: (AST) -> boolean) {
    if fn(tpp) {
        tpp.param.traverse(fn)
    }
}

export function (mutable tpp: &TemplateParamPack).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(tpp) {
        return nil
    }
    let param = tpp.param.copy(fn, skip)
    if param == nil {
        return fn(tpp)
    }
    tpp = &TemplateParamPack { param: param }
    {
        let r = fn(tpp)
        if r != nil {
            return r
        }
    }
    return tpp
}

export function (mutable tpp: &TemplateParamPack).go_string() -> string {
    return tpp.go_string_inner(0, "")
}

function (tpp: &TemplateParamPack).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sTemplateParamPack:\n%s", indent, "", field, tpp.param.go_string_inner(indent + 2, "Param: "))
}

// Cast is a type cast.
export struct Cast {
    export to: AST,
}

function (c: &Cast).print(mutable ps: &PrintState) {
    ps.write_string("operator ")
    ps.print(c.to)
}

export function (c: &Cast).traverse(fn: (AST) -> boolean) {
    if fn(c) {
        c.to.traverse(fn)
    }
}

export function (mutable c: &Cast).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(c) {
        return nil
    }
    let to = c.to.copy(fn, skip)
    if to == nil {
        return fn(c)
    }
    c = &Cast { to: to }
    {
        let r = fn(c)
        if r != nil {
            return r
        }
    }
    return c
}

export function (mutable c: &Cast).go_string() -> string {
    return c.go_string_inner(0, "")
}

function (c: &Cast).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sCast\n%s", indent, "", field, c.to.go_string_inner(indent + 2, "To: "))
}

function (c: &Cast).prec() -> Precedence {
    return PREC_CAST
}

// The parenthesize function prints the string for val, wrapped in
// parentheses if necessary.
function parenthesize(mutable ps: &PrintState, val: AST) {
    let mutable paren = false
    when val is {
        &Name | &InitializerList => {
        }
        &FunctionParam => {
            if ps.llvm_style {
                paren = true
            }
        }
        &Qualified as v => {
            if v.local_name {
                paren = true
            }
        }
        _ => {
            paren = true
        }
    }
    if paren {
        ps.start_scope('(')
    }
    ps.print(val)
    if paren {
        ps.end_scope(')')
    }
}

// Nullary is an operator in an expression with no arguments, such as
// throw.
export struct Nullary {
    export op: AST,
}

function (n: &Nullary).print(mutable ps: &PrintState) {
    {
        let (op, ok) = try_as<&Operator>(n.op)
        if ok {
            ps.write_string(op.name)
        } else {
            ps.print(n.op)
        }
    }
}

export function (n: &Nullary).traverse(fn: (AST) -> boolean) {
    if fn(n) {
        n.op.traverse(fn)
    }
}

export function (mutable n: &Nullary).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(n) {
        return nil
    }
    let op = n.op.copy(fn, skip)
    if op == nil {
        return fn(n)
    }
    n = &Nullary { op: op }
    {
        let r = fn(n)
        if r != nil {
            return r
        }
    }
    return n
}

export function (mutable n: &Nullary).go_string() -> string {
    return n.go_string_inner(0, "")
}

function (n: &Nullary).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sNullary:\n%s", indent, "", field, n.op.go_string_inner(indent + 2, "Op: "))
}

// Unary is a unary operation in an expression.
export struct Unary {
    export op: AST,
    export expr: AST,
    export suffix: boolean,
    export sizeof_type: boolean,
}

function (u: &Unary).print(mutable ps: &PrintState) {
    let (op, _) = try_as<&Operator>(u.op)
    let mutable expr = u.expr
    if not ps.llvm_style {
        if op != nil and op.name == "&" {
            {
                let (t, ok) = try_as<&Typed>(expr)
                if ok {
                    {
                        let (_, ok) = try_as<&FunctionType>(t.type)
                        if ok {
                            expr = t.name
                        }
                    }
                }
            }
        }
    }
    if u.suffix {
        if ps.llvm_style {
            let mutable want_parens = true
            let mutable op_prec = PREC_UNARY
            if op != nil {
                op_prec = op.precedence
            }
            {
                let (p, ok) = try_as<HasPrec>(expr)
                if ok {
                    if p.prec() < op_prec {
                        want_parens = false
                    }
                }
            }
            if want_parens {
                ps.start_scope('(')
            }
            ps.print(expr)
            if want_parens {
                ps.end_scope(')')
            }
        } else {
            parenthesize(ps, expr)
        }
    }
    if op != nil {
        ps.write_string(op.name)
        if ps.llvm_style and op.name == "noexcept" {
            ps.write_byte(' ')
        }
    } else {
        {
            let (c, ok) = try_as<&Cast>(u.op)
            if ok {
                ps.start_scope('(')
                ps.print(c.to)
                ps.end_scope(')')
            } else {
                ps.print(u.op)
            }
        }
    }
    if not u.suffix {
        let is_delete = op != nil and (op.name == "delete " or op.name == "delete[] ")
        if op != nil and op.name == "::" {
            ps.print(expr)
        } else if u.sizeof_type {
            ps.start_scope('(')
            ps.print(expr)
            ps.end_scope(')')
        } else if op != nil and op.name == "__alignof__" {
            ps.start_scope('(')
            ps.print(expr)
            ps.end_scope(')')
        } else if ps.llvm_style {
            let mutable want_parens: boolean = false
            when {
                op == nil => {
                    want_parens = true
                }
                op.name == "operator\"\" " => {
                    want_parens = false
                }
                op.name == "&" => {
                    want_parens = false
                }
                is_delete => {
                    want_parens = false
                }
                op.name == "alignof " => {
                    want_parens = true
                }
                op.name == "sizeof " => {
                    want_parens = true
                }
                op.name == "typeid " => {
                    want_parens = true
                }
                _ => {
                    want_parens = true
                    {
                        let (p, ok) = try_as<HasPrec>(expr)
                        if ok {
                            if p.prec() < op.precedence {
                                want_parens = false
                            }
                        }
                    }
                }
            }
            if want_parens {
                ps.start_scope('(')
            }
            ps.print(expr)
            if want_parens {
                ps.end_scope(')')
            }
        } else {
            parenthesize(ps, expr)
        }
    }
}

export function (u: &Unary).traverse(fn: (AST) -> boolean) {
    if fn(u) {
        u.op.traverse(fn)
        u.expr.traverse(fn)
    }
}

export function (mutable u: &Unary).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(u) {
        return nil
    }
    let mutable op = u.op.copy(fn, skip)
    let mutable expr = u.expr.copy(fn, skip)
    if op == nil and expr == nil {
        return fn(u)
    }
    if op == nil {
        op = u.op
    }
    if expr == nil {
        expr = u.expr
    }
    u = &Unary { op: op, expr: expr, suffix: u.suffix, sizeof_type: u.sizeof_type }
    {
        let r = fn(u)
        if r != nil {
            return r
        }
    }
    return u
}

export function (mutable u: &Unary).go_string() -> string {
    return u.go_string_inner(0, "")
}

function (u: &Unary).go_string_inner(indent: integer, field: string) -> string {
    let mutable s: string = ""
    if u.suffix {
        s = " Suffix: true"
    }
    if u.sizeof_type {
        s += " SizeofType: true"
    }
    return fmt::sprintf("%*s%sUnary:%s\n%s\n%s", indent, "", field, s, u.op.go_string_inner(indent + 2, "Op: "), u.expr.go_string_inner(indent + 2, "Expr: "))
}

function (u: &Unary).prec() -> Precedence {
    {
        let (p, ok) = try_as<HasPrec>(u.op)
        if ok {
            return p.prec()
        }
    }
    return PREC_DEFAULT
}

// is_designated_initializer reports whether x is a designated
// initializer.
function is_designated_initializer(x: AST) -> boolean {
    when x is {
        &Binary as x => {
            {
                let (op, ok) = try_as<&Operator>(x.op)
                if ok {
                    if op.name == "]=" {
                        return true
                    }
                    if op.name != "=" {
                        return false
                    }
                    {
                        let (_, ok) = try_as<&Literal>(x.left)
                        if ok {
                            return false
                        }
                    }
                    return true
                }
            }
        }
        &Trinary as x => {
            {
                let (op, ok) = try_as<&Operator>(x.op)
                if ok {
                    return op.name == "[...]="
                }
            }
        }
    }
    return false
}

// Binary is a binary operation in an expression.
export struct Binary {
    export op: AST,
    export left: AST,
    export right: AST,
}

function (mutable b: &Binary).print(mutable ps: &PrintState) {
    let (op, _) = try_as<&Operator>(b.op)
    if op != nil and strings::contains(op.name, "cast") {
        ps.write_string(op.name)
        let scopes = ps.scopes
        ps.scopes = 0
        ps.write_byte('<')
        ps.print(b.left)
        ps.write_string(">")
        ps.scopes = scopes
        ps.start_scope('(')
        ps.print(b.right)
        ps.end_scope(')')
        return
    }
    if is_designated_initializer(b) {
        if op.name == "=" {
            ps.write_byte('.')
        } else {
            ps.write_byte('[')
        }
        ps.print(b.left)
        if op.name == "]=" {
            ps.write_byte(']')
        }
        if is_designated_initializer(b.right) {
            ps.print(b.right)
        } else {
            if ps.llvm_style {
                ps.write_string(" = ")
                ps.print(b.right)
            } else {
                ps.write_byte('=')
                parenthesize(ps, b.right)
            }
        }
        return
    }
    let mutable needs_outer_paren = op != nil and (op.name == ">" or op.name == ">>")
    if ps.llvm_style and ps.scopes > 0 {
        needs_outer_paren = false
    }
    if needs_outer_paren {
        ps.start_scope('(')
    }
    let mutable left = b.left
    let mutable skip_parens = false
    let mutable add_spaces = ps.llvm_style
    if ps.llvm_style and op != nil {
        when op.name is {
            "." | "->" | "->*" => {
                add_spaces = false
            }
        }
    }
    if op != nil and op.name == "()" {
        {
            let (ty, ok) = try_as<&Typed>(b.left)
            if ok {
                {
                    let (ft, ok) = try_as<&FunctionType>(ty.type)
                    if ok {
                        if ft.return == nil {
                            left = ty.name
                        } else {
                            skip_parens = true
                        }
                    } else {
                        left = ty.name
                    }
                }
            }
        }
        if ps.llvm_style {
            skip_parens = true
        }
    }
    if skip_parens {
        ps.print(left)
    } else if ps.llvm_style {
        let mutable prec = PREC_PRIMARY
        {
            let (p, ok) = try_as<HasPrec>(left)
            if ok {
                prec = p.prec()
            }
        }
        let mutable needs_paren = false
        if prec > b.prec() {
            needs_paren = true
        }
        if needs_paren {
            ps.start_scope('(')
        }
        ps.print(left)
        if needs_paren {
            ps.end_scope(')')
        }
    } else {
        parenthesize(ps, left)
    }
    if op != nil and op.name == "[]" {
        ps.write_byte('[')
        ps.print(b.right)
        ps.write_byte(']')
        return
    }
    if op != nil {
        if op.name != "()" {
            if add_spaces and op.name != "," {
                ps.write_byte(' ')
            }
            ps.write_string(op.name)
            if add_spaces {
                ps.write_byte(' ')
            }
        }
    } else {
        ps.print(b.op)
    }
    if ps.llvm_style {
        let mutable prec = PREC_PRIMARY
        {
            let (p, ok) = try_as<HasPrec>(b.right)
            if ok {
                prec = p.prec()
            }
        }
        let mutable needs_paren = false
        if prec >= b.prec() {
            needs_paren = true
        }
        if needs_paren {
            ps.start_scope('(')
        }
        ps.print(b.right)
        if needs_paren {
            ps.end_scope(')')
        }
    } else {
        parenthesize(ps, b.right)
    }
    if needs_outer_paren {
        ps.end_scope(')')
    }
}

export function (b: &Binary).traverse(fn: (AST) -> boolean) {
    if fn(b) {
        b.op.traverse(fn)
        b.left.traverse(fn)
        b.right.traverse(fn)
    }
}

export function (mutable b: &Binary).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(b) {
        return nil
    }
    let mutable op = b.op.copy(fn, skip)
    let mutable left = b.left.copy(fn, skip)
    let mutable right = b.right.copy(fn, skip)
    if op == nil and left == nil and right == nil {
        return fn(b)
    }
    if op == nil {
        op = b.op
    }
    if left == nil {
        left = b.left
    }
    if right == nil {
        right = b.right
    }
    b = &Binary { op: op, left: left, right: right }
    {
        let r = fn(b)
        if r != nil {
            return r
        }
    }
    return b
}

export function (mutable b: &Binary).go_string() -> string {
    return b.go_string_inner(0, "")
}

function (b: &Binary).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sBinary:\n%s\n%s\n%s", indent, "", field, b.op.go_string_inner(indent + 2, "Op: "), b.left.go_string_inner(indent + 2, "Left: "), b.right.go_string_inner(indent + 2, "Right: "))
}

function (b: &Binary).prec() -> Precedence {
    {
        let (p, ok) = try_as<HasPrec>(b.op)
        if ok {
            return p.prec()
        }
    }
    return PREC_DEFAULT
}

// Trinary is the ?: trinary operation in an expression.
export struct Trinary {
    export op: AST,
    export first: AST,
    export second: AST,
    export third: AST,
}

function (t: &Trinary).print(mutable ps: &PrintState) {
    if is_designated_initializer(t) {
        ps.write_byte('[')
        ps.print(t.first)
        ps.write_string(" ... ")
        ps.print(t.second)
        ps.write_byte(']')
        if is_designated_initializer(t.third) {
            ps.print(t.third)
        } else {
            if ps.llvm_style {
                ps.write_string(" = ")
                ps.print(t.third)
            } else {
                ps.write_byte('=')
                parenthesize(ps, t.third)
            }
        }
        return
    }
    if ps.llvm_style {
        let mutable want_parens = true
        let mutable op_prec = PREC_PRIMARY
        {
            let (op, ok) = try_as<&Operator>(t.op)
            if ok {
                op_prec = op.precedence
            }
        }
        {
            let (p, ok) = try_as<HasPrec>(t.first)
            if ok {
                if p.prec() < op_prec {
                    want_parens = false
                }
            }
        }
        if want_parens {
            ps.start_scope('(')
        }
        ps.print(t.first)
        if want_parens {
            ps.end_scope(')')
        }
    } else {
        parenthesize(ps, t.first)
    }
    if ps.llvm_style {
        ps.write_string(" ? ")
    } else {
        ps.write_byte('?')
    }
    if ps.llvm_style {
        let mutable want_parens = true
        {
            let (p, ok) = try_as<HasPrec>(t.second)
            if ok {
                if p.prec() < PREC_DEFAULT {
                    want_parens = false
                }
            }
        }
        if want_parens {
            ps.start_scope('(')
        }
        ps.print(t.second)
        if want_parens {
            ps.end_scope(')')
        }
    } else {
        parenthesize(ps, t.second)
    }
    ps.write_string(" : ")
    if ps.llvm_style {
        let mutable want_parens = true
        {
            let (p, ok) = try_as<HasPrec>(t.third)
            if ok {
                if p.prec() < PREC_ASSIGN {
                    want_parens = false
                }
            }
        }
        if want_parens {
            ps.start_scope('(')
        }
        ps.print(t.third)
        if want_parens {
            ps.end_scope(')')
        }
    } else {
        parenthesize(ps, t.third)
    }
}

export function (t: &Trinary).traverse(fn: (AST) -> boolean) {
    if fn(t) {
        t.op.traverse(fn)
        t.first.traverse(fn)
        t.second.traverse(fn)
        t.third.traverse(fn)
    }
}

export function (mutable t: &Trinary).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(t) {
        return nil
    }
    let mutable op = t.op.copy(fn, skip)
    let mutable first = t.first.copy(fn, skip)
    let mutable second = t.second.copy(fn, skip)
    let mutable third = t.third.copy(fn, skip)
    if op == nil and first == nil and second == nil and third == nil {
        return fn(t)
    }
    if op == nil {
        op = t.op
    }
    if first == nil {
        first = t.first
    }
    if second == nil {
        second = t.second
    }
    if third == nil {
        third = t.third
    }
    t = &Trinary { op: op, first: first, second: second, third: third }
    {
        let r = fn(t)
        if r != nil {
            return r
        }
    }
    return t
}

export function (mutable t: &Trinary).go_string() -> string {
    return t.go_string_inner(0, "")
}

function (t: &Trinary).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sTrinary:\n%s\n%s\n%s\n%s", indent, "", field, t.op.go_string_inner(indent + 2, "Op: "), t.first.go_string_inner(indent + 2, "First: "), t.second.go_string_inner(indent + 2, "Second: "), t.third.go_string_inner(indent + 2, "Third: "))
}

// Fold is a C++17 fold-expression.  Arg2 is nil for a unary operator.
export struct Fold {
    export left: boolean,
    export op: AST,
    export arg1: AST,
    export arg2: AST,
}

function (f: &Fold).print(mutable ps: &PrintState) {
    let (op, _) = try_as<&Operator>(f.op)
    let print_op = function() {
        if op != nil {
            if ps.llvm_style {
                ps.write_byte(' ')
            }
            ps.write_string(op.name)
            if ps.llvm_style {
                ps.write_byte(' ')
            }
        } else {
            ps.print(f.op)
        }
    }
    let fold_parenthesize = function(a: AST) {
        if ps.llvm_style {
            let mutable prec = PREC_DEFAULT
            {
                let (p, ok) = try_as<HasPrec>(a)
                if ok {
                    prec = p.prec()
                }
            }
            let mutable needs_paren = false
            if prec > PREC_CAST {
                needs_paren = true
            }
            if needs_paren {
                ps.start_scope('(')
            }
            ps.print(a)
            if needs_paren {
                ps.end_scope(')')
            }
        } else {
            parenthesize(ps, a)
        }
    }
    if f.arg2 == nil {
        if f.left {
            ps.start_scope('(')
            ps.write_string("...")
            print_op()
            fold_parenthesize(f.arg1)
            ps.end_scope(')')
        } else {
            ps.start_scope('(')
            fold_parenthesize(f.arg1)
            print_op()
            ps.write_string("...")
            ps.end_scope(')')
        }
    } else {
        ps.start_scope('(')
        fold_parenthesize(f.arg1)
        print_op()
        ps.write_string("...")
        print_op()
        fold_parenthesize(f.arg2)
        ps.end_scope(')')
    }
}

export function (f: &Fold).traverse(fn: (AST) -> boolean) {
    if fn(f) {
        f.op.traverse(fn)
        f.arg1.traverse(fn)
        if f.arg2 != nil {
            f.arg2.traverse(fn)
        }
    }
}

export function (mutable f: &Fold).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(f) {
        return nil
    }
    let mutable op = f.op.copy(fn, skip)
    let mutable arg1 = f.arg1.copy(fn, skip)
    let mutable arg2: AST = nil
    if f.arg2 != nil {
        arg2 = f.arg2.copy(fn, skip)
    }
    if op == nil and arg1 == nil and arg2 == nil {
        return fn(f)
    }
    if op == nil {
        op = f.op
    }
    if arg1 == nil {
        arg1 = f.arg1
    }
    if arg2 == nil {
        arg2 = f.arg2
    }
    f = &Fold { left: f.left, op: op, arg1: arg1, arg2: arg2 }
    {
        let r = fn(f)
        if r != nil {
            return r
        }
    }
    return f
}

export function (mutable f: &Fold).go_string() -> string {
    return f.go_string_inner(0, "")
}

function (f: &Fold).go_string_inner(indent: integer, field: string) -> string {
    if f.arg2 == nil {
        return fmt::sprintf("%*s%sFold: Left: %t\n%s\n%s", indent, "", field, f.left, f.op.go_string_inner(indent + 2, "Op: "), f.arg1.go_string_inner(indent + 2, "Arg1: "))
    } else {
        return fmt::sprintf("%*s%sFold: Left: %t\n%s\n%s\n%s", indent, "", field, f.left, f.op.go_string_inner(indent + 2, "Op: "), f.arg1.go_string_inner(indent + 2, "Arg1: "), f.arg2.go_string_inner(indent + 2, "Arg2: "))
    }
}

// Subobject is a a reference to an offset in an expression.  This is
// used for C++20 manglings of class types used as the type of
// non-type template arguments.
// See https://github.com/itanium-cxx-abi/cxx-abi/issues/47.
export struct Subobject {
    export type: AST,
    export sub_expr: AST,
    export offset: integer,
    export selectors: [integer],
    export past_end: boolean,
}

function (so: &Subobject).print(mutable ps: &PrintState) {
    ps.print(so.sub_expr)
    ps.write_string(".<")
    ps.print(so.type)
    ps.write_string(fmt::sprintf(" at offset %d>", so.offset))
}

export function (so: &Subobject).traverse(fn: (AST) -> boolean) {
    if fn(so) {
        so.type.traverse(fn)
        so.sub_expr.traverse(fn)
    }
}

export function (mutable so: &Subobject).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(so) {
        return nil
    }
    let mutable typ = so.type.copy(fn, skip)
    let mutable sub_expr = so.sub_expr.copy(fn, skip)
    if typ == nil and sub_expr == nil {
        return nil
    }
    if typ == nil {
        typ = so.type
    }
    if sub_expr == nil {
        sub_expr = so.sub_expr
    }
    so = &Subobject { type: typ, sub_expr: sub_expr, offset: so.offset, selectors: so.selectors, past_end: so.past_end }
    {
        let r = fn(so)
        if r != nil {
            return r
        }
    }
    return so
}

export function (mutable so: &Subobject).go_string() -> string {
    return so.go_string_inner(0, "")
}

function (so: &Subobject).go_string_inner(indent: integer, field: string) -> string {
    let mutable selectors: string = ""
    for s in so.selectors {
        selectors += fmt::sprintf(" %d", s)
    }
    return fmt::sprintf("%*s%sSubobject:\n%s\n%s\n%*sOffset: %d\n%*sSelectors:%s\n%*sPastEnd: %t", indent, "", field, so.type.go_string_inner(indent + 2, "Type: "), so.sub_expr.go_string_inner(indent + 2, "SubExpr: "), indent + 2, "", so.offset, indent + 2, "", selectors, indent + 2, "", so.past_end)
}

// PtrMemCast is a conversion of an expression to a pointer-to-member
// type.  This is used for C++20 manglings of class types used as the
// type of non-type template arguments.
// See https://github.com/itanium-cxx-abi/cxx-abi/issues/47.
export struct PtrMemCast {
    export type: AST,
    export expr: AST,
    export offset: integer,
}

function (pmc: &PtrMemCast).print(mutable ps: &PrintState) {
    ps.start_scope('(')
    ps.print(pmc.type)
    ps.write_string(")(")
    ps.print(pmc.expr)
    ps.end_scope(')')
}

export function (pmc: &PtrMemCast).traverse(fn: (AST) -> boolean) {
    if fn(pmc) {
        pmc.type.traverse(fn)
        pmc.expr.traverse(fn)
    }
}

export function (mutable pmc: &PtrMemCast).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(pmc) {
        return nil
    }
    let mutable typ = pmc.type.copy(fn, skip)
    let mutable expr = pmc.expr.copy(fn, skip)
    if typ == nil and expr == nil {
        return nil
    }
    if typ == nil {
        typ = pmc.type
    }
    if expr == nil {
        expr = pmc.expr
    }
    pmc = &PtrMemCast { type: typ, expr: expr, offset: pmc.offset }
    {
        let r = fn(pmc)
        if r != nil {
            return r
        }
    }
    return pmc
}

export function (mutable pmc: &PtrMemCast).go_string() -> string {
    return pmc.go_string_inner(0, "")
}

function (pmc: &PtrMemCast).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sPtrMemCast:\n%s\n%s\n%*sOffset: %d", indent, "", field, pmc.type.go_string_inner(indent + 2, "Type: "), pmc.expr.go_string_inner(indent + 2, "Expr: "), indent + 2, "", pmc.offset)
}

// New is a use of operator new in an expression.
export struct New {
    export op: AST,
    export place: AST,
    export type: AST,
    export init: AST,
}

function (n: &New).print(mutable ps: &PrintState) {
    if not ps.llvm_style {
        ps.write_string("new ")
    } else {
        let (op, _) = try_as<&Operator>(n.op)
        if op != nil {
            ps.write_string(op.name)
            if n.place == nil {
                ps.write_byte(' ')
            }
        } else {
            ps.print(n.op)
        }
    }
    if n.place != nil {
        parenthesize(ps, n.place)
        ps.write_byte(' ')
    }
    ps.print(n.type)
    if n.init != nil {
        parenthesize(ps, n.init)
    }
}

export function (n: &New).traverse(fn: (AST) -> boolean) {
    if fn(n) {
        n.op.traverse(fn)
        if n.place != nil {
            n.place.traverse(fn)
        }
        n.type.traverse(fn)
        if n.init != nil {
            n.init.traverse(fn)
        }
    }
}

export function (mutable n: &New).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(n) {
        return nil
    }
    let mutable op = n.op.copy(fn, skip)
    let mutable place: AST = nil
    if n.place != nil {
        place = n.place.copy(fn, skip)
    }
    let mutable typ = n.type.copy(fn, skip)
    let mutable ini: AST = nil
    if n.init != nil {
        ini = n.init.copy(fn, skip)
    }
    if op == nil and place == nil and typ == nil and ini == nil {
        return fn(n)
    }
    if op == nil {
        op = n.op
    }
    if place == nil {
        place = n.place
    }
    if typ == nil {
        typ = n.type
    }
    if ini == nil {
        ini = n.init
    }
    n = &New { op: op, place: place, type: typ, init: ini }
    {
        let r = fn(n)
        if r != nil {
            return r
        }
    }
    return n
}

export function (mutable n: &New).go_string() -> string {
    return n.go_string_inner(0, "")
}

function (n: &New).go_string_inner(indent: integer, field: string) -> string {
    let mutable place: string = ""
    if n.place == nil {
        place = fmt::sprintf("%*sPlace: nil", indent, "")
    } else {
        place = n.place.go_string_inner(indent + 2, "Place: ")
    }
    let mutable ini: string = ""
    if n.init == nil {
        ini = fmt::sprintf("%*sInit: nil", indent, "")
    } else {
        ini = n.init.go_string_inner(indent + 2, "Init: ")
    }
    return fmt::sprintf("%*s%sNew:\n%s\n%s\n%s\n%s", indent, "", field, n.op.go_string_inner(indent + 2, "Op: "), place, n.type.go_string_inner(indent + 2, "Type: "), ini)
}

// Literal is a literal in an expression.
export struct Literal {
    export type: AST,
    export val: string,
    export neg: boolean,
}

// Suffixes to use for constants of the given integer type.
let builtin_type_suffix: {string: string} = {
    "int": "",
    "unsigned int": "u",
    "long": "l",
    "unsigned long": "ul",
    "long long": "ll",
    "unsigned long long": "ull",
}

// Builtin float types.
let builtin_type_float: {string: boolean} = { "double": true, "long double": true, "float": true, "__float128": true, "half": true }

function (l: &Literal).print(mutable ps: &PrintState) {
    let mutable is_float = false
    {
        let (b, ok) = try_as<&BuiltinType>(l.type)
        if ok {
            {
                let (suffix, ok) = builtin_type_suffix[b.name]
                if ok {
                    if l.neg {
                        ps.write_byte('-')
                    }
                    ps.write_string(l.val)
                    ps.write_string(suffix)
                    return
                } else if b.name == "bool" and not l.neg {
                    when l.val is {
                        "0" => {
                            ps.write_string("false")
                            return
                        }
                        "1" => {
                            ps.write_string("true")
                            return
                        }
                    }
                } else if b.name == "decltype(nullptr)" and (l.val == "" or l.val == "0") {
                    if ps.llvm_style {
                        ps.write_string("nullptr")
                    } else {
                        ps.print(l.type)
                    }
                    return
                } else {
                    is_float = builtin_type_float[b.name]
                }
            }
        }
    }
    ps.start_scope('(')
    ps.print(l.type)
    ps.end_scope(')')
    if is_float {
        ps.write_byte('[')
    }
    if l.neg {
        ps.write_byte('-')
    }
    ps.write_string(l.val)
    if is_float {
        ps.write_byte(']')
    }
}

export function (l: &Literal).traverse(fn: (AST) -> boolean) {
    if fn(l) {
        l.type.traverse(fn)
    }
}

export function (mutable l: &Literal).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(l) {
        return nil
    }
    let typ = l.type.copy(fn, skip)
    if typ == nil {
        return fn(l)
    }
    l = &Literal { type: typ, val: l.val, neg: l.neg }
    {
        let r = fn(l)
        if r != nil {
            return r
        }
    }
    return l
}

export function (mutable l: &Literal).go_string() -> string {
    return l.go_string_inner(0, "")
}

function (l: &Literal).go_string_inner(indent: integer, field: string) -> string {
    let mutable neg: string = ""
    if l.neg {
        neg = " Neg: true"
    }
    return fmt::sprintf("%*s%sLiteral:%s\n%s\n%*sVal: %s", indent, "", field, neg, l.type.go_string_inner(indent + 2, "Type: "), indent + 2, "", l.val)
}

function (l: &Literal).prec() -> Precedence {
    return PREC_PRIMARY
}

// StringLiteral is a string literal.
export struct StringLiteral {
    export type: AST,
}

function (sl: &StringLiteral).print(mutable ps: &PrintState) {
    ps.write_string("\"<")
    sl.type.print(ps)
    ps.write_string(">\"")
}

export function (sl: &StringLiteral).traverse(fn: (AST) -> boolean) {
    if fn(sl) {
        sl.type.traverse(fn)
    }
}

export function (mutable sl: &StringLiteral).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(sl) {
        return nil
    }
    let typ = sl.type.copy(fn, skip)
    if typ == nil {
        return fn(sl)
    }
    sl = &StringLiteral { type: typ }
    {
        let r = fn(sl)
        if r != nil {
            return r
        }
    }
    return sl
}

export function (mutable sl: &StringLiteral).go_string() -> string {
    return sl.go_string_inner(0, "")
}

function (sl: &StringLiteral).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sStringLiteral:\n%s", indent, "", field, sl.type.go_string_inner(indent + 2, ""))
}

// LambdaExpr is a literal that is a lambda expression.
export struct LambdaExpr {
    export type: AST,
}

function (le: &LambdaExpr).print(mutable ps: &PrintState) {
    ps.write_string("[]")
    {
        let (mutable cl, ok) = try_as<&Closure>(le.type)
        if ok {
            cl.print_types(ps)
        }
    }
    ps.write_string("{...}")
}

export function (le: &LambdaExpr).traverse(fn: (AST) -> boolean) {
    if fn(le) {
        le.type.traverse(fn)
    }
}

export function (mutable le: &LambdaExpr).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(le) {
        return nil
    }
    let typ = le.type.copy(fn, skip)
    if typ == nil {
        return fn(le)
    }
    le = &LambdaExpr { type: typ }
    {
        let r = fn(le)
        if r != nil {
            return r
        }
    }
    return le
}

export function (mutable le: &LambdaExpr).go_string() -> string {
    return le.go_string_inner(0, "")
}

function (le: &LambdaExpr).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sLambdaExpr:\n%s", indent, "", field, le.type.go_string_inner(indent + 2, ""))
}

// ExprList is a list of expressions, typically arguments to a
// function call in an expression.
export struct ExprList {
    export exprs: [AST],
}

function (el: &ExprList).print(mutable ps: &PrintState) {
    ps.print_list(el.exprs, nil)
}

export function (el: &ExprList).traverse(fn: (AST) -> boolean) {
    if fn(el) {
        for e in el.exprs {
            e.traverse(fn)
        }
    }
}

export function (mutable el: &ExprList).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(el) {
        return nil
    }
    let mutable exprs = ([AST])::with_length(el.exprs.length())
    let mutable changed = false
    for (i, e) in el.exprs {
        let ec = e.copy(fn, skip)
        if ec == nil {
            exprs[i] = e
        } else {
            exprs[i] = ec
            changed = true
        }
    }
    if not changed {
        return fn(el)
    }
    el = &ExprList { exprs: exprs }
    {
        let r = fn(el)
        if r != nil {
            return r
        }
    }
    return el
}

export function (mutable el: &ExprList).go_string() -> string {
    return el.go_string_inner(0, "")
}

function (el: &ExprList).go_string_inner(indent: integer, field: string) -> string {
    if el.exprs.length() == 0 {
        return fmt::sprintf("%*s%sExprList: nil", indent, "", field)
    }
    let mutable s = fmt::sprintf("%*s%sExprList:", indent, "", field)
    for (i, e) in el.exprs {
        s += "\n"
        s += e.go_string_inner(indent + 2, fmt::sprintf("%d: ", i))
    }
    return s
}

function (el: &ExprList).prec() -> Precedence {
    return PREC_COMMA
}

// InitializerList is an initializer list: an optional type with a
// list of expressions.
export struct InitializerList {
    export type: AST,
    export exprs: AST,
}

function (il: &InitializerList).print(mutable ps: &PrintState) {
    if il.type != nil {
        ps.print(il.type)
    }
    ps.write_byte('{')
    ps.print(il.exprs)
    ps.write_byte('}')
}

export function (il: &InitializerList).traverse(fn: (AST) -> boolean) {
    if fn(il) {
        if il.type != nil {
            il.type.traverse(fn)
        }
        il.exprs.traverse(fn)
    }
}

export function (mutable il: &InitializerList).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(il) {
        return nil
    }
    let mutable typ: AST = nil
    if il.type != nil {
        typ = il.type.copy(fn, skip)
    }
    let mutable exprs = il.exprs.copy(fn, skip)
    if typ == nil and exprs == nil {
        return fn(il)
    }
    if typ == nil {
        typ = il.type
    }
    if exprs == nil {
        exprs = il.exprs
    }
    il = &InitializerList { type: typ, exprs: exprs }
    {
        let r = fn(il)
        if r != nil {
            return r
        }
    }
    return il
}

export function (mutable il: &InitializerList).go_string() -> string {
    return il.go_string_inner(0, "")
}

function (il: &InitializerList).go_string_inner(indent: integer, field: string) -> string {
    let mutable t: string = ""
    if il.type == nil {
        t = fmt::sprintf("%*sType: nil", indent + 2, "")
    } else {
        t = il.type.go_string_inner(indent + 2, "Type: ")
    }
    return fmt::sprintf("%*s%sInitializerList:\n%s\n%s", indent, "", field, t, il.exprs.go_string_inner(indent + 2, "Exprs: "))
}

// DefaultArg holds a default argument for a local name.
export struct DefaultArg {
    export num: integer,
    export arg: AST,
}

function (da: &DefaultArg).print(mutable ps: &PrintState) {
    if not ps.llvm_style {
        fmt::fprintf(&ps.buf, "{default arg#%d}::", da.num + 1)
    }
    ps.print(da.arg)
}

export function (da: &DefaultArg).traverse(fn: (AST) -> boolean) {
    if fn(da) {
        da.arg.traverse(fn)
    }
}

export function (mutable da: &DefaultArg).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(da) {
        return nil
    }
    let arg = da.arg.copy(fn, skip)
    if arg == nil {
        return fn(da)
    }
    da = &DefaultArg { num: da.num, arg: arg }
    {
        let r = fn(da)
        if r != nil {
            return r
        }
    }
    return da
}

export function (mutable da: &DefaultArg).go_string() -> string {
    return da.go_string_inner(0, "")
}

function (da: &DefaultArg).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sDefaultArg: Num: %d\n%s", indent, "", field, da.num, da.arg.go_string_inner(indent + 2, "Arg: "))
}

// Closure is a closure, or lambda expression.
export struct Closure {
    export template_args: [AST],
    export template_args_constraint: AST,
    export types: [AST],
    export num: integer,
    export call_constraint: AST,
}

function (mutable cl: &Closure).print(mutable ps: &PrintState) {
    if ps.llvm_style {
        if cl.num == 0 {
            ps.write_string("'lambda'")
        } else {
            ps.write_string(fmt::sprintf("'lambda%d'", cl.num - 1))
        }
    } else {
        ps.write_string("{lambda")
    }
    cl.print_types(ps)
    if not ps.llvm_style {
        ps.write_string(fmt::sprintf("#%d}", cl.num + 1))
    }
}

function (cl: &Closure).print_types(mutable ps: &PrintState) {
    if cl.template_args.length() > 0 {
        let scopes = ps.scopes
        ps.scopes = 0
        ps.write_string("<")
        ps.print_list(cl.template_args, nil)
        ps.write_string(">")
        ps.scopes = scopes
    }
    if cl.template_args_constraint != nil {
        ps.write_string(" requires ")
        ps.print(cl.template_args_constraint)
        ps.write_byte(' ')
    }
    ps.start_scope('(')
    ps.print_list(cl.types, nil)
    ps.end_scope(')')
    if cl.call_constraint != nil {
        ps.write_string(" requires ")
        ps.print(cl.call_constraint)
    }
}

export function (cl: &Closure).traverse(fn: (AST) -> boolean) {
    if fn(cl) {
        for a in cl.template_args {
            a.traverse(fn)
        }
        if cl.template_args_constraint != nil {
            cl.template_args_constraint.traverse(fn)
        }
        for t in cl.types {
            t.traverse(fn)
        }
        if cl.call_constraint != nil {
            cl.call_constraint.traverse(fn)
        }
    }
}

export function (mutable cl: &Closure).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(cl) {
        return nil
    }
    let mutable changed = false
    let mutable args = ([AST])::with_length(cl.template_args.length())
    for (i, a) in cl.template_args {
        let ac = a.copy(fn, skip)
        if ac == nil {
            args[i] = a
        } else {
            args[i] = ac
            changed = true
        }
    }
    let mutable template_args_constraint: AST = nil
    if cl.template_args_constraint != nil {
        template_args_constraint = cl.template_args_constraint.copy(fn, skip)
        if template_args_constraint == nil {
            template_args_constraint = cl.template_args_constraint
        } else {
            changed = true
        }
    }
    let mutable types = ([AST])::with_length(cl.types.length())
    for (i, t) in cl.types {
        let tc = t.copy(fn, skip)
        if tc == nil {
            types[i] = t
        } else {
            types[i] = tc
            changed = true
        }
    }
    let mutable call_constraint: AST = nil
    if cl.call_constraint != nil {
        call_constraint = cl.call_constraint.copy(fn, skip)
        if call_constraint == nil {
            call_constraint = cl.call_constraint
        } else {
            changed = true
        }
    }
    if not changed {
        return fn(cl)
    }
    cl = &Closure {
        template_args: args,
        template_args_constraint: template_args_constraint,
        types: types,
        num: cl.num,
        call_constraint: call_constraint,
    }
    {
        let r = fn(cl)
        if r != nil {
            return r
        }
    }
    return cl
}

export function (mutable cl: &Closure).go_string() -> string {
    return cl.go_string_inner(0, "")
}

function (cl: &Closure).go_string_inner(indent: integer, field: string) -> string {
    let mutable args = strings::Builder {}
    if cl.template_args.length() == 0 {
        fmt::fprintf(&args, "%*sTemplateArgs: nil", indent + 2, "")
    } else {
        fmt::fprintf(&args, "%*sTemplateArgs:", indent + 2, "")
        for (i, a) in cl.template_args {
            args.write_byte('\n')
            args.write_string(a.go_string_inner(indent + 4, fmt::sprintf("%d: ", i)))
        }
    }
    let mutable template_args_constraint: string = ""
    if cl.template_args_constraint != nil {
        template_args_constraint = "\n" + cl.template_args_constraint.go_string_inner(indent + 2, "TemplateArgsConstraint: ")
    }
    let mutable types = strings::Builder {}
    if cl.types.length() == 0 {
        fmt::fprintf(&types, "%*sTypes: nil", indent + 2, "")
    } else {
        fmt::fprintf(&types, "%*sTypes:", indent + 2, "")
        for (i, t) in cl.types {
            types.write_byte('\n')
            types.write_string(t.go_string_inner(indent + 4, fmt::sprintf("%d: ", i)))
        }
    }
    let mutable call_constraint: string = ""
    if cl.call_constraint != nil {
        call_constraint = "\n" + cl.call_constraint.go_string_inner(indent + 2, "CallConstraint: ")
    }
    return fmt::sprintf("%*s%sClosure: Num: %d\n%s\n%s%s%s", indent, "", field, cl.num, args.string(), template_args_constraint, types.string(), call_constraint)
}

// StructuredBindings is a structured binding declaration.
export struct StructuredBindings {
    export bindings: [AST],
}

function (sb: &StructuredBindings).print(mutable ps: &PrintState) {
    ps.write_string("[")
    ps.print_list(sb.bindings, nil)
    ps.write_string("]")
}

export function (sb: &StructuredBindings).traverse(fn: (AST) -> boolean) {
    if fn(sb) {
        for b in sb.bindings {
            b.traverse(fn)
        }
    }
}

export function (mutable sb: &StructuredBindings).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(sb) {
        return nil
    }
    let mutable changed = false
    let mutable bindings = ([AST])::with_length(sb.bindings.length())
    for (i, b) in sb.bindings {
        let bc = b.copy(fn, skip)
        if bc == nil {
            bindings[i] = b
        } else {
            bindings[i] = bc
            changed = true
        }
    }
    if not changed {
        return fn(sb)
    }
    sb = &StructuredBindings { bindings: bindings }
    {
        let r = fn(sb)
        if r != nil {
            return r
        }
    }
    return sb
}

export function (mutable sb: &StructuredBindings).go_string() -> string {
    return sb.go_string_inner(0, "")
}

function (sb: &StructuredBindings).go_string_inner(indent: integer, field: string) -> string {
    let mutable strb = strings::Builder {}
    fmt::fprintf(&strb, "%*s%sStructuredBinding:", indent, "", field)
    for b in sb.bindings {
        strb.write_byte('\n')
        strb.write_string(b.go_string_inner(indent + 2, ""))
    }
    return strb.string()
}

// UnnamedType is an unnamed type, that just has an index.
export struct UnnamedType {
    export num: integer,
}

function (ut: &UnnamedType).print(mutable ps: &PrintState) {
    if ps.llvm_style {
        if ut.num == 0 {
            ps.write_string("'unnamed'")
        } else {
            ps.write_string(fmt::sprintf("'unnamed%d'", ut.num - 1))
        }
    } else {
        ps.write_string(fmt::sprintf("{unnamed type#%d}", ut.num + 1))
    }
}

export function (ut: &UnnamedType).traverse(fn: (AST) -> boolean) {
    fn(ut)
}

export function (ut: &UnnamedType).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(ut) {
        return nil
    }
    return fn(ut)
}

export function (mutable ut: &UnnamedType).go_string() -> string {
    return ut.go_string_inner(0, "")
}

function (ut: &UnnamedType).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sUnnamedType: Num: %d", indent, "", field, ut.num)
}

// Clone is a clone of a function, with a distinguishing suffix.
export struct Clone {
    export base: AST,
    export suffix: string,
}

function (c: &Clone).print(mutable ps: &PrintState) {
    ps.print(c.base)
    if ps.llvm_style {
        ps.write_byte(' ')
        ps.start_scope('(')
        ps.write_string(c.suffix)
        ps.end_scope(')')
    } else {
        ps.write_string(fmt::sprintf(" [clone %s]", c.suffix))
    }
}

export function (c: &Clone).traverse(fn: (AST) -> boolean) {
    if fn(c) {
        c.base.traverse(fn)
    }
}

export function (mutable c: &Clone).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(c) {
        return nil
    }
    let base = c.base.copy(fn, skip)
    if base == nil {
        return fn(c)
    }
    c = &Clone { base: base, suffix: c.suffix }
    {
        let r = fn(c)
        if r != nil {
            return r
        }
    }
    return c
}

export function (mutable c: &Clone).go_string() -> string {
    return c.go_string_inner(0, "")
}

function (c: &Clone).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sClone: Suffix: %s\n%s", indent, "", field, c.suffix, c.base.go_string_inner(indent + 2, "Base: "))
}

// Special is a special symbol, printed as a prefix plus another
// value.
export struct Special {
    export prefix: string,
    export val: AST,
}

function (s: &Special).print(mutable ps: &PrintState) {
    let mutable prefix = s.prefix
    if ps.llvm_style {
        when prefix is {
            "TLS wrapper function for " => {
                prefix = "thread-local wrapper routine for "
            }
            "TLS init function for " => {
                prefix = "thread-local initialization routine for "
            }
        }
    }
    ps.write_string(prefix)
    ps.print(s.val)
}

export function (s: &Special).traverse(fn: (AST) -> boolean) {
    if fn(s) {
        s.val.traverse(fn)
    }
}

export function (mutable s: &Special).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(s) {
        return nil
    }
    let val = s.val.copy(fn, skip)
    if val == nil {
        return fn(s)
    }
    s = &Special { prefix: s.prefix, val: val }
    {
        let r = fn(s)
        if r != nil {
            return r
        }
    }
    return s
}

export function (mutable s: &Special).go_string() -> string {
    return s.go_string_inner(0, "")
}

function (s: &Special).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sSpecial: Prefix: %s\n%s", indent, "", field, s.prefix, s.val.go_string_inner(indent + 2, "Val: "))
}

// Special2 is like special, but uses two values.
export struct Special2 {
    export prefix: string,
    export val1: AST,
    export middle: string,
    export val2: AST,
}

function (s: &Special2).print(mutable ps: &PrintState) {
    ps.write_string(s.prefix)
    ps.print(s.val1)
    ps.write_string(s.middle)
    ps.print(s.val2)
}

export function (s: &Special2).traverse(fn: (AST) -> boolean) {
    if fn(s) {
        s.val1.traverse(fn)
        s.val2.traverse(fn)
    }
}

export function (mutable s: &Special2).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(s) {
        return nil
    }
    let mutable val1 = s.val1.copy(fn, skip)
    let mutable val2 = s.val2.copy(fn, skip)
    if val1 == nil and val2 == nil {
        return fn(s)
    }
    if val1 == nil {
        val1 = s.val1
    }
    if val2 == nil {
        val2 = s.val2
    }
    s = &Special2 { prefix: s.prefix, val1: val1, middle: s.middle, val2: val2 }
    {
        let r = fn(s)
        if r != nil {
            return r
        }
    }
    return s
}

export function (mutable s: &Special2).go_string() -> string {
    return s.go_string_inner(0, "")
}

function (s: &Special2).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sSpecial2: Prefix: %s\n%s\n%*sMiddle: %s\n%s", indent, "", field, s.prefix, s.val1.go_string_inner(indent + 2, "Val1: "), indent + 2, "", s.middle, s.val2.go_string_inner(indent + 2, "Val2: "))
}

// EnableIf is used by clang for an enable_if attribute.
export struct EnableIf {
    export type: AST,
    export args: [AST],
}

function (ei: &EnableIf).print(mutable ps: &PrintState) {
    ps.print(ei.type)
    ps.write_string(" [enable_if:")
    ps.print_list(ei.args, nil)
    ps.write_string("]")
}

export function (ei: &EnableIf).traverse(fn: (AST) -> boolean) {
    if fn(ei) {
        ei.type.traverse(fn)
        for a in ei.args {
            a.traverse(fn)
        }
    }
}

export function (mutable ei: &EnableIf).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(ei) {
        return nil
    }
    let mutable typ = ei.type.copy(fn, skip)
    let mutable args_changed = false
    let mutable args = ([AST])::with_length(ei.args.length())
    for (i, a) in ei.args {
        let ac = a.copy(fn, skip)
        if ac == nil {
            args[i] = a
        } else {
            args[i] = ac
            args_changed = true
        }
    }
    if typ == nil and not args_changed {
        return fn(ei)
    }
    if typ == nil {
        typ = ei.type
    }
    ei = &EnableIf { type: typ, args: args }
    {
        let r = fn(ei)
        if r != nil {
            return r
        }
    }
    return ei
}

export function (mutable ei: &EnableIf).go_string() -> string {
    return ei.go_string_inner(0, "")
}

function (ei: &EnableIf).go_string_inner(indent: integer, field: string) -> string {
    let mutable args: string = ""
    if ei.args.length() == 0 {
        args = fmt::sprintf("%*sArgs: nil", indent + 2, "")
    } else {
        args = fmt::sprintf("%*sArgs:", indent + 2, "")
        for (i, a) in ei.args {
            args += "\n"
            args += a.go_string_inner(indent + 4, fmt::sprintf("%d: ", i))
        }
    }
    return fmt::sprintf("%*s%sEnableIf:\n%s\n%s", indent, "", field, ei.type.go_string_inner(indent + 2, "Type: "), args)
}

// ModuleName is a C++20 module.
export struct ModuleName {
    export parent: AST,
    export name: AST,
    export is_partition: boolean,
}

function (mn: &ModuleName).print(mutable ps: &PrintState) {
    if mn.parent != nil {
        ps.print(mn.parent)
    }
    if mn.is_partition {
        ps.write_byte(':')
    } else if mn.parent != nil {
        ps.write_byte('.')
    }
    ps.print(mn.name)
}

export function (mn: &ModuleName).traverse(fn: (AST) -> boolean) {
    if fn(mn) {
        mn.parent.traverse(fn)
        mn.name.traverse(fn)
    }
}

export function (mutable mn: &ModuleName).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(mn) {
        return nil
    }
    let mutable parent: AST = nil
    if mn.parent != nil {
        parent = mn.parent.copy(fn, skip)
    }
    let mutable name = mn.name.copy(fn, skip)
    if parent == nil and name == nil {
        return fn(mn)
    }
    if parent == nil {
        parent = mn.parent
    }
    if name == nil {
        name = mn.name
    }
    mn = &ModuleName { parent: parent, name: name, is_partition: mn.is_partition }
    {
        let r = fn(mn)
        if r != nil {
            return r
        }
    }
    return mn
}

export function (mutable mn: &ModuleName).go_string() -> string {
    return mn.go_string_inner(0, "")
}

function (mn: &ModuleName).go_string_inner(indent: integer, field: string) -> string {
    let mutable parent: string = ""
    if mn.parent == nil {
        parent = fmt::sprintf("%*sParent: nil", indent + 2, "")
    } else {
        parent = mn.parent.go_string_inner(indent + 2, "Parent: ")
    }
    return fmt::sprintf("%*s%sModuleName: IsPartition: %t\n%s\n%s", indent, "", field, mn.is_partition, parent, mn.name.go_string_inner(indent + 2, "Name: "))
}

// ModuleEntity is a name inside a module.
export struct ModuleEntity {
    export module: AST,
    export name: AST,
}

function (me: &ModuleEntity).print(mutable ps: &PrintState) {
    ps.print(me.name)
    ps.write_byte('@')
    ps.print(me.module)
}

export function (me: &ModuleEntity).traverse(fn: (AST) -> boolean) {
    if fn(me) {
        me.module.traverse(fn)
        me.name.traverse(fn)
    }
}

export function (mutable me: &ModuleEntity).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(me) {
        return nil
    }
    let mutable module_val = me.module.copy(fn, skip)
    let mutable name = me.name.copy(fn, skip)
    if module_val == nil and name == nil {
        return fn(me)
    }
    if module_val == nil {
        module_val = me.module
    }
    if name == nil {
        name = me.name
    }
    me = &ModuleEntity { module: module_val, name: name }
    {
        let r = fn(me)
        if r != nil {
            return r
        }
    }
    return me
}

export function (mutable me: &ModuleEntity).go_string() -> string {
    return me.go_string_inner(0, "")
}

function (me: &ModuleEntity).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sModuleEntity:\n%s\n%s", indent, "", field, me.module.go_string_inner(indent + 2, "Module: "), me.name.go_string_inner(indent + 2, "Name: "))
}

// Friend is a member like friend name.
export struct Friend {
    export name: AST,
}

function (f: &Friend).print(mutable ps: &PrintState) {
    ps.write_string("friend ")
    ps.print(f.name)
}

export function (f: &Friend).traverse(fn: (AST) -> boolean) {
    if fn(f) {
        f.name.traverse(fn)
    }
}

export function (mutable f: &Friend).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(f) {
        return nil
    }
    let name = f.name.copy(fn, skip)
    if name == nil {
        return fn(f)
    }
    f = &Friend { name: name }
    {
        let r = fn(f)
        if r != nil {
            return r
        }
    }
    return f
}

export function (mutable f: &Friend).go_string() -> string {
    return f.go_string_inner(0, "")
}

function (f: &Friend).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sFriend:\n%s", indent, "", field, f.name.go_string_inner(indent + 2, "Name: "))
}

// Constraint represents an AST with a constraint.
export struct Constraint {
    export name: AST,
    export requires: AST,
}

function (c: &Constraint).print(mutable ps: &PrintState) {
    ps.print(c.name)
    ps.write_string(" requires ")
    ps.print(c.requires)
}

export function (c: &Constraint).traverse(fn: (AST) -> boolean) {
    if fn(c) {
        c.name.traverse(fn)
        c.requires.traverse(fn)
    }
}

export function (mutable c: &Constraint).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(c) {
        return nil
    }
    let mutable name = c.name.copy(fn, skip)
    let mutable requires = c.requires.copy(fn, skip)
    if name == nil and requires == nil {
        return fn(c)
    }
    if name == nil {
        name = c.name
    }
    if requires == nil {
        requires = c.requires
    }
    c = &Constraint { name: name, requires: requires }
    {
        let r = fn(c)
        if r != nil {
            return r
        }
    }
    return c
}

export function (mutable c: &Constraint).go_string() -> string {
    return c.go_string_inner(0, "")
}

function (c: &Constraint).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sConstraint:\n%s\n%s", indent, "", field, c.name.go_string_inner(indent + 2, "Name: "), c.requires.go_string_inner(indent + 2, "Requires: "))
}

// RequiresExpr is a C++20 requires expression.
export struct RequiresExpr {
    export params: [AST],
    export requirements: [AST],
}

function (re: &RequiresExpr).print(mutable ps: &PrintState) {
    ps.write_string("requires")
    if re.params.length() > 0 {
        ps.write_byte(' ')
        ps.start_scope('(')
        ps.print_list(re.params, nil)
        ps.end_scope(')')
    }
    ps.write_byte(' ')
    ps.start_scope('{')
    for req in re.requirements {
        ps.print(req)
    }
    ps.write_byte(' ')
    ps.end_scope('}')
}

export function (re: &RequiresExpr).traverse(fn: (AST) -> boolean) {
    if fn(re) {
        for p in re.params {
            p.traverse(fn)
        }
        for r in re.requirements {
            r.traverse(fn)
        }
    }
}

export function (mutable re: &RequiresExpr).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(re) {
        return nil
    }
    let mutable changed = false
    let mutable params: [AST] = nil
    if re.params.length() > 0 {
        params = ([AST])::with_length(re.params.length())
        for (i, p) in re.params {
            let pc = p.copy(fn, skip)
            if pc == nil {
                params[i] = p
            } else {
                params[i] = pc
                changed = true
            }
        }
    }
    let mutable requirements = ([AST])::with_length(re.requirements.length())
    for (i, r) in re.requirements {
        let rc = r.copy(fn, skip)
        if rc == nil {
            requirements[i] = r
        } else {
            requirements[i] = rc
            changed = true
        }
    }
    if not changed {
        return fn(re)
    }
    re = &RequiresExpr { params: params, requirements: requirements }
    {
        let r = fn(re)
        if r != nil {
            return r
        }
    }
    return re
}

export function (mutable re: &RequiresExpr).go_string() -> string {
    return re.go_string_inner(0, "")
}

function (re: &RequiresExpr).go_string_inner(indent: integer, field: string) -> string {
    let mutable params = strings::Builder {}
    if re.params.length() == 0 {
        fmt::fprintf(&params, "%*sParams: nil", indent + 2, "")
    } else {
        fmt::fprintf(&params, "%*sParams:", indent + 2, "")
        for (i, p) in re.params {
            params.write_byte('\n')
            params.write_string(p.go_string_inner(indent + 4, fmt::sprintf("%d: ", i)))
        }
    }
    let mutable requirements = strings::Builder {}
    fmt::fprintf(&requirements, "%*sRequirements:", indent + 2, "")
    for (i, r) in re.requirements {
        requirements.write_byte('\n')
        requirements.write_string(r.go_string_inner(indent + 4, fmt::sprintf("%d: ", i)))
    }
    return fmt::sprintf("%*s%sRequirements:\n%s\n%s", indent, "", field, params.string(), requirements.string())
}

// ExprRequirement is a simple requirement in a requires expression.
// This is an arbitrary expression.
export struct ExprRequirement {
    export expr: AST,
    export noexcept: boolean,
    export type_req: AST,
}

function (er: &ExprRequirement).print(mutable ps: &PrintState) {
    ps.write_byte(' ')
    if er.noexcept or er.type_req != nil {
        ps.start_scope('{')
    }
    ps.print(er.expr)
    if er.noexcept or er.type_req != nil {
        ps.end_scope('}')
    }
    if er.noexcept {
        ps.write_string(" noexcept")
    }
    if er.type_req != nil {
        ps.write_string(" -> ")
        ps.print(er.type_req)
    }
    ps.write_byte(';')
}

export function (er: &ExprRequirement).traverse(fn: (AST) -> boolean) {
    if fn(er) {
        er.expr.traverse(fn)
        if er.type_req != nil {
            er.type_req.traverse(fn)
        }
    }
}

export function (mutable er: &ExprRequirement).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(er) {
        return nil
    }
    let mutable expr = er.expr.copy(fn, skip)
    let mutable type_req: AST = nil
    if er.type_req != nil {
        type_req = er.type_req.copy(fn, skip)
    }
    if expr == nil and type_req == nil {
        return fn(er)
    }
    if expr == nil {
        expr = er.expr
    }
    if type_req == nil {
        type_req = er.type_req
    }
    er = &ExprRequirement { expr: expr, type_req: type_req }
    {
        let r = fn(er)
        if r != nil {
            return r
        }
    }
    return er
}

export function (mutable er: &ExprRequirement).go_string() -> string {
    return er.go_string_inner(0, "")
}

function (er: &ExprRequirement).go_string_inner(indent: integer, field: string) -> string {
    let mutable type_req: string = ""
    if er.type_req != nil {
        type_req = "\n" + er.type_req.go_string_inner(indent + 2, "TypeReq: ")
    }
    return fmt::sprintf("%*s%sExprRequirement: Noexcept: %t\n%s%s", indent, "", field, er.noexcept, er.expr.go_string_inner(indent + 2, "Expr: "), type_req)
}

// TypeRequirement is a type requirement in a requires expression.
export struct TypeRequirement {
    export type: AST,
}

function (tr: &TypeRequirement).print(mutable ps: &PrintState) {
    ps.write_string(" typename ")
    ps.print(tr.type)
    ps.write_byte(';')
}

export function (tr: &TypeRequirement).traverse(fn: (AST) -> boolean) {
    if fn(tr) {
        tr.type.traverse(fn)
    }
}

export function (mutable tr: &TypeRequirement).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(tr) {
        return nil
    }
    let typ = tr.type.copy(fn, skip)
    if typ == nil {
        return fn(tr)
    }
    tr = &TypeRequirement { type: typ }
    {
        let r = fn(tr)
        if r != nil {
            return r
        }
    }
    return tr
}

export function (mutable tr: &TypeRequirement).go_string() -> string {
    return tr.go_string_inner(0, "")
}

function (tr: &TypeRequirement).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sTypeRequirement:\n%s", indent, "", field, tr.type.go_string_inner(indent + 2, ""))
}

// NestedRequirement is a nested requirement in a requires expression.
export struct NestedRequirement {
    export constraint: AST,
}

function (nr: &NestedRequirement).print(mutable ps: &PrintState) {
    ps.write_string(" requires ")
    ps.print(nr.constraint)
    ps.write_byte(';')
}

export function (nr: &NestedRequirement).traverse(fn: (AST) -> boolean) {
    if fn(nr) {
        nr.constraint.traverse(fn)
    }
}

export function (mutable nr: &NestedRequirement).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(nr) {
        return nil
    }
    let constraint = nr.constraint.copy(fn, skip)
    if constraint == nil {
        return fn(nr)
    }
    nr = &NestedRequirement { constraint: constraint }
    {
        let r = fn(nr)
        if r != nil {
            return r
        }
    }
    return nr
}

export function (mutable nr: &NestedRequirement).go_string() -> string {
    return nr.go_string_inner(0, "")
}

function (nr: &NestedRequirement).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sNestedRequirement:\n%s", indent, "", field, nr.constraint.go_string_inner(indent + 2, ""))
}

// ExplicitObjectParameter represents a C++23 explicit object parameter.
export struct ExplicitObjectParameter {
    export base: AST,
}

function (eop: &ExplicitObjectParameter).print(mutable ps: &PrintState) {
    ps.write_string("this ")
    ps.print(eop.base)
}

export function (eop: &ExplicitObjectParameter).traverse(fn: (AST) -> boolean) {
    if fn(eop) {
        eop.base.traverse(fn)
    }
}

export function (mutable eop: &ExplicitObjectParameter).copy(fn: (AST) -> AST, skip: (AST) -> boolean) -> AST {
    if skip(eop) {
        return nil
    }
    let base = eop.base.copy(fn, skip)
    if base == nil {
        return fn(eop)
    }
    eop = &ExplicitObjectParameter { base: base }
    {
        let r = fn(eop)
        if r != nil {
            return r
        }
    }
    return eop
}

export function (mutable eop: &ExplicitObjectParameter).go_string() -> string {
    return eop.go_string_inner(0, "")
}

function (eop: &ExplicitObjectParameter).go_string_inner(indent: integer, field: string) -> string {
    return fmt::sprintf("%*s%sExplicitObjectParameter:\n%s", indent, "", field, eop.base.go_string_inner(indent + 2, ""))
}

// Print the inner types.
function (mutable ps: &PrintState).print_inner(prefix_only: boolean) -> [AST] {
    let mutable save: [AST] = nil
    let mutable psave: &[AST] = nil
    if prefix_only {
        psave = &save
    }
    while ps.inner.length() > 0 {
        ps.print_one_inner(psave)
    }
    return save
}

// InnerPrinter is an interface for types that can print themselves as
// inner types.
interface InnerPrinter {
    private function print_inner(_: &PrintState)
}

// Print the most recent inner type.  If save is not nil, only print
// prefixes.
function (mutable ps: &PrintState).print_one_inner(mutable save: &[AST]) {
    if ps.inner.length() == 0 {
        panic("printOneInner called with no inner types")
    }
    let ln = ps.inner.length()
    let a = ps.inner[ln - 1]
    ps.inner = ps.inner[..<ln - 1]
    if save != nil {
        {
            let (_, ok) = try_as<&MethodWithQualifiers>(a)
            if ok {
                *save = (*save).appending(a)
                return
            }
        }
    }
    {
        let (ip, ok) = try_as<InnerPrinter>(a)
        if ok {
            ip.print_inner(ps)
        } else {
            ps.print(a)
        }
    }
}

// PrintState.is_empty returns whether printing a will not print anything.
function (mutable ps: &PrintState).is_empty(a: AST) -> boolean {
    when a is {
        &ArgumentPack as a => {
            for a in a.args {
                if not ps.is_empty(a) {
                    return false
                }
            }
            return true
        }
        &ExprList as a => {
            return a.exprs.length() == 0
        }
        &PackExpansion as a => {
            return a.pack != nil and ps.is_empty(a.base)
        }
        _ => {
            return false
        }
    }
}
