// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modload/query_test.go
module modload

import context
import flag
import internal.testenv
import log
import os
import path
import path.filepath
import strings
import testing
import cmd.go.internal.cfg
import cmd.go.internal.vcweb.vcstest
import "golang.org/x/mod/module" as module_val

export function test_main(m: &testing::M) {
    flag::parse()
    {
        let err = test_main_inner(m)
        if err != nil {
            log::fatal(err)
        }
    }
}

function test_main_inner(mutable m: &testing::M) -> Error {
    let mutable err: Error = nil
    cfg::goproxy = "direct"
    cfg::mod_cache_rw = true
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
    let mutable dir: string = ""
    (dir, err) = os::mkdir_temp("", "modload-test-")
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
    os::setenv("GOPATH", dir)
    cfg::build_context.gopath = dir
    cfg::gomodcache = filepath::join(dir, "pkg/mod")
    cfg::sumdb_dir = filepath::join(dir, "pkg/sumdb")
    m.run()
    return nil
}

let query_repo = "vcs-test.golang.org/git/querytest.git"

let query_repo_v2 = query_repo + "/v2"

let query_repo_v3 = query_repo + "/v3"

// Empty version list (no semver tags), not actually empty.
let empty_repo_path = "vcs-test.golang.org/git/emptytest.git"

let query_tests: [struct { path: string, query: string, current: string, allow: string, vers: string, err: string }] = [struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "<v0.0.0", vers: "v0.0.0-pre1" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "<v0.0.0-pre1", err: "no matching versions for query \"<v0.0.0-pre1\"" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "<=v0.0.0", vers: "v0.0.0" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: ">v0.0.0", vers: "v0.0.1" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: ">=v0.0.0", vers: "v0.0.0" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v0.0.1", vers: "v0.0.1" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v0.0.1+foo", vers: "v0.0.1" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v0.0.99", err: "vcs-test.golang.org/git/querytest.git@v0.0.99: invalid version: unknown revision v0.0.99" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v0", vers: "v0.3.0" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v0.1", vers: "v0.1.2" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v0.2", err: "no matching versions for query \"v0.2\"" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v0.0", vers: "v0.0.3" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v1.9.10-pre2+metadata", vers: "v1.9.10-pre2.0.20190513201126-42abcb6df8ee" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "ed5ffdaa", vers: "v1.9.10-pre2.0.20191220134614-ed5ffdaa1f5e" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "42abcb6df8ee", vers: "v1.9.10-pre2.0.20190513201126-42abcb6df8ee" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v1.9.10-pre2+wrongmetadata", err: "vcs-test.golang.org/git/querytest.git@v1.9.10-pre2+wrongmetadata: invalid version: unknown revision v1.9.10-pre2+wrongmetadata" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v1.9.10-pre2", err: "vcs-test.golang.org/git/querytest.git@v1.9.10-pre2: invalid version: unknown revision v1.9.10-pre2" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "latest", vers: "v1.9.9" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "latest",
    current: "v1.9.10-pre1",
    vers: "v1.9.9",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "upgrade", vers: "v1.9.9" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "upgrade",
    current: "v1.9.10-pre1",
    vers: "v1.9.10-pre1",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "upgrade",
    current: "v1.9.10-pre2+metadata",
    vers: "v1.9.10-pre2.0.20190513201126-42abcb6df8ee",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "upgrade",
    current: "v0.0.0-20190513201126-42abcb6df8ee",
    vers: "v0.0.0-20190513201126-42abcb6df8ee",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "upgrade",
    allow: "NOMATCH",
    err: "no matching versions for query \"upgrade\"",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "upgrade",
    current: "v1.9.9",
    allow: "NOMATCH",
    err: "vcs-test.golang.org/git/querytest.git@v1.9.9: disallowed module version",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "upgrade",
    current: "v1.99.99",
    err: "vcs-test.golang.org/git/querytest.git@v1.99.99: invalid version: unknown revision v1.99.99",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "patch",
    current: "",
    err: "can't query version \"patch\" of module vcs-test.golang.org/git/querytest.git: no existing version is required",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "patch",
    current: "v0.1.0",
    vers: "v0.1.2",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "patch",
    current: "v1.9.0",
    vers: "v1.9.9",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "patch",
    current: "v1.9.10-pre1",
    vers: "v1.9.10-pre1",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "patch",
    current: "v1.9.10-pre2+metadata",
    vers: "v1.9.10-pre2.0.20190513201126-42abcb6df8ee",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } {
    path: query_repo,
    query: "patch",
    current: "v1.99.99",
    err: "vcs-test.golang.org/git/querytest.git@v1.99.99: invalid version: unknown revision v1.99.99",
}, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: ">v1.9.9", vers: "v1.9.10-pre1" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: ">v1.10.0", err: "no matching versions for query \">v1.10.0\"" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: ">=v1.10.0", err: "no matching versions for query \">=v1.10.0\"" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "6cf84eb", vers: "v0.0.2-0.20180704023347-6cf84ebaea54" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "3ef0cec634e0", vers: "v0.1.2-0.20180704023347-3ef0cec634e0" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v0.1.2-0.20180704023347-3ef0cec634e0", vers: "v0.1.2-0.20180704023347-3ef0cec634e0" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v0.1.1-0.20180704023347-3ef0cec634e0", vers: "v0.1.1-0.20180704023347-3ef0cec634e0" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v0.0.4-0.20180704023347-3ef0cec634e0", vers: "v0.0.4-0.20180704023347-3ef0cec634e0" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "start", vers: "v0.0.0-20180704023101-5e9e31667ddf" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "5e9e31667ddf", vers: "v0.0.0-20180704023101-5e9e31667ddf" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "v0.0.0-20180704023101-5e9e31667ddf", vers: "v0.0.0-20180704023101-5e9e31667ddf" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo, query: "7a1b6bf", vers: "v0.1.0" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo_v2, query: "<v0.0.0", err: "no matching versions for query \"<v0.0.0\"" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo_v2, query: "<=v0.0.0", err: "no matching versions for query \"<=v0.0.0\"" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo_v2, query: ">v0.0.0", vers: "v2.0.0" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo_v2, query: ">=v0.0.0", vers: "v2.0.0" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo_v2, query: "v2", vers: "v2.5.5" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo_v2, query: "v2.5", vers: "v2.5.5" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo_v2, query: "v2.6", err: "no matching versions for query \"v2.6\"" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo_v2, query: "v2.6.0-pre1", vers: "v2.6.0-pre1" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo_v2, query: "latest", vers: "v2.5.5" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo_v3, query: "e0cf3de987e6", err: "vcs-test.golang.org/git/querytest.git/v3@v3.0.0-20180704024501-e0cf3de987e6: invalid version: go.mod has non-.../v3 module path \"vcs-test.golang.org/git/querytest.git\" (and .../v3/go.mod does not exist) at revision e0cf3de987e6" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: query_repo_v3, query: "latest", err: "no matching versions for query \"latest\"" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: empty_repo_path, query: "latest", vers: "v0.0.0-20180704023549-7bb914627242" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: empty_repo_path, query: ">v0.0.0", err: "no matching versions for query \">v0.0.0\"" }, struct { path: string, query: string, current: string, allow: string, vers: string, err: string } { path: empty_repo_path, query: "<v10.0.0", err: "no matching versions for query \"<v10.0.0\"" }]

