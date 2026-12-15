// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package internal contains definitions used by both log and log/slog.

// X 0.0.2 — src/log/internal/internal.x
module internal

// default_output holds a function which calls the default log.Logger's
// output function.
// It allows slog.defaultHandler to call into an unexported function of
// the log package.
export let mutable default_output: (uintptr, [byte]) -> Error
