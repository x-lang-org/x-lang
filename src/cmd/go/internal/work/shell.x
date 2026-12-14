// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/work/shell.go
module work

import bytes
import cmd.go.internal.base
import cmd.go.internal.cache
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.str
import cmd.internal.par
import cmd.internal.pathcache
import errors
import fmt
import io
import io.fs
import os
import os.exec
import path.filepath
import runtime
import strconv
import strings
import sync
import time

// A Shell runs shell commands and performs shell-like file system operations.
// Shell tracks context related to running commands, and form a tree much like
// context.Context.
export struct Shell {
    action: &Action,
    shell_shared: &ShellShared,
}

// ShellShared is Shell state shared across all Shells derived from a single
// root shell (generally a single Builder).
struct ShellShared {
    work_dir: string,
    print_lock: sync::Mutex,
    printer: load::Printer,
    script_dir: string,
    mkdir_cache: par::Cache<string, Error>,
}

// new_shell returns a new Shell.
// Shell will internally serialize calls to the printer.
// If printer is nil, it uses load.DefaultPrinter.
export function new_shell(work_dir: string, mutable printer: load::Printer) -> &Shell {
    if printer == nil {
        printer = load::default_printer()
    }
    let shared = &ShellShared { work_dir: work_dir, printer: printer }
    return &Shell { shell_shared: shared }
}

function (sh: &Shell).pkg() -> &load::Package {
    if sh.action == nil {
        return nil
    }
    return sh.action.package
}

// Shell.printf emits a to this Shell's output stream, formatting it like fmt.Printf.
// It is safe to call concurrently.
export function (mutable sh: &Shell).printf(format: string, a: [any]...) {
    sh.shell_shared.print_lock.lock()
    defer sh.shell_shared.print_lock.unlock()
    sh.shell_shared.printer.printf(sh.pkg(), format, a...)
}

function (mutable sh: &Shell).printf_locked(format: string, a: [any]...) {
    sh.shell_shared.printer.printf(sh.pkg(), format, a...)
}

// Shell.errorf reports an error on sh's package and sets the process exit status to 1.
export function (mutable sh: &Shell).errorf(format: string, a: [any]...) {
    sh.shell_shared.print_lock.lock()
    defer sh.shell_shared.print_lock.unlock()
    sh.shell_shared.printer.errorf(sh.pkg(), format, a...)
}

// Shell.with_action returns a Shell identical to sh, but bound to Action a.
export function (sh: &Shell).with_action(a: &Action) -> &Shell {
    let mutable sh2 = *sh
    sh2.action = a
    return &sh2
}

// Builder.shell returns a shell for running commands on behalf of Action a.
export function (mutable b: &Builder).shell(mutable a: &Action) -> &Shell {
    if a == nil {
        panic("nil Action")
    }
    if a.sh == nil {
        a.sh = b.background_sh.with_action(a)
    }
    return a.sh
}

// Builder.background_shell returns a Builder-wide Shell that's not bound to any Action.
// Try not to use this unless there's really no sensible Action available.
export function (b: &Builder).background_shell() -> &Shell {
    return b.background_sh
}

