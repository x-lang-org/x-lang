function test_condvar() -> integer {
    let m = _runtime_sync_new_mutex()
    let cv = _runtime_sync_new_condvar()
    let gate = Channel<integer>()
    let mutable shared = 0
    let worker = function () -> integer {
        _runtime_sync_mutex_lock(m)
        gate.send(1)
        while shared == 0 {
            _runtime_sync_condvar_wait(cv, m)
        }
        let result = shared
        _runtime_sync_mutex_unlock(m)
        return result
    }
    let h = _runtime_thread_spawn(worker)
    let received = gate.receive()
    _runtime_sync_mutex_lock(m)
    shared = 123
    _runtime_sync_condvar_notify_one(cv)
    _runtime_sync_mutex_unlock(m)
    let (status, value) = _runtime_thread_join(h)
    _runtime_sync_destroy(cv)
    _runtime_sync_destroy(m)
    if status != 0 or received != 1 then {
        return -1
    }
    return value
}

function test_condvar_timeout() -> boolean {
    let m = _runtime_sync_new_mutex()
    let cv = _runtime_sync_new_condvar()
    _runtime_sync_mutex_lock(m)
    let (status, notified) = _runtime_sync_condvar_wait_timeout(cv, m, 2000000)
    _runtime_sync_mutex_unlock(m)
    _runtime_sync_destroy(cv)
    _runtime_sync_destroy(m)
    if status != 0 then {
        throw "condvar timeout failed"
    }
    return notified
}

function test_thread_result() -> integer {
    let h = _runtime_thread_spawn(function () -> [integer] {
        let items = [10, 20, 30]
        return items
    })
    let (status, items) = _runtime_thread_join(h)
    if status != 0 then {
        return -1
    }
    return items[0] + items[1] + items[2]
}

function test_thread_throw() -> string {
    let h = _runtime_thread_spawn(function () -> integer {
        throw "thread boom"
    })
    try {
        let (status, value) = _runtime_thread_join(h)
        return "no-throw"
    } catch problem: string {
        return "caught:" + problem
    }
    return "unreachable"
}

function test_thread_detach() -> integer {
    let ch = Channel<integer>()
    let h = _runtime_thread_spawn(function () -> integer {
        ch.send(77)
        return 0
    })
    let (status, ignored) = _runtime_thread_detach(h)
    if status != 0 then {
        return -1
    }
    let got = ch.receive()
    while not _runtime_thread_is_finished(h) {
        _runtime_thread_yield()
    }
    return got
}

function test_thread_is_finished() -> boolean {
    let gate = Channel<integer>()
    let h = _runtime_thread_spawn(function () -> integer {
        let v = gate.receive()
        return v
    })
    let before = _runtime_thread_is_finished(h)
    gate.send(5)
    let (status, value) = _runtime_thread_join(h)
    let after = _runtime_thread_is_finished(h)
    if status != 0 or value != 5 then {
        return false
    }
    return (not before) and after
}

function test_thread_stack() -> integer {
    let h = _runtime_thread_spawn_with_stack(function () -> integer {
        return 9
    }, 1048576)
    let (status, value) = _runtime_thread_join(h)
    if status != 0 then {
        return -1
    }
    return value
}

function test_atomics() -> boolean {
    let a = _runtime_sync_new_atomic_integer(10)
    let (s1, after_sub) = _runtime_sync_atomic_int_sub(a, 3, 4)
    let (s2, prev_and) = _runtime_sync_atomic_int_and(a, 3, 4)
    let (s3, after_and) = _runtime_sync_atomic_int_load(a, 4)
    let (s4, prev_or) = _runtime_sync_atomic_int_or(a, 8, 4)
    let (s5, prev_xor) = _runtime_sync_atomic_int_xor(a, 1, 4)
    let (s6, after_xor) = _runtime_sync_atomic_int_load(a, 4)
    let (sf, ignored_f) = _runtime_sync_fence(4)
    let (sb, ignored_b) = _runtime_sync_fence(9)
    _runtime_sync_destroy(a)
    if s1 != 0 or after_sub != 7 then { return false }
    if s2 != 0 or prev_and != 7 then { return false }
    if s3 != 0 or after_and != 3 then { return false }
    if s4 != 0 or prev_or != 3 then { return false }
    if s5 != 0 or prev_xor != 11 then { return false }
    if s6 != 0 or after_xor != 10 then { return false }
    if sf != 0 then { return false }
    if sb != 4 then { return false }
    return true
}

