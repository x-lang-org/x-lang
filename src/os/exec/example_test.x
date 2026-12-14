// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec/example_test.go
module exec_test

import context
import encoding.json
import fmt
import io
import log
import os
import os.exec
import strings
import time

export function example_look_path() {
    let (path, err) = exec::look_path("fortune")
    if err != nil {
        log::fatal("installing fortune is in your future")
    }
    fmt::printf("fortune is available at %s\n", path)
}

export function example_command() {
    let mutable cmd = exec::command("tr", "a-z", "A-Z")
    cmd.stdin = strings::new_reader("some input")
    let mutable out = strings::Builder {}
    cmd.stdout = &out
    let err = cmd.run()
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("in all caps: %q\n", out.string())
}

export function example_command_environment() {
    let mutable cmd = exec::command("prog")
    cmd.env = os::environ().appending_all(["FOO=duplicate_value", "FOO=actual_value"])
    {
        let err = cmd.run()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_cmd_output() {
    let (out, err) = exec::command("date").output()
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("The date is %s\n", out)
}

export function example_cmd_run() {
    let mutable cmd = exec::command("sleep", "1")
    log::printf("Running command and waiting for it to finish...")
    let err = cmd.run()
    log::printf("Command finished with error: %v", err)
}

export function example_cmd_start() {
    let mutable cmd = exec::command("sleep", "5")
    let mutable err = cmd.start()
    if err != nil {
        log::fatal(err)
    }
    log::printf("Waiting for command to finish...")
    err = cmd.wait()
    log::printf("Command finished with error: %v", err)
}

export function example_cmd_stdout_pipe() {
    let mutable cmd = exec::command("echo", "-n", "{\"Name\": \"Bob\", \"Age\": 32}")
    let (stdout, err) = cmd.stdout_pipe()
    if err != nil {
        log::fatal(err)
    }
    {
        let err = cmd.start()
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable person = struct { export name: string, export age: integer } {}
    {
        let err = json::new_decoder(stdout).decode(&person)
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let err = cmd.wait()
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::printf("%s is %d years old\n", person.name, person.age)
}

export function example_cmd_stdin_pipe() {
    let mutable cmd = exec::command("cat")
    let (stdin, mutable err) = cmd.stdin_pipe()
    if err != nil {
        log::fatal(err)
    }
    concurrently { function() {
        defer stdin.close()
        io::write_string(stdin, "values written to stdin are passed to cmd's standard input")
    }() }
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s\n", out)
}

export function example_cmd_stderr_pipe() {
    let mutable cmd = exec::command("sh", "-c", "echo stdout; echo 1>&2 stderr")
    let (stderr, err) = cmd.stderr_pipe()
    if err != nil {
        log::fatal(err)
    }
    {
        let err = cmd.start()
        if err != nil {
            log::fatal(err)
        }
    }
    let (slurp, _) = io::read_all(stderr)
    fmt::printf("%s\n", slurp)
    {
        let err = cmd.wait()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_cmd_combined_output() {
    let mutable cmd = exec::command("sh", "-c", "echo stdout; echo 1>&2 stderr")
    let (stdout_stderr, err) = cmd.combined_output()
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s\n", stdout_stderr)
}

export function example_cmd_environ() {
    let mutable cmd = exec::command("pwd")
    cmd.dir = ".."
    cmd.env = cmd.environ().appending("POSIXLY_CORRECT=1")
    let (out, err) = cmd.output()
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s\n", out)
}

export function example_command_context() {
    let (ctx, cancel) = context::with_timeout(context::background(), 100 * time::MILLISECOND)
    defer cancel()
    {
        let err = exec::command_context(ctx, "sleep", "5").run()
        if err != nil {
        }
    }
}
