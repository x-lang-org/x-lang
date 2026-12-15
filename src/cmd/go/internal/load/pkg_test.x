// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/load/pkg_test.x
module load

import cmd.go.internal.cfg
import testing

export function test_pkg_default_exec_name(mutable t: &testing::T) {
    let old_modules_enabled = cfg::modules_enabled
    defer function() {
        cfg::modules_enabled = old_modules_enabled
    }()
    for tt in (([struct { in: string, files: [string], want_mod: string, want_gopath: string }]) { struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "example.com/mycmd",
        files: ([string])::with_length(0),
        want_mod: "mycmd",
        want_gopath: "mycmd",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "example.com/mycmd/v0",
        files: ([string])::with_length(0),
        want_mod: "v0",
        want_gopath: "v0",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "example.com/mycmd/v1",
        files: ([string])::with_length(0),
        want_mod: "v1",
        want_gopath: "v1",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "example.com/mycmd/v2",
        files: ([string])::with_length(0),
        want_mod: "mycmd",
        want_gopath: "v2",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "example.com/mycmd/v3",
        files: ([string])::with_length(0),
        want_mod: "mycmd",
        want_gopath: "v3",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "mycmd",
        files: ([string])::with_length(0),
        want_mod: "mycmd",
        want_gopath: "mycmd",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "mycmd/v0",
        files: ([string])::with_length(0),
        want_mod: "v0",
        want_gopath: "v0",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "mycmd/v1",
        files: ([string])::with_length(0),
        want_mod: "v1",
        want_gopath: "v1",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "mycmd/v2",
        files: ([string])::with_length(0),
        want_mod: "mycmd",
        want_gopath: "v2",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "v0",
        files: ([string])::with_length(0),
        want_mod: "v0",
        want_gopath: "v0",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "v1",
        files: ([string])::with_length(0),
        want_mod: "v1",
        want_gopath: "v1",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "v2",
        files: ([string])::with_length(0),
        want_mod: "v2",
        want_gopath: "v2",
    }, struct { in: string, files: [string], want_mod: string, want_gopath: string } {
        in: "command-line-arguments",
        files: ["output.go", "foo.go"],
        want_mod: "output",
        want_gopath: "output",
    } }) {
        {
            cfg::modules_enabled = true
            let mutable pkg = &Package {}
            pkg.package_public.import_path = tt.in
            pkg.package_public.go_files = tt.files
            pkg.internal.cmdline_files = tt.files.length() > 0
            let got_mod = pkg.default_exec_name()
            if got_mod != tt.want_mod {
                t.errorf("pkg.DefaultExecName with ImportPath = %q in module mode = %v; want %v", tt.in, got_mod, tt.want_mod)
            }
        }
        {
            cfg::modules_enabled = false
            let mutable pkg = &Package {}
            pkg.package_public.import_path = tt.in
            pkg.package_public.go_files = tt.files
            pkg.internal.cmdline_files = tt.files.length() > 0
            let got_gopath = pkg.default_exec_name()
            if got_gopath != tt.want_gopath {
                t.errorf("pkg.DefaultExecName with ImportPath = %q in gopath mode = %v; want %v", tt.in, got_gopath, tt.want_gopath)
            }
        }
    }
}

export function test_is_version_element(mutable t: &testing::T) {
    t.parallel()
    for tt in (([struct { in: string, want: boolean }]) { struct { in: string, want: boolean } { in: "v0", want: false }, struct { in: string, want: boolean } { in: "v05", want: false }, struct { in: string, want: boolean } { in: "v1", want: false }, struct { in: string, want: boolean } { in: "v2", want: true }, struct { in: string, want: boolean } { in: "v3", want: true }, struct { in: string, want: boolean } { in: "v9", want: true }, struct { in: string, want: boolean } { in: "v10", want: true }, struct { in: string, want: boolean } { in: "v11", want: true }, struct { in: string, want: boolean } { in: "v", want: false }, struct { in: string, want: boolean } { in: "vx", want: false } }) {
        let got = is_version_element(tt.in)
        if got != tt.want {
            t.errorf("isVersionElement(%q) = %v; want %v", tt.in, got, tt.want)
        }
    }
}
