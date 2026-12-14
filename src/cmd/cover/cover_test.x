// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cover/cover_test.go
module main_test

import bufio
import bytes
import cmd.cover as cmdcover
import cmp
import flag
import fmt
import go.ast
import go.parser
import go.token
import internal.testenv
import log
import os
import os.exec
import path.filepath
import regexp
import slices
import strconv
import strings
import sync
import testing

// Data directory, also the package directory for the test.
const TESTDATA = "testdata"

// testcover returns the path to the cmd/cover binary that we are going to
// test. At one point this was created via "go build"; we now reuse the unit
// test executable itself.
function testcover(t: testing::TB) -> string {
    return testenv::executable(t)
}

// test_temp_dir is a temporary directory created in TestMain.
let mutable test_temp_dir: string = ""

// If set, this will preserve all the tmpdir files from the test run.
let debug = flag::bool("debug", false, "keep tmpdir files for debugging")

// test_main used here so that we can leverage the test executable
// itself as a cmd/cover executable; compare to similar usage in
// the cmd/go tests.
export function test_main(mutable m: &testing::M) {
    if os::getenv("CMDCOVER_TOOLEXEC") != "" {
        let tool = strings::trim_suffix(filepath::base(os::args[1]), ".exe")
        if tool == "cover" {
            os::args = os::args[1..]
            cmdcover::main()
        } else {
            let mutable cmd = exec::command(os::args[1], os::args[2..]...)
            cmd.stdout = os::stdout
            cmd.stderr = os::stderr
            {
                let err = cmd.run()
                if err != nil {
                    os::exit(1)
                }
            }
        }
        os::exit(0)
    }
    if os::getenv("CMDCOVER_TEST_RUN_MAIN") != "" {
        cmdcover::main()
        os::exit(0)
    }
    flag::parse()
    let (top_tmpdir, err) = os::mkdir_temp("", "cmd-cover-test-")
    if err != nil {
        log::fatal(err)
    }
    test_temp_dir = top_tmpdir
    if not (*debug) {
        defer os::remove_all(top_tmpdir)
    } else {
        fmt::fprintf(os::stderr, "debug: preserving tmpdir %s\n", top_tmpdir)
    }
    os::setenv("CMDCOVER_TEST_RUN_MAIN", "normal")
    m.run()
}

let mutable tdmu = sync::Mutex {}

let mutable tdcount: integer = 0

