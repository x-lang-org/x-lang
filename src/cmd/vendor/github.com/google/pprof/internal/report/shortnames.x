// Copyright 2022 Google Inc. All Rights Reserved.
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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/report/shortnames.go
module report

import path.filepath
import regexp
import "github.com/google/pprof/internal/graph"

let sep_re = regexp::must_compile("::|\\.")

let file_sep_re = regexp::must_compile("/")

// file_name_suffixes returns a non-empty sequence of shortened file names
// (in decreasing preference) that can be used to represent name.
function file_name_suffixes(name: string) -> [string] {
    if name == "" {
        return [""]
    }
    return all_suffixes(filepath::to_slash(filepath::clean(name)), file_sep_re)
}

// short_name_list returns a non-empty sequence of shortened names
// (in decreasing preference) that can be used to represent name.
function short_name_list(mutable name: string) -> [string] {
    name = graph::shorten_function_name(name)
    return all_suffixes(name, sep_re)
}

// all_suffixes returns a list of suffixes (in order of decreasing length)
// found by splitting at re.
function all_suffixes(name: string, mutable re: &regexp::Regexp) -> [string] {
    let seps = re.find_all_string_index(name, -1)
    let mutable result = ([string])::with_capacity(seps.length() + 1)
    result = result.appending(name)
    for sep in seps {
        if sep[1] < name.length() {
            result = result.appending(name[sep[1]..])
        }
    }
    return result
}
