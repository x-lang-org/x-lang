// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/internal/gccgoimporter/parser.x
module gccgoimporter

import errors
import fmt
import go.constant
import go.token
import go.types
import io
import strconv
import strings
import text.scanner
import unicode.utf8

struct Parser {
    scanner: &scanner::Scanner,
    version: string,
    tok: character,
    lit: string,
    pkgpath: string,
    pkgname: string,
    pkg: &types::Package,
    imports: {string: &types::Package},
    type_list: [types::Type],
    type_data: [string],
    fixups: [FixupRecord],
    initdata: InitData,
    aliases: {integer: string},
}

struct FixupRecord {
    to_update: &types::Named,
    target: types::Type,
}

function (mutable p: &Parser).init(filename: string, src: io::Reader, imports: {string: &types::Package}) {
    p.scanner = &scanner::Scanner {}
    p.init_scanner(filename, src)
    p.imports = imports
    p.aliases = ({integer: string})::new()
    p.type_list = ([types::Type])::with_length_and_capacity(1, 16)
}

function (mutable p: &Parser).init_scanner(filename: string, src: io::Reader) {
    p.scanner.init(src)
    p.scanner.error = function(_: &scanner::Scanner, msg: string) {
        p.error(msg)
    }
    p.scanner.mode = scanner::SCAN_IDENTS | scanner::SCAN_INTS | scanner::SCAN_FLOATS | scanner::SCAN_STRINGS
    p.scanner.whitespace = (1 << '\t') | (1 << ' ')
    p.scanner.position.filename = filename
    p.next()
}

struct ImportError {
    pos: scanner::Position,
    err: Error,
}

export function (e: ImportError).error() -> string {
    return fmt::sprintf("import error %s (byte offset = %d): %s", e.pos, e.pos.offset, e.err)
}

function (mutable p: &Parser).error(mutable err: any) {
    {
        let (s, ok) = try_as<string>(err)
        if ok {
            err = errors::new(s)
        }
    }
    panic(ImportError { pos: p.scanner.pos(), err: assert_as<Error>(err) })
}

function (mutable p: &Parser).errorf(format: string, args: [any]...) {
    p.error(fmt::errorf(format, args...))
}

function (mutable p: &Parser).expect(tok: character) -> string {
    let lit = p.lit
    if p.tok != tok {
        p.errorf("expected %s, got %s (%s)", scanner::token_string(tok), scanner::token_string(p.tok), lit)
    }
    p.next()
    return lit
}

function (mutable p: &Parser).expect_eol() {
    if p.version == "v1" or p.version == "v2" {
        p.expect(';')
    }
    p.expect('\n')
}

function (mutable p: &Parser).expect_keyword(keyword: string) {
    let lit = p.expect(scanner::IDENT)
    if lit != keyword {
        p.errorf("expected keyword %s, got %q", keyword, lit)
    }
}

function (mutable p: &Parser).parse_string() -> string {
    let (str, err) = strconv::unquote(p.expect(scanner::STRING))
    if err != nil {
        p.error(err)
    }
    return str
}

// unquotedString     = { unquotedStringChar } .
// unquotedStringChar = <neither a whitespace nor a ';' char> .
function (mutable p: &Parser).parse_unquoted_string() -> string {
    if p.tok == scanner::EOF {
        p.error("unexpected EOF")
    }
    let mutable b = strings::Builder {}
    b.write_string(p.scanner.token_text())
    {
        let mutable ch = p.scanner.peek()
        while ch != '\n' and ch != ';' and ch != scanner::EOF and p.scanner.whitespace & (1 << (ch as uint)) == 0 {
            b.write_rune(ch)
            p.scanner.next()
            ch = p.scanner.peek()
        }
    }
    p.next()
    return b.string()
}

function (mutable p: &Parser).next() {
    p.tok = p.scanner.scan()
    when p.tok is {
        scanner::IDENT | scanner::INT | scanner::FLOAT | scanner::STRING | '·' => {
            p.lit = p.scanner.token_text()
        }
        _ => {
            p.lit = ""
        }
    }
}

function (mutable p: &Parser).parse_qualified_name() -> (string, string) {
    return p.parse_qualified_name_str(p.parse_string())
}

function (mutable p: &Parser).parse_unquoted_qualified_name() -> (string, string) {
    return p.parse_qualified_name_str(p.parse_unquoted_string())
}

// qualifiedName = [ ["."] unquotedString "." ] unquotedString .
// The above production uses greedy matching.
function (mutable p: &Parser).parse_qualified_name_str(unquoted_name: string) -> (string, string) {
    let mutable pkgpath: string = ""
    let mutable name: string = ""
    let mutable parts = strings::split(unquoted_name, ".")
    if parts[0] == "" {
        parts = parts[1..]
    }
    when parts.length() is {
        0 => {
            p.errorf("malformed qualified name: %q", unquoted_name)
        }
        1 => {
            pkgpath = p.pkgpath
            name = parts[0]
        }
        _ => {
            pkgpath = strings::join(parts[..<parts.length() - 1], ".")
            name = parts[parts.length() - 1]
        }
    }
    return (pkgpath, name)
}

