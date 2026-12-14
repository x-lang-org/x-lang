// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fstest implements support for testing implementations and users of file systems.

// Translated from go1.27.5 src/testing/fstest/testfs.go
module fstest

import errors
import fmt
import io
import io.fs
import maps
import path
import slices
import strings
import testing.iotest

// test_fs tests a file system implementation.
// It walks the entire tree of files in fsys,
// opening and checking that each file behaves correctly.
// Symbolic links are not followed,
// but their Lstat values are checked
// if the file system implements `fs::ReadLinkFS`.
// It also checks that the file system contains at least the expected files.
// As a special case, if no expected files are listed, fsys must be empty.
// Otherwise, fsys must contain at least the listed files; it can also contain others.
// The contents of fsys must not change concurrently with TestFS.
// If TestFS finds any misbehaviors, it returns either the first error or a
// list of errors. Use `errors::is` or `errors::as_type` to inspect.
// Typical usage inside a test is:
// if err := fstest.TestFS(myFS, "file/that/should/be/present"); err != nil {
// t.Fatal(err)
// }
export function test_fs(fsys: fs::FS, expected: [string]...) -> Error {
    {
        let err = test_fs_inner(fsys, expected...)
        if err != nil {
            return err
        }
    }
    for name in expected {
        {
            let i = strings::index(name, "/")
            if i >= 0 {
                let dir = name[..<i]
                let dir_slash = name[..<i + 1]
                let mutable sub_expected: [string] = nil
                for name in expected {
                    if strings::has_prefix(name, dir_slash) {
                        sub_expected = sub_expected.appending(name[dir_slash.length()..])
                    }
                }
                let (sub, err) = fs::sub(fsys, dir)
                if err != nil {
                    return err
                }
                {
                    let err = test_fs_inner(sub, sub_expected...)
                    if err != nil {
                        return fmt::errorf("testing fs.Sub(fsys, %s): %w", dir, err)
                    }
                }
                break
            }
        }
    }
    return nil
}

function test_fs_inner(fsys: fs::FS, expected: [string]...) -> Error {
    let mutable t = FsTester { fsys: fsys }
    t.check_dir(".")
    t.check_open(".")
    let mutable found = ({string: boolean})::new()
    for dir in t.dirs {
        found[dir] = true
    }
    for file in t.files {
        found[file] = true
    }
    found.remove(".")
    if expected.length() == 0 and found.length() > 0 {
        let mutable list = slices::sorted(maps::keys(found))
        if list.length() > 15 {
            list = list[..<10].appending("...")
        }
        t.errorf("expected empty file system but found files:\n%s", strings::join(list, "\n"))
    }
    for name in expected {
        if not found[name] {
            t.errorf("expected but not found: %s", name)
        }
    }
    if t.errors.length() == 0 {
        return nil
    }
    return fmt::errorf("TestFS found errors:\n%w", errors::join(t.errors...))
}

// An fsTester holds state for running the test.
struct FsTester {
    fsys: fs::FS,
    errors: [Error],
    dirs: [string],
    files: [string],
}

// FsTester.errorf adds an error to the list of errors.
function (mutable t: &FsTester).errorf(format: string, args: [any]...) {
    t.errors = t.errors.appending(fmt::errorf(format, args...))
}

function (mutable t: &FsTester).open_dir(dir: string) -> fs::ReadDirFile {
    let (f, err) = t.fsys.open(dir)
    if err != nil {
        t.errorf("%s: Open: %w", dir, err)
        return nil
    }
    let (d, ok) = try_as<fs::ReadDirFile>(f)
    if not ok {
        f.close()
        t.errorf("%s: Open returned File type %T, not a fs.ReadDirFile", dir, f)
        return nil
    }
    return d
}

