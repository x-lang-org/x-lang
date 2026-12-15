// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/modload/vendor.x
module modload

import errors
import fmt
import io.fs
import os
import path.filepath
import strings
import sync
import cmd.go.internal.base
import cmd.go.internal.gover
import "golang.org/x/mod/modfile"
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"

let mutable vendor_once: sync::Once

let mutable vendor_list: [module_val::Version]

let mutable vendor_replaced: [module_val::Version]

let mutable vendor_version: {string: string}

let mutable vendor_pkg_module: {string: module_val::Version}

let mutable vendor_meta: {module_val::Version: VendorMetadata}

struct VendorMetadata {
    export explicit: boolean,
    export replacement: module_val::Version,
    export go_version: string,
}

// read_vendor_list reads the list of vendored modules from vendor/modules.txt.
function read_vendor_list(vendor_dir: string) {
    vendor_once.do(function() {
        vendor_list = nil
        vendor_pkg_module = ({string: module_val::Version})::new()
        vendor_version = ({string: string})::new()
        vendor_meta = ({module_val::Version: VendorMetadata})::new()
        let vendor_file = filepath::join(vendor_dir, "modules.txt")
        let (data, err) = os::read_file(vendor_file)
        if err != nil {
            if not errors::is(err, fs::err_not_exist) {
                base::fatalf("go: %s", err)
            }
            return
        }
        let mutable mod = module_val::Version {}
        for line in strings::split_seq(data as string, "\n") {
            if strings::has_prefix(line, "# ") {
                let mutable f = strings::fields(line)
                if f.length() < 3 {
                    continue
                }
                if semver::is_valid(f[2]) {
                    mod = module_val::Version { path: f[1], version: f[2] }
                    f = f[3..]
                } else if f[2] == "=>" {
                    mod = module_val::Version { path: f[1] }
                    f = f[2..]
                } else {
                    mod = module_val::Version {}
                    continue
                }
                if f.length() >= 2 and f[0] == "=>" {
                    let mutable meta = vendor_meta[mod]
                    if f.length() == 2 {
                        meta.replacement = module_val::Version { path: f[1] }
                        vendor_replaced = vendor_replaced.appending(mod)
                    } else if f.length() == 3 and semver::is_valid(f[2]) {
                        meta.replacement = module_val::Version { path: f[1], version: f[2] }
                        vendor_replaced = vendor_replaced.appending(mod)
                    }
                    vendor_meta[mod] = meta
                }
                continue
            }
            if mod.path == "" {
                continue
            }
            {
                let (annotations, ok) = strings::cut_prefix(line, "## ")
                if ok {
                    let mutable meta = vendor_meta[mod]
                    for entry in strings::split_seq(annotations, ";") {
                        entry = strings::trim_space(entry)
                        if entry == "explicit" {
                            meta.explicit = true
                        }
                        {
                            let (go_version, ok) = strings::cut_prefix(entry, "go ")
                            if ok {
                                meta.go_version = go_version
                                raw_go_version.store(mod, meta.go_version)
                                if gover::compare(go_version, gover::local()) > 0 {
                                    base::fatal(&gover::TooNewError { what: mod.path + " in " + base::short_path(vendor_file), go_version: go_version })
                                }
                            }
                        }
                    }
                    vendor_meta[mod] = meta
                    continue
                }
            }
            {
                let f = strings::fields(line)
                if f.length() == 1 and module_val::check_import_path(f[0]) == nil {
                    vendor_pkg_module[f[0]] = mod
                    {
                        let (v, ok) = vendor_version[mod.path]
                        if not ok or gover::mod_compare(mod.path, v, mod.version) < 0 {
                            vendor_list = vendor_list.appending(mod)
                            vendor_version[mod.path] = mod.version
                        }
                    }
                }
            }
        }
    })
}

