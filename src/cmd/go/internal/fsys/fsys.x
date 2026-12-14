// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fsys implements a virtual file system that the go command
// uses to read source file trees. The virtual file system redirects some
// OS file paths to other OS file paths, according to an overlay file.
// Editors can use this overlay support to invoke the go command on
// temporary files that have been edited but not yet saved into their
// final locations.

// Translated from go1.27.5 src/cmd/go/internal/fsys/fsys.go
module fsys

import cmd.go.internal.str
import encoding.json
import errors
import fmt
import internal.godebug
import io
import io.fs
import iter
import log
import maps
import os
import path as pathpkg
import path.filepath
import runtime.debug
import slices
import strings
import sync
import time

// trace emits a trace event for the operation and file path to the trace log,
// but only when $GODEBUG contains gofsystrace=1.
// The traces are appended to the file named by the $GODEBUG setting gofsystracelog, or else standard error.
// For debugging, if the $GODEBUG setting gofsystracestack is non-empty, then trace events for paths
// matching that glob pattern (using path.Match) will be followed by a full stack trace.
export function trace(op: string, path: string) {
    if not do_trace {
        return
    }
    trace_mu.lock()
    defer trace_mu.unlock()
    fmt::fprintf(trace_file, "%d gofsystrace %s %s\n", os::getpid(), op, path)
    {
        let pattern = gofsystracestack.value()
        if pattern != "" {
            {
                let (match, _) = pathpkg::match(pattern, path)
                if match {
                    trace_file.write(debug::stack())
                }
            }
        }
    }
}

let mutable do_trace: boolean = false

let mutable trace_file: &os::File = nil

let mutable trace_mu = sync::Mutex {}

let mutable gofsystrace = godebug::new("#gofsystrace")

let mutable gofsystracelog = godebug::new("#gofsystracelog")

let mutable gofsystracestack = godebug::new("#gofsystracestack")

function init() {
    if gofsystrace.value() != "1" {
        return
    }
    do_trace = true
    {
        let f = gofsystracelog.value()
        if f != "" {
            let mutable err: Error = nil
            (trace_file, err) = os::open_file(f, os::O_WRONLY | os::O_APPEND | os::O_CREATE, 0o666)
            if err != nil {
                log::fatal(err)
            }
        } else {
            trace_file = os::stderr
        }
    }
}

// overlay_file is the -overlay flag value.
// It names a file containing the JSON for an overlayJSON struct.
export let mutable overlay_file: string = ""

// OverlayJSON is the format for the -overlay file.
struct OverlayJSON {
    export replace: {string: string},
}

// overlay is a list of replacements to be applied, sorted by cmp of the from field.
// cmp sorts the filepath.Separator less than any other byte so that x is always
// just before any children x/a, x/b, and so on, before x.go. (This would not
// be the case with byte-wise sorting, which would produce x, x.go, x/a.)
// The sorting lets us find the relevant overlay entry quickly even if it is for a
// parent of the path being searched.
let mutable overlay: [Replace] = nil

// A replace represents a single replaced path.
struct Replace {
    from: string,
    to: string,
}

let mutable binds: [Replace] = nil

// bind makes the virtual file system use dir as if it were mounted at mtpt,
// like Plan 9's “bind” or Linux's “mount --bind”, or like os.Symlink
// but without the symbolic link.
// For now, the behavior of using Bind on multiple overlapping
// mountpoints (for example Bind("x", "/a") and Bind("y", "/a/b"))
// is undefined.
export function bind(dir: string, mtpt: string) {
    if dir == "" or mtpt == "" {
        panic("Bind of empty directory")
    }
    binds = binds.appending(Replace { from: abs(mtpt), to: abs(dir) })
}

// cwd returns the current directory, caching it on first use.
let cwd = sync::once_value(cwd_once)

function cwd_once() -> string {
    let (wd, err) = os::getwd()
    if err != nil {
        log::fatalf("cannot determine current directory: %v", err)
    }
    return wd
}

// abs returns the absolute form of path, for looking up in the overlay map.
// For the most part, this is filepath.Abs and filepath.Clean,
// except that Windows requires special handling, as always.
function abs(path: string) -> string {
    if path == "" {
        return ""
    }
    if filepath::is_abs(path) {
        return filepath::clean(path)
    }
    let dir = cwd()
    {
        let vol = filepath::volume_name(dir)
        if vol != "" and (path[0] == '\\' or path[0] == '/') {
            return filepath::join(vol, path)
        }
    }
    return filepath::join(dir, path)
}

