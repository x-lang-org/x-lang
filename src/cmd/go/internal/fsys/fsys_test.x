// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/fsys/fsys_test.go
module fsys

import errors
import internal.testenv
import internal.txtar
import io
import io.fs
import os
import path.filepath
import reflect
import runtime
import slices
import strings
import sync
import testing

function reset_for_testing() {
    cwd = sync::once_value(cwd_once)
    overlay = nil
    binds = nil
}

// init_overlay resets the overlay state to reflect the config.
// config should be a text archive string. The comment is the overlay config
// json, and the files, in the archive are laid out in a temp directory
// that cwd is set to.
function init_overlay(mutable t: &testing::T, config: string) {
    t.common.helper()
    t.chdir(t.common.temp_dir())
    reset_for_testing()
    t.common.cleanup(reset_for_testing)
    let cwd = cwd()
    let a = txtar::parse(config as [byte])
    for f in a.files {
        let name = filepath::join(cwd, f.name)
        {
            let err = os::mkdir_all(filepath::dir(name), 0o777)
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let err = os::write_file(name, f.data, 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    {
        let err = init_from_json(a.comment)
        if err != nil {
            t.common.fatal(err)
        }
    }
}

let stat_info_overlay = "{\"Replace\": {\n\t\"x\": \"replace/x\",\n\t\"a/b/c\": \"replace/c\",\n\t\"d/e\": \"\"\n}}"

let stat_info_tests: [struct { path: string, info: Info }] = [
    struct { path: string, info: Info } { path: "foo", info: Info { abs: "/tmp/foo", actual: "foo" } },
    struct { path: string, info: Info } { path: "foo/bar/baz/quux", info: Info { abs: "/tmp/foo/bar/baz/quux", actual: "foo/bar/baz/quux" } },
    struct { path: string, info: Info } { path: "x", info: Info { abs: "/tmp/x", replaced: true, file: true, actual: "/tmp/replace/x" } },
    struct { path: string, info: Info } { path: "/tmp/x", info: Info { abs: "/tmp/x", replaced: true, file: true, actual: "/tmp/replace/x" } },
    struct { path: string, info: Info } { path: "x/y", info: Info { abs: "/tmp/x/y", deleted: true } },
    struct { path: string, info: Info } { path: "a", info: Info { abs: "/tmp/a", replaced: true, dir: true, actual: "a" } },
    struct { path: string, info: Info } { path: "a/b", info: Info { abs: "/tmp/a/b", replaced: true, dir: true, actual: "a/b" } },
    struct { path: string, info: Info } { path: "a/b/c", info: Info { abs: "/tmp/a/b/c", replaced: true, file: true, actual: "/tmp/replace/c" } },
    struct { path: string, info: Info } { path: "d/e", info: Info { abs: "/tmp/d/e", deleted: true } },
    struct { path: string, info: Info } { path: "d", info: Info { abs: "/tmp/d", replaced: true, dir: true, actual: "d" } }
]

let stat_info_children_tests: [struct { path: string, children: [Info] }] = [
    struct { path: string, children: [Info] } { path: "foo", children: nil },
    struct { path: string, children: [Info] } { path: "foo/bar", children: nil },
    struct { path: string, children: [Info] } { path: "foo/bar/baz", children: nil },
    struct { path: string, children: [Info] } { path: "x", children: nil },
    struct { path: string, children: [Info] } { path: "x/y", children: nil },
    struct { path: string, children: [Info] } { path: "a", children: [Info { abs: "/tmp/a/b", replaced: true, dir: true, actual: "" }] },
    struct { path: string, children: [Info] } { path: "a/b", children: [Info { abs: "/tmp/a/b/c", replaced: true, actual: "/tmp/replace/c" }] },
    struct { path: string, children: [Info] } { path: "d", children: [Info { abs: "/tmp/d/e", deleted: true }] },
    struct { path: string, children: [Info] } { path: "d/e", children: nil },
    struct { path: string, children: [Info] } { path: ".", children: [Info { abs: "/tmp/a", replaced: true, dir: true, actual: "" }, Info { abs: "/tmp/x", replaced: true, actual: "/tmp/replace/x" }] }
]

export function test_stat_info(mutable t: &testing::T) {
    let mutable tmp = "/tmp"
    if runtime::GOOS == "windows" {
        tmp = "C:\\tmp"
    }
    cwd = sync::once_value(function() -> string {
        return tmp
    })
    let win_fix = function(mutable s: string) -> string {
        if runtime::GOOS == "windows" {
            s = strings::replace_all(s, "/tmp", tmp)
            s = strings::replace_all(s, "/", "\\")
        }
        return s
    }
    let mutable overlay = stat_info_overlay
    overlay = win_fix(overlay)
    overlay = strings::replace_all(overlay, "\\", "\\\\")
    {
        let err = init_from_json(overlay as [byte])
        if err != nil {
            t.common.fatal(err)
        }
    }
    for tt in stat_info_tests {
        tt.path = win_fix(tt.path)
        tt.info.abs = win_fix(tt.info.abs)
        tt.info.actual = win_fix(tt.info.actual)
        let info = stat_inner(tt.path)
        if info != tt.info {
            t.common.errorf("stat(%#q):\nhave %+v\nwant %+v", tt.path, info, tt.info)
        }
    }
    for tt in stat_info_children_tests {
        tt.path = win_fix(tt.path)
        for (i, info) in tt.children {
            info.abs = win_fix(info.abs)
            info.actual = win_fix(info.actual)
            tt.children[i] = info
        }
        let mutable parent = stat_inner(win_fix(tt.path))
        let mutable children: [Info] = nil
        for (name, child) in parent.children() {
            if name != filepath::base(child.abs) {
                t.common.errorf("stat(%#q): child %#q has inconsistent abs %#q", tt.path, name, child.abs)
            }
            children = children.appending(child)
        }
        slices::sort_func(children, function(x: Info, y: Info) -> integer {
            return cmp(x.abs, y.abs)
        })
        if not slices::equal(children, tt.children) {
            t.common.errorf("stat(%#q) children:\nhave %+v\nwant %+v", tt.path, children, tt.children)
        }
    }
}

export function test_is_dir(mutable t: &testing::T) {
    init_overlay(t, "\n{\n\t\"Replace\": {\n\t\t\"subdir2/file2.txt\":  \"overlayfiles/subdir2_file2.txt\",\n\t\t\"subdir4\":            \"overlayfiles/subdir4\",\n\t\t\"subdir3/file3b.txt\": \"overlayfiles/subdir3_file3b.txt\",\n\t\t\"subdir5\":            \"\",\n\t\t\"subdir6\":            \"\"\n\t}\n}\n-- subdir1/file1.txt --\n\n-- subdir3/file3a.txt --\n33\n-- subdir4/file4.txt --\n444\n-- overlayfiles/subdir2_file2.txt --\n2\n-- overlayfiles/subdir3_file3b.txt --\n66666\n-- overlayfiles/subdir4 --\nx\n-- subdir6/file6.txt --\nsix\n")
    let cwd = cwd()
    let test_cases: [struct { path: string, want: boolean, want_err: boolean }] = [
        struct { path: string, want: boolean, want_err: boolean } { path: "", want: true, want_err: true },
        struct { path: string, want: boolean, want_err: boolean } { path: ".", want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: cwd, want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: cwd + (filepath::SEPARATOR as string), want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: filepath::join(cwd, "subdir1"), want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir1", want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir1" + (filepath::SEPARATOR as string), want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir1/file1.txt", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir1/doesntexist.txt", want: false, want_err: true },
        struct { path: string, want: boolean, want_err: boolean } { path: "doesntexist", want: false, want_err: true },
        struct { path: string, want: boolean, want_err: boolean } { path: filepath::join(cwd, "subdir2"), want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir2", want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir2" + (filepath::SEPARATOR as string), want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir2/file2.txt", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir2/doesntexist.txt", want: false, want_err: true },
        struct { path: string, want: boolean, want_err: boolean } { path: filepath::join(cwd, "subdir3"), want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir3", want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir3" + (filepath::SEPARATOR as string), want: true, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir3/file3a.txt", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir3/file3b.txt", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir3/doesntexist.txt", want: false, want_err: true },
        struct { path: string, want: boolean, want_err: boolean } { path: filepath::join(cwd, "subdir4"), want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir4", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir4" + (filepath::SEPARATOR as string), want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir4/file4.txt", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir4/doesntexist.txt", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: filepath::join(cwd, "subdir5"), want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir5", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir5" + (filepath::SEPARATOR as string), want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir5/file5.txt", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir5/doesntexist.txt", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: filepath::join(cwd, "subdir6"), want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir6", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir6" + (filepath::SEPARATOR as string), want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir6/file6.txt", want: false, want_err: false },
        struct { path: string, want: boolean, want_err: boolean } { path: "subdir6/doesntexist.txt", want: false, want_err: false }
    ]
    for tc in test_cases {
        let (got, err) = is_dir(tc.path)
        if err != nil {
            if not tc.want_err {
                t.common.errorf("IsDir(%q): got error with string %q, want no error", tc.path, err.error())
            }
            continue
        }
        if tc.want_err {
            t.common.errorf("IsDir(%q): got no error, want error", tc.path)
        }
        if tc.want != got {
            t.common.errorf("IsDir(%q) = %v, want %v", tc.path, got, tc.want)
        }
    }
}

const READ_DIR_OVERLAY = "\n{\n\t\"Replace\": {\n\t\t\"subdir2/file2.txt\":                 \"overlayfiles/subdir2_file2.txt\",\n\t\t\"subdir4\":                           \"overlayfiles/subdir4\",\n\t\t\"subdir3/file3b.txt\":                \"overlayfiles/subdir3_file3b.txt\",\n\t\t\"subdir5\":                           \"\",\n\t\t\"subdir6/asubsubdir/afile.txt\":      \"overlayfiles/subdir6_asubsubdir_afile.txt\",\n\t\t\"subdir6/asubsubdir/zfile.txt\":      \"overlayfiles/subdir6_asubsubdir_zfile.txt\",\n\t\t\"subdir6/zsubsubdir/file.txt\":       \"overlayfiles/subdir6_zsubsubdir_file.txt\",\n\t\t\"subdir7/asubsubdir/file.txt\":       \"overlayfiles/subdir7_asubsubdir_file.txt\",\n\t\t\"subdir7/zsubsubdir/file.txt\":       \"overlayfiles/subdir7_zsubsubdir_file.txt\",\n\t\t\"subdir8/doesntexist\":               \"this_file_doesnt_exist_anywhere\",\n\t\t\"other/pointstodir\":                 \"overlayfiles/this_is_a_directory\",\n\t\t\"parentoverwritten/subdir1\":         \"overlayfiles/parentoverwritten_subdir1\",\n\t\t\"subdir9/this_file_is_overlaid.txt\": \"overlayfiles/subdir9_this_file_is_overlaid.txt\",\n\t\t\"subdir10/only_deleted_file.txt\":    \"\",\n\t\t\"subdir11/deleted.txt\":              \"\",\n\t\t\"subdir11\":                          \"overlayfiles/subdir11\",\n\t\t\"textfile.txt/file.go\":              \"overlayfiles/textfile_txt_file.go\"\n\t}\n}\n-- subdir1/file1.txt --\n\n-- subdir3/file3a.txt --\n33\n-- subdir4/file4.txt --\n444\n-- subdir6/file.txt --\n-- subdir6/asubsubdir/file.txt --\n-- subdir6/anothersubsubdir/file.txt --\n-- subdir9/this_file_is_overlaid.txt --\n-- subdir10/only_deleted_file.txt --\nthis will be deleted in overlay\n-- subdir11/deleted.txt --\n-- parentoverwritten/subdir1/subdir2/subdir3/file.txt --\n-- textfile.txt --\nthis will be overridden by textfile.txt/file.go\n-- overlayfiles/subdir2_file2.txt --\n2\n-- overlayfiles/subdir3_file3b.txt --\n66666\n-- overlayfiles/subdir4 --\nx\n-- overlayfiles/subdir6_asubsubdir_afile.txt --\n-- overlayfiles/subdir6_asubsubdir_zfile.txt --\n-- overlayfiles/subdir6_zsubsubdir_file.txt --\n-- overlayfiles/subdir7_asubsubdir_file.txt --\n-- overlayfiles/subdir7_zsubsubdir_file.txt --\n-- overlayfiles/parentoverwritten_subdir1 --\nx\n-- overlayfiles/subdir9_this_file_is_overlaid.txt --\n99999999\n-- overlayfiles/subdir11 --\n-- overlayfiles/this_is_a_directory/file.txt --\n-- overlayfiles/textfile_txt_file.go --\nx\n"

export function test_read_dir(mutable t: &testing::T) {
    init_overlay(t, READ_DIR_OVERLAY)
    struct Entry {
        name: string,
        size: int64,
        is_dir: boolean,
    }
    let test_cases: [struct { dir: string, want: [Entry] }] = [struct { dir: string, want: [Entry] } { dir: ".", want: [
        Entry { name: "other", size: 0, is_dir: true },
        Entry { name: "overlayfiles", size: 0, is_dir: true },
        Entry { name: "parentoverwritten", size: 0, is_dir: true },
        Entry { name: "subdir1", size: 0, is_dir: true },
        Entry { name: "subdir10", size: 0, is_dir: true },
        Entry { name: "subdir11", size: 0, is_dir: false },
        Entry { name: "subdir2", size: 0, is_dir: true },
        Entry { name: "subdir3", size: 0, is_dir: true },
        Entry { name: "subdir4", size: 2, is_dir: false },
        Entry { name: "subdir6", size: 0, is_dir: true },
        Entry { name: "subdir7", size: 0, is_dir: true },
        Entry { name: "subdir8", size: 0, is_dir: true },
        Entry { name: "subdir9", size: 0, is_dir: true },
        Entry { name: "textfile.txt", size: 0, is_dir: true }
    ] }, struct { dir: string, want: [Entry] } { dir: "subdir1", want: [Entry { name: "file1.txt", size: 1, is_dir: false }] }, struct { dir: string, want: [Entry] } { dir: "subdir2", want: [Entry { name: "file2.txt", size: 2, is_dir: false }] }, struct { dir: string, want: [Entry] } { dir: "subdir3", want: [Entry { name: "file3a.txt", size: 3, is_dir: false }, Entry { name: "file3b.txt", size: 6, is_dir: false }] }, struct { dir: string, want: [Entry] } { dir: "subdir6", want: [Entry { name: "anothersubsubdir", size: 0, is_dir: true }, Entry { name: "asubsubdir", size: 0, is_dir: true }, Entry { name: "file.txt", size: 0, is_dir: false }, Entry { name: "zsubsubdir", size: 0, is_dir: true }] }, struct { dir: string, want: [Entry] } { dir: "subdir6/asubsubdir", want: [Entry { name: "afile.txt", size: 0, is_dir: false }, Entry { name: "file.txt", size: 0, is_dir: false }, Entry { name: "zfile.txt", size: 0, is_dir: false }] }, struct { dir: string, want: [Entry] } { dir: "subdir8", want: [Entry { name: "doesntexist", size: 0, is_dir: false }] }, struct { dir: string, want: [Entry] } { dir: "subdir9", want: [Entry { name: "this_file_is_overlaid.txt", size: 9, is_dir: false }] }, struct { dir: string, want: [Entry] } { dir: "subdir10", want: [] }, struct { dir: string, want: [Entry] } { dir: "parentoverwritten", want: [Entry { name: "subdir1", size: 2, is_dir: false }] }, struct { dir: string, want: [Entry] } { dir: "textfile.txt", want: [Entry { name: "file.go", size: 2, is_dir: false }] }]
    for tc in test_cases {
        let dir = tc.dir
        let mutable want = tc.want
        let (mutable infos, err) = read_dir(dir)
        if err != nil {
            t.common.errorf("ReadDir(%q): %v", dir, err)
            continue
        }
        while infos.length() > 0 or want.length() > 0 {
            when {
                want.length() == 0 or (infos.length() > 0 and infos[0].name() < want[0].name) => {
                    t.common.errorf("ReadDir(%q): unexpected entry: %s IsDir=%v", dir, infos[0].name(), infos[0].is_dir())
                    infos = infos[1..]
                }
                infos.length() == 0 or (want.length() > 0 and want[0].name < infos[0].name()) => {
                    t.common.errorf("ReadDir(%q): missing entry: %s IsDir=%v", dir, want[0].name, want[0].is_dir)
                    want = want[1..]
                }
                _ => {
                    if infos[0].is_dir() != want[0].is_dir {
                        t.common.errorf("ReadDir(%q): %s: IsDir=%v, want IsDir=%v", dir, want[0].name, infos[0].is_dir(), want[0].is_dir)
                    }
                    infos = infos[1..]
                    want = want[1..]
                }
            }
        }
    }
    let err_cases = [
        "subdir1/file1.txt", "subdir2/file2.txt", "subdir4", "subdir5",
        "parentoverwritten/subdir1/subdir2/subdir3", "parentoverwritten/subdir1/subdir2",
        "subdir11", "other/pointstodir"
    ]
    for dir in err_cases {
        let (_, err) = read_dir(dir)
        {
            let (_, ok) = try_as<&fs::PathError>(err)
            if not ok {
                t.common.errorf("ReadDir(%q): err = %T (%v), want fs.PathError", dir, err, err)
            }
        }
    }
}

export function test_glob(mutable t: &testing::T) {
    init_overlay(t, READ_DIR_OVERLAY)
    let test_cases: [struct { pattern: string, match: [string] }] = [struct { pattern: string, match: [string] } { pattern: "*o*", match: ["other", "overlayfiles", "parentoverwritten"] }, struct { pattern: string, match: [string] } { pattern: "subdir2/file2.txt", match: ["subdir2/file2.txt"] }, struct { pattern: string, match: [string] } { pattern: "*/*.txt", match: [
        "overlayfiles/subdir2_file2.txt", "overlayfiles/subdir3_file3b.txt",
        "overlayfiles/subdir6_asubsubdir_afile.txt", "overlayfiles/subdir6_asubsubdir_zfile.txt",
        "overlayfiles/subdir6_zsubsubdir_file.txt", "overlayfiles/subdir7_asubsubdir_file.txt",
        "overlayfiles/subdir7_zsubsubdir_file.txt",
        "overlayfiles/subdir9_this_file_is_overlaid.txt", "subdir1/file1.txt", "subdir2/file2.txt",
        "subdir3/file3a.txt", "subdir3/file3b.txt", "subdir6/file.txt",
        "subdir9/this_file_is_overlaid.txt"
    ] }]
    for tc in test_cases {
        let pattern = tc.pattern
        let (mutable match, err) = glob(pattern)
        if err != nil {
            t.common.errorf("Glob(%q): %v", pattern, err)
            continue
        }
        let mutable want = tc.match
        for (i, name) in want {
            if name != tc.pattern {
                want[i] = filepath::from_slash(name)
            }
        }
        while match.length() > 0 or want.length() > 0 {
            when {
                match.length() == 0 or (want.length() > 0 and want[0] < match[0]) => {
                    t.common.errorf("Glob(%q): missing match: %s", pattern, want[0])
                    want = want[1..]
                }
                want.length() == 0 or (match.length() > 0 and match[0] < want[0]) => {
                    t.common.errorf("Glob(%q): extra match: %s", pattern, match[0])
                    match = match[1..]
                }
                _ => {
                    want = want[1..]
                    match = match[1..]
                }
            }
        }
    }
}

export function test_actual(mutable t: &testing::T) {
    init_overlay(t, "\n{\n\t\"Replace\": {\n\t\t\"subdir2/file2.txt\":                 \"overlayfiles/subdir2_file2.txt\",\n\t\t\"subdir3/doesntexist\":               \"this_file_doesnt_exist_anywhere\",\n\t\t\"subdir4/this_file_is_overlaid.txt\": \"overlayfiles/subdir4_this_file_is_overlaid.txt\",\n\t\t\"subdir5/deleted.txt\":               \"\",\n\t\t\"parentoverwritten/subdir1\":         \"\"\n\t}\n}\n-- subdir1/file1.txt --\nfile 1\n-- subdir4/this_file_is_overlaid.txt --\nthese contents are replaced by the overlay\n-- parentoverwritten/subdir1/subdir2/subdir3/file.txt --\n-- subdir5/deleted.txt --\ndeleted\n-- overlayfiles/subdir2_file2.txt --\nfile 2\n-- overlayfiles/subdir4_this_file_is_overlaid.txt --\n99999999\n")
    let cwd = cwd()
    let test_cases: [struct { path: string, want_path: string, want_ok: boolean }] = [
        struct { path: string, want_path: string, want_ok: boolean } { path: "subdir1/file1.txt", want_path: "subdir1/file1.txt", want_ok: false },
        struct { path: string, want_path: string, want_ok: boolean } { path: "subdir2", want_path: "subdir2", want_ok: false },
        struct { path: string, want_path: string, want_ok: boolean } { path: "subdir2/file2.txt", want_path: filepath::join(cwd, "overlayfiles/subdir2_file2.txt"), want_ok: true },
        struct { path: string, want_path: string, want_ok: boolean } { path: "subdir3/doesntexist", want_path: filepath::join(cwd, "this_file_doesnt_exist_anywhere"), want_ok: true },
        struct { path: string, want_path: string, want_ok: boolean } { path: "subdir4/this_file_is_overlaid.txt", want_path: filepath::join(cwd, "overlayfiles/subdir4_this_file_is_overlaid.txt"), want_ok: true },
        struct { path: string, want_path: string, want_ok: boolean } { path: "subdir5", want_path: "subdir5", want_ok: false },
        struct { path: string, want_path: string, want_ok: boolean } { path: "subdir5/deleted.txt", want_path: "", want_ok: true }
    ]
    for tc in test_cases {
        let path = actual(tc.path)
        let ok = replaced(tc.path)
        if path != tc.want_path {
            t.common.errorf("Actual(%q) = %q, want %q", tc.path, path, tc.want_path)
        }
        if ok != tc.want_ok {
            t.common.errorf("Replaced(%q) = %v, want %v", tc.path, ok, tc.want_ok)
        }
    }
}

export function test_open(mutable t: &testing::T) {
    init_overlay(t, "\n{\n    \"Replace\": {\n\t\t\"subdir2/file2.txt\":                  \"overlayfiles/subdir2_file2.txt\",\n\t\t\"subdir3/doesntexist\":                \"this_file_doesnt_exist_anywhere\",\n\t\t\"subdir4/this_file_is_overlaid.txt\":  \"overlayfiles/subdir4_this_file_is_overlaid.txt\",\n\t\t\"subdir5/deleted.txt\":                \"\",\n\t\t\"parentoverwritten/subdir1\":          \"\",\n\t\t\"childoverlay/subdir1.txt/child.txt\": \"overlayfiles/child.txt\",\n\t\t\"subdir11/deleted.txt\":               \"\",\n\t\t\"subdir11\":                           \"overlayfiles/subdir11\",\n\t\t\"parentdeleted\":                      \"\",\n\t\t\"parentdeleted/file.txt\":             \"overlayfiles/parentdeleted_file.txt\"\n\t}\n}\n-- subdir11/deleted.txt --\n-- subdir1/file1.txt --\nfile 1\n-- subdir4/this_file_is_overlaid.txt --\nthese contents are replaced by the overlay\n-- parentoverwritten/subdir1/subdir2/subdir3/file.txt --\n-- childoverlay/subdir1.txt --\nthis file doesn't exist because the path\nchildoverlay/subdir1.txt/child.txt is in the overlay\n-- subdir5/deleted.txt --\ndeleted\n-- parentdeleted --\nthis will be deleted so that parentdeleted/file.txt can exist\n-- overlayfiles/subdir2_file2.txt --\nfile 2\n-- overlayfiles/subdir4_this_file_is_overlaid.txt --\n99999999\n-- overlayfiles/child.txt --\n-- overlayfiles/subdir11 --\n11\n-- overlayfiles/parentdeleted_file.txt --\nthis can exist because the parent directory is deleted\n")
    let test_cases: [struct { path: string, want_contents: string, is_err: boolean }] = [
        struct { path: string, want_contents: string, is_err: boolean } { path: "subdir1/file1.txt", want_contents: "file 1\n", is_err: false },
        struct { path: string, want_contents: string, is_err: boolean } { path: "subdir2/file2.txt", want_contents: "file 2\n", is_err: false },
        struct { path: string, want_contents: string, is_err: boolean } { path: "subdir3/doesntexist", want_contents: "", is_err: true },
        struct { path: string, want_contents: string, is_err: boolean } { path: "subdir4/this_file_is_overlaid.txt", want_contents: "99999999\n", is_err: false },
        struct { path: string, want_contents: string, is_err: boolean } { path: "subdir5/deleted.txt", want_contents: "", is_err: true },
        struct { path: string, want_contents: string, is_err: boolean } { path: "parentoverwritten/subdir1/subdir2/subdir3/file.txt", want_contents: "", is_err: true },
        struct { path: string, want_contents: string, is_err: boolean } { path: "childoverlay/subdir1.txt", want_contents: "", is_err: true },
        struct { path: string, want_contents: string, is_err: boolean } { path: "subdir11", want_contents: "11\n", is_err: false },
        struct { path: string, want_contents: string, is_err: boolean } { path: "parentdeleted/file.txt", want_contents: "this can exist because the parent directory is deleted\n", is_err: false }
    ]
    for tc in test_cases {
        let (mutable f, mutable err) = open(tc.path)
        if tc.is_err {
            if err == nil {
                f.close()
                t.common.errorf("Open(%q): got no error, but want error", tc.path)
            }
            continue
        }
        if err != nil {
            t.common.errorf("Open(%q): got error %v, want nil", tc.path, err)
            continue
        }
        let mutable contents: [byte] = nil
        (contents, err) = io::read_all(f)
        if err != nil {
            t.common.errorf("unexpected error reading contents of file: %v", err)
        }
        if contents as string != tc.want_contents {
            t.common.errorf("contents of file opened with Open(%q): got %q, want %q", tc.path, contents, tc.want_contents)
        }
        f.close()
    }
}

export function test_is_go_dir(mutable t: &testing::T) {
    init_overlay(t, "\n{\n\t\"Replace\": {\n\t\t\"goinoverlay/file.go\":       \"dummy\",\n\t\t\"directory/removed/by/file\": \"dummy\",\n\t\t\"directory_with_go_dir/dir.go/file.txt\": \"dummy\",\n\t\t\"otherdirectory/deleted.go\": \"\",\n\t\t\"nonexistentdirectory/deleted.go\": \"\",\n\t\t\"textfile.txt/file.go\": \"dummy\"\n\t}\n}\n-- dummy --\na destination file for the overlay entries to point to\ncontents don't matter for this test\n-- nogo/file.txt --\n-- goondisk/file.go --\n-- goinoverlay/file.txt --\n-- directory/removed/by/file/in/overlay/file.go --\n-- otherdirectory/deleted.go --\n-- textfile.txt --\n")
    let test_cases: [struct { dir: string, want: boolean, want_err: boolean }] = [
        struct { dir: string, want: boolean, want_err: boolean } { dir: "nogo", want: false, want_err: false },
        struct { dir: string, want: boolean, want_err: boolean } { dir: "goondisk", want: true, want_err: false },
        struct { dir: string, want: boolean, want_err: boolean } { dir: "goinoverlay", want: true, want_err: false },
        struct { dir: string, want: boolean, want_err: boolean } { dir: "directory/removed/by/file/in/overlay", want: false, want_err: false },
        struct { dir: string, want: boolean, want_err: boolean } { dir: "directory_with_go_dir", want: false, want_err: false },
        struct { dir: string, want: boolean, want_err: boolean } { dir: "otherdirectory", want: false, want_err: false },
        struct { dir: string, want: boolean, want_err: boolean } { dir: "nonexistentdirectory", want: false, want_err: false },
        struct { dir: string, want: boolean, want_err: boolean } { dir: "textfile.txt", want: true, want_err: false }
    ]
    for tc in test_cases {
        let (got, got_err) = is_go_dir(tc.dir)
        if tc.want_err {
            if got_err == nil {
                t.common.errorf("IsGoDir(%q): got %v, %v; want non-nil error", tc.dir, got, got_err)
            }
            continue
        }
        if got_err != nil {
            t.common.errorf("IsGoDir(%q): got %v, %v; want nil error", tc.dir, got, got_err)
        }
        if got != tc.want {
            t.common.errorf("IsGoDir(%q) = %v; want %v", tc.dir, got, tc.want)
        }
    }
}

export function test_walk(mutable t: &testing::T) {
    struct File {
        path: string,
        name: string,
        size: int64,
        mode: fs::FileMode,
        is_dir: boolean,
    }
    let test_cases: [struct { name: string, overlay: string, root: string, want_files: [File] }] = [struct { name: string, overlay: string, root: string, want_files: [File] } {
        name: "no overlay",
        overlay: "\n{}\n-- dir/file.txt --\n",
        root: "dir",
        want_files: [File { path: "dir", name: "dir", size: 0, mode: fs::MODE_DIR | 0o700, is_dir: true }, File { path: "dir/file.txt", name: "file.txt", size: 0, mode: 0o600, is_dir: false }],
    }, struct { name: string, overlay: string, root: string, want_files: [File] } {
        name: "overlay with different file",
        overlay: "\n{\n\t\"Replace\": {\n\t\t\"dir/file.txt\": \"dir/other.txt\"\n\t}\n}\n-- dir/file.txt --\n-- dir/other.txt --\ncontents of other file\n",
        root: "dir",
        want_files: [File { path: "dir", name: "dir", size: 0, mode: fs::MODE_DIR | 0o500, is_dir: true }, File { path: "dir/file.txt", name: "file.txt", size: 23, mode: 0o600, is_dir: false }, File { path: "dir/other.txt", name: "other.txt", size: 23, mode: 0o600, is_dir: false }],
    }, struct { name: string, overlay: string, root: string, want_files: [File] } {
        name: "overlay with new file",
        overlay: "\n{\n\t\"Replace\": {\n\t\t\"dir/file.txt\": \"dir/other.txt\"\n\t}\n}\n-- dir/other.txt --\ncontents of other file\n",
        root: "dir",
        want_files: [File { path: "dir", name: "dir", size: 0, mode: fs::MODE_DIR | 0o500, is_dir: true }, File { path: "dir/file.txt", name: "file.txt", size: 23, mode: 0o600, is_dir: false }, File { path: "dir/other.txt", name: "other.txt", size: 23, mode: 0o600, is_dir: false }],
    }, struct { name: string, overlay: string, root: string, want_files: [File] } {
        name: "overlay with new directory",
        overlay: "\n{\n\t\"Replace\": {\n\t\t\"dir/subdir/file.txt\": \"dir/other.txt\"\n\t}\n}\n-- dir/other.txt --\ncontents of other file\n",
        root: "dir",
        want_files: [File { path: "dir", name: "dir", size: 0, mode: fs::MODE_DIR | 0o500, is_dir: true }, File { path: "dir/other.txt", name: "other.txt", size: 23, mode: 0o600, is_dir: false }, File { path: "dir/subdir", name: "subdir", size: 0, mode: fs::MODE_DIR | 0o500, is_dir: true }, File { path: "dir/subdir/file.txt", name: "file.txt", size: 23, mode: 0o600, is_dir: false }],
    }]
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            init_overlay(t, tc.overlay)
            let mutable got: [File] = nil
            walk_dir(tc.root, function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
                let mutable info: fs::FileInfo = nil
                (info, err) = d.info()
                if err != nil {
                    t.common.fatal(err)
                }
                if info.name() != d.name() {
                    t.common.errorf("walk %s: d.Name() = %q, but info.Name() = %q", path, d.name(), info.name())
                }
                if info.is_dir() != d.is_dir() {
                    t.common.errorf("walk %s: d.IsDir() = %v, but info.IsDir() = %v", path, d.is_dir(), info.is_dir())
                }
                if info.mode().type() != d.type() {
                    t.common.errorf("walk %s: d.Type() = %v, but info.Mode().Type() = %v", path, d.type(), info.mode().type())
                }
                got = got.appending(File { path: path, name: d.name(), size: info.size(), mode: info.mode(), is_dir: d.is_dir() })
                return nil
            })
            if got.length() != tc.want_files.length() {
                t.common.errorf("Walk: saw %#v in walk; want %#v", got, tc.want_files)
            }
            {
                let mutable i = 0
                while i < got.length() and i < tc.want_files.length() {
                    let want_path = filepath::from_slash(tc.want_files[i].path)
                    if got[i].path != want_path {
                        t.common.errorf("walk #%d: path = %q, want %q", i, got[i].path, want_path)
                    }
                    if got[i].name != tc.want_files[i].name {
                        t.common.errorf("walk %s: Name = %q, want %q", got[i].path, got[i].name, tc.want_files[i].name)
                    }
                    if got[i].mode & (fs::MODE_DIR | 0o700) != tc.want_files[i].mode {
                        t.common.errorf("walk %s: Mode = %q, want %q", got[i].path, got[i].mode & (fs::MODE_DIR | 0o700), tc.want_files[i].mode)
                    }
                    if got[i].is_dir != tc.want_files[i].is_dir {
                        t.common.errorf("walk %s: IsDir = %v, want %v", got[i].path, got[i].is_dir, tc.want_files[i].is_dir)
                    }
                    i += 1
                }
            }
        })
    }
}

export function test_walk_skip_dir(mutable t: &testing::T) {
    init_overlay(t, "\n{\n\t\"Replace\": {\n\t\t\"dir/skip/file.go\": \"dummy.txt\",\n\t\t\"dir/dontskip/file.go\": \"dummy.txt\",\n\t\t\"dir/dontskip/skip/file.go\": \"dummy.txt\"\n\t}\n}\n-- dummy.txt --\n")
    let mutable seen: [string] = nil
    walk_dir("dir", function(path: string, d: fs::DirEntry, err: Error) -> Error {
        seen = seen.appending(filepath::to_slash(path))
        if d.name() == "skip" {
            return filepath::skip_dir
        }
        return nil
    })
    let want_seen = ["dir", "dir/dontskip", "dir/dontskip/file.go", "dir/dontskip/skip", "dir/skip"]
    if seen.length() != want_seen.length() {
        t.common.errorf("paths seen in walk: got %v entries; want %v entries", seen.length(), want_seen.length())
    }
    {
        let mutable i = 0
        while i < seen.length() and i < want_seen.length() {
            if seen[i] != want_seen[i] {
                t.common.errorf("path #%v seen walking tree: want %q, got %q", i, seen[i], want_seen[i])
            }
            i += 1
        }
    }
}

export function test_walk_skip_all(mutable t: &testing::T) {
    init_overlay(t, "\n{\n\t\"Replace\": {\n\t\t\"dir/subdir1/foo1\": \"dummy.txt\",\n\t\t\"dir/subdir1/foo2\": \"dummy.txt\",\n\t\t\"dir/subdir1/foo3\": \"dummy.txt\",\n\t\t\"dir/subdir2/foo4\": \"dummy.txt\",\n\t\t\"dir/zzlast\": \"dummy.txt\"\n\t}\n}\n-- dummy.txt --\n")
    let mutable seen: [string] = nil
    walk_dir("dir", function(path: string, d: fs::DirEntry, err: Error) -> Error {
        seen = seen.appending(filepath::to_slash(path))
        if d.name() == "foo2" {
            return filepath::skip_all
        }
        return nil
    })
    let want_seen = ["dir", "dir/subdir1", "dir/subdir1/foo1", "dir/subdir1/foo2"]
    if seen.length() != want_seen.length() {
        t.common.errorf("paths seen in walk: got %v entries; want %v entries", seen.length(), want_seen.length())
    }
    {
        let mutable i = 0
        while i < seen.length() and i < want_seen.length() {
            if seen[i] != want_seen[i] {
                t.common.errorf("path %#v seen walking tree: got %q, want %q", i, seen[i], want_seen[i])
            }
            i += 1
        }
    }
}

export function test_walk_error(mutable t: &testing::T) {
    init_overlay(t, "{}")
    let mutable already_called = false
    let err = walk_dir("foo", function(path: string, d: fs::DirEntry, err: Error) -> Error {
        if already_called {
            t.common.fatal("expected walk function to be called exactly once, but it was called more than once")
        }
        already_called = true
        return errors::new("returned from function")
    })
    if not already_called {
        t.common.fatal("expected walk function to be called exactly once, but it was never called")
    }
    if err == nil {
        t.common.fatalf("Walk: got no error, want error")
    }
    if err.error() != "returned from function" {
        t.common.fatalf("Walk: got error %v, want \"returned from function\" error", err)
    }
}

export function test_walk_symlink(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    init_overlay(t, "{\n\t\"Replace\": {\"overlay_symlink/file\": \"symlink/file\"}\n}\n-- dir/file --")
    {
        let err = os::symlink("dir", "symlink")
        if err != nil {
            t.common.error(err)
        }
    }
    let test_cases: [struct { name: string, dir: string, want_files: [string] }] = [
        struct { name: string, dir: string, want_files: [string] } { name: "control", dir: "dir", want_files: ["dir", filepath::join("dir", "file")] },
        struct { name: string, dir: string, want_files: [string] } { name: "symlink_to_dir", dir: "symlink", want_files: ["symlink"] },
        struct { name: string, dir: string, want_files: [string] } { name: "overlay_to_symlink_to_dir", dir: "overlay_symlink", want_files: ["overlay_symlink", filepath::join("overlay_symlink", "file")] },
        struct { name: string, dir: string, want_files: [string] } { name: "symlink_with_slash", dir: "symlink" + (filepath::SEPARATOR as string), want_files: ["symlink" + (filepath::SEPARATOR as string), filepath::join("symlink", "file")] },
        struct { name: string, dir: string, want_files: [string] } { name: "overlay_to_symlink_to_dir", dir: "overlay_symlink" + (filepath::SEPARATOR as string), want_files: ["overlay_symlink" + (filepath::SEPARATOR as string), filepath::join("overlay_symlink", "file")] }
    ]
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable got: [string] = nil
            let err = walk_dir(tc.dir, function(path: string, d: fs::DirEntry, err: Error) -> Error {
                t.common.logf("walk %q", path)
                got = got.appending(path)
                if err != nil {
                    t.common.errorf("walkfn: got non nil err argument: %v, want nil err argument", err)
                }
                return nil
            })
            if err != nil {
                t.common.errorf("Walk: got error %q, want nil", err)
            }
            if not reflect::deep_equal(got, tc.want_files) {
                t.common.errorf("files examined by walk: got %v, want %v", got, tc.want_files)
            }
        })
    }
}

