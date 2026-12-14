// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Bisect finds changes responsible for causing a failure.
// A typical use is to identify the source locations in a program
// that are miscompiled by a given compiler optimization.
//
// Usage:
//
//	bisect [flags] [var=value...] command [arguments...]
//
// Bisect operates on a target command line – the target – that can be
// run with various changes individually enabled or disabled. With none
// of the changes enabled, the target is known to succeed (exit with exit
// code zero). With all the changes enabled, the target is known to fail
// (exit any other way). Bisect repeats the target with different sets of
// changes enabled, using binary search to find (non-overlapping) minimal
// change sets that provoke the failure.
//
// The target must cooperate with bisect by accepting a change pattern
// and then enabling and reporting the changes that match that pattern.
// The change pattern is passed to the target by substituting it anywhere
// the string PATTERN appears in the environment values or the command
// arguments. For each change that matches the pattern, the target must
// enable that change and also print one or more “match lines”
// (to standard output or standard error) describing the change.
// The [golang.org/x/tools/internal/bisect] package provides functions to help
// targets implement this protocol. We plan to publish that package
// in a non-internal location after finalizing its API.
//
// Bisect starts by running the target with no changes enabled and then
// with all changes enabled. It expects the former to succeed and the latter to fail,
// and then it will search for the minimal set of changes that must be enabled
// to provoke the failure. If the situation is reversed – the target fails with no
// changes enabled and succeeds with all changes enabled – then bisect
// automatically runs in reverse as well, searching for the minimal set of changes
// that must be disabled to provoke the failure.
//
// Bisect prints tracing logs to standard error and the minimal change sets
// to standard output.
//
// # Command Line Flags
//
// Bisect supports the following command-line flags:
//
//	-max=M
//
// Stop after finding M minimal change sets. The default is no maximum, meaning to run until
// all changes that provoke a failure have been identified.
//
//	-maxset=S
//
// Disallow change sets larger than S elements. The default is no maximum.
//
//	-timeout=D
//
// If the target runs for longer than duration D, stop the target and interpret that as a failure.
// The default is no timeout.
//
//	-count=N
//
// Run each trial N times (default 2), checking for consistency.
//
//	-v
//
// Print verbose output, showing each run and its match lines.
//
// In addition to these general flags,
// bisect supports a few “shortcut” flags that make it more convenient
// to use with specific targets.
//
//	-compile=<rewrite>
//
// This flag is equivalent to adding an environment variable
// “GOCOMPILEDEBUG=<rewrite>hash=PATTERN”,
// which, as discussed in more detail in the example below,
// allows bisect to identify the specific source locations where the
// compiler rewrite causes the target to fail.
//
//	-godebug=<name>=<value>
//
// This flag is equivalent to adding an environment variable
// “GODEBUG=<name>=<value>#PATTERN”,
// which allows bisect to identify the specific call stacks where
// the changed [GODEBUG setting] value causes the target to fail.
//
// # Example
//
// The Go compiler provides support for enabling or disabling certain rewrites
// and optimizations to allow bisect to identify specific source locations where
// the rewrite causes the program to fail. For example, to bisect a failure caused
// by the new loop variable semantics:
//
//	bisect go test -gcflags=all=-d=loopvarhash=PATTERN
//
// The -gcflags=all= instructs the go command to pass the -d=... to the Go compiler
// when compiling all packages. Bisect varies PATTERN to determine the minimal set of changes
// needed to reproduce the failure.
//
// The go command also checks the GOCOMPILEDEBUG environment variable for flags
// to pass to the compiler, so the above command is equivalent to:
//
//	bisect GOCOMPILEDEBUG=loopvarhash=PATTERN go test
//
// Finally, as mentioned earlier, the -compile flag allows shortening this command further:
//
//	bisect -compile=loopvar go test
//
// # Defeating Build Caches
//
// Build systems cache build results, to avoid repeating the same compilations
// over and over. When using a cached build result, the go command (correctly)
// reprints the cached standard output and standard error associated with that
// command invocation. (This makes commands like 'go build -gcflags=-S' for
// printing an assembly listing work reliably.)
//
// Unfortunately, most build systems, including Bazel, are not as careful
// as the go command about reprinting compiler output. If the compiler is
// what prints match lines, a build system that suppresses compiler
// output when using cached compiler results will confuse bisect.
// To defeat such build caches, bisect replaces the literal text “RANDOM”
// in environment values and command arguments with a random 64-bit value
// during each invocation. The Go compiler conveniently accepts a
// -d=ignore=... debug flag that ignores its argument, so to run the
// previous example using Bazel, the invocation is:
//
//	bazel test --define=gc_goopts=-d=loopvarhash=PATTERN,unused=RANDOM //path/to:test
//
// [GODEBUG setting]: https://tip.golang.org/doc/godebug

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/cmd/bisect/main.go
module main

