// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package modload provides module and package loading functionality.

// X 0.0.1 — src/cmd/go/internal/modload/init.x
module modload

import bytes
import context
import errors
import fmt
import internal.godebugs
import internal.lazyregexp
import io
import maps
import os
import path
import path.filepath
import slices
import strconv
import strings
import sync
import cmd.x.internal.base
import cmd.x.internal.cfg
import cmd.x.internal.fips140
import cmd.x.internal.fsys
import cmd.x.internal.gover
import cmd.x.internal.lockedfile
import cmd.x.internal.modfetch
import cmd.x.internal.search
import "golang.org/x/mod/modfile"
import "golang.org/x/mod/module" as module_val

// explicit_write_go_mod prevents LoadPackages, ListModules, and other functions
// from updating go.mod and go.sum or reporting errors when updates are
// needed. A package should set this if it would cause go.mod to be written
// multiple times (for example, 'go get' calls LoadPackages multiple times) or
// if it needs some other operation to be successful before go.mod and go.sum
// can be written (for example, 'go mod download' must download modules before
// adding sums to go.sum). Packages that set this are responsible for calling
// WriteGoMod explicitly.
export let mutable explicit_write_go_mod: boolean

// Variables set in Init.
let mutable gopath: string

// enter_module resets MainModules and requirements to refer to just this one module.
export function enter_module(mutable ld: &Loader, ctx: context::Context, enter_modroot: string) {
    ld.main_modules = nil
    ld.requirements = nil
    ld.work_file_path = ""
    ld.fetcher().reset()
    ld.mod_roots = [enter_modroot]
    load_mod_file(ld, ctx)
}

// enter_workspace enters workspace mode from module mode, applying the updated requirements to the main
// module to that module in the workspace. There should be no calls to any of the exported
// functions of the modload package running concurrently with a call to EnterWorkspace as
// EnterWorkspace will modify the global state they depend on in a non-thread-safe way.
export function enter_workspace(mutable ld: &Loader, ctx: context::Context) -> (() -> unit, Error) {
    let mutable err: Error = nil
    let mm = ld.main_modules.must_get_single_main_module(ld)
    let mutable updatedmodfile: &modfile::File = nil
    (_, _, updatedmodfile, err) = update_go_mod_from_reqs(ld, ctx, WriteOpts {})
    if err != nil {
        return (nil, err)
    }
    let oldstate = ld.set_state(new_loader())
    ld.force_use_modules = true
    ld.init_workfile()
    load_mod_file(ld, ctx)
    *ld.main_modules.mod_file(mm) = *updatedmodfile
    ld.requirements = requirements_from_mod_files(ld, ctx, ld.main_modules.work_file_field, slices::collect(maps::values(ld.main_modules.mod_files)), nil)
    return (function() {
        ld.set_state(oldstate)
    }, nil)
}

export struct MainModuleSet {
    versions_field: [module_val::Version],
    mod_root_field: {module_val::Version: string},
    path_prefix_field: {module_val::Version: string},
    in_goroot_src_field: {module_val::Version: boolean},
    mod_files: {module_val::Version: &modfile::File},
    tools_field: {string: boolean},
    mod_containing_cwd_field: module_val::Version,
    work_file_field: &modfile::WorkFile,
    work_file_replace_map_field: {module_val::Version: module_val::Version},
    highest_replaced_field: {string: string},
    index_mu: sync::RWMutex,
    indices: {module_val::Version: &ModFileIndex},
}

export function (mms: &MainModuleSet).path_prefix(m: module_val::Version) -> string {
    return mms.path_prefix_field[m]
}

// MainModuleSet.versions returns the module.Version values of each of the main modules.
// For each of them, the Path fields are ordinary module paths and the Version
// fields are empty strings.
// Callers should not modify the returned slice.
export function (mms: &MainModuleSet).versions() -> [module_val::Version] {
    if mms == nil {
        return nil
    }
    return mms.versions_field
}

// MainModuleSet.tools returns the tools defined by all the main modules.
// The key is the absolute package path of the tool.
export function (mms: &MainModuleSet).tools() -> {string: boolean} {
    if mms == nil {
        return nil
    }
    return mms.tools_field
}

export function (mms: &MainModuleSet).contains(path: string) -> boolean {
    if mms == nil {
        return false
    }
    for v in mms.versions_field {
        if v.path == path {
            return true
        }
    }
    return false
}

export function (mms: &MainModuleSet).mod_root(m: module_val::Version) -> string {
    if mms == nil {
        return ""
    }
    return mms.mod_root_field[m]
}

export function (mms: &MainModuleSet).in_goroot_src(m: module_val::Version) -> boolean {
    if mms == nil {
        return false
    }
    return mms.in_goroot_src_field[m]
}

function (mutable mms: &MainModuleSet).must_get_single_main_module(ld: &Loader) -> module_val::Version {
    let (mm, err) = mms.get_single_main_module(ld)
    if err != nil {
        panic(err)
    }
    return mm
}

function (mms: &MainModuleSet).get_single_main_module(mutable ld: &Loader) -> (module_val::Version, Error) {
    if mms == nil or mms.versions_field.length() == 0 {
        return (module_val::Version {}, errors::new("internal error: mustGetSingleMainModule called in context with no main modules"))
    }
    if mms.versions_field.length() != 1 {
        if ld.in_workspace_mode() {
            return (module_val::Version {}, errors::new("internal error: mustGetSingleMainModule called in workspace mode"))
        } else {
            return (module_val::Version {}, errors::new("internal error: multiple main modules present outside of workspace mode"))
        }
    }
    return (mms.versions_field[0], nil)
}

export function (mutable mms: &MainModuleSet).get_single_index_or_nil(ld: &Loader) -> &ModFileIndex {
    if mms == nil {
        return nil
    }
    if mms.versions_field.length() == 0 {
        return nil
    }
    return mms.indices[mms.must_get_single_main_module(ld)]
}

export function (mutable mms: &MainModuleSet).index(m: module_val::Version) -> &ModFileIndex {
    mms.index_mu.r_lock()
    defer mms.index_mu.r_unlock()
    return mms.indices[m]
}

export function (mutable mms: &MainModuleSet).set_index(m: module_val::Version, index: &ModFileIndex) {
    mms.index_mu.lock()
    defer mms.index_mu.unlock()
    mms.indices[m] = index
}

export function (mms: &MainModuleSet).mod_file(m: module_val::Version) -> &modfile::File {
    return mms.mod_files[m]
}

export function (mms: &MainModuleSet).work_file() -> &modfile::WorkFile {
    return mms.work_file_field
}

export function (mms: &MainModuleSet).len() -> integer {
    if mms == nil {
        return 0
    }
    return mms.versions_field.length()
}

// MainModuleSet.mod_containing_cwd returns the main module containing the working directory,
// or module.Version{} if none of the main modules contain the working
// directory.
export function (mms: &MainModuleSet).mod_containing_cwd() -> module_val::Version {
    return mms.mod_containing_cwd_field
}

export function (mms: &MainModuleSet).highest_replaced() -> {string: string} {
    return mms.highest_replaced_field
}

// MainModuleSet.go_version returns the go version set on the single module, in module mode,
// or the go.work file in workspace mode.
export function (mutable mms: &MainModuleSet).go_version(mutable ld: &Loader) -> string {
    if ld.in_workspace_mode() {
        return gover::from_go_work(mms.work_file_field)
    }
    if mms != nil and mms.versions_field.length() == 1 {
        let f = mms.mod_file(mms.must_get_single_main_module(ld))
        if f == nil {
            return gover::local()
        }
        return gover::from_go_mod(f)
    }
    return gover::DEFAULT_GO_MOD_VERSION
}

// MainModuleSet.godebugs returns the godebug lines set on the single module, in module mode,
// or on the go.work file in workspace mode.
// The caller must not modify the result.
export function (mutable mms: &MainModuleSet).godebugs(mutable ld: &Loader) -> [&modfile::Godebug] {
    if ld.in_workspace_mode() {
        if mms.work_file_field != nil {
            return mms.work_file_field.godebug
        }
        return nil
    }
    if mms != nil and mms.versions_field.length() == 1 {
        let f = mms.mod_file(mms.must_get_single_main_module(ld))
        if f == nil {
            return nil
        }
        return f.godebug
    }
    return nil
}

export function (mms: &MainModuleSet).work_file_replace_map() -> {module_val::Version: module_val::Version} {
    return mms.work_file_replace_map_field
}

export type Root = integer

// AUTO_ROOT is the default for most commands. modload.Init will look for
// a go.mod file in the current directory or any parent. If none is found,
// modules may be disabled (GO111MODULE=auto) or commands may run in a
// limited module mode.
export const AUTO_ROOT: Root = 0

// NO_ROOT is used for commands that run in module mode and ignore any go.mod
// file the current directory or in parent directories.
export const NO_ROOT: Root = 1

// NEED_ROOT is used for commands that must run in module mode and don't
// make sense without a main module.
export const NEED_ROOT: Root = 2

