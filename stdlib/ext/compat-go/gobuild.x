// X standard library: Go build context and package metadata (module gobuild)
//
// Implements the public surface of Go's go/build package that does not depend
// on reading the filesystem: ImportMode flags, IsLocalImport, path-list
// splitting/joining, filename match rules (GOOS/GOARCH suffixes and build
// constraints), and the Context/Package/Directive metadata records.

module gobuild

import errors
import filesystem
import goconstraint
import path
import strings

alias GoImportMode = integer
constant GOBUILD_ALLOW_BINARY = 1
constant GOBUILD_FIND_ONLY = 2
constant GOBUILD_IGNORE_VENDOR = 4
constant GOBUILD_IMPORT_COMMENT = 8

record GoBuildDirective {
    pos: integer,
    text: string,
}

record GoBuildContext {
    goarch: string,
    goos: string,
    compiler: string,
    goroot: string,
    gopath: string,
    dir: string,
    build_tags: [string],
    tool_tags: [string],
    release_tags: [string],
    cgo_enabled: boolean,
    install_suffix: string,
    use_all_files: boolean,
}

record GoBuildPackage {
    dir: string,
    name: string,
    import_comment: string,
    doc: string,
    import_path: string,
    root: string,
    src_root: string,
    pkg_root: string,
    pkg_obj: string,
    pkg_target_root: string,
    bin_dir: string,
    goroot: boolean,
    import_pos: [[string]],
    imports: [string],
    test_import_pos: [[string]],
    test_imports: [string],
    x_test_import_pos: [[string]],
    x_test_imports: [string],
    embed_pattern_pos: [[string]],
    embed_patterns: [string],
    test_embed_pattern_pos: [[string]],
    test_embed_patterns: [string],
    x_test_embed_pattern_pos: [[string]],
    x_test_embed_patterns: [string],
    go_files: [string],
    cgo_files: [string],
    test_go_files: [string],
    x_test_go_files: [string],
    invalid_go_files: [string],
    ignored_go_files: [string],
    ignored_other_files: [string],
    cgo_cflags: [string],
    cgo_cppflags: [string],
    cgo_cxxflags: [string],
    cgo_fflags: [string],
    cgo_ldflags: [string],
    cgo_pkg_config: [string],
    c_files: [string],
    cxx_files: [string],
    m_files: [string],
    h_files: [string],
    f_files: [string],
    s_files: [string],
    syso_files: [string],
    swig_files: [string],
    swig_cxx_files: [string],
    conflict_dir: string,
    binary_only: boolean,
    directives: [GoBuildDirective],
    test_directives: [GoBuildDirective],
    x_test_directives: [GoBuildDirective],
    all_tags: [string],
}

record GoBuildMultiplePackageError {
    dir: string,
    packages: [string],
    files: [string],
}

record GoBuildNoGoError {
    dir: string,
}

function gobuild_default_context() -> GoBuildContext {
    return GoBuildContext(goarch: "amd64", goos: "windows", compiler: "gc", goroot: "", gopath: "", dir: "", build_tags: [], tool_tags: [], release_tags: ["go1.1", "go1.2", "go1.3", "go1.4", "go1.5", "go1.6", "go1.7", "go1.8", "go1.9", "go1.10", "go1.11", "go1.12", "go1.13", "go1.14", "go1.15", "go1.16", "go1.17", "go1.18", "go1.19", "go1.20", "go1.21", "go1.22", "go1.23", "go1.24", "go1.25", "go1.26", "go1.27"], cgo_enabled: false, install_suffix: "", use_all_files: false)
}

function gobuild_is_abs_path(ctx: GoBuildContext, p: string) -> boolean {
    return path.is_absolute(p)
}

function gobuild_is_dir(ctx: GoBuildContext, p: string) -> boolean {
    // Path-level check: trailing separator or "." or ".." or empty means directory;
    // without filesystem access, use the structural convention.
    if p.length() == 0 then { return true }
    if p == "." or p == ".." then { return true }
    let last = p[p.length() - 1]
    return last == '/' or last == '\\'
}

function gobuild_join_path(ctx: GoBuildContext, elements: [string]) -> string {
    return path.join(elements)
}

