// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// These examples demonstrate more intricate uses of the flag package.

// Translated from go1.27.5 src/flag/example_test.go
module flag_test

import errors
import flag
import fmt
import strings
import time

// Example 1: A single string flag called "species" with default value "gopher".
let species = flag::string("species", "gopher", "the species we are studying")

// Example 2: Two flags sharing a variable, so we can have a shorthand.
// The order of initialization is undefined, so make sure both use the
// same default value. They must be set up with an init function.
let mutable gopher_type: string = ""

function init() {
    const DEFAULT_GOPHER = "pocket"
    const USAGE = "the variety of gopher"
    flag::string_var(&gopher_type, "gopher_type", DEFAULT_GOPHER, USAGE)
    flag::string_var(&gopher_type, "g", DEFAULT_GOPHER, USAGE + " (shorthand)")
}

// Example 3: A user-defined flag type, a slice of durations.
type Interval = [time::Duration]

// Interval.string is the method to format the flag's value, part of the flag.Value interface.
// The String method's output will be used in diagnostics.
export function (i: &Interval).string() -> string {
    return fmt::sprint(*i)
}

// Interval.set is the method to set the flag value, part of the flag.Value interface.
// Set's argument is a string to be parsed to set the flag.
// It's a comma-separated list, so we split it.
export function (mutable i: &Interval).set(value: string) -> Error {
    if (*i).length() > 0 {
        return errors::new("interval flag already set")
    }
    for dt in strings::split(value, ",") {
        let (duration, err) = time::parse_duration(dt)
        if err != nil {
            return err
        }
        *i = (*i).appending(duration)
    }
    return nil
}

let mutable interval_flag: Interval = nil

function init() {
    flag::var(&interval_flag, "deltaT", "comma-separated list of intervals to use between events")
}

export function example() {
}
