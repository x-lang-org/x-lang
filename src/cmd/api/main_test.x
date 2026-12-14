// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This package computes the exported API of a set of Go packages.
// It is only a test, not a command, nor a usefully importable package.

// Translated from go1.27.5 src/cmd/api/main_test.go
module main

import bufio
import bytes
import encoding.json
import fmt
import go.ast
import go.build
import go.parser
import go.token
import go.types
import internal.buildcfg
import internal.testenv
import io
import log
import os
import os.exec
import path.filepath
import regexp
import runtime
import slices
import strconv
import strings
import sync
import testing

const VERBOSE = false

function go_cmd() -> string {
    let mutable exe_suffix: string = ""
    if runtime::GOOS == "windows" {
        exe_suffix = ".exe"
    }
    let path = filepath::join(testenv::goroot(nil), "bin", "go" + exe_suffix)
    {
        let (_, err) = os::stat(path)
        if err == nil {
            return path
        }
    }
    return "go"
}

// contexts are the default contexts which are scanned.
let contexts: [&build::Context] = [
    &build::Context { goos: "linux", goarch: "386", cgo_enabled: true },
    &build::Context { goos: "linux", goarch: "386" },
    &build::Context { goos: "linux", goarch: "amd64", cgo_enabled: true },
    &build::Context { goos: "linux", goarch: "amd64" },
    &build::Context { goos: "linux", goarch: "arm", cgo_enabled: true },
    &build::Context { goos: "linux", goarch: "arm" },
    &build::Context { goos: "darwin", goarch: "amd64", cgo_enabled: true },
    &build::Context { goos: "darwin", goarch: "amd64" },
    &build::Context { goos: "darwin", goarch: "arm64", cgo_enabled: true },
    &build::Context { goos: "darwin", goarch: "arm64" },
    &build::Context { goos: "windows", goarch: "amd64" },
    &build::Context { goos: "windows", goarch: "386" },
    &build::Context { goos: "freebsd", goarch: "386", cgo_enabled: true },
    &build::Context { goos: "freebsd", goarch: "386" },
    &build::Context { goos: "freebsd", goarch: "amd64", cgo_enabled: true },
    &build::Context { goos: "freebsd", goarch: "amd64" },
    &build::Context { goos: "freebsd", goarch: "arm", cgo_enabled: true },
    &build::Context { goos: "freebsd", goarch: "arm" },
    &build::Context { goos: "freebsd", goarch: "arm64", cgo_enabled: true },
    &build::Context { goos: "freebsd", goarch: "arm64" },
    &build::Context { goos: "freebsd", goarch: "riscv64", cgo_enabled: true },
    &build::Context { goos: "freebsd", goarch: "riscv64" },
    &build::Context { goos: "netbsd", goarch: "386", cgo_enabled: true },
    &build::Context { goos: "netbsd", goarch: "386" },
    &build::Context { goos: "netbsd", goarch: "amd64", cgo_enabled: true },
    &build::Context { goos: "netbsd", goarch: "amd64" },
    &build::Context { goos: "netbsd", goarch: "arm", cgo_enabled: true },
    &build::Context { goos: "netbsd", goarch: "arm" },
    &build::Context { goos: "netbsd", goarch: "arm64", cgo_enabled: true },
    &build::Context { goos: "netbsd", goarch: "arm64" },
    &build::Context { goos: "openbsd", goarch: "386", cgo_enabled: true },
    &build::Context { goos: "openbsd", goarch: "386" },
    &build::Context { goos: "openbsd", goarch: "amd64", cgo_enabled: true },
    &build::Context { goos: "openbsd", goarch: "amd64" }
]

function context_name(c: &build::Context) -> string {
    let mutable s = c.goos + "-" + c.goarch
    if c.cgo_enabled {
        s += "-cgo"
    }
    if c.dir != "" {
        s += fmt::sprintf(" [%s]", c.dir)
    }
    return s
}

let mutable internal_pkg = regexp::must_compile("(^|/)internal($|/)")

let mutable exit_code = 0

