// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Annotate Ref in Prog with C types by parsing gcc debug output.
// Conversion of debug output to Go types.

// Translated from go1.27.5 src/cmd/cgo/gcc.go
module main

import bytes
import debug.dwarf
import debug.elf
import debug.macho
import debug.pe
import encoding.binary
import errors
import flag
import fmt
import go.ast
import go.parser
import go.token
import internal.xcoff
import math
import os
import os.exec
import path.filepath
import slices
import strconv
import strings
import sync.atomic
import unicode
import unicode.utf8
import cmd.internal.quoted

let debug_define = flag::bool_val("debug-define", false, "print relevant #defines")

let debug_gcc = flag::bool_val("debug-gcc", false, "print gcc invocations")

let name_to_c = {
    "schar": "signed char",
    "uchar": "unsigned char",
    "ushort": "unsigned short",
    "uint": "unsigned int",
    "ulong": "unsigned long",
    "longlong": "long long",
    "ulonglong": "unsigned long long",
    "complexfloat": "float _Complex",
    "complexdouble": "double _Complex",
}

let mutable incomplete = "_cgopackage.Incomplete"

// cname returns the C name to use for C.s.
// The expansions are listed in nameToC and also
// struct_foo becomes "struct foo", and similarly for
// union and enum.
function cname(s: string) -> string {
    {
        let (t, ok) = name_to_c[s]
        if ok {
            return t
        }
    }
    {
        let (t, ok) = strings::cut_prefix(s, "struct_")
        if ok {
            return "struct " + t
        }
    }
    {
        let (t, ok) = strings::cut_prefix(s, "union_")
        if ok {
            return "union " + t
        }
    }
    {
        let (t, ok) = strings::cut_prefix(s, "enum_")
        if ok {
            return "enum " + t
        }
    }
    {
        let (t, ok) = strings::cut_prefix(s, "sizeof_")
        if ok {
            return "sizeof(" + cname(t) + ")"
        }
    }
    return s
}

// File.process_cgo_directives processes the import C preamble:
// 1. discards all #cgo CFLAGS, LDFLAGS, nocallback and noescape directives,
// so they don't make their way into _cgo_export.h.
// 2. parse the nocallback and noescape directives.
export function (mutable f: &File).process_cgo_directives() {
    let lines_in = strings::split(f.preamble, "\n")
    let mutable lines_out = ([string])::with_capacity(lines_in.length())
    f.no_callbacks = ({string: boolean})::new()
    f.no_escapes = ({string: boolean})::new()
    for line in lines_in {
        let l = strings::trim_space(line)
        if l.length() < 5 or l[..<4] != "#cgo" or not unicode::is_space(l[4] as character) {
            lines_out = lines_out.appending(line)
        } else {
            lines_out = lines_out.appending("")
            {
                let fields = strings::fields(l)
                if fields.length() == 3 {
                    let directive = fields[1]
                    let func_name = fields[2]
                    if directive == "nocallback" {
                        f.no_callbacks[func_name] = true
                    } else if directive == "noescape" {
                        f.no_escapes[func_name] = true
                    }
                }
            }
        }
    }
    f.preamble = strings::join(lines_out, "\n")
}

// Package.add_to_flag appends args to flag.
function (mutable p: &Package).add_to_flag(flag: string, args: [string]) {
    if flag == "CFLAGS" {
        for arg in args {
            if not strings::has_prefix(arg, "-g") {
                p.gcc_options = p.gcc_options.appending(arg)
            }
        }
    }
    if flag == "LDFLAGS" {
        p.ld_flags = p.ld_flags.extend(args)
    }
}

// split_quoted splits the string s around each instance of one or more consecutive
// white space characters while taking into account quotes and escaping, and
// returns an array of substrings of s or an empty list if s contains only white space.
// Single quotes and double quotes are recognized to prevent splitting within the
// quoted region, and are removed from the resulting substrings. If a quote in s
// isn't closed err will be set and r will have the unclosed argument as the
// last element. The backslash is used for escaping.
// For example, the following string:
// `a b:"c d" 'e''f'  "g\""`
// Would be parsed as:
// []string{"a", "b:c d", "ef", `g"`}
function split_quoted(s: string) -> ([string], Error) {
    let mutable err: Error = nil
    let mutable args: [string] = nil
    let mutable arg = ([character])::with_length(s.length())
    let mutable escaped = false
    let mutable quoted = false
    let mutable quote = '\x00'
    let mutable i = 0
    for r in s {
        when {
            escaped => {
                escaped = false
            }
            r == '\\' => {
                escaped = true
                continue
            }
            quote != 0 => {
                if r == quote {
                    quote = 0
                    continue
                }
            }
            r == '"' or r == '\'' => {
                quoted = true
                quote = r
                continue
            }
            unicode::is_space(r) => {
                if quoted or i > 0 {
                    quoted = false
                    args = args.appending(arg[..<i] as string)
                    i = 0
                }
                continue
            }
        }
        arg[i] = r
        i += 1
    }
    if quoted or i > 0 {
        args = args.appending(arg[..<i] as string)
    }
    if quote != 0 {
        err = errors::new("unclosed quote")
    } else if escaped {
        err = errors::new("unfinished escaping")
    }
    return (args, err)
}

// File.load_debug runs gcc to load debug information for the File. The debug
// information will be saved to the debugs field of the file, and be
// processed when Translate is called on the file later.
// loadDebug is called concurrently with different files.
function (mutable f: &File).load_debug(mutable p: &Package) {
    for cref in f.ref {
        cref.name.c = cname(cref.name.go)
    }
    let mutable ft = FileTypedefs { typedefs: ({string: boolean})::new() }
    let mutable num_typedefs = -1
    while ft.typedefs.length() > num_typedefs {
        num_typedefs = ft.typedefs.length()
        for info in ft.typedef_list {
            if f.name[info.typedef] != nil {
                continue
            }
            let n = &Name { go: info.typedef, c: info.typedef }
            f.name[info.typedef] = n
            f.name_pos[n] = info.pos
        }
        let need_type = p.guess_kinds(f)
        if need_type.length() > 0 {
            f.debugs = f.debugs.appending(p.load_dwarf(f, &ft, need_type))
        }
        if *godefs {
            break
        }
    }
}

// Package.translate rewrites f.AST, the original Go input, to remove
// references to the imported package C, replacing them with
// references to the equivalent Go types, functions, and variables.
// Preconditions: File.loadDebug must be called prior to translate.
export function (mutable p: &Package).translate(mutable f: &File) {
    let mutable conv = TypeConv {}
    conv.init(p.ptr_size, p.int_size)
    for d in f.debugs {
        p.record_types(f, d, &conv)
    }
    p.prepare_names(f)
    if p.rewrite_calls(f) {
        f.edit.insert(f.offset(f.ast.name.end()), "; import _cgo_unsafe \"unsafe\"")
    }
    p.rewrite_ref(f)
}

// File.load_defines coerces gcc into spitting out the #defines in use
// in the file f and saves relevant renamings in f.Name[name].Define.
// Returns true if env:CC is Clang
function (f: &File).load_defines(gcc_options: [string]) -> boolean {
    let mutable b = bytes::Buffer {}
    b.write_string(BUILTIN_PROLOG)
    b.write_string(f.preamble)
    let stdout = gcc_defines(b.bytes(), gcc_options)
    let mutable gcc_is_clang: boolean = false
    for line in strings::split_seq(stdout, "\n") {
        if line.length() < 9 or line[0..<7] != "#define" {
            continue
        }
        line = strings::trim_space(line[8..])
        let mutable key: string = ""
        let mutable val: string = ""
        let space_index = strings::index(line, " ")
        let tab_index = strings::index(line, "\t")
        if space_index == -1 and tab_index == -1 {
            continue
        } else if tab_index == -1 or (space_index != -1 and space_index < tab_index) {
            key = line[0..<space_index]
            val = strings::trim_space(line[space_index..])
        } else {
            key = line[0..<tab_index]
            val = strings::trim_space(line[tab_index..])
        }
        if key == "__clang__" {
            gcc_is_clang = true
        }
        {
            let mutable n = f.name[key]
            if n != nil {
                if *debug_define {
                    fmt::fprintf(os::stderr, "#define %s %s\n", key, val)
                }
                n.define = val
            }
        }
    }
    return gcc_is_clang
}

// Package.guess_kinds tricks gcc into revealing the kind of each
// name xxx for the references C.xxx in the Go input.
// The kind is either a constant, type, or variable.
// guessKinds is called concurrently with different files.
function (mutable p: &Package).guess_kinds(f: &File) -> [&Name] {
    let mutable names: [&Name] = nil
    let mutable need_type: [&Name] = nil
    let mutable optional = ({&Name: boolean})::new()
    for key in name_keys(f.name) {
        let mutable n = f.name[key]
        if n.define != "" {
            {
                let (i, err) = strconv::parse_int(n.define, 0, 64)
                if err == nil {
                    n.kind = "iconst"
                    n.const = fmt::sprintf("%#x", i)
                } else if n.define[0] == '\'' {
                    {
                        let (_, err) = parser::parse_expr(n.define)
                        if err == nil {
                            n.kind = "iconst"
                            n.const = n.define
                        }
                    }
                } else if n.define[0] == '"' {
                    {
                        let (_, err) = parser::parse_expr(n.define)
                        if err == nil {
                            n.kind = "sconst"
                            n.const = n.define
                        }
                    }
                }
            }
            if n.is_const() {
                continue
            }
        }
        if strings::has_prefix(n.c, "struct ") or strings::has_prefix(n.c, "union ") or strings::has_prefix(n.c, "enum ") {
            n.kind = "type"
            need_type = need_type.appending(n)
            continue
        }
        if (goos == "darwin" or goos == "ios") and strings::has_suffix(n.c, "Ref") {
            let s = n.c[..<n.c.length() - 3] + "GetTypeID"
            let n = &Name { go: s, c: s }
            names = names.appending(n)
            optional[n] = true
        }
        names = names.appending(n)
    }
    if names.length() == 0 {
        return need_type
    }
    let mutable b = bytes::Buffer {}
    b.write_string(BUILTIN_PROLOG)
    b.write_string(f.preamble)
    for (i, n) in names {
        fmt::fprintf(&b, "#line %d \"not-declared\"\n" + "void __cgo_f_%d_1(void) { __typeof__(%s) *__cgo_undefined__1; }\n" + "#line %d \"not-type\"\n" + "void __cgo_f_%d_2(void) { %s *__cgo_undefined__2; }\n" + "#line %d \"not-int-const\"\n" + "void __cgo_f_%d_3(void) { enum { __cgo_undefined__3 = (%s)*1 }; }\n" + "#line %d \"not-num-const\"\n" + "void __cgo_f_%d_4(void) { static const double __cgo_undefined__4 = (%s); }\n" + "#line %d \"not-str-lit\"\n" + "void __cgo_f_%d_5(void) { static const char __cgo_undefined__5[] = (%s); }\n", i + 1, i + 1, n.c, i + 1, i + 1, n.c, i + 1, i + 1, n.c, i + 1, i + 1, n.c, i + 1, i + 1, n.c)
    }
    fmt::fprintf(&b, "#line 1 \"completed\"\n" + "int __cgo__1 = __cgo__2;\n")
    let mutable stderr = p.gcc_errors(b.bytes(), "-fdiagnostics-color=never")
    if strings::contains(stderr, "unrecognized command line option") {
        stderr = p.gcc_errors(b.bytes())
    }
    if stderr == "" {
        fatalf("%s produced no output\non input:\n%s", gcc_base_cmd[0], b.bytes())
    }
    let mutable completed = false
    let mutable sniff = ([integer])::with_length(names.length())
    const NOT_TYPE = 1
    const NOT_INT_CONST = 2
    const NOT_NUM_CONST = 4
    const NOT_STR_LITERAL = 8
    const NOT_DECLARED = 16
    let mutable saw_unmatched_errors = false
    for line in strings::split_seq(stderr, "\n") {
        let is_error = strings::contains(line, ": error:")
        let is_error_note = strings::contains(line, ": note:") and saw_unmatched_errors
        if not is_error and not is_error_note {
            continue
        }
        let c1 = strings::index(line, ":")
        if c1 < 0 {
            continue
        }
        let mutable c2 = strings::index(line[c1 + 1..], ":")
        if c2 < 0 {
            continue
        }
        c2 += c1 + 1
        let filename = line[..<c1]
        let (mutable i, _) = strconv::atoi(line[c1 + 1..<c2])
        i -= 1
        if i < 0 or i >= names.length() {
            if is_error {
                saw_unmatched_errors = true
            }
            continue
        }
        when filename is {
            "completed" => {
                completed = true
            }
            "not-declared" => {
                sniff[i] |= NOT_DECLARED
            }
            "not-type" => {
                sniff[i] |= NOT_TYPE
            }
            "not-int-const" => {
                sniff[i] |= NOT_INT_CONST
            }
            "not-num-const" => {
                sniff[i] |= NOT_NUM_CONST
            }
            "not-str-lit" => {
                sniff[i] |= NOT_STR_LITERAL
            }
            _ => {
                if is_error {
                    saw_unmatched_errors = true
                }
                continue
            }
        }
        saw_unmatched_errors = false
    }
    if not completed {
        fatalf("%s did not produce error at completed:1\non input:\n%s\nfull error output:\n%s", gcc_base_cmd[0], b.bytes(), stderr)
    }
    for (i, n) in names {
        when sniff[i] is {
            (NOT_STR_LITERAL | NOT_TYPE) => {
                n.kind = "iconst"
            }
            ((NOT_INT_CONST | NOT_STR_LITERAL) | NOT_TYPE) => {
                n.kind = "fconst"
            }
            ((NOT_INT_CONST | NOT_NUM_CONST) | NOT_TYPE) => {
                n.kind = "sconst"
            }
            ((NOT_INT_CONST | NOT_NUM_CONST) | NOT_STR_LITERAL) => {
                n.kind = "type"
            }
            (((NOT_INT_CONST | NOT_NUM_CONST) | NOT_STR_LITERAL) | NOT_TYPE) => {
                n.kind = "not-type"
            }
            _ => {
                if sniff[i] & NOT_DECLARED != 0 and optional[n] {
                    continue
                }
                error_(f.name_pos[n], "could not determine what C.%s refers to", fix_go(n.go))
            }
        }
        need_type = need_type.appending(n)
    }
    if nerrors > 0 {
        let preamble_errors = p.gcc_errors((BUILTIN_PROLOG + f.preamble) as [byte])
        if preamble_errors.length() > 0 {
            error_(token::NO_POS, "\n%s errors for preamble:\n%s", gcc_base_cmd[0], preamble_errors)
        }
        fatalf("unresolved names")
    }
    return need_type
}

