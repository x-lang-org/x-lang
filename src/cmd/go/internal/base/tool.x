// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/base/tool.go
module base

import fmt
import go.build
import os
import path.filepath
import cmd.go.internal.cfg
import cmd.internal.par

// tool returns the path to the named builtin tool (for example, "vet").
// If the tool cannot be found, Tool exits the process.
export function tool(tool_name: string) -> string {
    let (tool_path, err) = tool_path(tool_name)
    if err != nil and cfg::build_toolexec.length() == 0 {
        fmt::fprintf(os::stderr, "go: no such tool %q\n", tool_name)
        set_exit_status(2)
        exit()
    }
    return tool_path
}

// tool_path returns the path at which we expect to find the named tool
// (for example, "vet"), and the error (if any) from statting that path.
export function tool_path(tool_name: string) -> (string, Error) {
    if not valid_tool_name(tool_name) {
        return ("", fmt::errorf("bad tool name: %q", tool_name))
    }
    let tool_path = filepath::join(build::tool_dir, tool_name) + cfg::tool_exe_suffix()
    let err = tool_stat_cache.do(tool_path, function() -> Error {
        let (_, err) = os::stat(tool_path)
        return err
    })
    return (tool_path, err)
}

export function valid_tool_name(tool_name: string) -> boolean {
    if tool_name == "" {
        return false
    }
    for c in tool_name {
        when {
            'a' <= c and c <= 'z' | '0' <= c and c <= '9' | c == '_' => {
            }
            _ => {
                return false
            }
        }
    }
    return true
}

let mutable tool_stat_cache = par::Cache<string, Error> {}
