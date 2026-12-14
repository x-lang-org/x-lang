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
import unsafe as _

//go:linkname test_main os.TestMain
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
        t.fatal("open failed:", err)
    }
    defer function() {
        {
            let err = file.close()
            if err != nil {
                t.error(err)
            }
        }
    }()
    let mutable n: int64 = 0
    (n, err) = io::copy(io::discard, file)
    if err != nil {
        t.fatal(err)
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

//go:linkname new_file_local os.newFile
function new_file_local(mutable t: &testing::T) -> &File {
    let mutable f: &File = nil
    t.helper()
    let mutable err: Error = nil
    (f, err) = create_temp("", "_Go_" + t.name())
    if err != nil {
        t.fatal(err)
    }
    t.cleanup(function() {
        {
            let err = f.close()
            if err != nil and not errors::is(err, err_closed) {
                t.fatal(err)
            }
        }
        {
            let err = remove(f.name())
            if err != nil {
                t.fatal(err)
            }
        }
    })
    return f
}

let sfdir = sysdir.name

let sfname = sysdir.files[0]

//go:linkname test_stat os.TestStat
export function test_stat(mutable t: &testing::T) {
    t.parallel()
    let path = sfdir + "/" + sfname
    let (dir, err) = stat(path)
    if err != nil {
        t.fatal("stat failed:", err)
    }
    if not equal(sfname, dir.name()) {
        t.error("name should be ", sfname, "; is", dir.name())
    }
    let filesize = size(path, t)
    if dir.size() != filesize {
        t.error("size should be", filesize, "; is", dir.size())
    }
}

//go:linkname test_stat_error os.TestStatError
export function test_stat_error(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    let path = "no-such-file"
    let (mutable fi, mutable err) = stat(path)
    if err == nil {
        t.fatal("got nil, want error")
    }
    if fi != nil {
        t.errorf("got %v, want nil", fi)
    }
    {
        let (perr, ok) = try_as<&PathError>(err)
        if not ok {
            t.errorf("got %T, want %T", err, perr)
        }
    }
    testenv::must_have_symlink(t)
    let link = "symlink"
    err = symlink(path, link)
    if err != nil {
        t.fatal(err)
    }
    (fi, err) = stat(link)
    if err == nil {
        t.fatal("got nil, want error")
    }
    if fi != nil {
        t.errorf("got %v, want nil", fi)
    }
    {
        let (perr, ok) = try_as<&PathError>(err)
        if not ok {
            t.errorf("got %T, want %T", err, perr)
        }
    }
}

//go:linkname test_stat_symlink_loop os.TestStatSymlinkLoop
export function test_stat_symlink_loop(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.chdir(t.temp_dir())
    let mutable err = symlink("x", "y")
    if err != nil {
        t.fatal(err)
    }
    defer remove("y")
    err = symlink("y", "x")
    if err != nil {
        t.fatal(err)
    }
    defer remove("x")
    (_, err) = stat("x")
    {
        let (_, ok) = try_as<&fs::PathError>(err)
        if not ok {
            t.errorf("expected *PathError, got %T: %v\n", err, err)
        }
    }
}

//go:linkname test_fstat os.TestFstat
export function test_fstat(mutable t: &testing::T) {
    t.parallel()
    let path = sfdir + "/" + sfname
    let (mutable file, err1) = open(path)
    if err1 != nil {
        t.fatal("open failed:", err1)
    }
    defer file.close()
    let (dir, err2) = file.stat()
    if err2 != nil {
        t.fatal("fstat failed:", err2)
    }
    if not equal(sfname, dir.name()) {
        t.error("name should be ", sfname, "; is", dir.name())
    }
    let filesize = size(path, t)
    if dir.size() != filesize {
        t.error("size should be", filesize, "; is", dir.size())
    }
}

//go:linkname test_lstat os.TestLstat
export function test_lstat(mutable t: &testing::T) {
    t.parallel()
    let path = sfdir + "/" + sfname
    let (dir, err) = lstat(path)
    if err != nil {
        t.fatal("lstat failed:", err)
    }
    if not equal(sfname, dir.name()) {
        t.error("name should be ", sfname, "; is", dir.name())
    }
    if dir.mode() & MODE_SYMLINK == 0 {
        let filesize = size(path, t)
        if dir.size() != filesize {
            t.error("size should be", filesize, "; is", dir.size())
        }
    }
}

//go:linkname test_read0 os.TestRead0
// Read with length 0 should not return EOF.
export function test_read0(mutable t: &testing::T) {
    t.parallel()
    let path = sfdir + "/" + sfname
    let (mutable f, mutable err) = open(path)
    if err != nil {
        t.fatal("open failed:", err)
    }
    defer f.close()
    let mutable b = ([byte])::with_length(0)
    let mutable n: integer = 0
    (n, err) = f.read(b)
    if n != 0 or err != nil {
        t.errorf("Read(0) = %d, %v, want 0, nil", n, err)
    }
    b = ([byte])::with_length(100)
    (n, err) = f.read(b)
    if n <= 0 or err != nil {
        t.errorf("Read(100) = %d, %v, want >0, nil", n, err)
    }
}

//go:linkname test_read_closed os.TestReadClosed
// Reading a closed file should return ErrClosed error
export function test_read_closed(mutable t: &testing::T) {
    t.parallel()
    let path = sfdir + "/" + sfname
    let (mutable file, mutable err) = open(path)
    if err != nil {
        t.fatal("open failed:", err)
    }
    file.close()
    let b = ([byte])::with_length(100)
    (_, err) = file.read(b)
    let (e, ok) = try_as<&PathError>(err)
    if not ok or e.err != err_closed {
        t.fatalf("Read: got %T(%v), want %T(%v)", err, err, e, err_closed)
    }
}

//go:linkname test_readdirnames os.testReaddirnames
function test_readdirnames(dir: string, contents: [string]) -> (&testing::T) -> unit {
    return function(mutable t: &testing::T) {
        t.parallel()
        let (mutable file, err) = open(dir)
        if err != nil {
            t.fatalf("open %q failed: %v", dir, err)
        }
        defer file.close()
        let (s, err2) = file.readdirnames(-1)
        if err2 != nil {
            t.fatalf("Readdirnames %q failed: %v", dir, err2)
        }
        for m in contents {
            let mutable found = false
            for n in s {
                if n == "." or n == ".." {
                    t.errorf("got %q in directory", n)
                }
                if not equal(m, n) {
                    continue
                }
                if found {
                    t.error("present twice:", m)
                }
                found = true
            }
            if not found {
                t.error("could not find", m)
            }
        }
        if s == nil {
            t.error("Readdirnames returned nil instead of empty slice")
        }
    }
}

//go:linkname test_readdir os.testReaddir
function test_readdir(dir: string, contents: [string]) -> (&testing::T) -> unit {
    return function(mutable t: &testing::T) {
        t.parallel()
        let (mutable file, err) = open(dir)
        if err != nil {
            t.fatalf("open %q failed: %v", dir, err)
        }
        defer file.close()
        let (s, err2) = file.readdir(-1)
        if err2 != nil {
            t.fatalf("Readdir %q failed: %v", dir, err2)
        }
        for m in contents {
            let mutable found = false
            for n in s {
                if n.name() == "." or n.name() == ".." {
                    t.errorf("got %q in directory", n.name())
                }
                if not equal(m, n.name()) {
                    continue
                }
                if found {
                    t.error("present twice:", m)
                }
                found = true
            }
            if not found {
                t.error("could not find", m)
            }
        }
        if s == nil {
            t.error("Readdir returned nil instead of empty slice")
        }
    }
}

//go:linkname test_read_dir_inner os.testReadDir
function test_read_dir_inner(dir: string, contents: [string]) -> (&testing::T) -> unit {
    return function(mutable t: &testing::T) {
        t.parallel()
        let (mutable file, err) = open(dir)
        if err != nil {
            t.fatalf("open %q failed: %v", dir, err)
        }
        defer file.close()
        let (s, err2) = file.read_dir(-1)
        if err2 != nil {
            t.fatalf("ReadDir %q failed: %v", dir, err2)
        }
        for m in contents {
            let mutable found = false
            for n in s {
                if n.name() == "." or n.name() == ".." {
                    t.errorf("got %q in directory", n)
                }
                if not equal(m, n.name()) {
                    continue
                }
                if found {
                    t.error("present twice:", m)
                }
                found = true
                let (lstat, mutable err) = lstat(dir + "/" + m)
                if err != nil {
                    t.fatal(err)
                }
                if n.is_dir() != lstat.is_dir() {
                    t.errorf("%s: IsDir=%v, want %v", m, n.is_dir(), lstat.is_dir())
                }
                if n.type() != lstat.mode().type() {
                    t.errorf("%s: IsDir=%v, want %v", m, n.type(), lstat.mode().type())
                }
                let mutable info: fs::FileInfo = nil
                (info, err) = n.info()
                if err != nil {
                    t.errorf("%s: Info: %v", m, err)
                    continue
                }
                if not same_file(info, lstat) {
                    t.errorf("%s: Info: SameFile(info, lstat) = false", m)
                }
            }
            if not found {
                t.error("could not find", m)
            }
        }
        if s == nil {
            t.error("ReadDir returned nil instead of empty slice")
        }
    }
}

//go:linkname test_file_readdirnames os.TestFileReaddirnames
export function test_file_readdirnames(mutable t: &testing::T) {
    t.parallel()
    t.run(".", test_readdirnames(".", dot))
    t.run("sysdir", test_readdirnames(sysdir.name, sysdir.files))
    t.run("TempDir", test_readdirnames(t.temp_dir(), nil))
}

//go:linkname test_file_readdir os.TestFileReaddir
export function test_file_readdir(mutable t: &testing::T) {
    t.parallel()
    t.run(".", test_readdir(".", dot))
    t.run("sysdir", test_readdir(sysdir.name, sysdir.files))
    t.run("TempDir", test_readdir(t.temp_dir(), nil))
}

//go:linkname test_file_read_dir os.TestFileReadDir
export function test_file_read_dir(mutable t: &testing::T) {
    t.parallel()
    t.run(".", test_read_dir_inner(".", dot))
    t.run("sysdir", test_read_dir_inner(sysdir.name, sysdir.files))
    t.run("TempDir", test_read_dir_inner(t.temp_dir(), nil))
}

//go:linkname benchmark_readdirname_inner os.benchmarkReaddirname
function benchmark_readdirname_inner(path: string, mutable b: &testing::B) {
    let mutable nentries: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            let (mutable f, mutable err) = open(path)
            if err != nil {
                b.fatalf("open %q failed: %v", path, err)
            }
            let mutable ns: [string] = nil
            (ns, err) = f.readdirnames(-1)
            f.close()
            if err != nil {
                b.fatalf("readdirnames %q failed: %v", path, err)
            }
            nentries = ns.length()
            i += 1
        }
    }
    b.logf("benchmarkReaddirname %q: %d entries", path, nentries)
}

//go:linkname benchmark_readdir_inner os.benchmarkReaddir
function benchmark_readdir_inner(path: string, mutable b: &testing::B) {
    let mutable nentries: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            let (mutable f, mutable err) = open(path)
            if err != nil {
                b.fatalf("open %q failed: %v", path, err)
            }
            let mutable fs: [os::FileInfo] = nil
            (fs, err) = f.readdir(-1)
            f.close()
            if err != nil {
                b.fatalf("readdir %q failed: %v", path, err)
            }
            nentries = fs.length()
            i += 1
        }
    }
    b.logf("benchmarkReaddir %q: %d entries", path, nentries)
}

//go:linkname benchmark_read_dir_inner os.benchmarkReadDir
function benchmark_read_dir_inner(path: string, mutable b: &testing::B) {
    let mutable nentries: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            let (mutable f, mutable err) = open(path)
            if err != nil {
                b.fatalf("open %q failed: %v", path, err)
            }
            let mutable fs: [os::DirEntry] = nil
            (fs, err) = f.read_dir(-1)
            f.close()
            if err != nil {
                b.fatalf("readdir %q failed: %v", path, err)
            }
            nentries = fs.length()
            i += 1
        }
    }
    b.logf("benchmarkReadDir %q: %d entries", path, nentries)
}

//go:linkname benchmark_readdirname os.BenchmarkReaddirname
export function benchmark_readdirname(b: &testing::B) {
    benchmark_readdirname_inner(".", b)
}

//go:linkname benchmark_readdir os.BenchmarkReaddir
export function benchmark_readdir(b: &testing::B) {
    benchmark_readdir_inner(".", b)
}

//go:linkname benchmark_read_dir os.BenchmarkReadDir
export function benchmark_read_dir(b: &testing::B) {
    benchmark_read_dir_inner(".", b)
}

//go:linkname benchmark_stat os.benchmarkStat
function benchmark_stat(mutable b: &testing::B, path: string) {
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (_, err) = stat(path)
            if err != nil {
                b.fatalf("Stat(%q) failed: %v", path, err)
            }
            i += 1
        }
    }
}

