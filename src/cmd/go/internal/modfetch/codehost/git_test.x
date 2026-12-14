// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/codehost/git_test.go
module codehost

import archive.zip
import bytes
import cmd.go.internal.cfg
import cmd.go.internal.vcweb.vcstest
import context
import flag
import internal.testenv
import io
import io.fs
import log
import os
import path
import path.filepath
import reflect
import runtime
import strings
import sync
import testing
import time
import "golang.org/x/mod/semver"

export function test_main(m: &testing::M) {
    flag::parse()
    {
        let err = test_main_inner(m)
        if err != nil {
            log::fatal(err)
        }
    }
}

let mutable gitrepo1: string = ""

let mutable gitsha256repo: string = ""

let mutable hgrepo1: string = ""

let mutable vgotest1: string = ""

let alt_repos = function() -> [string] {
    return ["localGitRepo", hgrepo1]
}

// local_git_repo is like gitrepo1 but allows archive access
// (although that doesn't really matter after CL 120041),
// and has a file:// URL instead of http:// or https://
// (which might still matter).
let mutable local_git_repo: string = ""

// local_git_url initializes the repo in localGitRepo and returns its URL.
function local_git_url(t: testing::TB) -> string {
    testenv::must_have_exec_path(t, "git")
    if runtime::GOOS == "android" and strings::has_suffix(testenv::builder(), "-corellium") {
        testenv::skip_flaky(t, 59940)
    }
    local_git_url_once.do(function() {
        (_, local_git_url_err) = run(context::background(), "", "git", "clone", "--mirror", gitrepo1, local_git_repo)
        if local_git_url_err != nil {
            return
        }
        let mutable repo = GitRepo { dir: local_git_repo }
        (_, local_git_url_err) = repo.run_git(context::background(), "git", "config", "daemon.uploadarch", "true")
    })
    if local_git_url_err != nil {
        t.fatal(local_git_url_err)
    }
    if strings::has_prefix(local_git_repo, "/") {
        return "file://" + local_git_repo
    } else {
        return "file:///" + filepath::to_slash(local_git_repo)
    }
}

let mutable local_git_url_once = sync::Once {}

let mutable local_git_url_err: Error = nil

function test_main_inner(mutable m: &testing::M) -> Error {
    let mutable err: Error = nil
    cfg::build_x = testing::verbose()
    let mutable srv: &vcstest::Server = nil
    (srv, err) = vcstest::new_server()
    if err != nil {
        return err
    }
    defer function() {
        {
            let close_err = srv.close()
            if err == nil {
                err = close_err
            }
        }
    }()
    gitrepo1 = srv.http.url + "/git/gitrepo1"
    gitsha256repo = srv.http.url + "/git/gitrepo-sha256"
    hgrepo1 = srv.http.url + "/hg/hgrepo1"
    vgotest1 = srv.http.url + "/git/vgotest1"
    let mutable dir: string = ""
    (dir, err) = os::mkdir_temp("", "gitrepo-test-")
    if err != nil {
        return err
    }
    defer function() {
        {
            let rm_err = os::remove_all(dir)
            if err == nil {
                err = rm_err
            }
        }
    }()
    local_git_repo = filepath::join(dir, "gitrepo2")
    cfg::gomodcache = filepath::join(dir, "modcache")
    cfg::mod_cache_rw = true
    m.run()
    return nil
}

function test_context(t: testing::TB) -> context::Context {
    let w = new_test_writer(t)
    return cfg::with_build_x_writer(context::background(), w)
}

// A testWriter is an io.Writer that writes to a test's log.
// The writer batches written data until the last byte of a write is a newline
// character, then flushes the batched data as a single call to Logf.
// Any remaining unflushed data is logged during Cleanup.
struct TestWriter {
    t: testing::TB,
    mu: sync::Mutex,
    buf: bytes::Buffer,
}

function new_test_writer(t: testing::TB) -> &TestWriter {
    let mutable w = &TestWriter { t: t }
    t.cleanup(function() {
        w.mu.lock()
        defer w.mu.unlock()
        {
            let b = w.buf.bytes()
            if b.length() > 0 {
                w.t.logf("%s", b)
                w.buf.reset()
            }
        }
    })
    return w
}

export function (mutable w: &TestWriter).write(p: [byte]) -> (integer, Error) {
    w.mu.lock()
    defer w.mu.unlock()
    let (n, err) = w.buf.write(p)
    {
        let b = w.buf.bytes()
        if b.length() > 0 and b[b.length() - 1] == '\n' {
            w.t.logf("%s", b)
            w.buf.reset()
        }
    }
    return (n, err)
}

