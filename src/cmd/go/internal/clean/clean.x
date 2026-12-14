// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package clean implements the “go clean” command.

// Translated from go1.27.5 src/cmd/go/internal/clean/clean.go
module clean

import context
import errors
import fmt
import io
import io.fs
import os
import path.filepath
import runtime
import strconv
import strings
import time
import cmd.go.internal.base
import cmd.go.internal.cache
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.lockedfile
import cmd.go.internal.modfetch
import cmd.go.internal.modload
import cmd.go.internal.str
import cmd.go.internal.work

export let mutable cmd_clean = &base::Command { usage_line: "go clean [-i] [-r] [-cache] [-testcache] [-modcache] [-fuzzcache] [build flags] [packages]", short: "remove object files and cached files", long: "\nClean removes object files from package source directories.\nThe go command builds most objects in a temporary directory,\nso go clean is mainly concerned with object files left by other\ntools or by manual invocations of go build.\n\nIf a package argument is given or the -i or -r flag is set,\nclean removes the following files from each of the\nsource directories corresponding to the import paths:\n\n\t_obj/            old object directory, left from Makefiles\n\t_test/           old test directory, left from Makefiles\n\t_testmain.go     old gotest file, left from Makefiles\n\ttest.out         old test log, left from Makefiles\n\tbuild.out        old test log, left from Makefiles\n\t*.[568ao]        object files, left from Makefiles\n\n\tDIR(.exe)        from go build\n\tDIR.test(.exe)   from go test -c\n\tMAINFILE(.exe)   from go build MAINFILE.go\n\t*.so             from SWIG\n\nIn the list, DIR represents the final path element of the\ndirectory, and MAINFILE is the base name of any Go source\nfile in the directory that is not included when building\nthe package.\n\nThe -i flag causes clean to remove the corresponding installed\narchive or binary (what 'go install' would create).\n\nThe -n flag causes clean to print the remove commands it would execute,\nbut not run them.\n\nThe -r flag causes clean to be applied recursively to all the\ndependencies of the packages named by the import paths.\n\nThe -x flag causes clean to print remove commands as it executes them.\n\nThe -cache flag causes clean to remove the entire go build cache.\n\nThe -testcache flag causes clean to expire all test results in the\ngo build cache.\n\nThe -modcache flag causes clean to remove the entire module\ndownload cache, including unpacked source code of versioned\ndependencies.\n\nThe -fuzzcache flag causes clean to remove files stored in the Go build\ncache for fuzz testing. The fuzzing engine caches files that expand\ncode coverage, so removing them may make fuzzing less effective until\nnew inputs are found that provide the same coverage. These files are\ndistinct from those stored in testdata directory; clean does not remove\nthose files.\n\nFor more about build flags, see 'go help build'.\n\nFor more about specifying packages, see 'go help packages'.\n\t" }

let mutable clean_i: boolean = false

let mutable clean_r: boolean = false

let mutable clean_cache: boolean = false

let mutable clean_fuzzcache: boolean = false

let mutable clean_modcache: boolean = false

let mutable clean_testcache: boolean = false

function init() {
    cmd_clean.run = run_clean
    cmd_clean.flag.bool_var(&clean_i, "i", false, "")
    cmd_clean.flag.bool_var(&clean_r, "r", false, "")
    cmd_clean.flag.bool_var(&clean_cache, "cache", false, "")
    cmd_clean.flag.bool_var(&clean_fuzzcache, "fuzzcache", false, "")
    cmd_clean.flag.bool_var(&clean_modcache, "modcache", false, "")
    cmd_clean.flag.bool_var(&clean_testcache, "testcache", false, "")
    work::add_build_flags(cmd_clean, work::OMIT_BUILD_ONLY_FLAGS)
}

