// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/_mkmalloc/mkmalloc.x
module main

import bytes
import flag
import fmt
import go.ast
import go.format
import go.parser
import go.token
import log
import os
import strings
import "golang.org/x/tools/go/ast/astutil"
import runtime._mkmalloc.astutil as internalastutil
import unsafe as _

let stdout = flag::bool_val("stdout", false, "write sizeclasses source to stdout instead of sizeclasses.go")

//x:linkname make_size_to_size_class runtime/_mkmalloc.makeSizeToSizeClass
function make_size_to_size_class(classes: [Class]) -> [uint8] {
    let mutable sc = 0 as uint8
    let mutable ret = ([uint8])::with_length(BENCHMARK_MAX + 1)
    for i in 0..<ret.length() {
        if i > classes[sc].size {
            sc += 1
        }
        ret[i] = sc
    }
    return ret
}

function main() {
    log::set_flags(0)
    log::set_prefix("mkmalloc: ")
    let classes = make_classes()
    let size_to_size_class = make_size_to_size_class(classes)
    if *stdout {
        {
            let (_, err) = os::stdout.write(must_format(generate_size_classes(classes)))
            if err != nil {
                log::fatal(err)
            }
        }
        return
    }
    let sizeclasesesfile = "../../internal/runtime/gc/sizeclasses.go"
    {
        let err = os::write_file(sizeclasesesfile, must_format(generate_size_classes(classes)), 0o666)
        if err != nil {
            log::fatal(err)
        }
    }
    let outfile = "../malloc_generated.go"
    {
        let err = os::write_file(outfile, must_format(inline(specialized_malloc_config(classes, size_to_size_class))), 0o666)
        if err != nil {
            log::fatal(err)
        }
    }
    let tablefile = "../malloc_tables_generated.go"
    {
        let err = os::write_file(tablefile, must_format(generate_table(size_to_size_class)), 0o666)
        if err != nil {
            log::fatal(err)
        }
    }
    let benchmark_file = "../malloc_bench_generated_test.go"
    {
        let err = os::write_file(benchmark_file, must_format(inline(benchmark_config(classes, size_to_size_class)).extend(generate_top_benchmark(classes, size_to_size_class) as [byte])), 0o666)
        if err != nil {
            log::fatal(err)
        }
    }
}

//x:linkname with_line_numbers runtime/_mkmalloc.withLineNumbers
// with_line_numbers returns b with line numbers added to help debugging.
function with_line_numbers(b: [byte]) -> [byte] {
    let mutable buf = bytes::Buffer {}
    let mutable i = 1
    for line in bytes::lines(b) {
        fmt::fprintf(&buf, "%d: %s", i, line)
        i += 1
    }
    return buf.bytes()
}

//x:linkname must_format runtime/_mkmalloc.mustFormat
// must_format formats the input source, or exits if there's an error.
function must_format(b: [byte]) -> [byte] {
    let (formatted, err) = format::source(b)
    if err != nil {
        log::fatalf("error formatting source: %v\nsource:\n%s\n", err, with_line_numbers(b))
    }
    return formatted
}

// GeneratorConfig is the configuration for the generator. It uses the given file to find
// its templates, and generates each of the functions specified by specs.
struct GeneratorConfig {
    file: string,
    specs: [Spec],
}

// Spec is the specification for a function for the inliner to produce. The function gets
// the given name, and is produced by starting with the function with the name given by
// templateFunc and applying each of the ops.
struct Spec {
    name: string,
    template_func: string,
    ops: [Op],
}

// ReplacementKind specifies the operation to ben done by a op.
type ReplacementKind = integer

const INLINE_FUNC: ReplacementKind = 0

const SUB_BASIC_LIT: ReplacementKind = 1

const FOLD_CONDITION: ReplacementKind = 2

const SUB_IDENT: ReplacementKind = 3

const DELETE_CONST: ReplacementKind = 4

// Op is a single inlining operation for the inliner. Any calls to the function
// from are replaced with the inlined body of to. For non-functions, uses of from are
// replaced with the basic literal expression given by to.
struct Op {
    kind: ReplacementKind,
    from: string,
    to: string,
}

//x:linkname small_scan_no_header_sc_func_name runtime/_mkmalloc.smallScanNoHeaderSCFuncName
function small_scan_no_header_sc_func_name(sc: uint8, sc_max: uint8) -> string {
    if sc == 0 or sc > sc_max {
        return "mallocPanic"
    }
    return fmt::sprintf("mallocgcSmallScanNoHeaderSC%d", sc)
}

const TINY_FUNC_NAME = "mallocgcTinySC2"

//x:linkname small_no_scan_sc_func_name runtime/_mkmalloc.smallNoScanSCFuncName
function small_no_scan_sc_func_name(sc: uint8, sc_max: uint8) -> string {
    if sc < 2 or sc > sc_max {
        return "mallocPanic"
    }
    return fmt::sprintf("mallocgcSmallNoScanSC%d", sc)
}

