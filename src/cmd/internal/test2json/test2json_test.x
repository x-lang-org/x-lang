// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/test2json/test2json_test.go
module test2json

import bufio
import bytes
import cmd.internal.script
import cmd.internal.script.scripttest
import context
import encoding.json
import errors
import flag
import fmt
import internal.txtar
import io
import io.fs
import os
import path.filepath
import reflect
import regexp
import strings
import testing
import unicode.utf8

let update = flag::bool("update", false, "rewrite testdata/*.json files")

export function test_golden(mutable t: &testing::T) {
    let ctx = scripttest::script_test_context(t, context::background())
    let (engine, env) = scripttest::new_engine(t, nil)
    let (files, err) = filepath::glob("testdata/*.test")
    if err != nil {
        t.common.fatal(err)
    }
    for file in files {
        let name = strings::trim_suffix(filepath::base(file), ".test")
        t.run(name, function(mutable t: &testing::T) {
            let (mutable orig, mutable err) = os::read_file(file)
            if err != nil {
                t.common.fatal(err)
            }
            let src_file = strings::trim_suffix(file, ".test") + ".src"
            {
                let (st, err) = os::stat(src_file)
                if err != nil {
                    if not errors::is(err, fs::err_not_exist) {
                        t.common.fatal(err)
                    }
                } else if not st.is_dir() {
                    t.run("go test", function(mutable t: &testing::T) {
                        let stdout = run_test(t, ctx, engine, env, src_file)
                        if *update {
                            t.common.logf("rewriting %s", file)
                            {
                                let err = os::write_file(file, stdout as [byte], 0o666)
                                if err != nil {
                                    t.common.fatal(err)
                                }
                            }
                            orig = stdout as [byte]
                            return
                        }
                        diff_raw(t, stdout as [byte], orig)
                    })
                }
            }
            let mutable buf = bytes::Buffer {}
            let mutable c = new_converter(&buf, "", 0)
            let mutable in = ([byte])::with_length(0).extend(orig)
            for line in bytes::split_after(in, "\n" as [byte]) {
                write_and_kill(c, line)
            }
            c.close()
            if *update {
                let js = strings::trim_suffix(file, ".test") + ".json"
                t.common.logf("rewriting %s", js)
                {
                    let err = os::write_file(js, buf.bytes(), 0o666)
                    if err != nil {
                        t.common.fatal(err)
                    }
                }
                return
            }
            let mutable want: [byte] = nil
            (want, err) = os::read_file(strings::trim_suffix(file, ".test") + ".json")
            if err != nil {
                t.common.fatal(err)
            }
            diff_json(t, buf.bytes(), want)
            if t.common.failed() {
                return
            }
            t.run("bulk", function(t: &testing::T) {
                buf.reset()
                c = new_converter(&buf, "", 0)
                in = ([byte])::with_length(0).extend(orig)
                write_and_kill(c, in)
                c.close()
                diff_json(t, buf.bytes(), want)
            })
            t.run("crlf", function(t: &testing::T) {
                buf.reset()
                c = new_converter(&buf, "", 0)
                in = bytes::replace_all(orig, "\n" as [byte], "\r\n" as [byte])
                write_and_kill(c, in)
                c.close()
                diff_json(t, bytes::replace_all(buf.bytes(), "\\r\\n" as [byte], "\\n" as [byte]), want)
            })
            t.run("even2", function(t: &testing::T) {
                buf.reset()
                c = new_converter(&buf, "", 0)
                in = ([byte])::with_length(0).extend(orig)
                {
                    let mutable i = 0
                    while i < in.length() {
                        if i + 2 <= in.length() {
                            write_and_kill(c, in[i..<i + 2])
                        } else {
                            write_and_kill(c, in[i..])
                        }
                        i += 2
                    }
                }
                c.close()
                diff_json(t, buf.bytes(), want)
            })
            t.run("odd2", function(t: &testing::T) {
                buf.reset()
                c = new_converter(&buf, "", 0)
                in = ([byte])::with_length(0).extend(orig)
                if in.length() > 0 {
                    write_and_kill(c, in[..<1])
                }
                {
                    let mutable i = 1
                    while i < in.length() {
                        if i + 2 <= in.length() {
                            write_and_kill(c, in[i..<i + 2])
                        } else {
                            write_and_kill(c, in[i..])
                        }
                        i += 2
                    }
                }
                c.close()
                diff_json(t, buf.bytes(), want)
            })
            {
                let mutable b = 5
                while b <= 8 {
                    t.run(fmt::sprintf("tiny%d", b), function(t: &testing::T) {
                        let old_in = in_buffer
                        let old_out = out_buffer
                        defer function() {
                            in_buffer = old_in
                            out_buffer = old_out
                        }()
                        in_buffer = 64
                        out_buffer = b
                        buf.reset()
                        c = new_converter(&buf, "", 0)
                        in = ([byte])::with_length(0).extend(orig)
                        write_and_kill(c, in)
                        c.close()
                        diff_json(t, buf.bytes(), want)
                    })
                    b += 1
                }
            }
        })
    }
}

