// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fips140 implements support for the GOFIPS140 build setting.
//
// The GOFIPS140 build setting controls two aspects of the build:
//
//   - Whether binaries are built to default to running in FIPS-140 mode,
//     meaning whether they default to GODEBUG=fips140=on or =off.
//
//   - Which copy of the crypto/internal/fips140 source code to use.
//     The default is obviously GOROOT/src/crypto/internal/fips140,
//     but earlier snapshots that have differing levels of external
//     validation and certification are stored in GOROOT/lib/fips140
//     and can be substituted into the build instead.
//
// This package provides the logic needed by the rest of the go command
// to make those decisions and implement the resulting policy.
//
// [Init] must be called to initialize the FIPS logic. It may fail and
// call base.Fatalf.
//
// When GOFIPS140=off, [Enabled] returns false, and the build is
// unchanged from its usual behaviors.
//
// When GOFIPS140 is anything else, [Enabled] returns true, and the build
// sets the default GODEBUG to include fips140=on. This will make
// binaries change their behavior at runtime to confirm to various
// FIPS-140 details. [cmd/go/internal/load.defaultGODEBUG] calls
// [fips.Enabled] when preparing the default settings.
//
// For all builds, FIPS code and data is laid out in contiguous regions
// that are conceptually concatenated into a "fips object file" that the
// linker hashes and then binaries can re-hash at startup to detect
// corruption of those symbols. When [Enabled] is true, the link step
// passes -fipso={a.Objdir}/fips.o to the linker to save a copy of the
// fips.o file. Since the first build target always uses a.Objdir set to
// $WORK/b001, a build like
//
//	GOFIPS140=latest go build -work my/binary
//
// will leave fips.o behind in $WORK/b001
// (unless the build result is cached, of course).
//
// When GOFIPS140 is set to something besides off and latest, [Snapshot]
// returns true, indicating that the build should replace the latest copy
// of crypto/internal/fips140 with an earlier snapshot. The reason to do
// this is to use a copy that has been through additional lab validation
// (an "in-process" module) or NIST certification (a "certified" module).
// The snapshots are stored in GOROOT/lib/fips140 in module zip form.
// When a snapshot is being used, Init unpacks it into the module cache
// and then uses that directory as the source location.
//
// A FIPS snapshot like v1.2.3 is integrated into the build in two different ways.
//
// First, the snapshot's fips140 directory replaces crypto/internal/fips140
// using fsys.Bind. The effect is to appear to have deleted crypto/internal/fips140
// and everything below it, replacing it with the single subdirectory
// crypto/internal/fips140/v1.2.3, which now has the FIPS packages.
// This virtual file system replacement makes patterns like std and crypto...
// automatically see the snapshot packages instead of the original packages
// as they walk GOROOT/src/crypto/internal/fips140.
//
// Second, ResolveImport is called to resolve an import like crypto/internal/fips140/sha256.
// When snapshot v1.2.3 is being used, ResolveImport translates that path to
// crypto/internal/fips140/v1.2.3/sha256 and returns the actual source directory
// in the unpacked snapshot. Using the actual directory instead of the
// virtual directory GOROOT/src/crypto/internal/fips140/v1.2.3 makes sure
// that other tools using go list -json output can find the sources,
// as well as making sure builds have a real directory in which to run the
// assembler, compiler, and so on. The translation of the import path happens
// in the same code that handles mapping golang.org/x/mod to
// cmd/vendor/golang.org/x/mod when building commands.
//
// It is not strictly required to include v1.2.3 in the import path when using
// a snapshot - we could make things work without doing that - but including
// the v1.2.3 gives a different version of the code a different name, which is
// always a good general rule. In particular, it will mean that govulncheck need
// not have any special cases for crypto/internal/fips140 at all. The reports simply
// need to list the relevant symbols in a given Go version. (For example, if a bug
// is only in the in-tree copy but not the snapshots, it doesn't list the snapshot
// symbols; if it's in any snapshots, it has to list the specific snapshot symbols
// in addition to the “normal” symbol.)