// Parser.get_pkg returns the package for a given path. If the package is
// not found but we have a package name, create the package and
// add it to the p.imports map.
function (mutable p: &Parser).get_pkg(pkgpath: string, name: string) -> &types::Package {
    if pkgpath == "unsafe" {
        return types::unsafe
    }
    let mutable pkg = p.imports[pkgpath]
    if pkg == nil and name != "" {
        pkg = types::new_package(pkgpath, name)
        p.imports[pkgpath] = pkg
    }
    return pkg
}

// Parser.parse_exported_name is like parseQualifiedName, but
// the package path is resolved to an imported *types.Package.
// ExportedName = string [string] .
function (mutable p: &Parser).parse_exported_name() -> (&types::Package, string) {
    let mutable pkg: &types::Package = nil
    let mutable name: string = ""
    let (path, _re_0_1) = p.parse_qualified_name()
    name = _re_0_1
    let mutable pkgname: string = ""
    if p.tok == scanner::STRING {
        pkgname = p.parse_string()
    }
    pkg = p.get_pkg(path, pkgname)
    if pkg == nil {
        p.errorf("package %s (path = %q) not found", name, path)
    }
    return (pkg, name)
}

// Name = QualifiedName | "?" .
function (mutable p: &Parser).parse_name() -> string {
    if p.tok == '?' {
        p.next()
        return ""
    }
    let (_, name) = p.parse_unquoted_qualified_name()
    return name
}

function deref(mutable typ: types::Type) -> types::Type {
    {
        let (mutable p, _) = try_as<&types::Pointer>(typ)
        if p != nil {
            typ = p.elem()
        }
    }
    return typ
}

// Field = Name Type [string] .
function (mutable p: &Parser).parse_field(pkg: &types::Package) -> (&types::Var, string) {
    let mutable field: &types::Var = nil
    let mutable tag: string = ""
    let mutable name = p.parse_name()
    let (typ, n) = p.parse_type_extended(pkg)
    let mutable anon = false
    if name == "" {
        anon = true
        {
            let (aname, ok) = p.aliases[n]
            if ok {
                name = aname
            } else {
                when deref(typ) is {
                    &types::Basic as typ => {
                        name = typ.name()
                    }
                    &types::Named as typ => {
                        name = typ.obj().name()
                    }
                    _ => {
                        p.error("embedded field expected")
                    }
                }
            }
        }
    }
    field = types::new_field(token::NO_POS, pkg, name, typ, anon)
    if p.tok == scanner::STRING {
        tag = p.parse_string()
    }
    return (field, tag)
}

// Param = Name ["..."] Type .
function (mutable p: &Parser).parse_param(kind: types::VarKind, pkg: &types::Package) -> (&types::Var, boolean) {
    let mutable param: &types::Var = nil
    let mutable is_variadic: boolean = false
    let mutable name = p.parse_name()
    if strings::has_prefix(name, "p.") or strings::has_prefix(name, "r.") or strings::has_prefix(name, "$ret") {
        name = ""
    }
    if p.tok == '<' and p.scanner.peek() == 'e' {
        p.next()
        p.expect_keyword("esc")
        p.expect(':')
        p.expect(scanner::INT)
        p.expect('>')
    }
    if p.tok == '.' {
        p.next()
        p.expect('.')
        p.expect('.')
        is_variadic = true
    }
    let mutable typ = p.parse_type(pkg)
    if is_variadic {
        typ = types::new_slice(typ)
    }
    param = types::new_param(token::NO_POS, pkg, name, typ)
    param.set_kind(kind)
    return (param, is_variadic)
}

// Var = Name Type .
function (mutable p: &Parser).parse_var(pkg: &types::Package) -> &types::Var {
    let name = p.parse_name()
    let v = types::new_var(token::NO_POS, pkg, name, p.parse_type(pkg))
    if name[0] == '.' or name[0] == '<' {
        return nil
    }
    return v
}

// Conversion = "convert" "(" Type "," ConstValue ")" .
function (mutable p: &Parser).parse_conversion(pkg: &types::Package) -> (constant::Value, types::Type) {
    let mutable val: constant::Value = nil
    let mutable typ: types::Type = nil
    p.expect_keyword("convert")
    p.expect('(')
    typ = p.parse_type(pkg)
    p.expect(',')
    (val, _) = p.parse_const_value(pkg)
    p.expect(')')
    return (val, typ)
}

