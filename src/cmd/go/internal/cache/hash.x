// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/cache/hash.go
module cache

import bytes
import crypto.sha256
import fmt
import hash
import io
import os
import runtime
import strings
import sync

let mutable debug_hash = false

// HASH_SIZE is the number of bytes in a hash.
export const HASH_SIZE = 32

// A Hash provides access to the canonical hash function used to index the cache.
// The current implementation uses salted SHA256, but clients must not assume this.
export struct Hash {
    h: hash::Hash,
    name: string,
    buf: &bytes::Buffer,
}

// hash_salt is a salt string added to the beginning of every hash
// created by NewHash. Using the Go version makes sure that different
// versions of the go command (or even different Git commits during
// work on the development branch) do not address the same cache
// entries, so that a bug in one version does not affect the execution
// of other versions. This salt will result in additional ActionID files
// in the cache, but not additional copies of the large output files,
// which are still addressed by unsalted SHA256.
// We strip any GOEXPERIMENTs the go tool was built with from this
// version string on the assumption that they shouldn't affect go tool
// execution. This allows bootstrapping to converge faster: dist builds
// go_bootstrap without any experiments, so by stripping experiments
// go_bootstrap and the final go binary will use the same salt.
let hash_salt = strip_experiment(runtime::version()) as [byte]

// strip_experiment strips any GOEXPERIMENT configuration from the Go
// version string.
function strip_experiment(version: string) -> string {
    {
        let i = strings::index(version, " X:")
        if i >= 0 {
            return version[..<i]
        }
    }
    {
        let i = strings::index(version, "-X:")
        if i >= 0 {
            return version[..<i]
        }
    }
    return version
}

// subkey returns an action ID corresponding to mixing a parent
// action ID with a string description of the subkey.
export function subkey(parent: ActionID, desc: string) -> ActionID {
    let h = sha256::new()
    h.write("subkey:" as [byte])
    h.write(parent[..])
    h.write(desc as [byte])
    let out: ActionID = ActionID::zero()
    h.sum(out[..<0])
    if debug_hash {
        fmt::fprintf(os::stderr, "HASH subkey %x %q = %x\n", parent, desc, out)
    }
    if verify {
        hash_debug.mutex.lock()
        hash_debug.m[out] = fmt::sprintf("subkey %x %q", parent, desc)
        hash_debug.mutex.unlock()
    }
    return out
}

// new_hash returns a new Hash.
// The caller is expected to Write data to it and then call Sum.
export function new_hash(name: string) -> &Hash {
    let mutable h = &Hash { h: sha256::new(), name: name }
    if debug_hash {
        fmt::fprintf(os::stderr, "HASH[%s]\n", h.name)
    }
    h.write(hash_salt)
    if verify {
        h.buf = &bytes::Buffer {}
    }
    return h
}

// Hash.write writes data to the running hash.
export function (mutable h: &Hash).write(b: [byte]) -> (integer, Error) {
    if debug_hash {
        fmt::fprintf(os::stderr, "HASH[%s]: %q\n", h.name, b)
    }
    if h.buf != nil {
        h.buf.write(b)
    }
    return h.h.write(b)
}

// Hash.sum returns the hash of the data written previously.
export function (mutable h: &Hash).sum() -> [byte; HASH_SIZE] {
    let out: [byte; HASH_SIZE] = ([byte; 32])::zero()
    h.h.sum(out[..<0])
    if debug_hash {
        fmt::fprintf(os::stderr, "HASH[%s]: %x\n", h.name, out)
    }
    if h.buf != nil {
        hash_debug.mutex.lock()
        if hash_debug.m == nil {
            hash_debug.m = ({[byte; HASH_SIZE]: string})::new()
        }
        hash_debug.m[out] = h.buf.string()
        hash_debug.mutex.unlock()
    }
    return out
}

// In GODEBUG=gocacheverify=1 mode,
// hashDebug holds the input to every computed hash ID,
// so that we can work backward from the ID involved in a
// cache entry mismatch to a description of what should be there.
let mutable hash_debug: struct { export mutex: sync::Mutex, m: {[byte; HASH_SIZE]: string} }

// reverse_hash returns the input used to compute the hash id.
function reverse_hash(id: [byte; HASH_SIZE]) -> string {
    hash_debug.mutex.lock()
    let s = hash_debug.m[id]
    hash_debug.mutex.unlock()
    return s
}

let mutable hash_file_cache: struct { export mutex: sync::Mutex, m: {string: [byte; HASH_SIZE]} }

// file_hash returns the hash of the named file.
// It caches repeated lookups for a given file,
// and the cache entry for a file can be initialized
// using SetFileHash.
// The hash used by FileHash is not the same as
// the hash used by NewHash.
export function file_hash(file: string) -> ([byte; HASH_SIZE], Error) {
    hash_file_cache.mutex.lock()
    let (out, ok) = hash_file_cache.m[file]
    hash_file_cache.mutex.unlock()
    if ok {
        return (out, nil)
    }
    let h = sha256::new()
    let (mutable f, mutable err) = os::open(file)
    if err != nil {
        if debug_hash {
            fmt::fprintf(os::stderr, "HASH %s: %v\n", file, err)
        }
        return (([byte; HASH_SIZE])::zero(), err)
    }
    (_, err) = io::copy(h, f)
    f.close()
    if err != nil {
        if debug_hash {
            fmt::fprintf(os::stderr, "HASH %s: %v\n", file, err)
        }
        return (([byte; HASH_SIZE])::zero(), err)
    }
    h.sum(out[..<0])
    if debug_hash {
        fmt::fprintf(os::stderr, "HASH %s: %x\n", file, out)
    }
    set_file_hash(file, out)
    return (out, nil)
}

// set_file_hash sets the hash returned by FileHash for file.
export function set_file_hash(file: string, sum: [byte; HASH_SIZE]) {
    hash_file_cache.mutex.lock()
    if hash_file_cache.m == nil {
        hash_file_cache.m = ({string: [byte; HASH_SIZE]})::new()
    }
    hash_file_cache.m[file] = sum
    hash_file_cache.mutex.unlock()
}
