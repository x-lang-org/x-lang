// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/root_test.go
module x509

import bytes
import fmt
import internal.testenv
import os
import path.filepath
import runtime
import slices
import strings
import testing

export function test_fallback_panic(mutable t: &testing::T) {
    defer function() {
        if recover() == nil {
            t.common.fatal("Multiple calls to SetFallbackRoots should panic")
        }
    }()
    set_fallback_roots(nil)
    set_fallback_roots(nil)
}

export function test_fallback(mutable t: &testing::T) {
    system_roots_pool()
    if system_roots != nil {
        let mutable original_system_roots = *system_roots
        defer function() {
            system_roots = &original_system_roots
        }()
    }
    let tests: [struct { name: string, system_roots: &CertPool, system_pool: boolean, pool_content: [&Certificate], force_fallback: boolean, returns_fallback: boolean }] = [struct { name: string, system_roots: &CertPool, system_pool: boolean, pool_content: [&Certificate], force_fallback: boolean, returns_fallback: boolean } { name: "nil systemRoots", returns_fallback: true }, struct { name: string, system_roots: &CertPool, system_pool: boolean, pool_content: [&Certificate], force_fallback: boolean, returns_fallback: boolean } { name: "empty systemRoots", system_roots: new_cert_pool(), returns_fallback: true }, struct { name: string, system_roots: &CertPool, system_pool: boolean, pool_content: [&Certificate], force_fallback: boolean, returns_fallback: boolean } { name: "empty systemRoots system pool", system_roots: new_cert_pool(), system_pool: true }, struct { name: string, system_roots: &CertPool, system_pool: boolean, pool_content: [&Certificate], force_fallback: boolean, returns_fallback: boolean } {
        name: "filled systemRoots system pool",
        system_roots: new_cert_pool(),
        pool_content: [&Certificate {}],
        system_pool: true,
    }, struct { name: string, system_roots: &CertPool, system_pool: boolean, pool_content: [&Certificate], force_fallback: boolean, returns_fallback: boolean } { name: "filled systemRoots", system_roots: new_cert_pool(), pool_content: [&Certificate {}] }, struct { name: string, system_roots: &CertPool, system_pool: boolean, pool_content: [&Certificate], force_fallback: boolean, returns_fallback: boolean } {
        name: "filled systemRoots, force fallback",
        system_roots: new_cert_pool(),
        pool_content: [&Certificate {}],
        force_fallback: true,
        returns_fallback: true,
    }, struct { name: string, system_roots: &CertPool, system_pool: boolean, pool_content: [&Certificate], force_fallback: boolean, returns_fallback: boolean } {
        name: "filled systemRoot system pool, force fallback",
        system_roots: new_cert_pool(),
        pool_content: [&Certificate {}],
        system_pool: true,
        force_fallback: true,
        returns_fallback: true,
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            use_fallback_roots = false
            fallbacks_set = false
            system_roots = tc.system_roots
            if system_roots != nil {
                system_roots.system_pool = tc.system_pool
            }
            for c in tc.pool_content {
                system_roots.add_cert(c)
            }
            if tc.force_fallback {
                t.setenv("GODEBUG", "x509usefallbackroots=1")
            } else {
                t.setenv("GODEBUG", "x509usefallbackroots=0")
            }
            let fallback_pool = new_cert_pool()
            set_fallback_roots(fallback_pool)
            let system_pool_is_fallback = system_roots == fallback_pool
            if tc.returns_fallback and not system_pool_is_fallback {
                t.common.error("systemRoots was not set to fallback pool")
            } else if not tc.returns_fallback and system_pool_is_fallback {
                t.common.error("systemRoots was set to fallback pool when it shouldn't have been")
            }
        })
    }
}

const TEST_DIR_CN = "test-dir"

const TEST_FILE = "test-file.crt"

const TEST_FILE_CN = "test-file"

const TEST_MISSING = "missing"