//go:linkname benchmark_lstat os.benchmarkLstat
function benchmark_lstat(mutable b: &testing::B, path: string) {
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (_, err) = lstat(path)
            if err != nil {
                b.fatalf("Lstat(%q) failed: %v", path, err)
            }
            i += 1
        }
    }
}

//go:linkname benchmark_stat_dot os.BenchmarkStatDot
export function benchmark_stat_dot(b: &testing::B) {
    benchmark_stat(b, ".")
}

//go:linkname benchmark_stat_file os.BenchmarkStatFile
export function benchmark_stat_file(b: &testing::B) {
    benchmark_stat(b, filepath::join(runtime::goroot(), "src/os/os_test.go"))
}

//go:linkname benchmark_stat_dir os.BenchmarkStatDir
export function benchmark_stat_dir(b: &testing::B) {
    benchmark_stat(b, filepath::join(runtime::goroot(), "src/os"))
}

//go:linkname benchmark_lstat_dot os.BenchmarkLstatDot
export function benchmark_lstat_dot(b: &testing::B) {
    benchmark_lstat(b, ".")
}

//go:linkname benchmark_lstat_file os.BenchmarkLstatFile
export function benchmark_lstat_file(b: &testing::B) {
    benchmark_lstat(b, filepath::join(runtime::goroot(), "src/os/os_test.go"))
}

//go:linkname benchmark_lstat_dir os.BenchmarkLstatDir
export function benchmark_lstat_dir(b: &testing::B) {
    benchmark_lstat(b, filepath::join(runtime::goroot(), "src/os"))
}

//go:linkname small_readdirnames os.smallReaddirnames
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
            t.fatalf("readdirnames %q failed: %v", file.name(), err)
        }
        if d.length() == 0 {
            t.fatalf("readdirnames %q returned empty slice and no error", file.name())
        }
        names[count] = d[0]
        count += 1
    }
    return names[0..<count]
}

//go:linkname test_readdirnames_one_at_a_time os.TestReaddirnamesOneAtATime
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
                t.fatal(err)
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
        t.fatalf("open %q failed: %v", dir, err)
    }
    defer file.close()
    let (all, err1) = file.readdirnames(-1)
    if err1 != nil {
        t.fatalf("readdirnames %q failed: %v", dir, err1)
    }
    let (mutable file1, err2) = open(dir)
    if err2 != nil {
        t.fatalf("open %q failed: %v", dir, err2)
    }
    defer file1.close()
    let small = small_readdirnames(file1, all.length() + 100, t)
    if small.length() < all.length() {
        t.fatalf("len(small) is %d, less than %d", small.length(), all.length())
    }
    for (i, n) in all {
        if small[i] != n {
            t.errorf("small read %q mismatch: %v", small[i], n)
        }
    }
}

//go:linkname test_readdir_n_values os.TestReaddirNValues
export function test_readdir_n_values(mutable t: &testing::T) {
    if testing::short() {
        t.skip("test.short; skipping")
    }
    t.parallel()
    let dir = t.temp_dir()
    {
        let mutable i = 1
        while i <= 105 {
            let (mutable f, err) = create(filepath::join(dir, fmt::sprintf("%d", i)))
            if err != nil {
                t.fatalf("Create: %v", err)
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
            t.fatalf("Open directory: %v", err)
        }
    }
    let readdir_expect = function(n: integer, want: integer, want_err: Error) {
        t.helper()
        let (fi, err) = d.readdir(n)
        if err != want_err {
            t.fatalf("Readdir of %d got error %v, want %v", n, err, want_err)
        }
        {
            let g = fi.length()
            let e = want
            if g != e {
                t.errorf("Readdir of %d got %d files, want %d", n, g, e)
            }
        }
    }
    let read_dir_expect = function(n: integer, want: integer, want_err: Error) {
        t.helper()
        let (de, err) = d.read_dir(n)
        if err != want_err {
            t.fatalf("ReadDir of %d got error %v, want %v", n, err, want_err)
        }
        {
            let g = de.length()
            let e = want
            if g != e {
                t.errorf("ReadDir of %d got %d files, want %d", n, g, e)
            }
        }
    }
    let readdirnames_expect = function(n: integer, want: integer, want_err: Error) {
        t.helper()
        let (fi, err) = d.readdirnames(n)
        if err != want_err {
            t.fatalf("Readdirnames of %d got error %v, want %v", n, err, want_err)
        }
        {
            let g = fi.length()
            let e = want
            if g != e {
                t.errorf("Readdirnames of %d got %d files, want %d", n, g, e)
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
        t.fatal(err)
    }
    {
        let err = f.close()
        if err != nil {
            t.fatal(err)
        }
    }
}

//go:linkname test_readdir_stat_failures os.TestReaddirStatFailures
export function test_readdir_stat_failures(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping test on %v", runtime::GOOS)
        }
    }
    let mutable xerr: Error = nil
    set_stat_hook(t, function(f: &File, path: string) -> (FileInfo, Error) {
        if xerr != nil and strings::has_suffix(path, "x") {
            return (nil, xerr)
        }
        return (nil, nil)
    })
    let dir = t.temp_dir()
    touch(t, filepath::join(dir, "good1"))
    touch(t, filepath::join(dir, "x"))
    touch(t, filepath::join(dir, "good2"))
    let read_dir = function() -> ([FileInfo], Error) {
        let (mutable d, err) = open(dir)
        if err != nil {
            t.fatal(err)
        }
        defer d.close()
        return d.readdir(-1)
    }
    let must_read_dir = function(test_name: string) -> [FileInfo] {
        let (fis, err) = read_dir()
        if err != nil {
            t.fatalf("%s: Readdir: %v", test_name, err)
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
            t.errorf("initial readdir got %q; want %q", got, want)
        }
    }
    xerr = err_not_exist
    {
        let got = names(must_read_dir("with x disappearing"))
        let want = ["good1", "good2"]
        if not slices::equal(got, want) {
            t.errorf("with x disappearing, got %q; want %q", got, want)
        }
    }
    xerr = errors::new("some real error")
    {
        let (_, err) = read_dir()
        if err != xerr {
            t.errorf("with a non-ErrNotExist error, got error %v; want %v", err, xerr)
        }
    }
}

//go:linkname test_readdir_of_file os.TestReaddirOfFile
// Readdir on a regular file should fail.
export function test_readdir_of_file(mutable t: &testing::T) {
    t.parallel()
    let (mutable f, mutable err) = create_temp(t.temp_dir(), "_Go_ReaddirOfFile")
    if err != nil {
        t.fatal(err)
    }
    f.write("foo" as [byte])
    f.close()
    let mutable reg: &os::File = nil
    (reg, err) = open(f.name())
    if err != nil {
        t.fatal(err)
    }
    defer reg.close()
    let mutable names: [string] = nil
    (names, err) = reg.readdirnames(-1)
    if err == nil {
        t.error("Readdirnames succeeded; want non-nil error")
    }
    {
        let (pe, ok) = errors::as_type<&PathError>(err)
        if not ok or pe.path != f.name() {
            t.errorf("Readdirnames returned %q; want a PathError with path %q", err, f.name())
        }
    }
    if names.length() > 0 {
        t.errorf("unexpected dir names in regular file: %q", names)
    }
}

//go:linkname test_hard_link os.TestHardLink
export function test_hard_link(t: &testing::T) {
    test_maybe_rooted(t, test_hard_link_inner)
}

//go:linkname test_hard_link_inner os.testHardLink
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
        t.fatalf("open %q failed: %v", to, err)
    }
    {
        err = file.close()
        if err != nil {
            t.errorf("close %q failed: %v", to, err)
        }
    }
    err = link(to, from)
    if err != nil {
        t.fatalf("link %q, %q failed: %v", to, from, err)
    }
    let none = "hardlinktestnone"
    err = link(none, none)
    {
        let (mutable lerr, ok) = try_as<&LinkError>(err)
        if not ok or lerr.error() == "" {
            t.errorf("link %q, %q failed to return a valid error", none, none)
        }
    }
    let mutable tostat: os::FileInfo = nil
    (tostat, err) = stat(to)
    if err != nil {
        t.fatalf("stat %q failed: %v", to, err)
    }
    let mutable fromstat: os::FileInfo = nil
    (fromstat, err) = stat(from)
    if err != nil {
        t.fatalf("stat %q failed: %v", from, err)
    }
    if not same_file(tostat, fromstat) {
        t.errorf("link %q, %q did not create hard link", to, from)
    }
    err = link(to, from)
    {
        let err = err
        when err is {
            &LinkError as err => {
                if err.op != op {
                    t.errorf("Link(%q, %q) err.Op = %q; want %q", to, from, err.op, op)
                }
                if err.old != to {
                    t.errorf("Link(%q, %q) err.Old = %q; want %q", to, from, err.old, to)
                }
                if err.new != from {
                    t.errorf("Link(%q, %q) err.New = %q; want %q", to, from, err.new, from)
                }
                if not is_exist(err.err) {
                    t.errorf("Link(%q, %q) err.Err = %q; want %q", to, from, err.err, "file exists error")
                }
            }
            nil => {
                t.errorf("link %q, %q: expected error, got nil", from, to)
            }
            _ => {
                t.errorf("link %q, %q: expected %T, got %T %v", from, to, &LinkError {}, err, err)
            }
        }
    }
}

//go:linkname test_symlink os.TestSymlink
export function test_symlink(t: &testing::T) {
    test_maybe_rooted(t, test_symlink_inner)
}

//go:linkname test_symlink_inner os.testSymlink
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
        t.fatalf("Create(%q) failed: %v", to, err)
    }
    {
        err = file.close()
        if err != nil {
            t.errorf("Close(%q) failed: %v", to, err)
        }
    }
    err = symlink(to, from)
    if err != nil {
        t.fatalf("Symlink(%q, %q) failed: %v", to, from, err)
    }
    let mutable tostat: os::FileInfo = nil
    (tostat, err) = lstat(to)
    if err != nil {
        t.fatalf("Lstat(%q) failed: %v", to, err)
    }
    if tostat.mode() & MODE_SYMLINK != 0 {
        t.fatalf("Lstat(%q).Mode()&ModeSymlink = %v, want 0", to, tostat.mode() & MODE_SYMLINK)
    }
    let mutable fromstat: os::FileInfo = nil
    (fromstat, err) = stat(from)
    if err != nil {
        t.fatalf("Stat(%q) failed: %v", from, err)
    }
    if not same_file(tostat, fromstat) {
        t.errorf("Symlink(%q, %q) did not create symlink", to, from)
    }
    (fromstat, err) = lstat(from)
    if err != nil {
        t.fatalf("Lstat(%q) failed: %v", from, err)
    }
    if fromstat.mode() & MODE_SYMLINK == 0 {
        t.fatalf("Lstat(%q).Mode()&ModeSymlink = 0, want %v", from, MODE_SYMLINK)
    }
    (fromstat, err) = stat(from)
    if err != nil {
        t.fatalf("Stat(%q) failed: %v", from, err)
    }
    if fromstat.name() != from {
        t.errorf("Stat(%q).Name() = %q, want %q", from, fromstat.name(), from)
    }
    if fromstat.mode() & MODE_SYMLINK != 0 {
        t.fatalf("Stat(%q).Mode()&ModeSymlink = %v, want 0", from, fromstat.mode() & MODE_SYMLINK)
    }
    let mutable s: string = ""
    (s, err) = readlink(from)
    if err != nil {
        t.fatalf("Readlink(%q) failed: %v", from, err)
    }
    if s != to {
        t.fatalf("Readlink(%q) = %q, want %q", from, s, to)
    }
    (file, err) = open(from)
    if err != nil {
        t.fatalf("Open(%q) failed: %v", from, err)
    }
    file.close()
}

//go:linkname test_long_symlink os.TestLongSymlink
export function test_long_symlink(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.chdir(t.temp_dir())
    let mutable s = "0123456789abcdef"
    s = s + s + s + s + s + s + s + s + s + s + s + s + s + s + s
    let from = "longsymlinktestfrom"
    let mutable err = symlink(s, from)
    if err != nil {
        t.fatalf("symlink %q, %q failed: %v", s, from, err)
    }
    let mutable r: string = ""
    (r, err) = readlink(from)
    if err != nil {
        t.fatalf("readlink %q failed: %v", from, err)
    }
    if r != s {
        t.fatalf("after symlink %q != %q", r, s)
    }
}

//go:linkname test_rename os.TestRename
export function test_rename(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    let from = "renamefrom"
    let to = "renameto"
    let (mutable file, mutable err) = create(from)
    if err != nil {
        t.fatalf("open %q failed: %v", from, err)
    }
    {
        err = file.close()
        if err != nil {
            t.errorf("close %q failed: %v", from, err)
        }
    }
    err = rename(from, to)
    if err != nil {
        t.fatalf("rename %q, %q failed: %v", to, from, err)
    }
    (_, err) = stat(to)
    if err != nil {
        t.errorf("stat %q failed: %v", to, err)
    }
}

