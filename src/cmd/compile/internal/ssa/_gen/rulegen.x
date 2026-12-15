// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This program generates Go code that applies rewrite rules to a Value.
// The generated code implements a function of type func (v *Value) bool
// which reports whether if did something.
// Ideas stolen from the Swift Java compiler:
// https://bitsavers.org/pdf/dec/tech_reports/WRL-2000-2.pdf

// X 0.0.1 — src/cmd/compile/internal/ssa/_gen/rulegen.x
module main

import bufio
import bytes
import flag
import fmt
import go.ast
import go.format
import go.parser
import go.printer
import go.token
import io
import log
import os
import path
import regexp
import sort
import strconv
import strings
import "golang.org/x/tools/go/ast/astutil"

let gen_log = flag::bool_val("log", false, "generate code that logs; for debugging only")

let add_line = flag::bool_val("line", false, "add line number comment to generated rules; for debugging only")

export struct Rule {
    export rule: string,
    export loc: string,
}

export function (r: Rule).string() -> string {
    return fmt::sprintf("rule %q at %s", r.rule, r.loc)
}

function normalize_spaces(s: string) -> string {
    return strings::join(strings::fields(strings::trim_space(s)), " ")
}

// Rule.parse returns the matching part of the rule, additional conditions, and the result.
function (r: Rule).parse() -> (string, string, string) {
    let mutable match: string = ""
    let mutable cond: string = ""
    let mutable result: string = ""
    let s = strings::split(r.rule, "=>")
    match = normalize_spaces(s[0])
    result = normalize_spaces(s[1])
    cond = ""
    {
        let i = strings::index(match, "&&")
        if i >= 0 {
            cond = normalize_spaces(match[i + 2..])
            match = normalize_spaces(match[..<i])
        }
    }
    return (match, cond, result)
}

function gen_rules(arch: Arch) {
    gen_rules_suffix(arch, "")
}

function gen_split_load_rules(arch: Arch) {
    gen_rules_suffix(arch, "splitload")
}

function gen_late_lower_rules(arch: Arch) {
    gen_rules_suffix(arch, "latelower")
}

