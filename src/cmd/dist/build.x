// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/dist/build.x
module main

import bytes
import encoding.json
import flag
import fmt
import go.build.constraint
import io
import io.fs
import log
import os
import os.exec
import path.filepath
import regexp
import slices
import sort
import strconv
import strings
import sync
import time
import unsafe as _

let mutable goarch: string

//x:linkname goroot_bin cmd/dist.gorootBin
let mutable goroot_bin: string

//x:linkname goroot_bin_go cmd/dist.gorootBinGo
let mutable goroot_bin_go: string

let mutable gohostarch: string

let mutable gohostos: string

let mutable goos: string

let mutable goarm: string

let mutable goarm64: string

let mutable go386: string

let mutable goamd64: string

let mutable gomips: string

let mutable gomips64: string

let mutable goppc64: string

let mutable goriscv64: string

let mutable goroot: string

let mutable goextlinkenabled: string

let mutable gogcflags: string

let mutable goldflags: string

let mutable goexperiment: string

let mutable gofips140: string

let mutable workdir: string

let mutable tooldir: string

let mutable oldgoos: string

let mutable oldgoarch: string

let mutable oldgocache: string

let mutable exe: string

let mutable defaultcc: {string: string}

let mutable defaultcxx: {string: string}

let mutable defaultpkgconfig: string

let mutable defaultldso: string

let mutable rebuildall: boolean

//x:linkname no_opt cmd/dist.noOpt
let mutable no_opt: boolean

//x:linkname is_release cmd/dist.isRelease
let mutable is_release: boolean

let mutable vflag: integer

// The known architectures.
let okgoarch = [
    "386", "amd64", "arm", "arm64", "loong64", "mips", "mipsle", "mips64", "mips64le", "ppc64",
    "ppc64le", "riscv64", "s390x", "sparc64", "wasm"
]

// The known operating systems.
let okgoos = [
    "darwin", "dragonfly", "illumos", "ios", "js", "wasip1", "linux", "android", "solaris",
    "freebsd", "nacl", "netbsd", "openbsd", "plan9", "windows", "aix"
]

// xinit handles initialization of the various global state, like goroot and goarch.
function xinit() {
    let mutable b = os::getenv("GOROOT")
    if b == "" {
        fatalf("$GOROOT must be set")
    }
    goroot = filepath::clean(b)
    goroot_bin = pathf("%s/bin", goroot)
    goroot_bin_go = pathf("%s/bin/go", goroot)
    b = os::getenv("GOOS")
    if b == "" {
        b = gohostos
    }
    goos = b
    if slices::index(okgoos, goos) < 0 {
        fatalf("unknown $GOOS %s", goos)
    }
    b = os::getenv("GOARM")
    if b == "" {
        b = xgetgoarm()
    }
    goarm = b
    b = os::getenv("GOARM64")
    if b == "" {
        b = "v8.0"
    }
    goarm64 = b
    b = os::getenv("GO386")
    if b == "" {
        b = "sse2"
    }
    go386 = b
    b = os::getenv("GOAMD64")
    if b == "" {
        b = "v1"
    }
    goamd64 = b
    b = os::getenv("GOMIPS")
    if b == "" {
        b = "hardfloat"
    }
    gomips = b
    b = os::getenv("GOMIPS64")
    if b == "" {
        b = "hardfloat"
    }
    gomips64 = b
    b = os::getenv("GOPPC64")
    if b == "" {
        b = "power8"
    }
    goppc64 = b
    b = os::getenv("GORISCV64")
    if b == "" {
        b = "rva20u64"
    }
    goriscv64 = b
    b = os::getenv("GOFIPS140")
    if b == "" {
        b = "off"
    }
    gofips140 = b
    {
        let p = pathf("%s/src/all.bash", goroot)
        if not isfile(p) {
            fatalf("$GOROOT is not set correctly or not exported\n" + "\tGOROOT=%s\n" + "\t%s does not exist", goroot, p)
        }
    }
    b = os::getenv("GOHOSTARCH")
    if b != "" {
        gohostarch = b
    }
    if slices::index(okgoarch, gohostarch) < 0 {
        fatalf("unknown $GOHOSTARCH %s", gohostarch)
    }
    b = os::getenv("GOARCH")
    if b == "" {
        b = gohostarch
    }
    goarch = b
    if slices::index(okgoarch, goarch) < 0 {
        fatalf("unknown $GOARCH %s", goarch)
    }
    b = os::getenv("GO_EXTLINK_ENABLED")
    if b != "" {
        if b != "0" and b != "1" {
            fatalf("unknown $GO_EXTLINK_ENABLED %s", b)
        }
        goextlinkenabled = b
    }
    goexperiment = os::getenv("GOEXPERIMENT")
    gogcflags = os::getenv("BOOT_GO_GCFLAGS")
    goldflags = os::getenv("BOOT_GO_LDFLAGS")
    defaultcc = compiler_env("CC", "")
    defaultcxx = compiler_env("CXX", "")
    b = os::getenv("PKG_CONFIG")
    if b == "" {
        b = "pkg-config"
    }
    defaultpkgconfig = b
    defaultldso = os::getenv("GO_LDSO")
    os::setenv("GO386", go386)
    os::setenv("GOAMD64", goamd64)
    os::setenv("GOARCH", goarch)
    os::setenv("GOARM", goarm)
    os::setenv("GOARM64", goarm64)
    os::setenv("GOHOSTARCH", gohostarch)
    os::setenv("GOHOSTOS", gohostos)
    os::setenv("GOOS", goos)
    os::setenv("GOMIPS", gomips)
    os::setenv("GOMIPS64", gomips64)
    os::setenv("GOPPC64", goppc64)
    os::setenv("GORISCV64", goriscv64)
    os::setenv("GOROOT", goroot)
    os::setenv("GOFIPS140", gofips140)
    os::setenv("GOBIN", goroot_bin)
    os::setenv("LANG", "C")
    os::setenv("LANGUAGE", "en_US.UTF8")
    os::unsetenv("GO111MODULE")
    os::setenv("GOENV", "off")
    os::unsetenv("GOFLAGS")
    os::setenv("GOWORK", "off")
    let mod_ver = go_mod_version()
    workdir = xworkdir()
    {
        let err = os::write_file(pathf("%s/go.mod", workdir), ("module bootstrap\n\ngo " + mod_ver + "\n") as [byte], 0o666)
        if err != nil {
            fatalf("cannot write stub go.mod: %s", err)
        }
    }
    xatexit(rmworkdir)
    tooldir = pathf("%s/pkg/tool/%s_%s", goroot, gohostos, gohostarch)
    let goversion = findgoversion()
    is_release = (strings::has_prefix(goversion, "release.") or strings::has_prefix(goversion, "go") or strings::has_prefix(goversion, "x")) and not strings::contains(goversion, "devel")
}