//go:linkname test_rename_overwrite_dest os.TestRenameOverwriteDest
export function test_rename_overwrite_dest(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    let from = "renamefrom"
    let to = "renameto"
    let to_data = "to" as [byte]
    let from_data = "from" as [byte]
    let mutable err = write_file(to, to_data, 0o777)
    if err != nil {
        t.fatalf("write file %q failed: %v", to, err)
    }
    err = write_file(from, from_data, 0o777)
    if err != nil {
        t.fatalf("write file %q failed: %v", from, err)
    }
    err = rename(from, to)
    if err != nil {
        t.fatalf("rename %q, %q failed: %v", to, from, err)
    }
    (_, err) = stat(from)
    if err == nil {
        t.errorf("from file %q still exists", from)
    }
    if err != nil and not is_not_exist(err) {
        t.fatalf("stat from: %v", err)
    }
    let mutable to_fi: os::FileInfo = nil
    (to_fi, err) = stat(to)
    if err != nil {
        t.fatalf("stat %q failed: %v", to, err)
    }
    if to_fi.size() != from_data.length() as int64 {
        t.errorf("\"to\" size = %d; want %d (old \"from\" size)", to_fi.size(), from_data.length())
    }
}

//go:linkname test_rename_failed os.TestRenameFailed
export function test_rename_failed(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    let from = "renamefrom"
    let to = "renameto"
    let err = rename(from, to)
    {
        let err = err
        when err is {
            &LinkError as err => {
                if err.op != "rename" {
                    t.errorf("rename %q, %q: err.Op: want %q, got %q", from, to, "rename", err.op)
                }
                if err.old != from {
                    t.errorf("rename %q, %q: err.Old: want %q, got %q", from, to, from, err.old)
                }
                if err.new != to {
                    t.errorf("rename %q, %q: err.New: want %q, got %q", from, to, to, err.new)
                }
            }
            nil => {
                t.errorf("rename %q, %q: expected error, got nil", from, to)
            }
            _ => {
                t.errorf("rename %q, %q: expected %T, got %T %v", from, to, &LinkError {}, err, err)
            }
        }
    }
}

//go:linkname test_rename_not_existing os.TestRenameNotExisting
export function test_rename_not_existing(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    let from = "doesnt-exist"
    let to = "dest"
    mkdir(to, 0o777)
    {
        let err = rename(from, to)
        if not is_not_exist(err) {
            t.errorf("Rename(%q, %q) = %v; want an IsNotExist error", from, to, err)
        }
    }
}

//go:linkname test_rename_to_dir_failed os.TestRenameToDirFailed
export function test_rename_to_dir_failed(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    let from = "renamefrom"
    let to = "renameto"
    mkdir(from, 0o777)
    mkdir(to, 0o777)
    let err = rename(from, to)
    {
        let err = err
        when err is {
            &LinkError as err => {
                if err.op != "rename" {
                    t.errorf("rename %q, %q: err.Op: want %q, got %q", from, to, "rename", err.op)
                }
                if err.old != from {
                    t.errorf("rename %q, %q: err.Old: want %q, got %q", from, to, from, err.old)
                }
                if err.new != to {
                    t.errorf("rename %q, %q: err.New: want %q, got %q", from, to, to, err.new)
                }
            }
            nil => {
                t.errorf("rename %q, %q: expected error, got nil", from, to)
            }
            _ => {
                t.errorf("rename %q, %q: expected %T, got %T %v", from, to, &LinkError {}, err, err)
            }
        }
    }
}

//go:linkname test_rename_case_difference os.TestRenameCaseDifference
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
            t.chdir(t.temp_dir())
            {
                let err = test.create()
                if err != nil {
                    t.fatalf("failed to create test file: %s", err)
                }
            }
            {
                let (_, err) = stat(to)
                if err != nil {
                    if is_not_exist(err) {
                        t.skipf("case sensitive filesystem")
                    }
                    t.fatalf("stat %q, got: %q", to, err)
                }
            }
            {
                let err = rename(from, to)
                if err != nil {
                    t.fatalf("unexpected error when renaming from %q to %q: %s", from, to, err)
                }
            }
            let (mutable fd, mutable err) = open(".")
            if err != nil {
                t.fatalf("Open .: %s", err)
            }
            let mutable dir_names: [string] = nil
            (dir_names, err) = fd.readdirnames(-1)
            fd.close()
            if err != nil {
                t.fatalf("readdirnames: %s", err)
            }
            {
                let dir_names_len = dir_names.length()
                if dir_names_len != 1 {
                    t.fatalf("unexpected dirNames len, got %d, want %d", dir_names_len, 1)
                }
            }
            if dir_names[0] != to {
                t.errorf("unexpected name, got %q, want %q", dir_names[0], to)
            }
        })
    }
}

//go:linkname test_start_process_inner os.testStartProcess
function test_start_process_inner(dir: string, cmd: string, args: [string], expect: string) -> (&testing::T) -> unit {
    return function(mutable t: &testing::T) {
        t.parallel()
        let (mutable r, mutable w, mutable err) = pipe()
        if err != nil {
            t.fatalf("Pipe: %v", err)
        }
        defer r.close()
        let attr = &ProcAttr { dir: dir, files: [nil, w, stderr] }
        let mutable p: &os::Process = nil
        (p, err) = start_process(cmd, args, attr)
        if err != nil {
            t.fatalf("StartProcess: %v", err)
        }
        w.close()
        let mutable b = strings::Builder {}
        io::copy(&b, r)
        let output = b.string()
        let (fi1, _) = stat(strings::trim_space(output))
        let (fi2, _) = stat(expect)
        if not same_file(fi1, fi2) {
            t.errorf("exec %q returned %q wanted %q", strings::join([cmd].extend(args), " "), output, expect)
        }
        p.wait()
    }
}

//go:linkname test_start_process os.TestStartProcess
export function test_start_process(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    t.parallel()
    let mutable dir: string = ""
    let mutable cmd: string = ""
    let mutable args: [string] = nil
    when runtime::GOOS is {
        "android" => {
            t.skip("android doesn't have /bin/pwd")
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
                t.fatalf("Can't find pwd: %v", err)
            }
            dir = "/"
            args = []
            t.logf("Testing with %v", cmd)
        }
    }
    let (cmddir, cmdbase) = filepath::split(cmd)
    args = [cmdbase].extend(args)
    t.run("absolute", test_start_process_inner(dir, cmd, args, dir))
    t.run("relative", test_start_process_inner(cmddir, cmdbase, args, cmddir))
}

//go:linkname check_mode os.checkMode
function check_mode(mutable t: &testing::T, path: string, mode: FileMode) {
    let (dir, err) = stat(path)
    if err != nil {
        t.fatalf("Stat %q (looking for mode %#o): %s", path, mode, err)
    }
    if dir.mode() & MODE_PERM != mode {
        t.errorf("Stat %q: mode %#o want %#o", path, dir.mode(), mode)
    }
}

//go:linkname test_chmod os.TestChmod
export function test_chmod(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("Chmod is not supported on " + runtime::GOOS)
    }
    t.parallel()
    let mutable f = new_file_local(t)
    let mutable fm = 0o456 as FileMode
    if runtime::GOOS == "windows" {
        fm = 0o444 as FileMode
    }
    {
        let err = chmod(f.name(), fm)
        if err != nil {
            t.fatalf("chmod %s %#o: %s", f.name(), fm, err)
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
            t.fatalf("chmod %s %#o: %s", f.name(), fm, err)
        }
    }
    check_mode(t, f.name(), fm)
}

//go:linkname check_size os.checkSize
function check_size(mutable t: &testing::T, mutable f: &File, size: int64) {
    t.helper()
    let (dir, err) = f.stat()
    if err != nil {
        t.fatalf("Stat %q (looking for size %d): %s", f.name(), size, err)
    }
    if dir.size() != size {
        t.errorf("Stat %q: size %d want %d", f.name(), dir.size(), size)
    }
}

//go:linkname test_f_truncate os.TestFTruncate
export function test_f_truncate(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file_local(t)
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

//go:linkname test_truncate os.TestTruncate
export function test_truncate(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file_local(t)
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

//go:linkname test_truncate_nonexistent_file os.TestTruncateNonexistentFile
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
    let path = filepath::join(t.temp_dir(), "nonexistent")
    let mutable err = truncate(path, 1)
    assert_path_error(t, path, err)
    (_, err) = stat(path)
    assert_path_error(t, path, err)
}

//go:linkname has_noatime os.hasNoatime
let has_noatime = sync::once_value(function() -> boolean {
    if runtime::GOOS != "netbsd" {
        return false
    }
    let (mounts, _) = read_file("/proc/mounts")
    return bytes::contains(mounts, "noatime" as [byte])
})

//go:linkname test_chtimes os.TestChtimes
export function test_chtimes(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file_local(t)
    f.close()
    test_chtimes_inner(t, f.name())
}

//go:linkname test_chtimes_omit os.TestChtimesOmit
export function test_chtimes_omit(mutable t: &testing::T) {
    t.parallel()
    test_chtimes_omit_inner(t, true, false)
    test_chtimes_omit_inner(t, false, true)
    test_chtimes_omit_inner(t, true, true)
    test_chtimes_omit_inner(t, false, false)
}

//go:linkname test_chtimes_omit_inner os.testChtimesOmit
function test_chtimes_omit_inner(mutable t: &testing::T, omit_at: boolean, omit_mt: boolean) {
    t.logf("omit atime: %v, mtime: %v", omit_at, omit_mt)
    let mutable file = new_file_local(t)
    let name = file.name()
    let mutable err = file.close()
    if err != nil {
        t.error(err)
    }
    let mutable fs: os::FileInfo = nil
    (fs, err) = stat(name)
    if err != nil {
        t.fatal(err)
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
            t.error(err)
        }
    }
    (fs, err) = stat(name)
    if err != nil {
        t.error(err)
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
                    t.log(errormsg)
                    t.log("Known DragonFly BSD issue (won't work when both times are omitted); ignoring.")
                } else {
                    t.log(errormsg)
                    t.log("Known DragonFly BSD issue (atime not supported on hammer2); ignoring.")
                }
            }
            "netbsd" => {
                if not omit_at and has_noatime() {
                    t.log(errormsg)
                    t.log("Known NetBSD issue (atime not changed on fs mounted with noatime); ignoring.")
                } else {
                    t.error(errormsg)
                }
            }
            _ => {
                t.error(errormsg)
            }
        }
    }
    if not got_mtime.equal(want_mtime) {
        let errormsg = fmt::sprintf("mtime mismatch, got: %q, want: %q", got_mtime, want_mtime)
        when runtime::GOOS is {
            "dragonfly" => {
                if omit_at and omit_mt {
                    t.log(errormsg)
                    t.log("Known DragonFly BSD issue (won't work when both times are omitted); ignoring.")
                } else {
                    t.error(errormsg)
                }
            }
            _ => {
                t.error(errormsg)
            }
        }
    }
}

//go:linkname test_chtimes_dir os.TestChtimesDir
export function test_chtimes_dir(mutable t: &testing::T) {
    t.parallel()
    test_chtimes_inner(t, t.temp_dir())
}

//go:linkname test_chtimes_inner os.testChtimes
function test_chtimes_inner(mutable t: &testing::T, name: string) {
    let (mutable st, mutable err) = stat(name)
    if err != nil {
        t.fatalf("Stat %s: %s", name, err)
    }
    let pre_stat = st
    let at = atime(pre_stat)
    let mt = pre_stat.mod_time()
    err = chtimes(name, at.add(-time::SECOND), mt.add(-time::SECOND))
    if err != nil {
        t.fatalf("Chtimes %s: %s", name, err)
    }
    (st, err) = stat(name)
    if err != nil {
        t.fatalf("second Stat %s: %s", name, err)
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
                    t.log(errormsg)
                    t.log("Known NetBSD issue (atime not changed on fs mounted with noatime); ignoring.")
                } else {
                    t.error(errormsg)
                }
            }
            _ => {
                t.error(errormsg)
            }
        }
    }
    if not pmt.before(mt) {
        t.errorf("ModTime didn't go backwards; was=%v, after=%v", mt, pmt)
    }
}

//go:linkname test_chtimes_to_unix_zero os.TestChtimesToUnixZero
export function test_chtimes_to_unix_zero(mutable t: &testing::T) {
    let mutable file = new_file_local(t)
    let fn = file.name()
    {
        let (_, err) = file.write("hi" as [byte])
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = file.close()
        if err != nil {
            t.fatal(err)
        }
    }
    let unix_zero = time::unix(0, 0)
    {
        let err = chtimes(fn, unix_zero, unix_zero)
        if err != nil {
            t.fatalf("Chtimes failed: %v", err)
        }
    }
    let (st, err) = stat(fn)
    if err != nil {
        t.fatal(err)
    }
    {
        let mt = st.mod_time()
        if mt != unix_zero {
            t.errorf("mtime is %v, want %v", mt, unix_zero)
        }
    }
}