// ConstValue     = string | "false" | "true" | ["-"] (int ["'"] | FloatOrComplex) | Conversion .
// FloatOrComplex = float ["i" | ("+"|"-") float "i"] .
function (mutable p: &Parser).parse_const_value(pkg: &types::Package) -> (constant::Value, types::Type) {
    let mutable val: constant::Value = nil
    let mutable typ: types::Type = nil
    if p.tok == '$' {
        p.next()
        if p.tok != scanner::IDENT {
            p.errorf("expected identifier after '$', got %s (%q)", scanner::token_string(p.tok), p.lit)
        }
    }
    when p.tok is {
        scanner::STRING => {
            let str = p.parse_string()
            val = constant::make_string(str)
            typ = types::typ[types::UNTYPED_STRING]
            return (val, typ)
        }
        scanner::IDENT => {
            let mutable b = false
            when p.lit is {
                "false" => {
                }
                "true" => {
                    b = true
                }
                "convert" => {
                    return p.parse_conversion(pkg)
                }
                _ => {
                    p.errorf("expected const value, got %s (%q)", scanner::token_string(p.tok), p.lit)
                }
            }
            p.next()
            val = constant::make_bool(b)
            typ = types::typ[types::UNTYPED_BOOL]
            return (val, typ)
        }
    }
    let mutable sign = ""
    if p.tok == '-' {
        p.next()
        sign = "-"
    }
    when p.tok is {
        scanner::INT => {
            val = constant::make_from_literal(sign + p.lit, token::INT, 0)
            if val == nil {
                p.error("could not parse integer literal")
            }
            p.next()
            if p.tok == '\'' {
                p.next()
                typ = types::typ[types::UNTYPED_RUNE]
            } else {
                typ = types::typ[types::UNTYPED_INT]
            }
        }
        scanner::FLOAT => {
            let mutable re = sign + p.lit
            p.next()
            let mutable im: string = ""
            when p.tok is {
                '+' => {
                    p.next()
                    im = p.expect(scanner::FLOAT)
                }
                '-' => {
                    p.next()
                    im = "-" + p.expect(scanner::FLOAT)
                }
                scanner::IDENT => {
                    im = re
                    re = "0"
                }
                _ => {
                    val = constant::make_from_literal(re, token::FLOAT, 0)
                    if val == nil {
                        p.error("could not parse float literal")
                    }
                    typ = types::typ[types::UNTYPED_FLOAT]
                    return (val, typ)
                }
            }
            p.expect_keyword("i")
            let reval = constant::make_from_literal(re, token::FLOAT, 0)
            if reval == nil {
                p.error("could not parse real component of complex literal")
            }
            let imval = constant::make_from_literal(im + "i", token::IMAG, 0)
            if imval == nil {
                p.error("could not parse imag component of complex literal")
            }
            val = constant::binary_op(reval, token::ADD, imval)
            typ = types::typ[types::UNTYPED_COMPLEX]
        }
        _ => {
            p.errorf("expected const value, got %s (%q)", scanner::token_string(p.tok), p.lit)
        }
    }
    return (val, typ)
}

// Const = Name [Type] "=" ConstValue .
function (mutable p: &Parser).parse_const(pkg: &types::Package) -> &types::Const {
    let name = p.parse_name()
    let mutable typ: types::Type = nil
    if p.tok == '<' {
        typ = p.parse_type(pkg)
    }
    p.expect('=')
    let (val, vtyp) = p.parse_const_value(pkg)
    if typ == nil {
        typ = vtyp
    }
    return types::new_const(token::NO_POS, pkg, name, typ, val)
}

// reserved is a singleton type used to fill type map slots that have
// been reserved (i.e., for which a type number has been parsed) but
// which don't have their actual type yet. When the type map is updated,
// the actual type must replace a reserved entry (or we have an internal
// error). Used for self-verification only - not required for correctness.
let reserved = &Anon_parser_1 {}

// Parser.reserve reserves the type map entry n for future use.
function (mutable p: &Parser).reserve(n: integer) {
    if p.type_data.length() == 0 {
        if n != p.type_list.length() {
            p.errorf("invalid type number %d (out of sync)", n)
        }
        p.type_list = p.type_list.appending(reserved)
    } else {
        if p.type_list[n] != nil {
            p.errorf("previously visited type number %d", n)
        }
        p.type_list[n] = reserved
    }
}

// Parser.update sets the type map entries for the entries in nlist to t.
// An entry in nlist can be a type number in p.typeList,
// used to resolve named types, or it can be a *types.Pointer,
// used to resolve pointers to named types in case they are referenced
// by embedded fields.
function (mutable p: &Parser).update(t: types::Type, nlist: [any]) {
    if t == reserved {
        p.errorf("internal error: update(%v) invoked on reserved", nlist)
    }
    if t == nil {
        p.errorf("internal error: update(%v) invoked on nil", nlist)
    }
    for n in nlist {
        {
            let n = n
            when n is {
                integer as n => {
                    if p.type_list[n] == t {
                        continue
                    }
                    if p.type_list[n] != reserved {
                        p.errorf("internal error: update(%v): %d not reserved", nlist, n)
                    }
                    p.type_list[n] = t
                }
                &types::Pointer as n => {
                    if *n != (types::Pointer {}) {
                        let elem = n.elem()
                        if elem == t {
                            continue
                        }
                        p.errorf("internal error: update: pointer already set to %v, expected %v", elem, t)
                    }
                    *n = *types::new_pointer(t)
                }
                _ => {
                    p.errorf("internal error: %T on nlist", n)
                }
            }
        }
    }
}