export function check(mutable t: &testing::T) {
    let (check_files, err) = filepath::glob(filepath::join(testenv::goroot(t), "api/go1*.txt"))
    if err != nil {
        t.fatal(err)
    }
    let mutable next_files: [string] = nil
    {
        let v = runtime::version()
        if strings::contains(v, "devel") or strings::contains(v, "beta") {
            let (next, err) = filepath::glob(filepath::join(testenv::goroot(t), "api/next/*.txt"))
            if err != nil {
                t.fatal(err)
            }
            next_files = next
        }
    }
    for c in contexts {
        c.compiler = build::default.compiler
        let (mutable baseline, err) = buildcfg::parse_goexperiment(c.goos, c.goarch, "")
        if err != nil {
            t.fatal(err)
        }
        for exp in baseline.enabled() {
            c.tool_tags = c.tool_tags.appending("goexperiment." + exp)
        }
    }
    let mutable walkers = ([&Walker])::with_length(contexts.length())
    let mutable wg = sync::WaitGroup {}
    for (i, context) in contexts {
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            walkers[i] = new_walker(context, filepath::join(testenv::goroot(t), "src"))
        }() }
    }
    wg.wait()
    let mutable feature_ctx = ({string: {string: boolean}})::new()
    for w in walkers {
        for name in w.std_packages {
            let (pkg, err) = w.import_(name)
            {
                let (_, nogo) = try_as<&build::NoGoError>(err)
                if nogo {
                    continue
                }
            }
            if err != nil {
                log::fatalf("Import(%q): %v", name, err)
            }
            w.export(pkg)
        }
        let ctx_name = context_name(w.context)
        for f in w.features() {
            if feature_ctx[f] == nil {
                feature_ctx[f] = ({string: boolean})::new()
            }
            feature_ctx[f][ctx_name] = true
        }
    }
    let mutable features: [string] = nil
    for (f, cmap) in feature_ctx {
        if cmap.length() == contexts.length() {
            features = features.appending(f)
            continue
        }
        let comma = strings::index(f, ",")
        for cname in cmap.keys() {
            let f2 = fmt::sprintf("%s (%s)%s", f[..<comma], cname, f[comma..])
            features = features.appending(f2)
        }
    }
    let mutable bw = bufio::new_writer(os::stdout)
    defer bw.flush()
    let mutable required: [string] = nil
    for file in check_files {
        required = required.extend(file_features(file, need_approval(file)))
    }
    for file in next_files {
        required = required.extend(file_features(file, true))
    }
    let exception = file_features(filepath::join(testenv::goroot(t), "api/except.txt"), false)
    if exit_code == 1 {
        t.errorf("API database problems found")
    }
    if not compare_api(bw, features, required, exception) {
        t.errorf("API differences found")
    }
}

// Walker.export emits the exported package features.
function (mutable w: &Walker).export(mutable pkg: &ApiPackage) {
    if VERBOSE {
        log::println(pkg)
    }
    let pop = w.push_scope("pkg " + pkg.package.path())
    w.current = pkg
    w.collect_deprecated()
    let mutable scope = pkg.package.scope()
    for name in scope.names() {
        if token::is_exported(name) {
            w.emit_obj(scope.lookup(name))
        }
    }
    pop()
}

function set(items: [string]) -> {string: boolean} {
    let mutable s = ({string: boolean})::new()
    for v in items {
        s[v] = true
    }
    return s
}

let mutable space_parens_rx = regexp::must_compile(" \\(\\S+?\\)")

function feature_without_context(f: string) -> string {
    if not strings::contains(f, "(") {
        return f
    }
    return space_parens_rx.replace_all_string(f, "")
}

// port_removed reports whether the given port-specific API feature is
// okay to no longer exist because its port was removed.
function port_removed(feature: string) -> boolean {
    return strings::contains(feature, "(darwin-386)") or strings::contains(feature, "(darwin-386-cgo)")
}

function compare_api(w: io::Writer, mutable features: [string], mutable required: [string], exception: [string]) -> boolean {
    let mutable ok: boolean = false
    ok = true
    let feature_set = set(features)
    let exception_set = set(exception)
    slices::sort(features)
    slices::sort(required)
    let take = function(mutable sl: &[string]) -> string {
        let s = (*sl)[0]
        *sl = (*sl)[1..]
        return s
    }
    while features.length() > 0 or required.length() > 0 {
        when {
            features.length() == 0 or (required.length() > 0 and required[0] < features[0]) => {
                let feature = take(&required)
                if exception_set[feature] {
                } else if port_removed(feature) {
                } else if feature_set[feature_without_context(feature)] {
                } else {
                    fmt::fprintf(w, "-%s\n", feature)
                    ok = false
                }
            }
            required.length() == 0 or (features.length() > 0 and required[0] > features[0]) => {
                let new_feature = take(&features)
                fmt::fprintf(w, "+%s\n", new_feature)
                ok = false
            }
            _ => {
                take(&required)
                take(&features)
            }
        }
    }
    return ok
}

// alias_replacer applies type aliases to earlier API files,
// to avoid misleading negative results.
// This makes all the references to os.FileInfo in go1.txt
// be read as if they said fs.FileInfo, since os.FileInfo is now an alias.
// If there are many of these, we could do a more general solution,
// but for now the replacer is fine.
let mutable alias_replacer = strings::new_replacer("os.FileInfo", "fs.FileInfo", "os.FileMode", "fs.FileMode", "os.PathError", "fs.PathError")

