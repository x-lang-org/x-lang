// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/go/internal/work/gc.x
module work

import bufio
import fmt
import internal.buildcfg
import internal.platform
import io
import os
import path.filepath
import runtime
import strings
import sync
import cmd.x.internal.base
import cmd.x.internal.cfg
import cmd.x.internal.fips140
import cmd.x.internal.fsys
import cmd.x.internal.gover
import cmd.x.internal.load
import cmd.x.internal.str
import cmd.internal.quoted
import crypto.sha1

// Tests can override this by setting $TESTGO_TOOLCHAIN_VERSION.
export let toolchain_version = runtime::version()

struct GcToolchain {}

function (GcToolchain).compiler() -> string {
    return base::tool("compile")
}

function (GcToolchain).linker() -> string {
    return base::tool("link")
}

function pkg_path(a: &Action) -> string {
    let p = a.package
    let mutable ppath = p.package_public.import_path
    if cfg::build_buildmode == "plugin" {
        ppath = plugin_path(a)
    } else if p.package_public.name == "main" and not p.internal.force_library {
        ppath = "main"
    }
    return ppath
}

function (GcToolchain).gc(mutable b: &Builder, mutable a: &Action, archive: string, importcfg: [byte], embedcfg: [byte], symabis: string, asmhdr: boolean, pgo_profile: string, gofiles: [string]) -> (string, [byte], Error) {
    let mutable ofile: string = ""
    let mutable output: [byte] = nil
    let mutable err: Error = nil
    let p = a.package
    let mutable sh = b.shell(a)
    let objdir = a.objdir
    if archive != "" {
        ofile = archive
    } else {
        let out = "_go_.o"
        ofile = objdir + out
    }
    let pkgpath = pkg_path(a)
    let mutable default_gc_flags = ["-p", pkgpath]
    let mutable vers = gover::local()
    if p.package_public.module != nil {
        let mutable v = p.package_public.module.go_version
        if v == "" {
            v = gover::DEFAULT_GO_MOD_VERSION
        }
        if allowed_version(v) {
            vers = v
        }
    }
    let mutable lang_vers = gover::lang(vers)
    if strings::has_prefix(lang_vers, "0.") {
        lang_vers = gover::lang(gover::local())
    }
    default_gc_flags = default_gc_flags.appending("-lang=go" + lang_vers)
    if p.package_public.standard {
        default_gc_flags = default_gc_flags.appending("-std")
    }
    let mutable ext_files = p.package_public.cgo_files.length() + p.package_public.c_files.length() + p.package_public.cxx_files.length() + p.package_public.m_files.length() + p.package_public.f_files.length() + p.package_public.s_files.length() + p.package_public.syso_files.length() + p.package_public.swig_files.length() + p.package_public.swig_cxx_files.length()
    if p.package_public.standard {
        when p.package_public.import_path is {
            "bytes" | "internal/poll" | "net" | "os" => {
                ext_files += 1
            }
            "runtime/metrics" | "runtime/pprof" | "runtime/trace" => {
                ext_files += 1
            }
            "sync" | "syscall" | "time" => {
                ext_files += 1
            }
        }
    }
    if ext_files == 0 {
        default_gc_flags = default_gc_flags.appending("-complete")
    }
    if cfg::build_context.install_suffix != "" {
        default_gc_flags = default_gc_flags.appending_all(["-installsuffix", cfg::build_context.install_suffix])
    }
    if a.build_id_field != "" {
        default_gc_flags = default_gc_flags.appending_all(["-buildid", a.build_id_field])
    }
    if p.internal.omit_debug or cfg::goos == "plan9" or cfg::goarch == "wasm" {
        default_gc_flags = default_gc_flags.appending("-dwarf=false")
    }
    if strings::has_prefix(toolchain_version, "go1") and not strings::contains(os::args[0], "go_bootstrap") {
        default_gc_flags = default_gc_flags.appending_all(["-goversion", toolchain_version])
    }
    if p.internal.cover.cfg != "" {
        default_gc_flags = default_gc_flags.appending("-coveragecfg=" + p.internal.cover.cfg)
    }
    if pgo_profile != "" {
        default_gc_flags = default_gc_flags.appending("-pgoprofile=" + pgo_profile)
    }
    if symabis != "" {
        default_gc_flags = default_gc_flags.appending_all(["-symabis", symabis])
    }
    let mutable gcflags = str::string_list(forced_gcflags, p.internal.gcflags)
    if p.internal.fuzz_instrument {
        gcflags = gcflags.extend(fuzz_instrument_flags())
    }
    let (c, release) = compiler_concurrency()
    defer release()
    if c > 1 {
        default_gc_flags = default_gc_flags.appending(fmt::sprintf("-c=%d", c))
    }
    let mutable args: [any] = [
        cfg::build_toolexec, base::tool("compile"), "-o", ofile, "-trimpath", a.trimpath(),
        default_gc_flags, gcflags
    ]
    if p.internal.local_prefix == "" {
        args = args.appending("-nolocalimports")
    } else {
        args = args.appending_all(["-D", p.internal.local_prefix])
    }
    if importcfg != nil {
        {
            let err = sh.write_file(objdir + "importcfg", importcfg)
            if err != nil {
                return ("", nil, err)
            }
        }
        args = args.appending_all(["-importcfg", objdir + "importcfg"])
    }
    if embedcfg != nil {
        {
            let err = sh.write_file(objdir + "embedcfg", embedcfg)
            if err != nil {
                return ("", nil, err)
            }
        }
        args = args.appending_all(["-embedcfg", objdir + "embedcfg"])
    }
    if ofile == archive {
        args = args.appending("-pack")
    }
    if asmhdr {
        args = args.appending_all(["-asmhdr", objdir + "go_asm.h"])
    }
    for f in gofiles {
        let f = mk_abs(p.package_public.dir, f)
        args = args.appending(fsys::actual(f))
    }
    (output, err) = sh.run_out(base::cwd(), cfg_changed_env, args...)
    return (ofile, output, err)
}

