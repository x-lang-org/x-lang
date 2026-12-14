// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modload/load.go
module modload

import context
import errors
import fmt
import go.build
import internal.diff
import io.fs
import maps
import os
import path as pathpkg
import path.filepath
import runtime
import slices
import sort
import strings
import sync
import sync.atomic
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.fips140
import cmd.go.internal.fsys
import cmd.go.internal.gover
import cmd.go.internal.imports
import cmd.go.internal.modfetch
import cmd.go.internal.modindex
import cmd.go.internal.mvs
import cmd.go.internal.search
import cmd.go.internal.str
import cmd.internal.par
import "golang.org/x/mod/module" as module_val

// PackageOpts control the behavior of the LoadPackages function.
export struct PackageOpts {
    export tidy_go_version: string,
    export tags: {string: boolean},
    export tidy: boolean,
    export tidy_diff: boolean,
    export tidy_compatible_version: string,
    export vendor_modules_in_goroot_src: boolean,
    export resolve_missing_imports: boolean,
    export assume_roots_imported: boolean,
    export allow_package: (context::Context, string, module_val::Version) -> Error,
    export load_tests: boolean,
    export use_vendor_all: boolean,
    export allow_errors: boolean,
    export silence_package_errors: boolean,
    export silence_missing_std_imports: boolean,
    export silence_no_go_errors: boolean,
    export silence_unmatched_warnings: boolean,
    export main_module: module_val::Version,
    export switcher: gover::Switcher,
}

// load_packages identifies the set of packages matching the given patterns and
// loads the packages in the import graph rooted at that set.
export function load_packages(mutable ld: &Loader, ctx: context::Context, mutable opts: PackageOpts, mutable patterns: [string]...) -> ([&search::Match], [string]) {
    let mutable matches: [&search::Match] = nil
    let mutable loaded_packages: [string] = nil
    if opts.tags == nil {
        opts.tags = imports::tags()
    }
    patterns = search::clean_patterns(patterns)
    matches = ([&search::Match])::with_capacity(patterns.length())
    let mutable all_pattern_is_root = false
    for pattern in patterns {
        matches = matches.appending(search::new_match(pattern))
        if pattern == "all" {
            all_pattern_is_root = true
        }
    }
    let update_matches = function(mutable rs: &Requirements, mutable pld: &PackageLoader) {
        for m in matches {
            when {
                m.is_local() => {
                    if m.dirs == nil {
                        let mutable match_mod_roots = ld.mod_roots
                        if opts.main_module != module_val::Version {} {
                            match_mod_roots = [ld.main_modules.mod_root(opts.main_module)]
                        }
                        match_local_dirs(ld, ctx, match_mod_roots, m, rs)
                    }
                    m.pkgs = m.pkgs[..<0]
                    for dir in m.dirs {
                        let (pkg, err) = resolve_local_package(ld, ctx, dir, rs)
                        if err != nil {
                            if not m.is_literal() and (err == err_pkg_is_builtin or err == err_pkg_is_goroot_src) {
                                continue
                            }
                            if not ld.has_mod_root() {
                                die(ld)
                            }
                            if pld != nil {
                                m.add_error(err)
                            }
                            continue
                        }
                        m.pkgs = m.pkgs.appending(pkg)
                    }
                }
                m.is_literal() => {
                    m.pkgs = [m.pattern()]
                }
                strings::contains(m.pattern(), "...") => {
                    m.errs = m.errs[..<0]
                    let (mutable mg, err) = rs.graph(ld, ctx)
                    if err != nil {
                        m.errs = m.errs.appending(err)
                    }
                    match_packages(ld, ctx, m, opts.tags, INCLUDE_STD, mg.build_list())
                }
                m.pattern() == "work" => {
                    let mutable match_modules = ld.main_modules.versions()
                    if opts.main_module != module_val::Version {} {
                        match_modules = [opts.main_module]
                    }
                    match_packages(ld, ctx, m, opts.tags, OMIT_STD, match_modules)
                }
                m.pattern() == "all" => {
                    if pld == nil {
                        m.errs = m.errs[..<0]
                        let mutable match_modules = ld.main_modules.versions()
                        if opts.main_module != module_val::Version {} {
                            match_modules = [opts.main_module]
                        }
                        match_packages(ld, ctx, m, opts.tags, OMIT_STD, match_modules)
                        for tool in ld.main_modules.tools().keys() {
                            m.pkgs = m.pkgs.appending(tool)
                        }
                    } else {
                        m.pkgs = pld.compute_pattern_all()
                    }
                }
                m.pattern() == "std" or m.pattern() == "cmd" => {
                    if m.pkgs == nil {
                        m.match_packages()
                    }
                }
                m.pattern() == "tool" => {
                    for tool in ld.main_modules.tools().keys() {
                        m.pkgs = m.pkgs.appending(tool)
                    }
                }
                _ => {
                    panic(fmt::sprintf("internal error: modload missing case for pattern %s", m.pattern()))
                }
            }
        }
    }
    let (initial_rs, err) = load_mod_file_inner(ld, ctx, &opts)
    if err != nil {
        base::fatal(err)
    }
    let mutable pld = load_from_roots(ld, ctx, LoaderParams {
        package_opts: opts,
        requirements: initial_rs,
        all_pattern_is_root: all_pattern_is_root,
        list_roots: function(rs: &Requirements) -> [string] {
            let mutable roots: [string] = nil
            update_matches(rs, nil)
            for m in matches {
                roots = roots.extend(m.pkgs)
            }
            return roots
        },
    })
    update_matches(pld.loader_params.requirements, pld)
    if not pld.loader_params.package_opts.silence_package_errors {
        for match in matches {
            for err in match.errs {
                pld.error(err)
            }
        }
    }
    pld.exit_if_errors(ctx)
    if not opts.silence_unmatched_warnings {
        search::warn_unmatched(matches)
    }
    if opts.tidy {
        if cfg::build_v {
            let (mutable mg, _) = pld.loader_params.requirements.graph(ld, ctx)
            for m in initial_rs.root_modules {
                let mutable unused: boolean = false
                if pld.loader_params.requirements.pruning == UNPRUNED {
                    unused = mg.selected(m.path) == "none"
                } else {
                    let (_, ok) = pld.loader_params.requirements.root_selected(ld, m.path)
                    unused = not ok
                }
                if unused {
                    fmt::fprintf(os::stderr, "unused %s\n", m.path)
                }
            }
        }
        let mutable keep = keep_sums(ld, ctx, pld, pld.loader_params.requirements, LOADED_ZIP_SUMS_ONLY)
        let mutable compat_version = pld.loader_params.package_opts.tidy_compatible_version
        let go_version = pld.loader_params.requirements.go_version(ld)
        if compat_version == "" {
            if gover::compare(go_version, gover::GO_STRICT_VERSION) < 0 {
                compat_version = gover::prev(go_version)
            } else {
                compat_version = go_version
            }
        }
        if gover::compare(compat_version, go_version) > 0 {
            compat_version = go_version
        }
        {
            let compat_pruning = pruning_for_go_version(compat_version)
            if compat_pruning != pld.loader_params.requirements.pruning {
                let compat_rs = new_requirements(ld, compat_pruning, pld.loader_params.requirements.root_modules, pld.loader_params.requirements.direct)
                pld.check_tidy_compatibility(ld, ctx, compat_rs, compat_version)
                for m in keep_sums(ld, ctx, pld, compat_rs, LOADED_ZIP_SUMS_ONLY).keys() {
                    keep[m] = true
                }
            }
        }
        if opts.tidy_diff {
            cfg::build_mod = "readonly"
            ld.pkg_loader = pld
            ld.requirements = ld.pkg_loader.loader_params.requirements
            let (current_go_mod, updated_go_mod, _, err) = update_go_mod_from_reqs(ld, ctx, WriteOpts {})
            if err != nil {
                base::fatal(err)
            }
            let go_mod_diff = diff::diff("current/go.mod", current_go_mod, "tidy/go.mod", updated_go_mod)
            ld.fetcher().trim_go_sum(keep)
            if gover::compare(compat_version, "1.16") > 0 {
                keep = keep_sums(ld, ctx, ld.pkg_loader, ld.requirements, ADD_BUILD_LIST_ZIP_SUMS)
            }
            let (current_go_sum, tidy_go_sum) = ld.fetcher_field.tidy_go_sum(keep)
            let go_sum_diff = diff::diff("current/go.sum", current_go_sum, "tidy/go.sum", tidy_go_sum)
            if go_mod_diff.length() > 0 {
                fmt::println(go_mod_diff as string)
                base::set_exit_status(1)
            }
            if go_sum_diff.length() > 0 {
                fmt::println(go_sum_diff as string)
                base::set_exit_status(1)
            }
            base::exit()
        }
        if not explicit_write_go_mod {
            ld.fetcher().trim_go_sum(keep)
            {
                let err = ld.fetcher().write_go_sum(ctx, keep, must_have_complete_requirements(ld))
                if err != nil {
                    base::fatal(err)
                }
            }
        }
    }
    if opts.tidy_diff and not opts.tidy {
        panic("TidyDiff is set but Tidy is not.")
    }
    ld.pkg_loader = pld
    ld.requirements = ld.pkg_loader.loader_params.requirements
    for pkg in pld.pkgs {
        if not pkg.is_test() {
            loaded_packages = loaded_packages.appending(pkg.path)
        }
    }
    sort::strings(loaded_packages)
    if not explicit_write_go_mod and opts.resolve_missing_imports {
        {
            let err = commit_requirements(ld, ctx, WriteOpts {})
            if err != nil {
                base::fatal(err)
            }
        }
    }
    return (matches, loaded_packages)
}