function searchcmp(r: Replace, t: string) -> integer {
    return cmp(r.from, t)
}

// Info is a summary of the known information about a path
// being looked up in the virtual file system.
struct Info {
    abs: string,
    deleted: boolean,
    replaced: boolean,
    dir: boolean,
    file: boolean,
    actual: string,
}

// stat_inner returns info about the path in the virtual file system.
function stat_inner(mutable path: string) -> Info {
    let mutable apath = abs(path)
    if path == "" {
        return Info { abs: apath, actual: path }
    }
    let mutable replaced = false
    for r in binds {
        if str::has_file_path_prefix(apath, r.from) {
            apath = r.to + apath[r.from.length()..]
            path = apath
            replaced = true
            break
        }
        if str::has_file_path_prefix(r.from, apath) {
            return Info { abs: apath, replaced: true, dir: true, actual: path }
        }
    }
    let (i, ok) = slices::binary_search_func(overlay, apath, searchcmp)
    if ok {
        let r = overlay[i]
        if r.to == "" {
            return Info { abs: apath, deleted: true }
        }
        if strings::has_suffix(r.to, filepath::SEPARATOR as string) {
            return Info { abs: apath, replaced: true, dir: true, actual: path }
        }
        return Info { abs: apath, replaced: true, file: true, actual: r.to }
    }
    if i < overlay.length() and str::has_file_path_prefix(overlay[i].from, apath) {
        return Info { abs: apath, replaced: true, dir: true, actual: path }
    }
    if i > 0 and str::has_file_path_prefix(apath, overlay[i - 1].from) {
        let r = overlay[i - 1]
        if strings::has_suffix(r.to, filepath::SEPARATOR as string) {
            let p = r.to + apath[r.from.length() + 1..]
            return Info { abs: apath, replaced: true, actual: p }
        }
        return Info { abs: apath, deleted: true }
    }
    return Info { abs: apath, replaced: replaced, actual: path }
}

// Info.children returns a sequence of (name, info)
// for all the children of the directory i
// implied by the overlay.
function (i: &Info).children() -> iter::Seq2<string, Info> {
    return function(yield: (string, Info) -> boolean) {
        let mutable dirs: [string] = nil
        for m in binds {
            if str::has_file_path_prefix(m.from, i.abs) and m.from != i.abs {
                let mutable name = m.from[i.abs.length() + 1..]
                {
                    let i = strings::index_byte(name, filepath::SEPARATOR)
                    if i >= 0 {
                        name = name[..<i]
                    }
                }
                dirs = dirs.appending(name)
            }
        }
        if dirs.length() > 1 {
            slices::sort(dirs)
            str::uniq(&dirs)
        }
        let mutable target = i.abs + (filepath::SEPARATOR as string) + "\x00"
        loop {
            let (mutable j, _) = slices::binary_search_func(overlay, target, function(r: Replace, t: string) -> integer {
                return cmp(r.from, t)
            })
            label 'loop:
            while j < overlay.length() and overlay[j].to == "" and str::has_file_path_prefix(overlay[j].from, i.abs) and strings::contains(overlay[j].from[i.abs.length() + 1..], filepath::SEPARATOR as string) {
                j += 1
            }
            if j >= overlay.length() {
                break
            }
            let r = overlay[j]
            if not str::has_file_path_prefix(r.from, i.abs) {
                break
            }
            let mutable name = r.from[i.abs.length() + 1..]
            let mutable actual = r.to
            let mutable dir = false
            {
                let j = strings::index_byte(name, filepath::SEPARATOR)
                if j >= 0 {
                    name = name[..<j]
                    dir = true
                    actual = ""
                }
            }
            let deleted = not dir and r.to == ""
            let ci = Info {
                abs: filepath::join(i.abs, name),
                deleted: deleted,
                replaced: not deleted,
                dir: dir or strings::has_suffix(r.to, filepath::SEPARATOR as string),
                actual: actual,
            }
            while dirs.length() > 0 and dirs[0] < name {
                if not yield(dirs[0], Info { abs: filepath::join(i.abs, dirs[0]), replaced: true, dir: true }) {
                    return
                }
                dirs = dirs[1..]
            }
            if dirs.length() > 0 and dirs[0] == name {
                dirs = dirs[1..]
            }
            if not yield(name, ci) {
                return
            }
            target = ci.abs + "\x00"
            if j + 1 < overlay.length() and cmp(overlay[j + 1].from, target) >= 0 {
                j += 1
                jump 'loop
            }
        }
        for dir in dirs {
            if not yield(dir, Info { abs: filepath::join(i.abs, dir), replaced: true, dir: true }) {
                return
            }
        }
    }
}

