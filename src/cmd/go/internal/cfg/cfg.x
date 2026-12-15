// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cfg holds configuration shared by multiple parts
// of the go command.

// X 0.0.1 — src/cmd/go/internal/cfg/cfg.x
module cfg

import bytes
import context
import fmt
import go.build
import internal.buildcfg
import internal.cfg
import internal.platform
import io
import io.fs
import os
import path.filepath
import runtime
import strings
import sync
import time
import cmd.go.internal.fsys
import cmd.internal.pathcache

export let mutable goos = env_or("GOOS", build::default.goos)

export let mutable goarch = env_or("GOARCH", build::default.goarch)

export let mutable exe_suffix = exe_suffix_inner()

// modules_enabled specifies whether the go command is running
// in module-aware mode (as opposed to GOPATH mode).
// It is equal to modload.Enabled, but not all packages can import modload.
export let mutable modules_enabled: boolean

function exe_suffix_inner() -> string {
    if goos == "windows" {
        return ".exe"
    }
    return ""
}

let mutable installed_goos: string

let mutable installed_goarch: string

// tool_exe_suffix returns the suffix for executables installed
// in build.ToolDir.
export function tool_exe_suffix() -> string {
    if installed_goos == "windows" {
        return ".exe"
    }
    return ""
}

export let mutable build_a: boolean

export let mutable build_buildmode: string

export let build_buildvcs = "auto"

export let mutable build_context = default_context()

export let mutable build_mod: string

export let mutable build_mod_explicit: boolean

export let mutable build_mod_reason: string

export let mutable build_linkshared: boolean

export let mutable build_m_san: boolean

export let mutable build_a_san: boolean

export let mutable build_cover: boolean

export let mutable build_cover_mode: string

export let mutable build_cover_pkg: [string]

export let mutable build_json: boolean

export let mutable build_n: boolean

export let mutable build_o: string

export let build_p = runtime::gomaxprocs(0)

export let mutable build_pgo: string

export let mutable build_pkgdir: string

export let mutable build_race: boolean

export let mutable build_toolexec: [string]

export let mutable build_toolchain_name: string

export let mutable build_toolchain_compiler: () -> string

export let mutable build_toolchain_linker: () -> string

export let mutable build_trimpath: boolean

export let mutable build_v: boolean

export let mutable build_work: boolean

export let mutable build_x: boolean

export let mutable mod_cache_rw: boolean

export let mutable mod_file: string

export let mutable cmd_name: string

export let mutable debug_actiongraph: string

export let mutable debug_trace: string

export let mutable debug_runtime_trace: string

// go_path_error is set when GOPATH is not set. it contains an
// explanation why GOPATH is unset.
export let mutable go_path_error: string

export let mutable gopath_changed: boolean

export let mutable cgo_changed: boolean

function default_context() -> build::Context {
    let mutable ctxt = build::default
    ctxt.join_path = filepath::join
    (ctxt.gopath, gopath_changed) = env_or_and_changed("GOPATH", gopath(ctxt))
    ctxt.goos = goos
    ctxt.goarch = goarch
    let mutable save: [string] = nil
    for tag in ctxt.tool_tags {
        if not strings::has_prefix(tag, "goexperiment.") {
            save = save.appending(tag)
        }
    }
    ctxt.tool_tags = save
    let mutable default_cgo_enabled = false
    if buildcfg::DEFAULT_CGO_ENABLED == "1" {
        default_cgo_enabled = true
    } else if buildcfg::DEFAULT_CGO_ENABLED == "0" {
    } else if runtime::GOARCH == ctxt.goarch and runtime::GOOS == ctxt.goos {
        default_cgo_enabled = platform::cgo_supported(ctxt.goos, ctxt.goarch)
        if ctxt.cgo_enabled {
            if os::getenv("CC") == "" {
                let cc = default_cc(ctxt.goos, ctxt.goarch)
                {
                    let (_, err) = pathcache::look_path(cc)
                    if err != nil {
                        default_cgo_enabled = false
                    }
                }
            }
        }
    }
    ctxt.cgo_enabled = default_cgo_enabled
    {
        let v = getenv("CGO_ENABLED")
        if v == "0" or v == "1" {
            ctxt.cgo_enabled = v[0] == '1'
        }
    }
    cgo_changed = ctxt.cgo_enabled != default_cgo_enabled
    ctxt.open_file = function(path: string) -> (io::ReadCloser, Error) {
        return fsys::open(path)
    }
    ctxt.read_dir = function(path: string) -> ([fs::FileInfo], Error) {
        let (dirs, err) = fsys::read_dir(path)
        let mutable infos = ([fs::FileInfo])::with_length(dirs.length())
        for (i, dir) in dirs {
            infos[i] = &DirInfo { dir: dir }
        }
        return (infos, err)
    }
    ctxt.is_dir = function(path: string) -> boolean {
        let (is_dir, err) = fsys::is_dir(path)
        return err == nil and is_dir
    }
    return ctxt
}

