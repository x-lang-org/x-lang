// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modcmd/vendor.go
module modcmd

import bytes
import context
import errors
import fmt
import go.build
import io
import io.fs
import os
import path
import path.filepath
import sort
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.fsys
import cmd.go.internal.gover
import cmd.go.internal.imports
import cmd.go.internal.load
import cmd.go.internal.modload
import cmd.go.internal.str
import "golang.org/x/mod/module" as module_val

let mutable cmd_vendor = &base::Command {
    usage_line: "go mod vendor [-e] [-v] [-o outdir]",
    short: "make vendored copy of dependencies",
    long: "\nVendor resets the main module's vendor directory to include all packages\nneeded to build and test all the main module's packages.\nIt does not include test code for vendored packages.\n\nThe -v flag causes vendor to print the names of vendored\nmodules and packages to standard error.\n\nThe -e flag causes vendor to attempt to proceed despite errors\nencountered while loading packages.\n\nThe -o flag causes vendor to create the vendor directory at the given\npath instead of \"vendor\". The go command can only use a vendor directory\nnamed \"vendor\" within the module root directory, so this flag is\nprimarily useful for other tools.\n\nSee https://go.dev/ref/mod#go-mod-vendor for more about 'go mod vendor'.\n\t",
    run: run_vendor_inner,
}

let mutable vendor_e: boolean = false

let mutable vendor_o: string = ""

function init() {
    cmd_vendor.flag.bool_var(&cfg::build_v, "v", false, "")
    cmd_vendor.flag.bool_var(&vendor_e, "e", false, "")
    cmd_vendor.flag.string_var(&vendor_o, "o", "", "")
    base::add_chdir_flag(&cmd_vendor.flag)
    base::add_mod_common_flags(&cmd_vendor.flag)
}

function run_vendor_inner(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.init_workfile()
    if modload::work_file_path(module_loader) != "" {
        base::fatalf("go: 'go mod vendor' cannot be run in workspace mode. Run 'go work vendor' to vendor the workspace or set 'GOWORK=off' to exit workspace mode.")
    }
    run_vendor(module_loader, ctx, vendor_e, vendor_o, args)
}

export function run_vendor(mutable ld: &modload::Loader, ctx: context::Context, vendor_e: boolean, vendor_o: string, args: [string]) {
    if args.length() != 0 {
        base::fatalf("go: 'go mod vendor' accepts no arguments")
    }
    ld.force_use_modules = true
    ld.root_mode = modload::NEED_ROOT
    let load_opts = modload::PackageOpts {
        tags: imports::any_tags(),
        vendor_modules_in_goroot_src: true,
        resolve_missing_imports: true,
        use_vendor_all: true,
        allow_errors: vendor_e,
        silence_missing_std_imports: true,
    }
    let (_, pkgs) = modload::load_packages(ld, ctx, load_opts, "all")
    let mutable vdir: string = ""
    when {
        filepath::is_abs(vendor_o) => {
            vdir = vendor_o
        }
        vendor_o != "" => {
            vdir = filepath::join(base::cwd(), vendor_o)
        }
        _ => {
            vdir = filepath::join(modload::vendor_dir(ld))
        }
    }
    {
        let err = os::remove_all(vdir)
        if err != nil {
            base::fatal(err)
        }
    }
    let mutable modpkgs = ({module_val::Version: [string]})::new()
    for pkg in pkgs {
        let m = ld.package_module(pkg)
        if m.path == "" or ld.main_modules.contains(m.path) {
            continue
        }
        modpkgs[m] = modpkgs[m].appending(pkg)
    }
    check_path_collisions(modpkgs)
    let mutable include_all_replacements = false
    let mutable include_go_versions = false
    let mutable is_explicit = ({module_val::Version: boolean})::new()
    let gv = ld.main_modules.go_version(ld)
    if gover::compare(gv, "1.14") >= 0 and (ld.find_go_work(base::cwd()) != "" or modload::mod_file(ld).go != nil) {
        for m in ld.main_modules.versions() {
            {
                let mod_file = ld.main_modules.mod_file(m)
                if mod_file != nil {
                    for r in mod_file.require {
                        is_explicit[r.mod] = true
                    }
                }
            }
        }
        include_all_replacements = true
    }
    if gover::compare(gv, "1.17") >= 0 {
        include_go_versions = true
    }
    let mutable vendor_mods: [module_val::Version] = nil
    for m in is_explicit.keys() {
        vendor_mods = vendor_mods.appending(m)
    }
    for m in modpkgs.keys() {
        if not is_explicit[m] {
            vendor_mods = vendor_mods.appending(m)
        }
    }
    gover::mod_sort(vendor_mods)
    let mutable buf = bytes::Buffer {}
    let mutable w: io::Writer = &buf
    if cfg::build_v {
        w = io::multi_writer(&buf, os::stderr)
    }
    if ld.main_modules.work_file() != nil {
        fmt::fprintf(w, "## workspace\n")
    }
    let mutable replacement_written = ({module_val::Version: boolean})::new()
    for m in vendor_mods {
        let replacement = modload::replacement(ld, m)
        let line = module_line(m, replacement)
        replacement_written[m] = true
        io::write_string(w, line)
        let mutable go_version = ""
        if include_go_versions {
            go_version = modload::module_info(ld, ctx, m.path).go_version
        }
        when {
            is_explicit[m] and go_version != "" => {
                fmt::fprintf(w, "## explicit; go %s\n", go_version)
            }
            is_explicit[m] => {
                io::write_string(w, "## explicit\n")
            }
            go_version != "" => {
                fmt::fprintf(w, "## go %s\n", go_version)
            }
        }
        let pkgs = modpkgs[m]
        sort::strings(pkgs)
        for pkg in pkgs {
            fmt::fprintf(w, "%s\n", pkg)
            vendor_pkg(ld, vdir, pkg)
        }
    }
    if include_all_replacements {
        for m in ld.main_modules.versions() {
            {
                let work_file = ld.main_modules.work_file()
                if work_file != nil {
                    for r in work_file.replace {
                        if replacement_written[r.old] {
                            continue
                        }
                        replacement_written[r.old] = true
                        let line = module_line(r.old, r.new)
                        buf.write_string(line)
                        if cfg::build_v {
                            os::stderr.write_string(line)
                        }
                    }
                }
            }
            {
                let mod_file = ld.main_modules.mod_file(m)
                if mod_file != nil {
                    for r in mod_file.replace {
                        if replacement_written[r.old] {
                            continue
                        }
                        replacement_written[r.old] = true
                        let r_new = modload::replacement(ld, r.old)
                        if r_new == module_val::Version {} {
                            continue
                        }
                        let line = module_line(r.old, r_new)
                        buf.write_string(line)
                        if cfg::build_v {
                            os::stderr.write_string(line)
                        }
                    }
                }
            }
        }
    }
    if buf.len() == 0 {
        fmt::fprintf(os::stderr, "go: no dependencies to vendor\n")
        return
    }
    {
        let err = os::mkdir_all(vdir, 0o777)
        if err != nil {
            base::fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(vdir, "modules.txt"), buf.bytes(), 0o666)
        if err != nil {
            base::fatal(err)
        }
    }
}