// NamedType = TypeName [ "=" ] Type { Method } .
// TypeName  = ExportedName .
// Method    = "func" "(" Param ")" Name ParamList ResultList [InlineBody] ";" .
function (mutable p: &Parser).parse_named_type(nlist: [any]) -> types::Type {
    let (mutable pkg, name) = p.parse_exported_name()
    let mutable scope = pkg.scope()
    let mutable obj = scope.lookup(name)
    if obj != nil and obj.type() == nil {
        p.errorf("%v has nil type", obj)
    }
    if p.tok == scanner::IDENT and p.lit == "notinheap" {
        p.next()
    }
    if p.tok == '=' {
        p.next()
        p.aliases[assert_as<integer>(nlist[nlist.length() - 1])] = name
        if obj != nil {
            let t = obj.type()
            p.update(t, nlist)
            p.parse_type(pkg)
            return t
        }
        let t = p.parse_type(pkg, nlist...)
        obj = types::new_type_name(token::NO_POS, pkg, name, t)
        scope.insert(obj)
        return t
    }
    if obj == nil {
        let tname = types::new_type_name(token::NO_POS, pkg, name, nil)
        types::new_named(tname, nil, nil)
        scope.insert(tname)
        obj = tname
    }
    let t = obj.type()
    p.update(t, nlist)
    let (mutable nt, ok) = try_as<&types::Named>(t)
    if not ok {
        let pt = p.parse_type(pkg)
        if pt != t {
            p.error("unexpected underlying type for non-named TypeName")
        }
        return t
    }
    let underlying = p.parse_type(pkg)
    if nt.underlying() == nil {
        if underlying.underlying() == nil {
            let fix = FixupRecord { to_update: nt, target: underlying }
            p.fixups = p.fixups.appending(fix)
        } else {
            nt.set_underlying(underlying.underlying())
        }
    }
    if p.tok == '\n' {
        p.next()
        while p.tok == scanner::IDENT {
            p.expect_keyword("func")
            if p.tok == '/' {
                p.expect('/')
                p.expect('*')
                if p.expect(scanner::IDENT) == "asm" {
                    p.parse_unquoted_string()
                }
                p.expect('*')
                p.expect('/')
            }
            p.expect('(')
            let (receiver, _) = p.parse_param(types::RECV_VAR, pkg)
            p.expect(')')
            let name = p.parse_name()
            let (params, is_variadic) = p.parse_param_list(types::PARAM_VAR, pkg)
            let results = p.parse_result_list(pkg)
            p.skip_inline_body()
            p.expect_eol()
            let sig = types::new_signature_type(receiver, nil, nil, params, results, is_variadic)
            nt.add_method(types::new_func(token::NO_POS, pkg, name, sig))
        }
    }
    return nt
}

function (mutable p: &Parser).parse_int64() -> int64 {
    let lit = p.expect(scanner::INT)
    let (n, err) = strconv::parse_int(lit, 10, 64)
    if err != nil {
        p.error(err)
    }
    return n
}

function (mutable p: &Parser).parse_int() -> integer {
    let lit = p.expect(scanner::INT)
    let (n, err) = strconv::parse_int(lit, 10, 0)
    if err != nil {
        p.error(err)
    }
    return n as integer
}

// ArrayOrSliceType = "[" [ int ] "]" Type .
function (mutable p: &Parser).parse_array_or_slice_type(pkg: &types::Package, nlist: [any]) -> types::Type {
    p.expect('[')
    if p.tok == ']' {
        p.next()
        let mutable t = &types::Slice {}
        p.update(t, nlist)
        *t = *types::new_slice(p.parse_type(pkg))
        return t
    }
    let mutable t = &types::Array {}
    p.update(t, nlist)
    let len = p.parse_int64()
    p.expect(']')
    *t = *types::new_array(p.parse_type(pkg), len)
    return t
}

// MapType = "map" "[" Type "]" Type .
function (mutable p: &Parser).parse_map_type(pkg: &types::Package, nlist: [any]) -> types::Type {
    p.expect_keyword("map")
    let mutable t = &types::Map {}
    p.update(t, nlist)
    p.expect('[')
    let key = p.parse_type(pkg)
    p.expect(']')
    let elem = p.parse_type(pkg)
    *t = *types::new_map(key, elem)
    return t
}

