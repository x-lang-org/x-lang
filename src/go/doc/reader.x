// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/doc/reader.x
module doc

import cmp
import fmt
import go.ast
import go.token
import internal.lazyregexp
import path
import slices
import strconv
import strings
import unicode
import unicode.utf8

// A methodSet describes a set of methods. Entries where Decl == nil are conflict
// entries (more than one method with the same name at the same embedding level).
type MethodSet = {string: &Func}

// recv_string returns a string representation of recv of the form "T", "*T",
// "T[A, ...]", "*T[A, ...]" or "BADRECV" (if not a proper receiver type).
function recv_string(recv: ast::Expr) -> string {
    when recv is {
        &ast::Ident as t => {
            return t.name
        }
        &ast::StarExpr as t => {
            return "*" + recv_string(t.x)
        }
        &ast::IndexExpr as t => {
            return fmt::sprintf("%s[%s]", recv_string(t.x), recv_param(t.index))
        }
        &ast::IndexListExpr as t => {
            if t.indices.length() > 0 {
                let mutable b = strings::Builder {}
                b.write_string(recv_string(t.x))
                b.write_byte('[')
                b.write_string(recv_param(t.indices[0]))
                for e in t.indices[1..] {
                    b.write_string(", ")
                    b.write_string(recv_param(e))
                }
                b.write_byte(']')
                return b.string()
            }
        }
    }
    return "BADRECV"
}

function recv_param(p: ast::Expr) -> string {
    {
        let (id, ok) = try_as<&ast::Ident>(p)
        if ok {
            return id.name
        }
    }
    return "BADPARAM"
}

// MethodSet.set creates the corresponding Func for f and adds it to mset.
// If there are multiple f's with the same name, set keeps the first
// one with documentation; conflicts are ignored. The boolean
// specifies whether to leave the AST untouched.
function (mutable mset: MethodSet).set(mutable f: &ast::FuncDecl, preserve_ast: boolean) {
    let name = f.name.name
    {
        let g = mset[name]
        if g != nil and g.doc != "" {
            return
        }
    }
    let mutable recv = ""
    if f.recv != nil {
        let mutable typ: ast::Expr = nil
        {
            let list = f.recv.list
            if list.length() == 1 {
                typ = list[0].type
            }
        }
        recv = recv_string(typ)
    }
    mset[name] = &Func { doc: f.doc.text(), name: name, decl: f, recv: recv, orig: recv }
    if not preserve_ast {
        f.doc = nil
    }
}

// MethodSet.add adds method m to the method set; m is ignored if the method set
// already contains a method with the same name at the same or a higher
// level than m.
function (mutable mset: MethodSet).add(m: &Func) {
    let old = mset[m.name]
    if old == nil or m.level < old.level {
        mset[m.name] = m
        return
    }
    if m.level == old.level {
        mset[m.name] = &Func { name: m.name, level: m.level }
    }
}

// base_type_name returns the name of the base type of x (or "")
// and whether the type is imported or not.
function base_type_name(x: ast::Expr) -> (string, boolean) {
    when x is {
        &ast::Ident as t => {
            return (t.name, false)
        }
        &ast::IndexExpr as t => {
            return base_type_name(t.x)
        }
        &ast::IndexListExpr as t => {
            return base_type_name(t.x)
        }
        &ast::SelectorExpr as t => {
            {
                let (_, ok) = try_as<&ast::Ident>(t.x)
                if ok {
                    return (t.sel.name, true)
                }
            }
        }
        &ast::ParenExpr as t => {
            return base_type_name(t.x)
        }
        &ast::StarExpr as t => {
            return base_type_name(t.x)
        }
    }
    return ("", false)
}

// An embeddedSet describes a set of embedded types.
type EmbeddedSet = {&NamedType: boolean}

// A namedType represents a named unqualified (package local, or possibly
// predeclared) type. The namedType for a type name is always found via
// reader.lookupType.
struct NamedType {
    doc: string,
    name: string,
    decl: &ast::GenDecl,
    is_embedded: boolean,
    is_struct: boolean,
    embedded: EmbeddedSet,
    values: [&Value],
    funcs: MethodSet,
    methods: MethodSet,
}

