// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modload/import.go
module modload

import context
import errors
import fmt
import go.build
import io.fs
import os
import path as pathpkg
import path.filepath
import sort
import strings
import cmd.go.internal.cfg
import cmd.go.internal.fsys
import cmd.go.internal.gover
import cmd.go.internal.modfetch
import cmd.go.internal.modindex
import cmd.go.internal.search
import cmd.go.internal.str
import cmd.internal.par
import "golang.org/x/mod/module" as module_val

export struct ImportMissingError {
    export path: string,
    export module: module_val::Version,
    export query_err: Error,
    mod_containing_cwd: module_val::Version,
    allow_missing_module_imports: boolean,
    mod_root: string,
    export importing_main_module: module_val::Version,
    is_std: boolean,
    importer_go_version: string,
    replaced: module_val::Version,
    new_missing_version: string,
}

export function (e: &ImportMissingError).error() -> string {
    if e.module.path == "" {
        if e.is_std {
            let mutable msg = fmt::sprintf("package %s is not in std (%s)", e.path, filepath::join(cfg::goroot, "src", e.path))
            if e.importer_go_version != "" {
                msg += fmt::sprintf("\nnote: imported by a module that requires go %s", e.importer_go_version)
            }
            return msg
        }
        if e.query_err != nil and not errors::is(e.query_err, err_no_mod_root) {
            return fmt::sprintf("cannot find module providing package %s: %v", e.path, e.query_err)
        }
        if cfg::build_mod == "mod" or (cfg::build_mod == "readonly" and e.allow_missing_module_imports) {
            return "cannot find module providing package " + e.path
        }
        if e.replaced.path != "" {
            let mutable suggest_arg = e.replaced.path
            if not module_val::is_zero_pseudo_version(e.replaced.version) {
                suggest_arg = e.replaced.string()
            }
            return fmt::sprintf("module %s provides package %s and is replaced but not required; to add it:\n\tgo get %s", e.replaced.path, e.path, suggest_arg)
        }
        let message = fmt::sprintf("no required module provides package %s", e.path)
        if e.query_err != nil {
            return fmt::sprintf("%s: %v", message, e.query_err)
        }
        if e.importing_main_module.path != "" and e.importing_main_module != e.mod_containing_cwd {
            return fmt::sprintf("%s; to add it:\n\tcd %s\n\tgo get %s", message, e.mod_root, e.path)
        }
        return fmt::sprintf("%s; to add it:\n\tgo get %s", message, e.path)
    }
    if e.new_missing_version != "" {
        return fmt::sprintf("package %s provided by %s at latest version %s but not at required version %s", e.path, e.module.path, e.module.version, e.new_missing_version)
    }
    return fmt::sprintf("missing module for import: %s@%s provides %s", e.module.path, e.module.version, e.path)
}

export function (e: &ImportMissingError).unwrap() -> Error {
    return e.query_err
}

export function (e: &ImportMissingError).import_path() -> string {
    return e.path
}

// An AmbiguousImportError indicates an import of a package found in multiple
// modules in the build list, or found in both the main module and its vendor
// directory.
export struct AmbiguousImportError {
    import_path_field: string,
    export dirs: [string],
    export modules: [module_val::Version],
}

export function (e: &AmbiguousImportError).import_path() -> string {
    return e.import_path_field
}

export function (e: &AmbiguousImportError).error() -> string {
    let mutable loc_type = "modules"
    if e.modules.length() == 0 {
        loc_type = "directories"
    }
    let mutable buf = strings::Builder {}
    fmt::fprintf(&buf, "ambiguous import: found package %s in multiple %s:", e.import_path_field, loc_type)
    for (i, dir) in e.dirs {
        buf.write_string("\n\t")
        if i < e.modules.length() {
            let m = e.modules[i]
            buf.write_string(m.path)
            if m.version != "" {
                fmt::fprintf(&buf, " %s", m.version)
            }
            fmt::fprintf(&buf, " (%s)", dir)
        } else {
            buf.write_string(dir)
        }
    }
    return buf.string()
}

// A DirectImportFromImplicitDependencyError indicates a package directly
// imported by a package or test in the main module that is satisfied by a
// dependency that is not explicit in the main module's go.mod file.
export struct DirectImportFromImplicitDependencyError {
    export importer_path: string,
    export imported_path: string,
    export module: module_val::Version,
}

