// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vet/vet_test.go
module main

import bytes
import errors
import fmt
import internal.testenv
import log
import os
import os.exec
import path
import path.filepath
import regexp
import strconv
import strings
import testing

// test_main executes the test binary as the vet command if
// GO_VETTEST_IS_VET is set, and runs the tests otherwise.
export function test_main(mutable m: &testing::M) {
    if os::getenv("GO_VETTEST_IS_VET") != "" {
        main()
        os::exit(0)
    }
    os::setenv("GO_VETTEST_IS_VET", "1")
    os::exit(m.run())
}

// vet_path returns the path to the "vet" binary to run.
function vet_path(t: testing::TB) -> string {
    return testenv::executable(t)
}

function vet_cmd(t: &testing::T, arg: string, pkg: string) -> &exec::Cmd {
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "vet", "-vettool=" + vet_path(t), arg, path::join("cmd/vet/testdata", pkg))
    cmd.env = os::environ()
    return cmd
}

export function test_vet(mutable t: &testing::T) {
    t.parallel()
    for pkg in [
        "appends", "asm", "assign", "atomic", "bool", "buildtag", "cgo", "composite", "copylock",
        "deadcode", "directive", "hostport", "httpresponse", "lostcancel", "method", "nilfunc",
        "print", "shift", "slog", "structtag", "testingpkg", "unmarshal", "unsafeptr", "unused",
        "waitgroup"
    ] {
        t.run(pkg, function(mutable t: &testing::T) {
            t.parallel()
            if pkg == "cgo" and not cgo_enabled(t) {
                return
            }
            let mutable cmd = vet_cmd(t, "-printfuncs=Warn,Warnf", pkg)
            if pkg == "asm" {
                cmd.env = cmd.env.appending_all(["GOOS=linux", "GOARCH=amd64"])
            }
            let dir = filepath::join("testdata", pkg)
            let (gos, mutable err) = filepath::glob(filepath::join(dir, "*.go"))
            if err != nil {
                t.common.fatal(err)
            }
            let mutable asms: [string] = nil
            (asms, err) = filepath::glob(filepath::join(dir, "*.s"))
            if err != nil {
                t.common.fatal(err)
            }
            let mutable files: [string] = nil
            files = files.extend(gos)
            files = files.extend(asms)
            errchk(cmd, files, t)
        })
    }
    t.run("loopclosure", function(mutable t: &testing::T) {
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "vet", "-vettool=" + vet_path(t), ".")
        cmd.env = os::environ().appending("GOWORK=off")
        cmd.dir = "testdata/rangeloop"
        cmd.stderr = &strings::Builder {}
        cmd.run()
        let mutable stderr = (assert_as<fmt::Stringer>(cmd.stderr)).string()
        let filename = filepath::from_slash("testdata/rangeloop/rangeloop.go")
        stderr = strings::replace_all(stderr, filepath::from_slash("./rangeloop.go"), filename)
        {
            let err = error_check(stderr, false, filename, filepath::base(filename))
            if err != nil {
                t.common.errorf("error check failed: %s", err)
                t.common.logf("vet stderr:\n<<%s>>", cmd.stderr)
            }
        }
    })
    t.run("stdversion", function(mutable t: &testing::T) {
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "vet", "-vettool=" + vet_path(t), ".")
        cmd.env = os::environ().appending("GOWORK=off")
        cmd.dir = "testdata/stdversion"
        cmd.stderr = &strings::Builder {}
        cmd.run()
        let mutable stderr = (assert_as<fmt::Stringer>(cmd.stderr)).string()
        let filename = filepath::from_slash("testdata/stdversion/stdversion.go")
        stderr = strings::replace_all(stderr, filepath::from_slash("./stdversion.go"), filename)
        {
            let err = error_check(stderr, false, filename, filepath::base(filename))
            if err != nil {
                t.common.errorf("error check failed: %s", err)
                t.common.logf("vet stderr:\n<<%s>>", cmd.stderr)
            }
        }
    })
}

function cgo_enabled(t: &testing::T) -> boolean {
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "list", "-f", "{{context.CgoEnabled}}")
    let (out, _) = cmd.combined_output()
    return out as string == "true\n"
}