function file_features(filename: string, need_approval: boolean) -> [string] {
    let (bs, err) = os::read_file(filename)
    if err != nil {
        log::fatal(err)
    }
    let mutable s = bs as string
    if strings::contains(s, "\r") {
        log::printf("%s: contains CRLFs", filename)
        exit_code = 1
    }
    if filepath::base(filename) == "go1.4.txt" {
    } else if strings::has_prefix(s, "\n") or strings::contains(s, "\n\n") {
        log::printf("%s: contains a blank line", filename)
        exit_code = 1
    }
    if s == "" {
        log::printf("%s: empty file", filename)
        exit_code = 1
    } else if s[s.length() - 1] != '\n' {
        log::printf("%s: missing final newline", filename)
        exit_code = 1
    }
    s = alias_replacer.replace(s)
    let lines = strings::split(s, "\n")
    let mutable nonblank: [string] = nil
    for (i, line) in lines {
        line = strings::trim_space(line)
        if line == "" or strings::has_prefix(line, "#") {
            continue
        }
        if need_approval {
            let (feature, approval, ok) = strings::cut(line, "#")
            if not ok {
                log::printf("%s:%d: missing proposal approval\n", filename, i + 1)
                exit_code = 1
            } else {
                let (_, err) = strconv::atoi(approval)
                if err != nil {
                    log::printf("%s:%d: malformed proposal approval #%s\n", filename, i + 1, approval)
                    exit_code = 1
                }
            }
            line = strings::trim_space(feature)
        } else {
            if strings::contains(line, " #") {
                log::printf("%s:%d: unexpected approval\n", filename, i + 1)
                exit_code = 1
            }
        }
        nonblank = nonblank.appending(line)
    }
    return nonblank
}

let fset = token::new_file_set()

export struct Walker {
    context: &build::Context,
    root: string,
    scope: [string],
    current: &ApiPackage,
    deprecated: {token::Pos: boolean},
    features_field: {string: boolean},
    imported: {string: &ApiPackage},
    std_packages: [string],
    import_map: {string: {string: string}},
    import_dir: {string: string},
}

export function new_walker(context: &build::Context, root: string) -> &Walker {
    let mutable w = &Walker {
        context: context,
        root: root,
        features_field: ({string: boolean})::new(),
        imported: { "unsafe": &ApiPackage { package: types::unsafe } },
    }
    w.load_imports()
    return w
}

export function (w: &Walker).features() -> [string] {
    let mutable fs: [string] = nil
    for f in w.features_field.keys() {
        fs = fs.appending(f)
    }
    slices::sort(fs)
    return fs
}

let mutable parsed_file_cache = ({string: &ast::File})::new()

function (w: &Walker).parse_file(dir: string, file: string) -> (&ast::File, Error) {
    let filename = filepath::join(dir, file)
    {
        let f = parsed_file_cache[filename]
        if f != nil {
            return (f, nil)
        }
    }
    let (f, err) = parser::parse_file(fset, filename, nil, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        return (nil, err)
    }
    parsed_file_cache[filename] = f
    return (f, nil)
}

// Disable before debugging non-obvious errors from the type-checker.
const USE_PKG_CACHE = true

let mutable pkg_cache = ({string: &ApiPackage})::new()

let mutable pkg_tags = ({string: [string]})::new()

// tag_key returns the tag-based key to use in the pkgCache.
// It is a comma-separated string; the first part is dir, the rest tags.
// The satisfied tags are derived from context but only those that
// matter (the ones listed in the tags argument plus GOOS and GOARCH) are used.
// The tags list, which came from go/build's Package.AllTags,
// is known to be sorted.
function tag_key(dir: string, context: &build::Context, mutable tags: [string]) -> string {
    let mutable ctags = { context.goos: true, context.goarch: true }
    if context.cgo_enabled {
        ctags["cgo"] = true
    }
    for tag in context.build_tags {
        ctags[tag] = true
    }
    let mutable key = dir
    tags = tags.appending_all([context.goos, context.goarch])
    slices::sort(tags)
    for tag in tags {
        if ctags[tag] {
            key += "," + tag
            ctags[tag] = false
        }
    }
    return key
}

struct ListImports {
    std_packages: [string],
    import_dir: {string: string},
    import_map: {string: {string: string}},
}

let mutable list_cache: sync::Map

// list_sem is a semaphore restricting concurrent invocations of 'go list'. 'go
// list' has its own internal concurrency, so we use a hard-coded constant (to
// allow the I/O-intensive phases of 'go list' to overlap) instead of scaling
// all the way up to GOMAXPROCS.
let list_sem = Channel<SemToken>::new(2)

struct SemToken {}