// Reader accumulates documentation for a single package.
// It modifies the AST: Comments (declaration documentation)
// that have been collected by the reader are set to nil
// in the respective AST nodes so that they are not printed
// twice (once when printing the documentation and once when
// printing the corresponding AST node).
struct Reader {
    mode: Mode,
    doc: string,
    filenames: [string],
    notes: {string: [&Note]},
    imports: {string: integer},
    has_dot_imp: boolean,
    import_by_name: {string: string},
    values: [&Value],
    order: integer,
    types: {string: &NamedType},
    funcs: MethodSet,
    shadowed_predecl: {string: boolean},
    fixmap: {string: [&ast::InterfaceType]},
}

function (r: &Reader).is_visible(name: string) -> boolean {
    return r.mode & ALL_DECLS != 0 or token::is_exported(name)
}

// Reader.lookup_type returns the base type with the given name.
// If the base type has not been encountered yet, a new
// type with the given name but no associated declaration
// is added to the type map.
function (mutable r: &Reader).lookup_type(name: string) -> &NamedType {
    if name == "" or name == "_" {
        return nil
    }
    {
        let (typ, found) = r.types[name]
        if found {
            return typ
        }
    }
    let typ = &NamedType { name: name, embedded: EmbeddedSet::new(), funcs: MethodSet::new(), methods: MethodSet::new() }
    r.types[name] = typ
    return typ
}

// Reader.record_anonymous_field registers fieldType as the type of an
// anonymous field in the parent type. If the field is imported
// (qualified name) or the parent is nil, the field is ignored.
// The function returns the field name.
function (mutable r: &Reader).record_anonymous_field(mutable parent: &NamedType, field_type: ast::Expr) -> string {
    let mutable fname: string = ""
    let (_re_0_0, imp) = base_type_name(field_type)
    fname = _re_0_0
    if parent == nil or imp {
        return fname
    }
    {
        let mutable ftype = r.lookup_type(fname)
        if ftype != nil {
            ftype.is_embedded = true
            let (_, ptr) = try_as<&ast::StarExpr>(field_type)
            parent.embedded[ftype] = ptr
        }
    }
    return fname
}

function (mutable r: &Reader).read_doc(mutable comment: &ast::CommentGroup) {
    let text = comment.text()
    if r.doc == "" {
        r.doc = text
        return
    }
    r.doc += "\n" + text
}

function (mutable r: &Reader).remember(predecl: string, typ: &ast::InterfaceType) {
    if r.fixmap == nil {
        r.fixmap = ({string: [&ast::InterfaceType]})::new()
    }
    r.fixmap[predecl] = r.fixmap[predecl].appending(typ)
}

function spec_names(specs: [ast::Spec]) -> [string] {
    let mutable names = ([string])::with_capacity(specs.length())
    for s in specs {
        for ident in (assert_as<&ast::ValueSpec>(s)).names {
            names = names.appending(ident.name)
        }
    }
    return names
}

// Reader.read_value processes a const or var declaration.
function (mutable r: &Reader).read_value(mutable decl: &ast::GenDecl) {
    let mutable dom_name = ""
    let mutable dom_freq = 0
    let mutable prev = ""
    let mutable n = 0
    for spec in decl.specs {
        let (s, ok) = try_as<&ast::ValueSpec>(spec)
        if not ok {
            continue
        }
        let mutable name = ""
        when {
            s.type != nil => {
                {
                    let (n, imp) = base_type_name(s.type)
                    if not imp {
                        name = n
                    }
                }
            }
            decl.tok == token::CONST and s.values.length() == 0 => {
                name = prev
            }
        }
        if name != "" {
            if dom_name != "" and dom_name != name {
                dom_name = ""
                break
            }
            dom_name = name
            dom_freq += 1
        }
        prev = name
        n += 1
    }
    if n == 0 {
        return
    }
    let mutable values = &r.values
    const THRESHOLD = 0.75
    if dom_name != "" and r.is_visible(dom_name) and dom_freq >= ((decl.specs.length() as float) * THRESHOLD) as integer {
        {
            let mutable typ = r.lookup_type(dom_name)
            if typ != nil {
                values = &typ.values
            }
        }
    }
    *values = (*values).appending(&Value { doc: decl.doc.text(), names: spec_names(decl.specs), decl: decl, order: r.order })
    if r.mode & PRESERVE_AST == 0 {
        decl.doc = nil
    }
    r.order += 1
}

