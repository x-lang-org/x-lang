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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/tempfile.go
module driver

import fmt
import os
import path.filepath
import sync

// new_temp_file returns a new output file in dir with the provided prefix and suffix.
function new_temp_file(dir: string, prefix: string, suffix: string) -> (&os::File, Error) {
    {
        let mutable index = 1
        while index < 10000 {
            {
                let (f, err) = os::open_file(filepath::join(dir, fmt::sprintf("%s%03d%s", prefix, index, suffix)), os::O_RDWR | os::O_CREATE | os::O_EXCL, 0o666)
                when {
                    err == nil => {
                        return (f, nil)
                    }
                    not os::is_exist(err) => {
                        return (nil, err)
                    }
                }
            }
            index += 1
        }
    }
    return (nil, fmt::errorf("could not create file of the form %s%03d%s", prefix, 1, suffix))
}

let mutable temp_files: [string] = nil

let mutable temp_files_mu = sync::Mutex {}

// defer_delete_temp_file marks a file to be deleted by next call to Cleanup()
function defer_delete_temp_file(path: string) {
    temp_files_mu.lock()
    temp_files = temp_files.appending(path)
    temp_files_mu.unlock()
}

// cleanup_temp_files removes any temporary files selected for deferred cleaning.
function cleanup_temp_files() -> Error {
    temp_files_mu.lock()
    defer temp_files_mu.unlock()
    let mutable last_err: Error = nil
    for f in temp_files {
        {
            let err = os::remove(f)
            if err != nil {
                last_err = err
            }
        }
    }
    temp_files = nil
    return last_err
}
