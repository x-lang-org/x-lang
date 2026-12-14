// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Implements methods to remove frames from profiles.

// Translated from go1.27.5 src/internal/profile/prune.go
module profile

import fmt
import regexp

// Profile.prune removes all nodes beneath a node matching dropRx, and not
// matching keepRx. If the root node of a Sample matches, the sample
// will have an empty stack.
export function (p: &Profile).prune(mutable drop_rx: &regexp::Regexp, mutable keep_rx: &regexp::Regexp) {
    let mutable prune = ({uint64: boolean})::new()
    let mutable prune_beneath = ({uint64: boolean})::new()
    for loc in p.location {
        let mutable i: integer = 0
        {
            i = loc.line.length() - 1
            while i >= 0 {
                {
                    let fn = loc.line[i].function
                    if fn != nil and fn.name != "" {
                        let mutable func_name = fn.name
                        if func_name[0] == '.' {
                            func_name = func_name[1..]
                        }
                        if drop_rx.match_string(func_name) {
                            if keep_rx == nil or not keep_rx.match_string(func_name) {
                                break
                            }
                        }
                    }
                }
                i -= 1
            }
        }
        if i >= 0 {
            prune_beneath[loc.id] = true
            if i == loc.line.length() - 1 {
                prune[loc.id] = true
            } else {
                loc.line = loc.line[i + 1..]
            }
        }
    }
    for sample in p.sample {
        let mutable found_user = false
        {
            let mutable i = sample.location.length() - 1
            while i >= 0 {
                let id = sample.location[i].id
                if not prune[id] and not prune_beneath[id] {
                    found_user = true
                    i -= 1
                    continue
                }
                if not found_user {
                    i -= 1
                    continue
                }
                if prune[id] {
                    sample.location = sample.location[i + 1..]
                    break
                }
                if prune_beneath[id] {
                    sample.location = sample.location[i..]
                    break
                }
                i -= 1
            }
        }
    }
}

// Profile.remove_uninteresting prunes and elides profiles using built-in
// tables of uninteresting function names.
export function (mutable p: &Profile).remove_uninteresting() -> Error {
    let mutable keep: &regexp::Regexp = nil
    let mutable drop: &regexp::Regexp = nil
    let mutable err: Error = nil
    if p.drop_frames != "" {
        {
            (drop, err) = regexp::compile("^(" + p.drop_frames + ")$")
            if err != nil {
                return fmt::errorf("failed to compile regexp %s: %v", p.drop_frames, err)
            }
        }
        if p.keep_frames != "" {
            {
                (keep, err) = regexp::compile("^(" + p.keep_frames + ")$")
                if err != nil {
                    return fmt::errorf("failed to compile regexp %s: %v", p.keep_frames, err)
                }
            }
        }
        p.prune(drop, keep)
    }
    return nil
}
