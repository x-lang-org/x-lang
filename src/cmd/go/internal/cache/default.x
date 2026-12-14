// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/cache/default.go
module cache

import fmt
import os
import path.filepath
import sync
import cmd.go.internal.base
import cmd.go.internal.cfg

// default returns the default cache to use.
// It never returns nil.
export function default() -> Cache {
    return init_default_cache_once()
}

let init_default_cache_once = sync::once_value(init_default_cache)

// CACHE_README is a message stored in a README in the cache directory.
// Because the cache lives outside the normal Go trees, we leave the
// README as a courtesy to explain where it came from.
const CACHE_README = "This directory holds cached build artifacts from the Go build system.\nRun \"go clean -cache\" if the directory is getting too large.\nRun \"go clean -fuzzcache\" to delete the fuzz cache.\nSee go.dev to learn more about Go.\n"

// init_default_cache does the work of finding the default cache
// the first time Default is called.
function init_default_cache() -> Cache {
    let (dir, _, mutable err) = default_dir()
    if err != nil {
        base::fatalf("build cache is required, but could not be located: %v", err)
    }
    if dir == "off" {
        base::fatalf("build cache is disabled by GOCACHE=off, but required as of Go 1.12")
    }
    {
        let err = os::mkdir_all(dir, 0o777)
        if err != nil {
            base::fatalf("failed to initialize build cache at %s: %s\n", dir, err)
        }
    }
    {
        let (_, err) = os::stat(filepath::join(dir, "README"))
        if err != nil {
            os::write_file(filepath::join(dir, "README"), CACHE_README as [byte], 0o666)
        }
    }
    let mutable disk_cache: &DiskCache = nil
    (disk_cache, err) = open(dir)
    if err != nil {
        base::fatalf("failed to initialize build cache at %s: %s\n", dir, err)
    }
    if cfg::gocacheprog != "" {
        return start_cache_prog(cfg::gocacheprog, disk_cache)
    }
    return disk_cache
}

let mutable default_dir_once = sync::Once {}

let mutable default_dir_inner: string = ""

let mutable default_dir_changed: boolean = false

let mutable default_dir_err: Error = nil

// default_dir returns the effective GOCACHE setting.
// It returns "off" if the cache is disabled,
// and reports whether the effective value differs from GOCACHE.
export function default_dir() -> (string, boolean, Error) {
    default_dir_once.do(function() {
        let (dir, err) = os::user_cache_dir()
        if err != nil {
            default_dir_inner = "off"
            default_dir_err = fmt::errorf("GOCACHE is not defined and %v", err)
        } else {
            default_dir_inner = filepath::join(dir, "go-build")
        }
        let new_dir = cfg::getenv("GOCACHE")
        if new_dir != "" {
            default_dir_err = nil
            default_dir_changed = new_dir != default_dir_inner
            default_dir_inner = new_dir
            if filepath::is_abs(default_dir_inner) or default_dir_inner == "off" {
                return
            }
            default_dir_inner = "off"
            default_dir_err = fmt::errorf("GOCACHE is not an absolute path")
            return
        }
    })
    return (default_dir_inner, default_dir_changed, default_dir_err)
}