// fields returns a struct's fields or an interface's methods.
function fields(typ: ast::Expr) -> ([&ast::Field], boolean) {
    let mutable list: [&ast::Field] = nil
    let mutable is_struct: boolean = false
    let mutable fields: &ast::FieldList = nil
    when typ is {
        &ast::StructType as t => {
            fields = t.fields
            is_struct = true
        }
        &ast::InterfaceType as t => {
            fields = t.methods
        }
    }
    if fields != nil {
        list = fields.list
    }
    return (list, is_struct)
}

// Reader.read_type processes a type declaration.
function (mutable r: &Reader).read_type(mutable decl: &ast::GenDecl, mutable spec: &ast::TypeSpec) {
    let mutable typ = r.lookup_type(spec.name.name)
    if typ == nil {
        return
    }
    typ.decl = decl
    let mutable doc = spec.doc
    if doc == nil {
        doc = decl.doc
    }
    if r.mode & PRESERVE_AST == 0 {
        spec.doc = nil
        decl.doc = nil
    }
    typ.doc = doc.text()
    let mutable list: [&ast::Field] = nil
    (list, typ.is_struct) = fields(spec.type)
    for field in list {
        if field.names.length() == 0 {
            r.record_anonymous_field(typ, field.type)
        }
    }
}

// Reader.is_predeclared reports whether n denotes a predeclared type.
function (r: &Reader).is_predeclared(n: string) -> boolean {
    return predeclared_types[n] and r.types[n] == nil
}

// Reader.read_func processes a func or method declaration.
function (mutable r: &Reader).read_func(mutable fun: &ast::FuncDecl) {
    if r.mode & PRESERVE_AST == 0 {
        fun.body = nil
    }
    if fun.recv != nil {
        if fun.recv.list.length() == 0 {
            return
        }
        let (recv_type_name, imp) = base_type_name(fun.recv.list[0].type)
        if imp {
            return
        }
        {
            let typ = r.lookup_type(recv_type_name)
            if typ != nil {
                typ.methods.set(fun, r.mode & PRESERVE_AST != 0)
            }
        }
        return
    }
    if fun.type.results.num_fields() >= 1 {
        let mutable typ: &NamedType = nil
        let mutable num_result_types = 0
        for res in fun.type.results.list {
            let mutable factory_type = res.type
            {
                let (t, ok) = try_as<&ast::ArrayType>(factory_type)
                if ok {
                    factory_type = t.elt
                }
            }
            {
                let (n, imp) = base_type_name(factory_type)
                if not imp and r.is_visible(n) and not r.is_predeclared(n) {
                    if lookup_type_param(n, fun.type.type_params) != nil {
                        continue
                    }
                    {
                        let t = r.lookup_type(n)
                        if t != nil {
                            typ = t
                            num_result_types += 1
                            if num_result_types > 1 {
                                break
                            }
                        }
                    }
                }
            }
        }
        if num_result_types == 1 {
            typ.funcs.set(fun, r.mode & PRESERVE_AST != 0)
            return
        }
    }
    r.funcs.set(fun, r.mode & PRESERVE_AST != 0)
}

// lookup_type_param searches for type parameters named name within the tparams
// field list, returning the relevant identifier if found, or nil if not.
function lookup_type_param(name: string, tparams: &ast::FieldList) -> &ast::Ident {
    if tparams == nil {
        return nil
    }
    for field in tparams.list {
        for id in field.names {
            if id.name == name {
                return id
            }
        }
    }
    return nil
}

let note_marker = "([A-Z][A-Z]+)\\(([^)]+)\\):?"

let mutable note_marker_rx = lazyregexp::new("^[ \\t]*" + note_marker)

let mutable note_comment_rx = lazyregexp::new("^/[/*][ \\t]*" + note_marker)

// clean replaces each sequence of space, \r, or \t characters
// with a single space and removes any trailing and leading spaces.
function clean(s: string) -> string {
    let mutable b: [byte] = nil
    let mutable p = ' ' as byte
    {
        let mutable i = 0
        while i < s.length() {
            let mutable q = s[i]
            if q == '\r' or q == '\t' {
                q = ' '
            }
            if q != ' ' or p != ' ' {
                b = b.appending(q)
                p = q
            }
            i += 1
        }
    }
    {
        let n = b.length()
        if n > 0 and p == ' ' {
            b = b[0..<n - 1]
        }
    }
    return b as string
}