function init() {
    set_goroot(getenv("GOROOT"), false)
}

// force_host forces GOOS and GOARCH to runtime.GOOS and runtime.GOARCH.
// This is used by go tool to build tools for the go command's own
// GOOS and GOARCH.
export function force_host() {
    goos = runtime::GOOS
    goarch = runtime::GOARCH
    exe_suffix = exe_suffix_inner()
    go386 = buildcfg::DEFAULT_GO386
    goamd64 = buildcfg::DEFAULT_GOAMD64
    goarm = buildcfg::DEFAULT_GOARM
    goarm64 = buildcfg::DEFAULT_GOARM64
    gomips = buildcfg::DEFAULT_GOMIPS
    gomips64 = buildcfg::DEFAULT_GOMIPS64
    goppc64 = buildcfg::DEFAULT_GOPPC64
    goriscv64 = buildcfg::DEFAULT_GORISCV64
    gowasm = ""
    build_context = default_context()
    set_goroot(getenv("GOROOT"), false)
    compute_experiment()
}

// set_goroot sets GOROOT and associated variables to the given values.
// If isTestGo is true, build.ToolDir is set based on the TESTGO_GOHOSTOS and
// TESTGO_GOHOSTARCH environment variables instead of runtime.GOOS and
// runtime.GOARCH.
export function set_goroot(goroot_1: string, is_test_go: boolean) {
    build_context.goroot = goroot_1
    goroot = goroot_1
    if goroot_1 == "" {
        goroo_tbin = ""
        goroo_tpkg = ""
        goroo_tsrc = ""
    } else {
        goroo_tbin = filepath::join(goroot_1, "bin")
        goroo_tpkg = filepath::join(goroot_1, "pkg")
        goroo_tsrc = filepath::join(goroot_1, "src")
    }
    installed_goos = runtime::GOOS
    installed_goarch = runtime::GOARCH
    if is_test_go {
        {
            let test_os = os::getenv("TESTGO_GOHOSTOS")
            if test_os != "" {
                installed_goos = test_os
            }
        }
        {
            let test_arch = os::getenv("TESTGO_GOHOSTARCH")
            if test_arch != "" {
                installed_goarch = test_arch
            }
        }
    }
    if runtime::COMPILER != "gccgo" {
        if goroot_1 == "" {
            build::tool_dir = ""
        } else {
            build::tool_dir = filepath::join(goroo_tpkg, "tool", installed_goos + "_" + installed_goarch)
        }
    }
}

// raw_goexperiment is the GOEXPERIMENT value set by the user.
export let raw_goexperiment = env_or("GOEXPERIMENT", buildcfg::DEFAULT_GOEXPERIMENT)

// clean_goexperiment is the minimal GOEXPERIMENT value needed to reproduce the
// experiments enabled by RawGOEXPERIMENT.
export let mutable clean_goexperiment = raw_goexperiment

export let mutable experiment: &buildcfg::ExperimentFlags

export let mutable experiment_err: Error

function init() {
    compute_experiment()
}

function compute_experiment() {
    (experiment, experiment_err) = buildcfg::parse_goexperiment(goos, goarch, raw_goexperiment)
    if experiment_err != nil {
        return
    }
    clean_goexperiment = experiment.string()
    let exps = experiment.enabled()
    let mutable exp_tags = ([string])::with_capacity(exps.length() + build_context.tool_tags.length())
    for exp in exps {
        exp_tags = exp_tags.appending("goexperiment." + exp)
    }
    build_context.tool_tags = exp_tags.extend(build_context.tool_tags)
}