function gen_rules_suffix(arch: Arch, suff: string) {
    let mutable readers: [NamedReader] = nil
    let mutable text: io::Reader = nil
    let name = arch.name_field + suff + ".rules"
    let (_re_0_0, mutable err) = os::open(name)
    text = _re_0_0
    if err != nil {
        if suff == "" {
            log::fatalf("can't read rule file: %v", err)
        }
        return
    }
    readers = readers.appending(NamedReader { name: name, reader: text })
    if suff == "" {
        let simdname = "simd" + arch.name_field + ".rules"
        let (simdtext, err) = os::open(simdname)
        if err == nil {
            readers = readers.appending(NamedReader { name: simdname, reader: simdtext })
        }
    }
    let mutable blockrules = ({string: [Rule]})::new()
    let mutable oprules = ({string: [Rule]})::new()
    let mutable scanner = multi_scanner_from_readers(readers)
    let mutable rule = ""
    let mutable lineno: integer = 0
    let mutable rule_lineno: integer = 0
    while scanner.scan() {
        lineno = scanner.line()
        let mutable line = scanner.text()
        {
            let i = strings::index(line, "//")
            if i >= 0 {
                line = line[..<i]
            }
        }
        rule += " " + line
        rule = strings::trim_space(rule)
        if rule == "" {
            continue
        }
        if not strings::contains(rule, "=>") {
            continue
        }
        if rule_lineno == 0 {
            rule_lineno = lineno
        }
        if strings::has_suffix(rule, "=>") {
            continue
        }
        {
            let n = balance(rule)
            if n > 0 {
                continue
            } else if n < 0 {
                break
            }
        }
        let loc = fmt::sprintf("%s:%d", scanner.name(), rule_lineno)
        for rule2 in expand_or(rule) {
            let r = Rule { rule: rule2, loc: loc }
            {
                let rawop = strings::split(rule2, " ")[0][1..]
                if is_block(rawop, arch) {
                    blockrules[rawop] = blockrules[rawop].appending(r)
                    continue
                }
            }
            let (match, _, _) = r.parse()
            let (op, oparch, _, _, _, _) = parse_value(match, arch, loc)
            let opname = fmt::sprintf("Op%s%s", oparch, op.name)
            oprules[opname] = oprules[opname].appending(r)
        }
        rule = ""
        rule_lineno = 0
    }
    {
        let err = scanner.err()
        if err != nil {
            log::fatalf("scanner failed: %v\n", err)
        }
    }
    if balance(rule) != 0 {
        log::fatalf("%s:%d: unbalanced rule: %v\n", scanner.name(), lineno, rule)
    }
    let mutable ops: [string] = nil
    for op in oprules.keys() {
        ops = ops.appending(op)
    }
    sort::strings(ops)
    let mutable gen_file = &File { arch: arch, suffix: suff }
    let mutable fn = &Func { kind: "Value", arg_len: -1 }
    let mutable sw = &Switch { expr: exprf("v.Op") }
    for op in ops {
        let (eop, ok) = parse_ellipsis_rules(oprules[op], arch)
        if ok {
            if strings::contains(oprules[op][0].rule, "=>") and op_by_name(arch, op).aux != op_by_name(arch, eop).aux {
                panic(fmt::sprintf("can't use ... for ops that have different aux types: %s and %s", op, eop))
            }
            let mutable swc = &Case { expr: exprf("%s", op) }
            swc.body_base.add(stmtf("v.Op = %s", eop))
            swc.body_base.add(stmtf("return true"))
            sw.body_base.add(swc)
            continue
        }
        let mutable swc = &Case { expr: exprf("%s", op) }
        swc.body_base.add(stmtf("return rewriteValue%s%s_%s(v)", arch.name_field, suff, op))
        sw.body_base.add(swc)
    }
    if sw.body_base.list.length() > 0 {
        fn.body_base.add(sw)
    }
    fn.body_base.add(stmtf("return false"))
    gen_file.body_base.add(fn)
    for op in ops {
        let rules = oprules[op]
        let (_, ok) = parse_ellipsis_rules(oprules[op], arch)
        if ok {
            continue
        }
        let mutable rr: &RuleRewrite = nil
        let mutable fn = &Func { kind: "Value", suffix: fmt::sprintf("_%s", op), arg_len: op_by_name(arch, op).arg_length }
        fn.body_base.add(decl_reserved("b", "v.Block"))
        fn.body_base.add(decl_reserved("config", "b.Func.Config"))
        fn.body_base.add(decl_reserved("fe", "b.Func.fe"))
        fn.body_base.add(decl_reserved("typ", "&b.Func.Config.Types"))
        for rule in rules {
            if rr != nil and not rr.body_base.can_fail {
                log::fatalf("unconditional rule %s is followed by other rules", rr.match)
            }
            rr = &RuleRewrite { loc: rule.loc }
            (rr.match, rr.cond, rr.result) = rule.parse()
            let (mutable pos, _) = gen_match(rr, arch, rr.match, fn.arg_len >= 0)
            if pos == "" {
                pos = "v.Pos"
            }
            if rr.cond != "" {
                rr.body_base.add(breakf("!(%s)", rr.cond))
            }
            gen_result(rr, arch, rr.result, pos)
            if *gen_log {
                rr.body_base.add(stmtf("logRule(%q)", rule.loc))
            }
            fn.body_base.add(rr)
        }
        if rr.body_base.can_fail {
            fn.body_base.add(stmtf("return false"))
        }
        gen_file.body_base.add(fn)
    }
    fn = &Func { kind: "Block" }
    fn.body_base.add(decl_reserved("config", "b.Func.Config"))
    fn.body_base.add(decl_reserved("typ", "&b.Func.Config.Types"))
    sw = &Switch { expr: exprf("b.Kind") }
    ops = ops[..<0]
    for op in blockrules.keys() {
        ops = ops.appending(op)
    }
    sort::strings(ops)
    for op in ops {
        let (name, data) = get_block_info(op, arch)
        let mutable swc = &Case { expr: exprf("%s", name) }
        for rule in blockrules[op] {
            swc.body_base.add(gen_block_rewrite(rule, arch, data))
        }
        sw.body_base.add(swc)
    }
    if sw.body_base.list.length() > 0 {
        fn.body_base.add(sw)
    }
    fn.body_base.add(stmtf("return false"))
    gen_file.body_base.add(fn)
    let mutable buf = &bytes::Buffer {}
    fprint(buf, gen_file)
    let mutable fset = token::new_file_set()
    let (mutable file, _re_1_1) = parser::parse_file(fset, "", buf, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    err = _re_1_1
    if err != nil {
        let filename = fmt::sprintf("%s_broken.go", arch.name_field)
        {
            let err = os::write_file(filename, buf.bytes(), 0o644)
            if err != nil {
                log::printf("failed to dump broken code to %s: %v", filename, err)
            } else {
                log::printf("dumped broken code to %s", filename)
            }
        }
        log::fatalf("failed to parse generated code for arch %s: %v", arch.name_field, err)
    }
    let mutable tfile = fset.file(file.pos())
    let mutable u = UnusedInspector { unused: ({token::Pos: boolean})::new() }
    u.node(file)
    let pre = function(mutable c: &astutil::Cursor) -> boolean {
        let node = c.node()
        if node == nil {
            return true
        }
        if u.unused[node.pos()] {
            c.delete()
            tfile.merge_line(tfile.position(node.pos()).line)
            return false
        }
        return true
    }
    let post = function(mutable c: &astutil::Cursor) -> boolean {
        when c.node() is {
            &ast::GenDecl as node => {
                if node.specs.length() == 0 {
                    c.delete()
                }
            }
        }
        return true
    }
    file = assert_as<&ast::File>(astutil::apply(file, pre, post))
    let (mutable f, _re_2_1) = os::create(out_file("rewrite" + arch.name_field + suff + ".go"))
    err = _re_2_1
    if err != nil {
        log::fatalf("can't write output: %v", err)
    }
    defer f.close()
    let mutable bw = bufio::new_writer(f)
    {
        let err = format::node(bw, fset, file)
        if err != nil {
            log::fatalf("can't format output: %v", err)
        }
    }
    {
        let err = bw.flush()
        if err != nil {
            log::fatalf("can't write output: %v", err)
        }
    }
    {
        let err = f.close()
        if err != nil {
            log::fatalf("can't write output: %v", err)
        }
    }
}

// UnusedInspector can be used to detect unused variables and imports in an
// ast.Node via its node method. The result is available in the "unused" map.
// note that unusedInspector is lazy and best-effort; it only supports the node
// types and patterns used by the rulegen program.
struct UnusedInspector {
    scope: &Scope,
    unused: {token::Pos: boolean},
    defining: &Object,
}

// UnusedInspector.scoped opens a new scope when called, and returns a function which closes
// that same scope. When a scope is closed, unused variables are recorded.
function (mutable u: &UnusedInspector).scoped() -> () -> unit {
    let outer = u.scope
    u.scope = &Scope { outer: outer, objects: ({string: &Object})::new() }
    return function() {
        {
            let mutable any_unused = true
            while any_unused {
                any_unused = false
                for obj in u.scope.objects.values() {
                    if obj.num_uses > 0 {
                        continue
                    }
                    u.unused[obj.pos] = true
                    for used in obj.used {
                        {
                            used.num_uses -= 1
                            if used.num_uses == 0 {
                                any_unused = true
                            }
                        }
                    }
                    obj.used = nil
                }
            }
        }
        u.scope = outer
    }
}

function (mutable u: &UnusedInspector).exprs(list: [ast::Expr]) {
    for x in list {
        u.node(x)
    }
}

function (mutable u: &UnusedInspector).node(node: ast::Node) {
    {
        let node = node
        when node is {
            &ast::File as node => {
                defer u.scoped()()
                for decl in node.decls {
                    u.node(decl)
                }
            }
            &ast::GenDecl as node => {
                for spec in node.specs {
                    u.node(spec)
                }
            }
            &ast::ImportSpec as node => {
                let (imp_path, _) = strconv::unquote(node.path.value)
                let name = path::base(imp_path)
                u.scope.objects[name] = &Object { name: name, pos: node.pos() }
            }
            &ast::FuncDecl as node => {
                u.node(node.type)
                if node.body != nil {
                    u.node(node.body)
                }
            }
            &ast::FuncType as node => {
                if node.params != nil {
                    u.node(node.params)
                }
                if node.results != nil {
                    u.node(node.results)
                }
            }
            &ast::FieldList as node => {
                for field in node.list {
                    u.node(field)
                }
            }
            &ast::Field as node => {
                u.node(node.type)
            }
            &ast::BlockStmt as node => {
                defer u.scoped()()
                for stmt in node.list {
                    u.node(stmt)
                }
            }
            &ast::DeclStmt as node => {
                u.node(node.decl)
            }
            &ast::IfStmt as node => {
                if node.init != nil {
                    u.node(node.init)
                }
                u.node(node.cond)
                u.node(node.body)
                if node.else != nil {
                    u.node(node.else)
                }
            }
            &ast::ForStmt as node => {
                if node.init != nil {
                    u.node(node.init)
                }
                if node.cond != nil {
                    u.node(node.cond)
                }
                if node.post != nil {
                    u.node(node.post)
                }
                u.node(node.body)
            }
            &ast::SwitchStmt as node => {
                if node.init != nil {
                    u.node(node.init)
                }
                if node.tag != nil {
                    u.node(node.tag)
                }
                u.node(node.body)
            }
            &ast::CaseClause as node => {
                u.exprs(node.list)
                defer u.scoped()()
                for stmt in node.body {
                    u.node(stmt)
                }
            }
            &ast::BranchStmt => {
            }
            &ast::ExprStmt as node => {
                u.node(node.x)
            }
            &ast::AssignStmt as node => {
                if node.tok != token::DEFINE {
                    u.exprs(node.rhs)
                    u.exprs(node.lhs)
                    break
                }
                let mutable lhs = node.lhs
                if lhs.length() == 2 and (assert_as<&ast::Ident>(lhs[1])).name == "_" {
                    lhs = lhs[..<1]
                }
                if lhs.length() != 1 {
                    panic("no support for := with multiple names")
                }
                let name = assert_as<&ast::Ident>(lhs[0])
                let obj = &Object { name: name.name, pos: name.name_pos }
                let old = u.defining
                u.defining = obj
                u.exprs(node.rhs)
                u.defining = old
                u.scope.objects[name.name] = obj
            }
            &ast::ReturnStmt as node => {
                u.exprs(node.results)
            }
            &ast::IncDecStmt as node => {
                u.node(node.x)
            }
            &ast::CallExpr as node => {
                u.node(node.fun)
                u.exprs(node.args)
            }
            &ast::SelectorExpr as node => {
                u.node(node.x)
            }
            &ast::UnaryExpr as node => {
                u.node(node.x)
            }
            &ast::BinaryExpr as node => {
                u.node(node.x)
                u.node(node.y)
            }
            &ast::StarExpr as node => {
                u.node(node.x)
            }
            &ast::ParenExpr as node => {
                u.node(node.x)
            }
            &ast::IndexExpr as node => {
                u.node(node.x)
                u.node(node.index)
            }
            &ast::TypeAssertExpr as node => {
                u.node(node.x)
                u.node(node.type)
            }
            &ast::Ident as node => {
                {
                    let mutable obj = u.scope.lookup(node.name)
                    if obj != nil {
                        obj.num_uses += 1
                        if u.defining != nil {
                            u.defining.used = u.defining.used.appending(obj)
                        }
                    }
                }
            }
            &ast::BasicLit => {
            }
            &ast::CompositeLit as node => {
                for e in node.elts {
                    u.node(e)
                }
            }
            &ast::KeyValueExpr as node => {
                u.node(node.key)
                u.node(node.value)
            }
            &ast::ValueSpec as node => {
                u.exprs(node.values)
            }
            _ => {
                panic(fmt::sprintf("unhandled node: %T", node))
            }
        }
    }
}

// Scope keeps track of a certain scope and its declared names, as well as the
// outer (parent) scope.
struct Scope {
    outer: &Scope,
    objects: {string: &Object},
}

export function (mutable s: &Scope).lookup(name: string) -> &Object {
    {
        let obj = s.objects[name]
        if obj != nil {
            return obj
        }
    }
    if s.outer == nil {
        return nil
    }
    return s.outer.lookup(name)
}

// Object keeps track of a declared name, such as a variable or import.
struct Object {
    name: string,
    pos: token::Pos,
    num_uses: integer,
    used: [&Object],
}

function fprint(w: io::Writer, n: Node) {
    {
        let n = n
        when n is {
            &File as n => {
                let file = n
                let mutable seen_rewrite = ({[string; 3]: string})::new()
                fmt::fprintf(w, "// Code generated from _gen/%s%s.rules using 'go generate'; DO NOT EDIT.\n", n.arch.name_field, n.suffix)
                fmt::fprintf(w, "\npackage ssa\n")
                for path in ([string]) { "fmt", "internal/buildcfg", "math", "math/bits", "cmd/internal/obj", "cmd/compile/internal/base", "cmd/compile/internal/types", "cmd/compile/internal/ir" }.extend(n.arch.imports) {
                    fmt::fprintf(w, "import %q\n", path)
                }
                for f in n.body_base.list {
                    let f = assert_as<&Func>(f)
                    fmt::fprintf(w, "func rewrite%s%s%s%s(", f.kind, n.arch.name_field, n.suffix, f.suffix)
                    fmt::fprintf(w, "%c *%s) bool {\n", strings::to_lower(f.kind)[0], f.kind)
                    if f.kind == "Value" and f.arg_len > 0 {
                        {
                            let mutable i = f.arg_len - 1
                            while i >= 0 {
                                fmt::fprintf(w, "v_%d := v.Args[%d]\n", i, i)
                                i -= 1
                            }
                        }
                    }
                    for n in f.body_base.list {
                        fprint(w, n)
                        {
                            let (rr, ok) = try_as<&RuleRewrite>(n)
                            if ok {
                                let k = ([string; 3]) { normalize_match(rr.match, file.arch), normalize_whitespace(rr.cond), normalize_whitespace(rr.result) }
                                {
                                    let (prev, ok) = seen_rewrite[k]
                                    if ok {
                                        log::fatalf("duplicate rule %s, previously seen at %s\n", rr.loc, prev)
                                    }
                                }
                                seen_rewrite[k] = rr.loc
                            }
                        }
                    }
                    fmt::fprintf(w, "}\n")
                }
            }
            &Switch as n => {
                fmt::fprintf(w, "switch ")
                fprint(w, n.expr)
                fmt::fprintf(w, " {\n")
                for n in n.body_base.list {
                    fprint(w, n)
                }
                fmt::fprintf(w, "}\n")
            }
            &Case as n => {
                fmt::fprintf(w, "case ")
                fprint(w, n.expr)
                fmt::fprintf(w, ":\n")
                for n in n.body_base.list {
                    fprint(w, n)
                }
            }
            &RuleRewrite as n => {
                if *add_line {
                    fmt::fprintf(w, "// %s\n", n.loc)
                }
                fmt::fprintf(w, "// match: %s\n", n.match)
                if n.cond != "" {
                    fmt::fprintf(w, "// cond: %s\n", n.cond)
                }
                fmt::fprintf(w, "// result: %s\n", n.result)
                fmt::fprintf(w, "for %s {\n", n.check)
                let mutable n_commutative = 0
                for n in n.body_base.list {
                    {
                        let (mutable b, ok) = try_as<&CondBreak>(n)
                        if ok {
                            b.inside_commute_loop = n_commutative > 0
                        }
                    }
                    fprint(w, n)
                    {
                        let (loop_count, ok) = try_as<StartCommuteLoop>(n)
                        if ok {
                            if n_commutative != loop_count.depth {
                                panic("mismatch commute loop depth")
                            }
                            n_commutative += 1
                        }
                    }
                }
                fmt::fprintf(w, "return true\n")
                {
                    let mutable i = 0
                    while i < n_commutative {
                        fmt::fprintln(w, "}")
                        i += 1
                    }
                }
                if n.commute_depth > 0 and n.body_base.can_fail {
                    fmt::fprint(w, "break\n")
                }
                fmt::fprintf(w, "}\n")
            }
            &Declare as n => {
                fmt::fprintf(w, "%s := ", n.name)
                fprint(w, n.value)
                fmt::fprintln(w)
            }
            &CondBreak as n => {
                fmt::fprintf(w, "if ")
                fprint(w, n.cond)
                fmt::fprintf(w, " {\n")
                if n.inside_commute_loop {
                    fmt::fprintf(w, "continue")
                } else {
                    fmt::fprintf(w, "break")
                }
                fmt::fprintf(w, "\n}\n")
            }
            ast::Node as n => {
                print_config.fprint(w, empty_fset, n)
                {
                    let (_, ok) = try_as<ast::Stmt>(n)
                    if ok {
                        fmt::fprintln(w)
                    }
                }
            }
            StartCommuteLoop as n => {
                fmt::fprintf(w, "for _i%[1]d := 0; _i%[1]d <= 1; _i%[1]d, %[2]s_0, %[2]s_1 = _i%[1]d + 1, %[2]s_1, %[2]s_0 {\n", n.depth, n.v)
            }
            _ => {
                log::fatalf("cannot print %T", n)
            }
        }
    }
}

let mutable print_config = printer::Config { mode: printer::RAW_FORMAT }

let empty_fset = token::new_file_set()

// Node can be a Statement or an ast.Expr.
export interface Node {}

// Statement can be one of our high-level statement struct types, or an
// ast.Stmt under some limited circumstances.
export interface Statement {}

// BodyBase is shared by all of our statement pseudo-node types which can
// contain other statements.
export struct BodyBase {
    export list: [Statement],
    export can_fail: boolean,
}

function (mutable w: &BodyBase).add(node: Statement) {
    let mutable last: Statement = nil
    if w.list.length() > 0 {
        last = w.list[w.list.length() - 1]
    }
    {
        let (node, ok) = try_as<&CondBreak>(node)
        if ok {
            w.can_fail = true
            {
                let (mutable last, ok) = try_as<&CondBreak>(last)
                if ok {
                    last.cond = &ast::BinaryExpr { op: token::LOR, x: last.cond, y: node.cond }
                    return
                }
            }
        }
    }
    w.list = w.list.appending(node)
}

// predeclared contains globally known tokens that should not be redefined.
let predeclared: {string: boolean} = { "nil": true, "false": true, "true": true }

// BodyBase.declared reports if the body contains a Declare with the given name.
function (w: &BodyBase).declared(name: string) -> boolean {
    if predeclared[name] {
        return true
    }
    for s in w.list {
        {
            let (decl, ok) = try_as<&Declare>(s)
            if ok and decl.name == name {
                return true
            }
        }
    }
    return false
}

export struct File {
    export body_base: BodyBase,
    export arch: Arch,
    export suffix: string,
}

function (self_recv: &File).add(node: Statement) {
    self_recv.body_base.add(node)
}

function (self_recv: &File).declared(name: string) -> boolean {
    return self_recv.body_base.declared(name)
}

export struct Func {
    export body_base: BodyBase,
    export kind: string,
    export suffix: string,
    export arg_len: int32,
}

function (self_recv: &Func).add(node: Statement) {
    self_recv.body_base.add(node)
}

function (self_recv: &Func).declared(name: string) -> boolean {
    return self_recv.body_base.declared(name)
}

export struct Switch {
    export body_base: BodyBase,
    export expr: ast::Expr,
}

function (self_recv: &Switch).add(node: Statement) {
    self_recv.body_base.add(node)
}

function (self_recv: &Switch).declared(name: string) -> boolean {
    return self_recv.body_base.declared(name)
}

export struct Case {
    export body_base: BodyBase,
    export expr: ast::Expr,
}

function (self_recv: &Case).add(node: Statement) {
    self_recv.body_base.add(node)
}

function (self_recv: &Case).declared(name: string) -> boolean {
    return self_recv.body_base.declared(name)
}

export struct RuleRewrite {
    export body_base: BodyBase,
    export match: string,
    export cond: string,
    export result: string,
    export check: string,
    export alloc: integer,
    export loc: string,
    export commute_depth: integer,
}

function (self_recv: &RuleRewrite).add(node: Statement) {
    self_recv.body_base.add(node)
}

function (self_recv: &RuleRewrite).declared(name: string) -> boolean {
    return self_recv.body_base.declared(name)
}

export struct Declare {
    export name: string,
    export value: ast::Expr,
}

export struct CondBreak {
    export cond: ast::Expr,
    export inside_commute_loop: boolean,
}

export struct StartCommuteLoop {
    export depth: integer,
    export v: string,
}

// exprf parses a Go expression generated from fmt.Sprintf, panicking if an
// error occurs.
function exprf(format: string, a: [any]...) -> ast::Expr {
    let src = fmt::sprintf(format, a...)
    let (expr, err) = parser::parse_expr(src)
    if err != nil {
        log::fatalf("expr parse error on %q: %v", src, err)
    }
    return expr
}

// stmtf parses a Go statement generated from fmt.Sprintf. This function is only
// meant for simple statements that don't have a custom Statement node declared
// in this package, such as ast.ReturnStmt or ast.ExprStmt.
function stmtf(format: string, a: [any]...) -> Statement {
    let src = fmt::sprintf(format, a...)
    let fsrc = "package p\nfunc _() {\n" + src + "\n}\n"
    let (file, err) = parser::parse_file(token::new_file_set(), "", fsrc, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        log::fatalf("stmt parse error on %q: %v", src, err)
    }
    return (assert_as<&ast::FuncDecl>(file.decls[0])).body.list[0]
}

let reserved_names: {string: boolean} = { "v": true, "b": true, "config": true, "fe": true, "typ": true }

// declf constructs a simple "name := value" declaration,
// using exprf for its value.
// name must not be one of reservedNames.
// This helps prevent unintended shadowing and name clashes.
// To declare a reserved name, use declReserved.
function declf(loc: string, name: string, format: string, a: [any]...) -> &Declare {
    if reserved_names[name] {
        log::fatalf("rule %s uses the reserved name %s", loc, name)
    }
    return &Declare { name: name, value: exprf(format, a...) }
}

// decl_reserved is like declf, but the name must be one of reservedNames.
// Calls to declReserved should generally be static and top-level.
function decl_reserved(name: string, value: string) -> &Declare {
    if not reserved_names[name] {
        panic(fmt::sprintf("declReserved call does not use a reserved name: %q", name))
    }
    return &Declare { name: name, value: exprf("%s", value) }
}

// breakf constructs a simple "if cond { break }" statement, using exprf for its
// condition.
function breakf(format: string, a: [any]...) -> &CondBreak {
    return &CondBreak { cond: exprf(format, a...) }
}

function gen_block_rewrite(rule: Rule, arch: Arch, data: BlockData) -> &RuleRewrite {
    let mutable rr = &RuleRewrite { loc: rule.loc }
    (rr.match, rr.cond, rr.result) = rule.parse()
    let (_, _, mutable auxint, mutable aux, s) = extract(rr.match)
    if s.length() < data.controls {
        log::fatalf("incorrect number of arguments in %s, got %v wanted at least %v", rule, s.length(), data.controls)
    }
    let controls = s[..<data.controls]
    let mutable pos = ([string])::with_length(data.controls)
    for (i, arg) in controls {
        let cname = fmt::sprintf("b.Controls[%v]", i)
        if strings::contains(arg, "(") {
            let (mutable vname, expr) = split_name_expr(arg)
            if vname == "" {
                vname = fmt::sprintf("v_%v", i)
            }
            rr.body_base.add(declf(rr.loc, vname, "%s", cname))
            let (mutable p, op) = gen_match0(rr, arch, expr, vname, nil, false)
            if op != "" {
                let check = fmt::sprintf("%s.Op == %s", cname, op)
                if rr.check == "" {
                    rr.check = check
                } else {
                    rr.check += " && " + check
                }
            }
            if p == "" {
                p = vname + ".Pos"
            }
            pos[i] = p
        } else {
            rr.body_base.add(declf(rr.loc, arg, "%s", cname))
            pos[i] = arg + ".Pos"
        }
    }
    for e in (([struct { name: string, field: string, dcl_type: string }]) { struct { name: string, field: string, dcl_type: string } { name: auxint, field: "AuxInt", dcl_type: data.aux_int_type() }, struct { name: string, field: string, dcl_type: string } { name: aux, field: "Aux", dcl_type: data.aux_type() } }) {
        if e.name == "" {
            continue
        }
        if e.dcl_type == "" {
            log::fatalf("op %s has no declared type for %s", data.name, e.field)
        }
        if not token::is_identifier(e.name) or rr.body_base.declared(e.name) {
            rr.body_base.add(breakf("%sTo%s(b.%s) != %s", un_title(e.field), title(e.dcl_type), e.field, e.name))
        } else {
            rr.body_base.add(declf(rr.loc, e.name, "%sTo%s(b.%s)", un_title(e.field), title(e.dcl_type), e.field))
        }
    }
    if rr.cond != "" {
        rr.body_base.add(breakf("!(%s)", rr.cond))
    }
    let (outop, _, _re_3_2, _re_4_3, t) = extract(rr.result)
    auxint = _re_3_2
    aux = _re_4_3
    let (block_name, outdata) = get_block_info(outop, arch)
    if t.length() < outdata.controls {
        log::fatalf("incorrect number of output arguments in %s, got %v wanted at least %v", rule, s.length(), outdata.controls)
    }
    let succs = s[data.controls..]
    let newsuccs = t[outdata.controls..]
    let mutable m = ({string: boolean})::new()
    for succ in succs {
        if m[succ] {
            log::fatalf("can't have a repeat successor name %s in %s", succ, rule)
        }
        m[succ] = true
    }
    for succ in newsuccs {
        if not m[succ] {
            log::fatalf("unknown successor %s in %s", succ, rule)
        }
        m.remove(succ)
    }
    if m.length() != 0 {
        log::fatalf("unmatched successors %v in %s", m, rule)
    }
    let mutable gen_controls: [string; 2] = ([string; 2])::zero()
    for (i, control) in t[..<outdata.controls] {
        let mutable newpos = "b.Pos"
        if i < pos.length() and pos[i] != "" {
            newpos = pos[i]
        }
        gen_controls[i] = gen_result0(rr, arch, control, false, false, newpos, nil)
    }
    when outdata.controls is {
        0 => {
            rr.body_base.add(stmtf("b.Reset(%s)", block_name))
        }
        1 => {
            rr.body_base.add(stmtf("b.resetWithControl(%s, %s)", block_name, gen_controls[0]))
        }
        2 => {
            rr.body_base.add(stmtf("b.resetWithControl2(%s, %s, %s)", block_name, gen_controls[0], gen_controls[1]))
        }
        _ => {
            log::fatalf("too many controls: %d", outdata.controls)
        }
    }
    if auxint != "" {
        rr.body_base.add(stmtf("b.AuxInt = %sToAuxInt(%s)", un_title(outdata.aux_int_type()), auxint))
    }
    if aux != "" {
        rr.body_base.add(stmtf("b.Aux = %sToAux(%s)", un_title(outdata.aux_type()), aux))
    }
    let mutable succ_changed = false
    {
        let mutable i = 0
        while i < succs.length() {
            if succs[i] != newsuccs[i] {
                succ_changed = true
            }
            i += 1
        }
    }
    if succ_changed {
        if succs.length() != 2 {
            log::fatalf("changed successors, len!=2 in %s", rule)
        }
        if succs[0] != newsuccs[1] or succs[1] != newsuccs[0] {
            log::fatalf("can only handle swapped successors in %s", rule)
        }
        rr.body_base.add(stmtf("b.swapSuccessors()"))
    }
    if *gen_log {
        rr.body_base.add(stmtf("logRule(%q)", rule.loc))
    }
    return rr
}

// gen_match returns the variable whose source position should be used for the
// result (or "" if no opinion), and a boolean that reports whether the match can fail.
function gen_match(rr: &RuleRewrite, arch: Arch, match: string, pregen_top: boolean) -> (string, string) {
    let cnt = var_count(rr)
    return gen_match0(rr, arch, match, "v", cnt, pregen_top)
}

function gen_match0(mutable rr: &RuleRewrite, arch: Arch, match: string, v: string, cnt: {string: integer}, pregen_top: boolean) -> (string, string) {
    let mutable pos: string = ""
    let mutable check_op: string = ""
    if match[0] != '(' or match[match.length() - 1] != ')' {
        log::fatalf("%s: non-compound expr in genMatch0: %q", rr.loc, match)
    }
    let (op, oparch, typ, auxint, aux, mutable args) = parse_value(match, arch, rr.loc)
    check_op = fmt::sprintf("Op%s%s", oparch, op.name)
    if op.fault_on_nil_arg0 or op.fault_on_nil_arg1 {
        pos = v + ".Pos"
    }
    if op.arg_length == -1 {
        let l = args.length()
        if l == 0 or args[l - 1] != "___" {
            rr.body_base.add(breakf("len(%s.Args) != %d", v, l))
        } else if l > 1 and args[l - 1] == "___" {
            rr.body_base.add(breakf("len(%s.Args) < %d", v, l - 1))
        }
    }
    for e in (([struct { name: string, field: string, dcl_type: string }]) { struct { name: string, field: string, dcl_type: string } { name: typ, field: "Type", dcl_type: "*types.Type" }, struct { name: string, field: string, dcl_type: string } { name: auxint, field: "AuxInt", dcl_type: op.aux_int_type() }, struct { name: string, field: string, dcl_type: string } { name: aux, field: "Aux", dcl_type: op.aux_type() } }) {
        if e.name == "" {
            continue
        }
        if e.dcl_type == "" {
            log::fatalf("op %s has no declared type for %s", op.name, e.field)
        }
        if not token::is_identifier(e.name) or rr.body_base.declared(e.name) {
            when e.field is {
                "Aux" => {
                    rr.body_base.add(breakf("auxTo%s(%s.%s) != %s", title(e.dcl_type), v, e.field, e.name))
                }
                "AuxInt" => {
                    rr.body_base.add(breakf("auxIntTo%s(%s.%s) != %s", title(e.dcl_type), v, e.field, e.name))
                }
                "Type" => {
                    rr.body_base.add(breakf("%s.%s != %s", v, e.field, e.name))
                }
            }
        } else {
            when e.field is {
                "Aux" => {
                    rr.body_base.add(declf(rr.loc, e.name, "auxTo%s(%s.%s)", title(e.dcl_type), v, e.field))
                }
                "AuxInt" => {
                    rr.body_base.add(declf(rr.loc, e.name, "auxIntTo%s(%s.%s)", title(e.dcl_type), v, e.field))
                }
                "Type" => {
                    rr.body_base.add(declf(rr.loc, e.name, "%s.%s", v, e.field))
                }
            }
        }
    }
    let mutable commutative = op.commutative
    if commutative {
        if args[0] == args[1] {
            commutative = false
        }
        if cnt[args[0]] == 1 and cnt[args[1]] == 1 {
            commutative = false
        }
    }
    if not pregen_top {
        {
            let mutable n = args.length() - 1
            while n > 0 {
                let a = args[n]
                if a == "_" {
                    n -= 1
                    continue
                }
                if not rr.body_base.declared(a) and token::is_identifier(a) and not (commutative and args.length() == 2) {
                    rr.body_base.add(declf(rr.loc, a, "%s.Args[%d]", v, n))
                    args = args[..<n]
                } else {
                    rr.body_base.add(stmtf("_ = %s.Args[%d]", v, n))
                }
                break
                n -= 1
            }
        }
    }
    if commutative and not pregen_top {
        {
            let mutable i = 0
            while i <= 1 {
                let vname = fmt::sprintf("%s_%d", v, i)
                rr.body_base.add(declf(rr.loc, vname, "%s.Args[%d]", v, i))
                i += 1
            }
        }
    }
    if commutative {
        rr.body_base.add(StartCommuteLoop { depth: rr.commute_depth, v: v })
        rr.commute_depth += 1
    }
    for (i, arg) in args {
        if arg == "_" {
            continue
        }
        let mutable rhs: string = ""
        if (commutative and i < 2) or pregen_top {
            rhs = fmt::sprintf("%s_%d", v, i)
        } else {
            rhs = fmt::sprintf("%s.Args[%d]", v, i)
        }
        if not strings::contains(arg, "(") {
            if rr.body_base.declared(arg) {
                rr.body_base.add(breakf("%s != %s", arg, rhs))
            } else {
                if arg != rhs {
                    rr.body_base.add(declf(rr.loc, arg, "%s", rhs))
                }
            }
            continue
        }
        let (mutable argname, expr) = split_name_expr(arg)
        if argname == "" {
            argname = fmt::sprintf("%s_%d", v, i)
        }
        if argname == "b" {
            log::fatalf("don't name args 'b', it is ambiguous with blocks")
        }
        if argname != rhs {
            rr.body_base.add(declf(rr.loc, argname, "%s", rhs))
        }
        let bexpr = exprf("%s.Op != addLater", argname)
        rr.body_base.add(&CondBreak { cond: bexpr })
        let (arg_pos, arg_check_op) = gen_match0(rr, arch, expr, argname, cnt, false)
        (assert_as<&ast::Ident>((assert_as<&ast::BinaryExpr>(bexpr)).y)).name = arg_check_op
        if arg_pos != "" {
            pos = arg_pos
        }
    }
    return (pos, check_op)
}

function gen_result(mutable rr: &RuleRewrite, arch: Arch, mutable result: string, pos: string) {
    let move = result[0] == '@'
    if move {
        let s = strings::split_n(result[1..], " ", 2)
        rr.body_base.add(stmtf("b = %s", s[0]))
        result = s[1]
    }
    if result[0] == '{' {
        rr.body_base.add(stmtf("v.copyOf(%s)", result[1..<result.length() - 1]))
        return
    }
    let cse = ({string: string})::new()
    gen_result0(rr, arch, result, true, move, pos, cse)
}

function gen_result0(mutable rr: &RuleRewrite, arch: Arch, mutable result: string, top: boolean, move: boolean, pos: string, mutable cse: {string: string}) -> string {
    let (resname, expr) = split_name_expr(result)
    result = expr
    if result[0] != '(' {
        if top {
            rr.body_base.add(stmtf("v.copyOf(%s)", result))
        }
        return result
    }
    let w = normalize_whitespace(result)
    {
        let prev = cse[w]
        if prev != "" {
            return prev
        }
    }
    let (op, oparch, mutable typ, auxint, aux, args) = parse_value(result, arch, rr.loc)
    let type_override = typ != ""
    if typ == "" and op.typ != "" {
        typ = type_name(op.typ)
    }
    let mutable v = "v"
    if top and not move {
        rr.body_base.add(stmtf("v.reset(Op%s%s)", oparch, op.name))
        if type_override {
            rr.body_base.add(stmtf("v.Type = %s", typ))
        }
    } else {
        if typ == "" {
            log::fatalf("sub-expression %s (op=Op%s%s) at %s must have a type", result, oparch, op.name, rr.loc)
        }
        if resname == "" {
            v = fmt::sprintf("v%d", rr.alloc)
        } else {
            v = resname
        }
        rr.alloc += 1
        rr.body_base.add(declf(rr.loc, v, "b.NewValue0(%s, Op%s%s, %s)", pos, oparch, op.name, typ))
        if move and top {
            rr.body_base.add(stmtf("v.copyOf(%s)", v))
        }
    }
    if auxint != "" {
        rr.body_base.add(stmtf("%s.AuxInt = %sToAuxInt(%s)", v, un_title(op.aux_int_type()), auxint))
    }
    if aux != "" {
        rr.body_base.add(stmtf("%s.Aux = %sToAux(%s)", v, un_title(op.aux_type()), aux))
    }
    let mutable all = &strings::Builder {}
    for (i, arg) in args {
        let x = gen_result0(rr, arch, arg, false, move, pos, cse)
        if i > 0 {
            all.write_string(", ")
        }
        all.write_string(x)
    }
    when args.length() is {
        0 => {
        }
        1 => {
            rr.body_base.add(stmtf("%s.AddArg(%s)", v, all.string()))
        }
        2 | 3 | 4 | 5 | 6 => {
            rr.body_base.add(stmtf("%s.AddArg%d(%s)", v, args.length(), all.string()))
        }
        _ => {
            rr.body_base.add(stmtf("%s.AddArgs(%s)", v, all.string()))
        }
    }
    if cse != nil {
        cse[w] = v
    }
    return v
}

function split(mutable s: string) -> [string] {
    let mutable r: [string] = nil
    label 'outer:
    while s != "" {
        let mutable d = 0
        let mutable open: byte = 0
        let mutable close: byte = 0
        let mutable nonsp = false
        {
            let mutable i = 0
            while i < s.length() {
                when {
                    d == 0 and s[i] == '(' => {
                        (open, close) = ('(', ')')
                        d += 1
                    }
                    d == 0 and s[i] == '<' => {
                        (open, close) = ('<', '>')
                        d += 1
                    }
                    d == 0 and s[i] == '[' => {
                        (open, close) = ('[', ']')
                        d += 1
                    }
                    d == 0 and s[i] == '{' => {
                        (open, close) = ('{', '}')
                        d += 1
                    }
                    d == 0 and (s[i] == ' ' or s[i] == '\t') => {
                        if nonsp {
                            r = r.appending(strings::trim_space(s[..<i]))
                            s = s[i..]
                            continue 'outer
                        }
                    }
                    d > 0 and s[i] == open => {
                        d += 1
                    }
                    d > 0 and s[i] == close => {
                        d -= 1
                    }
                    s[i] == ':' => {
                        nonsp = true
                        while i + 1 < s.length() and (s[i + 1] == ' ' or s[i + 1] == '\t') {
                            i += 1
                        }
                    }
                    _ => {
                        nonsp = true
                    }
                }
                i += 1
            }
        }
        if d != 0 {
            log::fatalf("imbalanced expression: %q", s)
        }
        if nonsp {
            r = r.appending(strings::trim_space(s))
        }
        break
    }
    return r
}

// is_block reports whether this op is a block opcode.
function is_block(name: string, arch: Arch) -> boolean {
    for b in generic_blocks {
        if b.name == name {
            return true
        }
    }
    for b in arch.blocks {
        if b.name == name {
            return true
        }
    }
    return false
}

function extract(mutable val: string) -> (string, string, string, string, [string]) {
    let mutable op: string = ""
    let mutable typ: string = ""
    let mutable auxint: string = ""
    let mutable aux: string = ""
    let mutable args: [string] = nil
    val = val[1..<val.length() - 1]
    let s = split(val)
    op = s[0]
    for a in s[1..] {
        when a[0] is {
            '<' => {
                typ = a[1..<a.length() - 1]
            }
            '[' => {
                auxint = a[1..<a.length() - 1]
            }
            '{' => {
                aux = a[1..<a.length() - 1]
            }
            _ => {
                args = args.appending(a)
            }
        }
    }
    return (op, typ, auxint, aux, args)
}

// parse_value parses a parenthesized value from a rule.
// The value can be from the match or the result side.
// It returns the op and unparsed strings for typ, auxint, and aux restrictions and for all args.
// oparch is the architecture that op is located in, or "" for generic.
function parse_value(val: string, arch: Arch, loc: string) -> (OpData, string, string, string, string, [string]) {
    let mutable op = OpData {}
    let mutable oparch: string = ""
    let mutable typ: string = ""
    let mutable auxint: string = ""
    let mutable aux: string = ""
    let mutable args: [string] = nil
    let mutable s: string = ""
    (s, typ, auxint, aux, args) = extract(val)
    let match = function(x: OpData, strict: boolean, archname: string) -> boolean {
        if x.name != s {
            return false
        }
        if x.arg_length != -1 and x.arg_length as integer != args.length() and (args.length() != 1 or args[0] != "...") {
            if strict {
                return false
            }
            log::printf("%s: op %s (%s) should have %d args, has %d", loc, s, archname, x.arg_length, args.length())
        }
        return true
    }
    for x in generic_ops {
        if match(x, true, "generic") {
            op = x
            break
        }
    }
    for x in arch.ops {
        if arch.name_field != "generic" and match(x, true, arch.name_field) {
            if op.name != "" {
                log::fatalf("%s: matches for op %s found in both generic and %s", loc, op.name, arch.name_field)
            }
            op = x
            oparch = arch.name_field
            break
        }
    }
    if op.name == "" {
        for x in generic_ops {
            match(x, false, "generic")
        }
        for x in arch.ops {
            match(x, false, arch.name_field)
        }
        log::fatalf("%s: unknown op %s", loc, s)
    }
    if auxint != "" and not op_has_aux_int(op) {
        log::fatalf("%s: op %s %s can't have auxint", loc, op.name, op.aux)
    }
    if aux != "" and not op_has_aux(op) {
        log::fatalf("%s: op %s %s can't have aux", loc, op.name, op.aux)
    }
    return (op, oparch, typ, auxint, aux, args)
}

function op_has_aux_int(op: OpData) -> boolean {
    when op.aux is {
        "Bool" | "Int8" | "Int16" | "Int32" | "Int64" | "Int128" | "UInt8" | "Float32" | "Float64" | "SymOff" | "CallOff" | "SymValAndOff" | "TypSize" | "ARM64BitField" | "FlagConstant" | "CCop" | "PanicBoundsC" | "PanicBoundsCC" | "ARM64ConditionalParams" | "SizeAndAlign" => {
            return true
        }
    }
    return false
}

function op_has_aux(op: OpData) -> boolean {
    when op.aux is {
        "String" | "Sym" | "SymOff" | "Call" | "CallOff" | "SymValAndOff" | "Typ" | "TypSize" | "S390XCCMask" | "S390XRotateParams" | "PanicBoundsC" | "PanicBoundsCC" | "SizeAndAlign" => {
            return true
        }
    }
    return false
}

// split_name_expr splits s-expr arg, possibly prefixed by "name:",
// into name and the unprefixed expression.
// For example, "x:(Foo)" yields "x", "(Foo)",
// and "(Foo)" yields "", "(Foo)".
function split_name_expr(arg: string) -> (string, string) {
    let colon = strings::index(arg, ":")
    if colon < 0 {
        return ("", arg)
    }
    let openparen = strings::index(arg, "(")
    if openparen < 0 {
        log::fatalf("splitNameExpr(%q): colon but no open parens", arg)
    }
    if colon > openparen {
        return ("", arg)
    }
    return (arg[..<colon], strings::trim_space(arg[colon + 1..]))
}

function get_block_info(op: string, arch: Arch) -> (string, BlockData) {
    for b in generic_blocks {
        if b.name == op {
            return ("Block" + op, b)
        }
    }
    for b in arch.blocks {
        if b.name == op {
            return ("Block" + arch.name_field + op, b)
        }
    }
    log::fatalf("could not find block data for %s", op)
    panic("unreachable")
}

// type_name returns the string to use to generate a type.
function type_name(typ: string) -> string {
    if typ[0] == '(' {
        let ts = strings::split(typ[1..<typ.length() - 1], ",")
        if ts.length() != 2 {
            log::fatalf("Tuple expect 2 arguments")
        }
        return "types.NewTuple(" + type_name(ts[0]) + ", " + type_name(ts[1]) + ")"
    }
    when typ is {
        "Flags" | "Mem" | "Void" | "Int128" => {
            return "types.Type" + typ
        }
        _ => {
            return "typ." + typ
        }
    }
}

// balance returns the number of unclosed '(' characters in s.
// If a ')' appears without a corresponding '(', balance returns -1.
function balance(s: string) -> integer {
    let mutable balance = 0
    for c in s {
        when c is {
            '(' => {
                balance += 1
            }
            ')' => {
                balance -= 1
                if balance < 0 {
                    return -1
                }
            }
        }
    }
    return balance
}

// find_all_opcode is a function to find the opcode portion of s-expressions.
let find_all_opcode = regexp::must_compile("[(](\\w+[|])+\\w+[)]").find_all_string_index

// exclude_from_expansion reports whether the substring s[idx[0]:idx[1]] in a rule
// should be disregarded as a candidate for | expansion.
// It uses simple syntactic checks to see whether the substring
// is inside an AuxInt expression or inside the && conditions.
function exclude_from_expansion(s: string, idx: [integer]) -> boolean {
    let left = s[..<idx[0]]
    if strings::last_index_byte(left, '[') > strings::last_index_byte(left, ']') {
        return true
    }
    let right = s[idx[1]..]
    if strings::contains(left, "&&") and strings::contains(right, "=>") {
        return true
    }
    return false
}

// expand_or converts a rule into multiple rules by expanding | ops.
function expand_or(r: string) -> [string] {
    let mutable n = 1
    for idx in find_all_opcode(r, -1) {
        if exclude_from_expansion(r, idx) {
            continue
        }
        let s = r[idx[0]..<idx[1]]
        let c = strings::count(s, "|") + 1
        if c == 1 {
            continue
        }
        if n > 1 and n != c {
            log::fatalf("'|' count doesn't match in %s: both %d and %d\n", r, n, c)
        }
        n = c
    }
    if n == 1 {
        return [r]
    }
    let mutable res = ([string])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            let mutable buf = &strings::Builder {}
            let mutable x = 0
            for idx in find_all_opcode(r, -1) {
                if exclude_from_expansion(r, idx) {
                    continue
                }
                buf.write_string(r[x..<idx[0]])
                let s = r[idx[0] + 1..<idx[1] - 1]
                buf.write_string(strings::split(s, "|")[i])
                x = idx[1]
            }
            buf.write_string(r[x..])
            res[i] = buf.string()
            i += 1
        }
    }
    return res
}

