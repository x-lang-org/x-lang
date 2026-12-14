// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package goplsexport provides various backdoors to not-yet-published
// parts of x/tools that are needed by gopls.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/goplsexport/export.go
module goplsexport

import "golang.org/x/tools/go/analysis"

export let mutable errors_as_type_modernizer: &analysis::Analyzer = nil

export let mutable slices_backward_modernizer: &analysis::Analyzer = nil

export let mutable std_iterators_modernizer: &analysis::Analyzer = nil

export let mutable plus_build_modernizer: &analysis::Analyzer = nil

export let mutable strings_cut_modernizer: &analysis::Analyzer = nil

export let mutable unsafe_funcs_modernizer: &analysis::Analyzer = nil

export let mutable atomic_types_modernizer: &analysis::Analyzer = nil

export let mutable embed_lit_modernizer: &analysis::Analyzer = nil