// compiler_concurrency returns the compiler concurrency level for a package compilation.
// The returned function must be called after the compile finishes.
function compiler_concurrency() -> (integer, () -> unit) {
    if cfg::build_p == 1 {
        return (max_compiler_concurrency, function() {
        })
    }
    tokens_mu.lock()
    defer tokens_mu.unlock()
    concurrent_processes += 1
    let set_aside = (cfg::build_p - concurrent_processes) * min_tokens
    let available_tokens = tokens - set_aside
    let c = max(min(available_tokens / 2, max_compiler_concurrency), min_tokens)
    tokens -= c
    return (c, function() {
        tokens_mu.lock()
        defer tokens_mu.unlock()
        concurrent_processes -= 1
        tokens += c
    })
}

let max_compiler_concurrency = runtime::gomaxprocs(0)

let mutable tokens_mu: sync::Mutex

let mutable total_tokens: integer

let mutable tokens: integer

let mutable concurrent_processes: integer

let mutable min_tokens: integer

// init_compiler_concurrency_pool sets the number of tokens in the pool. It needs
// to be run after init, so that it can use the value of cfg.BuildP.
function init_compiler_concurrency_pool() {
    min_tokens = min(4, max_compiler_concurrency)
    tokens = 2 * max_compiler_concurrency + min_tokens * cfg::build_p
    total_tokens = tokens
}