// var_count returns a map which counts the number of occurrences of
// Value variables in the s-expression rr.Match and the Go expression rr.Cond.
function var_count(rr: &RuleRewrite) -> {string: integer} {
    let mutable cnt = ({string: integer})::new()
    var_count1(rr.loc, rr.match, cnt)
    if rr.cond != "" {
        let (expr, err) = parser::parse_expr(rr.cond)
        if err != nil {
            log::fatalf("%s: failed to parse cond %q: %v", rr.loc, rr.cond, err)
        }
        ast::inspect(expr, function(n: ast::Node) -> boolean {
            {
                let (id, ok) = try_as<&ast::Ident>(n)
                if ok {
                    cnt[id.name] += 1
                }
            }
            return true
        })
    }
    return cnt
}

function var_count1(loc: string, m: string, mutable cnt: {string: integer}) {
    if m[0] == '<' or m[0] == '[' or m[0] == '{' {
        return
    }
    if token::is_identifier(m) {
        cnt[m] += 1
        return
    }
    let (name, expr) = split_name_expr(m)
    if name != "" {
        cnt[name] += 1
    }
    if expr[0] != '(' or expr[expr.length() - 1] != ')' {
        log::fatalf("%s: non-compound expr in varCount1: %q", loc, expr)
    }
    let s = split(expr[1..<expr.length() - 1])
    for arg in s[1..] {
        var_count1(loc, arg, cnt)
    }
}