//x:linkname specialized_malloc_config runtime/_mkmalloc.specializedMallocConfig
// specialized_malloc_config produces an inlining config to stamp out the definitions of the size-specialized
// malloc functions to be written by mkmalloc.
function specialized_malloc_config(classes: [Class], size_to_size_class: [uint8]) -> GeneratorConfig {
    let mutable config = GeneratorConfig { file: "../malloc_stubs.go" }
    let sc_max = size_to_size_class[SPECIALIZED_MALLOC_MAX]
    let str = fmt::sprint
    {
        const NOSCAN = 0
        {
            let mutable sc = 0 as uint8
            while sc <= sc_max {
                if sc == 0 {
                    sc += 1
                    continue
                }
                let name = small_scan_no_header_sc_func_name(sc, sc_max)
                let elemsize = classes[sc].size
                config.specs = config.specs.appending(Spec { template_func: "mallocStub", name: name, ops: [
                    Op { kind: INLINE_FUNC, from: "inlinedMalloc", to: "smallStub" },
                    Op { kind: INLINE_FUNC, from: "postMallocgc", to: "postMallocgc" },
                    Op { kind: FOLD_CONDITION, from: "isNoScan_", to: str(false) },
                    Op { kind: INLINE_FUNC, from: "heapSetTypeNoHeaderStub", to: "heapSetTypeNoHeaderStub" },
                    Op { kind: INLINE_FUNC, from: "nextFreeFastStub", to: "nextFreeFastStub" },
                    Op { kind: INLINE_FUNC, from: "writeHeapBitsSmallStub", to: "writeHeapBitsSmallStub" },
                    Op { kind: FOLD_CONDITION, from: "isSlowPath_", to: str(false) },
                    Op { kind: SUB_BASIC_LIT, from: "elemsize_", to: str(elemsize) },
                    Op { kind: SUB_BASIC_LIT, from: "sizeclass_", to: str(sc) },
                    Op { kind: SUB_BASIC_LIT, from: "noscanint_", to: str(NOSCAN) },
                    Op { kind: FOLD_CONDITION, from: "isTiny_", to: str(false) },
                    Op { kind: SUB_IDENT, from: "mallocgcSlowPathStub", to: "mallocgcSmallScanSlowPath" }
                ] })
                sc += 1
            }
        }
    }
    {
        const NOSCAN = 1
        let tiny_size_class = size_to_size_class[TINY_SIZE]
        {
            let name = TINY_FUNC_NAME
            let elemsize = classes[tiny_size_class].size
            config.specs = config.specs.appending(Spec { template_func: "mallocStub", name: name, ops: [
                Op { kind: INLINE_FUNC, from: "inlinedMalloc", to: "tinyStub" },
                Op { kind: INLINE_FUNC, from: "nextFreeFastTiny", to: "nextFreeFastTiny" },
                Op { kind: INLINE_FUNC, from: "postMallocgc", to: "postMallocgc" },
                Op { kind: INLINE_FUNC, from: "nextFreeFastStub", to: "nextFreeFastStub" },
                Op { kind: FOLD_CONDITION, from: "isSlowPath_", to: str(false) },
                Op { kind: SUB_BASIC_LIT, from: "elemsize_", to: str(elemsize) },
                Op { kind: SUB_BASIC_LIT, from: "sizeclass_", to: str(tiny_size_class) },
                Op { kind: SUB_BASIC_LIT, from: "noscanint_", to: str(NOSCAN) },
                Op { kind: FOLD_CONDITION, from: "isTiny_", to: str(true) }
            ] })
        }
        {
            let mutable sc = tiny_size_class as uint8
            while sc <= sc_max {
                let name = small_no_scan_sc_func_name(sc, sc_max)
                let elemsize = classes[sc].size
                config.specs = config.specs.appending(Spec { template_func: "mallocStub", name: name, ops: [
                    Op { kind: INLINE_FUNC, from: "inlinedMalloc", to: "smallStub" },
                    Op { kind: INLINE_FUNC, from: "postMallocgc", to: "postMallocgc" },
                    Op { kind: FOLD_CONDITION, from: "isNoScan_", to: str(true) },
                    Op { kind: INLINE_FUNC, from: "nextFreeFastStub", to: "nextFreeFastStub" },
                    Op { kind: FOLD_CONDITION, from: "isSlowPath_", to: str(false) },
                    Op { kind: SUB_BASIC_LIT, from: "elemsize_", to: str(elemsize) },
                    Op { kind: SUB_BASIC_LIT, from: "sizeclass_", to: str(sc) },
                    Op { kind: SUB_BASIC_LIT, from: "noscanint_", to: str(NOSCAN) },
                    Op { kind: FOLD_CONDITION, from: "isTiny_", to: str(false) },
                    Op { kind: SUB_IDENT, from: "mallocgcSlowPathStub", to: "mallocgcSmallNoScanSlowPath" }
                ] })
                sc += 1
            }
        }
    }
    config.specs = config.specs.appending(Spec { template_func: "mallocStub", name: "mallocgcTinySlowPath", ops: [
        Op { kind: INLINE_FUNC, from: "inlinedMalloc", to: "tinyStub" },
        Op { kind: INLINE_FUNC, from: "postMallocgc", to: "postMallocgc" },
        Op { kind: INLINE_FUNC, from: "nextFreeFastTiny", to: "nextFreeFastTiny" },
        Op { kind: INLINE_FUNC, from: "deductAssistCredit", to: "deductAssistCredit" },
        Op { kind: FOLD_CONDITION, from: "isSlowPath_", to: str(true) },
        Op { kind: FOLD_CONDITION, from: "isTiny_", to: str(true) },
        Op { kind: SUB_BASIC_LIT, from: "elemsize_", to: str(classes[size_to_size_class[TINY_SIZE]].size) }
    ] })
    config.specs = config.specs.appending(Spec { template_func: "mallocgcSlowPathStub", name: "mallocgcSmallScanSlowPath", ops: [
        Op { kind: INLINE_FUNC, from: "mallocStub", to: "mallocStub" },
        Op { kind: INLINE_FUNC, from: "inlinedMalloc", to: "smallStub" },
        Op { kind: INLINE_FUNC, from: "heapSetTypeNoHeaderStub", to: "heapSetTypeNoHeaderStub" },
        Op { kind: INLINE_FUNC, from: "writeHeapBitsSmallStub", to: "writeHeapBitsSmallStub" },
        Op { kind: INLINE_FUNC, from: "postMallocgc", to: "postMallocgc" },
        Op { kind: INLINE_FUNC, from: "nextFreeFastStub", to: "nextFreeFastStub" },
        Op { kind: INLINE_FUNC, from: "deductAssistCredit", to: "deductAssistCredit" },
        Op { kind: FOLD_CONDITION, from: "isSlowPath_", to: str(true) },
        Op { kind: FOLD_CONDITION, from: "isTiny_", to: str(false) },
        Op { kind: FOLD_CONDITION, from: "isNoScan_", to: str(false) },
        Op { kind: DELETE_CONST, from: "elemsize", to: "" },
        Op { kind: DELETE_CONST, from: "sizeclass", to: "" },
        Op { kind: DELETE_CONST, from: "spc", to: "" }
    ] })
    config.specs = config.specs.appending(Spec { template_func: "mallocgcSlowPathStub", name: "mallocgcSmallNoScanSlowPath", ops: [
        Op { kind: INLINE_FUNC, from: "mallocStub", to: "mallocStub" },
        Op { kind: INLINE_FUNC, from: "inlinedMalloc", to: "smallStub" },
        Op { kind: INLINE_FUNC, from: "postMallocgc", to: "postMallocgc" },
        Op { kind: INLINE_FUNC, from: "nextFreeFastStub", to: "nextFreeFastStub" },
        Op { kind: INLINE_FUNC, from: "deductAssistCredit", to: "deductAssistCredit" },
        Op { kind: FOLD_CONDITION, from: "isSlowPath_", to: str(true) },
        Op { kind: FOLD_CONDITION, from: "isTiny_", to: str(false) },
        Op { kind: FOLD_CONDITION, from: "isNoScan_", to: str(true) },
        Op { kind: DELETE_CONST, from: "elemsize", to: "" },
        Op { kind: DELETE_CONST, from: "sizeclass", to: "" },
        Op { kind: DELETE_CONST, from: "spc", to: "" }
    ] })
    return config
}