// match_local_dirs is like m.MatchDirs, but tries to avoid scanning directories
// outside of the standard library and active modules.
function match_local_dirs(mutable ld: &Loader, ctx: context::Context, mod_roots: [string], mutable m: &search::Match, rs: &Requirements) {
    if not m.is_local() {
        panic(fmt::sprintf("internal error: resolveLocalDirs on non-local pattern %s", m.pattern()))
    }
    {
        let i = strings::index(m.pattern(), "...")
        if i >= 0 {
            let dir = filepath::dir(filepath::clean(m.pattern()[..<i + 3]))
            let mutable abs_dir = dir
            if not filepath::is_abs(dir) {
                abs_dir = filepath::join(base::cwd(), dir)
            }
            let mod_root = find_module_root(abs_dir)
            if not slices::contains(mod_roots, mod_root) and search::in_dir(abs_dir, cfg::goroo_tsrc) == "" and path_in_module_cache(ld, ctx, abs_dir, rs) == "" {
                m.dirs = []
                let mutable scope = "main module or its selected dependencies"
                if ld.in_workspace_mode() {
                    scope = "modules listed in go.work or their selected dependencies"
                }
                m.add_error(fmt::errorf("directory prefix %s does not contain %s", base::short_path(abs_dir), scope))
                return
            }
        }
    }
    m.match_dirs(mod_roots)
}

// resolve_local_package resolves a filesystem path to a package path.
function resolve_local_package(mutable ld: &Loader, ctx: context::Context, dir: string, rs: &Requirements) -> (string, Error) {
    let mutable abs_dir: string = ""
    if filepath::is_abs(dir) {
        abs_dir = filepath::clean(dir)
    } else {
        abs_dir = filepath::join(base::cwd(), dir)
    }
    let (bp, err) = cfg::build_context.import_dir(abs_dir, 0)
    if err != nil and (bp == nil or bp.ignored_go_files.length() == 0) {
        {
            let (_, err) = fsys::stat(abs_dir)
            if err != nil {
                if os::is_not_exist(err) {
                    return ("", &fs::PathError { op: "stat", path: abs_dir, err: err_directory_not_found })
                }
                return ("", err)
            }
        }
        {
            let (_, no_go) = try_as<&build::NoGoError>(err)
            if no_go {
                return ("", err)
            }
        }
    }
    for mod in ld.main_modules.versions() {
        let mod_root = ld.main_modules.mod_root(mod)
        if mod_root != "" and abs_dir == mod_root {
            if abs_dir == cfg::goroo_tsrc {
                return ("", err_pkg_is_goroot_src)
            }
            return (ld.main_modules.path_prefix(mod), nil)
        }
    }
    let mutable pkg_not_found_err: Error = nil
    let mutable pkg_not_found_longest_prefix = ""
    for main_module in ld.main_modules.versions() {
        let mod_root = ld.main_modules.mod_root(main_module)
        if mod_root != "" and str::has_file_path_prefix(abs_dir, mod_root) and not strings::contains(abs_dir[mod_root.length()..], "@") {
            let suffix = filepath::to_slash(str::trim_file_path_prefix(abs_dir, mod_root))
            {
                let (pkg, found) = strings::cut_prefix(suffix, "vendor/")
                if found {
                    if cfg::build_mod != "vendor" {
                        return ("", fmt::errorf("without -mod=vendor, directory %s has no package path", abs_dir))
                    }
                    read_vendor_list(vendor_dir(ld))
                    {
                        let (_, ok) = vendor_pkg_module[pkg]
                        if not ok {
                            return ("", fmt::errorf("directory %s is not a package listed in vendor/modules.txt", abs_dir))
                        }
                    }
                    return (pkg, nil)
                }
            }
            let main_module_prefix = ld.main_modules.path_prefix(main_module)
            if main_module_prefix == "" {
                let pkg = suffix
                if pkg == "builtin" {
                    return ("", err_pkg_is_builtin)
                }
                return (pkg, nil)
            }
            let pkg = pathpkg::join(main_module_prefix, suffix)
            {
                let (_, ok, err) = dir_in_module(pkg, main_module_prefix, mod_root, true)
                if err != nil {
                    return ("", err)
                } else if not ok {
                    if main_module_prefix.length() > pkg_not_found_longest_prefix.length() {
                        pkg_not_found_longest_prefix = main_module_prefix
                        pkg_not_found_err = &PackageNotInModuleError { main_modules: [main_module], pattern: pkg }
                    }
                    continue
                }
            }
            return (pkg, nil)
        }
    }
    if pkg_not_found_err != nil {
        return ("", pkg_not_found_err)
    }
    {
        let sub = search::in_dir(abs_dir, cfg::goroo_tsrc)
        if sub != "" and sub != "." and not strings::contains(sub, "@") {
            let pkg = filepath::to_slash(sub)
            if pkg == "builtin" {
                return ("", err_pkg_is_builtin)
            }
            return (pkg, nil)
        }
    }
    let pkg = path_in_module_cache(ld, ctx, abs_dir, rs)
    if pkg == "" {
        let mutable dirstr = fmt::sprintf("directory %s", base::short_path(abs_dir))
        if dirstr == "directory ." {
            dirstr = "current directory"
        }
        if ld.in_workspace_mode() {
            {
                let mr = find_module_root(abs_dir)
                if mr != "" {
                    return ("", fmt::errorf("%s is contained in a module that is not one of the workspace modules listed in go.work. You can add the module to the workspace using:\n\tgo work use %s", dirstr, base::short_path(mr)))
                }
            }
            return ("", fmt::errorf("%s outside modules listed in go.work or their selected dependencies", dirstr))
        }
        return ("", fmt::errorf("%s outside main module or its selected dependencies", dirstr))
    }
    return (pkg, nil)
}

let err_directory_not_found = errors::new("directory not found")

let err_pkg_is_goroot_src = errors::new("GOROOT/src is not an importable package")

let err_pkg_is_builtin = errors::new("\"builtin\" is a pseudo-package, not an importable package")