//go:linkname test_file_chdir os.TestFileChdir
export function test_file_chdir(mutable t: &testing::T) {
    let (wd, mutable err) = getwd()
    if err != nil {
        t.fatalf("Getwd: %s", err)
    }
    t.chdir(".")
    let mutable fd: &os::File = nil
    (fd, err) = open(".")
    if err != nil {
        t.fatalf("Open .: %s", err)
    }
    defer fd.close()
    {
        let err = chdir("/")
        if err != nil {
            t.fatalf("Chdir /: %s", err)
        }
    }
    {
        let err = fd.chdir()
        if err != nil {
            t.fatalf("fd.Chdir: %s", err)
        }
    }
    let mutable wd_new: string = ""
    (wd_new, err) = getwd()
    if err != nil {
        t.fatalf("Getwd: %s", err)
    }
    let mutable wd_info: os::FileInfo = nil
    (wd_info, err) = fd.stat()
    if err != nil {
        t.fatal(err)
    }
    let mutable new_info: os::FileInfo = nil
    (new_info, err) = stat(wd_new)
    if err != nil {
        t.fatal(err)
    }
    if not same_file(wd_info, new_info) {
        t.fatalf("fd.Chdir failed: got %s, want %s", wd_new, wd)
    }
}

//go:linkname test_file_chdir_testlog os.TestFileChdirTestlog
// test_file_chdir_testlog verifies that (*File).Chdir notifies the testlog,
// just like os.Chdir does. cmd/go's test cache relies on every working
// directory change being recorded so that relative paths logged by later
// Open/Stat calls can be resolved against the correct directory.
export function test_file_chdir_testlog(mutable t: &testing::T) {
    if getenv("GO_TEST_FILE_CHDIR_TESTLOG") == "1" {
        let (mutable fd, err) = open(".")
        if err != nil {
            t.fatalf("Open .: %s", err)
        }
        defer fd.close()
        {
            let err = chdir(temp_dir())
            if err != nil {
                t.fatalf("Chdir: %s", err)
            }
        }
        {
            let err = fd.chdir()
            if err != nil {
                t.fatalf("fd.Chdir: %s", err)
            }
        }
        return
    }
    testenv::must_have_exec(t)
    let exe = testenv::executable(t)
    let logfile = filepath::join(t.temp_dir(), "testlog.txt")
    let mutable cmd = testenv::command(t, exe, "-test.run=^TestFileChdirTestlog$", "-test.testlogfile=" + logfile)
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_TEST_FILE_CHDIR_TESTLOG=1")
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("helper failed: %v\n%s", err, out)
        }
    }
    let (data, err) = read_file(logfile)
    if err != nil {
        t.fatal(err)
    }
    let mutable chdirs = 0
    for line in strings::split(data as string, "\n") {
        if strings::has_prefix(line, "chdir ") {
            chdirs += 1
        }
    }
    if chdirs < 2 {
        t.fatalf("got %d chdir testlog entries, want at least 2; testlog:\n%s", chdirs, data)
    }
}

//go:linkname test_chdir_and_getwd os.TestChdirAndGetwd
export function test_chdir_and_getwd(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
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
            for dir in [t.temp_dir(), t.temp_dir()] {
                let (dir, err) = filepath::eval_symlinks(dir)
                if err != nil {
                    t.fatalf("EvalSymlinks: %v", err)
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
                        t.errorf("Open %s: %s", d, err1)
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
                    t.fatalf("Chdir %s: %s", d, err)
                }
                if err1 != nil {
                    t.fatalf("Getwd in %s: %s", d, err1)
                }
                if not equal(pwd, d) {
                    t.fatalf("Getwd returned %q want %q", pwd, d)
                }
            }
            mode += 1
        }
    }
}

//go:linkname test_prog_wide_chdir os.TestProgWideChdir
// Test that Chdir+Getwd is program-wide.
export function test_prog_wide_chdir(mutable t: &testing::T) {
    const N = 10
    let mutable wg = sync::WaitGroup {}
    let hold = Channel<struct {}>::new()
    let done = Channel<struct {}>::new()
    let mutable d = t.temp_dir()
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
                    t.error(err)
                    return
                }
                let mutable pwd: string = ""
                (pwd, err) = getwd()
                if err != nil {
                    t.errorf("Getwd: %v", err)
                    return
                }
                if pwd != d {
                    t.errorf("Getwd() = %q, want %q", pwd, d)
                    return
                }
                let mutable f1: os::FileInfo = nil
                (f1, err) = stat(pwd)
                if err != nil {
                    t.error(err)
                    return
                }
                if not same_file(f0, f1) {
                    t.errorf("Samefile(Stat(\".\"), Getwd()) reports false (%s != %s)", f0.name(), f1.name())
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
            t.fatalf("Chdir: %v", err)
        }
    }
    (d, err) = getwd()
    if err != nil {
        t.fatalf("Getwd: %v", err)
    }
    hold.close()
    wg.wait()
}

//go:linkname test_seek os.TestSeek
export function test_seek(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file_local(t)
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
            t.errorf("#%d: Seek(%v, %v) = %v, %v want %v, nil", i, tt.in, tt.whence, off, err, tt.out)
        }
    }
}

//go:linkname test_seek_error os.TestSeekError
export function test_seek_error(mutable t: &testing::T) {
    when runtime::GOOS is {
        "js" | "plan9" | "wasip1" => {
            t.skipf("skipping test on %v", runtime::GOOS)
        }
    }
    t.parallel()
    let (mutable r, mutable w, mutable err) = pipe()
    if err != nil {
        t.fatal(err)
    }
    (_, err) = r.seek(0, 0)
    if err == nil {
        t.fatal("Seek on pipe should fail")
    }
    {
        let (perr, ok) = try_as<&PathError>(err)
        if not ok or perr.err != syscall::ESPIPE {
            t.errorf("Seek returned error %v, want &PathError{Err: syscall.ESPIPE}", err)
        }
    }
    (_, err) = w.seek(0, 0)
    if err == nil {
        t.fatal("Seek on pipe should fail")
    }
    {
        let (perr, ok) = try_as<&PathError>(err)
        if not ok or perr.err != syscall::ESPIPE {
            t.errorf("Seek returned error %v, want &PathError{Err: syscall.ESPIPE}", err)
        }
    }
}

//go:linkname test_open_error os.TestOpenError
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

//go:linkname test_open_error_inner os.testOpenError
function test_open_error_inner(mutable t: &testing::T, dir: string, rooted: boolean) {
    t.parallel()
    let mutable r: &Root = nil
    if rooted {
        let mutable err: Error = nil
        (r, err) = open_root(dir)
        if err != nil {
            t.fatal(err)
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
            t.errorf("%v succeeded", name)
            f.close()
            continue
        }
        let (perr, ok) = try_as<&PathError>(err)
        if not ok {
            t.errorf("%v returns error of %T type; want *PathError", name, err)
        }
        if perr.err != tt.error {
            if runtime::GOOS == "plan9" {
                let syscall_err_str = perr.err.error()
                let expected_err_str = strings::replace(tt.error.error(), "file ", "", 1)
                if not strings::has_suffix(syscall_err_str, expected_err_str) {
                    if tt.error == syscall::EISDIR and (strings::has_suffix(syscall_err_str, syscall::EPERM.error()) or strings::has_suffix(syscall_err_str, syscall::EACCES.error())) {
                        continue
                    }
                    t.errorf("%v = _, %q; want suffix %q", name, syscall_err_str, expected_err_str)
                }
                continue
            }
            if runtime::GOOS == "dragonfly" {
                if tt.error == syscall::EISDIR and perr.err == syscall::EACCES {
                    continue
                }
            }
            t.errorf("%v = _, %q; want %q", name, perr.err.error(), tt.error.error())
        }
    }
}

//go:linkname test_open_no_name os.TestOpenNoName
export function test_open_no_name(mutable t: &testing::T) {
    let (mutable f, err) = open("")
    if err == nil {
        f.close()
        t.fatal("Open(\"\") succeeded")
    }
}

//go:linkname run_bin_hostname os.runBinHostname
function run_bin_hostname(mutable t: &testing::T) -> string {
    let (mutable r, mutable w, mutable err) = pipe()
    if err != nil {
        t.fatal(err)
    }
    defer r.close()
    let mutable path: string = ""
    (path, err) = exec::look_path("hostname")
    if err != nil {
        if errors::is(err, exec::err_not_found) {
            t.skip("skipping test; test requires hostname but it does not exist")
        }
        t.fatal(err)
    }
    let mutable argv = ["hostname"]
    if runtime::GOOS == "aix" {
        argv = ["hostname", "-s"]
    }
    let mutable p: &os::Process = nil
    (p, err) = start_process(path, argv, &ProcAttr { files: [nil, w, stderr] })
    if err != nil {
        t.fatal(err)
    }
    w.close()
    let mutable b = strings::Builder {}
    io::copy(&b, r)
    (_, err) = p.wait()
    if err != nil {
        t.fatalf("run hostname Wait: %v", err)
    }
    err = p.kill()
    if err == nil {
        t.errorf("expected an error from Kill running 'hostname'")
    }
    let mutable output = b.string()
    {
        let n = output.length()
        if n > 0 and output[n - 1] == '\n' {
            output = output[0..<n - 1]
        }
    }
    if output == "" {
        t.fatalf("/bin/hostname produced no output")
    }
    return output
}

//go:linkname test_windows_hostname os.testWindowsHostname
function test_windows_hostname(mutable t: &testing::T, hostname: string) {
    let mutable cmd = testenv::command(t, "hostname")
    let (out, err) = cmd.output()
    if err != nil {
        t.fatalf("Failed to execute hostname command: %v %s", err, out)
    }
    let want = strings::trim(out as string, "\r\n")
    if hostname != want {
        t.fatalf("Hostname() = %q != system hostname of %q", hostname, want)
    }
}

//go:linkname test_hostname os.TestHostname
export function test_hostname(mutable t: &testing::T) {
    t.parallel()
    let (hostname, err) = hostname()
    if err != nil {
        t.fatal(err)
    }
    if hostname == "" {
        t.fatal("Hostname returned empty string and no error")
    }
    if strings::contains(hostname, "\x00") {
        t.fatalf("unexpected zero byte in hostname: %q", hostname)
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
            t.errorf("Hostname() = %q, want %q", hostname, want)
        }
    }
}

//go:linkname test_read_at os.TestReadAt
export function test_read_at(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file_local(t)
    const DATA = "hello, world\n"
    io::write_string(f, DATA)
    let b = ([byte])::with_length(5)
    let (n, err) = f.read_at(b, 7)
    if err != nil or n != b.length() {
        t.fatalf("ReadAt 7: %d, %v", n, err)
    }
    if b as string != "world" {
        t.fatalf("ReadAt 7: have %q want %q", b as string, "world")
    }
}

//go:linkname test_read_at_offset os.TestReadAtOffset
// Verify that ReadAt doesn't affect seek offset.
// In the Plan 9 kernel, there used to be a bug in the implementation of
// the pread syscall, where the channel offset was erroneously updated after
// calling pread on a file.
export function test_read_at_offset(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file_local(t)
    const DATA = "hello, world\n"
    io::write_string(f, DATA)
    f.seek(0, 0)
    let b = ([byte])::with_length(5)
    let (mutable n, mutable err) = f.read_at(b, 7)
    if err != nil or n != b.length() {
        t.fatalf("ReadAt 7: %d, %v", n, err)
    }
    if b as string != "world" {
        t.fatalf("ReadAt 7: have %q want %q", b as string, "world")
    }
    (n, err) = f.read(b)
    if err != nil or n != b.length() {
        t.fatalf("Read: %d, %v", n, err)
    }
    if b as string != "hello" {
        t.fatalf("Read: have %q want %q", b as string, "hello")
    }
}

//go:linkname test_read_at_negative_offset os.TestReadAtNegativeOffset
// Verify that ReadAt doesn't allow negative offset.
export function test_read_at_negative_offset(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file_local(t)
    const DATA = "hello, world\n"
    io::write_string(f, DATA)
    f.seek(0, 0)
    let b = ([byte])::with_length(5)
    let (n, err) = f.read_at(b, -10)
    const WANTSUB = "negative offset"
    if not strings::contains(fmt::sprint(err), WANTSUB) or n != 0 {
        t.errorf("ReadAt(-10) = %v, %v; want 0, ...%q...", n, err, WANTSUB)
    }
}

//go:linkname test_write_at os.TestWriteAt
export function test_write_at(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file_local(t)
    const DATA = "hello, world"
    io::write_string(f, DATA)
    let (mutable n, mutable err) = f.write_at("WOR" as [byte], 7)
    if err != nil or n != 3 {
        t.fatalf("WriteAt 7: %d, %v", n, err)
    }
    (n, err) = io::write_string(f, "!")
    if err != nil or n != 1 {
        t.fatal(err)
    }
    let mutable got: [byte] = nil
    (got, err) = read_file(f.name())
    if err != nil {
        t.fatalf("ReadFile %s: %v", f.name(), err)
    }
    let want = "hello, WORld!"
    if got as string != want {
        t.fatalf("after write: have %q want %q", got as string, want)
    }
}