// ChanType = "chan" ["<-" | "-<"] Type .
function (mutable p: &Parser).parse_chan_type(pkg: &types::Package, nlist: [any]) -> types::Type {
    p.expect_keyword("chan")
    let mutable t = &types::Chan {}
    p.update(t, nlist)
    let mutable dir = types::SEND_RECV
    when p.tok is {
        '-' => {
            p.next()
            p.expect('<')
            dir = types::SEND_ONLY
        }
        '<' => {
            if p.scanner.peek() == '-' {
                p.next()
                p.expect('-')
                dir = types::RECV_ONLY
            }
        }
    }
    *t = *types::new_chan(dir, p.parse_type(pkg))
    return t
}

// StructType = "struct" "{" { Field } "}" .
function (mutable p: &Parser).parse_struct_type(pkg: &types::Package, nlist: [any]) -> types::Type {
    p.expect_keyword("struct")
    let mutable t = &types::Struct {}
    p.update(t, nlist)
    let mutable fields: [&types::Var] = nil
    let mutable tags: [string] = nil
    p.expect('{')
    while p.tok != '}' and p.tok != scanner::EOF {
        let (field, tag) = p.parse_field(pkg)
        p.expect(';')
        fields = fields.appending(field)
        tags = tags.appending(tag)
    }
    p.expect('}')
    *t = *types::new_struct(fields, tags)
    return t
}

// ParamList = "(" [ { Parameter "," } Parameter ] ")" .
function (mutable p: &Parser).parse_param_list(kind: types::VarKind, pkg: &types::Package) -> (&types::Tuple, boolean) {
    let mutable list: [&types::Var] = nil
    let mutable is_variadic = false
    p.expect('(')
    while p.tok != ')' and p.tok != scanner::EOF {
        if list.length() > 0 {
            p.expect(',')
        }
        let (par, variadic) = p.parse_param(kind, pkg)
        list = list.appending(par)
        if variadic {
            if is_variadic {
                p.error("... not on final argument")
            }
            is_variadic = true
        }
    }
    p.expect(')')
    return (types::new_tuple(list...), is_variadic)
}

// ResultList = Type | ParamList .
function (mutable p: &Parser).parse_result_list(pkg: &types::Package) -> &types::Tuple {
    when p.tok is {
        '<' => {
            p.next()
            if p.tok == scanner::IDENT and p.lit == "inl" {
                return nil
            }
            let (taa, _) = p.parse_type_after_angle(pkg)
            let mutable param = types::new_param(token::NO_POS, pkg, "", taa)
            param.set_kind(types::RESULT_VAR)
            return types::new_tuple(param)
        }
        '(' => {
            let (params, _) = p.parse_param_list(types::RESULT_VAR, pkg)
            return params
        }
        _ => {
            return nil
        }
    }
}

// FunctionType = ParamList ResultList .
function (mutable p: &Parser).parse_function_type(pkg: &types::Package, nlist: [any]) -> &types::Signature {
    let mutable t = &types::Signature {}
    p.update(t, nlist)
    let (params, is_variadic) = p.parse_param_list(types::PARAM_VAR, pkg)
    let results = p.parse_result_list(pkg)
    *t = *types::new_signature_type(nil, nil, nil, params, results, is_variadic)
    return t
}

// Func = Name FunctionType [InlineBody] .
function (mutable p: &Parser).parse_func(pkg: &types::Package) -> &types::Func {
    if p.tok == '/' {
        p.expect('/')
        p.expect('*')
        if p.expect(scanner::IDENT) == "asm" {
            p.parse_unquoted_string()
        }
        p.expect('*')
        p.expect('/')
    }
    let name = p.parse_name()
    let f = types::new_func(token::NO_POS, pkg, name, p.parse_function_type(pkg, nil))
    p.skip_inline_body()
    if name[0] == '.' or name[0] == '<' or strings::contains_rune(name, '$') {
        return nil
    }
    return f
}

// InterfaceType = "interface" "{" { ("?" Type | Func) ";" } "}" .
function (mutable p: &Parser).parse_interface_type(pkg: &types::Package, nlist: [any]) -> types::Type {
    p.expect_keyword("interface")
    let mutable t = &types::Interface {}
    p.update(t, nlist)
    let mutable methods: [&types::Func] = nil
    let mutable embeddeds: [types::Type] = nil
    p.expect('{')
    while p.tok != '}' and p.tok != scanner::EOF {
        if p.tok == '?' {
            p.next()
            embeddeds = embeddeds.appending(p.parse_type(pkg))
        } else {
            let method = p.parse_func(pkg)
            if method != nil {
                methods = methods.appending(method)
            }
        }
        p.expect(';')
    }
    p.expect('}')
    *t = *types::new_interface_type(methods, embeddeds)
    return t
}

