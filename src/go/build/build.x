// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/build/build.x
module build

import bytes
import errors
import fmt
import go.ast
import go.build.constraint
import go.doc
import go.token
import internal.buildcfg
import internal.godebug
import internal.goroot
import internal.goversion
import internal.platform
import internal.syslist
import io
import io.fs
import os
import os.exec
import path as pathpkg
import path.filepath
import runtime
import slices
import strconv
import strings
import unicode
import unicode.utf8
import unsafe as _

// A Context specifies the supporting context for a build.
export struct Context {
    export goarch: string,
    export goos: string,
    export goroot: string,
    export gopath: string,
    export dir: string,
    export cgo_enabled: boolean,
    export use_all_files: boolean,
    export compiler: string,
    export build_tags: [string],
    export tool_tags: [string],
    export release_tags: [string],
    export install_suffix: string,
    export join_path: ([string]) -> string,
    export split_path_list: (string) -> [string],
    export is_abs_path: (string) -> boolean,
    export is_dir: (string) -> boolean,
    export has_subdir: (string, string) -> (string, boolean),
    export read_dir: (string) -> ([fs::FileInfo], Error),
    export open_file: (string) -> (io::ReadCloser, Error),
}

// Context.join_path_inner calls ctxt.JoinPath (if not nil) or else filepath.Join.
function (ctxt: &Context).join_path_inner(elem: [string]...) -> string {
    {
        let f = ctxt.join_path
        if f != nil {
            return f(elem...)
        }
    }
    return filepath::join(elem...)
}

// Context.split_path_list_inner calls ctxt.SplitPathList (if not nil) or else filepath.SplitList.
function (ctxt: &Context).split_path_list_inner(s: string) -> [string] {
    {
        let f = ctxt.split_path_list
        if f != nil {
            return f(s)
        }
    }
    return filepath::split_list(s)
}

// Context.is_abs_path_inner calls ctxt.IsAbsPath (if not nil) or else filepath.IsAbs.
function (ctxt: &Context).is_abs_path_inner(path: string) -> boolean {
    {
        let f = ctxt.is_abs_path
        if f != nil {
            return f(path)
        }
    }
    return filepath::is_abs(path)
}

// Context.is_dir_inner calls ctxt.IsDir (if not nil) or else uses os.Stat.
function (ctxt: &Context).is_dir_inner(path: string) -> boolean {
    {
        let f = ctxt.is_dir
        if f != nil {
            return f(path)
        }
    }
    let (fi, err) = os::stat(path)
    return err == nil and fi.is_dir()
}

// Context.has_subdir_inner calls ctxt.HasSubdir (if not nil) or else uses
// the local file system to answer the question.
function (ctxt: &Context).has_subdir_inner(root: string, dir: string) -> (string, boolean) {
    let mutable rel: string = ""
    let mutable ok: boolean = false
    {
        let f = ctxt.has_subdir
        if f != nil {
            return f(root, dir)
        }
    }
    {
        (rel, ok) = has_subdir(root, dir)
        if ok {
            return (rel, ok)
        }
    }
    let (root_sym, _) = filepath::eval_symlinks(root)
    let (dir_sym, _) = filepath::eval_symlinks(dir)
    {
        (rel, ok) = has_subdir(root_sym, dir)
        if ok {
            return (rel, ok)
        }
    }
    {
        (rel, ok) = has_subdir(root, dir_sym)
        if ok {
            return (rel, ok)
        }
    }
    return has_subdir(root_sym, dir_sym)
}

//x:linkname has_subdir go/build.hasSubdir
// has_subdir reports if dir is within root by performing lexical analysis only.
function has_subdir(mutable root: string, mutable dir: string) -> (string, boolean) {
    const SEP = filepath::SEPARATOR as string
    root = filepath::clean(root)
    if not strings::has_suffix(root, SEP) {
        root += SEP
    }
    dir = filepath::clean(dir)
    let (after, found) = strings::cut_prefix(dir, root)
    if not found {
        return ("", false)
    }
    return (filepath::to_slash(after), true)
}

// Context.read_dir_inner calls ctxt.ReadDir (if not nil) or else os.ReadDir.
function (ctxt: &Context).read_dir_inner(path: string) -> ([fs::DirEntry], Error) {
    {
        let f = ctxt.read_dir
        if f != nil {
            let (fis, err) = f(path)
            if err != nil {
                return (nil, err)
            }
            let mutable des = ([fs::DirEntry])::with_length(fis.length())
            for (i, fi) in fis {
                des[i] = fs::file_info_to_dir_entry(fi)
            }
            return (des, nil)
        }
    }
    return os::read_dir(path)
}

// Context.open_file_inner calls ctxt.OpenFile (if not nil) or else os.Open.
function (ctxt: &Context).open_file_inner(path: string) -> (io::ReadCloser, Error) {
    {
        let fn = ctxt.open_file
        if fn != nil {
            return fn(path)
        }
    }
    let (f, err) = os::open(path)
    if err != nil {
        return (nil, err)
    }
    return (f, nil)
}

// Context.is_file determines whether path is a file by trying to open it.
// It reuses openFile instead of adding another function to the
// list in Context.
function (mutable ctxt: &Context).is_file(path: string) -> boolean {
    let (f, err) = ctxt.open_file_inner(path)
    if err != nil {
        return false
    }
    f.close()
    return true
}

// Context.gopath_inner returns the list of Go path directories.
function (mutable ctxt: &Context).gopath_inner() -> [string] {
    let mutable all: [string] = nil
    for p in ctxt.split_path_list_inner(ctxt.gopath) {
        if p == "" or p == ctxt.goroot {
            continue
        }
        if strings::has_prefix(p, "~") {
            continue
        }
        all = all.appending(p)
    }
    return all
}

// Context.src_dirs returns a list of package source root directories.
// It draws from the current Go root and Go path but omits directories
// that do not exist.
export function (mutable ctxt: &Context).src_dirs() -> [string] {
    let mutable all: [string] = nil
    if ctxt.goroot != "" and ctxt.compiler != "gccgo" {
        let dir = ctxt.join_path_inner(ctxt.goroot, "src")
        if ctxt.is_dir_inner(dir) {
            all = all.appending(dir)
        }
    }
    for p in ctxt.gopath_inner() {
        let dir = ctxt.join_path_inner(p, "src")
        if ctxt.is_dir_inner(dir) {
            all = all.appending(dir)
        }
    }
    return all
}

//x:linkname default go/build.Default
// default is the default Context for builds.
// It uses the GOARCH, GOOS, GOROOT, and GOPATH environment variables
// if set, or else the compiled code's GOARCH, GOOS, and GOROOT.
export let mutable default: Context = default_context()

//x:linkname default_gopath go/build.defaultGOPATH
// Keep consistent with cmd/go/internal/cfg.defaultGOPATH.
function default_gopath() -> string {
    let mutable env = "HOME"
    if runtime::GOOS == "windows" {
        env = "USERPROFILE"
    } else if runtime::GOOS == "plan9" {
        env = "home"
    }
    {
        let home = os::getenv(env)
        if home != "" {
            let def = filepath::join(home, "go")
            if filepath::clean(def) == filepath::clean(runtime::goroot()) {
                return ""
            }
            return def
        }
    }
    return ""
}

// default_tool_tags should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/gopherjs/gopherjs
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname default_tool_tags go/build.defaultToolTags
let mutable default_tool_tags: [string]

// default_release_tags should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/gopherjs/gopherjs
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname default_release_tags go/build.defaultReleaseTags
let mutable default_release_tags: [string]

