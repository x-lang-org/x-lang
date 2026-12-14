// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/os_test.go
module os_test

import bytes
import errors
import flag
import fmt
import internal.testenv
import io
import io.fs
import log
import os as .
import os.exec
import path.filepath
import runtime
import runtime.debug
import slices
import strconv
import strings
import sync
import syscall
import testing
import testing.fstest
import time

export function test_main(mutable m: &testing::M) {
    if getenv("GO_OS_TEST_DRAIN_STDIN") == "1" {
        stdout.close()
        io::copy(io::discard, stdin)
        exit(0)
    }
    log::set_flags(log::LSTD_FLAGS | log::LSHORTFILE)
    exit(m.run())
}

let dot = [
    "dir_unix.go", "env.go", "error.go", "file.go", "os_test.go", "types.go", "stat_darwin.go",
    "stat_linux.go"
]

struct SysDir {
    name: string,
    files: [string],
}

let sysdir = function() -> &SysDir {
    when runtime::GOOS is {
        "android" => {
            return &SysDir { name: "/system/lib", files: ["libmedia.so", "libpowermanager.so"] }
        }
        "ios" => {
            let (mutable wd, err) = syscall::getwd()
            if err != nil {
                wd = err.error()
            }
            let sd = &SysDir { name: filepath::join(wd, "..", ".."), files: ["ResourceRules.plist", "Info.plist"] }
            let mutable found = true
            for f in sd.files {
                let path = filepath::join(sd.name, f)
                {
                    let (_, err) = stat(path)
                    if err != nil {
                        found = false
                        break
                    }
                }
            }
            if found {
                return sd
            }
        }
        "windows" => {
            return &SysDir { name: getenv("SystemRoot") + "\\system32\\drivers\\etc", files: ["networks", "protocol", "services"] }
        }
        "plan9" => {
            return &SysDir { name: "/lib/ndb", files: ["common", "local"] }
        }
        "wasip1" => {
            return &SysDir { name: runtime::goroot(), files: ["go.env", "LICENSE", "CONTRIBUTING.md"] }
        }
    }
    return &SysDir { name: "/etc", files: ["group", "hosts", "passwd"] }
}()

function size(name: string, mutable t: &testing::T) -> int64 {
    let (mutable file, mutable err) = open(name)
    if err != nil {
        t.common.fatal("open failed:", err)
    }
    defer function() {
        {
            let err = file.close()
            if err != nil {
                t.common.error(err)
            }
        }
    }()
    let mutable n: int64 = 0
    (n, err) = io::copy(io::discard, file)
    if err != nil {
        t.common.fatal(err)
    }
    return n
}

function equal(name1: string, name2: string) -> boolean {
    let mutable r: boolean = false
    when runtime::GOOS is {
        "windows" => {
            r = strings::equal_fold(name1, name2)
        }
        _ => {
            r = name1 == name2
        }
    }
    return r
}

function new_file(mutable t: &testing::T) -> &File {
    let mutable f: &File = nil
    t.common.helper()
    let mutable err: Error = nil
    (f, err) = create_temp("", "_Go_" + t.common.name())
    if err != nil {
        t.common.fatal(err)
    }
    t.common.cleanup(function() {
        {
            let err = f.close()
            if err != nil and not errors::is(err, err_closed) {
                t.common.fatal(err)
            }
        }
        {
            let err = remove(f.name())
            if err != nil {
                t.common.fatal(err)
            }
        }
    })
    return f
}

let sfdir = sysdir.name

let sfname = sysdir.files[0]

export function test_stat(mutable t: &testing::T) {
    t.parallel()
    let path = sfdir + "/" + sfname
    let (dir, err) = stat(path)
    if err != nil {
        t.common.fatal("stat failed:", err)
    }
    if not equal(sfname, dir.name()) {
        t.common.error("name should be ", sfname, "; is", dir.name())
    }
    let filesize = size(path, t)
    if dir.size() != filesize {
        t.common.error("size should be", filesize, "; is", dir.size())
    }
}

export function test_stat_error(mutable t: &testing::T) {
    t.chdir(t.common.temp_dir())
    let path = "no-such-file"
    let (mutable fi, mutable err) = stat(path)
    if err == nil {
        t.common.fatal("got nil, want error")
    }
    if fi != nil {
        t.common.errorf("got %v, want nil", fi)
    }
    {
        let (perr, ok) = try_as<&PathError>(err)
        if not ok {
            t.common.errorf("got %T, want %T", err, perr)
        }
    }
    testenv::must_have_symlink(t)
    let link = "symlink"
    err = symlink(path, link)
    if err != nil {
        t.common.fatal(err)
    }
    (fi, err) = stat(link)
    if err == nil {
        t.common.fatal("got nil, want error")
    }
    if fi != nil {
        t.common.errorf("got %v, want nil", fi)
    }
    {
        let (perr, ok) = try_as<&PathError>(err)
        if not ok {
            t.common.errorf("got %T, want %T", err, perr)
        }
    }
}

export function test_stat_symlink_loop(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.chdir(t.common.temp_dir())
    let mutable err = symlink("x", "y")
    if err != nil {
        t.common.fatal(err)
    }
    defer remove("y")
    err = symlink("y", "x")
    if err != nil {
        t.common.fatal(err)
    }
    defer remove("x")
    (_, err) = stat("x")
    {
        let (_, ok) = try_as<&fs::PathError>(err)
        if not ok {
            t.common.errorf("expected *PathError, got %T: %v\n", err, err)
        }
    }
}

export function test_fstat(mutable t: &testing::T) {
    t.parallel()
    let path = sfdir + "/" + sfname
    let (mutable file, err1) = open(path)
    if err1 != nil {
        t.common.fatal("open failed:", err1)
    }
    defer file.close()
    let (dir, err2) = file.stat()
    if err2 != nil {
        t.common.fatal("fstat failed:", err2)
    }
    if not equal(sfname, dir.name()) {
        t.common.error("name should be ", sfname, "; is", dir.name())
    }
    let filesize = size(path, t)
    if dir.size() != filesize {
        t.common.error("size should be", filesize, "; is", dir.size())
    }
}

export function test_lstat(mutable t: &testing::T) {
    t.parallel()
    let path = sfdir + "/" + sfname
    let (dir, err) = lstat(path)
    if err != nil {
        t.common.fatal("lstat failed:", err)
    }
    if not equal(sfname, dir.name()) {
        t.common.error("name should be ", sfname, "; is", dir.name())
    }
    if dir.mode() & MODE_SYMLINK == 0 {
        let filesize = size(path, t)
        if dir.size() != filesize {
            t.common.error("size should be", filesize, "; is", dir.size())
        }
    }
}

// Read with length 0 should not return EOF.
export function test_read0(mutable t: &testing::T) {
    t.parallel()
    let path = sfdir + "/" + sfname
    let (mutable f, mutable err) = open(path)
    if err != nil {
        t.common.fatal("open failed:", err)
    }
    defer f.close()
    let mutable b = ([byte])::with_length(0)
    let mutable n: integer = 0
    (n, err) = f.read(b)
    if n != 0 or err != nil {
        t.common.errorf("Read(0) = %d, %v, want 0, nil", n, err)
    }
    b = ([byte])::with_length(100)
    (n, err) = f.read(b)
    if n <= 0 or err != nil {
        t.common.errorf("Read(100) = %d, %v, want >0, nil", n, err)
    }
}

// Reading a closed file should return ErrClosed error
export function test_read_closed(mutable t: &testing::T) {
    t.parallel()
    let path = sfdir + "/" + sfname
    let (mutable file, mutable err) = open(path)
    if err != nil {
        t.common.fatal("open failed:", err)
    }
    file.close()
    let b = ([byte])::with_length(100)
    (_, err) = file.read(b)
    let (e, ok) = try_as<&PathError>(err)
    if not ok or e.err != err_closed {
        t.common.fatalf("Read: got %T(%v), want %T(%v)", err, err, e, err_closed)
    }
}

function test_readdirnames(dir: string, contents: [string]) -> (&testing::T) -> unit {
    return function(mutable t: &testing::T) {
        t.parallel()
        let (mutable file, err) = open(dir)
        if err != nil {
            t.common.fatalf("open %q failed: %v", dir, err)
        }
        defer file.close()
        let (s, err2) = file.readdirnames(-1)
        if err2 != nil {
            t.common.fatalf("Readdirnames %q failed: %v", dir, err2)
        }
        for m in contents {
            let mutable found = false
            for n in s {
                if n == "." or n == ".." {
                    t.common.errorf("got %q in directory", n)
                }
                if not equal(m, n) {
                    continue
                }
                if found {
                    t.common.error("present twice:", m)
                }
                found = true
            }
            if not found {
                t.common.error("could not find", m)
            }
        }
        if s == nil {
            t.common.error("Readdirnames returned nil instead of empty slice")
        }
    }
}

function test_readdir(dir: string, contents: [string]) -> (&testing::T) -> unit {
    return function(mutable t: &testing::T) {
        t.parallel()
        let (mutable file, err) = open(dir)
        if err != nil {
            t.common.fatalf("open %q failed: %v", dir, err)
        }
        defer file.close()
        let (s, err2) = file.readdir(-1)
        if err2 != nil {
            t.common.fatalf("Readdir %q failed: %v", dir, err2)
        }
        for m in contents {
            let mutable found = false
            for n in s {
                if n.name() == "." or n.name() == ".." {
                    t.common.errorf("got %q in directory", n.name())
                }
                if not equal(m, n.name()) {
                    continue
                }
                if found {
                    t.common.error("present twice:", m)
                }
                found = true
            }
            if not found {
                t.common.error("could not find", m)
            }
        }
        if s == nil {
            t.common.error("Readdir returned nil instead of empty slice")
        }
    }
}

function test_read_dir_inner(dir: string, contents: [string]) -> (&testing::T) -> unit {
    return function(mutable t: &testing::T) {
        t.parallel()
        let (mutable file, err) = open(dir)
        if err != nil {
            t.common.fatalf("open %q failed: %v", dir, err)
        }
        defer file.close()
        let (s, err2) = file.read_dir(-1)
        if err2 != nil {
            t.common.fatalf("ReadDir %q failed: %v", dir, err2)
        }
        for m in contents {
            let mutable found = false
            for n in s {
                if n.name() == "." or n.name() == ".." {
                    t.common.errorf("got %q in directory", n)
                }
                if not equal(m, n.name()) {
                    continue
                }
                if found {
                    t.common.error("present twice:", m)
                }
                found = true
                let (lstat, mutable err) = lstat(dir + "/" + m)
                if err != nil {
                    t.common.fatal(err)
                }
                if n.is_dir() != lstat.is_dir() {
                    t.common.errorf("%s: IsDir=%v, want %v", m, n.is_dir(), lstat.is_dir())
                }
                if n.type() != lstat.mode().type() {
                    t.common.errorf("%s: IsDir=%v, want %v", m, n.type(), lstat.mode().type())
                }
                let mutable info: fs::FileInfo = nil
                (info, err) = n.info()
                if err != nil {
                    t.common.errorf("%s: Info: %v", m, err)
                    continue
                }
                if not same_file(info, lstat) {
                    t.common.errorf("%s: Info: SameFile(info, lstat) = false", m)
                }
            }
            if not found {
                t.common.error("could not find", m)
            }
        }
        if s == nil {
            t.common.error("ReadDir returned nil instead of empty slice")
        }
    }
}

export function test_file_readdirnames(mutable t: &testing::T) {
    t.parallel()
    t.run(".", test_readdirnames(".", dot))
    t.run("sysdir", test_readdirnames(sysdir.name, sysdir.files))
    t.run("TempDir", test_readdirnames(t.common.temp_dir(), nil))
}

export function test_file_readdir(mutable t: &testing::T) {
    t.parallel()
    t.run(".", test_readdir(".", dot))
    t.run("sysdir", test_readdir(sysdir.name, sysdir.files))
    t.run("TempDir", test_readdir(t.common.temp_dir(), nil))
}

export function test_file_read_dir(mutable t: &testing::T) {
    t.parallel()
    t.run(".", test_read_dir_inner(".", dot))
    t.run("sysdir", test_read_dir_inner(sysdir.name, sysdir.files))
    t.run("TempDir", test_read_dir_inner(t.common.temp_dir(), nil))
}

function benchmark_readdirname_inner(path: string, mutable b: &testing::B) {
    let mutable nentries: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            let (mutable f, mutable err) = open(path)
            if err != nil {
                b.common.fatalf("open %q failed: %v", path, err)
            }
            let mutable ns: [string] = nil
            (ns, err) = f.readdirnames(-1)
            f.close()
            if err != nil {
                b.common.fatalf("readdirnames %q failed: %v", path, err)
            }
            nentries = ns.length()
            i += 1
        }
    }
    b.common.logf("benchmarkReaddirname %q: %d entries", path, nentries)
}

function benchmark_readdir_inner(path: string, mutable b: &testing::B) {
    let mutable nentries: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            let (mutable f, mutable err) = open(path)
            if err != nil {
                b.common.fatalf("open %q failed: %v", path, err)
            }
            let mutable fs: [os::FileInfo] = nil
            (fs, err) = f.readdir(-1)
            f.close()
            if err != nil {
                b.common.fatalf("readdir %q failed: %v", path, err)
            }
            nentries = fs.length()
            i += 1
        }
    }
    b.common.logf("benchmarkReaddir %q: %d entries", path, nentries)
}

function benchmark_read_dir_inner(path: string, mutable b: &testing::B) {
    let mutable nentries: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            let (mutable f, mutable err) = open(path)
            if err != nil {
                b.common.fatalf("open %q failed: %v", path, err)
            }
            let mutable fs: [os::DirEntry] = nil
            (fs, err) = f.read_dir(-1)
            f.close()
            if err != nil {
                b.common.fatalf("readdir %q failed: %v", path, err)
            }
            nentries = fs.length()
            i += 1
        }
    }
    b.common.logf("benchmarkReadDir %q: %d entries", path, nentries)
}

export function benchmark_readdirname(b: &testing::B) {
    benchmark_readdirname_inner(".", b)
}

export function benchmark_readdir(b: &testing::B) {
    benchmark_readdir_inner(".", b)
}

export function benchmark_read_dir(b: &testing::B) {
    benchmark_read_dir_inner(".", b)
}

function benchmark_stat(mutable b: &testing::B, path: string) {
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (_, err) = stat(path)
            if err != nil {
                b.common.fatalf("Stat(%q) failed: %v", path, err)
            }
            i += 1
        }
    }
}

function benchmark_lstat(mutable b: &testing::B, path: string) {
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (_, err) = lstat(path)
            if err != nil {
                b.common.fatalf("Lstat(%q) failed: %v", path, err)
            }
            i += 1
        }
    }
}

export function benchmark_stat_dot(b: &testing::B) {
    benchmark_stat(b, ".")
}

export function benchmark_stat_file(b: &testing::B) {
    benchmark_stat(b, filepath::join(runtime::goroot(), "src/os/os_test.go"))
}

export function benchmark_stat_dir(b: &testing::B) {
    benchmark_stat(b, filepath::join(runtime::goroot(), "src/os"))
}

export function benchmark_lstat_dot(b: &testing::B) {
    benchmark_lstat(b, ".")
}

export function benchmark_lstat_file(b: &testing::B) {
    benchmark_lstat(b, filepath::join(runtime::goroot(), "src/os/os_test.go"))
}

export function benchmark_lstat_dir(b: &testing::B) {
    benchmark_lstat(b, filepath::join(runtime::goroot(), "src/os"))
}

