// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/simd/archsimd/_gen/midway/intersect_simd_ops.x
module main

import bufio
import bytes
import flag
import fmt
import go.ast
import go.format
import go.parser
import go.token
import io
import log
import os
import path.filepath
import slices
import sort
import strings
import unicode
import unicode.utf8

export type MethodSet = {string: &ast::FuncDecl}

export type TypeMethods = {string: MethodSet}

export struct Comments {
    export types: {string: string} `yaml:"types"`,
    export functions: {string: string} `yaml:"functions"`,
    export methods: {string: {string: string}} `yaml:"methods"`,
}

let go_root = flag::string_val("goroot", "../../../../..", "Go root")

let verbose = flag::bool_val("v", false, "Be much chattier about processing")

export struct ArchAndFiles {
    arch: string,
    files: [string],
}

export struct TypeMethod {
    t: string,
    m: string,
}

struct WhyMissing {
    wasm128: boolean,
    arm128: boolean,
    amd128: boolean,
    amd256: boolean,
    amd512: boolean,
}

export function (w: WhyMissing).string() -> string {
    let mutable why = ""
    if w.wasm128 {
        why += " wasm"
    }
    if w.arm128 {
        why += " neon"
    }
    if w.amd128 {
        why += " avx"
    }
    if w.amd256 {
        why += " avx2"
    }
    if w.amd512 {
        why += " avx512"
    }
    return why[1..]
}

function combine(arch: string, typ: string) -> string {
    return arch + "-" + typ
}

