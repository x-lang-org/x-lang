// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/telemetry/start.go
module telemetry

import fmt
import log
import os
import os.exec
import path.filepath
import sync
import time
import "golang.org/x/sync/errgroup"
import "golang.org/x/telemetry/counter"
import "golang.org/x/telemetry/internal/crashmonitor"
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/upload"

// Config controls the behavior of `start`.
export struct Config {
    export report_crashes: boolean,
    export upload: boolean,
    export telemetry_dir: string,
    export upload_start_time: time::Time,
    export upload_url: string,
}

// start initializes telemetry using the specified configuration.
// Start opens the local telemetry database so that counter increment
// operations are durably recorded in the local file system.
// If `Config.upload` is set, and the user has opted in to telemetry
// uploading, this process may attempt to upload approved counters
// to telemetry.go.dev.
// If `Config.report_crashes` is set, any fatal crash will be
// recorded by incrementing a counter named for the stack of the
// first running task in the traceback.
// If either of these flags is set, Start re-executes the current
// executable as a child process, in a special mode in which it
// acts as a telemetry sidecar for the parent process (the application).
// In that mode, the call to Start will never return, so Start must
// be called immediately within main, even before such things as
// inspecting the command line. The application should avoid expensive
// steps or external side effects in init functions, as they will
// be executed twice (parent and child).
// Start returns a StartResult, which may be awaited via `StartResult.wait` to
// wait for all work done by Start to complete.
export function start(config: Config) -> &StartResult {
    {
        let v = os::getenv(TELEMETRY_CHILD_VAR)
        when v is {
            "" => {
                return parent(config)
            }
            "1" => {
                child(config)
            }
            "2" => {
            }
            _ => {
                log::fatalf("unexpected value for %q: %q", TELEMETRY_CHILD_VAR, v)
            }
        }
    }
    return &StartResult {}
}

// maybe_child executes the telemetry child logic if the calling program is
// the telemetry child process, and does nothing otherwise. It is meant to be
// called as the first thing in a program that uses telemetry.Start but cannot
// call telemetry.Start immediately when it starts.
export function maybe_child(config: Config) {
    {
        let v = os::getenv(TELEMETRY_CHILD_VAR)
        if v == "1" {
            child(config)
        }
    }
}

// A StartResult is a handle to the result of a call to `start`. Call
// `StartResult.wait` to wait for the completion of all work done on behalf of
// Start.
export struct StartResult {
    wg: sync::WaitGroup,
}

// StartResult.wait waits for the completion of all work initiated by `start`.
export function (mutable res: &StartResult).wait() {
    if res == nil {
        return
    }
    res.wg.wait()
}

let mutable daemonize = function(cmd: &exec::Cmd) {
}

// If telemetryChildVar is set to "1" in the environment, this is the telemetry
// child.
// If telemetryChildVar is set to "2", this is a child of the child, and no
// further forking should occur.
const TELEMETRY_CHILD_VAR = "GO_TELEMETRY_CHILD"

// If telemetryUploadVar is set to "1" in the environment, the upload token has been
// acquired by the parent, and the child should attempt an upload.
const TELEMETRY_UPLOAD_VAR = "GO_TELEMETRY_CHILD_UPLOAD"

function parent(config: Config) -> &StartResult {
    if config.telemetry_dir != "" {
        telemetry::default = telemetry::new_dir(config.telemetry_dir)
    }
    let result = &StartResult {}
    let (mode, _) = telemetry::default.mode()
    if mode == "off" {
        return result
    }
    counter::open()
    {
        let (_, err) = os::stat(telemetry::default.local_dir())
        if err != nil {
            return result
        }
    }
    let child_should_upload = config.upload and acquire_upload_token()
    let report_crashes = config.report_crashes
    if report_crashes or child_should_upload {
        start_child(report_crashes, child_should_upload, result)
    }
    return result
}

