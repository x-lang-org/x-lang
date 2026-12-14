// Copyright 2014 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
// Implements methods to remove frames from profiles.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/profile/prune.go
module profile

import fmt
import regexp
import slices
import strings

let reserved_names = ["(anonymous namespace)", "operator()"]

let mutable bracket_rx = function() -> &regexp::Regexp {
    let mutable quoted_names: [string] = nil
    for name in reserved_names.appending("(") {
        quoted_names = quoted_names.appending(regexp::quote_meta(name))
    }
    return regexp::must_compile(strings::join(quoted_names, "|"))
}()

// simplify_func does some primitive simplification of function names.
function simplify_func(f: string) -> string {
    let mutable func_name = strings::trim_prefix(f, ".")
    for ind in bracket_rx.find_all_string_submatch_index(func_name, -1) {
        let found_reserved = slices::contains(reserved_names, func_name[ind[0]..<ind[1]])
        if not found_reserved {
            func_name = func_name[..<ind[0]]
            break
        }
    }
    return func_name
}

// Profile.prune removes all nodes beneath a node matching dropRx, and not
// matching keepRx. If the root node of a Sample matches, the sample
// will have an empty stack.
export function (p: &Profile).prune(mutable drop_rx: &regexp::Regexp, mutable keep_rx: &regexp::Regexp) {
    let mutable prune = ({uint64: boolean})::new()
    let mutable prune_beneath = ({uint64: boolean})::new()
    let mutable prune_cache = ({string: boolean})::new()
    let prune_from_here = function(s: string) -> boolean {
        {
            let (r, ok) = prune_cache[s]
            if ok {
                return r
            }
        }
        let func_name = simplify_func(s)
        if drop_rx.match_string(func_name) {
            if keep_rx == nil or not keep_rx.match_string(func_name) {
                prune_cache[s] = true
                return true
            }
        }
        prune_cache[s] = false
        return false
    }
    for loc in p.location {
        let mutable i: integer = 0
        {
            i = loc.line.length() - 1
            while i >= 0 {
                {
                    let fn = loc.line[i].function
                    if fn != nil and fn.name != "" {
                        if prune_from_here(fn.name) {
                            break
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

// Profile.prune_from removes all nodes beneath the lowest node matching dropRx, not including itself.
// Please see the example below to understand this method as well as
// the difference from Prune method.
// A sample contains Location of [A,B,C,B,D] where D is the top frame and there's no inline.
// PruneFrom(A) returns [A,B,C,B,D] because there's no node beneath A.
// Prune(A, nil) returns [B,C,B,D] by removing A itself.
// PruneFrom(B) returns [B,C,B,D] by removing all nodes beneath the first B when scanning from the bottom.
// Prune(B, nil) returns [D] because a matching node is found by scanning from the root.
export function (p: &Profile).prune_from(mutable drop_rx: &regexp::Regexp) {
    let mutable prune_beneath = ({uint64: boolean})::new()
    for loc in p.location {
        {
            let mutable i = 0
            while i < loc.line.length() {
                {
                    let fn = loc.line[i].function
                    if fn != nil and fn.name != "" {
                        let func_name = simplify_func(fn.name)
                        if drop_rx.match_string(func_name) {
                            prune_beneath[loc.id] = true
                            loc.line = loc.line[i..]
                            break
                        }
                    }
                }
                i += 1
            }
        }
    }
    for sample in p.sample {
        for (i, loc) in sample.location {
            if prune_beneath[loc.id] {
                sample.location = sample.location[i..]
                break
            }
        }
    }
}