function gobuild_split_path_list(ctx: GoBuildContext, text: string) -> [string] {
    if text.length() == 0 then {
        return []
    }
    return strings.split(text, target_list_separator())
}

function target_list_separator() -> string {
    return ";"
}

function gobuild_is_local_import(p: string) -> boolean {
    if p == "" then { return false }
    if p[0] == '.' then {
        return p == "." or p == ".." or (p.length() > 1 and p[1] == '/') or (p.length() > 2 and p[1] == '.' and p[2] == '/')
    }
    if p[0] == '/' or p[0] == '\\' then { return true }
    return false
}

function gobuild_match_tag(ctx: GoBuildContext, tag: string) -> boolean {
    if tag == ctx.goos or tag == ctx.goarch or tag == ctx.compiler then { return true }
    if tag == "unix" then {
        return ctx.goos == "linux" or ctx.goos == "android" or ctx.goos == "darwin" or ctx.goos == "ios" or ctx.goos == "freebsd" or ctx.goos == "netbsd" or ctx.goos == "openbsd" or ctx.goos == "dragonfly" or ctx.goos == "solaris" or ctx.goos == "illumos" or ctx.goos == "aix" or ctx.goos == "hurd"
    }
    if ctx.cgo_enabled and tag == "cgo" then { return true }
    let mutable i = 0
    while i < ctx.build_tags.length() {
        if ctx.build_tags[i] == tag then { return true }
        i += 1
    }
    i = 0
    while i < ctx.tool_tags.length() {
        if ctx.tool_tags[i] == tag then { return true }
        i += 1
    }
    i = 0
    while i < ctx.release_tags.length() {
        if ctx.release_tags[i] == tag then { return true }
        i += 1
    }
    return false
}

function gobuild_has_go_os_arch_suffix(ctx: GoBuildContext, name: string) -> boolean {
    // true = matches context, false = excluded by GOOS/GOARCH file suffix
    // Mirrors go/build goodOSArchFile: ignore any extension and the prefix
    // before the first underscore, strip a trailing "test", then recognize
    // _GOOS, _GOARCH, and _GOOS_GOARCH suffixes.
    let mutable stem_end = 0
    while stem_end < name.length() and name[stem_end] != '.' {
        stem_end += 1
    }
    let stem = name[from 0 until stem_end]
    let mutable first_us = 0
    while first_us < stem.length() and stem[first_us] != '_' {
        first_us += 1
    }
    if first_us >= stem.length() then { return true }
    let suffix = stem[from first_us until stem.length()]
    let mutable parts = strings.split(suffix, "_")
    if parts.length() > 1 and parts[parts.length() - 1] == "test" then {
        parts = parts[from 0 until parts.length() - 1]
    }
    let n = parts.length()
    if n >= 2 and is_known_goos(parts[n - 2]) and is_known_goarch(parts[n - 1]) then {
        return gobuild_match_tag(ctx, parts[n - 2]) and gobuild_match_tag(ctx, parts[n - 1])
    }
    if n >= 1 and (is_known_goos(parts[n - 1]) or is_known_goarch(parts[n - 1])) then {
        return gobuild_match_tag(ctx, parts[n - 1])
    }
    return true
}

function is_known_goos(s: string) -> boolean {
    let names = ["aix", "android", "darwin", "dragonfly", "freebsd", "hurd", "illumos", "ios", "js", "linux", "nacl", "netbsd", "openbsd", "plan9", "solaris", "wasip1", "windows", "zos"]
    let mutable i = 0
    while i < names.length() {
        if names[i] == s then { return true }
        i += 1
    }
    return false
}

function is_known_goarch(s: string) -> boolean {
    let names = ["386", "amd64", "amd64p32", "arm", "armbe", "arm64", "arm64be", "loong64", "mips", "mipsle", "mips64", "mips64le", "mips64p32", "mips64p32le", "ppc", "ppc64", "ppc64le", "riscv", "riscv64", "s390", "s390x", "sparc", "sparc64", "wasm"]
    let mutable i = 0
    while i < names.length() {
        if names[i] == s then { return true }
        i += 1
    }
    return false
}

