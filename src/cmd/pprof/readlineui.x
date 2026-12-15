// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains a driver.UI implementation
// that provides the readline functionality if possible.
//x:build (darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris || windows) && !appengine && !android

// X 0.0.2 — src/cmd/pprof/readlineui.x
module main

import fmt
import io
import os
import strings
import "github.com/google/pprof/driver"
import "golang.org/x/term"

function init() {
    new_ui = new_readline_ui
}

// ReadlineUI implements driver.UI interface using the
// golang.org/x/term package.
// The upstream pprof command implements the same functionality
// using the github.com/chzyer/readline package.
struct ReadlineUI {
    term: &term::Terminal,
}

function new_readline_ui() -> driver::UI {
    {
        let v = strings::to_lower(os::getenv("TERM"))
        if v == "" or v == "dumb" {
            return nil
        }
    }
    let (old_state, err) = term::make_raw(0)
    if err != nil {
        return nil
    }
    term::restore(0, old_state)
    let rw = Anon_readlineui_0 { reader: os::stdin, writer: os::stderr }
    return &ReadlineUI { term: term::new_terminal(rw, "") }
}

// ReadlineUI.read_line returns a line of text (a command) read from the user.
// prompt is printed before reading the command.
export function (mutable r: &ReadlineUI).read_line(prompt: string) -> (string, Error) {
    r.term.set_prompt(prompt)
    let (old_state, _) = term::make_raw(0)
    defer term::restore(0, old_state)
    let (s, err) = r.term.read_line()
    return (s, err)
}

// ReadlineUI.print shows a message to the user.
// It formats the text as fmt.Print would and adds a final \n if not already present.
// For line-based UI, Print writes to standard error.
// (Standard output is reserved for report data.)
export function (mutable r: &ReadlineUI).print(args: [any]...) {
    r.print_inner(false, args...)
}

// ReadlineUI.print_err shows an error message to the user.
// It formats the text as fmt.Print would and adds a final \n if not already present.
// For line-based UI, PrintErr writes to standard error.
export function (mutable r: &ReadlineUI).print_err(args: [any]...) {
    r.print_inner(true, args...)
}

function (r: &ReadlineUI).print_inner(with_color: boolean, args: [any]...) {
    let mutable text = fmt::sprint(args...)
    if not strings::has_suffix(text, "\n") {
        text += "\n"
    }
    if with_color {
        text = colorize(text)
    }
    fmt::fprint(r.term, text)
}

// colorize prints the msg in red using ANSI color escapes.
function colorize(msg: string) -> string {
    const RED = 31
    let color_escape = fmt::sprintf("\033[0;%dm", RED)
    let color_reset_escape = "\033[0m"
    return color_escape + msg + color_reset_escape
}

// ReadlineUI.is_terminal reports whether the UI is known to be tied to an
// interactive terminal (as opposed to being redirected to a file).
export function (r: &ReadlineUI).is_terminal() -> boolean {
    const STDOUT = 1
    return term::is_terminal(STDOUT)
}

// ReadlineUI.want_browser indicates whether browser should be opened with the -http option.
export function (mutable r: &ReadlineUI).want_browser() -> boolean {
    return r.is_terminal()
}

// ReadlineUI.set_auto_complete instructs the UI to call complete(cmd) to obtain
// the auto-completion of cmd, if the UI supports auto-completion at all.
export function (r: &ReadlineUI).set_auto_complete(complete: (string) -> string) {
}

struct Anon_readlineui_0 {
    export reader: io::Reader,
    export writer: io::Writer,
}

export function (self_recv: Anon_readlineui_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (self_recv: Anon_readlineui_0).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}
