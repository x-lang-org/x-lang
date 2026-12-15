// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Action graph creation (planning).

// X 0.0.1 — src/cmd/go/internal/work/action.x
module work

import bufio
import bytes
import cmd.internal.cov.covcmd
import cmd.internal.par
import container.heap
import context
import debug.elf
import encoding.json
import fmt
import internal.platform
import os
import path.filepath
import slices
import strings
import sync
import time
import cmd.go.internal.base
import cmd.go.internal.cache
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.modload
import cmd.go.internal.str
import cmd.go.internal.trace
import cmd.internal.buildid
import cmd.internal.robustio

// A Builder holds global state about a build.
// It does not hold per-package state, because we
// build packages in parallel, and the builder is shared.
export struct Builder {
    export work_dir: string,
    get_vendor_dir: () -> string,
    action_cache: {CacheKey: &Action},
    flag_cache: {[string; 2]: boolean},
    gcc_compiler_id_cache: {string: cache::ActionID},
    export is_cmd_list: boolean,
    export need_error: boolean,
    export need_export: boolean,
    export need_compiled_go_files: boolean,
    export allow_errors: boolean,
    objdir_seq: integer,
    pkg_seq: integer,
    background_sh: &Shell,
    exec: sync::Mutex,
    ready_sema: Channel<boolean>,
    ready: ActionQueue,
    id: sync::Mutex,
    tool_id_cache: par::Cache<string, string>,
    gcc_tool_id_cache: {string: string},
    build_id_cache: {string: string},
}

// An Actor runs an action.
export interface Actor {
    function act(_: &Builder, _: context::Context, _: &Action) -> Error
}

// An ActorFunc is an Actor that calls the function.
export type ActorFunc = (&Builder, context::Context, &Action) -> Error

export function (f: ActorFunc).act(b: &Builder, ctx: context::Context, a: &Action) -> Error {
    return f(b, ctx, a)
}

// An Action represents a single action in the action graph.
export struct Action {
    export mode: string,
    export package: &load::Package,
    export deps: [&Action],
    export actor: Actor,
    export ignore_fail: boolean,
    export test_output: &bytes::Buffer,
    export args: [string],
    export provider: any,
    triggers: [&Action],
    buggy_install: boolean,
    export try_cache: (&Builder, &Action, &Action) -> boolean,
    export cache_executable: boolean,
    export objdir: string,
    export target: string,
    built: string,
    cached_executable_field: string,
    action_id: cache::ActionID,
    build_id_field: string,
    export vetx_only: boolean,
    need_vet: boolean,
    need_build: boolean,
    need_fix: boolean,
    vet_cfg: &VetConfig,
    export fix_archive: string,
    output: [byte],
    sh: &Shell,
    pending: integer,
    priority: integer,
    export failed: &Action,
    json: &ActionJSON,
    non_go_overlay: {string: string},
    trace_span: &trace::Span,
}

// Action.build_action_id returns the action ID section of a's build ID.
export function (a: &Action).build_action_id() -> string {
    return action_id(a.build_id_field)
}

// Action.build_content_id returns the content ID section of a's build ID.
export function (a: &Action).build_content_id() -> string {
    return content_id(a.build_id_field)
}

// Action.build_id returns a's build ID.
export function (a: &Action).build_id() -> string {
    return a.build_id_field
}

// Action.built_target returns the actual file that was built. This differs
// from Target when the result was cached.
export function (a: &Action).built_target() -> string {
    return a.built
}

// Action.cached_executable returns the cached executable, if CacheExecutable
// was set and the executable could be cached, and "" otherwise.
export function (a: &Action).cached_executable() -> string {
    return a.cached_executable_field
}

// An actionQueue is a priority queue of actions.
type ActionQueue = [&Action]

// Implement heap.Interface
export function (q: &ActionQueue).len() -> integer {
    return (*q).length()
}

export function (mutable q: &ActionQueue).swap(i: integer, j: integer) {
    ((*q)[i], (*q)[j]) = ((*q)[j], (*q)[i])
}

export function (q: &ActionQueue).less(i: integer, j: integer) -> boolean {
    return (*q)[i].priority < (*q)[j].priority
}

export function (mutable q: &ActionQueue).push(x: any) {
    *q = (*q).appending(assert_as<&Action>(x))
}

export function (mutable q: &ActionQueue).pop() -> any {
    let n = (*q).length() - 1
    let x = (*q)[n]
    *q = (*q)[..<n]
    return x
}

function (q: &ActionQueue).push_inner(mutable a: &Action) {
    if a.json != nil {
        a.json.time_ready = time::now()
    }
    heap::push(q, a)
}

function (q: &ActionQueue).pop_inner() -> &Action {
    return assert_as<&Action>(heap::pop(q))
}

