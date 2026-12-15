// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/path/filepath/symlink_windows.x
module filepath

import strings
import syscall

// norm_volume_name is like VolumeName, but makes drive letter upper case.
// result of EvalSymlinks must be unique, so we have
// EvalSymlinks(`c:\a`) == EvalSymlinks(`C:\a`).
function norm_volume_name(path: string) -> string {
    let volume = volume_name(path)
    if volume.length() > 2 {
        return volume
    }
    return strings::to_upper(volume)
}

// norm_base_inner returns the last element of path with correct case.
function norm_base_inner(path: string) -> (string, Error) {
    let (p, mutable err) = syscall::utf16_ptr_from_string(path)
    if err != nil {
        return ("", err)
    }
    let mutable data = syscall::Win32finddata {}
    let (h, _re_0_1) = syscall::find_first_file(p, &data)
    err = _re_0_1
    if err != nil {
        return ("", err)
    }
    syscall::find_close(h)
    return (syscall::utf16_to_string(data.file_name[..]), nil)
}

// base_is_dot_dot reports whether the last element of path is "..".
// The given path should be 'Clean'-ed in advance.
function base_is_dot_dot(path: string) -> boolean {
    let i = strings::last_index_byte(path, SEPARATOR)
    return path[i + 1..] == ".."
}

// to_norm_inner returns the normalized path that is guaranteed to be unique.
// It should accept the following formats:
// - UNC paths                              (e.g \\server\share\foo\bar)
// - absolute paths                         (e.g C:\foo\bar)
// - relative paths begin with drive letter (e.g C:foo\bar, C:..\foo\bar, C:.., C:.)
// - relative paths begin with '\'          (e.g \foo\bar)
// - relative paths begin without '\'       (e.g foo\bar, ..\foo\bar, .., .)
// The returned normalized path will be in the same form (of 5 listed above) as the input path.
// If two paths A and B are indicating the same file with the same format, toNorm(A) should be equal to toNorm(B).
// The normBase parameter should be equal to the normBase func, except for in tests.  See docs on the normBase func.
function to_norm_inner(mutable path: string, norm_base: (string) -> (string, Error)) -> (string, Error) {
    if path == "" {
        return (path, nil)
    }
    let volume = norm_volume_name(path)
    path = path[volume.length()..]
    if path == "" or path == "." or path == "\\" {
        return (volume + path, nil)
    }
    let mutable norm_path: string = ""
    loop {
        if base_is_dot_dot(path) {
            norm_path = path + "\\" + norm_path
            break
        }
        let (name, err) = norm_base(volume + path)
        if err != nil {
            return ("", err)
        }
        norm_path = name + "\\" + norm_path
        let i = strings::last_index_byte(path, SEPARATOR)
        if i == -1 {
            break
        }
        if i == 0 {
            norm_path = "\\" + norm_path
            break
        }
        path = path[..<i]
    }
    norm_path = norm_path[..<norm_path.length() - 1]
    return (volume + norm_path, nil)
}

function eval_symlinks_inner(path: string) -> (string, Error) {
    let (mutable newpath, mutable err) = walk_symlinks(path)
    if err != nil {
        return ("", err)
    }
    (newpath, err) = to_norm_inner(newpath, norm_base_inner)
    if err != nil {
        return ("", err)
    }
    return (newpath, nil)
}