// inline applies the inlining operations given by the config.
function inline(config: GeneratorConfig) -> [byte] {
    let mutable out = bytes::Buffer {}
    let fset = token::new_file_set()
    let (f, err) = parser::parse_file(fset, config.file, nil, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        log::fatalf("parsing %s: %v", config.file, err)
    }
    let mutable func_decls = ({string: &ast::FuncDecl})::new()
    let mutable import_decls = ([&ast::GenDecl])::with_length(0)
    for decl in f.decls {
        when decl is {
            &ast::FuncDecl as decl => {
                func_decls[decl.name.name] = decl
            }
            &ast::GenDecl as decl => {
                if decl.tok.string() == "import" {
                    import_decls = import_decls.appending(decl)
                    continue
                }
            }
        }
    }
    out.write_string("// Code generated by mkmalloc.go; DO NOT EDIT.\n")
    out.write_string("// See overview in malloc_stubs.go.\n\n")
    out.write_string("package " + f.name.name + "\n\n")
    for import_decl in import_decls {
        out.write(must_format_node(fset, import_decl))
        out.write_string("\n\n")
    }
    for spec in config.specs {
        let mutable containing_func_copy = internalastutil::clone_node(func_decls[spec.template_func])
        if containing_func_copy == nil {
            log::fatal("did not find", spec.template_func)
        }
        containing_func_copy.name.name = spec.name
        let mutable stamped = containing_func_copy as ast::Node
        for repl in spec.ops {
            when repl.kind is {
                INLINE_FUNC => {
                    {
                        let (to_decl, ok) = func_decls[repl.to]
                        if ok {
                            stamped = inline_function(stamped, repl.from, to_decl)
                        }
                    }
                }
                SUB_BASIC_LIT => {
                    stamped = substitute_with_basic_lit(stamped, repl.from, repl.to)
                }
                FOLD_CONDITION => {
                    stamped = fold_if_condition(stamped, repl.from, repl.to)
                }
                SUB_IDENT => {
                    stamped = substitute_ident(stamped, repl.from, repl.to)
                }
                DELETE_CONST => {
                    stamped = delete_const_decl(stamped, repl.from)
                }
                _ => {
                    log::fatalf("unknown op kind %v", repl.kind)
                }
            }
        }
        stamped = clean_labels(stamped)
        out.write(must_format_node(fset, stamped))
        out.write_string("\n\n")
    }
    return out.bytes()
}