function gobuild_match_file(ctx: GoBuildContext, filename: string) -> boolean {
    let base = path.base_name(filename)
    if base.length() == 0 then { return false }
    if base[0] == '_' or base[0] == '.' then { return false }
    if base.length() > 3 and strings.ends_with(base, ".syso") then {
        return ctx.goos != "" and true
    }
    if strings.ends_with(base, ".go") then {
        let stem = base[from 0 until base.length() - 3]
        return gobuild_has_go_os_arch_suffix(ctx, stem)
    }
    return gobuild_has_go_os_arch_suffix(ctx, base)
}

function gobuild_src_dirs(ctx: GoBuildContext) -> [string] {
    let mutable out: [string] = []
    if ctx.goroot.length() > 0 then {
        out.push(path.join([ctx.goroot, "src"]))
    }
    let gopaths = gobuild_split_path_list(ctx, ctx.gopath)
    let mutable i = 0
    while i < gopaths.length() {
        out.push(path.join([gopaths[i], "src"]))
        i += 1
    }
    if out.length() == 0 then {
        out.push(".")
    }
    return out
}

function gobuild_multiple_package_error_string(e: GoBuildMultiplePackageError) -> string {
    let mutable out = "found packages "
    let mutable i = 0
    while i < e.packages.length() {
        if i > 0 then { out = out + " and " }
        out = out + e.packages[i]
        i += 1
    }
    return out + " in " + e.dir
}

function gobuild_no_go_error_string(e: GoBuildNoGoError) -> string {
    return "no buildable Go source files in " + e.dir
}

function gobuild_package_is_command(p: GoBuildPackage) -> boolean {
    if p.name == "" then { return false }
    if p.name == "main" then { return true }
    return p.import_path == "main"
}


// --- Filesystem-backed context operations and Import/ImportDir ---

record GoBuildSubdir {
    rel: string,
    ok: boolean,
}

function gobuild_empty_package() -> GoBuildPackage {
    return GoBuildPackage(dir: "", name: "", import_comment: "", doc: "", import_path: "", root: "", src_root: "", pkg_root: "", pkg_obj: "", pkg_target_root: "", bin_dir: "", goroot: false, import_pos: [], imports: [], test_import_pos: [], test_imports: [], x_test_import_pos: [], x_test_imports: [], embed_pattern_pos: [], embed_patterns: [], test_embed_pattern_pos: [], test_embed_patterns: [], x_test_embed_pattern_pos: [], x_test_embed_patterns: [], go_files: [], cgo_files: [], test_go_files: [], x_test_go_files: [], invalid_go_files: [], ignored_go_files: [], ignored_other_files: [], cgo_cflags: [], cgo_cppflags: [], cgo_cxxflags: [], cgo_fflags: [], cgo_ldflags: [], cgo_pkg_config: [], c_files: [], cxx_files: [], m_files: [], h_files: [], f_files: [], s_files: [], syso_files: [], swig_files: [], swig_cxx_files: [], conflict_dir: "", binary_only: false, directives: [], test_directives: [], x_test_directives: [], all_tags: [])
}

function gobuild_arch_char(goarch: string) -> string {
    // Go 1.27 ArchChar always returns "?" with an error; the second result
    // is reported by gobuild.arch_char_error.
    return "?"
}

function gobuild_arch_char_error(goarch: string) -> string {
    return "architecture letter no longer used"
}

function gobuild_tool_dir(ctx: GoBuildContext) -> string {
    let mutable root = ctx.goroot
    if root.length() == 0 then { root = "." }
    return path.join([root, "pkg", "tool", ctx.goos + "_" + ctx.goarch])
}

function gobuild_to_slash(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        if text[i] == '\\' then {
            out.append("/")
        } else {
            out.append_char(text[i])
        }
        i += 1
    }
    return out.to_string()
}