//x:linkname compiler_env cmd/dist.compilerEnv
// compiler_env returns a map from "goos/goarch" to the
// compiler setting to use for that platform.
// The entry for key "" covers any goos/goarch not explicitly set in the map.
// For example, compilerEnv("CC", "gcc") returns the C compiler settings
// read from $CC, defaulting to gcc.
// The result is a map because additional environment variables
// can be set to change the compiler based on goos/goarch settings.
// The following applies to all envNames but CC is assumed to simplify
// the presentation.
// If no environment variables are set, we use def for all goos/goarch.
// $CC, if set, applies to all goos/goarch but is overridden by the following.
// $CC_FOR_TARGET, if set, applies to all goos/goarch except gohostos/gohostarch,
// but is overridden by the following.
// If gohostos=goos and gohostarch=goarch, then $CC_FOR_TARGET applies even for gohostos/gohostarch.
// $CC_FOR_goos_goarch, if set, applies only to goos/goarch.
function compiler_env(env_name: string, def: string) -> {string: string} {
    let mutable m: {string: string} = { "": def }
    {
        let env = os::getenv(env_name)
        if env != "" {
            m[""] = env
        }
    }
    {
        let env = os::getenv(env_name + "_FOR_TARGET")
        if env != "" {
            if gohostos != goos or gohostarch != goarch {
                m[gohostos + "/" + gohostarch] = m[""]
            }
            m[""] = env
        }
    }
    for goos_1 in okgoos {
        for goarch_1 in okgoarch {
            {
                let env = os::getenv(env_name + "_FOR_" + goos_1 + "_" + goarch_1)
                if env != "" {
                    m[goos_1 + "/" + goarch_1] = env
                }
            }
        }
    }
    return m
}

// clangos lists the operating systems where we prefer clang to gcc.
let clangos = ["darwin", "ios", "freebsd", "openbsd"]

//x:linkname compiler_env_lookup cmd/dist.compilerEnvLookup
// compiler_env_lookup returns the compiler settings for goos/goarch in map m.
// kind is "CC" or "CXX".
function compiler_env_lookup(kind: string, m: {string: string}, goos: string, goarch: string) -> string {
    if not need_cc() {
        return ""
    }
    {
        let cc = m[goos + "/" + goarch]
        if cc != "" {
            return cc
        }
    }
    {
        let cc = m[""]
        if cc != "" {
            return cc
        }
    }
    for os in clangos {
        if goos == os {
            if kind == "CXX" {
                return "clang++"
            }
            return "clang"
        }
    }
    if kind == "CXX" {
        return "g++"
    }
    return "gcc"
}

// rmworkdir deletes the work directory.
function rmworkdir() {
    if vflag > 1 {
        errprintf("rm -rf %s\n", workdir)
    }
    xremoveall(workdir)
}

// Remove trailing spaces.
function chomp(s: string) -> string {
    return strings::trim_right(s, " \t\r\n")
}

// findgoversion determines the Go version to use in the version string.
// It also parses any other metadata found in the version file.
function findgoversion() -> string {
    let mutable path = pathf("%s/VERSION", goroot)
    if isfile(path) {
        let mutable b = chomp(readfile(path))
        {
            let i = strings::index(b, "\n")
            if i >= 0 {
                let rest = b[i + 1..]
                b = chomp(b[..<i])
                for line in strings::split_seq(rest, "\n") {
                    let f = strings::fields(line)
                    if f.length() == 0 {
                        continue
                    }
                    when f[0] is {
                        "time" => {
                            if f.length() != 2 {
                                fatalf("VERSION: unexpected time line: %s", line)
                            }
                            let (_, err) = time::parse(time::RFC3339, f[1])
                            if err != nil {
                                fatalf("VERSION: bad time: %s", err)
                            }
                        }
                        _ => {
                            fatalf("VERSION: unexpected line: %s", line)
                        }
                    }
                }
            }
        }
        if b != "" {
            return b
        }
    }
    path = pathf("%s/VERSION.cache", goroot)
    if isfile(path) {
        return chomp(readfile(path))
    }
    let goversion_source = readfile(pathf("%s/src/internal/goversion/goversion.go", goroot))
    let m = regexp::must_compile("(?m)^const Version = (\\d+)").find_string_submatch(goversion_source)
    if m == nil {
        fatalf("internal/goversion/goversion.go does not contain 'const Version = ...'")
    }
    let mutable version = fmt::sprintf("go1.%s-devel_", m[1])
    when {
        is_git_repo() => {
            version += chomp(run(goroot, CHECK_EXIT, "git", "log", "-n", "1", "--format=format:%h %cd", "HEAD"))
        }
        is_jj_repo() => {
            const JJ_TEMPLATE = "commit_id.short(10) ++ \" \" ++ committer.timestamp().format(\"%c %z\")"
            version += chomp(run(goroot, CHECK_EXIT, "jj", "--no-pager", "--color=never", "log", "--no-graph", "-r", "@", "-T", JJ_TEMPLATE))
        }
        _ => {
            fatalf("FAILED: not a Git or jj repo; must put a VERSION file in $GOROOT")
        }
    }
    writefile(version, path, 0)
    return version
}

//x:linkname go_mod_version cmd/dist.goModVersion
// go_mod_version returns the go version declared in src/go.mod. This is the
// go version to use in the go.mod building go_bootstrap, toolchain2, and toolchain3.
// (toolchain1 must be built with requiredBootstrapVersion(goModVersion))
function go_mod_version() -> string {
    let go_mod = readfile(pathf("%s/src/go.mod", goroot))
    let m = regexp::must_compile("(?m)^go (1.\\d+)$").find_string_submatch(go_mod)
    if m == nil {
        fatalf("std go.mod does not contain go 1.X")
    }
    return m[1]
}

//x:linkname required_bootstrap_version cmd/dist.requiredBootstrapVersion
function required_bootstrap_version(v: string) -> string {
    let (minorstr, ok) = strings::cut_prefix(v, "1.")
    if not ok {
        fatalf("go version %q in go.mod does not start with %q", v, "1.")
    }
    let (minor, err) = strconv::atoi(minorstr)
    if err != nil {
        fatalf("invalid go version minor component %q: %v", minorstr, err)
    }
    let required_minor = minor - 2 - minor % 2
    return "1." + strconv::itoa(required_minor)
}

//x:linkname is_git_repo cmd/dist.isGitRepo
// is_git_repo reports whether the working directory is inside a Git repository.
function is_git_repo() -> boolean {
    let mutable git_dir = chomp(run(goroot, 0, "git", "rev-parse", "--git-dir"))
    if not filepath::is_abs(git_dir) {
        git_dir = filepath::join(goroot, git_dir)
    }
    return isdir(git_dir)
}

//x:linkname is_jj_repo cmd/dist.isJJRepo
// is_jj_repo reports whether the working directory is inside a jj repository.
function is_jj_repo() -> boolean {
    let mutable jj_dir = chomp(run(goroot, 0, "jj", "--no-pager", "--color=never", "root"))
    if not filepath::is_abs(jj_dir) {
        jj_dir = filepath::join(goroot, jj_dir)
    }
    return isdir(jj_dir)
}

// The old tools that no longer live in $GOBIN or $GOROOT/bin.
let oldtool = [
    "5a", "5c", "5g", "5l", "6a", "6c", "6g", "6l", "8a", "8c", "8g", "8l", "9a", "9c", "9g",
    "9l", "6cov", "6nm", "6prof", "cgo", "ebnflint", "goapi", "gofix", "goinstall", "gomake",
    "gopack", "gopprof", "gotest", "gotype", "govet", "goyacc", "quietgcc"
]

// Unreleased directories (relative to $GOROOT) that should
// not be in release branches.
let unreleased = ["src/cmd/newlink", "src/cmd/objwriter", "src/debug/goobj", "src/old"]

