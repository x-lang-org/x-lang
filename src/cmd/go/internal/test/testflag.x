// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/test/testflag.x
module test

import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.cmdflag
import cmd.go.internal.work
import errors
import flag
import fmt
import internal.godebug
import os
import path.filepath
import strconv
import strings
import time

let mutable gotestjsonbuildtext = godebug::new("gotestjsonbuildtext")

function init() {
    work::add_build_flags(cmd_test, work::OMIT_V_FLAG | work::OMIT_JSON_FLAG)
    let mutable cf = cmd_test.flag
    cf.bool_var(&test_c, "c", false, "")
    cf.string_var(&test_o, "o", "", "")
    work::add_cover_flags(cmd_test, &test_cover_profile)
    cf.var((&work::exec_cmd) as &base::StringsFlag, "exec", "")
    cf.bool_var(&test_json, "json", false, "")
    cf.var(&test_vet, "vet", "")
    cf.bool_var(&test_artifacts, "artifacts", false, "")
    cf.string_var(&test_bench, "bench", "", "")
    cf.bool("benchmem", false, "")
    cf.string("benchtime", "", "")
    cf.string_var(&test_block_profile, "blockprofile", "", "")
    cf.string("blockprofilerate", "", "")
    cf.int("count", 0, "")
    cf.string("cpu", "", "")
    cf.string_var(&test_cpu_profile, "cpuprofile", "", "")
    cf.bool_var(&test_fail_fast, "failfast", false, "")
    cf.string_var(&test_fuzz, "fuzz", "", "")
    cf.bool("fullpath", false, "")
    cf.string_var(&test_list, "list", "", "")
    cf.string_var(&test_mem_profile, "memprofile", "", "")
    cf.string("memprofilerate", "", "")
    cf.string_var(&test_mutex_profile, "mutexprofile", "", "")
    cf.string("mutexprofilefraction", "", "")
    cf.var(&test_output_dir, "outputdir", "")
    cf.int("parallel", 0, "")
    cf.string("run", "", "")
    cf.bool("short", false, "")
    cf.string("skip", "", "")
    cf.duration_var(&test_timeout, "timeout", 10 * time::MINUTE, "")
    cf.string("fuzztime", "", "")
    cf.string("fuzzminimizetime", "", "")
    cf.string_var(&test_trace, "trace", "", "")
    cf.var(&test_v, "v", "")
    cf.var(&test_shuffle, "shuffle", "")
    for (name, ok) in pass_flag_to_test {
        if ok {
            cf.var(cf.lookup(name).value, "test." + name, "")
        }
    }
}

// OutputdirFlag implements the -outputdir flag.
// It interprets an empty value as the working directory of the 'go' command.
struct OutputdirFlag {
    abs: string,
}

export function (f: &OutputdirFlag).string() -> string {
    return f.abs
}

export function (mutable f: &OutputdirFlag).set(value: string) -> Error {
    let mutable err: Error = nil
    if value == "" {
        f.abs = ""
    } else {
        (f.abs, err) = filepath::abs(value)
    }
    return err
}

function (f: &OutputdirFlag).get_abs() -> string {
    if f.abs == "" {
        return base::cwd()
    }
    return f.abs
}

// VetFlag implements the special parsing logic for the -vet flag:
// a comma-separated list, with distinguished values "all" and
// "off", plus a boolean tracking whether it was set explicitly.
// "all" is encoded as vetFlag{true, false, nil}, since it will
// pass no flags to the vet binary, and by default, it runs all
// analyzers.
struct VetFlag {
    explicit: boolean,
    off: boolean,
    flags: [string],
}

export function (f: &VetFlag).string() -> string {
    when {
        not f.off and not f.explicit and f.flags.length() == 0 => {
            return "all"
        }
        f.off => {
            return "off"
        }
    }
    let mutable buf = strings::Builder {}
    for (i, f) in f.flags {
        if i > 0 {
            buf.write_byte(',')
        }
        buf.write_string(f)
    }
    return buf.string()
}

export function (mutable f: &VetFlag).set(value: string) -> Error {
    when {
        value == "" => {
            *f = VetFlag { flags: default_vet_flags }
            return nil
        }
        strings::contains(value, "=") => {
            return fmt::errorf("-vet argument cannot contain equal signs")
        }
        strings::contains(value, " ") => {
            return fmt::errorf("-vet argument is comma-separated list, cannot contain spaces")
        }
    }
    *f = VetFlag { explicit: true }
    let mutable single: string = ""
    for arg in strings::split_seq(value, ",") {
        when arg is {
            "" => {
                return fmt::errorf("-vet argument contains empty list element")
            }
            "all" => {
                single = arg
                *f = VetFlag { explicit: true }
                continue
            }
            "off" => {
                single = arg
                *f = VetFlag { explicit: true, off: true }
                continue
            }
            _ => {
                {
                    let (_, ok) = pass_analyzers_to_vet[arg]
                    if not ok {
                        return fmt::errorf("-vet argument must be a supported analyzer or a distinguished value; found %s", arg)
                    }
                }
                f.flags = f.flags.appending("-" + arg)
            }
        }
    }
    if f.flags.length() > 1 and single != "" {
        return fmt::errorf("-vet does not accept %q in a list with other analyzers", single)
    }
    return nil
}

struct ShuffleFlag {
    on: boolean,
    seed: &int64,
}

export function (f: &ShuffleFlag).string() -> string {
    if not f.on {
        return "off"
    }
    if f.seed == nil {
        return "on"
    }
    return fmt::sprintf("%d", *f.seed)
}