// normalize_whitespace replaces 2+ whitespace sequences with a single space.
function normalize_whitespace(mutable x: string) -> string {
    x = strings::join(strings::fields(x), " ")
    x = strings::replace_all(x, "( ", "(")
    x = strings::replace_all(x, " )", ")")
    x = strings::replace_all(x, "[ ", "[")
    x = strings::replace_all(x, " ]", "]")
    x = strings::replace_all(x, ")=>", ") =>")
    return x
}

// op_is_commutative reports whether op s is commutative.
function op_is_commutative(op: string, arch: Arch) -> boolean {
    for x in generic_ops {
        if op == x.name {
            if x.commutative {
                return true
            }
            break
        }
    }
    if arch.name_field != "generic" {
        for x in arch.ops {
            if op == x.name {
                if x.commutative {
                    return true
                }
                break
            }
        }
    }
    return false
}

function normalize_match(m: string, arch: Arch) -> string {
    if token::is_identifier(m) {
        return m
    }
    let (op, typ, auxint, aux, mutable args) = extract(m)
    if op_is_commutative(op, arch) {
        if args[1] < args[0] {
            (args[0], args[1]) = (args[1], args[0])
        }
    }
    let mutable s = &strings::Builder {}
    fmt::fprintf(s, "%s <%s> [%s] {%s}", op, typ, auxint, aux)
    for arg in args {
        let (prefix, expr) = split_name_expr(arg)
        fmt::fprint(s, " ", prefix, normalize_match(expr, arch))
    }
    return s.string()
}