// setup sets up the tree for the initial build.
function setup() {
    {
        let p = pathf("%s/bin", goroot)
        if not isdir(p) {
            xmkdir(p)
        }
    }
    {
        let p = pathf("%s/pkg", goroot)
        if not isdir(p) {
            xmkdir(p)
        }
    }
    let goos_goarch = pathf("%s/pkg/%s_%s", goroot, gohostos, gohostarch)
    if rebuildall {
        xremoveall(goos_goarch)
    }
    xmkdirall(goos_goarch)
    xatexit(function() {
        {
            let files = xreaddir(goos_goarch)
            if files.length() == 0 {
                xremove(goos_goarch)
            }
        }
    })
    if goos != gohostos or goarch != gohostarch {
        let p = pathf("%s/pkg/%s_%s", goroot, goos, goarch)
        if rebuildall {
            xremoveall(p)
        }
        xmkdirall(p)
    }
    let obj = pathf("%s/pkg/obj", goroot)
    if not isdir(obj) {
        xmkdir(obj)
    }
    xatexit(function() {
        xremove(obj)
    })
    let obj_gobuild = pathf("%s/pkg/obj/go-build", goroot)
    if rebuildall {
        xremoveall(obj_gobuild)
    }
    xmkdirall(obj_gobuild)
    xatexit(function() {
        xremoveall(obj_gobuild)
    })
    let obj_go_bootstrap = pathf("%s/pkg/obj/go-bootstrap", goroot)
    if rebuildall {
        xremoveall(obj_go_bootstrap)
    }
    xmkdirall(obj_go_bootstrap)
    xatexit(function() {
        xremoveall(obj_go_bootstrap)
    })
    if rebuildall {
        xremoveall(tooldir)
    }
    xmkdirall(tooldir)
    xremoveall(pathf("%s/bin/tool", goroot))
    for old in oldtool {
        xremove(pathf("%s/bin/%s", goroot, old))
    }
    if is_release {
        for dir in unreleased {
            {
                let p = pathf("%s/%s", goroot, dir)
                if isdir(p) {
                    fatalf("%s should not exist in release build", p)
                }
            }
        }
    }
}

//x:linkname must_link_external cmd/dist.mustLinkExternal
// must_link_external is a copy of internal/platform.MustLinkExternal,
// duplicated here to avoid version skew in the MustLinkExternal function
// during bootstrapping.
function must_link_external(goos: string, goarch: string, cgo_enabled: boolean) -> boolean {
    if cgo_enabled {
        when goarch is {
            "mips" | "mipsle" | "mips64" | "mips64le" => {
                return true
            }
            "ppc64" => {
                if goos == "aix" {
                    return true
                }
            }
        }
        when goos is {
            "android" => {
                return true
            }
            "dragonfly" => {
                return true
            }
        }
    }
    when goos is {
        "android" => {
            if goarch != "arm64" {
                return true
            }
        }
        "ios" => {
            if goarch == "arm64" {
                return true
            }
        }
    }
    return false
}

// depsuffix records the allowed suffixes for source files.
let depsuffix = [".s", ".go"]

// gentab records how to generate some trivial files.
// Files listed here should also be listed in ../distpack/pack.go's srcArch.Remove list.
let gentab: [struct { pkg: string, file: string, gen: (string, string) -> unit }] = [struct { pkg: string, file: string, gen: (string, string) -> unit } { pkg: "cmd/go/internal/cfg", file: "zdefaultcc.go", gen: mkzdefaultcc }, struct { pkg: string, file: string, gen: (string, string) -> unit } { pkg: "internal/runtime/sys", file: "zversion.go", gen: mkzversion }, struct { pkg: string, file: string, gen: (string, string) -> unit } { pkg: "time/tzdata", file: "zzipdata.go", gen: mktzdata }]

// installed maps from a dir name (as given to install) to a chan
// closed when the dir's package is installed.
let mutable installed = ({string: Channel<struct {}>})::new()

//x:linkname installed_mu cmd/dist.installedMu
let mutable installed_mu: sync::Mutex

function install(dir: string) {
    start_install(dir).receive()
}

//x:linkname start_install cmd/dist.startInstall
function start_install(dir: string) -> Channel<struct {}> {
    installed_mu.lock()
    let mutable ch = installed[dir]
    if ch == nil {
        ch = Channel<struct {}>::new()
        installed[dir] = ch
        concurrently { run_install(dir, ch) }
    }
    installed_mu.unlock()
    return ch
}