// PointerType = "*" ("any" | Type) .
function (mutable p: &Parser).parse_pointer_type(pkg: &types::Package, nlist: [any]) -> types::Type {
    p.expect('*')
    if p.tok == scanner::IDENT {
        p.expect_keyword("any")
        let t = types::typ[types::UNSAFE_POINTER]
        p.update(t, nlist)
        return t
    }
    let mutable t = &types::Pointer {}
    p.update(t, nlist)
    *t = *types::new_pointer(p.parse_type(pkg, t))
    return t
}

// TypeSpec = NamedType | MapType | ChanType | StructType | InterfaceType | PointerType | ArrayOrSliceType | FunctionType .
function (mutable p: &Parser).parse_type_spec(pkg: &types::Package, nlist: [any]) -> types::Type {
    when p.tok is {
        scanner::STRING => {
            return p.parse_named_type(nlist)
        }
        scanner::IDENT => {
            when p.lit is {
                "map" => {
                    return p.parse_map_type(pkg, nlist)
                }
                "chan" => {
                    return p.parse_chan_type(pkg, nlist)
                }
                "struct" => {
                    return p.parse_struct_type(pkg, nlist)
                }
                "interface" => {
                    return p.parse_interface_type(pkg, nlist)
                }
            }
        }
        '*' => {
            return p.parse_pointer_type(pkg, nlist)
        }
        '[' => {
            return p.parse_array_or_slice_type(pkg, nlist)
        }
        '(' => {
            return p.parse_function_type(pkg, nlist)
        }
    }
    p.errorf("expected type name or literal, got %s", scanner::token_string(p.tok))
    return nil
}

// From gofrontend/go/export.h
// Note that these values are negative in the gofrontend and have been made positive
// in the gccgoimporter.
const GCCGO_BUILTIN_INT8 = 1

const GCCGO_BUILTIN_INT16 = 2

const GCCGO_BUILTIN_INT32 = 3

const GCCGO_BUILTIN_INT64 = 4

const GCCGO_BUILTIN_UINT8 = 5

const GCCGO_BUILTIN_UINT16 = 6

const GCCGO_BUILTIN_UINT32 = 7

const GCCGO_BUILTIN_UINT64 = 8

const GCCGO_BUILTIN_FLOAT32 = 9

const GCCGO_BUILTIN_FLOAT64 = 10

const GCCGO_BUILTIN_INT = 11

const GCCGO_BUILTIN_UINT = 12

const GCCGO_BUILTIN_UINTPTR = 13

const GCCGO_BUILTIN_BOOL = 15

const GCCGO_BUILTIN_STRING = 16

const GCCGO_BUILTIN_COMPLEX64 = 17

const GCCGO_BUILTIN_COMPLEX128 = 18

const GCCGO_BUILTIN_ERROR = 19

const GCCGO_BUILTIN_BYTE = 20

const GCCGO_BUILTIN_RUNE = 21

const GCCGO_BUILTIN_ANY = 22

function lookup_builtin_type(typ: integer) -> types::Type {
    return ([types::Type; 23]) { nil, types::typ[types::INT8], types::typ[types::INT16], types::typ[types::INT32], types::typ[types::INT64], types::typ[types::UINT8], types::typ[types::UINT16], types::typ[types::UINT32], types::typ[types::UINT64], types::typ[types::FLOAT32], types::typ[types::FLOAT64], types::typ[types::INT], types::typ[types::UINT], types::typ[types::UINTPTR], nil, types::typ[types::BOOL], types::typ[types::STRING], types::typ[types::COMPLEX64], types::typ[types::COMPLEX128], types::universe.lookup("error").type(), types::universe.lookup("byte").type(), types::universe.lookup("rune").type(), types::universe.lookup("any").type() }[typ]
}

// Type = "<" "type" ( "-" int | int [ TypeSpec ] ) ">" .
// parseType updates the type map to t for all type numbers n.
function (mutable p: &Parser).parse_type(pkg: &types::Package, n: [any]...) -> types::Type {
    p.expect('<')
    let (t, _) = p.parse_type_after_angle(pkg, n...)
    return t
}

// (*parser).Type after reading the "<".
function (mutable p: &Parser).parse_type_after_angle(pkg: &types::Package, n: [any]...) -> (types::Type, integer) {
    let mutable t: types::Type = nil
    let mutable n1: integer = 0
    p.expect_keyword("type")
    n1 = 0
    when p.tok is {
        scanner::INT => {
            n1 = p.parse_int()
            if p.tok == '>' {
                if p.type_data.length() > 0 and p.type_list[n1] == nil {
                    p.parse_saved_type(pkg, n1, n)
                }
                t = p.type_list[n1]
                if p.type_data.length() == 0 and t == reserved {
                    p.errorf("invalid type cycle, type %d not yet defined (nlist=%v)", n1, n)
                }
                p.update(t, n)
            } else {
                p.reserve(n1)
                t = p.parse_type_spec(pkg, n.appending(n1))
            }
        }
        '-' => {
            p.next()
            let n1 = p.parse_int()
            t = lookup_builtin_type(n1)
            p.update(t, n)
        }
        _ => {
            p.errorf("expected type number, got %s (%q)", scanner::token_string(p.tok), p.lit)
            return (nil, 0)
        }
    }
    if t == nil or t == reserved {
        p.errorf("internal error: bad return from parseType(%v)", n)
    }
    p.expect('>')
    return (t, n1)
}

