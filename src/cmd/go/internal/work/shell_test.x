// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/cmd/go/internal/work/shell_test.go
module work

import bytes
import internal.testenv
import strings
import testing
import unicode

export function fuzz_split_pkg_config_output(mutable f: &testing::F) {
    testenv::must_have_exec_path(f, "/bin/sh")
    f.add("$FOO" as [byte])
    f.add("\\$FOO" as [byte])
    f.add("${FOO}" as [byte])
    f.add("\\${FOO}" as [byte])
    f.add("$(/bin/false)" as [byte])
    f.add("\\$(/bin/false)" as [byte])
    f.add("$((0))" as [byte])
    f.add("\\$((0))" as [byte])
    f.add("unescaped space" as [byte])
    f.add("escaped\\ space" as [byte])
    f.add("\"unterminated quote" as [byte])
    f.add("'unterminated quote" as [byte])
    f.add("unterminated escape\\" as [byte])
    f.add("\"quote with unterminated escape\\" as [byte])
    f.add("'quoted \"double quotes\"'" as [byte])
    f.add("\"quoted 'single quotes'\"" as [byte])
    f.add("\"\\$0\"" as [byte])
    f.add("\"\\$\\0\"" as [byte])
    f.add("\"\\$\"" as [byte])
    f.add("\"\\$ \"" as [byte])
    f.add("-r:foo -L/usr/white\\ space/lib -lfoo\\ bar -lbar\\ baz" as [byte])
    f.add("-lextra\\ fun\\ arg\\\\" as [byte])
    f.add("\textra     whitespace\r" as [byte])
    f.add("     \r      " as [byte])
    f.add("\"-r:foo\" \"-L/usr/white space/lib\" \"-lfoo bar\" \"-lbar baz\"" as [byte])
    f.add("\"-lextra fun arg\\\\\"" as [byte])
    f.add("\"     \\r\\n\\      \"" as [byte])
    f.add("\"\"" as [byte])
    f.add("" as [byte])
    f.add("\"\\\\\"" as [byte])
    f.add("\"\\x\"" as [byte])
    f.add("\"\\\\x\"" as [byte])
    f.add("'\\\\'" as [byte])
    f.add("'\\x'" as [byte])
    f.add("\"\\\\x\"" as [byte])
    f.add("\\\n" as [byte])
    f.add("-fPIC -I/test/include/foo -DQUOTED='\"/test/share/doc\"'" as [byte])
    f.add("-fPIC -I/test/include/foo -DQUOTED=\"/test/share/doc\"" as [byte])
    f.add("-fPIC -I/test/include/foo -DQUOTED=\\\"/test/share/doc\\\"" as [byte])
    f.add("-fPIC -I/test/include/foo -DQUOTED='/test/share/doc'" as [byte])
    f.add("-DQUOTED='/te\\st/share/d\\oc'" as [byte])
    f.add("-Dhello=10 -Dworld=+32 -DDEFINED_FROM_PKG_CONFIG=hello\\ world" as [byte])
    f.add("\"broken\\\"\" \\\\\\a \"a\"" as [byte])
    f.add("\"     \\r\\n      " as [byte])
    f.add("\"-r:foo\" \"-L/usr/white space/lib \"-lfoo bar\" \"-lbar baz\"" as [byte])
    f.add("\"-lextra fun arg\\\\" as [byte])
    f.add("broken flag\\" as [byte])
    f.add("extra broken flag \\" as [byte])
    f.add("\\" as [byte])
    f.add("\"broken\\\"\" \"extra\" \\" as [byte])
    f.fuzz(function(mutable t: &testing::T, b: [byte]) {
        t.parallel()
        if bytes::contains_any(b, "*?[#~%\x00{}!") {
            t.common.skipf("skipping %#q: contains a sometimes-quoted character", b)
        }
        for c in b {
            if c > unicode::MAX_ASCII {
                t.common.skipf("skipping %#q: contains a non-ASCII character %q", b, c)
            }
            if not unicode::is_graphic(c as character) and not unicode::is_space(c as character) {
                t.common.skipf("skipping %#q: contains non-graphic character %q", b, c)
            }
        }
        let (args, mutable err) = split_pkg_config_output(b)
        if err != nil {
            t.common.logf("%#q: %v", b, err)
            return
        }
        t.common.logf("splitPkgConfigOutput(%#q) = %#q", b, args)
        if args.length() == 0 {
            t.common.skipf("skipping %#q: contains no arguments", b)
        }
        let mutable buf = strings::Builder {}
        for arg in args {
            buf.write_string(arg)
            buf.write_string("\n")
        }
        let want_out = buf.string()
        if strings::count(want_out, "\n") != args.length() + bytes::count(b, "\n" as [byte]) {
            t.common.skipf("skipping %#q: contains a bare newline", b)
        }
        let mutable cmd = testenv::command(t, "/bin/sh", "-c", "printf '%s\n' " + (b as string))
        cmd.env = cmd.environ().appending_all(["LC_ALL=POSIX", "POSIXLY_CORRECT=1"])
        cmd.stderr = &strings::Builder {}
        let mutable out: [byte] = nil
        (out, err) = cmd.output()
        if err != nil {
            t.common.fatalf("%#q: %v\n%s", cmd.args, err, cmd.stderr)
        }
        if out as string != want_out {
            t.common.logf("%#q:\n%#q", cmd.args, out)
            t.common.logf("want:\n%#q", want_out)
            t.common.errorf("parsed args do not match")
        }
    })
}
