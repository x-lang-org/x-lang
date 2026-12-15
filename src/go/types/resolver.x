// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/types/resolver.x
module types

import cmp
import fmt
import go.ast
import go.constant
import go.token
import internal.types.errors as .
import slices
import strconv
import strings
import unicode

// A declInfo describes a package-level const, type, var, or func declaration.
struct DeclInfo {
    file: &Scope,
    version: GoVersion,
    lhs: [&Var],
    vtyp: ast::Expr,
    init: ast::Expr,
    inherited: boolean,
    tdecl: &ast::TypeSpec,
    fdecl: &ast::FuncDecl,
    deps: {Object: boolean},
}

// DeclInfo.has_initializer reports whether the declared object has an initialization
// expression or function body.
function (d: &DeclInfo).has_initializer() -> boolean {
    return d.init != nil or (d.fdecl != nil and d.fdecl.body != nil)
}

// DeclInfo.add_dep adds obj to the set of objects d's init expression depends on.
function (mutable d: &DeclInfo).add_dep(obj: Object) {
    let mutable m = d.deps
    if m == nil {
        m = ({Object: boolean})::new()
        d.deps = m
    }
    m[obj] = true
}

// Checker.arity_match checks that the lhs and rhs of a const or var decl
// have the appropriate number of names and init exprs. For const
// decls, init is the value spec providing the init exprs; for
// var decls, init is nil (the init exprs are in s in this case).
function (mutable check: &Checker).arity_match(s: &ast::ValueSpec, mutable init: &ast::ValueSpec) {
    let l = s.names.length()
    let mutable r = s.values.length()
    if init != nil {
        r = init.values.length()
    }
    const CODE = WRONG_ASSIGN_COUNT
    when {
        init == nil and r == 0 => {
            if s.type == nil {
                check.error(s, CODE, "missing type or init expr")
            }
        }
        l < r => {
            if l < s.values.length() {
                let n = s.values[l]
                check.errorf(n, CODE, "extra init expr %s", n)
            } else {
                check.errorf(s, CODE, "extra init expr at %s", check.fset.position(init.pos()))
            }
        }
        l > r and (init != nil or r != 1) => {
            let n = s.names[r]
            check.errorf(n, CODE, "missing init expr for %s", n)
        }
    }
}

function validated_import_path(path: string) -> (string, Error) {
    let (s, err) = strconv::unquote(path)
    if err != nil {
        return ("", err)
    }
    if s == "" {
        return ("", fmt::errorf("empty string"))
    }
    const ILLEGAL_CHARS = "!\"#$%&'()*,:;<=>?[\\]^{|}" + "`\uFFFD"
    for r in s {
        if not unicode::is_graphic(r) or unicode::is_space(r) or strings::contains_rune(ILLEGAL_CHARS, r) {
            return (s, fmt::errorf("invalid character %#U", r))
        }
    }
    return (s, nil)
}

// Checker.declare_pkg_obj declares obj in the package scope, records its ident -> obj mapping,
// and updates check.objMap. The object must not be a function or method.
function (mutable check: &Checker).declare_pkg_obj(ident: &ast::Ident, obj: Object, d: &DeclInfo) {
    assert(ident.name == obj.name())
    if ident.name == "init" {
        check.error(ident, INVALID_INIT_DECL, "cannot declare init - must be func")
        return
    }
    if ident.name == "main" and check.pkg.name_field == "main" {
        check.error(ident, INVALID_MAIN_DECL, "cannot declare main - must be func")
        return
    }
    check.declare(check.pkg.scope_field, ident, obj, nopos)
    check.obj_map[obj] = d
    obj.set_order(check.obj_map.length() as uint32)
}

// Checker.filename returns a filename suitable for debugging output.
function (mutable check: &Checker).filename(file_no: integer) -> string {
    let mutable file = check.files_field[file_no]
    {
        let pos = file.pos()
        if pos.is_valid() {
            return check.fset.file(pos).name()
        }
    }
    return fmt::sprintf("file[%d]", file_no)
}