// init initializes the overlay, if one is being used.
export function init() -> Error {
    if overlay != nil {
        return nil
    }
    if overlay_file == "" {
        return nil
    }
    trace("ReadFile", overlay_file)
    let (b, err) = os::read_file(overlay_file)
    if err != nil {
        return fmt::errorf("reading overlay: %v", err)
    }
    return init_from_json(b)
}

function init_from_json(js: [byte]) -> Error {
    let mutable ojs = OverlayJSON {}
    {
        let err = json::unmarshal(js, &ojs)
        if err != nil {
            return fmt::errorf("parsing overlay JSON: %v", err)
        }
    }
    let mutable seen = ({string: string})::new()
    let mutable list: [Replace] = nil
    for from in slices::sorted(maps::keys(ojs.replace)) {
        if from == "" {
            return fmt::errorf("empty string key in overlay map")
        }
        let afrom = abs(from)
        {
            let (old, ok) = seen[afrom]
            if ok {
                return fmt::errorf("duplicate paths %s and %s in overlay map", old, from)
            }
        }
        seen[afrom] = from
        list = list.appending(Replace { from: afrom, to: abs(ojs.replace[from]) })
    }
    slices::sort_func(list, function(x: Replace, y: Replace) -> integer {
        return cmp(x.from, y.from)
    })
    for (i, r) in list {
        if r.to == "" {
            continue
        }
        let prefix = r.from + (filepath::SEPARATOR as string)
        for next in list[i + 1..] {
            if not strings::has_prefix(next.from, prefix) {
                break
            }
            if next.to != "" {
                return fmt::errorf("inconsistent files %s and %s in overlay map", r.from, next.from)
            }
        }
    }
    overlay = list
    return nil
}

// is_dir returns true if path is a directory on disk or in the
// overlay.
export function is_dir(path: string) -> (boolean, Error) {
    trace("IsDir", path)
    {
        let info = stat_inner(path)
        when {
            info.dir => {
                return (true, nil)
            }
            info.deleted | info.replaced => {
                return (false, nil)
            }
        }
    }
    let (info, err) = os::stat(path)
    if err != nil {
        return (false, err)
    }
    return (info.is_dir(), nil)
}

// err_not_dir is used to communicate from ReadDir to IsGoDir
// that the argument is not a directory, so that IsGoDir doesn't
// return an error.
let err_not_dir = errors::new("not a directory")

// os_read_dir is like os.ReadDir corrects the error to be errNotDir
// if the problem is that name exists but is not a directory.
function os_read_dir(name: string) -> ([fs::DirEntry], Error) {
    let (dirs, err) = os::read_dir(name)
    if err != nil and not os::is_not_exist(err) {
        {
            let (info, err) = os::stat(name)
            if err == nil and not info.is_dir() {
                return (nil, &fs::PathError { op: "ReadDir", path: name, err: err_not_dir })
            }
        }
    }
    return (dirs, err)
}