function test_fs() -> boolean {
    let base = _runtime_fs_temp_directory() + "/xl_runtime_test_" + string(_runtime_os_process_id())
    let (st_dir, p_dir) = _runtime_fs_create_directory(base)
    if st_dir != 0 then { return false }
    let target = base + "/target.txt"
    let link = base + "/link.txt"
    let hard = base + "/hard.txt"
    let (st_w, p_w) = _runtime_fs_write_all(target, _runtime_bytes_from_string("hello"), false)
    if st_w != 0 then { return false }
    let (st_sym, p_sym) = _runtime_fs_symlink(target, link)
    let symlink_ok = st_sym == 0
    if symlink_ok then {
        let (st_rl, resolved) = _runtime_fs_readlink(link)
        if st_rl != 0 or resolved != target then { return false }
        let (st_ls, info) = _runtime_fs_lstat(link)
        if st_ls != 0 then { return false }
        let (size_l, is_file_l, is_dir_l, mtime_l, is_symlink_l) = info
        if not is_symlink_l or is_file_l or is_dir_l then { return false }
        let (st_can, canon_link) = _runtime_fs_canonicalize(link)
        let (st_can2, canon_target) = _runtime_fs_canonicalize(target)
        if st_can != 0 or st_can2 != 0 or canon_link != canon_target then { return false }
    }
    let (st_hard, p_hard) = _runtime_fs_hard_link(target, hard)
    if st_hard != 0 then { return false }
    let (st_hd, hard_data) = _runtime_fs_read_all(hard)
    if st_hd != 0 or _runtime_bytes_to_string(hard_data) != "hello" then { return false }
    let (st_ls2, info2) = _runtime_fs_lstat(target)
    if st_ls2 != 0 then { return false }
    let (size2, is_file2, is_dir2, mtime2, is_symlink2) = info2
    if not is_file2 or is_dir2 or is_symlink2 or size2 != 5 then { return false }
    let (st_chmod, p_chmod) = _runtime_fs_chmod(target, 420)
    if st_chmod != 0 then { return false }
    let (st_ut, p_ut) = _runtime_fs_utime(target, 1600000000000000000, 1600000000000000000)
    if st_ut != 0 then { return false }
    let (st_ls3, info3) = _runtime_fs_lstat(target)
    if st_ls3 != 0 then { return false }
    let (size3, is_file3, is_dir3, mtime3, is_symlink3) = info3
    if mtime3 != 1600000000000000000 then { return false }
    let (st_tr, p_tr) = _runtime_fs_truncate(target, 2)
    if st_tr != 0 then { return false }
    let (st_r2, data2) = _runtime_fs_read_all(target)
    if st_r2 != 0 or _runtime_bytes_to_string(data2) != "he" then { return false }
    let (st_abs, abs_path) = _runtime_fs_absolute("relative/file.txt")
    if st_abs != 0 or length(abs_path) < 15 then { return false }
    let (st_rm1, p_rm1) = _runtime_fs_remove_file(hard)
    let (st_rm2, p_rm2) = _runtime_fs_remove_file(target)
    if st_rm1 != 0 or st_rm2 != 0 then { return false }
    if symlink_ok then {
        let (st_rm3, p_rm3) = _runtime_fs_remove_file(link)
        if st_rm3 != 0 then { return false }
    }
    let (st_rmd, p_rmd) = _runtime_fs_remove_directory(base)
    if st_rmd != 0 then { return false }
    return true
}

function test_os() -> boolean {
    let (hs, host) = _runtime_os_hostname()
    if hs != 0 or length(host) == 0 then { return false }
    let ppid = _runtime_os_parent_process_id()
    if ppid < 0 then { return false }
    let ps = _runtime_os_page_size()
    if ps < 4096 then { return false }
    let (cs, cache_dir) = _runtime_os_user_cache_directory()
    if cs != 0 or length(cache_dir) == 0 then { return false }
    let (cfgs, config_dir) = _runtime_os_user_config_directory()
    if cfgs != 0 or length(config_dir) == 0 then { return false }
    let (es, env_list) = _runtime_os_environ()
    if es != 0 or length(env_list) == 0 then { return false }
    let (ss, p_set) = _runtime_os_set_environment("XL_RUNTIME_PRIMITIVES_TEST", "yes")
    if ss != 0 then { return false }
    let (es2, env_list2) = _runtime_os_environ()
    let mutable found = false
    for item in env_list2 {
        if item == "XL_RUNTIME_PRIMITIVES_TEST=yes" then {
            found = true
        }
    }
    _runtime_os_remove_environment("XL_RUNTIME_PRIMITIVES_TEST")
    if not found then { return false }
    let uid = _runtime_os_user_id()
    let euid = _runtime_os_effective_user_id()
    let gid = _runtime_os_group_id()
    let egid = _runtime_os_effective_group_id()
    let groups = _runtime_os_groups()
    if uid != euid or gid != egid then { return false }
    let group_count = length(groups)
    if group_count < 0 then { return false }
    return true
}

function identity_any(value: any) -> any {
    return value
}

function test_any() -> boolean {
    let number: any = 5
    let text: any = "sample"
    let items: any = [1, 2, 3]
    let handlers: [function(any) -> any] = [identity_any]
    if not (number is any) then { return false }
    if not (text is any) then { return false }
    if not (items is any) then { return false }
    if identity_any(7) != 7 then { return false }
    if identity_any("ok") != "ok" then { return false }
    if handlers[0](42) != 42 then { return false }
    let target: any = "sample"
    let casted = target as any
    if casted != "sample" then { return false }
    return true
}

