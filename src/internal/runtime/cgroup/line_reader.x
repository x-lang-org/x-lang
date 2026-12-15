// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/runtime/cgroup/line_reader.x
module cgroup

import internal.bytealg
import unsafe as _

// StringError is a trival implementation of error, equivalent to errors.New,
// which cannot be imported from a runtime package.
type StringError = string

export function (e: StringError).error() -> string {
    return e as string
}

//x:linkname err_incomplete_line_inner internal/runtime/cgroup.errIncompleteLine
// The entire line did not fit into the scratch buffer.
let err_incomplete_line_inner: Error = "incomplete line" as StringError

//x:linkname err_syscall_failed internal/runtime/cgroup.errSyscallFailed
// A system call failed.
let err_syscall_failed: Error = "syscall failed" as StringError

//x:linkname err_eof_inner internal/runtime/cgroup.errEOF
// Reached EOF.
let err_eof_inner: Error = "end of file" as StringError

// LineReader_inner reads line-by-line using only a single fixed scratch buffer.
// When a single line is too long for the scratch buffer, the remainder of the
//line will be skipped.
struct LineReader_inner {
    read: (integer, [byte]) -> (integer, uintptr),
    fd: integer,
    scratch: [byte],
    n: integer,
    newline: integer,
    eof: boolean,
}

//x:linkname new_line_reader_inner internal/runtime/cgroup.newLineReader
// new_line_reader_inner returns a lineReader which reads lines from fd.
// fd is the file descriptor to read from.
// scratch is the scratch buffer to read into. Note that scratch.length() is the
// longest line that can be read. Lines longer than scratch.length() will have the
// remainder of the line skipped. See next for more details.
// read is the function used to read more bytes from fd. This is usually
// internal/runtime/syscall/linux.Read. Note that this follows syscall semantics (not
// io.Reader), so EOF is indicated with n=0, errno=0.
function new_line_reader_inner(fd: integer, scratch: [byte], read: (integer, [byte]) -> (integer, uintptr)) -> &LineReader_inner {
    return &LineReader_inner { read: read, fd: fd, scratch: scratch, n: 0, newline: -1 }
}

// LineReader.next_inner advances to the next line.
// May return errIncompleteLine if the scratch buffer is too small to hold the
// entire line, in which case [r.line] will return the beginning of the line. A
// subsequent call to next will skip the remainder of the incomplete line.
// N.B. this behavior is important for /proc/self/mountinfo. Some lines
// (mounts), such as overlayfs, may be extremely long due to long super-block
// options, but we don't care about those. The mount type will appear early in
// the line.
// Returns errEOF when there are no more lines.
function (mutable r: &LineReader_inner).next_inner() -> Error {
    let mutable prev_complete = r.newline >= 0
    let first_call = r.n == 0
    loop {
        if prev_complete {
            r.scratch.copy_from(r.scratch[r.newline + 1..<r.n])
            r.n -= r.newline + 1
            r.newline = bytealg::index_byte(r.scratch[..<r.n], '\n')
            if r.newline >= 0 {
                return nil
            }
        }
        if not prev_complete {
            r.n = 0
        }
        let (n, errno) = r.read(r.fd, r.scratch[r.n..<r.scratch.length()])
        if errno != 0 {
            return err_syscall_failed
        }
        r.n += n
        if r.n == 0 {
            return err_eof_inner
        }
        r.newline = bytealg::index_byte(r.scratch[..<r.n], '\n')
        if prev_complete or first_call {
            if r.newline < 0 {
                return err_incomplete_line_inner
            }
            return nil
        } else {
            if r.newline < 0 {
                if n == 0 {
                    return err_eof_inner
                }
                continue
            }
            prev_complete = true
        }
    }
}

// LineReader.line_inner returns a view of the current line, excluding the trailing newline.
// If [r.next] returned errIncompleteLine, then this returns only the beginning
// of the line.
// Preconditions: [r.next] is called prior to the first call to line.
// Postconditions: The caller must not keep a reference to the returned slice.
function (r: &LineReader_inner).line_inner() -> [byte] {
    if r.newline < 0 {
        return r.scratch[..<r.n]
    }
    return r.scratch[..<r.newline]
}