export function test_lstat(mutable t: &testing::T) {
    struct File {
        name: string,
        size: int64,
        mode: fs::FileMode,
        is_dir: boolean,
    }
    let test_cases: [struct { name: string, overlay: string, path: string, want: File, want_err: boolean }] = [struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "regular_file",
        overlay: "{}\n-- file.txt --\ncontents",
        path: "file.txt",
        want: File { name: "file.txt", size: 9, mode: 0o600, is_dir: false },
        want_err: false,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "new_file_in_overlay",
        overlay: "{\"Replace\": {\"file.txt\": \"dummy.txt\"}}\n-- dummy.txt --\ncontents",
        path: "file.txt",
        want: File { name: "file.txt", size: 9, mode: 0o600, is_dir: false },
        want_err: false,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "file_replaced_in_overlay",
        overlay: "{\"Replace\": {\"file.txt\": \"dummy.txt\"}}\n-- file.txt --\n-- dummy.txt --\ncontents",
        path: "file.txt",
        want: File { name: "file.txt", size: 9, mode: 0o600, is_dir: false },
        want_err: false,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "file_cant_exist",
        overlay: "{\"Replace\": {\"deleted\": \"dummy.txt\"}}\n-- deleted/file.txt --\n-- dummy.txt --\n",
        path: "deleted/file.txt",
        want: File {},
        want_err: true,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "deleted",
        overlay: "{\"Replace\": {\"deleted\": \"\"}}\n-- deleted --\n",
        path: "deleted",
        want: File {},
        want_err: true,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "dir_on_disk",
        overlay: "{}\n-- dir/foo.txt --\n",
        path: "dir",
        want: File { name: "dir", size: 0, mode: 0o700 | fs::MODE_DIR, is_dir: true },
        want_err: false,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "dir_in_overlay",
        overlay: "{\"Replace\": {\"dir/file.txt\": \"dummy.txt\"}}\n-- dummy.txt --\n",
        path: "dir",
        want: File { name: "dir", size: 0, mode: 0o500 | fs::MODE_DIR, is_dir: true },
        want_err: false,
    }]
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            init_overlay(t, tc.overlay)
            let (got, err) = lstat(tc.path)
            if tc.want_err {
                if err == nil {
                    t.common.errorf("lstat(%q): got no error, want error", tc.path)
                }
                return
            }
            if err != nil {
                t.common.fatalf("lstat(%q): got error %v, want no error", tc.path, err)
            }
            if got.name() != tc.want.name {
                t.common.errorf("lstat(%q).Name(): got %q, want %q", tc.path, got.name(), tc.want.name)
            }
            if got.mode() & (fs::MODE_DIR | 0o700) != tc.want.mode {
                t.common.errorf("lstat(%q).Mode()&(fs.ModeDir|0700): got %v, want %v", tc.path, got.mode() & (fs::MODE_DIR | 0o700), tc.want.mode)
            }
            if got.is_dir() != tc.want.is_dir {
                t.common.errorf("lstat(%q).IsDir(): got %v, want %v", tc.path, got.is_dir(), tc.want.is_dir)
            }
            if tc.want.is_dir {
                return
            }
            if got.size() != tc.want.size {
                t.common.errorf("lstat(%q).Size(): got %v, want %v", tc.path, got.size(), tc.want.size)
            }
        })
    }
}

