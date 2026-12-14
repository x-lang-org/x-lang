// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cache implements a build artifact cache.

// Translated from go1.27.5 src/cmd/go/internal/cache/cache.go
module cache

import bytes
import crypto.sha256
import encoding.hex
import errors
import fmt
import internal.godebug
import io
import io.fs
import os
import path.filepath
import strconv
import strings
import time
import cmd.go.internal.base
import cmd.go.internal.lockedfile
import cmd.go.internal.mmap

// An ActionID is a cache action key, the hash of a complete description of a
// repeatable computation (command line, environment variables,
// input file contents, executable contents).
export type ActionID = [byte; HASH_SIZE]

// An OutputID is a cache output key, the hash of an output of a computation.
export type OutputID = [byte; HASH_SIZE]

// Cache is the interface as used by the cmd/go.
export interface Cache {
    function get(_: ActionID) -> (Entry, Error)
    function put(_: ActionID, _: io::ReadSeeker) -> (OutputID, int64, Error)
    function close() -> Error
    function output_file(_: OutputID) -> string
    function fuzz_dir() -> string
}

// A Cache is a package cache, backed by a file system directory tree.
export struct DiskCache {
    dir: string,
    now: () -> time::Time,
}

// open opens and returns the cache in the given directory.
// It is safe for multiple processes on a single machine to use the
// same cache directory in a local file system simultaneously.
// They will coordinate using operating system file locks and may
// duplicate effort but will not corrupt the cache.
// However, it is NOT safe for multiple processes on different machines
// to share a cache directory (for example, if the directory were stored
// in a network file system). File locking is notoriously unreliable in
// network file systems and may not suffice to protect the cache.
export function open(dir: string) -> (&DiskCache, Error) {
    let (info, err) = os::stat(dir)
    if err != nil {
        return (nil, err)
    }
    if not info.is_dir() {
        return (nil, &fs::PathError { op: "open", path: dir, err: fmt::errorf("not a directory") })
    }
    {
        let mutable i = 0
        while i < 256 {
            let name = filepath::join(dir, fmt::sprintf("%02x", i))
            {
                let err = os::mkdir_all(name, 0o777)
                if err != nil {
                    return (nil, err)
                }
            }
            i += 1
        }
    }
    let c = &DiskCache { dir: dir, now: time::now }
    return (c, nil)
}

// DiskCache.file_name returns the name of the file corresponding to the given id.
function (c: &DiskCache).file_name(id: [byte; HASH_SIZE], key: string) -> string {
    return filepath::join(c.dir, fmt::sprintf("%02x", id[0]), fmt::sprintf("%x", id) + "-" + key)
}

// An entryNotFoundError indicates that a cache entry was not found, with an
// optional underlying reason.
struct EntryNotFoundError {
    export err: Error,
}

export function (e: &EntryNotFoundError).error() -> string {
    if e.err == nil {
        return "cache entry not found"
    }
    return fmt::sprintf("cache entry not found: %v", e.err)
}

export function (e: &EntryNotFoundError).unwrap() -> Error {
    return e.err
}

// action entry file is "v1 <hex id> <hex out> <decimal size space-padded to 20 bytes> <unixnano space-padded to 20 bytes>\n"
const HEX_SIZE = HASH_SIZE * 2

const ENTRY_SIZE = 2 + 1 + HEX_SIZE + 1 + HEX_SIZE + 1 + 20 + 1 + 20 + 1

// verify controls whether to run the cache in verify mode.
// In verify mode, the cache always returns errMissing from Get
// but then double-checks in Put that the data being written
// exactly matches any existing entry. This provides an easy
// way to detect program behavior that would have been different
// had the cache entry been returned from Get.
// verify is enabled by setting the environment variable
// GODEBUG=gocacheverify=1.
let mutable verify = false

let err_verify_mode = errors::new("gocacheverify=1")

// debug_test is set when GODEBUG=gocachetest=1 is in the environment.
export let mutable debug_test = false

function init() {
    init_env()
}

let mutable gocacheverify = godebug::new("gocacheverify")

let mutable gocachehash = godebug::new("gocachehash")

let mutable gocachetest = godebug::new("gocachetest")

function init_env() {
    if gocacheverify.value() == "1" {
        gocacheverify.inc_non_default()
        verify = true
    }
    if gocachehash.value() == "1" {
        gocachehash.inc_non_default()
        debug_hash = true
    }
    if gocachetest.value() == "1" {
        gocachetest.inc_non_default()
        debug_test = true
    }
}