//x:linkname substitute_with_basic_lit runtime/_mkmalloc.substituteWithBasicLit
// substitute_with_basic_lit recursively renames identifiers in the provided AST
// according to 'from' and 'to'.
function substitute_with_basic_lit(node: ast::Node, from: string, to: string) -> ast::Node {
    let (to_expr, err) = parser::parse_expr(to)
    if err != nil {
        log::fatalf("parsing expr %q: %v", to, err)
    }
    let (to_lit, ok) = try_as<&ast::BasicLit>(to_expr)
    if not ok {
        log::fatalf("op 'to' expr %q is not a basic literal", to)
    }
    return astutil::apply(node, function(mutable cursor: &astutil::Cursor) -> boolean {
        {
            let (ident, ok) = try_as<&ast::Ident>(cursor.node())
            if ok and ident.name == from {
                let mutable replacement = *to_lit
                replacement.value_pos = ident.name_pos
                cursor.replace(function(v: ast::BasicLit) -> &ast::BasicLit {
                    return &v
                }(replacement))
            }
        }
        return true
    }, nil)
}

//x:linkname substitute_ident runtime/_mkmalloc.substituteIdent
// substitute_ident replaces the ident named 'from' to 'to'.
function substitute_ident(node: ast::Node, from: string, to: string) -> ast::Node {
    return astutil::apply(node, function(mutable cursor: &astutil::Cursor) -> boolean {
        {
            let (ident, ok) = try_as<&ast::Ident>(cursor.node())
            if ok and ident.name == from {
                cursor.replace(&ast::Ident { name: to, name_pos: ident.name_pos })
            }
        }
        return true
    }, nil)
}

//x:linkname fold_if_condition runtime/_mkmalloc.foldIfCondition
// fold_if_condition replaces 'from' with 'to', which must be "true" or "false".
// It then applies simplifications to any boolean expressions that have literal
// true or false values, from the bottom up. Any if statements that have a condition
// that is a literal true or false after the simplification will be replaced with
// their bodies (in the true case) or deleted (in the false case).
function fold_if_condition(node: ast::Node, from: string, to: string) -> ast::Node {
    let bool_lit = function(n: ast::Expr) -> (boolean, boolean) {
        {
            let (ident, ok) = try_as<&ast::Ident>(ast::unparen(n))
            if ok {
                when ident.name is {
                    "true" => {
                        return (true, true)
                    }
                    "false" => {
                        return (false, true)
                    }
                }
                return (false, false)
            }
        }
        return (false, false)
    }
    let handle_ifs = function(mutable cursor: &astutil::Cursor) -> boolean {
        when cursor.node() is {
            &ast::Ident as n => {
                if n.name == from {
                    cursor.replace(&ast::Ident { name: to, name_pos: n.name_pos })
                }
            }
            &ast::UnaryExpr as n => {
                if n.op == token::NOT {
                    {
                        let (b, ok) = bool_lit(n.x)
                        if ok {
                            let mutable name = "true"
                            if b {
                                name = "false"
                            }
                            cursor.replace(&ast::Ident { name: name, name_pos: n.pos() })
                        }
                    }
                }
            }
            &ast::BinaryExpr as n => {
                let (x_bool, x_ok) = bool_lit(n.x)
                let (y_bool, y_ok) = bool_lit(n.y)
                if n.op == token::LAND {
                    when {
                        (x_ok and not x_bool) or (y_ok and not y_bool) => {
                            cursor.replace(&ast::Ident { name: "false", name_pos: n.pos() })
                        }
                        x_ok and x_bool => {
                            cursor.replace(n.y)
                        }
                        y_ok and y_bool => {
                            cursor.replace(n.x)
                        }
                    }
                } else if n.op == token::LOR {
                    when {
                        (x_ok and x_bool) or (y_ok and y_bool) => {
                            cursor.replace(&ast::Ident { name: "true", name_pos: n.pos() })
                        }
                        x_ok and not x_bool => {
                            cursor.replace(n.y)
                        }
                        y_ok and not y_bool => {
                            cursor.replace(n.x)
                        }
                    }
                }
            }
            &ast::IfStmt as n => {
                {
                    let (v, ok) = bool_lit(n.cond)
                    if ok {
                        if cursor.index() < 0 {
                            let mutable replacement = (&ast::EmptyStmt {}) as ast::Node
                            if v {
                                replacement = n.body
                            }
                            cursor.replace(replacement)
                            break
                        }
                        if v {
                            for stmt in n.body.list {
                                cursor.insert_before(stmt)
                            }
                        } else if n.else != nil {
                            {
                                let (block, ok) = try_as<&ast::BlockStmt>(n.else)
                                if ok {
                                    {
                                        let mutable i = block.list.length() - 1
                                        while i >= 0 {
                                            cursor.insert_after(block.list[i])
                                            i -= 1
                                        }
                                    }
                                }
                            }
                        }
                        cursor.delete()
                    }
                }
            }
            &ast::LabeledStmt as n => {
                {
                    let (inner, ok) = try_as<&ast::BlockStmt>(n.stmt)
                    if ok {
                        if inner.list.length() == 0 {
                            cursor.delete()
                            break
                        }
                        let list = inner.list
                        n.stmt = list[0]
                        {
                            let mutable i = list.length() - 1
                            while i > 0 {
                                cursor.insert_after(list[i])
                                i -= 1
                            }
                        }
                    }
                }
            }
        }
        return true
    }
    return astutil::apply(node, nil, handle_ifs)
}