export function (e: &DirectImportFromImplicitDependencyError).error() -> string {
    return fmt::sprintf("package %s imports %s from implicitly required module; to add missing requirements, run:\n\tgo get %s@%s", e.importer_path, e.imported_path, e.module.path, e.module.version)
}

export function (e: &DirectImportFromImplicitDependencyError).import_path() -> string {
    return e.importer_path
}

// ImportMissingSumError is reported in readonly mode when we need to check
// if a module contains a package, but we don't have a sum for its .zip file.
// We might need sums for multiple modules to verify the package is unique.
// TODO(#43653): consolidate multiple errors of this type into a single error
// that suggests a 'go get' command for root packages that transitively import
// packages from modules with missing sums. load.CheckPackageErrors would be
// a good place to consolidate errors, but we'll need to attach the import
// stack here.
export struct ImportMissingSumError {
    import_path_field: string,
    found: boolean,
    mods: [module_val::Version],
    importer: string,
    importer_version: string,
    importer_is_test: boolean,
}

export function (e: &ImportMissingSumError).error() -> string {
    let mutable import_paren: string = ""
    if e.importer != "" {
        import_paren = fmt::sprintf(" (imported by %s)", e.importer)
    }
    let mutable message: string = ""
    if e.found {
        message = fmt::sprintf("missing go.sum entry needed to verify package %s%s is provided by exactly one module", e.import_path_field, import_paren)
    } else {
        message = fmt::sprintf("missing go.sum entry for module providing package %s%s", e.import_path_field, import_paren)
    }
    let mutable hint: string = ""
    if e.importer == "" {
        if e.mods.length() > 0 {
            let mutable args = ([string])::with_length(e.mods.length())
            for (i, mod) in e.mods {
                args[i] = mod.path
            }
            hint = fmt::sprintf("; to add:\n\tgo mod download %s", strings::join(args, " "))
        }
    } else {
        let mutable t_flag = ""
        if e.importer_is_test {
            t_flag = " -t"
        }
        let mutable version = ""
        if e.importer_version != "" {
            version = "@" + e.importer_version
        }
        hint = fmt::sprintf("; to add:\n\tgo get%s %s%s", t_flag, e.importer, version)
    }
    return message + hint
}

export function (e: &ImportMissingSumError).import_path() -> string {
    return e.import_path_field
}

struct InvalidImportError {
    import_path_field: string,
    err: Error,
}

export function (e: &InvalidImportError).import_path() -> string {
    return e.import_path_field
}

export function (e: &InvalidImportError).error() -> string {
    return e.err.error()
}

export function (e: &InvalidImportError).unwrap() -> Error {
    return e.err
}