function gobuild_has_subdir(ctx: GoBuildContext, root: string, dir: string) -> GoBuildSubdir {
    let cleaned_root = gobuild_to_slash(path.clean(root))
    let cleaned_dir = gobuild_to_slash(path.clean(dir))
    let mutable prefix = cleaned_root
    if prefix.length() == 0 or prefix[prefix.length() - 1] != '/' then {
        prefix = prefix + "/"
    }
    if cleaned_dir.length() >= prefix.length() and strings.starts_with(cleaned_dir, prefix) then {
        let rel = cleaned_dir[from prefix.length() until cleaned_dir.length()]
        return GoBuildSubdir(rel: rel, ok: true)
    }
    return GoBuildSubdir(rel: "", ok: false)
}

function gobuild_open_file(ctx: GoBuildContext, file_path: string) -> Result<File, Error> {
    return filesystem.open(file_path, true, false, false, false, false)
}

function gobuild_read_dir(ctx: GoBuildContext, dir_path: string) -> Result<[FileInfo], Error> {
    let listed = filesystem.list_directory(dir_path)
    when listed is {
        Result.ok(value: entries) => {
            let mutable out: [FileInfo] = []
            let mutable i = 0
            while i < entries.length() {
                let full = path.join([dir_path, entries[i].name])
                let info = filesystem.metadata(full)
                when info is {
                    Result.ok(value: meta) => { out.push(meta) }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                i += 1
            }
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function gobuild_package_name(content: string) -> string {
    let lines = strings.split(content, "\n")
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(lines[i])
        if strings.starts_with(line, "package ") then {
            let rest = strings.trim(line[from 8 until line.length()])
            let mutable j = 0
            while j < rest.length() and rest[j] != ' ' and rest[j] != '\t' and rest[j] != ';' and rest[j] != '/' {
                j += 1
            }
            return rest[from 0 until j]
        }
        i += 1
    }
    return ""
}

function gobuild_package_doc(content: string) -> string {
    let lines = strings.split(content, "\n")
    let mutable out: [string] = []
    let mutable i = 0
    let mutable done = false
    while i < lines.length() and not done {
        let line = strings.trim(lines[i])
        if strings.starts_with(line, "package ") then {
            done = true
        } else if strings.starts_with(line, "//") then {
            let mutable text = line[from 2 until line.length()]
            if text.length() > 0 and text[0] == ' ' then {
                text = text[from 1 until text.length()]
            }
            out.push(text)
        }
        i += 1
    }
    let mutable result = ""
    let mutable j = 0
    while j < out.length() {
        if j > 0 then { result = result + "\n" }
        result = result + out[j]
        j += 1
    }
    return result
}

function gobuild_quoted_at(line: string, start: integer) -> string {
    let mutable i = start
    while i < line.length() and line[i] != '"' {
        i += 1
    }
    if i >= line.length() then { return "" }
    let begin = i + 1
    i = begin
    while i < line.length() and line[i] != '"' {
        i += 1
    }
    if i >= line.length() then { return "" }
    return line[from begin until i]
}

function gobuild_collect_imports(content: string) -> [string] {
    let lines = strings.split(content, "\n")
    let mutable out: [string] = []
    let mutable in_block = false
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(lines[i])
        if in_block then {
            if strings.starts_with(line, ")") then {
                in_block = false
            } else if strings.contains(line, "\"") then {
                let p = gobuild_quoted_at(line, 0)
                if p.length() > 0 then { out.push(p) }
            }
        } else if strings.starts_with(line, "import (") then {
            in_block = true
        } else if strings.starts_with(line, "import ") then {
            let p = gobuild_quoted_at(line, 7)
            if p.length() > 0 then { out.push(p) }
        }
        i += 1
    }
    return out
}

function gobuild_list_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then { return true }
        i += 1
    }
    return false
}

function gobuild_merge_strings(dst: [string], src: [string]) -> [string] {
    let mutable out = dst
    let mutable i = 0
    while i < src.length() {
        if not gobuild_list_contains(out, src[i]) then { out.push(src[i]) }
        i += 1
    }
    return out
}

function gobuild_sort_entries(entries: [DirEntry]) -> [DirEntry] {
    let mutable out = entries
    let mutable i = 1
    while i < out.length() {
        let item = out[i]
        let mutable j = i
        while j > 0 and item.name < out[j - 1].name {
            out[j] = out[j - 1]
            j -= 1
        }
        out[j] = item
        i += 1
    }
    return out
}

