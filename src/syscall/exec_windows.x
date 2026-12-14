// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Fork, exec, wait, etc.

// Translated from go1.27.5 src/syscall/exec_windows.go
module syscall

import internal.bytealg
import runtime
import slices
import sync
import unicode.utf16
import unsafe

//go:linkname fork_lock syscall.ForkLock
// fork_lock is not used on Windows.
export let mutable fork_lock: sync::RWMutex

//go:linkname escape_arg syscall.EscapeArg
// escape_arg rewrites command line argument s as prescribed
// in https://msdn.microsoft.com/en-us/library/ms880421.
// This function returns "" (2 double quotes) if s is empty.
// Alternatively, these transformations are done:
// - every back slash (\) is doubled, but only if immediately
// followed by double quote (");
// - every double quote (") is escaped by back slash (\);
// - finally, s is wrapped with double quotes (arg -> "arg"),
// but only if there is space or tab inside s.
export function escape_arg(s: string) -> string {
    if s.length() == 0 {
        return "\"\""
    }
    {
        let mutable i = 0
        while i < s.length() {
            when s[i] is {
                '"' | '\\' | ' ' | '\t' => {
                    let mutable b = ([byte])::with_capacity(s.length() + 2)
                    b = append_escape_arg(b, s)
                    return b as string
                }
            }
            i += 1
        }
    }
    return s
}

//go:linkname append_escape_arg syscall.appendEscapeArg
// append_escape_arg escapes the string s, as per escapeArg,
// appends the result to b, and returns the updated slice.
function append_escape_arg(mutable b: [byte], s: string) -> [byte] {
    if s.length() == 0 {
        return b.extend("\"\"")
    }
    let mutable needs_backslash = false
    let mutable has_space = false
    {
        let mutable i = 0
        while i < s.length() {
            when s[i] is {
                '"' | '\\' => {
                    needs_backslash = true
                }
                ' ' | '\t' => {
                    has_space = true
                }
            }
            i += 1
        }
    }
    if not needs_backslash and not has_space {
        return b.extend(s)
    }
    if not needs_backslash {
        b = b.appending('"')
        b = b.extend(s)
        return b.appending('"')
    }
    if has_space {
        b = b.appending('"')
    }
    let mutable slashes = 0
    {
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            when c is {
                '\\' => {
                    slashes += 1
                }
                '"' => {
                    while slashes > 0 {
                        b = b.appending('\\')
                        slashes -= 1
                    }
                    b = b.appending('\\')
                }
                _ => {
                    slashes = 0
                }
            }
            b = b.appending(c)
            i += 1
        }
    }
    if has_space {
        while slashes > 0 {
            b = b.appending('\\')
            slashes -= 1
        }
        b = b.appending('"')
    }
    return b
}

//go:linkname make_cmd_line syscall.makeCmdLine
// make_cmd_line builds a command line out of args by escaping "special"
// characters and joining the arguments with spaces.
function make_cmd_line(args: [string]) -> string {
    let mutable b: [byte] = nil
    for v in args {
        if b.length() > 0 {
            b = b.appending(' ')
        }
        b = append_escape_arg(b, v)
    }
    return b as string
}

//go:linkname env_sorted syscall.envSorted
function env_sorted(mutable envv: [string]) -> [string] {
    if envv.length() < 2 {
        return envv
    }
    let mutable lower_key_cache = ({string: [byte]})::new()
    let lower_key = function(kv: string) -> [byte] {
        let eq = bytealg::index_byte_string(kv, '=')
        if eq < 0 {
            return nil
        }
        let k = kv[..<eq]
        let (mutable v, ok) = lower_key_cache[k]
        if not ok {
            v = k as [byte]
            for (i, b) in v {
                if 'a' <= b and b <= 'z' {
                    v[i] -= 'a' - 'A'
                }
            }
            lower_key_cache[k] = v
        }
        return v
    }
    let cmp_env = function(a: string, b: string) -> integer {
        return bytealg::compare(lower_key(a), lower_key(b))
    }
    if not slices::is_sorted_func(envv, cmp_env) {
        envv = slices::clone(envv)
        slices::sort_func(envv, cmp_env)
    }
    return envv
}

//go:linkname create_env_block syscall.createEnvBlock
// create_env_block converts an array of environment strings into
// the representation required by CreateProcess: a sequence of NUL
// terminated strings followed by a nil.
// Last bytes are two UCS-2 NULs, or four NUL bytes.
// If any string contains a NUL, it returns (nil, EINVAL).
function create_env_block(mutable envv: [string]) -> ([uint16], Error) {
    if envv.length() == 0 {
        return (utf16::encode("\x00\x00" as [character]), nil)
    }
    envv = env_sorted(envv)
    let mutable length: integer = 0
    for s in envv {
        if bytealg::index_byte_string(s, 0) != -1 {
            return (nil, EINVAL)
        }
        length += s.length() + 1
    }
    length += 1
    let mutable b = ([uint16])::with_capacity(length)
    for s in envv {
        for c in s {
            b = utf16::append_rune(b, c)
        }
        b = utf16::append_rune(b, 0)
    }
    b = utf16::append_rune(b, 0)
    return (b, nil)
}