function module_line(m: module_val::Version, r: module_val::Version) -> string {
    let mutable b = &strings::Builder {}
    b.write_string("# ")
    b.write_string(m.path)
    if m.version != "" {
        b.write_string(" ")
        b.write_string(m.version)
    }
    if r.path != "" {
        if str::has_file_path_prefix(filepath::clean(r.path), "vendor") {
            base::fatalf("go: replacement path %s inside vendor directory", r.path)
        }
        b.write_string(" => ")
        b.write_string(r.path)
        if r.version != "" {
            b.write_string(" ")
            b.write_string(r.version)
        }
    }
    b.write_string("\n")
    return b.string()
}

function vendor_pkg(mutable s: &modload::Loader, vdir: string, pkg: string) {
    let (src, real_path, _) = modload::lookup(s, "", false, pkg)
    if src == "" {
        base::errorf("internal error: no pkg for %s\n", pkg)
        return
    }
    if real_path != pkg {
        fmt::fprintf(os::stderr, "warning: %s imported as both %s and %s; making two copies.\n", real_path, real_path, pkg)
    }
    let copied_files = ({string: boolean})::new()
    let dst = filepath::join(vdir, pkg)
    let matcher = function(dir: string, info: fs::DirEntry) -> boolean {
        let go_version = s.main_modules.go_version(s)
        return match_potential_source_file(dir, info, go_version)
    }
    copy_dir(dst, src, matcher, copied_files)
    {
        let m = s.package_module(real_path)
        if m.path != "" {
            copy_metadata(m.path, real_path, dst, src, copied_files)
        }
    }
    let mutable ctx = build::default
    ctx.use_all_files = true
    let (bp, mutable err) = ctx.import_dir(src, build::IGNORE_VENDOR)
    let mutable multiple_package_error: &build::MultiplePackageError = nil
    let mutable no_go_error: &build::NoGoError = nil
    if err != nil {
        if errors::as(err, &no_go_error) {
            return
        } else if not errors::as(err, &multiple_package_error) {
            base::fatalf("internal error: failed to find embedded files of %s: %v\n", pkg, err)
        }
    }
    let mutable embed_patterns: [string] = nil
    if gover::compare(s.main_modules.go_version(s), "1.22") >= 0 {
        embed_patterns = bp.embed_patterns
    } else {
        embed_patterns = str::string_list(bp.embed_patterns, bp.test_embed_patterns, bp.x_test_embed_patterns)
    }
    let mutable embeds: [string] = nil
    (embeds, err) = load::resolve_embed(bp.dir, embed_patterns)
    if err != nil {
        let format = "go: resolving embeds in %s: %v\n"
        if vendor_e {
            fmt::fprintf(os::stderr, format, pkg, err)
        } else {
            base::errorf(format, pkg, err)
        }
        return
    }
    for embed in embeds {
        let embed_dst = filepath::join(dst, embed)
        if copied_files[embed_dst] {
            continue
        }
        let err = function() -> Error {
            let (mutable r, mutable err) = os::open(filepath::join(src, embed))
            if err != nil {
                return err
            }
            {
                let err = os::mkdir_all(filepath::dir(embed_dst), 0o777)
                if err != nil {
                    return err
                }
            }
            let mutable w: &os::File = nil
            (w, err) = os::create(embed_dst)
            if err != nil {
                return err
            }
            {
                let (_, err) = io::copy(w, r)
                if err != nil {
                    return err
                }
            }
            r.close()
            return w.close()
        }()
        if err != nil {
            if vendor_e {
                fmt::fprintf(os::stderr, "go: %v\n", err)
            } else {
                base::error(err)
            }
        }
    }
}