struct ActionJSON {
    export id: integer,
    export mode: string,
    export package: string,
    export deps: [integer] `json:",omitempty"`,
    export ignore_fail: boolean `json:",omitempty"`,
    export args: [string] `json:",omitempty"`,
    export link: boolean `json:",omitempty"`,
    export objdir: string `json:",omitempty"`,
    export target: string `json:",omitempty"`,
    export priority: integer `json:",omitempty"`,
    export failed: boolean `json:",omitempty"`,
    export built: string `json:",omitempty"`,
    export vetx_only: boolean `json:",omitempty"`,
    export need_vet: boolean `json:",omitempty"`,
    export need_build: boolean `json:",omitempty"`,
    export action_id: string `json:",omitempty"`,
    export build_id: string `json:",omitempty"`,
    export time_ready: time::Time `json:",omitempty"`,
    export time_start: time::Time `json:",omitempty"`,
    export time_done: time::Time `json:",omitempty"`,
    export cmd: [string],
    export cmd_real: time::Duration `json:",omitempty"`,
    export cmd_user: time::Duration `json:",omitempty"`,
    export cmd_sys: time::Duration `json:",omitempty"`,
}

// CacheKey is the key for the action cache.
struct CacheKey {
    mode: string,
    p: &load::Package,
}

function action_graph_json(a: &Action) -> string {
    let mutable workq: [&Action] = nil
    let mutable in_workq = ({&Action: integer})::new()
    let add = function(a: &Action) {
        {
            let (_, ok) = in_workq[a]
            if ok {
                return
            }
        }
        in_workq[a] = workq.length()
        workq = workq.appending(a)
    }
    add(a)
    {
        let mutable i = 0
        while i < workq.length() {
            for dep in workq[i].deps {
                add(dep)
            }
            i += 1
        }
    }
    let mutable list = ([&ActionJSON])::with_capacity(workq.length())
    for (id, a) in workq {
        if a.json == nil {
            a.json = &ActionJSON {
                mode: a.mode,
                id: id,
                ignore_fail: a.ignore_fail,
                args: a.args,
                objdir: a.objdir,
                target: a.target,
                failed: a.failed != nil,
                priority: a.priority,
                built: a.built,
                vetx_only: a.vetx_only,
                need_build: a.need_build,
                need_vet: a.need_vet,
            }
            if a.package != nil {
                a.json.package = a.package.package_public.import_path
            }
            for a1 in a.deps {
                a.json.deps = a.json.deps.appending(in_workq[a1])
            }
        }
        list = list.appending(a.json)
    }
    let (js, err) = json::marshal_indent(list, "", "\t")
    if err != nil {
        fmt::fprintf(os::stderr, "go: writing debug action graph: %v\n", err)
        return ""
    }
    return js as string
}

// BuildMode specifies the build mode:
// are we just building things or also installing the results?
export type BuildMode = integer

export const MODE_BUILD: BuildMode = 0

export const MODE_INSTALL: BuildMode = 1

export const MODE_BUGGY_INSTALL: BuildMode = 2

export const MODE_VET_ONLY = 1 << 8

// new_builder returns a new Builder ready for use.
// If workDir is the empty string, NewBuilder creates a WorkDir if needed
// and arranges for it to be removed in case of an unclean exit.
// The caller must Close the builder explicitly to clean up the WorkDir
// before a clean exit.
export function new_builder(work_dir: string, get_vendor_dir: () -> string) -> &Builder {
    let mutable b = &Builder {}
    b.get_vendor_dir = get_vendor_dir
    b.action_cache = ({CacheKey: &Action})::new()
    b.gcc_tool_id_cache = ({string: string})::new()
    b.build_id_cache = ({string: string})::new()
    let mutable print_work_dir = false
    if work_dir != "" {
        b.work_dir = work_dir
    } else if cfg::build_n {
        b.work_dir = "$WORK"
    } else {
        if not build_init_started {
            panic("internal error: NewBuilder called before BuildInit")
        }
        let (mutable tmp, err) = os::mkdir_temp(cfg::getenv("GOTMPDIR"), "go-build")
        if err != nil {
            base::fatalf("go: creating work dir: %v", err)
        }
        if not filepath::is_abs(tmp) {
            let (abs, err) = filepath::abs(tmp)
            if err != nil {
                os::remove_all(tmp)
                base::fatalf("go: creating work dir: %v", err)
            }
            tmp = abs
        }
        b.work_dir = tmp
        builder_work_dirs.store(b, b.work_dir)
        print_work_dir = cfg::build_x or cfg::build_work
    }
    b.background_sh = new_shell(b.work_dir, nil)
    if print_work_dir {
        b.background_shell().printf("WORK=%s\n", b.work_dir)
    }
    {
        let err = check_goosarch_pair(cfg::goos, cfg::goarch)
        if err != nil {
            fmt::fprintf(os::stderr, "go: %v\n", err)
            base::set_exit_status(2)
            base::exit()
        }
    }
    for tag in cfg::build_context.build_tags {
        if strings::contains(tag, ",") {
            fmt::fprintf(os::stderr, "go: -tags space-separated list contains comma\n")
            base::set_exit_status(2)
            base::exit()
        }
    }
    return b
}