// An EnvVar is an environment variable Name=Value.
export struct EnvVar {
    export name: string,
    export value: string,
    export changed: boolean,
}

// orig_env is the original environment of the program at startup.
export let mutable orig_env: [string]

// cmd_env is the new environment for running go tool commands.
// User binaries (during go test or go run) are run with OrigEnv,
// not CmdEnv.
export let mutable cmd_env: [EnvVar]

let mutable env_cache: struct { once: sync::Once, m: {string: string}, goroot: {string: string} }

let go_to_x_env_inner: {string: string} = {
    "GO111MODULE": "X111MODULE",
    "GO386": "X386",
    "GOAMD64": "XAMD64",
    "GOARCH": "XARCH",
    "GOARM": "XARM",
    "GOARM64": "XARM64",
    "GOAUTH": "XAUTH",
    "GOBIN": "XBIN",
    "GOCACHE": "XCACHE",
    "GOCACHEPROG": "XCACHEPROG",
    "GODEBUG": "XDEBUG",
    "GOENV": "XENV",
    "GOEXE": "XEXE",
    "GOEXPERIMENT": "XEXPERIMENT",
    "GOFIPS140": "XFIPS140",
    "GOFLAGS": "XFLAGS",
    "GOGCCFLAGS": "XGCCFLAGS",
    "GOHOSTARCH": "XHOSTARCH",
    "GOHOSTOS": "XHOSTOS",
    "GOINSECURE": "XINSECURE",
    "GOMIPS": "XMIPS",
    "GOMIPS64": "XMIPS64",
    "GOMOD": "XMOD",
    "GOMODCACHE": "XMODCACHE",
    "GONOPROXY": "XNOPROXY",
    "GONOSUMDB": "XNOSUMDB",
    "GOOS": "XOS",
    "GOPACKAGESDRIVER": "XPACKAGESDRIVER",
    "GOPATH": "XPATH",
    "GOPPC64": "XPPC64",
    "GOPRIVATE": "XPRIVATE",
    "GOPROXY": "XPROXY",
    "GORISCV64": "XRISCV64",
    "GOROOT": "XROOT",
    "GOSUMDB": "XSUMDB",
    "GOTELEMETRY": "XTELEMETRY",
    "GOTELEMETRYDIR": "XTELEMETRYDIR",
    "GOTMPDIR": "XTMPDIR",
    "GOTOOLCHAIN": "XTOOLCHAIN",
    "GOTOOLDIR": "XTOOLDIR",
    "GOVCS": "XVCS",
    "GOVERSION": "XVERSION",
    "GOWASM": "XWASM",
    "GOWORK": "XWORK",
}

let x_to_go_env = function() -> {string: string} {
    let mutable m = ({string: string})::with_capacity(go_to_x_env_inner.length())
    for (k, v) in go_to_x_env_inner {
        m[v] = k
    }
    return m
}()

// go_to_x_env returns the X* display/env name corresponding to a canonical GO* key.
export function go_to_x_env(key: string) -> string {
    {
        let (x, ok) = go_to_x_env_inner[key]
        if ok {
            return x
        }
    }
    return key
}

// canonical_env_key normalizes an X* environment key to its canonical internal key.
export function canonical_env_key(key: string) -> string {
    {
        let (g, ok) = x_to_go_env[key]
        if ok {
            return g
        }
    }
    return key
}

// env_file returns the name of the X environment configuration file,
// and reports whether the effective value differs from the default.
export function env_file() -> (string, boolean, Error) {
    for k in (([string]) { "XENV", "GOENV" }) {
        {
            let file = os::getenv(k)
            if file != "" {
                if file == "off" {
                    return ("", false, fmt::errorf("%s=off", k))
                }
                return (file, true, nil)
            }
        }
    }
    let (dir, err) = os::user_config_dir()
    if err != nil {
        return ("", false, err)
    }
    if dir == "" {
        return ("", false, fmt::errorf("missing user-config dir"))
    }
    return (filepath::join(dir, "x/env"), false, nil)
}