// mod_file returns the parsed go.mod file.
// Note that after calling LoadPackages or LoadModGraph,
// the require statements in the modfile.File are no longer
// the source of truth and will be ignored: edits made directly
// will be lost at the next call to WriteGoMod.
// To make permanent changes to the require statements
// in go.mod, edit it before loading.
export function mod_file(mutable ld: &Loader) -> &modfile::File {
    init(ld)
    let mod_file = ld.main_modules.mod_file(ld.main_modules.must_get_single_main_module(ld))
    if mod_file == nil {
        die(ld)
    }
    return mod_file
}

export function bin_dir(ld: &Loader) -> string {
    init(ld)
    if cfg::gobin != "" {
        return cfg::gobin
    }
    if gopath == "" {
        return ""
    }
    return filepath::join(gopath, "bin")
}

// Loader.init_workfile initializes the workFilePath variable for commands that
// operate in workspace mode. It should not be called by other commands,
// for example 'go mod tidy', that don't operate in workspace mode.
export function (mutable ld: &Loader).init_workfile() {
    fips140::init()
    {
        let err = fsys::init()
        if err != nil {
            base::fatal(err)
        }
    }
    ld.work_file_path = ld.find_go_work(base::cwd())
}

// Loader.find_go_work returns the name of the go.work file for this command,
// or the empty string if there isn't one.
// Most code should use Init and Enabled rather than use this directly.
// It is exported mainly for Go toolchain switching, which must process
// the go.work very early at startup.
export function (ld: &Loader).find_go_work(wd: string) -> string {
    if ld.root_mode == NO_ROOT {
        return ""
    }
    {
        let gowork = cfg::getenv("GOWORK")
        when gowork is {
            "off" => {
                return ""
            }
            "" | "auto" => {
                return find_workspace_file(wd)
            }
            _ => {
                if not filepath::is_abs(gowork) {
                    base::fatalf("go: invalid GOWORK: not an absolute path")
                }
                return gowork
            }
        }
    }
}

// work_file_path returns the absolute path of the go.work file, or "" if not in
// workspace mode. WorkFilePath must be called after InitWorkfile.
export function work_file_path(ld: &Loader) -> string {
    return ld.work_file_path
}

// Loader.reset clears all the initialized, cached state about the use of modules,
// so that we can start over.
export function (mutable ld: &Loader).reset() {
    ld.set_state(new_loader())
}

function (mutable ld: &Loader).set_state(new: &Loader) -> &Loader {
    let mutable old: &Loader = nil
    old = &Loader {
        initialized: ld.initialized,
        force_use_modules: ld.force_use_modules,
        root_mode: ld.root_mode,
        mod_roots: ld.mod_roots,
        modules_enabled: cfg::modules_enabled,
        main_modules: ld.main_modules,
        requirements: ld.requirements,
        work_file_path: ld.work_file_path,
        fetcher_field: ld.fetcher_field,
    }
    ld.initialized = new.initialized
    ld.force_use_modules = new.force_use_modules
    ld.root_mode = new.root_mode
    ld.mod_roots = new.mod_roots
    cfg::modules_enabled = new.modules_enabled
    ld.main_modules = new.main_modules
    ld.requirements = new.requirements
    ld.work_file_path = new.work_file_path
    old.fetcher_field = ld.fetcher_field.set_state(new.fetcher_field)
    return old
}

export struct Loader {
    initialized: boolean,
    allow_missing_module_imports_field: boolean,
    export force_use_modules: boolean,
    export root_mode: Root,
    mod_roots: [string],
    modules_enabled: boolean,
    export main_modules: &MainModuleSet,
    pkg_loader: &PackageLoader,
    requirements: &Requirements,
    work_file_path: string,
    fetcher_field: &modfetch::Fetcher,
}

export function new_loader() -> &Loader {
    let mutable s = &Loader {}
    s.fetcher_field = modfetch::new_fetcher()
    return s
}

export function new_disabled_state() -> &Loader {
    fips140::init()
    return &Loader { initialized: true, modules_enabled: false }
}

export function (ld: &Loader).fetcher() -> &modfetch::Fetcher {
    return ld.fetcher_field
}

// init determines whether module mode is enabled, locates the root of the
// current module (if any), sets environment variables for Git subprocesses, and
// configures the cfg, codehost, load, modfetch, and search packages for use
// with modules.
export function init(mutable ld: &Loader) {
    if ld.initialized {
        return
    }
    ld.initialized = true
    fips140::init()
    let mutable must_use_modules: boolean = false
    let env = cfg::getenv("GO111MODULE")
    when env is {
        "auto" => {
            must_use_modules = ld.force_use_modules
        }
        "on" | "" => {
            must_use_modules = true
        }
        "off" => {
            if ld.force_use_modules {
                base::fatalf("go: modules disabled by GO111MODULE=off; see 'go help modules'")
            }
            must_use_modules = false
            return
        }
        _ => {
            base::fatalf("go: unknown environment setting GO111MODULE=%s", env)
        }
    }
    {
        let err = fsys::init()
        if err != nil {
            base::fatal(err)
        }
    }
    if os::getenv("GIT_TERMINAL_PROMPT") == "" {
        os::setenv("GIT_TERMINAL_PROMPT", "0")
    }
    if os::getenv("GCM_INTERACTIVE") == "" {
        os::setenv("GCM_INTERACTIVE", "never")
    }
    if ld.mod_roots != nil {
    } else if ld.root_mode == NO_ROOT {
        if cfg::mod_file != "" and not base::in_goflags("-modfile") {
            base::fatalf("go: -modfile cannot be used with commands that ignore the current module")
        }
        ld.mod_roots = nil
    } else if ld.work_file_path != "" {
        if cfg::mod_file != "" {
            base::fatalf("go: -modfile cannot be used in workspace mode")
        }
    } else {
        {
            let mod_root = find_module_root(base::cwd())
            if mod_root == "" {
                if cfg::mod_file != "" {
                    base::fatalf("go: cannot find main module, but -modfile was set.\n\t-modfile cannot be used to set the module root directory.")
                }
                if ld.root_mode == NEED_ROOT {
                    base::fatal(new_no_main_modules_error(ld))
                }
                if not must_use_modules {
                    return
                }
            } else if search::in_dir(mod_root, os::temp_dir()) == "." {
                fmt::fprintf(os::stderr, "go: warning: ignoring go.mod in system temp root %v\n", os::temp_dir())
                if ld.root_mode == NEED_ROOT {
                    base::fatal(new_no_main_modules_error(ld))
                }
                if not must_use_modules {
                    return
                }
            } else {
                ld.mod_roots = [mod_root]
            }
        }
    }
    if cfg::mod_file != "" and not strings::has_suffix(cfg::mod_file, ".mod") {
        base::fatalf("go: -modfile=%s: file does not have .mod extension", cfg::mod_file)
    }
    cfg::modules_enabled = true
    set_default_build_mod(ld)
    let list = filepath::split_list(cfg::build_context.gopath)
    if list.length() > 0 and list[0] != "" {
        gopath = list[0]
        if has_mod_file_in_dir(gopath) {
            fmt::fprintf(os::stderr, "x: warning: ignoring module file in $XPATH %v\n", gopath)
            if ld.root_mode == NEED_ROOT {
                base::fatal(new_no_main_modules_error(ld))
            }
            if not must_use_modules {
                return
            }
        }
    }
}

// Loader.will_be_enabled checks whether modules should be enabled but does not
// initialize modules by installing hooks. If Init has already been called,
// WillBeEnabled returns the same result as Enabled.
// This function is needed to break a cycle. The main package needs to know
// whether modules are enabled in order to install the module or GOPATH version
// of 'go get', but Init reads the -modfile flag in 'go get', so it shouldn't
// be called until the command is installed and flags are parsed. Instead of
// calling Init and Enabled, the main package can call this function.
export function (mutable ld: &Loader).will_be_enabled() -> boolean {
    if ld.mod_roots != nil or cfg::modules_enabled {
        return true
    }
    if ld.initialized {
        return false
    }
    let env = cfg::getenv("GO111MODULE")
    when env is {
        "on" | "" => {
            return true
        }
        "auto" => {
            break
        }
        _ => {
            return false
        }
    }
    return find_go_mod(base::cwd()) != "" or ld.find_go_work(base::cwd()) != ""
}

// find_go_mod returns the name of the go.mod file for this command,
// or the empty string if there isn't one.
// Most code should use Init and Enabled rather than use this directly.
// It is exported mainly for Go toolchain switching, which must process
// the go.mod very early at startup.
export function find_go_mod(wd: string) -> string {
    let mod_root = find_module_root(wd)
    if mod_root == "" {
        return ""
    }
    if search::in_dir(mod_root, os::temp_dir()) == "." {
        return ""
    }
    return mod_file_in_dir(mod_root)
}

// Loader.enabled reports whether modules are (or must be) enabled.
// If modules are enabled but there is no main module, Enabled returns true
// and then the first use of module information will call die
// (usually through MustModRoot).
export function (ld: &Loader).enabled() -> boolean {
    init(ld)
    return ld.mod_roots != nil or cfg::modules_enabled
}

function (mutable ld: &Loader).vendor_dir() -> (string, Error) {
    if ld.in_workspace_mode() {
        return (filepath::join(filepath::dir(work_file_path(ld)), "vendor"), nil)
    }
    let (main_module, err) = ld.main_modules.get_single_main_module(ld)
    if err != nil {
        return ("", err)
    }
    let mod_root = ld.main_modules.mod_root(main_module)
    if mod_root == "" {
        return ("", errors::new("vendor directory does not exist when in single module mode outside of a module"))
    }
    return (filepath::join(mod_root, "vendor"), nil)
}