let mutable builder_work_dirs: sync::Map

export function (mutable b: &Builder).close() -> Error {
    let (wd, ok) = builder_work_dirs.load(b)
    if not ok {
        return nil
    }
    defer builder_work_dirs.delete(b)
    if b.work_dir != assert_as<string>(wd) {
        base::errorf("go: internal error: Builder WorkDir unexpectedly changed from %s to %s", wd, b.work_dir)
    }
    if not cfg::build_work {
        {
            let err = robustio::remove_all(b.work_dir)
            if err != nil {
                return err
            }
        }
    }
    b.work_dir = ""
    return nil
}

function close_builders() {
    let mutable leaked_builders = 0
    builder_work_dirs.range(function(bi: any, _: any) -> boolean {
        leaked_builders += 1
        {
            let err = (assert_as<&Builder>(bi)).close()
            if err != nil {
                base::error_val(err)
            }
        }
        return true
    })
    if leaked_builders > 0 and base::get_exit_status() == 0 {
        fmt::fprintf(os::stderr, "go: internal error: Builder leaked on successful exit\n")
        base::set_exit_status(1)
    }
}

export function check_goosarch_pair(goos: string, goarch: string) -> Error {
    if not platform::build_mode_supported(cfg::build_context.compiler, "default", goos, goarch) {
        return fmt::errorf("unsupported GOOS/GOARCH pair %s/%s", goos, goarch)
    }
    return nil
}

// Builder.new_objdir returns the name of a fresh object directory under b.WorkDir.
// It is up to the caller to call b.Mkdir on the result at an appropriate time.
// The result ends in a slash, so that file names in that directory
// can be constructed with direct string addition.
// NewObjdir must be called only from a single task at a time,
// so it is safe to call during action graph construction, but it must not
// be called during action graph execution.
export function (mutable b: &Builder).new_objdir() -> string {
    b.objdir_seq += 1
    return str::with_file_path_separator(filepath::join(b.work_dir, fmt::sprintf("b%03d", b.objdir_seq)))
}

// readpkglist returns the list of packages that were built into the shared library
// at shlibpath. For the native toolchain this list is stored, newline separated, in
// an ELF note with name "Go\x00\x00" and type 1. For GCCGO it is extracted from the
// .go_export section.
function readpkglist(s: &modload::Loader, shlibpath: string) -> [&load::Package] {
    let mutable pkgs: [&load::Package] = nil
    let mutable stk: load::ImportStack = nil
    if cfg::build_toolchain_name == "gccgo" {
        let (mutable f, mutable err) = elf::open(shlibpath)
        if err != nil {
            base::fatal(fmt::errorf("failed to open shared library: %v", err))
        }
        defer f.close()
        let mutable sect = f.section(".go_export")
        if sect == nil {
            base::fatal(fmt::errorf("%s: missing .go_export section", shlibpath))
        }
        let (data, _re_0_1) = sect.data()
        err = _re_0_1
        if err != nil {
            base::fatal(fmt::errorf("%s: failed to read .go_export section: %v", shlibpath, err))
        }
        let pkgpath = "pkgpath " as [byte]
        for line in bytes::split(data, ['\n']) {
            {
                let (mutable path, found) = bytes::cut_prefix(line, pkgpath)
                if found {
                    path = bytes::trim_suffix(path, [';'])
                    pkgs = pkgs.appending(load::load_package_with_flags(s, path as string, base::cwd(), &stk, nil, 0))
                }
            }
        }
    } else {
        let (pkglistbytes, err) = buildid::read_elf_note(shlibpath, "Go\x00\x00", 1)
        if err != nil {
            base::fatalf("readELFNote failed: %v", err)
        }
        let mutable scanner = bufio::new_scanner(bytes::new_buffer(pkglistbytes))
        while scanner.scan() {
            let t = scanner.text()
            pkgs = pkgs.appending(load::load_package_with_flags(s, t, base::cwd(), &stk, nil, 0))
        }
    }
    return pkgs
}

// Builder.cache_action looks up {mode, p} in the cache and returns the resulting action.
// If the cache has no such action, f() is recorded and returned.
// TODO(rsc): Change the second key from *load.Package to interface{},
// to make the caching in linkShared less awkward?
function (mutable b: &Builder).cache_action(mode: string, p: &load::Package, f: () -> &Action) -> &Action {
    let mutable a = b.action_cache[CacheKey { mode: mode, p: p }]
    if a == nil {
        a = f()
        b.action_cache[CacheKey { mode: mode, p: p }] = a
    }
    return a
}

