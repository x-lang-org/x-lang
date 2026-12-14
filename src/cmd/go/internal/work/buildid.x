// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/work/buildid.go
module work

import bytes
import fmt
import os
import os.exec
import strings
import sync
import cmd.go.internal.base
import cmd.go.internal.cache
import cmd.go.internal.cfg
import cmd.go.internal.fsys
import cmd.go.internal.str
import cmd.internal.buildid
import cmd.internal.pathcache
import cmd.internal.quoted
import cmd.internal.telemetry.counter

const BUILD_ID_SEPARATOR = "/"

// action_id returns the action ID half of a build ID.
function action_id(build_id: string) -> string {
    let i = strings::index(build_id, BUILD_ID_SEPARATOR)
    if i < 0 {
        return build_id
    }
    return build_id[..<i]
}

// content_id returns the content ID half of a build ID.
function content_id(build_id: string) -> string {
    return build_id[strings::last_index(build_id, BUILD_ID_SEPARATOR) + 1..]
}

// Builder.tool_id returns the unique ID to use for the current copy of the
// named tool (asm, compile, cover, link).
// It is important that if the tool changes (for example a compiler bug is fixed
// and the compiler reinstalled), toolID returns a different string, so that old
// package archives look stale and are rebuilt (with the fixed compiler).
// This suggests using a content hash of the tool binary, as stored in the build ID.
// Unfortunately, we can't just open the tool binary, because the tool might be
// invoked via a wrapper program specified by -toolexec and we don't know
// what the wrapper program does. In particular, we want "-toolexec toolstash"
// to continue working: it does no good if "-toolexec toolstash" is executing a
// stashed copy of the compiler but the go command is acting as if it will run
// the standard copy of the compiler. The solution is to ask the tool binary to tell
// us its own build ID using the "-V=full" flag now supported by all tools.
// Then we know we're getting the build ID of the compiler that will actually run
// during the build. (How does the compiler binary know its own content hash?
// We store it there using updateBuildID after the standard link step.)
// A final twist is that we'd prefer to have reproducible builds for release toolchains.
// It should be possible to cross-compile for Windows from either Linux or Mac
// or Windows itself and produce the same binaries, bit for bit. If the tool ID,
// which influences the action ID half of the build ID, is based on the content ID,
// then the Linux compiler binary and Mac compiler binary will have different tool IDs
// and therefore produce executables with different action IDs.
// To avoid this problem, for releases we use the release version string instead
// of the compiler binary's content hash. This assumes that all compilers built
// on all different systems are semantically equivalent, which is of course only true
// modulo bugs. (Producing the exact same executables also requires that the different
// build setups agree on details like $GOROOT and file name paths, but at least the
// tool IDs do not make it impossible.)
function (mutable b: &Builder).tool_id(name: string) -> string {
    return b.tool_id_cache.do(name, function() -> string {
        let mutable path = base::tool(name)
        let mutable desc = "go tool " + name
        if name == "vet" {
            path = vet_tool
            desc = vet_tool
        }
        let cmdline = str::string_list(cfg::build_toolexec, path, "-V=full")
        let mutable cmd = exec::command(cmdline[0], cmdline[1..]...)
        let mutable stdout = strings::Builder {}
        let mutable stderr = strings::Builder {}
        cmd.stdout = &stdout
        cmd.stderr = &stderr
        {
            let err = cmd.run()
            if err != nil {
                if stderr.len() > 0 {
                    os::stderr.write_string(stderr.string())
                }
                base::fatalf("go: error obtaining buildID for %s: %v", desc, err)
            }
        }
        let line = stdout.string()
        let f = strings::fields(line)
        if f.length() < 3 or (f[0] != name and path != vet_tool) or f[1] != "version" or (strings::contains(f[2], "devel") and not strings::has_prefix(f[f.length() - 1], "buildID=")) {
            base::fatalf("go: parsing buildID from %s -V=full: unexpected output:\n\t%s", desc, line)
        }
        if strings::contains(f[2], "devel") {
            return content_id(f[f.length() - 1])
        }
        return strings::trim_space(line)
    })
}