// import_from_modules finds the module and directory in the dependency graph of
// rs containing the package with the given import path. If mg is nil,
// importFromModules attempts to locate the module using only the main module
// and the roots of rs before it loads the full graph.
// The answer must be unique: importFromModules returns an error if multiple
// modules are observed to provide the same package.
// importFromModules can return a module with an empty m.Path, for packages in
// the standard library.
// importFromModules can return an empty directory string, for fake packages
// like "C" and "unsafe".
// If the package is not present in any module selected from the requirement
// graph, importFromModules returns an *ImportMissingError.
// If the package is present in exactly one module, importFromModules will
// return the module, its root directory, and a list of other modules that
// lexically could have provided the package but did not.
// If skipModFile is true, the go.mod file for the package is not loaded. This
// allows 'go mod tidy' to preserve a minor checksum-preservation bug
// (https://go.dev/issue/56222) for modules with 'go' versions between 1.17 and
// 1.20, preventing unnecessary go.sum churn and network access in those
// modules.
function import_from_modules(mutable ld: &Loader, ctx: context::Context, path: string, mutable rs: &Requirements, mutable mg: &ModuleGraph, skip_mod_file: boolean) -> (module_val::Version, string, string, [module_val::Version], Error) {
    let mutable modroot: string = ""
    let mutable err: Error = nil
    let invalidf = function(format: string, args: [any]...) -> (module_val::Version, string, string, [module_val::Version], Error) {
        return (module_val::Version {}, "", "", nil, &InvalidImportError { import_path_field: path, err: fmt::errorf(format, args...) })
    }
    if strings::contains(path, "@") {
        return invalidf("import path %q should not have @version", path)
    }
    if build::is_local_import(path) {
        return invalidf("%q is relative, but relative import paths are not supported in module mode", path)
    }
    if filepath::is_abs(path) {
        return invalidf("%q is not a package path; see 'go help packages'", path)
    }
    if search::is_meta_package(path) {
        return invalidf("%q is not an importable package; see 'go help packages'", path)
    }
    if path == "C" {
        return (module_val::Version {}, "", "", nil, nil)
    }
    {
        let err = module_val::check_import_path(path)
        if err != nil {
            return (module_val::Version {}, "", "", nil, &InvalidImportError { import_path_field: path, err: err })
        }
    }
    let mutable dirs: [string] = nil
    let mutable roots: [string] = nil
    let mutable mods: [module_val::Version] = nil
    let path_is_std = search::is_standard_import_path(path)
    if path_is_std and modindex::is_standard_package(cfg::goroot, cfg::build_context.compiler, path) {
        for main_module in ld.main_modules.versions() {
            if ld.main_modules.in_goroot_src(main_module) {
                {
                    let (dir, ok, err) = dir_in_module(path, ld.main_modules.path_prefix(main_module), ld.main_modules.mod_root(main_module), true)
                    if err != nil {
                        return (module_val::Version {}, ld.main_modules.mod_root(main_module), dir, nil, err)
                    } else if ok {
                        return (main_module, ld.main_modules.mod_root(main_module), dir, nil, nil)
                    }
                }
            }
        }
        let dir = filepath::join(cfg::goroo_tsrc, path)
        modroot = cfg::goroo_tsrc
        if str::has_path_prefix(path, "cmd") {
            modroot = filepath::join(cfg::goroo_tsrc, "cmd")
        }
        dirs = dirs.appending(dir)
        roots = roots.appending(modroot)
        mods = mods.appending(module_val::Version {})
    }
    if cfg::build_mod == "vendor" {
        let mutable main_err: Error = nil
        for main_module in ld.main_modules.versions() {
            let mod_root = ld.main_modules.mod_root(main_module)
            if mod_root != "" {
                let (dir, main_ok, err) = dir_in_module(path, ld.main_modules.path_prefix(main_module), mod_root, true)
                if main_err == nil {
                    main_err = err
                }
                if main_ok {
                    mods = mods.appending(main_module)
                    dirs = dirs.appending(dir)
                    roots = roots.appending(mod_root)
                }
            }
        }
        if ld.has_mod_root() {
            let vendor_dir_1 = vendor_dir(ld)
            let (dir, in_vendor_dir, _) = dir_in_module(path, "", vendor_dir_1, false)
            if in_vendor_dir {
                read_vendor_list(vendor_dir_1)
                let (_, ok) = vendor_pkg_module[path]
                if ok or gover::compare(ld.main_modules.go_version(ld), gover::EXPLICIT_MODULES_TXT_IMPORT_VERSION) < 0 {
                    mods = mods.appending(vendor_pkg_module[path])
                    dirs = dirs.appending(dir)
                    roots = roots.appending(vendor_dir_1)
                } else {
                    let mutable sub_command = "mod"
                    if ld.in_workspace_mode() {
                        sub_command = "work"
                    }
                    fmt::fprintf(os::stderr, "go: ignoring package %s which exists in the vendor directory but is missing from vendor/modules.txt. To sync the vendor directory run go %s vendor.\n", path, sub_command)
                }
            }
        }
        if dirs.length() > 1 {
            return (module_val::Version {}, "", "", nil, &AmbiguousImportError { import_path_field: path, dirs: dirs })
        }
        if main_err != nil {
            return (module_val::Version {}, "", "", nil, main_err)
        }
        if mods.length() == 0 {
            return (module_val::Version {}, "", "", nil, &ImportMissingError { path: path, mod_containing_cwd: ld.main_modules.mod_containing_cwd(), allow_missing_module_imports: ld.allow_missing_module_imports_field })
        }
        return (mods[0], roots[0], dirs[0], nil, nil)
    }
    loop {
        let mutable sum_err_mods: [module_val::Version] = nil
        let mutable alt_mods: [module_val::Version] = nil
        {
            let mutable prefix = path
            while prefix != "." {
                if gover::is_toolchain(prefix) {
                    prefix = pathpkg::dir(prefix)
                    continue
                }
                let mutable v: string = ""
                let mutable ok: boolean = false
                if mg == nil {
                    (v, ok) = rs.root_selected(ld, prefix)
                } else {
                    (v, ok) = (mg.selected(prefix), true)
                }
                if not ok or v == "none" {
                    prefix = pathpkg::dir(prefix)
                    continue
                }
                let m = module_val::Version { path: prefix, version: v }
                let (root, is_local, err) = fetch(ld, ctx, m)
                if err != nil {
                    {
                        let (_, ok) = errors::as_type<&SumMissingError>(err)
                        if ok {
                            sum_err_mods = sum_err_mods.appending(m)
                            prefix = pathpkg::dir(prefix)
                            continue
                        }
                    }
                    return (module_val::Version {}, "", "", nil, err)
                }
                {
                    let (dir, ok, err) = dir_in_module(path, m.path, root, is_local)
                    if err != nil {
                        return (module_val::Version {}, "", "", nil, err)
                    } else if ok {
                        mods = mods.appending(m)
                        roots = roots.appending(root)
                        dirs = dirs.appending(dir)
                    } else {
                        alt_mods = alt_mods.appending(m)
                    }
                }
                prefix = pathpkg::dir(prefix)
            }
        }
        if mods.length() > 1 {
            {
                let mutable i = 0
                while i < mods.length() / 2 {
                    let j = mods.length() - 1 - i
                    (mods[i], mods[j]) = (mods[j], mods[i])
                    (roots[i], roots[j]) = (roots[j], roots[i])
                    (dirs[i], dirs[j]) = (dirs[j], dirs[i])
                    i += 1
                }
            }
            return (module_val::Version {}, "", "", nil, &AmbiguousImportError { import_path_field: path, dirs: dirs, modules: mods })
        }
        if sum_err_mods.length() > 0 {
            {
                let mutable i = 0
                while i < sum_err_mods.length() / 2 {
                    let j = sum_err_mods.length() - 1 - i
                    (sum_err_mods[i], sum_err_mods[j]) = (sum_err_mods[j], sum_err_mods[i])
                    i += 1
                }
            }
            return (module_val::Version {}, "", "", nil, &ImportMissingSumError { import_path_field: path, mods: sum_err_mods, found: mods.length() > 0 })
        }
        if mods.length() == 1 {
            if not skip_mod_file and cfg::build_mod != "vendor" and mods[0].path != "" and not ld.main_modules.contains(mods[0].path) {
                {
                    let (_, err) = go_mod_summary(ld, mods[0])
                    if err != nil {
                        return (module_val::Version {}, "", "", nil, err)
                    }
                }
            }
            return (mods[0], roots[0], dirs[0], alt_mods, nil)
        }
        if mg != nil {
            let mutable query_err: Error = nil
            if not ld.has_mod_root() {
                query_err = new_no_main_modules_error(ld)
            }
            return (module_val::Version {}, "", "", nil, &ImportMissingError {
                path: path,
                query_err: query_err,
                is_std: path_is_std,
                mod_containing_cwd: ld.main_modules.mod_containing_cwd(),
                allow_missing_module_imports: ld.allow_missing_module_imports_field,
            })
        }
        (mg, err) = rs.graph(ld, ctx)
        if err != nil {
            return (module_val::Version {}, "", "", nil, err)
        }
    }
}

