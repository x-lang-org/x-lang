// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/work/gccgo.x
module work

import bytes
import fmt
import os
import os.exec
import path.filepath
import strings
import sync
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.fsys
import cmd.go.internal.load
import cmd.go.internal.str
import cmd.internal.pathcache
import cmd.internal.pkgpath

struct GccgoToolchain {}

export let mutable gccgo_name: string

export let mutable gccgo_bin: string

export let mutable gccgo_changed: boolean

let mutable gccgo_err: Error

function init() {
    gccgo_name = cfg::getenv("GCCGO")
    if gccgo_name == "" {
        gccgo_name = "gccgo"
    }
    if gccgo_name != "gccgo" {
        gccgo_changed = true
    }
    (gccgo_bin, gccgo_err) = pathcache::look_path(gccgo_name)
}

function (GccgoToolchain).compiler() -> string {
    check_gccgo_bin()
    return gccgo_bin
}

function (GccgoToolchain).linker() -> string {
    check_gccgo_bin()
    return gccgo_bin
}

function (GccgoToolchain).ar() -> [string] {
    return env_list("AR", "ar")
}

function check_gccgo_bin() {
    if gccgo_err == nil {
        return
    }
    fmt::fprintf(os::stderr, "cmd/go: gccgo: %s\n", gccgo_err)
    base::set_exit_status(2)
    base::exit()
}

function (tools: GccgoToolchain).gc(mutable b: &Builder, a: &Action, archive: string, importcfg: [byte], embedcfg: [byte], symabis: string, asmhdr: boolean, pgo_profile: string, gofiles: [string]) -> (string, [byte], Error) {
    let mutable ofile: string = ""
    let mutable output: [byte] = nil
    let mutable err: Error = nil
    let p = a.package
    let mutable sh = b.shell(a)
    let objdir = a.objdir
    let out = "_go_.o"
    ofile = objdir + out
    let mutable gcargs = ["-g"]
    gcargs = gcargs.extend(b.gcc_arch_args())
    gcargs = gcargs.appending("-fdebug-prefix-map=" + b.work_dir + "=/tmp/go-build")
    gcargs = gcargs.appending("-gno-record-gcc-switches")
    {
        let pkgpath = gccgo_pkgpath(p)
        if pkgpath != "" {
            gcargs = gcargs.appending("-fgo-pkgpath=" + pkgpath)
        }
    }
    if p.internal.local_prefix != "" {
        gcargs = gcargs.appending("-fgo-relative-import-path=" + p.internal.local_prefix)
    }
    let mutable args = str::string_list(tools.compiler(), "-c", gcargs, "-o", ofile, forced_gccgoflags)
    if importcfg != nil {
        if b.gcc_supports_flag(args[..<1], "-fgo-importcfg=/dev/null") {
            {
                let err = sh.write_file(objdir + "importcfg", importcfg)
                if err != nil {
                    return ("", nil, err)
                }
            }
            args = args.appending("-fgo-importcfg=" + objdir + "importcfg")
        } else {
            let root = objdir + "_importcfgroot_"
            {
                let err = build_importcfg_symlinks(sh, root, importcfg)
                if err != nil {
                    return ("", nil, err)
                }
            }
            args = args.appending_all(["-I", root])
        }
    }
    if embedcfg != nil and b.gcc_supports_flag(args[..<1], "-fgo-embedcfg=/dev/null") {
        {
            let err = sh.write_file(objdir + "embedcfg", embedcfg)
            if err != nil {
                return ("", nil, err)
            }
        }
        args = args.appending("-fgo-embedcfg=" + objdir + "embedcfg")
    }
    if b.gcc_supports_flag(args[..<1], "-ffile-prefix-map=a=b") {
        if cfg::build_trimpath {
            args = args.appending("-ffile-prefix-map=" + base::cwd() + "=.")
            args = args.appending("-ffile-prefix-map=" + b.work_dir + "=/tmp/go-build")
        }
        if fsys::overlay_file != "" {
            for name in gofiles {
                let abs_path = mk_abs(p.package_public.dir, name)
                if not fsys::replaced(abs_path) {
                    continue
                }
                let mutable to_path = abs_path
                if cfg::build_trimpath and str::has_file_path_prefix(to_path, base::cwd()) {
                    to_path = "." + to_path[base::cwd().length()..]
                }
                args = args.appending("-ffile-prefix-map=" + fsys::actual(abs_path) + "=" + to_path)
            }
        }
    }
    args = args.extend(a.package.internal.gccgoflags)
    for f in gofiles {
        let f = mk_abs(p.package_public.dir, f)
        args = args.appending(fsys::actual(f))
    }
    (output, err) = sh.run_out(p.package_public.dir, nil, args)
    return (ofile, output, err)
}