function run_clean(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.init_workfile()
    if args.length() > 0 {
        let mutable cache_flag = ""
        when {
            clean_cache => {
                cache_flag = "-cache"
            }
            clean_testcache => {
                cache_flag = "-testcache"
            }
            clean_fuzzcache => {
                cache_flag = "-fuzzcache"
            }
            clean_modcache => {
                cache_flag = "-modcache"
            }
        }
        if cache_flag != "" {
            base::fatalf("go: clean %s cannot be used with package arguments", cache_flag)
        }
    }
    let mutable clean_pkg = args.length() > 0 or clean_i or clean_r
    if (not module_loader.enabled() or module_loader.has_mod_root()) and not clean_cache and not clean_modcache and not clean_testcache and not clean_fuzzcache {
        clean_pkg = true
    }
    if clean_pkg {
        for pkg in load::packages_and_errors(module_loader, ctx, load::PackageOpts {}, args) {
            clean(pkg)
        }
    }
    let mutable sh = work::new_shell("", &load::TextPrinter { writer: os::stdout })
    if clean_cache {
        let (dir, _, err) = cache::default_dir()
        if err != nil {
            base::fatal(err)
        }
        if dir != "off" {
            let (subdirs, _) = filepath::glob(filepath::join(str::quote_glob(dir), "[0-9a-f][0-9a-f]"))
            let mutable printed_errors = false
            if subdirs.length() > 0 {
                {
                    let err = sh.remove_all(subdirs...)
                    if err != nil and not printed_errors {
                        printed_errors = true
                        base::error(err)
                    }
                }
            }
            let log_file = filepath::join(dir, "log.txt")
            {
                let err = sh.remove_all(log_file)
                if err != nil and not printed_errors {
                    printed_errors = true
                    base::error(err)
                }
            }
        }
    }
    if clean_testcache and not clean_cache {
        let (dir, _, err) = cache::default_dir()
        if err != nil {
            base::fatal(err)
        }
        if dir != "off" {
            let (mutable f, mutable err) = lockedfile::edit(filepath::join(dir, "testexpire.txt"))
            if err == nil {
                let now = time::now().unix_nano()
                let (buf, _) = io::read_all(f)
                let (prev, _) = strconv::parse_int(strings::trim_space(buf as string), 10, 64)
                if now > prev {
                    {
                        err = f.os_file.file.truncate(0)
                        if err == nil {
                            {
                                (_, err) = f.os_file.file.seek(0, 0)
                                if err == nil {
                                    (_, err) = fmt::fprintf(f, "%d\n", now)
                                }
                            }
                        }
                    }
                }
                {
                    let close_err = f.close()
                    if err == nil {
                        err = close_err
                    }
                }
            }
            if err != nil {
                {
                    let (_, stat_err) = os::stat(dir)
                    if not os::is_not_exist(stat_err) {
                        base::error(err)
                    }
                }
            }
        }
    }
    if clean_modcache {
        if cfg::gomodcache == "" {
            base::fatalf("go: cannot clean -modcache without a module cache")
        }
        if cfg::build_n or cfg::build_x {
            sh.show_cmd("", "rm -rf %s", cfg::gomodcache)
        }
        if not cfg::build_n {
            {
                let err = modfetch::remove_all(cfg::gomodcache)
                if err != nil {
                    base::error(err)
                    if runtime::GOOS == "openbsd" and errors::is(err, fs::err_exist) {
                        log_files_in_gomodcache()
                    }
                }
            }
        }
    }
    if clean_fuzzcache {
        let fuzz_dir = cache::default().fuzz_dir()
        {
            let err = sh.remove_all(fuzz_dir)
            if err != nil {
                base::error(err)
            }
        }
    }
}