// DiskCache.get looks up the action ID in the cache,
// returning the corresponding output ID and file size, if any.
// Note that finding an output ID does not guarantee that the
// saved file for that output ID is still available.
export function (mutable c: &DiskCache).get(id: ActionID) -> (Entry, Error) {
    if verify {
        return (Entry {}, &EntryNotFoundError { err: err_verify_mode })
    }
    return c.get_inner(id)
}

export struct Entry {
    export output_id: OutputID,
    export size: int64,
    export time: time::Time,
}

// DiskCache.get_inner is Get but does not respect verify mode, so that Put can use it.
function (mutable c: &DiskCache).get_inner(id: ActionID) -> (Entry, Error) {
    let missing = function(reason: Error) -> (Entry, Error) {
        return (Entry {}, &EntryNotFoundError { err: reason })
    }
    let (mutable f, mutable err) = os::open(c.file_name(id, "a"))
    if err != nil {
        return missing(err)
    }
    defer f.close()
    let mutable entry = ([byte])::with_length(ENTRY_SIZE + 1)
    {
        let (n, err) = io::read_full(f, entry)
        if n > ENTRY_SIZE {
            return missing(errors::new("too long"))
        } else if err != io::err_unexpected_eof {
            if err == io::eof {
                return missing(errors::new("file is empty"))
            }
            return missing(err)
        } else if n < ENTRY_SIZE {
            return missing(errors::new("entry file incomplete"))
        }
    }
    if entry[0] != 'v' or entry[1] != '1' or entry[2] != ' ' or entry[3 + HEX_SIZE] != ' ' or entry[3 + HEX_SIZE + 1 + HEX_SIZE] != ' ' or entry[3 + HEX_SIZE + 1 + HEX_SIZE + 1 + 20] != ' ' or entry[ENTRY_SIZE - 1] != '\n' {
        return missing(errors::new("invalid header"))
    }
    let mutable eid: [byte] = nil
    (eid, entry) = (entry[3..<3 + HEX_SIZE], entry[3 + HEX_SIZE..])
    let mutable eout: [byte] = nil
    (eout, entry) = (entry[1..<1 + HEX_SIZE], entry[1 + HEX_SIZE..])
    let mutable esize: [byte] = nil
    (esize, entry) = (entry[1..<1 + 20], entry[1 + 20..])
    let mutable etime: [byte] = nil
    (etime, entry) = (entry[1..<1 + 20], entry[1 + 20..])
    let buf: [byte; HASH_SIZE] = ([byte; 32])::zero()
    {
        let (_, err) = hex::decode(buf[..], eid)
        if err != nil {
            return missing(fmt::errorf("decoding ID: %v", err))
        } else if buf != id {
            return missing(errors::new("mismatched ID"))
        }
    }
    {
        let (_, err) = hex::decode(buf[..], eout)
        if err != nil {
            return missing(fmt::errorf("decoding output ID: %v", err))
        }
    }
    let mutable i = 0
    while i < esize.length() and esize[i] == ' ' {
        i += 1
    }
    let mutable size: int64 = 0
    (size, err) = strconv::parse_int(esize[i..] as string, 10, 64)
    if err != nil {
        return missing(fmt::errorf("parsing size: %v", err))
    } else if size < 0 {
        return missing(errors::new("negative size"))
    }
    i = 0
    while i < etime.length() and etime[i] == ' ' {
        i += 1
    }
    let mutable tm: int64 = 0
    (tm, err) = strconv::parse_int(etime[i..] as string, 10, 64)
    if err != nil {
        return missing(fmt::errorf("parsing timestamp: %v", err))
    } else if tm < 0 {
        return missing(errors::new("negative timestamp"))
    }
    c.mark_used(c.file_name(id, "a"))
    return (Entry { output_id: buf, size: size, time: time::unix(0, tm) }, nil)
}

// get_file looks up the action ID in the cache and returns
// the name of the corresponding data file.
export function get_file(c: Cache, id: ActionID) -> (string, Entry, Error) {
    let mutable file: string = ""
    let mutable entry = Entry {}
    let mutable err: Error = nil
    (entry, err) = c.get(id)
    if err != nil {
        return ("", Entry {}, err)
    }
    file = c.output_file(entry.output_id)
    let mutable info: os::FileInfo = nil
    (info, err) = os::stat(file)
    if err != nil {
        return ("", Entry {}, &EntryNotFoundError { err: err })
    }
    if info.size() != entry.size {
        return ("", Entry {}, &EntryNotFoundError { err: errors::new("file incomplete") })
    }
    return (file, entry, nil)
}