function (mutable check: &Checker).import_package(at: Positioner, path: string, dir: string) -> &Package {
    let key = ImportKey { path: path, dir: dir }
    let mutable imp = check.imp_map[key]
    if imp != nil {
        return imp
    }
    if path == "C" and (check.conf.fake_import_c or check.conf.go115_uses_cgo) {
        if check.conf.fake_import_c and check.conf.go115_uses_cgo {
            check.error(at, BAD_IMPORT_PATH, "cannot use FakeImportC and go115UsesCgo together")
        }
        imp = new_package("C", "C")
        imp.fake = true
        imp.cgo = check.conf.go115_uses_cgo
    } else {
        let mutable err: Error = nil
        {
            let importer = check.conf.importer
            if importer == nil {
                err = fmt::errorf("Config.Importer not installed")
            } else {
                {
                    let (importer_from, ok) = try_as<ImporterFrom>(importer)
                    if ok {
                        (imp, err) = importer_from.import_from(path, dir, 0)
                        if imp == nil and err == nil {
                            err = fmt::errorf("Config.Importer.ImportFrom(%s, %s, 0) returned nil but no error", path, dir)
                        }
                    } else {
                        (imp, err) = importer.import(path)
                        if imp == nil and err == nil {
                            err = fmt::errorf("Config.Importer.Import(%s) returned nil but no error", path)
                        }
                    }
                }
            }
        }
        if err == nil and imp != nil and (imp.name_field == "_" or imp.name_field == "") {
            err = fmt::errorf("invalid package name: %q", imp.name_field)
            imp = nil
        }
        if err != nil {
            check.errorf(at, BROKEN_IMPORT, "could not import %s (%s)", path, err)
            if imp == nil {
                let mutable name = path
                {
                    let i = name.length()
                    if i > 0 and name[i - 1] == '/' {
                        name = name[..<i - 1]
                    }
                }
                {
                    let i = strings::last_index(name, "/")
                    if i >= 0 {
                        name = name[i + 1..]
                    }
                }
                imp = new_package(path, name)
            }
            imp.fake = true
        }
    }
    if imp.complete_field or imp.fake {
        check.imp_map[key] = imp
        if check.pkg_path_map != nil {
            check.mark_imports(imp)
        }
        return imp
    }
    return nil
}