// check_vendor_consistency verifies that the vendor/modules.txt file matches (if
// go 1.14) or at least does not contradict (go 1.13 or earlier) the
// requirements and replacements listed in the main module's go.mod file.
function check_vendor_consistency(mutable ld: &Loader, indexes: [&ModFileIndex], mod_files: [&modfile::File], mod_roots: [string]) {
    read_vendor_list(vendor_dir(ld))
    if mod_files.length() < 1 {
        panic("checkVendorConsistency called with zero modfiles")
    }
    let mutable pre114 = false
    if not ld.in_workspace_mode() {
        if indexes.length() != 1 {
            panic(fmt::errorf("not in workspace mode but number of indexes is %v, not 1", indexes.length()))
        }
        let index = indexes[0]
        if not strings::has_prefix(index.go_version, "0.") and gover::compare(index.go_version, "1.14") < 0 {
            pre114 = true
        }
    }
    let mutable vend_errors = &strings::Builder {}
    let vend_errorf = function(mod: module_val::Version, format: string, args: [any]...) {
        let detail = fmt::sprintf(format, args...)
        if mod.version == "" {
            fmt::fprintf(vend_errors, "\n\t%s: %s", mod.path, detail)
        } else {
            fmt::fprintf(vend_errors, "\n\t%s@%s: %s", mod.path, mod.version, detail)
        }
    }
    for mod_file in mod_files {
        for r in mod_file.require {
            if not vendor_meta[r.mod].explicit {
                if pre114 {
                    {
                        let (vv, ok) = vendor_version[r.mod.path]
                        if ok and vv != r.mod.version {
                            vend_errorf(r.mod, "is explicitly required in go.mod, but vendor/modules.txt indicates %s@%s", r.mod.path, vv)
                        }
                    }
                } else {
                    vend_errorf(r.mod, "is explicitly required in go.mod, but not marked as explicit in vendor/modules.txt")
                }
            }
        }
    }
    let describe = function(m: module_val::Version) -> string {
        if m.version == "" {
            return m.path
        }
        return m.path + "@" + m.version
    }
    let mutable seenrep = ({module_val::Version: boolean})::new()
    let check_replace = function(replaces: [&modfile::Replace]) {
        for r in replaces {
            if seenrep[r.old] {
                continue
            }
            seenrep[r.old] = true
            let (r_new, mod_root, replacement_source) = replacement_from(ld, r.old)
            let r_new_canonical = canonicalize_replace_path(ld, r_new, mod_root)
            let vr = vendor_meta[r.old].replacement
            if vr == (module_val::Version {}) {
                if r_new_canonical == (module_val::Version {}) {
                } else if pre114 and (r.old.version == "" or vendor_version[r.old.path] != r.old.version) {
                } else {
                    vend_errorf(r.old, "is replaced in %s, but not marked as replaced in vendor/modules.txt", base::short_path(replacement_source))
                }
            } else if vr != r_new_canonical {
                vend_errorf(r.old, "is replaced by %s in %s, but marked as replaced by %s in vendor/modules.txt", describe(r_new), base::short_path(replacement_source), describe(vr))
            }
        }
    }
    for mod_file in mod_files {
        check_replace(mod_file.replace)
    }
    if ld.main_modules.work_file_field != nil {
        check_replace(ld.main_modules.work_file_field.replace)
    }
    for mod in vendor_list {
        let meta = vendor_meta[mod]
        if meta.explicit {
            let mutable found_require: boolean = false
            for index in indexes {
                {
                    let (_, in_go_mod) = index.require[mod]
                    if in_go_mod {
                        found_require = true
                    }
                }
            }
            if not found_require {
                let mutable article = ""
                if ld.in_workspace_mode() {
                    article = "a "
                }
                vend_errorf(mod, "is marked as explicit in vendor/modules.txt, but not explicitly required in %vgo.mod", article)
            }
        }
    }
    for mod in vendor_replaced {
        let r = replacement(ld, mod)
        let mutable replacement_source = "go.mod"
        if ld.in_workspace_mode() {
            replacement_source = "the workspace"
        }
        if r == (module_val::Version {}) {
            vend_errorf(mod, "is marked as replaced in vendor/modules.txt, but not replaced in %s", replacement_source)
            continue
        }
    }
    if vend_errors.len() > 0 {
        let mutable subcmd = "mod"
        if ld.in_workspace_mode() {
            subcmd = "work"
        }
        base::fatalf("go: inconsistent vendoring in %s:%s\n\n\tTo ignore the vendor directory, use -mod=readonly or -mod=mod.\n\tTo sync the vendor directory, run:\n\t\tgo %s vendor", filepath::dir(vendor_dir(ld)), vend_errors, subcmd)
    }
}
