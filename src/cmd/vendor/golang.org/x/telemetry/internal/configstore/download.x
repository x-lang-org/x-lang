// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package configstore abstracts interaction with the telemetry config server.
// Telemetry config (golang.org/x/telemetry/config) is distributed as a go
// module containing go.mod and config.json. Programs that upload collected
// counters download the latest config using `go mod download`. This provides
// verification of downloaded configuration and cacheability.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/telemetry/internal/configstore/download.go
module configstore

import bytes
import encoding.json
import fmt
import os
import os.exec
import path.filepath
import sync.atomic
import "golang.org/x/telemetry/internal/telemetry"

export const MODULE_PATH = "golang.org/x/telemetry/config"

const CONFIG_FILE_NAME = "config.json"

// need_no_console is used on windows to set the windows.CREATE_NO_WINDOW
// creation flag.
let need_no_console = function(cmd: &exec::Cmd) {
}

let mutable downloads_inner: int64 = 0

// downloads reports, for testing purposes, the number of times `download` has
// been called.
export function downloads() -> int64 {
    return atomic::load_int64(&downloads_inner)
}

// download fetches the requested telemetry UploadConfig using "go mod
// download". If envOverlay is provided, it is appended to the environment used
// for invoking the go command.
// The second result is the canonical version of the requested configuration.
export function download(mutable version: string, env_overlay: [string]) -> (&telemetry::UploadConfig, string, Error) {
    atomic::add_int64(&downloads_inner, 1)
    if version == "" {
        version = "latest"
    }
    let mod_ver = MODULE_PATH + "@" + version
    let mutable stdout = bytes::Buffer {}
    let mutable stderr = bytes::Buffer {}
    let mutable cmd = exec::command("go", "mod", "download", "-json", mod_ver)
    need_no_console(cmd)
    cmd.env = os::environ().extend(env_overlay)
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    {
        let err = cmd.run()
        if err != nil {
            let mutable info = struct { export error: string } {}
            {
                let err = json::unmarshal(stdout.bytes(), &info)
                if err == nil and info.error != "" {
                    return (nil, "", fmt::errorf("failed to download config module: %v", info.error))
                }
            }
            return (nil, "", fmt::errorf("failed to download config module: %w\n%s", err, &stderr))
        }
    }
    let mutable info = struct { export dir: string, export version: string, export error: string } {}
    {
        let err = json::unmarshal(stdout.bytes(), &info)
        if err != nil or info.dir == "" {
            return (nil, "", fmt::errorf("failed to download config module (invalid JSON): %w", err))
        }
    }
    let (data, err) = os::read_file(filepath::join(info.dir, CONFIG_FILE_NAME))
    if err != nil {
        return (nil, "", fmt::errorf("invalid config module: %w", err))
    }
    let cfg = &telemetry::UploadConfig {}
    {
        let err = json::unmarshal(data, cfg)
        if err != nil {
            return (nil, "", fmt::errorf("invalid config: %w", err))
        }
    }
    return (cfg, info.version, nil)
}
