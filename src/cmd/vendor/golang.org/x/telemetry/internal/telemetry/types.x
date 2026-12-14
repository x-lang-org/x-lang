// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/telemetry/internal/telemetry/types.go
module telemetry

// An UploadConfig controls what data is uploaded.
export struct UploadConfig {
    export goos: [string],
    export goarch: [string],
    export go_version: [string],
    export sample_rate: float,
    export programs: [&ProgramConfig],
}

export struct ProgramConfig {
    export name: string,
    export versions: [string],
    export counters: [CounterConfig],
    export stacks: [CounterConfig],
}

export struct CounterConfig {
    export name: string,
    export rate: float,
    export depth: integer,
}

// A Report is the weekly aggregate of counters.
export struct Report {
    export week: string,
    export last_week: string,
    export x: float,
    export programs: [&ProgramReport],
    export config: string,
}

export struct ProgramReport {
    export program: string,
    export version: string,
    export go_version: string,
    export goos: string,
    export goarch: string,
    export counters: {string: int64},
    export stacks: {string: int64},
}