// Read the directory one entry at a time.
function small_readdirnames(mutable file: &File, length: integer, mutable t: &testing::T) -> [string] {
    let mutable names = ([string])::with_length(length)
    let mutable count = 0
    loop {
        let (d, err) = file.readdirnames(1)
        if err == io::eof {
            break
        }
        if err != nil {
            t.common.fatalf("readdirnames %q failed: %v", file.name(), err)
        }
        if d.length() == 0 {
            t.common.fatalf("readdirnames %q returned empty slice and no error", file.name())
        }
        names[count] = d[0]
        count += 1
    }
    return names[0..<count]
}

// Check that reading a directory one entry at a time gives the same result
// as reading it all at once.
export function test_readdirnames_one_at_a_time(mutable t: &testing::T) {
    t.parallel()
    let mutable dir = "/usr/bin"
    when runtime::GOOS is {
        "android" => {
            dir = "/system/bin"
        }
        "ios" | "wasip1" => {
            let (wd, err) = getwd()
            if err != nil {
                t.common.fatal(err)
            }
            dir = wd
        }
        "plan9" => {
            dir = "/bin"
        }
        "windows" => {
            dir = getenv("SystemRoot") + "\\system32"
        }
    }
    let (mutable file, err) = open(dir)
    if err != nil {
        t.common.fatalf("open %q failed: %v", dir, err)
    }
    defer file.close()
    let (all, err1) = file.readdirnames(-1)
    if err1 != nil {
        t.common.fatalf("readdirnames %q failed: %v", dir, err1)
    }
    let (mutable file1, err2) = open(dir)
    if err2 != nil {
        t.common.fatalf("open %q failed: %v", dir, err2)
    }
    defer file1.close()
    let small = small_readdirnames(file1, all.length() + 100, t)
    if small.length() < all.length() {
        t.common.fatalf("len(small) is %d, less than %d", small.length(), all.length())
    }
    for (i, n) in all {
        if small[i] != n {
            t.common.errorf("small read %q mismatch: %v", small[i], n)
        }
    }
}

export function test_readdir_n_values(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("test.short; skipping")
    }
    t.parallel()
    let dir = t.common.temp_dir()
    {
        let mutable i = 1
        while i <= 105 {
            let (mutable f, err) = create(filepath::join(dir, fmt::sprintf("%d", i)))
            if err != nil {
                t.common.fatalf("Create: %v", err)
            }
            f.write(strings::repeat("X", i) as [byte])
            f.close()
            i += 1
        }
    }
    let mutable d: &File = nil
    let open_dir = function() {
        let mutable err: Error = nil
        (d, err) = open(dir)
        if err != nil {
            t.common.fatalf("Open directory: %v", err)
        }
    }
    let readdir_expect = function(n: integer, want: integer, want_err: Error) {
        t.common.helper()
        let (fi, err) = d.readdir(n)
        if err != want_err {
            t.common.fatalf("Readdir of %d got error %v, want %v", n, err, want_err)
        }
        {
            let g = fi.length()
            let e = want
            if g != e {
                t.common.errorf("Readdir of %d got %d files, want %d", n, g, e)
            }
        }
    }
    let read_dir_expect = function(n: integer, want: integer, want_err: Error) {
        t.common.helper()
        let (de, err) = d.read_dir(n)
        if err != want_err {
            t.common.fatalf("ReadDir of %d got error %v, want %v", n, err, want_err)
        }
        {
            let g = de.length()
            let e = want
            if g != e {
                t.common.errorf("ReadDir of %d got %d files, want %d", n, g, e)
            }
        }
    }
    let readdirnames_expect = function(n: integer, want: integer, want_err: Error) {
        t.common.helper()
        let (fi, err) = d.readdirnames(n)
        if err != want_err {
            t.common.fatalf("Readdirnames of %d got error %v, want %v", n, err, want_err)
        }
        {
            let g = fi.length()
            let e = want
            if g != e {
                t.common.errorf("Readdirnames of %d got %d files, want %d", n, g, e)
            }
        }
    }
    for fn in [readdir_expect, readdirnames_expect, read_dir_expect] {
        open_dir()
        fn(0, 105, nil)
        fn(0, 0, nil)
        d.close()
        open_dir()
        fn(-1, 105, nil)
        fn(-2, 0, nil)
        fn(0, 0, nil)
        d.close()
        open_dir()
        fn(1, 1, nil)
        fn(2, 2, nil)
        fn(105, 102, nil)
        fn(3, 0, io::eof)
        d.close()
    }
}

function touch(mutable t: &testing::T, name: string) {
    let (mutable f, err) = create(name)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = f.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_readdir_stat_failures(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.common.skipf("skipping test on %v", runtime::GOOS)
        }
    }
    let mutable xerr: Error = nil
    set_stat_hook(t, function(f: &File, path: string) -> (FileInfo, Error) {
        if xerr != nil and strings::has_suffix(path, "x") {
            return (nil, xerr)
        }
        return (nil, nil)
    })
    let dir = t.common.temp_dir()
    touch(t, filepath::join(dir, "good1"))
    touch(t, filepath::join(dir, "x"))
    touch(t, filepath::join(dir, "good2"))
    let read_dir = function() -> ([FileInfo], Error) {
        let (mutable d, err) = open(dir)
        if err != nil {
            t.common.fatal(err)
        }
        defer d.close()
        return d.readdir(-1)
    }
    let must_read_dir = function(test_name: string) -> [FileInfo] {
        let (fis, err) = read_dir()
        if err != nil {
            t.common.fatalf("%s: Readdir: %v", test_name, err)
        }
        return fis
    }
    let names = function(fis: [FileInfo]) -> [string] {
        let mutable s = ([string])::with_length(fis.length())
        for (i, fi) in fis {
            s[i] = fi.name()
        }
        slices::sort(s)
        return s
    }
    {
        let got = names(must_read_dir("initial readdir"))
        let want = ["good1", "good2", "x"]
        if not slices::equal(got, want) {
            t.common.errorf("initial readdir got %q; want %q", got, want)
        }
    }
    xerr = err_not_exist
    {
        let got = names(must_read_dir("with x disappearing"))
        let want = ["good1", "good2"]
        if not slices::equal(got, want) {
            t.common.errorf("with x disappearing, got %q; want %q", got, want)
        }
    }
    xerr = errors::new("some real error")
    {
        let (_, err) = read_dir()
        if err != xerr {
            t.common.errorf("with a non-ErrNotExist error, got error %v; want %v", err, xerr)
        }
    }
}

// Readdir on a regular file should fail.
export function test_readdir_of_file(mutable t: &testing::T) {
    t.parallel()
    let (mutable f, mutable err) = create_temp(t.common.temp_dir(), "_Go_ReaddirOfFile")
    if err != nil {
        t.common.fatal(err)
    }
    f.write("foo" as [byte])
    f.close()
    let mutable reg: &os::File = nil
    (reg, err) = open(f.name())
    if err != nil {
        t.common.fatal(err)
    }
    defer reg.close()
    let mutable names: [string] = nil
    (names, err) = reg.readdirnames(-1)
    if err == nil {
        t.common.error("Readdirnames succeeded; want non-nil error")
    }
    {
        let (pe, ok) = errors::as_type<&PathError>(err)
        if not ok or pe.path != f.name() {
            t.common.errorf("Readdirnames returned %q; want a PathError with path %q", err, f.name())
        }
    }
    if names.length() > 0 {
        t.common.errorf("unexpected dir names in regular file: %q", names)
    }
}

export function test_hard_link(t: &testing::T) {
    test_maybe_rooted(t, test_hard_link_inner)
}

function test_hard_link_inner(mutable t: &testing::T, root: &Root) {
    testenv::must_have_link(t)
    let mutable create = create
    let mutable link = link
    let mutable stat = stat
    let mutable op = "link"
    if root != nil {
        create = root.create
        link = root.link
        stat = root.stat
        op = "linkat"
    }
    let from = "hardlinktestfrom"
    let to = "hardlinktestto"
    let (mutable file, mutable err) = create(to)
    if err != nil {
        t.common.fatalf("open %q failed: %v", to, err)
    }
    {
        err = file.close()
        if err != nil {
            t.common.errorf("close %q failed: %v", to, err)
        }
    }
    err = link(to, from)
    if err != nil {
        t.common.fatalf("link %q, %q failed: %v", to, from, err)
    }
    let none = "hardlinktestnone"
    err = link(none, none)
    {
        let (mutable lerr, ok) = try_as<&LinkError>(err)
        if not ok or lerr.error() == "" {
            t.common.errorf("link %q, %q failed to return a valid error", none, none)
        }
    }
    let mutable tostat: os::FileInfo = nil
    (tostat, err) = stat(to)
    if err != nil {
        t.common.fatalf("stat %q failed: %v", to, err)
    }
    let mutable fromstat: os::FileInfo = nil
    (fromstat, err) = stat(from)
    if err != nil {
        t.common.fatalf("stat %q failed: %v", from, err)
    }
    if not same_file(tostat, fromstat) {
        t.common.errorf("link %q, %q did not create hard link", to, from)
    }
    err = link(to, from)
    when err is {
        &LinkError as err => {
            if err.op != op {
                t.common.errorf("Link(%q, %q) err.Op = %q; want %q", to, from, err.op, op)
            }
            if err.old != to {
                t.common.errorf("Link(%q, %q) err.Old = %q; want %q", to, from, err.old, to)
            }
            if err.new != from {
                t.common.errorf("Link(%q, %q) err.New = %q; want %q", to, from, err.new, from)
            }
            if not is_exist(err.err) {
                t.common.errorf("Link(%q, %q) err.Err = %q; want %q", to, from, err.err, "file exists error")
            }
        }
        nil => {
            t.common.errorf("link %q, %q: expected error, got nil", from, to)
        }
        _ => {
            t.common.errorf("link %q, %q: expected %T, got %T %v", from, to, &LinkError {}, err, err)
        }
    }
}

export function test_symlink(t: &testing::T) {
    test_maybe_rooted(t, test_symlink_inner)
}

function test_symlink_inner(mutable t: &testing::T, root: &Root) {
    testenv::must_have_symlink(t)
    let mutable create = create
    let mutable open = open
    let mutable symlink = symlink
    let mutable stat = stat
    let mutable lstat = lstat
    let mutable readlink = readlink
    if root != nil {
        create = root.create
        open = root.open
        symlink = root.symlink
        stat = root.stat
        lstat = root.lstat
        readlink = root.readlink
    }
    let from = "symlinktestfrom"
    let to = "symlinktestto"
    let (mutable file, mutable err) = create(to)
    if err != nil {
        t.common.fatalf("Create(%q) failed: %v", to, err)
    }
    {
        err = file.close()
        if err != nil {
            t.common.errorf("Close(%q) failed: %v", to, err)
        }
    }
    err = symlink(to, from)
    if err != nil {
        t.common.fatalf("Symlink(%q, %q) failed: %v", to, from, err)
    }
    let mutable tostat: os::FileInfo = nil
    (tostat, err) = lstat(to)
    if err != nil {
        t.common.fatalf("Lstat(%q) failed: %v", to, err)
    }
    if tostat.mode() & MODE_SYMLINK != 0 {
        t.common.fatalf("Lstat(%q).Mode()&ModeSymlink = %v, want 0", to, tostat.mode() & MODE_SYMLINK)
    }
    let mutable fromstat: os::FileInfo = nil
    (fromstat, err) = stat(from)
    if err != nil {
        t.common.fatalf("Stat(%q) failed: %v", from, err)
    }
    if not same_file(tostat, fromstat) {
        t.common.errorf("Symlink(%q, %q) did not create symlink", to, from)
    }
    (fromstat, err) = lstat(from)
    if err != nil {
        t.common.fatalf("Lstat(%q) failed: %v", from, err)
    }
    if fromstat.mode() & MODE_SYMLINK == 0 {
        t.common.fatalf("Lstat(%q).Mode()&ModeSymlink = 0, want %v", from, MODE_SYMLINK)
    }
    (fromstat, err) = stat(from)
    if err != nil {
        t.common.fatalf("Stat(%q) failed: %v", from, err)
    }
    if fromstat.name() != from {
        t.common.errorf("Stat(%q).Name() = %q, want %q", from, fromstat.name(), from)
    }
    if fromstat.mode() & MODE_SYMLINK != 0 {
        t.common.fatalf("Stat(%q).Mode()&ModeSymlink = %v, want 0", from, fromstat.mode() & MODE_SYMLINK)
    }
    let mutable s: string = ""
    (s, err) = readlink(from)
    if err != nil {
        t.common.fatalf("Readlink(%q) failed: %v", from, err)
    }
    if s != to {
        t.common.fatalf("Readlink(%q) = %q, want %q", from, s, to)
    }
    (file, err) = open(from)
    if err != nil {
        t.common.fatalf("Open(%q) failed: %v", from, err)
    }
    file.close()
}

export function test_long_symlink(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.chdir(t.common.temp_dir())
    let mutable s = "0123456789abcdef"
    s = s + s + s + s + s + s + s + s + s + s + s + s + s + s + s
    let from = "longsymlinktestfrom"
    let mutable err = symlink(s, from)
    if err != nil {
        t.common.fatalf("symlink %q, %q failed: %v", s, from, err)
    }
    let mutable r: string = ""
    (r, err) = readlink(from)
    if err != nil {
        t.common.fatalf("readlink %q failed: %v", from, err)
    }
    if r != s {
        t.common.fatalf("after symlink %q != %q", r, s)
    }
}

export function test_rename(mutable t: &testing::T) {
    t.chdir(t.common.temp_dir())
    let from = "renamefrom"
    let to = "renameto"
    let (mutable file, mutable err) = create(from)
    if err != nil {
        t.common.fatalf("open %q failed: %v", from, err)
    }
    {
        err = file.close()
        if err != nil {
            t.common.errorf("close %q failed: %v", from, err)
        }
    }
    err = rename(from, to)
    if err != nil {
        t.common.fatalf("rename %q, %q failed: %v", to, from, err)
    }
    (_, err) = stat(to)
    if err != nil {
        t.common.errorf("stat %q failed: %v", to, err)
    }
}

export function test_rename_overwrite_dest(mutable t: &testing::T) {
    t.chdir(t.common.temp_dir())
    let from = "renamefrom"
    let to = "renameto"
    let to_data = "to" as [byte]
    let from_data = "from" as [byte]
    let mutable err = write_file(to, to_data, 0o777)
    if err != nil {
        t.common.fatalf("write file %q failed: %v", to, err)
    }
    err = write_file(from, from_data, 0o777)
    if err != nil {
        t.common.fatalf("write file %q failed: %v", from, err)
    }
    err = rename(from, to)
    if err != nil {
        t.common.fatalf("rename %q, %q failed: %v", to, from, err)
    }
    (_, err) = stat(from)
    if err == nil {
        t.common.errorf("from file %q still exists", from)
    }
    if err != nil and not is_not_exist(err) {
        t.common.fatalf("stat from: %v", err)
    }
    let mutable to_fi: os::FileInfo = nil
    (to_fi, err) = stat(to)
    if err != nil {
        t.common.fatalf("stat %q failed: %v", to, err)
    }
    if to_fi.size() != from_data.length() as int64 {
        t.common.errorf("\"to\" size = %d; want %d (old \"from\" size)", to_fi.size(), from_data.length())
    }
}

export function test_rename_failed(mutable t: &testing::T) {
    t.chdir(t.common.temp_dir())
    let from = "renamefrom"
    let to = "renameto"
    let err = rename(from, to)
    when err is {
        &LinkError as err => {
            if err.op != "rename" {
                t.common.errorf("rename %q, %q: err.Op: want %q, got %q", from, to, "rename", err.op)
            }
            if err.old != from {
                t.common.errorf("rename %q, %q: err.Old: want %q, got %q", from, to, from, err.old)
            }
            if err.new != to {
                t.common.errorf("rename %q, %q: err.New: want %q, got %q", from, to, to, err.new)
            }
        }
        nil => {
            t.common.errorf("rename %q, %q: expected error, got nil", from, to)
        }
        _ => {
            t.common.errorf("rename %q, %q: expected %T, got %T %v", from, to, &LinkError {}, err, err)
        }
    }
}