function gobuild_import_resolved(ctx: GoBuildContext, dir: string, import_path: string, mode: integer) -> Result<GoBuildPackage, Error> {
    let mutable pkg = gobuild_empty_package()
    pkg.dir = dir
    pkg.import_path = import_path
    if not filesystem.is_directory(dir) then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "cannot find package \"" + import_path + "\" in \"" + dir + "\""))
    }
    let listed = filesystem.list_directory(dir)
    let mutable raw_entries: [DirEntry] = []
    when listed is {
        Result.ok(value: entries) => { raw_entries = gobuild_sort_entries(entries) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable go_files: [string] = []
    let mutable cgo_files: [string] = []
    let mutable test_go_files: [string] = []
    let mutable x_test_go_files: [string] = []
    let mutable invalid_go_files: [string] = []
    let mutable ignored_go_files: [string] = []
    let mutable ignored_other_files: [string] = []
    let mutable c_files: [string] = []
    let mutable cxx_files: [string] = []
    let mutable m_files: [string] = []
    let mutable h_files: [string] = []
    let mutable f_files: [string] = []
    let mutable s_files: [string] = []
    let mutable syso_files: [string] = []
    let mutable swig_files: [string] = []
    let mutable swig_cxx_files: [string] = []
    let mutable imports: [string] = []
    let mutable package_name = ""
    let mutable package_doc = ""
    let mutable i = 0
    while i < raw_entries.length() {
        let name = raw_entries[i].name
        let is_dir = raw_entries[i].is_directory
        if is_dir then {
            // subdirectories do not contribute source files
        } else if name.length() > 0 and (name[0] == '_' or name[0] == '.') then {
            // ignored by the go tool
        } else if strings.ends_with(name, ".go") then {
            let is_test = strings.ends_with(name, "_test.go")
            let matched = gobuild_match_file(ctx, name)
            if not matched then {
                ignored_go_files.push(name)
            } else {
                let content_res = filesystem.read_text(path.join([dir, name]))
                let mutable content = ""
                let mutable read_ok = true
                when content_res is {
                    Result.ok(value: text) => { content = text }
                    Result.error(problem: e) => { read_ok = false }
                }
                if not read_ok then {
                    invalid_go_files.push(name)
                } else {
                    let pn = gobuild_package_name(content)
                    if pn.length() == 0 then {
                        invalid_go_files.push(name)
                    } else if is_test then {
                        if strings.ends_with(pn, "_test") then {
                            x_test_go_files.push(name)
                        } else {
                            if package_name.length() == 0 then { package_name = pn }
                            test_go_files.push(name)
                        }
                        imports = gobuild_merge_strings(imports, gobuild_collect_imports(content))
                    } else {
                        if package_name.length() == 0 then {
                            package_name = pn
                            package_doc = gobuild_package_doc(content)
                        } else if package_name != pn then {
                            invalid_go_files.push(name)
                        }
                        let file_imports = gobuild_collect_imports(content)
                        imports = gobuild_merge_strings(imports, file_imports)
                        if gobuild_list_contains(file_imports, "C") then {
                            cgo_files.push(name)
                        } else {
                            go_files.push(name)
                        }
                    }
                }
            }
        } else {
            let lower = strings.to_lower(name)
            if strings.ends_with(lower, ".c") then { c_files.push(name) }
            else if strings.ends_with(lower, ".cc") or strings.ends_with(lower, ".cpp") or strings.ends_with(lower, ".cxx") then { cxx_files.push(name) }
            else if strings.ends_with(lower, ".m") then { m_files.push(name) }
            else if strings.ends_with(lower, ".h") or strings.ends_with(lower, ".hh") or strings.ends_with(lower, ".hpp") or strings.ends_with(lower, ".hxx") then { h_files.push(name) }
            else if strings.ends_with(lower, ".f") or strings.ends_with(lower, ".for") or strings.ends_with(lower, ".f90") then { f_files.push(name) }
            else if strings.ends_with(lower, ".s") then { s_files.push(name) }
            else if strings.ends_with(lower, ".syso") then { syso_files.push(name) }
            else if strings.ends_with(lower, ".swig") then { swig_files.push(name) }
            else if strings.ends_with(lower, ".swigcxx") then { swig_cxx_files.push(name) }
            else { ignored_other_files.push(name) }
        }
        i += 1
    }
    if package_name.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "no buildable Go source files in " + dir))
    }
    pkg.name = package_name
    pkg.doc = package_doc
    pkg.go_files = go_files
    pkg.cgo_files = cgo_files
    pkg.test_go_files = test_go_files
    pkg.x_test_go_files = x_test_go_files
    pkg.invalid_go_files = invalid_go_files
    pkg.ignored_go_files = ignored_go_files
    pkg.ignored_other_files = ignored_other_files
    pkg.c_files = c_files
    pkg.cxx_files = cxx_files
    pkg.m_files = m_files
    pkg.h_files = h_files
    pkg.f_files = f_files
    pkg.s_files = s_files
    pkg.syso_files = syso_files
    pkg.swig_files = swig_files
    pkg.swig_cxx_files = swig_cxx_files
    pkg.imports = imports
    // root/src_root/pkg_root/bin_dir resolution
    let mut_goroot = ctx.goroot
    if mut_goroot.length() > 0 then {
        let goroot_src = path.join([mut_goroot, "src"])
        let sub = gobuild_has_subdir(ctx, goroot_src, dir)
        if sub.ok then {
            pkg.goroot = true
            pkg.root = mut_goroot
            pkg.src_root = goroot_src
            pkg.pkg_root = path.join([mut_goroot, "pkg", ctx.goos + "_" + ctx.goarch])
            pkg.pkg_target_root = pkg.pkg_root
            pkg.bin_dir = path.join([mut_goroot, "bin"])
        }
    }
    if pkg.root.length() == 0 then {
        let gopaths = gobuild_split_path_list(ctx, ctx.gopath)
        let mutable k = 0
        while k < gopaths.length() {
            if pkg.root.length() == 0 then {
                let src_root = path.join([gopaths[k], "src"])
                let sub = gobuild_has_subdir(ctx, src_root, dir)
                if sub.ok then {
                    pkg.root = gopaths[k]
                    pkg.src_root = src_root
                    pkg.pkg_root = path.join([gopaths[k], "pkg", ctx.goos + "_" + ctx.goarch])
                    pkg.pkg_target_root = pkg.pkg_root
                    pkg.bin_dir = path.join([gopaths[k], "bin"])
                }
            }
            k += 1
        }
    }
    if (mode & GOBUILD_FIND_ONLY) != 0 then {
        return Result.ok(value: pkg)
    }
    return Result.ok(value: pkg)
}