// FsTester.check_dir checks the directory dir, which is expected to exist
// (it is either the root or was found in a directory listing with IsDir true).
function (mutable t: &FsTester).check_dir(dir: string) {
    t.dirs = t.dirs.appending(dir)
    let mutable d = t.open_dir(dir)
    if d == nil {
        return
    }
    let (list, mutable err) = d.read_dir(-1)
    if err != nil {
        d.close()
        t.errorf("%s: ReadDir(-1): %w", dir, err)
        return
    }
    let mutable prefix: string = ""
    if dir == "." {
        prefix = ""
    } else {
        prefix = dir + "/"
    }
    for info in list {
        let name = info.name()
        when {
            name == "." | name == ".." | name == "" => {
                t.errorf("%s: ReadDir: child has invalid name: %#q", dir, name)
                continue
            }
            strings::contains(name, "/") => {
                t.errorf("%s: ReadDir: child name contains slash: %#q", dir, name)
                continue
            }
            strings::contains(name, "\\") => {
                t.errorf("%s: ReadDir: child name contains backslash: %#q", dir, name)
                continue
            }
        }
        let path = prefix + name
        t.check_stat(path, info)
        t.check_open(path)
        when info.type() is {
            fs::MODE_DIR => {
                t.check_dir(path)
            }
            fs::MODE_SYMLINK => {
                t.files = t.files.appending(path)
            }
            _ => {
                t.check_file(path)
            }
        }
    }
    let mutable list2: [fs::DirEntry] = nil
    (list2, err) = d.read_dir(-1)
    if list2.length() > 0 or err != nil {
        d.close()
        t.errorf("%s: ReadDir(-1) at EOF = %d entries, %w, wanted 0 entries, nil", dir, list2.length(), err)
        return
    }
    (list2, err) = d.read_dir(1)
    if list2.length() > 0 or err != io::eof {
        d.close()
        t.errorf("%s: ReadDir(1) at EOF = %d entries, %w, wanted 0 entries, EOF", dir, list2.length(), err)
        return
    }
    {
        let err = d.close()
        if err != nil {
            t.errorf("%s: Close: %w", dir, err)
        }
    }
    d.close()
    {
        d = t.open_dir(dir)
        if d == nil {
            return
        }
    }
    defer d.close()
    (list2, err) = d.read_dir(-1)
    if err != nil {
        t.errorf("%s: second Open+ReadDir(-1): %w", dir, err)
        return
    }
    t.check_dir_list(dir, "first Open+ReadDir(-1) vs second Open+ReadDir(-1)", list, list2)
    {
        d = t.open_dir(dir)
        if d == nil {
            return
        }
    }
    defer d.close()
    list2 = nil
    loop {
        let mutable n = 1
        if list2.length() > 0 {
            n = 2
        }
        let (frag, err) = d.read_dir(n)
        if frag.length() > n {
            t.errorf("%s: third Open: ReadDir(%d) after %d: %d entries (too many)", dir, n, list2.length(), frag.length())
            return
        }
        list2 = list2.extend(frag)
        if err == io::eof {
            break
        }
        if err != nil {
            t.errorf("%s: third Open: ReadDir(%d) after %d: %w", dir, n, list2.length(), err)
            return
        }
        if n == 0 {
            t.errorf("%s: third Open: ReadDir(%d) after %d: 0 entries but nil error", dir, n, list2.length())
            return
        }
    }
    t.check_dir_list(dir, "first Open+ReadDir(-1) vs third Open+ReadDir(1,2) loop", list, list2)
    {
        let (fsys, ok) = try_as<fs::ReadDirFS>(t.fsys)
        if ok {
            let (list2, err) = fsys.read_dir(dir)
            if err != nil {
                t.errorf("%s: fsys.ReadDir: %w", dir, err)
                return
            }
            t.check_dir_list(dir, "first Open+ReadDir(-1) vs fsys.ReadDir", list, list2)
            {
                let mutable i = 0
                while i + 1 < list2.length() {
                    if list2[i].name() >= list2[i + 1].name() {
                        t.errorf("%s: fsys.ReadDir: list not sorted: %s before %s", dir, list2[i].name(), list2[i + 1].name())
                    }
                    i += 1
                }
            }
        }
    }
    (list2, err) = fs::read_dir(t.fsys, dir)
    if err != nil {
        t.errorf("%s: fs.ReadDir: %w", dir, err)
        return
    }
    t.check_dir_list(dir, "first Open+ReadDir(-1) vs fs.ReadDir", list, list2)
    {
        let mutable i = 0
        while i + 1 < list2.length() {
            if list2[i].name() >= list2[i + 1].name() {
                t.errorf("%s: fs.ReadDir: list not sorted: %s before %s", dir, list2[i].name(), list2[i + 1].name())
            }
            i += 1
        }
    }
    t.check_glob(dir, list2)
}