//x:linkname clean_labels runtime/_mkmalloc.cleanLabels
function clean_labels(node: ast::Node) -> ast::Node {
    let mutable found = ({string: boolean})::new()
    ast::inspect(node, function(node: ast::Node) -> boolean {
        {
            let (branch, ok) = try_as<&ast::BranchStmt>(node)
            if ok {
                if branch.label != nil {
                    found[branch.label.name] = true
                }
            }
        }
        return true
    })
    return astutil::apply(node, nil, function(mutable cursor: &astutil::Cursor) -> boolean {
        {
            let (lstmt, ok) = try_as<&ast::LabeledStmt>(cursor.node())
            if ok {
                if not found[lstmt.label.name] {
                    {
                        let (_, ok) = try_as<&ast::EmptyStmt>(lstmt.stmt)
                        if ok {
                            cursor.delete()
                        } else {
                            cursor.replace(lstmt.stmt)
                        }
                    }
                }
            }
        }
        return true
    })
}

//x:linkname is_named_const_decl runtime/_mkmalloc.isNamedConstDecl
// reports whether this is a non-grouped constant decl named 'name'.
function is_named_const_decl(node: ast::Node, name: string) -> boolean {
    let (decl_stmt, mutable ok) = try_as<&ast::DeclStmt>(node)
    if not ok {
        return false
    }
    let (gen_decl, _re_0_1) = try_as<&ast::GenDecl>(decl_stmt.decl)
    ok = _re_0_1
    if not ok or gen_decl.tok != token::CONST {
        return false
    }
    if gen_decl.specs.length() != 1 {
        return false
    }
    let (vs, _re_1_1) = try_as<&ast::ValueSpec>(gen_decl.specs[0])
    ok = _re_1_1
    if not ok or vs.names.length() != 1 or vs.values.length() != 1 {
        return false
    }
    return vs.names[0].name == name
}

//x:linkname delete_const_decl runtime/_mkmalloc.deleteConstDecl
// delete_const_decl removes const declarations whose name matches the given name.
// It only applies to declaration statements with a single declaration.
function delete_const_decl(node: ast::Node, name: string) -> ast::Node {
    return astutil::apply(node, function(mutable cursor: &astutil::Cursor) -> boolean {
        if is_named_const_decl(cursor.node(), name) {
            cursor.delete()
        }
        return true
    }, nil)
}

//x:linkname inline_function runtime/_mkmalloc.inlineFunction
// inline_function recursively replaces calls to the function 'from' with the body of the function
// 'toDecl'. All calls to 'from' must either have no return values and appear in standalone expression statements
// or otherwise must appear in assignment statements.
// The replacement is very simple: it doesn't substitute the arguments for the parameters, so the
// arguments to the function call must be the same identifier as the parameters to the function
// declared by 'toDecl'. If there are any calls to from where that's not the case there will be a fatal error.
function inline_function(node: ast::Node, from: string, to_decl: &ast::FuncDecl) -> ast::Node {
    return astutil::apply(node, function(mutable cursor: &astutil::Cursor) -> boolean {
        when cursor.node() is {
            &ast::AssignStmt as node => {
                if node.rhs.length() == 1 and is_call_to(node.rhs[0], from) {
                    let args = (assert_as<&ast::CallExpr>(node.rhs[0])).args
                    if not args_match_parameters(args, to_decl.type.params) {
                        log::fatalf("applying op: arguments to %v don't match parameter names of %v: %v", from, to_decl.name, debug_print(args...))
                    }
                    replace_assignment(cursor, node, to_decl)
                }
                return false
            }
            &ast::ExprStmt as node => {
                {
                    let (call_expr, ok) = try_as<&ast::CallExpr>(node.x)
                    if ok and is_call_to(call_expr, from) {
                        if not args_match_parameters(call_expr.args, to_decl.type.params) {
                            log::fatalf("applying op: arguments to %v don't match parameter names of %v: %v", from, to_decl.name, debug_print(call_expr.args...))
                        }
                        if to_decl.type.results != nil {
                            log::fatalf("applying op: call to %v, which does not appear in an assignment, is replaced with %v which has return values: %v", from, to_decl.name, debug_print(call_expr.args...))
                        }
                        replace_call_expr_stmt(cursor, to_decl)
                    }
                }
                return false
            }
            &ast::ReturnStmt as node => {
                if node.results.length() == 1 and is_call_to(node.results[0], from) {
                    let args = (assert_as<&ast::CallExpr>(node.results[0])).args
                    if not args_match_parameters(args, to_decl.type.params) {
                        log::fatalf("applying op: arguments to %v don't match parameter names of %v: %v", from, to_decl.name, debug_print(args...))
                    }
                    replace_tail_call(cursor, to_decl)
                }
                return false
            }
            &ast::CallExpr as node => {
                if is_call_to(node, from) {
                    when cursor.parent() is {
                        &ast::AssignStmt | &ast::ExprStmt => {
                        }
                        _ => {
                            log::fatalf("applying op: all calls to function %q being replaced must appear in an assignment or expression statement, appears in %T", from, cursor.parent())
                        }
                    }
                }
            }
        }
        return true
    }, nil)
}