// query_import attempts to locate a module that can be added to the current
// build list to provide the package with the given import path.
// Unlike QueryPattern, queryImport prefers to add a replaced version of a
// module *before* checking the proxies for a version to add.
function query_import(mutable ld: &Loader, ctx: context::Context, path: string, mutable rs: &Requirements) -> (module_val::Version, Error) {
    let mutable mods: [module_val::Version] = nil
    if ld.main_modules != nil {
        for (mp, mv) in ld.main_modules.highest_replaced() {
            if not maybe_in_module(path, mp) {
                continue
            }
            if mv == "" {
                {
                    let (_, path_major, ok) = module_val::split_path_version(mp)
                    if ok and path_major.length() > 0 {
                        mv = module_val::zero_pseudo_version(path_major[1..])
                    } else {
                        mv = module_val::zero_pseudo_version("v0")
                    }
                }
            }
            let (mutable mg, err) = rs.graph(ld, ctx)
            if err != nil {
                return (module_val::Version {}, err)
            }
            if gover::mod_compare(mp, mg.selected(mp), mv) >= 0 {
                continue
            }
            mods = mods.appending(module_val::Version { path: mp, version: mv })
        }
    }
    sort::slice(mods, function(i: integer, j: integer) -> boolean {
        return mods[i].path.length() > mods[j].path.length()
    })
    for m in mods {
        let (root, is_local, err) = fetch(ld, ctx, m)
        if err != nil {
            {
                let (_, ok) = errors::as_type<&SumMissingError>(err)
                if ok {
                    return (module_val::Version {}, &ImportMissingSumError { import_path_field: path })
                }
            }
            return (module_val::Version {}, err)
        }
        {
            let (_, ok, err) = dir_in_module(path, m.path, root, is_local)
            if err != nil {
                return (m, err)
            } else if ok {
                if cfg::build_mod == "readonly" {
                    return (module_val::Version {}, &ImportMissingError {
                        path: path,
                        replaced: m,
                        mod_containing_cwd: ld.main_modules.mod_containing_cwd(),
                        allow_missing_module_imports: ld.allow_missing_module_imports_field,
                    })
                }
                return (m, nil)
            }
        }
    }
    if mods.length() > 0 and module_val::check_path(path) != nil {
        let replacement_1 = replacement(ld, mods[0])
        return (module_val::Version {}, &PackageNotInModuleError { mod: mods[0], query: "latest", pattern: path, replacement: replacement_1 })
    }
    if search::is_standard_import_path(path) {
        return (module_val::Version {}, &ImportMissingError {
            path: path,
            is_std: true,
            mod_containing_cwd: ld.main_modules.mod_containing_cwd(),
            allow_missing_module_imports: ld.allow_missing_module_imports_field,
        })
    }
    if (cfg::build_mod == "readonly" or cfg::build_mod == "vendor") and not ld.allow_missing_module_imports_field {
        let mutable query_err: Error = nil
        if cfg::build_mod_explicit {
            query_err = fmt::errorf("import lookup disabled by -mod=%s", cfg::build_mod)
        } else if cfg::build_mod_reason != "" {
            query_err = fmt::errorf("import lookup disabled by -mod=%s\n\t(%s)", cfg::build_mod, cfg::build_mod_reason)
        }
        return (module_val::Version {}, &ImportMissingError {
            path: path,
            query_err: query_err,
            mod_containing_cwd: ld.main_modules.mod_containing_cwd(),
            allow_missing_module_imports: ld.allow_missing_module_imports_field,
        })
    }
    fmt::fprintf(os::stderr, "go: finding module for package %s\n", path)
    let (mutable mg, mutable err) = rs.graph(ld, ctx)
    if err != nil {
        return (module_val::Version {}, err)
    }
    let mutable candidates: [QueryResult] = nil
    (candidates, err) = query_packages(ld, ctx, path, "latest", mg.selected, ld.check_allowed)
    if err != nil {
        if errors::is(err, fs::err_not_exist) {
            return (module_val::Version {}, &ImportMissingError {
                path: path,
                query_err: err,
                mod_containing_cwd: ld.main_modules.mod_containing_cwd(),
                allow_missing_module_imports: ld.allow_missing_module_imports_field,
            })
        } else {
            return (module_val::Version {}, err)
        }
    }
    let mutable candidate0_missing_version = ""
    for (i, c) in candidates {
        {
            let v = mg.selected(c.mod.path)
            if gover::mod_compare(c.mod.path, v, c.mod.version) > 0 {
                if i == 0 {
                    candidate0_missing_version = v
                }
                continue
            }
        }
        return (c.mod, nil)
    }
    return (module_val::Version {}, &ImportMissingError {
        path: path,
        module: candidates[0].mod,
        new_missing_version: candidate0_missing_version,
        mod_containing_cwd: ld.main_modules.mod_containing_cwd(),
        allow_missing_module_imports: ld.allow_missing_module_imports_field,
    })
}

