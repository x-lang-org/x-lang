// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/fstest/mapfs_test.go
module fstest

import fmt
import io.fs
import strings
import testing

export function test_map_fs(mutable t: &testing::T) {
    let m = { "hello": &MapFile { "hello, world\n" as [byte] }, "fortune/k/ken.txt": &MapFile { "If a program is too slow, it must have a loop.\n" as [byte] } }
    {
        let err = test_fs(m, "hello", "fortune", "fortune/k", "fortune/k/ken.txt")
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_map_fs_chmod_dot(mutable t: &testing::T) {
    let m = { "a/b.txt": &MapFile { mode: 0o666 }, ".": &MapFile { mode: 0o777 | fs::MODE_DIR } }
    let mutable buf = &strings::Builder {}
    fs::walk_dir(m, ".", function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
        let mutable fi: fs::FileInfo = nil
        (fi, err) = d.info()
        if err != nil {
            return err
        }
        fmt::fprintf(buf, "%s: %v\n", path, fi.mode())
        return nil
    })
    let want = "\n.: drwxrwxrwx\na: dr-xr-xr-x\na/b.txt: -rw-rw-rw-\n"[1..]
    let got = buf.string()
    if want != got {
        t.common.errorf("MapFS modes want:\n%s\ngot:\n%s\n", want, got)
    }
}

export function test_map_fs_file_info_name(mutable t: &testing::T) {
    let m = { "path/to/b.txt": &MapFile {} }
    let (info, _) = m.stat("path/to/b.txt")
    let want = "b.txt"
    let got = info.name()
    if want != got {
        t.common.errorf("MapFS FileInfo.Name want:\n%s\ngot:\n%s\n", want, got)
    }
}

export function test_map_fs_symlink(mutable t: &testing::T) {
    const FILE_CONTENT = "If a program is too slow, it must have a loop.\n"
    let m = {
        "fortune/k/ken.txt": &MapFile { FILE_CONTENT as [byte] },
        "dirlink": &MapFile { "fortune/k" as [byte], fs::MODE_SYMLINK },
        "linklink": &MapFile { "dirlink" as [byte], fs::MODE_SYMLINK },
        "ken.txt": &MapFile { "dirlink/ken.txt" as [byte], fs::MODE_SYMLINK },
    }
    {
        let err = test_fs(m, "fortune/k/ken.txt", "dirlink", "ken.txt", "linklink")
        if err != nil {
            t.common.error(err)
        }
    }
    let (got_data, mutable err) = fs::read_file(m, "ken.txt")
    if got_data as string != FILE_CONTENT or err != nil {
        t.common.errorf("fs.ReadFile(m, \"ken.txt\") = %q, %v; want %q, <nil>", got_data, err, FILE_CONTENT)
    }
    let mutable got_link: string = ""
    (got_link, err) = fs::read_link(m, "dirlink")
    {
        let want = "fortune/k"
        if got_link != want or err != nil {
            t.common.errorf("fs.ReadLink(m, \"dirlink\") = %q, %v; want %q, <nil>", got_link, err, FILE_CONTENT)
        }
    }
    let mutable got_info: fs::FileInfo = nil
    (got_info, err) = fs::lstat(m, "dirlink")
    if err != nil {
        t.common.errorf("fs.Lstat(m, \"dirlink\") = _, %v; want _, <nil>", err)
    } else {
        {
            let got = got_info.name()
            let want = "dirlink"
            if got != want {
                t.common.errorf("fs.Lstat(m, \"dirlink\").Name() = %q; want %q", got, want)
            }
        }
        {
            let got = got_info.mode()
            let want = fs::MODE_SYMLINK
            if got != want {
                t.common.errorf("fs.Lstat(m, \"dirlink\").Mode() = %v; want %v", got, want)
            }
        }
    }
    (got_info, err) = fs::stat(m, "dirlink")
    if err != nil {
        t.common.errorf("fs.Stat(m, \"dirlink\") = _, %v; want _, <nil>", err)
    } else {
        {
            let got = got_info.name()
            let want = "dirlink"
            if got != want {
                t.common.errorf("fs.Stat(m, \"dirlink\").Name() = %q; want %q", got, want)
            }
        }
        {
            let got = got_info.mode()
            let want = fs::MODE_DIR | 0o555
            if got != want {
                t.common.errorf("fs.Stat(m, \"dirlink\").Mode() = %v; want %v", got, want)
            }
        }
    }
    (got_info, err) = fs::lstat(m, "linklink")
    if err != nil {
        t.common.errorf("fs.Lstat(m, \"linklink\") = _, %v; want _, <nil>", err)
    } else {
        {
            let got = got_info.name()
            let want = "linklink"
            if got != want {
                t.common.errorf("fs.Lstat(m, \"linklink\").Name() = %q; want %q", got, want)
            }
        }
        {
            let got = got_info.mode()
            let want = fs::MODE_SYMLINK
            if got != want {
                t.common.errorf("fs.Lstat(m, \"linklink\").Mode() = %v; want %v", got, want)
            }
        }
    }
    (got_info, err) = fs::stat(m, "linklink")
    if err != nil {
        t.common.errorf("fs.Stat(m, \"linklink\") = _, %v; want _, <nil>", err)
    } else {
        {
            let got = got_info.name()
            let want = "linklink"
            if got != want {
                t.common.errorf("fs.Stat(m, \"linklink\").Name() = %q; want %q", got, want)
            }
        }
        {
            let got = got_info.mode()
            let want = fs::MODE_DIR | 0o555
            if got != want {
                t.common.errorf("fs.Stat(m, \"linklink\").Mode() = %v; want %v", got, want)
            }
        }
    }
}