function test_process() -> boolean {
    let (pname, arch, bits, endian, family) = _runtime_os_platform_info()
    let is_windows = pname == "windows"
    let mutable program = "/bin/sh"
    let mutable args = ["-c", "echo hello"]
    if is_windows then {
        program = "cmd.exe"
        args = ["/d", "/c", "echo hello"]
    }
    let (sp, payload) = _runtime_process_spawn(program, args, "")
    if sp != 0 then { return false }
    let h = payload
    let (id_status, pid) = _runtime_process_id(h)
    if id_status != 0 or pid <= 0 then { return false }
    let mutable output = ""
    let mutable reading = true
    while reading {
        let (rs, chunk) = _runtime_process_read_stdout(h, 4096)
        if rs != 0 then { return false }
        let text = _runtime_bytes_to_string(chunk)
        if length(text) == 0 then {
            reading = false
        } else {
            output = output + text
        }
    }
    let (ws, status) = _runtime_process_wait(h)
    if ws != 0 then { return false }
    let (kind, code) = status
    let (ds, destroy_status) = _runtime_process_destroy(h)
    if ds != 0 then { return false }
    if kind != 0 or code != 0 then { return false }
    if is_windows then {
        if output != "hello\r\n" then { return false }
    } else {
        if output != "hello\n" then { return false }
    }
    let mutable filter_prog = "cat"
    let mutable filter_args: [string] = []
    if is_windows then {
        let (found_root, system_root) = _runtime_os_environment("SystemRoot")
        if not found_root then { return false }
        filter_prog = system_root + "\\System32\\findstr.exe"
        filter_args = ["."]
    }
    let (s2, p2) = _runtime_process_spawn(filter_prog, filter_args, "")
    if s2 != 0 then { return false }
    let h2 = p2
    let (w2, written2) = _runtime_process_write_stdin(h2, _runtime_bytes_from_string("b\na\n"))
    if w2 != 0 then { return false }
    let (c2, closed2) = _runtime_process_close_stdin(h2)
    if c2 != 0 then { return false }
    let mutable out2 = ""
    let mutable r2 = true
    while r2 {
        let (rs2, chunk2) = _runtime_process_read_stdout(h2, 4096)
        if rs2 != 0 then { return false }
        let text2 = _runtime_bytes_to_string(chunk2)
        if length(text2) == 0 then {
            r2 = false
        } else {
            out2 = out2 + text2
        }
    }
    let (ws2, st2) = _runtime_process_wait(h2)
    _runtime_process_destroy(h2)
    if ws2 != 0 then { return false }
    if out2 != "b\na\n" then { return false }
    let mutable e_prog = "/bin/sh"
    let mutable e_args = ["-c", "exit 7"]
    if is_windows then {
        e_prog = "cmd.exe"
        e_args = ["/d", "/c", "exit 7"]
    }
    let (s3, p3) = _runtime_process_spawn(e_prog, e_args, "")
    if s3 != 0 then { return false }
    let h3 = p3
    let (ws3, st3) = _runtime_process_wait(h3)
    if ws3 != 0 then { return false }
    let (kind3, code3) = st3
    let (ts3, tw3) = _runtime_process_try_wait(h3)
    if ts3 != 0 then { return false }
    let (fin3, tk3, tc3) = tw3
    _runtime_process_destroy(h3)
    if kind3 != 0 or code3 != 7 then { return false }
    if not fin3 or tk3 != 0 or tc3 != 7 then { return false }
    let mutable k_prog = "/bin/sh"
    let mutable k_args = ["-c", "sleep 30"]
    if is_windows then {
        k_prog = "cmd.exe"
        k_args = ["/d", "/c", "ping -n 30 127.0.0.1 > nul"]
    }
    let (s4, p4) = _runtime_process_spawn_ex(k_prog, k_args, "", 1)
    if s4 != 0 then { return false }
    let h4 = p4
    let (ks4, kp4) = _runtime_process_kill(h4)
    if ks4 != 0 then { return false }
    let (ws4, st4) = _runtime_process_wait(h4)
    if ws4 != 0 then { return false }
    let (kind4, code4) = st4
    _runtime_process_destroy(h4)
    if code4 < 0 then { return false }
    let (bs, bp) = _runtime_process_wait(9999)
    if bs != 11 then { return false }
    return true
}

function main() {
    print(test_condvar())
    print(test_condvar_timeout())
    print(test_thread_result())
    print(test_thread_throw())
    print(test_thread_detach())
    print(test_thread_is_finished())
    print(test_thread_stack())
    print(test_atomics())
    print(test_fs())
    print(test_os())
    print(test_process())
    print(test_any())
}
