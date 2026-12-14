// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/ioutil/tempfile_test.go
module ioutil_test

import io.fs
import io.ioutil as .
import os
import path.filepath
import regexp
import strings
import testing

export function test_temp_file(mutable t: &testing::T) {
    let (dir, mutable err) = temp_dir("", "TestTempFile_BadDir")
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove_all(dir)
    let nonexistent_dir = filepath::join(dir, "_not_exists_")
    let mutable f: &os::File = nil
    (f, err) = temp_file(nonexistent_dir, "foo")
    if f != nil or err == nil {
        t.common.errorf("TempFile(%q, `foo`) = %v, %v", nonexistent_dir, f, err)
    }
}

export function test_temp_file_pattern(mutable t: &testing::T) {
    let tests: [struct { pattern: string, prefix: string, suffix: string }] = [struct { pattern: string, prefix: string, suffix: string } { pattern: "ioutil_test", prefix: "ioutil_test", suffix: "" }, struct { pattern: string, prefix: string, suffix: string } { pattern: "ioutil_test*", prefix: "ioutil_test", suffix: "" }, struct { pattern: string, prefix: string, suffix: string } { pattern: "ioutil_test*xyz", prefix: "ioutil_test", suffix: "xyz" }]
    for test in tests {
        let (mutable f, err) = temp_file("", test.pattern)
        if err != nil {
            t.common.errorf("TempFile(..., %q) error: %v", test.pattern, err)
            continue
        }
        defer os::remove(f.name())
        let base = filepath::base(f.name())
        f.close()
        if not (strings::has_prefix(base, test.prefix) and strings::has_suffix(base, test.suffix)) {
            t.common.errorf("TempFile pattern %q created bad name %q; want prefix %q & suffix %q", test.pattern, base, test.prefix, test.suffix)
        }
    }
}

// This string is from os.errPatternHasSeparator.
const PATTERN_HAS_SEPARATOR = "pattern contains path separator"

export function test_temp_file_bad_pattern(mutable t: &testing::T) {
    let (tmp_dir, err) = temp_dir("", t.common.name())
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove_all(tmp_dir)
    const SEP = os::PATH_SEPARATOR as string
    let tests: [struct { pattern: string, want_err: boolean }] = [
        struct { pattern: string, want_err: boolean } { pattern: "ioutil*test", want_err: false },
        struct { pattern: string, want_err: boolean } { pattern: "ioutil_test*foo", want_err: false },
        struct { pattern: string, want_err: boolean } { pattern: "ioutil_test" + SEP + "foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "ioutil_test*" + SEP + "foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "ioutil_test" + SEP + "*foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: SEP + "ioutil_test" + SEP + "*foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "ioutil_test*foo" + SEP, want_err: true }
    ]
    for tt in tests {
        t.run(tt.pattern, function(mutable t: &testing::T) {
            let (mutable tmpfile, err) = temp_file(tmp_dir, tt.pattern)
            defer function() {
                if tmpfile != nil {
                    tmpfile.close()
                }
            }()
            if tt.want_err {
                if err == nil {
                    t.common.errorf("Expected an error for pattern %q", tt.pattern)
                } else if not strings::contains(err.error(), PATTERN_HAS_SEPARATOR) {
                    t.common.errorf("Error mismatch: got %#v, want %q for pattern %q", err, PATTERN_HAS_SEPARATOR, tt.pattern)
                }
            } else if err != nil {
                t.common.errorf("Unexpected error %v for pattern %q", err, tt.pattern)
            }
        })
    }
}