//x:linkname args_match_parameters runtime/_mkmalloc.argsMatchParameters
// args_match_parameters reports whether the arguments given by args are all identifiers
// whose names are the same as the corresponding parameters in params.
function args_match_parameters(args: [ast::Expr], params: &ast::FieldList) -> boolean {
    let mutable param_idents: [&ast::Ident] = nil
    for f in params.list {
        param_idents = param_idents.extend(f.names)
    }
    if args.length() != param_idents.length() {
        return false
    }
    for i in 0..<args.length() {
        if not is_ident_with_name(args[i], param_idents[i].name) {
            return false
        }
    }
    return true
}

//x:linkname is_ident_with_name runtime/_mkmalloc.isIdentWithName
// is_ident_with_name reports whether the expression is an identifier with the given name.
function is_ident_with_name(expr: ast::Node, name: string) -> boolean {
    let (ident, ok) = try_as<&ast::Ident>(expr)
    if not ok {
        return false
    }
    return ident.name == name
}

//x:linkname is_call_to runtime/_mkmalloc.isCallTo
// is_call_to reports whether the expression is a call expression to the function with the given name.
function is_call_to(expr: ast::Expr, name: string) -> boolean {
    let (callexpr, ok) = try_as<&ast::CallExpr>(expr)
    if not ok {
        return false
    }
    return is_ident_with_name(callexpr.fun, name)
}

//x:linkname replace_call_expr_stmt runtime/_mkmalloc.replaceCallExprStmt
// replace_call_expr_stmt replaces a standalone expression statement calling a function with no
// return values with the body of the function.
function replace_call_expr_stmt(mutable cursor: &astutil::Cursor, funcdecl: &ast::FuncDecl) {
    let body = internalastutil::clone_node(funcdecl.body)
    for stmt in body.list {
        cursor.insert_before(stmt)
    }
    cursor.delete()
}

//x:linkname replace_tail_call runtime/_mkmalloc.replaceTailCall
function replace_tail_call(mutable cursor: &astutil::Cursor, funcdecl: &ast::FuncDecl) {
    if not has_terminating_return(funcdecl.body) {
        log::fatal("function being inlined must have a return at the end")
    }
    let body = internalastutil::clone_node(funcdecl.body)
    if body.list.length() < 1 {
        log::fatal("replacing with empty bodied function")
    }
    for stmt in body.list {
        cursor.insert_before(stmt)
    }
    cursor.delete()
}

//x:linkname replace_assignment runtime/_mkmalloc.replaceAssignment
// replace_assignment replaces an assignment statement where the right hand side is a function call
// whose arguments have the same names as the parameters to funcdecl with the body of funcdecl.
// It sets the left hand side of the assignment to the return values of the function.
function replace_assignment(mutable cursor: &astutil::Cursor, assign: &ast::AssignStmt, funcdecl: &ast::FuncDecl) {
    if not has_terminating_return(funcdecl.body) {
        log::fatal("function being inlined must have a return at the end")
    }
    let mutable body = internalastutil::clone_node(funcdecl.body)
    if has_terminating_and_nonterminating_return(funcdecl.body) {
        body = assert_as<&ast::BlockStmt>(add_continues(cursor, assign, body, everything_following_in_parent(cursor)))
    }
    if body.list.length() < 1 {
        log::fatal("replacing with empty bodied function")
    }
    let before_return = body.list[..<body.list.length() - 1]
    let ret = body.list[body.list.length() - 1]
    let (return_stmt, ok) = try_as<&ast::ReturnStmt>(ret)
    if not ok {
        log::fatal("last stmt in function we're replacing with should be a return")
    }
    let results = return_stmt.results
    for stmt in before_return {
        cursor.insert_before(stmt)
    }
    replace_with_assignment(cursor, assign.lhs, results, assign.tok)
}

//x:linkname has_terminating_return runtime/_mkmalloc.hasTerminatingReturn
// has_terminating_return reparts whether the block ends in a return statement.
function has_terminating_return(block: &ast::BlockStmt) -> boolean {
    let (_, ok) = try_as<&ast::ReturnStmt>(block.list[block.list.length() - 1])
    return ok
}

//x:linkname has_terminating_and_nonterminating_return runtime/_mkmalloc.hasTerminatingAndNonterminatingReturn
// has_terminating_and_nonterminating_return reports whether the block ends in a return
// statement, and also has a return elsewhere in it.
function has_terminating_and_nonterminating_return(block: &ast::BlockStmt) -> boolean {
    if not has_terminating_return(block) {
        return false
    }
    let mutable ret: boolean = false
    for i in 0..<block.list[..<block.list.length() - 1].length() {
        ast::inspect(block.list[i], function(node: ast::Node) -> boolean {
            let (_, ok) = try_as<&ast::ReturnStmt>(node)
            if ok {
                ret = true
                return false
            }
            return true
        })
    }
    return ret
}