// path_in_module_cache returns the import path of the directory dir,
// if dir is in the module cache copy of a module in our build list.
function path_in_module_cache(ld: &Loader, ctx: context::Context, dir: string, mutable rs: &Requirements) -> string {
    let try_mod = function(m: module_val::Version) -> (string, boolean) {
        if gover::is_toolchain(m.path) {
            return ("", false)
        }
        let mutable root: string = ""
        let mutable err: Error = nil
        {
            let repl = replacement(ld, m)
            if repl.path != "" and repl.version == "" {
                root = repl.path
                if not filepath::is_abs(root) {
                    root = filepath::join(replace_relative_to(ld), root)
                }
            } else if repl.path != "" {
                (root, err) = modfetch::download_dir(ctx, repl)
            } else {
                (root, err) = modfetch::download_dir(ctx, m)
            }
        }
        if err != nil {
            return ("", false)
        }
        let mutable sub = search::in_dir(dir, root)
        if sub == "" {
            return ("", false)
        }
        sub = filepath::to_slash(sub)
        if strings::contains(sub, "/vendor/") or strings::has_prefix(sub, "vendor/") or strings::contains(sub, "@") {
            return ("", false)
        }
        return (pathpkg::join(m.path, filepath::to_slash(sub)), true)
    }
    if rs.pruning == PRUNED {
        for m in rs.root_modules {
            {
                let (v, _) = rs.root_selected(ld, m.path)
                if v != m.version {
                    continue
                }
            }
            {
                let (import_path, ok) = try_mod(m)
                if ok {
                    return import_path
                }
            }
        }
    }
    let (mutable mg, _) = rs.graph(ld, ctx)
    let mutable import_path: string = ""
    for m in mg.build_list() {
        let mutable found: boolean = false
        (import_path, found) = try_mod(m)
        if found {
            break
        }
    }
    return import_path
}

// import_from_files adds modules to the build list as needed
// to satisfy the imports in the named Go source files.
// Errors in missing dependencies are silenced.
// TODO(bcmills): Silencing errors seems off. Take a closer look at this and
// figure out what the error-reporting actually ought to be.
export function import_from_files(mutable ld: &Loader, ctx: context::Context, gofiles: [string]) {
    let rs = load_mod_file(ld, ctx)
    let tags = imports::tags()
    let (imports, test_imports, err) = imports::scan_files(gofiles, tags)
    if err != nil {
        base::fatal(err)
    }
    ld.pkg_loader = load_from_roots(ld, ctx, LoaderParams { package_opts: PackageOpts { tags: tags, resolve_missing_imports: true, silence_package_errors: true }, requirements: rs, list_roots: function(_: &Requirements) -> [string] {
        let mutable roots: [string] = nil
        roots = roots.extend(imports)
        roots = roots.extend(test_imports)
        return roots
    } })
    ld.requirements = ld.pkg_loader.loader_params.requirements
    if not explicit_write_go_mod {
        {
            let err = commit_requirements(ld, ctx, WriteOpts {})
            if err != nil {
                base::fatal(err)
            }
        }
    }
}

// MainModuleSet.dir_import_path returns the effective import path for dir,
// provided it is within a main module, or else returns ".".
export function (mutable mms: &MainModuleSet).dir_import_path(mutable ld: &Loader, ctx: context::Context, mutable dir: string) -> (string, module_val::Version) {
    if not ld.has_mod_root() {
        return (".", module_val::Version {})
    }
    load_mod_file(ld, ctx)
    if not filepath::is_abs(dir) {
        dir = filepath::join(base::cwd(), dir)
    } else {
        dir = filepath::clean(dir)
    }
    let mutable longest_prefix: string = ""
    let mutable longest_prefix_path: string = ""
    let mutable longest_prefix_version = module_val::Version {}
    for v in mms.versions() {
        let mod_root = mms.mod_root(v)
        if dir == mod_root {
            return (mms.path_prefix(v), v)
        }
        if str::has_file_path_prefix(dir, mod_root) {
            let path_prefix = ld.main_modules.path_prefix(v)
            if path_prefix > longest_prefix {
                longest_prefix = path_prefix
                longest_prefix_version = v
                let suffix = filepath::to_slash(str::trim_file_path_prefix(dir, mod_root))
                if strings::has_prefix(suffix, "vendor/") {
                    longest_prefix_path = suffix["vendor/".length()..]
                    continue
                }
                longest_prefix_path = pathpkg::join(mms.path_prefix(v), suffix)
            }
        }
    }
    if longest_prefix.length() > 0 {
        return (longest_prefix_path, longest_prefix_version)
    }
    return (".", module_val::Version {})
}

// Loader.package_module returns the module providing the package named by the import path.
export function (mutable ld: &Loader).package_module(path: string) -> module_val::Version {
    let (pkg, ok) = ld.pkg_loader.pkg_cache.get(path)
    if not ok {
        return module_val::Version {}
    }
    return pkg.mod
}

// lookup returns the source directory, import path, and any loading error for
// the package at path as imported from the package in parentDir.
// Lookup requires that one of the Load functions in this package has already
// been called.
export function lookup(mutable ld: &Loader, parent_path: string, parent_is_std: boolean, mutable path: string) -> (string, string, Error) {
    if path == "" {
        panic("Lookup called with empty package path")
    }
    if parent_is_std {
        path = ld.pkg_loader.std_vendor(ld, parent_path, path)
    }
    let (pkg, ok) = ld.pkg_loader.pkg_cache.get(path)
    if not ok {
        let dir = find_standard_import_path(path)
        if dir != "" {
            return (dir, path, nil)
        }
        return ("", "", err_missing)
    }
    return (pkg.dir, pkg.path, pkg.err)
}

// A packageLoader manages the process of loading information about
// the required packages for a particular build,
// checking that the packages are available in the module set,
// and updating the module set if needed.
struct PackageLoader {
    export loader_params: LoaderParams,
    all_closes_over_tests: boolean,
    skip_import_mod_files: boolean,
    work: &par::Queue,
    roots: [&LoadPkg],
    pkg_cache: &par::Cache<string, &LoadPkg>,
    pkgs: [&LoadPkg],
}

// LoaderParams configure the packages loaded by, and the properties reported
// by, a loader instance.
struct LoaderParams {
    export package_opts: PackageOpts,
    requirements: &Requirements,
    all_pattern_is_root: boolean,
    list_roots: (&Requirements) -> [string],
}

function (mutable pld: &PackageLoader).reset() {
    wait race {
        pld.work.idle().receive() => {
        }
        _ => {
            panic("loader.reset when not idle")
        }
    }
    pld.roots = nil
    pld.pkg_cache = &par::Cache<string, &LoadPkg> {}
    pld.pkgs = nil
}

// PackageLoader.error reports an error via either os.Stderr or base.Error,
// according to whether ld.AllowErrors is set.
function (pld: &PackageLoader).error(err: Error) {
    if pld.loader_params.package_opts.allow_errors {
        fmt::fprintf(os::stderr, "go: %v\n", err)
    } else if pld.loader_params.package_opts.switcher != nil {
        pld.loader_params.package_opts.switcher.error(err)
    } else {
        base::error_val(err)
    }
}

// PackageLoader.switch_if_errors switches toolchains if a switch is needed.
function (pld: &PackageLoader).switch_if_errors(ctx: context::Context) {
    if pld.loader_params.package_opts.switcher != nil {
        pld.loader_params.package_opts.switcher.switch(ctx)
    }
}

// PackageLoader.exit_if_errors switches toolchains if a switch is needed
// or else exits if any errors have been reported.
function (mutable pld: &PackageLoader).exit_if_errors(ctx: context::Context) {
    pld.switch_if_errors(ctx)
    base::exit_if_errors()
}

// PackageLoader.go_version reports the Go version that should be used for the loader's
// requirements: ld.TidyGoVersion if set, or ld.requirements.GoVersion()
// otherwise.
function (mutable pld: &PackageLoader).go_version(ld: &Loader) -> string {
    if pld.loader_params.package_opts.tidy_go_version != "" {
        return pld.loader_params.package_opts.tidy_go_version
    }
    return pld.loader_params.requirements.go_version(ld)
}

// A loadPkg records information about a single loaded package.
struct LoadPkg {
    path: string,
    test_of: &LoadPkg,
    flags: AtomicLoadPkgFlags,
    mod: module_val::Version,
    dir: string,
    err: Error,
    imports: [&LoadPkg],
    test_imports: [string],
    in_std: boolean,
    alt_mods: [module_val::Version],
    test_once: sync::Once,
    test: &LoadPkg,
    stack: &LoadPkg,
}

// LoadPkgFlags is a set of flags tracking metadata about a package.
type LoadPkgFlags = int8

// PKG_IN_ALL indicates that the package is in the "all" package pattern,
// regardless of whether we are loading the "all" package pattern.
// When the pkgInAll flag and pkgImportsLoaded flags are both set, the caller
// who set the last of those flags must propagate the pkgInAll marking to all
// of the imports of the marked package.
// A test is marked with pkgInAll if that test would promote the packages it
// imports to be in "all" (such as when the test is itself within the main
// module, or when ld.allClosesOverTests is true).
const PKG_IN_ALL: LoadPkgFlags = 1

