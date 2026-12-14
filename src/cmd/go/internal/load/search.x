// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/load/search.go
module load

import path.filepath
import strings
import cmd.go.internal.modload
import cmd.go.internal.search
import cmd.internal.pkgpattern

// MatchPackage(pattern, cwd)(p) reports whether package p matches pattern in the working directory cwd.
export function match_package(mutable pattern: string, cwd: string) -> (&modload::Loader, &Package) -> boolean {
    when {
        search::is_relative_path(pattern) => {
            let mutable dir: string = ""
            let i = strings::index(pattern, "...")
            if i < 0 {
                (dir, pattern) = (pattern, "")
            } else {
                let j = strings::last_index(pattern[..<i], "/")
                (dir, pattern) = (pattern[..<j], pattern[j + 1..])
            }
            dir = filepath::join(cwd, dir)
            if pattern == "" {
                return function(_: &modload::Loader, p: &Package) -> boolean {
                    return p.package_public.dir == dir
                }
            }
            let match_path = pkgpattern::match_pattern(pattern)
            return function(_: &modload::Loader, p: &Package) -> boolean {
                let (mutable rel, err) = filepath::rel(dir, p.package_public.dir)
                if err != nil {
                    return false
                }
                rel = filepath::to_slash(rel)
                if rel == ".." or strings::has_prefix(rel, "../") {
                    return false
                }
                return match_path(rel)
            }
        }
        pattern == "all" => {
            return function(_: &modload::Loader, p: &Package) -> boolean {
                return true
            }
        }
        pattern == "std" => {
            return function(_: &modload::Loader, p: &Package) -> boolean {
                return p.package_public.standard
            }
        }
        pattern == "cmd" => {
            return function(_: &modload::Loader, p: &Package) -> boolean {
                return p.package_public.standard and strings::has_prefix(p.package_public.import_path, "cmd/")
            }
        }
        _ => {
            return function(mutable s: &modload::Loader, p: &Package) -> boolean {
                when {
                    pattern == "tool" and s.enabled() => {
                        return s.main_modules.tools()[p.package_public.import_path]
                    }
                    pattern == "work" and s.enabled() => {
                        return p.package_public.module != nil and s.main_modules.contains(p.package_public.module.path)
                    }
                    _ => {
                        let match_path = pkgpattern::match_pattern(pattern)
                        return match_path(p.package_public.import_path)
                    }
                }
            }
        }
    }
}