function main() {
    let mutable minor_problem = false
    flag::parse()
    let mutable comments = Comments {}
    let (comments_data, mutable err) = os::read_file("comments.yaml")
    if err != nil {
        log::fatalf("Failed to read comments.yaml: %v", err)
    }
    {
        let err = yaml.unmarshal(comments_data, &comments)
        if err != nil {
            log::fatalf("Failed to parse comments.yaml: %v", err)
        }
    }
    let pv = function(f: string, s: [any]...) {
        if *verbose {
            fmt::fprintf(os::stderr, f, s...)
        }
    }
    let pw = function(f: string, s: [any]...) {
        minor_problem = true
        fmt::fprintf(os::stderr, f, s...)
    }
    let arch_simd_path = *go_root + "/src/simd/archsimd"
    let amd64_files = [
        "ops_amd64.go", "compare_gen_amd64.go", "types_amd64.go", "other_gen_amd64.go",
        "extra_amd64.go", "maskmerge_gen_amd64.go", "shuffles_amd64.go", "slice_gen_amd64.go",
        "slicepart_amd64.go", "slicepart_128.go", "string.go", "ops_emulated_amd64.go"
    ]
    let wasm_files = [
        "ops_wasm.go", "types_wasm.go", "slicepart_wasm.go", "string.go", "slicepart_128.go",
        "ops_emulated_wasm.go"
    ]
    let neon_files = [
        "clmul_arm64.go", "compare_gen_arm64.go", "maskmerge_gen_arm64.go", "ops_arm64.go",
        "slicepart_128.go", "ops_internal_arm64.go", "other_gen_arm64.go", "slice_gen_arm64.go",
        "slicepart_arm64.go", "types_arm64.go"
    ]
    let emulated_file = *go_root + "/src/simd/simd_emulated.go"
    let arch_and_files: [ArchAndFiles] = [ArchAndFiles { arch: "wasm", files: wasm_files }, ArchAndFiles { arch: "amd64", files: amd64_files }, ArchAndFiles { arch: "arm64", files: neon_files }]
    let map128: {string: string} = {
        "Int8": "Int8x16",
        "Int16": "Int16x8",
        "Int32": "Int32x4",
        "Int64": "Int64x2",
        "Uint8": "Uint8x16",
        "Uint16": "Uint16x8",
        "Uint32": "Uint32x4",
        "Uint64": "Uint64x2",
        "Float32": "Float32x4",
        "Float64": "Float64x2",
        "Mask8": "Mask8x16",
        "Mask16": "Mask16x8",
        "Mask32": "Mask32x4",
        "Mask64": "Mask64x2",
    }
    let map256: {string: string} = {
        "Int8": "Int8x32",
        "Int16": "Int16x16",
        "Int32": "Int32x8",
        "Int64": "Int64x4",
        "Uint8": "Uint8x32",
        "Uint16": "Uint16x16",
        "Uint32": "Uint32x8",
        "Uint64": "Uint64x4",
        "Float32": "Float32x8",
        "Float64": "Float64x4",
        "Mask8": "Mask8x32",
        "Mask16": "Mask16x16",
        "Mask32": "Mask32x8",
        "Mask64": "Mask64x4",
    }
    let map512: {string: string} = {
        "Int8": "Int8x64",
        "Int16": "Int16x32",
        "Int32": "Int32x16",
        "Int64": "Int64x8",
        "Uint8": "Uint8x64",
        "Uint16": "Uint16x32",
        "Uint32": "Uint32x16",
        "Uint64": "Uint64x8",
        "Float32": "Float32x16",
        "Float64": "Float64x8",
        "Mask8": "Mask8x64",
        "Mask16": "Mask16x32",
        "Mask32": "Mask32x16",
        "Mask64": "Mask64x8",
    }
    let mutable size_for_type = ({string: integer})::new()
    let mutable methods_by_type = TypeMethods::new()
    let mutable all_method_names = ({string: boolean})::new()
    let mutable missing = ({string: WhyMissing})::new()
    let fset = token::new_file_set()
    let mutable known_receivers = ({string: string})::new()
    for (k, v) in map128 {
        known_receivers[v] = k + "s"
        size_for_type[v] = 128
    }
    for (k, v) in map256 {
        known_receivers[v] = k + "s"
        size_for_type[v] = 256
    }
    for (k, v) in map512 {
        known_receivers[v] = k + "s"
        size_for_type[v] = 512
    }
    let receiver = function(func_decl: &ast::FuncDecl) -> string {
        if func_decl.recv == nil {
            return ""
        }
        let mutable recv_type = ""
        for field in func_decl.recv.list {
            {
                let (ident, ok) = try_as<&ast::Ident>(field.type)
                if ok {
                    recv_type = ident.name
                } else {
                    {
                        let (star, ok) = try_as<&ast::StarExpr>(field.type)
                        if ok {
                            {
                                let (ident, ok) = try_as<&ast::Ident>(star.x)
                                if ok {
                                    recv_type = ident.name
                                }
                            }
                        }
                    }
                }
            }
        }
        return recv_type
    }
    let mutable emulated = ({TypeMethod: boolean})::new()
    let (f, _re_0_1) = parser::parse_file(fset, emulated_file, nil, parser::PARSE_COMMENTS)
    err = _re_0_1
    if err != nil {
        log::fatalf("Failed to parse %s: %v", emulated_file, err)
    }
    for decl in f.decls {
        {
            let (func_decl, ok) = try_as<&ast::FuncDecl>(decl)
            if ok {
                {
                    let receiver = receiver(func_decl)
                    if receiver != "" {
                        let method = func_decl.name.name
                        {
                            let (m, _) = utf8::decode_rune_in_string(method)
                            if unicode::is_upper(m) {
                                emulated[TypeMethod { t: receiver, m: method }] = true
                            }
                        }
                    }
                }
            }
        }
    }
    for aaf in arch_and_files {
        for fname in aaf.files {
            let path = filepath::join(arch_simd_path, fname)
            let (f, err) = parser::parse_file(fset, path, nil, parser::PARSE_COMMENTS)
            if err != nil {
                log::fatalf("Failed to parse %s: %v", path, err)
            }
            let mutable lci = 0
            let mutable f_comments = f.comments
            for decl in f.decls {
                {
                    let (mutable func_decl, ok) = try_as<&ast::FuncDecl>(decl)
                    if ok {
                        let mutable last_comment = ""
                        while lci < f_comments.length() and f_comments[lci].pos() > func_decl.pos() {
                            last_comment = f_comments[lci].text()
                            lci += 1
                        }
                        let recv_type = receiver(func_decl)
                        if recv_type == "" or known_receivers[recv_type] == "" {
                            continue
                        }
                        let mutable method_name = func_decl.name.name
                        if strings::contains(func_decl.doc.text(), "Deprecated:") {
                            pv("Skipping deprecated %s.%s\n", recv_type, method_name)
                            continue
                        }
                        if strings::contains(last_comment, "Deprecated:") {
                            pv("Skipping MAYBE deprecated %s.%s (check comment)\n", recv_type, method_name)
                            continue
                        }
                        if size_for_type[recv_type] == 128 {
                            {
                                let s = func_decl.doc.text()
                                if strings::contains(s, "AVX512") or strings::contains(s, "AVX2") {
                                    pv("Skipping 128-bit %s.%s because AVX2/AVX512\n", recv_type, method_name)
                                    continue
                                }
                            }
                        }
                        if size_for_type[recv_type] == 256 {
                            {
                                let s = func_decl.doc.text()
                                if strings::contains(s, "AVX512") {
                                    pv("Skipping 256-bit %s.%s because AVX512\n", recv_type, method_name)
                                    continue
                                }
                            }
                        }
                        let elt_type = recv_type[..<strings::index(recv_type, "x")]
                        {
                            let x_at = strings::index(method_name, "x")
                            if x_at != -1 and (strings::has_prefix(method_name, "As") or (strings::has_prefix(method_name, "ToInt") and strings::has_prefix(elt_type, "Mask"))) {
                                method_name = method_name[..<x_at] + "s"
                            } else if strings::has_prefix(method_name, "Broadcast") {
                            } else {
                                if strings::contains(method_name, "Group") {
                                    pv("Skipping grouped method %s.%s\n", recv_type, method_name)
                                    continue
                                }
                                if method_name == "StoreArray" or method_name == "StoreMasked" {
                                    pv("Skipping fixed-size Store method method %s.%s\n", recv_type, method_name)
                                    continue
                                }
                                if method_name == "ToBits" and recv_type[0] == 'M' {
                                    pv("Skipping Mask ToBits method (has varying return type) %s.%s\n", recv_type, method_name)
                                    continue
                                }
                                {
                                    let last_char = method_name[method_name.length() - 1]
                                    if unicode::is_digit(last_char as character) and last_char != elt_type[elt_type.length() - 1] {
                                        pv("Skipping size-changing method %s.%s\n", recv_type, method_name)
                                        continue
                                    }
                                }
                            }
                        }
                        let arch_receiver = combine(aaf.arch, recv_type)
                        if methods_by_type[arch_receiver] == nil {
                            methods_by_type[arch_receiver] = MethodSet::new()
                        }
                        methods_by_type[arch_receiver][method_name] = func_decl
                        all_method_names[method_name] = true
                    }
                }
            }
        }
    }
    struct ElemMethod {
        e: string,
        m: string,
    }
    let mutable intersection_by_elem = ({string: [string]})::new()
    let mutable signature_by_elem_method = ({ElemMethod: &ast::FuncDecl})::new()
    let elems = [
        "Int8", "Int16", "Int32", "Int64", "Uint8", "Uint16", "Uint32", "Uint64", "Float32",
        "Float64", "Mask8", "Mask16", "Mask32", "Mask64"
    ]
    for elem in elems {
        let type128 = map128[elem]
        let type256 = map256[elem]
        let type512 = map512[elem]
        let methods128w = methods_by_type[combine("wasm", type128)]
        let methods128n = methods_by_type[combine("arm64", type128)]
        let methods128 = methods_by_type[combine("amd64", type128)]
        let methods256 = methods_by_type[combine("amd64", type256)]
        let methods512 = methods_by_type[combine("amd64", type512)]
        let mutable intersection: [string] = nil
        let mutable missing_names: [string] = nil
        for m in all_method_names.keys() {
            {
                let wasm128 = methods128w[m] == nil
                let arm128 = methods128n[m] == nil
                let amd128 = methods128[m] == nil
                let amd256 = methods256[m] == nil
                let amd512 = methods512[m] == nil
                if not wasm128 and not arm128 and not amd128 and not amd256 and not amd512 {
                    intersection = intersection.appending(m)
                    signature_by_elem_method[ElemMethod { e: elem, m: m }] = methods512[m]
                } else if not (wasm128 and arm128 and amd128 and amd256 and amd512) {
                    missing[m] = WhyMissing { wasm128: wasm128, arm128: arm128, amd128: amd128, amd256: amd256, amd512: amd512 }
                    missing_names = missing_names.appending(m)
                }
            }
        }
        sort::strings(missing_names)
        for m in missing_names {
            pv("Missing implementation for %ss.%s on %s\n", elem, m, missing[m].string())
        }
        sort::strings(intersection)
        intersection_by_elem[elem] = intersection
    }
    let mutable xlate_type: (ast::Expr) -> string = nil
    xlate_type = function(e: ast::Expr) -> string {
        {
            let t = e
            when t is {
                &ast::Ident as t => {
                    {
                        let (mapped, ok) = known_receivers[t.name]
                        if ok {
                            return mapped
                        }
                    }
                    return t.name
                }
                &ast::StarExpr as t => {
                    return "*" + xlate_type(t.x)
                }
                &ast::ArrayType as t => {
                    let mutable len_str = ""
                    if t.len != nil {
                        let mutable buf = strings::Builder {}
                        format::node(&buf, token::new_file_set(), t.len)
                        len_str = buf.string()
                    }
                    return "[" + len_str + "]" + xlate_type(t.elt)
                }
                &ast::SelectorExpr as t => {
                    return xlate_type(t.x) + "." + t.sel.name
                }
                &ast::Ellipsis as t => {
                    return "..." + xlate_type(t.elt)
                }
                _ => {
                    let mutable buf = strings::Builder {}
                    format::node(&buf, token::new_file_set(), t)
                    return buf.string()
                }
            }
        }
    }
    let to_scalar = function(s: string) -> string {
        if strings::has_prefix(s, "Mask") {
            return "int" + s[4..]
        }
        return strings::to_lower(s)
    }
    let do_types = function(w: io::Writer) {
        let pf = function(f: string, s: [any]...) {
            fmt::fprintf(w, f, s...)
        }
        fmt::fprintln(w, "// Code generated by 'go run -C $GOROOT/src/simd/archsimd/_gen/midway'; DO NOT EDIT.\n\n//go:build goexperiment.simd\n\n// Scalable vector types for rewriting and emulation\n\npackage simd\n\nimport \"simd/internal/bridge\"\n\n// internal SIMD marker, and hard dependence on simd/internal/bridge\ntype _simd bridge.ZeroSized\n")
        for elem in elems {
            {
                let c = comments.types[elem + "s"]
                if c != "" {
                    pf("// %s\n", c)
                }
            }
            pf("type %ss struct {\n\t_       _simd\n\ta, b uint64 // the actual vector size may be larger.\n}\n", elem)
        }
    }
    let do_methods = function(w: io::Writer) {
        let p = function(s: [any]...) {
            fmt::fprint(w, s...)
        }
        let pf = function(f: string, s: [any]...) {
            fmt::fprintf(w, f, s...)
        }
        let nl = function() {
            fmt::fprintln(w)
        }
        fmt::fprintln(w, "// Code generated by 'go run -C $GOROOT/src/simd/archsimd/_gen/midway'; DO NOT EDIT.\n\n//go:build goexperiment.simd && (amd64 || wasm || arm64)\n\n// Computed intersection of methods for supported SIMD architectures and vector widths\n\npackage simd\n\n")
        for elem in elems {
            let intersection = intersection_by_elem[elem]
            if elem[0] != 'M' {
                let mutable load_comment = comments.functions["Load" + elem]
                if load_comment == "" and comments.functions["default_LoadSlice"] != "" {
                    load_comment = fmt::sprintf(comments.functions["default_LoadSlice"], elem, to_scalar(elem), elem)
                }
                if load_comment != "" {
                    pf("// %s\n", load_comment)
                }
                pf("func Load%ss([]%s) %ss\n", elem, to_scalar(elem), elem)
                let mutable load_part_comment = comments.functions["Load" + elem + "Part"]
                if load_part_comment == "" and comments.functions["default_LoadPart"] != "" {
                    load_part_comment = fmt::sprintf(comments.functions["default_LoadPart"], elem, to_scalar(elem), elem)
                }
                if load_part_comment != "" {
                    pf("// %s\n", load_part_comment)
                }
                pf("func Load%ssPart([]%s) (%ss, int)\n", elem, to_scalar(elem), elem)
                let mutable broadcast_comment = comments.functions["Broadcast" + elem]
                if broadcast_comment == "" and comments.functions["default_Broadcast"] != "" {
                    broadcast_comment = fmt::sprintf(comments.functions["default_Broadcast"], elem)
                }
                if broadcast_comment != "" {
                    pf("// %s\n", broadcast_comment)
                }
                pf("func Broadcast%ss(%s) %ss\n", elem, to_scalar(elem), elem)
            }
            for m in intersection {
                let fd = signature_by_elem_method[ElemMethod { e: elem, m: m }]
                let elems = elem + "s"
                let mutable method_comment = ""
                {
                    let (type_methods, ok) = comments.methods[elem + "s"]
                    if ok {
                        method_comment = type_methods[m]
                    }
                }
                if method_comment != "" {
                    pf("// %s\n", method_comment)
                } else {
                    pw("Missing doc comment (in midway/comments.yaml) for %s.%s\n", elems, m)
                }
                pf("func (x %s) %s(", elems, m)
                if not emulated[TypeMethod { t: elems, m: m }] {
                    pw("Missing emulated method for %s.%s\n", elems, m)
                } else {
                    emulated.remove(TypeMethod { t: elems, m: m })
                }
                if fd.type.params != nil {
                    for (i, field) in fd.type.params.list {
                        if i > 0 {
                            p(", ")
                        }
                        if field.names.length() > 0 {
                            for (j, name) in field.names {
                                if j > 0 {
                                    p(", ")
                                }
                                p(name.name)
                            }
                            p(" ")
                        }
                        p(xlate_type(field.type))
                    }
                }
                p(")")
                if fd.type.results != nil and fd.type.results.list.length() > 0 {
                    p(" ")
                    let needs_parens = fd.type.results.list.length() > 1 or (fd.type.results.list.length() == 1 and fd.type.results.list[0].names.length() > 0)
                    if needs_parens {
                        p("(")
                    }
                    for (i, field) in fd.type.results.list {
                        if i > 0 {
                            p(", ")
                        }
                        if field.names.length() > 0 {
                            for (j, name) in field.names {
                                if j > 0 {
                                    p(", ")
                                }
                                p(name.name)
                            }
                            p(" ")
                        }
                        p(xlate_type(field.type))
                    }
                    if needs_parens {
                        p(")")
                    }
                }
                nl()
            }
        }
    }
    format_and_write(*go_root + "/src/simd/simd_types.go", do_types)
    format_and_write(*go_root + "/src/simd/simd_stubs.go", do_methods)
    let mutable extra_mocks: [TypeMethod] = nil
    for x in emulated.keys() {
        extra_mocks = extra_mocks.appending(x)
    }
    slices::sort_func(extra_mocks, function(a: TypeMethod, b: TypeMethod) -> integer {
        {
            let c = strings::compare(a.t, b.t)
            if c != 0 {
                return c
            }
        }
        return strings::compare(a.m, b.m)
    })
    for x in extra_mocks {
        pw("%s contains %s.%s missing from intersected methods\n", emulated_file, x.t, x.m)
    }
    for aaf in arch_and_files {
        let arch = aaf.arch
        let do_arch_writes = function(w: io::Writer) {
            let p = function(s: [any]...) {
                fmt::fprint(w, s...)
            }
            let pf = function(f: string, s: [any]...) {
                fmt::fprintf(w, f, s...)
            }
            let nl = function() {
                fmt::fprintln(w)
            }
            pf("// Code generated by 'go run -C $GOROOT/src/simd/archsimd/_gen/midway'; DO NOT EDIT.\n\n")
            pf("//go:build goexperiment.simd && %s\n\n", arch)
            pf("package bridge\n\n")
            pf("import \"simd/archsimd\"\n\n")
            pf("\n")
            pf("// These types/methods/functions forward calls to their counterparts in simd/archsimd.\n")
            pf("// Interposing this package allows a clean separation of \"simd\" from \"archsimd\" and\n")
            pf("// also allows additional useful exported declarations that would weirdly pollute archsimd.\n")
            pf("\n")
            let mutable types_for_arch: [string] = nil
            for t in known_receivers.keys() {
                if methods_by_type[combine(arch, t)] != nil {
                    types_for_arch = types_for_arch.appending(t)
                }
            }
            sort::strings(types_for_arch)
            let to_scalar = function(s: string) -> string {
                if strings::has_prefix(s, "Mask") {
                    return "int" + s[4..]
                }
                return strings::to_lower(s)
            }
            for t in types_for_arch {
                pf("type %s archsimd.%s\n", t, t)
                {
                    let x_at = strings::index(t, "x")
                    if x_at != -1 and not strings::has_prefix(t, "Mask") {
                        let elem = t[..<x_at]
                        let scalar = to_scalar(elem)
                        pf("func Load%s(s []%s) %s {\n\treturn %s(archsimd.Load%s(s))\n}\n", t, scalar, t, t, t)
                        pf("func Load%sPart(s []%s) (%s, int) {\n\tv, n := archsimd.Load%sPart(s)\n\treturn %s(v), n\n}\n", t, scalar, t, t, t)
                        pf("func Broadcast%s(x %s) %s {\n\treturn %s(archsimd.Broadcast%s(x))\n}\n", t, scalar, t, t, t)
                    }
                }
            }
            nl()
            let type_str = function(e: ast::Expr) -> string {
                let mutable buf = strings::Builder {}
                format::node(&buf, token::new_file_set(), e)
                return buf.string()
            }
            let convert_arg = function(name: string, e: ast::Expr) -> string {
                when e is {
                    &ast::Ident as t => {
                        {
                            let (_, ok) = known_receivers[t.name]
                            if ok {
                                return fmt::sprintf("archsimd.%s(%s)", t.name, name)
                            }
                        }
                    }
                    &ast::StarExpr as t => {
                        {
                            let (ident, ok) = try_as<&ast::Ident>(t.x)
                            if ok {
                                {
                                    let (_, ok) = known_receivers[ident.name]
                                    if ok {
                                        return fmt::sprintf("(*archsimd.%s)(%s)", ident.name, name)
                                    }
                                }
                            }
                        }
                    }
                }
                return name
            }
            let wrap_result = function(call: string, e: ast::Expr) -> string {
                when e is {
                    &ast::Ident as t => {
                        {
                            let (_, ok) = known_receivers[t.name]
                            if ok {
                                return fmt::sprintf("%s(%s)", t.name, call)
                            }
                        }
                    }
                    &ast::StarExpr as t => {
                        {
                            let (ident, ok) = try_as<&ast::Ident>(t.x)
                            if ok {
                                {
                                    let (_, ok) = known_receivers[ident.name]
                                    if ok {
                                        return fmt::sprintf("(*%s)(%s)", ident.name, call)
                                    }
                                }
                            }
                        }
                    }
                }
                return call
            }
            for elem in elems {
                let intersection = intersection_by_elem[elem]
                for m in intersection {
                    for t in types_for_arch {
                        if map128[elem] != t and map256[elem] != t and map512[elem] != t {
                            continue
                        }
                        let fd = methods_by_type[combine(arch, t)][m]
                        if fd == nil {
                            continue
                        }
                        let mutable bridge_name = fd.name.name
                        if strings::has_prefix(t, "Mask") and strings::has_prefix(bridge_name, "ToInt") {
                            let x = strings::index(bridge_name, "x")
                            bridge_name = bridge_name[..<x] + "s"
                        }
                        pf("func (x %s) %s(", t, bridge_name)
                        let mutable args: [string] = nil
                        if fd.type.params != nil {
                            let mutable param_count = 0
                            for field in fd.type.params.list {
                                if field.names.length() > 0 {
                                    for name in field.names {
                                        if param_count > 0 {
                                            p(", ")
                                        }
                                        pf("%s %s", name.name, type_str(field.type))
                                        args = args.appending(convert_arg(name.name, field.type))
                                        param_count += 1
                                    }
                                } else {
                                    if param_count > 0 {
                                        p(", ")
                                    }
                                    let param_name = fmt::sprintf("p%d", param_count)
                                    pf("%s %s", param_name, type_str(field.type))
                                    args = args.appending(convert_arg(param_name, field.type))
                                    param_count += 1
                                }
                            }
                        }
                        p(")")
                        let mutable results: [ast::Expr] = nil
                        if fd.type.results != nil {
                            p(" ")
                            let needs_parens = fd.type.results.list.length() > 1 or (fd.type.results.list.length() == 1 and fd.type.results.list[0].names.length() > 0)
                            if needs_parens {
                                p("(")
                            }
                            for (i, field) in fd.type.results.list {
                                if i > 0 {
                                    p(", ")
                                }
                                results = results.appending(field.type)
                                p(type_str(field.type))
                            }
                            if needs_parens {
                                p(")")
                            }
                        }
                        p(" {\n\t")
                        if results.length() > 0 {
                            p("return ")
                        }
                        let call_str = fmt::sprintf("(archsimd.%s(x)).%s(%s)", t, fd.name.name, strings::join(args, ", "))
                        if results.length() == 1 {
                            p(wrap_result(call_str, results[0]))
                        } else {
                            p(call_str)
                        }
                        p("\n}\n\n")
                    }
                }
            }
        }
        let arch_dir = filepath::join(*go_root, "src", "simd", "internal", "bridge")
        os::mkdir_all(arch_dir, 0o755)
        let filename = filepath::join(arch_dir, "decls_" + arch + ".go")
        format_and_write(filename, do_arch_writes)
        let do_to_from_writes = function(w: io::Writer) {
            let pf = function(f: string, s: [any]...) {
                fmt::fprintf(w, f, s...)
            }
            pf("// Code generated by 'go run -C $GOROOT/src/simd/archsimd/_gen/midway'; DO NOT EDIT.\n\n")
            pf("//go:build goexperiment.simd && %s\n\n", arch)
            pf("package simd\n\n")
            pf("import (\n\t\"simd/archsimd\"\n\t\"simd/internal/bridge\"\n)\n\n")
            for elem in elems {
                let mutable arch_types: [string] = nil
                if methods_by_type[combine(arch, map128[elem])] != nil {
                    arch_types = arch_types.appending(map128[elem])
                }
                if methods_by_type[combine(arch, map256[elem])] != nil {
                    arch_types = arch_types.appending(map256[elem])
                }
                if methods_by_type[combine(arch, map512[elem])] != nil {
                    arch_types = arch_types.appending(map512[elem])
                }
                if arch_types.length() == 0 {
                    continue
                }
                pf("func (x %ss) ToArch() any\n\n", elem)
                let mutable intf_opts: [string] = nil
                for t in arch_types {
                    intf_opts = intf_opts.appending("archsimd." + t)
                }
                pf("type archSimd%ss interface {\n\t%s\n}\n\n", elem, strings::join(intf_opts, " | "))
                pf("func %ssFromArch[T archSimd%ss](x T) %ss {\n", elem, elem, elem)
                pf("\tswitch a := any(x).(type) {\n")
                pf("\t// The return expression is written this way because the code will be rewritten\n")
                pf("\t// with %ss replaced by one of the arch types, and without the any-assert\n", elem)
                pf("\t// hack the rewritten code would not pass type checking.\n")
                pf("\t// The backend of the compiler will eat this and turn it into no code at all,\n")
                pf("\t// assuming it inlines.\n")
                for t in arch_types {
                    pf("\tcase archsimd.%s:\n", t)
                    pf("\t\tvar t bridge.%s = bridge.%s(a)\n", t, t)
                    pf("\t\treturn (any(t)).(%ss)\n", elem)
                }
                pf("\t}\n\tpanic(\"wrong type\")\n}\n\n")
            }
        }
        let to_from_filename = filepath::join(*go_root, "src", "simd", "tofrom_" + arch + ".go")
        format_and_write(to_from_filename, do_to_from_writes)
    }
    if minor_problem {
        pw("The logged warnings did not prevent generation of the midway API files, but the API is flawed (lacks emulations, documentation, etc).\n")
    }
}

// number_lines takes a slice of bytes, and returns a string where each line
// is numbered, starting from 1.
function number_lines(data: [byte]) -> string {
    let mutable buf = bytes::Buffer {}
    let r = bytes::new_reader(data)
    let mutable s = bufio::new_scanner(r)
    {
        let mutable i = 1
        while s.scan() {
            fmt::fprintf(&buf, "%d: %s\n", i, s.text())
            i += 1
        }
    }
    return buf.string()
}

function format_and_write(filename: string, do_writes: (io::Writer) -> unit) {
    if filename == "" {
        return
    }
    let (mutable f, mutable err) = os::create(filename)
    if err != nil {
        log::fatal(err)
    }
    defer f.close()
    let mutable out = &bytes::Buffer {}
    do_writes(out)
    let (b, _re_1_1) = format::source(out.bytes())
    err = _re_1_1
    if err != nil {
        fmt::fprintf(os::stderr, "There was a problem formatting the generated code for %s, %v\n", filename, err)
        fmt::fprintf(os::stderr, "%s\n", number_lines(out.bytes()))
        fmt::fprintf(os::stderr, "There was a problem formatting the generated code for %s, %v\n", filename, err)
        os::exit(1)
    } else {
        f.write(b)
        f.close()
    }
}