// PKG_IS_ROOT indicates that the package matches one of the root package
// patterns requested by the caller.
// If LoadTests is set, then when pkgIsRoot and pkgImportsLoaded are both set,
// the caller who set the last of those flags must populate a test for the
// package (in the pkg.test field).
// If the "all" pattern is included as a root, then non-test packages in "all"
// are also roots (and must be marked pkgIsRoot).
const PKG_IS_ROOT: LoadPkgFlags = 2

// PKG_FROM_ROOT indicates that the package is in the transitive closure of
// imports starting at the roots. (Note that every package marked as pkgIsRoot
// is also trivially marked pkgFromRoot.)
const PKG_FROM_ROOT: LoadPkgFlags = 4

// PKG_IMPORTS_LOADED indicates that the imports and testImports fields of a
// loadPkg have been populated.
const PKG_IMPORTS_LOADED: LoadPkgFlags = 8

// LoadPkgFlags.has reports whether all of the flags in cond are set in f.
function (f: LoadPkgFlags).has(cond: LoadPkgFlags) -> boolean {
    return f & cond == cond
}

// An atomicLoadPkgFlags stores a loadPkgFlags for which individual flags can be
// added atomically.
struct AtomicLoadPkgFlags {
    bits: atomic::Int32,
}

// AtomicLoadPkgFlags.update sets the given flags in af (in addition to any flags already set).
// update returns the previous flag state so that the caller may determine which
// flags were newly-set.
function (mutable af: &AtomicLoadPkgFlags).update(flags: LoadPkgFlags) -> LoadPkgFlags {
    loop {
        let old = af.bits.load()
        let new = old | (flags as int32)
        if new == old or af.bits.compare_and_swap(old, new) {
            return old as LoadPkgFlags
        }
    }
}

// AtomicLoadPkgFlags.has reports whether all of the flags in cond are set in af.
function (mutable af: &AtomicLoadPkgFlags).has(cond: LoadPkgFlags) -> boolean {
    return (af.bits.load() as LoadPkgFlags) & cond == cond
}

// LoadPkg.is_test reports whether pkg is a test of another package.
function (pkg: &LoadPkg).is_test() -> boolean {
    return pkg.test_of != nil
}

// LoadPkg.from_external_module reports whether pkg was loaded from a module other than
// the main module.
function (pkg: &LoadPkg).from_external_module(mutable ld: &Loader) -> boolean {
    if pkg.mod.path == "" {
        return false
    }
    return not ld.main_modules.contains(pkg.mod.path)
}

let err_missing = errors::new("cannot find package")

// load_from_roots attempts to load the build graph needed to process a set of
// root packages and their dependencies.
// The set of root packages is returned by the params.listRoots function, and
// expanded to the full set of packages by tracing imports (and possibly tests)
// as needed.
function load_from_roots(mutable ld: &Loader, ctx: context::Context, params: LoaderParams) -> &PackageLoader {
    let mutable pld = &PackageLoader { loader_params: params, work: par::new_queue(runtime::gomaxprocs(0)) }
    if pld.loader_params.requirements.pruning == UNPRUNED {
        let mutable err: Error = nil
        (pld.loader_params.requirements, _, err) = expand_graph(ld, ctx, pld.loader_params.requirements)
        if err != nil {
            pld.error(err)
        }
    }
    pld.exit_if_errors(ctx)
    let update_go_version = function() {
        let go_version = pld.go_version(ld)
        if pld.loader_params.requirements.pruning != WORKSPACE {
            let mutable err: Error = nil
            (pld.loader_params.requirements, err) = convert_pruning(ld, ctx, pld.loader_params.requirements, pruning_for_go_version(go_version))
            if err != nil {
                pld.error(err)
                pld.exit_if_errors(ctx)
            }
        }
        pld.skip_import_mod_files = pld.loader_params.package_opts.tidy and gover::compare(go_version, gover::TIDY_GO_MOD_SUM_VERSION) < 0
        pld.all_closes_over_tests = gover::compare(go_version, gover::NARROW_ALL_VERSION) < 0 and not pld.loader_params.package_opts.use_vendor_all
    }
    loop {
        pld.reset()
        update_go_version()
        let root_pkgs = pld.loader_params.list_roots(pld.loader_params.requirements)
        if pld.loader_params.requirements.pruning == PRUNED and cfg::build_mod == "mod" {
            let changed_build_list = pld.preload_root_modules(ld, ctx, root_pkgs)
            if changed_build_list {
                continue
            }
        }
        let mutable in_roots = ({&LoadPkg: boolean})::new()
        for path in root_pkgs {
            let root = pld.pkg(ld, ctx, path, PKG_IS_ROOT)
            if not in_roots[root] {
                pld.roots = pld.roots.appending(root)
                in_roots[root] = true
            }
        }
        pld.work.idle().receive()
        pld.build_stacks()
        let (changed, mutable err) = pld.update_requirements(ld, ctx)
        if err != nil {
            pld.error(err)
            break
        }
        if changed {
            continue
        }
        if not pld.loader_params.package_opts.resolve_missing_imports or (not ld.has_mod_root() and not ld.allow_missing_module_imports_field) {
            break
        }
        let mutable mod_added_by: {module_val::Version: &LoadPkg} = nil
        (mod_added_by, err) = pld.resolve_missing_imports(ld, ctx)
        if err != nil {
            pld.error(err)
            break
        }
        if mod_added_by.length() == 0 {
            break
        }
        let mutable to_add = ([module_val::Version])::with_capacity(mod_added_by.length())
        for m in mod_added_by.keys() {
            to_add = to_add.appending(m)
        }
        gover::mod_sort(to_add)
        let no_pkgs: [&LoadPkg] = nil
        let direct = pld.loader_params.requirements.direct
        let mutable rs: &Requirements = nil
        (rs, err) = update_roots(ld, ctx, direct, pld.loader_params.requirements, no_pkgs, to_add, pld.loader_params.package_opts.assume_roots_imported)
        if err != nil {
            {
                let (mutable err, ok) = try_as<&mvs::BuildListError>(err)
                if ok {
                    {
                        let mutable pkg = mod_added_by[err.module()]
                        if pkg != nil {
                            pld.error(fmt::errorf("%s: %w", pkg.stack_text(), err.err))
                            break
                        }
                    }
                }
            }
            pld.error(err)
            break
        }
        if slices::equal(rs.root_modules, pld.loader_params.requirements.root_modules) {
            panic(fmt::sprintf("internal error: adding %v to module graph had no effect on root requirements (%v)", to_add, rs.root_modules))
        }
        pld.loader_params.requirements = rs
    }
    pld.exit_if_errors(ctx)
    if pld.loader_params.package_opts.tidy {
        let (mutable rs, err) = tidy_roots(ld, ctx, pld.loader_params.requirements, pld.pkgs)
        if err != nil {
            pld.error(err)
        } else {
            if pld.loader_params.package_opts.tidy_go_version != "" {
                let mutable tidy = override_roots(ld, ctx, rs, [module_val::Version { path: "go", version: pld.loader_params.package_opts.tidy_go_version }])
                let (mutable mg, err) = tidy.graph(ld, ctx)
                if err != nil {
                    pld.error(err)
                }
                {
                    let v = mg.selected("go")
                    if v == pld.loader_params.package_opts.tidy_go_version {
                        rs = tidy
                    } else {
                        let conflict = Conflict { path: mg.g.find_path(function(m: module_val::Version) -> boolean {
                            return m.path == "go" and m.version == v
                        })[1..], constraint: module_val::Version { path: "go", version: pld.loader_params.package_opts.tidy_go_version } }
                        let mutable msg = conflict.summary()
                        if cfg::build_v {
                            msg = conflict.string()
                        }
                        pld.error(errors::new(msg))
                    }
                }
            }
            if pld.loader_params.requirements.pruning == PRUNED {
                for m in rs.root_modules {
                    if m.path == "go" and pld.loader_params.package_opts.tidy_go_version != "" {
                        continue
                    }
                    {
                        let (v, ok) = pld.loader_params.requirements.root_selected(ld, m.path)
                        if not ok or v != m.version {
                            pld.error(fmt::errorf("internal error: a requirement on %v is needed but was not added during package loading (selected %s)", m, v))
                        }
                    }
                }
            }
            pld.loader_params.requirements = rs
        }
        pld.exit_if_errors(ctx)
    }
    for pkg in pld.pkgs {
        if pkg.err == nil {
            continue
        }
        {
            let (mutable sum_err, ok) = errors::as_type<&ImportMissingSumError>(pkg.err)
            if ok {
                {
                    let importer = pkg.stack
                    if importer != nil {
                        sum_err.importer = importer.path
                        sum_err.importer_version = importer.mod.version
                        sum_err.importer_is_test = importer.test_of != nil
                    }
                }
            }
        }
        {
            let (mutable std_err, ok) = errors::as_type<&ImportMissingError>(pkg.err)
            if ok and std_err.is_std {
                {
                    let importer = pkg.stack
                    if importer != nil {
                        {
                            let (v, ok) = raw_go_version.load(importer.mod)
                            if ok and gover::compare(gover::local(), assert_as<string>(v)) < 0 {
                                std_err.importer_go_version = assert_as<string>(v)
                            }
                        }
                    }
                }
                if pld.loader_params.package_opts.silence_missing_std_imports {
                    continue
                }
            }
        }
        if pld.loader_params.package_opts.silence_package_errors {
            continue
        }
        if pld.loader_params.package_opts.silence_no_go_errors and errors::is(pkg.err, imports::err_no_go) {
            continue
        }
        pld.error(fmt::errorf("%s: %w", pkg.stack_text(), pkg.err))
    }
    pld.check_multiple_paths(ld)
    return pld
}

