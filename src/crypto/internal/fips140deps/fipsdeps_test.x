// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140deps/fipsdeps_test.go
module fipsdeps

import internal.testenv
import strings
import testing

// allowed_internal_packages are internal packages that can be imported from the
// FIPS module. The API of these packages ends up locked for the lifetime of the
// validated module, which can be years.
// DO NOT add new packages here just to make the tests pass.
export let allowed_internal_packages = {
    "crypto/internal/entropy": true,
    "crypto/internal/entropy/v1.0.0": true,
    "crypto/internal/sysrand": true,
    "crypto/internal/impl": true,
    "crypto/internal/randutil": true,
    "crypto/internal/constanttime": true,
}

export function test_imports(mutable t: &testing::T) {
    let cmd = testenv::command(t, testenv::go_tool_path(t), "list", "-f", "{{$path := .ImportPath -}}\n{{range .Imports -}}\n{{$path}} {{.}}\n{{end -}}\n{{range .TestImports -}}\n{{$path}} {{.}}\n{{end -}}\n{{range .XTestImports -}}\n{{$path}} {{.}}\n{{end -}}", "crypto/internal/fips140/...")
    let (bout, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.common.fatalf("go list: %v\n%s", err, bout)
    }
    let mutable out = bout as string
    let (_, mutable v, _) = strings::cut(out, "crypto/internal/fips140/")
    (v, _, _) = strings::cut(v, "/")
    (v, _, _) = strings::cut(v, " ")
    if strings::has_prefix(v, "v") and strings::count(v, ".") == 2 {
        out = strings::replace_all(out, "crypto/internal/fips140/" + v, "crypto/internal/fips140")
    }
    let mutable all_packages = ({string: boolean})::new()
    let mutable import_check = ({string: boolean})::new()
    for line in strings::split(out, "\n") {
        if line == "" {
            continue
        }
        let (pkg, imported_pkg, _) = strings::cut(line, " ")
        all_packages[pkg] = true
        if imported_pkg == "crypto/internal/fips140/check" {
            import_check[pkg] = true
        }
        if imported_pkg == "crypto/internal/fips140" or strings::has_prefix(imported_pkg, "crypto/internal/fips140/") or strings::has_prefix(imported_pkg, "crypto/internal/fips140deps/") {
            continue
        }
        if allowed_internal_packages[imported_pkg] {
            continue
        }
        if strings::contains(imported_pkg, "internal") {
            t.common.errorf("unexpected import of internal package: %s -> %s", pkg, imported_pkg)
        }
    }
    for pkg in all_packages.keys() {
        when pkg is {
            "crypto/internal/fips140/check" => {
            }
            "crypto/internal/fips140" => {
            }
            "crypto/internal/fips140/alias" => {
            }
            "crypto/internal/fips140/subtle" => {
            }
            "crypto/internal/fips140/hmac" => {
            }
            "crypto/internal/fips140/sha3" => {
            }
            "crypto/internal/fips140/sha256" => {
            }
            "crypto/internal/fips140/sha512" => {
            }
            _ => {
                if not import_check[pkg] {
                    t.common.errorf("package %s does not import crypto/internal/fips140/check", pkg)
                }
            }
        }
    }
}