//x:linkname default_context go/build.defaultContext
function default_context() -> Context {
    let mutable c = Context {}
    c.goarch = buildcfg::goarch
    c.goos = buildcfg::goos
    {
        let goroot = runtime::goroot()
        if goroot != "" {
            c.goroot = filepath::clean(goroot)
        }
    }
    c.gopath = env_or("GOPATH", default_gopath())
    c.compiler = runtime::COMPILER
    c.tool_tags = c.tool_tags.extend(buildcfg::tool_tags)
    default_tool_tags = (nil as [string]).extend(c.tool_tags)
    {
        let mutable i = 1
        while i <= goversion::VERSION {
            c.release_tags = c.release_tags.appending("go1." + strconv::itoa(i))
            i += 1
        }
    }
    default_release_tags = (nil as [string]).extend(c.release_tags)
    let mutable env = os::getenv("CGO_ENABLED")
    if env == "" {
        env = buildcfg::DEFAULT_CGO_ENABLED
    }
    when env is {
        "1" => {
            c.cgo_enabled = true
        }
        "0" => {
            c.cgo_enabled = false
        }
        _ => {
            if runtime::GOARCH == c.goarch and runtime::GOOS == c.goos {
                c.cgo_enabled = platform::cgo_supported(c.goos, c.goarch)
                break
            }
            c.cgo_enabled = false
        }
    }
    return c
}

//x:linkname env_or go/build.envOr
function env_or(name: string, def: string) -> string {
    let s = os::getenv(name)
    if s == "" {
        return def
    }
    return s
}

// An ImportMode controls the behavior of the Import method.
export type ImportMode = uint

// If FindOnly is set, Import stops after locating the directory
// that should contain the sources for a package. It does not
// read any files in the directory.
export const FIND_ONLY: ImportMode = 1

// If AllowBinary is set, Import can be satisfied by a compiled
// package object without corresponding sources.
// Deprecated:
// The supported way to create a compiled-only package is to
// write source code containing a //go:binary-only-package comment at
// the top of the file. Such a package will be recognized
// regardless of this flag setting (because it has source code)
// and will have BinaryOnly set to true in the returned Package.
export const ALLOW_BINARY: ImportMode = 2

// If ImportComment is set, parse import comments on package statements.
// Import returns an error if it finds a comment it cannot understand
// or finds conflicting comments in multiple source files.
// See golang.org/s/go14customimport for more information.
export const IMPORT_COMMENT: ImportMode = 4

// By default, Import searches vendor directories
// that apply in the given source directory before searching
// the GOROOT and GOPATH roots.
// If an Import finds and returns a package using a vendor
// directory, the resulting ImportPath is the complete path
// to the package, including the path elements leading up
// to and including "vendor".
// For example, if Import("y", "x/subdir", 0) finds
// "x/vendor/y", the returned package's ImportPath is "x/vendor/y",
// not plain "y".
// See golang.org/s/go15vendor for more information.
// Setting IgnoreVendor ignores vendor directories.
// In contrast to the package's ImportPath,
// the returned package's Imports, TestImports, and XTestImports
// are always the exact import paths from the source files:
// Import makes no attempt to resolve or check those paths.
export const IGNORE_VENDOR: ImportMode = 8

// A Package describes the Go package found in a directory.
export struct Package {
    export dir: string,
    export name: string,
    export import_comment: string,
    export doc: string,
    export import_path: string,
    export root: string,
    export src_root: string,
    export pkg_root: string,
    export pkg_target_root: string,
    export bin_dir: string,
    export goroot: boolean,
    export pkg_obj: string,
    export all_tags: [string],
    export conflict_dir: string,
    export binary_only: boolean,
    export go_files: [string],
    export cgo_files: [string],
    export ignored_go_files: [string],
    export invalid_go_files: [string],
    export ignored_other_files: [string],
    export c_files: [string],
    export cxx_files: [string],
    export m_files: [string],
    export h_files: [string],
    export f_files: [string],
    export s_files: [string],
    export swig_files: [string],
    export swig_cxx_files: [string],
    export syso_files: [string],
    export cgo_cflags: [string],
    export cgo_cppflags: [string],
    export cgo_cxxflags: [string],
    export cgo_fflags: [string],
    export cgo_ldflags: [string],
    export cgo_pkg_config: [string],
    export test_go_files: [string],
    export x_test_go_files: [string],
    export directives: [Directive],
    export test_directives: [Directive],
    export x_test_directives: [Directive],
    export imports: [string],
    export import_pos: {string: [token::Position]},
    export test_imports: [string],
    export test_import_pos: {string: [token::Position]},
    export x_test_imports: [string],
    export x_test_import_pos: {string: [token::Position]},
    export embed_patterns: [string],
    export embed_pattern_pos: {string: [token::Position]},
    export test_embed_patterns: [string],
    export test_embed_pattern_pos: {string: [token::Position]},
    export x_test_embed_patterns: [string],
    export x_test_embed_pattern_pos: {string: [token::Position]},
}

// A Directive is a Go directive comment (//go:zzz...) found in a source file.
export struct Directive {
    export text: string,
    export pos: token::Position,
}

// Package.is_command reports whether the package is considered a
// command to be installed (not just a library).
// Packages named "main" are treated as commands.
export function (p: &Package).is_command() -> boolean {
    return p.name == "main"
}

// Context.import_dir is like `import_item` but processes the Go package found in
// the named directory.
export function (mutable ctxt: &Context).import_dir(dir: string, mode: ImportMode) -> (&Package, Error) {
    return ctxt.import(".", dir, mode)
}

// NoGoError is the error used by `import_item` to describe a directory
// containing no buildable Go source files. (It may still contain
// test files, files hidden by build tags, and so on.)
export struct NoGoError {
    export dir: string,
}

export function (e: &NoGoError).error() -> string {
    return "no buildable Go source files in " + e.dir
}

// MultiplePackageError describes a directory containing
// multiple buildable Go source files for multiple packages.
export struct MultiplePackageError {
    export dir: string,
    export packages: [string],
    export files: [string],
}

export function (e: &MultiplePackageError).error() -> string {
    return fmt::sprintf("found packages %s (%s) and %s (%s) in %s", e.packages[0], e.files[0], e.packages[1], e.files[1], e.dir)
}

//x:linkname name_ext go/build.nameExt
function name_ext(name: string) -> string {
    let i = strings::last_index(name, ".")
    if i < 0 {
        return ""
    }
    return name[i..]
}

let mutable installgoroot = godebug::new("installgoroot")