// Action.trimpath returns the -trimpath argument to use
// when compiling the action.
function (mutable a: &Action).trimpath() -> string {
    let objdir = strings::trim_suffix(a.objdir, filepath::SEPARATOR as string)
    let mutable rewrite = ""
    let mutable rewrite_dir = a.package.package_public.dir
    if cfg::build_trimpath {
        let import_path = a.package.internal.orig_import_path
        {
            let m = a.package.package_public.module
            if m != nil and m.version != "" {
                rewrite_dir = m.path + "@" + m.version + strings::trim_prefix(import_path, m.path)
            } else {
                rewrite_dir = import_path
            }
        }
        rewrite += a.package.package_public.dir + "=>" + rewrite_dir + ";"
    }
    let mutable cgo_files = ({string: boolean})::new()
    for f in a.package.package_public.cgo_files {
        cgo_files[f] = true
    }
    let mutable overlay_non_go_rewrites: string = ""
    let mutable has_cgo_overlay = false
    if fsys::overlay_file != "" {
        for filename in a.package.all_files() {
            let mutable path = filename
            if not filepath::is_abs(path) {
                path = filepath::join(a.package.package_public.dir, path)
            }
            let base = filepath::base(path)
            let is_go = strings::has_suffix(filename, ".go") or strings::has_suffix(filename, ".x") or strings::has_suffix(filename, ".s")
            let is_cgo = cgo_files[filename] or not is_go
            if fsys::replaced(path) {
                if is_cgo {
                    has_cgo_overlay = true
                } else {
                    rewrite += fsys::actual(path) + "=>" + filepath::join(rewrite_dir, base) + ";"
                }
            } else if is_cgo {
                if filepath::dir(path) == a.package.package_public.dir {
                    overlay_non_go_rewrites += filepath::join(objdir, base) + "=>" + filepath::join(rewrite_dir, base) + ";"
                }
            }
        }
    }
    if has_cgo_overlay {
        rewrite += overlay_non_go_rewrites
    }
    rewrite += objdir + "=>"
    return rewrite
}

function asm_args(mutable a: &Action, p: &load::Package) -> [any] {
    let inc = filepath::join(cfg::goroot, "pkg", "include")
    let pkgpath = pkg_path(a)
    let mutable args: [any] = [
        cfg::build_toolexec, base::tool("asm"), "-p", pkgpath, "-trimpath", a.trimpath(), "-I",
        a.objdir, "-I", inc, "-D", "GOOS_" + cfg::goos, "-D", "GOARCH_" + cfg::goarch,
        forced_asmflags, p.internal.asmflags
    ]
    if p.package_public.import_path == "runtime" and cfg::goarch == "386" {
        for arg in forced_asmflags {
            if arg == "-dynlink" {
                args = args.appending("-D=GOBUILDMODE_shared=1")
            }
        }
    }
    if p.package_public.standard {
        args = args.appending("-std")
    }
    if cfg::goarch == "386" {
        args = args.appending_all(["-D", "GO386_" + cfg::go386])
    }
    if cfg::goarch == "amd64" {
        args = args.appending_all(["-D", "GOAMD64_" + cfg::goamd64])
    }
    if cfg::goarch == "mips" or cfg::goarch == "mipsle" {
        args = args.appending_all(["-D", "GOMIPS_" + cfg::gomips])
    }
    if cfg::goarch == "mips64" or cfg::goarch == "mips64le" {
        args = args.appending_all(["-D", "GOMIPS64_" + cfg::gomips64])
    }
    if cfg::goarch == "ppc64" or cfg::goarch == "ppc64le" {
        when cfg::goppc64 is {
            "power10" => {
                args = args.appending_all(["-D", "GOPPC64_power10"])
                {
                    args = args.appending_all(["-D", "GOPPC64_power9"])
                }
                {
                    args = args.appending_all(["-D", "GOPPC64_power8"])
                }
            }
            "power9" => {
                args = args.appending_all(["-D", "GOPPC64_power9"])
                {
                    args = args.appending_all(["-D", "GOPPC64_power8"])
                }
            }
            _ => {
                args = args.appending_all(["-D", "GOPPC64_power8"])
            }
        }
    }
    if cfg::goarch == "riscv64" {
        args = args.appending_all(["-D", "GORISCV64_" + cfg::goriscv64])
    }
    if cfg::goarch == "arm" {
        when {
            strings::contains(cfg::goarm, "7") => {
                args = args.appending_all(["-D", "GOARM_7"])
                {
                    args = args.appending_all(["-D", "GOARM_6"])
                }
                {
                    args = args.appending_all(["-D", "GOARM_5"])
                }
            }
            strings::contains(cfg::goarm, "6") => {
                args = args.appending_all(["-D", "GOARM_6"])
                {
                    args = args.appending_all(["-D", "GOARM_5"])
                }
            }
            _ => {
                args = args.appending_all(["-D", "GOARM_5"])
            }
        }
    }
    if cfg::goarch == "arm64" {
        let (g, err) = buildcfg::parse_goarm64(cfg::goarm64)
        if err == nil and g.lse {
            args = args.appending_all(["-D", "GOARM64_LSE"])
        }
    }
    return args
}

