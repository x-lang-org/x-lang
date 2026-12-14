// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/tempfile_test.go
module os_test

import errors
import io.fs
import os as .
import path.filepath
import regexp
import strings
import testing
import unsafe as _

//go:linkname test_create_temp os.TestCreateTemp
export function test_create_temp(mutable t: &testing::T) {
    t.parallel()
    let nonexistent_dir = filepath::join(t.temp_dir(), "_not_exists_")
    let (f, err) = create_temp(nonexistent_dir, "foo")
    if f != nil or err == nil {
        t.errorf("CreateTemp(%q, `foo`) = %v, %v", nonexistent_dir, f, err)
    }
}

//go:linkname test_create_temp_pattern os.TestCreateTempPattern
export function test_create_temp_pattern(mutable t: &testing::T) {
    t.parallel()
    let tests: [struct { pattern: string, prefix: string, suffix: string }] = [struct { pattern: string, prefix: string, suffix: string } { pattern: "tempfile_test", prefix: "tempfile_test", suffix: "" }, struct { pattern: string, prefix: string, suffix: string } { pattern: "tempfile_test*", prefix: "tempfile_test", suffix: "" }, struct { pattern: string, prefix: string, suffix: string } { pattern: "tempfile_test*xyz", prefix: "tempfile_test", suffix: "xyz" }]
    for test in tests {
        let (mutable f, err) = create_temp("", test.pattern)
        if err != nil {
            t.errorf("CreateTemp(..., %q) error: %v", test.pattern, err)
            continue
        }
        defer remove(f.name())
        let base = filepath::base(f.name())
        f.close()
        if not (strings::has_prefix(base, test.prefix) and strings::has_suffix(base, test.suffix)) {
            t.errorf("CreateTemp pattern %q created bad name %q; want prefix %q & suffix %q", test.pattern, base, test.prefix, test.suffix)
        }
    }
}

//go:linkname test_create_temp_bad_pattern os.TestCreateTempBadPattern
export function test_create_temp_bad_pattern(mutable t: &testing::T) {
    t.parallel()
    let tmp_dir = t.temp_dir()
    const SEP = PATH_SEPARATOR as string
    let tests: [struct { pattern: string, want_err: boolean }] = [
        struct { pattern: string, want_err: boolean } { pattern: "ioutil*test", want_err: false },
        struct { pattern: string, want_err: boolean } { pattern: "tempfile_test*foo", want_err: false },
        struct { pattern: string, want_err: boolean } { pattern: "tempfile_test" + SEP + "foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "tempfile_test*" + SEP + "foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "tempfile_test" + SEP + "*foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: SEP + "tempfile_test" + SEP + "*foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "tempfile_test*foo" + SEP, want_err: true }
    ]
    for tt in tests {
        t.run(tt.pattern, function(mutable t: &testing::T) {
            let (mutable tmpfile, err) = create_temp(tmp_dir, tt.pattern)
            if tmpfile != nil {
                defer tmpfile.close()
            }
            if tt.want_err {
                if err == nil {
                    t.errorf("CreateTemp(..., %#q) succeeded, expected error", tt.pattern)
                }
                if not errors::is(err, err_pattern_has_separator) {
                    t.errorf("CreateTemp(..., %#q): %v, expected ErrPatternHasSeparator", tt.pattern, err)
                }
            } else if err != nil {
                t.errorf("CreateTemp(..., %#q): %v", tt.pattern, err)
            }
        })
    }
}

