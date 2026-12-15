// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module pkg

import fmt

// Package example.
export function example() {
    fmt::println("Package example output")
}

// Function example.
export function example_exported_func() {
    fmt::println("Function example output")
}

// Function example two.
export function example_exported_func_two() {
    fmt::println("Function example two output")
}

// Type example.
export function example_exported_type() {
    fmt::println("Type example output")
}

// Method example.
export function example_exported_type_exported_method() {
    fmt::println("Method example output")
}

// Multiline example.
export function example_multiline() {
    fmt::println("Multiline\nexample\noutput")
}