//x:linkname everything_following_in_parent runtime/_mkmalloc.everythingFollowingInParent
// everything_following_in_parent returns a block with everything in the parent block node of the cursor after
// the cursor itself. The cursor must point to an element in a block node's list.
function everything_following_in_parent(mutable cursor: &astutil::Cursor) -> &ast::BlockStmt {
    let parent = cursor.parent()
    let (block, ok) = try_as<&ast::BlockStmt>(parent)
    if not ok {
        log::fatal("internal error: in everythingFollowingInParent, cursor doesn't point to element in block list")
    }
    let mutable blockcopy = internalastutil::clone_node(block)
    blockcopy.list = blockcopy.list[cursor.index() + 1..]
    {
        let (_, ok) = try_as<&ast::ReturnStmt>(blockcopy.list[blockcopy.list.length() - 1])
        if not ok {
            log::printf("%s", must_format_node(token::new_file_set(), blockcopy))
            log::fatal("internal error: parent doesn't end in a return")
        }
    }
    return blockcopy
}

//x:linkname add_continues runtime/_mkmalloc.addContinues
// in the case that there's a return in the body being inlined (toBlock), addContinues
// replaces those returns that are not at the end of the function with the code in the
// caller after the function call that execution would continue with after the return.
// The block being added must end in a return.
function add_continues(cursor: &astutil::Cursor, assign_node: &ast::AssignStmt, to_block: &ast::BlockStmt, continue_block: &ast::BlockStmt) -> ast::Node {
    if not has_terminating_return(continue_block) {
        log::fatal("the block being continued to in addContinues must end in a return")
    }
    let apply_func = function(mutable cursor: &astutil::Cursor) -> boolean {
        let (ret, ok) = try_as<&ast::ReturnStmt>(cursor.node())
        if not ok {
            return true
        }
        if cursor.parent() == to_block and cursor.index() == to_block.list.length() - 1 {
            return false
        }
        replace_with_assignment(cursor, assign_node.lhs, ret.results, assign_node.tok)
        cursor.insert_after(internalastutil::clone_node(continue_block))
        return false
    }
    return astutil::apply(to_block, apply_func, nil)
}

//x:linkname debug_print runtime/_mkmalloc.debugPrint
// debug_print prints out the expressions given by nodes for debugging.
function debug_print(nodes: [ast::Expr]...) -> string {
    let mutable b = strings::Builder {}
    for (i, node) in nodes {
        b.write(must_format_node(token::new_file_set(), node))
        if i != nodes.length() - 1 {
            b.write_string(", ")
        }
    }
    return b.string()
}

//x:linkname must_format_node runtime/_mkmalloc.mustFormatNode
// must_format_node produces the formatted Go code for the given node.
function must_format_node(fset: &token::FileSet, node: any) -> [byte] {
    let mutable buf = bytes::Buffer {}
    format::node(&buf, fset, node)
    return buf.bytes()
}

//x:linkname must_match_exprs runtime/_mkmalloc.mustMatchExprs
// must_match_exprs makes sure that the expression lists have the same length,
// and returns the lists of the expressions on the lhs and rhs where the
// identifiers are not the same. These are used to produce assignment statements
// where the expressions on the right are assigned to the identifiers on the left.
function must_match_exprs(lhs: [ast::Expr], rhs: [ast::Expr]) -> ([ast::Expr], [ast::Expr]) {
    if lhs.length() != rhs.length() {
        log::fatal("exprs don't match", debug_print(lhs...), debug_print(rhs...))
    }
    let mutable new_lhs: [ast::Expr] = nil
    let mutable new_rhs: [ast::Expr] = nil
    for i in 0..<lhs.length() {
        let (lhs_ident, ok1) = try_as<&ast::Ident>(lhs[i])
        let (rhs_ident, ok2) = try_as<&ast::Ident>(rhs[i])
        if ok1 and ok2 and lhs_ident.name == rhs_ident.name {
            continue
        }
        new_lhs = new_lhs.appending(lhs[i])
        new_rhs = new_rhs.appending(rhs[i])
    }
    return (new_lhs, new_rhs)
}

//x:linkname replace_with_assignment runtime/_mkmalloc.replaceWithAssignment
// replace_with_assignment replaces the node pointed to by the cursor with an assignment of the
// left hand side to the righthand side, removing any redundant assignments of a variable to itself,
// and replacing an assignment to a single basic literal with a constant declaration.
function replace_with_assignment(mutable cursor: &astutil::Cursor, lhs: [ast::Expr], rhs: [ast::Expr], tok: token::Token) {
    let (new_lhs, new_rhs) = must_match_exprs(lhs, rhs)
    if new_lhs.length() == 0 {
        cursor.delete()
        return
    }
    if new_rhs.length() == 1 {
        {
            let (lit, ok) = try_as<&ast::BasicLit>(new_rhs[0])
            if ok {
                let const_decl = &ast::DeclStmt { decl: &ast::GenDecl { tok: token::CONST, specs: [&ast::ValueSpec { names: [assert_as<&ast::Ident>(new_lhs[0])], values: [lit] }] } }
                cursor.replace(const_decl)
                return
            }
        }
    }
    let new_assignment = &ast::AssignStmt { lhs: new_lhs, rhs: new_rhs, tok: tok }
    cursor.replace(new_assignment)
}