// build_importcfg_symlinks builds in root a tree of symlinks
// implementing the directives from importcfg.
// This serves as a temporary transition mechanism until
// we can depend on gccgo reading an importcfg directly.
// (The Go 1.9 and later gc compilers already do.)
function build_importcfg_symlinks(mutable sh: &Shell, root: string, importcfg: [byte]) -> Error {
    for (line_num, line) in strings::split(importcfg as string, "\n") {
        line_num += 1
        line = strings::trim_space(line)
        if line == "" {
            continue
        }
        if line == "" or strings::has_prefix(line, "#") {
            continue
        }
        let mutable verb: string = ""
        let mutable args: string = ""
        {
            let i = strings::index(line, " ")
            if i < 0 {
                verb = line
            } else {
                (verb, args) = (line[..<i], strings::trim_space(line[i + 1..]))
            }
        }
        let (before, after, _) = strings::cut(args, "=")
        when verb is {
            "packagefile" => {
                if before == "" or after == "" {
                    return fmt::errorf("importcfg:%d: invalid packagefile: syntax is \"packagefile path=filename\": %s", line_num, line)
                }
                let archive = gccgo_archive(root, before)
                {
                    let err = sh.mkdir(filepath::dir(archive))
                    if err != nil {
                        return err
                    }
                }
                {
                    let err = sh.symlink(after, archive)
                    if err != nil {
                        return err
                    }
                }
            }
            "importmap" => {
                if before == "" or after == "" {
                    return fmt::errorf("importcfg:%d: invalid importmap: syntax is \"importmap old=new\": %s", line_num, line)
                }
                let before_a = gccgo_archive(root, before)
                let after_a = gccgo_archive(root, after)
                {
                    let err = sh.mkdir(filepath::dir(before_a))
                    if err != nil {
                        return err
                    }
                }
                {
                    let err = sh.mkdir(filepath::dir(after_a))
                    if err != nil {
                        return err
                    }
                }
                {
                    let err = sh.symlink(after_a, before_a)
                    if err != nil {
                        return err
                    }
                }
            }
            "packageshlib" => {
                return fmt::errorf("gccgo -importcfg does not support shared libraries")
            }
            _ => {
                base::fatalf("importcfg:%d: unknown directive %q", line_num, verb)
            }
        }
    }
    return nil
}

function (tools: GccgoToolchain).asm(mutable b: &Builder, a: &Action, sfiles: [string]) -> ([string], Error) {
    let p = a.package
    let mutable ofiles: [string] = nil
    for sfile in sfiles {
        let base = filepath::base(sfile)
        let ofile = a.objdir + base[..<base.length() - ".s".length()] + ".o"
        ofiles = ofiles.appending(ofile)
        sfile = fsys::actual(mk_abs(p.package_public.dir, sfile))
        let mutable defs = ["-D", "GOOS_" + cfg::goos, "-D", "GOARCH_" + cfg::goarch]
        {
            let pkgpath = tools.gccgo_clean_pkgpath(b, p)
            if pkgpath != "" {
                defs = defs.appending_all(["-D", "GOPKGPATH=" + pkgpath])
            }
        }
        defs = tools.maybe_pic(defs)
        defs = defs.extend(b.gcc_arch_args())
        let err = b.shell(a).run(p.package_public.dir, p.package_public.import_path, nil, tools.compiler(), "-xassembler-with-cpp", "-I", a.objdir, "-c", "-o", ofile, defs, sfile)
        if err != nil {
            return (nil, err)
        }
    }
    return (ofiles, nil)
}

