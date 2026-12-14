// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/term/term_windows.go
module term

import os
import "golang.org/x/sys/windows"

struct State_inner {
    mode: uint32,
}

function is_terminal_inner(fd: integer) -> boolean {
    let mutable st: uint32 = 0
    let err = windows::get_console_mode(fd as windows::Handle, &st)
    return err == nil
}

// This is intended to be used on a console input handle.
// See https://learn.microsoft.com/en-us/windows/console/setconsolemode
function make_raw_inner(fd: integer) -> (&State, Error) {
    let mutable st: uint32 = 0
    {
        let err = windows::get_console_mode(fd as windows::Handle, &st)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable raw = st & ~((windows::ENABLE_ECHO_INPUT | windows::ENABLE_PROCESSED_INPUT | windows::ENABLE_LINE_INPUT) as uint32)
    raw |= windows::ENABLE_VIRTUAL_TERMINAL_INPUT
    {
        let err = windows::set_console_mode(fd as windows::Handle, raw)
        if err != nil {
            return (nil, err)
        }
    }
    return (&State { state: State_inner { mode: st } }, nil)
}

function get_state_inner(fd: integer) -> (&State, Error) {
    let mutable st: uint32 = 0
    {
        let err = windows::get_console_mode(fd as windows::Handle, &st)
        if err != nil {
            return (nil, err)
        }
    }
    return (&State { state: State_inner { mode: st } }, nil)
}

function restore_inner(fd: integer, state: &State) -> Error {
    return windows::set_console_mode(fd as windows::Handle, state.state.mode)
}

function get_size_inner(fd: integer) -> (integer, integer, Error) {
    let mutable info = windows::ConsoleScreenBufferInfo {}
    {
        let err = windows::get_console_screen_buffer_info(fd as windows::Handle, &info)
        if err != nil {
            return (0, 0, err)
        }
    }
    return ((info.window.right - info.window.left + 1) as integer, (info.window.bottom - info.window.top + 1) as integer, nil)
}

function read_password_inner(fd: integer) -> ([byte], Error) {
    let mutable st: uint32 = 0
    {
        let err = windows::get_console_mode(fd as windows::Handle, &st)
        if err != nil {
            return (nil, err)
        }
    }
    let old = st
    st &= ~((windows::ENABLE_ECHO_INPUT | windows::ENABLE_LINE_INPUT) as uint32)
    st |= windows::ENABLE_PROCESSED_OUTPUT | windows::ENABLE_PROCESSED_INPUT
    {
        let err = windows::set_console_mode(fd as windows::Handle, st)
        if err != nil {
            return (nil, err)
        }
    }
    defer windows::set_console_mode(fd as windows::Handle, old)
    let mutable h: windows::Handle = 0
    let (p, _) = windows::get_current_process()
    {
        let err = windows::duplicate_handle(p, fd as windows::Handle, p, &h, 0, false, windows::DUPLICATE_SAME_ACCESS)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable f = os::new_file(h as uintptr, "stdin")
    defer f.close()
    return read_password_line(f)
}