// Translated from go1.27.5 src/cmd/go/internal/fips140/fips140.go
module fips140

import context
import crypto.sha256
import fmt
import io
import os
import path
import path.filepath
import slices
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.fsys
import cmd.go.internal.modfetch
import cmd.go.internal.str
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"

// init initializes the FIPS settings.
// It must be called before using any other functions in this package.
// If initialization fails, Init calls base.Fatalf.
export function init() {
    if init_done {
        return
    }
    init_done = true
    init_version()
    init_dir()
    if snapshot() {
        fsys::bind(dir(), filepath::join(cfg::goroot, "src/crypto/internal/fips140"))
    }
    if cfg::experiment_err == nil and cfg::experiment.flags.boring_crypto and enabled() {
        base::fatalf("go: cannot use GOFIPS140 with GOEXPERIMENT=boringcrypto")
    }
    if slices::contains(cfg::build_context.build_tags, "purego") and enabled() {
        base::fatalf("go: cannot use GOFIPS140 with the purego build tag")
    }
}

let mutable init_done: boolean = false

// check_init panics if Init has not been called.
function check_init() {
    if not init_done {
        panic("fips: not initialized")
    }
}

// version reports the GOFIPS140 version in use,
// which is either "off", "latest", or a version like "v1.2.3".
// If GOFIPS140 is set to an alias like "inprocess" or "certified",
// Version returns the underlying version.
export function version() -> string {
    check_init()
    return version_inner
}

// enabled reports whether FIPS mode is enabled at all.
// That is, it reports whether GOFIPS140 is set to something besides "off".
export function enabled() -> boolean {
    check_init()
    return version_inner != "off"
}

// snapshot reports whether FIPS mode is using a source snapshot
// rather than $GOROOT/src/crypto/internal/fips140.
// That is, it reports whether GOFIPS140 is set to something besides "latest" or "off".
export function snapshot() -> boolean {
    check_init()
    return version_inner != "latest" and version_inner != "off"
}

let mutable version_inner: string = ""

function init_version() {
    let mutable v = cfg::gofips140
    if v == "off" or v == "" {
        version_inner = "off"
        return
    }
    if v == "latest" {
        version_inner = "latest"
        return
    }
    if strings::contains(v, "/") or strings::contains(v, "\\") or strings::contains(v, "..") {
        base::fatalf("go: malformed GOFIPS140 version %q", cfg::gofips140)
    }
    if cfg::goroot == "" {
        base::fatalf("go: missing GOROOT for GOFIPS140")
    }
    let mutable file = filepath::join(cfg::goroot, "lib", "fips140", v)
    {
        let (data, err) = os::read_file(file + ".txt")
        if err == nil {
            v = strings::trim_space(data as string)
            file = filepath::join(cfg::goroot, "lib", "fips140", v)
            {
                let (_, err) = os::stat(file + ".zip")
                if err != nil {
                    base::fatalf("go: unknown GOFIPS140 version %q (from %q)", v, cfg::gofips140)
                }
            }
        }
    }
    {
        let (_, err) = os::stat(file + ".zip")
        if err == nil {
            cfg::build_context.build_tags = cfg::build_context.build_tags.appending("fips140" + semver::major_minor(v))
            version_inner = v
            return
        }
    }
    base::fatalf("go: unknown GOFIPS140 version %q", v)
}

// dir reports the directory containing the crypto/internal/fips140 source code.
// If Snapshot() is false, Dir returns GOROOT/src/crypto/internal/fips140.
// Otherwise Dir ensures that the snapshot has been unpacked into the
// module cache and then returns the directory in the module cache
// corresponding to the crypto/internal/fips140 directory.
export function dir() -> string {
    check_init()
    return dir_inner
}

let mutable dir_inner: string = ""