// Parser.parse_type_extended is identical to parseType, but if the type in
// question is a saved type, returns the index as well as the type
// pointer (index returned is zero if we parsed a builtin).
function (mutable p: &Parser).parse_type_extended(pkg: &types::Package, n: [any]...) -> (types::Type, integer) {
    let mutable t: types::Type = nil
    let mutable n1: integer = 0
    p.expect('<')
    (t, n1) = p.parse_type_after_angle(pkg, n...)
    return (t, n1)
}

// InlineBody = "<inl:NN>" .{NN}
// Reports whether a body was skipped.
function (mutable p: &Parser).skip_inline_body() {
    if p.tok == '<' {
        p.next()
        p.expect_keyword("inl")
    } else if p.tok != scanner::IDENT or p.lit != "inl" {
        return
    } else {
        p.next()
    }
    p.expect(':')
    let want = p.parse_int()
    p.expect('>')
    defer function(w: uint64) {
        p.scanner.whitespace = w
    }(p.scanner.whitespace)
    p.scanner.whitespace = 0
    let mutable got = 0
    while got < want {
        let r = p.scanner.next()
        if r == scanner::EOF {
            p.error("unexpected EOF")
        }
        got += utf8::rune_len(r)
    }
}

// Types = "types" maxp1 exportedp1 (offset length)* .
function (mutable p: &Parser).parse_types(pkg: &types::Package) {
    let maxp1 = p.parse_int()
    let exportedp1 = p.parse_int()
    p.type_list = ([types::Type])::with_length_and_capacity(maxp1, maxp1)
    struct TypeOffset {
        offset: integer,
        length: integer,
    }
    let mutable type_offsets: [TypeOffset] = nil
    let mutable total = 0
    {
        let mutable i = 1
        while i < maxp1 {
            let len = p.parse_int()
            type_offsets = type_offsets.appending(TypeOffset { offset: total, length: len })
            total += len
            i += 1
        }
    }
    defer function(w: uint64) {
        p.scanner.whitespace = w
    }(p.scanner.whitespace)
    p.scanner.whitespace = 0
    let mutable sb = strings::Builder {}
    while sb.len() < total {
        let r = p.scanner.next()
        if r == scanner::EOF {
            p.error("unexpected EOF")
        }
        sb.write_rune(r)
    }
    let all_type_data = sb.string()
    p.type_data = [""]
    for to in type_offsets {
        p.type_data = p.type_data.appending(all_type_data[to.offset..<to.offset + to.length])
    }
    {
        let mutable i = 1
        while i < exportedp1 {
            p.parse_saved_type(pkg, i, nil)
            i += 1
        }
    }
}

// Parser.parse_saved_type parses one saved type definition.
function (mutable p: &Parser).parse_saved_type(pkg: &types::Package, i: integer, nlist: [any]) {
    defer function(s: &scanner::Scanner, tok: character, lit: string) {
        p.scanner = s
        p.tok = tok
        p.lit = lit
    }(p.scanner, p.tok, p.lit)
    p.scanner = &scanner::Scanner {}
    p.init_scanner(p.scanner.position.filename, strings::new_reader(p.type_data[i]))
    p.expect_keyword("type")
    let id = p.parse_int()
    if id != i {
        p.errorf("type ID mismatch: got %d, want %d", id, i)
    }
    if p.type_list[i] == reserved {
        p.errorf("internal error: %d already reserved in parseSavedType", i)
    }
    if p.type_list[i] == nil {
        p.reserve(i)
        p.parse_type_spec(pkg, nlist.appending(i))
    }
    if p.type_list[i] == nil or p.type_list[i] == reserved {
        p.errorf("internal error: parseSavedType(%d,%v) reserved/nil", i, nlist)
    }
}

// PackageInit = unquotedString unquotedString int .
function (mutable p: &Parser).parse_package_init() -> PackageInit {
    let name = p.parse_unquoted_string()
    let initfunc = p.parse_unquoted_string()
    let mutable priority = -1
    if p.version == "v1" {
        priority = p.parse_int()
    }
    return PackageInit { name: name, init_func: initfunc, priority: priority }
}

// Create the package if we have parsed both the package path and package name.
function (mutable p: &Parser).maybe_create_package() {
    if p.pkgname != "" and p.pkgpath != "" {
        p.pkg = p.get_pkg(p.pkgpath, p.pkgname)
    }
}