// Context.import returns details about the Go package named by the import path,
// interpreting local import paths relative to the srcDir directory.
// If the path is a local import path naming a package that can be imported
// using a standard import path, the returned package will set p.ImportPath
// to that path.
// In the directory containing the package, .go, .c, .h, and .s files are
// considered part of the package except for:
// - .go files in package documentation
// - files starting with _ or . (likely editor temporary files)
// - files with build constraints not satisfied by the context
// If an error occurs, Import returns a non-nil error and a non-nil
// *`Package` containing partial information.
export function (mutable ctxt: &Context).import(path: string, src_dir: string, mode: ImportMode) -> (&Package, Error) {
    let mutable p = &Package { import_path: path }
    if path == "" {
        return (p, fmt::errorf("import %q: invalid import path", path))
    }
    let mutable pkgtargetroot: string = ""
    let mutable pkga: string = ""
    let mutable pkgerr: Error = nil
    let mutable suffix = ""
    if ctxt.install_suffix != "" {
        suffix = "_" + ctxt.install_suffix
    }
    when ctxt.compiler is {
        "gccgo" => {
            pkgtargetroot = "pkg/gccgo_" + ctxt.goos + "_" + ctxt.goarch + suffix
        }
        "gc" => {
            pkgtargetroot = "pkg/" + ctxt.goos + "_" + ctxt.goarch + suffix
        }
        _ => {
            pkgerr = fmt::errorf("import %q: unknown compiler %q", path, ctxt.compiler)
        }
    }
    let set_pkga = function() {
        when ctxt.compiler is {
            "gccgo" => {
                let (dir, elem) = pathpkg::split(p.import_path)
                pkga = pkgtargetroot + "/" + dir + "lib" + elem + ".a"
            }
            "gc" => {
                pkga = pkgtargetroot + "/" + p.import_path + ".a"
            }
        }
    }
    set_pkga()
    let mutable binary_only = false
    if is_local_import(path) {
        pkga = ""
        if src_dir == "" {
            return (p, fmt::errorf("import %q: import relative to unknown directory", path))
        }
        if not ctxt.is_abs_path_inner(path) {
            p.dir = ctxt.join_path_inner(src_dir, path)
        }
        let in_testdata = function(sub: string) -> boolean {
            return strings::contains(sub, "/testdata/") or strings::has_suffix(sub, "/testdata") or strings::has_prefix(sub, "testdata/") or sub == "testdata"
        }
        if ctxt.goroot != "" {
            let root = ctxt.join_path_inner(ctxt.goroot, "src")
            {
                let (sub, ok) = ctxt.has_subdir_inner(root, p.dir)
                if ok and not in_testdata(sub) {
                    p.goroot = true
                    p.import_path = sub
                    p.root = ctxt.goroot
                    set_pkga()
                    jump 'found
                }
            }
        }
        let all = ctxt.gopath_inner()
        for (i, root) in all {
            let rootsrc = ctxt.join_path_inner(root, "src")
            {
                let (sub, ok) = ctxt.has_subdir_inner(rootsrc, p.dir)
                if ok and not in_testdata(sub) {
                    if ctxt.goroot != "" and ctxt.compiler != "gccgo" {
                        {
                            let dir = ctxt.join_path_inner(ctxt.goroot, "src", sub)
                            if ctxt.is_dir_inner(dir) {
                                p.conflict_dir = dir
                                jump 'found
                            }
                        }
                    }
                    for early_root in all[..<i] {
                        {
                            let dir = ctxt.join_path_inner(early_root, "src", sub)
                            if ctxt.is_dir_inner(dir) {
                                p.conflict_dir = dir
                                jump 'found
                            }
                        }
                    }
                    p.import_path = sub
                    p.root = root
                    set_pkga()
                    jump 'found
                }
            }
        }
    } else {
        if strings::has_prefix(path, "/") {
            return (p, fmt::errorf("import %q: cannot import absolute path", path))
        }
        {
            let err = ctxt.import_go(p, path, src_dir, mode)
            if err == nil {
                jump 'found
            } else if err != err_no_modules {
                return (p, err)
            }
        }
        let gopath = ctxt.gopath_inner()
        let mutable tried = struct { vendor: [string], goroot: string, gopath: [string] } {}
        if mode & IGNORE_VENDOR == 0 and src_dir != "" {
            let search_vendor = function(root: string, is_goroot: boolean) -> boolean {
                let (mutable sub, ok) = ctxt.has_subdir_inner(root, src_dir)
                if not ok or not strings::has_prefix(sub, "src/") or strings::contains(sub, "/testdata/") {
                    return false
                }
                loop {
                    let vendor = ctxt.join_path_inner(root, sub, "vendor")
                    if ctxt.is_dir_inner(vendor) {
                        let dir = ctxt.join_path_inner(vendor, path)
                        if ctxt.is_dir_inner(dir) and has_go_files(ctxt, dir) {
                            p.dir = dir
                            p.import_path = strings::trim_prefix(pathpkg::join(sub, "vendor", path), "src/")
                            p.goroot = is_goroot
                            p.root = root
                            set_pkga()
                            return true
                        }
                        tried.vendor = tried.vendor.appending(dir)
                    }
                    let i = strings::last_index(sub, "/")
                    if i < 0 {
                        break
                    }
                    sub = sub[..<i]
                }
                return false
            }
            if ctxt.compiler != "gccgo" and ctxt.goroot != "" and search_vendor(ctxt.goroot, true) {
                jump 'found
            }
            for root in gopath {
                if search_vendor(root, false) {
                    jump 'found
                }
            }
        }
        if ctxt.goroot != "" {
            let mutable goroot_first = src_dir == "" or not strings::has_prefix(path, "vendor/")
            if not goroot_first {
                (_, goroot_first) = ctxt.has_subdir_inner(ctxt.goroot, src_dir)
            }
            if goroot_first {
                let dir = ctxt.join_path_inner(ctxt.goroot, "src", path)
                if ctxt.compiler != "gccgo" {
                    let is_dir = ctxt.is_dir_inner(dir)
                    binary_only = not is_dir and mode & ALLOW_BINARY != 0 and pkga != "" and ctxt.is_file(ctxt.join_path_inner(ctxt.goroot, pkga))
                    if is_dir or binary_only {
                        p.dir = dir
                        p.goroot = true
                        p.root = ctxt.goroot
                        jump 'found
                    }
                }
                tried.goroot = dir
            }
            if ctxt.compiler == "gccgo" and goroot::is_standard_package(os::read_dir, ctxt.goroot, ctxt.compiler, path) {
                p.dir = ctxt.join_path_inner(ctxt.goroot, "src", path)
                p.goroot = true
                p.root = ctxt.goroot
                jump 'found
            }
        }
        for root in gopath {
            let dir = ctxt.join_path_inner(root, "src", path)
            let is_dir = ctxt.is_dir_inner(dir)
            binary_only = not is_dir and mode & ALLOW_BINARY != 0 and pkga != "" and ctxt.is_file(ctxt.join_path_inner(root, pkga))
            if is_dir or binary_only {
                p.dir = dir
                p.root = root
                jump 'found
            }
            tried.gopath = tried.gopath.appending(dir)
        }
        if ctxt.goroot != "" and tried.goroot == "" {
            let dir = ctxt.join_path_inner(ctxt.goroot, "src", path)
            if ctxt.compiler != "gccgo" {
                let is_dir = ctxt.is_dir_inner(dir)
                binary_only = not is_dir and mode & ALLOW_BINARY != 0 and pkga != "" and ctxt.is_file(ctxt.join_path_inner(ctxt.goroot, pkga))
                if is_dir or binary_only {
                    p.dir = dir
                    p.goroot = true
                    p.root = ctxt.goroot
                    jump 'found
                }
            }
            tried.goroot = dir
        }
        let mutable paths: [string] = nil
        let mutable format = "\t%s (vendor tree)"
        for dir in tried.vendor {
            paths = paths.appending(fmt::sprintf(format, dir))
            format = "\t%s"
        }
        if tried.goroot != "" {
            paths = paths.appending(fmt::sprintf("\t%s (from $GOROOT)", tried.goroot))
        } else {
            paths = paths.appending("\t($GOROOT not set)")
        }
        format = "\t%s (from $GOPATH)"
        for dir in tried.gopath {
            paths = paths.appending(fmt::sprintf(format, dir))
            format = "\t%s"
        }
        if tried.gopath.length() == 0 {
            paths = paths.appending("\t($GOPATH not set. For more details see: 'go help gopath')")
        }
        return (p, fmt::errorf("cannot find package %q in any of:\n%s", path, strings::join(paths, "\n")))
    }
    label 'found:
    if p.root != "" {
        p.src_root = ctxt.join_path_inner(p.root, "src")
        p.pkg_root = ctxt.join_path_inner(p.root, "pkg")
        p.bin_dir = ctxt.join_path_inner(p.root, "bin")
        if pkga != "" {
            p.pkg_target_root = ctxt.join_path_inner(p.root, pkgtargetroot)
            if not p.goroot or (installgoroot.value() == "all" and p.import_path != "unsafe" and p.import_path != "builtin") {
                if p.goroot {
                    installgoroot.inc_non_default()
                }
                p.pkg_obj = ctxt.join_path_inner(p.root, pkga)
            }
        }
    }
    if is_local_import(path) and not ctxt.is_dir_inner(p.dir) {
        if ctxt.compiler == "gccgo" and p.goroot {
            return (p, nil)
        }
        return (p, fmt::errorf("cannot find package %q in:\n\t%s", p.import_path, p.dir))
    }
    if mode & FIND_ONLY != 0 {
        return (p, pkgerr)
    }
    if binary_only and mode & ALLOW_BINARY != 0 {
        return (p, pkgerr)
    }
    if ctxt.compiler == "gccgo" and p.goroot {
        return (p, nil)
    }
    let (dirs, err) = ctxt.read_dir_inner(p.dir)
    if err != nil {
        return (p, err)
    }
    let mutable bad_go_error: Error = nil
    let mutable bad_go_files = ({string: boolean})::new()
    let bad_go_file = function(name: string, err: Error) {
        if bad_go_error == nil {
            bad_go_error = err
        }
        if not bad_go_files[name] {
            p.invalid_go_files = p.invalid_go_files.appending(name)
            bad_go_files[name] = true
        }
    }
    let mutable sfiles: [string] = nil
    let mutable first_file: string = ""
    let mutable first_comment_file: string = ""
    let embed_pos = ({string: [token::Position]})::new()
    let test_embed_pos = ({string: [token::Position]})::new()
    let x_test_embed_pos = ({string: [token::Position]})::new()
    let import_pos = ({string: [token::Position]})::new()
    let test_import_pos = ({string: [token::Position]})::new()
    let x_test_import_pos = ({string: [token::Position]})::new()
    let mutable all_tags = ({string: boolean})::new()
    let mutable fset = token::new_file_set()
    for d in dirs {
        if d.is_dir() {
            continue
        }
        if d.type() == fs::MODE_SYMLINK {
            if ctxt.is_dir_inner(ctxt.join_path_inner(p.dir, d.name())) {
                continue
            }
        }
        let name = d.name()
        let ext = name_ext(name)
        let (mutable info, err) = ctxt.match_file_inner(p.dir, name, all_tags, &p.binary_only, fset)
        if err != nil and (strings::has_suffix(name, ".go") or strings::has_suffix(name, ".x")) {
            bad_go_file(name, err)
            continue
        }
        if info == nil {
            if strings::has_prefix(name, "_") or strings::has_prefix(name, ".") {
            } else if ext == ".go" or ext == ".x" {
                p.ignored_go_files = p.ignored_go_files.appending(name)
            } else if file_list_for_ext(p, ext) != nil {
                p.ignored_other_files = p.ignored_other_files.appending(name)
            }
            continue
        }
        when ext is {
            ".go" | ".x" => {
            }
            ".S" | ".sx" => {
                sfiles = sfiles.appending(name)
                continue
            }
            _ => {
                {
                    let mutable list = file_list_for_ext(p, ext)
                    if list != nil {
                        *list = (*list).appending(name)
                    }
                }
                continue
            }
        }
        let data = info.header
        let filename = info.name
        if info.parse_err != nil {
            bad_go_file(name, info.parse_err)
        }
        let mutable pkg: string = ""
        if info.parsed != nil {
            pkg = info.parsed.name.name
            if pkg == "documentation" {
                p.ignored_go_files = p.ignored_go_files.appending(name)
                continue
            }
        }
        let is_test = strings::has_suffix(name, "_test.go") or strings::has_suffix(name, "_test.x")
        let mutable is_x_test = false
        if is_test and strings::has_suffix(pkg, "_test") and p.name != pkg {
            is_x_test = true
            pkg = pkg[..<pkg.length() - "_test".length()]
        }
        if p.name == "" {
            p.name = pkg
            first_file = name
        } else if pkg != p.name {
            bad_go_file(name, &MultiplePackageError { dir: p.dir, packages: [p.name, pkg], files: [first_file, name] })
        }
        if info.parsed != nil and info.parsed.doc != nil and p.doc == "" and not is_test and not is_x_test {
            p.doc = doc::synopsis(info.parsed.doc.text())
        }
        if mode & IMPORT_COMMENT != 0 {
            let (qcom, line) = find_import_comment(data)
            if line != 0 {
                let (com, err) = strconv::unquote(qcom)
                if err != nil {
                    bad_go_file(name, fmt::errorf("%s:%d: cannot parse import comment", filename, line))
                } else if p.import_comment == "" {
                    p.import_comment = com
                    first_comment_file = name
                } else if p.import_comment != com {
                    bad_go_file(name, fmt::errorf("found import comments %q (%s) and %q (%s) in %s", p.import_comment, first_comment_file, com, name, p.dir))
                }
            }
        }
        let mutable is_cgo = false
        for imp in info.imports {
            if imp.path == "C" {
                if is_test {
                    bad_go_file(name, fmt::errorf("use of cgo in test %s not supported", filename))
                    continue
                }
                is_cgo = true
                if imp.doc != nil {
                    {
                        let err = ctxt.save_cgo(filename, p, imp.doc)
                        if err != nil {
                            bad_go_file(name, err)
                        }
                    }
                }
            }
        }
        let mutable file_list: &[string] = nil
        let mutable import_map: {string: [token::Position]} = nil
        let mutable embed_map: {string: [token::Position]} = nil
        let mutable directives: &[Directive] = nil
        when {
            is_cgo => {
                all_tags["cgo"] = true
                if ctxt.cgo_enabled {
                    file_list = &p.cgo_files
                    import_map = import_pos
                    embed_map = embed_pos
                    directives = &p.directives
                } else {
                    file_list = &p.ignored_go_files
                }
            }
            is_x_test => {
                file_list = &p.x_test_go_files
                import_map = x_test_import_pos
                embed_map = x_test_embed_pos
                directives = &p.x_test_directives
            }
            is_test => {
                file_list = &p.test_go_files
                import_map = test_import_pos
                embed_map = test_embed_pos
                directives = &p.test_directives
            }
            _ => {
                file_list = &p.go_files
                import_map = import_pos
                embed_map = embed_pos
                directives = &p.directives
            }
        }
        *file_list = (*file_list).appending(name)
        if import_map != nil {
            for imp in info.imports {
                import_map[imp.path] = import_map[imp.path].appending(fset.position(imp.pos))
            }
        }
        if embed_map != nil {
            for emb in info.embeds {
                embed_map[emb.pattern] = embed_map[emb.pattern].appending(emb.pos)
            }
        }
        if directives != nil {
            *directives = (*directives).extend(info.directives)
        }
    }
    for tag in all_tags.keys() {
        p.all_tags = p.all_tags.appending(tag)
    }
    slices::sort(p.all_tags)
    (p.embed_patterns, p.embed_pattern_pos) = clean_decls(embed_pos)
    (p.test_embed_patterns, p.test_embed_pattern_pos) = clean_decls(test_embed_pos)
    (p.x_test_embed_patterns, p.x_test_embed_pattern_pos) = clean_decls(x_test_embed_pos)
    (p.imports, p.import_pos) = clean_decls(import_pos)
    (p.test_imports, p.test_import_pos) = clean_decls(test_import_pos)
    (p.x_test_imports, p.x_test_import_pos) = clean_decls(x_test_import_pos)
    if p.cgo_files.length() > 0 {
        p.s_files = p.s_files.extend(sfiles)
        slices::sort(p.s_files)
    } else {
        p.ignored_other_files = p.ignored_other_files.extend(sfiles)
        slices::sort(p.ignored_other_files)
    }
    if bad_go_error != nil {
        return (p, bad_go_error)
    }
    if p.go_files.length() + p.cgo_files.length() + p.test_go_files.length() + p.x_test_go_files.length() == 0 {
        return (p, &NoGoError { dir: p.dir })
    }
    return (p, pkgerr)
}