struct Metakey {
    mod_path: string,
    dst: string,
}

let mutable copied_metadata = ({Metakey: boolean})::new()

// copy_metadata copies metadata files from parents of src to parents of dst,
// stopping after processing the src parent for modPath.
function copy_metadata(mod_path: string, mutable pkg: string, mutable dst: string, mutable src: string, copied_files: {string: boolean}) {
    {
        let mutable parent = 0
        loop {
            if copied_metadata[Metakey { mod_path: mod_path, dst: dst }] {
                break
            }
            copied_metadata[Metakey { mod_path: mod_path, dst: dst }] = true
            if parent > 0 {
                copy_dir(dst, src, match_metadata, copied_files)
            }
            if mod_path == pkg {
                break
            }
            pkg = path::dir(pkg)
            dst = filepath::dir(dst)
            src = filepath::dir(src)
            parent += 1
        }
    }
}

// meta_prefixes is the list of metadata file prefixes.
// Vendoring copies metadata files from parents of copied directories.
// Note that this list could be arbitrarily extended, and it is longer
// in other tools (such as godep or dep). By using this limited set of
// prefixes and also insisting on capitalized file names, we are trying
// to nudge people toward more agreement on the naming
// and also trying to avoid false positives.
let meta_prefixes = [
    "AUTHORS", "CONTRIBUTORS", "COPYLEFT", "COPYING", "COPYRIGHT", "LEGAL", "LICENSE",
    "NOTICE", "PATENTS"
]

// match_metadata reports whether info is a metadata file.
function match_metadata(dir: string, info: fs::DirEntry) -> boolean {
    let name = info.name()
    for p in meta_prefixes {
        if strings::has_prefix(name, p) {
            return true
        }
    }
    return false
}

// match_potential_source_file reports whether info may be relevant to a build operation.
function match_potential_source_file(dir: string, info: fs::DirEntry, go_version: string) -> boolean {
    if strings::has_suffix(info.name(), "_test.go") {
        return false
    }
    if info.name() == "go.mod" or info.name() == "go.sum" {
        if gover::compare(go_version, "1.17") >= 0 {
            return false
        }
    }
    if strings::has_suffix(info.name(), ".go") {
        let (mutable f, mutable err) = fsys::open(filepath::join(dir, info.name()))
        if err != nil {
            base::fatal(err)
        }
        defer f.close()
        let mutable content: [byte] = nil
        (content, err) = imports::read_imports(f, false, nil)
        if err == nil and not imports::should_build(content, imports::any_tags()) {
            return false
        }
        return true
    }
    return true
}

// copy_dir copies all regular files satisfying match(info) from src to dst.
function copy_dir(dst: string, src: string, match: (string, fs::DirEntry) -> boolean, mutable copied_files: {string: boolean}) {
    let (files, err) = os::read_dir(src)
    if err != nil {
        base::fatal(err)
    }
    {
        let err = os::mkdir_all(dst, 0o777)
        if err != nil {
            base::fatal(err)
        }
    }
    for file in files {
        if file.is_dir() or not file.type().is_regular() or not match(src, file) {
            continue
        }
        copied_files[file.name()] = true
        let (mutable r, mutable err) = os::open(filepath::join(src, file.name()))
        if err != nil {
            base::fatal(err)
        }
        let dst_path = filepath::join(dst, file.name())
        copied_files[dst_path] = true
        let mutable w: &os::File = nil
        (w, err) = os::create(dst_path)
        if err != nil {
            base::fatal(err)
        }
        {
            let (_, err) = io::copy(w, r)
            if err != nil {
                base::fatal(err)
            }
        }
        r.close()
        {
            let err = w.close()
            if err != nil {
                base::fatal(err)
            }
        }
    }
}

// check_path_collisions will fail if case-insensitive collisions are present.
// The reason why we do this check in go mod vendor is to keep consistency
// with go build. If modifying, consider changing load() in
// src/cmd/go/internal/load/pkg.go
function check_path_collisions(modpkgs: {module_val::Version: [string]}) {
    let mutable fold_path = ({string: string})::with_capacity(modpkgs.length())
    for m in modpkgs.keys() {
        let fold = str::to_fold(m.path)
        {
            let other = fold_path[fold]
            if other == "" {
                fold_path[fold] = m.path
            } else if other != m.path {
                base::fatalf("go.mod: case-insensitive import collision: %q and %q", m.path, other)
            }
        }
    }
}