export function (mutable ld: &Loader).vendor_dir_or_empty() -> string {
    let (dir, err) = ld.vendor_dir()
    if err != nil {
        return ""
    }
    return dir
}

export function vendor_dir(mutable ld: &Loader) -> string {
    let (dir, err) = ld.vendor_dir()
    if err != nil {
        panic(err)
    }
    return dir
}

function (mutable ld: &Loader).in_workspace_mode() -> boolean {
    if not ld.initialized {
        panic("inWorkspaceMode called before modload.Init called")
    }
    if not ld.enabled() {
        return false
    }
    return ld.work_file_path != ""
}

// Loader.has_mod_root reports whether a main module or main modules are present.
// HasModRoot may return false even if Enabled returns true: for example, 'get'
// does not require a main module.
export function (ld: &Loader).has_mod_root() -> boolean {
    init(ld)
    return ld.mod_roots != nil
}

// Loader.must_have_mod_root checks that a main module or main modules are present,
// and calls base.Fatalf if there are no main modules.
export function (mutable ld: &Loader).must_have_mod_root() {
    init(ld)
    if not ld.has_mod_root() {
        die(ld)
    }
}

// Loader.mod_file_path returns the path that would be used for the go.mod
// file, if in module mode. ModFilePath calls base.Fatalf if there is no main
// module, even if -modfile is set.
export function (mutable ld: &Loader).mod_file_path() -> string {
    ld.must_have_mod_root()
    return mod_file_path(find_module_root(base::cwd()))
}

function mod_file_path(mod_root: string) -> string {
    if cfg::mod_file != "" {
        return cfg::mod_file
    }
    return mod_file_in_dir(mod_root)
}

function mod_file_in_dir(dir: string) -> string {
    let xp = filepath::join(dir, "x.mod")
    {
        let (fi, err) = fsys::stat(xp)
        if err == nil and not fi.is_dir() {
            return xp
        }
    }
    return filepath::join(dir, "go.mod")
}

function has_mod_file_in_dir(dir: string) -> boolean {
    {
        let (fi, err) = fsys::stat(filepath::join(dir, "x.mod"))
        if err == nil and not fi.is_dir() {
            return true
        }
    }
    let (fi, err) = fsys::stat(filepath::join(dir, "go.mod"))
    return err == nil and not fi.is_dir()
}

function die(mutable ld: &Loader) {
    if cfg::getenv("GO111MODULE") == "off" {
        base::fatalf("go: modules disabled by GO111MODULE=off; see 'go help modules'")
    }
    if not ld.in_workspace_mode() {
        {
            let (dir, name) = find_alt_config(base::cwd())
            if dir != "" {
                let (mutable rel, err) = filepath::rel(base::cwd(), dir)
                if err != nil {
                    rel = dir
                }
                let mutable cd_cmd = ""
                if rel != "." {
                    cd_cmd = fmt::sprintf("cd %s && ", rel)
                }
                base::fatalf("go: cannot find main module, but found %s in %s\n\tto create a module there, run:\n\t%sgo mod init", name, dir, cd_cmd)
            }
        }
    }
    base::fatal(new_no_main_modules_error(ld))
}

export let err_no_mod_root = errors::new("no module root")

// NoMainModulesError returns the appropriate error if there is no main module or
// main modules depending on whether the go command is in workspace mode.
struct NoMainModulesError {
    in_workspace_mode: boolean,
}

export function (e: NoMainModulesError).error() -> string {
    if e.in_workspace_mode {
        return "no modules were found in the current workspace; see 'go help work'"
    }
    return "go.mod file not found in current directory or any parent directory; see 'go help modules'"
}

export function (e: NoMainModulesError).unwrap() -> Error {
    return err_no_mod_root
}

export function new_no_main_modules_error(mutable ld: &Loader) -> NoMainModulesError {
    return NoMainModulesError { in_workspace_mode: ld.in_workspace_mode() }
}

struct GoModDirtyError {}

export function (GoModDirtyError).error() -> string {
    if cfg::build_mod_explicit {
        return fmt::sprintf("updates to go.mod needed, disabled by -mod=%v; to update it:\n\tgo mod tidy", cfg::build_mod)
    }
    if cfg::build_mod_reason != "" {
        return fmt::sprintf("updates to go.mod needed, disabled by -mod=%s\n\t(%s)\n\tto update it:\n\tgo mod tidy", cfg::build_mod, cfg::build_mod_reason)
    }
    return "updates to go.mod needed; to update it:\n\tgo mod tidy"
}

let err_go_mod_dirty: Error = GoModDirtyError {}

// load_work_file parses and checks the go.work file at the given path,
// and returns the absolute paths of the workspace modules' modroots.
// It does not modify the global state of the modload package.
export function load_work_file(path: string) -> (&modfile::WorkFile, [string], Error) {
    let mutable mod_roots: [string] = nil
    let mutable err: Error = nil
    let work_dir = filepath::dir(path)
    let mutable wf: &modfile::WorkFile = nil
    (wf, err) = read_work_file(path)
    if err != nil {
        return (nil, nil, err)
    }
    let mutable seen = ({string: boolean})::new()
    for d in wf.use {
        let mutable mod_root = d.path
        if not filepath::is_abs(mod_root) {
            mod_root = filepath::join(work_dir, mod_root)
        }
        if seen[mod_root] {
            return (nil, nil, fmt::errorf("error loading go.work:\n%s:%d: path %s appears multiple times in workspace", base::short_path(path), d.syntax.start.line, mod_root))
        }
        seen[mod_root] = true
        mod_roots = mod_roots.appending(mod_root)
    }
    for g in wf.godebug {
        {
            let err = check_godebug("godebug", g.key, g.value)
            if err != nil {
                return (nil, nil, fmt::errorf("error loading go.work:\n%s:%d: %w", base::short_path(path), g.syntax.start.line, err))
            }
        }
    }
    return (wf, mod_roots, nil)
}

// read_work_file reads and parses the go.work file at the given path.
export function read_work_file(mutable path: string) -> (&modfile::WorkFile, Error) {
    path = base::short_path(path)
    let (work_data, mutable err) = fsys::read_file(path)
    if err != nil {
        return (nil, fmt::errorf("reading go.work: %w", err))
    }
    let mutable f: &modfile::WorkFile = nil
    (f, err) = modfile::parse_work(path, work_data, nil)
    if err != nil {
        return (nil, fmt::errorf("errors parsing go.work:\n%w", err))
    }
    if f.go != nil and gover::compare(f.go.version, gover::local()) > 0 and cfg::cmd_name != "work edit" {
        base::fatal(&gover::TooNewError { what: base::short_path(path), go_version: f.go.version })
    }
    return (f, nil)
}

// write_work_file cleans and writes out the go.work file to the given path.
export function write_work_file(path: string, mutable wf: &modfile::WorkFile) -> Error {
    wf.sort_blocks()
    wf.cleanup()
    let out = modfile::format(wf.syntax)
    return os::write_file(path, out, 0o666)
}

// update_work_go_version updates the go line in wf to be at least goVers,
// reporting whether it changed the file.
export function update_work_go_version(mutable wf: &modfile::WorkFile, go_vers: string) -> boolean {
    let old = gover::from_go_work(wf)
    if gover::compare(old, go_vers) >= 0 {
        return false
    }
    wf.add_go_stmt(go_vers)
    if wf.toolchain == nil {
        return true
    }
    let toolchain = wf.toolchain.name
    let tool_vers = gover::from_toolchain(toolchain)
    if toolchain == "go" + go_vers or gover::compare(tool_vers, go_vers) < 0 or gover::compare(tool_vers, gover::GO_STRICT_VERSION) < 0 {
        wf.drop_toolchain_stmt()
    }
    return true
}

// update_work_file updates comments on directory directives in the go.work
// file to include the associated module path.
export function update_work_file(mutable wf: &modfile::WorkFile) {
    let mutable missing_module_paths = ({string: string})::new()
    for d in wf.use {
        if d.path == "" {
            continue
        }
        let mod_root = d.path
        if d.module_path == "" {
            missing_module_paths[d.path] = mod_root
        }
    }
    for (moddir, absmodroot) in missing_module_paths {
        let (_, f, err) = read_mod_file(mod_file_in_dir(absmodroot), nil)
        if err != nil {
            continue
        }
        wf.add_use(moddir, f.module.mod.path)
    }
}

// load_mod_file sets Target and, if there is a main module, parses the initial
// build list from its go.mod file.
// LoadModFile may make changes in memory, like adding a go directive and
// ensuring requirements are consistent. The caller is responsible for ensuring
// those changes are written to disk by calling LoadPackages or ListModules
// (unless ExplicitWriteGoMod is set) or by calling WriteGoMod directly.
// As a side-effect, LoadModFile may change cfg.BuildMod to "vendor" if
// -mod wasn't set explicitly and automatic vendoring should be enabled.
// If LoadModFile or CreateModFile has already been called, LoadModFile returns
// the existing in-memory requirements (rather than re-reading them from disk).
// LoadModFile checks the roots of the module graph for consistency with each
// other, but unlike LoadModGraph does not load the full module graph or check
// it for global consistency. Most callers outside of the modload package should
// use LoadModGraph instead.
export function load_mod_file(ld: &Loader, ctx: context::Context) -> &Requirements {
    let (rs, err) = load_mod_file_inner(ld, ctx, nil)
    if err != nil {
        base::fatal(err)
    }
    return rs
}