function (GccgoToolchain).symabis(b: &Builder, a: &Action, sfiles: [string]) -> (string, Error) {
    return ("", nil)
}

function gccgo_archive(basedir: string, imp: string) -> string {
    let end = filepath::from_slash(imp + ".a")
    let afile = filepath::join(basedir, end)
    return filepath::join(filepath::dir(afile), "lib" + filepath::base(afile))
}

function (tools: GccgoToolchain).pack(mutable b: &Builder, a: &Action, afile: string, ofiles: [string]) -> Error {
    let p = a.package
    let mutable sh = b.shell(a)
    let objdir = a.objdir
    let mutable abs_ofiles = ([string])::with_capacity(ofiles.length())
    for f in ofiles {
        abs_ofiles = abs_ofiles.appending(mk_abs(objdir, f))
    }
    let mutable ar_args: [string] = nil
    if cfg::goos == "aix" and cfg::goarch == "ppc64" {
        ar_args = ["-X64"]
    }
    let abs_afile = mk_abs(objdir, afile)
    let (output, err) = sh.run_out(p.package_public.dir, nil, tools.ar(), ar_args, "rcD", abs_afile, abs_ofiles)
    if err != nil {
        return sh.run(p.package_public.dir, p.package_public.import_path, nil, tools.ar(), ar_args, "rc", abs_afile, abs_ofiles)
    }
    return sh.report_cmd("", "", output, nil)
}

