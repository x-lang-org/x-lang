// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/errors/example_test.go
module errors_test

import errors
import fmt
import io.fs
import os
import time

// MyError is an error implementation that includes a time and message.
export struct MyError {
    export when: time::Time,
    export what: string,
}

export function (e: MyError).error() -> string {
    return fmt::sprintf("%v: %v", e.when, e.what)
}

function oops() -> Error {
    return MyError { when: time::date(1989, 3, 15, 22, 30, 0, 0, time::utc), what: "the file system has gone away" }
}

export function example() {
    {
        let err = oops()
        if err != nil {
            fmt::println(err)
        }
    }
}

export function example_new() {
    let err = errors::new("emit macho dwarf: elf header corrupted")
    if err != nil {
        fmt::print(err)
    }
}

export function oops_new() -> Error {
    return errors::new("an error")
}

export let err_sentinel = errors::new("an error")

export function oops_sentinel() -> Error {
    return err_sentinel
}

// Each call to `errors::new` returns an unique instance of the error,
// even if the arguments are the same. To match against errors
// created by `errors::new`, declare a sentinel error and reuse it.
export function example_new_unique() {
    let err1 = oops_new()
    let err2 = oops_new()
    fmt::println("Errors using distinct errors.New calls:")
    fmt::printf("Is(%q, %q) = %v\n", err1, err2, errors::is(err1, err2))
    let err3 = oops_sentinel()
    let err4 = oops_sentinel()
    fmt::println()
    fmt::println("Errors using a sentinel error:")
    fmt::printf("Is(%q, %q) = %v\n", err3, err4, errors::is(err3, err4))
}

// The fmt package's Errorf function lets us use the package's formatting
// features to create descriptive error messages.
export function example_new_errorf() {
    const NAME = "bimmler"
    const ID = 17
    let err = fmt::errorf("user %q (id %d) not found", NAME, ID)
    if err != nil {
        fmt::print(err)
    }
}

export function example_join() {
    let err1 = errors::new("err1")
    let err2 = errors::new("err2")
    let err = errors::join(err1, err2)
    fmt::println(err)
    if errors::is(err, err1) {
        fmt::println("err is err1")
    }
    if errors::is(err, err2) {
        fmt::println("err is err2")
    }
    fmt::println((assert_as<interface { function unwrap() -> [Error] }>(err)).unwrap())
}

export function example_is() {
    {
        let (_, err) = os::open("non-existing")
        if err != nil {
            if errors::is(err, fs::err_not_exist) {
                fmt::println("file does not exist")
            } else {
                fmt::println(err)
            }
        }
    }
}

export struct MyIsError {
    err: string,
}

export function (e: MyIsError).error() -> string {
    return e.err
}

export function (e: MyIsError).is(err: Error) -> boolean {
    return err == fs::err_permission
}

// Custom errors can implement a method "Is(error) bool" to match other error values,
// overriding the default matching of `errors::is`.
export function example_is_custom_match() {
    let err: Error = MyIsError { err: "an error" }
    fmt::println("Error equals fs.ErrPermission:", err == fs::err_permission)
    fmt::println("Error is fs.ErrPermission:", errors::is(err, fs::err_permission))
}

export function example_as() {
    {
        let (_, err) = os::open("non-existing")
        if err != nil {
            let mutable path_error: &fs::PathError = nil
            if errors::as(err, &path_error) {
                fmt::println("Failed at path:", path_error.path)
            } else {
                fmt::println(err)
            }
        }
    }
}

export function example_as_type() {
    {
        let (_, err) = os::open("non-existing")
        if err != nil {
            {
                let (path_error, ok) = errors::as_type<&fs::PathError>(err)
                if ok {
                    fmt::println("Failed at path:", path_error.path)
                } else {
                    fmt::println(err)
                }
            }
        }
    }
}

export struct MyAsError {
    err: string,
}

export function (e: MyAsError).error() -> string {
    return e.err
}

export function (e: MyAsError).as(target: any) -> boolean {
    let (mutable pe, ok) = try_as<&&fs::PathError>(target)
    if not ok {
        return false
    }
    *pe = &fs::PathError { op: "custom", path: "/", err: errors::new(e.err) }
    return true
}

// Custom errors can implement a method "As(any) bool" to match against other error types,
// overriding the default matching of `errors::as`.
export function example_as_custom_match() {
    let err: Error = MyAsError { err: "an error" }
    fmt::println("Error:", err)
    fmt::printf("TypeOf err: %T\n", err)
    let mutable path_error: &fs::PathError = nil
    let ok = errors::as(err, &path_error)
    fmt::println("Error as fs.PathError:", ok)
    fmt::println("fs.PathError:", path_error)
}

// Custom errors can implement a method "As(any) bool" to match against other error types,
// overriding the default matching of `errors::as_type`.
export function example_as_type_custom_match() {
    let err: Error = MyAsError { err: "an error" }
    fmt::println("Error:", err)
    fmt::printf("TypeOf err: %T\n", err)
    let (path_error, ok) = errors::as_type<&fs::PathError>(err)
    fmt::println("Error as fs.PathError:", ok)
    fmt::println("fs.PathError:", path_error)
}

export function example_unwrap() {
    let err1 = errors::new("error1")
    let err2 = fmt::errorf("error2: [%w]", err1)
    fmt::println(err2)
    fmt::println(errors::unwrap(err2))
}