//go:linkname close_on_exec syscall.CloseOnExec
export function close_on_exec(fd: Handle) {
    set_handle_information(fd as Handle, HANDLE_FLAG_INHERIT, 0)
}

//go:linkname set_nonblock syscall.SetNonblock
export function set_nonblock(fd: Handle, nonblocking: boolean) -> Error {
    return nil
}

//go:linkname full_path syscall.FullPath
// full_path retrieves the full path of the specified file.
export function full_path(name: string) -> (string, Error) {
    let mutable err: Error = nil
    let mutable p: &uint16 = nil
    (p, err) = utf16_ptr_from_string(name)
    if err != nil {
        return ("", err)
    }
    let mutable n = 100 as uint32
    loop {
        let mutable buf = ([uint16])::with_length(n)
        (n, err) = get_full_path_name(p, buf.length() as uint32, &buf[0], nil)
        if err != nil {
            return ("", err)
        }
        if n <= buf.length() as uint32 {
            return (utf16_to_string(buf[..<n]), nil)
        }
    }
}

//go:linkname is_slash syscall.isSlash
function is_slash(c: uint8) -> boolean {
    return c == '\\' or c == '/'
}

//go:linkname normalize_dir syscall.normalizeDir
function normalize_dir(dir: string) -> (string, Error) {
    let mutable err: Error = nil
    let mutable ndir: string = ""
    (ndir, err) = full_path(dir)
    if err != nil {
        return ("", err)
    }
    if ndir.length() > 2 and is_slash(ndir[0]) and is_slash(ndir[1]) {
        return ("", EINVAL)
    }
    return (ndir, nil)
}

//go:linkname vol_to_upper syscall.volToUpper
function vol_to_upper(mutable ch: integer) -> integer {
    if 'a' <= ch and ch <= 'z' {
        ch += 'A' - 'a'
    }
    return ch
}

//go:linkname join_exe_dir_and_f_name syscall.joinExeDirAndFName
function join_exe_dir_and_f_name(dir: string, p: string) -> (string, Error) {
    if p.length() == 0 {
        return ("", EINVAL)
    }
    if p.length() > 2 and is_slash(p[0]) and is_slash(p[1]) {
        return (p, nil)
    }
    if p.length() > 1 and p[1] == ':' {
        if p.length() == 2 {
            return ("", EINVAL)
        }
        if is_slash(p[2]) {
            return (p, nil)
        } else {
            let (d, err) = normalize_dir(dir)
            if err != nil {
                return ("", err)
            }
            if vol_to_upper(p[0] as integer) == vol_to_upper(d[0] as integer) {
                return full_path(d + "\\" + p[2..])
            } else {
                return full_path(p)
            }
        }
    } else {
        let (d, err) = normalize_dir(dir)
        if err != nil {
            return ("", err)
        }
        if is_slash(p[0]) {
            return full_path(d[..<2] + p)
        } else {
            return full_path(d + "\\" + p)
        }
    }
}

export struct ProcAttr {
    export dir: string,
    export env: [string],
    export files: [uintptr],
    export sys: &SysProcAttr,
}

export struct SysProcAttr {
    export hide_window: boolean,
    export cmd_line: string,
    export creation_flags: uint32,
    export token: Token,
    export process_attributes: &SecurityAttributes,
    export thread_attributes: &SecurityAttributes,
    export no_inherit_handles: boolean,
    export additional_inherited_handles: [Handle],
    export parent_process: Handle,
}

//go:linkname zero_proc_attr syscall.zeroProcAttr
let mutable zero_proc_attr: ProcAttr

//go:linkname zero_sys_proc_attr syscall.zeroSysProcAttr
let mutable zero_sys_proc_attr: SysProcAttr