// PackageLoader.update_requirements ensures that ld.requirements is consistent with the
// information gained from ld.pkgs.
// In particular:
// - Modules that provide packages directly imported from the main module are
// marked as direct, and are promoted to explicit roots. If a needed root
// cannot be promoted due to -mod=readonly or -mod=vendor, the importing
// package is marked with an error.
// - If ld scanned the "all" pattern independent of build constraints, it is
// guaranteed to have seen every direct import. Module dependencies that did
// not provide any directly-imported package are then marked as indirect.
// - Root dependencies are updated to their selected versions.
// The "changed" return value reports whether the update changed the selected
// version of any module that either provided a loaded package or may now
// provide a package that was previously unresolved.
function (mutable pld: &PackageLoader).update_requirements(mutable ld: &Loader, ctx: context::Context) -> (boolean, Error) {
    let mutable changed: boolean = false
    let mutable err: Error = nil
    let mutable rs = pld.loader_params.requirements
    let mutable direct: {string: boolean} = nil
    let loaded_direct = pld.loader_params.all_pattern_is_root and maps::equal(pld.loader_params.package_opts.tags, imports::any_tags())
    if loaded_direct {
        direct = ({string: boolean})::new()
    } else {
        direct = ({string: boolean})::with_capacity(rs.direct.length())
        for m_path in rs.direct.keys() {
            direct[m_path] = true
        }
    }
    let mutable max_too_new: &gover::TooNewError = nil
    for pkg in pld.pkgs {
        if pkg.err != nil {
            {
                let (too_new, ok) = errors::as_type<&gover::TooNewError>(pkg.err)
                if ok {
                    if max_too_new == nil or gover::compare(too_new.go_version, max_too_new.go_version) > 0 {
                        max_too_new = too_new
                    }
                }
            }
        }
        if pkg.mod.version != "" or not ld.main_modules.contains(pkg.mod.path) {
            continue
        }
        for dep in pkg.imports {
            if not dep.from_external_module(ld) {
                continue
            }
            if ld.in_workspace_mode() {
                if cfg::build_mod == "vendor" {
                    continue
                }
                {
                    let (mutable mg, err) = rs.graph(ld, ctx)
                    if err != nil {
                        return (false, err)
                    } else {
                        {
                            let (_, ok) = mg.required_by(dep.mod)
                            if not ok {
                                pkg.err = &DirectImportFromImplicitDependencyError { importer_path: pkg.path, imported_path: dep.path, module: dep.mod }
                            }
                        }
                    }
                }
            } else if pkg.err == nil and cfg::build_mod != "mod" {
                {
                    let (v, ok) = rs.root_selected(ld, dep.mod.path)
                    if not ok or v != dep.mod.version {
                        pkg.err = &DirectImportFromImplicitDependencyError { importer_path: pkg.path, imported_path: dep.path, module: dep.mod }
                        continue
                    }
                }
            }
            direct[dep.mod.path] = true
        }
    }
    if max_too_new != nil {
        return (false, max_too_new)
    }
    let mutable add_roots: [module_val::Version] = nil
    if pld.loader_params.package_opts.tidy {
        let (tidy, err) = tidy_roots(ld, ctx, rs, pld.pkgs)
        if err != nil {
            return (false, err)
        }
        add_roots = tidy.root_modules
    }
    (rs, err) = update_roots(ld, ctx, direct, rs, pld.pkgs, add_roots, pld.loader_params.package_opts.assume_roots_imported)
    if err != nil {
        return (false, err)
    }
    if rs.go_version(ld) != pld.loader_params.requirements.go_version(ld) {
        changed = true
    } else if rs != pld.loader_params.requirements and not slices::equal(rs.root_modules, pld.loader_params.requirements.root_modules) {
        let (mutable mg, mutable err) = rs.graph(ld, ctx)
        if err != nil {
            return (false, err)
        }
        for pkg in pld.pkgs {
            if pkg.from_external_module(ld) and mg.selected(pkg.mod.path) != pkg.mod.version {
                changed = true
                break
            }
            if pkg.err != nil {
                {
                    (_, _, _, _, err) = import_from_modules(ld, ctx, pkg.path, rs, nil, pld.skip_import_mod_files)
                    if err == nil {
                        changed = true
                        break
                    }
                }
            }
        }
    }
    pld.loader_params.requirements = rs
    return (changed, nil)
}

// PackageLoader.resolve_missing_imports returns a set of modules that could be added as
// dependencies in order to resolve missing packages from pkgs.
// The newly-resolved packages are added to the addedModuleFor map, and
// resolveMissingImports returns a map from each new module version to
// the first missing package that module would resolve.
function (mutable pld: &PackageLoader).resolve_missing_imports(mutable ld: &Loader, ctx: context::Context) -> ({module_val::Version: &LoadPkg}, Error) {
    let mutable mod_added_by: {module_val::Version: &LoadPkg} = nil
    struct PkgMod {
        pkg: &LoadPkg,
        mod: &module_val::Version,
    }
    let mutable pkg_mods: [PkgMod] = nil
    for pkg in pld.pkgs {
        if pkg.err == nil {
            continue
        }
        if pkg.is_test() {
            continue
        }
        {
            let (_, ok) = errors::as_type<&ImportMissingError>(pkg.err)
            if not ok {
                continue
            }
        }
        let mutable pkg = pkg
        let mutable mod = module_val::Version {}
        pld.work.add(function() {
            let mutable err: Error = nil
            (mod, err) = query_import(ld, ctx, pkg.path, pld.loader_params.requirements)
            if err != nil {
                {
                    let (mutable ime, ok) = errors::as_type<&ImportMissingError>(err)
                    if ok {
                        {
                            let mutable curstack = pkg.stack
                            while curstack != nil {
                                if ld.main_modules.contains(curstack.mod.path) {
                                    ime.importing_main_module = curstack.mod
                                    ime.mod_root = ld.main_modules.mod_root(ime.importing_main_module)
                                    break
                                }
                                curstack = curstack.stack
                            }
                        }
                    }
                }
                pkg.err = err
            }
        })
        pkg_mods = pkg_mods.appending(PkgMod { pkg: pkg, mod: &mod })
    }
    pld.work.idle().receive()
    mod_added_by = ({module_val::Version: &LoadPkg})::new()
    let mutable max_too_new: &gover::TooNewError = nil
    let mutable max_too_new_pkg: &LoadPkg = nil
    for pm in pkg_mods {
        {
            let (too_new, ok) = errors::as_type<&gover::TooNewError>(pm.pkg.err)
            if ok {
                if max_too_new == nil or gover::compare(too_new.go_version, max_too_new.go_version) > 0 {
                    max_too_new = too_new
                    max_too_new_pkg = pm.pkg
                }
            }
        }
    }
    if max_too_new != nil {
        fmt::fprintf(os::stderr, "go: toolchain upgrade needed to resolve %s\n", max_too_new_pkg.path)
        return (nil, max_too_new)
    }
    for pm in pkg_mods {
        let pkg = pm.pkg
        let mod = *pm.mod
        if mod.path == "" {
            continue
        }
        fmt::fprintf(os::stderr, "go: found %s in %s %s\n", pkg.path, mod.path, mod.version)
        if mod_added_by[mod] == nil {
            mod_added_by[mod] = pkg
        }
    }
    return (mod_added_by, nil)
}