function (tools: GccgoToolchain).link(mutable b: &Builder, root: &Action, mutable out: string, importcfg: string, allactions: [&Action], buildmode: string, desc: string) -> Error {
    let mutable sh = b.shell(root)
    let mutable afiles = ([string])::with_length(0)
    let mutable shlibs = ([string])::with_length(0)
    let mutable ldflags = b.gcc_arch_args()
    let mutable cgoldflags = ([string])::with_length(0)
    let mutable uses_cgo = false
    let mutable cxx = false
    let mutable objc = false
    let mutable fortran = false
    if root.package != nil {
        cxx = root.package.package_public.cxx_files.length() > 0 or root.package.package_public.swig_cxx_files.length() > 0
        objc = root.package.package_public.m_files.length() > 0
        fortran = root.package.package_public.f_files.length() > 0
    }
    let read_cgo_flags = function(flags_file: string) -> Error {
        let (flags, err) = os::read_file(flags_file)
        if err != nil {
            return err
        }
        const LDFLAGS_PREFIX = "_CGO_LDFLAGS="
        for line in strings::split_seq(flags as string, "\n") {
            if strings::has_prefix(line, LDFLAGS_PREFIX) {
                let flag = line[LDFLAGS_PREFIX.length()..]
                if flag != "-g" and not strings::has_prefix(flag, "-O") {
                    cgoldflags = cgoldflags.appending(flag)
                }
            }
        }
        return nil
    }
    let mutable ar_args: [string] = nil
    if cfg::goos == "aix" and cfg::goarch == "ppc64" {
        ar_args = ["-X64"]
    }
    let mutable new_id = 0
    let read_and_remove_cgo_flags = function(archive: string) -> (string, Error) {
        new_id += 1
        let new_archive = root.objdir + fmt::sprintf("_pkg%d_.a", new_id)
        {
            let err = sh.copy_file(new_archive, archive, 0o666, false)
            if err != nil {
                return ("", err)
            }
        }
        if cfg::build_n or cfg::build_x {
            sh.show_cmd("", "ar d %s _cgo_flags", new_archive)
            if cfg::build_n {
                return ("", nil)
            }
        }
        let mutable err = sh.run(root.objdir, desc, nil, tools.ar(), ar_args, "x", new_archive, "_cgo_flags")
        if err != nil {
            return ("", err)
        }
        err = sh.run(".", desc, nil, tools.ar(), ar_args, "d", new_archive, "_cgo_flags")
        if err != nil {
            return ("", err)
        }
        err = read_cgo_flags(filepath::join(root.objdir, "_cgo_flags"))
        if err != nil {
            return ("", err)
        }
        return (new_archive, nil)
    }
    let mutable have_shlib = ({string: boolean})::new()
    let target_base = filepath::base(root.target)
    if cfg::build_linkshared {
        for a in root.deps {
            let p = a.package
            if p == nil or p.package_public.shlib == "" {
                continue
            }
            let base = filepath::base(p.package_public.shlib)
            if base != target_base {
                have_shlib[base] = true
            }
        }
    }
    let mutable added_shlib = ({string: boolean})::new()
    for a in root.deps {
        let mutable p = a.package
        if p != nil and p.package_public.shlib != "" and have_shlib[filepath::base(p.package_public.shlib)] {
            continue
        }
        if have_shlib[filepath::base(a.target)] {
            if not added_shlib[a.target] {
                shlibs = shlibs.appending(a.target)
                added_shlib[a.target] = true
            }
            continue
        }
        if p != nil {
            let mutable target = a.built
            if p.uses_cgo() or p.uses_swig() {
                let mutable err: Error = nil
                (target, err) = read_and_remove_cgo_flags(target)
                if err != nil {
                    continue
                }
            }
            afiles = afiles.appending(target)
        }
    }
    for a in allactions {
        if a.package == nil {
            continue
        }
        if a.package.package_public.cgo_files.length() > 0 {
            uses_cgo = true
        }
        if a.package.uses_swig() {
            uses_cgo = true
        }
        if a.package.package_public.cxx_files.length() > 0 or a.package.package_public.swig_cxx_files.length() > 0 {
            cxx = true
        }
        if a.package.package_public.m_files.length() > 0 {
            objc = true
        }
        if a.package.package_public.f_files.length() > 0 {
            fortran = true
        }
    }
    let mutable whole_archive = ["-Wl,--whole-archive"]
    let mutable no_whole_archive = ["-Wl,--no-whole-archive"]
    if cfg::goos == "aix" {
        whole_archive = nil
        no_whole_archive = nil
    }
    ldflags = ldflags.extend(whole_archive)
    ldflags = ldflags.extend(afiles)
    ldflags = ldflags.extend(no_whole_archive)
    ldflags = ldflags.extend(cgoldflags)
    ldflags = ldflags.extend(env_list("CGO_LDFLAGS", ""))
    if cfg::goos != "aix" {
        ldflags = str::string_list("-Wl,-(", ldflags, "-Wl,-)")
    }
    if root.build_id_field != "" {
        when cfg::goos is {
            "android" | "dragonfly" | "linux" | "netbsd" => {
                ldflags = ldflags.appending(fmt::sprintf("-Wl,--build-id=0x%x", root.build_id_field))
            }
        }
    }
    let mutable r_lib_path: string = ""
    if cfg::goos == "aix" {
        r_lib_path = "-Wl,-blibpath="
    } else {
        r_lib_path = "-Wl,-rpath="
    }
    for shlib in shlibs {
        ldflags = ldflags.appending_all(["-L" + filepath::dir(shlib), r_lib_path + filepath::dir(shlib), "-l" + strings::trim_suffix(strings::trim_prefix(filepath::base(shlib), "lib"), ".so")])
    }
    let mutable real_out: string = ""
    let go_lib_begin = str::string_list(whole_archive, "-lgolibbegin", no_whole_archive)
    when buildmode is {
        "exe" => {
            if uses_cgo and cfg::goos == "linux" {
                ldflags = ldflags.appending("-Wl,-E")
            }
        }
        "c-archive" => {
            ldflags = ldflags.appending_all(["-Wl,-r", "-nostdlib"])
            ldflags = ldflags.extend(go_lib_begin)
            {
                let nopie = b.gcc_no_pie([tools.linker()])
                if nopie != "" {
                    ldflags = ldflags.appending(nopie)
                }
            }
            if root.build_id_field == "" {
                ldflags = b.disable_build_id(ldflags)
            }
            real_out = out
            out = out + ".o"
        }
        "c-shared" => {
            ldflags = ldflags.appending_all(["-shared", "-nostdlib"])
            if cfg::goos != "windows" {
                ldflags = ldflags.appending("-Wl,-z,nodelete")
            }
            ldflags = ldflags.extend(go_lib_begin)
            ldflags = ldflags.appending_all(["-lgo", "-lgcc_s", "-lgcc", "-lc", "-lgcc"])
        }
        "shared" => {
            if cfg::goos != "aix" {
                ldflags = ldflags.appending("-zdefs")
            }
            ldflags = ldflags.appending_all(["-shared", "-nostdlib", "-lgo", "-lgcc_s", "-lgcc", "-lc"])
        }
        _ => {
            base::fatalf("-buildmode=%s not supported for gccgo", buildmode)
        }
    }
    when buildmode is {
        "exe" | "c-shared" => {
            if cxx {
                ldflags = ldflags.appending("-lstdc++")
            }
            if objc {
                ldflags = ldflags.appending("-lobjc")
            }
            if fortran {
                let mutable fc = cfg::getenv("FC")
                if fc == "" {
                    fc = "gfortran"
                }
                if strings::contains(fc, "gfortran") {
                    ldflags = ldflags.appending("-lgfortran")
                }
            }
        }
    }
    {
        let err = sh.run(".", desc, nil, tools.linker(), "-o", out, ldflags, forced_gccgoflags, root.package.internal.gccgoflags)
        if err != nil {
            return err
        }
    }
    when buildmode is {
        "c-archive" => {
            {
                let err = sh.run(".", desc, nil, tools.ar(), ar_args, "rc", real_out, out)
                if err != nil {
                    return err
                }
            }
        }
    }
    return nil
}

