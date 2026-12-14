// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/root.go
module x509

import internal.godebug
import io.fs
import os
import path.filepath
import runtime
import strings
import sync
import unsafe as _

let mutable once = sync::Once {}

let mutable system_roots_mu = sync::RWMutex {}

let mutable system_roots: &CertPool = nil

let mutable system_roots_err: Error = nil

let mutable fallbacks_set: boolean = false

let mutable use_fallback_roots: boolean = false

function system_roots_pool() -> &CertPool {
    once.do(init_system_roots)
    system_roots_mu.r_lock()
    defer system_roots_mu.r_unlock()
    return system_roots
}

function init_system_roots() {
    system_roots_mu.lock()
    defer system_roots_mu.unlock()
    let fallback_roots = system_roots
    (system_roots, system_roots_err) = load_system_roots()
    if system_roots_err != nil {
        system_roots = nil
    }
    if fallback_roots == nil {
        return
    }
    let system_certs_avail = system_roots != nil and (system_roots.len() > 0 or system_roots.system_pool)
    if not use_fallback_roots and system_certs_avail {
        return
    }
    if use_fallback_roots and system_certs_avail {
        x509usefallbackroots.inc_non_default()
    }
    (system_roots, system_roots_err) = (fallback_roots, nil)
}

let mutable x509usefallbackroots = godebug::new("x509usefallbackroots")

// set_fallback_roots sets the roots to use during certificate verification, if no
// custom roots are specified and a platform verifier or a system certificate
// pool is not available (for instance in a container which does not have a root
// certificate bundle). SetFallbackRoots will panic if roots is nil.
// SetFallbackRoots may only be called once, if called multiple times it will
// panic.
// The fallback behavior can be forced on all platforms, even when there is a
// system certificate pool, by setting GODEBUG=x509usefallbackroots=1 (note that
// on Windows and macOS this will disable usage of the platform verification
// APIs and cause the pure Go verifier to be used). Setting
// x509usefallbackroots=1 without calling SetFallbackRoots has no effect.
export function set_fallback_roots(roots: &CertPool) {
    if roots == nil {
        panic("roots must be non-nil")
    }
    system_roots_mu.lock()
    defer system_roots_mu.unlock()
    if fallbacks_set {
        panic("SetFallbackRoots has already been called")
    }
    fallbacks_set = true
    if system_roots == nil and system_roots_err == nil {
        system_roots = roots
        use_fallback_roots = x509usefallbackroots.value() == "1"
        return
    }
    once.do(function() {
        panic("unreachable")
    })
    let force_fallback_roots = x509usefallbackroots.value() == "1"
    let system_certs_avail = system_roots != nil and (system_roots.len() > 0 or system_roots.system_pool)
    if not force_fallback_roots and system_certs_avail {
        return
    }
    if force_fallback_roots and system_certs_avail {
        x509usefallbackroots.inc_non_default()
    }
    (system_roots, system_roots_err) = (roots, nil)
}

// CERT_FILE_ENV is the environment variable which identifies where to locate
// the SSL certificate file. If set this overrides the system default.
const CERT_FILE_ENV = "SSL_CERT_FILE"

// CERT_DIR_ENV is the environment variable which identifies which directory
// to check for SSL certificate files. If set this overrides the system default.
// See https://docs.openssl.org/4.0/man1/openssl-rehash/#environment.
const CERT_DIR_ENV = "SSL_CERT_DIR"

let mutable x509sslcertoverrideplatform = godebug::new("x509sslcertoverrideplatform")

function load_system_roots() -> (&CertPool, Error) {
    let cert_file_path = os::getenv(CERT_FILE_ENV)
    let cert_dir_path = os::getenv(CERT_DIR_ENV)
    if runtime::GOOS == "windows" or runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        if cert_file_path == "" and cert_dir_path == "" {
            return (&CertPool { system_pool: true }, nil)
        }
        if x509sslcertoverrideplatform.value() == "0" {
            x509sslcertoverrideplatform.inc_non_default()
            return (&CertPool { system_pool: true }, nil)
        }
    }
    return load_on_disk_roots(cert_file_path, cert_dir_path)
}

function load_on_disk_roots(cert_file_path: string, cert_dir_path: string) -> (&CertPool, Error) {
    let mutable roots = new_cert_pool()
    let mutable files = cert_files
    if cert_file_path != "" {
        files = [cert_file_path]
    }
    let mutable first_err: Error = nil
    for file in files {
        let (data, err) = os::read_file(file)
        if err == nil {
            roots.append_certs_from_pem(data)
            break
        }
        if first_err == nil and not os::is_not_exist(err) {
            first_err = err
        }
    }
    let mutable dirs = cert_directories
    if cert_dir_path != "" {
        dirs = filepath::split_list(cert_dir_path)
    }
    for directory in dirs {
        let (fis, err) = read_unique_directory_entries(directory)
        if err != nil {
            if first_err == nil and not os::is_not_exist(err) {
                first_err = err
            }
            continue
        }
        for fi in fis {
            let (data, err) = os::read_file(filepath::join(directory, fi.name()))
            if err == nil {
                roots.append_certs_from_pem(data)
            }
        }
    }
    if roots.len() > 0 or first_err == nil {
        return (roots, nil)
    }
    return (nil, first_err)
}

// read_unique_directory_entries is like os.ReadDir but omits
// symlinks that point within the directory.
function read_unique_directory_entries(dir: string) -> ([fs::DirEntry], Error) {
    let (files, err) = os::read_dir(dir)
    if err != nil {
        return (nil, err)
    }
    let mutable uniq = files[..<0]
    for f in files {
        if not is_same_dir_symlink(f, dir) {
            uniq = uniq.appending(f)
        }
    }
    return (uniq, nil)
}

// is_same_dir_symlink reports whether f in dir is a symlink with a
// target not containing a slash.
function is_same_dir_symlink(f: fs::DirEntry, dir: string) -> boolean {
    if f.type() & fs::MODE_SYMLINK == 0 {
        return false
    }
    let (target, err) = os::readlink(filepath::join(dir, f.name()))
    return err == nil and not strings::contains_rune(target, filepath::SEPARATOR)
}
