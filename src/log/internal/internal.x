// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package internal contains definitions used by both log and log/slog.

// Translated from go1.27.5 src/log/internal/internal.go
module internal

// default_output holds a function which calls the default log.Logger's
// output function.
// It allows slog.defaultHandler to call into an unexported function of
// the log package.
export let mutable default_output: (uintptr, [byte]) -> Error = nil