export function test_rename_not_existing(mutable t: &testing::T) {
    t.chdir(t.common.temp_dir())
    let from = "doesnt-exist"
    let to = "dest"
    mkdir(to, 0o777)
    {
        let err = rename(from, to)
        if not is_not_exist(err) {
            t.common.errorf("Rename(%q, %q) = %v; want an IsNotExist error", from, to, err)
        }
    }
}

export function test_rename_to_dir_failed(mutable t: &testing::T) {
    t.chdir(t.common.temp_dir())
    let from = "renamefrom"
    let to = "renameto"
    mkdir(from, 0o777)
    mkdir(to, 0o777)
    let err = rename(from, to)
    when err is {
        &LinkError as err => {
            if err.op != "rename" {
                t.common.errorf("rename %q, %q: err.Op: want %q, got %q", from, to, "rename", err.op)
            }
            if err.old != from {
                t.common.errorf("rename %q, %q: err.Old: want %q, got %q", from, to, from, err.old)
            }
            if err.new != to {
                t.common.errorf("rename %q, %q: err.New: want %q, got %q", from, to, to, err.new)
            }
        }
        nil => {
            t.common.errorf("rename %q, %q: expected error, got nil", from, to)
        }
        _ => {
            t.common.errorf("rename %q, %q: expected %T, got %T %v", from, to, &LinkError {}, err, err)
        }
    }
}

export function test_rename_case_difference(mutable pt: &testing::T) {
    let from = "renameFROM"
    let to = "RENAMEfrom"
    let tests: [struct { name: string, create: () -> Error }] = [struct { name: string, create: () -> Error } { name: "dir", create: function() -> Error {
        return mkdir(from, 0o777)
    } }, struct { name: string, create: () -> Error } { name: "file", create: function() -> Error {
        let (mutable fd, err) = create(from)
        if err != nil {
            return err
        }
        return fd.close()
    } }]
    for test in tests {
        pt.run(test.name, function(mutable t: &testing::T) {
            t.chdir(t.common.temp_dir())
            {
                let err = test.create()
                if err != nil {
                    t.common.fatalf("failed to create test file: %s", err)
                }
            }
            {
                let (_, err) = stat(to)
                if err != nil {
                    if is_not_exist(err) {
                        t.common.skipf("case sensitive filesystem")
                    }
                    t.common.fatalf("stat %q, got: %q", to, err)
                }
            }
            {
                let err = rename(from, to)
                if err != nil {
                    t.common.fatalf("unexpected error when renaming from %q to %q: %s", from, to, err)
                }
            }
            let (mutable fd, mutable err) = open(".")
            if err != nil {
                t.common.fatalf("Open .: %s", err)
            }
            let mutable dir_names: [string] = nil
            (dir_names, err) = fd.readdirnames(-1)
            fd.close()
            if err != nil {
                t.common.fatalf("readdirnames: %s", err)
            }
            {
                let dir_names_len = dir_names.length()
                if dir_names_len != 1 {
                    t.common.fatalf("unexpected dirNames len, got %d, want %d", dir_names_len, 1)
                }
            }
            if dir_names[0] != to {
                t.common.errorf("unexpected name, got %q, want %q", dir_names[0], to)
            }
        })
    }
}

function test_start_process_inner(dir: string, cmd: string, args: [string], expect: string) -> (&testing::T) -> unit {
    return function(mutable t: &testing::T) {
        t.parallel()
        let (mutable r, mutable w, mutable err) = pipe()
        if err != nil {
            t.common.fatalf("Pipe: %v", err)
        }
        defer r.close()
        let attr = &ProcAttr { dir: dir, files: [nil, w, stderr] }
        let mutable p: &os::Process = nil
        (p, err) = start_process(cmd, args, attr)
        if err != nil {
            t.common.fatalf("StartProcess: %v", err)
        }
        w.close()
        let mutable b = strings::Builder {}
        io::copy(&b, r)
        let output = b.string()
        let (fi1, _) = stat(strings::trim_space(output))
        let (fi2, _) = stat(expect)
        if not same_file(fi1, fi2) {
            t.common.errorf("exec %q returned %q wanted %q", strings::join([cmd].extend(args), " "), output, expect)
        }
        p.wait()
    }
}

export function test_start_process(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    t.parallel()
    let mutable dir: string = ""
    let mutable cmd: string = ""
    let mutable args: [string] = nil
    when runtime::GOOS is {
        "android" => {
            t.common.skip("android doesn't have /bin/pwd")
        }
        "windows" => {
            cmd = getenv("COMSPEC")
            dir = getenv("SystemRoot")
            args = ["/c", "cd"]
        }
        _ => {
            let mutable err: Error = nil
            (cmd, err) = exec::look_path("pwd")
            if err != nil {
                t.common.fatalf("Can't find pwd: %v", err)
            }
            dir = "/"
            args = []
            t.common.logf("Testing with %v", cmd)
        }
    }
    let (cmddir, cmdbase) = filepath::split(cmd)
    args = [cmdbase].extend(args)
    t.run("absolute", test_start_process_inner(dir, cmd, args, dir))
    t.run("relative", test_start_process_inner(cmddir, cmdbase, args, cmddir))
}

function check_mode(mutable t: &testing::T, path: string, mode: FileMode) {
    let (dir, err) = stat(path)
    if err != nil {
        t.common.fatalf("Stat %q (looking for mode %#o): %s", path, mode, err)
    }
    if dir.mode() & MODE_PERM != mode {
        t.common.errorf("Stat %q: mode %#o want %#o", path, dir.mode(), mode)
    }
}

export function test_chmod(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.common.skip("Chmod is not supported on " + runtime::GOOS)
    }
    t.parallel()
    let mutable f = new_file(t)
    let mutable fm = 0o456 as FileMode
    if runtime::GOOS == "windows" {
        fm = 0o444 as FileMode
    }
    {
        let err = chmod(f.name(), fm)
        if err != nil {
            t.common.fatalf("chmod %s %#o: %s", f.name(), fm, err)
        }
    }
    check_mode(t, f.name(), fm)
    fm = 0o123 as FileMode
    if runtime::GOOS == "windows" {
        fm = 0o666 as FileMode
    }
    {
        let err = f.chmod(fm)
        if err != nil {
            t.common.fatalf("chmod %s %#o: %s", f.name(), fm, err)
        }
    }
    check_mode(t, f.name(), fm)
}

function check_size(mutable t: &testing::T, mutable f: &File, size: int64) {
    t.common.helper()
    let (dir, err) = f.stat()
    if err != nil {
        t.common.fatalf("Stat %q (looking for size %d): %s", f.name(), size, err)
    }
    if dir.size() != size {
        t.common.errorf("Stat %q: size %d want %d", f.name(), dir.size(), size)
    }
}

export function test_f_truncate(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file(t)
    check_size(t, f, 0)
    f.write("hello, world\n" as [byte])
    check_size(t, f, 13)
    f.truncate(10)
    check_size(t, f, 10)
    f.truncate(1024)
    check_size(t, f, 1024)
    f.truncate(0)
    check_size(t, f, 0)
    let (_, err) = f.write("surprise!" as [byte])
    if err == nil {
        check_size(t, f, 13 + 9)
    }
}

export function test_truncate(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file(t)
    check_size(t, f, 0)
    f.write("hello, world\n" as [byte])
    check_size(t, f, 13)
    truncate(f.name(), 10)
    check_size(t, f, 10)
    truncate(f.name(), 1024)
    check_size(t, f, 1024)
    truncate(f.name(), 0)
    check_size(t, f, 0)
    let (_, err) = f.write("surprise!" as [byte])
    if err == nil {
        check_size(t, f, 13 + 9)
    }
}

export function test_truncate_nonexistent_file(mutable t: &testing::T) {
    t.parallel()
    let assert_path_error = function(t: testing::TB, path: string, err: Error) {
        t.helper()
        {
            let (pe, ok) = try_as<&PathError>(err)
            if not ok or not is_not_exist(err) or pe.path != path {
                t.errorf("got error: %v\nwant an ErrNotExist PathError with path %q", err, path)
            }
        }
    }
    let path = filepath::join(t.common.temp_dir(), "nonexistent")
    let mutable err = truncate(path, 1)
    assert_path_error(t, path, err)
    (_, err) = stat(path)
    assert_path_error(t, path, err)
}

let has_noatime = sync::once_value(function() -> boolean {
    if runtime::GOOS != "netbsd" {
        return false
    }
    let (mounts, _) = read_file("/proc/mounts")
    return bytes::contains(mounts, "noatime" as [byte])
})

export function test_chtimes(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file(t)
    f.close()
    test_chtimes_inner(t, f.name())
}

export function test_chtimes_omit(mutable t: &testing::T) {
    t.parallel()
    test_chtimes_omit_inner(t, true, false)
    test_chtimes_omit_inner(t, false, true)
    test_chtimes_omit_inner(t, true, true)
    test_chtimes_omit_inner(t, false, false)
}

function test_chtimes_omit_inner(mutable t: &testing::T, omit_at: boolean, omit_mt: boolean) {
    t.common.logf("omit atime: %v, mtime: %v", omit_at, omit_mt)
    let mutable file = new_file(t)
    let name = file.name()
    let mutable err = file.close()
    if err != nil {
        t.common.error(err)
    }
    let mutable fs: os::FileInfo = nil
    (fs, err) = stat(name)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable want_atime = atime(fs)
    let mutable want_mtime = fs.mod_time()
    when runtime::GOOS is {
        "js" => {
            want_atime = want_atime.truncate(time::SECOND)
            want_mtime = want_mtime.truncate(time::SECOND)
        }
    }
    let mutable set_atime = time::Time {}
    let mutable set_mtime = time::Time {}
    if not omit_at {
        want_atime = want_atime.add(-1 * time::SECOND)
        set_atime = want_atime
    }
    if not omit_mt {
        want_mtime = want_mtime.add(-1 * time::SECOND)
        set_mtime = want_mtime
    }
    {
        let err = chtimes(name, set_atime, set_mtime)
        if err != nil {
            t.common.error(err)
        }
    }
    (fs, err) = stat(name)
    if err != nil {
        t.common.error(err)
    }
    let got_atime = atime(fs)
    let got_mtime = fs.mod_time()
    if not got_atime.equal(want_atime) {
        let errormsg = fmt::sprintf("atime mismatch, got: %q, want: %q", got_atime, want_atime)
        when runtime::GOOS is {
            "plan9" => {
            }
            "dragonfly" => {
                if omit_at and omit_mt {
                    t.common.log(errormsg)
                    t.common.log("Known DragonFly BSD issue (won't work when both times are omitted); ignoring.")
                } else {
                    t.common.log(errormsg)
                    t.common.log("Known DragonFly BSD issue (atime not supported on hammer2); ignoring.")
                }
            }
            "netbsd" => {
                if not omit_at and has_noatime() {
                    t.common.log(errormsg)
                    t.common.log("Known NetBSD issue (atime not changed on fs mounted with noatime); ignoring.")
                } else {
                    t.common.error(errormsg)
                }
            }
            _ => {
                t.common.error(errormsg)
            }
        }
    }
    if not got_mtime.equal(want_mtime) {
        let errormsg = fmt::sprintf("mtime mismatch, got: %q, want: %q", got_mtime, want_mtime)
        when runtime::GOOS is {
            "dragonfly" => {
                if omit_at and omit_mt {
                    t.common.log(errormsg)
                    t.common.log("Known DragonFly BSD issue (won't work when both times are omitted); ignoring.")
                } else {
                    t.common.error(errormsg)
                }
            }
            _ => {
                t.common.error(errormsg)
            }
        }
    }
}

export function test_chtimes_dir(mutable t: &testing::T) {
    t.parallel()
    test_chtimes_inner(t, t.common.temp_dir())
}

function test_chtimes_inner(mutable t: &testing::T, name: string) {
    let (mutable st, mutable err) = stat(name)
    if err != nil {
        t.common.fatalf("Stat %s: %s", name, err)
    }
    let pre_stat = st
    let at = atime(pre_stat)
    let mt = pre_stat.mod_time()
    err = chtimes(name, at.add(-time::SECOND), mt.add(-time::SECOND))
    if err != nil {
        t.common.fatalf("Chtimes %s: %s", name, err)
    }
    (st, err) = stat(name)
    if err != nil {
        t.common.fatalf("second Stat %s: %s", name, err)
    }
    let post_stat = st
    let pat = atime(post_stat)
    let pmt = post_stat.mod_time()
    if not pat.before(at) {
        let errormsg = fmt::sprintf("AccessTime didn't go backwards; was=%v, after=%v", at, pat)
        when runtime::GOOS is {
            "plan9" => {
            }
            "netbsd" => {
                if has_noatime() {
                    t.common.log(errormsg)
                    t.common.log("Known NetBSD issue (atime not changed on fs mounted with noatime); ignoring.")
                } else {
                    t.common.error(errormsg)
                }
            }
            _ => {
                t.common.error(errormsg)
            }
        }
    }
    if not pmt.before(mt) {
        t.common.errorf("ModTime didn't go backwards; was=%v, after=%v", mt, pmt)
    }
}

export function test_chtimes_to_unix_zero(mutable t: &testing::T) {
    let mutable file = new_file(t)
    let fn = file.name()
    {
        let (_, err) = file.write("hi" as [byte])
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = file.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let unix_zero = time::unix(0, 0)
    {
        let err = chtimes(fn, unix_zero, unix_zero)
        if err != nil {
            t.common.fatalf("Chtimes failed: %v", err)
        }
    }
    let (st, err) = stat(fn)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let mt = st.mod_time()
        if mt != unix_zero {
            t.common.errorf("mtime is %v, want %v", mt, unix_zero)
        }
    }
}

export function test_file_chdir(mutable t: &testing::T) {
    let (wd, mutable err) = getwd()
    if err != nil {
        t.common.fatalf("Getwd: %s", err)
    }
    t.chdir(".")
    let mutable fd: &os::File = nil
    (fd, err) = open(".")
    if err != nil {
        t.common.fatalf("Open .: %s", err)
    }
    defer fd.close()
    {
        let err = chdir("/")
        if err != nil {
            t.common.fatalf("Chdir /: %s", err)
        }
    }
    {
        let err = fd.chdir()
        if err != nil {
            t.common.fatalf("fd.Chdir: %s", err)
        }
    }
    let mutable wd_new: string = ""
    (wd_new, err) = getwd()
    if err != nil {
        t.common.fatalf("Getwd: %s", err)
    }
    let mutable wd_info: os::FileInfo = nil
    (wd_info, err) = fd.stat()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable new_info: os::FileInfo = nil
    (new_info, err) = stat(wd_new)
    if err != nil {
        t.common.fatal(err)
    }
    if not same_file(wd_info, new_info) {
        t.common.fatalf("fd.Chdir failed: got %s, want %s", wd_new, wd)
    }
}

// test_file_chdir_testlog verifies that (*File).Chdir notifies the testlog,
// just like os.Chdir does. cmd/go's test cache relies on every working
// directory change being recorded so that relative paths logged by later
// Open/Stat calls can be resolved against the correct directory.
export function test_file_chdir_testlog(mutable t: &testing::T) {
    if getenv("GO_TEST_FILE_CHDIR_TESTLOG") == "1" {
        let (mutable fd, err) = open(".")
        if err != nil {
            t.common.fatalf("Open .: %s", err)
        }
        defer fd.close()
        {
            let err = chdir(temp_dir())
            if err != nil {
                t.common.fatalf("Chdir: %s", err)
            }
        }
        {
            let err = fd.chdir()
            if err != nil {
                t.common.fatalf("fd.Chdir: %s", err)
            }
        }
        return
    }
    testenv::must_have_exec(t)
    let exe = testenv::executable(t)
    let logfile = filepath::join(t.common.temp_dir(), "testlog.txt")
    let mutable cmd = testenv::command(t, exe, "-test.run=^TestFileChdirTestlog$", "-test.testlogfile=" + logfile)
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_TEST_FILE_CHDIR_TESTLOG=1")
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("helper failed: %v\n%s", err, out)
        }
    }
    let (data, err) = read_file(logfile)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable chdirs = 0
    for line in strings::split(data as string, "\n") {
        if strings::has_prefix(line, "chdir ") {
            chdirs += 1
        }
    }
    if chdirs < 2 {
        t.common.fatalf("got %d chdir testlog entries, want at least 2; testlog:\n%s", chdirs, data)
    }
}