export function test_env_vars(mutable t: &testing::T) {
    let tmp_dir = t.common.temp_dir()
    let (test_cert, err) = os::read_file("testdata/test-dir.crt")
    if err != nil {
        t.common.fatalf("failed to read test cert: %s", err)
    }
    {
        let err = os::write_file(filepath::join(tmp_dir, TEST_FILE), test_cert, 0o644)
        if err != nil {
            t.common.fatalf("failed to write test cert: %s", err)
        }
    }
    let test_cases: [struct { name: string, file_env: string, dir_env: string, files: [string], dirs: [string], cns: [string] }] = [struct { name: string, file_env: string, dir_env: string, files: [string], dirs: [string], cns: [string] } {
        name: "override-defaults",
        file_env: TEST_MISSING,
        dir_env: TEST_MISSING,
        files: [TEST_FILE],
        dirs: [tmp_dir],
        cns: nil,
    }, struct { name: string, file_env: string, dir_env: string, files: [string], dirs: [string], cns: [string] } {
        name: "file",
        file_env: TEST_FILE,
        dir_env: "",
        files: nil,
        dirs: nil,
        cns: [TEST_FILE_CN],
    }, struct { name: string, file_env: string, dir_env: string, files: [string], dirs: [string], cns: [string] } {
        name: "dir",
        file_env: "",
        dir_env: tmp_dir,
        files: nil,
        dirs: nil,
        cns: [TEST_DIR_CN],
    }, struct { name: string, file_env: string, dir_env: string, files: [string], dirs: [string], cns: [string] } {
        name: "file+dir",
        file_env: TEST_FILE,
        dir_env: tmp_dir,
        files: nil,
        dirs: nil,
        cns: [TEST_FILE_CN, TEST_DIR_CN],
    }, struct { name: string, file_env: string, dir_env: string, files: [string], dirs: [string], cns: [string] } {
        name: "empty-fall-through",
        file_env: "",
        dir_env: "",
        files: [TEST_FILE],
        dirs: [tmp_dir],
        cns: [TEST_FILE_CN, TEST_DIR_CN],
    }]
    let orig_cert_files = cert_files
    let orig_cert_directories = cert_directories
    let orig_file = os::getenv(CERT_FILE_ENV)
    let orig_dir = os::getenv(CERT_DIR_ENV)
    defer function() {
        cert_files = orig_cert_files
        cert_directories = orig_cert_directories
        os::setenv(CERT_FILE_ENV, orig_file)
        os::setenv(CERT_DIR_ENV, orig_dir)
    }()
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            {
                let err = os::setenv(CERT_FILE_ENV, tc.file_env)
                if err != nil {
                    t.common.fatalf("setenv %q failed: %v", CERT_FILE_ENV, err)
                }
            }
            {
                let err = os::setenv(CERT_DIR_ENV, tc.dir_env)
                if err != nil {
                    t.common.fatalf("setenv %q failed: %v", CERT_DIR_ENV, err)
                }
            }
            (cert_files, cert_directories) = (tc.files, tc.dirs)
            let (mutable r, err) = load_system_roots()
            if err != nil {
                t.common.fatal("unexpected failure:", err)
            }
            if r == nil {
                t.common.fatal("nil roots")
            }
            let want_system_pool = (runtime::GOOS == "darwin" or runtime::GOOS == "windows") and tc.dir_env == "" and tc.file_env == ""
            if want_system_pool {
                if not r.system_pool {
                    t.common.fatal("expected returned cert pool to be a system pool")
                }
                if r.len() != 0 {
                    t.common.fatalf("expected empty system pool, pool has %d roots", r.len())
                }
                return
            }
            for (i, cn) in tc.cns {
                if i >= r.len() {
                    t.common.errorf("missing cert %v @ %v", cn, i)
                } else if r.must_cert(t, i).subject.common_name != cn {
                    fmt::printf("%#v\n", r.must_cert(t, 0).subject)
                    t.common.errorf("unexpected cert common name %q, want %q", r.must_cert(t, i).subject.common_name, cn)
                }
            }
            if r.len() > tc.cns.length() {
                t.common.errorf("got %v certs, which is more than %v wanted", r.len(), tc.cns.length())
            }
        })
    }
}