function load_mod_file_inner(mutable ld: &Loader, ctx: context::Context, opts: &PackageOpts) -> (&Requirements, Error) {
    if ld.requirements != nil {
        return (ld.requirements, nil)
    }
    init(ld)
    let mutable work_file: &modfile::WorkFile = nil
    if ld.in_workspace_mode() {
        let mutable err: Error = nil
        (work_file, ld.mod_roots, err) = load_work_file(ld.work_file_path)
        if err != nil {
            return (nil, err)
        }
        for mod_root in ld.mod_roots {
            let sum_file = strings::trim_suffix(mod_file_path(mod_root), ".mod") + ".sum"
            ld.fetcher().add_workspace_go_sum_file(sum_file)
        }
        ld.fetcher().set_go_sum_file(ld.work_file_path + ".sum")
    } else if ld.mod_roots.length() == 0 {
    } else {
        ld.fetcher().set_go_sum_file(strings::trim_suffix(mod_file_path(ld.mod_roots[0]), ".mod") + ".sum")
    }
    if ld.mod_roots.length() == 0 {
        let main_module = module_val::Version { path: "command-line-arguments" }
        ld.main_modules = make_main_modules(ld, [main_module], [""], [nil], [nil], nil)
        let mutable go_version: string = ""
        let mutable pruning: ModPruning = 0
        let mutable roots: [module_val::Version] = nil
        let direct = { "go": true }
        if ld.in_workspace_mode() {
            go_version = ld.main_modules.go_version(ld)
            pruning = WORKSPACE
            roots = [main_module, module_val::Version { path: "go", version: go_version }, module_val::Version { path: "toolchain", version: gover::local_toolchain() }]
        } else {
            go_version = gover::local()
            pruning = pruning_for_go_version(go_version)
            roots = [module_val::Version { path: "go", version: go_version }, module_val::Version { path: "toolchain", version: gover::local_toolchain() }]
        }
        raw_go_version.store(main_module, go_version)
        ld.requirements = new_requirements(ld, pruning, roots, direct)
        if cfg::build_mod == "vendor" {
            ld.requirements.init_vendor(ld, nil)
        }
        return (ld.requirements, nil)
    }
    let mutable mod_files: [&modfile::File] = nil
    let mutable main_modules: [module_val::Version] = nil
    let mutable indices: [&ModFileIndex] = nil
    let mutable errs: [Error] = nil
    for modroot in ld.mod_roots {
        let gomod = mod_file_path(modroot)
        let mutable fixed: boolean = false
        let (data, f, mutable err) = read_mod_file(gomod, fix_version(ld, ctx, &fixed))
        if err != nil {
            if ld.in_workspace_mode() {
                {
                    let (too_new, ok) = try_as<&gover::TooNewError>(err)
                    if ok and not strings::has_prefix(cfg::cmd_name, "work ") {
                        err = err_work_too_old(gomod, work_file, too_new.go_version)
                    } else {
                        err = fmt::errorf("cannot load module %s listed in go.work file: %w", base::short_path(filepath::dir(gomod)), base::short_path_error(err))
                    }
                }
            }
            errs = errs.appending(err)
            continue
        }
        if ld.in_workspace_mode() and not strings::has_prefix(cfg::cmd_name, "work ") {
            let mv = gover::from_go_mod(f)
            let wv = gover::from_go_work(work_file)
            if gover::compare(mv, wv) > 0 and gover::compare(mv, gover::GO_STRICT_VERSION) >= 0 {
                errs = errs.appending(err_work_too_old(gomod, work_file, mv))
                continue
            }
        }
        if not ld.in_workspace_mode() {
            let mutable ok = true
            for g in f.godebug {
                {
                    let err = check_godebug("godebug", g.key, g.value)
                    if err != nil {
                        errs = errs.appending(fmt::errorf("error loading go.mod:\n%s:%d: %v", base::short_path(gomod), g.syntax.start.line, err))
                        ok = false
                    }
                }
            }
            if not ok {
                continue
            }
        }
        mod_files = mod_files.appending(f)
        let main_module = f.module.mod
        main_modules = main_modules.appending(main_module)
        indices = indices.appending(index_mod_file(data, f, main_module, fixed))
        {
            let err = module_val::check_import_path(f.module.mod.path)
            if err != nil {
                {
                    let (mutable path_err, ok) = try_as<&module_val::InvalidPathError>(err)
                    if ok {
                        path_err.kind = "module"
                    }
                }
                errs = errs.appending(err)
            }
        }
    }
    if errs.length() > 0 {
        return (nil, errors::join(errs...))
    }
    ld.main_modules = make_main_modules(ld, main_modules, ld.mod_roots, mod_files, indices, work_file)
    set_default_build_mod(ld)
    let mutable rs = requirements_from_mod_files(ld, ctx, work_file, mod_files, opts)
    if cfg::build_mod == "vendor" {
        read_vendor_list(vendor_dir(ld))
        let versions = ld.main_modules.versions()
        let mutable indexes = ([&ModFileIndex])::with_capacity(versions.length())
        let mutable mod_files = ([&modfile::File])::with_capacity(versions.length())
        let mutable mod_roots = ([string])::with_capacity(versions.length())
        for m in versions {
            indexes = indexes.appending(ld.main_modules.index(m))
            mod_files = mod_files.appending(ld.main_modules.mod_file(m))
            mod_roots = mod_roots.appending(ld.main_modules.mod_root(m))
        }
        check_vendor_consistency(ld, indexes, mod_files, mod_roots)
        rs.init_vendor(ld, vendor_list)
    }
    if ld.in_workspace_mode() {
        ld.requirements = rs
        return (rs, nil)
    }
    let main_module = ld.main_modules.must_get_single_main_module(ld)
    if rs.has_redundant_root(ld) {
        let mutable err: Error = nil
        (rs, err) = update_roots(ld, ctx, rs.direct, rs, nil, nil, false)
        if err != nil {
            return (nil, err)
        }
    }
    if ld.main_modules.index(main_module).go_version == "" and rs.pruning != WORKSPACE {
        if cfg::build_mod == "mod" and cfg::cmd_name != "mod graph" and cfg::cmd_name != "mod why" {
            let mutable v = gover::local()
            if opts != nil and opts.tidy_go_version != "" {
                v = opts.tidy_go_version
            }
            add_go_stmt(ld.main_modules.mod_file(main_module), main_module, v)
            rs = override_roots(ld, ctx, rs, [module_val::Version { path: "go", version: v }])
            if gover::compare(v, gover::EXPLICIT_INDIRECT_VERSION) >= 0 {
                let mutable err: Error = nil
                (rs, err) = convert_pruning(ld, ctx, rs, PRUNED)
                if err != nil {
                    return (nil, err)
                }
            }
        } else {
            raw_go_version.store(main_module, gover::DEFAULT_GO_MOD_VERSION)
        }
    }
    ld.requirements = rs
    return (ld.requirements, nil)
}

function err_work_too_old(gomod: string, wf: &modfile::WorkFile, go_vers: string) -> Error {
    let mutable verb = "lists"
    if wf == nil or wf.go == nil {
        verb = "implicitly requires"
    }
    return fmt::errorf("module %s listed in go.work file requires go >= %s, but go.work %s go %s; to download and use go %s:\n\tgo work use", base::short_path(filepath::dir(gomod)), go_vers, verb, gover::from_go_work(wf), go_vers)
}

// check_reserved_module_path checks whether the module path is a reserved module path
// that can't be used for a user's module.
export function check_reserved_module_path(path: string) -> Error {
    if gover::is_toolchain(path) {
        return errors::new("module path is reserved")
    }
    return nil
}