function parse_ellipsis_rules(rules: [Rule], arch: Arch) -> (string, boolean) {
    if rules.length() != 1 {
        for r in rules {
            if strings::contains(r.rule, "...") {
                log::fatalf("%s: found ellipsis in rule, but there are other rules with the same op", r.loc)
            }
        }
        return ("", false)
    }
    let rule = rules[0]
    let (match, cond, result) = rule.parse()
    if cond != "" or not is_ellipsis_value(match) or not is_ellipsis_value(result) {
        if strings::contains(rule.rule, "...") {
            log::fatalf("%s: found ellipsis in non-ellipsis rule", rule.loc)
        }
        check_ellipsis_rule_candidate(rule, arch)
        return ("", false)
    }
    let (op, oparch, _, _, _, _) = parse_value(result, arch, rule.loc)
    return (fmt::sprintf("Op%s%s", oparch, op.name), true)
}

// is_ellipsis_value reports whether s is of the form (OpX ...).
function is_ellipsis_value(s: string) -> boolean {
    if s.length() < 2 or s[0] != '(' or s[s.length() - 1] != ')' {
        return false
    }
    let c = split(s[1..<s.length() - 1])
    if c.length() != 2 or c[1] != "..." {
        return false
    }
    return true
}

function check_ellipsis_rule_candidate(rule: Rule, arch: Arch) {
    let (match, cond, result) = rule.parse()
    if cond != "" {
        return
    }
    let (op, _, _, auxint, aux, args) = parse_value(match, arch, rule.loc)
    let mutable auxint2: string = ""
    let mutable aux2: string = ""
    let mutable args2: [string] = nil
    let mutable using_copy: string = ""
    let mutable eop = OpData {}
    if result[0] != '(' {
        args2 = [result]
        using_copy = " using Copy"
    } else {
        (eop, _, _, auxint2, aux2, args2) = parse_value(result, arch, rule.loc)
    }
    if aux != aux2 or auxint != auxint2 or args.length() != args2.length() {
        return
    }
    if strings::contains(rule.rule, "=>") and op.aux != eop.aux {
        return
    }
    for i in 0..<args.length() {
        if args[i] != args2[i] {
            return
        }
    }
    when {
        op_has_aux(op) and aux == "" and aux2 == "" => {
            fmt::printf("%s: rule silently zeros aux, either copy aux or explicitly zero\n", rule.loc)
        }
        op_has_aux_int(op) and auxint == "" and auxint2 == "" => {
            fmt::printf("%s: rule silently zeros auxint, either copy auxint or explicitly zero\n", rule.loc)
        }
        _ => {
            fmt::printf("%s: possible ellipsis rule candidate%s: %q\n", rule.loc, using_copy, rule.rule)
        }
    }
}