export function test_chdir_and_getwd(mutable t: &testing::T) {
    t.chdir(t.common.temp_dir())
    let mutable dirs = ["/", "/usr/bin", "/tmp"]
    when runtime::GOOS is {
        "android" => {
            dirs = ["/system/bin"]
        }
        "plan9" => {
            dirs = ["/", "/usr"]
        }
        "ios" | "windows" | "wasip1" => {
            dirs = nil
            for dir in [t.common.temp_dir(), t.common.temp_dir()] {
                let (dir, err) = filepath::eval_symlinks(dir)
                if err != nil {
                    t.common.fatalf("EvalSymlinks: %v", err)
                }
                dirs = dirs.appending(dir)
            }
        }
    }
    {
        let mutable mode = 0
        while mode < 2 {
            for d in dirs {
                let mutable err: Error = nil
                if mode == 0 {
                    err = chdir(d)
                } else {
                    let (mutable fd1, err1) = open(d)
                    if err1 != nil {
                        t.common.errorf("Open %s: %s", d, err1)
                        continue
                    }
                    err = fd1.chdir()
                    fd1.close()
                }
                if d == "/tmp" {
                    setenv("PWD", "/tmp")
                }
                let (pwd, err1) = getwd()
                if err != nil {
                    t.common.fatalf("Chdir %s: %s", d, err)
                }
                if err1 != nil {
                    t.common.fatalf("Getwd in %s: %s", d, err1)
                }
                if not equal(pwd, d) {
                    t.common.fatalf("Getwd returned %q want %q", pwd, d)
                }
            }
            mode += 1
        }
    }
}

// Test that Chdir+Getwd is program-wide.
export function test_prog_wide_chdir(mutable t: &testing::T) {
    const N = 10
    let mutable wg = sync::WaitGroup {}
    let hold = Channel<struct {}>::new()
    let done = Channel<struct {}>::new()
    let mutable d = t.common.temp_dir()
    t.chdir(d)
    defer wg.wait()
    defer done.close()
    {
        let mutable i = 0
        while i < N {
            wg.add(1)
            concurrently { function(i: integer) {
                defer wg.done()
                if i % 2 == 1 {
                    runtime::lock_os_thread()
                }
                wait race {
                    done.receive() => {
                        return
                    }
                    hold.receive() => {
                    }
                }
                let (f0, mutable err) = stat(".")
                if err != nil {
                    t.common.error(err)
                    return
                }
                let mutable pwd: string = ""
                (pwd, err) = getwd()
                if err != nil {
                    t.common.errorf("Getwd: %v", err)
                    return
                }
                if pwd != d {
                    t.common.errorf("Getwd() = %q, want %q", pwd, d)
                    return
                }
                let mutable f1: os::FileInfo = nil
                (f1, err) = stat(pwd)
                if err != nil {
                    t.common.error(err)
                    return
                }
                if not same_file(f0, f1) {
                    t.common.errorf("Samefile(Stat(\".\"), Getwd()) reports false (%s != %s)", f0.name(), f1.name())
                    return
                }
            }(i) }
            i += 1
        }
    }
    let mutable err: Error = nil
    {
        err = chdir(d)
        if err != nil {
            t.common.fatalf("Chdir: %v", err)
        }
    }
    (d, err) = getwd()
    if err != nil {
        t.common.fatalf("Getwd: %v", err)
    }
    hold.close()
    wg.wait()
}

export function test_seek(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file(t)
    const DATA = "hello, world\n"
    io::write_string(f, DATA)
    struct Test {
        in: int64,
        whence: integer,
        out: int64,
    }
    let tests: [Test] = [
        Test { in: 0, whence: io::SEEK_CURRENT, out: DATA.length() as int64 },
        Test { in: 0, whence: io::SEEK_START, out: 0 },
        Test { in: 5, whence: io::SEEK_START, out: 5 },
        Test { in: 0, whence: io::SEEK_END, out: DATA.length() as int64 },
        Test { in: 0, whence: io::SEEK_START, out: 0 },
        Test { in: -1, whence: io::SEEK_END, out: (DATA.length() as int64) - 1 },
        Test { in: 1 << 33, whence: io::SEEK_START, out: 1 << 33 },
        Test { in: 1 << 33, whence: io::SEEK_END, out: (1 << 33) + (DATA.length() as int64) },
        Test { in: (1 << 32) - 1, whence: io::SEEK_START, out: (1 << 32) - 1 },
        Test { in: 0, whence: io::SEEK_CURRENT, out: (1 << 32) - 1 },
        Test { in: (2 << 32) - 1, whence: io::SEEK_START, out: (2 << 32) - 1 },
        Test { in: 0, whence: io::SEEK_CURRENT, out: (2 << 32) - 1 }
    ]
    for (i, tt) in tests {
        let (off, err) = f.seek(tt.in, tt.whence)
        if off != tt.out or err != nil {
            t.common.errorf("#%d: Seek(%v, %v) = %v, %v want %v, nil", i, tt.in, tt.whence, off, err, tt.out)
        }
    }
}

export function test_seek_error(mutable t: &testing::T) {
    when runtime::GOOS is {
        "js" | "plan9" | "wasip1" => {
            t.common.skipf("skipping test on %v", runtime::GOOS)
        }
    }
    t.parallel()
    let (mutable r, mutable w, mutable err) = pipe()
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = r.seek(0, 0)
    if err == nil {
        t.common.fatal("Seek on pipe should fail")
    }
    {
        let (perr, ok) = try_as<&PathError>(err)
        if not ok or perr.err != syscall::ESPIPE {
            t.common.errorf("Seek returned error %v, want &PathError{Err: syscall.ESPIPE}", err)
        }
    }
    (_, err) = w.seek(0, 0)
    if err == nil {
        t.common.fatal("Seek on pipe should fail")
    }
    {
        let (perr, ok) = try_as<&PathError>(err)
        if not ok or perr.err != syscall::ESPIPE {
            t.common.errorf("Seek returned error %v, want &PathError{Err: syscall.ESPIPE}", err)
        }
    }
}

export function test_open_error(mutable t: &testing::T) {
    t.parallel()
    let dir = makefs(t, ["is-a-file", "is-a-dir/"])
    t.run("NoRoot", function(t: &testing::T) {
        test_open_error_inner(t, dir, false)
    })
    t.run("InRoot", function(t: &testing::T) {
        test_open_error_inner(t, dir, true)
    })
}

function test_open_error_inner(mutable t: &testing::T, dir: string, rooted: boolean) {
    t.parallel()
    let mutable r: &Root = nil
    if rooted {
        let mutable err: Error = nil
        (r, err) = open_root(dir)
        if err != nil {
            t.common.fatal(err)
        }
        defer r.close()
    }
    for tt in [struct { path: string, mode: integer, error: Error } { path: "no-such-file", mode: O_RDONLY, error: syscall::ENOENT }, struct { path: string, mode: integer, error: Error } { path: "is-a-dir", mode: O_WRONLY, error: syscall::EISDIR }, struct { path: string, mode: integer, error: Error } { path: "is-a-file/no-such-file", mode: O_WRONLY, error: syscall::ENOTDIR }] {
        let mutable f: &File = nil
        let mutable err: Error = nil
        let mutable name: string = ""
        if rooted {
            name = fmt::sprintf("Root(%q).OpenFile(%q, %d)", dir, tt.path, tt.mode)
            (f, err) = r.open_file(tt.path, tt.mode, 0)
        } else {
            let path = filepath::join(dir, tt.path)
            name = fmt::sprintf("OpenFile(%q, %d)", path, tt.mode)
            (f, err) = open_file(path, tt.mode, 0)
        }
        if err == nil {
            t.common.errorf("%v succeeded", name)
            f.close()
            continue
        }
        let (perr, ok) = try_as<&PathError>(err)
        if not ok {
            t.common.errorf("%v returns error of %T type; want *PathError", name, err)
        }
        if perr.err != tt.error {
            if runtime::GOOS == "plan9" {
                let syscall_err_str = perr.err.error()
                let expected_err_str = strings::replace(tt.error.error(), "file ", "", 1)
                if not strings::has_suffix(syscall_err_str, expected_err_str) {
                    if tt.error == syscall::EISDIR and (strings::has_suffix(syscall_err_str, syscall::EPERM.error()) or strings::has_suffix(syscall_err_str, syscall::EACCES.error())) {
                        continue
                    }
                    t.common.errorf("%v = _, %q; want suffix %q", name, syscall_err_str, expected_err_str)
                }
                continue
            }
            if runtime::GOOS == "dragonfly" {
                if tt.error == syscall::EISDIR and perr.err == syscall::EACCES {
                    continue
                }
            }
            t.common.errorf("%v = _, %q; want %q", name, perr.err.error(), tt.error.error())
        }
    }
}

export function test_open_no_name(mutable t: &testing::T) {
    let (mutable f, err) = open("")
    if err == nil {
        f.close()
        t.common.fatal("Open(\"\") succeeded")
    }
}

function run_bin_hostname(mutable t: &testing::T) -> string {
    let (mutable r, mutable w, mutable err) = pipe()
    if err != nil {
        t.common.fatal(err)
    }
    defer r.close()
    let mutable path: string = ""
    (path, err) = exec::look_path("hostname")
    if err != nil {
        if errors::is(err, exec::err_not_found) {
            t.common.skip("skipping test; test requires hostname but it does not exist")
        }
        t.common.fatal(err)
    }
    let mutable argv = ["hostname"]
    if runtime::GOOS == "aix" {
        argv = ["hostname", "-s"]
    }
    let mutable p: &os::Process = nil
    (p, err) = start_process(path, argv, &ProcAttr { files: [nil, w, stderr] })
    if err != nil {
        t.common.fatal(err)
    }
    w.close()
    let mutable b = strings::Builder {}
    io::copy(&b, r)
    (_, err) = p.wait()
    if err != nil {
        t.common.fatalf("run hostname Wait: %v", err)
    }
    err = p.kill()
    if err == nil {
        t.common.errorf("expected an error from Kill running 'hostname'")
    }
    let mutable output = b.string()
    {
        let n = output.length()
        if n > 0 and output[n - 1] == '\n' {
            output = output[0..<n - 1]
        }
    }
    if output == "" {
        t.common.fatalf("/bin/hostname produced no output")
    }
    return output
}

function test_windows_hostname(mutable t: &testing::T, hostname: string) {
    let mutable cmd = testenv::command(t, "hostname")
    let (out, err) = cmd.output()
    if err != nil {
        t.common.fatalf("Failed to execute hostname command: %v %s", err, out)
    }
    let want = strings::trim(out as string, "\r\n")
    if hostname != want {
        t.common.fatalf("Hostname() = %q != system hostname of %q", hostname, want)
    }
}

export function test_hostname(mutable t: &testing::T) {
    t.parallel()
    let (hostname, err) = hostname()
    if err != nil {
        t.common.fatal(err)
    }
    if hostname == "" {
        t.common.fatal("Hostname returned empty string and no error")
    }
    if strings::contains(hostname, "\x00") {
        t.common.fatalf("unexpected zero byte in hostname: %q", hostname)
    }
    when runtime::GOOS is {
        "android" | "plan9" => {
            return
        }
        "windows" => {
            test_windows_hostname(t, hostname)
            return
        }
    }
    testenv::must_have_exec(t)
    let want = run_bin_hostname(t)
    if hostname != want {
        let (host, _, ok) = strings::cut(hostname, ".")
        if not ok or host != want {
            t.common.errorf("Hostname() = %q, want %q", hostname, want)
        }
    }
}

export function test_read_at(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file(t)
    const DATA = "hello, world\n"
    io::write_string(f, DATA)
    let b = ([byte])::with_length(5)
    let (n, err) = f.read_at(b, 7)
    if err != nil or n != b.length() {
        t.common.fatalf("ReadAt 7: %d, %v", n, err)
    }
    if b as string != "world" {
        t.common.fatalf("ReadAt 7: have %q want %q", b as string, "world")
    }
}

// Verify that ReadAt doesn't affect seek offset.
// In the Plan 9 kernel, there used to be a bug in the implementation of
// the pread syscall, where the channel offset was erroneously updated after
// calling pread on a file.
export function test_read_at_offset(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file(t)
    const DATA = "hello, world\n"
    io::write_string(f, DATA)
    f.seek(0, 0)
    let b = ([byte])::with_length(5)
    let (mutable n, mutable err) = f.read_at(b, 7)
    if err != nil or n != b.length() {
        t.common.fatalf("ReadAt 7: %d, %v", n, err)
    }
    if b as string != "world" {
        t.common.fatalf("ReadAt 7: have %q want %q", b as string, "world")
    }
    (n, err) = f.read(b)
    if err != nil or n != b.length() {
        t.common.fatalf("Read: %d, %v", n, err)
    }
    if b as string != "hello" {
        t.common.fatalf("Read: have %q want %q", b as string, "hello")
    }
}

// Verify that ReadAt doesn't allow negative offset.
export function test_read_at_negative_offset(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file(t)
    const DATA = "hello, world\n"
    io::write_string(f, DATA)
    f.seek(0, 0)
    let b = ([byte])::with_length(5)
    let (n, err) = f.read_at(b, -10)
    const WANTSUB = "negative offset"
    if not strings::contains(fmt::sprint(err), WANTSUB) or n != 0 {
        t.common.errorf("ReadAt(-10) = %v, %v; want 0, ...%q...", n, err, WANTSUB)
    }
}

export function test_write_at(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file(t)
    const DATA = "hello, world"
    io::write_string(f, DATA)
    let (mutable n, mutable err) = f.write_at("WOR" as [byte], 7)
    if err != nil or n != 3 {
        t.common.fatalf("WriteAt 7: %d, %v", n, err)
    }
    (n, err) = io::write_string(f, "!")
    if err != nil or n != 1 {
        t.common.fatal(err)
    }
    let mutable got: [byte] = nil
    (got, err) = read_file(f.name())
    if err != nil {
        t.common.fatalf("ReadFile %s: %v", f.name(), err)
    }
    let want = "hello, WORld!"
    if got as string != want {
        t.common.fatalf("after write: have %q want %q", got as string, want)
    }
}

export function test_write_at_concurrent(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file(t)
    io::write_string(f, "0000000000")
    let mutable wg = sync::WaitGroup {}
    for i in 0..<10 {
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            let (mutable n, mutable err) = f.write_at(strconv::itoa(i) as [byte], i as int64)
            if err != nil or n != 1 {
                t.common.errorf("WriteAt %d: %d, %v", i, n, err)
            }
            (n, err) = io::write_string(f, "!")
            if err != nil or n != 1 {
                t.common.error(err)
            }
        }() }
    }
    wg.wait()
    let (got, err) = read_file(f.name())
    if err != nil {
        t.common.fatalf("ReadFile %s: %v", f.name(), err)
    }
    let want = "0123456789!!!!!!!!!!"
    if got as string != want {
        t.common.fatalf("after write: have %q want %q", got as string, want)
    }
}

