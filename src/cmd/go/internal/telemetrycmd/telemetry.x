// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package telemetrycmd implements the "go telemetry" command.

// Translated from go1.27.5 src/cmd/go/internal/telemetrycmd/telemetry.go
module telemetrycmd

import context
import fmt
import os
import cmd.go.internal.base
import cmd.internal.telemetry

export let mutable cmd_telemetry = &base::Command {
    usage_line: "go telemetry [off|local|on]",
    short: "manage telemetry data and settings",
    long: "Telemetry is used to manage Go telemetry data and settings.\n\nTelemetry can be in one of three modes: off, local, or on.\n\nWhen telemetry is in local mode, counter data is written to the local file\nsystem, but will not be uploaded to remote servers.\n\nWhen telemetry is off, local counter data is neither collected nor uploaded.\n\nWhen telemetry is on, telemetry data is written to the local file system\nand periodically sent to https://telemetry.go.dev/. Uploaded data is used to\nhelp improve the Go toolchain and related tools, and it will be published as\npart of a public dataset.\n\nFor more details, see https://telemetry.go.dev/privacy.\nThis data is collected in accordance with the Google Privacy Policy\n(https://policies.google.com/privacy).\n\nTo view the current telemetry mode, run \"go telemetry\".\nTo disable telemetry uploading, but keep local data collection, run\n\"go telemetry local\".\nTo enable both collection and uploading, run “go telemetry on”.\nTo disable both collection and uploading, run \"go telemetry off\".\n\nThe current telemetry mode is also available as the value of the\nnon-settable \"GOTELEMETRY\" go env variable. The directory in the\nlocal file system that telemetry data is written to is available\nas the value of the non-settable \"GOTELEMETRYDIR\" go env variable.\n\nSee https://go.dev/doc/telemetry for more information on telemetry.\n",
    run: run_telemetry,
}

function init() {
    base::add_chdir_flag(&cmd_telemetry.flag)
}

function run_telemetry(ctx: context::Context, mutable cmd: &base::Command, args: [string]) {
    if args.length() == 0 {
        fmt::println(telemetry::mode())
        return
    }
    if args.length() != 1 {
        cmd.usage()
    }
    let mode = args[0]
    if mode != "local" and mode != "off" and mode != "on" {
        cmd.usage()
    }
    {
        let old = telemetry::mode()
        if old == mode {
            return
        }
    }
    {
        let err = telemetry::set_mode(mode)
        if err != nil {
            base::fatalf("go: failed to set the telemetry mode to %s: %v", mode, err)
        }
    }
    if mode == "on" {
        fmt::fprintln(os::stderr, telemetry_on_message())
    }
}

function telemetry_on_message() -> string {
    return "Telemetry uploading is now enabled and data will be periodically sent to\nhttps://telemetry.go.dev/. Uploaded data is used to help improve the Go\ntoolchain and related tools, and it will be published as part of a public\ndataset.\n\nFor more details, see https://telemetry.go.dev/privacy.\nThis data is collected in accordance with the Google Privacy Policy\n(https://policies.google.com/privacy).\n\nTo disable telemetry uploading, but keep local data collection, run\n“go telemetry local”.\nTo disable both collection and uploading, run “go telemetry off“."
}
