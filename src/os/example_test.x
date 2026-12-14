// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/example_test.go
module os_test

import bytes
import errors
import fmt
import io.fs
import log
import os
import path.filepath
import sync
import time
import unsafe as _

//go:linkname example_open_file os.ExampleOpenFile
export function example_open_file() {
    let (mutable f, err) = os::open_file("notes.txt", os::O_RDWR | os::O_CREATE, 0o644)
    if err != nil {
        log::fatal(err)
    }
    {
        let err = f.close()
        if err != nil {
            log::fatal(err)
        }
    }
}

//go:linkname example_open_file_append os.ExampleOpenFile_append
export function example_open_file_append() {
    let (mutable f, err) = os::open_file("access.log", os::O_APPEND | os::O_CREATE | os::O_WRONLY, 0o644)
    if err != nil {
        log::fatal(err)
    }
    {
        let (_, err) = f.write("appended some data\n" as [byte])
        if err != nil {
            f.close()
            log::fatal(err)
        }
    }
    {
        let err = f.close()
        if err != nil {
            log::fatal(err)
        }
    }
}

//go:linkname example_chmod os.ExampleChmod
export function example_chmod() {
    {
        let err = os::chmod("some-filename", 0o644)
        if err != nil {
            log::fatal(err)
        }
    }
}

//go:linkname example_chtimes os.ExampleChtimes
export function example_chtimes() {
    let mtime = time::date(2006, time::FEBRUARY, 1, 3, 4, 5, 0, time::utc)
    let atime = time::date(2007, time::MARCH, 2, 4, 5, 6, 0, time::utc)
    {
        let err = os::chtimes("some-filename", atime, mtime)
        if err != nil {
            log::fatal(err)
        }
    }
}

//go:linkname example_file_mode os.ExampleFileMode
export function example_file_mode() {
    let (fi, err) = os::lstat("some-filename")
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("permissions: %#o\n", fi.mode().perm())
    {
        let mode = fi.mode()
        when {
            mode.is_regular() => {
                fmt::println("regular file")
            }
            mode.is_dir() => {
                fmt::println("directory")
            }
            mode & fs::MODE_SYMLINK != 0 => {
                fmt::println("symbolic link")
            }
            mode & fs::MODE_NAMED_PIPE != 0 => {
                fmt::println("named pipe")
            }
        }
    }
}

//go:linkname example_err_not_exist os.ExampleErrNotExist
export function example_err_not_exist() {
    let filename = "a-nonexistent-file"
    {
        let (_, err) = os::stat(filename)
        if errors::is(err, fs::err_not_exist) {
            fmt::println("file does not exist")
        }
    }
}

//go:linkname example_expand os.ExampleExpand
export function example_expand() {
    let mapper = function(placeholder_name: string) -> string {
        when placeholder_name is {
            "DAY_PART" => {
                return "morning"
            }
            "NAME" => {
                return "Gopher"
            }
        }
        return ""
    }
    fmt::println(os::expand("Good ${DAY_PART}, $NAME!", mapper))
}

//go:linkname example_expand_env os.ExampleExpandEnv
export function example_expand_env() {
    os::setenv("NAME", "gopher")
    os::setenv("BURROW", "/usr/gopher")
    fmt::println(os::expand_env("$NAME lives in ${BURROW}."))
}

//go:linkname example_lookup_env os.ExampleLookupEnv
export function example_lookup_env() {
    let show = function(key: string) {
        let (val, ok) = os::lookup_env(key)
        if not ok {
            fmt::printf("%s not set\n", key)
        } else {
            fmt::printf("%s=%s\n", key, val)
        }
    }
    os::setenv("SOME_KEY", "value")
    os::setenv("EMPTY_KEY", "")
    show("SOME_KEY")
    show("EMPTY_KEY")
    show("MISSING_KEY")
}

//go:linkname example_getenv os.ExampleGetenv
export function example_getenv() {
    os::setenv("NAME", "gopher")
    os::setenv("BURROW", "/usr/gopher")
    fmt::printf("%s lives in %s.\n", os::getenv("NAME"), os::getenv("BURROW"))
}

//go:linkname example_unsetenv os.ExampleUnsetenv
export function example_unsetenv() {
    os::setenv("TMPDIR", "/my/tmp")
    defer os::unsetenv("TMPDIR")
}

//go:linkname example_read_dir os.ExampleReadDir
export function example_read_dir() {
    let (files, err) = os::read_dir(".")
    if err != nil {
        log::fatal(err)
    }
    for file in files {
        fmt::println(file.name())
    }
}

//go:linkname example_mkdir_temp os.ExampleMkdirTemp
export function example_mkdir_temp() {
    let (dir, err) = os::mkdir_temp("", "example")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove_all(dir)
    let file = filepath::join(dir, "tmpfile")
    {
        let err = os::write_file(file, "content" as [byte], 0o666)
        if err != nil {
            log::fatal(err)
        }
    }
}

