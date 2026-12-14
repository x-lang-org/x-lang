// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/cfile/ts_test.go
module cfile

import encoding.json
import flag
import internal.coverage
import internal.testenv
import os
import os.exec
import path.filepath
import strings
import testing
import unsafe as _

function test_go_cover_dir(mutable t: &testing::T) -> string {
    {
        let f = flag::lookup("test.gocoverdir")
        if f != nil {
            {
                let dir = f.value.string()
                if dir != "" {
                    return dir
                }
            }
        }
    }
    return t.temp_dir()
}

// test_test_support does a basic verification of the functionality in
// ProcessCoverTestDir (doing this here as opposed to
// relying on other test paths will provide a better signal when
// running "go test -cover" for this package).
export function test_test_support(mutable t: &testing::T) {
    if testing::cover_mode() == "" {
        return
    }
    let tgcd = test_go_cover_dir(t)
    t.logf("testing.testGoCoverDir() returns %s mode=%s\n", tgcd, testing::cover_mode())
    let textfile = filepath::join(t.temp_dir(), "file.txt")
    let mutable sb = strings::Builder {}
    let err = process_cover_test_dir(tgcd, textfile, testing::cover_mode(), "", &sb, nil)
    if err != nil {
        t.fatalf("bad: %v", err)
    }
    {
        let (mutable inf, err) = os::open(textfile)
        if err != nil {
            t.fatalf("problems opening text file %s: %v", textfile, err)
        } else {
            inf.close()
        }
    }
    let strout = sb.string()
    let want = "of statements"
    if not strings::contains(strout, want) {
        t.logf("output from run: %s\n", strout)
        t.fatalf("percent output missing token: %q", want)
    }
}

// Kicks off a sub-test to verify that Snapshot() works properly.
// We do this as a separate shell-out, so as to avoid potential
// interactions with -coverpkg. For example, if you do
// $ cd `go env GOROOT`
// $ cd src/internal/coverage
// $ go test -coverpkg=internal/coverage/decodecounter ./...
// ...
// $
// The previous version of this test could fail due to the fact
// that "cfile" itself was not being instrumented, as in the
// scenario above.
export function test_coverage_snapshot(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    let args = [
        "test", "-tags", "SELECT_USING_THIS_TAG", "-cover", "-run=TestCoverageSnapshotImpl",
        "internal/coverage/cfile"
    ]
    let mutable cmd = exec::command(testenv::go_tool_path(t), args...)
    {
        let (b, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("go test failed (%v): %s", err, b)
        }
    }
}

const HELLOGO = "\npackage main\n\nfunc main() {\n  println(\"hello\")\n}\n"

// Returns a pair F,T where F is a meta-data file generated from
// "hello.go" above, and T is a token to look for that should be
// present in the coverage report from F.
function gen_aux_meta(mutable t: &testing::T, dstdir: string) -> (string, string) {
    let src = filepath::join(dstdir, "hello.go")
    {
        let err = os::write_file(src, HELLOGO as [byte], 0o777)
        if err != nil {
            t.fatalf("write failed: %v", err)
        }
    }
    let args = ["run", "-covermode=" + testing::cover_mode(), src]
    let mutable cmd = exec::command(testenv::go_tool_path(t), args...)
    cmd.env = update_go_cover_dir(os::environ(), dstdir, true)
    {
        let (b, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("go run failed (%v): %s", err, b)
        }
    }
    let (files, err) = os::read_dir(dstdir)
    if err != nil {
        t.fatalf("reading %s: %v", dstdir, err)
    }
    for f in files {
        if strings::has_prefix(f.name(), "covmeta") {
            return (filepath::join(dstdir, f.name()), "hello.go:")
        }
    }
    t.fatalf("could not locate generated meta-data file")
    return ("", "")
}

export function test_aux_meta_data_files(mutable t: &testing::T) {
    if testing::cover_mode() == "" {
        return
    }
    testenv::must_have_go_run(t)
    let tgcd = test_go_cover_dir(t)
    t.logf("testing.testGoCoverDir() returns %s mode=%s\n", tgcd, testing::cover_mode())
    let td = t.temp_dir()
    let othermetadir = filepath::join(td, "othermeta")
    {
        let err = os::mkdir(othermetadir, 0o777)
        if err != nil {
            t.fatalf("mkdir failed: %v", err)
        }
    }
    let (mfile, token) = gen_aux_meta(t, othermetadir)
    let metafiles = filepath::join(tgcd, coverage::META_FILES_FILE_NAME)
    let mfc = coverage::MetaFileCollection { import_paths: ["command-line-arguments"], meta_file_fragments: [mfile] }
    let (jdata, mutable err) = json::marshal(mfc)
    if err != nil {
        t.fatalf("marshal MetaFileCollection: %v", err)
    }
    {
        let err = os::write_file(metafiles, jdata, 0o666)
        if err != nil {
            t.fatalf("write failed: %v", err)
        }
    }
    let mutable sb = strings::Builder {}
    let textfile = filepath::join(td, "file2.txt")
    err = process_cover_test_dir(tgcd, textfile, testing::cover_mode(), "", &sb, nil)
    if err != nil {
        t.fatalf("bad: %v", err)
    }
    {
        err = os::remove(metafiles)
        if err != nil {
            t.fatalf("removing metafiles file: %v", err)
        }
    }
    let mutable contents: [byte] = nil
    (contents, err) = os::read_file(textfile)
    let strc = contents as string
    if err != nil {
        t.fatalf("problems reading text file %s: %v", textfile, err)
    }
    if not strings::contains(strc, token) {
        t.logf("content: %s\n", contents as string)
        t.fatalf("cov profile does not contain aux meta content %q", token)
    }
}
