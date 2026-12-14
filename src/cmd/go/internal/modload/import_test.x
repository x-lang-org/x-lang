// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modload/import_test.go
module modload

import context
import internal.testenv
import regexp
import strings
import testing
import "golang.org/x/mod/module" as module_val

let import_tests: [struct { path: string, m: module_val::Version, err: string }] = [
    struct { path: string, m: module_val::Version, err: string } { path: "golang.org/x/net/context", m: module_val::Version { path: "golang.org/x/net" } },
    struct { path: string, m: module_val::Version, err: string } { path: "golang.org/x/net", err: "module golang.org/x/net@.* found \\(v[01]\\.\\d+\\.\\d+\\), but does not contain package golang.org/x/net" },
    struct { path: string, m: module_val::Version, err: string } { path: "golang.org/x/text", m: module_val::Version { path: "golang.org/x/text" } },
    struct { path: string, m: module_val::Version, err: string } { path: "github.com/rsc/quote/buggy", m: module_val::Version { path: "github.com/rsc/quote", version: "v1.5.2" } },
    struct { path: string, m: module_val::Version, err: string } { path: "github.com/rsc/quote", m: module_val::Version { path: "github.com/rsc/quote", version: "v1.5.2" } },
    struct { path: string, m: module_val::Version, err: string } { path: "golang.org/x/foo/bar", err: "cannot find module providing package golang.org/x/foo/bar" }
]

export function test_query_import(mutable t: &testing::T) {
    let mutable ld = new_loader()
    ld.root_mode = NO_ROOT
    ld.allow_missing_module_imports()
    testenv::must_have_external_network(t)
    testenv::must_have_exec_path(t, "git")
    let ctx = context::background()
    let rs = load_mod_file(ld, ctx)
    for tt in import_tests {
        t.run(strings::replace_all(tt.path, "/", "_"), function(mutable t: &testing::T) {
            let (m, err) = query_import(ld, ctx, tt.path, rs)
            if tt.err == "" {
                if err != nil {
                    t.common.fatalf("queryImport(_, %q): %v", tt.path, err)
                }
            } else {
                if err == nil {
                    t.common.fatalf("queryImport(_, %q) = %v, nil; expected error", tt.path, m)
                }
                if not regexp::must_compile(tt.err).match_string(err.error()) {
                    t.common.fatalf("queryImport(_, %q): error %q, want error matching %#q", tt.path, err, tt.err)
                }
            }
            if m.path != tt.m.path or (tt.m.version != "" and m.version != tt.m.version) {
                t.common.errorf("queryImport(_, %q) = %v, _; want %v", tt.path, m, tt.m)
            }
        })
    }
}