// get_bytes looks up the action ID in the cache and returns
// the corresponding output bytes.
// GetBytes should only be used for data that can be expected to fit in memory.
export function get_bytes(c: Cache, id: ActionID) -> ([byte], Entry, Error) {
    let (entry, err) = c.get(id)
    if err != nil {
        return (nil, entry, err)
    }
    let (data, _) = os::read_file(c.output_file(entry.output_id))
    if sha256::sum256(data) != entry.output_id {
        return (nil, entry, &EntryNotFoundError { err: errors::new("bad checksum") })
    }
    return (data, entry, nil)
}

// get_mmap looks up the action ID in the cache and returns
// the corresponding output bytes.
// GetMmap should only be used for data that can be expected to fit in memory.
// The boolean result indicates whether the file was opened.
// If it is true, the caller should avoid attempting
// to write to the file on Windows, because Windows locks
// the open file, and writes to it will fail.
export function get_mmap(c: Cache, id: ActionID) -> ([byte], Entry, boolean, Error) {
    let (entry, mutable err) = c.get(id)
    if err != nil {
        return (nil, entry, false, err)
    }
    let mutable md = mmap::Data {}
    let mutable opened: boolean = false
    (md, opened, err) = mmap::mmap(c.output_file(entry.output_id))
    if err != nil {
        return (nil, Entry {}, opened, err)
    }
    if md.data.length() as int64 != entry.size {
        return (nil, Entry {}, true, &EntryNotFoundError { err: errors::new("file incomplete") })
    }
    return (md.data, entry, true, nil)
}

// DiskCache.output_file returns the name of the cache file storing output with the given OutputID.
export function (mutable c: &DiskCache).output_file(out: OutputID) -> string {
    let file = c.file_name(out, "d")
    let is_dir = c.mark_used(file)
    if is_dir {
        let (entries, err) = os::read_dir(file)
        if err != nil {
            return fmt::sprintf("DO NOT USE - missing binary cache entry: %v", err)
        }
        if entries.length() != 1 {
            return "DO NOT USE - invalid binary cache entry"
        }
        return filepath::join(file, entries[0].name())
    }
    return file
}

const MTIME_INTERVAL = 1 * time::HOUR

const TRIM_INTERVAL = 24 * time::HOUR

const TRIM_LIMIT = 5 * 24 * time::HOUR

// DiskCache.mark_used makes a best-effort attempt to update mtime on file,
// so that mtime reflects cache access time.
// Because the reflection only needs to be approximate,
// and to reduce the amount of disk activity caused by using
// cache entries, used only updates the mtime if the current
// mtime is more than an hour old. This heuristic eliminates
// nearly all of the mtime updates that would otherwise happen,
// while still keeping the mtimes useful for cache trimming.
// markUsed reports whether the file is a directory (an executable cache entry).
function (c: &DiskCache).mark_used(file: string) -> boolean {
    let (info, err) = os::stat(file)
    if err != nil {
        return false
    }
    {
        let now = c.now()
        if now.sub(info.mod_time()) >= MTIME_INTERVAL {
            os::chtimes(file, now, now)
        }
    }
    return info.is_dir()
}

export function (mutable c: &DiskCache).close() -> Error {
    return c.trim()
}

// DiskCache.trim removes old cache entries that are likely not to be reused.
export function (mutable c: &DiskCache).trim() -> Error {
    let now = c.now()
    let skip_trim = function(data: [byte]) -> boolean {
        {
            let (t, err) = strconv::parse_int(strings::trim_space(data as string), 10, 64)
            if err == nil {
                let last_trim = time::unix(t, 0)
                {
                    let d = now.sub(last_trim)
                    if d < TRIM_INTERVAL and d > -MTIME_INTERVAL {
                        return true
                    }
                }
            }
        }
        return false
    }
    {
        let (data, err) = lockedfile::read(filepath::join(c.dir, "trim.txt"))
        if err == nil {
            if skip_trim(data) {
                return nil
            }
        }
    }
    let err_file_changed = errors::new("file changed")
    let err = lockedfile::transform(filepath::join(c.dir, "trim.txt"), function(data: [byte]) -> ([byte], Error) {
        if skip_trim(data) {
            return (nil, err_file_changed)
        }
        return (fmt::appendf(nil, "%d", now.unix()), nil)
    })
    if errors::is(err, errors::err_unsupported) {
        return err
    }
    if errors::is(err, err_file_changed) {
        return nil
    }
    let cutoff = now.add(-TRIM_LIMIT - MTIME_INTERVAL)
    {
        let mutable i = 0
        while i < 256 {
            let subdir = filepath::join(c.dir, fmt::sprintf("%02x", i))
            c.trim_subdir(subdir, cutoff)
            i += 1
        }
    }
    return nil
}