function test_repo(ctx: context::Context, mutable t: &testing::T, remote: string) -> (Repo, Error) {
    if remote == "localGitRepo" {
        return new_repo(ctx, "git", local_git_url(t), false)
    }
    let mutable vcs_name = "git"
    for k in ["hg"] {
        if strings::contains(remote, "/" + k + "/") {
            vcs_name = k
        }
    }
    if testing::short() and vcs_name == "hg" {
        t.common.skipf("skipping hg test in short mode: hg is slow")
    }
    testenv::must_have_exec_path(t, vcs_name)
    if runtime::GOOS == "android" and strings::has_suffix(testenv::builder(), "-corellium") {
        testenv::skip_flaky(t, 59940)
    }
    return new_repo(ctx, vcs_name, remote, false)
}

export function test_extract_git_version(mutable t: &testing::T) {
    t.parallel()
    for tbl in [
        struct { in: string, exp: string } { in: "git version 2.52.0.rc2", exp: "v2.52.0" },
        struct { in: string, exp: string } { in: "git version 2.52.0.38.g5e6e4854e0", exp: "v2.52.0" },
        struct { in: string, exp: string } { in: "git version 2.51.2", exp: "v2.51.2" },
        struct { in: string, exp: string } { in: "git version 1.5.0.5.GIT", exp: "v1.5.0" },
        struct { in: string, exp: string } { in: "git version 1.5.1-rc3.GIT", exp: "v1.5.1" },
        struct { in: string, exp: string } { in: "git version 1.5.2.GIT", exp: "v1.5.2" },
        struct { in: string, exp: string } { in: "git version 2.43.0.rc2.23.gc3cc3e1da7", exp: "v2.43.0" }
    ] {
        t.run(tbl.exp, function(mutable t: &testing::T) {
            let (out, extr_err) = extract_git_version(tbl.in as [byte])
            if extr_err != nil {
                t.common.errorf("failed to extract git version from %q: %s", tbl.in, extr_err)
            }
            if out != tbl.exp {
                t.common.errorf("unexpected git version extractGitVersion(%q) = %q; want %q", tbl.in, out, tbl.exp)
            }
        })
    }
}