function (GcToolchain).asm(mutable b: &Builder, a: &Action, sfiles: [string]) -> ([string], Error) {
    let p = a.package
    let args = asm_args(a, p)
    let mutable ofiles: [string] = nil
    for sfile in sfiles {
        let ofile = a.objdir + sfile[..<sfile.length() - ".s".length()] + ".o"
        ofiles = ofiles.appending(ofile)
        let args1 = args.appending_all(["-o", ofile, fsys::actual(mk_abs(p.package_public.dir, sfile))])
        {
            let err = b.shell(a).run(p.package_public.dir, p.package_public.import_path, cfg_changed_env, args1...)
            if err != nil {
                return (nil, err)
            }
        }
    }
    return (ofiles, nil)
}

function (GcToolchain).symabis(mutable b: &Builder, a: &Action, sfiles: [string]) -> (string, Error) {
    let mutable sh = b.shell(a)
    let mk_symabis = function(p: &load::Package, sfiles: [string], path: string) -> Error {
        let mutable args = asm_args(a, p)
        args = args.appending_all(["-gensymabis", "-o", path])
        for sfile in sfiles {
            if p.package_public.import_path == "runtime/cgo" and strings::has_prefix(sfile, "gcc_") {
                continue
            }
            args = args.appending(fsys::actual(mk_abs(p.package_public.dir, sfile)))
        }
        {
            let err = sh.write_file(a.objdir + "go_asm.h", nil)
            if err != nil {
                return err
            }
        }
        return sh.run(p.package_public.dir, p.package_public.import_path, cfg_changed_env, args...)
    }
    let mutable symabis: string = ""
    let p = a.package
    if sfiles.length() != 0 {
        symabis = a.objdir + "symabis"
        {
            let err = mk_symabis(p, sfiles, symabis)
            if err != nil {
                return ("", err)
            }
        }
    }
    return (symabis, nil)
}

function (GcToolchain).pack(mutable b: &Builder, a: &Action, afile: string, ofiles: [string]) -> Error {
    let mutable abs_ofiles = ([string])::with_capacity(ofiles.length())
    for f in ofiles {
        abs_ofiles = abs_ofiles.appending(mk_abs(a.objdir, f))
    }
    let abs_afile = mk_abs(a.objdir, afile)
    if not cfg::build_n {
        {
            let (_, err) = os::stat(abs_afile)
            if err != nil {
                base::fatalf("os.Stat of archive file failed: %v", err)
            }
        }
    }
    let p = a.package
    let mutable sh = b.shell(a)
    if cfg::build_n or cfg::build_x {
        let cmdline = str::string_list("go", "tool", "pack", "r", abs_afile, abs_ofiles)
        sh.show_cmd(p.package_public.dir, "%s # internal", join_unambiguously(cmdline))
    }
    if cfg::build_n {
        return nil
    }
    {
        let err = pack_internal(abs_afile, abs_ofiles)
        if err != nil {
            return sh.report_cmd("", "", nil, err)
        }
    }
    return nil
}