// Builder.auto_action returns the "right" action for go build or go install of p.
export function (mutable b: &Builder).auto_action(s: &modload::Loader, mode: BuildMode, dep_mode: BuildMode, p: &load::Package) -> &Action {
    if p.package_public.name == "main" {
        return b.link_action(s, mode, dep_mode, p)
    }
    return b.compile_action(mode, dep_mode, p)
}

// BuildActor implements the Actor interface for package build
// actions. For most package builds this simply means invoking the
// *Builder.build method.
struct BuildActor {}

export function (ba: &BuildActor).act(mutable b: &Builder, ctx: context::Context, a: &Action) -> Error {
    return b.build(ctx, a)
}

// Builder.pgo_action_id computes the action ID for a preprocess PGO action.
function (mutable b: &Builder).pgo_action_id(input: string) -> cache::ActionID {
    let mutable h = cache::new_hash("preprocess PGO profile " + input)
    fmt::fprintf(h, "preprocess PGO profile\n")
    fmt::fprintf(h, "preprofile %s\n", b.tool_id("preprofile"))
    fmt::fprintf(h, "input %q\n", b.file_hash(input))
    return h.sum()
}

// PgoActor implements the Actor interface for preprocessing PGO profiles.
struct PgoActor {
    input: string,
}

export function (p: &PgoActor).act(mutable b: &Builder, ctx: context::Context, mutable a: &Action) -> Error {
    if b.use_cache(a, b.pgo_action_id(p.input), a.target, not b.is_cmd_list) or b.is_cmd_list {
        return nil
    }
    defer b.flush_output(a)
    let mutable sh = b.shell(a)
    {
        let err = sh.mkdir(a.objdir)
        if err != nil {
            return err
        }
    }
    {
        let err = sh.run(".", p.input, nil, cfg::build_toolexec, base::tool("preprofile"), "-o", a.target, "-i", p.input)
        if err != nil {
            return err
        }
    }
    a.built = a.target
    if not cfg::build_n {
        let (mutable r, mutable err) = os::open(a.target)
        if err != nil {
            return fmt::errorf("error opening target for caching: %w", err)
        }
        let c = cache::default()
        let (output_id, _, _re_1_2) = c.put(a.action_id, r)
        err = _re_1_2
        r.close()
        if err != nil {
            return fmt::errorf("error adding target to cache: %w", err)
        }
        if cfg::build_x {
            sh.show_cmd("", "%s # internal", join_unambiguously(str::string_list("cp", a.target, c.output_file(output_id))))
        }
    }
    return nil
}

struct CheckCacheProvider {
    need: uint32,
}

// The actor to check the cache to determine what work needs to be done for the action.
// It checks the cache and sets the need bits depending on the build mode and what's available
// in the cache, so the cover and compile actions know what to do.
// Currently, we don't cache the outputs of the individual actions composing the build
// for a single package (such as the output of the cover actor) separately from the
// output of the final build, but if we start doing so, we could schedule the run cgo
// and cgo compile actions earlier because they wouldn't depend on the builds of the
// dependencies of the package they belong to.
struct CheckCacheActor {
    cov_meta_file_name: string,
    build_action: &Action,
}

export function (cca: &CheckCacheActor).act(mutable b: &Builder, ctx: context::Context, mutable a: &Action) -> Error {
    let mutable build_action = cca.build_action
    if build_action.mode == "build-install" {
        build_action = build_action.deps[0]
    }
    let (pr, err) = b.check_cache_for_build(a, build_action, cca.cov_meta_file_name)
    if err != nil {
        return err
    }
    a.provider = pr
    return nil
}

struct CoverProvider {
    go_sources: [string],
    cgo_sources: [string],
}

// The actor to run the cover tool to produce instrumented source files for cover
// builds. In the case of a package with no test files, we store some additional state
// information in the build actor to help with reporting.
struct CoverActor {
    cov_meta_file_name: string,
    build_action: &Action,
}

export function (ca: &CoverActor).act(mutable b: &Builder, ctx: context::Context, mutable a: &Action) -> Error {
    let (pr, err) = b.run_cover(a, ca.build_action, a.objdir, a.package.package_public.go_files, a.package.package_public.cgo_files)
    if err != nil {
        return err
    }
    a.provider = pr
    return nil
}

// RunCgoActor implements the Actor interface for running the cgo command for the package.
struct RunCgoActor {}

export function (c: RunCgoActor).act(mutable b: &Builder, ctx: context::Context, a: &Action) -> Error {
    let mutable cache_provider: &CheckCacheProvider = nil
    for a1 in a.deps {
        {
            let (pr, ok) = try_as<&CheckCacheProvider>(a1.provider)
            if ok {
                cache_provider = pr
                break
            }
        }
    }
    let mutable need = cache_provider.need
    need &= ~(NEED_COV_META_FILE as uint32)
    if need == 0 {
        return nil
    }
    return b.run_cgo(ctx, a)
}