function init_dir() {
    let v = version_inner
    if v == "latest" or v == "off" {
        dir_inner = filepath::join(cfg::goroot, "src/crypto/internal/fips140")
        return
    }
    let mod = module_val::Version { path: "golang.org/fips140", version: v }
    let file = filepath::join(cfg::goroot, "lib/fips140", v + ".zip")
    let ctx = context::background()
    let sumfile = filepath::join(cfg::goroot, "lib/fips140/fips140.sum")
    let (_, ziphash, mutable err) = lookup_zip_sum(sumfile, filepath::base(file))
    if err != nil {
        base::fatalf("go: verifying GOFIPS140=%v: %v", v, err)
    }
    let verify = function() -> Error {
        return verify_zip_sum(file, sumfile)
    }
    let mutable zdir: string = ""
    (zdir, err) = modfetch::new_fetcher().unzip(ctx, mod, file, ziphash, verify)
    if err != nil {
        base::fatalf("go: unpacking GOFIPS140=%v: %v", v, err)
    }
    dir_inner = filepath::join(zdir, "fips140")
}

// lookup_zip_sum returns the SHA-256 hash and module zip hash recorded for
// name in sumfile, which is expected to be in the format of
// GOROOT/lib/fips140/fips140.sum: "NAME SHA256HEX H1HASH" lines, with "#"
// comments. H1HASH is the module zip hash in the format used by go.sum.
function lookup_zip_sum(sumfile: string, name: string) -> (string, string, Error) {
    let mutable err: Error = nil
    let mutable sums: [byte] = nil
    (sums, err) = os::read_file(sumfile)
    if err != nil {
        return ("", "", err)
    }
    for line in strings::split_seq(sums as string, "\n") {
        line = strings::trim_space(line)
        if line == "" or strings::has_prefix(line, "#") {
            continue
        }
        let f = strings::fields(line)
        if f.length() != 3 or f[0] != name {
            continue
        }
        if not strings::has_prefix(f[2], "h1:") {
            return ("", "", fmt::errorf("malformed module zip hash %q for %s in %s", f[2], name, sumfile))
        }
        return (f[1], f[2], nil)
    }
    return ("", "", fmt::errorf("no entry for %s in %s", name, sumfile))
}

// verify_zip_sum checks that the SHA-256 hash of zipfile matches the entry
// for its base name in sumfile.
function verify_zip_sum(zipfile: string, sumfile: string) -> Error {
    let name = filepath::base(zipfile)
    let (want, _, mutable err) = lookup_zip_sum(sumfile, name)
    if err != nil {
        return err
    }
    let mutable f: &os::File = nil
    (f, err) = os::open(zipfile)
    if err != nil {
        return err
    }
    defer f.close()
    let h = sha256::new()
    {
        let (_, err) = io::copy(h, f)
        if err != nil {
            return err
        }
    }
    {
        let got = fmt::sprintf("%x", h.sum(nil))
        if got != want {
            return fmt::errorf("SHA-256 hash of %s is %s, want %s (from %s)", name, got, want, sumfile)
        }
    }
    return nil
}

// resolve_import resolves the import path imp.
// If it is of the form crypto/internal/fips140/foo
// (not crypto/internal/fips140/v1.2.3/foo)
// and we are using a snapshot, then LookupImport
// rewrites the path to crypto/internal/fips140/v1.2.3/foo
// and returns that path and its location in the unpacked
// FIPS snapshot.
export function resolve_import(imp: string) -> (string, string, boolean) {
    let mutable new_path: string = ""
    let mutable dir: string = ""
    check_init()
    const FIPS = "crypto/internal/fips140"
    if not snapshot() or not str::has_path_prefix(imp, FIPS) {
        return ("", "", false)
    }
    let fipsv = path::join(FIPS, version_inner)
    let mutable sub: string = ""
    if str::has_path_prefix(imp, fipsv) {
        sub = "." + imp[fipsv.length()..]
    } else {
        sub = "." + imp[FIPS.length()..]
    }
    new_path = path::join(FIPS, version_inner, sub)
    dir = filepath::join(dir(), version_inner, sub)
    return (new_path, dir, true)
}