// Builder.gcc_tool_id returns the unique ID to use for a tool that is invoked
// by the GCC driver. This is used particularly for gccgo, but this can also
// be used for gcc, g++, gfortran, etc.; those tools all use the GCC
// driver under different names. The approach used here should also
// work for sufficiently new versions of clang. Unlike toolID, the
// name argument is the program to run. The language argument is the
// type of input file as passed to the GCC driver's -x option.
// For these tools we have no -V=full option to dump the build ID,
// but we can run the tool with -v -### to reliably get the compiler proper
// and hash that. That will work in the presence of -toolexec.
// In order to get reproducible builds for released compilers, we
// detect a released compiler by the absence of "experimental" in the
// --version output, and in that case we just use the version string.
// gccToolID also returns the underlying executable for the compiler.
// The caller assumes that stat of the exe can be used, combined with the id,
// to detect changes in the underlying compiler. The returned exe can be empty,
// which means to rely only on the id.
function (mutable b: &Builder).gcc_tool_id(name: string, language: string) -> (string, string, Error) {
    let mutable id: string = ""
    let mutable exe: string = ""
    let mutable err: Error = nil
    let key = name + "." + language
    b.id.lock()
    id = b.gcc_tool_id_cache[key]
    exe = b.gcc_tool_id_cache[key + ".exe"]
    b.id.unlock()
    if id != "" {
        return (id, exe, nil)
    }
    let cmdline = str::string_list(cfg::build_toolexec, name, "-###", "-x", language, "-c", "-")
    let mutable cmd = exec::command(cmdline[0], cmdline[1..]...)
    cmd.env = os::environ().appending("LC_ALL=C")
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        return ("", "", fmt::errorf("%s: %v; output: %q", name, err, out))
    }
    let mutable version = ""
    let lines = strings::split(out as string, "\n")
    for line in lines {
        let fields = strings::fields(line)
        for (i, field) in fields {
            if strings::has_suffix(field, ":") {
                break
            }
            if field == "version" and i < fields.length() - 1 {
                let next = fields[i + 1]
                if next.length() > 0 and next[0] >= '0' and next[0] <= '9' {
                    version = line
                    break
                }
            }
        }
        if version != "" {
            break
        }
    }
    if version == "" {
        return ("", "", fmt::errorf("%s: can not find version number in %q", name, out))
    }
    if not strings::contains(version, "experimental") {
        id = version
    } else {
        let mutable compiler = ""
        for line in lines {
            if strings::has_prefix(line, " ") and not strings::has_prefix(line, " (in-process)") {
                compiler = line
                break
            }
        }
        if compiler == "" {
            return ("", "", fmt::errorf("%s: can not find compilation command in %q", name, out))
        }
        let (fields, _) = quoted::split(compiler)
        if fields.length() == 0 {
            return ("", "", fmt::errorf("%s: compilation command confusion %q", name, out))
        }
        exe = fields[0]
        if not strings::contains_any(exe, "/\\") {
            {
                let (lp, err) = pathcache::look_path(exe)
                if err == nil {
                    exe = lp
                }
            }
        }
        (id, err) = buildid::read_file(exe)
        if err != nil {
            return ("", "", err)
        }
        if id == "" {
            id = b.file_hash(exe)
        }
    }
    b.id.lock()
    b.gcc_tool_id_cache[key] = id
    b.gcc_tool_id_cache[key + ".exe"] = exe
    b.id.unlock()
    return (id, exe, nil)
}

// Check if assembler used by gccgo is GNU as.
function assembler_is_gas() -> boolean {
    let mutable cmd = exec::command(build_toolchain.compiler(), "-print-prog-name=as")
    let (assembler, err) = cmd.output()
    if err == nil {
        let mutable cmd = exec::command(strings::trim_space(assembler as string), "--version")
        let (out, err) = cmd.output()
        return err == nil and strings::contains(out as string, "GNU")
    } else {
        return false
    }
}

