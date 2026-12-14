// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/env_plan9.go
module runtime

import unsafe

// Plan 9 environment device
const ENV_DIR = "/env/"

// size of buffer to read from a directory
const DIR_BUF_SIZE = 4096

// size of buffer to read an environment variable (may grow)
const ENV_BUF_SIZE = 128

// offset of the name field in a 9P directory entry - see syscall.UnmarshalDir()
const NAME_OFFSET = 39

// goenvs caches the Plan 9 environment variables at start of execution into
// string array envs, to supply the initial contents for os.Environ.
// Subsequent calls to os.Setenv will change this cache, without writing back
// to the (possibly shared) Plan 9 environment, so that Setenv and Getenv
// conform to the same Posix semantics as on other operating systems.
// For Plan 9 shared environment semantics, instead of Getenv(key) and
// Setenv(key, value), one can use os.ReadFile("/env/" + key) and
// os.WriteFile("/env/" + key, value, 0666) respectively.
//go:nosplit
function goenvs() {
    let mutable buf = ([byte])::with_length(ENV_BUF_SIZE)
    buf.copy_from(ENV_DIR)
    let dirfd = open(&buf[0], OREAD | OCEXEC, 0)
    if dirfd < 0 {
        return
    }
    defer closefd(dirfd)
    dofiles(dirfd, function(mutable name: [byte]) {
        name = name.appending(0)
        buf = buf[..<ENV_DIR.length()]
        buf.copy_from(ENV_DIR)
        buf = buf.extend(name)
        let fd = open(&buf[0], OREAD | OCEXEC, 0)
        if fd < 0 {
            return
        }
        defer closefd(fd)
        let mutable n = buf.length()
        let mutable r = 0
        loop {
            r = pread(fd, (&buf[0]) as unsafe::Pointer, n as int32, 0) as integer
            if r < n {
                break
            }
            n = (seek(fd, 0, 2) as integer) + 1
            if buf.length() < n {
                buf = ([byte])::with_length(n)
            }
        }
        if r <= 0 {
            r = 0
        } else if buf[r - 1] == 0 {
            r -= 1
        }
        name[name.length() - 1] = '='
        let env = ([byte])::with_length(name.length() + r)
        env.copy_from(name)
        env[name.length()..].copy_from(buf[..<r])
        envs = envs.appending(env as string)
    })
}

// dofiles reads the directory opened with file descriptor fd, applying function f
// to each filename in it.
//go:nosplit
function dofiles(dirfd: int32, f: ([byte]) -> unit) {
    let mutable dirbuf = &([byte; DIR_BUF_SIZE])::zero()
    let mutable off: int64 = 0
    loop {
        let n = pread(dirfd, (&dirbuf[0]) as unsafe::Pointer, DIR_BUF_SIZE as int32, off)
        if n <= 0 {
            return
        }
        {
            let mutable b = dirbuf[..<n]
            while b.length() > 0 {
                let mutable name: [byte] = nil
                (name, b) = gdirname(b)
                if name == nil {
                    return
                }
                f(name)
            }
        }
        off += n as int64
    }
}

// gdirname returns the first filename from a buffer of directory entries,
// and a slice containing the remaining directory entries.
// If the buffer doesn't start with a valid directory entry, the returned name is nil.
//go:nosplit
function gdirname(mutable buf: [byte]) -> ([byte], [byte]) {
    let mutable name: [byte] = nil
    let mutable rest: [byte] = nil
    if 2 + NAME_OFFSET + 2 > buf.length() {
        return (name, rest)
    }
    let mutable entry_len: integer = 0
    (entry_len, buf) = gbit16(buf)
    if entry_len > buf.length() {
        return (name, rest)
    }
    let (n, b) = gbit16(buf[NAME_OFFSET..])
    if n > b.length() {
        return (name, rest)
    }
    name = b[..<n]
    rest = buf[entry_len..]
    return (name, rest)
}

// gbit16 reads a 16-bit little-endian binary number from b and returns it
// with the remaining slice of b.
//go:nosplit
function gbit16(b: [byte]) -> (integer, [byte]) {
    return ((b[0] as integer) | ((b[1] as integer) << 8), b[2..])
}