function init_env_cache() {
    env_cache.m = ({string: string})::new()
    env_cache.goroot = ({string: string})::new()
    {
        let (file, _, _) = env_file()
        if file != "" {
            read_env_file(file, "user")
        }
    }
    let goroot = find_goroot(env_cache.m["GOROOT"])
    if goroot != "" {
        let xenv_path = filepath::join(goroot, "x.env")
        {
            let (_, err) = os::stat(xenv_path)
            if err == nil {
                read_env_file(xenv_path, "GOROOT")
            } else {
                read_env_file(filepath::join(goroot, "go.env"), "GOROOT")
            }
        }
    }
    env_cache.m["GOROOT"] = goroot
}

function read_env_file(file: string, source: string) {
    if file == "" {
        return
    }
    let (mutable data, err) = os::read_file(file)
    if err != nil {
        return
    }
    while data.length() > 0 {
        let mutable line = data
        let mutable i = bytes::index_byte(data, '\n')
        if i >= 0 {
            (line, data) = (line[..<i], data[i + 1..])
        } else {
            data = nil
        }
        i = bytes::index_byte(line, '=')
        if i < 0 or line[0] < 'A' or 'Z' < line[0] {
            continue
        }
        let key_str = canonical_env_key(line[..<i] as string)
        let val = line[i + 1..] as string
        if source == "GOROOT" {
            env_cache.goroot[key_str] = val
            {
                let (_, ok) = env_cache.m[key_str]
                if ok {
                    continue
                }
            }
        }
        env_cache.m[key_str] = val
    }
}

// getenv gets the value for the configuration key.
// It consults the operating system environment
// and then the go/env file.
// If Getenv is called for a key that cannot be set
// in the go/env file (for example GODEBUG), it panics.
// This ensures that CanGetenv is accurate, so that
// 'go env -w' stays in sync with what Getenv can retrieve.
export function getenv(mutable key: string) -> string {
    key = canonical_env_key(key)
    if not can_getenv(key) {
        when key is {
            "CGO_TEST_ALLOW" | "CGO_TEST_DISALLOW" | "CGO_test_ALLOW" | "CGO_test_DISALLOW" => {
            }
            _ => {
                panic("internal error: invalid Getenv " + key)
            }
        }
    }
    {
        let x_key = go_to_x_env_inner[key]
        if x_key != "" {
            {
                let val = os::getenv(x_key)
                if val != "" {
                    return val
                }
            }
        }
    }
    let val = os::getenv(key)
    if val != "" {
        return val
    }
    env_cache.once.do(init_env_cache)
    return env_cache.m[key]
}

// can_getenv reports whether key is a valid x/env or go/env configuration key.
export function can_getenv(mutable key: string) -> boolean {
    key = canonical_env_key(key)
    env_cache.once.do(init_env_cache)
    {
        let (_, ok) = env_cache.m[key]
        if ok {
            return true
        }
    }
    return strings::contains(cfg::KNOWN_ENV, "\t" + key + "\n")
}

export let mutable goroot: string

// Either empty or produced by filepath.Join(GOROOT, …).
export let mutable goroo_tbin: string

export let mutable goroo_tpkg: string

export let mutable goroo_tsrc: string

export let (gobin, gobin_changed) = env_or_and_changed("GOBIN", "")

export let (gocacheprog, gocacheprog_changed) = env_or_and_changed("GOCACHEPROG", "")

export let (gomodcache, gomodcache_changed) = env_or_and_changed("GOMODCACHE", gopath_dir("pkg/mod"))

// Used in envcmd.MkEnv and build ID computations.
export let (mutable goarm64, go_arm64_changed) = env_or_and_changed("GOARM64", buildcfg::DEFAULT_GOARM64)

export let (mutable goarm, go_arm_changed) = env_or_and_changed("GOARM", buildcfg::DEFAULT_GOARM)

export let (mutable go386, go386_changed) = env_or_and_changed("GO386", buildcfg::DEFAULT_GO386)

export let (mutable goamd64, go_amd64_changed) = env_or_and_changed("GOAMD64", buildcfg::DEFAULT_GOAMD64)

