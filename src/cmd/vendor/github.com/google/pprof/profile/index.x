// Copyright 2016 Google Inc. All Rights Reserved.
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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/profile/index.go
module profile

import fmt
import strconv
import strings

// Profile.sample_index_by_name returns the appropriate index for a value of sample index.
// If numeric, it returns the number, otherwise it looks up the text in the
// profile sample types.
export function (p: &Profile).sample_index_by_name(sample_index: string) -> (integer, Error) {
    if sample_index == "" {
        {
            let dst = p.default_sample_type
            if dst != "" {
                for (i, t) in sample_types(p) {
                    if t == dst {
                        return (i, nil)
                    }
                }
            }
        }
        return (p.sample_type.length() - 1, nil)
    }
    {
        let (i, err) = strconv::atoi(sample_index)
        if err == nil {
            if i < 0 or i >= p.sample_type.length() {
                return (0, fmt::errorf("sample_index %s is outside the range [0..%d]", sample_index, p.sample_type.length() - 1))
            }
            return (i, nil)
        }
    }
    let no_inuse = strings::trim_prefix(sample_index, "inuse_")
    for (i, t) in p.sample_type {
        if t.type == sample_index or t.type == no_inuse {
            return (i, nil)
        }
    }
    return (0, fmt::errorf("sample_index %q must be one of: %v", sample_index, sample_types(p)))
}

function sample_types(p: &Profile) -> [string] {
    let mutable types = ([string])::with_length(p.sample_type.length())
    for (i, t) in p.sample_type {
        types[i] = t.type
    }
    return types
}