// Ensure that "SSL_CERT_DIR" when used as the environment variable delimited by
// colons on Unix-like systems, and semicolons on Windows, allows
// loadSystemRoots to load all the roots from the respective directories.
// See https://golang.org/issue/35325.
export function test_load_system_certs_load_colon_separated_dirs(mutable t: &testing::T) {
    let orig_file = os::getenv(CERT_FILE_ENV)
    let orig_dir = os::getenv(CERT_DIR_ENV)
    let orig_cert_files = cert_files[..]
    cert_files = cert_files[..<0]
    os::setenv(CERT_FILE_ENV, "")
    defer function() {
        cert_files = orig_cert_files[..]
        os::setenv(CERT_DIR_ENV, orig_dir)
        os::setenv(CERT_FILE_ENV, orig_file)
    }()
    let tmp_dir = t.common.temp_dir()
    let root_pe_ms = [GTS_ROOT, GOOGLE_LEAF]
    let mutable cert_dirs: [string] = nil
    for (i, cert_pem) in root_pe_ms {
        let cert_dir = filepath::join(tmp_dir, fmt::sprintf("cert-%d", i))
        {
            let err = os::mkdir_all(cert_dir, 0o755)
            if err != nil {
                t.common.fatalf("failed to create certificate dir: %v", err)
            }
        }
        let cert_out_file = filepath::join(cert_dir, "cert.crt")
        {
            let err = os::write_file(cert_out_file, cert_pem as [byte], 0o655)
            if err != nil {
                t.common.fatalf("failed to write certificate to file: %v", err)
            }
        }
        cert_dirs = cert_dirs.appending(cert_dir)
    }
    {
        let g = cert_dirs.length()
        let w = root_pe_ms.length()
        if g != w {
            t.common.fatalf("failed sanity check: len(certsDir)=%d is not equal to len(rootsPEMS)=%d", g, w)
        }
    }
    let concat_cert_dirs = strings::join(cert_dirs, filepath::LIST_SEPARATOR as string)
    os::setenv(CERT_DIR_ENV, concat_cert_dirs)
    let (mutable got_pool, err) = load_system_roots()
    if err != nil {
        t.common.fatalf("failed to load system roots: %v", err)
    }
    let subjects = got_pool.subjects()
    {
        let g = subjects.length()
        let w = root_pe_ms.length()
        if g != w {
            t.common.fatalf("invalid number of subjects: got %d want %d", g, w)
        }
    }
    let mutable want_pool = new_cert_pool()
    for cert_pem in root_pe_ms {
        want_pool.append_certs_from_pem(cert_pem as [byte])
    }
    let str_cert_pool = function(mutable p: &CertPool) -> string {
        return bytes::join(p.subjects(), "\n" as [byte]) as string
    }
    if not cert_pool_equal(got_pool, want_pool) {
        let got = str_cert_pool(got_pool)
        let want = str_cert_pool(want_pool)
        t.common.fatalf("mismatched certPools\nGot:\n%s\n\nWant:\n%s", got, want)
    }
}

export function test_read_unique_directory_entries(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let base_tmp_dir = t.common.temp_dir()
    let path = function(base: string) -> string {
        return filepath::join(base_tmp_dir, base)
    }
    {
        let (mutable f, err) = os::create(path("file"))
        if err != nil {
            t.common.fatal(err)
        } else {
            f.close()
        }
    }
    {
        let err = os::symlink("target-in", path("link-in"))
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::symlink("../target-out", path("link-out"))
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (got, err) = read_unique_directory_entries(base_tmp_dir)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable got_names = []
    for fi in got {
        got_names = got_names.appending(fi.name())
    }
    let want_names = ["file", "link-out"]
    if not slices::equal(got_names, want_names) {
        t.common.errorf("got %q; want %q", got_names, want_names)
    }
}

export function test_ssl_cert_env_override(mutable t: &testing::T) {
    testenv::set_godebug(t, "x509sslcertoverrideplatform=0")
    t.setenv(CERT_FILE_ENV, "/tmp/nope")
    t.setenv(CERT_DIR_ENV, "/tmp/nope")
    let (p, err) = load_system_roots()
    if err != nil {
        t.common.fatalf("unexpected failure: %s", err)
    }
    if runtime::GOOS == "windows" or runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        if not p.system_pool {
            t.common.fatal("x509sslcertoverrideplatform did not override SSL_CERT_{FILE,DIR}")
        }
    } else if p.system_pool {
        t.common.fatal("x509sslcertoverrideplatform caused a systemPool to be returned on OS other than windows or darwin")
    }
}