// Verify that WriteAt doesn't allow negative offset.
export function test_write_at_negative_offset(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file(t)
    let (n, err) = f.write_at("WORLD" as [byte], -10)
    const WANTSUB = "negative offset"
    if not strings::contains(fmt::sprint(err), WANTSUB) or n != 0 {
        t.common.errorf("WriteAt(-10) = %v, %v; want 0, ...%q...", n, err, WANTSUB)
    }
}

// Verify that WriteAt doesn't work in append mode.
export function test_write_at_in_append_mode(mutable t: &testing::T) {
    t.chdir(t.common.temp_dir())
    let (mutable f, mutable err) = open_file("write_at_in_append_mode.txt", O_APPEND | O_CREATE, 0o666)
    if err != nil {
        t.common.fatalf("OpenFile: %v", err)
    }
    defer f.close()
    (_, err) = f.write_at("" as [byte], 1)
    if err != err_write_at_in_append_mode {
        t.common.fatalf("f.WriteAt returned %v, expected %v", err, err_write_at_in_append_mode)
    }
}

function write_file(mutable t: &testing::T, mutable r: &Root, fname: string, flag: integer, text: string) -> string {
    t.common.helper()
    let mutable f: &File = nil
    let mutable err: Error = nil
    if r == nil {
        (f, err) = open_file(fname, flag, 0o666)
    } else {
        (f, err) = r.open_file(fname, flag, 0o666)
    }
    if err != nil {
        t.common.fatalf("Open: %v", err)
    }
    let mutable n: integer = 0
    (n, err) = io::write_string(f, text)
    if err != nil {
        t.common.fatalf("WriteString: %d, %v", n, err)
    }
    f.close()
    let mutable data: [byte] = nil
    (data, err) = read_file(fname)
    if err != nil {
        t.common.fatalf("ReadFile: %v", err)
    }
    return data as string
}

export function test_append(t: &testing::T) {
    test_maybe_rooted(t, function(mutable t: &testing::T, r: &Root) {
        const F = "append.txt"
        let mutable s = write_file(t, r, F, O_CREATE | O_TRUNC | O_RDWR, "new")
        if s != "new" {
            t.common.fatalf("writeFile: have %q want %q", s, "new")
        }
        s = write_file(t, r, F, O_APPEND | O_RDWR, "|append")
        if s != "new|append" {
            t.common.fatalf("writeFile: have %q want %q", s, "new|append")
        }
        s = write_file(t, r, F, O_CREATE | O_APPEND | O_RDWR, "|append")
        if s != "new|append|append" {
            t.common.fatalf("writeFile: have %q want %q", s, "new|append|append")
        }
        let err = remove(F)
        if err != nil {
            t.common.fatalf("Remove: %v", err)
        }
        s = write_file(t, r, F, O_CREATE | O_APPEND | O_RDWR, "new&append")
        if s != "new&append" {
            t.common.fatalf("writeFile: after append have %q want %q", s, "new&append")
        }
        s = write_file(t, r, F, O_CREATE | O_RDWR, "old")
        if s != "old&append" {
            t.common.fatalf("writeFile: after create have %q want %q", s, "old&append")
        }
        s = write_file(t, r, F, O_CREATE | O_TRUNC | O_RDWR, "new")
        if s != "new" {
            t.common.fatalf("writeFile: after truncate have %q want %q", s, "new")
        }
    })
}

// test_file_permissions tests setting Unix permission bits on file creation.
export function test_file_permissions(mutable t: &testing::T) {
    if getuid() == 0 {
        t.common.skip("skipping test when running as root")
    }
    for test in [struct { name: string, mode: os::FileMode } { name: "r", mode: 0o444 }, struct { name: string, mode: os::FileMode } { name: "w", mode: 0o222 }, struct { name: string, mode: os::FileMode } { name: "rw", mode: 0o666 }] {
        t.run(test.name, function(mutable t: &testing::T) {
            when runtime::GOOS is {
                "windows" => {
                    if test.mode & 0o444 == 0 {
                        t.common.skip("write-only files not supported on " + runtime::GOOS)
                    }
                }
                "wasip1" => {
                    t.common.skip("file permissions not supported on " + runtime::GOOS)
                }
            }
            test_maybe_rooted(t, function(mutable t: &testing::T, mutable r: &Root) {
                const FILENAME = "f"
                let mutable f: &File = nil
                let mutable err: Error = nil
                if r == nil {
                    (f, err) = open_file(FILENAME, O_RDWR | O_CREATE | O_EXCL, test.mode)
                } else {
                    (f, err) = r.open_file(FILENAME, O_RDWR | O_CREATE | O_EXCL, test.mode)
                }
                if err != nil {
                    t.common.fatal(err)
                }
                f.close()
                let mutable b: [byte] = nil
                (b, err) = read_file(FILENAME)
                if test.mode & 0o444 != 0 {
                    if err != nil {
                        t.common.errorf("ReadFile = %v; want success", err)
                    }
                } else {
                    if err == nil {
                        t.common.errorf("ReadFile = %q, <nil>; want failure", b as string)
                    }
                }
                (_, err) = stat(FILENAME)
                if err != nil {
                    t.common.errorf("Stat = %v; want success", err)
                }
                err = write_file(FILENAME, nil, 0o666)
                if test.mode & 0o222 != 0 {
                    if err != nil {
                        t.common.errorf("WriteFile = %v; want success", err)
                        let (b, err) = read_file(FILENAME)
                        t.common.errorf("ReadFile: %v", err)
                        t.common.errorf("file contents: %q", b)
                    }
                } else {
                    if err == nil {
                        t.common.errorf("WriteFile(%q) = <nil>; want failure", FILENAME)
                        let (st, mutable err) = stat(FILENAME)
                        if err == nil {
                            t.common.errorf("mode: %s", st.mode())
                        }
                        let mutable b: [byte] = nil
                        (b, err) = read_file(FILENAME)
                        t.common.errorf("ReadFile: %v", err)
                        t.common.errorf("file contents: %q", b)
                    }
                }
            })
        })
    }
}

export function test_open_file_create_excl_dangling_symlink(t: &testing::T) {
    testenv::must_have_symlink(t)
    test_maybe_rooted(t, function(mutable t: &testing::T, mutable r: &Root) {
        const LINK = "link"
        {
            let err = symlink("does_not_exist", LINK)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable f: &File = nil
        let mutable err: Error = nil
        if r == nil {
            (f, err) = open_file(LINK, O_WRONLY | O_CREATE | O_EXCL, 0o444)
        } else {
            (f, err) = r.open_file(LINK, O_WRONLY | O_CREATE | O_EXCL, 0o444)
        }
        if err == nil {
            f.close()
        }
        if not errors::is(err, err_exist) {
            t.common.errorf("OpenFile of a dangling symlink with O_CREATE|O_EXCL = %v, want ErrExist", err)
        }
        {
            let (_, err) = stat(LINK)
            if err == nil {
                t.common.errorf("OpenFile of a dangling symlink with O_CREATE|O_EXCL created a file")
            }
        }
    })
}

// test_file_rdwr_flags tests the O_RDONLY, O_WRONLY, and O_RDWR flags.
export function test_file_rdwr_flags(mutable t: &testing::T) {
    for test in [struct { name: string, flag: integer } { name: "O_RDONLY", flag: O_RDONLY }, struct { name: string, flag: integer } { name: "O_WRONLY", flag: O_WRONLY }, struct { name: string, flag: integer } { name: "O_RDWR", flag: O_RDWR }] {
        t.run(test.name, function(t: &testing::T) {
            test_maybe_rooted(t, function(mutable t: &testing::T, mutable r: &Root) {
                const FILENAME = "f"
                let content = "content" as [byte]
                {
                    let err = write_file(FILENAME, content, 0o666)
                    if err != nil {
                        t.common.fatal(err)
                    }
                }
                let mutable f: &File = nil
                let mutable err: Error = nil
                if r == nil {
                    (f, err) = open_file(FILENAME, test.flag, 0)
                } else {
                    (f, err) = r.open_file(FILENAME, test.flag, 0)
                }
                if err != nil {
                    t.common.fatal(err)
                }
                defer f.close()
                let mutable got: [byte] = nil
                (got, err) = io::read_all(f)
                if test.flag == O_WRONLY {
                    if err == nil {
                        t.common.errorf("read file: %q, %v; want error", got, err)
                    }
                } else {
                    if err != nil or not bytes::equal(got, content) {
                        t.common.errorf("read file: %q, %v; want %q, <nil>", got, err, content)
                    }
                }
                {
                    let (_, err) = f.seek(0, 0)
                    if err != nil {
                        t.common.fatalf("f.Seek: %v", err)
                    }
                }
                let newcontent = "CONTENT" as [byte]
                (_, err) = f.write(newcontent)
                if test.flag == O_RDONLY {
                    if err == nil {
                        t.common.errorf("write file: succeeded, want error")
                    }
                } else {
                    if err != nil {
                        t.common.errorf("write file: %v, want success", err)
                    }
                }
                f.close()
                (got, err) = read_file(FILENAME)
                if err != nil {
                    t.common.fatal(err)
                }
                let mutable want = content
                if test.flag != O_RDONLY {
                    want = newcontent
                }
                if not bytes::equal(got, want) {
                    t.common.fatalf("after write, file contains %q, want %q", got, want)
                }
            })
        })
    }
}

export function test_stat_dir_with_trailing_slash(mutable t: &testing::T) {
    t.parallel()
    let mutable path = t.common.temp_dir()
    {
        let (_, err) = stat(path)
        if err != nil {
            t.common.fatalf("stat %s failed: %s", path, err)
        }
    }
    path += "/"
    {
        let (_, err) = stat(path)
        if err != nil {
            t.common.fatalf("stat %s failed: %s", path, err)
        }
    }
}

export function test_nil_process_state_string(mutable t: &testing::T) {
    let mutable ps: &ProcessState = nil
    let s = ps.string()
    if s != "<nil>" {
        t.common.errorf("(*ProcessState)(nil).String() = %q, want %q", s, "<nil>")
    }
}

export function test_same_file(mutable t: &testing::T) {
    t.chdir(t.common.temp_dir())
    let (mutable fa, mutable err) = create("a")
    if err != nil {
        t.common.fatalf("Create(a): %v", err)
    }
    fa.close()
    let mutable fb: &os::File = nil
    (fb, err) = create("b")
    if err != nil {
        t.common.fatalf("Create(b): %v", err)
    }
    fb.close()
    let mutable ia1: os::FileInfo = nil
    (ia1, err) = stat("a")
    if err != nil {
        t.common.fatalf("Stat(a): %v", err)
    }
    let mutable ia2: os::FileInfo = nil
    (ia2, err) = stat("a")
    if err != nil {
        t.common.fatalf("Stat(a): %v", err)
    }
    if not same_file(ia1, ia2) {
        t.common.errorf("files should be same")
    }
    let mutable ib: os::FileInfo = nil
    (ib, err) = stat("b")
    if err != nil {
        t.common.fatalf("Stat(b): %v", err)
    }
    if same_file(ia1, ib) {
        t.common.errorf("files should be different")
    }
}

function test_dev_null_file_info(mutable t: &testing::T, statname: string, dev_null_name: string, fi: FileInfo) {
    let pre = fmt::sprintf("%s(%q): ", statname, dev_null_name)
    if fi.size() != 0 {
        t.common.errorf(pre + "wrong file size have %d want 0", fi.size())
    }
    if fi.mode() & MODE_DEVICE == 0 {
        t.common.errorf(pre + "wrong file mode %q: ModeDevice is not set", fi.mode())
    }
    if fi.mode() & MODE_CHAR_DEVICE == 0 {
        t.common.errorf(pre + "wrong file mode %q: ModeCharDevice is not set", fi.mode())
    }
    if fi.mode().is_regular() {
        t.common.errorf(pre + "wrong file mode %q: IsRegular returns true", fi.mode())
    }
}

function test_dev_null_file_inner(mutable t: &testing::T, dev_null_name: string) {
    let (mutable f, mutable err) = open(dev_null_name)
    if err != nil {
        t.common.fatalf("Open(%s): %v", dev_null_name, err)
    }
    defer f.close()
    let mutable fi: os::FileInfo = nil
    (fi, err) = f.stat()
    if err != nil {
        t.common.fatalf("Stat(%s): %v", dev_null_name, err)
    }
    test_dev_null_file_info(t, "f.Stat", dev_null_name, fi)
    (fi, err) = stat(dev_null_name)
    if err != nil {
        t.common.fatalf("Stat(%s): %v", dev_null_name, err)
    }
    test_dev_null_file_info(t, "Stat", dev_null_name, fi)
}

export function test_dev_null_file(mutable t: &testing::T) {
    t.parallel()
    test_dev_null_file_inner(t, DEV_NULL)
    if runtime::GOOS == "windows" {
        test_dev_null_file_inner(t, "./nul")
        test_dev_null_file_inner(t, "//./nul")
    }
}

let test_large_write = flag::bool("large_write", false, "run TestLargeWriteToConsole test that floods console with output")

export function test_large_write_to_console(mutable t: &testing::T) {
    if not (*test_large_write) {
        t.common.skip("skipping console-flooding test; enable with -large_write")
    }
    let mutable b = ([byte])::with_length(32000)
    for i in 0..<b.length() {
        b[i] = '.'
    }
    b[b.length() - 1] = '\n'
    let (mutable n, mutable err) = stdout.write(b)
    if err != nil {
        t.common.fatalf("Write to os.Stdout failed: %v", err)
    }
    if n != b.length() {
        t.common.errorf("Write to os.Stdout should return %d; got %d", b.length(), n)
    }
    (n, err) = stderr.write(b)
    if err != nil {
        t.common.fatalf("Write to os.Stderr failed: %v", err)
    }
    if n != b.length() {
        t.common.errorf("Write to os.Stderr should return %d; got %d", b.length(), n)
    }
}

export function test_stat_dir_mode_exec(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.common.skip("Chmod is not supported on " + runtime::GOOS)
    }
    t.parallel()
    const MODE = 0o111
    let path = t.common.temp_dir()
    {
        let err = chmod(path, 0o777)
        if err != nil {
            t.common.fatalf("Chmod %q 0777: %v", path, err)
        }
    }
    let (dir, err) = stat(path)
    if err != nil {
        t.common.fatalf("Stat %q (looking for mode %#o): %s", path, MODE, err)
    }
    if dir.mode() & MODE != MODE {
        t.common.errorf("Stat %q: mode %#o want %#o", path, dir.mode() & MODE, MODE)
    }
}

