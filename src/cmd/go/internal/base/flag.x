// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/base/flag.go
module base

import flag
import fmt
import cmd.go.internal.cfg
import cmd.go.internal.fsys
import cmd.internal.quoted

// A StringsFlag is a command-line flag that interprets its argument
// as a space-separated list of possibly-quoted strings.
export type StringsFlag = [string]

export function (mutable v: &StringsFlag).set(s: string) -> Error {
    let mutable err: Error = nil
    (*v, err) = quoted::split(s)
    if *v == nil {
        *v = nil as [string]
    }
    return err
}

export function (v: &StringsFlag).string() -> string {
    return "<StringsFlag>"
}

// ExplicitStringFlag is like a regular string flag, but it also tracks whether
// the string was set explicitly to a non-empty value.
struct ExplicitStringFlag {
    value: &string,
    explicit: &boolean,
}

export function (f: ExplicitStringFlag).string() -> string {
    if f.value == nil {
        return ""
    }
    return *f.value
}

export function (mutable f: ExplicitStringFlag).set(v: string) -> Error {
    *f.value = v
    if v != "" {
        *f.explicit = true
    }
    return nil
}

// add_build_flags_nx adds the -n and -x build flags to the flag set.
export function add_build_flags_nx(mutable flags: &flag::FlagSet) {
    flags.bool_var(&cfg::build_n, "n", false, "")
    flags.bool_var(&cfg::build_x, "x", false, "")
}

// add_chdir_flag adds the -C flag to the flag set.
export function add_chdir_flag(mutable flags: &flag::FlagSet) {
    flags.func("C", "AddChdirFlag", chdir_flag)
}

// add_mod_flag adds the -mod build flag to the flag set.
export function add_mod_flag(mutable flags: &flag::FlagSet) {
    flags.var(ExplicitStringFlag { value: &cfg::build_mod, explicit: &cfg::build_mod_explicit }, "mod", "")
}

// add_mod_common_flags adds the module-related flags common to build commands
// and 'go mod' subcommands.
export function add_mod_common_flags(mutable flags: &flag::FlagSet) {
    flags.bool_var(&cfg::mod_cache_rw, "modcacherw", false, "")
    flags.string_var(&cfg::mod_file, "modfile", "", "")
    flags.string_var(&fsys::overlay_file, "overlay", "", "")
}

export function chdir_flag(s: string) -> Error {
    return fmt::errorf("-C flag must be first flag on command line")
}
