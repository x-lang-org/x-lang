// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package analysisflags defines helpers for processing flags (-help,
// -json, -fix, -diff, etc) common to unitchecker and
// {single,multi}checker. It is not intended for broader use.

// X 0.0.3 — src/cmd/vendor/golang.org/x/tools/go/analysis/internal/analysisflags/flags.x
module analysisflags

import crypto.sha256
import encoding.gob
import encoding.json as json_pkg
import flag
import fmt
import io
import log
import os
import strconv
import "golang.org/x/tools/go/analysis"

export let mutable json = false

export let mutable context = -1

export let mutable fix: boolean

export let mutable diff: boolean

// parse creates a flag for each of the analyzer's flags,
// including (in multi mode) a flag named after the analyzer,
// parses the flags, then filters and returns the list of
// analyzers enabled by flags.
// The result is intended to be passed to unitchecker.Run or checker.Run.
// Use in unitchecker.Run will gob.Register all fact types for the returned
// graph of analyzers but of course not the ones only reachable from
// dropped analyzers. To avoid inconsistency about which gob types are
// registered from run to run, Parse itself gob.Registers all the facts
// only reachable from dropped analyzers.
// This is not a particularly elegant API, but this is an internal package.
export function parse(mutable analyzers: [&analysis::Analyzer], multi: boolean) -> [&analysis::Analyzer] {
    let mutable enabled = ({&analysis::Analyzer: &TriState})::new()
    for a in analyzers {
        let mutable prefix: string = ""
        if multi {
            prefix = a.name + "."
            let enable = &TriState::zero()
            let enable_usage = fmt::sprintf("enable %q analysis", a.name)
            flag::var(enable, a.name, enable_usage)
            enabled[a] = enable
        }
        a.flags.visit_all(function(f: &flag::Flag) {
            if not multi and flag::lookup(f.name) != nil {
                log::printf("%s flag -%s would conflict with driver; skipping", a.name, f.name)
                return
            }
            let name = prefix + f.name
            flag::var(f.value, name, f.usage)
        })
    }
    let printflags = flag::bool_val("flags", false, "print analyzer flags in JSON")
    add_version_flag()
    flag::bool_var(&json, "json", json, "emit JSON output")
    flag::int_var(&context, "c", context, "display offending line with this many lines of context")
    flag::bool_var(&fix, "fix", false, "apply all suggested fixes")
    flag::bool_var(&diff, "diff", false, "with -fix, don't update the files, but print a unified diff")
    _ = flag::bool_val("source", false, "no effect (deprecated)")
    _ = flag::bool_val("v", false, "no effect (deprecated)")
    _ = flag::bool_val("all", false, "no effect (deprecated)")
    _ = flag::string_val("tags", "", "no effect (deprecated)")
    for (old, new) in vet_legacy_flags {
        let new_flag = flag::lookup(new)
        if new_flag != nil and flag::lookup(old) == nil {
            flag::var(new_flag.value, old, "deprecated alias for -" + new)
        }
    }
    flag::parse()
    if *printflags {
        print_flags()
        os::exit(0)
    }
    let everything = expand(analyzers)
    if multi {
        let mutable has_true: boolean = false
        let mutable has_false: boolean = false
        for ts in enabled.values() {
            when *ts is {
                SET_TRUE => {
                    has_true = true
                }
                SET_FALSE => {
                    has_false = true
                }
            }
        }
        let mutable keep: [&analysis::Analyzer] = nil
        if has_true {
            for a in analyzers {
                if *enabled[a] == SET_TRUE {
                    keep = keep.appending(a)
                }
            }
            analyzers = keep
        } else if has_false {
            for a in analyzers {
                if *enabled[a] != SET_FALSE {
                    keep = keep.appending(a)
                }
            }
            analyzers = keep
        }
    }
    let kept = expand(analyzers)
    for a in everything.keys() {
        if not kept[a] {
            for f in a.fact_types {
                gob::register(f)
            }
        }
    }
    return analyzers
}