function errchk(mutable c: &exec::Cmd, files: [string], mutable t: &testing::T) {
    let (output, mutable err) = c.combined_output()
    {
        let (_, ok) = try_as<&exec::ExitError>(err)
        if not ok {
            t.common.logf("vet output:\n<<%s>>", output)
            t.common.fatal(err)
        }
    }
    let mutable fullshort = ([string])::with_capacity(files.length() * 2)
    for f in files {
        fullshort = fullshort.appending_all([f, filepath::base(f)])
    }
    err = error_check(output as string, false, fullshort...)
    if err != nil {
        t.common.errorf("error check failed: %s", err)
    }
}

// test_tags verifies that the -tags argument controls which files to check.
export function test_tags(mutable t: &testing::T) {
    t.parallel()
    for (tag, want_file) in { "testtag": 1, "x testtag y": 1, "othertag": 2 } {
        t.run(tag, function(mutable t: &testing::T) {
            t.parallel()
            t.common.logf("-tags=%s", tag)
            let mutable cmd = vet_cmd(t, "-tags=" + tag, "tagtest")
            let (output, err) = cmd.combined_output()
            let want = fmt::sprintf("file%d.go", want_file)
            let dontwant = fmt::sprintf("file%d.go", 3 - want_file)
            if not bytes::contains(output, filepath::join("tagtest", want) as [byte]) {
                t.common.errorf("%s: %s was excluded, should be included", tag, want)
            }
            if bytes::contains(output, filepath::join("tagtest", dontwant) as [byte]) {
                t.common.errorf("%s: %s was included, should be excluded", tag, dontwant)
            }
            if t.common.failed() {
                t.common.logf("err=%s, output=<<%s>>", err, output)
            }
        })
    }
}

// error_check matches errors in outStr against comments in source files.
// For each line of the source files which should generate an error,
// there should be a comment of the form // ERROR "regexp".
// If outStr has an error for a line which has no such comment,
// this function will report an error.
// Likewise if outStr does not have an error for a line which has a comment,
// or if the error message does not match the <regexp>.
// The <regexp> syntax is Perl but it's best to stick to egrep.
// Sources files are supplied as fullshort slice.
// It consists of pairs: full path to source file and its base name.
function error_check(out_str: string, want_auto: boolean, fullshort: [string]...) -> Error {
    let mutable errs: [Error] = nil
    let mutable out = split_output(out_str, want_auto)
    for i in 0..<out.length() {
        {
            let mutable j = 0
            while j < fullshort.length() {
                let full = fullshort[j]
                let short = fullshort[j + 1]
                out[i] = strings::replace_all(out[i], full, short)
                j += 2
            }
        }
    }
    let mutable want: [WantedError] = nil
    {
        let mutable j = 0
        while j < fullshort.length() {
            let full = fullshort[j]
            let short = fullshort[j + 1]
            want = want.extend(wanted_errors(full, short))
            j += 2
        }
    }
    for we in want {
        let mutable errmsgs: [string] = nil
        if we.auto {
            (errmsgs, out) = partition_strings("<autogenerated>", out)
        } else {
            (errmsgs, out) = partition_strings(we.prefix, out)
        }
        if errmsgs.length() == 0 {
            errs = errs.appending(fmt::errorf("%s:%d: missing error %q (prefix: %s)", we.file, we.line_num, we.re_str, we.prefix))
            continue
        }
        let mutable matched = false
        let n = out.length()
        for errmsg in errmsgs {
            let mutable text = errmsg
            {
                let (_, suffix, ok) = strings::cut(text, " ")
                if ok {
                    text = suffix
                }
            }
            if we.re.match_string(text) {
                matched = true
            } else {
                out = out.appending(errmsg)
            }
        }
        if not matched {
            errs = errs.appending(fmt::errorf("%s:%d: no match for %#q in:\n\t%s", we.file, we.line_num, we.re_str, strings::join(out[n..], "\n\t")))
            continue
        }
    }
    if out.length() > 0 {
        errs = errs.appending(fmt::errorf("Unmatched Errors:"))
        for err_line in out {
            errs = errs.appending(fmt::errorf("%s", err_line))
        }
    }
    if errs.length() == 0 {
        return nil
    }
    if errs.length() == 1 {
        return errs[0]
    }
    let mutable buf = strings::Builder {}
    fmt::fprintf(&buf, "\n")
    for err in errs {
        fmt::fprintf(&buf, "%s\n", err.error())
    }
    return errors::new(buf.string())
}