//x:linkname file_list_for_ext go/build.fileListForExt
function file_list_for_ext(mutable p: &Package, ext: string) -> &[string] {
    when ext is {
        ".c" => {
            return &p.c_files
        }
        ".cc" | ".cpp" | ".cxx" => {
            return &p.cxx_files
        }
        ".m" => {
            return &p.m_files
        }
        ".h" | ".hh" | ".hpp" | ".hxx" => {
            return &p.h_files
        }
        ".f" | ".F" | ".for" | ".f90" => {
            return &p.f_files
        }
        ".s" | ".S" | ".sx" => {
            return &p.s_files
        }
        ".swig" => {
            return &p.swig_files
        }
        ".swigcxx" => {
            return &p.swig_cxx_files
        }
        ".syso" => {
            return &p.syso_files
        }
    }
    return nil
}

function uniq(list: [string]) -> [string] {
    if list == nil {
        return nil
    }
    let out = ([string])::with_length(list.length())
    out.copy_from(list)
    slices::sort(out)
    let mutable uniq = out[..<0]
    for x in out {
        if uniq.length() == 0 or uniq[uniq.length() - 1] != x {
            uniq = uniq.appending(x)
        }
    }
    return uniq
}

//x:linkname err_no_modules go/build.errNoModules
let err_no_modules = errors::new("not using modules")