// Shell.move_or_copy_file is like 'mv src dst' or 'cp src dst'.
function (mutable sh: &Shell).move_or_copy_file(dst: string, src: string, perm: fs::FileMode, force: boolean) -> Error {
    if cfg::build_n {
        sh.show_cmd("", "mv %s %s", src, dst)
        return nil
    }
    let mutable err = check_dst_overwrite(dst, force)
    if err != nil {
        return err
    }
    let (dir, _, _) = cache::default_dir()
    if strings::has_prefix(src, dir) {
        return sh.copy_file(dst, src, perm, force)
    }
    if runtime::GOOS == "windows" {
        return sh.copy_file(dst, src, perm, force)
    }
    {
        let (fi, err) = os::stat(filepath::dir(dst))
        if err == nil {
            if fi.is_dir() and fi.mode() & fs::MODE_SETGID != 0 {
                return sh.copy_file(dst, src, perm, force)
            }
        }
    }
    let mutable mode = perm
    let mutable f: &os::File = nil
    (f, err) = os::open_file(filepath::clean(dst) + "-go-tmp-umask", os::O_WRONLY | os::O_CREATE | os::O_EXCL, perm)
    if err == nil {
        let (fi, err) = f.stat()
        if err == nil {
            mode = fi.mode() & 0o777
        }
        let name = f.name()
        f.close()
        os::remove(name)
    }
    {
        let err = os::chmod(src, mode)
        if err == nil {
            {
                let err = os::rename(src, dst)
                if err == nil {
                    if cfg::build_x {
                        sh.show_cmd("", "mv %s %s", src, dst)
                    }
                    return nil
                }
            }
        }
    }
    return sh.copy_file(dst, src, perm, force)
}

// Shell.copy_file is like 'cp src dst'.
export function (mutable sh: &Shell).copy_file(dst: string, src: string, perm: fs::FileMode, force: boolean) -> Error {
    if cfg::build_n or cfg::build_x {
        sh.show_cmd("", "cp %s %s", src, dst)
        if cfg::build_n {
            return nil
        }
    }
    let (mutable sf, mutable err) = os::open(src)
    if err != nil {
        return err
    }
    defer sf.close()
    err = check_dst_overwrite(dst, force)
    if err != nil {
        return err
    }
    if runtime::GOOS == "windows" {
        {
            let (_, err) = os::stat(dst + "~")
            if err == nil {
                os::remove(dst + "~")
            }
        }
    }
    mayberemovefile(dst)
    let mutable df: &os::File = nil
    (df, err) = os::open_file(dst, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, perm)
    if err != nil and runtime::GOOS == "windows" {
        {
            let err = os::rename(dst, dst + "~")
            if err == nil {
                os::remove(dst + "~")
            }
        }
        (df, err) = os::open_file(dst, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, perm)
    }
    if err != nil {
        return fmt::errorf("copying %s: %w", src, err)
    }
    (_, err) = io::copy(df, sf)
    df.close()
    if err != nil {
        mayberemovefile(dst)
        return fmt::errorf("copying %s to %s: %v", src, dst, err)
    }
    return nil
}

// mayberemovefile removes a file only if it is a regular file
// When running as a user with sufficient privileges, we may delete
// even device files, for example, which is not intended.
function mayberemovefile(s: string) {
    {
        let (fi, err) = os::lstat(s)
        if err == nil and not fi.mode().is_regular() {
            return
        }
    }
    os::remove(s)
}

// Be careful about removing/overwriting dst.
// Do not remove/overwrite if dst exists and is a directory
// or a non-empty non-object file.
function check_dst_overwrite(dst: string, force: boolean) -> Error {
    {
        let (fi, err) = os::stat(dst)
        if err == nil {
            if fi.is_dir() {
                return fmt::errorf("build output %q already exists and is a directory", dst)
            }
            if not force and fi.mode().is_regular() and fi.size() != 0 and not is_object(dst) {
                return fmt::errorf("build output %q already exists and is not an object file", dst)
            }
        }
    }
    return nil
}

// Shell.write_file writes the text to file.
function (mutable sh: &Shell).write_file(file: string, text: [byte]) -> Error {
    if cfg::build_n or cfg::build_x {
        when {
            text.length() == 0 => {
                sh.show_cmd("", "echo -n > %s # internal", file)
            }
            bytes::index_byte(text, '\n') == text.length() - 1 => {
                sh.show_cmd("", "echo '%s' > %s # internal", bytes::trim_suffix(text, "\n" as [byte]), file)
            }
            _ => {
                sh.show_cmd("", "cat >%s << 'EOF' # internal\n%sEOF", file, text)
            }
        }
    }
    if cfg::build_n {
        return nil
    }
    return os::write_file(file, text, 0o666)
}