// InitDataDirective = ( "v1" | "v2" | "v3" ) ";" |
// "priority" int ";" |
// "init" { PackageInit } ";" |
// "checksum" unquotedString ";" .
function (mutable p: &Parser).parse_init_data_directive() {
    if p.tok != scanner::IDENT {
        p.expect(scanner::IDENT)
    }
    when p.lit is {
        "v1" | "v2" | "v3" => {
            p.version = p.lit
            p.next()
            p.expect(';')
            p.expect('\n')
        }
        "priority" => {
            p.next()
            p.initdata.priority = p.parse_int()
            p.expect_eol()
        }
        "init" => {
            p.next()
            while p.tok != '\n' and p.tok != ';' and p.tok != scanner::EOF {
                p.initdata.inits = p.initdata.inits.appending(p.parse_package_init())
            }
            p.expect_eol()
        }
        "init_graph" => {
            p.next()
            while p.tok != '\n' and p.tok != ';' and p.tok != scanner::EOF {
                p.parse_int64()
                p.parse_int64()
            }
            p.expect_eol()
        }
        "checksum" => {
            defer function(mode: uint) {
                p.scanner.mode = mode
            }(p.scanner.mode)
            p.scanner.mode &= ~((scanner::SCAN_INTS | scanner::SCAN_FLOATS) as uint)
            p.next()
            p.parse_unquoted_string()
            p.expect_eol()
        }
        _ => {
            p.errorf("unexpected identifier: %q", p.lit)
        }
    }
}

// Directive = InitDataDirective |
// "package" unquotedString [ unquotedString ] [ unquotedString ] ";" |
// "pkgpath" unquotedString ";" |
// "prefix" unquotedString ";" |
// "import" unquotedString unquotedString string ";" |
// "indirectimport" unquotedString unquotedstring ";" |
// "func" Func ";" |
// "type" Type ";" |
// "var" Var ";" |
// "const" Const ";" .
function (mutable p: &Parser).parse_directive() {
    if p.tok != scanner::IDENT {
        p.expect(scanner::IDENT)
    }
    when p.lit is {
        "v1" | "v2" | "v3" | "priority" | "init" | "init_graph" | "checksum" => {
            p.parse_init_data_directive()
        }
        "package" => {
            p.next()
            p.pkgname = p.parse_unquoted_string()
            p.maybe_create_package()
            if p.version != "v1" and p.tok != '\n' and p.tok != ';' {
                p.parse_unquoted_string()
                p.parse_unquoted_string()
            }
            p.expect_eol()
        }
        "pkgpath" => {
            p.next()
            p.pkgpath = p.parse_unquoted_string()
            p.maybe_create_package()
            p.expect_eol()
        }
        "prefix" => {
            p.next()
            p.pkgpath = p.parse_unquoted_string()
            p.expect_eol()
        }
        "import" => {
            p.next()
            let pkgname = p.parse_unquoted_string()
            let pkgpath = p.parse_unquoted_string()
            p.get_pkg(pkgpath, pkgname)
            p.parse_string()
            p.expect_eol()
        }
        "indirectimport" => {
            p.next()
            let pkgname = p.parse_unquoted_string()
            let pkgpath = p.parse_unquoted_string()
            p.get_pkg(pkgpath, pkgname)
            p.expect_eol()
        }
        "types" => {
            p.next()
            p.parse_types(p.pkg)
            p.expect_eol()
        }
        "func" => {
            p.next()
            let fun = p.parse_func(p.pkg)
            if fun != nil {
                p.pkg.scope().insert(fun)
            }
            p.expect_eol()
        }
        "type" => {
            p.next()
            p.parse_type(p.pkg)
            p.expect_eol()
        }
        "var" => {
            p.next()
            let v = p.parse_var(p.pkg)
            if v != nil {
                p.pkg.scope().insert(v)
            }
            p.expect_eol()
        }
        "const" => {
            p.next()
            let c = p.parse_const(p.pkg)
            p.pkg.scope().insert(c)
            p.expect_eol()
        }
        _ => {
            p.errorf("unexpected identifier: %q", p.lit)
        }
    }
}

// Package = { Directive } .
function (mutable p: &Parser).parse_package() -> &types::Package {
    while p.tok != scanner::EOF {
        p.parse_directive()
    }
    for f in p.fixups {
        if f.target.underlying() == nil {
            p.errorf("internal error: fixup can't be applied, loop required")
        }
        f.to_update.set_underlying(f.target.underlying())
    }
    p.fixups = nil
    for typ in p.type_list {
        {
            let (mutable it, ok) = try_as<&types::Interface>(typ)
            if ok {
                it.complete()
            }
        }
    }
    p.pkg.mark_complete()
    return p.pkg
}

struct Anon_parser_1 {
    export type: types::Type,
}

export function (self_recv: Anon_parser_1).string() -> string {
    return self_recv.type.string()
}

export function (self_recv: Anon_parser_1).underlying() -> types::Type {
    return self_recv.type.underlying()
}