function run_test(mutable t: &testing::T, ctx: context::Context, mutable engine: &script::Engine, env: [string], src_file: string) -> string {
    let workdir = t.common.temp_dir()
    let (mutable s, mutable err) = script::new_state(ctx, workdir, env)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable a: &txtar::Archive = nil
    (a, err) = txtar::parse_file(src_file)
    if err != nil {
        t.common.fatal(err)
    }
    scripttest::init_script_dirs(t, s)
    {
        let err = s.extract_files(a)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable stdout: string = ""
    (err, stdout) = function() -> (Error, string) {
        let mutable err: Error = nil
        let mutable stdout: string = ""
        let mutable log = &strings::Builder {}
        t.common.helper()
        defer function() {
            t.common.helper()
            stdout = s.stdout()
            {
                let close_err = s.close_and_wait(log)
                if err == nil {
                    err = close_err
                }
            }
            if log.len() > 0 and (testing::verbose() or err != nil) {
                t.common.log(strings::trim_suffix(log.string(), "\n"))
            }
        }()
        if testing::verbose() {
            let (wait, err) = script::env().run(s)
            if err != nil {
                t.common.fatal(err)
            }
            if wait != nil {
                let (stdout, stderr, err) = wait(s)
                if err != nil {
                    t.common.fatalf("env: %v\n%s", err, stderr)
                }
                if stdout.length() > 0 {
                    s.logf("%s\n", stdout)
                }
            }
        }
        let test_script = bytes::new_reader(a.comment)
        err = engine.execute(s, src_file, bufio::new_reader(test_script), log)
        return (err, stdout)
    }()
    {
        let mutable skip = scripttest::SkipError {}
        if errors::as(err, &skip) {
            t.common.skipf("SKIP: %v", skip)
        } else if err != nil {
            t.common.fatalf("FAIL: %v", err)
        }
    }
    let i = strings::last_index(stdout, "\n\x16=== NAME")
    if i >= 0 {
        stdout = stdout[..<i + 1]
    }
    return stdout
}

// write_and_kill writes b to w and then fills b with Zs.
// The filling makes sure that if w is holding onto b for
// future use, that future use will have obviously wrong data.
function write_and_kill(w: io::Writer, mutable b: [byte]) {
    w.write(b)
    for i in 0..<b.length() {
        b[i] = 'Z'
    }
}

// diff_json diffs the stream we have against the stream we want
// and fails the test with a useful message if they don't match.
function diff_json(mutable t: &testing::T, have: [byte], want: [byte]) {
    t.common.helper()
    type Event = {string: any}
    let parse_events = function(b: [byte]) -> ([Event], [string]) {
        t.common.helper()
        let mutable events: [Event] = nil
        let mutable lines: [string] = nil
        for line in bytes::split_after(b, "\n" as [byte]) {
            if line.length() > 0 {
                line = bytes::trim_space(line)
                let mutable e: Event = nil
                let err = json::unmarshal(line, &e)
                if err != nil {
                    t.common.errorf("unmarshal %s: %v", b, err)
                    continue
                }
                events = events.appending(e)
                lines = lines.appending(line as string)
            }
        }
        return (events, lines)
    }
    let (have_events, have_lines) = parse_events(have)
    let (want_events, want_lines) = parse_events(want)
    if t.common.failed() {
        return
    }
    let mutable i = 0
    let j = 0
    let fail = function() {
        let mutable buf = bytes::Buffer {}
        let show = function(i: integer, lines: [string]) {
            {
                let mutable k = -2
                while k < 5 {
                    let mutable marker = ""
                    if k == 0 {
                        marker = "» "
                    }
                    if 0 <= i + k and i + k < lines.length() {
                        fmt::fprintf(&buf, "\t%s%s\n", marker, lines[i + k])
                    }
                    k += 1
                }
            }
            if i >= lines.length() {
                fmt::fprintf(&buf, "\t» \n")
            }
        }
        fmt::fprintf(&buf, "have:\n")
        show(i, have_lines)
        fmt::fprintf(&buf, "want:\n")
        show(j, want_lines)
        t.common.fatal(buf.string())
    }
    let mutable output_test: string = ""
    let mutable want_output: string = ""
    let mutable have_output: string = ""
    let get_test = function(e: Event) -> string {
        let (s, _) = try_as<string>(e["Test"])
        return s
    }
    let check_output = function() {
        while i < have_events.length() and have_events[i]["Action"] == "output" and get_test(have_events[i]) == output_test {
            have_output += assert_as<string>(have_events[i]["Output"])
            i += 1
        }
        if have_output != want_output {
            t.common.errorf("output mismatch for Test=%q:\nhave %q\nwant %q", output_test, have_output, want_output)
            fail()
        }
        have_output = ""
        want_output = ""
    }
    for j in 0..<want_events.length() {
        let e = want_events[j]
        if e["Action"] == "output" and get_test(e) == output_test {
            want_output += assert_as<string>(e["Output"])
            continue
        }
        check_output()
        if e["Action"] == "output" {
            output_test = get_test(e)
            want_output += assert_as<string>(e["Output"])
            continue
        }
        if i >= have_events.length() {
            t.common.errorf("early end of event stream: missing event")
            fail()
        }
        if not reflect::deep_equal(have_events[i], e) {
            t.common.errorf("events out of sync")
            fail()
        }
        i += 1
    }
    check_output()
    if i < have_events.length() {
        t.common.errorf("extra events in stream")
        fail()
    }
}

let mutable re_runtime = regexp::must_compile("\\d*\\.\\d*s")

function diff_raw(mutable t: &testing::T, mutable have: [byte], mutable want: [byte]) {
    have = bytes::trim_space(have)
    want = bytes::trim_space(want)
    have = re_runtime.replace_all(have, "X.XXs" as [byte])
    want = re_runtime.replace_all(want, "X.XXs" as [byte])
    if bytes::equal(have, want) {
        return
    }
    have = escape_non_printing(have)
    want = escape_non_printing(want)
    let i: integer = 0
    let mutable nl: integer = 0
    while i < have.length() and i < want.length() and have[i] == want[i] {
        if have[i] == '\n' {
            nl = i
        }
    }
    if nl == 0 {
        t.common.fatalf("\nhave:\n%s\nwant:\n%s", have, want)
    } else {
        nl += 1
        t.common.fatalf("\nhave:\n%s» %s\nwant:\n%s» %s", have[..<nl], have[nl..], want[..<nl], want[nl..])
    }
}

function escape_non_printing(mutable buf: [byte]) -> [byte] {
    {
        let mutable i = 0
        while i < buf.length() {
            let c = buf[i]
            if (0x20 <= c and c < 0x7F) or c > 0x7F or c == '\n' {
                i += 1
                continue
            }
            let escaped = fmt::sprintf("\\x%02x", c)
            buf = buf[..<i + escaped.length()].extend(buf[i + 1..])
            {
                let mutable j = 0
                while j < escaped.length() {
                    buf[i + j] = escaped[j]
                    j += 1
                }
            }
            i += 1
        }
    }
    return buf
}

export function test_trim_utf8(mutable t: &testing::T) {
    let s = "hello α ☺ 😂 world"
    let b = s as [byte]
    {
        let mutable i = 0
        while i < s.length() {
            let j = trim_utf8(b[..<i])
            let u = (s[..<j] as [character] as string) + (s[j..] as [character] as string)
            if u != s {
                t.common.errorf("trimUTF8(%q) = %d (-%d), not at boundary (split: %q %q)", s[..<i], j, i - j, s[..<j], s[j..])
            }
            if utf8::full_rune(b[j..<i]) {
                t.common.errorf("trimUTF8(%q) = %d (-%d), too early (missed: %q)", s[..<j], j, i - j, s[j..<i])
            }
            i += 1
        }
    }
}