// Checker.collect_objects collects all file and package objects and inserts them
// into their respective scopes. It also performs imports and associates
// methods with receiver base type names.
function (mutable check: &Checker).collect_objects() {
    let mutable pkg = check.pkg
    let mutable pkg_imports = ({&Package: boolean})::new()
    for imp in pkg.imports_field {
        pkg_imports[imp] = true
    }
    struct MethodInfo {
        obj: &Func,
        ptr: boolean,
        recv: &ast::Ident,
    }
    let mutable methods: [MethodInfo] = nil
    let mutable file_scopes = ([&Scope])::with_length(check.files_field.length())
    for (file_no, file) in check.files_field {
        check.environment.version = as_go_version(check.versions[file])
        check.record_def(file.name, nil)
        let mutable pos = file.pos()
        let mutable end = file.end()
        {
            let mutable f = check.fset.file(file.pos())
            if f != nil {
                (pos, end) = (f.base() as token::Pos, f.end())
            }
        }
        let mutable file_scope = new_scope(pkg.scope_field, pos, end, check.filename(file_no))
        file_scopes[file_no] = file_scope
        check.record_scope(file, file_scope)
        let file_dir = dir(check.fset.position(file.name.pos()).filename)
        check.walk_decls(file.decls, function(d: Decl) {
            when d is {
                ImportDecl as d => {
                    if d.spec.path.value == "" {
                        return
                    }
                    let (path, err) = validated_import_path(d.spec.path.value)
                    if err != nil {
                        check.errorf(d.spec.path, BAD_IMPORT_PATH, "invalid import path (%s)", err)
                        return
                    }
                    let imp = check.import_package(d.spec.path, path, file_dir)
                    if imp == nil {
                        return
                    }
                    let mutable name = imp.name_field
                    if d.spec.name != nil {
                        name = d.spec.name.name
                        if path == "C" {
                            check.error(d.spec.name, IMPORT_C_RENAMED, "cannot rename import \"C\"")
                            return
                        }
                    }
                    if name == "init" {
                        check.error(d.spec, INVALID_INIT_DECL, "cannot import package as init - init must be a func")
                        return
                    }
                    if not pkg_imports[imp] {
                        pkg_imports[imp] = true
                        pkg.imports_field = pkg.imports_field.appending(imp)
                    }
                    let pkg_name = new_pkg_name(d.spec.pos(), pkg, name, imp)
                    if d.spec.name != nil {
                        check.record_def(d.spec.name, pkg_name)
                    } else {
                        check.record_implicit(d.spec, pkg_name)
                    }
                    if imp.fake {
                        check.used_pkg_names[pkg_name] = true
                    }
                    check.imports = check.imports.appending(pkg_name)
                    if name == "." {
                        if check.dot_import_map == nil {
                            check.dot_import_map = ({DotImportKey: &PkgName})::new()
                        }
                        for (name, _) in imp.scope_field.elems {
                            let obj = imp.scope_field.lookup(name)
                            if obj != nil and obj.exported() {
                                {
                                    let alt = file_scope.lookup(name)
                                    if alt != nil {
                                        let mutable err = check.new_error(DUPLICATE_DECL)
                                        err.addf(d.spec.name, "%s redeclared in this block", alt.name())
                                        err.add_alt_decl(alt)
                                        err.report()
                                    } else {
                                        file_scope.insert_inner(name, obj)
                                        check.dot_import_map[DotImportKey { scope: file_scope, name: name }] = pkg_name
                                    }
                                }
                            }
                        }
                    } else {
                        check.declare(file_scope, nil, pkg_name, nopos)
                    }
                }
                ConstDecl as d => {
                    for (i, name) in d.spec.names {
                        let obj = new_const(name.pos(), pkg, name.name, nil, constant::make_int64(d.iota as int64))
                        let mutable init: ast::Expr = nil
                        if i < d.init.length() {
                            init = d.init[i]
                        }
                        let d = &DeclInfo { file: file_scope, version: check.environment.version, vtyp: d.typ, init: init, inherited: d.inherited }
                        check.declare_pkg_obj(name, obj, d)
                    }
                }
                VarDecl as d => {
                    let mutable lhs = ([&Var])::with_length(d.spec.names.length())
                    let mutable d1: &DeclInfo = nil
                    if d.spec.values.length() == 1 {
                        d1 = &DeclInfo { file: file_scope, version: check.environment.version, lhs: lhs, vtyp: d.spec.type, init: d.spec.values[0] }
                    }
                    for (i, name) in d.spec.names {
                        let obj = new_var_inner(PACKAGE_VAR, name.pos(), pkg, name.name, nil)
                        lhs[i] = obj
                        let mutable di = d1
                        if di == nil {
                            let mutable init: ast::Expr = nil
                            if i < d.spec.values.length() {
                                init = d.spec.values[i]
                            }
                            di = &DeclInfo { file: file_scope, version: check.environment.version, vtyp: d.spec.type, init: init }
                        }
                        check.declare_pkg_obj(name, obj, di)
                    }
                }
                TypeDecl as d => {
                    let obj = new_type_name(d.spec.name.pos(), pkg, d.spec.name.name, nil)
                    check.declare_pkg_obj(d.spec.name, obj, &DeclInfo { file: file_scope, version: check.environment.version, tdecl: d.spec })
                }
                FuncDecl as d => {
                    let name = d.decl.name.name
                    let mutable obj = new_func(d.decl.name.pos(), pkg, name, nil)
                    let mutable tparam0: &ast::Field = nil
                    if d.decl.type.type_params.num_fields() > 0 {
                        tparam0 = d.decl.type.type_params.list[0]
                    }
                    if d.decl.recv.num_fields() == 0 {
                        if d.decl.recv != nil {
                            check.error(d.decl.recv, BAD_RECV, "method has no receiver")
                        }
                        if name == "init" or (name == "main" and check.pkg.name_field == "main") {
                            let mutable code = INVALID_INIT_DECL
                            if name == "main" {
                                code = INVALID_MAIN_DECL
                            }
                            if tparam0 != nil {
                                check.soft_errorf(tparam0, code, "func %s must have no type parameters", name)
                            }
                            {
                                let mutable t = d.decl.type
                                if t.params.num_fields() != 0 or t.results != nil {
                                    check.soft_errorf(d.decl.name, code, "func %s must have no arguments and no return values", name)
                                }
                            }
                        } else {
                            _ = tparam0 != nil and check.verify_versionf(tparam0, go1_18, "type parameter")
                        }
                        if name == "init" {
                            obj.object.parent_field = pkg.scope_field
                            check.record_def(d.decl.name, obj)
                            if d.decl.body == nil {
                                check.soft_errorf(obj, MISSING_INIT_BODY, "func init must have a body")
                            }
                        } else {
                            check.declare(pkg.scope_field, d.decl.name, obj, nopos)
                        }
                    } else {
                        let (ptr, base, _) = check.unpack_recv(d.decl.recv.list[0].type, false)
                        {
                            let (recv, _) = try_as<&ast::Ident>(base)
                            if recv != nil and name != "_" {
                                methods = methods.appending(MethodInfo { obj: obj, ptr: ptr, recv: recv })
                            }
                        }
                        _ = tparam0 != nil and check.verify_versionf(tparam0, go1_27, "generic method")
                        check.record_def(d.decl.name, obj)
                    }
                    let info = &DeclInfo { file: file_scope, version: check.environment.version, fdecl: d.decl }
                    check.obj_map[obj] = info
                    obj.object.set_order(check.obj_map.length() as uint32)
                }
            }
        })
    }
    for scope in file_scopes {
        for (name, obj) in scope.elems {
            {
                let alt = pkg.scope_field.lookup(name)
                if alt != nil {
                    obj = resolve(name, obj)
                    let mutable err = check.new_error(DUPLICATE_DECL)
                    {
                        let (mutable pkg, ok) = try_as<&PkgName>(obj)
                        if ok {
                            err.addf(alt, "%s already declared through import of %s", alt.name(), pkg.imported())
                            err.add_alt_decl(pkg)
                        } else {
                            err.addf(alt, "%s already declared through dot-import of %s", alt.name(), obj.pkg())
                            err.add_alt_decl(obj)
                        }
                    }
                    err.report()
                }
            }
        }
    }
    if methods == nil {
        return
    }
    check.methods = ({&TypeName: [&Func]})::new()
    for i in 0..<methods.length() {
        let mutable m = &methods[i]
        let (ptr, base) = check.resolve_base_type_name(m.ptr, m.recv)
        if base != nil {
            m.obj.has_ptr_recv_ = ptr
            check.methods[base] = check.methods[base].appending(m.obj)
        }
    }
}