// create_mod_file initializes a new module by creating a go.mod file.
// If modPath is empty, CreateModFile will attempt to infer the path from the
// directory location within GOPATH.
// If a vendoring configuration file is present, CreateModFile will attempt to
// translate it to go.mod directives. The resulting build list may not be
// exactly the same as in the legacy configuration (for example, we can't get
// packages at multiple versions from the same module).
export function create_mod_file(mutable ld: &Loader, ctx: context::Context, mutable mod_path: string) {
    let mod_root = base::cwd()
    ld.mod_roots = [mod_root]
    init(ld)
    let mod_file_path_1 = mod_file_path(mod_root)
    {
        let (_, err) = fsys::stat(mod_file_path_1)
        if err == nil {
            base::fatalf("go: %s already exists", mod_file_path_1)
        }
    }
    if mod_path == "" {
        let mutable err: Error = nil
        (mod_path, err) = find_module_path(mod_root)
        if err != nil {
            base::fatal(err)
        }
    }
    check_module_path(mod_path)
    if cfg::mod_file != "" {
        fmt::fprintf(os::stderr, "go: creating new go.mod (using -modfile path %s): module %s\n", base::short_path(mod_file_path_1), mod_path)
    } else {
        fmt::fprintf(os::stderr, "go: creating new go.mod: module %s\n", mod_path)
    }
    let mutable mod_file = &modfile::File {}
    mod_file.add_module_stmt(mod_path)
    ld.main_modules = make_main_modules(ld, [mod_file.module.mod], [mod_root], [mod_file], [nil], nil)
    add_go_stmt(mod_file, mod_file.module.mod, gover::local())
    let mutable rs = requirements_from_mod_files(ld, ctx, nil, [mod_file], nil)
    let mutable err: Error = nil
    (rs, err) = update_roots(ld, ctx, rs.direct, rs, nil, nil, false)
    if err != nil {
        base::fatal(err)
    }
    ld.requirements = rs
    {
        let err = commit_requirements(ld, ctx, WriteOpts {})
        if err != nil {
            base::fatal(err)
        }
    }
    let mutable empty = true
    let (files, _) = os::read_dir(mod_root)
    for f in files {
        let name = f.name()
        if strings::has_prefix(name, ".") or strings::has_prefix(name, "_") {
            continue
        }
        if strings::has_suffix(name, ".go") or strings::has_suffix(name, ".x") or f.is_dir() {
            empty = false
            break
        }
    }
    if not empty {
        fmt::fprintf(os::stderr, "go: to add module requirements and sums:\n\tgo mod tidy\n")
    }
}

function check_module_path(mod_path: string) {
    {
        let err = module_val::check_import_path(mod_path)
        if err != nil {
            {
                let (mutable path_err, ok) = try_as<&module_val::InvalidPathError>(err)
                if ok {
                    path_err.kind = "module"
                    if path_err.path == "." or path_err.path == ".." or strings::has_prefix(path_err.path, "./") or strings::has_prefix(path_err.path, "../") {
                        path_err.err = errors::new("is a local import path")
                    }
                }
            }
            base::fatal(err)
        }
    }
    {
        let err = check_reserved_module_path(mod_path)
        if err != nil {
            base::fatalf("go: invalid module path %q: ", mod_path)
        }
    }
    {
        let (_, _, ok) = module_val::split_path_version(mod_path)
        if not ok {
            if strings::has_prefix(mod_path, "gopkg.in/") {
                let invalid_major_version_msg = fmt::errorf("module paths beginning with gopkg.in/ must always have a major version suffix in the form of .vN:\n\tgo mod init %s", suggest_gopkg_in(mod_path))
                base::fatalf("go: invalid module path \"%v\": %v", mod_path, invalid_major_version_msg)
            }
            let invalid_major_version_msg = fmt::errorf("major version suffixes must be in the form of /vN and are only allowed for v2 or later:\n\tgo mod init %s", suggest_module_path(mod_path))
            base::fatalf("go: invalid module path \"%v\": %v", mod_path, invalid_major_version_msg)
        }
    }
}

// fix_version returns a modfile.VersionFixer implemented using the Query function.
// It resolves commit hashes and branch names to versions,
// canonicalizes versions that appeared in early vgo drafts,
// and does nothing for versions that already appear to be canonical.
// The VersionFixer sets 'fixed' if it ever returns a non-canonical version.
function fix_version(ld: &Loader, ctx: context::Context, mutable fixed: &boolean) -> modfile::VersionFixer {
    return function(path: string, mutable vers: string) -> (string, Error) {
        let resolved: string = ""
        let mutable err: Error = nil
        defer function() {
            if err == nil and resolved != vers {
                *fixed = true
            }
        }()
        if strings::has_prefix(path, "gopkg.in/") and strings::contains(vers, "-gopkgin-") {
            vers = vers[strings::index(vers, "-gopkgin-") + "-gopkgin-".length()..]
        }
        let (_, path_major, ok) = module_val::split_path_version(path)
        if not ok {
            return ("", &module_val::ModuleError { path: path, err: &module_val::InvalidVersionError { version: vers, err: fmt::errorf("malformed module path %q", path) } })
        }
        if vers != "" and module_val::canonical_version(vers) == vers {
            {
                let err = module_val::check_path_major(vers, path_major)
                if err != nil {
                    return ("", module_val::version_error(module_val::Version { path: path, version: vers }, err))
                }
            }
            return (vers, nil)
        }
        let mutable info: &modfetch::RevInfo = nil
        (info, err) = query(ld, ctx, path, vers, "", nil)
        if err != nil {
            return ("", err)
        }
        return (info.version, nil)
    }
}

// Loader.allow_missing_module_imports allows import paths to be resolved to modules
// when there is no module root. Normally, this is forbidden because it's slow
// and there's no way to make the result reproducible, but some commands
// like 'go get' are expected to do this.
// This function affects the default cfg.BuildMod when outside of a module,
// so it can only be called prior to Init.
export function (mutable ld: &Loader).allow_missing_module_imports() {
    if ld.initialized {
        panic("AllowMissingModuleImports after Init")
    }
    ld.allow_missing_module_imports_field = true
}

// make_main_modules creates a MainModuleSet and associated variables according to
// the given main modules.
function make_main_modules(ld: &Loader, ms: [module_val::Version], root_dirs: [string], mod_files: [&modfile::File], indices: [&ModFileIndex], work_file: &modfile::WorkFile) -> &MainModuleSet {
    for m in ms {
        if m.version != "" {
            panic("mainModulesCalled with module.Version with non empty Version field: " + fmt::sprintf("%#v", m))
        }
    }
    let mod_root_containing_cwd = find_module_root(base::cwd())
    let mutable main_modules = &MainModuleSet {
        versions_field: slices::clip(ms),
        in_goroot_src_field: ({module_val::Version: boolean})::new(),
        path_prefix_field: ({module_val::Version: string})::new(),
        mod_root_field: ({module_val::Version: string})::new(),
        mod_files: ({module_val::Version: &modfile::File})::new(),
        indices: ({module_val::Version: &ModFileIndex})::new(),
        highest_replaced_field: ({string: string})::new(),
        tools_field: ({string: boolean})::new(),
        work_file_field: work_file,
    }
    let mutable work_file_replaces: [&modfile::Replace] = nil
    if work_file != nil {
        work_file_replaces = work_file.replace
        main_modules.work_file_replace_map_field = to_replace_map(work_file.replace)
    }
    let mutable main_module_paths = ({string: boolean})::new()
    for m in ms {
        if main_module_paths[m.path] {
            base::errorf("go: module %s appears multiple times in workspace", m.path)
        }
        main_module_paths[m.path] = true
    }
    let mutable replaced_by_work_file = ({string: boolean})::new()
    let mutable replacements = ({module_val::Version: module_val::Version})::new()
    for r in work_file_replaces {
        if main_module_paths[r.old.path] and r.old.version == "" {
            base::errorf("go: workspace module %v is replaced at all versions in the go.work file. To fix, remove the replacement from the go.work file or specify the version at which to replace the module.", r.old.path)
        }
        replaced_by_work_file[r.old.path] = true
        let (v, ok) = main_modules.highest_replaced_field[r.old.path]
        if not ok or gover::mod_compare(r.old.path, r.old.version, v) > 0 {
            main_modules.highest_replaced_field[r.old.path] = r.old.version
        }
        replacements[r.old] = r.new
    }
    for (i, m) in ms {
        main_modules.path_prefix_field[m] = m.path
        main_modules.mod_root_field[m] = root_dirs[i]
        main_modules.mod_files[m] = mod_files[i]
        main_modules.indices[m] = indices[i]
        if main_modules.mod_root_field[m] == mod_root_containing_cwd {
            main_modules.mod_containing_cwd_field = m
        }
        {
            let rel = search::in_dir(root_dirs[i], cfg::goroo_tsrc)
            if rel != "" {
                main_modules.in_goroot_src_field[m] = true
                if m.path == "std" {
                    main_modules.path_prefix_field[m] = ""
                }
            }
        }
        if mod_files[i] != nil {
            let mutable cur_module_replaces = ({module_val::Version: boolean})::new()
            for r in mod_files[i].replace {
                if replaced_by_work_file[r.old.path] {
                    continue
                }
                let mutable new_v: module_val::Version = r.new
                if work_file_path(ld) != "" and new_v.version == "" and not filepath::is_abs(new_v.path) {
                    new_v.path = filepath::join(root_dirs[i], new_v.path)
                }
                {
                    let (prev, ok) = replacements[r.old]
                    if ok and not cur_module_replaces[r.old] and prev != new_v {
                        base::fatalf("go: conflicting replacements for %v:\n\t%v\n\t%v\nuse \"go work edit -replace %v=[override]\" to resolve", r.old, prev, new_v, r.old)
                    }
                }
                cur_module_replaces[r.old] = true
                replacements[r.old] = new_v
                let (v, ok) = main_modules.highest_replaced_field[r.old.path]
                if not ok or gover::mod_compare(r.old.path, r.old.version, v) > 0 {
                    main_modules.highest_replaced_field[r.old.path] = r.old.version
                }
            }
            for t in mod_files[i].tool {
                {
                    let err = module_val::check_import_path(t.path)
                    if err != nil {
                        {
                            let (mutable e, ok) = try_as<&module_val::InvalidPathError>(err)
                            if ok {
                                e.kind = "tool"
                            }
                        }
                        base::fatal(err)
                    }
                }
                main_modules.tools_field[t.path] = true
            }
        }
    }
    return main_modules
}