//x:linkname run_install cmd/dist.runInstall
// run_install installs the library, package, or binary associated with pkg,
// which is relative to $GOROOT/src.
function run_install(pkg: string, ch: Channel<struct {}>) {
    if pkg == "net" or pkg == "os/user" or pkg == "crypto/x509" {
        fatalf("go_bootstrap cannot depend on cgo package %s", pkg)
    }
    defer ch.close()
    if pkg == "unsafe" {
        return
    }
    if vflag > 0 {
        if goos != gohostos or goarch != gohostarch {
            errprintf("%s (%s/%s)\n", pkg, goos, goarch)
        } else {
            errprintf("%s\n", pkg)
        }
    }
    let workdir_1 = pathf("%s/%s", workdir, pkg)
    xmkdirall(workdir_1)
    let mutable clean: [string] = nil
    defer function() {
        for name in clean {
            xremove(name)
        }
    }()
    let dir = pathf("%s/src/%s", goroot, pkg)
    let name = filepath::base(dir)
    let ispkg = not strings::has_prefix(pkg, "cmd/") or strings::contains(pkg, "/internal/") or strings::contains(pkg, "/vendor/")
    let mutable link: [string] = nil
    let mutable targ: integer = 0
    let mutable ispackcmd: boolean = false
    if ispkg {
        ispackcmd = true
        link = ["pack", packagefile(pkg)]
        targ = link.length() - 1
        xmkdirall(filepath::dir(link[targ]))
    } else {
        let mutable elem = name
        if elem == "go" {
            elem = "go_bootstrap"
        }
        link = [pathf("%s/link", tooldir)]
        if goos == "android" {
            link = link.appending("-buildmode=pie")
        }
        if goldflags != "" {
            link = link.appending(goldflags)
        }
        link = link.appending("-extld=" + compiler_env_lookup("CC", defaultcc, goos, goarch))
        link = link.appending("-L=" + pathf("%s/pkg/obj/go-bootstrap/%s_%s", goroot, goos, goarch))
        link = link.appending_all(["-o", pathf("%s/%s%s", tooldir, elem, exe)])
        targ = link.length() - 1
    }
    let ttarg = mtime(link[targ])
    let mutable files = xreaddir(dir)
    files = filter(files, function(p: string) -> boolean {
        return not strings::has_prefix(p, ".") and (not strings::has_prefix(p, "_") or not strings::has_suffix(p, ".go"))
    })
    for gt in gentab {
        if gt.pkg == pkg {
            files = files.appending(gt.file)
        }
    }
    files = uniq(files)
    for (i, p) in files {
        if not filepath::is_abs(p) {
            files[i] = pathf("%s/%s", dir, p)
        }
    }
    let mutable gofiles: [string] = nil
    let mutable sfiles: [string] = nil
    let mutable stale = rebuildall
    files = filter(files, function(p: string) -> boolean {
        for suf in depsuffix {
            if strings::has_suffix(p, suf) {
                jump 'ok
            }
        }
        return false
        label 'ok:
        let t = mtime(p)
        if not t.is_zero() and not strings::has_suffix(p, ".a") and not shouldbuild(p, pkg) {
            return false
        }
        if strings::has_suffix(p, ".go") {
            gofiles = gofiles.appending(p)
        } else if strings::has_suffix(p, ".s") {
            sfiles = sfiles.appending(p)
        }
        if t.after(ttarg) {
            stale = true
        }
        return true
    })
    if files.length() == 0 {
        return
    }
    if not stale {
        return
    }
    if pkg == "runtime" {
        xmkdirall(pathf("%s/pkg/include", goroot))
        copyfile(pathf("%s/pkg/include/textflag.h", goroot), pathf("%s/src/runtime/textflag.h", goroot), 0)
        copyfile(pathf("%s/pkg/include/funcdata.h", goroot), pathf("%s/src/runtime/funcdata.h", goroot), 0)
        copyfile(pathf("%s/pkg/include/asm_ppc64x.h", goroot), pathf("%s/src/runtime/asm_ppc64x.h", goroot), 0)
        copyfile(pathf("%s/pkg/include/asm_amd64.h", goroot), pathf("%s/src/runtime/asm_amd64.h", goroot), 0)
        copyfile(pathf("%s/pkg/include/asm_riscv64.h", goroot), pathf("%s/src/runtime/asm_riscv64.h", goroot), 0)
    }
    for gt in gentab {
        if gt.pkg != pkg {
            continue
        }
        let p = pathf("%s/%s", dir, gt.file)
        if vflag > 1 {
            errprintf("generate %s\n", p)
        }
        gt.gen(dir, p)
    }
    let mutable import_map = ({string: string})::new()
    for p in gofiles {
        for imp in readimports(p) {
            if imp == "C" {
                fatalf("%s imports C", p)
            }
            import_map[imp] = resolve_vendor(imp, dir)
        }
    }
    let mutable sorted_imports = ([string])::with_capacity(import_map.length())
    for imp in import_map.keys() {
        sorted_imports = sorted_imports.appending(imp)
    }
    sort::strings(sorted_imports)
    for dep in import_map.values() {
        if dep == "C" {
            fatalf("%s imports C", pkg)
        }
        start_install(dep)
    }
    for dep in import_map.values() {
        install(dep)
    }
    if goos != gohostos or goarch != gohostarch {
        if vflag > 1 {
            errprintf("skip build for cross-compile %s\n", pkg)
        }
        return
    }
    let mutable asm_args = [
        pathf("%s/asm", tooldir), "-I", workdir_1, "-I", pathf("%s/pkg/include", goroot), "-D",
        "GOOS_" + goos, "-D", "GOARCH_" + goarch, "-D", "GOOS_GOARCH_" + goos + "_" + goarch, "-p",
        pkg, "-std"
    ]
    if goarch == "mips" or goarch == "mipsle" {
        asm_args = asm_args.appending_all(["-D", "GOMIPS_" + gomips])
    }
    if goarch == "mips64" or goarch == "mips64le" {
        asm_args = asm_args.appending_all(["-D", "GOMIPS64_" + gomips64])
    }
    if goarch == "ppc64" or goarch == "ppc64le" {
        when goppc64 is {
            "power10" => {
                asm_args = asm_args.appending_all(["-D", "GOPPC64_power10"])
                {
                    asm_args = asm_args.appending_all(["-D", "GOPPC64_power9"])
                }
                {
                    asm_args = asm_args.appending_all(["-D", "GOPPC64_power8"])
                }
            }
            "power9" => {
                asm_args = asm_args.appending_all(["-D", "GOPPC64_power9"])
                {
                    asm_args = asm_args.appending_all(["-D", "GOPPC64_power8"])
                }
            }
            _ => {
                asm_args = asm_args.appending_all(["-D", "GOPPC64_power8"])
            }
        }
    }
    if goarch == "riscv64" {
        asm_args = asm_args.appending_all(["-D", "GORISCV64_" + goriscv64])
    }
    if goarch == "arm" {
        when {
            strings::contains(goarm, "7") => {
                asm_args = asm_args.appending_all(["-D", "GOARM_7"])
                {
                    asm_args = asm_args.appending_all(["-D", "GOARM_6"])
                }
                {
                    asm_args = asm_args.appending_all(["-D", "GOARM_5"])
                }
            }
            strings::contains(goarm, "6") => {
                asm_args = asm_args.appending_all(["-D", "GOARM_6"])
                {
                    asm_args = asm_args.appending_all(["-D", "GOARM_5"])
                }
            }
            _ => {
                asm_args = asm_args.appending_all(["-D", "GOARM_5"])
            }
        }
    }
    let goasmh = pathf("%s/go_asm.h", workdir_1)
    let mutable symabis: string = ""
    if sfiles.length() > 0 {
        symabis = pathf("%s/symabis", workdir_1)
        let mutable wg = sync::WaitGroup {}
        let mutable asmabis = asm_args[..<asm_args.length()].clip().appending_all(["-gensymabis", "-o", symabis])
        asmabis = asmabis.extend(sfiles)
        {
            let err = os::write_file(goasmh, nil, 0o666)
            if err != nil {
                fatalf("cannot write empty go_asm.h: %s", err)
            }
        }
        bgrun(&wg, dir, asmabis...)
        bgwait(&wg)
    }
    let mutable buf = &bytes::Buffer {}
    for imp in sorted_imports {
        if imp == "unsafe" {
            continue
        }
        let dep = import_map[imp]
        if imp != dep {
            fmt::fprintf(buf, "importmap %s=%s\n", imp, dep)
        }
        fmt::fprintf(buf, "packagefile %s=%s\n", dep, packagefile(dep))
    }
    let importcfg = pathf("%s/importcfg", workdir_1)
    {
        let err = os::write_file(importcfg, buf.bytes(), 0o666)
        if err != nil {
            fatalf("cannot write importcfg file: %v", err)
        }
    }
    let mutable archive: string = ""
    let mutable pkg_name = pkg
    if strings::has_prefix(pkg, "cmd/") and strings::count(pkg, "/") == 1 {
        pkg_name = "main"
    }
    let b = pathf("%s/_go_.a", workdir_1)
    clean = clean.appending(b)
    if not ispackcmd {
        link = link.appending(b)
    } else {
        archive = b
    }
    let mutable compile = [pathf("%s/compile", tooldir), "-std", "-pack", "-o", b, "-p", pkg_name, "-importcfg", importcfg]
    if gogcflags != "" {
        compile = compile.extend(strings::fields(gogcflags))
    }
    if sfiles.length() > 0 {
        compile = compile.appending_all(["-asmhdr", goasmh])
    }
    if symabis != "" {
        compile = compile.appending_all(["-symabis", symabis])
    }
    if goos == "android" {
        compile = compile.appending("-shared")
    }
    compile = compile.extend(gofiles)
    let mutable wg = sync::WaitGroup {}
    bgrun(&wg, dir, compile...)
    bgwait(&wg)
    for p in sfiles {
        let mutable compile = asm_args[..<asm_args.length()].clip()
        let doclean = true
        let mutable b = pathf("%s/%s", workdir_1, filepath::base(p))
        b = b[..<b.length() - 1] + "o"
        compile = compile.appending_all(["-o", b, p])
        bgrun(&wg, dir, compile...)
        link = link.appending(b)
        if doclean {
            clean = clean.appending(b)
        }
    }
    bgwait(&wg)
    if ispackcmd {
        xremove(link[targ])
        dopack(link[targ], archive, link[targ + 1..])
        return
    }
    xremove(link[targ])
    bgrun(&wg, "", link...)
    bgwait(&wg)
}

// packagefile returns the path to a compiled .a file for the given package
// path. Paths may need to be resolved with resolveVendor first.
function packagefile(pkg: string) -> string {
    return pathf("%s/pkg/obj/go-bootstrap/%s_%s/%s.a", goroot, goos, goarch, pkg)
}

//x:linkname unix_os cmd/dist.unixOS
// unix_os is the set of GOOS values matched by the "unix" build tag.
// This is the same list as in internal/syslist/syslist.go.
let unix_os: {string: boolean} = {
    "aix": true,
    "android": true,
    "darwin": true,
    "dragonfly": true,
    "freebsd": true,
    "hurd": true,
    "illumos": true,
    "ios": true,
    "linux": true,
    "netbsd": true,
    "openbsd": true,
    "solaris": true,
}