// Package.load_dwarf parses the DWARF debug information generated
// by gcc to learn the details of the constants, variables, and types
// being referred to as C.xxx.
// loadDwarf is called concurrently with different files.
function (mutable p: &Package).load_dwarf(f: &File, mutable ft: &FileTypedefs, names: [&Name]) -> &Debug {
    let mutable b = bytes::Buffer {}
    b.write_string(BUILTIN_PROLOG)
    b.write_string(f.preamble)
    b.write_string("#line 1 \"cgo-dwarf-inference\"\n")
    for (i, n) in names {
        fmt::fprintf(&b, "__typeof__(%s) *__cgo__%d;\n", n.c, i)
        if n.kind == "iconst" {
            fmt::fprintf(&b, "enum { __cgo_enum__%d = %s };\n", i, n.c)
        }
    }
    fmt::fprintf(&b, "long long __cgodebug_ints[] = {\n")
    for n in names {
        if n.kind == "iconst" {
            fmt::fprintf(&b, "\t%s,\n", n.c)
        } else {
            fmt::fprintf(&b, "\t0,\n")
        }
    }
    fmt::fprintf(&b, "\t1\n")
    fmt::fprintf(&b, "};\n")
    fmt::fprintf(&b, "double __cgodebug_floats[] = {\n")
    for n in names {
        if n.kind == "fconst" {
            fmt::fprintf(&b, "\t%s,\n", n.c)
        } else {
            fmt::fprintf(&b, "\t0,\n")
        }
    }
    fmt::fprintf(&b, "\t1\n")
    fmt::fprintf(&b, "};\n")
    for (i, n) in names {
        if n.kind == "sconst" {
            fmt::fprintf(&b, "const char __cgodebug_str__%d[] = %s;\n", i, n.c)
            fmt::fprintf(&b, "const unsigned long long __cgodebug_strlen__%d = sizeof(%s)-1;\n", i, n.c)
        }
    }
    let (mutable d, ints, floats, strs) = p.gcc_debug(b.bytes(), names.length())
    let mutable types = ([dwarf::Type])::with_length(names.length())
    let mutable r = d.reader()
    loop {
        let (mutable e, err) = r.next()
        if err != nil {
            fatalf("reading DWARF entry: %s", err)
        }
        if e == nil {
            break
        }
        when e.tag is {
            dwarf::TAG_VARIABLE => {
                let (name, _) = try_as<string>(e.val(dwarf::ATTR_NAME))
                if name == "" {
                    break
                }
                let (typ_off, _) = try_as<dwarf::Offset>(e.val(dwarf::ATTR_TYPE))
                if typ_off == 0 {
                    if e.val(dwarf::ATTR_SPECIFICATION) != nil {
                        break
                    }
                    fatalf("malformed DWARF TagVariable entry")
                }
                if not strings::has_prefix(name, "__cgo__") {
                    break
                }
                let (typ, mutable err) = d.type(typ_off)
                if err != nil {
                    fatalf("loading DWARF type: %s", err)
                }
                let (t, ok) = try_as<&dwarf::PtrType>(typ)
                if not ok or t == nil {
                    fatalf("internal error: %s has non-pointer type", name)
                }
                let mutable i: integer = 0
                (i, err) = strconv::atoi(name[7..])
                if err != nil {
                    fatalf("malformed __cgo__ name: %s", name)
                }
                types[i] = t.type
                ft.record_typedefs(t.type, f.name_pos[names[i]])
            }
        }
        if e.tag != dwarf::TAG_COMPILE_UNIT {
            r.skip_children()
        }
    }
    return &Debug { names: names, types: types, ints: ints, floats: floats, strs: strs }
}

// Debug is the data extracted by running an iteration of loadDWARF on a file.
struct Debug {
    names: [&Name],
    types: [dwarf::Type],
    ints: [int64],
    floats: [float],
    strs: [string],
}

function (p: &Package).record_types(f: &File, data: &Debug, mutable conv: &TypeConv) {
    let names = data.names
    let types = data.types
    let ints = data.ints
    let floats = data.floats
    let strs = data.strs
    for (i, n) in names {
        if strings::has_suffix(n.go, "GetTypeID") and types[i].string() == "func() CFTypeID" {
            conv.get_type_i_ds[n.go[..<n.go.length() - 9]] = true
        }
    }
    for (i, n) in names {
        if types[i] == nil {
            continue
        }
        let pos = f.name_pos[n]
        let (f, fok) = try_as<&dwarf::FuncType>(types[i])
        if n.kind != "type" and fok {
            n.kind = "func"
            n.func_type = conv.func_type(f, pos)
        } else {
            n.type = conv.type(types[i], pos)
            when n.kind is {
                "iconst" => {
                    if i < ints.length() {
                        {
                            let (_, ok) = try_as<&dwarf::UintType>(types[i])
                            if ok {
                                n.const = fmt::sprintf("%#x", ints[i] as uint64)
                            } else {
                                n.const = fmt::sprintf("%#x", ints[i])
                            }
                        }
                    }
                }
                "fconst" => {
                    if i >= floats.length() {
                        break
                    }
                    when base(types[i]) is {
                        &dwarf::IntType | &dwarf::UintType => {
                            n.kind = "var"
                        }
                        _ => {
                            n.const = fmt::sprintf("%f", floats[i])
                        }
                    }
                }
                "sconst" => {
                    if i < strs.length() {
                        n.const = fmt::sprintf("%q", strs[i])
                    }
                }
            }
        }
        conv.finish_type(pos)
    }
}

struct FileTypedefs {
    typedefs: {string: boolean},
    typedef_list: [TypedefInfo],
}

// FileTypedefs.record_typedefs remembers in ft.typedefs all the typedefs used in dtypes and its children.
function (mutable ft: &FileTypedefs).record_typedefs(dtype: dwarf::Type, pos: token::Pos) {
    ft.record_typedefs1(dtype, pos, ({dwarf::Type: boolean})::new())
}

function (mutable ft: &FileTypedefs).record_typedefs1(dtype: dwarf::Type, pos: token::Pos, mutable visited: {dwarf::Type: boolean}) {
    if dtype == nil {
        return
    }
    if visited[dtype] {
        return
    }
    visited[dtype] = true
    when dtype is {
        &dwarf::TypedefType as dt => {
            if strings::has_prefix(dt.common_type.name, "__builtin") {
                return
            }
            if not ft.typedefs[dt.common_type.name] {
                ft.typedefs[dt.common_type.name] = true
                ft.typedef_list = ft.typedef_list.appending(TypedefInfo { typedef: dt.common_type.name, pos: pos })
                ft.record_typedefs1(dt.type, pos, visited)
            }
        }
        &dwarf::PtrType as dt => {
            ft.record_typedefs1(dt.type, pos, visited)
        }
        &dwarf::ArrayType as dt => {
            ft.record_typedefs1(dt.type, pos, visited)
        }
        &dwarf::QualType as dt => {
            ft.record_typedefs1(dt.type, pos, visited)
        }
        &dwarf::FuncType as dt => {
            ft.record_typedefs1(dt.return_type, pos, visited)
            for a in dt.param_type {
                ft.record_typedefs1(a, pos, visited)
            }
        }
        &dwarf::StructType as dt => {
            for l in dt.field {
                ft.record_typedefs1(l.type, pos, visited)
            }
        }
    }
}

// Package.prepare_names finalizes the Kind field of not-type names and sets
// the mangled name of all names.
function (mutable p: &Package).prepare_names(f: &File) {
    for n in f.name.values() {
        if n.kind == "not-type" {
            if n.define == "" {
                n.kind = "var"
            } else {
                n.kind = "macro"
                n.func_type = &FuncType { result: n.type, go: &ast::FuncType { results: &ast::FieldList { list: [&ast::Field { type: n.type.go }] } } }
            }
        }
        p.mangle_name(n)
        if n.kind == "type" and typedef[n.mangle] == nil {
            typedef[n.mangle] = n.type
        }
    }
}

// Package.mangle_name does name mangling to translate names
// from the original Go source files to the names
// used in the final Go files generated by cgo.
function (p: &Package).mangle_name(mutable n: &Name) {
    let mutable prefix = "_C"
    if *gccgo and n.is_var() {
        prefix = "C"
    }
    n.mangle = prefix + n.kind + "_" + n.go
}

function (f: &File).is_mangled_name(s: string) -> boolean {
    let (t, ok) = strings::cut_prefix(s, "_C")
    if not ok {
        return false
    }
    return slices::contains_func(name_kinds, function(k: string) -> boolean {
        return strings::has_prefix(t, k + "_")
    })
}

// Package.rewrite_calls rewrites all calls that pass pointers to check that
// they follow the rules for passing pointers between Go and C.
// This reports whether the package needs to import unsafe as _cgo_unsafe.
function (mutable p: &Package).rewrite_calls(mutable f: &File) -> boolean {
    let mutable needs_unsafe = false
    for call in f.calls {
        if call.done {
            continue
        }
        let start = f.offset(call.call.pos())
        let end = f.offset(call.call.end())
        let (str, nu) = p.rewrite_call(f, call)
        if str != "" {
            f.edit.replace(start, end, str)
            if nu {
                needs_unsafe = true
            }
        }
    }
    return needs_unsafe
}

// Package.rewrite_call rewrites one call to add pointer checks.
// If any pointer checks are required, we rewrite the call into a
// function literal that calls _cgoCheckPointer for each pointer
// argument and then calls the original function.
// This returns the rewritten call and whether the package needs to
// import unsafe as _cgo_unsafe.
// If it returns the empty string, the call did not need to be rewritten.
function (mutable p: &Package).rewrite_call(f: &File, mutable call: &Call) -> (string, boolean) {
    let mutable goname: string = ""
    when call.call.fun is {
        &ast::SelectorExpr as fun => {
            goname = fun.sel.name
        }
        &ast::Ident as fun => {
            goname = strings::trim_prefix(fun.name, "_C2func_")
            goname = strings::trim_prefix(goname, "_Cfunc_")
        }
    }
    if goname == "" or goname == "malloc" {
        return ("", false)
    }
    let name = f.name[goname]
    if name == nil or name.kind != "func" {
        return ("", false)
    }
    let params = name.func_type.params
    let mutable args = call.call.args
    let end = call.call.end()
    if args.length() != params.length() {
        return ("", false)
    }
    let mutable any_val = false
    for (i, param) in params {
        if p.needs_pointer_check(f, param.go, args[i]) {
            any_val = true
            break
        }
    }
    if not any_val {
        return ("", false)
    }
    let mutable sb = bytes::Buffer {}
    sb.write_string("func() ")
    if call.deferred {
        sb.write_string("func() ")
    }
    let mutable needs_unsafe = false
    let mutable result = false
    let mutable two_results = false
    if not call.deferred {
        for ref in f.ref {
            if ref.expr != &call.call.fun {
                continue
            }
            if ref.context == CTX_CALL2 {
                sb.write_string("(")
                result = true
                two_results = true
            }
            break
        }
        if name.func_type.result != nil {
            let rtype = p.rewrite_unsafe(name.func_type.result.go)
            if rtype != name.func_type.result.go {
                needs_unsafe = true
            }
            sb.write_string(gofmt(rtype))
            result = true
        }
        if two_results {
            if name.func_type.result == nil {
                sb.write_string("_Ctype_void")
            }
            sb.write_string(", error)")
        }
    }
    sb.write_string("{ ")
    let mutable sb_check = bytes::Buffer {}
    for (i, param) in params {
        let orig_arg = args[i]
        let (arg, nu) = p.mangle(f, &args[i], true)
        if nu {
            needs_unsafe = true
        }
        let ptype = p.rewrite_unsafe(param.go)
        if not p.needs_pointer_check(f, param.go, args[i]) or param.bad_pointer or p.check_unsafe_string_data(args[i]) {
            if ptype != param.go {
                needs_unsafe = true
            }
            fmt::fprintf(&sb, "var _cgo%d %s = %s; ", i, gofmt(ptype), gofmt_pos(arg, orig_arg.pos()))
            continue
        }
        if p.check_index(&sb, &sb_check, arg, i) {
            continue
        }
        if p.check_addr(&sb, &sb_check, arg, i) {
            continue
        }
        if p.check_slice(&sb, &sb_check, arg, i) {
            continue
        }
        fmt::fprintf(&sb, "_cgo%d := %s; ", i, gofmt_pos(arg, orig_arg.pos()))
        fmt::fprintf(&sb_check, "_cgoCheckPointer(_cgo%d, nil); ", i)
    }
    if call.deferred {
        sb.write_string("return func() { ")
    }
    sb.write_string(sb_check.string())
    if result {
        sb.write_string("return ")
    }
    let (m, nu) = p.mangle(f, &call.call.fun, false)
    if nu {
        needs_unsafe = true
    }
    sb.write_string(gofmt_pos(m, end))
    sb.write_string("(")
    for i in 0..<params.length() {
        if i > 0 {
            sb.write_string(", ")
        }
        fmt::fprintf(&sb, "_cgo%d", i)
    }
    sb.write_string("); ")
    if call.deferred {
        sb.write_string("}")
    }
    sb.write_string("}")
    if call.deferred {
        sb.write_string("()")
    }
    sb.write_string("()")
    return (sb.string(), needs_unsafe)
}