// read_dir reads the named directory in the virtual file system.
export function read_dir(name: string) -> ([fs::DirEntry], Error) {
    trace("ReadDir", name)
    let mutable info = stat_inner(name)
    if info.deleted {
        return (nil, &fs::PathError { op: "read", path: name, err: fs::err_not_exist })
    }
    if not info.replaced {
        return os_read_dir(name)
    }
    if info.file {
        return (nil, &fs::PathError { op: "read", path: name, err: err_not_dir })
    }
    let (mutable dirs, err) = os_read_dir(info.actual)
    if err != nil and not os::is_not_exist(err) and not errors::is(err, err_not_dir) {
        return (nil, err)
    }
    let dir_err = err
    let mutable all = ({string: fs::DirEntry})::new()
    for d in dirs {
        all[d.name()] = d
    }
    for (cname, cinfo) in info.children() {
        if cinfo.dir {
            all[cname] = fs::file_info_to_dir_entry(cname as FakeDir)
            continue
        }
        if cinfo.deleted {
            all.remove(cname)
            continue
        }
        let (cinfo, err) = os::stat(cinfo.actual)
        if err != nil {
            all[cname] = fs::file_info_to_dir_entry(cname as MissingFile)
            continue
        }
        if cinfo.is_dir() {
            return (nil, &fs::PathError { op: "read", path: name, err: fmt::errorf("overlay maps child %s to directory", cname) })
        }
        all[cname] = fs::file_info_to_dir_entry(FakeFile { name_field: cname, real: cinfo })
    }
    dirs = dirs[..<0]
    for d in all.values() {
        dirs = dirs.appending(d)
    }
    slices::sort_func(dirs, function(x: fs::DirEntry, y: fs::DirEntry) -> integer {
        return strings::compare(x.name(), y.name())
    })
    if dirs.length() == 0 {
        return (nil, dir_err)
    }
    return (dirs, nil)
}

// actual returns the actual file system path for the named file.
// It returns the empty string if name has been deleted in the virtual file system.
export function actual(name: string) -> string {
    let info = stat_inner(name)
    if info.deleted {
        return ""
    }
    if info.dir or info.replaced {
        return info.actual
    }
    return name
}

// replaced reports whether the named file has been modified
// in the virtual file system compared to the OS file system.
export function replaced(name: string) -> boolean {
    let info = stat_inner(name)
    return info.deleted or (info.replaced and not info.dir)
}

// dir_contains_replacement reports whether the named directory is affected by a replacement,
// either because a parent directory has been replaced, it has been replaced, or a file or
// directory under it has been replaced.
// It is meant to be used to detect cases where GOMODCACHE has been replaced. That replacement
// is not supported (GOMODCACHE is meant to be immutable) and the caller will use the
// information to return an error.
export function dir_contains_replacement(name: string) -> (string, boolean) {
    let apath = abs(name)
    let (i, ok) = slices::binary_search_func(overlay, apath, searchcmp)
    if ok {
        return (overlay[i].from, true)
    }
    if i < overlay.length() and str::has_file_path_prefix(overlay[i].from, apath) {
        return (overlay[i].from, true)
    }
    if i > 0 and str::has_file_path_prefix(apath, overlay[i - 1].from) {
        return (overlay[i - 1].from, true)
    }
    return ("", false)
}

// open opens the named file in the virtual file system.
// It must be an ordinary file, not a directory.
export function open(mutable name: string) -> (&os::File, Error) {
    trace("Open", name)
    let bad = function(msg: string) -> (&os::File, Error) {
        return (nil, &fs::PathError { op: "Open", path: name, err: errors::new(msg) })
    }
    let info = stat_inner(name)
    if info.deleted {
        return bad("deleted in overlay")
    }
    if info.dir {
        return bad("cannot open directory in overlay")
    }
    if info.replaced {
        name = info.actual
    }
    return os::open(name)
}

// read_file reads the named file from the virtual file system
// and returns the contents.
export function read_file(name: string) -> ([byte], Error) {
    let (mutable f, err) = open(name)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return io::read_all(f)
}

// is_go_dir reports whether the named directory in the virtual file system
// is a directory containing one or more Go source files.
export function is_go_dir(name: string) -> (boolean, Error) {
    trace("IsGoDir", name)
    let (fis, err) = read_dir(name)
    if os::is_not_exist(err) or errors::is(err, err_not_dir) {
        return (false, nil)
    }
    if err != nil {
        return (false, err)
    }
    let mutable first_err: Error = nil
    for d in fis {
        if d.is_dir() or (not strings::has_suffix(d.name(), ".go") and not strings::has_suffix(d.name(), ".x")) {
            continue
        }
        if d.type().is_regular() {
            return (true, nil)
        }
        {
            let actual = actual(filepath::join(name, d.name()))
            if actual != "" {
                let (fi, err) = os::stat(actual)
                if err == nil and fi.mode().is_regular() {
                    return (true, nil)
                }
                if err != nil and first_err == nil {
                    first_err = err
                }
            }
        }
    }
    return (false, first_err)
}