function (tools: GccgoToolchain).ld(b: &Builder, root: &Action, target_path: string, importcfg: string, mainpkg: string) -> Error {
    return tools.link(b, root, target_path, importcfg, root.deps, ld_buildmode, root.package.package_public.import_path)
}

function (tools: GccgoToolchain).ld_shared(b: &Builder, root: &Action, toplevelactions: [&Action], target_path: string, importcfg: string, allactions: [&Action]) -> Error {
    return tools.link(b, root, target_path, importcfg, allactions, "shared", target_path)
}

function (tools: GccgoToolchain).cc(mutable b: &Builder, a: &Action, ofile: string, mutable cfile: string) -> Error {
    let p = a.package
    let inc = filepath::join(cfg::goroot, "pkg", "include")
    cfile = mk_abs(p.package_public.dir, cfile)
    let mutable defs = ["-D", "GOOS_" + cfg::goos, "-D", "GOARCH_" + cfg::goarch]
    defs = defs.extend(b.gcc_arch_args())
    {
        let pkgpath = tools.gccgo_clean_pkgpath(b, p)
        if pkgpath != "" {
            defs = defs.appending_all(["-D", "GOPKGPATH=\"" + pkgpath + "\""])
        }
    }
    let compiler = env_list("CC", cfg::default_cc(cfg::goos, cfg::goarch))
    if b.gcc_supports_flag(compiler, "-fsplit-stack") {
        defs = defs.appending("-fsplit-stack")
    }
    defs = tools.maybe_pic(defs)
    if b.gcc_supports_flag(compiler, "-ffile-prefix-map=a=b") {
        defs = defs.appending("-ffile-prefix-map=" + base::cwd() + "=.")
        defs = defs.appending("-ffile-prefix-map=" + b.work_dir + "=/tmp/go-build")
    } else if b.gcc_supports_flag(compiler, "-fdebug-prefix-map=a=b") {
        defs = defs.appending("-fdebug-prefix-map=" + b.work_dir + "=/tmp/go-build")
    }
    if b.gcc_supports_flag(compiler, "-gno-record-gcc-switches") {
        defs = defs.appending("-gno-record-gcc-switches")
    }
    return b.shell(a).run(p.package_public.dir, p.package_public.import_path, nil, compiler, "-Wall", "-g", "-I", a.objdir, "-I", inc, "-o", ofile, defs, "-c", cfile)
}