// Shell.mkdir makes the named directory.
export function (mutable sh: &Shell).mkdir(dir: string) -> Error {
    if dir == "" {
        return nil
    }
    return sh.shell_shared.mkdir_cache.do(dir, function() -> Error {
        if cfg::build_n or cfg::build_x {
            sh.show_cmd("", "mkdir -p %s", dir)
            if cfg::build_n {
                return nil
            }
        }
        return os::mkdir_all(dir, 0o777)
    })
}

// Shell.remove_all is like 'rm -rf'. It attempts to remove all paths even if there's
// an error, and returns the first error.
export function (mutable sh: &Shell).remove_all(paths: [string]...) -> Error {
    if cfg::build_n or cfg::build_x {
        let show = function() -> boolean {
            for path in paths {
                {
                    let (_, ok) = sh.shell_shared.mkdir_cache.get(path)
                    if ok {
                        return true
                    }
                }
                {
                    let (_, err) = os::stat(path)
                    if not os::is_not_exist(err) {
                        return true
                    }
                }
            }
            return false
        }
        if show() {
            sh.show_cmd("", "rm -rf %s", strings::join(paths, " "))
        }
    }
    if cfg::build_n {
        return nil
    }
    let mutable err: Error = nil
    for path in paths {
        {
            let err2 = os::remove_all(path)
            if err2 != nil and err == nil {
                err = err2
            }
        }
    }
    return err
}

// Shell.symlink creates a symlink newname -> oldname.
export function (mutable sh: &Shell).symlink(oldname: string, newname: string) -> Error {
    {
        let (link, err) = os::readlink(newname)
        if err == nil and link == oldname {
            return nil
        }
    }
    if cfg::build_n or cfg::build_x {
        sh.show_cmd("", "ln -s %s %s", oldname, newname)
        if cfg::build_n {
            return nil
        }
    }
    return os::symlink(oldname, newname)
}

// Shell.fmt_cmd formats a command in the manner of fmt.Sprintf but also:
// fmtCmd replaces the value of b.WorkDir with $WORK.
function (sh: &Shell).fmt_cmd(dir: string, format: string, args: [any]...) -> string {
    let mutable cmd = fmt::sprintf(format, args...)
    if sh.shell_shared.work_dir != "" and not strings::has_prefix(cmd, "cat ") {
        cmd = strings::replace_all(cmd, sh.shell_shared.work_dir, "$WORK")
        let mutable escaped = strconv::quote(sh.shell_shared.work_dir)
        escaped = escaped[1..<escaped.length() - 1]
        if escaped != sh.shell_shared.work_dir {
            cmd = strings::replace_all(cmd, escaped, "$WORK")
        }
    }
    return cmd
}

// Shell.show_cmd prints the given command to standard output
// for the implementation of -n or -x.
// ShowCmd also replaces the name of the current script directory with dot (.)
// but only when it is at the beginning of a space-separated token.
// If dir is not "" or "/" and not the current script directory, ShowCmd first
// prints a "cd" command to switch to dir and updates the script directory.
export function (mutable sh: &Shell).show_cmd(dir: string, format: string, args: [any]...) {
    sh.shell_shared.print_lock.lock()
    defer sh.shell_shared.print_lock.unlock()
    let mutable cmd = sh.fmt_cmd(dir, format, args...)
    if dir != "" and dir != "/" {
        if dir != sh.shell_shared.script_dir {
            sh.printf_locked("%s", sh.fmt_cmd("", "cd %s\n", dir))
            sh.shell_shared.script_dir = dir
        }
        let mutable dot = " ."
        if dir[dir.length() - 1] == filepath::SEPARATOR {
            dot += filepath::SEPARATOR as string
        }
        cmd = strings::replace_all(" " + cmd, " " + dir, dot)[1..]
    }
    sh.printf_locked("%s\n", cmd)
}