// Walker.load_imports populates w with information about the packages in the standard
// library and the packages they themselves import in w's build context.
// The source import path and expanded import path are identical except for vendored packages.
// For example, on return:
// w.importMap["math"] = "math"
// w.importDir["math"] = "<goroot>/src/math"
// w.importMap["golang.org/x/net/route"] = "vendor/golang.org/x/net/route"
// w.importDir["vendor/golang.org/x/net/route"] = "<goroot>/src/vendor/golang.org/x/net/route"
// Since the set of packages that exist depends on context, the result of
// loadImports also depends on context. However, to improve test running time
// the configuration for each environment is cached across runs.
function (mutable w: &Walker).load_imports() {
    if w.context == nil {
        return
    }
    let name = context_name(w.context)
    let (mutable imports, ok) = list_cache.load(name)
    if not ok {
        list_sem.send(SemToken {})
        defer function() {
            list_sem.receive()
        }()
        let mutable cmd = exec::command(go_cmd(), "list", "-e", "-deps", "-json", "std")
        cmd.env = list_env(w.context)
        if w.context.dir != "" {
            cmd.dir = w.context.dir
        }
        cmd.stderr = os::stderr
        let (out, err) = cmd.output()
        if err != nil {
            log::fatalf("loading imports: %v\n%s", err, out)
        }
        let mutable std_packages: [string] = nil
        let mutable import_map = ({string: {string: string}})::new()
        let mutable import_dir = ({string: string})::new()
        let mutable dec = json::new_decoder(bytes::new_reader(out))
        loop {
            let mutable pkg = struct { export import_path: string, export dir: string, export import_map: {string: string}, export standard: boolean } {}
            let err = dec.decode(&pkg)
            if err == io::eof {
                break
            }
            if err != nil {
                log::fatalf("go list: invalid output: %v", err)
            }
            {
                let ip = pkg.import_path
                if pkg.standard and ip != "unsafe" and not strings::has_prefix(ip, "vendor/") and not internal_pkg.match_string(ip) {
                    std_packages = std_packages.appending(ip)
                }
            }
            import_dir[pkg.import_path] = pkg.dir
            if pkg.import_map.length() > 0 {
                import_map[pkg.dir] = ({string: string})::with_capacity(pkg.import_map.length())
            }
            for (k, v) in pkg.import_map {
                import_map[pkg.dir][k] = v
            }
        }
        slices::sort(std_packages)
        imports = ListImports { std_packages: std_packages, import_map: import_map, import_dir: import_dir }
        (imports, _) = list_cache.load_or_store(name, imports)
    }
    let li = assert_as<ListImports>(imports)
    w.std_packages = li.std_packages
    w.import_dir = li.import_dir
    w.import_map = li.import_map
}

// list_env returns the process environment to use when invoking 'go list' for
// the given context.
function list_env(c: &build::Context) -> [string] {
    if c == nil {
        return os::environ()
    }
    let mutable environ = os::environ().appending_all(["GOOS=" + c.goos, "GOARCH=" + c.goarch])
    if c.cgo_enabled {
        environ = environ.appending("CGO_ENABLED=1")
    } else {
        environ = environ.appending("CGO_ENABLED=0")
    }
    return environ
}

struct ApiPackage {
    export package: &types::Package,
    export files: [&ast::File],
}

export function (self_recv: ApiPackage).complete() -> boolean {
    return self_recv.package.complete()
}

export function (self_recv: ApiPackage).go_version() -> string {
    return self_recv.package.go_version()
}

export function (self_recv: ApiPackage).imports() -> [&types::Package] {
    return self_recv.package.imports()
}

export function (self_recv: ApiPackage).mark_complete() {
    self_recv.package.mark_complete()
}

export function (self_recv: ApiPackage).name() -> string {
    return self_recv.package.name()
}

export function (self_recv: ApiPackage).path() -> string {
    return self_recv.package.path()
}

export function (self_recv: ApiPackage).scope() -> &types::Scope {
    return self_recv.package.scope()
}

export function (self_recv: ApiPackage).set_imports(list: [&types::Package]) {
    self_recv.package.set_imports(list)
}

export function (self_recv: ApiPackage).set_name(name: string) {
    self_recv.package.set_name(name)
}

export function (self_recv: ApiPackage).string() -> string {
    return self_recv.package.string()
}

// Importing is a sentinel taking the place in Walker.imported
// for a package that is in the process of being imported.
let mutable importing: ApiPackage

// Walker.import implements types.Importer.
export function (mutable w: &Walker).import(name: string) -> (&types::Package, Error) {
    return w.import_from(name, "", 0)
}

// Walker.import_from implements types.ImporterFrom.
export function (mutable w: &Walker).import_from(from_path: string, from_dir: string, mode: types::ImportMode) -> (&types::Package, Error) {
    let (pkg, err) = w.import_from_inner(from_path, from_dir, mode)
    if err != nil {
        return (nil, err)
    }
    return (pkg.package, nil)
}

function (mutable w: &Walker).import_(name: string) -> (&ApiPackage, Error) {
    return w.import_from_inner(name, "", 0)
}