import context
import flag
import fmt
import io
import log
import math.bits
import math.rand
import os
import os.exec
import sort
import strconv
import strings
import time
import "golang.org/x/tools/internal/bisect"

function usage() {
    fmt::fprintf(os::stderr, "usage: bisect [flags] [var=value...] command [arguments...]\n")
    flag::print_defaults()
    os::exit(2)
}

function main() {
    log::set_flags(0)
    log::set_prefix("bisect: ")
    let mutable b = Bisect {}
    b.stdout = os::stdout
    b.stderr = os::stderr
    flag::int_var(&b.max, "max", 0, "stop after finding `m` failing change sets")
    flag::int_var(&b.max_set, "maxset", 0, "do not search for change sets larger than `s` elements")
    flag::duration_var(&b.timeout, "timeout", 0, "stop target and consider failed after duration `d`")
    flag::int_var(&b.count, "count", 2, "run target `n` times for each trial")
    flag::bool_var(&b.verbose, "v", false, "enable verbose output")
    let mutable env = ""
    let mutable env_flag = ""
    flag::func("compile", "bisect source locations affected by Go compiler `rewrite` (fma, loopvar, ...)", function(value: string) -> Error {
        if env_flag != "" {
            return fmt::errorf("cannot use -%s and -compile", env_flag)
        }
        env_flag = "compile"
        env = "GOCOMPILEDEBUG=" + value + "hash=PATTERN"
        return nil
    })
    flag::func("godebug", "bisect call stacks affected by GODEBUG setting `name=value`", function(value: string) -> Error {
        if env_flag != "" {
            return fmt::errorf("cannot use -%s and -godebug", env_flag)
        }
        env_flag = "godebug"
        env = "GODEBUG=" + value + "#PATTERN"
        return nil
    })
    flag::usage = usage
    flag::parse()
    let args = flag::args()
    let mutable i = 0
    while i < args.length() and strings::contains(args[i], "=") {
        i += 1
    }
    if i == args.length() {
        usage()
    }
    (b.env, b.cmd, b.args) = (args[..<i], args[i], args[i + 1..])
    if env != "" {
        b.env = [env].extend(b.env)
    }
    let mutable found = false
    for e in b.env {
        {
            let (_, v, _) = strings::cut(e, "=")
            if strings::contains(v, "PATTERN") {
                found = true
            }
        }
    }
    for a in b.args {
        if strings::contains(a, "PATTERN") {
            found = true
        }
    }
    if not found {
        log::fatalf("no PATTERN in target environment or args")
    }
    if not b.search() {
        os::exit(1)
    }
}

// A Bisect holds the state for a bisect invocation.
export struct Bisect {
    export env: [string],
    export cmd: string,
    export args: [string],
    export max: integer,
    export max_set: integer,
    export timeout: time::Duration,
    export count: integer,
    export verbose: boolean,
    export stdout: io::Writer,
    export stderr: io::Writer,
    export test_run: ([string], string, [string]) -> ([byte], Error),
    export disable: boolean,
    export skip_hex_digits: integer,
    export add: [string],
    export skip: [string],
}

