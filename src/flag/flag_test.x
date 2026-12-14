// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/flag/flag_test.go
module flag_test

import bytes
import flag as .
import fmt
import internal.testenv
import io
import os
import os.exec
import regexp
import runtime
import slices
import strconv
import strings
import testing
import time

function bool_string(s: string) -> string {
    if s == "0" {
        return "false"
    }
    return "true"
}

export function test_everything(mutable t: &testing::T) {
    reset_for_testing(nil)
    bool("test_bool", false, "bool value")
    int("test_int", 0, "int value")
    int64("test_int64", 0, "int64 value")
    uint("test_uint", 0, "uint value")
    uint64("test_uint64", 0, "uint64 value")
    string("test_string", "0", "string value")
    float64("test_float64", 0, "float64 value")
    duration("test_duration", 0, "time.Duration value")
    func("test_func", "func value", function(_: string) -> Error {
        return nil
    })
    bool_func("test_boolfunc", "func", function(_: string) -> Error {
        return nil
    })
    let mutable m = ({string: &Flag})::new()
    let mutable desired = "0"
    let visitor = function(f: &Flag) {
        if f.name.length() > 5 and f.name[0..<5] == "test_" {
            m[f.name] = f
            let mutable ok = false
            when {
                f.value.string() == desired => {
                    ok = true
                }
                f.name == "test_bool" and f.value.string() == bool_string(desired) => {
                    ok = true
                }
                f.name == "test_duration" and f.value.string() == desired + "s" => {
                    ok = true
                }
                f.name == "test_func" and f.value.string() == "" => {
                    ok = true
                }
                f.name == "test_boolfunc" and f.value.string() == "" => {
                    ok = true
                }
            }
            if not ok {
                t.common.error("Visit: bad value", f.value.string(), "for", f.name)
            }
        }
    }
    visit_all(visitor)
    if m.length() != 10 {
        t.common.error("VisitAll misses some flags")
        for (k, v) in m {
            t.common.log(k, *v)
        }
    }
    m = ({string: &Flag})::new()
    visit(visitor)
    if m.length() != 0 {
        t.common.errorf("Visit sees unset flags")
        for (k, v) in m {
            t.common.log(k, *v)
        }
    }
    set("test_bool", "true")
    set("test_int", "1")
    set("test_int64", "1")
    set("test_uint", "1")
    set("test_uint64", "1")
    set("test_string", "1")
    set("test_float64", "1")
    set("test_duration", "1s")
    set("test_func", "1")
    set("test_boolfunc", "")
    desired = "1"
    visit(visitor)
    if m.length() != 10 {
        t.common.error("Visit fails after set")
        for (k, v) in m {
            t.common.log(k, *v)
        }
    }
    let mutable flag_names: [string] = nil
    visit(function(f: &Flag) {
        flag_names = flag_names.appending(f.name)
    })
    if not slices::is_sorted(flag_names) {
        t.common.errorf("flag names not sorted: %v", flag_names)
    }
}

export function test_get(mutable t: &testing::T) {
    reset_for_testing(nil)
    bool("test_bool", true, "bool value")
    int("test_int", 1, "int value")
    int64("test_int64", 2, "int64 value")
    uint("test_uint", 3, "uint value")
    uint64("test_uint64", 4, "uint64 value")
    string("test_string", "5", "string value")
    float64("test_float64", 6, "float64 value")
    duration("test_duration", 7, "time.Duration value")
    let visitor = function(f: &Flag) {
        if f.name.length() > 5 and f.name[0..<5] == "test_" {
            let (g, mutable ok) = try_as<Getter>(f.value)
            if not ok {
                t.common.errorf("Visit: value does not satisfy Getter: %T", f.value)
                return
            }
            when f.name is {
                "test_bool" => {
                    ok = g.get() == true
                }
                "test_int" => {
                    ok = g.get() == 1 as integer
                }
                "test_int64" => {
                    ok = g.get() == 2 as int64
                }
                "test_uint" => {
                    ok = g.get() == 3 as uint
                }
                "test_uint64" => {
                    ok = g.get() == 4 as uint64
                }
                "test_string" => {
                    ok = g.get() == "5"
                }
                "test_float64" => {
                    ok = g.get() == 6 as float
                }
                "test_duration" => {
                    ok = g.get() == 7 as time::Duration
                }
            }
            if not ok {
                t.common.errorf("Visit: bad value %T(%v) for %s", g.get(), g.get(), f.name)
            }
        }
    }
    visit_all(visitor)
}

