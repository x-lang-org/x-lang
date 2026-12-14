// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/telemetry/dir.go
module telemetry

import "golang.org/x/telemetry/internal/telemetry"

// dir returns the telemetry directory.
export function dir() -> string {
    return telemetry::default.dir()
}