struct CgoCompileActor {
    file: string,
    compile_func: (&Action, string, string, [string], string) -> Error,
    get_flags_func: (&RunCgoProvider) -> [string],
    flags: &[string],
}

export function (c: CgoCompileActor).act(b: &Builder, ctx: context::Context, mutable a: &Action) -> Error {
    let (pr, ok) = try_as<&RunCgoProvider>(a.deps[0].provider)
    if not ok {
        return nil
    }
    a.non_go_overlay = pr.non_go_overlay
    let build_action = a.triggers[0].triggers[0]
    a.action_id = cache::subkey(build_action.action_id, "cgo compile " + c.file)
    return c.compile_func(a, a.objdir, a.target, c.get_flags_func(pr), c.file)
}

// Builder.compile_action returns the action for compiling and possibly installing
// (according to mode) the given package. The resulting action is only
// for building packages (archives), never for linking executables.
// depMode is the action (build or install) to use when building dependencies.
// To turn package main into an executable, call b.Link instead.
export function (mutable b: &Builder).compile_action(mutable mode: BuildMode, dep_mode: BuildMode, mutable p: &load::Package) -> &Action {
    let vet_only = mode & MODE_VET_ONLY != 0
    mode &= ~MODE_VET_ONLY
    if mode != MODE_BUILD and p.package_public.target == "" {
        mode = MODE_BUILD
    }
    if mode != MODE_BUILD and p.package_public.name == "main" {
        mode = MODE_BUILD
    }
    let mutable a = b.cache_action("build", p, function() -> &Action {
        let mutable a = &Action { mode: "build", package: p, actor: &BuildActor {}, objdir: b.new_objdir() }
        if p.package_public.error == nil or not p.package_public.error.is_import_cycle {
            for p1 in p.internal.imports {
                a.deps = a.deps.appending(b.compile_action(dep_mode, dep_mode, p1))
            }
        }
        if p.internal.pgo_profile != "" {
            let pgo_action = b.cache_action("preprocess PGO profile " + p.internal.pgo_profile, nil, function() -> &Action {
                let mutable a = &Action { mode: "preprocess PGO profile", actor: &PgoActor { input: p.internal.pgo_profile }, objdir: b.new_objdir() }
                a.target = filepath::join(a.objdir, "pgo.preprofile")
                return a
            })
            a.deps = a.deps.appending(pgo_action)
        }
        if p.package_public.standard {
            when p.package_public.import_path is {
                "builtin" | "unsafe" => {
                    a.mode = "built-in package"
                    a.actor = nil
                    return a
                }
            }
            if cfg::build_toolchain_name == "gccgo" {
                a.mode = "gccgo stdlib"
                a.target = p.package_public.target
                a.actor = nil
                return a
            }
        }
        let mutable cov_meta_file_name: string = ""
        if p.internal.cover.gen_meta {
            cov_meta_file_name = covcmd::meta_file_for_package(p.package_public.import_path)
        }
        let cache_action = &Action {
            mode: "build check cache",
            package: p,
            actor: &CheckCacheActor { build_action: a, cov_meta_file_name: cov_meta_file_name },
            objdir: a.objdir,
            deps: a.deps,
        }
        a.deps = a.deps.appending(cache_action)
        let mutable cover_action: &Action = nil
        if p.internal.cover.mode != "" {
            cover_action = b.cache_action("cover", p, function() -> &Action {
                return &Action {
                    mode: "cover",
                    package: p,
                    actor: &CoverActor { build_action: a, cov_meta_file_name: cov_meta_file_name },
                    objdir: a.objdir,
                    deps: [cache_action],
                }
            })
            a.deps = a.deps.appending(cover_action)
        }
        if p.uses_cgo() or p.uses_swig() {
            let mutable deps: [&Action] = [cache_action]
            if cover_action != nil {
                deps = deps.appending(cover_action)
            }
            a.deps = a.deps.appending(b.cgo_action(p, a.objdir, deps, cover_action != nil))
        }
        return a
    })
    let mutable build_action = a
    when build_action.mode is {
        "build" | "built-in package" | "gccgo stdlib" => {
        }
        "build-install" => {
            build_action = a.deps[0]
        }
        _ => {
            panic("lost build action: " + build_action.mode)
        }
    }
    build_action.need_build = build_action.need_build or not vet_only
    if mode == MODE_INSTALL or mode == MODE_BUGGY_INSTALL {
        a = b.install_action(a, mode)
    }
    return a
}

