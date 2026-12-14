// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/ioutil/example_test.go
module ioutil_test

import fmt
import io.ioutil
import log
import os
import path.filepath
import strings

export function example_read_all() {
    let r = strings::new_reader("Go is a general-purpose language designed with systems programming in mind.")
    let (b, err) = ioutil::read_all(r)
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s", b)
}

export function example_read_dir() {
    let (files, err) = ioutil::read_dir(".")
    if err != nil {
        log::fatal(err)
    }
    for file in files {
        fmt::println(file.name())
    }
}

export function example_temp_dir() {
    let content = "temporary file's content" as [byte]
    let (dir, err) = ioutil::temp_dir("", "example")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove_all(dir)
    let tmpfn = filepath::join(dir, "tmpfile")
    {
        let err = ioutil::write_file(tmpfn, content, 0o666)
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_temp_dir_suffix() {
    let parent_dir = os::temp_dir()
    let (logs_dir, mutable err) = ioutil::temp_dir(parent_dir, "*-logs")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove_all(logs_dir)
    let glob_pattern = filepath::join(parent_dir, "*-logs")
    let mutable matches: [string] = nil
    (matches, err) = filepath::glob(glob_pattern)
    if err != nil {
        log::fatalf("Failed to match %q: %v", glob_pattern, err)
    }
    for match in matches {
        {
            let err = os::remove_all(match)
            if err != nil {
                log::printf("Failed to remove %q: %v", match, err)
            }
        }
    }
}

export function example_temp_file() {
    let content = "temporary file's content" as [byte]
    let (mutable tmpfile, err) = ioutil::temp_file("", "example")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove(tmpfile.name())
    {
        let (_, err) = tmpfile.write(content)
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let err = tmpfile.close()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_temp_file_suffix() {
    let content = "temporary file's content" as [byte]
    let (mutable tmpfile, err) = ioutil::temp_file("", "example.*.txt")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove(tmpfile.name())
    {
        let (_, err) = tmpfile.write(content)
        if err != nil {
            tmpfile.close()
            log::fatal(err)
        }
    }
    {
        let err = tmpfile.close()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_read_file() {
    let (content, err) = ioutil::read_file("testdata/hello")
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("File contents: %s", content)
}

export function example_write_file() {
    let message = "Hello, Gophers!" as [byte]
    let err = ioutil::write_file("hello", message, 0o644)
    if err != nil {
        log::fatal(err)
    }
}