//go:linkname test_write_at_concurrent os.TestWriteAtConcurrent
export function test_write_at_concurrent(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file_local(t)
    io::write_string(f, "0000000000")
    let mutable wg = sync::WaitGroup {}
    for i in 0..<10 {
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            let (mutable n, mutable err) = f.write_at(strconv::itoa(i) as [byte], i as int64)
            if err != nil or n != 1 {
                t.errorf("WriteAt %d: %d, %v", i, n, err)
            }
            (n, err) = io::write_string(f, "!")
            if err != nil or n != 1 {
                t.error(err)
            }
        }() }
    }
    wg.wait()
    let (got, err) = read_file(f.name())
    if err != nil {
        t.fatalf("ReadFile %s: %v", f.name(), err)
    }
    let want = "0123456789!!!!!!!!!!"
    if got as string != want {
        t.fatalf("after write: have %q want %q", got as string, want)
    }
}

//go:linkname test_write_at_negative_offset os.TestWriteAtNegativeOffset
// Verify that WriteAt doesn't allow negative offset.
export function test_write_at_negative_offset(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file_local(t)
    let (n, err) = f.write_at("WORLD" as [byte], -10)
    const WANTSUB = "negative offset"
    if not strings::contains(fmt::sprint(err), WANTSUB) or n != 0 {
        t.errorf("WriteAt(-10) = %v, %v; want 0, ...%q...", n, err, WANTSUB)
    }
}

//go:linkname test_write_at_in_append_mode os.TestWriteAtInAppendMode
// Verify that WriteAt doesn't work in append mode.
export function test_write_at_in_append_mode(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    let (mutable f, mutable err) = open_file("write_at_in_append_mode.txt", O_APPEND | O_CREATE, 0o666)
    if err != nil {
        t.fatalf("OpenFile: %v", err)
    }
    defer f.close()
    (_, err) = f.write_at("" as [byte], 1)
    if err != err_write_at_in_append_mode {
        t.fatalf("f.WriteAt returned %v, expected %v", err, err_write_at_in_append_mode)
    }
}

//go:linkname write_file_local os.writeFile
function write_file_local(mutable t: &testing::T, mutable r: &Root, fname: string, flag: integer, text: string) -> string {
    t.helper()
    let mutable f: &File = nil
    let mutable err: Error = nil
    if r == nil {
        (f, err) = open_file(fname, flag, 0o666)
    } else {
        (f, err) = r.open_file(fname, flag, 0o666)
    }
    if err != nil {
        t.fatalf("Open: %v", err)
    }
    let mutable n: integer = 0
    (n, err) = io::write_string(f, text)
    if err != nil {
        t.fatalf("WriteString: %d, %v", n, err)
    }
    f.close()
    let mutable data: [byte] = nil
    (data, err) = read_file(fname)
    if err != nil {
        t.fatalf("ReadFile: %v", err)
    }
    return data as string
}

//go:linkname test_append os.TestAppend
export function test_append(t: &testing::T) {
    test_maybe_rooted(t, function(mutable t: &testing::T, r: &Root) {
        const F = "append.txt"
        let mutable s = write_file_local(t, r, F, O_CREATE | O_TRUNC | O_RDWR, "new")
        if s != "new" {
            t.fatalf("writeFile: have %q want %q", s, "new")
        }
        s = write_file_local(t, r, F, O_APPEND | O_RDWR, "|append")
        if s != "new|append" {
            t.fatalf("writeFile: have %q want %q", s, "new|append")
        }
        s = write_file_local(t, r, F, O_CREATE | O_APPEND | O_RDWR, "|append")
        if s != "new|append|append" {
            t.fatalf("writeFile: have %q want %q", s, "new|append|append")
        }
        let err = remove(F)
        if err != nil {
            t.fatalf("Remove: %v", err)
        }
        s = write_file_local(t, r, F, O_CREATE | O_APPEND | O_RDWR, "new&append")
        if s != "new&append" {
            t.fatalf("writeFile: after append have %q want %q", s, "new&append")
        }
        s = write_file_local(t, r, F, O_CREATE | O_RDWR, "old")
        if s != "old&append" {
            t.fatalf("writeFile: after create have %q want %q", s, "old&append")
        }
        s = write_file_local(t, r, F, O_CREATE | O_TRUNC | O_RDWR, "new")
        if s != "new" {
            t.fatalf("writeFile: after truncate have %q want %q", s, "new")
        }
    })
}

//go:linkname test_file_permissions os.TestFilePermissions
// test_file_permissions tests setting Unix permission bits on file creation.
export function test_file_permissions(mutable t: &testing::T) {
    if getuid() == 0 {
        t.skip("skipping test when running as root")
    }
    for test in [struct { name: string, mode: os::FileMode } { name: "r", mode: 0o444 }, struct { name: string, mode: os::FileMode } { name: "w", mode: 0o222 }, struct { name: string, mode: os::FileMode } { name: "rw", mode: 0o666 }] {
        t.run(test.name, function(mutable t: &testing::T) {
            when runtime::GOOS is {
                "windows" => {
                    if test.mode & 0o444 == 0 {
                        t.skip("write-only files not supported on " + runtime::GOOS)
                    }
                }
                "wasip1" => {
                    t.skip("file permissions not supported on " + runtime::GOOS)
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
                    t.fatal(err)
                }
                f.close()
                let mutable b: [byte] = nil
                (b, err) = read_file(FILENAME)
                if test.mode & 0o444 != 0 {
                    if err != nil {
                        t.errorf("ReadFile = %v; want success", err)
                    }
                } else {
                    if err == nil {
                        t.errorf("ReadFile = %q, <nil>; want failure", b as string)
                    }
                }
                (_, err) = stat(FILENAME)
                if err != nil {
                    t.errorf("Stat = %v; want success", err)
                }
                err = write_file(FILENAME, nil, 0o666)
                if test.mode & 0o222 != 0 {
                    if err != nil {
                        t.errorf("WriteFile = %v; want success", err)
                        let (b, err) = read_file(FILENAME)
                        t.errorf("ReadFile: %v", err)
                        t.errorf("file contents: %q", b)
                    }
                } else {
                    if err == nil {
                        t.errorf("WriteFile(%q) = <nil>; want failure", FILENAME)
                        let (st, mutable err) = stat(FILENAME)
                        if err == nil {
                            t.errorf("mode: %s", st.mode())
                        }
                        let mutable b: [byte] = nil
                        (b, err) = read_file(FILENAME)
                        t.errorf("ReadFile: %v", err)
                        t.errorf("file contents: %q", b)
                    }
                }
            })
        })
    }
}

//go:linkname test_open_file_create_excl_dangling_symlink os.TestOpenFileCreateExclDanglingSymlink
export function test_open_file_create_excl_dangling_symlink(t: &testing::T) {
    testenv::must_have_symlink(t)
    test_maybe_rooted(t, function(mutable t: &testing::T, mutable r: &Root) {
        const LINK = "link"
        {
            let err = symlink("does_not_exist", LINK)
            if err != nil {
                t.fatal(err)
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
            t.errorf("OpenFile of a dangling symlink with O_CREATE|O_EXCL = %v, want ErrExist", err)
        }
        {
            let (_, err) = stat(LINK)
            if err == nil {
                t.errorf("OpenFile of a dangling symlink with O_CREATE|O_EXCL created a file")
            }
        }
    })
}

//go:linkname test_file_rdwr_flags os.TestFileRDWRFlags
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
                        t.fatal(err)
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
                    t.fatal(err)
                }
                defer f.close()
                let mutable got: [byte] = nil
                (got, err) = io::read_all(f)
                if test.flag == O_WRONLY {
                    if err == nil {
                        t.errorf("read file: %q, %v; want error", got, err)
                    }
                } else {
                    if err != nil or not bytes::equal(got, content) {
                        t.errorf("read file: %q, %v; want %q, <nil>", got, err, content)
                    }
                }
                {
                    let (_, err) = f.seek(0, 0)
                    if err != nil {
                        t.fatalf("f.Seek: %v", err)
                    }
                }
                let newcontent = "CONTENT" as [byte]
                (_, err) = f.write(newcontent)
                if test.flag == O_RDONLY {
                    if err == nil {
                        t.errorf("write file: succeeded, want error")
                    }
                } else {
                    if err != nil {
                        t.errorf("write file: %v, want success", err)
                    }
                }
                f.close()
                (got, err) = read_file(FILENAME)
                if err != nil {
                    t.fatal(err)
                }
                let mutable want = content
                if test.flag != O_RDONLY {
                    want = newcontent
                }
                if not bytes::equal(got, want) {
                    t.fatalf("after write, file contains %q, want %q", got, want)
                }
            })
        })
    }
}

//go:linkname test_stat_dir_with_trailing_slash os.TestStatDirWithTrailingSlash
export function test_stat_dir_with_trailing_slash(mutable t: &testing::T) {
    t.parallel()
    let mutable path = t.temp_dir()
    {
        let (_, err) = stat(path)
        if err != nil {
            t.fatalf("stat %s failed: %s", path, err)
        }
    }
    path += "/"
    {
        let (_, err) = stat(path)
        if err != nil {
            t.fatalf("stat %s failed: %s", path, err)
        }
    }
}

//go:linkname test_nil_process_state_string os.TestNilProcessStateString
export function test_nil_process_state_string(mutable t: &testing::T) {
    let mutable ps: &ProcessState = nil
    let s = ps.string()
    if s != "<nil>" {
        t.errorf("(*ProcessState)(nil).String() = %q, want %q", s, "<nil>")
    }
}

//go:linkname test_same_file os.TestSameFile
export function test_same_file(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    let (mutable fa, mutable err) = create("a")
    if err != nil {
        t.fatalf("Create(a): %v", err)
    }
    fa.close()
    let mutable fb: &os::File = nil
    (fb, err) = create("b")
    if err != nil {
        t.fatalf("Create(b): %v", err)
    }
    fb.close()
    let mutable ia1: os::FileInfo = nil
    (ia1, err) = stat("a")
    if err != nil {
        t.fatalf("Stat(a): %v", err)
    }
    let mutable ia2: os::FileInfo = nil
    (ia2, err) = stat("a")
    if err != nil {
        t.fatalf("Stat(a): %v", err)
    }
    if not same_file(ia1, ia2) {
        t.errorf("files should be same")
    }
    let mutable ib: os::FileInfo = nil
    (ib, err) = stat("b")
    if err != nil {
        t.fatalf("Stat(b): %v", err)
    }
    if same_file(ia1, ib) {
        t.errorf("files should be different")
    }
}

//go:linkname test_dev_null_file_info os.testDevNullFileInfo
function test_dev_null_file_info(mutable t: &testing::T, statname: string, dev_null_name: string, fi: FileInfo) {
    let pre = fmt::sprintf("%s(%q): ", statname, dev_null_name)
    if fi.size() != 0 {
        t.errorf(pre + "wrong file size have %d want 0", fi.size())
    }
    if fi.mode() & MODE_DEVICE == 0 {
        t.errorf(pre + "wrong file mode %q: ModeDevice is not set", fi.mode())
    }
    if fi.mode() & MODE_CHAR_DEVICE == 0 {
        t.errorf(pre + "wrong file mode %q: ModeCharDevice is not set", fi.mode())
    }
    if fi.mode().is_regular() {
        t.errorf(pre + "wrong file mode %q: IsRegular returns true", fi.mode())
    }
}

//go:linkname test_dev_null_file_inner os.testDevNullFile
function test_dev_null_file_inner(mutable t: &testing::T, dev_null_name: string) {
    let (mutable f, mutable err) = open(dev_null_name)
    if err != nil {
        t.fatalf("Open(%s): %v", dev_null_name, err)
    }
    defer f.close()
    let mutable fi: os::FileInfo = nil
    (fi, err) = f.stat()
    if err != nil {
        t.fatalf("Stat(%s): %v", dev_null_name, err)
    }
    test_dev_null_file_info(t, "f.Stat", dev_null_name, fi)
    (fi, err) = stat(dev_null_name)
    if err != nil {
        t.fatalf("Stat(%s): %v", dev_null_name, err)
    }
    test_dev_null_file_info(t, "Stat", dev_null_name, fi)
}

//go:linkname test_dev_null_file os.TestDevNullFile
export function test_dev_null_file(mutable t: &testing::T) {
    t.parallel()
    test_dev_null_file_inner(t, DEV_NULL)
    if runtime::GOOS == "windows" {
        test_dev_null_file_inner(t, "./nul")
        test_dev_null_file_inner(t, "//./nul")
    }
}

//go:linkname test_large_write os.testLargeWrite
let test_large_write = flag::bool_val("large_write", false, "run TestLargeWriteToConsole test that floods console with output")

//go:linkname test_large_write_to_console os.TestLargeWriteToConsole
export function test_large_write_to_console(mutable t: &testing::T) {
    if not (*test_large_write) {
        t.skip("skipping console-flooding test; enable with -large_write")
    }
    let mutable b = ([byte])::with_length(32000)
    for i in 0..<b.length() {
        b[i] = '.'
    }
    b[b.length() - 1] = '\n'
    let (mutable n, mutable err) = stdout.write(b)
    if err != nil {
        t.fatalf("Write to os.Stdout failed: %v", err)
    }
    if n != b.length() {
        t.errorf("Write to os.Stdout should return %d; got %d", b.length(), n)
    }
    (n, err) = stderr.write(b)
    if err != nil {
        t.fatalf("Write to os.Stderr failed: %v", err)
    }
    if n != b.length() {
        t.errorf("Write to os.Stderr should return %d; got %d", b.length(), n)
    }
}

