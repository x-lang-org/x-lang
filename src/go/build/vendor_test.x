// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/build/vendor_test.go
module build

import internal.testenv
import runtime
import strings
import testing

// Prefixes for packages that can be vendored into the go repo.
// The prefixes are component-wise; for example, "golang.org/x"
// matches "golang.org/x/build" but not "golang.org/xyz".
// DO NOT ADD TO THIS LIST TO FIX BUILDS.
// Vendoring a new package requires prior discussion.
let allowed_package_prefixes = ["golang.org/x", "github.com/google/pprof", "github.com/ianlancetaylor/demangle", "rsc.io/markdown"]

// Verify that the vendor directories contain only packages matching the list above.
export function test_vendor_packages(mutable t: &testing::T) {
    let (_, this_file, _, _) = runtime::caller(0)
    let go_bin = testenv::go_tool_path(t)
    let mutable list_cmd = testenv::command(t, go_bin, "list", "std", "cmd")
    let (out, err) = list_cmd.output()
    if err != nil {
        t.common.fatal(err)
    }
    for full_pkg in strings::split(out as string, "\n") {
        let (mutable pkg, mutable found) = strings::cut_prefix(full_pkg, "vendor/")
        if not found {
            (_, pkg, found) = strings::cut(full_pkg, "/vendor/")
            if not found {
                continue
            }
        }
        if not is_allowed(pkg) {
            t.common.errorf("\n\t\tPackage %q should not be vendored into this repo.\n\t\tAfter getting approval from the Go team, add it to allowedPackagePrefixes\n\t\tin %s.", pkg, this_file)
        }
    }
}

function is_allowed(pkg: string) -> boolean {
    for pre in allowed_package_prefixes {
        if pkg == pre or strings::has_prefix(pkg, pre + "/") {
            return true
        }
    }
    return false
}

export function test_is_allowed(mutable t: &testing::T) {
    for test in [
        struct { in: string, want: boolean } { in: "evil.com/bad", want: false },
        struct { in: string, want: boolean } { in: "golang.org/x/build", want: true },
        struct { in: string, want: boolean } { in: "rsc.io/markdown", want: true },
        struct { in: string, want: boolean } { in: "rsc.io/markdowntonabbey", want: false },
        struct { in: string, want: boolean } { in: "rsc.io/markdown/sub", want: true }
    ] {
        let got = is_allowed(test.in)
        if got != test.want {
            t.common.errorf("%q: got %t, want %t", test.in, got, test.want)
        }
    }
}
