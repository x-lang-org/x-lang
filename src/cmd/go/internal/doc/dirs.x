// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/doc/dirs.go
module doc

import bytes
import fmt
import log
import os
import os.exec
import path.filepath
import regexp
import strings
import sync
import cmd.go.internal.cfg
import cmd.go.internal.modload
import "golang.org/x/mod/semver"

// A Dir describes a directory holding code by specifying
// the expected import path and the file system directory.
export struct Dir {
    import_path: string,
    dir: string,
    in_module: boolean,
}

// Dirs is a structure for scanning the directory tree.
// Its Next method returns the next Go source directory it finds.
// Although it can be used to scan the tree multiple times, it
// only walks the tree once, caching the data it finds.
export struct Dirs {
    scan: Channel<Dir>,
    hist: [Dir],
    offset: integer,
}

let mutable dirs = Dirs {}

// dirs_init starts the scanning of package directories in GOROOT and GOPATH. Any
// extra paths passed to it are included in the channel.
function dirs_init(extra: [Dir]...) {
    dirs.hist = ([Dir])::with_capacity(1000)
    dirs.hist = dirs.hist.extend(extra)
    dirs.scan = Channel<Dir>::new()
    concurrently { dirs.walk(code_roots()) }
}

// go_cmd returns the "go" command path corresponding to cfg.GOROOT.
function go_cmd() -> string {
    if cfg::goroot == "" {
        return "go"
    }
    return filepath::join(cfg::goroot, "bin", "go")
}

// Dirs.reset puts the scan back at the beginning.
export function (mutable d: &Dirs).reset() {
    d.offset = 0
}

// Dirs.next returns the next directory in the scan. The boolean
// is false when the scan is done.
export function (mutable d: &Dirs).next() -> (Dir, boolean) {
    if d.offset < d.hist.length() {
        let dir = d.hist[d.offset]
        d.offset += 1
        return (dir, true)
    }
    let (dir, ok) = d.scan.receive()
    if not ok {
        return (Dir {}, false)
    }
    d.hist = d.hist.appending(dir)
    d.offset += 1
    return (dir, ok)
}

// Dirs.walk walks the trees in GOROOT and GOPATH.
function (mutable d: &Dirs).walk(roots: [Dir]) {
    for root in roots {
        d.bfs_walk_root(root)
    }
    d.scan.close()
}

// Dirs.bfs_walk_root walks a single directory hierarchy in breadth-first lexical order.
// Each Go source directory it finds is delivered on d.scan.
function (d: &Dirs).bfs_walk_root(mutable root: Dir) {
    root.dir = filepath::clean(root.dir)
    let mutable this = []
    let mutable next = [root.dir]
    while next.length() > 0 {
        (this, next) = (next, this[0..<0])
        for dir in this {
            let (mutable fd, mutable err) = os::open(dir)
            if err != nil {
                log::print(err)
                continue
            }
            let mutable entries: [os::FileInfo] = nil
            (entries, err) = fd.readdir(0)
            fd.close()
            if err != nil {
                log::print(err)
                continue
            }
            let mutable has_go_files = false
            for entry in entries {
                let name = entry.name()
                if not entry.is_dir() {
                    if not has_go_files and strings::has_suffix(name, ".go") {
                        has_go_files = true
                    }
                    continue
                }
                if name[0] == '.' or name[0] == '_' or name == "testdata" {
                    continue
                }
                if root.in_module {
                    if name == "vendor" {
                        continue
                    }
                    {
                        let (fi, err) = os::stat(filepath::join(dir, name, "go.mod"))
                        if err == nil and not fi.is_dir() {
                            continue
                        }
                    }
                }
                next = next.appending(filepath::join(dir, name))
            }
            if has_go_files {
                let mutable import_path = root.import_path
                if dir.length() > root.dir.length() {
                    if import_path != "" {
                        import_path += "/"
                    }
                    import_path += filepath::to_slash(dir[root.dir.length() + 1..])
                }
                d.scan.send(Dir { import_path: import_path, dir: dir, in_module: root.in_module })
            }
        }
    }
}

let test_gopath = false

// code_roots returns the code roots to search for packages.
// In GOPATH mode this is GOROOT/src and GOPATH/src, with empty import paths.
// In module mode, this is each module root, with an import path set to its module path.
function code_roots() -> [Dir] {
    code_roots_cache.once.do(function() {
        code_roots_cache.roots = find_code_roots()
    })
    return code_roots_cache.roots
}