function temp_dir(mutable t: &testing::T) -> string {
    tdmu.lock()
    let dir = filepath::join(test_temp_dir, fmt::sprintf("%03d", tdcount))
    tdcount += 1
    {
        let err = os::mkdir(dir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer tdmu.unlock()
    return dir
}

// test_cover_with_tool_exec runs a set of subtests that all make use of a
// "-toolexec" wrapper program to invoke the cover test executable
// itself via "go test -cover".
export function test_cover_with_tool_exec(mutable t: &testing::T) {
    let toolexec_arg = "-toolexec=" + testcover(t)
    t.run("CoverHTML", function(t: &testing::T) {
        test_cover_html(t, toolexec_arg)
    })
    t.run("HtmlUnformatted", function(t: &testing::T) {
        test_html_unformatted(t, toolexec_arg)
    })
    t.run("FuncWithDuplicateLines", function(t: &testing::T) {
        test_func_with_duplicate_lines(t, toolexec_arg)
    })
    t.run("MissingTrailingNewlineIssue58370", function(t: &testing::T) {
        test_missing_trailing_newline_issue58370(t, toolexec_arg)
    })
}

// Execute this command sequence:
// replace the word LINE with the line number < testdata/test.go > testdata/test_line.go
// testcover -mode=count -var=CoverTest -o ./testdata/test_cover.go testdata/test_line.go
// go run ./testdata/main.go ./testdata/test.go
export function test_cover(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    t.parallel()
    let dir = temp_dir(t)
    let test_test = filepath::join(TESTDATA, "test.go")
    let (mutable file, mutable err) = os::read_file(test_test)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable lines = bytes::split(file, "\n" as [byte])
    for (i, line) in lines {
        lines[i] = bytes::replace_all(line, "LINE" as [byte], fmt::sprint(i + 1) as [byte])
    }
    lines = lines.appending_all([
        "func unFormatted() {" as [byte], "\tif true {" as [byte], "\t}else{" as [byte],
        "\t}" as [byte], "}" as [byte]
    ])
    lines = lines.appending("func unFormatted2(b bool) {if b{}else{}}" as [byte])
    let cover_input = filepath::join(dir, "test_line.go")
    {
        let err = os::write_file(cover_input, bytes::join(lines, "\n" as [byte]), 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let cover_output = filepath::join(dir, "test_cover.go")
    let mutable cmd = testenv::command(t, testcover(t), "-mode=count", "-var=thisNameMustBeVeryLongToCauseOverflowOfCounterIncrementStatementOntoNextLineForTest", "-o", cover_output, cover_input)
    run(cmd, t)
    cmd = testenv::command(t, testcover(t), "-mode=set", "-var=Not_an-identifier", "-o", cover_output, cover_input)
    err = cmd.run()
    if err == nil {
        t.common.error("Expected cover to fail with an error")
    }
    let test_main = filepath::join(TESTDATA, "main.go")
    let mutable b: [byte] = nil
    (b, err) = os::read_file(test_main)
    if err != nil {
        t.common.fatal(err)
    }
    let tmp_test_main = filepath::join(dir, "main.go")
    {
        let err = os::write_file(tmp_test_main, b, 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "run", tmp_test_main, cover_output)
    run(cmd, t)
    (file, err) = os::read_file(cover_output)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (got, err) = regexp::match_string(".*\n//go:nosplit\nfunc someFunction().*", file as string)
        if err != nil or not got {
            t.common.error("misplaced compiler directive")
        }
    }
    {
        let (got, err) = regexp::match_string(".*go\\:linkname some\\_name some\\_name.*", file as string)
        if err != nil or not got {
            t.common.error("'go:linkname' compiler directive not found")
        }
    }
    let c = ".*// This comment didn't appear in generated go code.*"
    {
        let (got, err) = regexp::match_string(c, file as string)
        if err != nil or not got {
            t.common.errorf("non compiler directive comment %q not found", c)
        }
    }
}

// test_directives checks that compiler directives are preserved and positioned
// correctly. Directives that occur before top-level declarations should remain
// above those declarations, even if they are not part of the block of
// documentation comments.
export function test_directives(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    t.parallel()
    let test_directives = filepath::join(TESTDATA, "directives.go")
    let (source, mutable err) = os::read_file(test_directives)
    if err != nil {
        t.common.fatal(err)
    }
    let source_directives = find_directives(source)
    let mutable cmd = testenv::command(t, testcover(t), "-mode=atomic", test_directives)
    cmd.stderr = os::stderr
    let mutable output: [byte] = nil
    (output, err) = cmd.output()
    if err != nil {
        t.common.fatal(err)
    }
    let output_directives = find_directives(output)
    let mutable found_directive = ({string: boolean})::new()
    for p in source_directives {
        found_directive[p.name] = false
    }
    for p in output_directives {
        {
            let (found, ok) = found_directive[p.name]
            if not ok {
                t.common.errorf("unexpected directive in output: %s", p.text)
            } else if found {
                t.common.errorf("directive found multiple times in output: %s", p.text)
            }
        }
        found_directive[p.name] = true
    }
    for (name, found) in found_directive {
        if not found {
            t.common.errorf("missing directive: %s", name)
        }
    }
    let mutable fset = token::new_file_set()
    let mutable ast_file: &ast::File = nil
    (ast_file, err) = parser::parse_file(fset, test_directives, output, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable prev_end = 0
    for decl in ast_file.decls {
        let mutable name: string = ""
        when decl is {
            &ast::FuncDecl as d => {
                name = d.name.name
            }
            &ast::GenDecl as d => {
                if d.specs.length() == 0 {
                    name = "_empty"
                } else {
                    {
                        let (spec, ok) = try_as<&ast::TypeSpec>(d.specs[0])
                        if ok {
                            name = spec.name.name
                        }
                    }
                }
            }
        }
        let pos = fset.position(decl.pos()).offset
        let end = fset.position(decl.end()).offset
        if name == "" {
            prev_end = end
            continue
        }
        for p in output_directives {
            if not strings::has_prefix(p.name, name) {
                continue
            }
            if p.offset < prev_end or pos < p.offset {
                t.common.errorf("directive %s does not appear before definition %s", p.text, name)
            }
        }
        prev_end = end
    }
}

struct DirectiveInfo {
    text: string,
    name: string,
    offset: integer,
}

function find_directives(source: [byte]) -> [DirectiveInfo] {
    let mutable directives: [DirectiveInfo] = nil
    let directive_prefix = "\n//go:" as [byte]
    let mutable offset = 0
    loop {
        let mutable i = bytes::index(source[offset..], directive_prefix)
        if i < 0 {
            break
        }
        i += 1
        let p = source[offset + i..]
        let mutable j = bytes::index_byte(p, '\n')
        if j < 0 {
            j = p.length()
        }
        let directive = DirectiveInfo { text: p[..<j] as string, name: p[directive_prefix.length() - 1..<j] as string, offset: offset + i }
        directives = directives.appending(directive)
        offset += i + j
    }
    return directives
}

// Makes sure that `cover -func=profile.cov` reports accurate coverage.
// Issue #20515.
export function test_cover_func(mutable t: &testing::T) {
    let cover_profile = filepath::join(TESTDATA, "profile.cov")
    let mutable cmd = testenv::command(t, testcover(t), "-func", cover_profile)
    let (out, err) = cmd.output()
    if err != nil {
        {
            let (ee, ok) = try_as<&exec::ExitError>(err)
            if ok {
                t.common.logf("%s", ee.stderr)
            }
        }
        t.common.fatal(err)
    }
    {
        let (got, err) = regexp::match(".*total:.*100.0.*", out)
        if err != nil or not got {
            t.common.logf("%s", out)
            t.common.errorf("invalid coverage counts. got=(%v, %v); want=(true; nil)", got, err)
        }
    }
}

// Check that cover produces correct HTML.
// Issue #25767.
function test_cover_html(mutable t: &testing::T, toolexec_arg: string) {
    testenv::must_have_go_run(t)
    let dir = temp_dir(t)
    t.parallel()
    let html_profile = filepath::join(dir, "html.cov")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "test", toolexec_arg, "-coverprofile", html_profile, "cmd/cover/testdata/html")
    cmd.env = cmd.environ().appending("CMDCOVER_TOOLEXEC=true")
    run(cmd, t)
    let html_html = filepath::join(dir, "html.html")
    cmd = testenv::command(t, testcover(t), "-html", html_profile, "-o", html_html)
    run(cmd, t)
    let (entire_html, mutable err) = os::read_file(html_html)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable out = strings::Builder {}
    let mutable scan = bufio::new_scanner(bytes::new_reader(entire_html))
    let mutable in = false
    while scan.scan() {
        let line = scan.text()
        if strings::contains(line, "// START") {
            in = true
        }
        if in {
            fmt::fprintln(&out, line)
        }
        if strings::contains(line, "// END") {
            in = false
        }
    }
    if scan.err() != nil {
        t.common.error(scan.err())
    }
    let html_golden = filepath::join(TESTDATA, "html", "html.golden")
    let mutable golden: [byte] = nil
    (golden, err) = os::read_file(html_golden)
    if err != nil {
        t.common.fatalf("reading golden file: %v", err)
    }
    let golden_lines = strings::split(golden as string, "\n")
    let out_lines = strings::split(out.string(), "\n")
    for (i, golden_line) in golden_lines {
        if i >= out_lines.length() {
            t.common.fatalf("output shorter than golden; stops before line %d: %s\n", i + 1, golden_line)
        }
        golden_line = strings::join(strings::fields(golden_line), " ")
        let out_line = strings::join(strings::fields(out_lines[i]), " ")
        if out_line != golden_line {
            t.common.fatalf("line %d differs: got:\n\t%s\nwant:\n\t%s", i + 1, out_line, golden_line)
        }
    }
    if golden_lines.length() != out_lines.length() {
        t.common.fatalf("output longer than golden; first extra output line %d: %q\n", golden_lines.length() + 1, out_lines[golden_lines.length()])
    }
}

// Test HTML processing with a source file not run through gofmt.
// Issue #27350.
function test_html_unformatted(mutable t: &testing::T, toolexec_arg: string) {
    testenv::must_have_go_run(t)
    let dir = temp_dir(t)
    t.parallel()
    let html_u_dir = filepath::join(dir, "htmlunformatted")
    let html_u = filepath::join(html_u_dir, "htmlunformatted.go")
    let html_u_test = filepath::join(html_u_dir, "htmlunformatted_test.go")
    let html_u_profile = filepath::join(html_u_dir, "htmlunformatted.cov")
    let html_uhtml = filepath::join(html_u_dir, "htmlunformatted.html")
    {
        let err = os::mkdir(html_u_dir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(html_u_dir, "go.mod"), "module htmlunformatted\n" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    const HTML_U_CONTENTS = "\npackage htmlunformatted\n\nvar g int\n\nfunc F() {\n//line x.go:1\n\t{ { F(); goto lab } }\nlab:\n}"
    const HTML_U_TEST_CONTENTS = "package htmlunformatted"
    {
        let err = os::write_file(html_u, HTML_U_CONTENTS as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(html_u_test, HTML_U_TEST_CONTENTS as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "test", "-test.v", toolexec_arg, "-covermode=count", "-coverprofile", html_u_profile)
    cmd.env = cmd.environ().appending("CMDCOVER_TOOLEXEC=true")
    cmd.dir = html_u_dir
    run(cmd, t)
    cmd = testenv::command(t, testcover(t), "-html", html_u_profile, "-o", html_uhtml)
    cmd.dir = html_u_dir
    run(cmd, t)
}

// LINE_DUP_CONTENTS becomes linedup.go in testFuncWithDuplicateLines.
const LINE_DUP_CONTENTS = "\npackage linedup\n\nvar G int\n\nfunc LineDup(c int) {\n\tfor i := 0; i < c; i++ {\n//line ld.go:100\n\t\tif i % 2 == 0 {\n\t\t\tG++\n\t\t}\n\t\tif i % 3 == 0 {\n\t\t\tG++; G++\n\t\t}\n//line ld.go:100\n\t\tif i % 4 == 0 {\n\t\t\tG++; G++; G++\n\t\t}\n\t\tif i % 5 == 0 {\n\t\t\tG++; G++; G++; G++\n\t\t}\n\t}\n}\n"

// LINE_DUP_TEST_CONTENTS becomes linedup_test.go in testFuncWithDuplicateLines.
const LINE_DUP_TEST_CONTENTS = "\npackage linedup\n\nimport \"testing\"\n\nfunc TestLineDup(t *testing.T) {\n\tLineDup(100)\n}\n"

// Test -func with duplicate //line directives with different numbers
// of statements.
function test_func_with_duplicate_lines(mutable t: &testing::T, toolexec_arg: string) {
    testenv::must_have_go_run(t)
    let dir = temp_dir(t)
    t.parallel()
    let line_dup_dir = filepath::join(dir, "linedup")
    let line_dup_go = filepath::join(line_dup_dir, "linedup.go")
    let line_dup_test_go = filepath::join(line_dup_dir, "linedup_test.go")
    let line_dup_profile = filepath::join(line_dup_dir, "linedup.out")
    {
        let err = os::mkdir(line_dup_dir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(line_dup_dir, "go.mod"), "module linedup\n" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(line_dup_go, LINE_DUP_CONTENTS as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(line_dup_test_go, LINE_DUP_TEST_CONTENTS as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "test", toolexec_arg, "-cover", "-covermode", "count", "-coverprofile", line_dup_profile)
    cmd.env = cmd.environ().appending("CMDCOVER_TOOLEXEC=true")
    cmd.dir = line_dup_dir
    run(cmd, t)
    cmd = testenv::command(t, testcover(t), "-func", line_dup_profile)
    cmd.dir = line_dup_dir
    run(cmd, t)
}

function run(mutable c: &exec::Cmd, mutable t: &testing::T) {
    t.common.helper()
    t.common.log("running", c.args)
    let (out, err) = c.combined_output()
    if out.length() > 0 {
        t.common.logf("%s", out)
    }
    if err != nil {
        t.common.fatal(err)
    }
}

function run_expecting_error(mutable c: &exec::Cmd, mutable t: &testing::T) -> string {
    t.common.helper()
    t.common.log("running", c.args)
    let (out, err) = c.combined_output()
    if err == nil {
        return fmt::sprintf("unexpected pass for %+v", c.args)
    }
    return out as string
}

// Test instrumentation of package that ends before an expected
// trailing newline following package clause. Issue #58370.
function test_missing_trailing_newline_issue58370(mutable t: &testing::T, toolexec_arg: string) {
    testenv::must_have_go_build(t)
    let dir = temp_dir(t)
    t.parallel()
    let noeol_dir = filepath::join(dir, "issue58370")
    let noeol_go = filepath::join(noeol_dir, "noeol.go")
    let noeol_test_go = filepath::join(noeol_dir, "noeol_test.go")
    {
        let err = os::mkdir(noeol_dir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(noeol_dir, "go.mod"), "module noeol\n" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    const NOEOL_CONTENTS = "package noeol"
    {
        let err = os::write_file(noeol_go, NOEOL_CONTENTS as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    const NOEOL_TEST_CONTENTS = "\npackage noeol\nimport \"testing\"\nfunc TestCoverage(t *testing.T) { }\n"
    {
        let err = os::write_file(noeol_test_go, NOEOL_TEST_CONTENTS as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "test", toolexec_arg, "-covermode", "atomic")
    cmd.env = cmd.environ().appending("CMDCOVER_TOOLEXEC=true")
    cmd.dir = noeol_dir
    run(cmd, t)
}

export function test_src_path_with_newline(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    t.parallel()
    let src_path = t.common.temp_dir() + (filepath::SEPARATOR as string) + "\npackage main\nfunc main() { panic(string([]rune{'u', 'h', '-', 'o', 'h'}))\n/*/main.go"
    let main_src = " package main\n\nfunc main() {\n\t/* nothing here */\n\tprintln(\"ok\")\n}\n"
    {
        let err = os::mkdir_all(filepath::dir(src_path), 0o777)
        if err != nil {
            t.common.skipf("creating directory with bogus path: %v", err)
        }
    }
    {
        let err = os::write_file(src_path, main_src as [byte], 0o666)
        if err != nil {
            t.common.skipf("writing file with bogus directory: %v", err)
        }
    }
    let mutable cmd = testenv::command(t, testcover(t), "-mode=atomic", src_path)
    cmd.stderr = &bytes::Buffer {}
    let (out, err) = cmd.output()
    t.common.logf("%v:\n%s", cmd, out)
    t.common.logf("stderr:\n%s", cmd.stderr)
    if err == nil {
        t.common.errorf("unexpected success; want failure due to newline in file path")
    }
}

export function test_alignment(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    t.parallel()
    let cmd = testenv::command(t, testenv::go_tool_path(t), "test", "-cover", filepath::join(TESTDATA, "align.go"), filepath::join(TESTDATA, "align_test.go"))
    run(cmd, t)
}

// LineRange represents a coverage range as a pair of line numbers (1-indexed, inclusive).
struct LineRange {
    start: integer,
    end: integer,
}

// parse_brackets strips bracket markers (U+00AB «, U+00BB ») from src,
// returning the cleaned Go source and a list of expected coverage ranges
// as line number pairs (1-indexed, inclusive).
function parse_brackets(src: [byte]) -> ([byte], [LineRange]) {
    const OPEN = "\u00ab"
    const CLOSE = "\u00bb"
    let mutable cleaned: [byte] = nil
    let mutable ranges: [LineRange] = nil
    let mutable stack: [integer] = nil
    let mutable i = 0
    while i < src.length() {
        if bytes::has_prefix(src[i..], OPEN as [byte]) {
            stack = stack.appending(cleaned.length())
            i += OPEN.length()
        } else if bytes::has_prefix(src[i..], CLOSE as [byte]) {
            if stack.length() == 0 {
                panic("unmatched close bracket at offset " + strconv::itoa(i))
            }
            let start_pos = stack[stack.length() - 1]
            stack = stack[..<stack.length() - 1]
            let end_pos = cleaned.length()
            let start_line = 1 + bytes::count(cleaned[..<start_pos], ['\n'])
            let mutable end_line = 1 + bytes::count(cleaned[..<end_pos], ['\n'])
            if end_pos > 0 and cleaned[end_pos - 1] == '\n' {
                end_line -= 1
            }
            if end_line < start_line {
                end_line = start_line
            }
            ranges = ranges.appending(LineRange { start: start_line, end: end_line })
            i += CLOSE.length()
        } else {
            cleaned = cleaned.appending(src[i])
            i += 1
        }
    }
    if stack.length() != 0 {
        panic("unmatched open bracket(s)")
    }
    return (cleaned, ranges)
}

// cover_ranges runs the cover tool on src and returns the coverage ranges
// as line number pairs (1-indexed, inclusive).
function cover_ranges(mutable t: &testing::T, src: [byte]) -> [LineRange] {
    t.common.helper()
    let tmpdir = t.common.temp_dir()
    let src_path = filepath::join(tmpdir, "test.go")
    {
        let err = os::write_file(src_path, src, 0o666)
        if err != nil {
            t.common.fatalf("writing test file: %v", err)
        }
    }
    let mutable cmd = testenv::command(t, testcover(t), "-mode=set", src_path)
    let (out, err) = cmd.output()
    if err != nil {
        t.common.fatalf("cover failed: %v\nOutput: %s", err, out)
    }
    let mutable out_str = out as string
    {
        let (_, after, ok) = strings::cut(out_str, "\n")
        if ok {
            out_str = after
        }
    }
    let mutable re = regexp::must_compile("(\\d+), (\\d+), (0x[0-9a-f]+), // \\[\\d+\\]")
    let matches = re.find_all_string_submatch(out_str, -1)
    let mutable result: [LineRange] = nil
    for m in matches {
        let (start_line, _) = strconv::atoi(m[1])
        let (mutable end_line, _) = strconv::atoi(m[2])
        let mutable packed: integer = 0
        fmt::sscanf(m[3], "0x%x", &packed)
        let end_col = (packed >> 16) & 0xFFFF
        let start_col = packed & 0xFFFF
        if start_line == end_line and start_col == end_col {
            continue
        }
        if end_col == 1 and end_line > start_line {
            end_line -= 1
        }
        result = result.appending(LineRange { start: start_line, end: end_line })
    }
    return result
}

// compare_ranges is a test helper that compares got and want line ranges.
// Both slices are sorted before comparison since the cover tool's output
// order (AST walk order) may differ from source order (marker order).
function compare_ranges(mutable t: &testing::T, src: [byte], got: [LineRange], want: [LineRange]) {
    t.common.helper()
    let lines = strings::split(src as string, "\n")
    let snippet = function(r: LineRange) -> string {
        let mutable start = r.start - 1
        let mutable end = r.end
        if start < 0 {
            start = 0
        }
        if end > lines.length() {
            end = lines.length()
        }
        let mutable s = strings::join(lines[start..<end], "\n")
        if s.length() > 120 {
            s = s[..<117] + "..."
        }
        return s
    }
    let sort_ranges = function(rs: [LineRange]) -> [LineRange] {
        let s = (nil as [LineRange]).extend(rs)
        slices::sort_func(s, function(a: LineRange, b: LineRange) -> integer {
            {
                let c = cmp::compare(a.start, b.start)
                if c != 0 {
                    return c
                }
            }
            return cmp::compare(a.end, b.end)
        })
        return s
    }
    let got_sorted = sort_ranges(got)
    let want_sorted = sort_ranges(want)
    if got_sorted.length() != want_sorted.length() {
        t.common.errorf("got %d ranges, want %d", got_sorted.length(), want_sorted.length())
        for (i, r) in got_sorted {
            t.common.logf("  got[%d]: lines %d-%d %q", i, r.start, r.end, snippet(r))
        }
        for (i, r) in want_sorted {
            t.common.logf("  want[%d]: lines %d-%d %q", i, r.start, r.end, snippet(r))
        }
        return
    }
    for i in 0..<want_sorted.length() {
        if got_sorted[i] != want_sorted[i] {
            t.common.errorf("range %d: got lines %d-%d %q, want lines %d-%d %q", i, got_sorted[i].start, got_sorted[i].end, snippet(got_sorted[i]), want_sorted[i].start, want_sorted[i].end, snippet(want_sorted[i]))
        }
    }
}

// test_commented_out_code_exclusion tests that comment-only and blank lines
// are excluded from coverage ranges using a bracket-marker testdata file.
export function test_commented_out_code_exclusion(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let (marked_src, err) = os::read_file(filepath::join(TESTDATA, "ranges", "ranges.go"))
    if err != nil {
        t.common.fatal(err)
    }
    let (src, want) = parse_brackets(marked_src)
    let got = cover_ranges(t, src)
    compare_ranges(t, src, got, want)
}

// test_line_directive verifies that //line directives don't affect coverage
//line number calculations (we use physical lines, not remapped ones).
export function test_line_directive(t: &testing::T) {
    testenv::must_have_go_build(t)
    let test_src = "package main\n\nimport \"fmt\"\n\nfunc main() {\n\t//line other.go:100\n«\tx := 1\n»\t// comment that should be excluded\n«\ty := 2\n»\t//line other.go:200\n«\tfmt.Println(x, y)\n»}"
    let (src, want) = parse_brackets(test_src as [byte])
    let got = cover_ranges(t, src)
    compare_ranges(t, src, got, want)
}

// test_comment_exclusion_basic is a simple test verifying that a comment splits
// a single block into two separate coverage ranges.
export function test_comment_exclusion_basic(t: &testing::T) {
    testenv::must_have_go_build(t)
    let test_src = "package main\n\nfunc main() {\n«\tx := 1\n»\t// this comment should split the block\n«\ty := 2\n»}"
    let (src, want) = parse_brackets(test_src as [byte])
    let got = cover_ranges(t, src)
    compare_ranges(t, src, got, want)
}

// test_statement_counts_after_comment_split verifies that splitting a basic block
// at blank or comment-only lines preserves the statement count of the block.
export function test_statement_counts_after_comment_split(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let src = "package main\n\nfunc main() {\n\ta := 1\n\tb := 2\n\n\tc := 3\n\td := 4\n\n\tif a == 0 {\n\t\treturn\n\t}\n\n\tprintln(a + b + c + d)\n}" as [byte]
    let tmpdir = t.common.temp_dir()
    let src_path = filepath::join(tmpdir, "test.go")
    {
        let err = os::write_file(src_path, src, 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, testcover(t), "-mode=set", src_path)
    let (out, err) = cmd.output()
    if err != nil {
        t.common.fatalf("cover failed: %v\nOutput: %s", err, out)
    }
    let mutable re = regexp::must_compile("(?s)NumStmt: \\[\\d+\\]uint16\\{(.*?)\\n\\t\\}")
    let m = re.find_submatch(out)
    if m == nil {
        t.common.fatalf("NumStmt array not found in output:\n%s", out)
    }
    let mutable got: [integer] = nil
    for entry in regexp::must_compile("(?m)^\\s*(\\d+),").find_all_submatch(m[1], -1) {
        let (n, err) = strconv::atoi(entry[1] as string)
        if err != nil {
            t.common.fatal(err)
        }
        got = got.appending(n)
    }
    let want = [2, 2, 1, 1, 1]
    if not slices::equal(got, want) {
        t.common.errorf("NumStmt = %v, want %v", got, want)
    }
}