// A Result holds the result of a single target trial.
export struct Result {
    export success: boolean,
    export cmd: string,
    export out: string,
    export suffix: string,
    export match_i_ds: [uint64],
    export match_text: [string],
    export match_full: [string],
}

// &searchFatal is a special panic value to signal that Search failed.
// This lets us unwind the search recursion on a fatal error
// but have Search return normally.
let mutable search_fatal: integer

// Bisect.search runs a bisect search according to the configuration in b.
// It reports whether any failing change sets were found.
export function (mutable b: &Bisect).search() -> boolean {
    defer function() {
        {
            let e = recover()
            if e != nil and e != &search_fatal {
                panic(e)
            }
        }
    }()
    b.logf("checking target with all changes disabled")
    let run_n = b.run("n")
    b.logf("checking target with all changes enabled")
    let run_y = b.run("y")
    let mutable broken: &Result = nil
    when {
        run_n.success and not run_y.success => {
            b.logf("target succeeds with no changes, fails with all changes")
            b.logf("searching for minimal set of enabled changes causing failure")
            broken = run_y
            b.disable = false
        }
        not run_n.success and run_y.success => {
            b.logf("target fails with no changes, succeeds with all changes")
            b.logf("searching for minimal set of disabled changes causing failure")
            broken = run_n
            b.disable = true
        }
        run_n.success and run_y.success => {
            b.fatalf("target succeeds with no changes and all changes")
        }
        not run_n.success and not run_y.success => {
            b.fatalf("target fails with no changes and all changes")
        }
    }
    b.skip_hex_digits = skip_hex_digits(run_n.match_i_ds, run_y.match_i_ds)
    let mutable found = 0
    loop {
        let bad = b.search_inner(broken)
        if bad == nil {
            if found == 0 {
                b.fatalf("cannot find any failing change sets of size ≤ %d", b.max_set)
            }
            break
        }
        b.logf("confirming failing change set")
        b.add = b.add[..<0].extend(bad)
        broken = b.run("v")
        if broken.success {
            b.logf("confirmation run succeeded unexpectedly")
        }
        b.add = b.add[..<0]
        found += 1
        b.logf("FOUND failing change set")
        let mutable desc = "(enabling changes causes failure)"
        if b.disable {
            desc = "(disabling changes causes failure)"
        }
        fmt::fprintf(b.stdout, "--- change set #%d %s\n%s\n---\n", found, desc, strings::join(broken.match_text, "\n"))
        if b.max > 0 and found >= b.max {
            break
        }
        time::sleep(1 * time::MILLISECOND)
        b.logf("checking for more failures")
        b.skip = bad.extend(b.skip)
        broken = b.run("")
        if broken.success {
            let mutable what = "enabled"
            if b.disable {
                what = "disabled"
            }
            b.logf("target succeeds with all remaining changes %s", what)
            break
        }
        b.logf("target still fails; searching for more bad changes")
    }
    return true
}

// Bisect.fatalf prints a message to standard error and then panics,
// causing Search to return false.
export function (b: &Bisect).fatalf(format: string, args: [any]...) {
    let mutable s = fmt::sprintf("bisect: fatal error: " + format, args...)
    if not strings::has_suffix(s, "\n") {
        s += "\n"
    }
    b.stderr.write(s as [byte])
    panic(&search_fatal)
}

// Bisect.logf prints a message to standard error.
export function (b: &Bisect).logf(format: string, args: [any]...) {
    let mutable s = fmt::sprintf("bisect: " + format, args...)
    if not strings::has_suffix(s, "\n") {
        s += "\n"
    }
    b.stderr.write(s as [byte])
}

