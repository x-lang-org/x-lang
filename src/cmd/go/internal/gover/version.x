// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/gover/version.go
module gover

import "golang.org/x/mod/modfile"

// narrowAllVersion is the Go version at which the
// module-module "all" pattern no longer closes over the dependencies of
// tests outside of the main module.
export const NARROW_ALL_VERSION = "1.16"

// DEFAULT_GO_MOD_VERSION is the Go version to assume for go.mod files
// that do not declare a Go version. The go command has been
// writing go versions to modules since Go 1.12, so a go.mod
// without a version is either very old or recently hand-written.
// Since we can't tell which, we have to assume it's very old.
// The semantics of the go.mod changed at Go 1.17 to support
// graph pruning. If see a go.mod without a go line, we have to
// assume Go 1.16 so that we interpret the requirements correctly.
// Note that this default must stay at Go 1.16; it cannot be moved forward.
export const DEFAULT_GO_MOD_VERSION = "1.16"

// DEFAULT_GO_WORK_VERSION is the Go version to assume for go.work files
// that do not declare a Go version. Workspaces were added in Go 1.18,
// so use that.
export const DEFAULT_GO_WORK_VERSION = "1.18"

// EXPLICIT_INDIRECT_VERSION is the Go version at which a
// module's go.mod file is expected to list explicit requirements on every
// module that provides any package transitively imported by that module.
// Other indirect dependencies of such a module can be safely pruned out of
// the module graph; see https://golang.org/ref/mod#graph-pruning.
export const EXPLICIT_INDIRECT_VERSION = "1.17"

// SEPARATE_INDIRECT_VERSION is the Go version at which
// "// indirect" dependencies are added in a block separate from the direct
// ones. See https://golang.org/issue/45965.
export const SEPARATE_INDIRECT_VERSION = "1.17"

// SIMPLIFY_REQUIRE_VERSION is the Go version at which
// require blocks are simplified to always have at most two sections
// (one direct, one indirect). See https://go.dev/issue/56471.
export const SIMPLIFY_REQUIRE_VERSION = "1.27"

// tidyGoModSumVersion is the Go version at which
// 'go mod tidy' preserves go.mod checksums needed to build test dependencies
// of packages in "all", so that 'go test all' can be run without checksum
// errors.
// See https://go.dev/issue/56222.
export const TIDY_GO_MOD_SUM_VERSION = "1.21"

// goStrictVersion is the Go version at which the Go versions
// became "strict" in the sense that, restricted to modules at this version
// or later, every module must have a go version line ≥ all its dependencies.
// It is also the version after which "too new" a version is considered a fatal error.
export const GO_STRICT_VERSION = "1.21"

// EXPLICIT_MODULES_TXT_IMPORT_VERSION is the Go version at which vendored packages need to be present
// in modules.txt to be imported.
export const EXPLICIT_MODULES_TXT_IMPORT_VERSION = "1.23"

// GO_MOD_TOOL_VERSION is the Go version required for the tool
// directive in go.mod.
export const GO_MOD_TOOL_VERSION = "1.24"

// from_go_mod returns the go version from the go.mod file.
// It returns DefaultGoModVersion if the go.mod file does not contain a go line or if mf is nil.
export function from_go_mod(mf: &modfile::File) -> string {
    if mf == nil or mf.go == nil {
        return DEFAULT_GO_MOD_VERSION
    }
    return mf.go.version
}

// from_go_work returns the go version from the go.mod file.
// It returns DefaultGoWorkVersion if the go.mod file does not contain a go line or if wf is nil.
export function from_go_work(wf: &modfile::WorkFile) -> string {
    if wf == nil or wf.go == nil {
        return DEFAULT_GO_WORK_VERSION
    }
    return wf.go.version
}