function expand(analyzers: [&analysis::Analyzer]) -> {&analysis::Analyzer: boolean} {
    let mutable seen = ({&analysis::Analyzer: boolean})::new()
    let mutable visit_all: ([&analysis::Analyzer]) -> unit = nil
    visit_all = function(analyzers: [&analysis::Analyzer]) {
        for a in analyzers {
            if not seen[a] {
                seen[a] = true
                visit_all(a.requires)
            }
        }
    }
    visit_all(analyzers)
    return seen
}

function print_flags() {
    struct JsonFlag {
        export name: string,
        export bool: boolean,
        export usage: string,
    }
    let mutable flags: [JsonFlag] = nil
    flag::visit_all(function(f: &flag::Flag) {
        when f.name is {
            "debug" | "cpuprofile" | "memprofile" | "trace" | "fix" => {
                return
            }
        }
        let (b, ok) = try_as<interface { function is_bool_flag() -> boolean }>(f.value)
        let is_bool = ok and b.is_bool_flag()
        flags = flags.appending(JsonFlag { name: f.name, bool: is_bool, usage: f.usage })
    })
    let (data, err) = json_pkg::marshal_indent(flags, "", "\t")
    if err != nil {
        log::fatal(err)
    }
    os::stdout.write(data)
}

// add_version_flag registers a -V flag that, if set,
// prints the executable version and exits 0.
// If the -V flag already exists — for example, because it was already
// registered by a call to cmd/internal/objabi.AddVersionFlag — then
// addVersionFlag does nothing.
function add_version_flag() {
    if flag::lookup("V") == nil {
        flag::var(VersionFlag {}, "V", "print version and exit")
    }
}

// VersionFlag minimally complies with the -V protocol required by "go vet".
struct VersionFlag {}

export function (VersionFlag).is_bool_flag() -> boolean {
    return true
}

export function (VersionFlag).get() -> any {
    return nil
}

export function (VersionFlag).string() -> string {
    return ""
}

export function (VersionFlag).set(s: string) -> Error {
    if s != "full" {
        log::fatalf("unsupported flag value: -V=%s (use -V=full)", s)
    }
    let (progname, mutable err) = os::executable()
    if err != nil {
        return err
    }
    let (mutable f, _re_0_1) = os::open(progname)
    err = _re_0_1
    if err != nil {
        log::fatal(err)
    }
    let h = sha256::new()
    {
        let (_, err) = io::copy(h, f)
        if err != nil {
            log::fatal(err)
        }
    }
    f.close()
    fmt::printf("%s version devel comments-go-here buildID=%02x\n", progname, h.sum(nil) as string)
    os::exit(0)
    return nil
}

// A triState is a boolean that knows whether
// it has been set to either true or false.
// It is used to identify whether a flag appears;
// the standard boolean flag cannot
// distinguish missing from unset.
// It also satisfies flag.Value.
type TriState = integer

const UNSET: TriState = 0

const SET_TRUE: TriState = 1

const SET_FALSE: TriState = 2

// triState implements flag.Value, flag.Getter, and flag.boolFlag.
// They work like boolean flags: we can say vet -printf as well as vet -printf=true
export function (ts: &TriState).get() -> any {
    return *ts == SET_TRUE
}

export function (mutable ts: &TriState).set(value: string) -> Error {
    let (b, err) = strconv::parse_bool(value)
    if err != nil {
        return fmt::errorf("want true or false")
    }
    if b {
        *ts = SET_TRUE
    } else {
        *ts = SET_FALSE
    }
    return nil
}

export function (ts: &TriState).string() -> string {
    when *ts is {
        UNSET => {
            return "true"
        }
        SET_TRUE => {
            return "true"
        }
        SET_FALSE => {
            return "false"
        }
    }
    panic("not reached")
}

export function (ts: TriState).is_bool_flag() -> boolean {
    return true
}

// vet_legacy_flags maps flags used by legacy vet to their corresponding
// new names. The old names will continue to work.
let vet_legacy_flags: {string: string} = {
    "bool": "bools",
    "buildtags": "buildtag",
    "methods": "stdmethods",
    "rangeloops": "loopclosure",
    "compositewhitelist": "composites.whitelist",
    "printfuncs": "printf.funcs",
    "shadowstrict": "shadow.strict",
    "unusedfuncs": "unusedresult.funcs",
    "unusedstringmethods": "unusedresult.stringmethods",
}