let mutable code_roots_cache = struct { once: sync::Once, roots: [Dir] } {}

let mutable using_modules: boolean = false

function find_code_roots() -> [Dir] {
    let mutable list: [Dir] = nil
    if not test_gopath {
        {
            let mutable state = modload::new_loader()
            if state.will_be_enabled() {
                using_modules = state.has_mod_root()
                if cfg::goroot != "" {
                    list = list.appending_all([Dir { dir: filepath::join(cfg::goroot, "src"), in_module: using_modules }, Dir { import_path: "cmd", dir: filepath::join(cfg::goroot, "src", "cmd"), in_module: using_modules }])
                }
                if not using_modules {
                    return list
                }
            }
        }
    }
    if not using_modules {
        if cfg::goroot != "" {
            list = list.appending(Dir { dir: filepath::join(cfg::goroot, "src") })
        }
        for root in split_gopath() {
            list = list.appending(Dir { dir: filepath::join(root, "src") })
        }
        return list
    }
    let (main_mod, vendor_enabled, err) = vendor_enabled()
    if err != nil {
        return list
    }
    if vendor_enabled {
        list = [Dir { dir: filepath::join(main_mod.dir, "vendor"), in_module: false }].extend(list)
        if main_mod.path != "std" {
            list = list.appending(Dir { import_path: main_mod.path, dir: main_mod.dir, in_module: true })
        }
        return list
    }
    let mutable cmd = exec::command(go_cmd(), "list", "-m", "-f={{.Path}}\t{{.Dir}}", "all")
    cmd.stderr = os::stderr
    let (out, _) = cmd.output()
    for line in strings::split_seq(out as string, "\n") {
        let (path, dir, _) = strings::cut(line, "\t")
        if dir != "" {
            list = list.appending(Dir { import_path: path, dir: dir, in_module: true })
        }
    }
    return list
}

struct ModuleJSON {
    export path: string,
    export dir: string,
    export go_version: string,
}

let mutable mod_flag_regexp = regexp::must_compile("-mod[ =](\\w+)")

// vendor_enabled indicates if vendoring is enabled.
// Inspired by setDefaultBuildMod in modload/init.go
function vendor_enabled() -> (&ModuleJSON, boolean, Error) {
    let (main_mod, go114, err) = get_main_module_and114()
    if err != nil {
        return (nil, false, err)
    }
    let (stdout, _) = exec::command(go_cmd(), "env", "GOFLAGS").output()
    let goflags = bytes::trim_space(stdout) as string
    let matches = mod_flag_regexp.find_string_submatch(goflags)
    let mutable mod_flag: string = ""
    if matches.length() != 0 {
        mod_flag = matches[1]
    }
    if mod_flag != "" {
        return (main_mod, mod_flag == "vendor", nil)
    }
    if main_mod == nil or not go114 {
        return (main_mod, false, nil)
    }
    {
        let (fi, err) = os::stat(filepath::join(main_mod.dir, "vendor"))
        if err == nil and fi.is_dir() {
            if main_mod.go_version != "" and semver::compare("v" + main_mod.go_version, "v1.14") >= 0 {
                return (main_mod, true, nil)
            }
        }
    }
    return (main_mod, false, nil)
}

// get_main_module_and114 gets the main module's information and whether the
// go command in use is 1.14+. This is the information needed to figure out
// if vendoring should be enabled.
function get_main_module_and114() -> (&ModuleJSON, boolean, Error) {
    const FORMAT = "{{.Path}}\n{{.Dir}}\n{{.GoVersion}}\n{{range context.ReleaseTags}}{{if eq . \"go1.14\"}}{{.}}{{end}}{{end}}\n"
    let mutable cmd = exec::command(go_cmd(), "list", "-m", "-f", FORMAT)
    cmd.stderr = os::stderr
    let (stdout, err) = cmd.output()
    if err != nil {
        return (nil, false, nil)
    }
    let lines = strings::split(stdout as string, "\n")
    if lines.length() < 5 {
        return (nil, false, fmt::errorf("unexpected stdout: %q", stdout))
    }
    let mod = &ModuleJSON { path: lines[0], dir: lines[1], go_version: lines[2] }
    return (mod, lines[3] == "go1.14", nil)
}