// Context.import_go checks whether it can use the go command to find the directory for path.
// If using the go command is not appropriate, importGo returns errNoModules.
// Otherwise, importGo tries using the go command and reports whether that succeeded.
// Using the go command lets build.Import and build.Context.Import find code
// in Go modules. In the long term we want tools to use go/packages (currently golang.org/x/tools/go/packages),
// which will also use the go command.
// Invoking the go command here is not very efficient in that it computes information
// about the requested package and all dependencies and then only reports about the requested package.
// Then we reinvoke it for every dependency. But this is still better than not working at all.
// See golang.org/issue/26504.
function (mutable ctxt: &Context).import_go(mutable p: &Package, path: string, src_dir: string, mode: ImportMode) -> Error {
    if mode & ALLOW_BINARY != 0 or mode & IGNORE_VENDOR != 0 or ctxt.join_path != nil or ctxt.split_path_list != nil or ctxt.is_abs_path != nil or ctxt.is_dir != nil or ctxt.has_subdir != nil or ctxt.read_dir != nil or ctxt.open_file != nil or not slices::equal(ctxt.tool_tags, default_tool_tags) or not slices::equal(ctxt.release_tags, default_release_tags) or ctxt.use_all_files {
        return err_no_modules
    }
    if ctxt.goroot == "" {
        return err_no_modules
    }
    let go111_module = os::getenv("GO111MODULE")
    when go111_module is {
        "off" => {
            return err_no_modules
        }
        _ => {
        }
    }
    if src_dir != "" {
        let mutable abs_src_dir: string = ""
        if filepath::is_abs(src_dir) {
            abs_src_dir = src_dir
        } else if ctxt.dir != "" {
            return fmt::errorf("go/build: Dir is non-empty, so relative srcDir is not allowed: %v", src_dir)
        } else {
            let mutable err: Error = nil
            (abs_src_dir, err) = filepath::abs(src_dir)
            if err != nil {
                return err_no_modules
            }
        }
        {
            let (_, ok) = ctxt.has_subdir_inner(filepath::join(ctxt.goroot, "src"), abs_src_dir)
            if ok {
                return err_no_modules
            }
        }
    }
    {
        let dir = ctxt.join_path_inner(ctxt.goroot, "src", path)
        if ctxt.is_dir_inner(dir) {
            return err_no_modules
        }
    }
    if go111_module == "auto" {
        let mutable parent: string = ""
        let mutable err: Error = nil
        if ctxt.dir == "" {
            (parent, err) = os::getwd()
            if err != nil {
                return err_no_modules
            }
        } else {
            (parent, err) = filepath::abs(ctxt.dir)
            if err != nil {
                return err
            }
        }
        loop {
            {
                let (f, err) = ctxt.open_file_inner(ctxt.join_path_inner(parent, "go.mod"))
                if err == nil {
                    let buf = ([byte])::with_length(100)
                    let (_, err) = f.read(buf)
                    f.close()
                    if err == nil or err == io::eof {
                        break
                    }
                }
            }
            let d = filepath::dir(parent)
            if d.length() >= parent.length() {
                return err_no_modules
            }
            parent = d
        }
    }
    let go_cmd = filepath::join(ctxt.goroot, "bin", "go")
    let mutable cmd = exec::command(go_cmd, "list", "-e", "-compiler=" + ctxt.compiler, "-tags=" + strings::join(ctxt.build_tags, ","), "-installsuffix=" + ctxt.install_suffix, "-f={{.Dir}}\n{{.ImportPath}}\n{{.Root}}\n{{.Goroot}}\n{{if .Error}}{{.Error}}{{end}}\n", "--", path)
    if ctxt.dir != "" {
        cmd.dir = ctxt.dir
    }
    let mutable stdout = strings::Builder {}
    let mutable stderr = strings::Builder {}
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    let mutable cgo = "0"
    if ctxt.cgo_enabled {
        cgo = "1"
    }
    cmd.env = cmd.environ().appending_all([
        "GOOS=" + ctxt.goos, "GOARCH=" + ctxt.goarch, "GOROOT=" + ctxt.goroot,
        "GOPATH=" + ctxt.gopath, "CGO_ENABLED=" + cgo
    ])
    {
        let err = cmd.run()
        if err != nil {
            return fmt::errorf("go/build: go list %s: %v\n%s\n", path, err, stderr.string())
        }
    }
    let f = strings::split_n(stdout.string(), "\n", 5)
    if f.length() != 5 {
        return fmt::errorf("go/build: importGo %s: unexpected output:\n%s\n", path, stdout.string())
    }
    let dir = f[0]
    let err_str = strings::trim_space(f[4])
    if err_str != "" and dir == "" {
        return errors::new(err_str)
    }
    p.dir = dir
    p.import_path = f[1]
    p.root = f[2]
    p.goroot = f[3] == "true"
    return nil
}

//x:linkname has_go_files go/build.hasGoFiles
// has_go_files reports whether dir contains any files with names ending in .go.
// For a vendor check we must exclude directories that contain no .go files.
// Otherwise it is not possible to vendor just a/b/c and still import the
// non-vendored a/b. See golang.org/issue/13832.
function has_go_files(mutable ctxt: &Context, dir: string) -> boolean {
    let (ents, _) = ctxt.read_dir_inner(dir)
    for ent in ents {
        if not ent.is_dir() and (strings::has_suffix(ent.name(), ".go") or strings::has_suffix(ent.name(), ".x")) {
            return true
        }
    }
    return false
}

//x:linkname find_import_comment go/build.findImportComment
function find_import_comment(mutable data: [byte]) -> (string, integer) {
    let mutable line: integer = 0
    let mutable word: [byte] = nil
    (word, data) = parse_word(data)
    if word as string != "package" {
        return ("", 0)
    }
    (_, data) = parse_word(data)
    while data.length() > 0 and (data[0] == ' ' or data[0] == '\t' or data[0] == '\r') {
        data = data[1..]
    }
    let mutable comment: [byte] = nil
    when {
        bytes::has_prefix(data, slash_slash) => {
            (comment, _, _) = bytes::cut(data[2..], newline)
        }
        bytes::has_prefix(data, slash_star) => {
            let mutable ok: boolean = false
            (comment, _, ok) = bytes::cut(data[2..], star_slash)
            if not ok {
                return ("", 0)
            }
            if bytes::contains(comment, newline) {
                return ("", 0)
            }
        }
    }
    comment = bytes::trim_space(comment)
    let mutable arg: [byte] = nil
    (word, arg) = parse_word(comment)
    if word as string != "import" {
        return ("", 0)
    }
    line = 1 + bytes::count(data[..<data.capacity() - arg.capacity()], newline)
    return (strings::trim_space(arg as string), line)
}