// Package.needs_pointer_check reports whether the type t needs a pointer check.
// This is true if t is a pointer and if the value to which it points
// might contain a pointer.
function (mutable p: &Package).needs_pointer_check(f: &File, t: ast::Expr, arg: ast::Expr) -> boolean {
    {
        let (id, ok) = try_as<&ast::Ident>(arg)
        if ok and id.name == "nil" {
            return false
        }
    }
    return p.has_pointer(f, t, true)
}

// Package.has_pointer is used by needsPointerCheck. If top is true it returns
// whether t is or contains a pointer that might point to a pointer.
// If top is false it reports whether t is or contains a pointer.
// f may be nil.
function (mutable p: &Package).has_pointer(f: &File, t: ast::Expr, top: boolean) -> boolean {
    {
        let t = t
        when t is {
            &ast::ArrayType as t => {
                if t.len == nil {
                    if not top {
                        return true
                    }
                    return p.has_pointer(f, t.elt, false)
                }
                return p.has_pointer(f, t.elt, top)
            }
            &ast::StructType as t => {
                return slices::contains_func(t.fields.list, function(field: &ast::Field) -> boolean {
                    return p.has_pointer(f, field.type, top)
                })
            }
            &ast::StarExpr as t => {
                if not top {
                    return true
                }
                if union_with_pointer[t.x] {
                    return true
                }
                return p.has_pointer(f, t.x, false)
            }
            &ast::FuncType | &ast::InterfaceType | &ast::MapType | &ast::ChanType => {
                return true
            }
            &ast::Ident as t => {
                for d in p.decl {
                    let (gd, ok) = try_as<&ast::GenDecl>(d)
                    if not ok or gd.tok != token::TYPE {
                        continue
                    }
                    for spec in gd.specs {
                        let (ts, ok) = try_as<&ast::TypeSpec>(spec)
                        if not ok {
                            continue
                        }
                        if ts.name.name == t.name {
                            return p.has_pointer(f, ts.type, top)
                        }
                    }
                }
                {
                    let def = typedef[t.name]
                    if def != nil {
                        return p.has_pointer(f, def.go, top)
                    }
                }
                if t.name == "string" {
                    return not top
                }
                if t.name == "error" {
                    return true
                }
                if t.name == "any" {
                    return true
                }
                if go_types[t.name] != nil {
                    return false
                }
                return true
            }
            &ast::SelectorExpr as t => {
                {
                    let (l, ok) = try_as<&ast::Ident>(t.x)
                    if not ok or l.name != "C" {
                        return true
                    }
                }
                if f == nil {
                    return true
                }
                let name = f.name[t.sel.name]
                if name != nil and name.kind == "type" and name.type != nil and name.type.go != nil {
                    return p.has_pointer(f, name.type.go, top)
                }
                return true
            }
            _ => {
                error_(t.pos(), "could not understand type %s", gofmt(t))
                return true
            }
        }
    }
}

// Package.mangle replaces references to C names in arg with the mangled names,
// rewriting calls when it finds them.
// It removes the corresponding references in f.Ref and f.Calls, so that we
// don't try to do the replacement again in rewriteRef or rewriteCall.
// If addPosition is true, add position info to the idents of C names in arg.
function (mutable p: &Package).mangle(mutable f: &File, arg: &ast::Expr, add_position: boolean) -> (ast::Expr, boolean) {
    let mutable needs_unsafe = false
    f.walk(arg, CTX_EXPR, function(f: &File, arg: any, context: AstContext) {
        let (mutable px, mutable ok) = try_as<&ast::Expr>(arg)
        if not ok {
            return
        }
        let mutable sel: &ast::SelectorExpr = nil
        (sel, ok) = try_as<&ast::SelectorExpr>(*px)
        if ok {
            {
                let (l, ok) = try_as<&ast::Ident>(sel.x)
                if not ok or l.name != "C" {
                    return
                }
            }
            for r in f.ref {
                if r.expr == px {
                    *px = p.rewrite_name(f, r, add_position)
                    r.done = true
                    break
                }
            }
            return
        }
        let mutable call: &ast::CallExpr = nil
        (call, ok) = try_as<&ast::CallExpr>(*px)
        if not ok {
            return
        }
        for c in f.calls {
            if not c.done and c.call.lparen == call.lparen {
                let (cstr, nu) = p.rewrite_call(f, c)
                if cstr != "" {
                    *px = ast::new_ident(cstr)
                    if nu {
                        needs_unsafe = true
                    }
                    c.done = true
                }
            }
        }
    })
    return (*arg, needs_unsafe)
}

// Package.check_index checks whether arg has the form &a[i], possibly inside
// type conversions. If so, then in the general case it writes
// _cgoIndexNN := a
// _cgoNN := &cgoIndexNN[i] // with type conversions, if any
// to sb, and writes
// _cgoCheckPointer(_cgoNN, _cgoIndexNN)
// to sbCheck, and returns true. If a is a simple variable or field reference,
// it writes
// _cgoIndexNN := &a
// and dereferences the uses of _cgoIndexNN. Taking the address avoids
// making a copy of an array.
// This tells _cgoCheckPointer to check the complete contents of the
// slice or array being indexed, but no other part of the memory allocation.
function (mutable p: &Package).check_index(sb: &bytes::Buffer, sb_check: &bytes::Buffer, arg: ast::Expr, i: integer) -> boolean {
    let mutable x = arg
    loop {
        let (c, ok) = try_as<&ast::CallExpr>(x)
        if not ok or c.args.length() != 1 {
            break
        }
        if not p.is_type(c.fun) and not p.is_unsafe_data(c.fun, false) {
            break
        }
        x = c.args[0]
    }
    let (u, mutable ok) = try_as<&ast::UnaryExpr>(x)
    if not ok or u.op != token::AND {
        return false
    }
    let mutable index: &ast::IndexExpr = nil
    (index, ok) = try_as<&ast::IndexExpr>(u.x)
    if not ok {
        return false
    }
    let mutable addr = ""
    let mutable deref = ""
    if p.is_variable(index.x) {
        addr = "&"
        deref = "*"
    }
    fmt::fprintf(sb, "_cgoIndex%d := %s%s; ", i, addr, gofmt_pos(index.x, index.x.pos()))
    let orig_x = index.x
    index.x = ast::new_ident(fmt::sprintf("_cgoIndex%d", i))
    if deref == "*" {
        index.x = &ast::StarExpr { x: index.x }
    }
    fmt::fprintf(sb, "_cgo%d := %s; ", i, gofmt_pos(arg, arg.pos()))
    index.x = orig_x
    fmt::fprintf(sb_check, "_cgoCheckPointer(_cgo%d, %s_cgoIndex%d); ", i, deref, i)
    return true
}

// Package.check_addr checks whether arg has the form &x, possibly inside type
// conversions. If so, it writes
// _cgoBaseNN := &x
// _cgoNN := _cgoBaseNN // with type conversions, if any
// to sb, and writes
// _cgoCheckPointer(_cgoBaseNN, true)
// to sbCheck, and returns true. This tells _cgoCheckPointer to check
// just the contents of the pointer being passed, not any other part
// of the memory allocation. This is run after checkIndex, which looks
// for the special case of &a[i], which requires different checks.
function (mutable p: &Package).check_addr(sb: &bytes::Buffer, sb_check: &bytes::Buffer, mutable arg: ast::Expr, i: integer) -> boolean {
    let mutable px = &arg
    loop {
        let (mutable c, ok) = try_as<&ast::CallExpr>(*px)
        if not ok or c.args.length() != 1 {
            break
        }
        if not p.is_type(c.fun) and not p.is_unsafe_data(c.fun, false) {
            break
        }
        px = &c.args[0]
    }
    {
        let (u, ok) = try_as<&ast::UnaryExpr>(*px)
        if not ok or u.op != token::AND {
            return false
        }
    }
    fmt::fprintf(sb, "_cgoBase%d := %s; ", i, gofmt_pos(*px, (*px).pos()))
    let orig_x = *px
    *px = ast::new_ident(fmt::sprintf("_cgoBase%d", i))
    fmt::fprintf(sb, "_cgo%d := %s; ", i, gofmt_pos(arg, arg.pos()))
    *px = orig_x
    fmt::fprintf(sb_check, "_cgoCheckPointer(_cgoBase%d, 0 == 0); ", i)
    return true
}

// Package.check_slice checks whether arg has the form x[i:j], possibly inside
// type conversions. If so, it writes
// _cgoSliceNN := x[i:j]
// _cgoNN := _cgoSliceNN // with type conversions, if any
// to sb, and writes
// _cgoCheckPointer(_cgoSliceNN, true)
// to sbCheck, and returns true. This tells _cgoCheckPointer to check
// just the contents of the slice being passed, not any other part
// of the memory allocation.
function (mutable p: &Package).check_slice(sb: &bytes::Buffer, sb_check: &bytes::Buffer, mutable arg: ast::Expr, i: integer) -> boolean {
    let mutable px = &arg
    loop {
        let (mutable c, ok) = try_as<&ast::CallExpr>(*px)
        if not ok or c.args.length() != 1 {
            break
        }
        if not p.is_type(c.fun) and not p.is_unsafe_data(c.fun, false) {
            break
        }
        px = &c.args[0]
    }
    {
        let (_, ok) = try_as<&ast::SliceExpr>(*px)
        if not ok {
            return false
        }
    }
    fmt::fprintf(sb, "_cgoSlice%d := %s; ", i, gofmt_pos(*px, (*px).pos()))
    let orig_x = *px
    *px = ast::new_ident(fmt::sprintf("_cgoSlice%d", i))
    fmt::fprintf(sb, "_cgo%d := %s; ", i, gofmt_pos(arg, arg.pos()))
    *px = orig_x
    fmt::fprintf(sb_check, "_cgoCheckPointer(_cgoSlice%d, 0 == 0); ", i)
    return true
}

// Package.check_unsafe_string_data checks for a call to unsafe.StringData.
// The result of that call can't contain a pointer so there is
// no need to call _cgoCheckPointer.
function (mutable p: &Package).check_unsafe_string_data(arg: ast::Expr) -> boolean {
    let mutable x = arg
    loop {
        let (c, ok) = try_as<&ast::CallExpr>(x)
        if not ok or c.args.length() != 1 {
            break
        }
        if p.is_unsafe_data(c.fun, true) {
            return true
        }
        if not p.is_type(c.fun) {
            break
        }
        x = c.args[0]
    }
    return false
}