// matchtag reports whether the tag matches this build.
function matchtag(tag: string) -> boolean {
    when tag is {
        "gc" | "cmd_go_bootstrap" | "go1.1" => {
            return true
        }
        "linux" => {
            return goos == "linux" or goos == "android"
        }
        "solaris" => {
            return goos == "solaris" or goos == "illumos"
        }
        "darwin" => {
            return goos == "darwin" or goos == "ios"
        }
        goos | goarch => {
            return true
        }
        "unix" => {
            return unix_os[goos]
        }
        _ => {
            return false
        }
    }
}

// shouldbuild reports whether we should build this file.
// It applies the same rules that are used with context tags
// in package go/build, except it's less picky about the order
// of GOOS and GOARCH.
// We also allow the special tag cmd_go_bootstrap.
// See ../go/bootstrap.go and package go/build.
function shouldbuild(file: string, pkg: string) -> boolean {
    let name = filepath::base(file)
    let excluded = function(list: [string], ok: string) -> boolean {
        for x in list {
            if x == ok or (ok == "android" and x == "linux") or (ok == "illumos" and x == "solaris") or (ok == "ios" and x == "darwin") {
                continue
            }
            let mutable i = strings::index(name, x)
            if i <= 0 or name[i - 1] != '_' {
                continue
            }
            i += x.length()
            if i == name.length() or name[i] == '.' or name[i] == '_' {
                return true
            }
        }
        return false
    }
    if excluded(okgoos, goos) or excluded(okgoarch, goarch) {
        return false
    }
    if strings::contains(name, "_test") {
        return false
    }
    for p in strings::split_seq(readfile(file), "\n") {
        p = strings::trim_space(p)
        if p == "" {
            continue
        }
        let mutable code = p
        let i = strings::index(code, "//")
        if i > 0 {
            code = strings::trim_space(code[..<i])
        }
        if code == "package documentation" {
            return false
        }
        if code == "package main" and pkg != "cmd/go" and pkg != "cmd/cgo" {
            return false
        }
        if not strings::has_prefix(p, "//") {
            break
        }
        if strings::has_prefix(p, "//go:build ") {
            let (c, err) = constraint::parse(p)
            if err != nil {
                errprintf("%s: parsing //go:build line: %v", file, err)
                return false
            }
            return c.eval(matchtag)
        }
    }
    return true
}

// copyfile copies the file src to dst, via memory (so only good for small files).
function copyfile(dst: string, src: string, flag: integer) {
    if vflag > 1 {
        errprintf("cp %s %s\n", src, dst)
    }
    writefile(readfile(src), dst, flag)
}

// dopack copies the package src to dst,
// appending the files listed in extra.
// The archive format is the traditional Unix ar format.
function dopack(dst: string, src: string, extra: [string]) {
    let mutable bdst = bytes::new_buffer_string(readfile(src))
    for file in extra {
        let b = readfile(file)
        let mutable i = strings::last_index(file, "/") + 1
        let j = strings::last_index(file, "\\") + 1
        if i < j {
            i = j
        }
        fmt::fprintf(bdst, "%-16.16s%-12d%-6d%-6d%-8o%-10d`\n", file[i..], 0, 0, 0, 0o644, b.length())
        bdst.write_string(b)
        if b.length() & 1 != 0 {
            bdst.write_byte(0)
        }
    }
    writefile(bdst.string(), dst, 0)
}

function clean() {
    let generated = GENERATED_HEADER as [byte]
    filepath::walk_dir(pathf("%s/src", goroot), function(path: string, d: fs::DirEntry, err: Error) -> Error {
        when {
            err != nil => {
            }
            d.is_dir() and (d.name() == "vendor" or d.name() == "testdata") => {
                return filepath::skip_dir
            }
            d.is_dir() and d.name() != "dist" => {
                let exe = filepath::join(path, d.name())
                {
                    let (info, err) = os::stat(exe)
                    if err == nil and not info.is_dir() {
                        xremove(exe)
                    }
                }
                xremove(exe + ".exe")
            }
            not d.is_dir() and strings::has_prefix(d.name(), "z") => {
                let head = ([byte])::with_length(512)
                {
                    let (mutable f, err) = os::open(path)
                    if err == nil {
                        io::read_full(f, head)
                        f.close()
                    }
                }
                if bytes::has_prefix(head, generated) {
                    xremove(path)
                }
            }
        }
        return nil
    })
    if rebuildall {
        xremoveall(pathf("%s/pkg/obj/%s_%s", goroot, gohostos, gohostarch))
        xremoveall(pathf("%s/pkg/%s_%s", goroot, gohostos, gohostarch))
        xremoveall(pathf("%s/pkg/%s_%s", goroot, goos, goarch))
        xremoveall(pathf("%s/pkg/%s_%s_race", goroot, gohostos, gohostarch))
        xremoveall(pathf("%s/pkg/%s_%s_race", goroot, goos, goarch))
        xremoveall(tooldir)
        xremove(pathf("%s/VERSION.cache", goroot))
        xremoveall(pathf("%s/pkg/distpack", goroot))
    }
}

// The env command prints the default environment.
function cmdenv() {
    let path = flag::bool_val("p", false, "emit updated PATH")
    let plan9 = flag::bool_val("9", gohostos == "plan9", "emit plan 9 syntax")
    let windows = flag::bool_val("w", gohostos == "windows", "emit windows syntax")
    xflagparse(0)
    let mutable format = "%s=\"%s\";\n"
    when {
        *plan9 => {
            format = "%s='%s'\n"
        }
        *windows => {
            format = "set %s=%s\r\n"
        }
    }
    xprintf(format, "GO111MODULE", "")
    xprintf(format, "GOARCH", goarch)
    xprintf(format, "GOBIN", goroot_bin)
    xprintf(format, "GODEBUG", os::getenv("GODEBUG"))
    xprintf(format, "GOENV", "off")
    xprintf(format, "GOFLAGS", "")
    xprintf(format, "GOHOSTARCH", gohostarch)
    xprintf(format, "GOHOSTOS", gohostos)
    xprintf(format, "GOOS", goos)
    xprintf(format, "GOPROXY", os::getenv("GOPROXY"))
    xprintf(format, "GOROOT", goroot)
    xprintf(format, "GOTMPDIR", os::getenv("GOTMPDIR"))
    xprintf(format, "GOTOOLDIR", tooldir)
    if goarch == "arm" {
        xprintf(format, "GOARM", goarm)
    }
    if goarch == "arm64" {
        xprintf(format, "GOARM64", goarm64)
    }
    if goarch == "386" {
        xprintf(format, "GO386", go386)
    }
    if goarch == "amd64" {
        xprintf(format, "GOAMD64", goamd64)
    }
    if goarch == "mips" or goarch == "mipsle" {
        xprintf(format, "GOMIPS", gomips)
    }
    if goarch == "mips64" or goarch == "mips64le" {
        xprintf(format, "GOMIPS64", gomips64)
    }
    if goarch == "ppc64" or goarch == "ppc64le" {
        xprintf(format, "GOPPC64", goppc64)
    }
    if goarch == "riscv64" {
        xprintf(format, "GORISCV64", goriscv64)
    }
    xprintf(format, "GOWORK", "off")
    if *path {
        let mutable sep = ":"
        if gohostos == "windows" {
            sep = ";"
        }
        xprintf(format, "PATH", fmt::sprintf("%s%s%s", goroot_bin, sep, os::getenv("PATH")))
        let mutable export_format: string = ""
        if not (*windows) and not (*plan9) {
            export_format = "export " + format
        } else {
            export_format = format
        }
        xprintf(export_format, "DIST_UNMODIFIED_PATH", os::getenv("PATH"))
    }
}