function pack_internal(afile: string, ofiles: [string]) -> Error {
    let (mutable dst, err) = os::open_file(afile, os::O_WRONLY | os::O_APPEND, 0)
    if err != nil {
        return err
    }
    defer dst.close()
    let mutable w = bufio::new_writer(dst)
    for ofile in ofiles {
        let (mutable src, mutable err) = os::open(ofile)
        if err != nil {
            return err
        }
        let mutable fi: os::FileInfo = nil
        (fi, err) = src.stat()
        if err != nil {
            src.close()
            return err
        }
        let mutable name = fi.name()
        if name.length() > 16 {
            if strings::has_suffix(name, ".syso") {
                name = name[..<16 - ".syso".length()] + ".syso"
            } else {
                name = name[..<16]
            }
        } else {
            name += strings::repeat(" ", 16 - name.length())
        }
        let size = fi.size()
        fmt::fprintf(w, "%s%-12d%-6d%-6d%-8o%-10d`\n", name, 0, 0, 0, 0o644, size)
        let mutable n: int64 = 0
        (n, err) = io::copy(w, src)
        src.close()
        if err == nil and n < size {
            err = io::err_unexpected_eof
        } else if err == nil and n > size {
            err = fmt::errorf("file larger than size reported by stat")
        }
        if err != nil {
            return fmt::errorf("copying %s to %s: %v", ofile, afile, err)
        }
        if size & 1 != 0 {
            w.write_byte(0)
        }
    }
    {
        let err = w.flush()
        if err != nil {
            return err
        }
    }
    return dst.close()
}

// setextld sets the appropriate linker flags for the specified compiler.
function setextld(ldflags: [string], compiler: [string]) -> ([string], Error) {
    for f in ldflags {
        if f == "-extld" or strings::has_prefix(f, "-extld=") {
            return (ldflags, nil)
        }
    }
    let (joined, err) = quoted::join(compiler)
    if err != nil {
        return (nil, err)
    }
    return (ldflags.appending("-extld=" + joined), nil)
}

// plugin_path computes the package path for a plugin main package.
// This is typically the import path of the main package p, unless the
// plugin is being built directly from source files. In that case we
// combine the package build ID with the contents of the main package
// source files. This allows us to identify two different plugins
// built from two source files with the same name.
function plugin_path(a: &Action) -> string {
    let p = a.package
    if p.package_public.import_path != "command-line-arguments" {
        return p.package_public.import_path
    }
    let h = sha1::new()
    let mutable build_id = a.build_id_field
    if a.mode == "link" {
        let id = strings::split(build_id, BUILD_ID_SEPARATOR)
        build_id = id[1] + BUILD_ID_SEPARATOR + id[1]
    }
    fmt::fprintf(h, "build ID: %s\n", build_id)
    for file in str::string_list(p.package_public.go_files, p.package_public.cgo_files, p.package_public.s_files) {
        let (data, err) = os::read_file(filepath::join(p.package_public.dir, file))
        if err != nil {
            base::fatalf("go: %s", err)
        }
        h.write(data)
    }
    return fmt::sprintf("plugin/unnamed-%x", h.sum(nil))
}

