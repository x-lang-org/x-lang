// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/format_test.go
module fs_test

import io.fs as .
import testing
import time

// FormatTest implements FileInfo to test FormatFileInfo,
// and implements DirEntry to test FormatDirEntry.
struct FormatTest {
    name_field: string,
    size_field: int64,
    mode_field: FileMode,
    mod_time_field: time::Time,
    is_dir_field: boolean,
}

export function (fs: &FormatTest).name() -> string {
    return fs.name_field
}

export function (fs: &FormatTest).size() -> int64 {
    return fs.size_field
}

export function (fs: &FormatTest).mode() -> FileMode {
    return fs.mode_field
}

export function (fs: &FormatTest).mod_time() -> time::Time {
    return fs.mod_time_field
}

export function (fs: &FormatTest).is_dir() -> boolean {
    return fs.is_dir_field
}

export function (fs: &FormatTest).sys() -> any {
    return nil
}

export function (fs: &FormatTest).type() -> FileMode {
    return fs.mode_field.type()
}

export function (fs: &FormatTest).info() -> (FileInfo, Error) {
    return (fs, nil)
}

let format_tests: [struct { input: FormatTest, want_file_info: string, want_dir_entry: string }] = [struct { input: FormatTest, want_file_info: string, want_dir_entry: string } { input: FormatTest {
    name_field: "hello.go",
    size_field: 100,
    mode_field: 0o644,
    mod_time_field: time::date(1970, time::JANUARY, 1, 12, 0, 0, 0, time::utc),
    is_dir_field: false,
}, want_file_info: "-rw-r--r-- 100 1970-01-01 12:00:00 hello.go", want_dir_entry: "- hello.go" }, struct { input: FormatTest, want_file_info: string, want_dir_entry: string } { input: FormatTest {
    name_field: "home/gopher",
    size_field: 0,
    mode_field: MODE_DIR | 0o755,
    mod_time_field: time::date(1970, time::JANUARY, 1, 12, 0, 0, 0, time::utc),
    is_dir_field: true,
}, want_file_info: "drwxr-xr-x 0 1970-01-01 12:00:00 home/gopher/", want_dir_entry: "d home/gopher/" }, struct { input: FormatTest, want_file_info: string, want_dir_entry: string } { input: FormatTest {
    name_field: "big",
    size_field: 0x7fffffffffffffff,
    mode_field: MODE_IRREGULAR | 0o644,
    mod_time_field: time::date(1970, time::JANUARY, 1, 12, 0, 0, 0, time::utc),
    is_dir_field: false,
}, want_file_info: "?rw-r--r-- 9223372036854775807 1970-01-01 12:00:00 big", want_dir_entry: "? big" }, struct { input: FormatTest, want_file_info: string, want_dir_entry: string } { input: FormatTest {
    name_field: "small",
    size_field: -0x8000000000000000,
    mode_field: MODE_SOCKET | MODE_SETUID | 0o644,
    mod_time_field: time::date(1970, time::JANUARY, 1, 12, 0, 0, 0, time::utc),
    is_dir_field: false,
}, want_file_info: "Surw-r--r-- -9223372036854775808 1970-01-01 12:00:00 small", want_dir_entry: "S small" }]

export function test_format_file_info(mutable t: &testing::T) {
    for (i, test) in format_tests {
        let got = format_file_info(&test.input)
        if got != test.want_file_info {
            t.common.errorf("%d: FormatFileInfo(%#v) = %q, want %q", i, test.input, got, test.want_file_info)
        }
    }
}

export function test_format_dir_entry(mutable t: &testing::T) {
    for (i, test) in format_tests {
        let got = format_dir_entry(&test.input)
        if got != test.want_dir_entry {
            t.common.errorf("%d: FormatDirEntry(%#v) = %q, want %q", i, test.input, got, test.want_dir_entry)
        }
    }
}