export function test_stat_stdin(mutable t: &testing::T) {
    when runtime::GOOS is {
        "android" | "plan9" => {
            t.common.skipf("%s doesn't have /bin/sh", runtime::GOOS)
        }
    }
    if getenv("GO_WANT_HELPER_PROCESS") == "1" {
        let (st, err) = stdin.stat()
        if err != nil {
            t.common.fatalf("Stat failed: %v", err)
        }
        fmt::println(st.mode() & MODE_NAMED_PIPE)
        exit(0)
    }
    t.parallel()
    let exe = testenv::executable(t)
    let (fi, mutable err) = stdin.stat()
    if err != nil {
        t.common.fatal(err)
    }
    {
        let mode = fi.mode()
        when {
            mode & MODE_CHAR_DEVICE != 0 and mode & MODE_DEVICE != 0 => {
            }
            mode & MODE_NAMED_PIPE != 0 => {
            }
            _ => {
                t.common.fatalf("unexpected Stdin mode (%v), want ModeCharDevice or ModeNamedPipe", mode)
            }
        }
    }
    let mutable cmd = testenv::command(t, exe, "-test.run=^TestStatStdin$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    cmd.stdin = strings::new_reader("output")
    let mutable output: [byte] = nil
    (output, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("Failed to spawn child process: %v %q", err, output as string)
    }
    if output.length() < 1 or output[0] != 'p' {
        t.common.fatalf("Child process reports stdin is not pipe '%v'", output as string)
    }
}

export function test_stat_relative_symlink(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.parallel()
    let tmpdir = t.common.temp_dir()
    let target = filepath::join(tmpdir, "target")
    let (mutable f, mutable err) = create(target)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let mutable st: os::FileInfo = nil
    (st, err) = f.stat()
    if err != nil {
        t.common.fatal(err)
    }
    let link = filepath::join(tmpdir, "link")
    err = symlink(filepath::base(target), link)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable st1: os::FileInfo = nil
    (st1, err) = stat(link)
    if err != nil {
        t.common.fatal(err)
    }
    if not same_file(st, st1) {
        t.common.error("Stat doesn't follow relative symlink")
    }
    if runtime::GOOS == "windows" {
        remove(link)
        err = symlink(target[filepath::volume_name(target).length()..], link)
        if err != nil {
            t.common.fatal(err)
        }
        let (st1, err) = stat(link)
        if err != nil {
            t.common.fatal(err)
        }
        if not same_file(st, st1) {
            t.common.error("Stat doesn't follow relative symlink")
        }
    }
}

export function test_read_at_eof(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file(t)
    let (_, err) = f.read_at(([byte])::with_length(10), 0)
    when err is {
        io::eof => {
        }
        nil => {
            t.common.fatalf("ReadAt succeeded")
        }
        _ => {
            t.common.fatalf("ReadAt failed: %s", err)
        }
    }
}

export function test_long_path(mutable t: &testing::T) {
    t.parallel()
    let mutable tmpdir = t.common.temp_dir()
    let sizes = [247, 248, 249, 400]
    while tmpdir.length() < 400 {
        tmpdir += "/dir3456789"
    }
    for sz in sizes {
        t.run(fmt::sprintf("length=%d", sz), function(mutable t: &testing::T) {
            let sized_temp_dir = tmpdir[..<sz - 1] + "x"
            {
                let err = mkdir_all(sized_temp_dir, 0o755)
                if err != nil {
                    t.common.fatalf("MkdirAll failed: %v", err)
                }
            }
            let data = "hello world\n" as [byte]
            {
                let err = write_file(sized_temp_dir + "/foo.txt", data, 0o644)
                if err != nil {
                    t.common.fatalf("os.WriteFile() failed: %v", err)
                }
            }
            {
                let err = rename(sized_temp_dir + "/foo.txt", sized_temp_dir + "/bar.txt")
                if err != nil {
                    t.common.fatalf("Rename failed: %v", err)
                }
            }
            let mtime = time::now().truncate(time::MINUTE)
            {
                let err = chtimes(sized_temp_dir + "/bar.txt", mtime, mtime)
                if err != nil {
                    t.common.fatalf("Chtimes failed: %v", err)
                }
            }
            let mutable names = ["bar.txt"]
            if testenv::has_symlink() {
                {
                    let err = symlink(sized_temp_dir + "/bar.txt", sized_temp_dir + "/symlink.txt")
                    if err != nil {
                        t.common.fatalf("Symlink failed: %v", err)
                    }
                }
                names = names.appending("symlink.txt")
            }
            if testenv::has_link() {
                {
                    let err = link(sized_temp_dir + "/bar.txt", sized_temp_dir + "/link.txt")
                    if err != nil {
                        t.common.fatalf("Link failed: %v", err)
                    }
                }
                names = names.appending("link.txt")
            }
            for want_size in [data.length() as int64, 0] {
                for name in names {
                    let path = sized_temp_dir + "/" + name
                    let (dir, mutable err) = stat(path)
                    if err != nil {
                        t.common.fatalf("Stat(%q) failed: %v", path, err)
                    }
                    let filesize = size(path, t)
                    if dir.size() != filesize or filesize != want_size {
                        t.common.errorf("Size(%q) is %d, len(ReadFile()) is %d, want %d", path, dir.size(), filesize, want_size)
                    }
                    if runtime::GOOS != "wasip1" {
                        err = chmod(path, dir.mode())
                        if err != nil {
                            t.common.fatalf("Chmod(%q) failed: %v", path, err)
                        }
                    }
                }
                {
                    let err = truncate(sized_temp_dir + "/bar.txt", 0)
                    if err != nil {
                        t.common.fatalf("Truncate failed: %v", err)
                    }
                }
            }
        })
    }
}

function test_kill_process(mutable t: &testing::T, process_killer: (&Process) -> unit) {
    t.parallel()
    let mutable cmd = testenv::command(t, testenv::executable(t))
    cmd.env = cmd.environ().appending("GO_OS_TEST_DRAIN_STDIN=1")
    let (stdout, mutable err) = cmd.stdout_pipe()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable stdin: io::WriteCloser = nil
    (stdin, err) = cmd.stdin_pipe()
    if err != nil {
        t.common.fatal(err)
    }
    err = cmd.start()
    if err != nil {
        t.common.fatalf("Failed to start test process: %v", err)
    }
    defer function() {
        {
            let err = cmd.wait()
            if err == nil {
                t.common.errorf("Test process succeeded, but expected to fail")
            }
        }
        stdin.close()
    }()
    io::copy(io::discard, stdout)
    process_killer(cmd.process)
}

export function test_kill_start_process(mutable t: &testing::T) {
    test_kill_process(t, function(mutable p: &Process) {
        let err = p.kill()
        if err != nil {
            t.common.fatalf("Failed to kill test process: %v", err)
        }
    })
}

export function test_getppid(mutable t: &testing::T) {
    if runtime::GOOS == "plan9" {
        t.common.skipf("skipping test on plan9; see issue 8206")
    }
    if getenv("GO_WANT_HELPER_PROCESS") == "1" {
        fmt::print(getppid())
        exit(0)
    }
    t.parallel()
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^TestGetppid$")
    cmd.env = environ().appending("GO_WANT_HELPER_PROCESS=1")
    let (output, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("Failed to spawn child process: %v %q", err, output as string)
    }
    let child_ppid = output as string
    let our_pid = fmt::sprintf("%d", getpid())
    if child_ppid != our_pid {
        t.common.fatalf("Child process reports parent process id '%v', expected '%v'", child_ppid, our_pid)
    }
}

export function test_kill_find_process(mutable t: &testing::T) {
    test_kill_process(t, function(p: &Process) {
        let (mutable p2, mutable err) = find_process(p.pid)
        if err != nil {
            t.common.fatalf("Failed to find test process: %v", err)
        }
        err = p2.kill()
        if err != nil {
            t.common.fatalf("Failed to kill test process: %v", err)
        }
    })
}

let nil_file_method_tests: [struct { name: string, f: (&File) -> Error }] = [struct { name: string, f: (&os::File) -> Error } { name: "Chdir", f: function(mutable f: &File) -> Error {
    return f.chdir()
} }, struct { name: string, f: (&os::File) -> Error } { name: "Close", f: function(mutable f: &File) -> Error {
    return f.close()
} }, struct { name: string, f: (&os::File) -> Error } { name: "Chmod", f: function(mutable f: &File) -> Error {
    return f.chmod(0)
} }, struct { name: string, f: (&os::File) -> Error } { name: "Chown", f: function(mutable f: &File) -> Error {
    return f.chown(0, 0)
} }, struct { name: string, f: (&os::File) -> Error } { name: "Read", f: function(mutable f: &File) -> Error {
    let (_, err) = f.read(([byte])::with_length(0))
    return err
} }, struct { name: string, f: (&os::File) -> Error } { name: "ReadAt", f: function(mutable f: &File) -> Error {
    let (_, err) = f.read_at(([byte])::with_length(0), 0)
    return err
} }, struct { name: string, f: (&os::File) -> Error } { name: "Readdir", f: function(mutable f: &File) -> Error {
    let (_, err) = f.readdir(1)
    return err
} }, struct { name: string, f: (&os::File) -> Error } { name: "Readdirnames", f: function(mutable f: &File) -> Error {
    let (_, err) = f.readdirnames(1)
    return err
} }, struct { name: string, f: (&os::File) -> Error } { name: "Seek", f: function(mutable f: &File) -> Error {
    let (_, err) = f.seek(0, io::SEEK_START)
    return err
} }, struct { name: string, f: (&os::File) -> Error } { name: "Stat", f: function(mutable f: &File) -> Error {
    let (_, err) = f.stat()
    return err
} }, struct { name: string, f: (&os::File) -> Error } { name: "Sync", f: function(mutable f: &File) -> Error {
    return f.sync()
} }, struct { name: string, f: (&os::File) -> Error } { name: "Truncate", f: function(mutable f: &File) -> Error {
    return f.truncate(0)
} }, struct { name: string, f: (&os::File) -> Error } { name: "Write", f: function(mutable f: &File) -> Error {
    let (_, err) = f.write(([byte])::with_length(0))
    return err
} }, struct { name: string, f: (&os::File) -> Error } { name: "WriteAt", f: function(mutable f: &File) -> Error {
    let (_, err) = f.write_at(([byte])::with_length(0), 0)
    return err
} }, struct { name: string, f: (&os::File) -> Error } { name: "WriteString", f: function(mutable f: &File) -> Error {
    let (_, err) = f.write_string("")
    return err
} }]

// Test that all File methods give ErrInvalid if the receiver is nil.
export function test_nil_file_methods(mutable t: &testing::T) {
    t.parallel()
    for tt in nil_file_method_tests {
        let file: &File = nil
        let got = tt.f(file)
        if got != err_invalid {
            t.common.errorf("%v should fail when f is nil; got %v", tt.name, got)
        }
    }
}

function mkdir_tree(mutable t: &testing::T, root: string, mutable level: integer, max: integer) {
    if level >= max {
        return
    }
    level += 1
    {
        let mutable i = 'a'
        while i < 'c' {
            let dir = filepath::join(root, i as string)
            {
                let err = mkdir(dir, 0o700)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            mkdir_tree(t, dir, level, max)
            i += 1
        }
    }
}

// Test that simultaneous RemoveAll do not report an error.
// As long as it gets removed, we should be happy.
export function test_remove_all_race(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.common.skip("skipping on windows")
    }
    if runtime::GOOS == "dragonfly" {
        testenv::skip_flaky(t, 52301)
    }
    let n = runtime::gomaxprocs(16)
    defer runtime::gomaxprocs(n)
    let root = t.common.temp_dir()
    mkdir_tree(t, root, 1, 6)
    let hold = Channel<struct {}>::new()
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 4 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                hold.receive()
                let err = remove_all(root)
                if err != nil {
                    t.common.errorf("unexpected error: %T, %q", err, err)
                }
            }() }
            i += 1
        }
    }
    hold.close()
    wg.wait()
}

// Test that reading from a pipe doesn't use up a thread.
export function test_pipe_threads(mutable t: &testing::T) {
    when runtime::GOOS is {
        "aix" => {
            t.common.skip("skipping on aix; issue 70131")
        }
        "illumos" | "solaris" => {
            t.common.skip("skipping on Solaris and illumos; issue 19111")
        }
        "windows" => {
            t.common.skip("skipping on Windows; issue 19098")
        }
        "plan9" => {
            t.common.skip("skipping on Plan 9; does not support runtime poller")
        }
        "js" => {
            t.common.skip("skipping on js; no support for os.Pipe")
        }
        "wasip1" => {
            t.common.skip("skipping on wasip1; no support for os.Pipe")
        }
    }
    let threads = 100
    let mutable r = ([&File])::with_length(threads)
    let mutable w = ([&File])::with_length(threads)
    {
        let mutable i = 0
        while i < threads {
            let (rp, wp, err) = pipe()
            if err != nil {
                {
                    let mutable j = 0
                    while j < i {
                        r[j].close()
                        w[j].close()
                        j += 1
                    }
                }
                t.common.fatal(err)
            }
            r[i] = rp
            w[i] = wp
            i += 1
        }
    }
    defer debug::set_max_threads(debug::set_max_threads(threads / 2))
    let creading = Channel<boolean>::new(threads)
    let cdone = Channel<boolean>::new(threads)
    {
        let mutable i = 0
        while i < threads {
            concurrently { function(i: integer) {
                let b: [byte; 1] = ([byte; 1])::zero()
                creading.send(true)
                {
                    let (_, err) = r[i].read(b[..])
                    if err != nil {
                        t.common.error(err)
                    }
                }
                {
                    let err = r[i].close()
                    if err != nil {
                        t.common.error(err)
                    }
                }
                cdone.send(true)
            }(i) }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < threads {
            creading.receive()
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < threads {
            {
                let (_, err) = w[i].write([0])
                if err != nil {
                    t.common.error(err)
                }
            }
            {
                let err = w[i].close()
                if err != nil {
                    t.common.error(err)
                }
            }
            cdone.receive()
            i += 1
        }
    }
}

function test_double_close_error_inner(path: string) -> (&testing::T) -> unit {
    return function(mutable t: &testing::T) {
        t.parallel()
        let (mutable file, err) = open(path)
        if err != nil {
            t.common.fatal(err)
        }
        {
            let err = file.close()
            if err != nil {
                t.common.fatalf("unexpected error from Close: %v", err)
            }
        }
        {
            let err = file.close()
            if err == nil {
                t.common.error("second Close did not fail")
            } else {
                {
                    let (pe, ok) = try_as<&PathError>(err)
                    if not ok {
                        t.common.errorf("second Close: got %T, want %T", err, pe)
                    } else if pe.err != err_closed {
                        t.common.errorf("second Close: got %q, want %q", pe.err, err_closed)
                    } else {
                        t.common.logf("second close returned expected error %q", err)
                    }
                }
            }
        }
    }
}

export function test_double_close_error(mutable t: &testing::T) {
    t.parallel()
    t.run("file", test_double_close_error_inner(filepath::join(sfdir, sfname)))
    t.run("dir", test_double_close_error_inner(sfdir))
}

export function test_user_cache_dir(mutable t: &testing::T) {
    t.parallel()
    let (dir, mutable err) = user_cache_dir()
    if err != nil {
        t.common.skipf("skipping: %v", err)
    }
    if dir == "" {
        t.common.fatalf("UserCacheDir returned %q; want non-empty path or error", dir)
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = stat(dir)
    if err != nil {
        if is_not_exist(err) {
            t.common.log(err)
            return
        }
        t.common.fatal(err)
    }
    if not fi.is_dir() {
        t.common.fatalf("dir %s is not directory; type = %v", dir, fi.mode())
    }
}

export function test_user_cache_dir_xdg_config_dir_env_var(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" | "darwin" | "plan9" => {
            t.common.skip("$XDG_CACHE_HOME is effective only on Unix systems")
        }
    }
    let (wd, mutable err) = getwd()
    if err != nil {
        t.common.fatal(err)
    }
    t.setenv("XDG_CACHE_HOME", wd)
    let mutable dir: string = ""
    (dir, err) = user_cache_dir()
    if err != nil {
        t.common.fatal(err)
    }
    if dir != wd {
        t.common.fatalf("UserCacheDir returned %q; want the value of $XDG_CACHE_HOME %q", dir, wd)
    }
    t.setenv("XDG_CACHE_HOME", "some-dir")
    (_, err) = user_cache_dir()
    if err == nil {
        t.common.fatal("UserCacheDir succeeded though $XDG_CACHE_HOME contains a relative path")
    }
}

export function test_user_config_dir(mutable t: &testing::T) {
    t.parallel()
    let (dir, mutable err) = user_config_dir()
    if err != nil {
        t.common.skipf("skipping: %v", err)
    }
    if dir == "" {
        t.common.fatalf("UserConfigDir returned %q; want non-empty path or error", dir)
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = stat(dir)
    if err != nil {
        if is_not_exist(err) {
            t.common.log(err)
            return
        }
        t.common.fatal(err)
    }
    if not fi.is_dir() {
        t.common.fatalf("dir %s is not directory; type = %v", dir, fi.mode())
    }
}

export function test_user_config_dir_xdg_config_dir_env_var(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" | "darwin" | "plan9" => {
            t.common.skip("$XDG_CONFIG_HOME is effective only on Unix systems")
        }
    }
    let (wd, mutable err) = getwd()
    if err != nil {
        t.common.fatal(err)
    }
    t.setenv("XDG_CONFIG_HOME", wd)
    let mutable dir: string = ""
    (dir, err) = user_config_dir()
    if err != nil {
        t.common.fatal(err)
    }
    if dir != wd {
        t.common.fatalf("UserConfigDir returned %q; want the value of $XDG_CONFIG_HOME %q", dir, wd)
    }
    t.setenv("XDG_CONFIG_HOME", "some-dir")
    (_, err) = user_config_dir()
    if err == nil {
        t.common.fatal("UserConfigDir succeeded though $XDG_CONFIG_HOME contains a relative path")
    }
}