// format_entry formats an fs.DirEntry into a string for error messages and comparison.
function format_entry(entry: fs::DirEntry) -> string {
    return fmt::sprintf("%s IsDir=%v Type=%v", entry.name(), entry.is_dir(), entry.type())
}

// format_info_entry formats an fs.FileInfo into a string like the result of formatEntry, for error messages and comparison.
function format_info_entry(info: fs::FileInfo) -> string {
    return fmt::sprintf("%s IsDir=%v Type=%v", info.name(), info.is_dir(), info.mode().type())
}

// format_info formats an fs.FileInfo into a string for error messages and comparison.
function format_info(info: fs::FileInfo) -> string {
    return fmt::sprintf("%s IsDir=%v Mode=%v Size=%d ModTime=%v", info.name(), info.is_dir(), info.mode(), info.size(), info.mod_time())
}

// FsTester.check_glob checks that various glob patterns work if the file system implements GlobFS.
function (mutable t: &FsTester).check_glob(dir: string, list: [fs::DirEntry]) {
    {
        let (_, ok) = try_as<fs::GlobFS>(t.fsys)
        if not ok {
            return
        }
    }
    let mutable glob: string = ""
    if dir != "." {
        let mutable elem = strings::split(dir, "/")
        for (i, e) in elem {
            let mutable pattern: [character] = nil
            for (j, r) in e {
                if r == '*' or r == '?' or r == '\\' or r == '[' or r == '-' {
                    pattern = pattern.appending_all(['\\', r])
                    continue
                }
                when (i + j) % 5 is {
                    0 => {
                        pattern = pattern.appending(r)
                    }
                    1 => {
                        pattern = pattern.appending_all(['[', r, ']'])
                    }
                    2 => {
                        pattern = pattern.appending_all(['[', r, '-', r, ']'])
                    }
                    3 => {
                        pattern = pattern.appending_all(['[', '\\', r, ']'])
                    }
                    4 => {
                        pattern = pattern.appending_all(['[', '\\', r, '-', '\\', r, ']'])
                    }
                }
            }
            elem[i] = pattern as string
        }
        glob = strings::join(elem, "/") + "/"
    }
    {
        let (_, err) = (assert_as<fs::GlobFS>(t.fsys)).glob(glob + "nonexist/[]")
        if err == nil {
            t.errorf("%s: Glob(%#q): bad pattern not detected", dir, glob + "nonexist/[]")
        }
    }
    let mutable c = 'a' as character
    while c <= 'z' {
        let mutable have = false
        let mutable have_not = false
        for d in list {
            if strings::contains_rune(d.name(), c) {
                have = true
            } else {
                have_not = true
            }
        }
        if have and have_not {
            break
        }
        c += 1
    }
    if c > 'z' {
        c = 'a'
    }
    glob += "*" + (c as string) + "*"
    let mutable want: [string] = nil
    for d in list {
        if strings::contains_rune(d.name(), c) {
            want = want.appending(path::join(dir, d.name()))
        }
    }
    let (mutable names, err) = (assert_as<fs::GlobFS>(t.fsys)).glob(glob)
    if err != nil {
        t.errorf("%s: Glob(%#q): %w", dir, glob, err)
        return
    }
    if slices::equal(want, names) {
        return
    }
    if not slices::is_sorted(names) {
        t.errorf("%s: Glob(%#q): unsorted output:\n%s", dir, glob, strings::join(names, "\n"))
        slices::sort(names)
    }
    let mutable problems: [string] = nil
    while want.length() > 0 or names.length() > 0 {
        when {
            want.length() > 0 and names.length() > 0 and want[0] == names[0] => {
                (want, names) = (want[1..], names[1..])
            }
            want.length() > 0 and (names.length() == 0 or want[0] < names[0]) => {
                problems = problems.appending("missing: " + want[0])
                want = want[1..]
            }
            _ => {
                problems = problems.appending("extra: " + names[0])
                names = names[1..]
            }
        }
    }
    t.errorf("%s: Glob(%#q): wrong output:\n%s", dir, glob, strings::join(problems, "\n"))
}