function split_output(out: string, want_auto: boolean) -> [string] {
    let mutable res: [string] = nil
    for line in strings::split(out, "\n") {
        line = strings::trim_suffix(line, "\r")
        if strings::has_prefix(line, "\t") {
            res[res.length() - 1] += "\n" + line
        } else if strings::has_prefix(line, "go tool") or strings::has_prefix(line, "#") or (not want_auto and strings::has_prefix(line, "<autogenerated>")) {
            continue
        } else if strings::trim_space(line) != "" {
            res = res.appending(line)
        }
    }
    return res
}

// match_prefix reports whether s starts with file name prefix followed by a :,
// and possibly preceded by a directory name.
function match_prefix(mutable s: string, prefix: string) -> boolean {
    let i = strings::index(s, ":")
    if i < 0 {
        return false
    }
    let j = strings::last_index(s[..<i], "/")
    s = s[j + 1..]
    if s.length() <= prefix.length() or s[..<prefix.length()] != prefix {
        return false
    }
    if s[prefix.length()] == ':' {
        return true
    }
    return false
}

function partition_strings(prefix: string, strs: [string]) -> ([string], [string]) {
    let mutable matched: [string] = nil
    let mutable unmatched: [string] = nil
    for s in strs {
        if match_prefix(s, prefix) {
            matched = matched.appending(s)
        } else {
            unmatched = unmatched.appending(s)
        }
    }
    return (matched, unmatched)
}

struct WantedError {
    re_str: string,
    re: &regexp::Regexp,
    line_num: integer,
    auto: boolean,
    file: string,
    prefix: string,
}

let mutable err_rx = regexp::must_compile("// (?:GC_)?ERROR(NEXT)? (.*)")

let mutable err_auto_rx = regexp::must_compile("// (?:GC_)?ERRORAUTO(NEXT)? (.*)")

let mutable err_quotes_rx = regexp::must_compile("\"([^\"]*)\"")

let mutable line_rx = regexp::must_compile("LINE(([+-])(\\d+))?")

// wanted_errors parses expected errors from comments in a file.
function wanted_errors(file: string, short: string) -> [WantedError] {
    let mutable errs: [WantedError] = nil
    let mutable cache = ({string: &regexp::Regexp})::new()
    let (src, err) = os::read_file(file)
    if err != nil {
        log::fatal(err)
    }
    for (i, line) in strings::split(src as string, "\n") {
        let mutable line_num = i + 1
        if strings::contains(line, "////") {
            continue
        }
        let mutable auto: boolean = false
        let mutable m = err_auto_rx.find_string_submatch(line)
        if m != nil {
            auto = true
        } else {
            m = err_rx.find_string_submatch(line)
        }
        if m == nil {
            continue
        }
        if m[1] == "NEXT" {
            line_num += 1
        }
        let all = m[2]
        let mm = err_quotes_rx.find_all_string_submatch(all, -1)
        if mm == nil {
            log::fatalf("%s:%d: invalid errchk line: %s", file, line_num, line)
        }
        for m in mm {
            let mutable replaced_once = false
            let rx = line_rx.replace_all_string_func(m[1], function(m: string) -> string {
                if replaced_once {
                    return m
                }
                replaced_once = true
                let mutable n = line_num
                if strings::has_prefix(m, "LINE+") {
                    let (delta, _) = strconv::atoi(m[5..])
                    n += delta
                } else if strings::has_prefix(m, "LINE-") {
                    let (delta, _) = strconv::atoi(m[5..])
                    n -= delta
                }
                return fmt::sprintf("%s:%d", short, n)
            })
            let mutable re = cache[rx]
            if re == nil {
                let mutable err: Error = nil
                (re, err) = regexp::compile(rx)
                if err != nil {
                    log::fatalf("%s:%d: invalid regexp \"%#q\" in ERROR line: %v", file, line_num, rx, err)
                }
                cache[rx] = re
            }
            let prefix = fmt::sprintf("%s:%d", short, line_num)
            errs = errs.appending(WantedError { re_str: rx, re: re, prefix: prefix, auto: auto, line_num: line_num, file: short })
        }
    }
    return errs
}