export function test_user_home_dir(mutable t: &testing::T) {
    t.parallel()
    let (dir, mutable err) = user_home_dir()
    if dir == "" and err == nil {
        t.common.fatal("UserHomeDir returned an empty string but no error")
    }
    if err != nil {
        t.common.skipf("skipping: %v", err)
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = stat(dir)
    if err != nil {
        if is_not_exist(err) {
            t.common.log(err)
            return
        }
        t.common.fatal(err)
    }
    if not fi.is_dir() {
        t.common.fatalf("dir %s is not directory; type = %v", dir, fi.mode())
    }
}

export function test_dir_seek(mutable t: &testing::T) {
    t.parallel()
    let (wd, mutable err) = getwd()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable f: &os::File = nil
    (f, err) = open(wd)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable dirnames1: [string] = nil
    (dirnames1, err) = f.readdirnames(0)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable ret: int64 = 0
    (ret, err) = f.seek(0, 0)
    if err != nil {
        t.common.fatal(err)
    }
    if ret != 0 {
        t.common.fatalf("seek result not zero: %d", ret)
    }
    let mutable dirnames2: [string] = nil
    (dirnames2, err) = f.readdirnames(0)
    if err != nil {
        t.common.fatal(err)
    }
    if dirnames1.length() != dirnames2.length() {
        t.common.fatalf("listings have different lengths: %d and %d\n", dirnames1.length(), dirnames2.length())
    }
    for (i, n1) in dirnames1 {
        let n2 = dirnames2[i]
        if n1 != n2 {
            t.common.fatalf("different name i=%d n1=%s n2=%s\n", i, n1, n2)
        }
    }
}

export function test_readdir_small_seek(mutable t: &testing::T) {
    t.parallel()
    let (wd, mutable err) = getwd()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable df: &os::File = nil
    (df, err) = open(filepath::join(wd, "testdata", "issue37161"))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable names1: [string] = nil
    (names1, err) = df.readdirnames(1)
    if err != nil {
        t.common.fatal(err)
    }
    {
        (_, err) = df.seek(0, 0)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable names2: [string] = nil
    (names2, err) = df.readdirnames(0)
    if err != nil {
        t.common.fatal(err)
    }
    if names2.length() != 3 {
        t.common.fatalf("first names: %v, second names: %v", names1, names2)
    }
}

// is_deadline_exceeded reports whether err is or wraps ErrDeadlineExceeded.
// We also check that the error has a Timeout method that returns true.
function is_deadline_exceeded(err: Error) -> boolean {
    if not is_timeout(err) {
        return false
    }
    if not errors::is(err, err_deadline_exceeded) {
        return false
    }
    return true
}

// Test that opening a file does not change its permissions.  Issue 38225.
export function test_open_file_keeps_permissions(mutable t: &testing::T) {
    t.run("OpenFile", function(t: &testing::T) {
        test_open_file_keeps_permissions_inner(t, open_file)
    })
    t.run("RootOpenFile", function(t: &testing::T) {
        test_open_file_keeps_permissions_inner(t, function(name: string, flag: integer, perm: FileMode) -> (&File, Error) {
            let (dir, file) = filepath::split(name)
            let (mutable r, err) = open_root(dir)
            if err != nil {
                return (nil, err)
            }
            defer r.close()
            return r.open_file(file, flag, perm)
        })
    })
}

function test_open_file_keeps_permissions_inner(mutable t: &testing::T, openf: (string, integer, FileMode) -> (&File, Error)) {
    t.parallel()
    let dir = t.common.temp_dir()
    let name = filepath::join(dir, "x")
    let (mutable f, mutable err) = create(name)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = f.close()
        if err != nil {
            t.common.error(err)
        }
    }
    (f, err) = openf(name, O_WRONLY | O_CREATE | O_TRUNC, 0)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (fi, err) = f.stat()
        if err != nil {
            t.common.error(err)
        } else if fi.mode() & 0o222 == 0 {
            t.common.errorf("f.Stat.Mode after OpenFile is %v, should be writable", fi.mode())
        }
    }
    {
        let err = f.close()
        if err != nil {
            t.common.error(err)
        }
    }
    {
        let (fi, err) = stat(name)
        if err != nil {
            t.common.error(err)
        } else if fi.mode() & 0o222 == 0 {
            t.common.errorf("Stat after OpenFile is %v, should be writable", fi.mode())
        }
    }
}