function (mutable w: &Walker).import_from_inner(from_path: string, from_dir: string, mode: types::ImportMode) -> (&ApiPackage, Error) {
    let mutable name = from_path
    {
        let (canonical, ok) = w.import_map[from_dir][from_path]
        if ok {
            name = canonical
        }
    }
    let mutable pkg = w.imported[name]
    if pkg != nil {
        if pkg == &importing {
            log::fatalf("cycle importing package %q", name)
        }
        return (pkg, nil)
    }
    w.imported[name] = &importing
    let mutable dir = w.import_dir[name]
    if dir == "" {
        dir = filepath::join(w.root, filepath::from_slash(name))
    }
    {
        let (fi, err) = os::stat(dir)
        if err != nil or not fi.is_dir() {
            log::panicf("no source in tree for import %q (from import %s in %s): %v", name, from_path, from_dir, err)
        }
    }
    let mutable context = w.context
    if context == nil {
        context = &build::default
    }
    let mutable key: string = ""
    if USE_PKG_CACHE {
        {
            let (tags, ok) = pkg_tags[dir]
            if ok {
                key = tag_key(dir, context, tags)
                {
                    let pkg = pkg_cache[key]
                    if pkg != nil {
                        w.imported[name] = pkg
                        return (pkg, nil)
                    }
                }
            }
        }
    }
    let (info, mutable err) = context.import_dir(dir, 0)
    if err != nil {
        {
            let (_, nogo) = try_as<&build::NoGoError>(err)
            if nogo {
                return (nil, err)
            }
        }
        log::fatalf("pkg %q, dir %q: ScanDir: %v", name, dir, err)
    }
    if USE_PKG_CACHE {
        {
            let (_, ok) = pkg_tags[dir]
            if not ok {
                pkg_tags[dir] = info.all_tags
                key = tag_key(dir, context, info.all_tags)
            }
        }
    }
    let filenames = (nil as [string]).extend(info.go_files).extend(info.cgo_files)
    let mutable files: [&ast::File] = nil
    for file in filenames {
        let (f, err) = w.parse_file(dir, file)
        if err != nil {
            log::fatalf("error parsing package %s: %s", name, err)
        }
        files = files.appending(f)
    }
    let mutable sizes: types::Sizes = nil
    if w.context != nil {
        sizes = types::sizes_for(w.context.compiler, w.context.goarch)
    }
    let mutable conf = types::Config { ignore_func_bodies: true, fake_import_c: true, importer: w, sizes: sizes }
    let mutable tpkg: &types::Package = nil
    (tpkg, err) = conf.check(name, fset, files, nil)
    if err != nil {
        let mutable ctxt = "<no context>"
        if w.context != nil {
            ctxt = fmt::sprintf("%s-%s", w.context.goos, w.context.goarch)
        }
        log::fatalf("error typechecking package %s: %s (%s)", name, err, ctxt)
    }
    pkg = &ApiPackage { package: tpkg, files: files }
    if USE_PKG_CACHE {
        pkg_cache[key] = pkg
    }
    w.imported[name] = pkg
    return (pkg, nil)
}

// Walker.push_scope enters a new scope (walking a package, type, node, etc)
// and returns a function that will leave the scope (with sanity checking
// for mismatched pushes & pops)
function (mutable w: &Walker).push_scope(name: string) -> () -> unit {
    w.scope = w.scope.appending(name)
    return function() {
        if w.scope.length() == 0 {
            log::fatalf("attempt to leave scope %q with empty scope list", name)
        }
        if w.scope[w.scope.length() - 1] != name {
            log::fatalf("attempt to leave scope %q, but scope is currently %#v", name, w.scope)
        }
        w.scope = w.scope[..<w.scope.length() - 1]
    }
}

function sorted_method_names(mutable typ: &types::Interface) -> [string] {
    let n = typ.num_methods()
    let mutable list = ([string])::with_length(n)
    for i in 0..<list.length() {
        list[i] = typ.method(i).name()
    }
    slices::sort(list)
    return list
}

// Walker.sorted_embeddeds returns constraint types embedded in an
// interface. It does not include embedded interface types or methods.
function (mutable w: &Walker).sorted_embeddeds(mutable typ: &types::Interface) -> [string] {
    let n = typ.num_embeddeds()
    let mutable list = ([string])::with_capacity(n)
    {
        let mutable i = 0
        while i < n {
            let emb = typ.embedded_type(i)
            when emb is {
                &types::Interface as emb => {
                    list = list.extend(w.sorted_embeddeds(emb))
                }
                &types::Union as emb => {
                    let mutable buf = bytes::Buffer {}
                    let nu = emb.len()
                    {
                        let mutable i = 0
                        while i < nu {
                            if i > 0 {
                                buf.write_string(" | ")
                            }
                            let mutable term = emb.term(i)
                            if term.tilde() {
                                buf.write_byte('~')
                            }
                            w.write_type(&buf, term.type())
                            i += 1
                        }
                    }
                    list = list.appending(buf.string())
                }
            }
            i += 1
        }
    }
    slices::sort(list)
    return list
}