function (mutable b: &Builder).cgo_action(p: &load::Package, objdir: string, deps: [&Action], has_cover: boolean) -> &Action {
    let cgo_collect_action = b.cache_action("cgo collect", p, function() -> &Action {
        let run_cgo = b.cache_action("cgo run", p, function() -> &Action {
            return &Action { package: p, mode: "cgo run", actor: &RunCgoActor {}, objdir: objdir, deps: deps }
        })
        let (swig_go, swig_c, swig_cxx) = b.swig_outputs(p, objdir)
        let mutable oseq = 0
        let next_ofile = function() -> string {
            oseq += 1
            return objdir + fmt::sprintf("_x%03d.o", oseq)
        }
        let compile_action = function(file: string, get_flags_func: (&RunCgoProvider) -> [string], compile_func: (&Action, string, string, [string], string) -> Error) -> &Action {
            let mode = "cgo compile " + file
            return b.cache_action(mode, p, function() -> &Action {
                return &Action {
                    package: p,
                    mode: mode,
                    actor: &CgoCompileActor { file: file, get_flags_func: get_flags_func, compile_func: compile_func },
                    deps: [run_cgo],
                    objdir: objdir,
                    target: next_ofile(),
                }
            })
        }
        let mutable collect_deps: [&Action] = nil
        let mutable cgo_files = p.package_public.cgo_files
        if has_cover {
            cgo_files = slices::clone(cgo_files)
            for i in 0..<cgo_files.length() {
                cgo_files[i] = strings::trim_suffix(cgo_files[i], ".go") + ".cover.go"
            }
        }
        let mutable cfiles = ["_cgo_export.c"]
        for fn in slices::concat(cgo_files, swig_go) {
            cfiles = cfiles.appending(strings::trim_suffix(filepath::base(fn), ".go") + ".cgo2.c")
        }
        for f in cfiles {
            collect_deps = collect_deps.appending(compile_action(objdir + f, (&RunCgoProvider)::cflags_inner, b.gcc))
        }
        let mutable sfiles: [string] = nil
        if p.package_public.standard and p.package_public.import_path == "runtime/cgo" {
            for f in p.package_public.s_files {
                if strings::has_prefix(f, "gcc_") {
                    sfiles = sfiles.appending(f)
                }
            }
        } else {
            sfiles = p.package_public.s_files
        }
        for f in sfiles {
            collect_deps = collect_deps.appending(compile_action(f, (&RunCgoProvider)::cflags_inner, b.gas))
        }
        for f in slices::concat(p.package_public.c_files, p.package_public.m_files, swig_c) {
            collect_deps = collect_deps.appending(compile_action(f, (&RunCgoProvider)::cflags_inner, b.gcc))
        }
        for f in slices::concat(p.package_public.cxx_files, swig_cxx) {
            collect_deps = collect_deps.appending(compile_action(f, (&RunCgoProvider)::cxxflags_inner, b.gxx))
        }
        for f in p.package_public.f_files {
            collect_deps = collect_deps.appending(compile_action(f, (&RunCgoProvider)::fflags_inner, b.gfortran))
        }
        return &Action {
            mode: "collect cgo",
            actor: function(b: &Builder, ctx: context::Context, mutable a: &Action) -> Error {
                a.provider = a.deps[0].deps[0].provider
                return nil
            } as ActorFunc,
            deps: collect_deps,
            objdir: objdir,
        }
    })
    return cgo_collect_action
}

// Builder.vet_action returns the action for running go vet on package p.
// It depends on the action for compiling p.
// If the caller may be causing p to be installed, it is up to the caller
// to make sure that the install depends on (runs after) vet.
export function (mutable b: &Builder).vet_action(s: &modload::Loader, mode: BuildMode, dep_mode: BuildMode, need_fix: boolean, p: &load::Package) -> &Action {
    let mutable a = b.vet_action_inner(s, mode, dep_mode, p)
    a.vetx_only = false
    a.need_fix = need_fix
    return a
}

function (mutable b: &Builder).vet_action_inner(s: &modload::Loader, mode: BuildMode, dep_mode: BuildMode, p: &load::Package) -> &Action {
    let a = b.cache_action("vet", p, function() -> &Action {
        let a1 = b.compile_action(mode | MODE_VET_ONLY, dep_mode, p)
        let mutable deps: [&Action] = nil
        if a1.buggy_install {
            deps = [a1.deps[0], a1]
        } else {
            deps = [a1]
        }
        for p1 in p.internal.imports {
            deps = deps.appending(b.vet_action_inner(s, mode, dep_mode, p1))
        }
        let mutable a = &Action { mode: "vet", package: p, deps: deps, objdir: a1.objdir, vetx_only: true, ignore_fail: true }
        if a1.actor == nil {
            return a
        }
        deps[0].need_vet = true
        a.actor = (&Builder)::vet as ActorFunc
        return a
    })
    return a
}