// maybe_in_module reports whether, syntactically,
// a package with the given import path could be supplied
// by a module with the given module path (mpath).
function maybe_in_module(path: string, mpath: string) -> boolean {
    return mpath == path or (path.length() > mpath.length() and path[mpath.length()] == '/' and path[..<mpath.length()] == mpath)
}

let mutable have_go_mod_cache: par::Cache<string, boolean>

let mutable have_go_files_cache: par::ErrCache<string, boolean>

// pkg_is_in_local_module reports whether the directory of the package with
// the given pkgpath, exists in the module with the given modpath
// at the given modroot, and contains go source files.
export function pkg_is_in_local_module(pkgpath: string, modpath: string, modroot: string) -> boolean {
    const IS_LOCAL = true
    let (_, have_go_files, err) = dir_in_module(pkgpath, modpath, modroot, IS_LOCAL)
    return err == nil and have_go_files
}

// dir_in_module locates the directory that would hold the package named by the given path,
// if it were in the module with module path mpath and root mdir.
// If path is syntactically not within mpath,
// or if mdir is a local file tree (isLocal == true) and the directory
// that would hold path is in a sub-module (covered by a go.mod below mdir),
// dirInModule returns "", false, nil.
// Otherwise, dirInModule returns the name of the directory where
// Go source files would be expected, along with a boolean indicating
// whether there are in fact Go source files in that directory.
// A non-nil error indicates that the existence of the directory and/or
// source files could not be determined, for example due to a permission error.
// TODO(matloob): Could we use the modindex to check packages in indexed modules?
function dir_in_module(path: string, mpath: string, mdir: string, is_local: boolean) -> (string, boolean, Error) {
    let mutable dir: string = ""
    let mutable have_go_files: boolean = false
    let mutable err: Error = nil
    if path == mpath {
        dir = mdir
    } else if mpath == "" {
        dir = filepath::join(mdir, path)
    } else if path.length() > mpath.length() and path[mpath.length()] == '/' and path[..<mpath.length()] == mpath {
        dir = filepath::join(mdir, path[mpath.length() + 1..])
    } else {
        return ("", false, nil)
    }
    if is_local {
        {
            let mutable d = dir
            while d != mdir and d.length() > mdir.length() {
                let have_go_mod = have_go_mod_cache.do(d, function() -> boolean {
                    let (fi, err) = fsys::stat(filepath::join(d, "go.mod"))
                    return err == nil and not fi.is_dir()
                })
                if have_go_mod {
                    return ("", false, nil)
                }
                let parent = filepath::dir(d)
                if parent == d {
                    break
                }
                d = parent
            }
        }
    }
    (have_go_files, err) = have_go_files_cache.do(dir, function() -> (boolean, Error) {
        {
            let (mutable ip, err) = modindex::get_package(mdir, dir)
            if err == nil {
                return ip.is_go_dir()
            } else if not errors::is(err, modindex::err_not_indexed) {
                return (false, err)
            }
        }
        return fsys::is_go_dir(dir)
    })
    return (dir, have_go_files, err)
}