// FsTester.check_stat checks that a direct stat of path matches entry,
// which was found in the parent's directory listing.
function (mutable t: &FsTester).check_stat(path: string, entry: fs::DirEntry) {
    let (file, mutable err) = t.fsys.open(path)
    if err != nil {
        t.errorf("%s: Open: %w", path, err)
        return
    }
    let mutable info: fs::FileInfo = nil
    (info, err) = file.stat()
    file.close()
    if err != nil {
        t.errorf("%s: Stat: %w", path, err)
        return
    }
    let fentry = format_entry(entry)
    let fientry = format_info_entry(info)
    if fentry != fientry and entry.type() & fs::MODE_SYMLINK == 0 {
        t.errorf("%s: mismatch:\n\tentry = %s\n\tfile.Stat() = %s", path, fentry, fientry)
    }
    let mutable einfo: fs::FileInfo = nil
    (einfo, err) = entry.info()
    if err != nil {
        t.errorf("%s: entry.Info: %w", path, err)
        return
    }
    let finfo = format_info(info)
    if entry.type() & fs::MODE_SYMLINK != 0 {
        let feentry = format_info_entry(einfo)
        if fentry != feentry {
            t.errorf("%s: mismatch\n\tentry = %s\n\tentry.Info() = %s\n", path, fentry, feentry)
        }
    } else {
        let feinfo = format_info(einfo)
        if feinfo != finfo {
            t.errorf("%s: mismatch:\n\tentry.Info() = %s\n\tfile.Stat() = %s\n", path, feinfo, finfo)
        }
    }
    let mutable info2: fs::FileInfo = nil
    (info2, err) = fs::stat(t.fsys, path)
    if err != nil {
        t.errorf("%s: fs.Stat: %w", path, err)
        return
    }
    let finfo2 = format_info(info2)
    if finfo2 != finfo {
        t.errorf("%s: fs.Stat(...) = %s\n\twant %s", path, finfo2, finfo)
    }
    {
        let (fsys, ok) = try_as<fs::StatFS>(t.fsys)
        if ok {
            let (info2, err) = fsys.stat(path)
            if err != nil {
                t.errorf("%s: fsys.Stat: %w", path, err)
                return
            }
            let finfo2 = format_info(info2)
            if finfo2 != finfo {
                t.errorf("%s: fsys.Stat(...) = %s\n\twant %s", path, finfo2, finfo)
            }
        }
    }
    {
        let (fsys, ok) = try_as<fs::ReadLinkFS>(t.fsys)
        if ok {
            let (info2, err) = fsys.lstat(path)
            if err != nil {
                t.errorf("%s: fsys.Lstat: %v", path, err)
                return
            }
            let fientry2 = format_info_entry(info2)
            if fentry != fientry2 {
                t.errorf("%s: mismatch:\n\tentry = %s\n\tfsys.Lstat(...) = %s", path, fentry, fientry2)
            }
            let feinfo = format_info(einfo)
            let finfo2 = format_info(info2)
            if feinfo != finfo2 {
                t.errorf("%s: mismatch:\n\tentry.Info() = %s\n\tfsys.Lstat(...) = %s\n", path, feinfo, finfo2)
            }
        }
    }
}

// FsTester.check_dir_list checks that two directory lists contain the same files and file info.
// The order of the lists need not match.
function (mutable t: &FsTester).check_dir_list(dir: string, desc: string, list1: [fs::DirEntry], list2: [fs::DirEntry]) {
    let mutable old = ({string: fs::DirEntry})::new()
    let check_mode = function(entry: fs::DirEntry) {
        if entry.is_dir() != (entry.type() & fs::MODE_DIR != 0) {
            if entry.is_dir() {
                t.errorf("%s: ReadDir returned %s with IsDir() = true, Type() & ModeDir = 0", dir, entry.name())
            } else {
                t.errorf("%s: ReadDir returned %s with IsDir() = false, Type() & ModeDir = ModeDir", dir, entry.name())
            }
        }
    }
    for entry1 in list1 {
        old[entry1.name()] = entry1
        check_mode(entry1)
    }
    let mutable diffs: [string] = nil
    for entry2 in list2 {
        let entry1 = old[entry2.name()]
        if entry1 == nil {
            check_mode(entry2)
            diffs = diffs.appending("+ " + format_entry(entry2))
            continue
        }
        if format_entry(entry1) != format_entry(entry2) {
            diffs = diffs.appending_all(["- " + format_entry(entry1), "+ " + format_entry(entry2)])
        }
        old.remove(entry2.name())
    }
    for entry1 in old.values() {
        diffs = diffs.appending("- " + format_entry(entry1))
    }
    if diffs.length() == 0 {
        return
    }
    slices::sort_func(diffs, function(a: string, b: string) -> integer {
        let fa = strings::fields(a)
        let fb = strings::fields(b)
        return strings::compare(fa[1] + " " + fb[0], fb[1] + " " + fa[0])
    })
    t.errorf("%s: diff %s:\n\t%s", dir, desc, strings::join(diffs, "\n\t"))
}

