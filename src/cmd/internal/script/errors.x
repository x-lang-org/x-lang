// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/script/errors.go
module script

import errors
import fmt

// err_unexpected_success indicates that a script command that was expected to
// fail (as indicated by a "!" prefix) instead completed successfully.
export let err_unexpected_success = errors::new("unexpected success")

// A CommandError describes an error resulting from attempting to execute a
// specific command.
export struct CommandError {
    export file: string,
    export line: integer,
    export op: string,
    export args: [string],
    export err: Error,
}

function cmd_error(cmd: &Command, err: Error) -> &CommandError {
    return &CommandError { file: cmd.file, line: cmd.line, op: cmd.name, args: cmd.args, err: err }
}

export function (e: &CommandError).error() -> string {
    if e.args.length() == 0 {
        return fmt::sprintf("%s:%d: %s: %v", e.file, e.line, e.op, e.err)
    }
    return fmt::sprintf("%s:%d: %s %s: %v", e.file, e.line, e.op, quote_args(e.args), e.err)
}

export function (e: &CommandError).unwrap() -> Error {
    return e.err
}

// A UsageError reports the valid arguments for a command.
// It may be returned in response to invalid arguments.
export struct UsageError {
    export name: string,
    export command: Cmd,
}

export function (e: &UsageError).error() -> string {
    let usage = e.command.usage()
    let mutable suffix = ""
    if usage.async {
        suffix = " [&]"
    }
    return fmt::sprintf("usage: %s %s%s", e.name, usage.args, suffix)
}

// err_usage may be returned by a Command to indicate that it was called with
// invalid arguments; its Usage method may be called to obtain details.
export let err_usage = errors::new("invalid usage")