export function test_usage(mutable t: &testing::T) {
    let mutable called = false
    reset_for_testing(function() {
        called = true
    })
    if command_line.parse(["-x"]) == nil {
        t.common.error("parse did not fail for unknown flag")
    }
    if not called {
        t.common.error("did not call Usage for unknown flag")
    }
}

function test_parse_inner(mutable f: &FlagSet, mutable t: &testing::T) {
    if f.parsed() {
        t.common.error("f.Parse() = true before Parse")
    }
    let bool_flag = f.bool("bool", false, "bool value")
    let bool2_flag = f.bool("bool2", false, "bool2 value")
    let int_flag = f.int("int", 0, "int value")
    let int64_flag = f.int64("int64", 0, "int64 value")
    let uint_flag = f.uint("uint", 0, "uint value")
    let uint64_flag = f.uint64("uint64", 0, "uint64 value")
    let string_flag = f.string("string", "0", "string value")
    let float64_flag = f.float64("float64", 0, "float64 value")
    let duration_flag = f.duration("duration", 5 * time::SECOND, "time.Duration value")
    let extra = "one-extra-argument"
    let args = [
        "-bool", "-bool2=true", "--int", "22", "--int64", "0x23", "-uint", "24", "--uint64", "25",
        "-string", "hello", "-float64", "2718e28", "-duration", "2m", extra
    ]
    {
        let err = f.parse(args)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if not f.parsed() {
        t.common.error("f.Parse() = false after Parse")
    }
    if *bool_flag != true {
        t.common.error("bool flag should be true, is ", *bool_flag)
    }
    if *bool2_flag != true {
        t.common.error("bool2 flag should be true, is ", *bool2_flag)
    }
    if *int_flag != 22 {
        t.common.error("int flag should be 22, is ", *int_flag)
    }
    if *int64_flag != 0x23 {
        t.common.error("int64 flag should be 0x23, is ", *int64_flag)
    }
    if *uint_flag != 24 {
        t.common.error("uint flag should be 24, is ", *uint_flag)
    }
    if *uint64_flag != 25 {
        t.common.error("uint64 flag should be 25, is ", *uint64_flag)
    }
    if *string_flag != "hello" {
        t.common.error("string flag should be `hello`, is ", *string_flag)
    }
    if *float64_flag != 2718e28 {
        t.common.error("float64 flag should be 2718e28, is ", *float64_flag)
    }
    if *duration_flag != 2 * time::MINUTE {
        t.common.error("duration flag should be 2m, is ", *duration_flag)
    }
    if f.args().length() != 1 {
        t.common.error("expected one argument, got", f.args().length())
    } else if f.args()[0] != extra {
        t.common.errorf("expected argument %q got %q", extra, f.args()[0])
    }
}

export function test_parse(mutable t: &testing::T) {
    reset_for_testing(function() {
        t.common.error("bad parse")
    })
    test_parse_inner(command_line, t)
}

export function test_flag_set_parse(t: &testing::T) {
    test_parse_inner(new_flag_set("test", CONTINUE_ON_ERROR), t)
}

// Declare a user-defined flag type.
type FlagVar = [string]

export function (f: &FlagVar).string() -> string {
    return fmt::sprint((*f) as [string])
}

export function (mutable f: &FlagVar).set(value: string) -> Error {
    *f = (*f).appending(value)
    return nil
}

export function test_user_defined(mutable t: &testing::T) {
    let mutable flags: FlagSet = flag::FlagSet {}
    flags.init("test", CONTINUE_ON_ERROR)
    flags.set_output(io::discard)
    let mutable v: FlagVar = nil
    flags.var(&v, "v", "usage")
    {
        let err = flags.parse(["-v", "1", "-v", "2", "-v=3"])
        if err != nil {
            t.common.error(err)
        }
    }
    if v.length() != 3 {
        t.common.fatal("expected 3 args; got ", v.length())
    }
    let expect = "[1 2 3]"
    if v.string() != expect {
        t.common.errorf("expected value %q got %q", expect, v.string())
    }
}

export function test_user_defined_func(mutable t: &testing::T) {
    let mutable flags = new_flag_set("test", CONTINUE_ON_ERROR)
    flags.set_output(io::discard)
    let mutable ss: [string] = nil
    flags.func("v", "usage", function(s: string) -> Error {
        ss = ss.appending(s)
        return nil
    })
    {
        let err = flags.parse(["-v", "1", "-v", "2", "-v=3"])
        if err != nil {
            t.common.error(err)
        }
    }
    if ss.length() != 3 {
        t.common.fatal("expected 3 args; got ", ss.length())
    }
    let expect = "[1 2 3]"
    {
        let got = fmt::sprint(ss)
        if got != expect {
            t.common.errorf("expected value %q got %q", expect, got)
        }
    }
    let mutable buf = strings::Builder {}
    flags.set_output(&buf)
    flags.parse(["-h"])
    {
        let usage = buf.string()
        if not strings::contains(usage, "usage") {
            t.common.errorf("usage string not included: %q", usage)
        }
    }
    flags = new_flag_set("test", CONTINUE_ON_ERROR)
    flags.set_output(io::discard)
    flags.func("v", "usage", function(s: string) -> Error {
        return fmt::errorf("test error")
    })
    {
        let err = flags.parse(nil)
        if err != nil {
            t.common.error(err)
        }
    }
    {
        let err = flags.parse(["-v", "1"])
        if err == nil {
            t.common.error("expected error; got none")
        } else {
            {
                let err_msg = err.error()
                if not strings::contains(err_msg, "test error") {
                    t.common.errorf("error should contain \"test error\"; got %q", err_msg)
                }
            }
        }
    }
}

export function test_user_defined_for_command_line(mutable t: &testing::T) {
    const HELP = "HELP"
    let mutable result: string = ""
    reset_for_testing(function() {
        result = HELP
    })
    usage()
    if result != HELP {
        t.common.fatalf("got %q; expected %q", result, HELP)
    }
}

// Declare a user-defined boolean flag type.
struct BoolFlagVar {
    count: integer,
}

export function (b: &BoolFlagVar).string() -> string {
    return fmt::sprintf("%d", b.count)
}

export function (mutable b: &BoolFlagVar).set(value: string) -> Error {
    if value == "true" {
        b.count += 1
    }
    return nil
}

export function (b: &BoolFlagVar).is_bool_flag() -> boolean {
    return b.count < 4
}

export function test_user_defined_bool(mutable t: &testing::T) {
    let mutable flags: FlagSet = flag::FlagSet {}
    flags.init("test", CONTINUE_ON_ERROR)
    flags.set_output(io::discard)
    let mutable b = BoolFlagVar {}
    let mutable err: Error = nil
    flags.var(&b, "b", "usage")
    {
        err = flags.parse(["-b", "-b", "-b", "-b=true", "-b=false", "-b", "barg", "-b"])
        if err != nil {
            if b.count < 4 {
                t.common.error(err)
            }
        }
    }
    if b.count != 4 {
        t.common.errorf("want: %d; got: %d", 4, b.count)
    }
    if err == nil {
        t.common.error("expected error; got none")
    }
}

export function test_user_defined_bool_usage(mutable t: &testing::T) {
    let mutable flags: FlagSet = flag::FlagSet {}
    flags.init("test", CONTINUE_ON_ERROR)
    let mutable buf = bytes::Buffer {}
    flags.set_output(&buf)
    let mutable b = BoolFlagVar {}
    flags.var(&b, "b", "X")
    b.count = 0
    flags.print_defaults()
    let mutable got = buf.string()
    let mutable want = "  -b\tX\n"
    if got != want {
        t.common.errorf("false: want %q; got %q", want, got)
    }
    b.count = 4
    flags.print_defaults()
    got = buf.string()
    want = "  -b\tX\n  -b value\n    \tX\n"
    if got != want {
        t.common.errorf("false: want %q; got %q", want, got)
    }
}

export function test_set_output(mutable t: &testing::T) {
    let mutable flags: FlagSet = flag::FlagSet {}
    let mutable buf = strings::Builder {}
    flags.set_output(&buf)
    flags.init("test", CONTINUE_ON_ERROR)
    flags.parse(["-unknown"])
    {
        let out = buf.string()
        if not strings::contains(out, "-unknown") {
            t.common.logf("expected output mentioning unknown; got %q", out)
        }
    }
}

// This tests that one can reset the flags. This still works but not well, and is
// superseded by FlagSet.
export function test_changing_args(mutable t: &testing::T) {
    reset_for_testing(function() {
        t.common.fatal("bad parse")
    })
    let old_args = os::args
    defer function() {
        os::args = old_args
    }()
    os::args = ["cmd", "-before", "subcmd", "-after", "args"]
    let before = bool("before", false, "")
    {
        let err = command_line.parse(os::args[1..])
        if err != nil {
            t.common.fatal(err)
        }
    }
    let cmd = arg(0)
    os::args = args()
    let after = bool("after", false, "")
    parse()
    let args = args()
    if not (*before) or cmd != "subcmd" or not (*after) or args.length() != 1 or args[0] != "args" {
        t.common.fatalf("expected true subcmd true [args] got %v %v %v %v", *before, cmd, *after, args)
    }
}

// Test that -help invokes the usage message and returns ErrHelp.
export function test_help(mutable t: &testing::T) {
    let mutable help_called = false
    let mutable fs = new_flag_set("help test", CONTINUE_ON_ERROR)
    fs.usage = function() {
        help_called = true
    }
    let mutable flag: boolean = false
    fs.bool_var(&flag, "flag", false, "regular flag")
    let mutable err = fs.parse(["-flag=true"])
    if err != nil {
        t.common.fatal("expected no error; got ", err)
    }
    if not flag {
        t.common.error("flag was not set by -flag")
    }
    if help_called {
        t.common.error("help called for regular flag")
        help_called = false
    }
    err = fs.parse(["-help"])
    if err == nil {
        t.common.fatal("error expected")
    }
    if err != err_help {
        t.common.fatal("expected ErrHelp; got ", err)
    }
    if not help_called {
        t.common.fatal("help was not called")
    }
    let mutable help: boolean = false
    fs.bool_var(&help, "help", false, "help flag")
    help_called = false
    err = fs.parse(["-help"])
    if err != nil {
        t.common.fatal("expected no error for defined -help; got ", err)
    }
    if help_called {
        t.common.fatal("help was called; should not have been for defined help flag")
    }
}

// ZeroPanicker is a flag.Value whose String method panics if its dontPanic
// field is false.
struct ZeroPanicker {
    dont_panic: boolean,
    v: string,
}

export function (mutable f: &ZeroPanicker).set(s: string) -> Error {
    f.v = s
    return nil
}

export function (f: &ZeroPanicker).string() -> string {
    if not f.dont_panic {
        panic("panic!")
    }
    return f.v
}

const DEFAULT_OUTPUT = "  -A\tfor bootstrapping, allow 'any' type\n  -Alongflagname\n    \tdisable bounds checking\n  -C\ta boolean defaulting to true (default true)\n  -D path\n    \tset relative path for local imports\n  -E string\n    \tissue 23543 (default \"0\")\n  -F number\n    \ta non-zero number (default 2.7)\n  -G float\n    \ta float that defaults to zero\n  -M string\n    \ta multiline\n    \thelp\n    \tstring\n  -N int\n    \ta non-zero int (default 27)\n  -O\ta flag\n    \tmultiline help string (default true)\n  -V list\n    \ta list of strings (default [a b])\n  -Z int\n    \tan int that defaults to zero\n  -ZP0 value\n    \ta flag whose String method panics when it is zero\n  -ZP1 value\n    \ta flag whose String method panics when it is zero\n  -maxT timeout\n    \tset timeout for dial\n\npanic calling String method on zero flag_test.zeroPanicker for flag ZP0: panic!\npanic calling String method on zero flag_test.zeroPanicker for flag ZP1: panic!\n"

export function test_print_defaults(mutable t: &testing::T) {
    let mutable fs = new_flag_set("print defaults test", CONTINUE_ON_ERROR)
    let mutable buf = strings::Builder {}
    fs.set_output(&buf)
    fs.bool("A", false, "for bootstrapping, allow 'any' type")
    fs.bool("Alongflagname", false, "disable bounds checking")
    fs.bool("C", true, "a boolean defaulting to true")
    fs.string("D", "", "set relative `path` for local imports")
    fs.string("E", "0", "issue 23543")
    fs.float64("F", 2.7, "a non-zero `number`")
    fs.float64("G", 0, "a float that defaults to zero")
    fs.string("M", "", "a multiline\nhelp\nstring")
    fs.int("N", 27, "a non-zero int")
    fs.bool("O", true, "a flag\nmultiline help string")
    fs.var(&["a", "b"], "V", "a `list` of strings")
    fs.int("Z", 0, "an int that defaults to zero")
    fs.var(&ZeroPanicker { dont_panic: true, v: "" }, "ZP0", "a flag whose String method panics when it is zero")
    fs.var(&ZeroPanicker { dont_panic: true, v: "something" }, "ZP1", "a flag whose String method panics when it is zero")
    fs.duration("maxT", 0, "set `timeout` for dial")
    fs.print_defaults()
    let got = buf.string()
    if got != DEFAULT_OUTPUT {
        t.common.errorf("got:\n%q\nwant:\n%q", got, DEFAULT_OUTPUT)
    }
}

// Issue 19230: validate range of Int and Uint flag values.
export function test_int_flag_overflow(mutable t: &testing::T) {
    if strconv::INT_SIZE != 32 {
        return
    }
    reset_for_testing(nil)
    int("i", 0, "")
    uint("u", 0, "")
    {
        let err = set("i", "2147483648")
        if err == nil {
            t.common.error("unexpected success setting Int")
        }
    }
    {
        let err = set("u", "4294967296")
        if err == nil {
            t.common.error("unexpected success setting Uint")
        }
    }
}

// Issue 20998: Usage should respect CommandLine.output.
export function test_usage_output(mutable t: &testing::T) {
    reset_for_testing(default_usage)
    let mutable buf = strings::Builder {}
    command_line.set_output(&buf)
    defer function(old: [string]) {
        os::args = old
    }(os::args)
    os::args = ["app", "-i=1", "-unknown"]
    parse()
    const WANT = "flag provided but not defined: -i\nUsage of app:\n"
    {
        let got = buf.string()
        if got != WANT {
            t.common.errorf("output = %q; want %q", got, WANT)
        }
    }
}

export function test_getters(mutable t: &testing::T) {
    let mutable expected_name = "flag set"
    let mutable expected_error_handling = CONTINUE_ON_ERROR
    let mutable expected_output = os::stderr as io::Writer
    let mutable fs = new_flag_set(expected_name, expected_error_handling)
    if fs.name() != expected_name {
        t.common.errorf("unexpected name: got %s, expected %s", fs.name(), expected_name)
    }
    if fs.error_handling() != expected_error_handling {
        t.common.errorf("unexpected ErrorHandling: got %d, expected %d", fs.error_handling(), expected_error_handling)
    }
    if fs.output() != expected_output {
        t.common.errorf("unexpected output: got %#v, expected %#v", fs.output(), expected_output)
    }
    expected_name = "gopher"
    expected_error_handling = EXIT_ON_ERROR
    expected_output = os::stdout
    fs.init(expected_name, expected_error_handling)
    fs.set_output(expected_output)
    if fs.name() != expected_name {
        t.common.errorf("unexpected name: got %s, expected %s", fs.name(), expected_name)
    }
    if fs.error_handling() != expected_error_handling {
        t.common.errorf("unexpected ErrorHandling: got %d, expected %d", fs.error_handling(), expected_error_handling)
    }
    if fs.output() != expected_output {
        t.common.errorf("unexpected output: got %v, expected %v", fs.output(), expected_output)
    }
}

export function test_parse_error(mutable t: &testing::T) {
    for typ in ["bool", "int", "int64", "uint", "uint64", "float64", "duration"] {
        let mutable fs = new_flag_set("parse error test", CONTINUE_ON_ERROR)
        fs.set_output(io::discard)
        _ = fs.bool("bool", false, "")
        _ = fs.int("int", 0, "")
        _ = fs.int64("int64", 0, "")
        _ = fs.uint("uint", 0, "")
        _ = fs.uint64("uint64", 0, "")
        _ = fs.float64("float64", 0, "")
        _ = fs.duration("duration", 0, "")
        let args = ["-" + typ + "=x"]
        let err = fs.parse(args)
        if err == nil {
            t.common.errorf("Parse(%q)=%v; expected parse error", args, err)
            continue
        }
        if not strings::contains(err.error(), "invalid") or not strings::contains(err.error(), "parse error") {
            t.common.errorf("Parse(%q)=%v; expected parse error", args, err)
        }
    }
}

export function test_range_error(mutable t: &testing::T) {
    let bad = [
        "-int=123456789012345678901", "-int64=123456789012345678901",
        "-uint=123456789012345678901", "-uint64=123456789012345678901", "-float64=1e1000"
    ]
    for arg in bad {
        let mutable fs = new_flag_set("parse error test", CONTINUE_ON_ERROR)
        fs.set_output(io::discard)
        _ = fs.int("int", 0, "")
        _ = fs.int64("int64", 0, "")
        _ = fs.uint("uint", 0, "")
        _ = fs.uint64("uint64", 0, "")
        _ = fs.float64("float64", 0, "")
        let err = fs.parse([arg])
        if err == nil {
            t.common.errorf("Parse(%q)=%v; expected range error", arg, err)
            continue
        }
        if not strings::contains(err.error(), "invalid") or not strings::contains(err.error(), "value out of range") {
            t.common.errorf("Parse(%q)=%v; expected range error", arg, err)
        }
    }
}

export function test_exit_code(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let magic = 123
    if os::getenv("GO_CHILD_FLAG") != "" {
        let mutable fs = new_flag_set("test", EXIT_ON_ERROR)
        if os::getenv("GO_CHILD_FLAG_HANDLE") != "" {
            let mutable b: boolean = false
            fs.bool_var(&b, os::getenv("GO_CHILD_FLAG_HANDLE"), false, "")
        }
        fs.parse([os::getenv("GO_CHILD_FLAG")])
        os::exit(magic)
    }
    let tests: [struct { flag: string, flag_handle: string, expect_exit: integer }] = [
        struct { flag: string, flag_handle: string, expect_exit: integer } { flag: "-h", expect_exit: 0 },
        struct { flag: string, flag_handle: string, expect_exit: integer } { flag: "-help", expect_exit: 0 },
        struct { flag: string, flag_handle: string, expect_exit: integer } { flag: "-undefined", expect_exit: 2 },
        struct { flag: string, flag_handle: string, expect_exit: integer } { flag: "-h", flag_handle: "h", expect_exit: magic },
        struct { flag: string, flag_handle: string, expect_exit: integer } { flag: "-help", flag_handle: "help", expect_exit: magic }
    ]
    for test in tests {
        let mutable cmd = exec::command(testenv::executable(t), "-test.run=^TestExitCode$")
        cmd.env = os::environ().appending_all(["GO_CHILD_FLAG=" + test.flag, "GO_CHILD_FLAG_HANDLE=" + test.flag_handle])
        cmd.run()
        let got = cmd.process_state.exit_code()
        if runtime::GOOS == "plan9" and test.expect_exit != 0 {
            test.expect_exit = 1
        }
        if got != test.expect_exit {
            t.common.errorf("unexpected exit code for test case %+v \n: got %d, expect %d", test, got, test.expect_exit)
        }
    }
}

function must_panic(mutable t: &testing::T, test_name: string, expected: string, f: () -> unit) {
    t.common.helper()
    defer function() {
        when recover() is {
            nil => {
                t.common.errorf("%s\n: expected panic(%q), but did not panic", test_name, expected)
            }
            string as msg => {
                {
                    let (ok, _) = regexp::match_string(expected, msg)
                    if not ok {
                        t.common.errorf("%s\n: expected panic(%q), but got panic(%q)", test_name, expected, msg)
                    }
                }
            }
            _ => {
                t.common.errorf("%s\n: expected panic(%q), but got panic(%T%v)", test_name, expected, msg, msg)
            }
        }
    }()
    f()
}

export function test_invalid_flags(mutable t: &testing::T) {
    let tests: [struct { flag: string, error_msg: string }] = [struct { flag: string, error_msg: string } { flag: "-foo", error_msg: "flag \"-foo\" begins with -" }, struct { flag: string, error_msg: string } { flag: "foo=bar", error_msg: "flag \"foo=bar\" contains =" }]
    for test in tests {
        let test_name = fmt::sprintf("FlagSet.Var(&v, %q, \"\")", test.flag)
        let mutable fs = new_flag_set("", CONTINUE_ON_ERROR)
        let mutable buf = &strings::Builder {}
        fs.set_output(buf)
        must_panic(t, test_name, test.error_msg, function() {
            let mutable v: FlagVar = nil
            fs.var(&v, test.flag, "")
        })
        {
            let msg = test.error_msg + "\n"
            if msg != buf.string() {
                t.common.errorf("%s\n: unexpected output: expected %q, bug got %q", test_name, msg, buf)
            }
        }
    }
}

export function test_redefined_flags(mutable t: &testing::T) {
    let tests: [struct { flag_set_name: string, error_msg: string }] = [struct { flag_set_name: string, error_msg: string } { flag_set_name: "", error_msg: "flag redefined: foo" }, struct { flag_set_name: string, error_msg: string } { flag_set_name: "fs", error_msg: "fs flag redefined: foo" }]
    for test in tests {
        let test_name = fmt::sprintf("flag redefined in FlagSet(%q)", test.flag_set_name)
        let mutable fs = new_flag_set(test.flag_set_name, CONTINUE_ON_ERROR)
        let mutable buf = &strings::Builder {}
        fs.set_output(buf)
        let mutable v: FlagVar = nil
        fs.var(&v, "foo", "")
        must_panic(t, test_name, test.error_msg, function() {
            fs.var(&v, "foo", "")
        })
        {
            let msg = test.error_msg + "\n"
            if msg != buf.string() {
                t.common.errorf("%s\n: unexpected output: expected %q, bug got %q", test_name, msg, buf)
            }
        }
    }
}

export function test_user_defined_bool_func(mutable t: &testing::T) {
    let mutable flags = new_flag_set("test", CONTINUE_ON_ERROR)
    flags.set_output(io::discard)
    let mutable ss: [string] = nil
    flags.bool_func("v", "usage", function(s: string) -> Error {
        ss = ss.appending(s)
        return nil
    })
    {
        let err = flags.parse(["-v", "", "-v", "1", "-v=2"])
        if err != nil {
            t.common.error(err)
        }
    }
    if ss.length() != 1 {
        t.common.fatalf("got %d args; want 1 arg", ss.length())
    }
    let want = "[true]"
    {
        let got = fmt::sprint(ss)
        if got != want {
            t.common.errorf("got %q; want %q", got, want)
        }
    }
    let mutable buf = strings::Builder {}
    flags.set_output(&buf)
    flags.parse(["-h"])
    {
        let usage = buf.string()
        if not strings::contains(usage, "usage") {
            t.common.errorf("usage string not included: %q", usage)
        }
    }
    flags = new_flag_set("test", CONTINUE_ON_ERROR)
    flags.set_output(io::discard)
    flags.bool_func("v", "usage", function(s: string) -> Error {
        return fmt::errorf("test error")
    })
    {
        let err = flags.parse(nil)
        if err != nil {
            t.common.error(err)
        }
    }
    {
        let err = flags.parse(["-v", ""])
        if err == nil {
            t.common.error("got err == nil; want err != nil")
        } else {
            {
                let err_msg = err.error()
                if not strings::contains(err_msg, "test error") {
                    t.common.errorf("got %q; error should contain \"test error\"", err_msg)
                }
            }
        }
    }
}

export function test_define_after_set(t: &testing::T) {
    let mutable flags = new_flag_set("test", CONTINUE_ON_ERROR)
    flags.set("myFlag", "value")
    must_panic(t, "DefineAfterSet", "flag myFlag set at .*/flag_test.go:.* before being defined", function() {
        _ = flags.string("myFlag", "default", "usage")
    })
}