// PackageLoader.pkg locates the *loadPkg for path, creating and queuing it for loading if
// needed, and updates its state to reflect the given flags.
// The imports of the returned *loadPkg will be loaded asynchronously in the
// ld.work queue, and its test (if requested) will also be populated once
// imports have been resolved. When ld.work goes idle, all transitive imports of
// the requested package (and its test, if requested) will have been loaded.
function (mutable pld: &PackageLoader).pkg(ld: &Loader, ctx: context::Context, path: string, flags: LoadPkgFlags) -> &LoadPkg {
    if flags.has(PKG_IMPORTS_LOADED) {
        panic("internal error: (*packageLoader).pkg called with pkgImportsLoaded flag set")
    }
    let pkg = pld.pkg_cache.do(path, function() -> &LoadPkg {
        let pkg = &LoadPkg { path: path }
        pld.apply_pkg_flags(ld, ctx, pkg, flags)
        pld.work.add(function() {
            pld.load(ld, ctx, pkg)
        })
        return pkg
    })
    pld.apply_pkg_flags(ld, ctx, pkg, flags)
    return pkg
}

// PackageLoader.apply_pkg_flags updates pkg.flags to set the given flags and propagate the
// (transitive) effects of those flags, possibly loading or enqueueing further
// packages as a result.
function (mutable pld: &PackageLoader).apply_pkg_flags(mutable ld: &Loader, ctx: context::Context, mutable pkg: &LoadPkg, mutable flags: LoadPkgFlags) {
    if flags == 0 {
        return
    }
    if flags.has(PKG_IN_ALL) and pld.loader_params.all_pattern_is_root and not pkg.is_test() {
        flags |= PKG_IS_ROOT
    }
    if flags.has(PKG_IS_ROOT) {
        flags |= PKG_FROM_ROOT
    }
    let old = pkg.flags.update(flags)
    let new = old | flags
    if new == old or not new.has(PKG_IMPORTS_LOADED) {
        return
    }
    if not pkg.is_test() {
        let mutable want_test = false
        when {
            pld.loader_params.all_pattern_is_root and ld.main_modules.contains(pkg.mod.path) => {
                want_test = true
            }
            pld.loader_params.all_pattern_is_root and pld.all_closes_over_tests and new.has(PKG_IN_ALL) => {
                want_test = true
            }
            pld.loader_params.package_opts.load_tests and new.has(PKG_IS_ROOT) => {
                want_test = true
            }
        }
        if want_test {
            let mutable test_flags: LoadPkgFlags = 0
            if ld.main_modules.contains(pkg.mod.path) or (pld.all_closes_over_tests and new.has(PKG_IN_ALL)) {
                test_flags |= PKG_IN_ALL
            }
            pld.pkg_test(ld, ctx, pkg, test_flags)
        }
    }
    if new.has(PKG_IN_ALL) and not old.has(PKG_IN_ALL | PKG_IMPORTS_LOADED) {
        for dep in pkg.imports {
            pld.apply_pkg_flags(ld, ctx, dep, PKG_IN_ALL)
        }
    }
    if new.has(PKG_FROM_ROOT) and not old.has(PKG_FROM_ROOT | PKG_IMPORTS_LOADED) {
        for dep in pkg.imports {
            pld.apply_pkg_flags(ld, ctx, dep, PKG_FROM_ROOT)
        }
    }
}

// PackageLoader.preload_root_modules loads the module requirements needed to identify the
// selected version of each module providing a package in rootPkgs,
// adding new root modules to the module graph if needed.
function (mutable pld: &PackageLoader).preload_root_modules(ld: &Loader, ctx: context::Context, root_pkgs: [string]) -> boolean {
    let needc = Channel<{module_val::Version: boolean}>::new(1)
    needc.send(({module_val::Version: boolean})::new())
    for path in root_pkgs {
        let path = path
        pld.work.add(function() {
            let (mutable m, _, _, _, mutable err) = import_from_modules(ld, ctx, path, pld.loader_params.requirements, nil, pld.skip_import_mod_files)
            if err != nil {
                {
                    let (_, ok) = errors::as_type<&ImportMissingError>(err)
                    if ok and pld.loader_params.package_opts.resolve_missing_imports {
                        (m, err) = query_import(ld, ctx, path, pld.loader_params.requirements)
                    }
                }
                if err != nil {
                    return
                }
            }
            if m.path == "" {
                return
            }
            let (v, ok) = pld.loader_params.requirements.root_selected(ld, m.path)
            if not ok or v != m.version {
                let mutable need = needc.receive()
                need[m] = true
                needc.send(need)
            }
        })
    }
    pld.work.idle().receive()
    let need = needc.receive()
    if need.length() == 0 {
        return false
    }
    let mutable to_add = ([module_val::Version])::with_capacity(need.length())
    for m in need.keys() {
        to_add = to_add.appending(m)
    }
    gover::mod_sort(to_add)
    let (rs, err) = update_roots(ld, ctx, pld.loader_params.requirements.direct, pld.loader_params.requirements, nil, to_add, pld.loader_params.package_opts.assume_roots_imported)
    if err != nil {
        pld.error(err)
        pld.exit_if_errors(ctx)
        return false
    }
    if slices::equal(rs.root_modules, pld.loader_params.requirements.root_modules) {
        panic(fmt::sprintf("internal error: adding %v to module graph had no effect on root requirements (%v)", to_add, rs.root_modules))
    }
    pld.loader_params.requirements = rs
    return true
}

// PackageLoader.load loads an individual package.
function (mutable pld: &PackageLoader).load(mutable ld: &Loader, ctx: context::Context, mutable pkg: &LoadPkg) {
    let mutable mg: &ModuleGraph = nil
    if pld.loader_params.requirements.pruning == UNPRUNED {
        let mutable err: Error = nil
        (mg, err) = pld.loader_params.requirements.graph(ld, ctx)
        if err != nil {
            mg = nil
        }
    }
    let mutable modroot: string = ""
    (pkg.mod, modroot, pkg.dir, pkg.alt_mods, pkg.err) = import_from_modules(ld, ctx, pkg.path, pld.loader_params.requirements, mg, pld.skip_import_mod_files)
    if ld.main_modules.tools()[pkg.path] {
        pld.apply_pkg_flags(ld, ctx, pkg, PKG_IN_ALL)
    }
    if pkg.dir == "" {
        return
    }
    if ld.main_modules.contains(pkg.mod.path) {
        pld.apply_pkg_flags(ld, ctx, pkg, PKG_IN_ALL)
    }
    if pld.loader_params.package_opts.allow_package != nil {
        {
            let err = pld.loader_params.package_opts.allow_package(ctx, pkg.path, pkg.mod)
            if err != nil {
                pkg.err = err
            }
        }
    }
    pkg.in_std = search::is_standard_import_path(pkg.path) and search::in_dir(pkg.dir, cfg::goroo_tsrc) != ""
    let mutable imports: [string] = nil
    let mutable test_imports: [string] = nil
    if cfg::build_context.compiler == "gccgo" and pkg.in_std {
    } else {
        let mutable err: Error = nil
        (imports, test_imports, err) = scan_dir(modroot, pkg.dir, pld.loader_params.package_opts.tags)
        if err != nil {
            pkg.err = err
            return
        }
    }
    pkg.imports = ([&LoadPkg])::with_capacity(imports.length())
    let mutable import_flags: LoadPkgFlags = 0
    if pkg.flags.has(PKG_IN_ALL) {
        import_flags = PKG_IN_ALL
    }
    for path in imports {
        if pkg.in_std {
            path = pld.std_vendor(ld, pkg.path, path)
        }
        pkg.imports = pkg.imports.appending(pld.pkg(ld, ctx, path, import_flags))
    }
    pkg.test_imports = test_imports
    pld.apply_pkg_flags(ld, ctx, pkg, PKG_IMPORTS_LOADED)
}