function (mutable w: &Walker).write_type(mutable buf: &bytes::Buffer, typ: types::Type) {
    {
        let typ = typ
        when typ is {
            &types::Basic as typ => {
                let mutable s = typ.name()
                when typ.kind() is {
                    types::UNSAFE_POINTER => {
                        s = "unsafe.Pointer"
                    }
                    types::UNTYPED_BOOL => {
                        s = "ideal-bool"
                    }
                    types::UNTYPED_INT => {
                        s = "ideal-int"
                    }
                    types::UNTYPED_RUNE => {
                        s = "ideal-char"
                    }
                    types::UNTYPED_FLOAT => {
                        s = "ideal-float"
                    }
                    types::UNTYPED_COMPLEX => {
                        s = "ideal-complex"
                    }
                    types::UNTYPED_STRING => {
                        s = "ideal-string"
                    }
                    types::UNTYPED_NIL => {
                        panic("should never see untyped nil type")
                    }
                    _ => {
                        when s is {
                            "byte" => {
                                s = "uint8"
                            }
                            "rune" => {
                                s = "int32"
                            }
                        }
                    }
                }
                buf.write_string(s)
            }
            &types::Array as typ => {
                fmt::fprintf(buf, "[%d]", typ.len())
                w.write_type(buf, typ.elem())
            }
            &types::Slice as typ => {
                buf.write_string("[]")
                w.write_type(buf, typ.elem())
            }
            &types::Struct => {
                buf.write_string("struct")
            }
            &types::Pointer as typ => {
                buf.write_byte('*')
                w.write_type(buf, typ.elem())
            }
            &types::Tuple => {
                panic("should never see a tuple type")
            }
            &types::Signature as typ => {
                buf.write_string("func")
                w.write_signature(buf, typ)
            }
            &types::Interface as typ => {
                buf.write_string("interface{")
                if typ.num_methods() > 0 or typ.num_embeddeds() > 0 {
                    buf.write_byte(' ')
                }
                if typ.num_methods() > 0 {
                    buf.write_string(strings::join(sorted_method_names(typ), ", "))
                }
                if typ.num_embeddeds() > 0 {
                    buf.write_string(strings::join(w.sorted_embeddeds(typ), ", "))
                }
                if typ.num_methods() > 0 or typ.num_embeddeds() > 0 {
                    buf.write_byte(' ')
                }
                buf.write_string("}")
            }
            &types::Map as typ => {
                buf.write_string("map[")
                w.write_type(buf, typ.key())
                buf.write_byte(']')
                w.write_type(buf, typ.elem())
            }
            &types::Chan as typ => {
                let mutable s: string = ""
                when typ.dir() is {
                    types::SEND_ONLY => {
                        s = "chan<- "
                    }
                    types::RECV_ONLY => {
                        s = "<-chan "
                    }
                    types::SEND_RECV => {
                        s = "chan "
                    }
                    _ => {
                        panic("unreachable")
                    }
                }
                buf.write_string(s)
                w.write_type(buf, typ.elem())
            }
            &types::Alias as typ => {
                w.write_type(buf, types::unalias(typ))
            }
            &types::Named as typ => {
                let mutable obj = typ.obj()
                let mutable pkg = obj.pkg()
                if pkg != nil and pkg != w.current.package {
                    buf.write_string(pkg.name())
                    buf.write_byte('.')
                }
                buf.write_string(typ.obj().name())
                {
                    let mutable targs = typ.type_args()
                    if targs.len() > 0 {
                        buf.write_byte('[')
                        {
                            let mutable i = 0
                            while i < targs.len() {
                                if i > 0 {
                                    buf.write_string(", ")
                                }
                                w.write_type(buf, targs.at(i))
                                i += 1
                            }
                        }
                        buf.write_byte(']')
                    }
                }
            }
            &types::TypeParam as typ => {
                fmt::fprintf(buf, "$%d", typ.index())
            }
            _ => {
                panic(fmt::sprintf("unknown type %T", typ))
            }
        }
    }
}

function (mutable w: &Walker).write_signature(mutable buf: &bytes::Buffer, mutable sig: &types::Signature) {
    {
        let tparams = sig.type_params()
        if tparams != nil {
            w.write_type_params(buf, tparams, true)
        }
    }
    w.write_params(buf, sig.params(), sig.variadic())
    {
        let mutable res = sig.results()
        when res.len() is {
            0 => {
            }
            1 => {
                buf.write_byte(' ')
                w.write_type(buf, res.at(0).type())
            }
            _ => {
                buf.write_byte(' ')
                w.write_params(buf, res, false)
            }
        }
    }
}

function (mutable w: &Walker).write_type_params(mutable buf: &bytes::Buffer, mutable tparams: &types::TypeParamList, with_constraints: boolean) {
    buf.write_byte('[')
    let c = tparams.len()
    {
        let mutable i = 0
        while i < c {
            if i > 0 {
                buf.write_string(", ")
            }
            let mutable tp = tparams.at(i)
            w.write_type(buf, tp)
            if with_constraints {
                buf.write_byte(' ')
                w.write_type(buf, tp.constraint())
            }
            i += 1
        }
    }
    buf.write_byte(']')
}

function (mutable w: &Walker).write_params(mutable buf: &bytes::Buffer, mutable t: &types::Tuple, variadic: boolean) {
    buf.write_byte('(')
    {
        let mutable i = 0
        let n = t.len()
        while i < n {
            if i > 0 {
                buf.write_string(", ")
            }
            let mutable typ = t.at(i).type()
            if variadic and i + 1 == n {
                buf.write_string("...")
                typ = (assert_as<&types::Slice>(typ)).elem()
            }
            w.write_type(buf, typ)
            i += 1
        }
    }
    buf.write_byte(')')
}