// Builder.gccgo_build_id_file creates an assembler file that records the
// action's build ID in an SHF_EXCLUDE section for ELF files or
// in a CSECT in XCOFF files.
function (mutable b: &Builder).gccgo_build_id_file(a: &Action) -> (string, Error) {
    let sfile = a.objdir + "_buildid.s"
    let mutable buf = bytes::Buffer {}
    if cfg::goos == "aix" {
        fmt::fprintf(&buf, "\t.csect .go.buildid[XO]\n")
    } else if (cfg::goos != "solaris" and cfg::goos != "illumos") or assembler_is_gas() {
        fmt::fprintf(&buf, "\t" + ".section .go.buildid,\"e\"" + "\n")
    } else if cfg::goarch == "sparc" or cfg::goarch == "sparc64" {
        fmt::fprintf(&buf, "\t" + ".section \".go.buildid\",#exclude" + "\n")
    } else {
        fmt::fprintf(&buf, "\t" + ".section .go.buildid,#exclude" + "\n")
    }
    fmt::fprintf(&buf, "\t.byte ")
    {
        let mutable i = 0
        while i < a.build_id_field.length() {
            if i > 0 {
                if i % 8 == 0 {
                    fmt::fprintf(&buf, "\n\t.byte ")
                } else {
                    fmt::fprintf(&buf, ",")
                }
            }
            fmt::fprintf(&buf, "%#02x", a.build_id_field[i])
            i += 1
        }
    }
    fmt::fprintf(&buf, "\n")
    if cfg::goos != "solaris" and cfg::goos != "illumos" and cfg::goos != "aix" {
        let mutable sec_type = "@progbits"
        if cfg::goarch == "arm" {
            sec_type = "%progbits"
        }
        fmt::fprintf(&buf, "\t" + ".section .note.GNU-stack,\"\",%s" + "\n", sec_type)
        fmt::fprintf(&buf, "\t" + ".section .note.GNU-split-stack,\"\",%s" + "\n", sec_type)
    }
    {
        let err = b.shell(a).write_file(sfile, buf.bytes())
        if err != nil {
            return ("", err)
        }
    }
    return (sfile, nil)
}

// Builder.build_id returns the build ID found in the given file.
// If no build ID is found, buildID returns the content hash of the file.
function (mutable b: &Builder).build_id(file: string) -> string {
    b.id.lock()
    let mutable id = b.build_id_cache[file]
    b.id.unlock()
    if id != "" {
        return id
    }
    let mutable err: Error = nil
    (id, err) = buildid::read_file(file)
    if err != nil {
        id = b.file_hash(file)
    }
    b.id.lock()
    b.build_id_cache[file] = id
    b.id.unlock()
    return id
}

// Builder.file_hash returns the content hash of the named file.
function (b: &Builder).file_hash(file: string) -> string {
    let (sum, err) = cache::file_hash(fsys::actual(file))
    if err != nil {
        return ""
    }
    return buildid::hash_to_string(sum)
}

let mutable counter_cache_hit = counter::new("go/buildcache/hit")

let mutable counter_cache_miss = counter::new("go/buildcache/miss")

let stdlib_recompiled = counter::new("go/buildcache/stdlib-recompiled")

let stdlib_recompiled_inc_once = sync::once_func(stdlib_recompiled.inc)

// test_run_action returns the run action for a test given the link action
// for the test binary, if the only (non-test-barrier) action that depend
// on the link action is the run action.
function test_run_action(a: &Action) -> &Action {
    if a.triggers.length() != 1 or a.triggers[0].mode != "test barrier" {
        return nil
    }
    let mutable run_action: &Action = nil
    for t in a.triggers[0].triggers {
        if t.mode == "test run" {
            if run_action != nil {
                return nil
            }
            run_action = t
        }
    }
    return run_action
}