// Package.is_type reports whether the expression is definitely a type.
// This is conservative--it returns false for an unknown identifier.
function (mutable p: &Package).is_type(t: ast::Expr) -> boolean {
    when t is {
        &ast::SelectorExpr as t => {
            let (id, ok) = try_as<&ast::Ident>(t.x)
            if not ok {
                return false
            }
            if id.name == "unsafe" and t.sel.name == "Pointer" {
                return true
            }
            if id.name == "C" and typedef["_Ctype_" + t.sel.name] != nil {
                return true
            }
            return false
        }
        &ast::Ident as t => {
            when t.name is {
                "unsafe.Pointer" | "bool" | "byte" | "complex64" | "complex128" | "error" | "float32" | "float64" | "int" | "int8" | "int16" | "int32" | "int64" | "rune" | "string" | "uint" | "uint8" | "uint16" | "uint32" | "uint64" | "uintptr" => {
                    return true
                }
            }
            if strings::has_prefix(t.name, "_Ctype_") {
                return true
            }
        }
        &ast::ParenExpr as t => {
            return p.is_type(t.x)
        }
        &ast::StarExpr as t => {
            return p.is_type(t.x)
        }
        &ast::ArrayType | &ast::StructType | &ast::FuncType | &ast::InterfaceType | &ast::MapType | &ast::ChanType => {
            return true
        }
    }
    return false
}

// Package.is_unsafe_data reports whether the expression is unsafe.StringData
// or unsafe.SliceData. We can ignore these when checking for pointers
// because they don't change whether or not their argument contains
// any Go pointers. If onlyStringData is true we only check for StringData.
function (p: &Package).is_unsafe_data(x: ast::Expr, only_string_data: boolean) -> boolean {
    let (st, mutable ok) = try_as<&ast::SelectorExpr>(x)
    if not ok {
        return false
    }
    let mutable id: &ast::Ident = nil
    (id, ok) = try_as<&ast::Ident>(st.x)
    if not ok {
        return false
    }
    if id.name != "unsafe" {
        return false
    }
    if not only_string_data and st.sel.name == "SliceData" {
        return true
    }
    return st.sel.name == "StringData"
}

// Package.is_variable reports whether x is a variable, possibly with field references.
function (mutable p: &Package).is_variable(x: ast::Expr) -> boolean {
    when x is {
        &ast::Ident => {
            return true
        }
        &ast::SelectorExpr as x => {
            return p.is_variable(x.x)
        }
        &ast::IndexExpr => {
            return true
        }
    }
    return false
}

// Package.rewrite_unsafe returns a version of t with references to unsafe.Pointer
// rewritten to use _cgo_unsafe.Pointer instead.
function (mutable p: &Package).rewrite_unsafe(t: ast::Expr) -> ast::Expr {
    when t is {
        &ast::Ident as t => {
            if t.name == "unsafe.Pointer" {
                return ast::new_ident("_cgo_unsafe.Pointer")
            }
        }
        &ast::ArrayType as t => {
            let t1 = p.rewrite_unsafe(t.elt)
            if t1 != t.elt {
                let mutable r = *t
                r.elt = t1
                return &r
            }
        }
        &ast::StructType as t => {
            let mutable changed = false
            let mutable fields = *t.fields
            fields.list = nil
            for f in t.fields.list {
                let ft = p.rewrite_unsafe(f.type)
                if ft == f.type {
                    fields.list = fields.list.appending(f)
                } else {
                    let mutable fn = *f
                    fn.type = ft
                    fields.list = fields.list.appending(&fn)
                    changed = true
                }
            }
            if changed {
                let mutable r = *t
                r.fields = &fields
                return &r
            }
        }
        &ast::StarExpr as t => {
            let x1 = p.rewrite_unsafe(t.x)
            if x1 != t.x {
                let mutable r = *t
                r.x = x1
                return &r
            }
        }
    }
    return t
}

// Package.rewrite_ref rewrites all the C.xxx references in f.AST to refer to the
// Go equivalents, now that we have figured out the meaning of all
// the xxx. In *godefs mode, rewriteRef replaces the names
// with full definitions instead of mangled names.
function (mutable p: &Package).rewrite_ref(mutable f: &File) {
    let mutable functions = ({string: boolean})::new()
    for n in f.name.values() {
        if n.kind == "func" {
            functions[n.go] = false
        }
    }
    for r in f.ref {
        if r.name.is_const() and r.name.const == "" {
            error_(r.pos(), "unable to find value of constant C.%s", fix_go(r.name.go))
        }
        if r.name.kind == "func" {
            when r.context is {
                CTX_CALL | CTX_CALL2 => {
                    functions[r.name.go] = true
                }
            }
        }
        let mutable expr = p.rewrite_name(f, r, false)
        if *godefs {
            if r.name.type != nil and r.name.kind == "type" {
                expr = r.name.type.go
            }
            {
                let (id, ok) = try_as<&ast::Ident>(expr)
                if ok {
                    {
                        let t = typedef[id.name]
                        if t != nil {
                            expr = t.go
                        }
                    }
                    if id.name == r.name.mangle and r.name.const != "" {
                        expr = ast::new_ident(r.name.const)
                    }
                }
            }
        }
        let pos = (*r.expr).pos()
        {
            let (x, ok) = try_as<&ast::Ident>(expr)
            if ok {
                expr = &ast::Ident { name_pos: pos, name: x.name }
            }
        }
        let old = *r.expr
        *r.expr = expr
        if not r.done {
            let mutable repl = " " + gofmt_pos(expr, old.pos())
            let end = fset.position(old.end())
            let mutable sub = 0
            if r.name.kind != "type" {
                sub = 1
            }
            if end.column > sub {
                repl = fmt::sprintf("%s /*line :%d:%d*/", repl, end.line, end.column - sub)
            }
            if r.name.kind != "type" {
                repl = "(" + repl + ")"
            }
            f.edit.replace(f.offset(old.pos()), f.offset(old.end()), repl)
        }
    }
    for (name, used) in functions {
        if not used {
            f.name.remove(name)
        }
    }
}

// Package.rewrite_name returns the expression used to rewrite a reference.
// If addPosition is true, add position info in the ident name.
function (mutable p: &Package).rewrite_name(mutable f: &File, mutable r: &Ref, add_position: boolean) -> ast::Expr {
    let mutable get_new_ident = ast::new_ident
    if add_position {
        get_new_ident = function(new_name: string) -> &ast::Ident {
            let mangled_ident = ast::new_ident(new_name)
            if new_name.length() == r.name.go.length() {
                return mangled_ident
            }
            let p = fset.position((*r.expr).end())
            if p.column == 0 {
                return mangled_ident
            }
            return ast::new_ident(fmt::sprintf("%s /*line :%d:%d*/", new_name, p.line, p.column))
        }
    }
    let mutable expr: ast::Expr = get_new_ident(r.name.mangle)
    when r.context is {
        CTX_CALL | CTX_CALL2 => {
            if r.name.kind != "func" {
                if r.name.kind == "type" {
                    r.context = CTX_TYPE
                    if r.name.type == nil {
                        error_(r.pos(), "invalid conversion to C.%s: undefined C type '%s'", fix_go(r.name.go), r.name.c)
                    }
                    break
                }
                error_(r.pos(), "call of non-function C.%s", fix_go(r.name.go))
                break
            }
            if r.context == CTX_CALL2 {
                if builtin_defs[r.name.go] != "" {
                    error_(r.pos(), "no two-result form for C.%s", r.name.go)
                    break
                }
                let mutable n = f.name["2" + r.name.go]
                if n == nil {
                    n = &Name {}
                    *n = *r.name
                    n.add_error = true
                    n.mangle = "_C2func_" + n.go
                    f.name["2" + r.name.go] = n
                }
                expr = get_new_ident(n.mangle)
                r.name = n
                break
            }
        }
        CTX_EXPR => {
            when r.name.kind is {
                "func" => {
                    if builtin_defs[r.name.c] != "" {
                        error_(r.pos(), "use of builtin '%s' not in function call", fix_go(r.name.c))
                    }
                    let fp_name = "fp_" + r.name.go
                    let mutable name = f.name[fp_name]
                    if name == nil {
                        name = &Name {
                            go: fp_name,
                            c: r.name.c,
                            kind: "fpvar",
                            type: &Type { size: p.ptr_size, align: p.ptr_size, c: c("void*"), go: ast::new_ident("unsafe.Pointer") },
                        }
                        p.mangle_name(name)
                        f.name[fp_name] = name
                    }
                    r.name = name
                    expr = &ast::CallExpr { fun: &ast::Ident { name_pos: (*r.expr).pos(), name: "_Cgo_ptr" }, args: [get_new_ident(name.mangle)] }
                }
                "type" => {
                    if r.name.type == nil {
                        error_(r.pos(), "expression C.%s: undefined C type '%s'", fix_go(r.name.go), r.name.c)
                    }
                }
                "var" => {
                    expr = &ast::StarExpr { star: (*r.expr).pos(), x: expr }
                }
                "macro" => {
                    expr = &ast::CallExpr { fun: expr }
                }
            }
        }
        CTX_SELECTOR => {
            if r.name.kind == "var" {
                expr = &ast::StarExpr { star: (*r.expr).pos(), x: expr }
            } else {
                error_(r.pos(), "only C variables allowed in selector expression %s", fix_go(r.name.go))
            }
        }
        CTX_TYPE => {
            if r.name.kind != "type" {
                error_(r.pos(), "expression C.%s used as type", fix_go(r.name.go))
            } else if r.name.type == nil {
                error_(r.pos(), "type C.%s: undefined C type '%s'", fix_go(r.name.go), r.name.c)
            }
        }
        _ => {
            if r.name.kind == "func" {
                error_(r.pos(), "must call C.%s", fix_go(r.name.go))
            }
        }
    }
    return expr
}

// gofmt_pos returns the gofmt-formatted string for an AST node,
// with a comment setting the position before the node.
function gofmt_pos(n: ast::Expr, pos: token::Pos) -> string {
    let s = gofmt(n)
    let p = fset.position(pos)
    if p.column == 0 {
        return s
    }
    return fmt::sprintf("/*line :%d:%d*/%s", p.line, p.column, s)
}

// check_gcc_base_cmd returns the start of the compiler command line.
// It uses $CC if set, or else $GCC, or else the compiler recorded
// during the initial build as defaultCC.
// defaultCC is defined in zdefaultcc.go, written by cmd/dist.
// The compiler command line is split into arguments on whitespace. Quotes
// are understood, so arguments may contain whitespace.
// checkGCCBaseCmd confirms that the compiler exists in PATH, returning
// an error if it does not.
function check_gcc_base_cmd() -> ([string], Error) {
    let mutable value = os::getenv("CC")
    if value == "" {
        value = os::getenv("GCC")
    }
    if value == "" {
        value = default_cc(goos, goarch)
    }
    let (args, err) = quoted::split(value)
    if err != nil {
        return (nil, err)
    }
    if args.length() == 0 {
        return (nil, errors::new("CC not set and no default found"))
    }
    {
        let (_, err) = exec::look_path(args[0])
        if err != nil {
            return (nil, fmt::errorf("C compiler %q not found: %v", args[0], err))
        }
    }
    return (args[..<args.length()].clip(), nil)
}

// gcc_machine returns the gcc -m flag to use, either "-m32", "-m64" or "-marm".
function gcc_machine() -> [string] {
    when goarch is {
        "amd64" => {
            if goos == "darwin" {
                return ["-arch", "x86_64", "-m64"]
            }
            return ["-m64"]
        }
        "arm64" => {
            if goos == "darwin" {
                return ["-arch", "arm64"]
            }
        }
        "386" => {
            return ["-m32"]
        }
        "arm" => {
            return ["-marm"]
        }
        "s390" => {
            return ["-m31"]
        }
        "s390x" => {
            return ["-m64"]
        }
        "mips64" | "mips64le" => {
            if gomips64 == "hardfloat" {
                return ["-mabi=64", "-mhard-float"]
            } else if gomips64 == "softfloat" {
                return ["-mabi=64", "-msoft-float"]
            }
        }
        "mips" | "mipsle" => {
            if gomips == "hardfloat" {
                return ["-mabi=32", "-mfp32", "-mhard-float", "-mno-odd-spreg"]
            } else if gomips == "softfloat" {
                return ["-mabi=32", "-msoft-float"]
            }
        }
        "loong64" => {
            return ["-mabi=lp64d"]
        }
    }
    return nil
}

let mutable n: atomic::Int64

function gcc_tmp() -> string {
    let c = strconv::itoa(n.add(1) as integer)
    return filepath::join(output_dir(), "_cgo_" + c + ".o")
}

// Package.gcc_cmd returns the gcc command line to use for compiling
// the input.
// gccCommand is called concurrently for different files.
function (p: &Package).gcc_cmd(ofile: string) -> [string] {
    let mutable c = gcc_base_cmd.appending_all(["-w", "-Wno-error", "-o" + ofile, "-gdwarf-2", "-c", "-xc"])
    if p.gcc_is_clang {
        c = c.appending_all([
            "-ferror-limit=0", "-Wno-unknown-warning-option", "-Wno-unneeded-internal-declaration",
            "-Wno-unused-function", "-Qunused-arguments", "-fno-builtin"
        ])
    }
    c = c.extend(p.gcc_options)
    c = c.extend(gcc_machine())
    if goos == "aix" {
        c = c.appending("-maix64")
        c = c.appending("-mcmodel=large")
    }
    c = c.appending("-fno-lto")
    c = c.appending("-")
    return c
}