//x:linkname slash_slash go/build.slashSlash
let slash_slash = "//" as [byte]

//x:linkname slash_star go/build.slashStar
let slash_star = "/*" as [byte]

//x:linkname star_slash go/build.starSlash
let star_slash = "*/" as [byte]

let newline = "\n" as [byte]

//x:linkname skip_space_or_comment go/build.skipSpaceOrComment
// skip_space_or_comment returns data with any leading spaces or comments removed.
function skip_space_or_comment(mutable data: [byte]) -> [byte] {
    while data.length() > 0 {
        when data[0] is {
            ' ' | '\t' | '\r' | '\n' => {
                data = data[1..]
                continue
            }
            '/' => {
                if bytes::has_prefix(data, slash_slash) {
                    let i = bytes::index(data, newline)
                    if i < 0 {
                        return nil
                    }
                    data = data[i + 1..]
                    continue
                }
                if bytes::has_prefix(data, slash_star) {
                    data = data[2..]
                    let i = bytes::index(data, star_slash)
                    if i < 0 {
                        return nil
                    }
                    data = data[i + 2..]
                    continue
                }
            }
        }
        break
    }
    return data
}

//x:linkname parse_word go/build.parseWord
// parse_word skips any leading spaces or comments in data
// and then parses the beginning of data as an identifier or keyword,
// returning that word and what remains after the word.
function parse_word(mutable data: [byte]) -> ([byte], [byte]) {
    let mutable word: [byte] = nil
    let mutable rest: [byte] = nil
    data = skip_space_or_comment(data)
    rest = data
    loop {
        let (r, size) = utf8::decode_rune(rest)
        if unicode::is_letter(r) or ('0' <= r and r <= '9') or r == '_' {
            rest = rest[size..]
            continue
        }
        break
    }
    word = data[..<data.length() - rest.length()]
    if word.length() == 0 {
        return (nil, nil)
    }
    return (word, rest)
}

// Context.match_file reports whether the file with the given name in the given directory
// matches the context and would be included in a `Package` created by `import_dir`
// of that directory.
// MatchFile considers the name of the file and may use ctxt.OpenFile to
// read some or all of the file's content.
export function (mutable ctxt: &Context).match_file(dir: string, name: string) -> (boolean, Error) {
    let mutable err: Error = nil
    let mutable info: &FileInfo = nil
    (info, err) = ctxt.match_file_inner(dir, name, nil, nil, nil)
    return (info != nil, err)
}

//x:linkname dummy_pkg go/build.dummyPkg
let mutable dummy_pkg: Package

// FileInfo records information learned about a file included in a build.
struct FileInfo {
    name: string,
    header: [byte],
    fset: &token::FileSet,
    parsed: &ast::File,
    parse_err: Error,
    imports: [FileImport],
    embeds: [FileEmbed],
    directives: [Directive],
}

struct FileImport {
    path: string,
    pos: token::Pos,
    doc: &ast::CommentGroup,
}

struct FileEmbed {
    pattern: string,
    pos: token::Position,
}

// Context.match_file_inner determines whether the file with the given name in the given directory
// should be included in the package being constructed.
// If the file should be included, matchFile returns a non-nil *fileInfo (and a nil error).
// Non-nil errors are reserved for unexpected problems.
// If name denotes a Go program, matchFile reads until the end of the
// imports and returns that section of the file in the fileInfo's header field,
// even though it only considers text until the first non-comment
// for go:build lines.
// If allTags is non-nil, matchFile records any encountered build tag
// by setting allTags[tag] = true.
function (mutable ctxt: &Context).match_file_inner(dir: string, name: string, all_tags: {string: boolean}, mutable binary_only: &boolean, fset: &token::FileSet) -> (&FileInfo, Error) {
    if strings::has_prefix(name, "_") or strings::has_prefix(name, ".") {
        return (nil, nil)
    }
    let mutable i = strings::last_index(name, ".")
    if i < 0 {
        i = name.length()
    }
    let ext = name[i..]
    if ext != ".go" and ext != ".x" and file_list_for_ext(&dummy_pkg, ext) == nil {
        return (nil, nil)
    }
    if not ctxt.good_os_arch_file(name, all_tags) and not ctxt.use_all_files {
        return (nil, nil)
    }
    let mutable info = &FileInfo { name: ctxt.join_path_inner(dir, name), fset: fset }
    if ext == ".syso" {
        return (info, nil)
    }
    let (f, mutable err) = ctxt.open_file_inner(info.name)
    if err != nil {
        return (nil, err)
    }
    if strings::has_suffix(name, ".go") or strings::has_suffix(name, ".x") {
        err = read_go_info(f, info)
        if strings::has_suffix(name, "_test.go") or strings::has_suffix(name, "_test.x") {
            binary_only = nil
        }
    } else {
        binary_only = nil
        (info.header, err) = read_comments(f)
    }
    f.close()
    if err != nil {
        return (info, fmt::errorf("read %s: %v", info.name, err))
    }
    let mutable ok: boolean = false
    let mutable saw_binary_only: boolean = false
    (ok, saw_binary_only, err) = ctxt.should_build(info.header, all_tags)
    if err != nil {
        return (nil, fmt::errorf("%s: %v", name, err))
    }
    if not ok and not ctxt.use_all_files {
        return (nil, nil)
    }
    if binary_only != nil and saw_binary_only {
        *binary_only = true
    }
    return (info, nil)
}

//x:linkname clean_decls go/build.cleanDecls
function clean_decls(m: {string: [token::Position]}) -> ([string], {string: [token::Position]}) {
    let mutable all = ([string])::with_capacity(m.length())
    for path in m.keys() {
        all = all.appending(path)
    }
    slices::sort(all)
    return (all, m)
}

//x:linkname import_item go/build.Import
// import_item is shorthand for Default.Import.
export function import_item(path: string, src_dir: string, mode: ImportMode) -> (&Package, Error) {
    return default.import(path, src_dir, mode)
}

//x:linkname import_dir go/build.ImportDir
// import_dir is shorthand for Default.ImportDir.
export function import_dir(dir: string, mode: ImportMode) -> (&Package, Error) {
    return default.import_dir(dir, mode)
}

//x:linkname plus_build go/build.plusBuild
let plus_build = "+build" as [byte]

//x:linkname go_build_comment go/build.goBuildComment
let go_build_comment = "//go:build" as [byte]

//x:linkname x_build_comment go/build.xBuildComment
let x_build_comment = "//x:build" as [byte]

//x:linkname err_multiple_go_build go/build.errMultipleGoBuild
let err_multiple_go_build = errors::new("multiple //go:build comments")

//x:linkname is_go_build_comment go/build.isGoBuildComment
function is_go_build_comment(mutable line: [byte]) -> boolean {
    let mutable prefix: [byte] = nil
    when {
        bytes::has_prefix(line, go_build_comment) => {
            prefix = go_build_comment
        }
        bytes::has_prefix(line, x_build_comment) => {
            prefix = x_build_comment
        }
        _ => {
            return false
        }
    }
    line = bytes::trim_space(line)
    let rest = line[prefix.length()..]
    return rest.length() == 0 or bytes::trim_space(rest).length() < rest.length()
}

//x:linkname binary_only_comment go/build.binaryOnlyComment
let binary_only_comment = "//go:binary-only-package" as [byte]

//x:linkname x_binary_only_comment go/build.xBinaryOnlyComment
let x_binary_only_comment = "//x:binary-only-package" as [byte]