export function test_stat(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    struct File {
        name: string,
        size: int64,
        mode: os::FileMode,
        is_dir: boolean,
    }
    let test_cases: [struct { name: string, overlay: string, path: string, want: File, want_err: boolean }] = [struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "regular_file",
        overlay: "{}\n-- file.txt --\ncontents",
        path: "file.txt",
        want: File { name: "file.txt", size: 9, mode: 0o600, is_dir: false },
        want_err: false,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "new_file_in_overlay",
        overlay: "{\"Replace\": {\"file.txt\": \"dummy.txt\"}}\n-- dummy.txt --\ncontents",
        path: "file.txt",
        want: File { name: "file.txt", size: 9, mode: 0o600, is_dir: false },
        want_err: false,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "file_replaced_in_overlay",
        overlay: "{\"Replace\": {\"file.txt\": \"dummy.txt\"}}\n-- file.txt --\n-- dummy.txt --\ncontents",
        path: "file.txt",
        want: File { name: "file.txt", size: 9, mode: 0o600, is_dir: false },
        want_err: false,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "file_cant_exist",
        overlay: "{\"Replace\": {\"deleted\": \"dummy.txt\"}}\n-- deleted/file.txt --\n-- dummy.txt --\n",
        path: "deleted/file.txt",
        want: File {},
        want_err: true,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "deleted",
        overlay: "{\"Replace\": {\"deleted\": \"\"}}\n-- deleted --\n",
        path: "deleted",
        want: File {},
        want_err: true,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "dir_on_disk",
        overlay: "{}\n-- dir/foo.txt --\n",
        path: "dir",
        want: File { name: "dir", size: 0, mode: 0o700 | os::MODE_DIR, is_dir: true },
        want_err: false,
    }, struct { name: string, overlay: string, path: string, want: File, want_err: boolean } {
        name: "dir_in_overlay",
        overlay: "{\"Replace\": {\"dir/file.txt\": \"dummy.txt\"}}\n-- dummy.txt --\n",
        path: "dir",
        want: File { name: "dir", size: 0, mode: 0o500 | os::MODE_DIR, is_dir: true },
        want_err: false,
    }]
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            init_overlay(t, tc.overlay)
            let (got, err) = stat(tc.path)
            if tc.want_err {
                if err == nil {
                    t.common.errorf("Stat(%q): got no error, want error", tc.path)
                }
                return
            }
            if err != nil {
                t.common.fatalf("Stat(%q): got error %v, want no error", tc.path, err)
            }
            if got.name() != tc.want.name {
                t.common.errorf("Stat(%q).Name(): got %q, want %q", tc.path, got.name(), tc.want.name)
            }
            if got.mode() & (os::MODE_DIR | 0o700) != tc.want.mode {
                t.common.errorf("Stat(%q).Mode()&(os.ModeDir|0700): got %v, want %v", tc.path, got.mode() & (os::MODE_DIR | 0o700), tc.want.mode)
            }
            if got.is_dir() != tc.want.is_dir {
                t.common.errorf("Stat(%q).IsDir(): got %v, want %v", tc.path, got.is_dir(), tc.want.is_dir)
            }
            if tc.want.is_dir {
                return
            }
            if got.size() != tc.want.size {
                t.common.errorf("Stat(%q).Size(): got %v, want %v", tc.path, got.size(), tc.want.size)
            }
        })
    }
}