export function (mutable f: &ShuffleFlag).set(value: string) -> Error {
    if value == "off" {
        *f = ShuffleFlag { on: false }
        return nil
    }
    if value == "on" {
        *f = ShuffleFlag { on: true }
        return nil
    }
    let (mutable seed, err) = strconv::parse_int(value, 10, 64)
    if err != nil {
        return fmt::errorf("-shuffle argument must be \"on\", \"off\", or an int64: %v", err)
    }
    *f = ShuffleFlag { on: true, seed: &seed }
    return nil
}

// test_flags processes the command line, grabbing -x and -c, rewriting known flags
// to have "test" before them, and reading the command line for the test binary.
// Unfortunately for us, we need to do our own flag processing because go test
// grabs some flags but otherwise its command line is just a holding place for
// pkg.test's arguments.
// We allow known flags both before and after the package name list,
// to allow both
// go test fmt -custom-flag-for-fmt-test
// go test -x math
function test_flags(mutable args: [string]) -> ([string], [string]) {
    let mutable package_names: [string] = nil
    base::set_from_goflags(&cmd_test.flag)
    let mutable add_from_goflags = ({string: boolean})::new()
    cmd_test.flag.visit(function(f: &flag::Flag) {
        {
            let short = strings::trim_prefix(f.name, "test.")
            if pass_flag_to_test[short] {
                add_from_goflags[f.name] = true
            }
        }
    })
    let mutable first_unknown_flag = ""
    let mutable explicit_args = ([string])::with_capacity(args.length())
    let mutable in_pkg_list = false
    let mutable after_flag_without_value = false
    while args.length() > 0 {
        let (f, remaining_args, err) = cmdflag::parse_one(&cmd_test.flag, args)
        let was_after_flag_without_value = after_flag_without_value
        after_flag_without_value = false
        if errors::is(err, flag::err_help) {
            exit_with_usage()
        }
        if errors::is(err, cmdflag::err_flag_terminator) {
            explicit_args = explicit_args.extend(args)
            break
        }
        {
            let (nf, ok) = errors::as_type<cmdflag::NonFlagError>(err)
            if ok {
                if not in_pkg_list and package_names != nil {
                    if was_after_flag_without_value {
                        explicit_args = explicit_args.appending(nf.raw_arg)
                        args = remaining_args
                        continue
                    } else {
                        explicit_args = explicit_args.extend(args)
                        break
                    }
                }
                in_pkg_list = true
                package_names = package_names.appending(nf.raw_arg)
                args = remaining_args
                continue
            }
        }
        if in_pkg_list {
            in_pkg_list = false
        }
        {
            let (nd, ok) = errors::as_type<cmdflag::FlagNotDefinedError>(err)
            if ok {
                if package_names == nil {
                    package_names = ([string])::with_length(0)
                }
                if nd.raw_arg == "-args" or nd.raw_arg == "--args" {
                    explicit_args = explicit_args.extend(remaining_args)
                    break
                }
                if first_unknown_flag == "" {
                    first_unknown_flag = nd.raw_arg
                }
                explicit_args = explicit_args.appending(nd.raw_arg)
                args = remaining_args
                if not nd.has_value {
                    after_flag_without_value = true
                }
                continue
            }
        }
        if err != nil {
            fmt::fprintln(os::stderr, err)
            exit_with_usage()
        }
        {
            let short = strings::trim_prefix(f.name, "test.")
            if pass_flag_to_test[short] {
                explicit_args = explicit_args.appending(fmt::sprintf("-test.%s=%v", short, f.value))
                add_from_goflags.remove(short)
                add_from_goflags.remove("test." + short)
            }
        }
        args = remaining_args
    }
    if first_unknown_flag != "" and test_c {
        fmt::fprintf(os::stderr, "go: unknown flag %s cannot be used with -c\n", first_unknown_flag)
        exit_with_usage()
    }
    let mutable injected_flags: [string] = nil
    if test_json {
        injected_flags = injected_flags.appending("-test.v=test2json")
        add_from_goflags.remove("v")
        add_from_goflags.remove("test.v")
        if gotestjsonbuildtext.value() == "1" {
            gotestjsonbuildtext.inc_non_default()
        } else {
            cfg::build_json = true
        }
    }
    let mutable timeout_set: boolean = false
    let mutable output_dir_set: boolean = false
    cmd_test.flag.visit(function(f: &flag::Flag) {
        let short = strings::trim_prefix(f.name, "test.")
        if add_from_goflags[f.name] {
            injected_flags = injected_flags.appending(fmt::sprintf("-test.%s=%v", short, f.value))
        }
        when short is {
            "timeout" => {
                timeout_set = true
            }
            "outputdir" => {
                output_dir_set = true
            }
        }
    })
    if test_timeout > 0 and not timeout_set {
        injected_flags = injected_flags.appending(fmt::sprintf("-test.timeout=%v", test_timeout))
    }
    let need_output_dir = test_profile() != "" or test_artifacts
    if need_output_dir and not output_dir_set {
        injected_flags = injected_flags.appending("-test.outputdir=" + test_output_dir.get_abs())
    }
    label 'help_loop:
    for arg in explicit_args {
        when arg is {
            "--" => {
                break 'help_loop
            }
            "-h" | "-help" | "--help" => {
                test_help = true
                break 'help_loop
            }
        }
    }
    return (package_names, injected_flags.extend(explicit_args))
}

function exit_with_usage() {
    fmt::fprintf(os::stderr, "usage: %s\n", cmd_test.usage_line)
    fmt::fprintf(os::stderr, "Run 'go help %s' and 'go help %s' for details.\n", cmd_test.long_name(), help_testflag.long_name())
    base::set_exit_status(2)
    base::exit()
}