// Context.should_build reports whether it is okay to use this file,
// The rule is that in the file's leading run of // comments
// and blank lines, which must be followed by a blank line
// (to avoid including a Go package clause doc comment),
// lines beginning with '//go:build' are taken as build directives.
// The file is accepted only if each such line lists something
// matching the file. For example:
// //go:build windows linux
// marks the file as applicable only on Windows and Linux.
// For each build tag it consults, shouldBuild sets allTags[tag] = true.
// shouldBuild reports whether the file should be built
// and whether a //go:binary-only-package comment was found.
function (mutable ctxt: &Context).should_build(mutable content: [byte], all_tags: {string: boolean}) -> (boolean, boolean, Error) {
    let mutable should_build: boolean = false
    let mutable err: Error = nil
    let mutable go_build: [byte] = nil
    let mutable saw_binary_only: boolean = false
    (content, go_build, saw_binary_only, err) = parse_file_header(content)
    if err != nil {
        return (false, false, err)
    }
    when {
        go_build != nil => {
            let (x, err) = constraint::parse(go_build as string)
            if err != nil {
                return (false, false, fmt::errorf("parsing //go:build line: %v", err))
            }
            should_build = ctxt.eval(x, all_tags)
        }
        _ => {
            should_build = true
            let mutable p = content
            while p.length() > 0 {
                let mutable line = p
                {
                    let i = bytes::index_byte(line, '\n')
                    if i >= 0 {
                        (line, p) = (line[..<i], p[i + 1..])
                    } else {
                        p = p[p.length()..]
                    }
                }
                line = bytes::trim_space(line)
                if not bytes::has_prefix(line, slash_slash) or not bytes::contains(line, plus_build) {
                    continue
                }
                let text = line as string
                if not constraint::is_plus_build(text) {
                    continue
                }
                {
                    let (x, err) = constraint::parse(text)
                    if err == nil {
                        if not ctxt.eval(x, all_tags) {
                            should_build = false
                        }
                    }
                }
            }
        }
    }
    return (should_build, saw_binary_only, nil)
}

// parse_file_header should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bazelbuild/bazel-gazelle
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname parse_file_header go/build.parseFileHeader
function parse_file_header(content: [byte]) -> ([byte], [byte], boolean, Error) {
    let mutable go_build: [byte] = nil
    let mutable saw_binary_only: boolean = false
    let mutable end = 0
    let mutable p = content
    let mutable ended = false
    let mutable in_slash_star = false
    label 'lines:
    while p.length() > 0 {
        let mutable line = p
        {
            let i = bytes::index_byte(line, '\n')
            if i >= 0 {
                (line, p) = (line[..<i], p[i + 1..])
            } else {
                p = p[p.length()..]
            }
        }
        line = bytes::trim_space(line)
        if line.length() == 0 and not ended {
            end = content.length() - p.length()
            continue 'lines
        }
        if not bytes::has_prefix(line, slash_slash) {
            ended = true
        }
        if not in_slash_star and is_go_build_comment(line) {
            if go_build != nil {
                return (nil, nil, false, err_multiple_go_build)
            }
            go_build = line
        }
        if not in_slash_star and (bytes::equal(line, binary_only_comment) or bytes::equal(line, x_binary_only_comment)) {
            saw_binary_only = true
        }
        label 'comments:
        while line.length() > 0 {
            if in_slash_star {
                {
                    let i = bytes::index(line, star_slash)
                    if i >= 0 {
                        in_slash_star = false
                        line = bytes::trim_space(line[i + star_slash.length()..])
                        continue 'comments
                    }
                }
                continue 'lines
            }
            if bytes::has_prefix(line, slash_slash) {
                continue 'lines
            }
            if bytes::has_prefix(line, slash_star) {
                in_slash_star = true
                line = bytes::trim_space(line[slash_star.length()..])
                continue 'comments
            }
            break 'lines
        }
    }
    return (content[..<end], go_build, saw_binary_only, nil)
}

// Context.save_cgo saves the information from the #cgo lines in the import "C" comment.
// These lines set CFLAGS, CPPFLAGS, CXXFLAGS and LDFLAGS and pkg-config directives
// that affect the way cgo's C code is built.
function (mutable ctxt: &Context).save_cgo(filename: string, mutable di: &Package, mutable cg: &ast::CommentGroup) -> Error {
    let text = cg.text()
    for line in strings::split_seq(text, "\n") {
        let orig = line
        line = strings::trim_space(line)
        if line.length() < 5 or line[..<4] != "#cgo" or (line[4] != ' ' and line[4] != '\t') {
            continue
        }
        {
            let fields = strings::fields(line)
            if fields.length() == 3 and (fields[1] == "nocallback" or fields[1] == "noescape") {
                continue
            }
        }
        let (line, argstr, mutable ok) = strings::cut(strings::trim_space(line[4..]), ":")
        if not ok {
            return fmt::errorf("%s: invalid #cgo line: %s", filename, orig)
        }
        let f = strings::fields(line)
        if f.length() < 1 {
            return fmt::errorf("%s: invalid #cgo line: %s", filename, orig)
        }
        let cond = f[..<f.length() - 1]
        let verb = f[f.length() - 1]
        if cond.length() > 0 {
            let mutable ok = false
            for c in cond {
                if ctxt.match_auto(c, nil) {
                    ok = true
                    break
                }
            }
            if not ok {
                continue
            }
        }
        let (mutable args, err) = split_quoted(argstr)
        if err != nil {
            return fmt::errorf("%s: invalid #cgo line: %s", filename, orig)
        }
        for (i, arg) in args {
            {
                (arg, ok) = expand_src_dir(arg, di.dir)
                if not ok {
                    return fmt::errorf("%s: malformed #cgo argument: %s", filename, arg)
                }
            }
            args[i] = arg
        }
        when verb is {
            "CFLAGS" | "CPPFLAGS" | "CXXFLAGS" | "FFLAGS" | "LDFLAGS" => {
                ctxt.make_paths_absolute(args, di.dir)
            }
        }
        when verb is {
            "CFLAGS" => {
                di.cgo_cflags = di.cgo_cflags.extend(args)
            }
            "CPPFLAGS" => {
                di.cgo_cppflags = di.cgo_cppflags.extend(args)
            }
            "CXXFLAGS" => {
                di.cgo_cxxflags = di.cgo_cxxflags.extend(args)
            }
            "FFLAGS" => {
                di.cgo_fflags = di.cgo_fflags.extend(args)
            }
            "LDFLAGS" => {
                di.cgo_ldflags = di.cgo_ldflags.extend(args)
            }
            "pkg-config" => {
                di.cgo_pkg_config = di.cgo_pkg_config.extend(args)
            }
            _ => {
                return fmt::errorf("%s: invalid #cgo verb: %s", filename, orig)
            }
        }
    }
    return nil
}

//x:linkname expand_src_dir go/build.expandSrcDir
// expand_src_dir expands any occurrence of ${SRCDIR}, making sure
// the result is safe for the shell.
function expand_src_dir(str: string, mutable srcdir: string) -> (string, boolean) {
    srcdir = filepath::to_slash(srcdir)
    let chunks = strings::split(str, "${SRCDIR}")
    if chunks.length() < 2 {
        return (str, safe_cgo_name(str))
    }
    let mutable ok = true
    for chunk in chunks {
        ok = ok and (chunk == "" or safe_cgo_name(chunk))
    }
    ok = ok and (srcdir == "" or safe_cgo_name(srcdir))
    let res = strings::join(chunks, srcdir)
    return (res, ok and res != "")
}