// Builder.use_cache tries to satisfy the action a, which has action ID actionHash,
// by using a cached result from an earlier build.
// If useCache decides that the cache can be used, it sets a.buildID
// and a.built for use by parent actions and then returns true.
// Otherwise it sets a.buildID to a temporary build ID for use in the build
// and returns false. When useCache returns false the expectation is that
// the caller will build the target and then call updateBuildID to finish the
// build ID computation.
// When useCache returns false, it may have initiated buffering of output
// during a's work. The caller should defer b.flushOutput(a), to make sure
// that flushOutput is eventually called regardless of whether the action
// succeeds. The flushOutput call must happen after updateBuildID.
function (mutable b: &Builder).use_cache(mutable a: &Action, action_hash: cache::ActionID, target: string, print_output: boolean) -> boolean {
    let ok: boolean = false
    a.action_id = action_hash
    let action_id = buildid::hash_to_string(action_hash)
    if a.json != nil {
        a.json.action_id = action_id
    }
    let content_id = action_id
    a.build_id_field = action_id + BUILD_ID_SEPARATOR + content_id
    if a.mode == "link" {
        let mainpkg = a.deps[0]
        a.build_id_field = action_id + BUILD_ID_SEPARATOR + mainpkg.build_id_field + BUILD_ID_SEPARATOR + content_id
    }
    if cfg::build_a {
        {
            let mutable p = a.package
            if p != nil and not p.package_public.stale {
                p.package_public.stale = true
                p.package_public.stale_reason = "build -a flag in use"
            }
        }
        a.output = []
        return false
    }
    defer function() {
        if ok {
            counter_cache_hit.inc()
        } else {
            if a.package != nil and a.package.package_public.standard {
                stdlib_recompiled_inc_once()
            }
            counter_cache_miss.inc()
        }
    }()
    let c = cache::default()
    if target != "" {
        let (build_id, _) = buildid::read_file(target)
        if strings::has_prefix(build_id, action_id + BUILD_ID_SEPARATOR) {
            a.build_id_field = build_id
            if a.json != nil {
                a.json.build_id = a.build_id_field
            }
            a.built = target
            a.target = "DO NOT USE - " + a.mode
            return true
        }
        if not b.need_export and a.mode == "build" and a.triggers.length() == 1 and a.triggers[0].mode == "link" {
            {
                let id = strings::split(build_id, BUILD_ID_SEPARATOR)
                if id.length() == 4 and id[1] == action_id {
                    let old_build_id = a.build_id_field
                    a.build_id_field = id[1] + BUILD_ID_SEPARATOR + id[2]
                    let link_id = buildid::hash_to_string(b.link_action_id(a.triggers[0]))
                    if id[0] == link_id {
                        if print_output {
                            show_stdout(b, c, a, "stdout")
                            show_stdout(b, c, a, "link-stdout")
                        }
                        a.target = "DO NOT USE - main build pseudo-cache Target"
                        a.built = "DO NOT USE - main build pseudo-cache built"
                        if a.json != nil {
                            a.json.build_id = a.build_id_field
                        }
                        return true
                    }
                    a.build_id_field = old_build_id
                }
            }
        }
    }
    {
        let ra = test_run_action(a)
        if ra != nil and ra.try_cache != nil and ra.try_cache(b, ra, a) {
            if print_output {
                show_stdout(b, c, a.deps[0], "stdout")
                show_stdout(b, c, a.deps[0], "link-stdout")
            }
            a.target = "DO NOT USE -  pseudo-cache Target"
            a.built = "DO NOT USE - pseudo-cache built"
            return true
        }
    }
    {
        let (file, _, err) = cache::get_file(c, action_hash)
        if err == nil {
            if a.mode == "preprocess PGO profile" {
                a.built = file
                a.target = "DO NOT USE - using cache"
                return true
            }
            {
                let (build_id, err) = buildid::read_file(file)
                if err == nil {
                    if print_output {
                        when a.mode is {
                            "link" => {
                                for a1 in a.deps {
                                    show_stdout(b, c, a1, "link-stdout")
                                }
                            }
                            _ => {
                                show_stdout(b, c, a, "stdout")
                            }
                        }
                    }
                    a.built = file
                    a.target = "DO NOT USE - using cache"
                    a.build_id_field = build_id
                    if a.json != nil {
                        a.json.build_id = a.build_id_field
                    }
                    {
                        let mutable p = a.package
                        if p != nil and target != "" {
                            p.package_public.stale = true
                            p.package_public.stale_reason = "not installed but available in build cache"
                        }
                    }
                    return true
                }
            }
        }
    }
    {
        let mutable p = a.package
        if p != nil and not p.package_public.stale {
            p.package_public.stale = true
            p.package_public.stale_reason = "build ID mismatch"
            if b.is_cmd_list {
                for p1 in p.internal.imports {
                    if p1.package_public.stale and p1.package_public.stale_reason != "" {
                        if strings::has_prefix(p1.package_public.stale_reason, "stale dependency: ") {
                            p.package_public.stale_reason = p1.package_public.stale_reason
                            break
                        }
                        if strings::has_prefix(p.package_public.stale_reason, "build ID mismatch") {
                            p.package_public.stale_reason = "stale dependency: " + p1.package_public.import_path
                        }
                    }
                }
            }
        }
    }
    a.output = []
    return false
}