// log_files_in_gomodcache reports the file names and modes for the files in GOMODCACHE using base.Error.
function log_files_in_gomodcache() {
    let mutable found: [string] = nil
    let werr = filepath::walk_dir(cfg::gomodcache, function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
        if err != nil {
            return err
        }
        let mutable mode: string = ""
        let mutable info: fs::FileInfo = nil
        (info, err) = d.info()
        if err == nil {
            mode = info.mode().string()
        } else {
            mode = fmt::sprintf("<err: %s>", info.mode())
        }
        found = found.appending(fmt::sprintf("%s (mode: %s)", path, mode))
        return nil
    })
    if werr != nil {
        base::errorf("walking files in GOMODCACHE (for debugging go.dev/issue/68087): %v", werr)
    }
    base::errorf("files in GOMODCACHE (for debugging go.dev/issue/68087):\n%s", strings::join(found, "\n"))
}

let mutable cleaned = ({&load::Package: boolean})::new()

let clean_file = { "_testmain.go": true, "test.out": true, "build.out": true, "a.out": true }

let clean_ext = { ".5": true, ".6": true, ".8": true, ".a": true, ".o": true, ".so": true }

function clean(mutable p: &load::Package) {
    if cleaned[p] {
        return
    }
    cleaned[p] = true
    if p.package_public.dir == "" {
        base::errorf("%v", p.package_public.error)
        return
    }
    let (dirs, err) = os::read_dir(p.package_public.dir)
    if err != nil {
        base::errorf("go: %s: %v", p.package_public.dir, err)
        return
    }
    let sh = work::new_shell("", &load::TextPrinter { writer: os::stdout })
    let mutable package_file = ({string: boolean})::new()
    if p.package_public.name != "main" {
        let keep = function(list: [string]) {
            for f in list {
                package_file[f] = true
            }
        }
        keep(p.package_public.go_files)
        keep(p.package_public.cgo_files)
        keep(p.package_public.test_go_files)
        keep(p.package_public.x_test_go_files)
    }
    let (_, elem) = filepath::split(p.package_public.dir)
    let mutable to_remove = ({string: boolean})::new()
    if p.package_public.name == "main" {
        to_remove[elem] = true
        to_remove[elem + ".exe"] = true
        to_remove[p.default_exec_name()] = true
        to_remove[p.default_exec_name() + ".exe"] = true
    }
    to_remove[elem + ".test"] = true
    to_remove[elem + ".test.exe"] = true
    to_remove[p.default_exec_name() + ".test"] = true
    to_remove[p.default_exec_name() + ".test.exe"] = true
    for dir in dirs {
        let name = dir.name()
        if package_file[name] {
            continue
        }
        if dir.is_dir() {
            continue
        }
        {
            let (base, found) = strings::cut_suffix(name, "_test.go")
            if found {
                to_remove[base + ".test"] = true
                to_remove[base + ".test.exe"] = true
            }
        }
        {
            let (base, found) = strings::cut_suffix(name, ".go")
            if found {
                to_remove[base] = true
                to_remove[base + ".exe"] = true
            }
        }
    }
    for dir in dirs {
        let name = dir.name()
        if dir.is_dir() {
            continue
        }
        if clean_file[name] or clean_ext[filepath::ext(name)] or to_remove[name] {
            remove_file(sh, filepath::join(p.package_public.dir, name))
        }
    }
    if clean_i and p.package_public.target != "" {
        remove_file(sh, p.package_public.target)
    }
    if clean_r {
        for p1 in p.internal.imports {
            clean(p1)
        }
    }
}

// remove_file tries to remove file f, if error other than file doesn't exist
// occurs, it will report the error.
function remove_file(mutable sh: &work::Shell, f: string) {
    if cfg::build_n or cfg::build_x {
        sh.show_cmd("", "rm -f %s", f)
    }
    if cfg::build_n {
        return
    }
    let err = os::remove(f)
    if err == nil or os::is_not_exist(err) {
        return
    }
    if runtime::GOOS == "windows" {
        {
            let (_, err2) = os::stat(f + "~")
            if err2 == nil {
                os::remove(f + "~")
            }
        }
        {
            let err2 = os::rename(f, f + "~")
            if err2 == nil {
                os::remove(f + "~")
                return
            }
        }
    }
    base::error(err)
}