export function test_stat_symlink(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    init_overlay(t, "{\n\t\"Replace\": {\"file.go\": \"symlink\"}\n}\n-- to.go --\n0123456789\n")
    {
        let err = os::symlink("to.go", "symlink")
        if err != nil {
            t.common.error(err)
        }
    }
    let f = "file.go"
    let (fi, err) = stat(f)
    if err != nil {
        t.common.errorf("Stat(%q): got error %q, want nil error", f, err)
    }
    if not fi.mode().is_regular() {
        t.common.errorf("Stat(%q).Mode(): got %v, want regular mode", f, fi.mode())
    }
    if fi.size() != 11 {
        t.common.errorf("Stat(%q).Size(): got %v, want 11", f, fi.size())
    }
}

export function test_bind_overlay(t: &testing::T) {
    init_overlay(t, "{\"Replace\": {\"mtpt/x.go\": \"xx.go\"}}\n-- mtpt/x.go --\nmtpt/x.go\n-- mtpt/y.go --\nmtpt/y.go\n-- mtpt2/x.go --\nmtpt/x.go\n-- replaced/x.go --\nreplaced/x.go\n-- replaced/x/y/z.go --\nreplaced/x/y/z.go\n-- xx.go --\nxx.go\n")
    test_read_file(t, "mtpt/x.go", "xx.go\n")
    bind("replaced", "mtpt")
    test_read_file(t, "mtpt/x.go", "replaced/x.go\n")
    test_read_dir_inner(t, "mtpt/x", "y/")
    test_read_dir_inner(t, "mtpt/x/y", "z.go")
    test_read_file(t, "mtpt/x/y/z.go", "replaced/x/y/z.go\n")
    test_read_file(t, "mtpt/y.go", "ERROR")
    bind("replaced", "mtpt2/a/b")
    test_read_dir_inner(t, "mtpt2", "a/", "x.go")
    test_read_dir_inner(t, "mtpt2/a", "b/")
    test_read_dir_inner(t, "mtpt2/a/b", "x/", "x.go")
    test_read_file(t, "mtpt2/a/b/x.go", "replaced/x.go\n")
}

