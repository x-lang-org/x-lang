// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/config.go
module ld

import fmt
import internal.buildcfg
import internal.platform

// A BuildMode indicates the sort of object we are building.
// Possible build modes are the same as those for the -buildmode flag
// in cmd/go, and are documented in 'go help buildmode'.
export type BuildMode = uint8

export const BUILD_MODE_UNSET: BuildMode = 0

export const BUILD_MODE_EXE: BuildMode = 1

export const BUILD_MODE_PIE: BuildMode = 2

export const BUILD_MODE_C_ARCHIVE: BuildMode = 3

export const BUILD_MODE_C_SHARED: BuildMode = 4

export const BUILD_MODE_SHARED: BuildMode = 5

export const BUILD_MODE_PLUGIN: BuildMode = 6

// BuildMode.set implements flag.Value to set the build mode based on the argument
// to the -buildmode flag.
export function (mutable mode: &BuildMode).set(s: string) -> Error {
    when s is {
        "exe" => {
            when buildcfg::goos + "/" + buildcfg::goarch is {
                "darwin/arm64" | "windows/arm64" => {
                    *mode = BUILD_MODE_PIE
                }
                _ => {
                    *mode = BUILD_MODE_EXE
                }
            }
        }
        "pie" => {
            *mode = BUILD_MODE_PIE
        }
        "c-archive" => {
            *mode = BUILD_MODE_C_ARCHIVE
        }
        "c-shared" => {
            *mode = BUILD_MODE_C_SHARED
        }
        "shared" => {
            *mode = BUILD_MODE_SHARED
        }
        "plugin" => {
            *mode = BUILD_MODE_PLUGIN
        }
        _ => {
            return fmt::errorf("invalid buildmode: %q", s)
        }
    }
    if not platform::build_mode_supported("gc", s, buildcfg::goos, buildcfg::goarch) {
        return fmt::errorf("buildmode %s not supported on %s/%s", s, buildcfg::goos, buildcfg::goarch)
    }
    return nil
}

export function (mode: BuildMode).string() -> string {
    when mode is {
        BUILD_MODE_UNSET => {
            return ""
        }
        BUILD_MODE_EXE => {
            return "exe"
        }
        BUILD_MODE_PIE => {
            return "pie"
        }
        BUILD_MODE_C_ARCHIVE => {
            return "c-archive"
        }
        BUILD_MODE_C_SHARED => {
            return "c-shared"
        }
        BUILD_MODE_SHARED => {
            return "shared"
        }
        BUILD_MODE_PLUGIN => {
            return "plugin"
        }
    }
    return fmt::sprintf("BuildMode(%d)", mode as uint8)
}

// LinkMode indicates whether an external linker is used for the final link.
export type LinkMode = uint8

export const LINK_AUTO: LinkMode = 0

export const LINK_INTERNAL: LinkMode = 1

export const LINK_EXTERNAL: LinkMode = 2

export function (mutable mode: &LinkMode).set(s: string) -> Error {
    when s is {
        "auto" => {
            *mode = LINK_AUTO
        }
        "internal" => {
            *mode = LINK_INTERNAL
        }
        "external" => {
            *mode = LINK_EXTERNAL
        }
        _ => {
            return fmt::errorf("invalid linkmode: %q", s)
        }
    }
    return nil
}

export function (mode: &LinkMode).string() -> string {
    when *mode is {
        LINK_AUTO => {
            return "auto"
        }
        LINK_INTERNAL => {
            return "internal"
        }
        LINK_EXTERNAL => {
            return "external"
        }
    }
    return fmt::sprintf("LinkMode(%d)", (*mode) as uint8)
}

// must_link_external reports whether the program being linked requires
// the external linker be used to complete the link.
function must_link_external(mutable ctxt: &Link) -> (boolean, string) {
    let res: boolean = false
    let reason: string = ""
    if ctxt.debugvlog > 1 {
        defer function() {
            if res {
                ctxt.logf("external linking is forced by: %s\n", reason)
            }
        }()
    }
    if platform::must_link_external(buildcfg::goos, buildcfg::goarch, false) {
        return (true, fmt::sprintf("%s/%s requires external linking", buildcfg::goos, buildcfg::goarch))
    }
    if *flag_msan {
        return (true, "msan")
    }
    if *flag_asan {
        return (true, "asan")
    }
    if iscgo and platform::must_link_external(buildcfg::goos, buildcfg::goarch, true) {
        return (true, buildcfg::goarch + " does not support internal cgo")
    }
    when ctxt.target.build_mode is {
        BUILD_MODE_C_ARCHIVE => {
            return (true, "buildmode=c-archive")
        }
        BUILD_MODE_C_SHARED => {
            if buildcfg::goarch == "wasm" {
                break
            }
            return (true, "buildmode=c-shared")
        }
        BUILD_MODE_PIE => {
            if not platform::internal_link_pie_supported(buildcfg::goos, buildcfg::goarch) {
                return (true, "buildmode=pie")
            }
        }
        BUILD_MODE_PLUGIN => {
            return (true, "buildmode=plugin")
        }
        BUILD_MODE_SHARED => {
            return (true, "buildmode=shared")
        }
    }
    if ctxt.target.link_shared {
        return (true, "dynamically linking with a shared library")
    }
    if unknown_obj_format {
        return (true, "some input objects have an unrecognized file format")
    }
    if dynimportfail.length() > 0 {
        return (true, fmt::sprintf("some packages could not be built to support internal linking (%v)", dynimportfail))
    }
    return (false, "")
}

// determine_link_mode sets ctxt.LinkMode.
// It is called after flags are processed and inputs are processed,
// so the ctxt.LinkMode variable has an initial value from the -linkmode
// flag and the iscgo, externalobj, and unknownObjFormat variables are set.
function determine_link_mode(mutable ctxt: &Link) {
    let (ext_needed, ext_reason) = must_link_external(ctxt)
    let mutable via = ""
    if ctxt.target.link_mode == LINK_AUTO {
        when buildcfg::getgoextlinkenabled() is {
            "0" => {
                ctxt.target.link_mode = LINK_INTERNAL
                via = "via GO_EXTLINK_ENABLED "
            }
            "1" => {
                ctxt.target.link_mode = LINK_EXTERNAL
                via = "via GO_EXTLINK_ENABLED "
            }
            _ => {
                let prefer_external = preferlinkext.length() != 0
                if prefer_external and ctxt.debugvlog > 0 {
                    ctxt.logf("external linking prefer list is %v\n", preferlinkext)
                }
                if ext_needed or (iscgo and (externalobj or prefer_external)) {
                    ctxt.target.link_mode = LINK_EXTERNAL
                } else {
                    ctxt.target.link_mode = LINK_INTERNAL
                }
            }
        }
    }
    if ctxt.target.link_mode == LINK_INTERNAL and ext_needed {
        exitf("internal linking requested %sbut external linking required: %s", via, ext_reason)
    }
}