export function test_tags(mutable t: &testing::T) {
    let (git_vers, git_vers_err) = git_version()
    if git_vers_err != nil {
        t.common.logf("git version check failed: %s", git_vers_err)
    }
    struct TagsTest {
        repo: string,
        prefix: string,
        tags: [Tag],
        def_git_hash: string,
    }
    let run_test = function(tt: TagsTest) -> (&testing::T) -> unit {
        return function(mutable t: &testing::T) {
            if tt.repo == gitsha256repo and semver::compare(git_vers, MIN_GIT_SHA256_VERS) < 0 {
                t.common.skipf("git version is too old (%+v); skipping git sha256 test", git_vers)
            }
            let ctx = test_context(t)
            if tt.def_git_hash != "" {
                t.setenv("GIT_DEFAULT_HASH", tt.def_git_hash)
            }
            let (r, mutable err) = test_repo(ctx, t, tt.repo)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable tags: &Tags = nil
            (tags, err) = r.tags(ctx, tt.prefix)
            if err != nil {
                t.common.fatal(err)
            }
            if tags == nil or not reflect::deep_equal(tags.list, tt.tags) {
                t.common.errorf("Tags(%q): incorrect tags\nhave %v\nwant %v", tt.prefix, tags, tt.tags)
            }
        }
    }
    for tt in [TagsTest { repo: gitrepo1, prefix: "xxx", tags: [], def_git_hash: "" }, TagsTest { repo: gitrepo1, prefix: "xxx", tags: [], def_git_hash: "sha256" }, TagsTest { repo: gitrepo1, prefix: "xxx", tags: [], def_git_hash: "sha1" }, TagsTest {
        repo: gitrepo1,
        prefix: "",
        tags: [
            Tag { name: "v1.2.3", hash: "ede458df7cd0fdca520df19a33158086a8a68e81" },
            Tag { name: "v1.2.4-annotated", hash: "ede458df7cd0fdca520df19a33158086a8a68e81" },
            Tag { name: "v2.0.1", hash: "76a00fb249b7f93091bc2c89a789dab1fc1bc26f" },
            Tag { name: "v2.0.2", hash: "9d02800338b8a55be062c838d1f02e0c5780b9eb" },
            Tag { name: "v2.3", hash: "76a00fb249b7f93091bc2c89a789dab1fc1bc26f" }
        ],
        def_git_hash: "",
    }, TagsTest {
        repo: gitrepo1,
        prefix: "v",
        tags: [
            Tag { name: "v1.2.3", hash: "ede458df7cd0fdca520df19a33158086a8a68e81" },
            Tag { name: "v1.2.4-annotated", hash: "ede458df7cd0fdca520df19a33158086a8a68e81" },
            Tag { name: "v2.0.1", hash: "76a00fb249b7f93091bc2c89a789dab1fc1bc26f" },
            Tag { name: "v2.0.2", hash: "9d02800338b8a55be062c838d1f02e0c5780b9eb" },
            Tag { name: "v2.3", hash: "76a00fb249b7f93091bc2c89a789dab1fc1bc26f" }
        ],
        def_git_hash: "",
    }, TagsTest {
        repo: gitrepo1,
        prefix: "v1",
        tags: [Tag { name: "v1.2.3", hash: "ede458df7cd0fdca520df19a33158086a8a68e81" }, Tag { name: "v1.2.4-annotated", hash: "ede458df7cd0fdca520df19a33158086a8a68e81" }],
        def_git_hash: "",
    }, TagsTest {
        repo: gitrepo1,
        prefix: "v1",
        tags: [Tag { name: "v1.2.3", hash: "ede458df7cd0fdca520df19a33158086a8a68e81" }, Tag { name: "v1.2.4-annotated", hash: "ede458df7cd0fdca520df19a33158086a8a68e81" }],
        def_git_hash: "sha256",
    }, TagsTest {
        repo: gitrepo1,
        prefix: "v1",
        tags: [Tag { name: "v1.2.3", hash: "ede458df7cd0fdca520df19a33158086a8a68e81" }, Tag { name: "v1.2.4-annotated", hash: "ede458df7cd0fdca520df19a33158086a8a68e81" }],
        def_git_hash: "sha1",
    }, TagsTest { repo: gitrepo1, prefix: "2", tags: [], def_git_hash: "" }, TagsTest { repo: gitsha256repo, prefix: "xxx", tags: [], def_git_hash: "" }, TagsTest {
        repo: gitsha256repo,
        prefix: "",
        tags: [
            Tag { name: "v1.2.3", hash: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c" },
            Tag { name: "v1.2.4-annotated", hash: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c" },
            Tag { name: "v1.3.0", hash: "a9157cad2aa6dc2f78aa31fced5887f04e758afa8703f04d0178702ebf04ee17" },
            Tag { name: "v2.0.1", hash: "b7550fd9d2129c724c39ae0536e8b2fae4364d8c82bb8b0880c9b71f67295d09" },
            Tag { name: "v2.0.2", hash: "1401e4e1fdb4169b51d44a1ff62af63ccc708bf5c12d15051268b51bbb6cbd82" },
            Tag { name: "v2.3", hash: "b7550fd9d2129c724c39ae0536e8b2fae4364d8c82bb8b0880c9b71f67295d09" }
        ],
        def_git_hash: "",
    }, TagsTest {
        repo: gitsha256repo,
        prefix: "v",
        tags: [
            Tag { name: "v1.2.3", hash: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c" },
            Tag { name: "v1.2.4-annotated", hash: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c" },
            Tag { name: "v1.3.0", hash: "a9157cad2aa6dc2f78aa31fced5887f04e758afa8703f04d0178702ebf04ee17" },
            Tag { name: "v2.0.1", hash: "b7550fd9d2129c724c39ae0536e8b2fae4364d8c82bb8b0880c9b71f67295d09" },
            Tag { name: "v2.0.2", hash: "1401e4e1fdb4169b51d44a1ff62af63ccc708bf5c12d15051268b51bbb6cbd82" },
            Tag { name: "v2.3", hash: "b7550fd9d2129c724c39ae0536e8b2fae4364d8c82bb8b0880c9b71f67295d09" }
        ],
        def_git_hash: "",
    }, TagsTest {
        repo: gitsha256repo,
        prefix: "v1",
        tags: [Tag { name: "v1.2.3", hash: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c" }, Tag { name: "v1.2.4-annotated", hash: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c" }, Tag { name: "v1.3.0", hash: "a9157cad2aa6dc2f78aa31fced5887f04e758afa8703f04d0178702ebf04ee17" }],
        def_git_hash: "",
    }, TagsTest {
        repo: gitsha256repo,
        prefix: "v1",
        tags: [Tag { name: "v1.2.3", hash: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c" }, Tag { name: "v1.2.4-annotated", hash: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c" }, Tag { name: "v1.3.0", hash: "a9157cad2aa6dc2f78aa31fced5887f04e758afa8703f04d0178702ebf04ee17" }],
        def_git_hash: "sha1",
    }, TagsTest {
        repo: gitsha256repo,
        prefix: "v1",
        tags: [Tag { name: "v1.2.3", hash: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c" }, Tag { name: "v1.2.4-annotated", hash: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c" }, Tag { name: "v1.3.0", hash: "a9157cad2aa6dc2f78aa31fced5887f04e758afa8703f04d0178702ebf04ee17" }],
        def_git_hash: "sha256",
    }, TagsTest { repo: gitsha256repo, prefix: "2", tags: [], def_git_hash: "" }] {
        t.run(path::base(tt.repo) + "/" + tt.prefix, run_test(tt))
        if tt.repo == gitrepo1 {
            let mutable clear_tags = []
            for tag in tt.tags {
                clear_tags = clear_tags.appending(Tag { name: tag.name, hash: "" })
            }
            let tags = tt.tags
            for _ in 0..<alt_repos().length() {
                if strings::contains(tt.repo, "Git") {
                    tt.tags = tags
                } else {
                    tt.tags = clear_tags
                }
                t.run(path::base(tt.repo) + "/" + tt.prefix, run_test(tt))
            }
        }
    }
}

export function test_latest(mutable t: &testing::T) {
    t.parallel()
    let (git_vers, git_vers_err) = git_version()
    if git_vers_err != nil {
        t.common.logf("git version check failed: %s", git_vers_err)
    }
    struct LatestTest {
        repo: string,
        info: &RevInfo,
    }
    let run_test = function(tt: LatestTest) -> (&testing::T) -> unit {
        return function(mutable t: &testing::T) {
            t.parallel()
            let ctx = test_context(t)
            if tt.repo == gitsha256repo and semver::compare(git_vers, MIN_GIT_SHA256_VERS) < 0 {
                t.common.skipf("git version is too old (%+v); skipping git sha256 test", git_vers)
            }
            let (r, mutable err) = test_repo(ctx, t, tt.repo)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable info: &RevInfo = nil
            (info, err) = r.latest(ctx)
            if err != nil {
                t.common.fatal(err)
            }
            if not reflect::deep_equal(info, tt.info) {
                t.common.errorf("Latest: incorrect info\nhave %+v (origin %+v)\nwant %+v (origin %+v)", info, info.origin, tt.info, tt.info.origin)
            }
        }
    }
    for tt in [LatestTest { repo: gitrepo1, info: &RevInfo {
        origin: &Origin { vcs: "git", url: gitrepo1, ref: "HEAD", hash: "ede458df7cd0fdca520df19a33158086a8a68e81" },
        name: "ede458df7cd0fdca520df19a33158086a8a68e81",
        short: "ede458df7cd0",
        version: "ede458df7cd0fdca520df19a33158086a8a68e81",
        time: time::date(2018, 4, 17, 19, 43, 22, 0, time::utc),
        tags: ["v1.2.3", "v1.2.4-annotated"],
    } }, LatestTest { repo: gitsha256repo, info: &RevInfo {
        origin: &Origin {
            vcs: "git",
            url: gitsha256repo,
            ref: "HEAD",
            hash: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c",
        },
        name: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c",
        short: "47b8b51b2a2d",
        version: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c",
        time: time::date(2018, 4, 17, 19, 43, 22, 0, time::utc),
        tags: ["v1.2.3", "v1.2.4-annotated"],
    } }, LatestTest { repo: hgrepo1, info: &RevInfo {
        origin: &Origin { vcs: "hg", url: hgrepo1, ref: "tip", hash: "745aacc8b24decc44ac2b13870f5472b479f4d72" },
        name: "745aacc8b24decc44ac2b13870f5472b479f4d72",
        short: "745aacc8b24d",
        version: "745aacc8b24decc44ac2b13870f5472b479f4d72",
        time: time::date(2018, 6, 27, 16, 16, 10, 0, time::utc),
    } }] {
        t.run(path::base(tt.repo), run_test(tt))
        if tt.repo == gitrepo1 {
            tt.repo = "localGitRepo"
            let mutable info = *tt.info
            tt.info = &info
            let mutable o = *info.origin
            info.origin = &o
            o.url = local_git_url(t)
            t.run(path::base(tt.repo), run_test(tt))
        }
    }
}

export function test_read_file(mutable t: &testing::T) {
    t.parallel()
    let (git_vers, git_vers_err) = git_version()
    if git_vers_err != nil {
        t.common.logf("git version check failed: %s", git_vers_err)
    }
    struct ReadFileTest {
        repo: string,
        rev: string,
        file: string,
        err: string,
        data: string,
    }
    let run_test = function(tt: ReadFileTest) -> (&testing::T) -> unit {
        return function(mutable t: &testing::T) {
            t.parallel()
            let ctx = test_context(t)
            if tt.repo == gitsha256repo and semver::compare(git_vers, MIN_GIT_SHA256_VERS) < 0 {
                t.common.skipf("git version is too old (%+v); skipping git sha256 test", git_vers)
            }
            let (r, mutable err) = test_repo(ctx, t, tt.repo)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable data: [byte] = nil
            (data, err) = r.read_file(ctx, tt.rev, tt.file, 100)
            if err != nil {
                if tt.err == "" {
                    t.common.fatalf("ReadFile: unexpected error %v", err)
                }
                if not strings::contains(err.error(), tt.err) {
                    t.common.fatalf("ReadFile: wrong error %q, want %q", err, tt.err)
                }
                if data.length() != 0 {
                    t.common.errorf("ReadFile: non-empty data %q with error %v", data, err)
                }
                return
            }
            if tt.err != "" {
                t.common.fatalf("ReadFile: no error, wanted %v", tt.err)
            }
            if data as string != tt.data {
                t.common.errorf("ReadFile: incorrect data\nhave %q\nwant %q", data, tt.data)
            }
        }
    }
    for tt in [
        ReadFileTest { repo: gitrepo1, rev: "latest", file: "README", data: "" },
        ReadFileTest { repo: gitrepo1, rev: "v2", file: "another.txt", data: "another\n" },
        ReadFileTest { repo: gitrepo1, rev: "v2.3.4", file: "another.txt", err: fs::err_not_exist.error() },
        ReadFileTest { repo: gitsha256repo, rev: "latest", file: "README", data: "" },
        ReadFileTest { repo: gitsha256repo, rev: "v2", file: "another.txt", data: "another\n" },
        ReadFileTest { repo: gitsha256repo, rev: "v2.3.4", file: "another.txt", err: fs::err_not_exist.error() }
    ] {
        t.run(path::base(tt.repo) + "/" + tt.rev + "/" + tt.file, run_test(tt))
        if tt.repo == gitrepo1 {
            for _ in 0..<alt_repos().length() {
                t.run(path::base(tt.repo) + "/" + tt.rev + "/" + tt.file, run_test(tt))
            }
        }
    }
}

struct ZipFile {
    name: string,
    size: int64,
}

export function test_read_zip(mutable t: &testing::T) {
    t.parallel()
    let (git_vers, git_vers_err) = git_version()
    if git_vers_err != nil {
        t.common.logf("git version check failed: %s", git_vers_err)
    }
    struct ReadZipTest {
        repo: string,
        rev: string,
        subdir: string,
        err: string,
        files: {string: uint64},
    }
    let run_test = function(tt: ReadZipTest) -> (&testing::T) -> unit {
        return function(mutable t: &testing::T) {
            t.parallel()
            let ctx = test_context(t)
            if tt.repo == gitsha256repo and semver::compare(git_vers, MIN_GIT_SHA256_VERS) < 0 {
                t.common.skipf("git version is too old (%+v); skipping git sha256 test", git_vers)
            }
            let (r, mutable err) = test_repo(ctx, t, tt.repo)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable rc: io::ReadCloser = nil
            (rc, err) = r.read_zip(ctx, tt.rev, tt.subdir, 100000)
            if err != nil {
                if tt.err == "" {
                    t.common.fatalf("ReadZip: unexpected error %v", err)
                }
                if not strings::contains(err.error(), tt.err) {
                    t.common.fatalf("ReadZip: wrong error %q, want %q", err, tt.err)
                }
                if rc != nil {
                    t.common.errorf("ReadZip: non-nil io.ReadCloser with error %v", err)
                }
                return
            }
            defer rc.close()
            if tt.err != "" {
                t.common.fatalf("ReadZip: no error, wanted %v", tt.err)
            }
            let mutable zipdata: [byte] = nil
            (zipdata, err) = io::read_all(rc)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable z: &zip::Reader = nil
            (z, err) = zip::new_reader(bytes::new_reader(zipdata), zipdata.length() as int64)
            if err != nil {
                t.common.fatalf("ReadZip: cannot read zip file: %v", err)
            }
            let mutable have = ({string: boolean})::new()
            for f in z.file {
                let (size, ok) = tt.files[f.file_header.name]
                if not ok {
                    t.common.errorf("ReadZip: unexpected file %s", f.file_header.name)
                    continue
                }
                have[f.file_header.name] = true
                if size != ~(0 as uint64) and f.file_header.uncompressed_size64 != size {
                    t.common.errorf("ReadZip: file %s has unexpected size %d != %d", f.file_header.name, f.file_header.uncompressed_size64, size)
                }
            }
            for name in tt.files.keys() {
                if not have[name] {
                    t.common.errorf("ReadZip: missing file %s", name)
                }
            }
        }
    }
    for tt in [ReadZipTest { repo: gitrepo1, rev: "v2.3.4", subdir: "", files: { "prefix/": 0, "prefix/README": 0, "prefix/v2": 3 } }, ReadZipTest {
        repo: gitsha256repo,
        rev: "v2.3.4",
        subdir: "",
        files: { "prefix/": 0, "prefix/README": 0, "prefix/v2": 3 },
    }, ReadZipTest {
        repo: hgrepo1,
        rev: "v2.3.4",
        subdir: "",
        files: { "prefix/.hg_archival.txt": ~(0 as uint64), "prefix/README": 0, "prefix/v2": 3 },
    }, ReadZipTest {
        repo: gitrepo1,
        rev: "v2",
        subdir: "",
        files: { "prefix/": 0, "prefix/README": 0, "prefix/v2": 3, "prefix/another.txt": 8, "prefix/foo.txt": 13 },
    }, ReadZipTest {
        repo: gitsha256repo,
        rev: "v2",
        subdir: "",
        files: { "prefix/": 0, "prefix/README": 0, "prefix/v2": 3, "prefix/another.txt": 8, "prefix/foo.txt": 13 },
    }, ReadZipTest {
        repo: hgrepo1,
        rev: "v2",
        subdir: "",
        files: {
            "prefix/.hg_archival.txt": ~(0 as uint64),
            "prefix/README": 0,
            "prefix/v2": 3,
            "prefix/another.txt": 8,
            "prefix/foo.txt": 13,
        },
    }, ReadZipTest {
        repo: gitrepo1,
        rev: "v3",
        subdir: "",
        files: {
            "prefix/": 0,
            "prefix/v3/": 0,
            "prefix/v3/sub/": 0,
            "prefix/v3/sub/dir/": 0,
            "prefix/v3/sub/dir/file.txt": 16,
            "prefix/README": 0,
        },
    }, ReadZipTest {
        repo: gitsha256repo,
        rev: "v3",
        subdir: "",
        files: {
            "prefix/": 0,
            "prefix/v3/": 0,
            "prefix/v3/sub/": 0,
            "prefix/v3/sub/dir/": 0,
            "prefix/v3/sub/dir/file.txt": 16,
            "prefix/README": 0,
        },
    }, ReadZipTest {
        repo: hgrepo1,
        rev: "v3",
        subdir: "",
        files: { "prefix/.hg_archival.txt": ~(0 as uint64), "prefix/v3/sub/dir/file.txt": 16, "prefix/README": 0 },
    }, ReadZipTest {
        repo: gitrepo1,
        rev: "v3",
        subdir: "v3/sub/dir",
        files: {
            "prefix/": 0,
            "prefix/v3/": 0,
            "prefix/v3/sub/": 0,
            "prefix/v3/sub/dir/": 0,
            "prefix/v3/sub/dir/file.txt": 16,
        },
    }, ReadZipTest {
        repo: gitsha256repo,
        rev: "v3",
        subdir: "v3/sub/dir",
        files: {
            "prefix/": 0,
            "prefix/v3/": 0,
            "prefix/v3/sub/": 0,
            "prefix/v3/sub/dir/": 0,
            "prefix/v3/sub/dir/file.txt": 16,
        },
    }, ReadZipTest { repo: hgrepo1, rev: "v3", subdir: "v3/sub/dir", files: { "prefix/v3/sub/dir/file.txt": 16 } }, ReadZipTest {
        repo: gitrepo1,
        rev: "v3",
        subdir: "v3/sub",
        files: {
            "prefix/": 0,
            "prefix/v3/": 0,
            "prefix/v3/sub/": 0,
            "prefix/v3/sub/dir/": 0,
            "prefix/v3/sub/dir/file.txt": 16,
        },
    }, ReadZipTest {
        repo: gitsha256repo,
        rev: "v3",
        subdir: "v3/sub",
        files: {
            "prefix/": 0,
            "prefix/v3/": 0,
            "prefix/v3/sub/": 0,
            "prefix/v3/sub/dir/": 0,
            "prefix/v3/sub/dir/file.txt": 16,
        },
    }, ReadZipTest { repo: hgrepo1, rev: "v3", subdir: "v3/sub", files: { "prefix/v3/sub/dir/file.txt": 16 } }, ReadZipTest { repo: gitrepo1, rev: "aaaaaaaaab", subdir: "", err: "unknown revision" }, ReadZipTest { repo: gitsha256repo, rev: "aaaaaaaaab", subdir: "", err: "unknown revision" }, ReadZipTest { repo: hgrepo1, rev: "aaaaaaaaab", subdir: "", err: "unknown revision" }, ReadZipTest {
        repo: vgotest1,
        rev: "submod/v1.0.4",
        subdir: "submod",
        files: {
            "prefix/": 0,
            "prefix/submod/": 0,
            "prefix/submod/go.mod": 53,
            "prefix/submod/pkg/": 0,
            "prefix/submod/pkg/p.go": 31,
        },
    }] {
        t.run(path::base(tt.repo) + "/" + tt.rev + "/" + tt.subdir, run_test(tt))
        if tt.repo == gitrepo1 {
            tt.repo = "localGitRepo"
            t.run(path::base(tt.repo) + "/" + tt.rev + "/" + tt.subdir, run_test(tt))
        }
    }
}

let hgmap = {
    "HEAD": "c0186fb00e50985709b12266419f50bf11860166",
    "9d02800338b8a55be062c838d1f02e0c5780b9eb": "b1ed98abc2683d326f89b924875bf14bd584898e",
    "76a00fb249b7f93091bc2c89a789dab1fc1bc26f": "a546811101e11d6aff2ac72072d2d439b3a88f33",
    "ede458df7cd0fdca520df19a33158086a8a68e81": "c0186fb00e50985709b12266419f50bf11860166",
    "97f6aa59c81c623494825b43d39e445566e429a4": "c1638e3673b121d9c83e92166fce2a25dcadd6cb",
}

export function test_stat(mutable t: &testing::T) {
    t.parallel()
    let (git_vers, git_vers_err) = git_version()
    if git_vers_err != nil {
        t.common.logf("git version check failed: %s", git_vers_err)
    }
    struct StatTest {
        repo: string,
        rev: string,
        err: string,
        info: &RevInfo,
    }
    let run_test = function(tt: StatTest) -> (&testing::T) -> unit {
        return function(mutable t: &testing::T) {
            t.parallel()
            let ctx = test_context(t)
            if tt.repo == gitsha256repo and semver::compare(git_vers, MIN_GIT_SHA256_VERS) < 0 {
                t.common.skipf("git version is too old (%+v); skipping git sha256 test", git_vers)
            }
            let (r, mutable err) = test_repo(ctx, t, tt.repo)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable info: &RevInfo = nil
            (info, err) = r.stat(ctx, tt.rev)
            if err != nil {
                if tt.err == "" {
                    t.common.fatalf("Stat: unexpected error %v", err)
                }
                if not strings::contains(err.error(), tt.err) {
                    t.common.fatalf("Stat: wrong error %q, want %q", err, tt.err)
                }
                if info != nil and info.origin == nil {
                    t.common.errorf("Stat: non-nil info with nil Origin with error %q", err)
                }
                return
            }
            info.origin = nil
            if not reflect::deep_equal(info, tt.info) {
                t.common.errorf("Stat: incorrect info\nhave %+v\nwant %+v", *info, *tt.info)
            }
        }
    }
    for tt in [StatTest { repo: gitrepo1, rev: "HEAD", info: &RevInfo {
        name: "ede458df7cd0fdca520df19a33158086a8a68e81",
        short: "ede458df7cd0",
        version: "ede458df7cd0fdca520df19a33158086a8a68e81",
        time: time::date(2018, 4, 17, 19, 43, 22, 0, time::utc),
        tags: ["v1.2.3", "v1.2.4-annotated"],
    } }, StatTest { repo: gitrepo1, rev: "v2", info: &RevInfo {
        name: "9d02800338b8a55be062c838d1f02e0c5780b9eb",
        short: "9d02800338b8",
        version: "9d02800338b8a55be062c838d1f02e0c5780b9eb",
        time: time::date(2018, 4, 17, 20, 0o0, 32, 0, time::utc),
        tags: ["v2.0.2"],
    } }, StatTest { repo: gitrepo1, rev: "v2.3.4", info: &RevInfo {
        name: "76a00fb249b7f93091bc2c89a789dab1fc1bc26f",
        short: "76a00fb249b7",
        version: "76a00fb249b7f93091bc2c89a789dab1fc1bc26f",
        time: time::date(2018, 4, 17, 19, 45, 48, 0, time::utc),
        tags: ["v2.0.1", "v2.3"],
    } }, StatTest { repo: gitrepo1, rev: "v2.3", info: &RevInfo {
        name: "76a00fb249b7f93091bc2c89a789dab1fc1bc26f",
        short: "76a00fb249b7",
        version: "v2.3",
        time: time::date(2018, 4, 17, 19, 45, 48, 0, time::utc),
        tags: ["v2.0.1", "v2.3"],
    } }, StatTest { repo: gitrepo1, rev: "v1.2.3", info: &RevInfo {
        name: "ede458df7cd0fdca520df19a33158086a8a68e81",
        short: "ede458df7cd0",
        version: "v1.2.3",
        time: time::date(2018, 4, 17, 19, 43, 22, 0, time::utc),
        tags: ["v1.2.3", "v1.2.4-annotated"],
    } }, StatTest { repo: gitrepo1, rev: "ede458df", info: &RevInfo {
        name: "ede458df7cd0fdca520df19a33158086a8a68e81",
        short: "ede458df7cd0",
        version: "ede458df7cd0fdca520df19a33158086a8a68e81",
        time: time::date(2018, 4, 17, 19, 43, 22, 0, time::utc),
        tags: ["v1.2.3", "v1.2.4-annotated"],
    } }, StatTest { repo: gitrepo1, rev: "97f6aa59", info: &RevInfo {
        name: "97f6aa59c81c623494825b43d39e445566e429a4",
        short: "97f6aa59c81c",
        version: "97f6aa59c81c623494825b43d39e445566e429a4",
        time: time::date(2018, 4, 17, 20, 0, 19, 0, time::utc),
    } }, StatTest { repo: gitrepo1, rev: "v1.2.4-annotated", info: &RevInfo {
        name: "ede458df7cd0fdca520df19a33158086a8a68e81",
        short: "ede458df7cd0",
        version: "v1.2.4-annotated",
        time: time::date(2018, 4, 17, 19, 43, 22, 0, time::utc),
        tags: ["v1.2.3", "v1.2.4-annotated"],
    } }, StatTest { repo: gitrepo1, rev: "aaaaaaaaab", err: "unknown revision" }, StatTest { repo: gitsha256repo, rev: "HEAD", info: &RevInfo {
        name: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c",
        short: "47b8b51b2a2d",
        version: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c",
        time: time::date(2018, 4, 17, 19, 43, 22, 0, time::utc),
        tags: ["v1.2.3", "v1.2.4-annotated"],
    } }, StatTest { repo: gitsha256repo, rev: "v2", info: &RevInfo {
        name: "1401e4e1fdb4169b51d44a1ff62af63ccc708bf5c12d15051268b51bbb6cbd82",
        short: "1401e4e1fdb4",
        version: "1401e4e1fdb4169b51d44a1ff62af63ccc708bf5c12d15051268b51bbb6cbd82",
        time: time::date(2018, 4, 17, 20, 0o0, 32, 0, time::utc),
        tags: ["v2.0.2"],
    } }, StatTest { repo: gitsha256repo, rev: "v2.3.4", info: &RevInfo {
        name: "b7550fd9d2129c724c39ae0536e8b2fae4364d8c82bb8b0880c9b71f67295d09",
        short: "b7550fd9d212",
        version: "b7550fd9d2129c724c39ae0536e8b2fae4364d8c82bb8b0880c9b71f67295d09",
        time: time::date(2018, 4, 17, 19, 45, 48, 0, time::utc),
        tags: ["v2.0.1", "v2.3"],
    } }, StatTest { repo: gitsha256repo, rev: "v2.3", info: &RevInfo {
        name: "b7550fd9d2129c724c39ae0536e8b2fae4364d8c82bb8b0880c9b71f67295d09",
        short: "b7550fd9d212",
        version: "v2.3",
        time: time::date(2018, 4, 17, 19, 45, 48, 0, time::utc),
        tags: ["v2.0.1", "v2.3"],
    } }, StatTest { repo: gitsha256repo, rev: "v1.2.3", info: &RevInfo {
        name: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c",
        short: "47b8b51b2a2d",
        version: "v1.2.3",
        time: time::date(2018, 4, 17, 19, 43, 22, 0, time::utc),
        tags: ["v1.2.3", "v1.2.4-annotated"],
    } }, StatTest { repo: gitsha256repo, rev: "47b8b51b", info: &RevInfo {
        name: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c",
        short: "47b8b51b2a2d",
        version: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c",
        time: time::date(2018, 4, 17, 19, 43, 22, 0, time::utc),
        tags: ["v1.2.3", "v1.2.4-annotated"],
    } }, StatTest { repo: gitsha256repo, rev: "0be440b6", info: &RevInfo {
        name: "0be440b60b6c81be26c7256781d8e57112ec46c8cd1a9481a8e78a283f10570c",
        short: "0be440b60b6c",
        version: "0be440b60b6c81be26c7256781d8e57112ec46c8cd1a9481a8e78a283f10570c",
        time: time::date(2018, 4, 17, 20, 0, 19, 0, time::utc),
    } }, StatTest { repo: gitsha256repo, rev: "v1.2.4-annotated", info: &RevInfo {
        name: "47b8b51b2a2d9d5caa3d460096c4e01f05700ce3a9390deb54400bd508214c5c",
        short: "47b8b51b2a2d",
        version: "v1.2.4-annotated",
        time: time::date(2018, 4, 17, 19, 43, 22, 0, time::utc),
        tags: ["v1.2.3", "v1.2.4-annotated"],
    } }, StatTest { repo: gitsha256repo, rev: "aaaaaaaaab", err: "unknown revision" }] {
        t.run(path::base(tt.repo) + "/" + tt.rev, run_test(tt))
        if tt.repo == gitrepo1 {
            for _ in 0..<alt_repos().length() {
                let old = tt
                let mutable m: {string: string} = nil
                if tt.repo == hgrepo1 {
                    m = hgmap
                }
                if tt.info != nil {
                    let mutable info = *tt.info
                    tt.info = &info
                    tt.info.name = remap(tt.info.name, m)
                    tt.info.version = remap(tt.info.version, m)
                    tt.info.short = remap(tt.info.short, m)
                }
                tt.rev = remap(tt.rev, m)
                t.run(path::base(tt.repo) + "/" + tt.rev, run_test(tt))
                tt = old
            }
        }
    }
}

function remap(name: string, m: {string: string}) -> string {
    if m[name] != "" {
        return m[name]
    }
    if all_hex(name) {
        for (k, v) in m {
            if strings::has_prefix(k, name) {
                return v[..<name.length()]
            }
        }
    }
    return name
}
