// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/file_mutex_plan9.go
module os

// File.incref adds a reference to the file. It returns an error if the file
// is already closed. This method is on File so that we can incorporate
// a nil test.
function (mutable f: &File).incref(op: string) -> Error {
    let mutable err: Error = nil
    if f == nil {
        return err_invalid
    }
    if not f.file.fdmu.incref() {
        err = err_closed
        if op != "" {
            err = &PathError { op: op, path: f.file.name, err: err }
        }
    }
    return err
}

// File.decref removes a reference to the file. If this is the last
// remaining reference, and the file has been marked to be closed,
// then actually close it.
function (mutable file: &File_inner).decref() -> Error {
    if file.fdmu.decref() {
        return file.destroy()
    }
    return nil
}

// File.read_lock adds a reference to the file and locks it for reading.
// It returns an error if the file is already closed.
function (mutable file: &File_inner).read_lock() -> Error {
    if not file.fdmu.read_lock() {
        return err_closed
    }
    return nil
}

// File.read_unlock removes a reference from the file and unlocks it for reading.
// It also closes the file if it marked as closed and there is no remaining
// reference.
function (mutable file: &File_inner).read_unlock() {
    if file.fdmu.read_unlock() {
        file.destroy()
    }
}

// File.write_lock adds a reference to the file and locks it for writing.
// It returns an error if the file is already closed.
function (mutable file: &File_inner).write_lock() -> Error {
    if not file.fdmu.write_lock() {
        return err_closed
    }
    return nil
}

// File.write_unlock removes a reference from the file and unlocks it for writing.
// It also closes the file if it is marked as closed and there is no remaining
// reference.
function (mutable file: &File_inner).write_unlock() {
    if file.fdmu.write_unlock() {
        file.destroy()
    }
}
