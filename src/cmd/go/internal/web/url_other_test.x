// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows

// Translated from go1.27.5 src/cmd/go/internal/web/url_other_test.go
module web

let url_tests: [struct { url: string, file_path: string, canonical_url: string, want_err: string }] = [struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file:///path/to/file", file_path: "/path/to/file" }, struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file:/path/to/file", file_path: "/path/to/file", canonical_url: "file:///path/to/file" }, struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file://localhost/path/to/file", file_path: "/path/to/file", canonical_url: "file:///path/to/file" }, struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file://host.example.com/path/to/file", want_err: "file URL specifies non-local host" }]