//x:linkname generate_table runtime/_mkmalloc.generateTable
// generate_table generates the file with the jump tables for the specialized malloc functions.
function generate_table(size_to_size_class: [uint8]) -> [byte] {
    let sc_max = size_to_size_class[SPECIALIZED_MALLOC_MAX]
    let mutable b = bytes::Buffer {}
    fmt::fprintf(&b, "// Code generated by mkmalloc.go; DO NOT EDIT.\n//go:build !plan9\n\npackage runtime\n\nimport \"unsafe\"\n\nvar mallocScanTable = [%d]func(size uintptr, typ *_type, needzero bool) unsafe.Pointer{", SPECIALIZED_MALLOC_MAX + 1)
    {
        let mutable i: uintptr = 0
        while i < (SPECIALIZED_MALLOC_MAX + 1) as uintptr {
            fmt::fprintf(&b, "%s,\n", small_scan_no_header_sc_func_name(size_to_size_class[i], sc_max))
            i += 1
        }
    }
    fmt::fprintf(&b, "\n}\n\nvar mallocNoScanTable = [%d]func(size uintptr, typ *_type, needzero bool) unsafe.Pointer{", SPECIALIZED_MALLOC_MAX + 1)
    {
        let mutable i: uintptr = 0
        while i < (SPECIALIZED_MALLOC_MAX + 1) as uintptr {
            if i < 16 {
                fmt::fprintf(&b, "%s,\n", "mallocPanic")
            } else {
                fmt::fprintf(&b, "%s,\n", small_no_scan_sc_func_name(size_to_size_class[i], sc_max))
            }
            i += 1
        }
    }
    fmt::fprintln(&b, "\n}")
    return b.bytes()
}

const BENCHMARK_MAX = MAX_PTR_SIZE * MAX_PTR_BITS

//x:linkname benchmark_config runtime/_mkmalloc.benchmarkConfig
// benchmark_config produces an inlining config to stamp out microbenchmarks.
function benchmark_config(classes: [Class], size_to_size_class: [uint8]) -> GeneratorConfig {
    let mutable config = GeneratorConfig { file: "../malloc_stubs_test.go" }
    let sc_max = size_to_size_class[BENCHMARK_MAX]
    let str = fmt::sprint
    {
        let mutable sc = 1 as uint8
        while sc <= sc_max {
            let elemsize = classes[sc].size
            config.specs = config.specs.appending(Spec { template_func: "benchmarkStub", name: fmt::sprintf("benchmarkMallocgcNoscan%d", elemsize), ops: [Op { kind: SUB_BASIC_LIT, from: "size_", to: str(elemsize) }, Op { kind: FOLD_CONDITION, from: "noscan_", to: str(true) }] })
            config.specs = config.specs.appending(Spec { template_func: "benchmarkStub", name: fmt::sprintf("benchmarkMallocgcScan%d", elemsize), ops: [Op { kind: SUB_BASIC_LIT, from: "size_", to: str(elemsize) }, Op { kind: FOLD_CONDITION, from: "noscan_", to: str(false) }] })
            config.specs = config.specs.appending(Spec { template_func: "benchmarkScanSliceStub", name: fmt::sprintf("benchmarkMallocgcScanSlice%d", elemsize), ops: [Op { kind: SUB_BASIC_LIT, from: "size_", to: str(elemsize) }] })
            sc += 1
        }
    }
    {
        let mutable size = 1
        while size < TINY_SIZE {
            config.specs = config.specs.appending(Spec { template_func: "benchmarkStubTiny", name: fmt::sprintf("benchmarkMallocgcTiny%d", size), ops: [Op { kind: SUB_BASIC_LIT, from: "size_", to: str(size) }, Op { kind: FOLD_CONDITION, from: "noscan_", to: str(true) }] })
            size += 1
        }
    }
    return config
}

//x:linkname generate_top_benchmark runtime/_mkmalloc.generateTopBenchmark
function generate_top_benchmark(classes: [Class], size_to_size_class: [uint8]) -> string {
    let sc_max = size_to_size_class[BENCHMARK_MAX]
    let mutable bench = "func BenchmarkMallocgc(b *testing.B) {\n\t\tb.Run(\"scan=noscan\", func(b *testing.B) {\n"
    {
        let mutable size = 1
        while size < TINY_SIZE {
            bench += fmt::sprintf("b.Run(\"size=%d\", benchmarkMallocgcTiny%d)", size, size) + "\n"
            size += 1
        }
    }
    {
        let mutable sc = 2 as uint8
        while sc <= sc_max {
            let elemsize = classes[sc].size
            bench += fmt::sprintf("b.Run(\"size=%d\", benchmarkMallocgcNoscan%d)", elemsize, elemsize) + "\n"
            sc += 1
        }
    }
    bench += "})\n\t\tb.Run(\"scan=scan\", func(b *testing.B) {\n"
    {
        let mutable sc = 1 as uint8
        while sc <= sc_max {
            let elemsize = classes[sc].size
            bench += fmt::sprintf("b.Run(\"size=%d\", benchmarkMallocgcScan%d)", elemsize, elemsize) + "\n"
            sc += 1
        }
    }
    bench += "})\n\t\tb.Run(\"scan=scanslice\", func(b *testing.B) {\n"
    {
        let mutable sc = 1 as uint8
        while sc <= sc_max {
            let elemsize = classes[sc].size
            bench += fmt::sprintf("b.Run(\"size=%d\", benchmarkMallocgcScanSlice%d)", elemsize, elemsize) + "\n"
            sc += 1
        }
    }
    bench += "})\n}"
    return bench
}