// fetch downloads the given module (or its replacement)
// and returns its location.
// The isLocal return value reports whether the replacement,
// if any, is local to the filesystem.
function fetch(mutable ld: &Loader, ctx: context::Context, mutable mod: module_val::Version) -> (string, boolean, Error) {
    let mutable dir: string = ""
    let mutable err: Error = nil
    {
        let mod_root = ld.main_modules.mod_root(mod)
        if mod_root != "" {
            return (mod_root, true, nil)
        }
    }
    {
        let r = replacement(ld, mod)
        if r.path != "" {
            if r.version == "" {
                dir = r.path
                if not filepath::is_abs(dir) {
                    dir = filepath::join(replace_relative_to(ld), dir)
                }
                {
                    let (_, mutable err) = fsys::stat(dir)
                    if err != nil {
                        if os::is_not_exist(err) {
                            err = fmt::errorf("replacement directory %s does not exist", r.path)
                        } else {
                            err = fmt::errorf("replacement directory %s: %w", r.path, err)
                        }
                        return (dir, true, module_val::version_error(mod, err))
                    }
                }
                return (dir, true, nil)
            }
            mod = r
        }
    }
    if must_have_sums(ld) and not modfetch::have_sum(ld.fetcher(), mod) {
        return ("", false, module_val::version_error(mod, &SumMissingError {}))
    }
    (dir, err) = ld.fetcher().download(ctx, mod)
    return (dir, false, err)
}

// must_have_sums reports whether we require that all checksums
// needed to load or build packages are already present in the go.sum file.
function must_have_sums(mutable ld: &Loader) -> boolean {
    return ld.has_mod_root() and cfg::build_mod == "readonly" and not ld.in_workspace_mode()
}

struct SumMissingError {
    suggestion: string,
}

export function (e: &SumMissingError).error() -> string {
    return "missing go.sum entry" + e.suggestion
}