function (mutable w: &Walker).type_string(typ: types::Type) -> string {
    let mutable buf = bytes::Buffer {}
    w.write_type(&buf, typ)
    return buf.string()
}

function (mutable w: &Walker).signature_string(sig: &types::Signature) -> string {
    let mutable buf = bytes::Buffer {}
    w.write_signature(&buf, sig)
    return buf.string()
}

function (mutable w: &Walker).emit_obj(obj: types::Object) {
    {
        let obj = obj
        when obj is {
            &types::Const as obj => {
                if w.is_deprecated(obj) {
                    w.emitf("const %s //deprecated", obj.name())
                }
                w.emitf("const %s %s", obj.name(), w.type_string(obj.type()))
                let x = obj.val()
                let short = x.string()
                let exact = x.exact_string()
                if short == exact {
                    w.emitf("const %s = %s", obj.name(), short)
                } else {
                    w.emitf("const %s = %s  // %s", obj.name(), short, exact)
                }
            }
            &types::Var as obj => {
                if w.is_deprecated(obj) {
                    w.emitf("var %s //deprecated", obj.name())
                }
                w.emitf("var %s %s", obj.name(), w.type_string(obj.type()))
            }
            &types::TypeName as obj => {
                w.emit_type(obj)
            }
            &types::Func as obj => {
                w.emit_func(obj)
            }
            _ => {
                panic("unknown object: " + obj.string())
            }
        }
    }
}

function (mutable w: &Walker).emit_type(mutable obj: &types::TypeName) {
    let mutable name = obj.name()
    if w.is_deprecated(obj) {
        w.emitf("type %s //deprecated", name)
    }
    let typ = obj.type()
    if obj.is_alias() {
        w.emitf("type %s = %s", name, w.type_string(typ))
        return
    }
    {
        let tparams = (assert_as<&types::Named>(obj.type())).type_params()
        if tparams != nil {
            let mutable buf = bytes::Buffer {}
            buf.write_string(name)
            w.write_type_params(&buf, tparams, true)
            name = buf.string()
        }
    }
    {
        let typ = typ.underlying()
        when typ is {
            &types::Struct as typ => {
                w.emit_struct_type(name, typ)
            }
            &types::Interface as typ => {
                w.emit_iface_type(name, typ)
                return
            }
            _ => {
                w.emitf("type %s %s", name, w.type_string(typ.underlying()))
            }
        }
    }
    let mutable method_names: {string: boolean} = nil
    let mutable vset = types::new_method_set(typ)
    {
        let mutable i = 0
        let n = vset.len()
        while i < n {
            let mutable m = vset.at(i)
            if m.obj().exported() {
                w.emit_method(m)
                if method_names == nil {
                    method_names = ({string: boolean})::new()
                }
                method_names[m.obj().name()] = true
            }
            i += 1
        }
    }
    let mutable pset = types::new_method_set(types::new_pointer(typ))
    {
        let mutable i = 0
        let n = pset.len()
        while i < n {
            let mutable m = pset.at(i)
            if m.obj().exported() and not method_names[m.obj().name()] {
                w.emit_method(m)
            }
            i += 1
        }
    }
}

function (mutable w: &Walker).emit_struct_type(name: string, mutable typ: &types::Struct) {
    let type_struct = fmt::sprintf("type %s struct", name)
    w.emitf("%s", type_struct)
    defer w.push_scope(type_struct)()
    {
        let mutable i = 0
        while i < typ.num_fields() {
            let mutable f = typ.field(i)
            if not f.exported() {
                i += 1
                continue
            }
            let typ = f.type()
            if f.anonymous() {
                if w.is_deprecated(f) {
                    w.emitf("embedded %s //deprecated", w.type_string(typ))
                }
                w.emitf("embedded %s", w.type_string(typ))
                i += 1
                continue
            }
            if w.is_deprecated(f) {
                w.emitf("%s //deprecated", f.name())
            }
            w.emitf("%s %s", f.name(), w.type_string(typ))
            i += 1
        }
    }
}

function (mutable w: &Walker).emit_iface_type(name: string, typ: &types::Interface) {
    let pop = w.push_scope("type " + name + " interface")
    let mutable method_names: [string] = nil
    let mutable complete = true
    let mutable mset = types::new_method_set(typ)
    {
        let mutable i = 0
        let n = mset.len()
        while i < n {
            let mutable m = assert_as<&types::Func>(mset.at(i).obj())
            if not m.exported() {
                complete = false
                i += 1
                continue
            }
            method_names = method_names.appending(m.name())
            if w.is_deprecated(m) {
                w.emitf("%s //deprecated", m.name())
            }
            w.emitf("%s%s", m.name(), w.signature_string(m.signature()))
            i += 1
        }
    }
    if not complete {
        w.emitf("unexported methods")
    }
    pop()
    if not complete {
        return
    }
    if method_names.length() == 0 {
        w.emitf("type %s interface {}", name)
        return
    }
    slices::sort(method_names)
    w.emitf("type %s interface { %s }", name, strings::join(method_names, ", "))
}