function skip_hex_digits(id_y: [uint64], id_n: [uint64]) -> integer {
    let mutable all: [uint64] = nil
    let mutable seen = ({uint64: boolean})::new()
    for x in id_y {
        seen[x] = true
        all = all.appending(x)
    }
    for x in id_n {
        if not seen[x] {
            seen[x] = true
            all = all.appending(x)
        }
    }
    sort::slice(all, function(i: integer, j: integer) -> boolean {
        return bits::reverse64(all[i]) < bits::reverse64(all[j])
    })
    let mutable digits = sort::search(64 / 4, function(digits: integer) -> boolean {
        let mask = ((1 as uint64) << (4 * digits)) - 1
        {
            let mutable i = 0
            while i + 1 < all.length() {
                if all[i] & mask == all[i + 1] & mask {
                    return false
                }
                i += 1
            }
        }
        return true
    })
    if digits < 64 / 4 {
        digits += 1
    }
    return digits
}

// Bisect.search_inner searches for a single locally minimal change set.
// Invariant: r describes the result of r.Suffix + b.Add, which failed.
// (There's an implicit -b.Skip everywhere here. b.Skip does not change.)
// We want to extend r.Suffix to preserve the failure, working toward
// a suffix that identifies a single change.
function (mutable b: &Bisect).search_inner(r: &Result) -> [string] {
    if r.success {
        b.fatalf("internal error: unexpected success")
    }
    if r.match_i_ds.length() == 0 {
        b.fatalf("failure with no reported changes:\n\n$ %s\n%s\n", r.cmd, r.out)
    }
    if r.match_i_ds.length() == 1 {
        return [fmt::sprintf("x%0*x", b.skip_hex_digits, r.match_i_ds[0] & ((1 << (4 * b.skip_hex_digits)) - 1))]
    }
    if r.suffix.length() >= 64 {
        b.fatalf("failed to isolate a single change with very long suffix")
    }
    let suffix = common_suffix(r.match_i_ds)
    if not strings::has_suffix(suffix, r.suffix) {
        b.fatalf("internal error: invalid common suffix")
    }
    let mutable r0 = b.run("0" + suffix)
    if not r0.success {
        return b.search_inner(r0)
    }
    let mutable r1 = b.run("1" + suffix)
    if not r1.success {
        return b.search_inner(r1)
    }
    if b.max_set > 0 and 2 + b.add.length() > b.max_set {
        return nil
    }
    let old = b.add.length()
    b.add = b.add.appending("1" + suffix)
    r0 = b.run("0" + suffix)
    if r0.success {
        b.fatalf("target fails inconsistently")
    }
    let bad0 = b.search_inner(r0)
    if bad0 == nil {
        return nil
    }
    b.add = b.add[..<old]
    b.add = b.add[..<old].extend(bad0)
    r1 = b.run("1" + suffix)
    if r1.success {
        b.fatalf("target fails inconsistently")
    }
    let bad1 = b.search_inner(r1)
    if bad1 == nil {
        return nil
    }
    b.add = b.add[..<old]
    return bad0.extend(bad1)
}

// Bisect.run runs a set of trials selecting changes with the given suffix,
// plus the ones in b.Add and not the ones in b.Skip.
// The returned result's MatchIDs, MatchText, and MatchFull
// only list the changes that match suffix.
// When b.Count > 1, Run runs b.Count trials and requires
// that they all succeed or they all fail. If not, it calls b.Fatalf.
export function (mutable b: &Bisect).run(suffix: string) -> &Result {
    let out = b.run_inner(suffix)
    {
        let mutable i = 1
        while i < b.count {
            let r = b.run_inner(suffix)
            if r.success != out.success {
                b.fatalf("target fails inconsistently")
            }
            i += 1
        }
    }
    return out
}