function force_mft_update_on_windows(mutable t: &testing::T, path: string) {
    t.common.helper()
    if runtime::GOOS != "windows" {
        return
    }
    {
        let err = filepath::walk_dir(path, function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
            if err != nil {
                t.common.fatal(err)
            }
            let mutable info: fs::FileInfo = nil
            (info, err) = d.info()
            if err != nil {
                t.common.fatal(err)
            }
            let mutable stat: os::FileInfo = nil
            (stat, err) = stat(path)
            if err != nil {
                t.common.fatal(err)
            }
            if stat.mod_time() == info.mod_time() {
                return nil
            }
            {
                let err = chtimes(path, stat.mod_time(), stat.mod_time())
                if err != nil {
                    t.common.log(err)
                }
            }
            return nil
        })
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_dir_fs(mutable t: &testing::T) {
    t.parallel()
    test_dir_fs_inner(t, dir_fs("./testdata/dirfs"))
}

export function test_root_dir_fs(mutable t: &testing::T) {
    t.parallel()
    let (mutable r, err) = open_root("./testdata/dirfs")
    if err != nil {
        t.common.fatal(err)
    }
    defer r.close()
    test_dir_fs_inner(t, r.fs())
}

function test_dir_fs_inner(mutable t: &testing::T, fsys: fs::FS) {
    force_mft_update_on_windows(t, "./testdata/dirfs")
    {
        let err = fstest::test_fs(fsys, "a", "b", "dir/x")
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (rdfs, ok) = try_as<fs::ReadDirFS>(fsys)
    if not ok {
        t.common.error("expected DirFS result to implement fs.ReadDirFS")
    }
    {
        let (_, err) = rdfs.read_dir("nonexistent")
        if err == nil {
            t.common.error("fs.ReadDir of nonexistent directory succeeded")
        }
    }
    // Test that the error message does not contain a backslash,
    // and does not contain the DirFS argument.
    const NONESUCH = "dir/nonesuch"
    let (_, mutable err) = fsys.open(NONESUCH)
    if err == nil {
        t.common.error("fs.Open of nonexistent file succeeded")
    } else {
        if not strings::contains(err.error(), NONESUCH) {
            t.common.errorf("error %q does not contain %q", err, NONESUCH)
        }
        if strings::contains((assert_as<&PathError>(err)).path, "testdata") {
            t.common.errorf("error %q contains %q", err, "testdata")
        }
    }
    let d = dir_fs(".")
    (_, err) = d.open("testdata\\dirfs")
    if err == nil {
        t.common.fatalf("Open testdata\\dirfs succeeded")
    }
    (_, err) = d.open("NUL")
    if err == nil {
        t.common.errorf("Open NUL succeeded")
    }
}

export function test_dir_fs_root_dir(mutable t: &testing::T) {
    t.parallel()
    let (mutable cwd, mutable err) = getwd()
    if err != nil {
        t.common.fatal(err)
    }
    cwd = cwd[filepath::volume_name(cwd).length()..]
    cwd = filepath::to_slash(cwd)
    cwd = strings::trim_prefix(cwd, "/")
    let d = dir_fs("/")
    let mutable f: fs::File = nil
    (f, err) = d.open(cwd + "/testdata/dirfs/a")
    if err != nil {
        t.common.fatal(err)
    }
    f.close()
}

export function test_dir_fs_empty_dir(mutable t: &testing::T) {
    t.parallel()
    let d = dir_fs("")
    let (cwd, _) = getwd()
    for path in ["testdata/dirfs/a", filepath::to_slash(cwd) + "/testdata/dirfs/a"] {
        let (_, err) = d.open(path)
        if err == nil {
            t.common.fatalf("DirFS(\"\").Open(%q) succeeded", path)
        }
    }
}

export function test_dir_fs_paths_valid(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.common.skipf("skipping on Windows")
    }
    t.parallel()
    let d = t.common.temp_dir()
    {
        let err = write_file(filepath::join(d, "control.txt"), "Hello, world!" as string as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = write_file(filepath::join(d, "e:xperi\\ment.txt"), "Hello, colon and backslash!" as string as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let fsys = dir_fs(d)
    let err = fs::walk_dir(fsys, ".", function(path: string, e: fs::DirEntry, err: Error) -> Error {
        if fs::valid_path(e.name()) {
            t.common.logf("%q ok", e.name())
        } else {
            t.common.errorf("%q INVALID", e.name())
        }
        return nil
    })
    if err != nil {
        t.common.fatal(err)
    }
}

export function test_read_file_proc(mutable t: &testing::T) {
    t.parallel()
    let name = "/proc/sys/fs/pipe-max-size"
    {
        let (_, err) = stat(name)
        if err != nil {
            t.common.skip(err)
        }
    }
    let (data, err) = read_file(name)
    if err != nil {
        t.common.fatal(err)
    }
    if data.length() == 0 or data[data.length() - 1] != '\n' {
        t.common.fatalf("read %s: not newline-terminated: %q", name, data)
    }
}

export function test_dir_fs_read_file_proc(mutable t: &testing::T) {
    t.parallel()
    let fsys = dir_fs("/")
    let name = "proc/sys/fs/pipe-max-size"
    {
        let (_, err) = fs::stat(fsys, name)
        if err != nil {
            t.common.skip()
        }
    }
    let (data, err) = fs::read_file(fsys, name)
    if err != nil {
        t.common.fatal(err)
    }
    if data.length() == 0 or data[data.length() - 1] != '\n' {
        t.common.fatalf("read %s: not newline-terminated: %q", name, data)
    }
}

export function test_write_string_alloc(mutable t: &testing::T) {
    if runtime::GOOS == "js" {
        t.common.skip("js allocates a lot during File.WriteString")
    }
    let d = t.common.temp_dir()
    let (mutable f, err) = create(filepath::join(d, "whiteboard.txt"))
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let allocs = testing::allocs_per_run(100, function() {
        f.write_string("I will not allocate when passed a string longer than 32 bytes.\n")
    })
    if allocs != 0 {
        t.common.errorf("expected 0 allocs for File.WriteString, got %v", allocs)
    }
}

// Test that it's OK to have parallel I/O and Close on a file.
export function test_file_io_close_race(mutable t: &testing::T) {
    t.parallel()
    let (mutable file, err) = create(filepath::join(t.common.temp_dir(), "test.txt"))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable wg = sync::WaitGroup {}
    wg.go(function() {
        let tmp: [byte; 100] = ([byte; 100])::zero()
        {
            let (_, err) = file.write(tmp[..])
            if err != nil and not errors::is(err, err_closed) {
                t.common.error(err)
            }
        }
    })
    wg.go(function() {
        let tmp: [byte; 100] = ([byte; 100])::zero()
        {
            let (_, err) = file.read(tmp[..])
            if err != nil and err != io::eof and not errors::is(err, err_closed) {
                t.common.error(err)
            }
        }
    })
    wg.go(function() {
        {
            let err = file.close()
            if err != nil {
                t.common.error(err)
            }
        }
    })
    wg.wait()
}

// Test that it's OK to have parallel I/O and Close on a pipe.
export function test_pipe_io_close_race(mutable t: &testing::T) {
    if runtime::GOOS == "js" or runtime::GOOS == "wasip1" {
        t.common.skipf("skipping on %s: no pipes", runtime::GOOS)
    }
    t.parallel()
    let (mutable r, mutable w, err) = pipe()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable wg = sync::WaitGroup {}
    wg.add(3)
    concurrently { function() {
        defer wg.done()
        loop {
            let (n, err) = w.write("hi" as [byte])
            if err != nil {
                when {
                    errors::is(err, err_closed) | strings::contains(err.error(), "broken pipe") | strings::contains(err.error(), "pipe is being closed") | strings::contains(err.error(), "hungup channel") => {
                    }
                    _ => {
                        t.common.error(err)
                    }
                }
                return
            }
            if n != 2 {
                t.common.errorf("wrote %d bytes, expected 2", n)
                return
            }
        }
    }() }
    concurrently { function() {
        defer wg.done()
        loop {
            let buf: [byte; 2] = ([byte; 2])::zero()
            let (n, err) = r.read(buf[..])
            if err != nil {
                if err != io::eof and not errors::is(err, err_closed) {
                    t.common.error(err)
                }
                return
            }
            if n != 2 {
                t.common.errorf("read %d bytes, want 2", n)
            }
        }
    }() }
    concurrently { function() {
        defer wg.done()
        time::sleep(time::MILLISECOND)
        {
            let err = r.close()
            if err != nil {
                t.common.error(err)
            }
        }
        {
            let err = w.close()
            if err != nil {
                t.common.error(err)
            }
        }
    }() }
    wg.wait()
}

// Test that it's OK to call Close concurrently on a pipe.
export function test_pipe_close_race(mutable t: &testing::T) {
    if runtime::GOOS == "js" or runtime::GOOS == "wasip1" {
        t.common.skipf("skipping on %s: no pipes", runtime::GOOS)
    }
    t.parallel()
    let (mutable r, mutable w, err) = pipe()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable wg = sync::WaitGroup {}
    let c = Channel<Error>::new(4)
    let f = function() {
        defer wg.done()
        c.send(r.close())
        c.send(w.close())
    }
    wg.add(2)
    concurrently { f() }
    concurrently { f() }
    let mutable nils = 0
    let mutable errs = 0
    {
        let mutable i = 0
        while i < 4 {
            let err = c.receive()
            if err == nil {
                nils += 1
            } else {
                errs += 1
            }
            i += 1
        }
    }
    if nils != 2 or errs != 2 {
        t.common.errorf("got nils %d errs %d, want 2 2", nils, errs)
    }
}

export function test_random_len(mutable t: &testing::T) {
    for _ in 0..<5 {
        let (dir, err) = mkdir_temp(t.common.temp_dir(), "*")
        if err != nil {
            t.common.fatal(err)
        }
        let base = filepath::base(dir)
        if base.length() > 10 {
            t.common.errorf("MkdirTemp returned len %d: %s", base.length(), base)
        }
    }
    for _ in 0..<5 {
        let (mutable f, err) = create_temp(t.common.temp_dir(), "*")
        if err != nil {
            t.common.fatal(err)
        }
        let base = filepath::base(f.name())
        f.close()
        if base.length() > 10 {
            t.common.errorf("CreateTemp returned len %d: %s", base.length(), base)
        }
    }
}

export function test_copy_fs(mutable t: &testing::T) {
    t.parallel()
    force_mft_update_on_windows(t, "./testdata/dirfs")
    let mutable fsys = dir_fs("./testdata/dirfs")
    let mutable tmp_dir = t.common.temp_dir()
    {
        let err = copy_fs(tmp_dir, fsys)
        if err != nil {
            t.common.fatal("CopyFS:", err)
        }
    }
    force_mft_update_on_windows(t, tmp_dir)
    let mutable tmp_fsys = dir_fs(tmp_dir)
    {
        let err = fstest::test_fs(tmp_fsys, "a", "b", "dir/x")
        if err != nil {
            t.common.fatal("TestFS:", err)
        }
    }
    {
        let err = verify_copy_fs(t, fsys, tmp_fsys)
        if err != nil {
            t.common.fatal("comparing two directories:", err)
        }
    }
    {
        let err = copy_fs(tmp_dir, fsys)
        if not errors::is(err, fs::err_exist) {
            t.common.errorf("CopyFS should have failed and returned error when there is" + "any existing file in the destination directory (in disk filesystem), " + "got: %v, expected any error that indicates <file exists>", err)
        }
    }
    fsys = {
        "william": &fstest::MapFile { "Shakespeare\n" as [byte] },
        "carl": &fstest::MapFile { "Gauss\n" as [byte] },
        "daVinci": &fstest::MapFile { "Leonardo\n" as [byte] },
        "einstein": &fstest::MapFile { "Albert\n" as [byte] },
        "dir/newton": &fstest::MapFile { "Sir Isaac\n" as [byte] },
    }
    tmp_dir = t.common.temp_dir()
    {
        let err = copy_fs(tmp_dir, fsys)
        if err != nil {
            t.common.fatal("CopyFS:", err)
        }
    }
    force_mft_update_on_windows(t, tmp_dir)
    tmp_fsys = dir_fs(tmp_dir)
    {
        let err = fstest::test_fs(tmp_fsys, "william", "carl", "daVinci", "einstein", "dir/newton")
        if err != nil {
            t.common.fatal("TestFS:", err)
        }
    }
    {
        let err = verify_copy_fs(t, fsys, tmp_fsys)
        if err != nil {
            t.common.fatal("comparing two directories:", err)
        }
    }
    {
        let err = copy_fs(tmp_dir, fsys)
        if not errors::is(err, fs::err_exist) {
            t.common.errorf("CopyFS should have failed and returned error when there is" + "any existing file in the destination directory (in memory filesystem), " + "got: %v, expected any error that indicates <file exists>", err)
        }
    }
}

// verify_copy_fs checks the content and permission of each file inside copied FS to ensure
// the copied files satisfy the convention stipulated in CopyFS.
function verify_copy_fs(mutable t: &testing::T, origin_fs: fs::FS, copied_fs: fs::FS) -> Error {
    let test_dir = filepath::join(t.common.temp_dir(), "test")
    {
        let err = mkdir(test_dir, MODE_PERM)
        if err != nil {
            return fmt::errorf("mkdir %q failed: %v", test_dir, err)
        }
    }
    let (dir_stat, mutable err) = stat(test_dir)
    if err != nil {
        return fmt::errorf("stat dir %q failed: %v", test_dir, err)
    }
    let want_dir_mode = dir_stat.mode()
    let mutable f: &os::File = nil
    (f, err) = create(filepath::join(test_dir, "tmp"))
    if err != nil {
        return fmt::errorf("open %q failed: %v", filepath::join(test_dir, "tmp"), err)
    }
    defer f.close()
    let mutable want_file_rw_stat: os::FileInfo = nil
    (want_file_rw_stat, err) = f.stat()
    if err != nil {
        return fmt::errorf("stat file %q failed: %v", f.name(), err)
    }
    let want_file_rw_mode = want_file_rw_stat.mode()
    return fs::walk_dir(origin_fs, ".", function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
        if d.is_dir() {
            if d.name() == "." {
                return nil
            }
            let (dinfo, err) = fs::stat(copied_fs, path)
            if err != nil {
                return err
            }
            if dinfo.mode() != want_dir_mode {
                return fmt::errorf("dir %q mode is %v, want %v", d.name(), dinfo.mode(), want_dir_mode)
            }
            return nil
        }
        let mutable f_info: fs::File = nil
        (f_info, err) = origin_fs.open(path)
        if err != nil {
            return err
        }
        defer f_info.close()
        let mutable copied_info: fs::File = nil
        (copied_info, err) = copied_fs.open(path)
        if err != nil {
            return err
        }
        defer copied_info.close()
        let mutable data: [byte] = nil
        (data, err) = io::read_all(f_info)
        if err != nil {
            return err
        }
        let mutable new_data: [byte] = nil
        (new_data, err) = io::read_all(copied_info)
        if err != nil {
            return err
        }
        if not bytes::equal(data, new_data) {
            return fmt::errorf("file %q content is %s, want %s", path, new_data, data)
        }
        let mutable f_stat: fs::FileInfo = nil
        (f_stat, err) = f_info.stat()
        if err != nil {
            return err
        }
        let mutable copied_stat: fs::FileInfo = nil
        (copied_stat, err) = copied_info.stat()
        if err != nil {
            return err
        }
        if copied_stat.mode() & 0o111 & want_file_rw_mode != f_stat.mode() & 0o111 & want_file_rw_mode {
            return fmt::errorf("file %q execute mode is %v, want %v", path, copied_stat.mode() & 0o111, f_stat.mode() & 0o111)
        }
        let rw_mode = copied_stat.mode() & ~(0o111 as fs::FileMode)
        if rw_mode != want_file_rw_mode {
            return fmt::errorf("file %q rw mode is %v, want %v", path, rw_mode, want_file_rw_stat.mode())
        }
        return nil
    })
}

export function test_copy_fs_with_symlinks(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let tmp_dir = t.common.temp_dir()
    let outside_dir = filepath::join(tmp_dir, "copyfs_out")
    {
        let err = mkdir(outside_dir, 0o755)
        if err != nil {
            t.common.fatalf("Mkdir: %v", err)
        }
    }
    let outside_file = filepath::join(outside_dir, "file.out.txt")
    {
        let err = write_file(outside_file, "Testing CopyFS outside" as [byte], 0o644)
        if err != nil {
            t.common.fatalf("WriteFile: %v", err)
        }
    }
    let inside_dir = filepath::join(tmp_dir, "copyfs_in")
    {
        let err = mkdir(inside_dir, 0o755)
        if err != nil {
            t.common.fatalf("Mkdir: %v", err)
        }
    }
    let inside_file = filepath::join(inside_dir, "file.in.txt")
    {
        let err = write_file(inside_file, "Testing CopyFS inside" as [byte], 0o644)
        if err != nil {
            t.common.fatalf("WriteFile: %v", err)
        }
    }
    let link_in_dir = filepath::join(inside_dir, "in_symlinks")
    {
        let err = mkdir(link_in_dir, 0o755)
        if err != nil {
            t.common.fatalf("Mkdir: %v", err)
        }
    }
    let link_out_dir = filepath::join(inside_dir, "out_symlinks")
    {
        let err = mkdir(link_out_dir, 0o755)
        if err != nil {
            t.common.fatalf("Mkdir: %v", err)
        }
    }
    let out_link_file = filepath::join(link_out_dir, "file.abs.out.link")
    {
        let err = symlink(outside_file, out_link_file)
        if err != nil {
            t.common.fatalf("Symlink: %v", err)
        }
    }
    let (rel_outside_file, mutable err) = filepath::rel(filepath::join(link_out_dir, "."), outside_file)
    if err != nil {
        t.common.fatalf("filepath.Rel: %v", err)
    }
    let rel_out_link_file = filepath::join(link_out_dir, "file.rel.out.link")
    {
        let err = symlink(rel_outside_file, rel_out_link_file)
        if err != nil {
            t.common.fatalf("Symlink: %v", err)
        }
    }
    let mutable rel_inside_file: string = ""
    (rel_inside_file, err) = filepath::rel(filepath::join(link_in_dir, "."), inside_file)
    if err != nil {
        t.common.fatalf("filepath.Rel: %v", err)
    }
    let rel_in_link_file = filepath::join(link_in_dir, "file.rel.in.link")
    {
        let err = symlink(rel_inside_file, rel_in_link_file)
        if err != nil {
            t.common.fatalf("Symlink: %v", err)
        }
    }
    force_mft_update_on_windows(t, inside_dir)
    let fsys = dir_fs(inside_dir)
    let tmp_dup_dir = filepath::join(tmp_dir, "copyfs_dup")
    {
        let err = mkdir(tmp_dup_dir, 0o755)
        if err != nil {
            t.common.fatalf("Mkdir: %v", err)
        }
    }
    {
        let err = copy_fs(tmp_dup_dir, fsys)
        if err != nil {
            t.common.fatalf("CopyFS: %v", err)
        }
    }
    force_mft_update_on_windows(t, tmp_dup_dir)
    let tmp_fsys = dir_fs(tmp_dup_dir)
    {
        let err = fstest::test_fs(tmp_fsys, "file.in.txt", "out_symlinks/file.abs.out.link", "out_symlinks/file.rel.out.link", "in_symlinks/file.rel.in.link")
        if err != nil {
            t.common.fatal("TestFS:", err)
        }
    }
    {
        let err = fs::walk_dir(fsys, ".", function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
            if d.is_dir() {
                return nil
            }
            let mutable fi: fs::FileInfo = nil
            (fi, err) = d.info()
            if err != nil {
                return err
            }
            if filepath::ext(path) == ".link" {
                if fi.mode() & MODE_SYMLINK == 0 {
                    return errors::new("original file " + path + " should be a symlink")
                }
                let (tmpfi, err) = fs::stat(tmp_fsys, path)
                if err != nil {
                    return err
                }
                if tmpfi.mode() & MODE_SYMLINK != 0 {
                    return errors::new("copied file " + path + " should not be a symlink")
                }
            }
            let mutable data: [byte] = nil
            (data, err) = fs::read_file(fsys, path)
            if err != nil {
                return err
            }
            let mutable new_data: [byte] = nil
            (new_data, err) = fs::read_file(tmp_fsys, path)
            if err != nil {
                return err
            }
            if not bytes::equal(data, new_data) {
                return errors::new("file " + path + " contents differ")
            }
            let mutable target: string = ""
            {
                let file_name = filepath::base(path)
                when file_name is {
                    "file.abs.out.link" | "file.rel.out.link" => {
                        target = outside_file
                    }
                    "file.rel.in.link" => {
                        target = inside_file
                    }
                }
            }
            if target.length() > 0 {
                let (target_data, err) = read_file(target)
                if err != nil {
                    return err
                }
                if not bytes::equal(target_data, new_data) {
                    return errors::new("file " + path + " contents differ from target")
                }
            }
            return nil
        })
        if err != nil {
            t.common.fatal("comparing two directories:", err)
        }
    }
}

export function test_append_doesnt_overwrite(t: &testing::T) {
    test_maybe_rooted(t, function(mutable t: &testing::T, mutable r: &Root) {
        let name = "file"
        {
            let err = write_file(name, "hello" as [byte], 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable f: &File = nil
        let mutable err: Error = nil
        if r == nil {
            (f, err) = open_file(name, O_APPEND | O_WRONLY, 0)
        } else {
            (f, err) = r.open_file(name, O_APPEND | O_WRONLY, 0)
        }
        if err != nil {
            t.common.fatal(err)
        }
        {
            let (_, err) = f.write(" world" as [byte])
            if err != nil {
                f.close()
                t.common.fatal(err)
            }
        }
        {
            let err = f.close()
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable got: [byte] = nil
        (got, err) = read_file(name)
        if err != nil {
            t.common.fatal(err)
        }
        let want = "hello world"
        if got as string != want {
            t.common.fatalf("got %q, want %q", got, want)
        }
    })
}

export function test_remove_read_only_file(t: &testing::T) {
    test_maybe_rooted(t, function(mutable t: &testing::T, mutable r: &Root) {
        {
            let err = write_file("file", "1" as [byte], 0)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable err: Error = nil
        if r == nil {
            err = remove("file")
        } else {
            err = r.remove("file")
        }
        if err != nil {
            t.common.fatalf("Remove read-only file: %v", err)
        }
        {
            let (_, err) = stat("file")
            if not is_not_exist(err) {
                t.common.fatalf("Stat read-only file after removal: %v (want IsNotExist)", err)
            }
        }
    })
}

export function test_open_file_dev_null(mutable t: &testing::T) {
    t.parallel()
    let (mutable f, err) = open_file(DEV_NULL, O_WRONLY | O_CREATE | O_TRUNC, 0o644)
    if err != nil {
        t.common.fatalf("OpenFile(DevNull): %v", err)
    }
    f.close()
}

export function test_read_file_contents(mutable t: &testing::T) {
    struct ReadStep {
        buf_size: integer,
        ret_n: integer,
        ret_err: Error,
    }
    let err_foo = errors::new("foo")
    let tests: [struct { name: string, stat_size: int64, want_size: integer, want_err: Error, reads: [ReadStep] }] = [struct { name: string, stat_size: int64, want_size: integer, want_err: Error, reads: [ReadStep] } {
        name: "big-file",
        stat_size: 2000,
        want_size: 2000,
        reads: [ReadStep { buf_size: 2001, ret_n: 21, ret_err: nil }, ReadStep { buf_size: 1980, ret_n: 1979, ret_err: io::eof }],
    }, struct { name: string, stat_size: int64, want_size: integer, want_err: Error, reads: [ReadStep] } {
        name: "small-file",
        stat_size: 100,
        want_size: 100,
        reads: [ReadStep { buf_size: 512, ret_n: 100, ret_err: io::eof }],
    }, struct { name: string, stat_size: int64, want_size: integer, want_err: Error, reads: [ReadStep] } {
        name: "returning-error",
        stat_size: 1000,
        want_size: 50,
        want_err: err_foo,
        reads: [ReadStep { buf_size: 1001, ret_n: 25, ret_err: nil }, ReadStep { ret_n: 25, ret_err: err_foo }],
    }, struct { name: string, stat_size: int64, want_size: integer, want_err: Error, reads: [ReadStep] } {
        name: "proc-file",
        stat_size: 0,
        want_size: 1023,
        reads: [ReadStep { buf_size: 512, ret_n: 512, ret_err: nil }, ReadStep { ret_n: 511, ret_err: io::eof }],
    }, struct { name: string, stat_size: int64, want_size: integer, want_err: Error, reads: [ReadStep] } {
        name: "plan9-iproute-file",
        stat_size: 0,
        want_size: 1032,
        reads: [ReadStep { buf_size: 512, ret_n: 511, ret_err: nil }, ReadStep { ret_n: 511, ret_err: nil }, ReadStep { ret_n: 10, ret_err: io::eof }],
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable remain = tt.reads
            let mutable i = -1
            let (got, err) = export_read_file_contents(tt.stat_size, function(buf: [byte]) -> (integer, Error) {
                i += 1
                t.common.logf("read[%d] with buf size %d", i, buf.length())
                if remain.length() == 0 {
                    t.common.fatalf("unexpected read of length %d after %d expected reads", buf.length(), tt.reads.length())
                }
                if tt.stat_size == 0 and buf.length() < 512 {
                    t.common.fatalf("read[%d] with buf size %d; want at least 512 for 0-sized file", i, buf.length())
                }
                let step = remain[0]
                remain = remain[1..]
                if step.buf_size != 0 and buf.length() != step.buf_size {
                    t.common.fatalf("read[%d] has buffer size %d; want %d", i, buf.length(), step.buf_size)
                }
                return (step.ret_n, step.ret_err)
            })
            if remain.length() > 0 {
                t.common.fatalf("expected %d reads, got %d", tt.reads.length(), i + 1)
            }
            if fmt::sprint(err) != fmt::sprint(tt.want_err) {
                t.common.errorf("got error %v; want %v", err, tt.want_err)
            }
            if got.length() != tt.want_size {
                t.common.errorf("got size %d; want %d", got.length(), tt.want_size)
            }
        })
    }
}