//go:linkname test_mkdir_temp os.TestMkdirTemp
export function test_mkdir_temp(mutable t: &testing::T) {
    t.parallel()
    let (name, err) = mkdir_temp("/_not_exists_", "foo")
    if name != "" or err == nil {
        t.errorf("MkdirTemp(`/_not_exists_`, `foo`) = %v, %v", name, err)
    }
    let tests: [struct { pattern: string, want_prefix: string, want_suffix: string }] = [struct { pattern: string, want_prefix: string, want_suffix: string } { pattern: "tempfile_test", want_prefix: "tempfile_test", want_suffix: "" }, struct { pattern: string, want_prefix: string, want_suffix: string } { pattern: "tempfile_test*", want_prefix: "tempfile_test", want_suffix: "" }, struct { pattern: string, want_prefix: string, want_suffix: string } { pattern: "tempfile_test*xyz", want_prefix: "tempfile_test", want_suffix: "xyz" }]
    let dir = filepath::clean(temp_dir())
    let run_test_mkdir_temp = function(mutable t: &testing::T, pattern: string, want_re_pat: string) {
        let (name, err) = mkdir_temp(dir, pattern)
        if name == "" or err != nil {
            t.fatalf("MkdirTemp(dir, `tempfile_test`) = %v, %v", name, err)
        }
        defer remove(name)
        let mutable re = regexp::must_compile(want_re_pat)
        if not re.match_string(name) {
            t.errorf("MkdirTemp(%q, %q) created bad name\n\t%q\ndid not match pattern\n\t%q", dir, pattern, name, want_re_pat)
        }
    }
    for tt in tests {
        t.run(tt.pattern, function(t: &testing::T) {
            let want_re_pat = "^" + regexp::quote_meta(filepath::join(dir, tt.want_prefix)) + "[0-9]+" + regexp::quote_meta(tt.want_suffix) + "$"
            run_test_mkdir_temp(t, tt.pattern, want_re_pat)
        })
    }
    t.run("*xyz", function(t: &testing::T) {
        let want_re_pat = "^" + regexp::quote_meta(filepath::join(dir)) + regexp::quote_meta(filepath::SEPARATOR as string) + "[0-9]+xyz$"
        run_test_mkdir_temp(t, "*xyz", want_re_pat)
    })
}

//go:linkname test_mkdir_temp_bad_dir os.TestMkdirTempBadDir
// test that we return a nice error message if the dir argument to TempDir doesn't
// exist (or that it's empty and TempDir doesn't exist)
export function test_mkdir_temp_bad_dir(mutable t: &testing::T) {
    t.parallel()
    let bad_dir = filepath::join(t.temp_dir(), "not-exist")
    let (_, err) = mkdir_temp(bad_dir, "foo")
    {
        let (pe, ok) = try_as<&fs::PathError>(err)
        if not ok or not is_not_exist(err) or pe.path != bad_dir {
            t.errorf("TempDir error = %#v; want PathError for path %q satisfying IsNotExist", err, bad_dir)
        }
    }
}

//go:linkname test_mkdir_temp_bad_pattern os.TestMkdirTempBadPattern
export function test_mkdir_temp_bad_pattern(mutable t: &testing::T) {
    t.parallel()
    let tmp_dir = t.temp_dir()
    const SEP = PATH_SEPARATOR as string
    let tests: [struct { pattern: string, want_err: boolean }] = [
        struct { pattern: string, want_err: boolean } { pattern: "ioutil*test", want_err: false },
        struct { pattern: string, want_err: boolean } { pattern: "tempfile_test*foo", want_err: false },
        struct { pattern: string, want_err: boolean } { pattern: "tempfile_test" + SEP + "foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "tempfile_test*" + SEP + "foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "tempfile_test" + SEP + "*foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: SEP + "tempfile_test" + SEP + "*foo", want_err: true },
        struct { pattern: string, want_err: boolean } { pattern: "tempfile_test*foo" + SEP, want_err: true }
    ]
    for tt in tests {
        t.run(tt.pattern, function(mutable t: &testing::T) {
            let (_, err) = mkdir_temp(tmp_dir, tt.pattern)
            if tt.want_err {
                if err == nil {
                    t.errorf("MkdirTemp(..., %#q) succeeded, expected error", tt.pattern)
                }
                if not errors::is(err, err_pattern_has_separator) {
                    t.errorf("MkdirTemp(..., %#q): %v, expected ErrPatternHasSeparator", tt.pattern, err)
                }
            } else if err != nil {
                t.errorf("MkdirTemp(..., %#q): %v", tt.pattern, err)
            }
        })
    }
}
