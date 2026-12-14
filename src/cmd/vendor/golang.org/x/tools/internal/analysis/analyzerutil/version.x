// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/analysis/analyzerutil/version.go
module analyzerutil

import go.ast
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/internal/packagepath"
import "golang.org/x/tools/internal/stdlib"
import "golang.org/x/tools/internal/versions"

// file_uses_go_version reports whether the specified file may use features of the
// specified version of Go (e.g. "go1.24").
// It returns false when version information is not available,
// such as for parsed files that are ignored by the type checker.
// Tip: we recommend using this check "late", just before calling
// pass.Report, rather than "early" (when entering each ast.File, or
// each candidate node of interest, during the traversal), because the
// operation is not free, yet is not a highly selective filter: the
// fraction of files that pass most version checks is high and
// increases over time.
export function file_uses_go_version(mutable pass: &analysis::Pass, mutable file: &ast::File, version: string) -> boolean {
    let (mutable file_version, ok) = pass.types_info.file_versions[file]
    if not ok {
        return false
    }
    let pkgpath = pass.pkg.path()
    if packagepath::is_std_package(pkgpath) and stdlib::is_bootstrap_package(pkgpath) and not strings::has_suffix(pass.fset.file(file.pos()).name(), "_test.go") {
        file_version = stdlib::BOOTSTRAP_VERSION.string()
    }
    return not versions::before(file_version, version)
}