// Shell.report_cmd reports the output and exit status of a command. The cmdOut and
// cmdErr arguments are the output and exit error of the command, respectively.
// The exact reporting behavior is as follows:
// cmdOut  cmdErr  Result
// ""      nil     print nothing, return nil
// !=""    nil     print output, return nil
// ""      !=nil   print nothing, return cmdErr (later printed)
// !=""    !=nil   print nothing, ignore err, return output as error (later printed)
// reportCmd returns a non-nil error if and only if cmdErr != nil. It assumes
// that the command output, if non-empty, is more detailed than the command
// error (which is usually just an exit status), so prefers using the output as
// the ultimate error. Typically, the caller should return this error from an
// Action, which it will be printed by the Builder.
// reportCmd formats the output as "# desc" followed by the given output. The
// output is expected to contain references to 'dir', usually the source
// directory for the package that has failed to build. reportCmd rewrites
// mentions of dir with a relative path to dir when the relative path is
// shorter. This is usually more pleasant. For example, if fmt doesn't compile
// and we are in src/html, the output is
// $ go build
// # fmt
// ../fmt/print.go:1090: undefined: asdf
// $
// instead of
// $ go build
// # fmt
// /usr/gopher/go/src/fmt/print.go:1090: undefined: asdf
// $
// reportCmd also replaces references to the work directory with $WORK, replaces
// cgo file paths with the original file path, and replaces cgo-mangled names
// with "C.name".
// desc is optional. If "", a.Package.Desc() is used.
// dir is optional. If "", a.Package.Dir is used.
function (mutable sh: &Shell).report_cmd(mutable desc: string, mutable dir: string, cmd_out: [byte], cmd_err: Error) -> Error {
    if cmd_out.length() == 0 and cmd_err == nil {
        return nil
    }
    if cmd_out.length() == 0 and cmd_err != nil {
        return cmd_err
    }
    let mutable p: &load::Package = nil
    let mutable a = sh.action
    if a != nil {
        p = a.package
    }
    let mutable import_path: string = ""
    if p != nil {
        import_path = p.package_public.import_path
        if desc == "" {
            desc = p.desc()
        }
        if dir == "" {
            dir = p.package_public.dir
        }
    }
    let mutable out = cmd_out as string
    if not strings::has_suffix(out, "\n") {
        out = out + "\n"
    }
    out = replace_prefix(out, sh.shell_shared.work_dir, "$WORK")
    loop {
        {
            let reldir = base::short_path(dir)
            if reldir != dir {
                out = replace_prefix(out, dir, reldir)
                if filepath::SEPARATOR == '\\' {
                    let wdir = strings::replace_all(dir, "\\", "/")
                    out = replace_prefix(out, wdir, reldir)
                }
            }
        }
        let dir_p = filepath::dir(dir)
        if dir == dir_p {
            break
        }
        dir = dir_p
    }
    let needs_path = import_path != "" and p != nil and desc != p.desc()
    let mutable err = &CmdError { desc: desc, text: out, import_path_field: import_path, needs_path: needs_path }
    if cmd_err != nil {
        return err
    }
    if a != nil and a.output != nil {
        a.output = a.output.extend(err.error())
    } else {
        sh.printf("%s", err)
    }
    return nil
}

// replace_prefix is like strings.ReplaceAll, but only replaces instances of old
// that are preceded by ' ', '\t', or appear at the beginning of a line.
function replace_prefix(mutable s: string, old: string, new: string) -> string {
    let n = strings::count(s, old)
    if n == 0 {
        return s
    }
    s = strings::replace_all(s, " " + old, " " + new)
    s = strings::replace_all(s, "\n" + old, "\n" + new)
    s = strings::replace_all(s, "\n\t" + old, "\n\t" + new)
    if strings::has_prefix(s, old) {
        s = new + s[old.length()..]
    }
    return s
}

struct CmdError {
    desc: string,
    text: string,
    import_path_field: string,
    needs_path: boolean,
}