function op_by_name(arch: Arch, mutable name: string) -> OpData {
    name = name[2..]
    for x in generic_ops {
        if name == x.name {
            return x
        }
    }
    if arch.name_field != "generic" {
        name = name[arch.name_field.length()..]
        for x in arch.ops {
            if name == x.name {
                return x
            }
        }
    }
    log::fatalf("failed to find op named %s in arch %s", name, arch.name_field)
    panic("unreachable")
}

// OpData.aux_type returns the Go type that this operation should store in its aux field.
function (op: OpData).aux_type() -> string {
    when op.aux is {
        "String" => {
            return "string"
        }
        "Sym" => {
            return "Sym"
        }
        "SymOff" => {
            return "Sym"
        }
        "Call" => {
            return "Call"
        }
        "CallOff" => {
            return "Call"
        }
        "SymValAndOff" => {
            return "Sym"
        }
        "Typ" => {
            return "*types.Type"
        }
        "TypSize" => {
            return "*types.Type"
        }
        "S390XCCMask" => {
            return "s390x.CCMask"
        }
        "S390XRotateParams" => {
            return "s390x.RotateParams"
        }
        "PanicBoundsC" => {
            return "PanicBoundsC"
        }
        "PanicBoundsCC" => {
            return "PanicBoundsCC"
        }
        "SizeAndAlign" => {
            return "int64"
        }
        _ => {
            return "invalid"
        }
    }
}

