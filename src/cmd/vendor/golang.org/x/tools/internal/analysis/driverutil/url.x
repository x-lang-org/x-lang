// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/analysis/driverutil/url.go
module driverutil

import fmt
import net.url
import "golang.org/x/tools/go/analysis"

// resolve_url resolves the URL field for a Diagnostic from an Analyzer
// and returns the URL. See Diagnostic.URL for details.
export function resolve_url(a: &analysis::Analyzer, d: analysis::Diagnostic) -> (string, Error) {
    if d.url == "" and d.category == "" and a.url == "" {
        return ("", nil)
    }
    let mutable raw = d.url
    if d.url == "" and d.category != "" {
        raw = "#" + d.category
    }
    let (u, mutable err) = url::parse(raw)
    if err != nil {
        return ("", fmt::errorf("invalid Diagnostic.URL %q: %s", raw, err))
    }
    let mutable base: &url::URL = nil
    (base, err) = url::parse(a.url)
    if err != nil {
        return ("", fmt::errorf("invalid Analyzer.URL %q: %s", a.url, err))
    }
    return (base.resolve_reference(u).string(), nil)
}
