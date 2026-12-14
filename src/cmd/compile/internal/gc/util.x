// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/gc/util.go
module gc

import net.url
import os
import path.filepath
import runtime
import runtime.pprof
import runtime.trace as tracepkg
import strings
import cmd.compile.internal.base

function profile_name(mutable fn: string, suffix: string) -> string {
    if strings::has_suffix(fn, os::PATH_SEPARATOR as string) {
        let err = os::mkdir_all(fn, 0o755)
        if err != nil {
            base::fatalf("%v", err)
        }
    }
    {
        let (fi, stat_err) = os::stat(fn)
        if stat_err == nil and fi.is_dir() {
            fn = filepath::join(fn, url::path_escape(base::ctxt.pkgpath) + suffix)
        }
    }
    return fn
}

function start_profile() {
    if base::flag.cpu_profile != "" {
        let fn = profile_name(base::flag.cpu_profile, ".cpuprof")
        let (mutable f, mutable err) = os::create(fn)
        if err != nil {
            base::fatalf("%v", err)
        }
        {
            let err = pprof::start_cpu_profile(f)
            if err != nil {
                base::fatalf("%v", err)
            }
        }
        base::at_exit(function() {
            pprof::stop_cpu_profile()
            {
                err = f.close()
                if err != nil {
                    base::fatalf("error closing cpu profile: %v", err)
                }
            }
        })
    }
    if base::flag.mem_profile != "" {
        if base::flag.mem_profile_rate != 0 {
            runtime::mem_profile_rate = base::flag.mem_profile_rate
        }
        const GZIP_FORMAT = 0
        const TEXT_FORMAT = 1
        let mutable format = TEXT_FORMAT
        let mutable fn = base::flag.mem_profile
        if strings::has_suffix(fn, os::PATH_SEPARATOR as string) {
            let err = os::mkdir_all(fn, 0o755)
            if err != nil {
                base::fatalf("%v", err)
            }
        }
        {
            let (fi, stat_err) = os::stat(fn)
            if stat_err == nil and fi.is_dir() {
                fn = filepath::join(fn, url::path_escape(base::ctxt.pkgpath) + ".memprof")
                format = GZIP_FORMAT
            }
        }
        let (mutable f, mutable err) = os::create(fn)
        if err != nil {
            base::fatalf("%v", err)
        }
        base::at_exit(function() {
            runtime::gc()
            {
                let err = pprof::lookup("heap").write_to(f, format)
                if err != nil {
                    base::fatalf("%v", err)
                }
            }
            {
                err = f.close()
                if err != nil {
                    base::fatalf("error closing memory profile: %v", err)
                }
            }
        })
    } else {
        runtime::mem_profile_rate = 0
    }
    if base::flag.block_profile != "" {
        let (mutable f, err) = os::create(profile_name(base::flag.block_profile, ".blockprof"))
        if err != nil {
            base::fatalf("%v", err)
        }
        runtime::set_block_profile_rate(1)
        base::at_exit(function() {
            pprof::lookup("block").write_to(f, 0)
            f.close()
        })
    }
    if base::flag.mutex_profile != "" {
        let (mutable f, err) = os::create(profile_name(base::flag.mutex_profile, ".mutexprof"))
        if err != nil {
            base::fatalf("%v", err)
        }
        runtime::set_mutex_profile_fraction(1)
        base::at_exit(function() {
            pprof::lookup("mutex").write_to(f, 0)
            f.close()
        })
    }
    if base::flag.trace_profile != "" {
        let (mutable f, mutable err) = os::create(profile_name(base::flag.trace_profile, ".trace"))
        if err != nil {
            base::fatalf("%v", err)
        }
        {
            let err = tracepkg::start(f)
            if err != nil {
                base::fatalf("%v", err)
            }
        }
        base::at_exit(function() {
            tracepkg::stop()
            {
                err = f.close()
                if err != nil {
                    base::fatalf("error closing trace profile: %v", err)
                }
            }
        })
    }
}