// OpData.aux_int_type returns the Go type that this operation should store in its auxInt field.
function (op: OpData).aux_int_type() -> string {
    when op.aux is {
        "Bool" => {
            return "bool"
        }
        "Int8" => {
            return "int8"
        }
        "Int16" => {
            return "int16"
        }
        "Int32" => {
            return "int32"
        }
        "Int64" => {
            return "int64"
        }
        "Int128" => {
            return "int128"
        }
        "UInt8" => {
            return "uint8"
        }
        "Float32" => {
            return "float32"
        }
        "Float64" => {
            return "float64"
        }
        "CallOff" => {
            return "int32"
        }
        "SymOff" => {
            return "int32"
        }
        "SymValAndOff" => {
            return "ValAndOff"
        }
        "TypSize" => {
            return "int64"
        }
        "CCop" => {
            return "Op"
        }
        "FlagConstant" => {
            return "flagConstant"
        }
        "ARM64BitField" => {
            return "arm64BitField"
        }
        "ARM64ConditionalParams" => {
            return "arm64ConditionalParams"
        }
        "PanicBoundsC" | "PanicBoundsCC" => {
            return "int64"
        }
        "SizeAndAlign" => {
            return "int64"
        }
        _ => {
            return "invalid"
        }
    }
}

// BlockData.aux_type returns the Go type that this block should store in its aux field.
function (b: BlockData).aux_type() -> string {
    when b.aux is {
        "Sym" => {
            return "Sym"
        }
        "S390XCCMask" | "S390XCCMaskInt8" | "S390XCCMaskUint8" => {
            return "s390x.CCMask"
        }
        "S390XRotateParams" => {
            return "s390x.RotateParams"
        }
        _ => {
            return "invalid"
        }
    }
}

// BlockData.aux_int_type returns the Go type that this block should store in its auxInt field.
function (b: BlockData).aux_int_type() -> string {
    when b.aux is {
        "S390XCCMaskInt8" => {
            return "int8"
        }
        "S390XCCMaskUint8" => {
            return "uint8"
        }
        "Int64" => {
            return "int64"
        }
        _ => {
            return "invalid"
        }
    }
}

function title(mutable s: string) -> string {
    {
        let i = strings::index(s, ".")
        if i >= 0 {
            when strings::to_lower(s[..<i]) is {
                "s390x" => {
                    s = s[..<i] + s[i + 1..]
                }
                _ => {
                    s = s[i + 1..]
                }
            }
        }
    }
    return strings::title(s)
}

function un_title(mutable s: string) -> string {
    {
        let i = strings::index(s, ".")
        if i >= 0 {
            when strings::to_lower(s[..<i]) is {
                "s390x" => {
                    s = s[..<i] + s[i + 1..]
                }
                _ => {
                    s = s[i + 1..]
                }
            }
        }
    }
    return strings::to_lower(s[..<1]) + s[1..]
}