//x:linkname time_log_enabled cmd/dist.timeLogEnabled
let time_log_enabled = os::getenv("GOBUILDTIMELOGFILE") != ""

//x:linkname time_log_mu cmd/dist.timeLogMu
let mutable time_log_mu: sync::Mutex

//x:linkname time_log_file cmd/dist.timeLogFile
let mutable time_log_file: &os::File

//x:linkname time_log_start cmd/dist.timeLogStart
let mutable time_log_start: time::Time

function timelog(op: string, name: string) {
    if not time_log_enabled {
        return
    }
    time_log_mu.lock()
    defer time_log_mu.unlock()
    if time_log_file == nil {
        let (mutable f, mutable err) = os::open_file(os::getenv("GOBUILDTIMELOGFILE"), os::O_RDWR | os::O_APPEND, 0o666)
        if err != nil {
            log::fatal(err)
        }
        let buf = ([byte])::with_length(100)
        let (n, _) = f.read(buf)
        let mutable s = buf[..<n] as string
        {
            let i = strings::index(s, "\n")
            if i >= 0 {
                s = s[..<i]
            }
        }
        let i = strings::index(s, " start")
        if i < 0 {
            log::fatalf("time log %s does not begin with start line", os::getenv("GOBUILDTIMELOGFILE"))
        }
        let (t, _re_0_1) = time::parse(time::UNIX_DATE, s[..<i])
        err = _re_0_1
        if err != nil {
            log::fatalf("cannot parse time log line %q: %v", s, err)
        }
        time_log_start = t
        time_log_file = f
    }
    let t = time::now()
    fmt::fprintf(time_log_file, "%s %+.1fs %s %s\n", t.format(time::UNIX_DATE), t.sub(time_log_start).seconds(), op, name)
}

// toolenv returns the environment to use when building commands in cmd.
// This is a function instead of a variable because the exact toolenv depends
// on the GOOS and GOARCH, and (at least for now) those are modified in place
// to switch between the host and target configurations when cross-compiling.
function toolenv() -> [string] {
    let mutable env: [string] = nil
    if not must_link_external(goos, goarch, false) {
        env = env.appending("CGO_ENABLED=0")
    }
    if is_release or os::getenv("GO_BUILDER_NAME") != "" {
        env = env.appending("GOFLAGS=-trimpath -ldflags=-w -gcflags=cmd/...=-dwarf=false")
    }
    return env
}

let toolchain = ["cmd/asm", "cmd/cgo", "cmd/compile", "cmd/link", "cmd/preprofile"]

//x:linkname bin_exes_included_in_distpack cmd/dist.binExesIncludedInDistpack
// Keep in sync with binExes in cmd/distpack/pack.go.
let bin_exes_included_in_distpack = ["cmd/go", "cmd/gofmt"]

//x:linkname tools_included_in_distpack cmd/dist.toolsIncludedInDistpack
// Keep in sync with the filter in cmd/distpack/pack.go.
let tools_included_in_distpack = [
    "cmd/asm", "cmd/cgo", "cmd/compile", "cmd/cover", "cmd/fix", "cmd/link", "cmd/preprofile",
    "cmd/vet"
]

//x:linkname tools_to_install cmd/dist.toolsToInstall
// We could install all tools in "cmd", but is unnecessary because we will
// remove them in distpack, so instead install the tools that will actually
// be included in distpack, which is a superset of toolchain. Not installing
// the tools will help us test what happens when the tools aren't present.
let tools_to_install = slices::concat(bin_exes_included_in_distpack, tools_included_in_distpack)