// Builder.link_action returns the action for linking p into an executable
// and possibly installing the result (according to mode).
// depMode is the action (build or install) to use when compiling dependencies.
export function (mutable b: &Builder).link_action(s: &modload::Loader, mode: BuildMode, dep_mode: BuildMode, p: &load::Package) -> &Action {
    let mutable a = b.cache_action("link", p, function() -> &Action {
        let mutable a = &Action { mode: "link", package: p }
        let mutable a1 = b.compile_action(MODE_BUILD, dep_mode, p)
        a.actor = (&Builder)::link as ActorFunc
        a.deps = [a1]
        a.objdir = a1.objdir
        let mutable name = "a.out"
        if p.internal.exe_name != "" {
            name = p.internal.exe_name
        } else if (cfg::goos == "darwin" or cfg::goos == "windows") and cfg::build_buildmode == "c-shared" and p.package_public.target != "" {
            (_, name) = filepath::split(p.package_public.target)
        }
        a.target = a.objdir + filepath::join("exe", name) + cfg::exe_suffix
        a.built = a.target
        b.add_transitive_link_deps(s, a, a1, "")
        a1.deps = a1.deps.appending(&Action { mode: "nop", deps: a.deps[1..] })
        return a
    })
    if mode == MODE_INSTALL or mode == MODE_BUGGY_INSTALL {
        a = b.install_action(a, mode)
    }
    return a
}

// Builder.install_action returns the action for installing the result of a1.
function (mutable b: &Builder).install_action(mutable a1: &Action, mode: BuildMode) -> &Action {
    if strings::has_suffix(a1.mode, "-install") {
        if a1.buggy_install and mode == MODE_INSTALL {
            a1.buggy_install = false
        }
        return a1
    }
    if a1.actor == nil {
        return a1
    }
    let p = a1.package
    return b.cache_action(a1.mode + "-install", p, function() -> &Action {
        let mutable build_action = &Action {}
        *build_action = *a1
        *a1 = Action {
            mode: build_action.mode + "-install",
            actor: build_install_func as ActorFunc,
            package: p,
            objdir: build_action.objdir,
            deps: [build_action],
            target: p.package_public.target,
            built: p.package_public.target,
            buggy_install: mode == MODE_BUGGY_INSTALL,
        }
        b.add_install_header_action(a1)
        return a1
    })
}

// Builder.add_transitive_link_deps adds to the link action a all packages
// that are transitive dependencies of a1.Deps.
// That is, if a is a link of package main, a1 is the compile of package main
// and a1.Deps is the actions for building packages directly imported by
// package main (what the compiler needs). The linker needs all packages
// transitively imported by the whole program; addTransitiveLinkDeps
// makes sure those are present in a.Deps.
// If shlib is non-empty, then a corresponds to the build and installation of shlib,
// so any rebuild of shlib should not be added as a dependency.
function (mutable b: &Builder).add_transitive_link_deps(s: &modload::Loader, mutable a: &Action, a1: &Action, shlib: string) {
    let mutable workq: [&Action] = [a1]
    let mutable have_dep = ({string: boolean})::new()
    if a1.package != nil {
        have_dep[a1.package.package_public.import_path] = true
    }
    {
        let mutable i = 0
        while i < workq.length() {
            let a1 = workq[i]
            for a2 in a1.deps {
                if a2.package == nil or (a2.mode != "build-install" and a2.mode != "build") or have_dep[a2.package.package_public.import_path] {
                    continue
                }
                have_dep[a2.package.package_public.import_path] = true
                a.deps = a.deps.appending(a2)
                if a2.mode == "build-install" {
                    a2 = a2.deps[0]
                }
                workq = workq.appending(a2)
            }
            i += 1
        }
    }
    if cfg::build_linkshared {
        let mutable have_shlib: {string: boolean} = { shlib: true }
        for a1 in a.deps {
            let p1 = a1.package
            if p1 == nil or p1.package_public.shlib == "" or have_shlib[filepath::base(p1.package_public.shlib)] {
                continue
            }
            have_shlib[filepath::base(p1.package_public.shlib)] = true
            a.deps = a.deps.appending(b.link_shared_action(s, MODE_BUGGY_INSTALL, MODE_BUGGY_INSTALL, p1.package_public.shlib, nil))
        }
    }
}

// Builder.add_install_header_action adds an install header action to a, if needed.
// The action a should be an install action as generated by either
// b.CompileAction or b.LinkAction with mode=ModeInstall,
// and so a.Deps[0] is the corresponding build action.
function (b: &Builder).add_install_header_action(mutable a: &Action) {
    let mutable p = a.package
    if p.uses_cgo() and (cfg::build_buildmode == "c-archive" or cfg::build_buildmode == "c-shared") {
        let mutable hdr_target = a.target[..<a.target.length() - filepath::ext(a.target).length()] + ".h"
        if cfg::build_context.compiler == "gccgo" and cfg::build_o == "" {
            let (dir, mutable file) = filepath::split(hdr_target)
            file = strings::trim_prefix(file, "lib")
            hdr_target = filepath::join(dir, file)
        }
        let ah = &Action {
            mode: "install header",
            package: a.package,
            deps: [a.deps[0]],
            actor: (&Builder)::install_header as ActorFunc,
            objdir: a.deps[0].objdir,
            target: hdr_target,
        }
        a.deps = a.deps.appending(ah)
    }
}