let bad_overlay_tests: [struct { json: string, err: string }] = [
    struct { json: string, err: string } { json: "{", err: "parsing overlay JSON: unexpected end of JSON input" },
    struct { json: string, err: string } { json: "{\"Replace\": {\"\":\"a\"}}", err: "empty string key in overlay map" },
    struct { json: string, err: string } { json: "{\"Replace\": {\"/tmp/x\": \"y\", \"x\": \"y\"}}", err: "duplicate paths /tmp/x and x in overlay map" },
    struct { json: string, err: string } { json: "{\"Replace\": {\"/tmp/x/z\": \"z\", \"x\":\"y\"}}", err: "inconsistent files /tmp/x and /tmp/x/z in overlay map" },
    struct { json: string, err: string } { json: "{\"Replace\": {\"/tmp/x/z/z2\": \"z\", \"x\":\"y\"}}", err: "inconsistent files /tmp/x and /tmp/x/z/z2 in overlay map" },
    struct { json: string, err: string } { json: "{\"Replace\": {\"/tmp/x\": \"y\", \"x/z/z2\": \"z\"}}", err: "inconsistent files /tmp/x and /tmp/x/z/z2 in overlay map" }
]

export function test_bad_overlay(mutable t: &testing::T) {
    let mutable tmp = "/tmp"
    if runtime::GOOS == "windows" {
        tmp = "C:\\tmp"
    }
    cwd = sync::once_value(function() -> string {
        return tmp
    })
    defer reset_for_testing()
    for (i, tt) in bad_overlay_tests {
        if runtime::GOOS == "windows" {
            tt.json = strings::replace_all(tt.json, "/tmp", tmp)
            tt.json = strings::replace_all(tt.json, "/", "\\")
            tt.json = strings::replace_all(tt.json, "\\", "\\\\")
            tt.err = strings::replace_all(tt.err, "/tmp", tmp)
            tt.err = strings::replace_all(tt.err, "/", "\\")
        }
        let err = init_from_json(tt.json as [byte])
        if err == nil or err.error() != tt.err {
            t.common.errorf("#%d: err=%v, want %q", i, err, tt.err)
        }
    }
}

function test_read_file(mutable t: &testing::T, name: string, want: string) {
    t.common.helper()
    let (data, err) = read_file(name)
    if want == "ERROR" {
        if data != nil or err == nil {
            t.common.errorf("ReadFile(%q) = %q, %v, want nil, error", name, data, err)
        }
        return
    }
    if data as string != want or err != nil {
        t.common.errorf("ReadFile(%q) = %q, %v, want %q, nil", name, data, err, want)
    }
}

function test_read_dir_inner(mutable t: &testing::T, name: string, want: [string]...) {
    t.common.helper()
    let (dirs, err) = read_dir(name)
    let mutable names: [string] = nil
    for d in dirs {
        let mutable name = d.name()
        if d.is_dir() {
            name += "/"
        }
        names = names.appending(name)
    }
    if not slices::equal(names, want) or err != nil {
        t.common.errorf("ReadDir(%q) = %q, %v, want %q, nil", name, names, err, want)
    }
}
