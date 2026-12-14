// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// go mod tidy

// Translated from go1.27.5 src/cmd/go/internal/modcmd/tidy.go
module modcmd

import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.imports
import cmd.go.internal.modload
import cmd.go.internal.toolchain
import context
import fmt
import "golang.org/x/mod/modfile"

let mutable cmd_tidy = &base::Command {
    usage_line: "go mod tidy [-e] [-v] [-x] [-diff] [-go=version] [-compat=version]",
    short: "add missing and remove unused modules",
    long: "\nTidy makes sure go.mod matches the source code in the module.\nIt adds any missing modules necessary to build the current module's\npackages and dependencies, and it removes unused modules that\ndon't provide any relevant packages. It also adds any missing entries\nto go.sum and removes any unnecessary ones.\n\nThe -v flag causes tidy to print information about removed modules\nto standard error.\n\nThe -e flag causes tidy to attempt to proceed despite errors\nencountered while loading packages.\n\nThe -diff flag causes tidy not to modify go.mod or go.sum but\ninstead print the necessary changes as a unified diff. It exits\nwith a non-zero code if the diff is not empty.\n\nThe -go flag causes tidy to update the 'go' directive in the go.mod\nfile to the given version, which may change which module dependencies\nare retained as explicit requirements in the go.mod file.\n(Go versions 1.17 and higher retain more requirements in order to\nsupport lazy module loading.)\n\nThe -compat flag preserves any additional checksums needed for the\n'go' command from the indicated major Go release to successfully load\nthe module graph, and causes tidy to error out if that version of the\n'go' command would load any imported package from a different module\nversion. By default, tidy acts as if the -compat flag were set to the\nversion prior to the one indicated by the 'go' directive in the go.mod\nfile.\n\nThe -x flag causes tidy to print the commands download executes.\n\nSee https://go.dev/ref/mod#go-mod-tidy for more about 'go mod tidy'.\n\t",
    run: run_tidy,
}

let mutable tidy_e: boolean = false

let mutable tidy_diff: boolean = false

let mutable tidy_go = GoVersionFlag {}

let mutable tidy_compat = GoVersionFlag {}

function init() {
    cmd_tidy.flag.bool_var(&cfg::build_v, "v", false, "")
    cmd_tidy.flag.bool_var(&cfg::build_x, "x", false, "")
    cmd_tidy.flag.bool_var(&tidy_e, "e", false, "")
    cmd_tidy.flag.bool_var(&tidy_diff, "diff", false, "")
    cmd_tidy.flag.var(&tidy_go, "go", "")
    cmd_tidy.flag.var(&tidy_compat, "compat", "")
    base::add_chdir_flag(&cmd_tidy.flag)
    base::add_mod_common_flags(&cmd_tidy.flag)
}

// A goVersionFlag is a flag.Value representing a supported Go version.
// (Note that the -go argument to 'go mod edit' is *not* a goVersionFlag.
// It intentionally allows newer-than-supported versions as arguments.)
struct GoVersionFlag {
    v: string,
}

export function (f: &GoVersionFlag).string() -> string {
    return f.v
}

export function (f: &GoVersionFlag).get() -> any {
    return f.v
}

export function (mutable f: &GoVersionFlag).set(s: string) -> Error {
    if s != "" {
        let latest = gover::local()
        if not modfile::go_version_re.match_string(s) {
            return fmt::errorf("expecting a Go version like %q", latest)
        }
        if gover::compare(s, latest) > 0 {
            return fmt::errorf("maximum supported Go version is %s", latest)
        }
    }
    f.v = s
    return nil
}

function run_tidy(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    if args.length() > 0 {
        base::fatalf("go: 'go mod tidy' accepts no arguments")
    }
    module_loader.force_use_modules = true
    module_loader.root_mode = modload::NEED_ROOT
    let go_version = tidy_go.string()
    if go_version != "" and gover::compare(gover::local(), go_version) < 0 {
        toolchain::switch_or_fatal(module_loader, ctx, &gover::TooNewError { what: "-go flag", go_version: go_version })
    }
    modload::load_packages(module_loader, ctx, modload::PackageOpts {
        tidy_go_version: tidy_go.string(),
        tags: imports::any_tags(),
        tidy: true,
        tidy_diff: tidy_diff,
        tidy_compatible_version: tidy_compat.string(),
        vendor_modules_in_goroot_src: true,
        resolve_missing_imports: true,
        load_tests: true,
        allow_errors: tidy_e,
        silence_missing_std_imports: true,
        switcher: toolchain::new_switcher(module_loader),
    }, "all")
}