//go:linkname test_stat_dir_mode_exec os.TestStatDirModeExec
export function test_stat_dir_mode_exec(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("Chmod is not supported on " + runtime::GOOS)
    }
    t.parallel()
    const MODE = 0o111
    let path = t.temp_dir()
    {
        let err = chmod(path, 0o777)
        if err != nil {
            t.fatalf("Chmod %q 0777: %v", path, err)
        }
    }
    let (dir, err) = stat(path)
    if err != nil {
        t.fatalf("Stat %q (looking for mode %#o): %s", path, MODE, err)
    }
    if dir.mode() & MODE != MODE {
        t.errorf("Stat %q: mode %#o want %#o", path, dir.mode() & MODE, MODE)
    }
}

//go:linkname test_stat_stdin os.TestStatStdin
export function test_stat_stdin(mutable t: &testing::T) {
    when runtime::GOOS is {
        "android" | "plan9" => {
            t.skipf("%s doesn't have /bin/sh", runtime::GOOS)
        }
    }
    if getenv("GO_WANT_HELPER_PROCESS") == "1" {
        let (st, err) = stdin.stat()
        if err != nil {
            t.fatalf("Stat failed: %v", err)
        }
        fmt::println(st.mode() & MODE_NAMED_PIPE)
        exit(0)
    }
    t.parallel()
    let exe = testenv::executable(t)
    let (fi, mutable err) = stdin.stat()
    if err != nil {
        t.fatal(err)
    }
    {
        let mode = fi.mode()
        when {
            mode & MODE_CHAR_DEVICE != 0 and mode & MODE_DEVICE != 0 => {
            }
            mode & MODE_NAMED_PIPE != 0 => {
            }
            _ => {
                t.fatalf("unexpected Stdin mode (%v), want ModeCharDevice or ModeNamedPipe", mode)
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
        t.fatalf("Failed to spawn child process: %v %q", err, output as string)
    }
    if output.length() < 1 or output[0] != 'p' {
        t.fatalf("Child process reports stdin is not pipe '%v'", output as string)
    }
}

//go:linkname test_stat_relative_symlink os.TestStatRelativeSymlink
export function test_stat_relative_symlink(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let target = filepath::join(tmpdir, "target")
    let (mutable f, mutable err) = create(target)
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    let mutable st: os::FileInfo = nil
    (st, err) = f.stat()
    if err != nil {
        t.fatal(err)
    }
    let link = filepath::join(tmpdir, "link")
    err = symlink(filepath::base(target), link)
    if err != nil {
        t.fatal(err)
    }
    let mutable st1: os::FileInfo = nil
    (st1, err) = stat(link)
    if err != nil {
        t.fatal(err)
    }
    if not same_file(st, st1) {
        t.error("Stat doesn't follow relative symlink")
    }
    if runtime::GOOS == "windows" {
        remove(link)
        err = symlink(target[filepath::volume_name(target).length()..], link)
        if err != nil {
            t.fatal(err)
        }
        let (st1, err) = stat(link)
        if err != nil {
            t.fatal(err)
        }
        if not same_file(st, st1) {
            t.error("Stat doesn't follow relative symlink")
        }
    }
}

//go:linkname test_read_at_eof os.TestReadAtEOF
export function test_read_at_eof(mutable t: &testing::T) {
    t.parallel()
    let mutable f = new_file_local(t)
    let (_, err) = f.read_at(([byte])::with_length(10), 0)
    when err is {
        io::eof => {
        }
        nil => {
            t.fatalf("ReadAt succeeded")
        }
        _ => {
            t.fatalf("ReadAt failed: %s", err)
        }
    }
}

//go:linkname test_long_path os.TestLongPath
export function test_long_path(mutable t: &testing::T) {
    t.parallel()
    let mutable tmpdir = t.temp_dir()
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
                    t.fatalf("MkdirAll failed: %v", err)
                }
            }
            let data = "hello world\n" as [byte]
            {
                let err = write_file(sized_temp_dir + "/foo.txt", data, 0o644)
                if err != nil {
                    t.fatalf("os.WriteFile() failed: %v", err)
                }
            }
            {
                let err = rename(sized_temp_dir + "/foo.txt", sized_temp_dir + "/bar.txt")
                if err != nil {
                    t.fatalf("Rename failed: %v", err)
                }
            }
            let mtime = time::now().truncate(time::MINUTE)
            {
                let err = chtimes(sized_temp_dir + "/bar.txt", mtime, mtime)
                if err != nil {
                    t.fatalf("Chtimes failed: %v", err)
                }
            }
            let mutable names = ["bar.txt"]
            if testenv::has_symlink() {
                {
                    let err = symlink(sized_temp_dir + "/bar.txt", sized_temp_dir + "/symlink.txt")
                    if err != nil {
                        t.fatalf("Symlink failed: %v", err)
                    }
                }
                names = names.appending("symlink.txt")
            }
            if testenv::has_link() {
                {
                    let err = link(sized_temp_dir + "/bar.txt", sized_temp_dir + "/link.txt")
                    if err != nil {
                        t.fatalf("Link failed: %v", err)
                    }
                }
                names = names.appending("link.txt")
            }
            for want_size in [data.length() as int64, 0] {
                for name in names {
                    let path = sized_temp_dir + "/" + name
                    let (dir, mutable err) = stat(path)
                    if err != nil {
                        t.fatalf("Stat(%q) failed: %v", path, err)
                    }
                    let filesize = size(path, t)
                    if dir.size() != filesize or filesize != want_size {
                        t.errorf("Size(%q) is %d, len(ReadFile()) is %d, want %d", path, dir.size(), filesize, want_size)
                    }
                    if runtime::GOOS != "wasip1" {
                        err = chmod(path, dir.mode())
                        if err != nil {
                            t.fatalf("Chmod(%q) failed: %v", path, err)
                        }
                    }
                }
                {
                    let err = truncate(sized_temp_dir + "/bar.txt", 0)
                    if err != nil {
                        t.fatalf("Truncate failed: %v", err)
                    }
                }
            }
        })
    }
}

//go:linkname test_kill_process os.testKillProcess
function test_kill_process(mutable t: &testing::T, process_killer: (&Process) -> unit) {
    t.parallel()
    let mutable cmd = testenv::command(t, testenv::executable(t))
    cmd.env = cmd.environ().appending("GO_OS_TEST_DRAIN_STDIN=1")
    let (stdout, mutable err) = cmd.stdout_pipe()
    if err != nil {
        t.fatal(err)
    }
    let mutable stdin: io::WriteCloser = nil
    (stdin, err) = cmd.stdin_pipe()
    if err != nil {
        t.fatal(err)
    }
    err = cmd.start()
    if err != nil {
        t.fatalf("Failed to start test process: %v", err)
    }
    defer function() {
        {
            let err = cmd.wait()
            if err == nil {
                t.errorf("Test process succeeded, but expected to fail")
            }
        }
        stdin.close()
    }()
    io::copy(io::discard, stdout)
    process_killer(cmd.process)
}

//go:linkname test_kill_start_process os.TestKillStartProcess
export function test_kill_start_process(mutable t: &testing::T) {
    test_kill_process(t, function(mutable p: &Process) {
        let err = p.kill()
        if err != nil {
            t.fatalf("Failed to kill test process: %v", err)
        }
    })
}

//go:linkname test_getppid os.TestGetppid
export function test_getppid(mutable t: &testing::T) {
    if runtime::GOOS == "plan9" {
        t.skipf("skipping test on plan9; see issue 8206")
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
        t.fatalf("Failed to spawn child process: %v %q", err, output as string)
    }
    let child_ppid = output as string
    let our_pid = fmt::sprintf("%d", getpid())
    if child_ppid != our_pid {
        t.fatalf("Child process reports parent process id '%v', expected '%v'", child_ppid, our_pid)
    }
}

//go:linkname test_kill_find_process os.TestKillFindProcess
export function test_kill_find_process(mutable t: &testing::T) {
    test_kill_process(t, function(p: &Process) {
        let (mutable p2, mutable err) = find_process(p.pid)
        if err != nil {
            t.fatalf("Failed to find test process: %v", err)
        }
        err = p2.kill()
        if err != nil {
            t.fatalf("Failed to kill test process: %v", err)
        }
    })
}

//go:linkname nil_file_method_tests os.nilFileMethodTests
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

//go:linkname test_nil_file_methods os.TestNilFileMethods
// Test that all File methods give ErrInvalid if the receiver is nil.
export function test_nil_file_methods(mutable t: &testing::T) {
    t.parallel()
    for tt in nil_file_method_tests {
        let file: &File = nil
        let got = tt.f(file)
        if got != err_invalid {
            t.errorf("%v should fail when f is nil; got %v", tt.name, got)
        }
    }
}

//go:linkname mkdir_tree os.mkdirTree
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
                    t.fatal(err)
                }
            }
            mkdir_tree(t, dir, level, max)
            i += 1
        }
    }
}

//go:linkname test_remove_all_race os.TestRemoveAllRace
// Test that simultaneous RemoveAll do not report an error.
// As long as it gets removed, we should be happy.
export function test_remove_all_race(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.skip("skipping on windows")
    }
    if runtime::GOOS == "dragonfly" {
        testenv::skip_flaky(t, 52301)
    }
    let n = runtime::gomaxprocs(16)
    defer runtime::gomaxprocs(n)
    let root = t.temp_dir()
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
                    t.errorf("unexpected error: %T, %q", err, err)
                }
            }() }
            i += 1
        }
    }
    hold.close()
    wg.wait()
}

//go:linkname test_pipe_threads os.TestPipeThreads
// Test that reading from a pipe doesn't use up a thread.
export function test_pipe_threads(mutable t: &testing::T) {
    when runtime::GOOS is {
        "aix" => {
            t.skip("skipping on aix; issue 70131")
        }
        "illumos" | "solaris" => {
            t.skip("skipping on Solaris and illumos; issue 19111")
        }
        "windows" => {
            t.skip("skipping on Windows; issue 19098")
        }
        "plan9" => {
            t.skip("skipping on Plan 9; does not support runtime poller")
        }
        "js" => {
            t.skip("skipping on js; no support for os.Pipe")
        }
        "wasip1" => {
            t.skip("skipping on wasip1; no support for os.Pipe")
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
                t.fatal(err)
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
                        t.error(err)
                    }
                }
                {
                    let err = r[i].close()
                    if err != nil {
                        t.error(err)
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
                    t.error(err)
                }
            }
            {
                let err = w[i].close()
                if err != nil {
                    t.error(err)
                }
            }
            cdone.receive()
            i += 1
        }
    }
}

//go:linkname test_double_close_error_inner os.testDoubleCloseError
function test_double_close_error_inner(path: string) -> (&testing::T) -> unit {
    return function(mutable t: &testing::T) {
        t.parallel()
        let (mutable file, err) = open(path)
        if err != nil {
            t.fatal(err)
        }
        {
            let err = file.close()
            if err != nil {
                t.fatalf("unexpected error from Close: %v", err)
            }
        }
        {
            let err = file.close()
            if err == nil {
                t.error("second Close did not fail")
            } else {
                {
                    let (pe, ok) = try_as<&PathError>(err)
                    if not ok {
                        t.errorf("second Close: got %T, want %T", err, pe)
                    } else if pe.err != err_closed {
                        t.errorf("second Close: got %q, want %q", pe.err, err_closed)
                    } else {
                        t.logf("second close returned expected error %q", err)
                    }
                }
            }
        }
    }
}

//go:linkname test_double_close_error os.TestDoubleCloseError
export function test_double_close_error(mutable t: &testing::T) {
    t.parallel()
    t.run("file", test_double_close_error_inner(filepath::join(sfdir, sfname)))
    t.run("dir", test_double_close_error_inner(sfdir))
}

//go:linkname test_user_cache_dir os.TestUserCacheDir
export function test_user_cache_dir(mutable t: &testing::T) {
    t.parallel()
    let (dir, mutable err) = user_cache_dir()
    if err != nil {
        t.skipf("skipping: %v", err)
    }
    if dir == "" {
        t.fatalf("UserCacheDir returned %q; want non-empty path or error", dir)
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = stat(dir)
    if err != nil {
        if is_not_exist(err) {
            t.log(err)
            return
        }
        t.fatal(err)
    }
    if not fi.is_dir() {
        t.fatalf("dir %s is not directory; type = %v", dir, fi.mode())
    }
}

//go:linkname test_user_cache_dir_xdg_config_dir_env_var os.TestUserCacheDirXDGConfigDirEnvVar
export function test_user_cache_dir_xdg_config_dir_env_var(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" | "darwin" | "plan9" => {
            t.skip("$XDG_CACHE_HOME is effective only on Unix systems")
        }
    }
    let (wd, mutable err) = getwd()
    if err != nil {
        t.fatal(err)
    }
    t.setenv("XDG_CACHE_HOME", wd)
    let mutable dir: string = ""
    (dir, err) = user_cache_dir()
    if err != nil {
        t.fatal(err)
    }
    if dir != wd {
        t.fatalf("UserCacheDir returned %q; want the value of $XDG_CACHE_HOME %q", dir, wd)
    }
    t.setenv("XDG_CACHE_HOME", "some-dir")
    (_, err) = user_cache_dir()
    if err == nil {
        t.fatal("UserCacheDir succeeded though $XDG_CACHE_HOME contains a relative path")
    }
}

