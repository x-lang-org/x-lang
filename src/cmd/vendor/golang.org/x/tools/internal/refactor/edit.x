// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.p

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/refactor/edit.go
module refactor

import "golang.org/x/tools/go/analysis"

// An Edit describes a deletion and/or an insertion.
export alias Edit = analysis::TextEdit