export function test_temp_dir(mutable t: &testing::T) {
    let (name, err) = temp_dir("/_not_exists_", "foo")
    if name != "" or err == nil {
        t.common.errorf("TempDir(`/_not_exists_`, `foo`) = %v, %v", name, err)
    }
    let tests: [struct { pattern: string, want_prefix: string, want_suffix: string }] = [struct { pattern: string, want_prefix: string, want_suffix: string } { pattern: "ioutil_test", want_prefix: "ioutil_test", want_suffix: "" }, struct { pattern: string, want_prefix: string, want_suffix: string } { pattern: "ioutil_test*", want_prefix: "ioutil_test", want_suffix: "" }, struct { pattern: string, want_prefix: string, want_suffix: string } { pattern: "ioutil_test*xyz", want_prefix: "ioutil_test", want_suffix: "xyz" }]
    let dir = os::temp_dir()
    let run_test_temp_dir = function(mutable t: &testing::T, pattern: string, want_re_pat: string) {
        let (name, err) = temp_dir(dir, pattern)
        if name == "" or err != nil {
            t.common.fatalf("TempDir(dir, `ioutil_test`) = %v, %v", name, err)
        }
        defer os::remove(name)
        let mutable re = regexp::must_compile(want_re_pat)
        if not re.match_string(name) {
            t.common.errorf("TempDir(%q, %q) created bad name\n\t%q\ndid not match pattern\n\t%q", dir, pattern, name, want_re_pat)
        }
    }
    for tt in tests {
        t.run(tt.pattern, function(t: &testing::T) {
            let want_re_pat = "^" + regexp::quote_meta(filepath::join(dir, tt.want_prefix)) + "[0-9]+" + regexp::quote_meta(tt.want_suffix) + "$"
            run_test_temp_dir(t, tt.pattern, want_re_pat)
        })
    }
    t.run("*xyz", function(t: &testing::T) {
        let want_re_pat = "^" + regexp::quote_meta(filepath::join(dir)) + regexp::quote_meta(filepath::SEPARATOR as string) + "[0-9]+xyz$"
        run_test_temp_dir(t, "*xyz", want_re_pat)
    })
}

// test that we return a nice error message if the dir argument to TempDir doesn't
// exist (or that it's empty and os.TempDir doesn't exist)
export function test_temp_dir_bad_dir(mutable t: &testing::T) {
    let (dir, mutable err) = temp_dir("", "TestTempDir_BadDir")
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove_all(dir)
    let bad_dir = filepath::join(dir, "not-exist")
    (_, err) = temp_dir(bad_dir, "foo")
    {
        let (pe, ok) = try_as<&fs::PathError>(err)
        if not ok or not os::is_not_exist(err) or pe.path != bad_dir {
            t.common.errorf("TempDir error = %#v; want PathError for path %q satisfying os.IsNotExist", err, bad_dir)
        }
    }
}

export function test_temp_dir_bad_pattern(mutable t: &testing::T) {
    let (tmp_dir, err) = temp_dir("", t.common.name())
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove_all(tmp_dir)
    const SEP = os::PATH_SEPARATOR as string
    let tests: [struct { pattern: string, want_err: boolean }] = [
        struct { pattern: string, want_err: boolean } { pattern: "ioutil*test", want_err: false },
        struct { pattern: string, want_err: boolean } { pattern: "ioutil_test*foo", want_err: false },
        struct { pattern: string, want_err: boolean } { pattern: "ioutil_test" + SEP + "foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "ioutil_test*" + SEP + "foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "ioutil_test" + SEP + "*foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: SEP + "ioutil_test" + SEP + "*foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "ioutil_test*foo" + SEP, want_err: true }
    ]
    for tt in tests {
        t.run(tt.pattern, function(mutable t: &testing::T) {
            let (_, err) = temp_dir(tmp_dir, tt.pattern)
            if tt.want_err {
                if err == nil {
                    t.common.errorf("Expected an error for pattern %q", tt.pattern)
                } else if not strings::contains(err.error(), PATTERN_HAS_SEPARATOR) {
                    t.common.errorf("Error mismatch: got %#v, want %q for pattern %q", err, PATTERN_HAS_SEPARATOR, tt.pattern)
                }
            } else if err != nil {
                t.common.errorf("Unexpected error %v for pattern %q", err, tt.pattern)
            }
        })
    }
}