// Context.make_paths_absolute looks for compiler options that take paths and
// makes them absolute. We do this because through the 1.8 release we
// ran the compiler in the package directory, so any relative -I or -L
// options would be relative to that directory. In 1.9 we changed to
// running the compiler in the build directory, to get consistent
// build results (issue #19964). To keep builds working, we change any
// relative -I or -L options to be absolute.
// Using filepath.IsAbs and filepath.Join here means the results will be
// different on different systems, but that's OK: -I and -L options are
// inherently system-dependent.
function (ctxt: &Context).make_paths_absolute(mutable args: [string], src_dir: string) {
    let mutable next_path = false
    for (i, arg) in args {
        if next_path {
            if not filepath::is_abs(arg) {
                args[i] = filepath::join(src_dir, arg)
            }
            next_path = false
        } else if strings::has_prefix(arg, "-I") or strings::has_prefix(arg, "-L") {
            if arg.length() == 2 {
                next_path = true
            } else {
                if not filepath::is_abs(arg[2..]) {
                    args[i] = arg[..<2] + filepath::join(src_dir, arg[2..])
                }
            }
        }
    }
}

// NOTE: $ is not safe for the shell, but it is allowed here because of linker options like -Wl,$ORIGIN.
// We never pass these arguments to a shell (just to programs we construct argv for), so this should be okay.
// See golang.org/issue/6038.
// The @ is for OS X. See golang.org/issue/13720.
// The % is for Jenkins. See golang.org/issue/16959.
// The ! is because module paths may use them. See golang.org/issue/26716.
// The ~ and ^ are for sr.ht. See golang.org/issue/32260.
const SAFE_STRING = "+-.,/0123456789=ABCDEFGHIJKLMNOPQRSTUVWXYZ_abcdefghijklmnopqrstuvwxyz:$@%! ~^"

//x:linkname safe_cgo_name go/build.safeCgoName
function safe_cgo_name(s: string) -> boolean {
    if s == "" {
        return false
    }
    {
        let mutable i = 0
        while i < s.length() {
            {
                let c = s[i]
                if c < utf8::RUNE_SELF and strings::index_byte(SAFE_STRING, c) < 0 {
                    return false
                }
            }
            i += 1
        }
    }
    return true
}

//x:linkname split_quoted go/build.splitQuoted
// split_quoted splits the string s around each instance of one or more consecutive
// white space characters while taking into account quotes and escaping, and
// returns an array of substrings of s or an empty list if s contains only white space.
// Single quotes and double quotes are recognized to prevent splitting within the
// quoted region, and are removed from the resulting substrings. If a quote in s
// isn't closed err will be set and r will have the unclosed argument as the
// last element. The backslash is used for escaping.
// For example, the following string:
// a b:"c d" 'e''f'  "g\""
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
    for rune_val in s {
        when {
            escaped => {
                escaped = false
            }
            rune_val == '\\' => {
                escaped = true
                continue
            }
            quote != '\x00' => {
                if rune_val == quote {
                    quote = '\x00'
                    continue
                }
            }
            rune_val == '"' or rune_val == '\'' => {
                quoted = true
                quote = rune_val
                continue
            }
            unicode::is_space(rune_val) => {
                if quoted or i > 0 {
                    quoted = false
                    args = args.appending(arg[..<i] as string)
                    i = 0
                }
                continue
            }
        }
        arg[i] = rune_val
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

// Context.match_auto interprets text as either a +build or //go:build expression (whichever works),
// reporting whether the expression matches the build context.
// matchAuto is only used for testing of tag evaluation
// and in #cgo lines, which accept either syntax.
function (mutable ctxt: &Context).match_auto(mutable text: string, all_tags: {string: boolean}) -> boolean {
    if strings::contains_any(text, "&|()") {
        text = "//go:build " + text
    } else {
        text = "// +build " + text
    }
    let (x, err) = constraint::parse(text)
    if err != nil {
        return false
    }
    return ctxt.eval(x, all_tags)
}

function (mutable ctxt: &Context).eval(x: constraint::Expr, all_tags: {string: boolean}) -> boolean {
    return x.eval(function(tag: string) -> boolean {
        return ctxt.match_tag(tag, all_tags)
    })
}

// Context.match_tag reports whether the name is one of:
// cgo (if cgo is enabled)
// $GOOS
// $GOARCH
// ctxt.Compiler
// linux (if GOOS = android)
// solaris (if GOOS = illumos)
// darwin (if GOOS = ios)
// unix (if this is a Unix GOOS)
// boringcrypto (if GOEXPERIMENT=boringcrypto is enabled)
// tag (if tag is listed in ctxt.BuildTags, ctxt.ToolTags, or ctxt.ReleaseTags)
// It records all consulted tags in allTags.
function (ctxt: &Context).match_tag(mutable name: string, mutable all_tags: {string: boolean}) -> boolean {
    if all_tags != nil {
        all_tags[name] = true
    }
    if ctxt.cgo_enabled and name == "cgo" {
        return true
    }
    if name == ctxt.goos or name == ctxt.goarch or name == ctxt.compiler {
        return true
    }
    if ctxt.goos == "android" and name == "linux" {
        return true
    }
    if ctxt.goos == "illumos" and name == "solaris" {
        return true
    }
    if ctxt.goos == "ios" and name == "darwin" {
        return true
    }
    if name == "unix" and syslist::unix_os[ctxt.goos] {
        return true
    }
    if name == "boringcrypto" {
        name = "goexperiment.boringcrypto"
    }
    return slices::contains(ctxt.build_tags, name) or slices::contains(ctxt.tool_tags, name) or slices::contains(ctxt.release_tags, name)
}

// Context.good_os_arch_file returns false if the name contains a $GOOS or $GOARCH
// suffix which does not match the current system.
// The recognized name formats are:
// name_$(GOOS).*
// name_$(GOARCH).*
// name_$(GOOS)_$(GOARCH).*
// name_$(GOOS)_test.*
// name_$(GOARCH)_test.*
// name_$(GOOS)_$(GOARCH)_test.*
// Exceptions:
// if GOOS=android, then files with GOOS=linux are also matched.
// if GOOS=illumos, then files with GOOS=solaris are also matched.
// if GOOS=ios, then files with GOOS=darwin are also matched.
function (mutable ctxt: &Context).good_os_arch_file(mutable name: string, mutable all_tags: {string: boolean}) -> boolean {
    (name, _, _) = strings::cut(name, ".")
    let i = strings::index(name, "_")
    if i < 0 {
        return true
    }
    name = name[i..]
    let mutable l = strings::split(name, "_")
    {
        let n = l.length()
        if n > 0 and l[n - 1] == "test" {
            l = l[..<n - 1]
        }
    }
    let n = l.length()
    if n >= 2 and syslist::known_os[l[n - 2]] and syslist::known_arch[l[n - 1]] {
        if all_tags != nil {
            all_tags[l[n - 2]] = true
        }
        return ctxt.match_tag(l[n - 1], all_tags) and ctxt.match_tag(l[n - 2], all_tags)
    }
    if n >= 1 and (syslist::known_os[l[n - 1]] or syslist::known_arch[l[n - 1]]) {
        return ctxt.match_tag(l[n - 1], all_tags)
    }
    return true
}

//x:linkname tool_dir go/build.ToolDir
// tool_dir is the directory containing build tools.
export let tool_dir = get_tool_dir()

//x:linkname is_local_import go/build.IsLocalImport
// is_local_import reports whether the import path is
// a local import path, like ".", "..", "./foo", or "../foo".
export function is_local_import(path: string) -> boolean {
    return path == "." or path == ".." or strings::has_prefix(path, "./") or strings::has_prefix(path, "../")
}

//x:linkname arch_char go/build.ArchChar
// arch_char returns "?" and an error.
// In earlier versions of Go, the returned string was used to derive
// the compiler and linker tool names, the default object file suffix,
// and the default linker output name. As of Go 1.5, those strings
// no longer vary by architecture; they are compile, link, .o, and a.out, respectively.
export function arch_char(goarch: string) -> (string, Error) {
    return ("?", errors::new("architecture letter no longer used"))
}