function (mutable w: &Walker).emit_func(mutable f: &types::Func) {
    let mutable sig = f.signature()
    if sig.recv() != nil {
        panic("method considered a regular function: " + f.string())
    }
    if w.is_deprecated(f) {
        w.emitf("func %s //deprecated", f.name())
    }
    w.emitf("func %s%s", f.name(), w.signature_string(sig))
}

function (mutable w: &Walker).emit_method(mutable m: &types::Selection) {
    let mutable sig = assert_as<&types::Signature>(m.type())
    let recv = sig.recv().type()
    if true {
        let mutable base = recv
        {
            let (mutable p, _) = try_as<&types::Pointer>(recv)
            if p != nil {
                base = p.elem()
            }
        }
        {
            let mutable obj = (assert_as<&types::Named>(base)).obj()
            if not obj.exported() {
                log::fatalf("exported method with unexported receiver base type: %s", m)
            }
        }
    }
    let mutable tps = ""
    {
        let rtp = sig.recv_type_params()
        if rtp != nil {
            let mutable buf = bytes::Buffer {}
            w.write_type_params(&buf, rtp, false)
            tps = buf.string()
        }
    }
    if w.is_deprecated(m.obj()) {
        w.emitf("method (%s%s) %s //deprecated", w.type_string(recv), tps, m.obj().name())
    }
    w.emitf("method (%s%s) %s%s", w.type_string(recv), tps, m.obj().name(), w.signature_string(sig))
}

function (mutable w: &Walker).emitf(format: string, args: [any]...) {
    let f = strings::join(w.scope, ", ") + ", " + fmt::sprintf(format, args...)
    if strings::contains(f, "\n") {
        panic("feature contains newlines: " + f)
    }
    {
        let (_, dup) = w.features_field[f]
        if dup {
            panic("duplicate feature inserted: " + f)
        }
    }
    w.features_field[f] = true
    if VERBOSE {
        log::printf("feature: %s", f)
    }
}

function need_approval(filename: string) -> boolean {
    let name = filepath::base(filename)
    if name == "go1.txt" {
        return false
    }
    let minor = strings::trim_suffix(strings::trim_prefix(name, "go1."), ".txt")
    let (n, err) = strconv::atoi(minor)
    if err != nil {
        log::fatalf("unexpected api file: %v", name)
    }
    return n >= 19
}

function (mutable w: &Walker).collect_deprecated() {
    let is_deprecated = function(mutable doc: &ast::CommentGroup) -> boolean {
        let text = doc.text()
        return strings::has_prefix(text, "Deprecated: ") or strings::contains(text, "\n\nDeprecated: ") or strings::has_prefix(text, "Deprecated:\n") or strings::contains(text, "\n\nDeprecated:\n")
    }
    w.deprecated = ({token::Pos: boolean})::new()
    let mark = function(mutable id: &ast::Ident) {
        if id != nil {
            w.deprecated[id.pos()] = true
        }
    }
    for file in w.current.files {
        ast::inspect(file, function(n: ast::Node) -> boolean {
            when n is {
                &ast::File as n => {
                    if is_deprecated(n.doc) {
                        mark(n.name)
                    }
                    return true
                }
                &ast::GenDecl as n => {
                    if is_deprecated(n.doc) {
                        for spec in n.specs {
                            when spec is {
                                &ast::ValueSpec as spec => {
                                    for id in spec.names {
                                        mark(id)
                                    }
                                }
                                &ast::TypeSpec as spec => {
                                    mark(spec.name)
                                }
                            }
                        }
                    }
                    return true
                }
                &ast::FuncDecl as n => {
                    if is_deprecated(n.doc) {
                        mark(n.name)
                    }
                    return false
                }
                &ast::TypeSpec as n => {
                    if is_deprecated(n.doc) {
                        mark(n.name)
                    }
                    return true
                }
                &ast::StructType => {
                    return true
                }
                &ast::InterfaceType => {
                    return true
                }
                &ast::FieldList => {
                    return true
                }
                &ast::ValueSpec as n => {
                    if is_deprecated(n.doc) {
                        for id in n.names {
                            mark(id)
                        }
                    }
                    return false
                }
                &ast::Field as n => {
                    if is_deprecated(n.doc) {
                        for id in n.names {
                            mark(id)
                        }
                        if n.names.length() == 0 {
                            let mutable typ = n.type
                            {
                                let (ptr, ok) = try_as<&ast::StarExpr>(typ)
                                if ok {
                                    typ = ptr.x
                                }
                            }
                            {
                                let (id, ok) = try_as<&ast::Ident>(typ)
                                if ok {
                                    mark(id)
                                }
                            }
                        }
                    }
                    return false
                }
                _ => {
                    return false
                }
            }
        })
    }
}

function (w: &Walker).is_deprecated(obj: types::Object) -> boolean {
    return w.deprecated[obj.pos()]
}