function start_child(report_crashes: boolean, upload: boolean, mutable result: &StartResult) {
    let (exe, mutable err) = os::executable()
    if err != nil {
        log::printf("failed to start telemetry sidecar: os.Executable: %v", err)
        return
    }
    let mutable cmd = exec::command(exe, "** telemetry **")
    daemonize(cmd)
    cmd.env = os::environ().appending(TELEMETRY_CHILD_VAR + "=1")
    if upload {
        cmd.env = cmd.env.appending(TELEMETRY_UPLOAD_VAR + "=1")
    }
    cmd.dir = telemetry::default.local_dir()
    let mutable fd: os::FileInfo = nil
    (fd, err) = os::stat(telemetry::default.debug_dir())
    if err != nil {
        if not os::is_not_exist(err) {
            log::printf("failed to stat debug directory: %v", err)
            return
        }
    } else if fd.is_dir() {
        let child_log_path = filepath::join(telemetry::default.debug_dir(), "sidecar.log")
        let (mutable child_log, err) = os::open_file(child_log_path, os::O_WRONLY | os::O_CREATE | os::O_APPEND, 0o600)
        if err != nil {
            log::printf("opening sidecar log file for child: %v", err)
            return
        }
        defer child_log.close()
        cmd.stderr = child_log
    }
    let mutable crash_output_file: &os::File = nil
    if report_crashes {
        let (pipe, err) = cmd.stdin_pipe()
        if err != nil {
            log::printf("StdinPipe: %v", err)
            return
        }
        crash_output_file = assert_as<&os::File>(pipe)
    }
    {
        let err = cmd.start()
        if err != nil {
            log::printf("can't start telemetry child process: %v", err)
            return
        }
    }
    if report_crashes {
        crashmonitor::parent(crash_output_file)
    }
    result.wg.add(1)
    concurrently { function() {
        cmd.wait()
        result.wg.done()
    }() }
}

function child(config: Config) {
    log::set_prefix(fmt::sprintf("telemetry-sidecar (pid %v): ", os::getpid()))
    if config.telemetry_dir != "" {
        telemetry::default = telemetry::new_dir(config.telemetry_dir)
    }
    os::setenv(TELEMETRY_CHILD_VAR, "2")
    let upload = os::getenv(TELEMETRY_UPLOAD_VAR) == "1"
    counter::open()
    let mutable g = errgroup::Group {}
    if config.report_crashes {
        g.go(function() -> Error {
            crashmonitor::child()
            return nil
        })
    }
    if upload {
        g.go(function() -> Error {
            uploader_child(config.upload_start_time, config.upload_url)
            return nil
        })
    }
    g.wait()
    os::exit(0)
}

function uploader_child(asof: time::Time, upload_url: string) {
    {
        let err = upload::run(upload::RunConfig { upload_url: upload_url, log_writer: os::stderr, start_time: asof })
        if err != nil {
            log::printf("upload failed: %v", err)
        }
    }
}

// acquire_upload_token acquires a token permitting the caller to upload.
// To limit the frequency of uploads, only one token is issue per
// machine per time period.
// The boolean indicates whether the token was acquired.
function acquire_upload_token() -> boolean {
    if telemetry::default.local_dir() == "" {
        return false
    }
    let tokenfile = filepath::join(telemetry::default.local_dir(), "upload.token")
    const PERIOD = 24 * time::HOUR
    let (fi, mutable err) = os::stat(tokenfile)
    if err == nil {
        if time::since(fi.mod_time()) < PERIOD {
            return false
        }
        _ = os::remove(tokenfile)
    } else if not os::is_not_exist(err) {
        log::printf("error acquiring upload taken: statting token file: %v", err)
        return false
    }
    let mutable f: &os::File = nil
    (f, err) = os::open_file(tokenfile, os::O_CREATE | os::O_EXCL, 0o666)
    if err != nil {
        if os::is_exist(err) {
            return false
        }
        log::printf("error acquiring upload token: creating token file: %v", err)
        return false
    }
    _ = f.close()
    return true
}