// Builder.buildmode_shared takes the "go build" action a1 into the building of a shared library of a1.Deps.
// That is, the input a1 represents "go build pkgs" and the result represents "go build -buildmode=shared pkgs".
function (mutable b: &Builder).buildmode_shared(s: &modload::Loader, mode: BuildMode, dep_mode: BuildMode, args: [string], pkgs: [&load::Package], a1: &Action) -> &Action {
    let (name, err) = libname(args, pkgs)
    if err != nil {
        base::fatalf("%v", err)
    }
    return b.link_shared_action(s, mode, dep_mode, name, a1)
}

// Builder.link_shared_action takes a grouping action a1 corresponding to a list of built packages
// and returns an action that links them together into a shared library with the name shlib.
// If a1 is nil, shlib should be an absolute path to an existing shared library,
// and then linkSharedAction reads that library to find out the package list.
function (mutable b: &Builder).link_shared_action(s: &modload::Loader, mode: BuildMode, dep_mode: BuildMode, mutable shlib: string, mutable a1: &Action) -> &Action {
    let full_shlib = shlib
    shlib = filepath::base(shlib)
    let mutable a = b.cache_action("build-shlib " + shlib, nil, function() -> &Action {
        if a1 == nil {
            let pkgs = readpkglist(s, full_shlib)
            a1 = &Action { mode: "shlib packages" }
            for p in pkgs {
                a1.deps = a1.deps.appending(b.compile_action(mode, dep_mode, p))
            }
        }
        let mutable p = &load::Package {}
        p.internal.cmdline_pkg = true
        p.internal.ldflags = load::build_ldflags.for(s, p)
        p.internal.gccgoflags = load::build_gccgoflags.for(s, p)
        let mutable a = &Action {
            mode: "go build -buildmode=shared",
            package: p,
            objdir: b.new_objdir(),
            actor: (&Builder)::link_shared as ActorFunc,
            deps: [a1],
        }
        a.target = filepath::join(a.objdir, shlib)
        if cfg::build_toolchain_name != "gccgo" {
            let add = function(mutable a1: &Action, pkg: string, force: boolean) {
                for a2 in a1.deps {
                    if a2.package != nil and a2.package.package_public.import_path == pkg {
                        return
                    }
                }
                let mutable stk: load::ImportStack = nil
                let p = load::load_package_with_flags(s, pkg, base::cwd(), &stk, nil, 0)
                if p.package_public.error != nil {
                    base::fatalf("load %s: %v", pkg, p.package_public.error)
                }
                if force or p.package_public.shlib == "" or filepath::base(p.package_public.shlib) == pkg {
                    a1.deps = a1.deps.appending(b.compile_action(dep_mode, dep_mode, p))
                }
            }
            add(a1, "runtime/cgo", false)
            if cfg::goarch == "arm" {
                add(a1, "math", false)
            }
            let (ld_deps, err) = load::linker_deps(s, nil)
            if err != nil {
                base::error_val(err)
            }
            for dep in ld_deps {
                add(a, dep, true)
            }
        }
        b.add_transitive_link_deps(s, a, a1, shlib)
        return a
    })
    if (mode == MODE_INSTALL or mode == MODE_BUGGY_INSTALL) and a.actor != nil {
        let build_action = a
        a = b.cache_action("install-shlib " + shlib, nil, function() -> &Action {
            let mutable pkg_dir = a1.deps[0].package.internal.build.pkg_target_root
            for a2 in a1.deps {
                {
                    let dir = a2.package.internal.build.pkg_target_root
                    if dir != pkg_dir {
                        base::fatalf("installing shared library: cannot use packages %s and %s from different roots %s and %s", a1.deps[0].package.package_public.import_path, a2.package.package_public.import_path, pkg_dir, dir)
                    }
                }
            }
            if cfg::build_toolchain_name == "gccgo" {
                pkg_dir = filepath::join(pkg_dir, "shlibs")
            }
            let target = filepath::join(pkg_dir, shlib)
            let mutable a = &Action {
                mode: "go install -buildmode=shared",
                objdir: build_action.objdir,
                actor: build_install_func as ActorFunc,
                deps: [build_action],
                target: target,
            }
            for a2 in build_action.deps[0].deps {
                let p = a2.package
                let pkg_target_root = p.internal.build.pkg_target_root
                if pkg_target_root == "" {
                    continue
                }
                a.deps = a.deps.appending(&Action {
                    mode: "shlibname",
                    package: p,
                    actor: (&Builder)::install_shlibname as ActorFunc,
                    target: filepath::join(pkg_target_root, p.package_public.import_path + ".shlibname"),
                    deps: [a.deps[0]],
                })
            }
            return a
        })
    }
    return a
}
