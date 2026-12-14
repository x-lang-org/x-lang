// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The vet package defines the suite of analyzers used by cmd/vet,
// the default analysis tool run by "go vet".
// Its behavior is equivalent to:
//
//	func main() { unitchecker.Main(vet.Suite...) }
//
// If you need a different suite, define your own tool
// and run "go vet -vettool=mytool".

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/suite/vet/vet.go
module vet

import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/appends"
import "golang.org/x/tools/go/analysis/passes/asmdecl"
import "golang.org/x/tools/go/analysis/passes/assign"
import "golang.org/x/tools/go/analysis/passes/atomic"
import "golang.org/x/tools/go/analysis/passes/bools"
import "golang.org/x/tools/go/analysis/passes/buildtag"
import "golang.org/x/tools/go/analysis/passes/cgocall"
import "golang.org/x/tools/go/analysis/passes/composite"
import "golang.org/x/tools/go/analysis/passes/copylock"
import "golang.org/x/tools/go/analysis/passes/defers"
import "golang.org/x/tools/go/analysis/passes/directive"
import "golang.org/x/tools/go/analysis/passes/errorsas"
import "golang.org/x/tools/go/analysis/passes/framepointer"
import "golang.org/x/tools/go/analysis/passes/hostport"
import "golang.org/x/tools/go/analysis/passes/httpresponse"
import "golang.org/x/tools/go/analysis/passes/ifaceassert"
import "golang.org/x/tools/go/analysis/passes/loopclosure"
import "golang.org/x/tools/go/analysis/passes/lostcancel"
import "golang.org/x/tools/go/analysis/passes/nilfunc"
import "golang.org/x/tools/go/analysis/passes/printf"
import "golang.org/x/tools/go/analysis/passes/shift"
import "golang.org/x/tools/go/analysis/passes/sigchanyzer"
import "golang.org/x/tools/go/analysis/passes/slog"
import "golang.org/x/tools/go/analysis/passes/stdmethods"
import "golang.org/x/tools/go/analysis/passes/stdversion"
import "golang.org/x/tools/go/analysis/passes/stringintconv"
import "golang.org/x/tools/go/analysis/passes/structtag"
import "golang.org/x/tools/go/analysis/passes/testinggoroutine"
import "golang.org/x/tools/go/analysis/passes/tests"
import "golang.org/x/tools/go/analysis/passes/timeformat"
import "golang.org/x/tools/go/analysis/passes/unmarshal"
import "golang.org/x/tools/go/analysis/passes/unreachable"
import "golang.org/x/tools/go/analysis/passes/unsafeptr"
import "golang.org/x/tools/go/analysis/passes/unusedresult"
import "golang.org/x/tools/go/analysis/passes/waitgroup"

// suite is the suite of analyzers run by cmd/vet.
// The vet suite analyzers report diagnostics.
// (Diagnostics must describe real problems, but need not
// suggest fixes, and fixes are not necessarily safe to apply.)
export let suite: [&analysis::Analyzer] = [
    appends::analyzer, asmdecl::analyzer, assign::analyzer, atomic::analyzer, bools::analyzer,
    buildtag::analyzer, cgocall::analyzer, composite::analyzer, copylock::analyzer,
    defers::analyzer, directive::analyzer, errorsas::analyzer, framepointer::analyzer,
    httpresponse::analyzer, hostport::analyzer, ifaceassert::analyzer, loopclosure::analyzer,
    lostcancel::analyzer, nilfunc::analyzer, printf::analyzer, shift::analyzer,
    sigchanyzer::analyzer, slog::analyzer, stdmethods::analyzer, stdversion::analyzer,
    stringintconv::analyzer, structtag::analyzer, tests::analyzer, testinggoroutine::analyzer,
    timeformat::analyzer, unmarshal::analyzer, unreachable::analyzer, unsafeptr::analyzer,
    unusedresult::analyzer, waitgroup::analyzer
]