// DiskCache.trim_subdir trims a single cache subdirectory.
function (c: &DiskCache).trim_subdir(subdir: string, cutoff: time::Time) {
    let (mutable f, err) = os::open(subdir)
    if err != nil {
        return
    }
    let (names, _) = f.readdirnames(-1)
    f.close()
    for name in names {
        if not strings::has_suffix(name, "-a") and not strings::has_suffix(name, "-d") {
            continue
        }
        let entry = filepath::join(subdir, name)
        let (info, err) = os::stat(entry)
        if err == nil and info.mod_time().before(cutoff) {
            if info.is_dir() {
                os::remove_all(entry)
                continue
            }
            os::remove(entry)
        }
    }
}

// DiskCache.put_index_entry adds an entry to the cache recording that executing the action
// with the given id produces an output with the given output id (hash) and size.
function (mutable c: &DiskCache).put_index_entry(id: ActionID, out: OutputID, size: int64, allow_verify: boolean) -> Error {
    let entry = fmt::sprintf("v1 %x %x %20d %20d\n", id, out, size, time::now().unix_nano())
    if verify and allow_verify {
        let (old, err) = c.get_inner(id)
        if err == nil and (old.output_id != out or old.size != size) {
            let msg = fmt::sprintf("go: internal cache error: cache verify failed: id=%x changed:<<<\n%s\n>>>\nold: %x %d\nnew: %x %d", id, reverse_hash(id), out, size, old.output_id, old.size)
            panic(msg)
        }
    }
    let file = c.file_name(id, "a")
    let mode = os::O_WRONLY | os::O_CREATE
    let (mutable f, mutable err) = os::open_file(file, mode, 0o666)
    if err != nil {
        return err
    }
    (_, err) = f.write_string(entry)
    if err == nil {
        err = f.truncate(entry.length() as int64)
    }
    {
        let close_err = f.close()
        if err == nil {
            err = close_err
        }
    }
    if err != nil {
        os::remove(file)
        return err
    }
    os::chtimes(file, c.now(), c.now())
    return nil
}

// NoVerifyReadSeeker is an io.ReadSeeker wrapper sentinel type
// that says that Cache.Put should skip the verify check
// (from GODEBUG=goverifycache=1).
struct NoVerifyReadSeeker {
    export read_seeker: io::ReadSeeker,
}

export function (self_recv: NoVerifyReadSeeker).read(p: [byte]) -> (integer, Error) {
    return self_recv.read_seeker.read(p)
}

export function (self_recv: NoVerifyReadSeeker).seek(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.read_seeker.seek(offset, whence)
}

// DiskCache.put stores the given output in the cache as the output for the action ID.
// It may read file twice. The content of file must not change between the two passes.
export function (mutable c: &DiskCache).put(id: ActionID, mutable file: io::ReadSeeker) -> (OutputID, int64, Error) {
    let (wrapper, is_no_verify) = try_as<NoVerifyReadSeeker>(file)
    if is_no_verify {
        file = wrapper.read_seeker
    }
    return c.put_inner(id, "", file, not is_no_verify)
}

// DiskCache.put_executable is used to store the output as the output for the action ID into a
// file with the given base name, with the executable mode bit set.
// It may read file twice. The content of file must not change between the two passes.
export function (mutable c: &DiskCache).put_executable(id: ActionID, name: string, mutable file: io::ReadSeeker) -> (OutputID, int64, Error) {
    if name == "" {
        panic("PutExecutable called without a name")
    }
    let (wrapper, is_no_verify) = try_as<NoVerifyReadSeeker>(file)
    if is_no_verify {
        file = wrapper.read_seeker
    }
    return c.put_inner(id, name, file, not is_no_verify)
}

