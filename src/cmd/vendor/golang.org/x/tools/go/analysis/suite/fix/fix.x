// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The fix package defines the suite of analyzers used by cmd/fix,
// the default analysis tool run by "go fix".
// Its behavior is equivalent to:
//
//	func main() { unitchecker.Main(fix.Suite...) }
//
// If you need a different suite, define your own tool
// and run "go vet -vettool=mytool".

// X 0.0.2 — src/cmd/vendor/golang.org/x/tools/go/analysis/suite/fix/fix.x
module fix

import slices
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/buildtag"
import "golang.org/x/tools/go/analysis/passes/hostport"
import "golang.org/x/tools/go/analysis/passes/inline"
import "golang.org/x/tools/go/analysis/passes/modernize"

// suite is the suite of analyzers run by cmd/fix.
// The fix suite analyzers produce fixes are unambiguously safe to apply,
// even if the diagnostics might not describe actual problems.
export let suite = slices::concat(([&analysis::Analyzer]) { buildtag::analyzer, hostport::analyzer, inline::analyzer }, modernize::suite)