// Package.gcc_debug runs gcc -gdwarf-2 over the C program stdin and
// returns the corresponding DWARF data and, if present, debug data block.
// gccDebug is called concurrently with different C programs.
function (mutable p: &Package).gcc_debug(stdin: [byte], nnames: integer) -> (&dwarf::Data, [int64], [float], [string]) {
    let mutable ints: [int64] = nil
    let mutable floats: [float] = nil
    let mutable strs: [string] = nil
    let ofile = gcc_tmp()
    run_gcc(stdin, p.gcc_cmd(ofile))
    let is_debug_ints = function(s: string) -> boolean {
        return s == "__cgodebug_ints" or s == "___cgodebug_ints"
    }
    let is_debug_floats = function(s: string) -> boolean {
        return s == "__cgodebug_floats" or s == "___cgodebug_floats"
    }
    let index_of_debug_str = function(mutable s: string) -> integer {
        if strings::has_prefix(s, "___") {
            s = s[1..]
        }
        if strings::has_prefix(s, "__cgodebug_str__") {
            {
                let (n, err) = strconv::atoi(s["__cgodebug_str__".length()..])
                if err == nil {
                    return n
                }
            }
        }
        return -1
    }
    let index_of_debug_strlen = function(mutable s: string) -> integer {
        if strings::has_prefix(s, "___") {
            s = s[1..]
        }
        {
            let (t, ok) = strings::cut_prefix(s, "__cgodebug_strlen__")
            if ok {
                {
                    let (n, err) = strconv::atoi(t)
                    if err == nil {
                        return n
                    }
                }
            }
        }
        return -1
    }
    strs = ([string])::with_length(nnames)
    let mutable strdata = ({integer: string})::with_capacity(nnames)
    let mutable strlens = ({integer: integer})::with_capacity(nnames)
    let build_strings = function() {
        for (n, strlen) in strlens {
            let data = strdata[n]
            if data.length() <= strlen {
                fatalf("invalid string literal")
            }
            strs[n] = data[..<strlen]
        }
    }
    {
        let (mutable f, err) = macho::open(ofile)
        if err == nil {
            defer f.close()
            let (d, err) = f.dwarf()
            if err != nil {
                fatalf("cannot load DWARF output from %s: %v", ofile, err)
            }
            let bo = f.byte_order
            if f.symtab != nil {
                for i in 0..<f.symtab.syms.length() {
                    let s = &f.symtab.syms[i]
                    when {
                        is_debug_ints(s.name) => {
                            {
                                let i = (s.sect as integer) - 1
                                if 0 <= i and i < f.sections.length() {
                                    let mutable sect = f.sections[i]
                                    if sect.section_header.addr <= s.value and s.value < sect.section_header.addr + sect.section_header.size {
                                        {
                                            let (sdat, err) = sect.data()
                                            if err == nil {
                                                let data = sdat[s.value - sect.section_header.addr..]
                                                ints = ([int64])::with_length(data.length() / 8)
                                                for i in 0..<ints.length() {
                                                    ints[i] = bo.uint64(data[i * 8..]) as int64
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        is_debug_floats(s.name) => {
                            {
                                let i = (s.sect as integer) - 1
                                if 0 <= i and i < f.sections.length() {
                                    let mutable sect = f.sections[i]
                                    if sect.section_header.addr <= s.value and s.value < sect.section_header.addr + sect.section_header.size {
                                        {
                                            let (sdat, err) = sect.data()
                                            if err == nil {
                                                let data = sdat[s.value - sect.section_header.addr..]
                                                floats = ([float])::with_length(data.length() / 8)
                                                for i in 0..<floats.length() {
                                                    floats[i] = math::float64frombits(bo.uint64(data[i * 8..]))
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        _ => {
                            {
                                let n = index_of_debug_str(s.name)
                                if n != -1 {
                                    {
                                        let i = (s.sect as integer) - 1
                                        if 0 <= i and i < f.sections.length() {
                                            let mutable sect = f.sections[i]
                                            if sect.section_header.addr <= s.value and s.value < sect.section_header.addr + sect.section_header.size {
                                                {
                                                    let (sdat, err) = sect.data()
                                                    if err == nil {
                                                        let data = sdat[s.value - sect.section_header.addr..]
                                                        strdata[n] = data as string
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    break
                                }
                            }
                            {
                                let n = index_of_debug_strlen(s.name)
                                if n != -1 {
                                    {
                                        let i = (s.sect as integer) - 1
                                        if 0 <= i and i < f.sections.length() {
                                            let mutable sect = f.sections[i]
                                            if sect.section_header.addr <= s.value and s.value < sect.section_header.addr + sect.section_header.size {
                                                {
                                                    let (sdat, err) = sect.data()
                                                    if err == nil {
                                                        let data = sdat[s.value - sect.section_header.addr..]
                                                        let strlen = bo.uint64(data[..<8])
                                                        if strlen > (1 << (((p.int_size * 8) as uint) - 1)) - 1 {
                                                            fatalf("string literal too big")
                                                        }
                                                        strlens[n] = strlen as integer
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    break
                                }
                            }
                        }
                    }
                }
                build_strings()
            }
            return (d, ints, floats, strs)
        }
    }
    {
        let (mutable f, err) = elf::open(ofile)
        if err == nil {
            defer f.close()
            let (d, mutable err) = f.dwarf()
            if err != nil {
                fatalf("cannot load DWARF output from %s: %v", ofile, err)
            }
            let bo = f.file_header.byte_order
            let mutable symtab: [elf::Symbol] = nil
            (symtab, err) = f.symbols()
            if err == nil {
                let mutable remove_tag = function(v: uint64) -> uint64 {
                    return v
                }
                if goarch == "arm64" {
                    for i in 0..<symtab.length() {
                        if symtab[i].name == "__hwasan_init" {
                            remove_tag = function(v: uint64) -> uint64 {
                                return v & ~((0xff << (64 - 8)) as uint64)
                            }
                            break
                        }
                    }
                }
                for i in 0..<symtab.length() {
                    let s = &symtab[i]
                    when {
                        is_debug_ints(s.name) => {
                            {
                                let i = s.section as integer
                                if 0 <= i and i < f.sections.length() {
                                    let mutable sect = f.sections[i]
                                    let val = remove_tag(s.value)
                                    if sect.section_header.addr <= val and val < sect.section_header.addr + sect.section_header.size {
                                        {
                                            let (sdat, err) = sect.data()
                                            if err == nil {
                                                let data = sdat[val - sect.section_header.addr..]
                                                ints = ([int64])::with_length(data.length() / 8)
                                                for i in 0..<ints.length() {
                                                    ints[i] = bo.uint64(data[i * 8..]) as int64
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        is_debug_floats(s.name) => {
                            {
                                let i = s.section as integer
                                if 0 <= i and i < f.sections.length() {
                                    let mutable sect = f.sections[i]
                                    let val = remove_tag(s.value)
                                    if sect.section_header.addr <= val and val < sect.section_header.addr + sect.section_header.size {
                                        {
                                            let (sdat, err) = sect.data()
                                            if err == nil {
                                                let data = sdat[val - sect.section_header.addr..]
                                                floats = ([float])::with_length(data.length() / 8)
                                                for i in 0..<floats.length() {
                                                    floats[i] = math::float64frombits(bo.uint64(data[i * 8..]))
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        _ => {
                            {
                                let n = index_of_debug_str(s.name)
                                if n != -1 {
                                    {
                                        let i = s.section as integer
                                        if 0 <= i and i < f.sections.length() {
                                            let mutable sect = f.sections[i]
                                            let val = remove_tag(s.value)
                                            if sect.section_header.addr <= val and val < sect.section_header.addr + sect.section_header.size {
                                                {
                                                    let (sdat, err) = sect.data()
                                                    if err == nil {
                                                        let data = sdat[val - sect.section_header.addr..]
                                                        strdata[n] = data as string
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    break
                                }
                            }
                            {
                                let n = index_of_debug_strlen(s.name)
                                if n != -1 {
                                    {
                                        let i = s.section as integer
                                        if 0 <= i and i < f.sections.length() {
                                            let mutable sect = f.sections[i]
                                            let val = remove_tag(s.value)
                                            if sect.section_header.addr <= val and val < sect.section_header.addr + sect.section_header.size {
                                                {
                                                    let (sdat, err) = sect.data()
                                                    if err == nil {
                                                        let data = sdat[val - sect.section_header.addr..]
                                                        let strlen = bo.uint64(data[..<8])
                                                        if strlen > (1 << (((p.int_size * 8) as uint) - 1)) - 1 {
                                                            fatalf("string literal too big")
                                                        }
                                                        strlens[n] = strlen as integer
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    break
                                }
                            }
                        }
                    }
                }
                build_strings()
            }
            return (d, ints, floats, strs)
        }
    }
    {
        let (mutable f, err) = pe::open(ofile)
        if err == nil {
            defer f.close()
            let (d, err) = f.dwarf()
            if err != nil {
                fatalf("cannot load DWARF output from %s: %v", ofile, err)
            }
            let bo = binary::little_endian
            for s in f.symbols {
                when {
                    is_debug_ints(s.name) => {
                        {
                            let i = (s.section_number as integer) - 1
                            if 0 <= i and i < f.sections.length() {
                                let mutable sect = f.sections[i]
                                if s.value < sect.section_header.size {
                                    {
                                        let (sdat, err) = sect.data()
                                        if err == nil {
                                            let data = sdat[s.value..]
                                            ints = ([int64])::with_length(data.length() / 8)
                                            for i in 0..<ints.length() {
                                                ints[i] = bo.uint64(data[i * 8..]) as int64
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    is_debug_floats(s.name) => {
                        {
                            let i = (s.section_number as integer) - 1
                            if 0 <= i and i < f.sections.length() {
                                let mutable sect = f.sections[i]
                                if s.value < sect.section_header.size {
                                    {
                                        let (sdat, err) = sect.data()
                                        if err == nil {
                                            let data = sdat[s.value..]
                                            floats = ([float])::with_length(data.length() / 8)
                                            for i in 0..<floats.length() {
                                                floats[i] = math::float64frombits(bo.uint64(data[i * 8..]))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    _ => {
                        {
                            let n = index_of_debug_str(s.name)
                            if n != -1 {
                                {
                                    let i = (s.section_number as integer) - 1
                                    if 0 <= i and i < f.sections.length() {
                                        let mutable sect = f.sections[i]
                                        if s.value < sect.section_header.size {
                                            {
                                                let (sdat, err) = sect.data()
                                                if err == nil {
                                                    let data = sdat[s.value..]
                                                    strdata[n] = data as string
                                                }
                                            }
                                        }
                                    }
                                }
                                break
                            }
                        }
                        {
                            let n = index_of_debug_strlen(s.name)
                            if n != -1 {
                                {
                                    let i = (s.section_number as integer) - 1
                                    if 0 <= i and i < f.sections.length() {
                                        let mutable sect = f.sections[i]
                                        if s.value < sect.section_header.size {
                                            {
                                                let (sdat, err) = sect.data()
                                                if err == nil {
                                                    let data = sdat[s.value..]
                                                    let strlen = bo.uint64(data[..<8])
                                                    if strlen > (1 << (((p.int_size * 8) as uint) - 1)) - 1 {
                                                        fatalf("string literal too big")
                                                    }
                                                    strlens[n] = strlen as integer
                                                }
                                            }
                                        }
                                    }
                                }
                                break
                            }
                        }
                    }
                }
            }
            build_strings()
            return (d, ints, floats, strs)
        }
    }
    {
        let (mutable f, err) = xcoff::open(ofile)
        if err == nil {
            defer f.close()
            let (d, err) = f.dwarf()
            if err != nil {
                fatalf("cannot load DWARF output from %s: %v", ofile, err)
            }
            let bo = binary::big_endian
            for s in f.symbols {
                when {
                    is_debug_ints(s.name) => {
                        {
                            let i = s.section_number - 1
                            if 0 <= i and i < f.sections.length() {
                                let mutable sect = f.sections[i]
                                if s.value < sect.section_header.size {
                                    {
                                        let (sdat, err) = sect.data()
                                        if err == nil {
                                            let data = sdat[s.value..]
                                            ints = ([int64])::with_length(data.length() / 8)
                                            for i in 0..<ints.length() {
                                                ints[i] = bo.uint64(data[i * 8..]) as int64
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    is_debug_floats(s.name) => {
                        {
                            let i = s.section_number - 1
                            if 0 <= i and i < f.sections.length() {
                                let mutable sect = f.sections[i]
                                if s.value < sect.section_header.size {
                                    {
                                        let (sdat, err) = sect.data()
                                        if err == nil {
                                            let data = sdat[s.value..]
                                            floats = ([float])::with_length(data.length() / 8)
                                            for i in 0..<floats.length() {
                                                floats[i] = math::float64frombits(bo.uint64(data[i * 8..]))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    _ => {
                        {
                            let n = index_of_debug_str(s.name)
                            if n != -1 {
                                {
                                    let i = s.section_number - 1
                                    if 0 <= i and i < f.sections.length() {
                                        let mutable sect = f.sections[i]
                                        if s.value < sect.section_header.size {
                                            {
                                                let (sdat, err) = sect.data()
                                                if err == nil {
                                                    let data = sdat[s.value..]
                                                    strdata[n] = data as string
                                                }
                                            }
                                        }
                                    }
                                }
                                break
                            }
                        }
                        {
                            let n = index_of_debug_strlen(s.name)
                            if n != -1 {
                                {
                                    let i = s.section_number - 1
                                    if 0 <= i and i < f.sections.length() {
                                        let mutable sect = f.sections[i]
                                        if s.value < sect.section_header.size {
                                            {
                                                let (sdat, err) = sect.data()
                                                if err == nil {
                                                    let data = sdat[s.value..]
                                                    let strlen = bo.uint64(data[..<8])
                                                    if strlen > (1 << (((p.int_size * 8) as uint) - 1)) - 1 {
                                                        fatalf("string literal too big")
                                                    }
                                                    strlens[n] = strlen as integer
                                                }
                                            }
                                        }
                                    }
                                }
                                break
                            }
                        }
                    }
                }
            }
            build_strings()
            return (d, ints, floats, strs)
        }
    }
    fatalf("cannot parse gcc output %s as ELF, Mach-O, PE, XCOFF object", ofile)
    panic("not reached")
}

// gcc_defines runs gcc -E -dM -xc - over the C program stdin
// and returns the corresponding standard output, which is the
// #defines that gcc encountered while processing the input
// and its included files.
function gcc_defines(stdin: [byte], gcc_options: [string]) -> string {
    let mutable base = gcc_base_cmd.appending_all(["-E", "-dM", "-xc"])
    base = base.extend(gcc_machine())
    let (stdout, _) = run_gcc(stdin, base.extend(gcc_options).appending("-"))
    return stdout
}

// Package.gcc_errors runs gcc over the C program stdin and returns
// the errors that gcc prints. That is, this function expects
// gcc to fail.
// gccErrors is called concurrently with different C programs.
function (mutable p: &Package).gcc_errors(stdin: [byte], extra_args: [string]...) -> string {
    let args = p.gcc_cmd(gcc_tmp())
    let mutable nargs = ([string])::with_capacity(args.length() + extra_args.length())
    for arg in args {
        if not strings::has_prefix(arg, "-O") {
            nargs = nargs.appending(arg)
        }
    }
    let li = nargs.length() - 1
    let last = nargs[li]
    nargs[li] = "-O0"
    nargs = nargs.extend(extra_args)
    nargs = nargs.appending(last)
    if *debug_gcc {
        fmt::fprintf(os::stderr, "$ %s <<EOF\n", strings::join(nargs, " "))
        os::stderr.write(stdin)
        fmt::fprint(os::stderr, "EOF\n")
    }
    let (stdout, stderr, _) = run(stdin, nargs)
    if *debug_gcc {
        os::stderr.write(stdout)
        os::stderr.write(stderr)
    }
    return stderr as string
}

// run_gcc runs the gcc command line args with stdin on standard input.
// If the command exits with a non-zero exit status, runGcc prints
// details about what was run and exits.
// Otherwise runGcc returns the data written to standard output and standard error.
// Note that for some of the uses we expect useful data back
// on standard error, but for those uses gcc must still exit 0.
function run_gcc(stdin: [byte], args: [string]) -> (string, string) {
    if *debug_gcc {
        fmt::fprintf(os::stderr, "$ %s <<EOF\n", strings::join(args, " "))
        os::stderr.write(stdin)
        fmt::fprint(os::stderr, "EOF\n")
    }
    let (stdout, stderr, ok) = run(stdin, args)
    if *debug_gcc {
        os::stderr.write(stdout)
        os::stderr.write(stderr)
    }
    if not ok {
        os::stderr.write(stderr)
        os::exit(2)
    }
    return (stdout as string, stderr as string)
}

// A typeConv is a translator from dwarf types to Go types
// with equivalent memory layout.
struct TypeConv {
    m: {string: &Type},
    ptrs: {string: [&Type]},
    ptr_keys: [dwarf::Type],
    get_type_i_ds: {string: boolean},
    incomplete_structs: {string: boolean},
    bool: ast::Expr,
    byte: ast::Expr,
    int8: ast::Expr,
    int16: ast::Expr,
    int32: ast::Expr,
    int64: ast::Expr,
    uint8: ast::Expr,
    uint16: ast::Expr,
    uint32: ast::Expr,
    uint64: ast::Expr,
    uintptr: ast::Expr,
    float32: ast::Expr,
    float64: ast::Expr,
    complex64: ast::Expr,
    complex128: ast::Expr,
    void: ast::Expr,
    string: ast::Expr,
    go_void: ast::Expr,
    go_void_ptr: ast::Expr,
    ptr_size: int64,
    int_size: int64,
}

let mutable tag_gen: integer

let mutable typedef = ({string: &Type})::new()

let mutable go_ident = ({string: &ast::Ident})::new()

// union_with_pointer is true for a Go type that represents a C union (or class)
// that may contain a pointer. This is used for cgo pointer checking.
let mutable union_with_pointer = ({ast::Expr: boolean})::new()

// anonymous_struct_tag provides a consistent tag for an anonymous struct.
// The same dwarf.StructType pointer will always get the same tag.
let mutable anonymous_struct_tag = ({&dwarf::StructType: string})::new()

export function (mutable c: &TypeConv).init(ptr_size: int64, int_size: int64) {
    c.ptr_size = ptr_size
    c.int_size = int_size
    c.m = ({string: &Type})::new()
    c.ptrs = ({string: [&Type]})::new()
    c.get_type_i_ds = ({string: boolean})::new()
    c.incomplete_structs = ({string: boolean})::new()
    c.bool = c.ident("bool")
    c.byte = c.ident("byte")
    c.int8 = c.ident("int8")
    c.int16 = c.ident("int16")
    c.int32 = c.ident("int32")
    c.int64 = c.ident("int64")
    c.uint8 = c.ident("uint8")
    c.uint16 = c.ident("uint16")
    c.uint32 = c.ident("uint32")
    c.uint64 = c.ident("uint64")
    c.uintptr = c.ident("uintptr")
    c.float32 = c.ident("float32")
    c.float64 = c.ident("float64")
    c.complex64 = c.ident("complex64")
    c.complex128 = c.ident("complex128")
    c.void = c.ident("void")
    c.string = c.ident("string")
    c.go_void = c.ident("_Ctype_void")
    if *godefs {
        c.go_void_ptr = &ast::StarExpr { x: c.byte }
    } else {
        c.go_void_ptr = c.ident("unsafe.Pointer")
    }
}

// base strips away qualifiers and typedefs to get the underlying type.
function base(mutable dt: dwarf::Type) -> dwarf::Type {
    loop {
        {
            let (d, ok) = try_as<&dwarf::QualType>(dt)
            if ok {
                dt = d.type
                continue
            }
        }
        {
            let (d, ok) = try_as<&dwarf::TypedefType>(dt)
            if ok {
                dt = d.type
                continue
            }
        }
        break
    }
    return dt
}

// unqual strips away qualifiers from a DWARF type.
// In general we don't care about top-level qualifiers.
function unqual(mutable dt: dwarf::Type) -> dwarf::Type {
    loop {
        {
            let (d, ok) = try_as<&dwarf::QualType>(dt)
            if ok {
                dt = d.type
            } else {
                break
            }
        }
    }
    return dt
}

// Map from dwarf text names to aliases we use in package "C".
let dwarf_to_name = {
    "long int": "long",
    "long unsigned int": "ulong",
    "unsigned int": "uint",
    "short unsigned int": "ushort",
    "unsigned short": "ushort",
    "short int": "short",
    "long long int": "longlong",
    "long long unsigned int": "ulonglong",
    "signed char": "schar",
    "unsigned char": "uchar",
    "unsigned long": "ulong",
    "unsigned long long": "ulonglong",
}

const SIGNED_DELTA = 64

// TypeRepr.string returns the current type representation. Format arguments
// are assembled within this method so that any changes in mutable
// values are taken into account.
export function (tr: &TypeRepr).string() -> string {
    if tr.repr.length() == 0 {
        return ""
    }
    if tr.format_args.length() == 0 {
        return tr.repr
    }
    return fmt::sprintf(tr.repr, tr.format_args...)
}

// TypeRepr.empty reports whether the result of String would be "".
export function (tr: &TypeRepr).empty() -> boolean {
    return tr.repr.length() == 0
}

// TypeRepr.set modifies the type representation.
// If fargs are provided, repr is used as a format for fmt.Sprintf.
// Otherwise, repr is used unprocessed as the type representation.
export function (mutable tr: &TypeRepr).set(repr: string, fargs: [any]...) {
    tr.repr = repr
    tr.format_args = fargs
}

// TypeConv.finish_type completes any outstanding type mapping work.
// In particular, it resolves incomplete pointer types.
export function (mutable c: &TypeConv).finish_type(pos: token::Pos) {
    while c.ptr_keys.length() > 0 {
        let dtype = c.ptr_keys[0]
        let dtype_key = dtype.string()
        c.ptr_keys = c.ptr_keys[1..]
        let ptrs = c.ptrs[dtype_key]
        c.ptrs.remove(dtype_key)
        let t = c.type(dtype, pos)
        for ptr in ptrs {
            (assert_as<&ast::StarExpr>(ptr.go)).x = t.go
            ptr.c.set("%s*", t.c)
        }
    }
}

// TypeConv.type returns a *Type with the same memory layout as
// dtype when used as the type of a variable or a struct field.
export function (mutable c: &TypeConv).type(dtype: dwarf::Type, pos: token::Pos) -> &Type {
    return c.load_type(dtype, pos, "")
}

// TypeConv.load_type recursively loads the requested dtype and its dependency graph.
function (mutable c: &TypeConv).load_type(dtype: dwarf::Type, pos: token::Pos, parent: string) -> &Type {
    let mutable check_cache = true
    {
        let (dtt, ok) = try_as<&dwarf::TypedefType>(dtype)
        if ok and c.bad_pointer_typedef(dtt) {
            check_cache = false
        }
    }
    let key = parent + " > " + dtype.string()
    if check_cache {
        {
            let (t, ok) = c.m[key]
            if ok {
                if t.go == nil {
                    fatalf("%s: type conversion loop at %s", lineno(pos), dtype)
                }
                return t
            }
        }
    }
    let mutable t = &Type {}
    t.size = dtype.size()
    t.align = -1
    t.c = &TypeRepr { repr: dtype.common().name }
    c.m[key] = t
    when dtype is {
        _ => {
            fatalf("%s: unexpected type: %s", lineno(pos), dtype)
        }
        &dwarf::AddrType => {
            if t.size != c.ptr_size {
                fatalf("%s: unexpected: %d-byte address type - %s", lineno(pos), t.size, dtype)
            }
            t.go = c.uintptr
            t.align = t.size
        }
        &dwarf::ArrayType as dt => {
            if dt.stride_bit_size > 0 {
                t.go = c.opaque(t.size)
                break
            }
            let mutable count = dt.count
            if count == -1 {
                count = 0
            }
            let sub = c.type(dt.type, pos)
            t.align = sub.align
            t.go = &ast::ArrayType { len: c.int_expr(count), elt: sub.go }
            t.size = count * sub.size
            t.c.set("__typeof__(%s[%d])", sub.c, dt.count)
        }
        &dwarf::BoolType => {
            t.go = c.bool
            t.align = 1
        }
        &dwarf::CharType => {
            if t.size != 1 {
                fatalf("%s: unexpected: %d-byte char type - %s", lineno(pos), t.size, dtype)
            }
            t.go = c.int8
            t.align = 1
        }
        &dwarf::EnumType as dt => {
            {
                t.align = t.size
                if t.align >= c.ptr_size {
                    t.align = c.ptr_size
                }
            }
            t.c.set("enum " + dt.enum_name)
            let mutable signed = 0
            t.enum_values = ({string: int64})::new()
            for ev in dt.val {
                t.enum_values[ev.name] = ev.val
                if ev.val < 0 {
                    signed = SIGNED_DELTA
                }
            }
            when t.size + (signed as int64) is {
                1 => {
                    t.go = c.uint8
                }
                2 => {
                    t.go = c.uint16
                }
                4 => {
                    t.go = c.uint32
                }
                8 => {
                    t.go = c.uint64
                }
                1 + SIGNED_DELTA => {
                    t.go = c.int8
                }
                2 + SIGNED_DELTA => {
                    t.go = c.int16
                }
                4 + SIGNED_DELTA => {
                    t.go = c.int32
                }
                8 + SIGNED_DELTA => {
                    t.go = c.int64
                }
                _ => {
                    fatalf("%s: unexpected: %d-byte enum type - %s", lineno(pos), t.size, dtype)
                }
            }
        }
        &dwarf::FloatType => {
            when t.size is {
                4 => {
                    t.go = c.float32
                }
                8 => {
                    t.go = c.float64
                }
                _ => {
                    fatalf("%s: unexpected: %d-byte float type - %s", lineno(pos), t.size, dtype)
                }
            }
            {
                t.align = t.size
                if t.align >= c.ptr_size {
                    t.align = c.ptr_size
                }
            }
        }
        &dwarf::ComplexType => {
            when t.size is {
                8 => {
                    t.go = c.complex64
                }
                16 => {
                    t.go = c.complex128
                }
                _ => {
                    fatalf("%s: unexpected: %d-byte complex type - %s", lineno(pos), t.size, dtype)
                }
            }
            {
                t.align = t.size / 2
                if t.align >= c.ptr_size {
                    t.align = c.ptr_size
                }
            }
        }
        &dwarf::FuncType => {
            t.go = c.uintptr
            t.align = c.ptr_size
        }
        &dwarf::IntType as dt => {
            if dt.basic_type.bit_size > 0 {
                fatalf("%s: unexpected: %d-bit int type - %s", lineno(pos), dt.basic_type.bit_size, dtype)
            }
            {
                t.align = t.size
                if t.align >= c.ptr_size {
                    t.align = c.ptr_size
                }
            }
            when t.size is {
                1 => {
                    t.go = c.int8
                }
                2 => {
                    t.go = c.int16
                }
                4 => {
                    t.go = c.int32
                }
                8 => {
                    t.go = c.int64
                }
                16 => {
                    t.go = &ast::ArrayType { len: c.int_expr(t.size), elt: c.uint8 }
                    t.align = 1
                }
                _ => {
                    fatalf("%s: unexpected: %d-byte int type - %s", lineno(pos), t.size, dtype)
                }
            }
        }
        &dwarf::PtrType as dt => {
            if t.size != c.ptr_size and t.size != -1 {
                fatalf("%s: unexpected: %d-byte pointer type - %s", lineno(pos), t.size, dtype)
            }
            t.size = c.ptr_size
            t.align = c.ptr_size
            {
                let (_, ok) = try_as<&dwarf::VoidType>(base(dt.type))
                if ok {
                    t.go = c.go_void_ptr
                    t.c.set("void*")
                    let mutable dq = dt.type
                    loop {
                        {
                            let (d, ok) = try_as<&dwarf::QualType>(dq)
                            if ok {
                                t.c.set(d.qual + " " + t.c.string())
                                dq = d.type
                            } else {
                                break
                            }
                        }
                    }
                    break
                }
            }
            t.go = &ast::StarExpr {}
            t.c.set("<incomplete>*")
            let key = dt.type.string()
            {
                let (_, ok) = c.ptrs[key]
                if not ok {
                    c.ptr_keys = c.ptr_keys.appending(dt.type)
                }
            }
            c.ptrs[key] = c.ptrs[key].appending(t)
        }
        &dwarf::QualType as dt => {
            let t1 = c.type(dt.type, pos)
            t.size = t1.size
            t.align = t1.align
            t.go = t1.go
            if union_with_pointer[t1.go] {
                union_with_pointer[t.go] = true
            }
            t.enum_values = nil
            t.typedef = ""
            t.c.set("%s " + dt.qual, t1.c)
            return t
        }
        &dwarf::StructType as dt => {
            let mutable tag = dt.struct_name
            if dt.common_type.byte_size < 0 and tag == "" {
                break
            }
            if tag == "" {
                tag = anonymous_struct_tag[dt]
                if tag == "" {
                    tag = "__" + strconv::itoa(tag_gen)
                    tag_gen += 1
                    anonymous_struct_tag[dt] = tag
                }
            } else if t.c.empty() {
                t.c.set(dt.kind + " " + tag)
            }
            let name = c.ident("_Ctype_" + dt.kind + "_" + tag)
            t.go = name
            go_ident[name.name] = name
            if dt.common_type.byte_size < 0 {
                {
                    let (_, ok) = typedef[name.name]
                    if ok {
                        break
                    }
                }
                let mutable tt = *t
                tt.c = &TypeRepr { repr: "%s %s", format_args: [dt.kind, tag] }
                tt.go = c.ident(incomplete)
                typedef[name.name] = &tt
                break
            }
            when dt.kind is {
                "class" | "union" => {
                    t.go = c.opaque(t.size)
                    if c.dwarf_has_pointer(dt, pos) {
                        union_with_pointer[t.go] = true
                    }
                    if t.c.empty() {
                        t.c.set("__typeof__(unsigned char[%d])", t.size)
                    }
                    t.align = 1
                    typedef[name.name] = t
                }
                "struct" => {
                    let (g, csyntax, align) = c.struct(dt, pos)
                    if t.c.empty() {
                        t.c.set(csyntax)
                    }
                    t.align = align
                    let mutable tt = *t
                    if tag != "" {
                        tt.c = &TypeRepr { repr: "struct %s", format_args: [tag] }
                    }
                    tt.go = g
                    if c.incomplete_structs[tag] {
                        tt.go = c.ident(incomplete)
                    }
                    typedef[name.name] = &tt
                }
            }
        }
        &dwarf::TypedefType as dt => {
            if dt.common_type.name == "_GoString_" {
                t.go = c.string
                t.size = c.ptr_size * 2
                t.align = c.ptr_size
                break
            }
            if dt.common_type.name == "_GoBytes_" {
                t.go = c.ident("[]byte")
                t.size = c.ptr_size + 4 + 4
                t.align = c.ptr_size
                break
            }
            let name = c.ident("_Ctype_" + dt.common_type.name)
            go_ident[name.name] = name
            let mutable akey = ""
            if c.anonymous_struct_typedef(dt) {
                akey = key
            }
            let mutable sub = c.load_type(dt.type, pos, akey)
            if c.bad_pointer_typedef(dt) {
                let mutable s = *sub
                s.go = c.uintptr
                s.bad_pointer = true
                sub = &s
                {
                    let mutable old_type = typedef[name.name]
                    if old_type != nil {
                        old_type.go = sub.go
                        old_type.bad_pointer = true
                    }
                }
            }
            if c.bad_void_pointer_typedef(dt) {
                let mutable s = *sub
                s.go = c.ident("*" + incomplete)
                sub = &s
                {
                    let mutable old_type = typedef[name.name]
                    if old_type != nil {
                        old_type.go = sub.go
                    }
                }
            }
            {
                let (ptr, ok) = try_as<&dwarf::PtrType>(dt.type)
                if ok {
                    {
                        let (strct, ok) = try_as<&dwarf::StructType>(ptr.type)
                        if ok {
                            if c.bad_struct_pointer_typedef(dt.common_type.name, strct) {
                                c.incomplete_structs[strct.struct_name] = true
                                let name = "_Ctype_struct_" + strct.struct_name
                                {
                                    let mutable old_type = typedef[name]
                                    if old_type != nil {
                                        old_type.go = c.ident(incomplete)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            t.go = name
            t.bad_pointer = sub.bad_pointer
            if union_with_pointer[sub.go] {
                union_with_pointer[t.go] = true
            }
            t.size = sub.size
            t.align = sub.align
            let old_type = typedef[name.name]
            if old_type == nil {
                let mutable tt = *t
                tt.go = sub.go
                tt.bad_pointer = sub.bad_pointer
                typedef[name.name] = &tt
            }
            if is_struct_union_class(sub.go) or *godefs {
                t.go = sub.go
                if is_struct_union_class(sub.go) {
                    typedef[(assert_as<&ast::Ident>(sub.go)).name].c = t.c
                }
                if old_type != nil and is_struct_union_class(old_type.go) {
                    t.go = old_type.go
                }
            }
        }
        &dwarf::UcharType => {
            if t.size != 1 {
                fatalf("%s: unexpected: %d-byte uchar type - %s", lineno(pos), t.size, dtype)
            }
            t.go = c.uint8
            t.align = 1
        }
        &dwarf::UintType as dt => {
            if dt.basic_type.bit_size > 0 {
                fatalf("%s: unexpected: %d-bit uint type - %s", lineno(pos), dt.basic_type.bit_size, dtype)
            }
            {
                t.align = t.size
                if t.align >= c.ptr_size {
                    t.align = c.ptr_size
                }
            }
            when t.size is {
                1 => {
                    t.go = c.uint8
                }
                2 => {
                    t.go = c.uint16
                }
                4 => {
                    t.go = c.uint32
                }
                8 => {
                    t.go = c.uint64
                }
                16 => {
                    t.go = &ast::ArrayType { len: c.int_expr(t.size), elt: c.uint8 }
                    t.align = 1
                }
                _ => {
                    fatalf("%s: unexpected: %d-byte uint type - %s", lineno(pos), t.size, dtype)
                }
            }
        }
        &dwarf::VoidType => {
            t.go = c.go_void
            t.c.set("void")
            t.align = 1
        }
    }
    when dtype is {
        &dwarf::AddrType | &dwarf::BoolType | &dwarf::CharType | &dwarf::ComplexType | &dwarf::IntType | &dwarf::FloatType | &dwarf::UcharType | &dwarf::UintType => {
            let mutable s = dtype.common().name
            if s != "" {
                {
                    let (ss, ok) = dwarf_to_name[s]
                    if ok {
                        s = ss
                    }
                }
                s = strings::replace_all(s, " ", "")
                let name = c.ident("_Ctype_" + s)
                let mutable tt = *t
                typedef[name.name] = &tt
                if not (*godefs) {
                    t.go = name
                }
            }
        }
    }
    if t.size < 0 {
        t.size = 0
        when dtype is {
            &dwarf::TypedefType => {
            }
            &dwarf::StructType as dt => {
                if dt.struct_name != "" {
                    break
                }
                t.go = c.opaque(0)
            }
            _ => {
                t.go = c.opaque(0)
            }
        }
        if t.c.empty() {
            t.c.set("void")
        }
    }
    if t.c.empty() {
        fatalf("%s: internal error: did not create C name for %s", lineno(pos), dtype)
    }
    return t
}

// is_struct_union_class reports whether the type described by the Go syntax x
// is a struct, union, or class with a tag.
function is_struct_union_class(x: ast::Expr) -> boolean {
    let (id, ok) = try_as<&ast::Ident>(x)
    if not ok {
        return false
    }
    let name = id.name
    return strings::has_prefix(name, "_Ctype_struct_") or strings::has_prefix(name, "_Ctype_union_") or strings::has_prefix(name, "_Ctype_class_")
}

// TypeConv.func_arg returns a Go type with the same memory layout as
// dtype when used as the type of a C function argument.
export function (mutable c: &TypeConv).func_arg(dtype: dwarf::Type, pos: token::Pos) -> &Type {
    let mutable t = c.type(unqual(dtype), pos)
    when dtype is {
        &dwarf::ArrayType => {
            let mutable tr = &TypeRepr {}
            tr.set("%s*", t.c)
            return &Type { size: c.ptr_size, align: c.ptr_size, go: &ast::StarExpr { x: t.go }, c: tr }
        }
        &dwarf::TypedefType as dt => {
            {
                let (ptr, ok) = try_as<&dwarf::PtrType>(base(dt.type))
                if ok {
                    {
                        let (_, void) = try_as<&dwarf::VoidType>(base(ptr.type))
                        if void {
                            break
                        }
                    }
                    if c.base_bad_pointer_typedef(dt) {
                        break
                    }
                    t = c.type(ptr, pos)
                    if t == nil {
                        return nil
                    }
                    if is_struct_union_class(t.go) {
                        t.typedef = dt.common_type.name
                    }
                }
            }
        }
    }
    return t
}

// TypeConv.func_type returns the Go type analogous to dtype.
// There is no guarantee about matching memory layout.
export function (mutable c: &TypeConv).func_type(dtype: &dwarf::FuncType, pos: token::Pos) -> &FuncType {
    let mutable p = ([&Type])::with_length(dtype.param_type.length())
    let mutable gp = ([&ast::Field])::with_length(dtype.param_type.length())
    for (i, f) in dtype.param_type {
        {
            let (_, ok) = try_as<&dwarf::DotDotDotType>(f)
            if ok and i == 0 {
                (p, gp) = (nil, nil)
                break
            }
        }
        p[i] = c.func_arg(f, pos)
        gp[i] = &ast::Field { type: p[i].go }
    }
    let mutable r: &Type = nil
    let mutable gr: [&ast::Field] = nil
    {
        let (_, ok) = try_as<&dwarf::VoidType>(base(dtype.return_type))
        if ok {
            gr = [&ast::Field { type: c.go_void }]
        } else if dtype.return_type != nil {
            r = c.type(unqual(dtype.return_type), pos)
            gr = [&ast::Field { type: r.go }]
        }
    }
    return &FuncType { params: p, result: r, go: &ast::FuncType { params: &ast::FieldList { list: gp }, results: &ast::FieldList { list: gr } } }
}

// Identifier
export function (c: &TypeConv).ident(s: string) -> &ast::Ident {
    return ast::new_ident(s)
}

// TypeConv.opaque type of n bytes.
export function (mutable c: &TypeConv).opaque(n: int64) -> ast::Expr {
    return &ast::ArrayType { len: c.int_expr(n), elt: c.byte }
}

// Expr for integer n.
function (c: &TypeConv).int_expr(n: int64) -> ast::Expr {
    return &ast::BasicLit { kind: token::INT, value: strconv::format_int(n, 10) }
}

// Add padding of given size to fld.
function (mutable c: &TypeConv).pad(mutable fld: [&ast::Field], mutable sizes: [int64], size: int64) -> ([&ast::Field], [int64]) {
    let n = fld.length()
    fld = fld[0..<n + 1]
    fld[n] = &ast::Field { names: [c.ident("_")], type: c.opaque(size) }
    sizes = sizes[0..<n + 1]
    sizes[n] = size
    return (fld, sizes)
}

// TypeConv.struct conversion: return Go and (gc) C syntax for type.
export function (mutable c: &TypeConv).struct(dt: &dwarf::StructType, pos: token::Pos) -> (&ast::StructType, string, int64) {
    let mutable expr: &ast::StructType = nil
    let mutable csyntax: string = ""
    let mutable align: int64 = 0
    align = 1
    let mutable buf = strings::Builder {}
    buf.write_string("struct {")
    let mutable fld = ([&ast::Field])::with_capacity(2 * dt.field.length() + 1)
    let mutable sizes = ([int64])::with_capacity(2 * dt.field.length() + 1)
    let mutable off = 0 as int64
    let mutable ident = ({string: string})::new()
    let mutable used = ({string: boolean})::new()
    for f in dt.field {
        ident[f.name] = f.name
        used[f.name] = true
    }
    if not (*godefs) {
        for (cid, goid) in ident {
            if token::lookup(goid).is_keyword() {
                goid = "_" + goid
                {
                    let (_, mutable exist) = used[goid]
                    while exist {
                        goid = "_" + goid
                        (_, exist) = used[goid]
                    }
                }
                used[goid] = true
                ident[cid] = goid
            }
        }
    }
    let mutable anon = 0
    for f in dt.field {
        let mutable name = f.name
        let mutable ft = f.type
        if *godefs {
            {
                let (st, ok) = try_as<&dwarf::StructType>(f.type)
                if ok and name == "" and st.kind == "union" and st.field.length() > 0 and not used[st.field[0].name] {
                    name = st.field[0].name
                    ident[name] = name
                    ft = st.field[0].type
                }
            }
        }
        let mutable t = c.type(ft, pos)
        let tgo = t.go
        let size = t.size
        let talign = t.align
        if f.bit_offset > 0 or f.bit_size > 0 {
            continue
        }
        if talign > 0 and f.byte_offset % talign != 0 {
            continue
        }
        let orig_off = off
        off = (off + talign - 1) & ~(talign - 1)
        if f.byte_offset > off {
            (fld, sizes) = c.pad(fld, sizes, f.byte_offset - orig_off)
            off = f.byte_offset
        }
        if f.byte_offset < off {
            continue
        }
        let n = fld.length()
        fld = fld[0..<n + 1]
        if name == "" {
            name = fmt::sprintf("anon%d", anon)
            anon += 1
            ident[name] = name
        }
        fld[n] = &ast::Field { names: [c.ident(ident[name])], type: tgo }
        sizes = sizes[0..<n + 1]
        sizes[n] = size
        off += size
        buf.write_string(t.c.string())
        buf.write_string(" ")
        buf.write_string(name)
        buf.write_string("; ")
        if talign > align {
            align = talign
        }
    }
    if off < dt.common_type.byte_size {
        (fld, sizes) = c.pad(fld, sizes, dt.common_type.byte_size - off)
        off = dt.common_type.byte_size
    }
    while off > 0 and sizes[sizes.length() - 1] == 0 {
        let n = sizes.length()
        fld = fld[0..<n - 1]
        sizes = sizes[0..<n - 1]
    }
    if off != dt.common_type.byte_size {
        fatalf("%s: struct size calculation error off=%d bytesize=%d", lineno(pos), off, dt.common_type.byte_size)
    }
    buf.write_string("}")
    csyntax = buf.string()
    if *godefs {
        godefs_fields(fld)
    }
    expr = &ast::StructType { fields: &ast::FieldList { list: fld } }
    return (expr, csyntax, align)
}

// TypeConv.dwarf_has_pointer reports whether the DWARF type dt contains a pointer.
function (mutable c: &TypeConv).dwarf_has_pointer(dt: dwarf::Type, pos: token::Pos) -> boolean {
    {
        let dt = dt
        when dt is {
            _ => {
                fatalf("%s: unexpected type: %s", lineno(pos), dt)
                return false
            }
            &dwarf::AddrType | &dwarf::BoolType | &dwarf::CharType | &dwarf::EnumType | &dwarf::FloatType | &dwarf::ComplexType | &dwarf::FuncType | &dwarf::IntType | &dwarf::UcharType | &dwarf::UintType | &dwarf::VoidType => {
                return false
            }
            &dwarf::ArrayType as dt => {
                return c.dwarf_has_pointer(dt.type, pos)
            }
            &dwarf::PtrType => {
                return true
            }
            &dwarf::QualType as dt => {
                return c.dwarf_has_pointer(dt.type, pos)
            }
            &dwarf::StructType as dt => {
                return slices::contains_func(dt.field, function(f: &dwarf::StructField) -> boolean {
                    return c.dwarf_has_pointer(f.type, pos)
                })
            }
            &dwarf::TypedefType as dt => {
                if dt.common_type.name == "_GoString_" or dt.common_type.name == "_GoBytes_" {
                    return true
                }
                return c.dwarf_has_pointer(dt.type, pos)
            }
        }
    }
}

function upper(s: string) -> string {
    if s == "" {
        return ""
    }
    let (r, size) = utf8::decode_rune_in_string(s)
    if r == '_' {
        return "X" + s
    }
    return (unicode::to_upper(r) as string) + s[size..]
}

// godefs_fields rewrites field names for use in Go or C definitions.
// It strips leading common prefixes (like tv_ in tv_sec, tv_usec)
// converts names to upper case, and rewrites _ into Pad_godefs_n,
// so that all fields are exported.
function godefs_fields(fld: [&ast::Field]) {
    let mutable prefix = field_prefix(fld)
    if prefix != "" {
        let mutable names = ({string: boolean})::new()
        label 'fld_loop:
        for f in fld {
            for n in f.names {
                let mutable name = n.name
                if name == "_" {
                    continue
                }
                if name != prefix {
                    name = strings::trim_prefix(n.name, prefix)
                }
                name = upper(name)
                if names[name] {
                    prefix = ""
                    break 'fld_loop
                }
                names[name] = true
            }
        }
    }
    let mutable npad = 0
    for f in fld {
        for n in f.names {
            if n.name != prefix {
                n.name = strings::trim_prefix(n.name, prefix)
            }
            if n.name == "_" {
                n.name = "Pad_cgo_" + strconv::itoa(npad)
                npad += 1
            }
            n.name = upper(n.name)
        }
    }
}

// field_prefix returns the prefix that should be removed from all the
// field names when generating the C or Go code. For generated
// C, we leave the names as is (tv_sec, tv_usec), since that's what
// people are used to seeing in C. For generated Go code, such as
// package syscall's data structures, we drop a common prefix
// (so sec, usec, which will get turned into Sec, Usec for exporting).
function field_prefix(fld: [&ast::Field]) -> string {
    let mutable prefix = ""
    for f in fld {
        for n in f.names {
            if strings::has_prefix(n.name, "orig_") or strings::has_prefix(n.name, "_") {
                continue
            }
            let i = strings::index(n.name, "_")
            if i < 0 {
                continue
            }
            if prefix == "" {
                prefix = n.name[..<i + 1]
            } else if prefix != n.name[..<i + 1] {
                return ""
            }
        }
    }
    return prefix
}

// TypeConv.anonymous_struct_typedef reports whether dt is a C typedef for an anonymous
// struct.
function (c: &TypeConv).anonymous_struct_typedef(dt: &dwarf::TypedefType) -> boolean {
    let (st, ok) = try_as<&dwarf::StructType>(dt.type)
    return ok and st.struct_name == ""
}

// TypeConv.bad_pointer_typedef reports whether dt is a C typedef that should not be
// considered a pointer in Go. A typedef is bad if C code sometimes stores
// non-pointers in this type.
// TODO: Currently our best solution is to find these manually and list them as
// they come up. A better solution is desired.
// Note: DEPRECATED. There is now a better solution. Search for incomplete in this file.
function (mutable c: &TypeConv).bad_pointer_typedef(dt: &dwarf::TypedefType) -> boolean {
    if c.bad_cf_type(dt) {
        return true
    }
    if c.bad_jni(dt) {
        return true
    }
    if c.bad_egl_type(dt) {
        return true
    }
    return false
}

// TypeConv.bad_void_pointer_typedef is like badPointerTypeDef, but for "void *" typedefs that should be _cgopackage.Incomplete.
function (c: &TypeConv).bad_void_pointer_typedef(dt: &dwarf::TypedefType) -> boolean {
    if goos != "windows" or dt.common_type.name != "HANDLE" {
        return false
    }
    {
        let (ptr, ok) = try_as<&dwarf::PtrType>(dt.type)
        if ok {
            {
                let (_, ok) = try_as<&dwarf::VoidType>(ptr.type)
                if ok {
                    return true
                }
            }
        }
    }
    return false
}

// TypeConv.bad_struct_pointer_typedef is like badVoidPointerTypedef but for structs.
function (c: &TypeConv).bad_struct_pointer_typedef(name: string, dt: &dwarf::StructType) -> boolean {
    if goos != "windows" {
        return false
    }
    if dt.field.length() != 1 {
        return false
    }
    if dt.struct_name != name + "__" {
        return false
    }
    {
        let f = dt.field[0]
        if f.name != "unused" or f.type.common().name != "int" {
            return false
        }
    }
    return true
}

// TypeConv.base_bad_pointer_typedef reports whether the base of a chain of typedefs is a bad typedef
// as badPointerTypedef reports.
function (mutable c: &TypeConv).base_bad_pointer_typedef(mutable dt: &dwarf::TypedefType) -> boolean {
    loop {
        {
            let (t, ok) = try_as<&dwarf::TypedefType>(dt.type)
            if ok {
                dt = t
                continue
            }
        }
        break
    }
    return c.bad_pointer_typedef(dt)
}

function (c: &TypeConv).bad_cf_type(dt: &dwarf::TypedefType) -> boolean {
    if goos != "darwin" and goos != "ios" {
        return false
    }
    let mutable s = dt.common_type.name
    if not strings::has_suffix(s, "Ref") {
        return false
    }
    s = s[..<s.length() - 3]
    if s == "CFType" {
        return true
    }
    if c.get_type_i_ds[s] {
        return true
    }
    {
        let i = strings::index(s, "Mutable")
        if i >= 0 and c.get_type_i_ds[s[..<i] + s[i + 7..]] {
            return true
        }
    }
    return false
}

function (c: &TypeConv).bad_jni(dt: &dwarf::TypedefType) -> boolean {
    {
        let (mutable parent, ok) = jni_types[dt.common_type.name]
        if ok {
            let mutable w = dt
            while parent != "" {
                let (t, mutable ok) = try_as<&dwarf::TypedefType>(w.type)
                if not ok or t.common_type.name != parent {
                    return false
                }
                w = t
                (parent, ok) = jni_types[w.common_type.name]
                if not ok {
                    return false
                }
            }
            {
                let (ptr, ok) = try_as<&dwarf::PtrType>(w.type)
                if ok {
                    when ptr.type is {
                        &dwarf::VoidType => {
                            return true
                        }
                        &dwarf::StructType as v => {
                            if v.struct_name == "_jobject" and v.field.length() == 0 {
                                when v.kind is {
                                    "struct" => {
                                        if v.incomplete {
                                            return true
                                        }
                                    }
                                    "class" => {
                                        if not v.incomplete {
                                            return true
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return false
}

function (c: &TypeConv).bad_egl_type(dt: &dwarf::TypedefType) -> boolean {
    if dt.common_type.name != "EGLDisplay" and dt.common_type.name != "EGLConfig" {
        return false
    }
    {
        let (ptr, ok) = try_as<&dwarf::PtrType>(dt.type)
        if ok {
            {
                let (_, ok) = try_as<&dwarf::VoidType>(ptr.type)
                if ok {
                    return true
                }
            }
        }
    }
    return false
}

// jni_types maps from JNI types that we want to be uintptrs, to the underlying type to which
// they are mapped. The base "jobject" maps to the empty string.
let jni_types = {
    "jobject": "",
    "jclass": "jobject",
    "jthrowable": "jobject",
    "jstring": "jobject",
    "jarray": "jobject",
    "jbooleanArray": "jarray",
    "jbyteArray": "jarray",
    "jcharArray": "jarray",
    "jshortArray": "jarray",
    "jintArray": "jarray",
    "jlongArray": "jarray",
    "jfloatArray": "jarray",
    "jdoubleArray": "jarray",
    "jobjectArray": "jarray",
    "jweak": "jobject",
}
