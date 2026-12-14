// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package browser provides utilities for interacting with users' browsers.

// Translated from go1.27.5 src/cmd/internal/browser/browser.go
module browser

import os
import os.exec
import runtime
import time

// commands returns a list of possible commands to use to open a url.
export function commands() -> [[string]] {
    let mutable cmds: [[string]] = nil
    {
        let exe = os::getenv("BROWSER")
        if exe != "" {
            cmds = cmds.appending([exe])
        }
    }
    when runtime::GOOS is {
        "darwin" => {
            cmds = cmds.appending(["/usr/bin/open"])
        }
        "windows" => {
            cmds = cmds.appending(["cmd", "/c", "start"])
        }
        _ => {
            if os::getenv("DISPLAY") != "" {
                cmds = cmds.appending(["xdg-open"])
            }
        }
    }
    cmds = cmds.appending_all([["chrome"], ["google-chrome"], ["chromium"], ["firefox"]])
    return cmds
}

// open tries to open url in a browser and reports whether it succeeded.
export function open(url: string) -> boolean {
    for args in commands() {
        let mutable cmd = exec::command(args[0], args[1..].appending(url)...)
        if cmd.start() == nil and appears_successful(cmd, 3 * time::SECOND) {
            return true
        }
    }
    return false
}

// appears_successful reports whether the command appears to have run successfully.
// If the command runs longer than the timeout, it's deemed successful.
// If the command runs within the timeout, it's deemed successful if it exited cleanly.
function appears_successful(mutable cmd: &exec::Cmd, timeout: time::Duration) -> boolean {
    let errc = Channel<Error>::new(1)
    concurrently { function() {
        errc.send(cmd.wait())
    }() }
    wait race {
        time::after(timeout).receive() => {
            return true
        }
        let err = errc.receive() => {
            return err == nil
        }
    }
}
