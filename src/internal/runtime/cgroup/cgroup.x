// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/cgroup/cgroup.go
module cgroup

import internal.bytealg
import internal.strconv
import unsafe as _

//go:linkname err_no_cgroup internal/runtime/cgroup.ErrNoCgroup
export let err_no_cgroup: Error = "not in a cgroup" as StringError

//go:linkname err_malformed_file internal/runtime/cgroup.errMalformedFile
let err_malformed_file: Error = "malformed file" as StringError

const PATH_MAX = 4096

// Required amount of scratch space for CPULimit.
// TODO(prattmic): This is shockingly large (~70KiB) due to the (very
// unlikely) combination of extremely long paths consisting mostly
// escaped characters. The scratch buffer ends up in .bss in package
// runtime, so it doesn't contribute to binary size and generally won't
// be faulted in, but it would still be nice to shrink this. A more
// complex parser that did not need to keep entire lines in memory
// could get away with much less. Alternatively, we could do a one-off
// mmap allocation for this buffer, which is only mapped larger if we
// actually need the extra space.
export const SCRATCH_SIZE = PATH_SIZE + PARSE_SIZE

// Required space to store a path of the cgroup in the filesystem.
export const PATH_SIZE = PATH_MAX

// /proc/self/mountinfo path escape sequences are 4 characters long, so
// a path consisting entirely of escaped characters could be 4 times
// larger.
const ESCAPED_PATH_MAX = 4 * PATH_MAX

// Required space to parse /proc/self/mountinfo and /proc/self/cgroup.
// See findCPUMount and findCPURelativePath.
export const PARSE_SIZE = 4 * ESCAPED_PATH_MAX

// Version indicates the cgroup version.
export type Version = integer

export const VERSION_UNKNOWN: Version = 0

export const V1: Version = 1

export const V2: Version = 2

//go:linkname parse_v1_number internal/runtime/cgroup.parseV1Number
function parse_v1_number(mutable buf: [byte]) -> (int64, Error) {
    let i = bytealg::index_byte(buf, '\n')
    if i < 0 {
        return (0, err_malformed_file)
    }
    buf = buf[..<i]
    let (val, err) = strconv::parse_int(buf as string, 10, 64)
    if err != nil {
        return (0, err_malformed_file)
    }
    return (val, nil)
}

//go:linkname parse_v2_limit internal/runtime/cgroup.parseV2Limit
function parse_v2_limit(buf: [byte]) -> (float, boolean, Error) {
    let mutable i = bytealg::index_byte(buf, ' ')
    if i < 0 {
        return (0, false, err_malformed_file)
    }
    let quota_str = buf[..<i]
    if bytealg::compare(quota_str, "max" as [byte]) == 0 {
        return (0, false, nil)
    }
    let mutable period_str = buf[i + 1..]
    i = bytealg::index_byte(period_str, '\n')
    if i < 0 {
        return (0, false, err_malformed_file)
    }
    period_str = period_str[..<i]
    let (quota, mutable err) = strconv::parse_int(quota_str as string, 10, 64)
    if err != nil {
        return (0, false, err_malformed_file)
    }
    let mutable period: int64 = 0
    (period, err) = strconv::parse_int(period_str as string, 10, 64)
    if err != nil {
        return (0, false, err_malformed_file)
    }
    return ((quota as float) / (period as float), true, nil)
}

//go:linkname parse_cpu_cgroup internal/runtime/cgroup.parseCPUCgroup
// Finds the path of the current process's CPU cgroup and writes it to out.
// fd is a file descriptor for /proc/self/cgroup.
// Returns the number of bytes written and the cgroup version (1 or 2).
function parse_cpu_cgroup(fd: integer, read: (integer, [byte]) -> (integer, uintptr), out: [byte], scratch: [byte]) -> (integer, Version, Error) {
    let mutable l = new_line_reader(fd, scratch, read)
    let mutable n = 0
    loop {
        let err = l.next()
        if err == err_incomplete_line {
            return (0, 0, err)
        } else if err == err_eof {
            break
        } else if err != nil {
            return (0, 0, err)
        }
        let mutable line = l.line()
        let mutable i = bytealg::index_byte(line, ':')
        if i < 0 {
            return (0, 0, err_malformed_file)
        }
        let hierarchy = line[..<i]
        line = line[i + 1..]
        i = bytealg::index_byte(line, ':')
        if i < 0 {
            return (0, 0, err_malformed_file)
        }
        let controllers = line[..<i]
        line = line[i + 1..]
        let path = line
        if path.length() == 0 or path[0] != '/' {
            return (0, 0, err_malformed_file)
        }
        if path.length() > out.length() {
            return (0, 0, err_path_too_long)
        }
        if hierarchy as string == "0" {
            n = out.copy_from(path)
        } else {
            if contains_cpu(controllers) {
                return (out.copy_from(path), V1, nil)
            }
        }
    }
    if n == 0 {
        return (0, 0, err_no_cgroup)
    }
    return (n, V2, nil)
}

//go:linkname contains_cpu internal/runtime/cgroup.containsCPU
// Returns true if comma-separated list b contains "cpu".
function contains_cpu(mutable b: [byte]) -> boolean {
    while b.length() > 0 {
        let i = bytealg::index_byte(b, ',')
        if i < 0 {
            return b as string == "cpu"
        }
        let curr = b[..<i]
        let rest = b[i + 1..]
        if curr as string == "cpu" {
            return true
        }
        b = rest
    }
    return false
}