// requirements_from_mod_files returns the set of non-excluded requirements from
// the global modFile.
function requirements_from_mod_files(mutable ld: &Loader, ctx: context::Context, work_file: &modfile::WorkFile, mod_files: [&modfile::File], opts: &PackageOpts) -> &Requirements {
    let mutable roots: [module_val::Version] = nil
    let mutable direct = ({string: boolean})::new()
    let mutable pruning: ModPruning = 0
    if ld.in_workspace_mode() {
        pruning = WORKSPACE
        roots = ([module_val::Version])::with_length_and_capacity(ld.main_modules.versions().length(), 2 + ld.main_modules.versions().length())
        roots.copy_from(ld.main_modules.versions())
        let go_version = gover::from_go_work(work_file)
        let mutable toolchain: string = ""
        if work_file.toolchain != nil {
            toolchain = work_file.toolchain.name
        }
        roots = append_go_and_toolchain_roots(roots, go_version, toolchain, direct)
        direct = direct_requirements(mod_files)
    } else {
        pruning = pruning_for_go_version(ld.main_modules.go_version(ld))
        if mod_files.length() != 1 {
            panic(fmt::errorf("requirementsFromModFiles called with %v modfiles outside workspace mode", mod_files.length()))
        }
        let mod_file = mod_files[0]
        (roots, direct) = roots_from_mod_file(ld, ld.main_modules.must_get_single_main_module(ld), mod_file, WITH_TOOLCHAIN_ROOT)
    }
    gover::mod_sort(roots)
    let rs = new_requirements(ld, pruning, roots, direct)
    return rs
}

type AddToolchainRoot = boolean

const OMIT_TOOLCHAIN_ROOT: AddToolchainRoot = false

const WITH_TOOLCHAIN_ROOT = true

function direct_requirements(mod_files: [&modfile::File]) -> {string: boolean} {
    let mutable direct = ({string: boolean})::new()
    for mod_file in mod_files {
        for r in mod_file.require {
            if not r.indirect {
                direct[r.mod.path] = true
            }
        }
    }
    return direct
}

function roots_from_mod_file(mutable ld: &Loader, m: module_val::Version, mod_file: &modfile::File, add_toolchain_root: AddToolchainRoot) -> ([module_val::Version], {string: boolean}) {
    let mutable roots: [module_val::Version] = nil
    let mutable direct: {string: boolean} = nil
    direct = ({string: boolean})::new()
    let mutable padding = 2
    if not add_toolchain_root {
        padding = 1
    }
    roots = ([module_val::Version])::with_capacity(padding + mod_file.require.length())
    for r in mod_file.require {
        {
            let index = ld.main_modules.index(m)
            if index != nil and index.exclude[r.mod] {
                if cfg::build_mod == "mod" {
                    fmt::fprintf(os::stderr, "go: dropping requirement on excluded version %s %s\n", r.mod.path, r.mod.version)
                } else {
                    fmt::fprintf(os::stderr, "go: ignoring requirement on excluded version %s %s\n", r.mod.path, r.mod.version)
                }
                continue
            }
        }
        roots = roots.appending(r.mod)
        if not r.indirect {
            direct[r.mod.path] = true
        }
    }
    let go_version = gover::from_go_mod(mod_file)
    let mutable toolchain: string = ""
    if add_toolchain_root and mod_file.toolchain != nil {
        toolchain = mod_file.toolchain.name
    }
    roots = append_go_and_toolchain_roots(roots, go_version, toolchain, direct)
    return (roots, direct)
}

function append_go_and_toolchain_roots(mutable roots: [module_val::Version], go_version: string, toolchain: string, mutable direct: {string: boolean}) -> [module_val::Version] {
    roots = roots.appending(module_val::Version { path: "go", version: go_version })
    direct["go"] = true
    if toolchain != "" {
        roots = roots.appending(module_val::Version { path: "toolchain", version: toolchain })
    }
    return roots
}

// set_default_build_mod sets a default value for cfg.BuildMod if the -mod flag
// wasn't provided. setDefaultBuildMod may be called multiple times.
function set_default_build_mod(mutable ld: &Loader) {
    if cfg::build_mod_explicit {
        if ld.in_workspace_mode() and cfg::build_mod != "readonly" and cfg::build_mod != "vendor" {
            when cfg::cmd_name is {
                "work sync" | "mod graph" | "mod verify" | "mod why" => {
                    panic("in workspace mode and -mod was set explicitly, but command doesn't support setting -mod")
                }
                _ => {
                    base::fatalf("go: -mod may only be set to readonly or vendor when in workspace mode, but it is set to %q" + "\n\tRemove the -mod flag to use the default readonly value, " + "\n\tor set GOWORK=off to disable workspace mode.", cfg::build_mod)
                }
            }
        }
        return
    }
    when cfg::cmd_name is {
        "get" | "mod download" | "mod init" | "mod tidy" | "work sync" => {
            cfg::build_mod = "mod"
            return
        }
        "mod graph" | "mod verify" | "mod why" => {
            cfg::build_mod = "mod"
            return
        }
        "mod vendor" | "work vendor" => {
            cfg::build_mod = "readonly"
            return
        }
    }
    if ld.mod_roots == nil {
        if ld.allow_missing_module_imports_field {
            cfg::build_mod = "mod"
        } else {
            cfg::build_mod = "readonly"
        }
        return
    }
    if ld.mod_roots.length() >= 1 {
        let mutable go_version: string = ""
        let mutable version_source: string = ""
        if ld.in_workspace_mode() {
            version_source = "go.work"
            {
                let wfg = ld.main_modules.work_file().go
                if wfg != nil {
                    go_version = wfg.version
                }
            }
        } else {
            version_source = "go.mod"
            let index = ld.main_modules.get_single_index_or_nil(ld)
            if index != nil {
                go_version = index.go_version
            }
        }
        let mutable vendor_dir = ""
        if ld.work_file_path != "" {
            vendor_dir = filepath::join(filepath::dir(ld.work_file_path), "vendor")
        } else {
            if ld.mod_roots.length() != 1 {
                panic(fmt::errorf("outside workspace mode, but have %v modRoots", ld.mod_roots))
            }
            vendor_dir = filepath::join(ld.mod_roots[0], "vendor")
        }
        {
            let (fi, err) = fsys::stat(vendor_dir)
            if err == nil and fi.is_dir() {
                if go_version != "" {
                    if not strings::has_prefix(go_version, "0.") and gover::compare(go_version, "1.14") < 0 {
                        cfg::build_mod_reason = fmt::sprintf("Go version in " + version_source + " is %s, so vendor directory was not used.", go_version)
                    } else {
                        let (vendored_workspace, err) = modules_text_is_for_workspace(vendor_dir)
                        if err != nil {
                            base::fatalf("go: reading modules.txt for vendor directory: %v", err)
                        }
                        if vendored_workspace != (version_source == "go.work") {
                            if vendored_workspace {
                                cfg::build_mod_reason = "Outside workspace mode, but vendor directory is for a workspace."
                            } else {
                                cfg::build_mod_reason = "In workspace mode, but vendor directory is not for a workspace"
                            }
                        } else {
                            cfg::build_mod = "vendor"
                            cfg::build_mod_reason = "Go version in " + version_source + " is at least 1.14 and vendor directory exists."
                            return
                        }
                    }
                } else {
                    cfg::build_mod_reason = fmt::sprintf("Go version in %s is unspecified, so vendor directory was not used.", version_source)
                }
            }
        }
    }
    cfg::build_mod = "readonly"
}

function modules_text_is_for_workspace(vendor_dir: string) -> (boolean, Error) {
    let (mutable f, mutable err) = fsys::open(filepath::join(vendor_dir, "modules.txt"))
    if errors::is(err, os::err_not_exist) {
        return (false, nil)
    }
    if err != nil {
        return (false, err)
    }
    defer f.close()
    let buf: [byte; 512] = ([byte; 512])::zero()
    let mutable n: integer = 0
    (n, err) = f.read(buf[..])
    if err != nil and err != io::eof {
        return (false, err)
    }
    let (line, _, _) = strings::cut(buf[..<n] as string, "\n")
    {
        let (annotations, ok) = strings::cut_prefix(line, "## ")
        if ok {
            for entry in strings::split_seq(annotations, ";") {
                entry = strings::trim_space(entry)
                if entry == "workspace" {
                    return (true, nil)
                }
            }
        }
    }
    return (false, nil)
}

function must_have_complete_requirements(mutable ld: &Loader) -> boolean {
    return cfg::build_mod != "mod" and not ld.in_workspace_mode()
}

// add_go_stmt adds a go directive to the go.mod file if it does not already
// include one. The 'go' version added, if any, is the latest version supported
// by this toolchain.
function add_go_stmt(mod_file: &modfile::File, mod: module_val::Version, v: string) {
    if mod_file.go != nil and mod_file.go.version != "" {
        return
    }
    force_go_stmt(mod_file, mod, v)
}

function force_go_stmt(mutable mod_file: &modfile::File, mod: module_val::Version, v: string) {
    {
        let err = mod_file.add_go_stmt(v)
        if err != nil {
            base::fatalf("go: internal error: %v", err)
        }
    }
    raw_go_version.store(mod, v)
}