// GccgoToolchain.maybe_pic adds -fPIC to the list of arguments if needed.
function (tools: GccgoToolchain).maybe_pic(mutable args: [string]) -> [string] {
    when cfg::build_buildmode is {
        "c-shared" | "shared" | "plugin" => {
            args = args.appending("-fPIC")
        }
    }
    return args
}

function gccgo_pkgpath(mutable p: &load::Package) -> string {
    if p.internal.build.is_command() and not p.internal.force_library {
        return ""
    }
    return p.package_public.import_path
}

let mutable gccgo_to_symbol_func_once: sync::Once

let mutable gccgo_to_symbol_func: (string) -> string

function (tools: GccgoToolchain).gccgo_clean_pkgpath(b: &Builder, p: &load::Package) -> string {
    gccgo_to_symbol_func_once.do(function() {
        let mutable tmpdir = b.work_dir
        if cfg::build_n {
            tmpdir = os::temp_dir()
        }
        let (fn, err) = pkgpath::to_symbol_func(tools.compiler(), tmpdir)
        if err != nil {
            fmt::fprintf(os::stderr, "cmd/go: %v\n", err)
            base::set_exit_status(2)
            base::exit()
        }
        gccgo_to_symbol_func = fn
    })
    return gccgo_to_symbol_func(gccgo_pkgpath(p))
}

let mutable gccgo_supports_cgo_incomplete_once: sync::Once

let mutable gccgo_supports_cgo_incomplete: boolean

const GCCGO_SUPPORTS_CGO_INCOMPLETE_CODE = "\npackage p\n\nimport \"runtime/cgo\"\n\ntype I cgo.Incomplete\n"

// GccgoToolchain.supports_cgo_incomplete reports whether the gccgo/GoLLVM compiler
// being used supports cgo.Incomplete, which was added in GCC 13.
// This takes an Action only for output reporting purposes.
// The result value is unrelated to the Action.
function (tools: GccgoToolchain).supports_cgo_incomplete(mutable b: &Builder, a: &Action) -> boolean {
    gccgo_supports_cgo_incomplete_once.do(function() {
        let mutable sh = b.shell(a)
        let fail = function(err: Error) {
            fmt::fprintf(os::stderr, "cmd/go: %v\n", err)
            base::set_exit_status(2)
            base::exit()
        }
        let mutable tmpdir = b.work_dir
        if cfg::build_n {
            tmpdir = os::temp_dir()
        }
        let (mutable f, mutable err) = os::create_temp(tmpdir, "*_gccgo_cgoincomplete.go")
        if err != nil {
            fail(err)
        }
        let fn = f.name()
        f.close()
        defer os::remove(fn)
        {
            let err = os::write_file(fn, GCCGO_SUPPORTS_CGO_INCOMPLETE_CODE as [byte], 0o644)
            if err != nil {
                fail(err)
            }
        }
        let on = strings::trim_suffix(fn, ".go") + ".o"
        if cfg::build_n or cfg::build_x {
            sh.show_cmd(tmpdir, "%s -c -o %s %s || true", tools.compiler(), on, fn)
        }
        let mutable cmd = exec::command(tools.compiler(), "-c", "-o", on, fn)
        cmd.dir = tmpdir
        let mutable buf = bytes::Buffer {}
        cmd.stdout = &buf
        cmd.stderr = &buf
        err = cmd.run()
        gccgo_supports_cgo_incomplete = err == nil
        if cfg::build_n or cfg::build_x {
            let desc = sh.fmt_cmd(tmpdir, "%s -c -o %s %s", tools.compiler(), on, fn)
            sh.report_cmd(desc, tmpdir, buf.bytes(), nil)
        }
    })
    return gccgo_supports_cgo_incomplete
}