// Checker.sort_objects sorts package-level objects by source-order for reproducible processing
function (mutable check: &Checker).sort_objects() {
    check.obj_list = ([Object])::with_length(check.obj_map.length())
    let mutable i = 0
    for obj in check.obj_map.keys() {
        check.obj_list[i] = obj
        i += 1
    }
    slices::sort_func(check.obj_list, function(a: Object, b: Object) -> integer {
        return cmp::compare(a.order(), b.order())
    })
}

// Checker.unpack_recv unpacks a receiver type expression and returns its components: ptr indicates
// whether rtyp is a pointer receiver, base is the receiver base type expression stripped
// of its type parameters (if any), and tparams are its type parameter names, if any. The
// type parameters are only unpacked if unpackParams is set. For instance, given the rtyp
// *T[A, _]
// ptr is true, base is T, and tparams is [A, _] (assuming unpackParams is set).
// Note that base may not be a *ast.Ident for erroneous programs.
function (mutable check: &Checker).unpack_recv(rtyp: ast::Expr, unpack_params: boolean) -> (boolean, ast::Expr, [&ast::Ident]) {
    let mutable ptr: boolean = false
    let mutable base: ast::Expr = nil
    let mutable tparams: [&ast::Ident] = nil
    base = ast::unparen(rtyp)
    {
        let (t, _) = try_as<&ast::StarExpr>(base)
        if t != nil {
            ptr = true
            base = ast::unparen(t.x)
        }
    }
    when base is {
        &ast::IndexExpr | &ast::IndexListExpr => {
            let ix = unpack_indexed_expr(base)
            base = ix.x
            if unpack_params {
                for arg in ix.indices {
                    let mutable par: &ast::Ident = nil
                    {
                        let arg = arg
                        when arg is {
                            &ast::Ident as arg => {
                                par = arg
                            }
                            &ast::BadExpr => {
                            }
                            nil => {
                                check.error(ix.orig, INVALID_SYNTAX_TREE, "parameterized receiver contains nil parameters")
                            }
                            _ => {
                                check.errorf(arg, BAD_DECL, "receiver type parameter %s must be an identifier", arg)
                            }
                        }
                    }
                    if par == nil {
                        par = &ast::Ident { name_pos: arg.pos(), name: "_" }
                    }
                    tparams = tparams.appending(par)
                }
            }
        }
    }
    return (ptr, base, tparams)
}