//go:linkname example_mkdir_temp_suffix os.ExampleMkdirTemp_suffix
export function example_mkdir_temp_suffix() {
    let (logs_dir, mutable err) = os::mkdir_temp("", "*-logs")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove_all(logs_dir)
    let glob_pattern = filepath::join(os::temp_dir(), "*-logs")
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

//go:linkname example_create_temp os.ExampleCreateTemp
export function example_create_temp() {
    let (mutable f, err) = os::create_temp("", "example")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove(f.name())
    {
        let (_, err) = f.write("content" as [byte])
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let err = f.close()
        if err != nil {
            log::fatal(err)
        }
    }
}

//go:linkname example_create_temp_suffix os.ExampleCreateTemp_suffix
export function example_create_temp_suffix() {
    let (mutable f, err) = os::create_temp("", "example.*.txt")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove(f.name())
    {
        let (_, err) = f.write("content" as [byte])
        if err != nil {
            f.close()
            log::fatal(err)
        }
    }
    {
        let err = f.close()
        if err != nil {
            log::fatal(err)
        }
    }
}

//go:linkname example_read_file os.ExampleReadFile
export function example_read_file() {
    let (data, err) = os::read_file("testdata/hello")
    if err != nil {
        log::fatal(err)
    }
    os::stdout.write(data)
}

//go:linkname example_write_file os.ExampleWriteFile
export function example_write_file() {
    let err = os::write_file("testdata/hello", "Hello, Gophers!" as [byte], 0o666)
    if err != nil {
        log::fatal(err)
    }
}

//go:linkname example_mkdir os.ExampleMkdir
export function example_mkdir() {
    let mutable err = os::mkdir("testdir", 0o750)
    if err != nil and not os::is_exist(err) {
        log::fatal(err)
    }
    err = os::write_file("testdir/testfile.txt", "Hello, Gophers!" as [byte], 0o660)
    if err != nil {
        log::fatal(err)
    }
}

//go:linkname example_mkdir_all os.ExampleMkdirAll
export function example_mkdir_all() {
    let mutable err = os::mkdir_all("test/subdir", 0o750)
    if err != nil {
        log::fatal(err)
    }
    err = os::write_file("test/subdir/testfile.txt", "Hello, Gophers!" as [byte], 0o660)
    if err != nil {
        log::fatal(err)
    }
}

//go:linkname example_readlink os.ExampleReadlink
export function example_readlink() {
    let (d, mutable err) = os::mkdir_temp("", "")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove_all(d)
    let target_path = filepath::join(d, "hello.txt")
    {
        let err = os::write_file(target_path, "Hello, Gophers!" as [byte], 0o644)
        if err != nil {
            log::fatal(err)
        }
    }
    let link_path = filepath::join(d, "hello.link")
    {
        let err = os::symlink("hello.txt", filepath::join(d, "hello.link"))
        if err != nil {
            if is_os_symlink_unsupported_error(err) {
                fmt::printf("%s links to %s\n", filepath::base(link_path), "hello.txt")
                return
            }
            log::fatal(err)
        }
    }
    let mutable dst: string = ""
    (dst, err) = os::readlink(link_path)
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s links to %s\n", filepath::base(link_path), dst)
    let mutable dst_abs: string = ""
    if filepath::is_abs(dst) {
        dst_abs = dst
    } else {
        dst_abs = filepath::join(filepath::dir(link_path), dst)
    }
    let mutable dst_info: os::FileInfo = nil
    (dst_info, err) = os::stat(dst_abs)
    if err != nil {
        log::fatal(err)
    }
    let mutable target_info: os::FileInfo = nil
    (target_info, err) = os::stat(target_path)
    if err != nil {
        log::fatal(err)
    }
    if not os::same_file(dst_info, target_info) {
        log::fatalf("link destination (%s) is not the same file as %s", dst_abs, target_path)
    }
}

//go:linkname example_user_cache_dir os.ExampleUserCacheDir
export function example_user_cache_dir() {
    let (mutable dir, dir_err) = os::user_cache_dir()
    if dir_err == nil {
        dir = filepath::join(dir, "ExampleUserCacheDir")
    }
    let get_cache = function(name: string) -> ([byte], Error) {
        if dir_err != nil {
            return (nil, &os::PathError { op: "getCache", path: name, err: os::err_not_exist })
        }
        return os::read_file(filepath::join(dir, name))
    }
    let mutable mkdir_once = sync::Once {}
    let put_cache = function(name: string, b: [byte]) -> Error {
        if dir_err != nil {
            return &os::PathError { op: "putCache", path: name, err: dir_err }
        }
        mkdir_once.do(function() {
            {
                let err = os::mkdir_all(dir, 0o700)
                if err != nil {
                    log::printf("can't create user cache dir: %v", err)
                }
            }
        })
        return os::write_file(filepath::join(dir, name), b, 0o600)
    }
    _ = get_cache
    _ = put_cache
}

//go:linkname example_user_config_dir os.ExampleUserConfigDir
export function example_user_config_dir() {
    let (dir, dir_err) = os::user_config_dir()
    let mutable config_path: string = ""
    let mutable orig_config: [byte] = nil
    if dir_err == nil {
        config_path = filepath::join(dir, "ExampleUserConfigDir", "example.conf")
        let mutable err: Error = nil
        (orig_config, err) = os::read_file(config_path)
        if err != nil and not os::is_not_exist(err) {
            log::fatal(err)
        }
    }
    let config = bytes::clone(orig_config)
    if not bytes::equal(config, orig_config) {
        if config_path == "" {
            log::printf("not saving config changes: %v", dir_err)
        } else {
            let mutable err = os::mkdir_all(filepath::dir(config_path), 0o700)
            if err == nil {
                err = os::write_file(config_path, config, 0o600)
            }
            if err != nil {
                log::printf("error saving config changes: %v", err)
            }
        }
    }
}