// FsTester.check_file checks that basic file reading works correctly.
function (mutable t: &FsTester).check_file(file: string) {
    t.files = t.files.appending(file)
    let (mutable f, mutable err) = t.fsys.open(file)
    if err != nil {
        t.errorf("%s: Open: %w", file, err)
        return
    }
    let mutable data: [byte] = nil
    (data, err) = io::read_all(f)
    if err != nil {
        f.close()
        t.errorf("%s: Open+ReadAll: %w", file, err)
        return
    }
    {
        let err = f.close()
        if err != nil {
            t.errorf("%s: Close: %w", file, err)
        }
    }
    f.close()
    {
        let (fsys, ok) = try_as<fs::ReadFileFS>(t.fsys)
        if ok {
            let (mutable data2, mutable err) = fsys.read_file(file)
            if err != nil {
                t.errorf("%s: fsys.ReadFile: %w", file, err)
                return
            }
            t.check_file_read(file, "ReadAll vs fsys.ReadFile", data, data2)
            for i in 0..<data2.length() {
                data2[i] += 1
            }
            (data2, err) = fsys.read_file(file)
            if err != nil {
                t.errorf("%s: second call to fsys.ReadFile: %w", file, err)
                return
            }
            t.check_file_read(file, "Readall vs second fsys.ReadFile", data, data2)
            t.check_bad_path(file, "ReadFile", function(name: string) -> Error {
                let (_, err) = fsys.read_file(name)
                return err
            })
        }
    }
    let mutable data2: [byte] = nil
    (data2, err) = fs::read_file(t.fsys, file)
    if err != nil {
        t.errorf("%s: fs.ReadFile: %w", file, err)
        return
    }
    t.check_file_read(file, "ReadAll vs fs.ReadFile", data, data2)
    (f, err) = t.fsys.open(file)
    if err != nil {
        t.errorf("%s: second Open: %w", file, err)
        return
    }
    defer f.close()
    {
        let err = iotest::test_reader(f, data)
        if err != nil {
            t.errorf("%s: failed TestReader:\n\t%s", file, strings::replace_all(err.error(), "\n", "\n\t"))
        }
    }
}

function (mutable t: &FsTester).check_file_read(file: string, desc: string, data1: [byte], data2: [byte]) {
    if data1 as string != data2 as string {
        t.errorf("%s: %s: different data returned\n\t%q\n\t%q", file, desc, data1, data2)
        return
    }
}

// FsTester.check_open validates file opening behavior by attempting to open and then close the given file path.
function (mutable t: &FsTester).check_open(file: string) {
    t.check_bad_path(file, "Open", function(file: string) -> Error {
        let (f, err) = t.fsys.open(file)
        if err == nil {
            f.close()
        }
        return err
    })
}

// FsTester.check_bad_path checks that various invalid forms of file's name cannot be opened using open.
function (mutable t: &FsTester).check_bad_path(file: string, desc: string, open: (string) -> Error) {
    let mutable bad = ["/" + file, file + "/."]
    if file == "." {
        bad = bad.appending("/")
    }
    {
        let i = strings::index(file, "/")
        if i >= 0 {
            bad = bad.appending_all([file[..<i] + "//" + file[i + 1..], file[..<i] + "/./" + file[i + 1..], file[..<i] + "\\" + file[i + 1..], file[..<i] + "/../" + file])
        }
    }
    {
        let i = strings::last_index(file, "/")
        if i >= 0 {
            bad = bad.appending_all([file[..<i] + "//" + file[i + 1..], file[..<i] + "/./" + file[i + 1..], file[..<i] + "\\" + file[i + 1..], file + "/../" + file[i + 1..]])
        }
    }
    for b in bad {
        {
            let err = open(b)
            if err == nil {
                t.errorf("%s: %s(%s) succeeded, want error", file, desc, b)
            }
        }
    }
}