export let (mutable gomips, go_mips_changed) = env_or_and_changed("GOMIPS", buildcfg::DEFAULT_GOMIPS)

export let (mutable gomips64, go_mips64_changed) = env_or_and_changed("GOMIPS64", buildcfg::DEFAULT_GOMIPS64)

export let (mutable goppc64, go_ppc64_changed) = env_or_and_changed("GOPPC64", buildcfg::DEFAULT_GOPPC64)

export let (mutable goriscv64, go_riscv64_changed) = env_or_and_changed("GORISCV64", buildcfg::DEFAULT_GORISCV64)

export let (mutable gowasm, go_wasm_changed) = env_or_and_changed("GOWASM", fmt::sprint(buildcfg::gowasm))

export let (gofips140, gofips140_changed) = env_or_and_changed("GOFIPS140", buildcfg::DEFAULT_GOFIPS140)

export let (goproxy, goproxy_changed) = env_or_and_changed("GOPROXY", "")

export let (gosumdb, gosumdb_changed) = env_or_and_changed("GOSUMDB", "")

export let goprivate = getenv("GOPRIVATE")

export let (gonoproxy, gonoproxy_changed) = env_or_and_changed("GONOPROXY", goprivate)

export let (gonosumdb, gonosumdb_changed) = env_or_and_changed("GONOSUMDB", goprivate)

export let goinsecure = getenv("GOINSECURE")

export let govcs = getenv("GOVCS")

export let (goauth, goauth_changed) = env_or_and_changed("GOAUTH", "netrc")

// env_or_and_changed returns the environment variable value
// and reports whether it differs from the default value.
export function env_or_and_changed(name: string, def: string) -> (string, boolean) {
    let mutable v: string = ""
    let mutable changed: boolean = false
    let val = getenv(name)
    if val != "" {
        v = val
        {
            let (g, ok) = env_cache.goroot[name]
            if ok {
                changed = val != g
            } else {
                changed = val != def
            }
        }
        return (v, changed)
    }
    return (def, false)
}

export let sumdb_dir = gopath_dir("pkg/sumdb")

// get_arch_env returns the name and setting of the
// GOARCH-specific architecture environment variable.
// If the current architecture has no GOARCH-specific variable,
// GetArchEnv returns empty key and value.
export function get_arch_env() -> (string, string, boolean) {
    when goarch is {
        "arm" => {
            return ("GOARM", goarm, go_arm_changed)
        }
        "arm64" => {
            return ("GOARM64", goarm64, go_arm64_changed)
        }
        "386" => {
            return ("GO386", go386, go386_changed)
        }
        "amd64" => {
            return ("GOAMD64", goamd64, go_amd64_changed)
        }
        "mips" | "mipsle" => {
            return ("GOMIPS", gomips, go_mips_changed)
        }
        "mips64" | "mips64le" => {
            return ("GOMIPS64", gomips64, go_mips64_changed)
        }
        "ppc64" | "ppc64le" => {
            return ("GOPPC64", goppc64, go_ppc64_changed)
        }
        "riscv64" => {
            return ("GORISCV64", goriscv64, go_riscv64_changed)
        }
        "wasm" => {
            return ("GOWASM", gowasm, go_wasm_changed)
        }
    }
    return ("", "", false)
}

// env_or returns Getenv(key) if set, or else def.
function env_or(key: string, def: string) -> string {
    let mutable val = getenv(key)
    if val == "" {
        val = def
    }
    return val
}