//go:linkname test_user_config_dir os.TestUserConfigDir
export function test_user_config_dir(mutable t: &testing::T) {
    t.parallel()
    let (dir, mutable err) = user_config_dir()
    if err != nil {
        t.skipf("skipping: %v", err)
    }
    if dir == "" {
        t.fatalf("UserConfigDir returned %q; want non-empty path or error", dir)
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = stat(dir)
    if err != nil {
        if is_not_exist(err) {
            t.log(err)
            return
        }
        t.fatal(err)
    }
    if not fi.is_dir() {
        t.fatalf("dir %s is not directory; type = %v", dir, fi.mode())
    }
}

//go:linkname test_user_config_dir_xdg_config_dir_env_var os.TestUserConfigDirXDGConfigDirEnvVar
export function test_user_config_dir_xdg_config_dir_env_var(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" | "darwin" | "plan9" => {
            t.skip("$XDG_CONFIG_HOME is effective only on Unix systems")
        }
    }
    let (wd, mutable err) = getwd()
    if err != nil {
        t.fatal(err)
    }
    t.setenv("XDG_CONFIG_HOME", wd)
    let mutable dir: string = ""
    (dir, err) = user_config_dir()
    if err != nil {
        t.fatal(err)
    }
    if dir != wd {
        t.fatalf("UserConfigDir returned %q; want the value of $XDG_CONFIG_HOME %q", dir, wd)
    }
    t.setenv("XDG_CONFIG_HOME", "some-dir")
    (_, err) = user_config_dir()
    if err == nil {
        t.fatal("UserConfigDir succeeded though $XDG_CONFIG_HOME contains a relative path")
    }
}

//go:linkname test_user_home_dir os.TestUserHomeDir
export function test_user_home_dir(mutable t: &testing::T) {
    t.parallel()
    let (dir, mutable err) = user_home_dir()
    if dir == "" and err == nil {
        t.fatal("UserHomeDir returned an empty string but no error")
    }
    if err != nil {
        t.skipf("skipping: %v", err)
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = stat(dir)
    if err != nil {
        if is_not_exist(err) {
            t.log(err)
            return
        }
        t.fatal(err)
    }
    if not fi.is_dir() {
        t.fatalf("dir %s is not directory; type = %v", dir, fi.mode())
    }
}

//go:linkname test_dir_seek os.TestDirSeek
export function test_dir_seek(mutable t: &testing::T) {
    t.parallel()
    let (wd, mutable err) = getwd()
    if err != nil {
        t.fatal(err)
    }
    let mutable f: &os::File = nil
    (f, err) = open(wd)
    if err != nil {
        t.fatal(err)
    }
    let mutable dirnames1: [string] = nil
    (dirnames1, err) = f.readdirnames(0)
    if err != nil {
        t.fatal(err)
    }
    let mutable ret: int64 = 0
    (ret, err) = f.seek(0, 0)
    if err != nil {
        t.fatal(err)
    }
    if ret != 0 {
        t.fatalf("seek result not zero: %d", ret)
    }
    let mutable dirnames2: [string] = nil
    (dirnames2, err) = f.readdirnames(0)
    if err != nil {
        t.fatal(err)
    }
    if dirnames1.length() != dirnames2.length() {
        t.fatalf("listings have different lengths: %d and %d\n", dirnames1.length(), dirnames2.length())
    }
    for (i, n1) in dirnames1 {
        let n2 = dirnames2[i]
        if n1 != n2 {
            t.fatalf("different name i=%d n1=%s n2=%s\n", i, n1, n2)
        }
    }
}

//go:linkname test_readdir_small_seek os.TestReaddirSmallSeek
export function test_readdir_small_seek(mutable t: &testing::T) {
    t.parallel()
    let (wd, mutable err) = getwd()
    if err != nil {
        t.fatal(err)
    }
    let mutable df: &os::File = nil
    (df, err) = open(filepath::join(wd, "testdata", "issue37161"))
    if err != nil {
        t.fatal(err)
    }
    let mutable names1: [string] = nil
    (names1, err) = df.readdirnames(1)
    if err != nil {
        t.fatal(err)
    }
    {
        (_, err) = df.seek(0, 0)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable names2: [string] = nil
    (names2, err) = df.readdirnames(0)
    if err != nil {
        t.fatal(err)
    }
    if names2.length() != 3 {
        t.fatalf("first names: %v, second names: %v", names1, names2)
    }
}

//go:linkname is_deadline_exceeded os.isDeadlineExceeded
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

//go:linkname test_open_file_keeps_permissions os.TestOpenFileKeepsPermissions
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

//go:linkname test_open_file_keeps_permissions_inner os.testOpenFileKeepsPermissions
function test_open_file_keeps_permissions_inner(mutable t: &testing::T, openf: (string, integer, FileMode) -> (&File, Error)) {
    t.parallel()
    let dir = t.temp_dir()
    let name = filepath::join(dir, "x")
    let (mutable f, mutable err) = create(name)
    if err != nil {
        t.fatal(err)
    }
    {
        let err = f.close()
        if err != nil {
            t.error(err)
        }
    }
    (f, err) = openf(name, O_WRONLY | O_CREATE | O_TRUNC, 0)
    if err != nil {
        t.fatal(err)
    }
    {
        let (fi, err) = f.stat()
        if err != nil {
            t.error(err)
        } else if fi.mode() & 0o222 == 0 {
            t.errorf("f.Stat.Mode after OpenFile is %v, should be writable", fi.mode())
        }
    }
    {
        let err = f.close()
        if err != nil {
            t.error(err)
        }
    }
    {
        let (fi, err) = stat(name)
        if err != nil {
            t.error(err)
        } else if fi.mode() & 0o222 == 0 {
            t.errorf("Stat after OpenFile is %v, should be writable", fi.mode())
        }
    }
}

//go:linkname force_mft_update_on_windows os.forceMFTUpdateOnWindows
function force_mft_update_on_windows(mutable t: &testing::T, path: string) {
    t.helper()
    if runtime::GOOS != "windows" {
        return
    }
    {
        let err = filepath::walk_dir(path, function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
            if err != nil {
                t.fatal(err)
            }
            let mutable info: fs::FileInfo = nil
            (info, err) = d.info()
            if err != nil {
                t.fatal(err)
            }
            let mutable stat: os::FileInfo = nil
            (stat, err) = stat(path)
            if err != nil {
                t.fatal(err)
            }
            if stat.mod_time() == info.mod_time() {
                return nil
            }
            {
                let err = chtimes(path, stat.mod_time(), stat.mod_time())
                if err != nil {
                    t.log(err)
                }
            }
            return nil
        })
        if err != nil {
            t.fatal(err)
        }
    }
}

//go:linkname test_dir_fs os.TestDirFS
export function test_dir_fs(mutable t: &testing::T) {
    t.parallel()
    test_dir_fs_inner(t, dir_fs("./testdata/dirfs"))
}

//go:linkname test_root_dir_fs os.TestRootDirFS
export function test_root_dir_fs(mutable t: &testing::T) {
    t.parallel()
    let (mutable r, err) = open_root("./testdata/dirfs")
    if err != nil {
        t.fatal(err)
    }
    defer r.close()
    test_dir_fs_inner(t, r.fs())
}

//go:linkname test_dir_fs_inner os.testDirFS
function test_dir_fs_inner(mutable t: &testing::T, fsys: fs::FS) {
    force_mft_update_on_windows(t, "./testdata/dirfs")
    {
        let err = fstest::test_fs(fsys, "a", "b", "dir/x")
        if err != nil {
            t.fatal(err)
        }
    }
    let (rdfs, ok) = try_as<fs::ReadDirFS>(fsys)
    if not ok {
        t.error("expected DirFS result to implement fs.ReadDirFS")
    }
    {
        let (_, err) = rdfs.read_dir("nonexistent")
        if err == nil {
            t.error("fs.ReadDir of nonexistent directory succeeded")
        }
    }
    // Test that the error message does not contain a backslash,
    // and does not contain the DirFS argument.
    const NONESUCH = "dir/nonesuch"
    let (_, mutable err) = fsys.open(NONESUCH)
    if err == nil {
        t.error("fs.Open of nonexistent file succeeded")
    } else {
        if not strings::contains(err.error(), NONESUCH) {
            t.errorf("error %q does not contain %q", err, NONESUCH)
        }
        if strings::contains((assert_as<&PathError>(err)).path, "testdata") {
            t.errorf("error %q contains %q", err, "testdata")
        }
    }
    let d = dir_fs(".")
    (_, err) = d.open("testdata\\dirfs")
    if err == nil {
        t.fatalf("Open testdata\\dirfs succeeded")
    }
    (_, err) = d.open("NUL")
    if err == nil {
        t.errorf("Open NUL succeeded")
    }
}

//go:linkname test_dir_fs_root_dir os.TestDirFSRootDir
export function test_dir_fs_root_dir(mutable t: &testing::T) {
    t.parallel()
    let (mutable cwd, mutable err) = getwd()
    if err != nil {
        t.fatal(err)
    }
    cwd = cwd[filepath::volume_name(cwd).length()..]
    cwd = filepath::to_slash(cwd)
    cwd = strings::trim_prefix(cwd, "/")
    let d = dir_fs("/")
    let mutable f: fs::File = nil
    (f, err) = d.open(cwd + "/testdata/dirfs/a")
    if err != nil {
        t.fatal(err)
    }
    f.close()
}

//go:linkname test_dir_fs_empty_dir os.TestDirFSEmptyDir
export function test_dir_fs_empty_dir(mutable t: &testing::T) {
    t.parallel()
    let d = dir_fs("")
    let (cwd, _) = getwd()
    for path in ["testdata/dirfs/a", filepath::to_slash(cwd) + "/testdata/dirfs/a"] {
        let (_, err) = d.open(path)
        if err == nil {
            t.fatalf("DirFS(\"\").Open(%q) succeeded", path)
        }
    }
}

//go:linkname test_dir_fs_paths_valid os.TestDirFSPathsValid
export function test_dir_fs_paths_valid(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.skipf("skipping on Windows")
    }
    t.parallel()
    let d = t.temp_dir()
    {
        let err = write_file(filepath::join(d, "control.txt"), "Hello, world!" as string as [byte], 0o644)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = write_file(filepath::join(d, "e:xperi\\ment.txt"), "Hello, colon and backslash!" as string as [byte], 0o644)
        if err != nil {
            t.fatal(err)
        }
    }
    let fsys = dir_fs(d)
    let err = fs::walk_dir(fsys, ".", function(path: string, e: fs::DirEntry, err: Error) -> Error {
        if fs::valid_path(e.name()) {
            t.logf("%q ok", e.name())
        } else {
            t.errorf("%q INVALID", e.name())
        }
        return nil
    })
    if err != nil {
        t.fatal(err)
    }
}

//go:linkname test_read_file_proc os.TestReadFileProc
export function test_read_file_proc(mutable t: &testing::T) {
    t.parallel()
    let name = "/proc/sys/fs/pipe-max-size"
    {
        let (_, err) = stat(name)
        if err != nil {
            t.skip(err)
        }
    }
    let (data, err) = read_file(name)
    if err != nil {
        t.fatal(err)
    }
    if data.length() == 0 or data[data.length() - 1] != '\n' {
        t.fatalf("read %s: not newline-terminated: %q", name, data)
    }
}

//go:linkname test_dir_fs_read_file_proc os.TestDirFSReadFileProc
export function test_dir_fs_read_file_proc(mutable t: &testing::T) {
    t.parallel()
    let fsys = dir_fs("/")
    let name = "proc/sys/fs/pipe-max-size"
    {
        let (_, err) = fs::stat(fsys, name)
        if err != nil {
            t.skip()
        }
    }
    let (data, err) = fs::read_file(fsys, name)
    if err != nil {
        t.fatal(err)
    }
    if data.length() == 0 or data[data.length() - 1] != '\n' {
        t.fatalf("read %s: not newline-terminated: %q", name, data)
    }
}

//go:linkname test_write_string_alloc os.TestWriteStringAlloc
export function test_write_string_alloc(mutable t: &testing::T) {
    if runtime::GOOS == "js" {
        t.skip("js allocates a lot during File.WriteString")
    }
    let d = t.temp_dir()
    let (mutable f, err) = create(filepath::join(d, "whiteboard.txt"))
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    let allocs = testing::allocs_per_run(100, function() {
        f.write_string("I will not allocate when passed a string longer than 32 bytes.\n")
    })
    if allocs != 0 {
        t.errorf("expected 0 allocs for File.WriteString, got %v", allocs)
    }
}