// put_no_verify is like Put but disables the verify check
// when GODEBUG=goverifycache=1 is set.
// It is meant for data that is OK to cache but that we expect to vary slightly from run to run,
// like test output containing times and the like.
export function put_no_verify(c: Cache, id: ActionID, file: io::ReadSeeker) -> (OutputID, int64, Error) {
    return c.put(id, NoVerifyReadSeeker { read_seeker: file })
}

function (mutable c: &DiskCache).put_inner(id: ActionID, executable_name: string, file: io::ReadSeeker, allow_verify: boolean) -> (OutputID, int64, Error) {
    let h = sha256::new()
    {
        let (_, err) = file.seek(0, 0)
        if err != nil {
            return (OutputID::zero(), 0, err)
        }
    }
    let (size, err) = io::copy(h, file)
    if err != nil {
        return (OutputID::zero(), 0, err)
    }
    let out: OutputID = OutputID::zero()
    h.sum(out[..<0])
    let mutable file_mode = 0o666 as fs::FileMode
    if executable_name != "" {
        file_mode = 0o777
    }
    {
        let err = c.copy_file(file, executable_name, out, size, file_mode)
        if err != nil {
            return (out, size, err)
        }
    }
    return (out, size, c.put_index_entry(id, out, size, allow_verify))
}

// put_bytes stores the given bytes in the cache as the output for the action ID.
export function put_bytes(c: Cache, id: ActionID, data: [byte]) -> Error {
    let (_, _, err) = c.put(id, bytes::new_reader(data))
    return err
}

// DiskCache.copy_file copies file into the cache, expecting it to have the given
// output ID and size, if that file is not present already.
function (mutable c: &DiskCache).copy_file(file: io::ReadSeeker, executable_name: string, out: OutputID, size: int64, perm: os::FileMode) -> Error {
    let mutable name = c.file_name(out, "d")
    let (mutable info, mutable err) = os::stat(name)
    if executable_name != "" {
        if err != nil {
            if not os::is_not_exist(err) {
                return err
            }
            {
                let err = os::mkdir(name, 0o777)
                if err != nil {
                    return err
                }
            }
            {
                (info, err) = os::stat(name)
                if err != nil {
                    return err
                }
            }
        }
        if not info.is_dir() {
            return errors::new("internal error: invalid binary cache entry: not a directory")
        }
        name = filepath::join(name, executable_name)
        (info, err) = os::stat(name)
    }
    if err == nil and info.size() == size {
        {
            let (mutable f, err) = os::open(name)
            if err == nil {
                let h = sha256::new()
                io::copy(h, f)
                f.close()
                let out2: OutputID = OutputID::zero()
                h.sum(out2[..<0])
                if out == out2 {
                    return nil
                }
            }
        }
    }
    let mutable mode = os::O_RDWR | os::O_CREATE
    if err == nil and info.size() > size {
        mode |= os::O_TRUNC
    }
    let mutable f: &os::File = nil
    (f, err) = os::open_file(name, mode, perm)
    if err != nil {
        if base::is_etxtbsy(err) {
            return nil
        }
        return err
    }
    defer f.close()
    if size == 0 {
        return nil
    }
    {
        let (_, err) = file.seek(0, 0)
        if err != nil {
            f.truncate(0)
            return err
        }
    }
    let h = sha256::new()
    let w = io::multi_writer(f, h)
    {
        let (_, err) = io::copy_n(w, file, size - 1)
        if err != nil {
            f.truncate(0)
            return err
        }
    }
    let buf = ([byte])::with_length(1)
    {
        let (_, err) = file.read(buf)
        if err != nil {
            f.truncate(0)
            return err
        }
    }
    h.write(buf)
    let sum = h.sum(nil)
    if not bytes::equal(sum, out[..]) {
        f.truncate(0)
        return fmt::errorf("file content changed underfoot")
    }
    {
        let (_, err) = f.write(buf)
        if err != nil {
            f.truncate(0)
            return err
        }
    }
    {
        let err = f.close()
        if err != nil {
            os::remove(name)
            return err
        }
    }
    os::chtimes(name, c.now(), c.now())
    return nil
}

// DiskCache.fuzz_dir returns a subdirectory within the cache for storing fuzzing data.
// The subdirectory may not exist.
// This directory is managed by the internal/fuzz package. Files in this
// directory aren't removed by the 'go clean -cache' command or by Trim.
// They may be removed with 'go clean -fuzzcache'.
// TODO(#48526): make Trim remove unused files from this directory.
export function (c: &DiskCache).fuzz_dir() -> string {
    return filepath::join(c.dir, "fuzz")
}