function (GcToolchain).ld(mutable b: &Builder, root: &Action, mutable target_path: string, importcfg: string, mainpkg: string) -> Error {
    let mutable cxx = root.package.package_public.cxx_files.length() > 0 or root.package.package_public.swig_cxx_files.length() > 0
    for a in root.deps {
        if a.package != nil and (a.package.package_public.cxx_files.length() > 0 or a.package.package_public.swig_cxx_files.length() > 0) {
            cxx = true
        }
    }
    let mutable ldflags: [string] = nil
    if cfg::build_context.install_suffix != "" {
        ldflags = ldflags.appending_all(["-installsuffix", cfg::build_context.install_suffix])
    }
    if root.package.internal.omit_debug {
        ldflags = ldflags.appending_all(["-s", "-w"])
    }
    if cfg::build_buildmode == "plugin" {
        ldflags = ldflags.appending_all(["-pluginpath", plugin_path(root)])
    }
    if fips140::enabled() {
        ldflags = ldflags.appending_all(["-fipso", filepath::join(root.objdir, "fips.o")])
    }
    if root.package.package_public.goroot and strings::has_prefix(root.package.package_public.import_path, "cmd/") {
        if not platform::must_link_external(cfg::goos, cfg::goarch, false) {
            ldflags = ldflags.appending("-X=cmd/internal/objabi.buildID=" + root.build_id_field)
        }
    }
    if root.package.package_public.default_godebug != "" {
        ldflags = ldflags.appending("-X=runtime.godebugDefault=" + root.package.package_public.default_godebug)
    }
    let mutable compiler: [string] = nil
    if cxx {
        compiler = env_list("CXX", cfg::default_cxx(cfg::goos, cfg::goarch))
    } else {
        compiler = env_list("CC", cfg::default_cc(cfg::goos, cfg::goarch))
    }
    ldflags = ldflags.appending("-buildmode=" + ld_buildmode)
    if root.build_id_field != "" {
        ldflags = ldflags.appending("-buildid=" + root.build_id_field)
    }
    ldflags = ldflags.extend(forced_ldflags)
    ldflags = ldflags.extend(root.package.internal.ldflags)
    let mutable err: Error = nil
    (ldflags, err) = setextld(ldflags, compiler)
    if err != nil {
        return err
    }
    let mutable dir = "."
    if cfg::build_buildmode == "c-shared" or cfg::build_buildmode == "plugin" {
        (dir, target_path) = filepath::split(target_path)
    }
    let mutable env = cfg_changed_env
    if cfg::build_trimpath {
        env = env.appending("GOROOT=")
    } else {
        env = env.appending("GOROOT=" + cfg::goroot)
    }
    return b.shell(root).run(dir, root.package.package_public.import_path, env, cfg::build_toolexec, base::tool("link"), "-o", target_path, "-importcfg", importcfg, ldflags, mainpkg)
}

function (GcToolchain).ld_shared(mutable b: &Builder, root: &Action, toplevelactions: [&Action], mutable target_path: string, importcfg: string, allactions: [&Action]) -> Error {
    let mutable ldflags = ["-installsuffix", cfg::build_context.install_suffix]
    ldflags = ldflags.appending("-buildmode=shared")
    ldflags = ldflags.extend(forced_ldflags)
    ldflags = ldflags.extend(root.package.internal.ldflags)
    let mutable cxx = false
    for a in allactions {
        if a.package != nil and (a.package.package_public.cxx_files.length() > 0 or a.package.package_public.swig_cxx_files.length() > 0) {
            cxx = true
        }
    }
    let mutable compiler: [string] = nil
    if cxx {
        compiler = env_list("CXX", cfg::default_cxx(cfg::goos, cfg::goarch))
    } else {
        compiler = env_list("CC", cfg::default_cc(cfg::goos, cfg::goarch))
    }
    let mutable err: Error = nil
    (ldflags, err) = setextld(ldflags, compiler)
    if err != nil {
        return err
    }
    for d in toplevelactions {
        if not strings::has_suffix(d.target, ".a") {
            continue
        }
        ldflags = ldflags.appending(d.package.package_public.import_path + "=" + d.target)
    }
    let mutable dir: string = ""
    (dir, target_path) = filepath::split(target_path)
    return b.shell(root).run(dir, target_path, cfg_changed_env, cfg::build_toolexec, base::tool("link"), "-o", target_path, "-importcfg", importcfg, ldflags)
}

function (GcToolchain).cc(b: &Builder, a: &Action, ofile: string, cfile: string) -> Error {
    return fmt::errorf("%s: C source files not supported without cgo", mk_abs(a.package.package_public.dir, cfile))
}