let alt_configs = [".git/config"]

function find_module_root(mutable dir: string) -> string {
    if dir == "" {
        panic("dir not set")
    }
    dir = filepath::clean(dir)
    loop {
        if has_mod_file_in_dir(dir) {
            return dir
        }
        let d = filepath::dir(dir)
        if d == dir {
            break
        }
        dir = d
    }
    return ""
}

function find_workspace_file(mutable dir: string) -> string {
    if dir == "" {
        panic("dir not set")
    }
    dir = filepath::clean(dir)
    loop {
        for wname in ["x.work", "go.work"] {
            let f = filepath::join(dir, wname)
            {
                let (fi, err) = fsys::stat(f)
                if err == nil and not fi.is_dir() {
                    return f
                }
            }
        }
        let d = filepath::dir(dir)
        if d == dir {
            break
        }
        if d == cfg::goroot {
            return ""
        }
        dir = d
    }
    return ""
}

function find_alt_config(mutable dir: string) -> (string, string) {
    if dir == "" {
        panic("dir not set")
    }
    dir = filepath::clean(dir)
    {
        let rel = search::in_dir(dir, cfg::build_context.goroot)
        if rel != "" {
            return ("", "")
        }
    }
    loop {
        for name in alt_configs {
            {
                let (fi, err) = fsys::stat(filepath::join(dir, name))
                if err == nil and not fi.is_dir() {
                    return (dir, name)
                }
            }
        }
        let d = filepath::dir(dir)
        if d == dir {
            break
        }
        dir = d
    }
    return ("", "")
}

function find_module_path(dir: string) -> (string, Error) {
    let (list, _) = os::read_dir(dir)
    for info in list {
        if info.type().is_regular() and (strings::has_suffix(info.name(), ".go") or strings::has_suffix(info.name(), ".x")) {
            {
                let com = find_import_comment(filepath::join(dir, info.name()))
                if com != "" {
                    return (com, nil)
                }
            }
        }
    }
    for info1 in list {
        if info1.is_dir() {
            let (files, _) = os::read_dir(filepath::join(dir, info1.name()))
            for info2 in files {
                if info2.type().is_regular() and (strings::has_suffix(info2.name(), ".go") or strings::has_suffix(info2.name(), ".x")) {
                    {
                        let com = find_import_comment(filepath::join(dir, info1.name(), info2.name()))
                        if com != "" {
                            return (path::dir(com), nil)
                        }
                    }
                }
            }
        }
    }
    let mutable bad_path_err: Error = nil
    for gpdir in filepath::split_list(cfg::build_context.gopath) {
        if gpdir == "" {
            continue
        }
        {
            let rel = search::in_dir(dir, filepath::join(gpdir, "src"))
            if rel != "" and rel != "." {
                let path = filepath::to_slash(rel)
                {
                    let err = module_val::check_import_path(path)
                    if err != nil {
                        bad_path_err = err
                        break
                    }
                }
                return (path, nil)
            }
        }
    }
    let mutable reason = "outside GOPATH, module path must be specified"
    if bad_path_err != nil {
        reason = fmt::sprintf("bad module path inferred from directory in GOPATH: %v", bad_path_err)
    }
    let msg = "cannot determine module path for source directory %s (%s)\n\nExample usage:\n\t'go mod init example.com/m' to initialize a v0 or v1 module\n\t'go mod init example.com/m/v2' to initialize a v2 module\n\nRun 'go help mod init' for more information.\n"
    return ("", fmt::errorf(msg, dir, reason))
}

let mutable import_comment_re = lazyregexp::new("(?m)^package[ \\t]+[^ \\t\\r\\n/]+[ \\t]+//[ \\t]+import[ \\t]+(\\\"[^\"]+\\\")[ \\t]*\\r?\\n")

function find_import_comment(file: string) -> string {
    let (data, mutable err) = os::read_file(file)
    if err != nil {
        return ""
    }
    let m = import_comment_re.find_submatch(data)
    if m == nil {
        return ""
    }
    let mutable path: string = ""
    (path, err) = strconv::unquote(m[1] as string)
    if err != nil {
        return ""
    }
    return path
}

// WriteOpts control the behavior of WriteGoMod.
export struct WriteOpts {
    export drop_toolchain: boolean,
    export explicit_toolchain: boolean,
    export add_tools: [string],
    export drop_tools: [string],
    export tidy_wrote_go: boolean,
}

// write_go_mod writes the current build list back to go.mod.
export function write_go_mod(mutable ld: &Loader, ctx: context::Context, opts: WriteOpts) -> Error {
    ld.requirements = load_mod_file(ld, ctx)
    return commit_requirements(ld, ctx, opts)
}

let err_no_change = errors::new("no update needed")

// update_go_mod_from_reqs returns a modified go.mod file using the current
// requirements. It does not commit these changes to disk.
export function update_go_mod_from_reqs(mutable ld: &Loader, ctx: context::Context, opts: WriteOpts) -> ([byte], [byte], &modfile::File, Error) {
    let mutable before: [byte] = nil
    let mutable after: [byte] = nil
    let mutable mod_file: &modfile::File = nil
    let mutable err: Error = nil
    if ld.main_modules.len() != 1 or ld.main_modules.mod_root(ld.main_modules.versions()[0]) == "" {
        return (nil, nil, nil, err_no_change)
    }
    let main_module = ld.main_modules.must_get_single_main_module(ld)
    mod_file = ld.main_modules.mod_file(main_module)
    if mod_file == nil {
        return (nil, nil, nil, err_no_change)
    }
    (before, err) = mod_file.format()
    if err != nil {
        return (nil, nil, nil, err)
    }
    let mutable list: [&modfile::Require] = nil
    let mutable toolchain = ""
    let mutable go_version = ""
    for m in ld.requirements.root_modules {
        if m.path == "go" {
            go_version = m.version
            continue
        }
        if m.path == "toolchain" {
            toolchain = m.version
            continue
        }
        list = list.appending(&modfile::Require { mod: m, indirect: not ld.requirements.direct[m.path] })
    }
    if go_version == "" {
        base::fatalf("go: internal error: missing go root module in WriteGoMod")
    }
    if gover::compare(go_version, gover::local()) > 0 {
        return (nil, nil, nil, &gover::TooNewError { what: "updating go.mod", go_version: go_version })
    }
    let mutable wrote_go = opts.tidy_wrote_go
    if (not wrote_go and mod_file.go == nil) or mod_file.go.version != go_version {
        let always_update = cfg::build_mod == "mod" or cfg::cmd_name == "mod tidy" or cfg::cmd_name == "get"
        if mod_file.go == nil and go_version == gover::DEFAULT_GO_MOD_VERSION and not always_update {
        } else {
            wrote_go = true
            force_go_stmt(mod_file, main_module, go_version)
        }
    }
    let mutable tools = ({string: boolean})::new()
    for t in mod_file.tool {
        tools[t.path] = true
    }
    for t in opts.drop_tools {
        tools.remove(t)
    }
    for t in opts.add_tools {
        tools[t] = true
    }
    if tools.length() > 0 and gover::compare(go_version, gover::GO_MOD_TOOL_VERSION) < 0 and cfg::cmd_name == "get" {
        if opts.explicit_toolchain {
            return (nil, nil, nil, errors::new(gover::GO_MOD_TOOL_VERSION + " is required for tool directives in go.mod: go get go@" + gover::GO_MOD_TOOL_VERSION + ".0"))
        }
        go_version = gover::GO_MOD_TOOL_VERSION
        force_go_stmt(mod_file, main_module, gover::GO_MOD_TOOL_VERSION)
    }
    if toolchain == "" {
        toolchain = "go" + go_version
    }
    let tool_vers = gover::from_toolchain(toolchain)
    if opts.drop_toolchain or toolchain == "go" + go_version or (gover::compare(tool_vers, gover::GO_STRICT_VERSION) < 0 and not opts.explicit_toolchain) {
        mod_file.drop_toolchain_stmt()
    } else {
        mod_file.add_toolchain_stmt(toolchain)
    }
    for path in opts.add_tools {
        mod_file.add_tool(path)
    }
    for path in opts.drop_tools {
        mod_file.drop_tool(path)
    }
    if gover::compare(go_version, gover::SEPARATE_INDIRECT_VERSION) < 0 {
        mod_file.set_require(list)
    } else if gover::compare(go_version, gover::SIMPLIFY_REQUIRE_VERSION) < 0 {
        mod_file.set_require_separate_indirect(list)
    } else {
        mod_file.set_require_at_most_two(list)
    }
    mod_file.cleanup()
    (after, err) = mod_file.format()
    if err != nil {
        return (nil, nil, nil, err)
    }
    return (before, after, mod_file, nil)
}