// PackageLoader.pkg_test locates the test of pkg, creating it if needed, and updates its state
// to reflect the given flags.
// pkgTest requires that the imports of pkg have already been loaded (flagged
// with pkgImportsLoaded).
function (mutable pld: &PackageLoader).pkg_test(ld: &Loader, ctx: context::Context, mutable pkg: &LoadPkg, test_flags: LoadPkgFlags) -> &LoadPkg {
    if pkg.is_test() {
        panic("pkgTest called on a test package")
    }
    let mutable created_test = false
    pkg.test_once.do(function() {
        pkg.test = &LoadPkg { path: pkg.path, test_of: pkg, mod: pkg.mod, dir: pkg.dir, err: pkg.err, in_std: pkg.in_std }
        pld.apply_pkg_flags(ld, ctx, pkg.test, test_flags)
        created_test = true
    })
    let mutable test = pkg.test
    if created_test {
        test.imports = ([&LoadPkg])::with_capacity(pkg.test_imports.length())
        let mutable import_flags: LoadPkgFlags = 0
        if test.flags.has(PKG_IN_ALL) {
            import_flags = PKG_IN_ALL
        }
        for path in pkg.test_imports {
            if pkg.in_std {
                path = pld.std_vendor(ld, test.path, path)
            }
            test.imports = test.imports.appending(pld.pkg(ld, ctx, path, import_flags))
        }
        pkg.test_imports = nil
        pld.apply_pkg_flags(ld, ctx, test, PKG_IMPORTS_LOADED)
    } else {
        pld.apply_pkg_flags(ld, ctx, test, test_flags)
    }
    return test
}

// PackageLoader.std_vendor returns the canonical import path for the package with the given
// path when imported from the standard-library package at parentPath.
function (pld: &PackageLoader).std_vendor(mutable ld: &Loader, parent_path: string, path: string) -> string {
    {
        let (p, _, ok) = fips140::resolve_import(path)
        if ok {
            return p
        }
    }
    if search::is_standard_import_path(path) {
        return path
    }
    if str::has_path_prefix(parent_path, "cmd") {
        if not pld.loader_params.package_opts.vendor_modules_in_goroot_src or not ld.main_modules.contains("cmd") {
            let vendor_path = pathpkg::join("cmd", "vendor", path)
            {
                let (_, err) = os::stat(filepath::join(cfg::goroo_tsrc, filepath::from_slash(vendor_path)))
                if err == nil {
                    return vendor_path
                }
            }
        }
    } else if not pld.loader_params.package_opts.vendor_modules_in_goroot_src or not ld.main_modules.contains("std") or str::has_path_prefix(parent_path, "vendor") {
        let vendor_path = pathpkg::join("vendor", path)
        {
            let (_, err) = os::stat(filepath::join(cfg::goroo_tsrc, filepath::from_slash(vendor_path)))
            if err == nil {
                return vendor_path
            }
        }
    }
    return path
}

// PackageLoader.compute_pattern_all returns the list of packages matching pattern "all",
// starting with a list of the import paths for the packages in the main module.
function (pld: &PackageLoader).compute_pattern_all() -> [string] {
    let mutable all: [string] = nil
    for pkg in pld.pkgs {
        if module_val::check_import_path(pkg.path) != nil {
            continue
        }
        if pkg.flags.has(PKG_IN_ALL) and not pkg.is_test() {
            all = all.appending(pkg.path)
        }
    }
    sort::strings(all)
    return all
}

// PackageLoader.check_multiple_paths verifies that a given module path is used as itself
// or as a replacement for another module, but not both at the same time.
// (See https://golang.org/issue/26607 and https://golang.org/issue/34650.)
function (mutable pld: &PackageLoader).check_multiple_paths(ld: &Loader) {
    {
        let cached = pld.loader_params.requirements.graph_field.load()
        if cached != nil {
            {
                let mutable mg = cached.mg
                if mg != nil {
                    mg.check_paths_once.do(function() {
                        check_multiple_paths_uncached(ld, pld, mg.build_list())
                    })
                    return
                }
            }
        }
    }
    check_multiple_paths_uncached(ld, pld, pld.loader_params.requirements.root_modules)
}

function check_multiple_paths_uncached(ld: &Loader, mutable pld: &PackageLoader, mods: [module_val::Version]) {
    let mutable first_path = ({module_val::Version: string})::new()
    for mod in mods {
        let src = resolve_replacement(ld, mod)
        {
            let (prev, ok) = first_path[src]
            if not ok {
                first_path[src] = mod.path
            } else if prev != mod.path {
                pld.error(fmt::errorf("%s@%s used for two different module paths (%s and %s)", src.path, src.version, prev, mod.path))
            }
        }
    }
}

// PackageLoader.check_tidy_compatibility emits an error if any package would be loaded from a
// different module under rs than under ld.requirements.
function (mutable pld: &PackageLoader).check_tidy_compatibility(mutable ld: &Loader, ctx: context::Context, mutable rs: &Requirements, compat_version: string) {
    let go_version = rs.go_version(ld)
    let mutable suggest_upgrade = false
    let mutable suggest_e_flag = false
    let suggest_fixes = function() {
        if pld.loader_params.package_opts.allow_errors {
            return
        }
        fmt::fprintln(os::stderr)
        let mutable go_flag = ""
        if go_version != ld.main_modules.go_version(ld) {
            go_flag = " -go=" + go_version
        }
        let mutable compat_flag = ""
        if compat_version != gover::prev(go_version) {
            compat_flag = " -compat=" + compat_version
        }
        if suggest_upgrade {
            let mutable e_desc = ""
            let mutable e_flag = ""
            if suggest_e_flag {
                e_desc = ", leaving some packages unresolved"
                e_flag = " -e"
            }
            fmt::fprintf(os::stderr, "To upgrade to the versions selected by go %s%s:\n\tgo mod tidy%s -go=%s && go mod tidy%s -go=%s%s\n", compat_version, e_desc, e_flag, compat_version, e_flag, go_version, compat_flag)
        } else if suggest_e_flag {
            fmt::fprintf(os::stderr, "To proceed despite packages unresolved in go %s:\n\tgo mod tidy -e%s%s\n", compat_version, go_flag, compat_flag)
        }
        fmt::fprintf(os::stderr, "If reproducibility with go %s is not needed:\n\tgo mod tidy%s -compat=%s\n", compat_version, go_flag, go_version)
        fmt::fprintf(os::stderr, "For information about 'go mod tidy' compatibility, see:\n\thttps://go.dev/ref/mod#graph-pruning\n")
    }
    let (mutable mg, err) = rs.graph(ld, ctx)
    if err != nil {
        pld.error(fmt::errorf("error loading go %s module graph: %w", compat_version, err))
        pld.switch_if_errors(ctx)
        suggest_fixes()
        pld.exit_if_errors(ctx)
        return
    }
    // Re-resolve packages in parallel.
    // We re-resolve each package — rather than just checking versions — to ensure
    // that we have fetched module source code (and, importantly, checksums for
    // that source code) for all modules that are necessary to ensure that imports
    // are unambiguous. That also produces clearer diagnostics, since we can say
    // exactly what happened to the package if it became ambiguous or disappeared
    // entirely.
    // We re-resolve the packages in parallel because this process involves disk
    // I/O to check for package sources, and because the process of checking for
    // ambiguous imports may require us to download additional modules that are
    // otherwise pruned out in Go 1.17 — we don't want to block progress on other
    // packages while we wait for a single new download.
    struct Mismatch {
        mod: module_val::Version,
        err: Error,
    }
    let mismatch_mu = Channel<{&LoadPkg: Mismatch}>::new(1)
    mismatch_mu.send(({&LoadPkg: Mismatch})::new())
    for pkg in pld.pkgs {
        if pkg.mod.path == "" and pkg.err == nil {
            continue
        }
        let pkg = pkg
        pld.work.add(function() {
            let (mod, _, _, _, err) = import_from_modules(ld, ctx, pkg.path, rs, mg, pld.skip_import_mod_files)
            if mod != pkg.mod {
                let mutable mismatches = mismatch_mu.receive()
                mismatches[pkg] = Mismatch { mod: mod, err: err }
                mismatch_mu.send(mismatches)
            }
        })
    }
    pld.work.idle().receive()
    let mismatches = mismatch_mu.receive()
    if mismatches.length() == 0 {
        for m in pld.loader_params.requirements.root_modules {
            {
                let v = mg.selected(m.path)
                if v != m.version {
                    fmt::fprintln(os::stderr)
                    base::fatalf("go: internal error: failed to diagnose selected-version mismatch for module %s: go %s selects %s, but go %s selects %s\n\tPlease report this at https://go.dev/issue.", m.path, go_version, m.version, compat_version, v)
                }
            }
        }
        return
    }
    for pkg in pld.pkgs {
        let (mismatch, ok) = mismatches[pkg]
        if not ok {
            continue
        }
        if pkg.is_test() {
            {
                let (_, ok) = mismatches[pkg.test_of]
                if not ok {
                    base::fatalf("go: internal error: mismatch recorded for test %s, but not its non-test package", pkg.path)
                }
            }
            continue
        }
        when {
            mismatch.err != nil => {
                {
                    let (_, ok) = errors::as_type<&ImportMissingError>(mismatch.err)
                    if ok {
                        let selected = module_val::Version { path: pkg.mod.path, version: mg.selected(pkg.mod.path) }
                        pld.error(fmt::errorf("%s loaded from %v,\n\tbut go %s would fail to locate it in %s", pkg.stack_text(), pkg.mod, compat_version, selected))
                    } else {
                        {
                            let (_, ok) = errors::as_type<&AmbiguousImportError>(mismatch.err)
                            if ok {
                            }
                        }
                        pld.error(fmt::errorf("%s loaded from %v,\n\tbut go %s would fail to locate it:\n\t%v", pkg.stack_text(), pkg.mod, compat_version, mismatch.err))
                    }
                }
                suggest_e_flag = true
                if not suggest_upgrade {
                    for m in pld.loader_params.requirements.root_modules {
                        {
                            let v = mg.selected(m.path)
                            if v != m.version {
                                suggest_upgrade = true
                                break
                            }
                        }
                    }
                }
            }
            pkg.err != nil => {
                suggest_upgrade = true
                pld.error(fmt::errorf("%s failed to load from any module,\n\tbut go %s would load it from %v", pkg.path, compat_version, mismatch.mod))
            }
            pkg.mod != mismatch.mod => {
                suggest_upgrade = true
                pld.error(fmt::errorf("%s loaded from %v,\n\tbut go %s would select %v\n", pkg.stack_text(), pkg.mod, compat_version, mismatch.mod.version))
            }
            _ => {
                base::fatalf("go: internal error: mismatch recorded for package %s, but no differences found", pkg.path)
            }
        }
    }
    pld.switch_if_errors(ctx)
    suggest_fixes()
    pld.exit_if_errors(ctx)
}