//go:linkname parse_cpu_mount internal/runtime/cgroup.parseCPUMount
// Returns the path to the specified cgroup and version with cpu controller
// fd is a file descriptor for /proc/self/mountinfo.
// Returns the number of bytes written.
function parse_cpu_mount(fd: integer, read: (integer, [byte]) -> (integer, uintptr), out: [byte], cgroup: [byte], version: Version, scratch: [byte]) -> (integer, Error) {
    let mutable l = new_line_reader(fd, scratch, read)
    loop {
        let mutable err = l.next()
        if err == err_incomplete_line {
        } else if err == err_eof {
            break
        } else if err != nil {
            return (0, err)
        }
        let mutable line = l.line()
        for _ in 0..<3 {
            let i = bytealg::index_byte(line, ' ')
            if i < 0 {
                return (0, err_malformed_file)
            }
            line = line[i + 1..]
        }
        let mutable i = bytealg::index_byte(line, ' ')
        if i < 0 {
            return (0, err_malformed_file)
        }
        let mutable root = line[..<i]
        if root.length() == 0 or root[0] != '/' {
            return (0, err_malformed_file)
        }
        line = line[i + 1..]
        i = bytealg::index_byte(line, ' ')
        if i < 0 {
            return (0, err_malformed_file)
        }
        let mnt = line[..<i]
        line = line[i + 1..]
        loop {
            i = bytealg::index_byte(line, ' ')
            if i < 0 {
                return (0, err_malformed_file)
            }
            if i + 3 >= line.length() {
                return (0, err_malformed_file)
            }
            let delim = line[i..<i + 3]
            if delim as string == " - " {
                line = line[i + 3..]
                break
            }
            line = line[i + 1..]
        }
        i = bytealg::index_byte(line, ' ')
        if i < 0 {
            return (0, err_malformed_file)
        }
        let ftype = line[..<i]
        line = line[i + 1..]
        when version is {
            V1 => {
                if ftype as string != "cgroup" {
                    continue
                }
                i = bytealg::index_byte(line, ' ')
                if i < 0 {
                    return (0, err_malformed_file)
                }
                line = line[i + 1..]
                if not contains_cpu(line) {
                    continue
                }
            }
            V2 => {
                if ftype as string != "cgroup2" {
                    continue
                }
            }
            _ => {
                throw("impossible cgroup version")
                panic("unreachable")
            }
        }
        let mutable root_len: integer = 0
        (root_len, err) = unescape_path(root, root)
        if err != nil {
            return (0, err)
        }
        root = root[..<root_len]
        if not has_path_prefix(cgroup, root) {
            continue
        }
        let mutable rel = cgroup[root_len..]
        if root_len == 1 and cgroup.length() > 1 {
            rel = cgroup
        }
        if has_path_prefix(rel, "/.." as [byte]) {
            continue
        }
        let n = unescaped_len(mnt)
        if n + rel.length() > out.length() {
            return (0, err_path_too_long)
        }
        out[n..].copy_from(rel)
        let mutable n2: integer = 0
        (n2, err) = unescape_path(out[..<n], mnt)
        if err != nil {
            return (0, err)
        }
        if n2 != n {
            throw("wrong unescaped len")
        }
        return (n + rel.length(), nil)
    }
    return (0, err_no_cgroup)
}

//go:linkname has_path_prefix internal/runtime/cgroup.hasPathPrefix
function has_path_prefix(p: [byte], prefix: [byte]) -> boolean {
    let i = prefix.length()
    if i == 1 {
        return true
    }
    if p.length() < i or not bytealg::equal(prefix, p[..<i]) {
        return false
    }
    return p.length() == i or p[i] == '/'
}

//go:linkname err_invalid_escape internal/runtime/cgroup.errInvalidEscape
let err_invalid_escape: Error = "invalid path escape sequence" as StringError

//go:linkname err_path_too_long internal/runtime/cgroup.errPathTooLong
let err_path_too_long: Error = "path too long" as StringError

//go:linkname unescaped_len internal/runtime/cgroup.unescapedLen
function unescaped_len(in: [byte]) -> integer {
    return in.length() - bytealg::count(in, '\\' as byte) * 3
}

//go:linkname unescape_path internal/runtime/cgroup.unescapePath
// unescape_path copies in to out, unescaping escape sequences generated by
// Linux's show_path.
// That is, '\', ' ', '\t', and '\n' are converted to octal escape sequences,
// like '\040' for space.
// Caller must ensure that out at least has unescapedLen(in) bytes.
// in and out may alias; in-place unescaping is supported.
// Returns the number of bytes written to out.
// Also see escapePath in cgroup_linux_test.go.
function unescape_path(mutable out: [byte], in: [byte]) -> (integer, Error) {
    let mutable outi: integer = 0
    let mutable ini: integer = 0
    while ini < in.length() {
        if outi >= out.length() {
            return (outi, err_invalid_escape)
        }
        let c = in[ini]
        if c != '\\' {
            out[outi] = c
            outi += 1
            ini += 1
            continue
        }
        if ini + 3 >= in.length() {
            return (outi, err_invalid_escape)
        }
        let mutable outc: integer = 0
        for i in 0..<3 {
            let c = in[ini + 1 + i]
            if c < '0' or c > '7' {
                return (outi, err_invalid_escape)
            }
            outc *= 8
            outc += (c - '0') as integer
        }
        if outc > 0xFF {
            return (outi, err_invalid_escape)
        }
        out[outi] = outc as byte
        outi += 1
        ini += 4
    }
    return (outi, nil)
}