// commit_requirements ensures go.mod and go.sum are up to date with the current
// requirements.
// In "mod" mode, commitRequirements writes changes to go.mod and go.sum.
// In "readonly" and "vendor" modes, commitRequirements returns an error if
// go.mod or go.sum are out of date in a semantically significant way.
// In workspace mode, commitRequirements only writes changes to go.work.sum.
function commit_requirements(mutable ld: &Loader, ctx: context::Context, opts: WriteOpts) -> Error {
    let mutable err: Error = nil
    if ld.in_workspace_mode() {
        return ld.fetcher().write_go_sum(ctx, keep_sums(ld, ctx, ld.pkg_loader, ld.requirements, ADD_BUILD_LIST_ZIP_SUMS), must_have_complete_requirements(ld))
    }
    let mutable updated_go_mod: [byte] = nil
    let mutable mod_file: &modfile::File = nil
    (_, updated_go_mod, mod_file, err) = update_go_mod_from_reqs(ld, ctx, opts)
    if err != nil {
        if errors::is(err, err_no_change) {
            return nil
        }
        return err
    }
    let mutable index = ld.main_modules.get_single_index_or_nil(ld)
    let dirty = index.mod_file_is_dirty(mod_file) or opts.drop_tools.length() > 0 or opts.add_tools.length() > 0
    if dirty and cfg::build_mod != "mod" {
        return err_go_mod_dirty
    }
    if not dirty and cfg::cmd_name != "mod tidy" {
        if cfg::cmd_name != "mod init" {
            {
                let err = ld.fetcher().write_go_sum(ctx, keep_sums(ld, ctx, ld.pkg_loader, ld.requirements, ADD_BUILD_LIST_ZIP_SUMS), must_have_complete_requirements(ld))
                if err != nil {
                    return err
                }
            }
        }
        return nil
    }
    let main_module = ld.main_modules.must_get_single_main_module(ld)
    let mod_file_path_1 = mod_file_path(ld.main_modules.mod_root(main_module))
    if fsys::replaced(mod_file_path_1) {
        if dirty {
            return errors::new("updates to go.mod needed, but go.mod is part of the overlay specified with -overlay")
        }
        return nil
    }
    defer function() {
        ld.main_modules.set_index(main_module, index_mod_file(updated_go_mod, mod_file, main_module, false))
        if cfg::cmd_name != "mod init" {
            if err == nil {
                err = ld.fetcher().write_go_sum(ctx, keep_sums(ld, ctx, ld.pkg_loader, ld.requirements, ADD_BUILD_LIST_ZIP_SUMS), must_have_complete_requirements(ld))
            }
        }
    }()
    {
        let (unlock, err) = modfetch::side_lock(ctx)
        if err == nil {
            defer unlock()
        }
    }
    err = lockedfile::transform(mod_file_path_1, function(old: [byte]) -> ([byte], Error) {
        if bytes::equal(old, updated_go_mod) {
            return (nil, err_no_change)
        }
        if index != nil and not bytes::equal(old, index.data) {
            return (nil, fmt::errorf("existing contents have changed since last read"))
        }
        return (updated_go_mod, nil)
    })
    if err != nil and err != err_no_change {
        return fmt::errorf("updating go.mod: %w", err)
    }
    return nil
}

// keep_sums returns the set of modules (and go.mod file entries) for which
// checksums would be needed in order to reload the same set of packages
// loaded by the most recent call to LoadPackages or ImportFromFiles,
// including any go.mod files needed to reconstruct the MVS result
// or identify go versions,
// in addition to the checksums for every module in keepMods.
function keep_sums(mutable ld: &Loader, ctx: context::Context, mutable pld: &PackageLoader, mutable rs: &Requirements, which: WhichSums) -> {module_val::Version: boolean} {
    let mutable keep = ({module_val::Version: boolean})::new()
    let mutable keep_mod_sums_for_zip_sums = true
    if pld == nil {
        if gover::compare(ld.main_modules.go_version(ld), gover::TIDY_GO_MOD_SUM_VERSION) < 0 and cfg::build_mod != "mod" {
            keep_mod_sums_for_zip_sums = false
        }
    } else {
        let mutable keep_pkg_go_mod_sums = true
        if gover::compare(pld.loader_params.requirements.go_version(ld), gover::TIDY_GO_MOD_SUM_VERSION) < 0 and (pld.loader_params.package_opts.tidy or cfg::build_mod != "mod") {
            keep_pkg_go_mod_sums = false
            keep_mod_sums_for_zip_sums = false
        }
        for pkg in pld.pkgs {
            if pkg.test_of != nil or (pkg.mod.path == "" and pkg.err == nil) or module_val::check_import_path(pkg.path) != nil {
                continue
            }
            if keep_pkg_go_mod_sums {
                let r = resolve_replacement(ld, pkg.mod)
                keep[modkey(r)] = true
            }
            if rs.pruning == PRUNED and pkg.mod.path != "" {
                {
                    let (v, ok) = rs.root_selected(ld, pkg.mod.path)
                    if ok and v == pkg.mod.version {
                        {
                            let mutable prefix = pkg.path
                            while prefix != "." {
                                {
                                    let (v, ok) = rs.root_selected(ld, prefix)
                                    if ok and v != "none" {
                                        let m = module_val::Version { path: prefix, version: v }
                                        let r = resolve_replacement(ld, m)
                                        keep[r] = true
                                    }
                                }
                                prefix = path::dir(prefix)
                            }
                        }
                        continue
                    }
                }
            }
            let (mutable mg, _) = rs.graph(ld, ctx)
            {
                let mutable prefix = pkg.path
                while prefix != "." {
                    {
                        let v = mg.selected(prefix)
                        if v != "none" {
                            let m = module_val::Version { path: prefix, version: v }
                            let r = resolve_replacement(ld, m)
                            keep[r] = true
                        }
                    }
                    prefix = path::dir(prefix)
                }
            }
        }
    }
    if rs.graph_field.load() == nil {
        for m in rs.root_modules {
            let r = resolve_replacement(ld, m)
            keep[modkey(r)] = true
            if which == ADD_BUILD_LIST_ZIP_SUMS {
                keep[r] = true
            }
        }
    } else {
        let (mutable mg, _) = rs.graph(ld, ctx)
        mg.walk_breadth_first(function(m: module_val::Version) {
            {
                let (_, ok) = mg.required_by(m)
                if ok {
                    let r = resolve_replacement(ld, m)
                    keep[modkey(r)] = true
                }
            }
        })
        if which == ADD_BUILD_LIST_ZIP_SUMS {
            for m in mg.build_list() {
                let r = resolve_replacement(ld, m)
                if keep_mod_sums_for_zip_sums {
                    keep[modkey(r)] = true
                }
                keep[r] = true
            }
        }
    }
    return keep
}

type WhichSums = int8

const LOADED_ZIP_SUMS_ONLY = 0

const ADD_BUILD_LIST_ZIP_SUMS = 1

// modkey returns the module.Version under which the checksum for m's go.mod
// file is stored in the go.sum file.
function modkey(m: module_val::Version) -> module_val::Version {
    return module_val::Version { path: m.path, version: m.version + "/go.mod" }
}

function suggest_module_path(path: string) -> string {
    let mutable m: string = ""
    let mutable i = path.length()
    while i > 0 and (('0' <= path[i - 1] and path[i - 1] <= '9') or path[i - 1] == '.') {
        i -= 1
    }
    let mutable url = path[..<i]
    url = strings::trim_suffix(url, "/v")
    url = strings::trim_suffix(url, "/")
    let f = function(c: character) -> boolean {
        return c > '9' or c < '0'
    }
    let s = strings::fields_func(path[i..], f)
    if s.length() > 0 {
        m = s[0]
    }
    m = strings::trim_left(m, "0")
    if m == "" or m == "1" {
        return url + "/v2"
    }
    return url + "/v" + m
}

function suggest_gopkg_in(path: string) -> string {
    let mutable m: string = ""
    let mutable i = path.length()
    while i > 0 and (('0' <= path[i - 1] and path[i - 1] <= '9') or path[i - 1] == '.') {
        i -= 1
    }
    let mutable url = path[..<i]
    url = strings::trim_suffix(url, ".v")
    url = strings::trim_suffix(url, "/v")
    url = strings::trim_suffix(url, "/")
    let f = function(c: character) -> boolean {
        return c > '9' or c < '0'
    }
    let s = strings::fields_func(path, f)
    if s.length() > 0 {
        m = s[0]
    }
    m = strings::trim_left(m, "0")
    if m == "" {
        return url + ".v1"
    }
    return url + ".v" + m
}

export function check_godebug(verb: string, k: string, v: string) -> Error {
    if strings::contains_any(k, " \t") {
        return fmt::errorf("key contains space")
    }
    if strings::contains_any(v, " \t") {
        return fmt::errorf("value contains space")
    }
    if strings::contains_any(k, ",") {
        return fmt::errorf("key contains comma")
    }
    if strings::contains_any(v, ",") {
        return fmt::errorf("value contains comma")
    }
    if k == "default" {
        if not strings::has_prefix(v, "go") or not gover::is_valid(v["go".length()..]) {
            return fmt::errorf("value for default= must be goVERSION")
        }
        if gover::compare(v["go".length()..], gover::local()) > 0 {
            return fmt::errorf("default=%s too new (toolchain is go%s)", v, gover::local())
        }
        return nil
    }
    if godebugs::lookup(k) != nil {
        return nil
    }
    for info in godebugs::removed {
        if info.name == k {
            if info.old(v) {
                return fmt::errorf("removed GODEBUG %q set to old value %q (https://go.dev/doc/godebug#go-1%v)", k, v, info.removed)
            }
            return nil
        }
    }
    return fmt::errorf("unknown %s %q", verb, k)
}
