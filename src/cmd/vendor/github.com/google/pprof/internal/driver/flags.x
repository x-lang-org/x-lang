//  Copyright 2018 Google Inc. All Rights Reserved.
//
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/flags.go
module driver

import flag
import strings

// GoFlags implements the plugin.FlagSet interface.
export struct GoFlags {
    export usage_msgs: [string],
}

// GoFlags.bool implements the plugin.FlagSet interface.
export function (&GoFlags).bool(o: string, d: boolean, c: string) -> &boolean {
    return flag::bool_val(o, d, c)
}

// GoFlags.int implements the plugin.FlagSet interface.
export function (&GoFlags).int(o: string, d: integer, c: string) -> &integer {
    return flag::int_val(o, d, c)
}

// GoFlags.float64 implements the plugin.FlagSet interface.
export function (&GoFlags).float64(o: string, d: float, c: string) -> &float {
    return flag::float64_val(o, d, c)
}

// GoFlags.string implements the plugin.FlagSet interface.
export function (&GoFlags).string(o: string, d: string, c: string) -> &string {
    return flag::string_val(o, d, c)
}

// GoFlags.string_list implements the plugin.FlagSet interface.
export function (&GoFlags).string_list(o: string, d: string, c: string) -> &[&string] {
    return &[flag::string_val(o, d, c)]
}

// GoFlags.extra_usage implements the plugin.FlagSet interface.
export function (f: &GoFlags).extra_usage() -> string {
    return strings::join(f.usage_msgs, "\n")
}

// GoFlags.add_extra_usage implements the plugin.FlagSet interface.
export function (mutable f: &GoFlags).add_extra_usage(eu: string) {
    f.usage_msgs = f.usage_msgs.appending(eu)
}

// GoFlags.parse implements the plugin.FlagSet interface.
export function (&GoFlags).parse(usage: () -> unit) -> [string] {
    flag::usage = usage
    flag::parse()
    let args = flag::args()
    if args.length() == 0 {
        usage()
    }
    return args
}
