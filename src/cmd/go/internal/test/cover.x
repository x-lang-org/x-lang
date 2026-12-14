// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/test/cover.go
module test

import cmd.go.internal.base
import cmd.go.internal.cfg
import fmt
import io
import os
import path.filepath
import sync

let mutable cover_merge = struct { f: &os::File, export mutex: sync::Mutex } {}

// init_cover_profile initializes the test coverage profile.
// It must be run before any calls to mergeCoverProfile or closeCoverProfile.
// Using this function clears the profile in case it existed from a previous run,
// or in case it doesn't exist and the test is going to fail to create it (or not run).
function init_cover_profile() {
    if test_cover_profile == "" or test_c {
        return
    }
    if not filepath::is_abs(test_cover_profile) {
        test_cover_profile = filepath::join(test_output_dir.get_abs(), test_cover_profile)
    }
    let (f, mutable err) = os::create(test_cover_profile)
    if err != nil {
        base::fatalf("%v", err)
    }
    (_, err) = fmt::fprintf(f, "mode: %s\n", cfg::build_cover_mode)
    if err != nil {
        base::fatalf("%v", err)
    }
    cover_merge.f = f
}

// merge_cover_profile merges file into the profile stored in testCoverProfile.
// Errors encountered are logged and cause a non-zero exit status.
function merge_cover_profile(file: string) {
    if cover_merge.f == nil {
        return
    }
    cover_merge.mutex.lock()
    defer cover_merge.mutex.unlock()
    let expect = fmt::sprintf("mode: %s\n", cfg::build_cover_mode)
    let buf = ([byte])::with_length(expect.length())
    let (mutable r, mutable err) = os::open(file)
    if err != nil {
        return
    }
    defer r.close()
    let mutable n: integer = 0
    (n, err) = io::read_full(r, buf)
    if n == 0 {
        return
    }
    if err != nil or buf as string != expect {
        base::errorf("test wrote malformed coverage profile %s: header %q, expected %q: %v", file, buf as string, expect, err)
        return
    }
    (_, err) = io::copy(cover_merge.f, r)
    if err != nil {
        base::errorf("saving coverage profile: %v", err)
        return
    }
}

function close_cover_profile() {
    if cover_merge.f == nil {
        return
    }
    {
        let err = cover_merge.f.close()
        if err != nil {
            base::errorf("closing coverage profile: %v", err)
        }
    }
}