// scan_dir is like imports.ScanDir but elides known magic imports from the list,
// so that we do not go looking for packages that don't really exist.
// The standard magic import is "C", for cgo.
// The only other known magic imports are appengine and appengine/*.
// These are so old that they predate "go get" and did not use URL-like paths.
// Most code today now uses google.golang.org/appengine instead,
// but not all code has been so updated. When we mostly ignore build tags
// during "go vendor", we look into "// +build appengine" files and
// may see these legacy imports. We drop them so that the module
// search does not look for modules to try to satisfy them.
function scan_dir(modroot: string, dir: string, tags: {string: boolean}) -> ([string], [string], Error) {
    let mutable imports_: [string] = nil
    let mutable test_imports: [string] = nil
    let mutable err: Error = nil
    {
        let (mutable ip, mierr) = modindex::get_package(modroot, dir)
        if mierr == nil {
            (imports_, test_imports, err) = ip.scan_dir(tags)
            jump 'happy
        } else if not errors::is(mierr, modindex::err_not_indexed) {
            return (nil, nil, mierr)
        }
    }
    (imports_, test_imports, err) = imports::scan_dir(dir, tags)
    label 'happy:
    let filter = function(mutable x: [string]) -> [string] {
        let mutable w = 0
        for pkg in x {
            if pkg != "C" and pkg != "appengine" and not strings::has_prefix(pkg, "appengine/") and pkg != "appengine_internal" and not strings::has_prefix(pkg, "appengine_internal/") {
                x[w] = pkg
                w += 1
            }
        }
        return x[..<w]
    }
    return (filter(imports_), filter(test_imports), err)
}

// PackageLoader.build_stacks computes minimal import stacks for each package,
// for use in error messages. When it completes, packages that
// are part of the original root set have pkg.stack == nil,
// and other packages have pkg.stack pointing at the next
// package up the import stack in their minimal chain.
// As a side effect, buildStacks also constructs ld.pkgs,
// the list of all packages loaded.
function (mutable pld: &PackageLoader).build_stacks() {
    if pld.pkgs.length() > 0 {
        panic("buildStacks")
    }
    for pkg in pld.roots {
        pkg.stack = pkg
        pld.pkgs = pld.pkgs.appending(pkg)
    }
    {
        let mutable i = 0
        while i < pld.pkgs.length() {
            let pkg = pld.pkgs[i]
            for next in pkg.imports {
                if next.stack == nil {
                    next.stack = pkg
                    pld.pkgs = pld.pkgs.appending(next)
                }
            }
            {
                let mutable next = pkg.test
                if next != nil and next.stack == nil {
                    next.stack = pkg
                    pld.pkgs = pld.pkgs.appending(next)
                }
            }
            i += 1
        }
    }
    for pkg in pld.roots {
        pkg.stack = nil
    }
}

// LoadPkg.stack_text builds the import stack text to use when
// reporting an error in pkg. It has the general form
// root imports
// other imports
// other2 tested by
// other2.test imports
// pkg
function (pkg: &LoadPkg).stack_text() -> string {
    let mutable stack: [&LoadPkg] = nil
    {
        let mutable p = pkg
        while p != nil {
            stack = stack.appending(p)
            p = p.stack
        }
    }
    let mutable buf = strings::Builder {}
    {
        let mutable i = stack.length() - 1
        while i >= 0 {
            let p = stack[i]
            fmt::fprint(&buf, p.path)
            if p.test_of != nil {
                fmt::fprint(&buf, ".test")
            }
            if i > 0 {
                if stack[i - 1].test_of == p {
                    fmt::fprint(&buf, " tested by\n\t")
                } else {
                    fmt::fprint(&buf, " imports\n\t")
                }
            }
            i -= 1
        }
    }
    return buf.string()
}

// LoadPkg.why returns the text to use in "go mod why" output about the given package.
// It is less ornate than the stackText but contains the same information.
function (pkg: &LoadPkg).why() -> string {
    let mutable buf = strings::Builder {}
    let mutable stack: [&LoadPkg] = nil
    {
        let mutable p = pkg
        while p != nil {
            stack = stack.appending(p)
            p = p.stack
        }
    }
    {
        let mutable i = stack.length() - 1
        while i >= 0 {
            let p = stack[i]
            if p.test_of != nil {
                fmt::fprintf(&buf, "%s.test\n", p.test_of.path)
            } else {
                fmt::fprintf(&buf, "%s\n", p.path)
            }
            i -= 1
        }
    }
    return buf.string()
}

// Loader.why returns the "go mod why" output stanza for the given package,
// without the leading # comment.
// The package graph must have been loaded already, usually by LoadPackages.
// If there is no reason for the package to be in the current build,
// Why returns an empty string.
export function (mutable ld: &Loader).why(path: string) -> string {
    let (mutable pkg, ok) = ld.pkg_loader.pkg_cache.get(path)
    if not ok {
        return ""
    }
    return pkg.why()
}

// Loader.why_depth returns the number of steps in the Why listing.
// If there is no reason for the package to be in the current build,
// WhyDepth returns 0.
export function (mutable ld: &Loader).why_depth(path: string) -> integer {
    let mutable n = 0
    let (pkg, _) = ld.pkg_loader.pkg_cache.get(path)
    {
        let mutable p = pkg
        while p != nil {
            n += 1
            p = p.stack
        }
    }
    return n
}