// Checker.resolve_base_type_name returns the non-alias base type name for the given name, and whether
// there was a pointer indirection to get to it. The base type name must be declared
// in package scope, and there can be at most one pointer indirection. Traversals
// through generic alias types are not permitted. If no such type name exists, the
// returned base is nil.
function (mutable check: &Checker).resolve_base_type_name(mutable ptr: boolean, mutable name: &ast::Ident) -> (boolean, &TypeName) {
    let mutable seen: {&TypeName: boolean} = nil
    while name != nil {
        let obj = check.pkg.scope_field.lookup(name.name)
        if obj == nil {
            break
        }
        let (tname, _) = try_as<&TypeName>(obj)
        if tname == nil {
            break
        }
        if seen[tname] {
            break
        }
        let tdecl = check.obj_map[tname].tdecl
        if not tdecl.assign.is_valid() {
            return (ptr, tname)
        }
        if tdecl.type_params != nil {
            break
        }
        if seen == nil {
            seen = ({&TypeName: boolean})::new()
        }
        seen[tname] = true
        let mutable typ = ast::unparen(tdecl.type)
        {
            let (pexpr, _) = try_as<&ast::StarExpr>(typ)
            if pexpr != nil {
                if ptr {
                    break
                }
                ptr = true
                typ = ast::unparen(pexpr.x)
            }
        }
        (name, _) = try_as<&ast::Ident>(typ)
        if name == nil {
            break
        }
    }
    return (false, nil)
}

// Checker.package_objects typechecks all package objects, but not function bodies.
function (mutable check: &Checker).package_objects() {
    for obj in check.obj_list {
        {
            let (obj, _) = try_as<&TypeName>(obj)
            if obj != nil and obj.object.typ != nil {
                check.collect_methods(obj)
            }
        }
    }
    if false {
        for obj in check.obj_list {
            check.obj_decl(obj)
        }
    } else {
        let mutable alias_list: [&TypeName] = nil
        let mutable others_list: [Object] = nil
        for obj in check.obj_list {
            {
                let (tname, _) = try_as<&TypeName>(obj)
                if tname != nil {
                    if check.obj_map[tname].tdecl.assign.is_valid() {
                        alias_list = alias_list.appending(tname)
                    } else {
                        check.obj_decl(obj)
                    }
                } else {
                    others_list = others_list.appending(obj)
                }
            }
        }
        for obj in alias_list {
            check.obj_decl(obj)
        }
        for obj in others_list {
            check.obj_decl(obj)
        }
    }
    check.methods = nil
}

// Checker.unused_imports checks for unused imports.
function (mutable check: &Checker).unused_imports() {
    if check.conf.ignore_func_bodies {
        return
    }
    for obj in check.imports {
        if obj.object.name_field != "_" and not check.used_pkg_names[obj] {
            check.error_unused_pkg(obj)
        }
    }
}

function (mutable check: &Checker).error_unused_pkg(obj: &PkgName) {
    let path = obj.imported_field.path_field
    let mutable elem = path
    {
        let i = strings::last_index(elem, "/")
        if i >= 0 {
            elem = elem[i + 1..]
        }
    }
    if obj.object.name_field == "" or obj.object.name_field == "." or obj.object.name_field == elem {
        check.soft_errorf(obj, UNUSED_IMPORT, "%q imported and not used", path)
    } else {
        check.soft_errorf(obj, UNUSED_IMPORT, "%q imported as %s and not used", path, obj.object.name_field)
    }
}

// dir makes a good-faith attempt to return the directory
// portion of path. If path is empty, the result is ".".
// (Per the go/build package dependency tests, we cannot import
// path/filepath and simply use filepath.Dir.)
function dir(path: string) -> string {
    {
        let i = strings::last_index_any(path, "/\\")
        if i > 0 {
            return path[..<i]
        }
    }
    return "."
}