function show_stdout(mutable b: &Builder, c: cache::Cache, a: &Action, key: string) -> Error {
    let action_id = a.action_id
    let (stdout, stdout_entry, err) = cache::get_bytes(c, cache::subkey(action_id, key))
    if err != nil {
        return err
    }
    if stdout.length() > 0 {
        let mutable sh = b.shell(a)
        if cfg::build_x or cfg::build_n {
            sh.show_cmd("", "%s  # internal", join_unambiguously(str::string_list("cat", c.output_file(stdout_entry.output_id))))
        }
        if not cfg::build_n {
            sh.printf("%s", stdout)
        }
    }
    return nil
}

// Builder.flush_output flushes the output being queued in a.
function (mutable b: &Builder).flush_output(mutable a: &Action) {
    b.shell(a).printf("%s", a.output)
    a.output = nil
}

// Builder.update_build_id updates the build ID in the target written by action a.
// It requires that useCache was called for action a and returned false,
// and that the build was then carried out and given the temporary
// a.buildID to record as the build ID in the resulting package or binary.
// updateBuildID computes the final content ID and updates the build IDs
// in the binary.
// Keep in sync with src/cmd/buildid/buildid.go
function (mutable b: &Builder).update_build_id(mutable a: &Action, target: string) -> Error {
    let mutable sh = b.shell(a)
    if cfg::build_x or cfg::build_n {
        sh.show_cmd("", "%s # internal", join_unambiguously(str::string_list("go", "tool", "buildid", "-w", target)))
        if cfg::build_n {
            return nil
        }
    }
    let c = cache::default()
    when a.mode is {
        "build" => {
            cache::put_bytes(c, cache::subkey(a.action_id, "stdout"), a.output)
        }
        "link" => {
            for a1 in a.deps {
                {
                    let p1 = a1.package
                    if p1 != nil and p1.package_public.name == "main" {
                        cache::put_bytes(c, cache::subkey(a1.action_id, "link-stdout"), a.output)
                        break
                    }
                }
            }
        }
    }
    let (mutable r, mutable err) = os::open(target)
    if err != nil {
        return err
    }
    let mutable matches: [int64] = nil
    let mutable hash: [byte; 32] = ([byte; 32])::zero()
    (matches, hash, err) = buildid::find_and_hash(r, a.build_id_field, 0)
    r.close()
    if err != nil {
        return err
    }
    let new_id = a.build_id_field[..<strings::last_index(a.build_id_field, BUILD_ID_SEPARATOR)] + BUILD_ID_SEPARATOR + buildid::hash_to_string(hash)
    if new_id.length() != a.build_id_field.length() {
        return fmt::errorf("internal error: build ID length mismatch %q vs %q", a.build_id_field, new_id)
    }
    a.build_id_field = new_id
    if a.json != nil {
        a.json.build_id = a.build_id_field
    }
    if matches.length() == 0 {
        return nil
    }
    let mutable w: &os::File = nil
    (w, err) = os::open_file(target, os::O_RDWR, 0)
    if err != nil {
        return err
    }
    err = buildid::rewrite(w, matches, new_id)
    if err != nil {
        w.close()
        return err
    }
    {
        let err = w.close()
        if err != nil {
            return err
        }
    }
    if a.mode == "build" {
        let (mutable r, err) = os::open(target)
        if err == nil {
            if a.output == nil {
                panic("internal error: a.output not set")
            }
            let (output_id, _, err) = c.put(a.action_id, r)
            r.close()
            if err == nil and cfg::build_x {
                sh.show_cmd("", "%s # internal", join_unambiguously(str::string_list("cp", target, c.output_file(output_id))))
            }
            if b.need_export {
                if err != nil {
                    return err
                }
                a.package.package_public.export = c.output_file(output_id)
                a.package.package_public.build_id = a.build_id_field
            }
        }
    }
    {
        let (mutable c, ok) = try_as<&cache::DiskCache>(c)
        if a.mode == "link" and a.cache_executable and ok {
            let (mutable r, err) = os::open(target)
            if err == nil {
                if a.output == nil {
                    panic("internal error: a.output not set")
                }
                let mutable name = a.package.internal.exe_name
                if name == "" {
                    name = a.package.default_exec_name()
                }
                let (output_id, _, err) = c.put_executable(a.action_id, name + cfg::exe_suffix, r)
                r.close()
                a.cached_executable_field = c.output_file(output_id)
                if err == nil and cfg::build_x {
                    sh.show_cmd("", "%s # internal", join_unambiguously(str::string_list("cp", target, a.cached_executable_field)))
                }
            }
        }
    }
    return nil
}