// The bootstrap command runs a build from scratch,
// stopping at having installed the go_bootstrap command.
// WARNING: This command runs after cmd/dist is built with the Go bootstrap toolchain.
// It rebuilds and installs cmd/dist with the new toolchain, so other
// commands (like "go tool dist test" in run.bash) can rely on bug fixes
// made since the Go bootstrap version, but this function cannot.
function cmdbootstrap() {
    timelog("start", "dist bootstrap")
    defer timelog("end", "dist bootstrap")
    let mutable debug: boolean = false
    let mutable distpack: boolean = false
    let mutable force: boolean = false
    let mutable no_banner: boolean = false
    let mutable no_clean: boolean = false
    flag::bool_var(&rebuildall, "a", rebuildall, "rebuild all")
    flag::bool_var(&debug, "d", debug, "enable debugging of bootstrap process")
    flag::bool_var(&distpack, "distpack", distpack, "write distribution files to pkg/distpack")
    flag::bool_var(&force, "force", force, "build even if the port is marked as broken")
    flag::bool_var(&no_banner, "no-banner", no_banner, "do not print banner")
    flag::bool_var(&no_clean, "no-clean", no_clean, "print deprecation warning")
    xflagparse(0)
    if no_clean {
        xprintf("warning: --no-clean is deprecated and has no effect; use 'go install std cmd' instead\n")
    }
    if broken[goos + "/" + goarch] and not force {
        fatalf("build stopped because the port %s/%s is marked as broken\n\n" + "Use the -force flag to build anyway.\n", goos, goarch)
    }
    os::setenv("GOPATH", pathf("%s/pkg/obj/gopath", goroot))
    os::setenv("GOPROXY", "off")
    oldgocache = os::getenv("GOCACHE")
    os::setenv("GOCACHE", pathf("%s/pkg/obj/go-build", goroot))
    os::setenv("GOEXPERIMENT", "none")
    if isdir(pathf("%s/src/pkg", goroot)) {
        fatalf("\n\n" + "The Go package sources have moved to $GOROOT/src.\n" + "*** %s still exists. ***\n" + "It probably contains stale files that may confuse the build.\n" + "Please (check what's there and) remove it and try again.\n" + "See https://golang.org/s/go14nopkg\n", pathf("%s/src/pkg", goroot))
    }
    if rebuildall {
        clean()
    }
    setup()
    timelog("build", "toolchain1")
    check_cc()
    bootstrap_build_tools()
    let (old_bin_files, mutable err) = filepath::glob(pathf("%s/bin/*", goroot))
    if err != nil {
        fatalf("glob: %v", err)
    }
    oldgoos = goos
    oldgoarch = goarch
    goos = gohostos
    goarch = gohostarch
    os::setenv("GOHOSTARCH", gohostarch)
    os::setenv("GOHOSTOS", gohostos)
    os::setenv("GOARCH", goarch)
    os::setenv("GOOS", goos)
    timelog("build", "go_bootstrap")
    xprintf("Building Go bootstrap cmd/go (go_bootstrap) using Go toolchain1.\n")
    install("runtime")
    install("time/tzdata")
    install("cmd/go")
    if vflag > 0 {
        xprintf("\n")
    }
    gogcflags = os::getenv("GO_GCFLAGS")
    set_no_opt()
    goldflags = os::getenv("GO_LDFLAGS")
    let go_bootstrap = pathf("%s/go_bootstrap", tooldir)
    if debug {
        run("", SHOW_OUTPUT | CHECK_EXIT, pathf("%s/compile", tooldir), "-V=full")
        copyfile(pathf("%s/compile1", tooldir), pathf("%s/compile", tooldir), WRITE_EXEC)
    }
    timelog("build", "toolchain2")
    if vflag > 0 {
        xprintf("\n")
    }
    xprintf("Building Go toolchain2 using go_bootstrap and Go toolchain1.\n")
    os::setenv("CC", compiler_env_lookup("CC", defaultcc, goos, goarch))
    os::setenv("GOEXPERIMENT", goexperiment)
    go_install(toolenv(), go_bootstrap, ([string]) { "-pgo=off" }.extend(toolchain)...)
    if debug {
        run("", SHOW_OUTPUT | CHECK_EXIT, pathf("%s/compile", tooldir), "-V=full")
        copyfile(pathf("%s/compile2", tooldir), pathf("%s/compile", tooldir), WRITE_EXEC)
    }
    timelog("build", "toolchain3")
    if vflag > 0 {
        xprintf("\n")
    }
    xprintf("Building Go toolchain3 using go_bootstrap and Go toolchain2.\n")
    go_install(toolenv(), go_bootstrap, ([string]) { "-a" }.extend(toolchain)...)
    if debug {
        run("", SHOW_OUTPUT | CHECK_EXIT, pathf("%s/compile", tooldir), "-V=full")
        copyfile(pathf("%s/compile3", tooldir), pathf("%s/compile", tooldir), WRITE_EXEC)
    }
    {
        let (_, err) = os::stat(pathf("%s/VERSION", goroot))
        if err == nil {
        } else {
            os::setenv("GOCACHE", oldgocache)
        }
    }
    if goos == oldgoos and goarch == oldgoarch {
        timelog("build", "toolchain")
        if vflag > 0 {
            xprintf("\n")
        }
        xprintf("Building packages and commands for %s/%s.\n", goos, goarch)
    } else {
        timelog("build", "host toolchain")
        if vflag > 0 {
            xprintf("\n")
        }
        xprintf("Building commands for host, %s/%s.\n", goos, goarch)
        go_install(toolenv(), go_bootstrap, tools_to_install...)
        check_not_stale(toolenv(), go_bootstrap, tools_to_install...)
        check_not_stale(toolenv(), goroot_bin_go, tools_to_install...)
        timelog("build", "target toolchain")
        if vflag > 0 {
            xprintf("\n")
        }
        goos = oldgoos
        goarch = oldgoarch
        os::setenv("GOOS", goos)
        os::setenv("GOARCH", goarch)
        os::setenv("CC", compiler_env_lookup("CC", defaultcc, goos, goarch))
        xprintf("Building packages and commands for target, %s/%s.\n", goos, goarch)
    }
    go_install(nil, go_bootstrap, "std")
    go_install(toolenv(), go_bootstrap, tools_to_install...)
    copyfile(pathf("%s/bin/x%s", goroot, exe), pathf("%s/bin/go%s", goroot, exe), WRITE_EXEC)
    check_not_stale(toolenv(), go_bootstrap, toolchain...)
    check_not_stale(nil, go_bootstrap, "std")
    check_not_stale(toolenv(), go_bootstrap, tools_to_install...)
    check_not_stale(nil, goroot_bin_go, "std")
    check_not_stale(toolenv(), goroot_bin_go, tools_to_install...)
    if debug {
        run("", SHOW_OUTPUT | CHECK_EXIT, pathf("%s/compile", tooldir), "-V=full")
        check_not_stale(toolenv(), go_bootstrap, toolchain...)
        copyfile(pathf("%s/compile4", tooldir), pathf("%s/compile", tooldir), WRITE_EXEC)
    }
    let (bin_files, _re_1_1) = filepath::glob(pathf("%s/bin/*", goroot))
    err = _re_1_1
    if err != nil {
        fatalf("glob: %v", err)
    }
    let mutable ok = ({string: boolean})::new()
    for f in old_bin_files {
        ok[f] = true
    }
    for f in bin_files {
        if gohostos == "darwin" and filepath::base(f) == ".DS_Store" {
            continue
        }
        let elem = strings::trim_suffix(filepath::base(f), ".exe")
        if not ok[f] and elem != "go" and elem != "gofmt" and elem != "x" and elem != goos + "_" + goarch {
            fatalf("unexpected new file in $GOROOT/bin: %s", elem)
        }
    }
    xremove(pathf("%s/go_bootstrap" + exe, tooldir))
    if goos == "android" {
        xremove(pathf("%s/go_android_exec-adb-sync-status", os::temp_dir()))
    }
    {
        let wrapper_path = wrapper_path_for(goos, goarch)
        if wrapper_path != "" {
            let oldcc = os::getenv("CC")
            os::setenv("GOOS", gohostos)
            os::setenv("GOARCH", gohostarch)
            os::setenv("CC", compiler_env_lookup("CC", defaultcc, gohostos, gohostarch))
            go_cmd(nil, goroot_bin_go, "build", "-o", pathf("%s/go_%s_%s_exec%s", goroot_bin, goos, goarch, exe), wrapper_path)
            os::setenv("GOOS", goos)
            os::setenv("GOARCH", goarch)
            os::setenv("CC", oldcc)
        }
    }
    if distpack {
        xprintf("Packaging archives for %s/%s.\n", goos, goarch)
        run("", SHOW_OUTPUT | CHECK_EXIT, goroot_bin_go, "tool", "distpack")
    }
    if not no_banner {
        banner()
    }
}

//x:linkname wrapper_path_for cmd/dist.wrapperPathFor
function wrapper_path_for(goos: string, goarch: string) -> string {
    when {
        goos == "android" => {
            if gohostos != "android" {
                return pathf("%s/misc/go_android_exec/main.go", goroot)
            }
        }
        goos == "ios" => {
            if gohostos != "ios" {
                return pathf("%s/misc/ios/go_ios_exec.go", goroot)
            }
        }
    }
    return ""
}

//x:linkname go_install cmd/dist.goInstall
function go_install(env: [string], go_binary: string, args: [string]...) {
    go_cmd(env, go_binary, "install", args...)
}

//x:linkname append_compiler_flags cmd/dist.appendCompilerFlags
function append_compiler_flags(mutable args: [string]) -> [string] {
    if gogcflags != "" {
        args = args.appending("-gcflags=all=" + gogcflags)
    }
    if goldflags != "" {
        args = args.appending("-ldflags=all=" + goldflags)
    }
    return args
}

//x:linkname go_cmd cmd/dist.goCmd
function go_cmd(env: [string], go_binary: string, cmd: string, args: [string]...) {
    let mutable go_cmd = [go_binary, cmd]
    if no_opt {
        go_cmd = go_cmd.appending("-tags=noopt")
    }
    go_cmd = append_compiler_flags(go_cmd)
    if vflag > 0 {
        go_cmd = go_cmd.appending("-v")
    }
    if gohostos == "plan9" and os::getenv("sysname") == "vx32" {
        go_cmd = go_cmd.appending("-p=1")
    }
    run_env(workdir, SHOW_OUTPUT | CHECK_EXIT, env, go_cmd.extend(args)...)
}

//x:linkname check_not_stale cmd/dist.checkNotStale
function check_not_stale(env: [string], go_binary: string, targets: [string]...) {
    let mutable go_cmd = [go_binary, "list"]
    if no_opt {
        go_cmd = go_cmd.appending("-tags=noopt")
    }
    go_cmd = append_compiler_flags(go_cmd)
    go_cmd = go_cmd.appending("-f={{if .Stale}}\tSTALE {{.ImportPath}}: {{.StaleReason}}{{end}}")
    let out = run_env(workdir, CHECK_EXIT, env, go_cmd.extend(targets)...)
    if strings::contains(out, "\tSTALE ") {
        os::setenv("GODEBUG", "gocachehash=1")
        for target in (([string]) { "internal/runtime/sys", "cmd/dist", "cmd/link" }) {
            if strings::contains(out, "STALE " + target) {
                run(workdir, SHOW_OUTPUT | CHECK_EXIT, go_binary, "list", "-f={{.ImportPath}} {{.Stale}}", target)
                break
            }
        }
        fatalf("unexpected stale targets reported by %s list -gcflags=\"%s\" -ldflags=\"%s\" for %v (consider rerunning with GOMAXPROCS=1 GODEBUG=gocachehash=1):\n%s", go_binary, gogcflags, goldflags, targets, out)
    }
}

