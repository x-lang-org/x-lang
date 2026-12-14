// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cmdflag handles flag processing common to several go tools.

// Translated from go1.27.5 src/cmd/go/internal/cmdflag/flag.go
module cmdflag

import errors
import flag
import fmt
import strings

// err_flag_terminator indicates the distinguished token "--", which causes the
// flag package to treat all subsequent arguments as non-flags.
export let err_flag_terminator = errors::new("flag terminator")

// A FlagNotDefinedError indicates a flag-like argument that does not correspond
// to any registered flag in a FlagSet.
export struct FlagNotDefinedError {
    export raw_arg: string,
    export name: string,
    export has_value: boolean,
    export value: string,
}

export function (e: FlagNotDefinedError).error() -> string {
    return fmt::sprintf("flag provided but not defined: -%s", e.name)
}

// A NonFlagError indicates an argument that is not a syntactically-valid flag.
export struct NonFlagError {
    export raw_arg: string,
}

export function (e: NonFlagError).error() -> string {
    return fmt::sprintf("not a flag: %q", e.raw_arg)
}

// parse_one sees if args[0] is present in the given flag set and if so,
// sets its value and returns the flag along with the remaining (unused) arguments.
// ParseOne always returns either a non-nil Flag or a non-nil error,
// and always consumes at least one argument (even on error).
// Unlike (*flag.FlagSet).Parse, ParseOne does not log its own errors.
export function parse_one(mutable fs: &flag::FlagSet, mutable args: [string]) -> (&flag::Flag, [string], Error) {
    let mutable f: &flag::Flag = nil
    let mutable raw: string = ""
    (raw, args) = (args[0], args[1..])
    let mutable arg = raw
    if strings::has_prefix(arg, "--") {
        if arg == "--" {
            return (nil, args, err_flag_terminator)
        }
        arg = arg[1..]
    }
    when arg is {
        "-?" | "-h" | "-help" => {
            return (nil, args, flag::err_help)
        }
    }
    if arg.length() < 2 or arg[0] != '-' or arg[1] == '-' or arg[1] == '=' {
        return (nil, args, NonFlagError { raw_arg: raw })
    }
    let (name, mutable value, mutable has_value) = strings::cut(arg[1..], "=")
    f = fs.lookup(name)
    if f == nil {
        return (nil, args, FlagNotDefinedError { raw_arg: raw, name: name, has_value: has_value, value: value })
    }
    let failf = function(format: string, a: [any]...) -> (&flag::Flag, [string], Error) {
        return (f, args, fmt::errorf(format, a...))
    }
    {
        let (fv, ok) = try_as<BoolFlag>(f.value)
        if ok and fv.is_bool_flag() {
            if has_value {
                {
                    let err = fs.set(name, value)
                    if err != nil {
                        return failf("invalid boolean value %q for -%s: %v", value, name, err)
                    }
                }
            } else {
                {
                    let err = fs.set(name, "true")
                    if err != nil {
                        return failf("invalid boolean flag %s: %v", name, err)
                    }
                }
            }
        } else {
            if not has_value and args.length() > 0 {
                has_value = true
                (value, args) = (args[0], args[1..])
            }
            if not has_value {
                return failf("flag needs an argument: -%s", name)
            }
            {
                let err = fs.set(name, value)
                if err != nil {
                    return failf("invalid value %q for flag -%s: %v", value, name, err)
                }
            }
        }
    }
    return (f, args, nil)
}

interface BoolFlag {
    function is_bool_flag() -> boolean
}