// Reader.read_note collects a single note from a sequence of comments.
function (mutable r: &Reader).read_note(mutable list: [&ast::Comment]) {
    let text = (&ast::CommentGroup { list: list }).text()
    {
        let m = note_marker_rx.find_string_submatch_index(text)
        if m != nil {
            let body = clean(text[m[1]..])
            if body != "" {
                let marker = text[m[2]..<m[3]]
                r.notes[marker] = r.notes[marker].appending(&Note { pos: list[0].pos(), end: list[list.length() - 1].end(), uid: text[m[4]..<m[5]], body: body })
            }
        }
    }
}

// Reader.read_notes extracts notes from comments.
// A note must start at the beginning of a comment with "MARKER(uid):"
// and is followed by the note body (e.g., "// BUG(gri): fix this").
// The note ends at the end of the comment group or at the start of
// another note in the same comment group, whichever comes first.
function (mutable r: &Reader).read_notes(comments: [&ast::CommentGroup]) {
    for group in comments {
        let mutable i = -1
        let list = group.list
        for (j, c) in list {
            if note_comment_rx.match_string(c.text) {
                if i >= 0 {
                    r.read_note(list[i..<j])
                }
                i = j
            }
        }
        if i >= 0 {
            r.read_note(list[i..])
        }
    }
}