//go:linkname test_file_io_close_race os.TestFileIOCloseRace
// Test that it's OK to have parallel I/O and Close on a file.
export function test_file_io_close_race(mutable t: &testing::T) {
    t.parallel()
    let (mutable file, err) = create(filepath::join(t.temp_dir(), "test.txt"))
    if err != nil {
        t.fatal(err)
    }
    let mutable wg = sync::WaitGroup {}
    wg.go(function() {
        let tmp: [byte; 100] = ([byte; 100])::zero()
        {
            let (_, err) = file.write(tmp[..])
            if err != nil and not errors::is(err, err_closed) {
                t.error(err)
            }
        }
    })
    wg.go(function() {
        let tmp: [byte; 100] = ([byte; 100])::zero()
        {
            let (_, err) = file.read(tmp[..])
            if err != nil and err != io::eof and not errors::is(err, err_closed) {
                t.error(err)
            }
        }
    })
    wg.go(function() {
        {
            let err = file.close()
            if err != nil {
                t.error(err)
            }
        }
    })
    wg.wait()
}

//go:linkname test_pipe_io_close_race os.TestPipeIOCloseRace
// Test that it's OK to have parallel I/O and Close on a pipe.
export function test_pipe_io_close_race(mutable t: &testing::T) {
    if runtime::GOOS == "js" or runtime::GOOS == "wasip1" {
        t.skipf("skipping on %s: no pipes", runtime::GOOS)
    }
    t.parallel()
    let (mutable r, mutable w, err) = pipe()
    if err != nil {
        t.fatal(err)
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
                        t.error(err)
                    }
                }
                return
            }
            if n != 2 {
                t.errorf("wrote %d bytes, expected 2", n)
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
                    t.error(err)
                }
                return
            }
            if n != 2 {
                t.errorf("read %d bytes, want 2", n)
            }
        }
    }() }
    concurrently { function() {
        defer wg.done()
        time::sleep(time::MILLISECOND)
        {
            let err = r.close()
            if err != nil {
                t.error(err)
            }
        }
        {
            let err = w.close()
            if err != nil {
                t.error(err)
            }
        }
    }() }
    wg.wait()
}

//go:linkname test_pipe_close_race os.TestPipeCloseRace
// Test that it's OK to call Close concurrently on a pipe.
export function test_pipe_close_race(mutable t: &testing::T) {
    if runtime::GOOS == "js" or runtime::GOOS == "wasip1" {
        t.skipf("skipping on %s: no pipes", runtime::GOOS)
    }
    t.parallel()
    let (mutable r, mutable w, err) = pipe()
    if err != nil {
        t.fatal(err)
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
        t.errorf("got nils %d errs %d, want 2 2", nils, errs)
    }
}

//go:linkname test_random_len os.TestRandomLen
export function test_random_len(mutable t: &testing::T) {
    for _ in 0..<5 {
        let (dir, err) = mkdir_temp(t.temp_dir(), "*")
        if err != nil {
            t.fatal(err)
        }
        let base = filepath::base(dir)
        if base.length() > 10 {
            t.errorf("MkdirTemp returned len %d: %s", base.length(), base)
        }
    }
    for _ in 0..<5 {
        let (mutable f, err) = create_temp(t.temp_dir(), "*")
        if err != nil {
            t.fatal(err)
        }
        let base = filepath::base(f.name())
        f.close()
        if base.length() > 10 {
            t.errorf("CreateTemp returned len %d: %s", base.length(), base)
        }
    }
}

//go:linkname test_copy_fs os.TestCopyFS
export function test_copy_fs(mutable t: &testing::T) {
    t.parallel()
    force_mft_update_on_windows(t, "./testdata/dirfs")
    let mutable fsys = dir_fs("./testdata/dirfs")
    let mutable tmp_dir = t.temp_dir()
    {
        let err = copy_fs(tmp_dir, fsys)
        if err != nil {
            t.fatal("CopyFS:", err)
        }
    }
    force_mft_update_on_windows(t, tmp_dir)
    let mutable tmp_fsys = dir_fs(tmp_dir)
    {
        let err = fstest::test_fs(tmp_fsys, "a", "b", "dir/x")
        if err != nil {
            t.fatal("TestFS:", err)
        }
    }
    {
        let err = verify_copy_fs(t, fsys, tmp_fsys)
        if err != nil {
            t.fatal("comparing two directories:", err)
        }
    }
    {
        let err = copy_fs(tmp_dir, fsys)
        if not errors::is(err, fs::err_exist) {
            t.errorf("CopyFS should have failed and returned error when there is" + "any existing file in the destination directory (in disk filesystem), " + "got: %v, expected any error that indicates <file exists>", err)
        }
    }
    fsys = {
        "william": &fstest::MapFile { data: "Shakespeare\n" as [byte] },
        "carl": &fstest::MapFile { data: "Gauss\n" as [byte] },
        "daVinci": &fstest::MapFile { data: "Leonardo\n" as [byte] },
        "einstein": &fstest::MapFile { data: "Albert\n" as [byte] },
        "dir/newton": &fstest::MapFile { data: "Sir Isaac\n" as [byte] },
    }
    tmp_dir = t.temp_dir()
    {
        let err = copy_fs(tmp_dir, fsys)
        if err != nil {
            t.fatal("CopyFS:", err)
        }
    }
    force_mft_update_on_windows(t, tmp_dir)
    tmp_fsys = dir_fs(tmp_dir)
    {
        let err = fstest::test_fs(tmp_fsys, "william", "carl", "daVinci", "einstein", "dir/newton")
        if err != nil {
            t.fatal("TestFS:", err)
        }
    }
    {
        let err = verify_copy_fs(t, fsys, tmp_fsys)
        if err != nil {
            t.fatal("comparing two directories:", err)
        }
    }
    {
        let err = copy_fs(tmp_dir, fsys)
        if not errors::is(err, fs::err_exist) {
            t.errorf("CopyFS should have failed and returned error when there is" + "any existing file in the destination directory (in memory filesystem), " + "got: %v, expected any error that indicates <file exists>", err)
        }
    }
}

//go:linkname verify_copy_fs os.verifyCopyFS
// verify_copy_fs checks the content and permission of each file inside copied FS to ensure
// the copied files satisfy the convention stipulated in CopyFS.
function verify_copy_fs(mutable t: &testing::T, origin_fs: fs::FS, copied_fs: fs::FS) -> Error {
    let test_dir = filepath::join(t.temp_dir(), "test")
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

//go:linkname test_copy_fs_with_symlinks os.TestCopyFSWithSymlinks
export function test_copy_fs_with_symlinks(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let tmp_dir = t.temp_dir()
    let outside_dir = filepath::join(tmp_dir, "copyfs_out")
    {
        let err = mkdir(outside_dir, 0o755)
        if err != nil {
            t.fatalf("Mkdir: %v", err)
        }
    }
    let outside_file = filepath::join(outside_dir, "file.out.txt")
    {
        let err = write_file(outside_file, "Testing CopyFS outside" as [byte], 0o644)
        if err != nil {
            t.fatalf("WriteFile: %v", err)
        }
    }
    let inside_dir = filepath::join(tmp_dir, "copyfs_in")
    {
        let err = mkdir(inside_dir, 0o755)
        if err != nil {
            t.fatalf("Mkdir: %v", err)
        }
    }
    let inside_file = filepath::join(inside_dir, "file.in.txt")
    {
        let err = write_file(inside_file, "Testing CopyFS inside" as [byte], 0o644)
        if err != nil {
            t.fatalf("WriteFile: %v", err)
        }
    }
    let link_in_dir = filepath::join(inside_dir, "in_symlinks")
    {
        let err = mkdir(link_in_dir, 0o755)
        if err != nil {
            t.fatalf("Mkdir: %v", err)
        }
    }
    let link_out_dir = filepath::join(inside_dir, "out_symlinks")
    {
        let err = mkdir(link_out_dir, 0o755)
        if err != nil {
            t.fatalf("Mkdir: %v", err)
        }
    }
    let out_link_file = filepath::join(link_out_dir, "file.abs.out.link")
    {
        let err = symlink(outside_file, out_link_file)
        if err != nil {
            t.fatalf("Symlink: %v", err)
        }
    }
    let (rel_outside_file, mutable err) = filepath::rel(filepath::join(link_out_dir, "."), outside_file)
    if err != nil {
        t.fatalf("filepath.Rel: %v", err)
    }
    let rel_out_link_file = filepath::join(link_out_dir, "file.rel.out.link")
    {
        let err = symlink(rel_outside_file, rel_out_link_file)
        if err != nil {
            t.fatalf("Symlink: %v", err)
        }
    }
    let mutable rel_inside_file: string = ""
    (rel_inside_file, err) = filepath::rel(filepath::join(link_in_dir, "."), inside_file)
    if err != nil {
        t.fatalf("filepath.Rel: %v", err)
    }
    let rel_in_link_file = filepath::join(link_in_dir, "file.rel.in.link")
    {
        let err = symlink(rel_inside_file, rel_in_link_file)
        if err != nil {
            t.fatalf("Symlink: %v", err)
        }
    }
    force_mft_update_on_windows(t, inside_dir)
    let fsys = dir_fs(inside_dir)
    let tmp_dup_dir = filepath::join(tmp_dir, "copyfs_dup")
    {
        let err = mkdir(tmp_dup_dir, 0o755)
        if err != nil {
            t.fatalf("Mkdir: %v", err)
        }
    }
    {
        let err = copy_fs(tmp_dup_dir, fsys)
        if err != nil {
            t.fatalf("CopyFS: %v", err)
        }
    }
    force_mft_update_on_windows(t, tmp_dup_dir)
    let tmp_fsys = dir_fs(tmp_dup_dir)
    {
        let err = fstest::test_fs(tmp_fsys, "file.in.txt", "out_symlinks/file.abs.out.link", "out_symlinks/file.rel.out.link", "in_symlinks/file.rel.in.link")
        if err != nil {
            t.fatal("TestFS:", err)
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
            t.fatal("comparing two directories:", err)
        }
    }
}

//go:linkname test_append_doesnt_overwrite os.TestAppendDoesntOverwrite
export function test_append_doesnt_overwrite(t: &testing::T) {
    test_maybe_rooted(t, function(mutable t: &testing::T, mutable r: &Root) {
        let name = "file"
        {
            let err = write_file(name, "hello" as [byte], 0o666)
            if err != nil {
                t.fatal(err)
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
            t.fatal(err)
        }
        {
            let (_, err) = f.write(" world" as [byte])
            if err != nil {
                f.close()
                t.fatal(err)
            }
        }
        {
            let err = f.close()
            if err != nil {
                t.fatal(err)
            }
        }
        let mutable got: [byte] = nil
        (got, err) = read_file(name)
        if err != nil {
            t.fatal(err)
        }
        let want = "hello world"
        if got as string != want {
            t.fatalf("got %q, want %q", got, want)
        }
    })
}

//go:linkname test_remove_read_only_file os.TestRemoveReadOnlyFile
export function test_remove_read_only_file(t: &testing::T) {
    test_maybe_rooted(t, function(mutable t: &testing::T, mutable r: &Root) {
        {
            let err = write_file("file", "1" as [byte], 0)
            if err != nil {
                t.fatal(err)
            }
        }
        let mutable err: Error = nil
        if r == nil {
            err = remove("file")
        } else {
            err = r.remove("file")
        }
        if err != nil {
            t.fatalf("Remove read-only file: %v", err)
        }
        {
            let (_, err) = stat("file")
            if not is_not_exist(err) {
                t.fatalf("Stat read-only file after removal: %v (want IsNotExist)", err)
            }
        }
    })
}

//go:linkname test_open_file_dev_null os.TestOpenFileDevNull
export function test_open_file_dev_null(mutable t: &testing::T) {
    t.parallel()
    let (mutable f, err) = open_file(DEV_NULL, O_WRONLY | O_CREATE | O_TRUNC, 0o644)
    if err != nil {
        t.fatalf("OpenFile(DevNull): %v", err)
    }
    f.close()
}

//go:linkname test_read_file_contents os.TestReadFileContents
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
                t.logf("read[%d] with buf size %d", i, buf.length())
                if remain.length() == 0 {
                    t.fatalf("unexpected read of length %d after %d expected reads", buf.length(), tt.reads.length())
                }
                if tt.stat_size == 0 and buf.length() < 512 {
                    t.fatalf("read[%d] with buf size %d; want at least 512 for 0-sized file", i, buf.length())
                }
                let step = remain[0]
                remain = remain[1..]
                if step.buf_size != 0 and buf.length() != step.buf_size {
                    t.fatalf("read[%d] has buffer size %d; want %d", i, buf.length(), step.buf_size)
                }
                return (step.ret_n, step.ret_err)
            })
            if remain.length() > 0 {
                t.fatalf("expected %d reads, got %d", tt.reads.length(), i + 1)
            }
            if fmt::sprint(err) != fmt::sprint(tt.want_err) {
                t.errorf("got error %v; want %v", err, tt.want_err)
            }
            if got.length() != tt.want_size {
                t.errorf("got size %d; want %d", got.length(), tt.want_size)
            }
        })
    }
}