export function test_query(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    testenv::must_have_exec_path(t, "git")
    let ctx = context::background()
    for tt in query_tests {
        let ld = new_loader()
        let mutable allow = tt.allow
        if allow == "" {
            allow = "*"
        }
        let allowed = function(ctx: context::Context, m: module_val::Version) -> Error {
            {
                let (ok, _) = path::match(allow, m.version)
                if not ok {
                    return module_val::version_error(m, err_disallowed)
                }
            }
            return nil
        }
        let tt = tt
        t.run(strings::replace_all(tt.path, "/", "_") + "/" + tt.query + "/" + tt.current + "/" + allow, function(mutable t: &testing::T) {
            t.parallel()
            let (info, err) = query(ld, ctx, tt.path, tt.query, tt.current, allowed)
            if tt.err != "" {
                if err == nil {
                    t.common.errorf("Query(_, %q, %q, %q, %v) = %v, want error %q", tt.path, tt.query, tt.current, allow, info.version, tt.err)
                } else if err.error() != tt.err {
                    t.common.errorf("Query(_, %q, %q, %q, %v): %v\nwant error %q", tt.path, tt.query, tt.current, allow, err, tt.err)
                }
                return
            }
            if err != nil {
                t.common.fatalf("Query(_, %q, %q, %q, %v): %v\nwant %v", tt.path, tt.query, tt.current, allow, err, tt.vers)
            }
            if info.version != tt.vers {
                t.common.errorf("Query(_, %q, %q, %q, %v) = %v, want %v", tt.path, tt.query, tt.current, allow, info.version, tt.vers)
            }
        })
    }
}