//go:linkname start_process syscall.StartProcess
export function start_process(mutable argv0: string, argv: [string], mutable attr: &ProcAttr) -> (integer, uintptr, Error) {
    let mutable err: Error = nil
    if argv0.length() == 0 {
        return (0, 0, EWINDOWS)
    }
    if attr == nil {
        attr = &zero_proc_attr
    }
    let mutable sys = attr.sys
    if sys == nil {
        sys = &zero_sys_proc_attr
    }
    if attr.files.length() > 3 {
        return (0, 0, EWINDOWS)
    }
    if attr.files.length() < 3 {
        return (0, 0, EINVAL)
    }
    if attr.dir.length() != 0 {
        let mutable err: Error = nil
        (argv0, err) = join_exe_dir_and_f_name(attr.dir, argv0)
        if err != nil {
            return (0, 0, err)
        }
    }
    let mutable argv0p: &uint16 = nil
    (argv0p, err) = utf16_ptr_from_string(argv0)
    if err != nil {
        return (0, 0, err)
    }
    let mutable cmdline: string = ""
    if sys.cmd_line != "" {
        cmdline = sys.cmd_line
    } else {
        cmdline = make_cmd_line(argv)
    }
    let mutable argvp: &uint16 = nil
    if cmdline.length() != 0 {
        (argvp, err) = utf16_ptr_from_string(cmdline)
        if err != nil {
            return (0, 0, err)
        }
    }
    let mutable dirp: &uint16 = nil
    if attr.dir.length() != 0 {
        (dirp, err) = utf16_ptr_from_string(attr.dir)
        if err != nil {
            return (0, 0, err)
        }
    }
    let (p, _) = get_current_process()
    let mutable parent_process = p
    if sys.parent_process != 0 {
        parent_process = sys.parent_process
    }
    let mutable fd = ([Handle])::with_length(attr.files.length())
    for i in 0..<attr.files.length() {
        if attr.files[i] > 0 {
            let err = duplicate_handle(p, attr.files[i] as Handle, parent_process, &fd[i], 0, true, DUPLICATE_SAME_ACCESS)
            if err != nil {
                return (0, 0, err)
            }
            defer duplicate_handle(parent_process, fd[i], 0, nil, 0, false, DUPLICATE_CLOSE_SOURCE)
        }
    }
    let mutable proc_attr_list: &ProcThreadAttributeListContainer = nil
    (proc_attr_list, err) = new_proc_thread_attribute_list(2)
    if err != nil {
        return (0, 0, err)
    }
    defer proc_attr_list.delete()
    let mutable si = &STARTUPINFOEXW {}
    si.startup_info.cb = unsafe::sizeof(*si) as uint32
    si.startup_info.flags = STARTF_USESTDHANDLES
    if sys.hide_window {
        si.startup_info.flags |= STARTF_USESHOWWINDOW
        si.startup_info.show_window = SW_HIDE
    }
    if sys.parent_process != 0 {
        err = proc_attr_list.update(PROC_THREAD_ATTRIBUTE_PARENT_PROCESS, (&sys.parent_process) as unsafe::Pointer, unsafe::sizeof(sys.parent_process))
        if err != nil {
            return (0, 0, err)
        }
    }
    si.startup_info.std_input = fd[0]
    si.startup_info.std_output = fd[1]
    si.startup_info.std_err = fd[2]
    fd = fd.extend(sys.additional_inherited_handles)
    let mutable j = 0
    for i in 0..<fd.length() {
        if fd[i] != 0 {
            fd[j] = fd[i]
            j += 1
        }
    }
    fd = fd[..<j]
    let will_inherit_handles = fd.length() > 0 and not sys.no_inherit_handles
    if will_inherit_handles {
        err = proc_attr_list.update(PROC_THREAD_ATTRIBUTE_HANDLE_LIST, (&fd[0]) as unsafe::Pointer, (fd.length() as uintptr) * unsafe::sizeof(fd[0]))
        if err != nil {
            return (0, 0, err)
        }
    }
    let mutable env_block: [uint16] = nil
    (env_block, err) = create_env_block(attr.env)
    if err != nil {
        return (0, 0, err)
    }
    si.proc_thread_attribute_list = proc_attr_list.list()
    let pi = &ProcessInformation {}
    let flags = sys.creation_flags | CREATE_UNICODE_ENVIRONMENT | EXTENDED_STARTUPINFO_PRESENT
    if sys.token != 0 {
        err = create_process_as_user(sys.token, argv0p, argvp, sys.process_attributes, sys.thread_attributes, will_inherit_handles, flags, &env_block[0], dirp, &si.startup_info, pi)
    } else {
        err = create_process(argv0p, argvp, sys.process_attributes, sys.thread_attributes, will_inherit_handles, flags, &env_block[0], dirp, &si.startup_info, pi)
    }
    if err != nil {
        return (0, 0, err)
    }
    defer close_handle(pi.thread as Handle)
    runtime::keep_alive(fd)
    runtime::keep_alive(sys)
    return (pi.process_id as integer, pi.process as uintptr, nil)
}

//go:linkname exec syscall.Exec
export function exec(argv0: string, argv: [string], envv: [string]) -> Error {
    return EWINDOWS
}