export function (e: &CmdError).error() -> string {
    let mutable msg: string = ""
    if e.needs_path {
        msg = fmt::sprintf("# %s\n# [%s]\n", e.import_path_field, e.desc)
    } else {
        msg = "# " + e.desc + "\n"
    }
    return msg + e.text
}

export function (e: &CmdError).import_path() -> string {
    return e.import_path_field
}

// Shell.run runs the command given by cmdline in the directory dir.
// If the command fails, run prints information about the failure
// and returns a non-nil error.
function (mutable sh: &Shell).run(dir: string, mutable desc: string, env: [string], cmdargs: [any]...) -> Error {
    let (out, err) = sh.run_out(dir, env, cmdargs...)
    if desc == "" {
        desc = sh.fmt_cmd(dir, "%s", strings::join(str::string_list(cmdargs...), " "))
    }
    return sh.report_cmd(desc, dir, out, err)
}

// Shell.run_out runs the command given by cmdline in the directory dir.
// It returns the command output and any errors that occurred.
// It accumulates execution time in a.
function (mutable sh: &Shell).run_out(dir: string, env: [string], cmdargs: [any]...) -> ([byte], Error) {
    let mutable a = sh.action
    let cmdline = str::string_list(cmdargs...)
    for arg in cmdline {
        if strings::has_prefix(arg, "@") {
            return (nil, fmt::errorf("invalid command-line argument %s in command: %s", arg, join_unambiguously(cmdline)))
        }
    }
    if cfg::build_n or cfg::build_x {
        let mutable envcmdline: string = ""
        for e in env {
            {
                let j = strings::index_byte(e, '=')
                if j != -1 {
                    if strings::contains_rune(e[j + 1..], '\'') {
                        envcmdline += fmt::sprintf("%s=%q", e[..<j], e[j + 1..])
                    } else {
                        envcmdline += fmt::sprintf("%s='%s'", e[..<j], e[j + 1..])
                    }
                    envcmdline += " "
                }
            }
        }
        envcmdline += join_unambiguously(cmdline)
        sh.show_cmd(dir, "%s", envcmdline)
        if cfg::build_n {
            return (nil, nil)
        }
    }
    let mutable buf = bytes::Buffer {}
    let (path, mutable err) = pathcache::look_path(cmdline[0])
    if err != nil {
        return (nil, err)
    }
    let mutable cmd = exec::command(path, cmdline[1..]...)
    if cmd.path != "" {
        cmd.args[0] = cmd.path
    }
    cmd.stdout = &buf
    cmd.stderr = &buf
    let cleanup = pass_long_args_in_response_files(cmd)
    defer cleanup()
    if dir != "." {
        cmd.dir = dir
    }
    cmd.env = cmd.environ()
    if a != nil and a.package != nil {
        cmd.env = cmd.env.appending("TOOLEXEC_IMPORTPATH=" + a.package.desc())
    }
    cmd.env = cmd.env.extend(env)
    let start = time::now()
    err = cmd.run()
    if a != nil and a.json != nil {
        let mutable aj = a.json
        aj.cmd = aj.cmd.appending(join_unambiguously(cmdline))
        aj.cmd_real += time::since(start)
        {
            let mutable ps = cmd.process_state
            if ps != nil {
                aj.cmd_user += ps.user_time()
                aj.cmd_sys += ps.system_time()
            }
        }
    }
    if err != nil {
        err = errors::new(cmdline[0] + ": " + err.error())
    }
    return (buf.bytes(), err)
}

// join_unambiguously prints the slice, quoting where necessary to make the
// output unambiguous.
// TODO: See issue 5279. The printing of commands needs a complete redo.
function join_unambiguously(a: [string]) -> string {
    let mutable buf = strings::Builder {}
    for (i, s) in a {
        if i > 0 {
            buf.write_byte(' ')
        }
        let q = strconv::quote(s)
        if s == "" or strings::contains_any(s, " ()>;") or q.length() > s.length() + 2 {
            buf.write_string(q)
        } else {
            buf.write_string(s)
        }
    }
    return buf.string()
}