//x:linkname cgo_enabled cmd/dist.cgoEnabled
// Cannot use go/build directly because cmd/dist for a new release
// builds against an old release's go/build, which may be out of sync.
// To reduce duplication, we generate the list for go/build from this.
// We list all supported platforms in this list, so that this is the
// single point of truth for supported platforms. This list is used
// by 'go tool dist list'.
let cgo_enabled: {string: boolean} = {
    "aix/ppc64": true,
    "darwin/amd64": true,
    "darwin/arm64": true,
    "dragonfly/amd64": true,
    "freebsd/386": true,
    "freebsd/amd64": true,
    "freebsd/arm": true,
    "freebsd/arm64": true,
    "freebsd/riscv64": true,
    "illumos/amd64": true,
    "linux/386": true,
    "linux/amd64": true,
    "linux/arm": true,
    "linux/arm64": true,
    "linux/loong64": true,
    "linux/ppc64": true,
    "linux/ppc64le": true,
    "linux/mips": true,
    "linux/mipsle": true,
    "linux/mips64": true,
    "linux/mips64le": true,
    "linux/riscv64": true,
    "linux/s390x": true,
    "linux/sparc64": true,
    "android/386": true,
    "android/amd64": true,
    "android/arm": true,
    "android/arm64": true,
    "ios/arm64": true,
    "ios/amd64": true,
    "js/wasm": false,
    "wasip1/wasm": false,
    "netbsd/386": true,
    "netbsd/amd64": true,
    "netbsd/arm": true,
    "netbsd/arm64": true,
    "openbsd/386": true,
    "openbsd/amd64": true,
    "openbsd/arm": true,
    "openbsd/arm64": true,
    "openbsd/ppc64": false,
    "openbsd/riscv64": true,
    "plan9/386": false,
    "plan9/amd64": false,
    "plan9/arm": false,
    "solaris/amd64": true,
    "windows/386": true,
    "windows/amd64": true,
    "windows/arm64": true,
}

// List of platforms that are marked as broken ports.
// These require -force flag to build, and also
// get filtered out of cgoEnabled for 'dist list'.
// See go.dev/issue/56679.
let broken: {string: boolean} = { "freebsd/riscv64": true, "linux/sparc64": true }

//x:linkname first_class cmd/dist.firstClass
// List of platforms which are first class ports. See go.dev/issue/38874.
let first_class: {string: boolean} = {
    "darwin/amd64": true,
    "darwin/arm64": true,
    "linux/386": true,
    "linux/amd64": true,
    "linux/arm": true,
    "linux/arm64": true,
    "windows/386": true,
    "windows/amd64": true,
}

//x:linkname need_cc cmd/dist.needCC
// We only need CC if cgo is forced on, or if the platform requires external linking.
// Otherwise the go command will automatically disable it.
function need_cc() -> boolean {
    return os::getenv("CGO_ENABLED") == "1" or must_link_external(gohostos, gohostarch, false)
}

//x:linkname check_cc cmd/dist.checkCC
function check_cc() {
    if not need_cc() {
        return
    }
    let mutable cc1 = defaultcc[""]
    if cc1 == "" {
        cc1 = "gcc"
        for os in clangos {
            if gohostos == os {
                cc1 = "clang"
                break
            }
        }
    }
    let (cc, err) = quoted_split(cc1)
    if err != nil {
        fatalf("split CC: %v", err)
    }
    let cc_help = cc.appending("--help")
    {
        let (output, err) = exec::command(cc_help[0], cc_help[1..]...).combined_output()
        if err != nil {
            let mutable output_hdr = ""
            if output.length() > 0 {
                output_hdr = "\nCommand output:\n\n"
            }
            fatalf("cannot invoke C compiler %q: %v\n\n" + "Go needs a system C compiler for use with cgo.\n" + "To set a C compiler, set CC=the-compiler.\n" + "To disable cgo, set CGO_ENABLED=0.\n%s%s", cc, err, output_hdr, output)
        }
    }
}

function defaulttarg() -> string {
    let mutable pwd = xgetwd()
    let src = pathf("%s/src/", goroot)
    let real_src = xrealwd(src)
    if not strings::has_prefix(pwd, real_src) {
        fatalf("current directory %s is not under %s", pwd, real_src)
    }
    pwd = pwd[real_src.length()..]
    pwd = strings::trim_prefix(pwd, "/")
    return pwd
}

// Install installs the list of packages named on the command line.
function cmdinstall() {
    xflagparse(-1)
    if flag::n_arg() == 0 {
        install(defaulttarg())
    }
    for arg in flag::args() {
        install(arg)
    }
}

// Clean deletes temporary objects.
function cmdclean() {
    xflagparse(0)
    clean()
}

// Banner prints the 'now you've installed Go' banner.
function cmdbanner() {
    xflagparse(0)
    banner()
}

function banner() {
    if vflag > 0 {
        xprintf("\n")
    }
    xprintf("---\n")
    xprintf("Installed Go for %s/%s in %s\n", goos, goarch, goroot)
    xprintf("Installed commands in %s\n", goroot_bin)
    if gohostos == "plan9" {
        let pid = strings::replace_all(readfile("#c/pid"), " ", "")
        let ns = fmt::sprintf("/proc/%s/ns", pid)
        if not strings::contains(readfile(ns), fmt::sprintf("bind -b %s /bin", goroot_bin)) {
            xprintf("*** You need to bind %s before /bin.\n", goroot_bin)
        }
    } else {
        let mutable pathsep = ":"
        if gohostos == "windows" {
            pathsep = ";"
        }
        let mutable path = os::getenv("PATH")
        {
            let (p, ok) = os::lookup_env("DIST_UNMODIFIED_PATH")
            if ok {
                path = p
            }
        }
        if not strings::contains(pathsep + path + pathsep, pathsep + goroot_bin + pathsep) {
            xprintf("*** You need to add %s to your PATH.\n", goroot_bin)
        }
    }
}

// Version prints the Go version.
function cmdversion() {
    xflagparse(0)
    xprintf("%s\n", findgoversion())
}

// cmdlist lists all supported platforms.
function cmdlist() {
    let json_flag = flag::bool_val("json", false, "produce JSON output")
    let broken_flag = flag::bool_val("broken", false, "include broken ports")
    xflagparse(0)
    let mutable plats: [string] = nil
    for p in cgo_enabled.keys() {
        if broken[p] and not (*broken_flag) {
            continue
        }
        plats = plats.appending(p)
    }
    sort::strings(plats)
    if not (*json_flag) {
        for p in plats {
            xprintf("%s\n", p)
        }
        return
    }
    struct JsonResult {
        export goos: string,
        export goarch: string,
        export cgo_supported: boolean,
        export first_class: boolean,
        export broken: boolean `json:",omitempty"`,
    }
    let mutable results: [JsonResult] = nil
    for p in plats {
        let fields = strings::split(p, "/")
        results = results.appending(JsonResult {
            goos: fields[0],
            goarch: fields[1],
            cgo_supported: cgo_enabled[p],
            first_class: first_class[p],
            broken: broken[p],
        })
    }
    let (out, err) = json::marshal_indent(results, "", "\t")
    if err != nil {
        fatalf("json marshal error: %v", err)
    }
    {
        let (_, err) = os::stdout.write(out)
        if err != nil {
            fatalf("write failed: %v", err)
        }
    }
}

//x:linkname set_no_opt cmd/dist.setNoOpt
function set_no_opt() {
    for gcflag in strings::split_seq(gogcflags, " ") {
        if gcflag == "-N" or gcflag == "-l" {
            no_opt = true
            break
        }
    }
}
