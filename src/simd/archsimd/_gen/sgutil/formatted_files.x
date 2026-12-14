// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/sgutil/formatted_files.go
module sgutil

import bufio
import bytes
import fmt
import go.format
import os
import path.filepath

export function create_path(new_file: string) -> (&os::File, Error) {
    let dir = filepath::dir(new_file)
    let mutable err = os::mkdir_all(dir, 0o755)
    if err != nil {
        return (nil, fmt::errorf("failed to create directory %s: %w", dir, err))
    }
    let mutable f: &os::File = nil
    (f, err) = os::create(new_file)
    if err != nil {
        return (nil, fmt::errorf("failed to create file %s: %w", new_file, err))
    }
    return (f, nil)
}

// format_write_and_close formats the Go source code in source and writes it
// to newFile.  If there is a problem with the formatting, the
// entire source is numbered and emitted along with the error message,
// to help figure out where the source code generation went wrong.
export function format_write_and_close(mutable source: &bytes::Buffer, new_file: string) {
    let (b, err) = format::source(source.bytes())
    if err != nil {
        fmt::fprintf(os::stderr, "%v\n", err)
        fmt::fprintf(os::stderr, "%s\n", number_lines(source.bytes()))
        fmt::fprintf(os::stderr, "%v\n", err)
        panic(err)
    } else {
        write_and_close(b, new_file)
    }
}

// write_and_close creates newFile, writes g to it,
// and closes the file.
export function write_and_close(b: [byte], new_file: string) {
    let (mutable ofile, err) = create_path(new_file)
    if err != nil {
        panic(err)
    }
    ofile.write(b)
    ofile.close()
}

// number_lines takes a slice of bytes, and returns a string where each line
// is numbered, starting from 1.
export function number_lines(data: [byte]) -> string {
    let mutable buf = bytes::Buffer {}
    let r = bytes::new_reader(data)
    let mutable s = bufio::new_scanner(r)
    {
        let mutable i = 1
        while s.scan() {
            fmt::fprintf(&buf, "%d: %s\n", i, s.text())
            i += 1
        }
    }
    return buf.string()
}