// Reader.read_file adds the AST for a source file to the reader.
function (mutable r: &Reader).read_file(mutable src: &ast::File) {
    if src.doc != nil {
        r.read_doc(src.doc)
        if r.mode & PRESERVE_AST == 0 {
            src.doc = nil
        }
    }
    for decl in src.decls {
        when decl is {
            &ast::GenDecl as d => {
                when d.tok is {
                    token::IMPORT => {
                        for spec in d.specs {
                            {
                                let (s, ok) = try_as<&ast::ImportSpec>(spec)
                                if ok {
                                    {
                                        let (import_, err) = strconv::unquote(s.path.value)
                                        if err == nil {
                                            r.imports[import_] = 1
                                            let mutable name: string = ""
                                            if s.name != nil {
                                                name = s.name.name
                                                if name == "." {
                                                    r.has_dot_imp = true
                                                }
                                            }
                                            if name != "." {
                                                if name == "" {
                                                    name = assumed_package_name(import_)
                                                }
                                                let (old, ok) = r.import_by_name[name]
                                                if not ok {
                                                    r.import_by_name[name] = import_
                                                } else if old != import_ and old != "" {
                                                    r.import_by_name[name] = ""
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    token::CONST | token::VAR => {
                        r.read_value(d)
                    }
                    token::TYPE => {
                        if d.specs.length() == 1 and not d.lparen.is_valid() {
                            {
                                let (s, ok) = try_as<&ast::TypeSpec>(d.specs[0])
                                if ok {
                                    r.read_type(d, s)
                                }
                            }
                            break
                        }
                        for spec in d.specs {
                            {
                                let (mutable s, ok) = try_as<&ast::TypeSpec>(spec)
                                if ok {
                                    let fake = &ast::GenDecl { doc: d.doc, tok_pos: s.pos(), tok: token::TYPE, specs: [s] }
                                    r.read_type(fake, s)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    r.read_notes(src.comments)
    if r.mode & PRESERVE_AST == 0 {
        src.comments = nil
    }
}

function (mutable r: &Reader).read_package(pkg: &ast::Package, mode: Mode) {
    r.filenames = ([string])::with_length(pkg.files.length())
    r.imports = ({string: integer})::new()
    r.mode = mode
    r.types = ({string: &NamedType})::new()
    r.funcs = MethodSet::new()
    r.notes = ({string: [&Note]})::new()
    r.import_by_name = ({string: string})::new()
    let mutable i = 0
    for filename in pkg.files.keys() {
        r.filenames[i] = filename
        i += 1
    }
    slices::sort(r.filenames)
    for filename in r.filenames {
        let f = pkg.files[filename]
        if mode & ALL_DECLS == 0 {
            r.file_exports(f)
        }
        r.read_file(f)
    }
    for (name, path) in r.import_by_name {
        if path == "" {
            r.import_by_name.remove(name)
        }
    }
    for f in pkg.files.values() {
        for decl in f.decls {
            {
                let (d, ok) = try_as<&ast::FuncDecl>(decl)
                if ok {
                    r.read_func(d)
                }
            }
        }
    }
}

function customize_recv(f: &Func, recv_type_name: string, embedded_is_ptr: boolean, level: integer) -> &Func {
    if f == nil or f.decl == nil or f.decl.recv == nil or f.decl.recv.list.length() != 1 {
        return f
    }
    let mutable new_field = *f.decl.recv.list[0]
    let orig_pos = new_field.type.pos()
    let (_, orig_recv_is_ptr) = try_as<&ast::StarExpr>(new_field.type)
    let mutable new_ident = &ast::Ident { name_pos: orig_pos, name: recv_type_name }
    let mutable typ: ast::Expr = new_ident
    if not embedded_is_ptr and orig_recv_is_ptr {
        new_ident.name_pos += 1
        typ = &ast::StarExpr { star: orig_pos, x: new_ident }
    }
    new_field.type = typ
    let mutable new_field_list = *f.decl.recv
    new_field_list.list = [&new_field]
    let mutable new_func_decl = *f.decl
    new_func_decl.recv = &new_field_list
    let mutable new_f = *f
    new_f.decl = &new_func_decl
    new_f.recv = recv_string(typ)
    new_f.level = level
    return &new_f
}

// Reader.collect_embedded_methods collects the embedded methods of typ in mset.
function (mutable r: &Reader).collect_embedded_methods(mset: MethodSet, typ: &NamedType, recv_type_name: string, embedded_is_ptr: boolean, level: integer, mutable visited: EmbeddedSet) {
    visited[typ] = true
    for (embedded, is_ptr) in typ.embedded {
        let this_embedded_is_ptr = embedded_is_ptr or is_ptr
        for (_, m) in embedded.methods {
            if m.level == 0 {
                mset.add(customize_recv(m, recv_type_name, this_embedded_is_ptr, level))
            }
        }
        if not visited[embedded] {
            r.collect_embedded_methods(mset, embedded, recv_type_name, this_embedded_is_ptr, level + 1, visited)
        }
    }
    visited.remove(typ)
}

// Reader.compute_method_sets determines the actual method sets for each type encountered.
function (mutable r: &Reader).compute_method_sets() {
    for t in r.types.values() {
        if t.is_struct {
            r.collect_embedded_methods(t.methods, t, t.name, false, 1, EmbeddedSet::new())
        }
    }
    for predecl in r.shadowed_predecl.keys() {
        for ityp in r.fixmap[predecl] {
            remove_anonymous_field(predecl, ityp)
        }
    }
}

// Reader.cleanup_types removes the association of functions and methods with
// types that have no declaration. Instead, these functions and methods
// are shown at the package level. It also removes types with missing
// declarations or which are not visible.
function (mutable r: &Reader).cleanup_types() {
    for t in r.types.values() {
        let visible = r.is_visible(t.name)
        let predeclared = predeclared_types[t.name]
        if t.decl == nil and (predeclared or (visible and (t.is_embedded or r.has_dot_imp))) {
            r.values = r.values.extend(t.values)
            for (name, f) in t.funcs {
                r.funcs[name] = f
            }
            if not predeclared {
                for (name, m) in t.methods {
                    {
                        let (_, found) = r.funcs[name]
                        if not found {
                            r.funcs[name] = m
                        }
                    }
                }
            }
        }
        if t.decl == nil or not visible {
            r.types.remove(t.name)
        }
    }
}

function sorted_keys(m: {string: integer}) -> [string] {
    let mutable list = ([string])::with_length(m.length())
    let mutable i = 0
    for key in m.keys() {
        list[i] = key
        i += 1
    }
    slices::sort(list)
    return list
}

// sorting_name returns the name to use when sorting d into place.
function sorting_name(d: &ast::GenDecl) -> string {
    if d.specs.length() == 1 {
        {
            let (s, ok) = try_as<&ast::ValueSpec>(d.specs[0])
            if ok {
                return s.names[0].name
            }
        }
    }
    return ""
}

function sorted_values(m: [&Value], tok: token::Token) -> [&Value] {
    let mutable list = ([&Value])::with_length(m.length())
    let mutable i = 0
    for val in m {
        if val.decl.tok == tok {
            list[i] = val
            i += 1
        }
    }
    list = list[0..<i]
    slices::sort_func(list, function(a: &Value, b: &Value) -> integer {
        let r = strings::compare(sorting_name(a.decl), sorting_name(b.decl))
        if r != 0 {
            return r
        }
        return cmp::compare(a.order, b.order)
    })
    return list
}

function sorted_types(m: {string: &NamedType}, all_methods: boolean) -> [&Type] {
    let mutable list = ([&Type])::with_length(m.length())
    let mutable i = 0
    for t in m.values() {
        list[i] = &Type {
            doc: t.doc,
            name: t.name,
            decl: t.decl,
            consts: sorted_values(t.values, token::CONST),
            vars: sorted_values(t.values, token::VAR),
            funcs: sorted_funcs(t.funcs, true),
            methods: sorted_funcs(t.methods, all_methods),
        }
        i += 1
    }
    slices::sort_func(list, function(a: &Type, b: &Type) -> integer {
        return strings::compare(a.name, b.name)
    })
    return list
}

function remove_star(s: string) -> string {
    if s.length() > 0 and s[0] == '*' {
        return s[1..]
    }
    return s
}

function sorted_funcs(m: MethodSet, all_methods: boolean) -> [&Func] {
    let mutable list = ([&Func])::with_length(m.length())
    let mutable i = 0
    for (_, m) in m {
        when {
            m.decl == nil => {
            }
            all_methods | m.level == 0 | not token::is_exported(remove_star(m.orig)) => {
                list[i] = m
                i += 1
            }
        }
    }
    list = list[0..<i]
    slices::sort_func(list, function(a: &Func, b: &Func) -> integer {
        return strings::compare(a.name, b.name)
    })
    return list
}

// note_bodies returns a list of note body strings given a list of notes.
// This is only used to populate the deprecated Package.Bugs field.
function note_bodies(notes: [&Note]) -> [string] {
    let mutable list: [string] = nil
    for n in notes {
        list = list.appending(n.body)
    }
    return list
}

// is_predeclared reports whether s is a predeclared identifier.
export function is_predeclared(s: string) -> boolean {
    return predeclared_types[s] or predeclared_funcs[s] or predeclared_constants[s]
}

let predeclared_types: {string: boolean} = {
    "any": true,
    "bool": true,
    "byte": true,
    "comparable": true,
    "complex64": true,
    "complex128": true,
    "error": true,
    "float32": true,
    "float64": true,
    "int": true,
    "int8": true,
    "int16": true,
    "int32": true,
    "int64": true,
    "rune": true,
    "string": true,
    "uint": true,
    "uint8": true,
    "uint16": true,
    "uint32": true,
    "uint64": true,
    "uintptr": true,
}

let predeclared_funcs: {string: boolean} = {
    "append": true,
    "cap": true,
    "clear": true,
    "close": true,
    "complex": true,
    "copy": true,
    "delete": true,
    "imag": true,
    "len": true,
    "make": true,
    "max": true,
    "min": true,
    "new": true,
    "panic": true,
    "print": true,
    "println": true,
    "real": true,
    "recover": true,
}

let predeclared_constants: {string: boolean} = { "false": true, "iota": true, "nil": true, "true": true }

// assumed_package_name returns the assumed package name
// for a given import path. This is a copy of
// golang.org/x/tools/internal/imports.ImportPathToAssumedName.
function assumed_package_name(import_path: string) -> string {
    let not_identifier = function(ch: character) -> boolean {
        return not (('a' <= ch and ch <= 'z') or ('A' <= ch and ch <= 'Z') or ('0' <= ch and ch <= '9') or ch == '_' or (ch >= utf8::RUNE_SELF and (unicode::is_letter(ch) or unicode::is_digit(ch))))
    }
    let mutable base = path::base(import_path)
    if strings::has_prefix(base, "v") {
        {
            let (_, err) = strconv::atoi(base[1..])
            if err == nil {
                let dir = path::dir(import_path)
                if dir != "." {
                    base = path::base(dir)
                }
            }
        }
    }
    base = strings::trim_prefix(base, "go-")
    {
        let i = strings::index_func(base, not_identifier)
        if i >= 0 {
            base = base[..<i]
        }
    }
    return base
}
