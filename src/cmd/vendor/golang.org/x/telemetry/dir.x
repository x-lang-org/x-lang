// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/vendor/golang.org/x/telemetry/dir.x
module telemetry

import "golang.org/x/telemetry/internal/telemetry"

// dir returns the telemetry directory.
export function dir() -> string {
    return telemetry::default.dir()
}