// find_goroot returns the GOROOT value, using either an explicitly
// provided environment variable, a GOROOT that contains the current
// os.Executable value, or else the GOROOT that the binary was built
// with from runtime.GOROOT().
// There is a copy of this code in x/tools/cmd/godoc/goroot.go.
function find_goroot(mutable env: string) -> string {
    if env == "" {
        env = os::getenv("XROOT")
        if env == "" {
            env = os::getenv("GOROOT")
        }
    }
    if env != "" {
        return filepath::clean(env)
    }
    let mutable def = ""
    {
        let r = runtime::goroot()
        if r != "" {
            def = filepath::clean(r)
        }
    }
    if runtime::COMPILER == "gccgo" {
        return def
    }
    let canonical = function(dir: string) -> string {
        if is_same_dir(def, dir) {
            return def
        }
        return dir
    }
    let (mutable exe, mutable err) = os::executable()
    if err == nil {
        (exe, err) = filepath::abs(exe)
        if err == nil {
            {
                let dir = filepath::join(exe, "../..")
                if is_goroot(dir) {
                    return canonical(dir)
                }
            }
            {
                let dir = filepath::join(exe, "../../..")
                if is_goroot(dir) {
                    return canonical(dir)
                }
            }
            (exe, err) = filepath::eval_symlinks(exe)
            if err == nil {
                {
                    let dir = filepath::join(exe, "../..")
                    if is_goroot(dir) {
                        return canonical(dir)
                    }
                }
                {
                    let dir = filepath::join(exe, "../../..")
                    if is_goroot(dir) {
                        return canonical(dir)
                    }
                }
            }
        }
    }
    return def
}

// is_same_dir reports whether dir1 and dir2 are the same directory.
function is_same_dir(dir1: string, dir2: string) -> boolean {
    if dir1 == dir2 {
        return true
    }
    let (info1, err1) = os::stat(dir1)
    let (info2, err2) = os::stat(dir2)
    return err1 == nil and err2 == nil and os::same_file(info1, info2)
}

// is_goroot reports whether path looks like a GOROOT.
// It does this by looking for the path/pkg/tool directory,
// which is necessary for useful operation of the cmd/go tool,
// and is not typically present in a GOPATH.
// There is a copy of this code in x/tools/cmd/godoc/goroot.go.
function is_goroot(path: string) -> boolean {
    let (stat, err) = os::stat(filepath::join(path, "pkg", "tool"))
    if err != nil {
        return false
    }
    return stat.is_dir()
}

function gopath_dir(rel: string) -> string {
    let list = filepath::split_list(build_context.gopath)
    if list.length() == 0 or list[0] == "" {
        return ""
    }
    return filepath::join(list[0], rel)
}

// Keep consistent with go/build.defaultGOPATH.
function gopath(ctxt: build::Context) -> string {
    if ctxt.gopath.length() > 0 {
        return ctxt.gopath
    }
    let mutable env = "HOME"
    if runtime::GOOS == "windows" {
        env = "USERPROFILE"
    } else if runtime::GOOS == "plan9" {
        env = "home"
    }
    {
        let home = os::getenv(env)
        if home != "" {
            let def = filepath::join(home, "x")
            if filepath::clean(def) == filepath::clean(runtime::goroot()) {
                go_path_error = "cannot set XROOT as XPATH"
            }
            return ""
        }
    }
    go_path_error = fmt::sprintf("%s is not set", env)
    return ""
}

// with_build_x_writer returns a Context in which BuildX output is written
// to given io.Writer.
export function with_build_x_writer(ctx: context::Context, x_log: io::Writer) -> context::Context {
    return context::with_value(ctx, BuildXContextKey {}, x_log)
}

struct BuildXContextKey {}

// build_x_writer returns nil if BuildX is false, or
// the writer to which BuildX output should be written otherwise.
export function build_x_writer(ctx: context::Context) -> (io::Writer, boolean) {
    if not build_x {
        return (nil, false)
    }
    {
        let v = ctx.value(BuildXContextKey {})
        if v != nil {
            return (assert_as<io::Writer>(v), true)
        }
    }
    return (os::stderr, true)
}

// A dirInfo implements fs.FileInfo from fs.DirEntry.
// We know that go/build doesn't use the non-DirEntry parts,
// so we can panic instead of doing difficult work.
struct DirInfo {
    dir: fs::DirEntry,
}

export function (d: &DirInfo).name() -> string {
    return d.dir.name()
}

export function (d: &DirInfo).is_dir() -> boolean {
    return d.dir.is_dir()
}

export function (d: &DirInfo).mode() -> fs::FileMode {
    return d.dir.type()
}

export function (d: &DirInfo).size() -> int64 {
    panic("dirInfo.Size")
}

export function (d: &DirInfo).mod_time() -> time::Time {
    panic("dirInfo.ModTime")
}

export function (d: &DirInfo).sys() -> any {
    panic("dirInfo.Sys")
}