// Bisect.run_inner runs a single trial for Run.
function (mutable b: &Bisect).run_inner(mutable suffix: string) -> &Result {
    let random = fmt::sprint(rand::uint64_val())
    let mutable visible = ""
    if suffix == "v" {
        visible = "v"
        suffix = ""
    }
    let mutable pattern: string = ""
    if suffix == "y" or suffix == "n" {
        pattern = suffix
        suffix = ""
    } else {
        let mutable elem: [string] = nil
        if suffix != "" {
            elem = elem.appending_all(["+", suffix])
        }
        for x in b.add {
            elem = elem.appending_all(["+", x])
        }
        for x in b.skip {
            elem = elem.appending_all(["-", x])
        }
        pattern = strings::join(elem, "")
        if pattern == "" {
            pattern = "y"
        }
    }
    if b.disable {
        pattern = "!" + pattern
    }
    pattern = visible + pattern
    let mutable env = ([string])::with_length(b.env.length())
    for (i, x) in b.env {
        let (k, v, _) = strings::cut(x, "=")
        env[i] = k + "=" + replace(v, pattern, random)
    }
    let mutable args = ([string])::with_length(b.args.length())
    for (i, x) in b.args {
        args[i] = replace(x, pattern, random)
    }
    let cmd_text = strings::join(env.appending(b.cmd).extend(args), " ")
    fmt::fprintf(b.stderr, "bisect: run: %s...", cmd_text)
    let mutable out: [byte] = nil
    let mutable err: Error = nil
    if b.test_run != nil {
        (out, err) = b.test_run(env, b.cmd, args)
    } else {
        let mutable ctx = context::background()
        if b.timeout != 0 {
            let mutable cancel: context::CancelFunc = nil
            (ctx, cancel) = context::with_timeout(ctx, b.timeout)
            defer cancel()
        }
        let mutable cmd = exec::command_context(ctx, b.cmd, args...)
        cmd.env = os::environ().extend(env)
        cmd_interrupt(cmd)
        (out, err) = cmd.combined_output()
    }
    let mutable r = &Result { suffix: suffix, success: err == nil, cmd: cmd_text, out: out as string }
    let mutable bits: uint64 = 0
    let mutable mask: uint64 = 0
    if suffix != "" and suffix != "y" and suffix != "n" and suffix != "v" {
        let mutable err: Error = nil
        (bits, err) = strconv::parse_uint(suffix, 2, 64)
        if err != nil {
            b.fatalf("internal error: bad suffix")
        }
        mask = ((1 << suffix.length()) as uint64) - 1
    }
    let mutable have = ({uint64: boolean})::new()
    let mutable all = r.out
    while all != "" {
        let mutable line: string = ""
        (line, all, _) = strings::cut(all, "\n")
        let (short, id, ok) = bisect::cut_marker(line)
        if not ok or id & mask != bits {
            continue
        }
        if not have[id] {
            have[id] = true
            r.match_i_ds = r.match_i_ds.appending(id)
        }
        r.match_text = r.match_text.appending(short)
        r.match_full = r.match_full.appending(line)
    }
    if err == nil {
        fmt::fprintf(b.stderr, " ok (%d matches)\n", r.match_i_ds.length())
    } else {
        fmt::fprintf(b.stderr, " FAIL (%d matches)\n", r.match_i_ds.length())
    }
    if err != nil and r.match_i_ds.length() == 0 {
        b.fatalf("target failed without printing any matches\n%s", r.out)
    }
    if b.verbose {
        b.logf("matches:\n%s", strings::join(r.match_full, "\n\t"))
    }
    return r
}

// replace returns x with literal text PATTERN and RANDOM replaced by pattern and random.
function replace(mutable x: string, pattern: string, random: string) -> string {
    x = strings::replace_all(x, "PATTERN", pattern)
    x = strings::replace_all(x, "RANDOM", random)
    return x
}

// common_suffix returns the longest common binary suffix shared by all uint64s in list.
// If list is empty, commonSuffix returns an empty string.
function common_suffix(list: [uint64]) -> string {
    if list.length() == 0 {
        return ""
    }
    let mutable b = list[0]
    let mutable n = 64
    for x in list {
        while x & ((1 << n) - 1) != b {
            n -= 1
            b &= (1 << n) - 1
        }
    }
    let mutable s = ([byte])::with_length(n)
    {
        let mutable i = n - 1
        while i >= 0 {
            s[i] = '0' + ((b & 1) as byte)
            b >>= 1
            i -= 1
        }
    }
    return s[..] as string
}