// lstat returns a FileInfo describing the named file in the virtual file system.
// It does not follow symbolic links
export function lstat(name: string) -> (fs::FileInfo, Error) {
    trace("Lstat", name)
    return overlay_stat("lstat", name, os::lstat)
}

// stat returns a FileInfo describing the named file in the virtual file system.
// It follows symbolic links.
export function stat(name: string) -> (fs::FileInfo, Error) {
    trace("Stat", name)
    return overlay_stat("stat", name, os::stat)
}

// overlay_stat implements lstat or Stat (depending on whether os.Lstat or os.Stat is passed in).
function overlay_stat(op: string, path: string, os_stat: (string) -> (fs::FileInfo, Error)) -> (fs::FileInfo, Error) {
    let info = stat_inner(path)
    if info.deleted {
        return (nil, &fs::PathError { op: op, path: path, err: fs::err_not_exist })
    }
    if info.dir {
        return (filepath::base(path) as FakeDir, nil)
    }
    if info.replaced {
        let (ainfo, err) = os::stat(info.actual)
        if err != nil {
            return (nil, err)
        }
        if ainfo.is_dir() {
            return (nil, &fs::PathError { op: op, path: path, err: fmt::errorf("overlay maps to directory") })
        }
        return (FakeFile { name_field: filepath::base(path), real: ainfo }, nil)
    }
    return os_stat(path)
}

// FakeFile provides an fs.FileInfo implementation for an overlaid file,
// so that the file has the name of the overlaid file, but takes all
// other characteristics of the replacement file.
struct FakeFile {
    name_field: string,
    real: fs::FileInfo,
}

export function (f: FakeFile).name() -> string {
    return f.name_field
}

export function (f: FakeFile).size() -> int64 {
    return f.real.size()
}

export function (f: FakeFile).mode() -> fs::FileMode {
    return f.real.mode()
}

export function (f: FakeFile).mod_time() -> time::Time {
    return f.real.mod_time()
}

export function (f: FakeFile).is_dir() -> boolean {
    return f.real.is_dir()
}

export function (f: FakeFile).sys() -> any {
    return f.real.sys()
}

export function (f: FakeFile).string() -> string {
    return fs::format_file_info(f)
}

// MissingFile provides an fs.FileInfo for an overlaid file where the
// destination file in the overlay doesn't exist. It returns zero values
// for the fileInfo methods other than Name, set to the file's name, and Mode
// set to ModeIrregular.
type MissingFile = string

export function (f: MissingFile).name() -> string {
    return f as string
}

export function (f: MissingFile).size() -> int64 {
    return 0
}

export function (f: MissingFile).mode() -> fs::FileMode {
    return fs::MODE_IRREGULAR
}

export function (f: MissingFile).mod_time() -> time::Time {
    return time::unix(0, 0)
}

export function (f: MissingFile).is_dir() -> boolean {
    return false
}

export function (f: MissingFile).sys() -> any {
    return nil
}

export function (f: MissingFile).string() -> string {
    return fs::format_file_info(f)
}

// FakeDir provides an fs.FileInfo implementation for directories that are
// implicitly created by overlaid files. Each directory in the
// path of an overlaid file is considered to exist in the overlay filesystem.
type FakeDir = string

export function (f: FakeDir).name() -> string {
    return f as string
}

export function (f: FakeDir).size() -> int64 {
    return 0
}

export function (f: FakeDir).mode() -> fs::FileMode {
    return fs::MODE_DIR | 0o500
}

export function (f: FakeDir).mod_time() -> time::Time {
    return time::unix(0, 0)
}

export function (f: FakeDir).is_dir() -> boolean {
    return true
}

export function (f: FakeDir).sys() -> any {
    return nil
}

export function (f: FakeDir).string() -> string {
    return fs::format_file_info(f)
}

function cmp(x: string, y: string) -> integer {
    {
        let mutable i = 0
        while i < x.length() and i < y.length() {
            let mutable xi = x[i] as integer
            let mutable yi = y[i] as integer
            if xi == filepath::SEPARATOR {
                xi = -1
            }
            if yi == filepath::SEPARATOR {
                yi = -1
            }
            if xi != yi {
                return xi - yi
            }
            i += 1
        }
    }
    return x.length() - y.length()
}