function gobuild_context_import(ctx: GoBuildContext, import_path: string, src_dir: string, mode: integer) -> Result<GoBuildPackage, Error> {
    if import_path.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "import \"\": invalid import path"))
    }
    if gobuild_is_local_import(import_path) then {
        let mutable full = import_path
        if src_dir.length() > 0 then {
            full = path.join([src_dir, import_path])
        }
        return gobuild_import_resolved(ctx, path.clean(full), import_path, mode)
    }
    let roots = gobuild_src_dirs(ctx)
    let mutable k = 0
    while k < roots.length() {
        let candidate = path.clean(path.join([roots[k], import_path]))
        if filesystem.is_directory(candidate) then {
            return gobuild_import_resolved(ctx, candidate, import_path, mode)
        }
        k += 1
    }
    return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "cannot find package \"" + import_path + "\" in any of: " + ctx.goroot + " " + ctx.gopath))
}

function gobuild_context_import_dir(ctx: GoBuildContext, dir: string, mode: integer) -> Result<GoBuildPackage, Error> {
    return gobuild_import_resolved(ctx, dir, ".", mode)
}

function gobuild_import(import_path: string, src_dir: string, mode: integer) -> Result<GoBuildPackage, Error> {
    return gobuild_context_import(gobuild_default_context(), import_path, src_dir, mode)
}

function gobuild_import_dir(dir: string, mode: integer) -> Result<GoBuildPackage, Error> {
    return gobuild_import_resolved(gobuild_default_context(), dir, ".", mode)
}
