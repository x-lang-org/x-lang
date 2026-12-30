(* Name resolution, semantic checks, and lowering from the AST to XIR. *)

open Ast
open Xir

type record_entry = {
  re_name : string;
  re_id : int;
  re_type_params : string list;
  re_where : where_constraint list;
  re_fields : field_decl list;
  re_methods : (string, func_decl) Hashtbl.t;
}

type choice_variant = {
  cv_name : string;
  cv_id : int;
  cv_fields : field_decl list;
}

type choice_entry = {
  ce_name : string;
  ce_id : int;
  ce_type_params : string list;
  ce_where : where_constraint list;
  ce_variants : (string, choice_variant) Hashtbl.t;
  ce_list : choice_variant list;
}

type info = {
  funcs : (string, func_decl) Hashtbl.t;
  records : (string, record_entry) Hashtbl.t;
  choices : (string, choice_entry) Hashtbl.t;
  aliases : (string, typ) Hashtbl.t;
  newtypes : (string, typ) Hashtbl.t;
  constants : (string, typ option * expr * pos) Hashtbl.t;
  constant_order : (string * typ option * expr * pos) list;
  imports : (string, string) Hashtbl.t;
  module_imports : (string, (string, string) Hashtbl.t) Hashtbl.t;
  constant_modules : (string, string) Hashtbl.t;
  module_exports : (string, string list) Hashtbl.t;
  module_symbols : (string, string list) Hashtbl.t;
  type_ids : int ref;
  decl_names : (string, pos) Hashtbl.t;
  mutable records_meta : record_meta list;
  mutable choices_meta : choice_meta list;
  mutable extra_functions : (func_decl * int * bool list) list;
  mutable lambda_counter : int;
  interfaces : (string, bool) Hashtbl.t;
}

type binding = { b_slot : int; b_mutable : bool; b_boxed : bool }

type loop_ctx = { l_label : string option; l_break : int; l_continue : int; l_id : int }

type try_cleanup = {
  tc_id : int;
  tc_finally : block;
  tc_outer_handlers : int list;
  tc_outer_loops : int list;
}

type ctx = {
  info : info;
  mutable nslots : int;
  mutable code : instr list;
  mutable next_label : int;
  mutable loops : loop_ctx list;
  env : (string * binding) list ref list ref;
  slot_types : (int, typ) Hashtbl.t;
  slot_declared : (int, typ) Hashtbl.t;
  mutable imports : (string, string) Hashtbl.t;
  ret_type : typ option;
  fname : string;
  type_params : string list;
  where_bounds : (string * typ) list;
  interfaces : (string, bool) Hashtbl.t;
  module_name : string option;
  mutable handlers : int list;
  mutable try_cleanups : try_cleanup list;
  mutable rethrow_label : int option;
  box_mutable_locals : bool;
  in_naked : bool;
  mutable task_group : int option;
}

let runtime_builtin_arities =
  [ ("_runtime_unicode_category", 1);
    ("_runtime_unicode_is_whitespace", 1);
    ("_runtime_unicode_to_upper", 1);
    ("_runtime_unicode_to_lower", 1);
    ("_runtime_unicode_upper_text", 1);
    ("_runtime_unicode_lower_text", 1);
    ("_runtime_unicode_case_fold_text", 1);
    ("_runtime_binary_f32_bits_from_double", 1);
    ("_runtime_binary_f32_from_bits", 1);
    ("_runtime_binary_f64_bits_from_double", 1);
    ("_runtime_binary_f64_from_bits", 1);
    ("_runtime_io_stdin", 0);
    ("_runtime_io_stdout", 0);
    ("_runtime_io_stderr", 0);
    ("_runtime_io_read", 2);
    ("_runtime_io_write", 2);
    ("_runtime_io_flush", 1);
    ("_runtime_io_close", 1);
    ("_runtime_io_is_closed", 1);
    ("_runtime_io_read_line", 1);
    ("_runtime_io_seek", 3);
    ("_runtime_io_tell", 1);
    ("_runtime_io_eof", 1);
    ("_runtime_io_error", 1);
    ("_runtime_io_clear_error", 1);
    ("_runtime_io_ungetc", 2);
    ("_runtime_fs_open", 2);
    ("_runtime_fs_read_all", 1);
    ("_runtime_fs_write_all", 3);
    ("_runtime_fs_exists", 1);
    ("_runtime_fs_metadata", 1);
    ("_runtime_fs_list_directory", 1);
    ("_runtime_fs_create_directory", 1);
    ("_runtime_fs_create_directories", 1);
    ("_runtime_fs_remove_file", 1);
    ("_runtime_fs_remove_directory", 1);
    ("_runtime_fs_rename", 2);
    ("_runtime_fs_temp_directory", 0);
    ("_runtime_os_program_name", 0);
    ("_runtime_os_arguments", 0);
    ("_runtime_os_environment", 1);
    ("_runtime_os_set_environment", 2);
    ("_runtime_os_remove_environment", 1);
    ("_runtime_os_current_directory", 0);
    ("_runtime_os_change_directory", 1);
    ("_runtime_os_home_directory", 0);
    ("_runtime_os_executable_path", 0);
    ("_runtime_os_process_id", 0);
    ("_runtime_os_platform_info", 0);
    ("_runtime_os_exit", 1);
    ("_runtime_time_monotonic_ns", 0);
    ("_runtime_time_wall_ns", 0);
    ("_runtime_time_sleep_ns", 1);
    ("_runtime_time_utc_parts", 1);
    ("_runtime_time_local_parts", 1);
    ("_runtime_process_run", 4);
    ("_runtime_process_shell", 1);
    ("_runtime_thread_current_id", 0);
    ("_runtime_thread_yield", 0);
    ("_runtime_thread_available_parallelism", 0);
    ("_runtime_sync_new_mutex", 0);
    ("_runtime_sync_new_rwlock", 0);
    ("_runtime_sync_new_atomic_integer", 1);
    ("_runtime_sync_new_atomic_boolean", 1);
    ("_runtime_sync_new_wait_group", 0);
    ("_runtime_sync_new_once", 0);
    ("_runtime_sync_destroy", 1);
    ("_runtime_sync_mutex_lock", 1);
    ("_runtime_sync_mutex_try_lock", 1);
    ("_runtime_sync_mutex_unlock", 1);
    ("_runtime_sync_rwlock_read_lock", 1);
    ("_runtime_sync_rwlock_write_lock", 1);
    ("_runtime_sync_rwlock_try_read_lock", 1);
    ("_runtime_sync_rwlock_try_write_lock", 1);
    ("_runtime_sync_rwlock_read_unlock", 1);
    ("_runtime_sync_rwlock_write_unlock", 1);
    ("_runtime_sync_atomic_int_load", 2);
    ("_runtime_sync_atomic_int_store", 3);
    ("_runtime_sync_atomic_int_add", 3);
    ("_runtime_sync_atomic_int_swap", 3);
    ("_runtime_sync_atomic_int_compare_exchange", 4);
    ("_runtime_sync_atomic_bool_load", 2);
    ("_runtime_sync_atomic_bool_store", 3);
    ("_runtime_sync_atomic_bool_swap", 3);
    ("_runtime_sync_atomic_bool_compare_exchange", 4);
    ("_runtime_sync_wg_add", 2);
    ("_runtime_sync_wg_done", 1);
    ("_runtime_sync_wg_wait", 1);
    ("_runtime_sync_once_begin", 1);
    ("_runtime_sync_once_finish", 1);
    ("_runtime_signal_watch", 1);
    ("_runtime_signal_raise", 1);
    ("_runtime_signal_pending", 1);
    ("_runtime_signal_take", 1);
    ("_runtime_signal_ignore", 1);
    ("_runtime_signal_default", 1);
    ("_runtime_crypto_random_bytes", 1);
    ("_runtime_x509_system_roots", 0);
    ("_runtime_net_parse_ip", 1);
    ("_runtime_net_resolve", 2);
    ("_runtime_net_tcp_connect", 3);
    ("_runtime_net_tcp_listen", 4);
    ("_runtime_net_tcp_accept", 1);
    ("_runtime_net_tcp_read", 2);
    ("_runtime_net_tcp_write", 2);
    ("_runtime_net_close", 1);
    ("_runtime_net_shutdown_write", 1);
    ("_runtime_net_shutdown", 2);
    ("_runtime_net_set_timeout", 2);
    ("_runtime_net_udp_bind", 3);
    ("_runtime_net_udp_send_to", 5);
    ("_runtime_net_udp_receive_from", 2);
    ("_runtime_channel_can_receive", 1);
    ("_runtime_channel_can_send", 1);
    ("_runtime_channel_add_receive_offer", 1);
    ("_runtime_channel_remove_receive_offer", 1);
    ("_runtime_wait_channel_change", 0);
    ("_runtime_task_group_new", 0);
    ("_runtime_task_spawn", 2);
    ("_runtime_task_join_all", 1);
    ("_runtime_math_nan", 0);
    ("_runtime_math_acosh", 1);
    ("_runtime_math_asinh", 1);
    ("_runtime_math_atanh", 1);
    ("_runtime_math_cbrt", 1);
    ("_runtime_math_cosh", 1);
    ("_runtime_math_erf", 1);
    ("_runtime_math_erfc", 1);
    ("_runtime_math_exp2", 1);
    ("_runtime_math_expm1", 1);
    ("_runtime_math_lgamma", 1);
    ("_runtime_math_log1p", 1);
    ("_runtime_math_log2", 1);
    ("_runtime_math_logb", 1);
    ("_runtime_math_nearbyint", 1);
    ("_runtime_math_rint", 1);
    ("_runtime_math_sinh", 1);
    ("_runtime_math_tanh", 1);
    ("_runtime_math_tgamma", 1);
    ("_runtime_math_sinpi", 1);
    ("_runtime_math_cospi", 1);
    ("_runtime_math_tanpi", 1);
    ("_runtime_math_asinpi", 1);
    ("_runtime_math_acospi", 1);
    ("_runtime_math_atanpi", 1);
    ("_runtime_math_exp10", 1);
    ("_runtime_math_exp10m1", 1);
    ("_runtime_math_exp2m1", 1);
    ("_runtime_math_log10p1", 1);
    ("_runtime_math_log2p1", 1);
    ("_runtime_math_logp1", 1);
    ("_runtime_math_roundeven", 1);
    ("_runtime_math_rsqrt", 1);
    ("_runtime_math_canonicalize", 1);
    ("_runtime_math_nextup", 1);
    ("_runtime_math_nextdown", 1);
    ("_runtime_math_is_normal", 1);
    ("_runtime_fenv_test", 1);
    ("_runtime_fenv_clear", 1);
    ("_runtime_fenv_raise", 1);
    ("_runtime_fenv_getround", 0);
    ("_runtime_fenv_setround", 1);
    ("_runtime_fenv_hold", 0);
    ("_runtime_fenv_update", 1);
    ("_runtime_fenv_getenv", 0);
    ("_runtime_fenv_setenv", 1);
    ("_runtime_fenv_updateenv", 1);
    ("_runtime_fenv_fesetexcept", 1);
    ("_runtime_fenv_getexceptflag", 2);
    ("_runtime_fenv_setexceptflag", 2);
    ("_runtime_fenv_testexceptflag", 2);
    ("_runtime_fenv_getmode", 0);
    ("_runtime_fenv_setmode", 1);
    ("_runtime_fenv_dec_getround", 0);
    ("_runtime_fenv_dec_setround", 1);
    ("_runtime_bits_leading_zeros", 1);
    ("_runtime_bits_add_width", 3);
    ("_runtime_bits_sub_width", 3);
    ("_runtime_bits_mul_width", 3);
    ("_runtime_bits_div_width", 3);
    ("_runtime_bits_trailing_zeros", 1);
    ("_runtime_bits_count_ones", 1);
    ("_runtime_bits_bit_width", 1);
    ("_runtime_bits_has_single_bit", 1);
    ("_runtime_bits_bit_floor", 1);
    ("_runtime_bits_bit_ceil", 1);
    ("_runtime_bits_rotate_left", 2);
    ("_runtime_bits_rotate_right", 2);
    ("_runtime_bits_reverse_bits", 1);
    ("_runtime_bits_reverse_bytes", 1);
    ("_runtime_bits_first_leading_zero", 1);
    ("_runtime_bits_first_leading_one", 1);
    ("_runtime_bits_first_trailing_zero", 1);
    ("_runtime_bits_first_trailing_one", 1);
    ("_runtime_bits_leading_ones", 1);
    ("_runtime_bits_trailing_ones", 1);
    ("_runtime_bits_leading_zeros_width", 2);
    ("_runtime_bits_trailing_zeros_width", 2);
    ("_runtime_bits_count_ones_width", 2);
    ("_runtime_bits_bit_width_width", 2);
    ("_runtime_math_is_signaling", 1);
    ("_runtime_math_maximum", 2);
    ("_runtime_math_minimum", 2);
    ("_runtime_math_maximum_mag", 2);
    ("_runtime_math_minimum_mag", 2);
    ("_runtime_math_totalorder", 2);
    ("_runtime_math_totalordermag", 2);
    ("_runtime_math_round_mode", 2);
    ("_runtime_math_quantize", 2);
    ("_runtime_math_quantum", 1);
    ("_runtime_math_samequantum", 2);
    ("_runtime_math_llquantexp", 1);
    ("_runtime_math_add", 2);
    ("_runtime_math_sub", 2);
    ("_runtime_math_mul", 2);
    ("_runtime_math_div", 2);
    ("_runtime_math_ilogb", 1);
    ("_runtime_math_llogb", 1);
    ("_runtime_math_lrint", 1);
    ("_runtime_math_llrint", 1);
    ("_runtime_math_lround", 1);
    ("_runtime_math_llround", 1);
    ("_runtime_math_fpclassify", 1);
    ("_runtime_math_signbit", 1);
    ("_runtime_math_inf", 1);
    ("_runtime_math_frexp_frac", 1);
    ("_runtime_math_frexp_exp", 1);
    ("_runtime_math_modf_frac", 1);
    ("_runtime_math_modf_int", 1);
    ("_runtime_math_copysign", 2);
    ("_runtime_math_fmod", 2);
    ("_runtime_math_remainder", 2);
    ("_runtime_math_nextafter", 2);
    ("_runtime_math_nexttoward", 2);
    ("_runtime_math_fdim", 2);
    ("_runtime_math_powr", 2);
    ("_runtime_math_atan2pi", 2);
    ("_runtime_math_ldexp", 2);
    ("_runtime_math_rootn", 2);
    ("_runtime_math_pown", 2);
    ("_runtime_math_compoundn", 2);
    ("_runtime_math_remquo_rem", 2);
    ("_runtime_math_remquo_quo", 2);
    ("_runtime_math_fma", 3);
    (* Child process handles: spawn with optional pipes, poll, wait, kill. *)
    ("_runtime_process_spawn", 3);
    ("_runtime_process_spawn_ex", 4);
    ("_runtime_process_id", 1);
    ("_runtime_process_read_stdout", 2);
    ("_runtime_process_read_stderr", 2);
    ("_runtime_process_write_stdin", 2);
    ("_runtime_process_close_stdin", 1);
    ("_runtime_process_wait", 1);
    ("_runtime_process_try_wait", 1);
    ("_runtime_process_kill", 1);
    ("_runtime_process_kill_tree", 1);
    ("_runtime_process_group_leader", 1);
    ("_runtime_process_signal_group", 2);
    ("_runtime_process_setpgid", 2);
    ("_runtime_process_destroy", 1);
    (* Thread handles: library-level spawn / join / detach. *)
    ("_runtime_thread_spawn", 1);
    ("_runtime_thread_spawn_with_stack", 2);
    ("_runtime_thread_join", 1);
    ("_runtime_thread_is_finished", 1);
    ("_runtime_thread_detach", 1);
    (* Condition variables, fences and extra atomic integer operations. *)
    ("_runtime_sync_new_condvar", 0);
    ("_runtime_sync_condvar_wait", 2);
    ("_runtime_sync_condvar_wait_timeout", 3);
    ("_runtime_sync_condvar_notify_one", 1);
    ("_runtime_sync_condvar_notify_all", 1);
    ("_runtime_sync_fence", 1);
    ("_runtime_sync_atomic_int_sub", 3);
    ("_runtime_sync_atomic_int_and", 3);
    ("_runtime_sync_atomic_int_or", 3);
    ("_runtime_sync_atomic_int_xor", 3);
    (* Filesystem links, metadata, permissions, timestamps and path helpers. *)
    ("_runtime_fs_symlink", 2);
    ("_runtime_fs_readlink", 1);
    ("_runtime_fs_hard_link", 2);
    ("_runtime_fs_lstat", 1);
    ("_runtime_fs_chmod", 2);
    ("_runtime_fs_utime", 3);
    ("_runtime_fs_truncate", 2);
    ("_runtime_fs_canonicalize", 1);
    ("_runtime_fs_absolute", 1);
    (* OS process/user/host information. *)
    ("_runtime_os_hostname", 0);
    ("_runtime_os_parent_process_id", 0);
    ("_runtime_os_page_size", 0);
    ("_runtime_os_user_cache_directory", 0);
    ("_runtime_os_user_config_directory", 0);
    ("_runtime_os_environ", 0);
    ("_runtime_os_user_id", 0);
    ("_runtime_os_effective_user_id", 0);
    ("_runtime_os_group_id", 0);
    ("_runtime_os_effective_group_id", 0);
    ("_runtime_os_groups", 0);
    (* GC instrumentation and plugin dynamic loading. *)
    ("_runtime_gc_stats", 0);
    ("_runtime_gc_pause_durations", 0);
    ("_runtime_gc_pause_ends", 0);
    ("_runtime_gc_collect", 0);
    ("_runtime_gc_set_percent", 1);
    ("_runtime_gc_set_memory_limit", 1);
    ("_runtime_os_dlopen", 1);
    ("_runtime_os_dlsym", 2);
    ("_runtime_os_dlclose", 1);
    (* Raw syscalls, POSIX/Linux and Win32 platform primitives. *)
    ("_runtime_raw_syscall", 7);
    ("_runtime_posix_errno", 0);
    ("_runtime_c_version_check", 2);
    ("_runtime_posix_mmap", 3);
    ("_runtime_posix_munmap", 1);
    ("_runtime_posix_mem_read", 3);
    ("_runtime_posix_mem_write", 3);
    ("_runtime_posix_msync", 4);
    ("_runtime_posix_madvise", 4);
    ("_runtime_posix_mprotect", 4);
    ("_runtime_posix_mremap", 2);
    ("_runtime_posix_mincore", 3);
    ("_runtime_posix_openat", 4);
    ("_runtime_posix_close", 1);
    ("_runtime_posix_read", 2);
    ("_runtime_posix_write", 2);
    ("_runtime_posix_pread", 3);
    ("_runtime_posix_pwrite", 3);
    ("_runtime_posix_fsync", 1);
    ("_runtime_posix_fdatasync", 1);
    ("_runtime_posix_sync", 0);
    ("_runtime_posix_syncfs", 1);
    ("_runtime_posix_kill", 2);
    ("_runtime_posix_memfd_create", 2);
    ("_runtime_posix_getrlimit", 1);
    ("_runtime_posix_setrlimit", 2);
    ("_runtime_posix_getrusage", 1);
    ("_runtime_posix_uname", 0);
    ("_runtime_posix_tcgetattr", 1);
    ("_runtime_posix_tcsetattr", 3);
    ("_runtime_posix_tcgetpgrp", 1);
    ("_runtime_posix_tcsetpgrp", 2);
    ("_runtime_posix_getpeername", 1);
    ("_runtime_posix_getsockopt", 4);
    ("_runtime_posix_setsockopt", 4);
    ("_runtime_posix_poll", 3);
    ("_runtime_posix_sigprocmask", 3);
    ("_runtime_posix_sigaction", 3);
    ("_runtime_posix_signalfd", 4);
    ("_runtime_posix_sigaltstack", 2);
    ("_runtime_posix_dl_iterate_phdr", 0);
    ("_runtime_posix_prctl", 5);
    ("_runtime_posix_ptrace", 4);
    ("_runtime_posix_perf_event_open", 5);
    ("_runtime_posix_sched_getaffinity", 2);
    ("_runtime_linux_iouring_setup", 1);
    ("_runtime_linux_iouring_enter", 4);
    ("_runtime_linux_iouring_register", 3);
    ("_runtime_linux_iouring_close", 1);
    ("_runtime_win_get_last_error", 0);
    ("_runtime_win_set_last_error", 1);
    ("_runtime_win_process_heap", 0);
    ("_runtime_win_close_handle", 1);
    ("_runtime_win_is_processor_feature_present", 1);
    ("_runtime_win_get_console_mode", 1);
    ("_runtime_win_set_console_mode", 2);
    ("_runtime_win_console_cp", 1);
    ("_runtime_win_set_console_cp", 2);
    ("_runtime_win_set_cursor_position", 3);
    ("_runtime_win_set_text_attribute", 2);
    ("_runtime_win_fill_console", 6);
    ("_runtime_win_write_console", 2);
    ("_runtime_win_read_console", 2);
    ("_runtime_win_volume_label", 1);
    ("_runtime_win_rename", 3);
    ("_runtime_win_file_info", 3);
    ("_runtime_win_pipe_wait", 2);
    ("_runtime_win_get_regs", 0);
    ("_runtime_win_peb", 0);
    ("_runtime_win_teb", 0);
    ("_runtime_win_system_directory", 0);
    ("_runtime_win_reg_query", 2);
    ("_runtime_cpu_feature_detected", 1);
    ("_runtime_ffi_load", 1);
    ("_runtime_ffi_lookup", 2);
    ("_runtime_ffi_lookup_ordinal", 2);
    ("_runtime_ffi_close", 1);
    ("_runtime_ffi_call0", 1);
    ("_runtime_ffi_call1", 2);
    ("_runtime_ffi_call2", 3);
    ("_runtime_ffi_call3", 4);
    ("_runtime_ffi_call4", 5);
    ("_runtime_ffi_call5", 6);
    ("_runtime_ffi_call6", 7);
    ("_runtime_ffi_call7", 8);
    ("_runtime_ffi_call8", 9);
    ("_runtime_backtrace_addresses", 2);
    ("_runtime_backtrace_symbolize", 1);
    ("_runtime_backtrace_capture", 1);
    ("_runtime_socket_open", 3);
    ("_runtime_socket_close", 1);
    ("_runtime_socket_bind", 3);
    ("_runtime_socket_connect", 3);
    ("_runtime_socket_listen", 2);
    ("_runtime_socket_accept", 1);
    ("_runtime_socket_send", 2);
    ("_runtime_socket_recv", 2);
    ("_runtime_socket_sendto", 4);
    ("_runtime_socket_recvfrom", 2);
    ("_runtime_socket_get_option", 4);
    ("_runtime_socket_set_option", 4);
    ("_runtime_socket_set_option_int", 4);
    ("_runtime_socket_get_option_int", 3);
    ("_runtime_socket_pair", 1);
    ("_runtime_net_unix_socket", 1);
    ("_runtime_net_unix_bind", 2);
    ("_runtime_net_unix_connect", 2);
    ("_runtime_net_unix_listen", 2);
    ("_runtime_net_unix_accept", 1);
    ("_runtime_net_unix_socketpair", 1);
    ("_runtime_net_unix_sendto", 3);
    ("_runtime_net_unix_recvfrom", 2);
    ("_runtime_net_dns_lookup", 2);
    ("_runtime_net_interfaces", 0);
    ("_runtime_profile_cpu_ns", 0);
    ("_runtime_profile_thread_ns", 0);
    ("_runtime_profile_reset", 0);
    ("_runtime_profile_record", 1);
    ("_runtime_profile_take", 0);
    ("_runtime_profile_take_raw", 0);
    ("_runtime_ffi_alloc", 1);
    ("_runtime_ffi_free", 1);
    ("_runtime_ffi_read", 2);
    ("_runtime_ffi_write", 2);
    ("_runtime_ffi_alloc_utf8", 1);
    ("_runtime_ffi_alloc_wide", 1);
    ("_runtime_ffi_read_utf8", 2);
    ("_runtime_ffi_read_wide", 2);
    ("_runtime_mem_alloc", 1);
    ("_runtime_mem_free", 1);
    ("_runtime_mem_read", 2);
    ("_runtime_mem_write", 2);
    ("_runtime_mem_read_cstr", 1);
    ("_runtime_mem_read_wstr", 1);
    ("_runtime_mem_write_cstr", 2);
    ("_runtime_mem_write_wstr", 2);
    ("_runtime_mem_alloc_wstr", 1);
    ("_runtime_mem_alloc_cstr", 1);
    ("_runtime_ffi_callback", 2);
    ("_runtime_ffi_callback_release", 1);
    ("_runtime_socket_getsockname", 1);
    ("_runtime_socket_getpeername", 1);
    ("_runtime_socket_address", 2);
    ("_runtime_socket_dup", 1);
    ("_runtime_io_from_fd", 1);
    ("_runtime_io_fd", 1);
    ("_runtime_filelock_open", 3);
    ("_runtime_filelock_unlock", 1);
    ("_runtime_filelock_is_open", 1);
    ("_runtime_pty_open", 0);
    ("_runtime_pty_spawn", 4);
    ("_runtime_pty_resize", 3);
    ("_runtime_pty_isatty", 1);
    ("_runtime_x86_cpuid", 2);
    ("_runtime_x86_rdtsc", 0);
    ("_runtime_x86_rdtscp", 0);
    ("_runtime_x86_rdrand", 1);
    ("_runtime_x86_rdseed", 1);
    ("_runtime_x86_get_mxcsr", 0);
    ("_runtime_x86_set_mxcsr", 1);
    ("_runtime_x86_xgetbv", 1);
    ("_runtime_x86_xsetbv", 2);
    ("_runtime_x86_clflush", 2);
    ("_runtime_x86_clflushopt", 2);
    ("_runtime_x86_clwb", 2);
    ("_runtime_x86_fxsave", 2);
    ("_runtime_x86_fxrstor", 2);
    ("_runtime_x86_xsave", 3);
    ("_runtime_x86_xsaveopt", 3);
    ("_runtime_x86_xsavec", 3);
    ("_runtime_x86_xsaves", 3);
    ("_runtime_x86_xrstor", 3);
    ("_runtime_x86_xrstors", 3);
    ("_runtime_x86_xbegin", 0);
    ("_runtime_x86_xend", 0);
    ("_runtime_x86_xtest", 0);
    ("_runtime_x86_xabort", 1);
    ("_runtime_x86_cmpxchg16b", 6);
    ("_runtime_x86_tile_loadconfig", 2);
    ("_runtime_x86_tile_storeconfig", 2);
    ("_runtime_x86_tile_release", 0);
    ("_runtime_x86_tile_zero", 1);
    ("_runtime_x86_tile_loadd", 4);
    ("_runtime_x86_tile_stored", 4);
    ("_runtime_x86_tile_dpbf16ps", 3);
    ("_runtime_x86_tile_dpfp16ps", 3);
    ("_runtime_x86_tile_dpbssd", 3);
    ("_runtime_x86_tile_dpbsud", 3);
    ("_runtime_x86_tile_dpbusd", 3);
    ("_runtime_x86_tile_dpbuud", 3);
    ("_runtime_builder_capacity", 1);
    ("_runtime_builder_reserve", 2) ]

let runtime_builtin_arities =
  runtime_builtin_arities
  @ List.concat_map
      (fun (n, a) ->
         let alias prefix =
           String.length n > String.length prefix
           && String.sub n 0 (String.length prefix) = prefix
         in
         if alias "_runtime_ffi_" then
           [ ("_runtime_native_ffi_" ^ String.sub n 13 (String.length n - 13), a) ]
         else if alias "_runtime_mem_" then
           [ ("_runtime_native_mem_" ^ String.sub n 13 (String.length n - 13), a) ]
         else [])
      runtime_builtin_arities
  @ [
      ("_runtime_native_bytes_get", 2);
      ("_runtime_native_ffi_call9", 10);
      ("_runtime_native_ffi_call10", 11);
      ("_runtime_native_ffi_call12", 13);
      ("_runtime_native_ffi_call15", 16);
      ("_runtime_native_ffi_call18", 19);
      ("_runtime_native_ffi_last_r2", 0);
      ("_runtime_native_mem_write_u32", 2);
    ]

(* Native-backend intrinsics used by the pure-X native runtime the stage0
   compiler links into programs (not part of the legacy C runtime surface). *)
let native_intrinsics =
  [ ("__x_addr_of", 1, "integer"); ("__x_ptr_of", 1, "any");
    ("__x_tag", 1, "integer"); ("__x_payload", 1, "integer"); ("__x_unbox_int", 1, "integer");
    ("__x_hi32", 1, "integer"); ("__x_lo32", 1, "integer");
    ("__x_bits_to_float", 1, "float");
    ("__x_sqrt_raw", 1, "float"); ("__x_float_abs", 1, "float");
    ("__x_i64_to_float", 1, "float");
    ("__x_i64_neg", 1, "integer"); ("__x_i64_not", 1, "integer");
    ("__x_alloc", 1, "integer");
    ("__x_load_s64", 2, "integer"); ("__x_store_s64", 3, "unit");
    ("__x_load_u64v", 2, "any"); ("__x_store_u64v", 3, "unit");
    ("__x_load_u8", 2, "integer"); ("__x_store_u8", 3, "unit");
    ("__x_load_u32", 2, "integer"); ("__x_store_u32", 3, "unit");
    ("__x_write_stdout", 2, "unit"); ("__x_write_stderr", 1, "unit");
    ("__x_exit", 1, "unit");
    ("__x_ctx_switch", 2, "unit");
    ("__x_trampoline_addr", 0, "integer");
    ("__x_invoke_closure_raw", 3, "any");
    ("__x_state_addr", 1, "integer");
    ("__x_bits_eq", 2, "boolean");
    ("__x_char_of_int", 1, "any");
    ("__x_i64_cmp", 2, "integer");
    ("__x_ft_hi", 1, "integer"); ("__x_ft_lo", 1, "integer");
    ("__x_rt_none", 0, "any"); ("__x_ft_to_ns", 1, "any");
    ("__x_win_GetStdHandle", 1, "integer");
    ("__x_win_WriteFile", 5, "integer");
    ("__x_win_ReadFile", 5, "integer");
    ("__x_win_CloseHandle", 1, "integer");
    ("__x_win_SetHandleInformation", 3, "integer");
    ("__x_win_GetLastError", 0, "integer");
    ("__x_win_CreateFileA", 7, "integer");
    ("__x_win_GetFileSize", 2, "integer");
    ("__x_win_SetFilePointer", 4, "integer");
    ("__x_win_SetEndOfFile", 1, "integer");
    ("__x_win_DeleteFileA", 1, "integer");
    ("__x_win_CreateDirectoryA", 2, "integer");
    ("__x_win_RemoveDirectoryA", 1, "integer");
    ("__x_win_GetFileAttributesA", 1, "integer");
    ("__x_win_GetFileAttributesExA", 3, "integer");
    ("__x_win_SetFileAttributesA", 2, "integer");
    ("__x_win_SetFileTime", 4, "integer");
    ("__x_win_GetFullPathNameA", 4, "integer");
    ("__x_win_GetTempPathA", 2, "integer");
    ("__x_win_CreateHardLinkA", 3, "integer");
    ("__x_win_GetCurrentProcessId", 0, "integer");
    ("__x_win_GetCommandLineA", 0, "integer");
    ("__x_win_QueryPerformanceFrequency", 1, "integer");
    ("__x_win_QueryPerformanceCounter", 1, "integer");
    ("__x_win_GetSystemTimeAsFileTime", 1, "integer");
    ("__x_win_SetCurrentDirectoryA", 1, "integer");
    ("__x_win_GetModuleFileNameA", 3, "integer");
    ("__x_win_FindFirstFileA", 2, "integer");
    ("__x_win_FindNextFileA", 2, "integer");
    ("__x_win_FindClose", 1, "integer");
    ("__x_win_GetComputerNameA", 2, "integer");
    ("__x_win_GetSystemInfo", 1, "integer");
    ("__x_win_GetEnvironmentVariableA", 3, "integer");
    ("__x_win_SetEnvironmentVariableA", 2, "integer");
    ("__x_win_GetEnvironmentStringsA", 0, "integer");
    ("__x_win_FreeEnvironmentStringsA", 1, "integer");
    ("__x_win_CreateProcessA", 10, "integer");
    ("__x_win_CreatePipe", 4, "integer");
    ("__x_win_WaitForSingleObject", 2, "integer");
    ("__x_win_GetExitCodeProcess", 2, "integer");
    ("__x_win_TerminateProcess", 2, "integer");
    ("__x_linux_syscall", 7, "integer") ]

let native_intrinsic_lookup name = List.find_opt (fun (n, _, _) -> n = name) native_intrinsics

let builtin_names =
  [ "print"; "write_string"; "clock_seconds"; "format_fixed"; "sqrt"; "string";
    "new_string_builder"; "StringBuilder"; "argument_integer"; "argument_string";
    "read_stdin_all"; "abs"; "parse_integer"; "length"; "exit_program";
    "_runtime_fail"; "_runtime_parse_float"; "_runtime_format_scientific";
    "_runtime_format_fixed";
    "_runtime_math_floor"; "_runtime_math_ceil"; "_runtime_math_round";
    "_runtime_math_trunc"; "_runtime_math_pow"; "_runtime_math_exp";
    "_runtime_math_log"; "_runtime_math_log10"; "_runtime_math_sin";
    "_runtime_math_cos"; "_runtime_math_tan"; "_runtime_math_asin";
    "_runtime_math_acos"; "_runtime_math_atan"; "_runtime_math_atan2";
    "_runtime_math_hypot"; "_runtime_math_is_nan"; "_runtime_math_is_finite";
    "_runtime_math_is_infinite"; "_runtime_math_wrapping_add";
    "_runtime_math_wrapping_sub"; "_runtime_math_wrapping_mul";
    "_runtime_math_wrapping_negate"; "_runtime_bytes_new";
    "_runtime_bytes_from_string"; "_runtime_bytes_to_string";
    "_runtime_bytes_length"; "_runtime_bytes_copy"; "_runtime_bytes_clear";
    "_runtime_bytes_get"; "_runtime_bytes_set"; "_runtime_bytes_append_byte";
    "_runtime_bytes_append_bytes"; "_runtime_bytes_append_string";
    "_runtime_bytes_slice" ] @ List.map fst runtime_builtin_arities
  @ List.map (fun (n, _, _) -> n) native_intrinsics

let mutating_methods =
  [ "push"; "pop"; "clear"; "append"; "append_string"; "append_integer";
    "append_char"; "append_byte"; "send"; "receive"; "set" ]

let new_slot ctx =
  let s = ctx.nslots in
  ctx.nslots <- s + 1;
  s

let fresh_label ctx =
  let l = ctx.next_label in
  ctx.next_label <- l + 1;
  l

let rec resolve_record_ty info visited ty =
  match ty with
  | TNamed (n, _) when List.mem n visited -> None
  | TNamed (n, _) ->
      (match Hashtbl.find_opt info.records n with
       | Some re -> Some re
       | None ->
           (match Hashtbl.find_opt info.aliases n with
            | Some t2 -> resolve_record_ty info (n :: visited) t2
            | None ->
                (match Hashtbl.find_opt info.newtypes n with
                 | Some t2 -> resolve_record_ty info (n :: visited) t2
                 | None -> None)))
  | _ -> None

let record_field_info info ty name =
  match resolve_record_ty info [] ty with
  | None -> None
  | Some re ->
      let rec go i = function
        | [] -> None
        | f :: rest ->
            if f.fld_name = name then Some (re.re_id, i, f.fld_type)
            else go (i + 1) rest
      in
      go 0 re.re_fields

(* Export visibility.  A module that contains at least one `export`
   declaration has an entry in [module_exports]: only names listed there are
   visible to other modules.  Legacy modules without any `export` keyword are
   absent from the table and keep their historical auto-public behaviour. *)
let module_has_symbol info mname sym =
  match Hashtbl.find_opt info.module_symbols mname with
  | Some syms -> List.mem sym syms
  | None -> true

let module_symbol_exported info mname sym =
  match Hashtbl.find_opt info.module_exports mname with
  | None -> true
  | Some exports -> List.mem sym exports

let check_module_visible info mname sym pos =
  if not (module_symbol_exported info mname sym) then
    error pos
      (Printf.sprintf
         "module `%s` symbol `%s` is private (not exported)" mname sym)

let check_module_symbol_visible info mname sym pos =
  if module_has_symbol info mname sym then
    check_module_visible info mname sym pos

let find_module_constant info mname name =
  let candidates =
    [ String.uppercase_ascii mname ^ "_" ^ name; name;
      String.uppercase_ascii name ]
  in
  List.find_opt (fun sym -> Hashtbl.mem info.constants sym) candidates

let find_module_function info mname name =
  let prefixed = mname ^ "_" ^ name in
  if Hashtbl.mem info.funcs prefixed then Some prefixed
  else if Hashtbl.mem info.module_symbols mname
          && List.mem name (Hashtbl.find info.module_symbols mname)
          && Hashtbl.mem info.funcs name
  then Some name
  else None

(* Pick the declared top-level name for a module-qualified type/record/choice
   reference.  Standard library modules declare types unprefixed while some
   modules may use the `<module>_<name>` convention. *)
let resolve_module_type_symbol info mname name =
  let prefixed = mname ^ "_" ^ name in
  match Hashtbl.find_opt info.module_symbols mname with
  | Some syms ->
      if List.mem name syms then name
      else if List.mem prefixed syms then prefixed
      else name
  | None ->
      if Hashtbl.mem info.records name || Hashtbl.mem info.choices name
         || Hashtbl.mem info.aliases name || Hashtbl.mem info.newtypes name
      then name
      else prefixed

let check_private_constant info mname name pos =
  (* Report a clear privacy diagnostic when a strict module declares a
     non-exported constant and another module tries to read it via
     `module.NAME`.  Constants follow both `MODULE_NAME` and plain NAME
     declaration conventions. *)
  let upper = String.uppercase_ascii mname ^ "_" ^ name in
  let candidates = [ upper; name; String.uppercase_ascii name ] in
  List.iter
    (fun sym ->
       if Hashtbl.mem info.constants sym then
         check_module_visible info mname sym pos)
    candidates

let check_private_type info mname name pos =
  let candidates =
    [ name; mname ^ "_" ^ name ]
  in
  List.iter
    (fun sym ->
       if Hashtbl.mem info.records sym || Hashtbl.mem info.choices sym
          || Hashtbl.mem info.aliases sym || Hashtbl.mem info.newtypes sym
       then check_module_visible info mname sym pos)
    candidates

let check_module_type_visible info mname name pos =
  (* Resolve a qualified type name to its declared symbol and reject it when
     the declaring module opts into explicit export and did not export it. *)
  let sym = resolve_module_type_symbol info mname name in
  if Hashtbl.mem info.records sym || Hashtbl.mem info.choices sym
     || Hashtbl.mem info.aliases sym || Hashtbl.mem info.newtypes sym
  then check_module_visible info mname sym pos
  else check_private_type info mname name pos

let check_module_type_symbol_visible info mname sym pos =
  if module_has_symbol info mname sym then
    check_module_visible info mname sym pos
  else check_private_type info mname sym pos

(* Qualified references written inside the declaring module itself are always
   allowed, including to its private symbols. *)
let check_ctx_symbol_visible ctx mname sym pos =
  if ctx.module_name <> Some mname then
    check_module_symbol_visible ctx.info mname sym pos

let check_ctx_type_symbol_visible ctx mname sym pos =
  if ctx.module_name <> Some mname then
    check_module_type_symbol_visible ctx.info mname sym pos

let rec normalize_qualified_type info imports ?(self = None) pos ty =
  match ty with
  | TNamed (name, args) ->
      let args = List.map (normalize_qualified_type info imports ~self pos) args in
      (match String.index_opt name '.' with
       | None -> TNamed (name, args)
       | Some idx ->
           let prefix = String.sub name 0 idx in
           let rest =
             String.sub name (idx + 1) (String.length name - idx - 1)
           in
           let resolved =
             match Hashtbl.find_opt imports prefix with
             | Some mname -> Some mname
             | None ->
                 (match self with
                  | Some m when m = prefix -> Some m
                  | _ -> None)
           in
           (match resolved with
            | None ->
                error pos
                  (Printf.sprintf "unknown module `%s` in type `%s`" prefix name)
            | Some mname ->
                let sym = resolve_module_type_symbol info mname rest in
                if not (module_has_symbol info mname sym) then
                  error pos
                    (Printf.sprintf "module `%s` has no type named `%s`"
                       mname rest);
                (match self with
                 | Some m when m = mname -> ()
                 | _ -> check_module_visible info mname sym pos);
                TNamed (sym, args)))
  | TList t -> TList (normalize_qualified_type info imports ~self pos t)
  | TArray (t, n) ->
      TArray (normalize_qualified_type info imports ~self pos t, n)
  | TMap (k, v) ->
      TMap (normalize_qualified_type info imports ~self pos k,
            normalize_qualified_type info imports ~self pos v)
  | TTuple ts ->
      TTuple (List.map (normalize_qualified_type info imports ~self pos) ts)
  | TUnion ts ->
      TUnion (List.map (normalize_qualified_type info imports ~self pos) ts)
  | TFunc (args, ret) ->
      TFunc (List.map (normalize_qualified_type info imports ~self pos) args,
             normalize_qualified_type info imports ~self pos ret)
  | TChannel (t, dir) ->
      TChannel (normalize_qualified_type info imports ~self pos t, dir)
  | TBasic _ | TInfer -> ty

let record_by_id info tid =
  Hashtbl.fold
    (fun _ re acc -> if re.re_id = tid then Some re else acc)
    info.records None

let choice_name_by_id info cid =
  Hashtbl.fold
    (fun _ ce acc -> if ce.ce_id = cid then Some ce.ce_name else acc)
    info.choices None

let record_field_type_by_id info tid idx =
  match record_by_id info tid with
  | None -> None
  | Some re ->
      (match List.nth_opt re.re_fields idx with
       | Some f -> Some f.fld_type
       | None -> None)

let slot_type ctx s = Hashtbl.find_opt ctx.slot_types s

let channel_type_of_slot ctx s =
  let rec go seen ty =
    match ty with
    | TChannel _ -> Some ty
    | TNamed (n, _) when not (List.mem n seen) ->
        (match Hashtbl.find_opt ctx.info.aliases n with
         | Some t -> go (n :: seen) t
         | None -> None)
    | _ -> None
  in
  match slot_type ctx s with
  | Some t -> go [] t
  | None -> None

let set_slot_type ctx s ty =
  if ty = TInfer then Hashtbl.remove ctx.slot_types s
  else
    match Hashtbl.find_opt ctx.slot_types s with
    | None -> Hashtbl.replace ctx.slot_types s ty
    | Some old when old = ty -> ()
    | Some _ -> Hashtbl.remove ctx.slot_types s

(* ------------------------------------------------------------------------- *)
(* `where` generic constraint solving                                         *)
(*                                                                           *)
(* X generics are erased at runtime, so a `where T: Bound` constraint is      *)
(* checked statically wherever the source gives concrete evidence:            *)
(*                                                                           *)
(*   - a type parameter with a `where T: Bound` constraint is bound to that   *)
(*     bound inside the declaration's body: a value of type `T` (parameter,   *)
(*     local, or expression result) is checked and inferred as the bound type *)
(*     (so `a >= b` on `T where T: integer` infers a boolean comparison and   *)
(*     `return a` matches the bound); an unconstrained `T` keeps the dynamic  *)
(*     fallback;                                                              *)
(*   - a call to a generic function `f<T>(...) where T: Bound` with a         *)
(*     concrete argument type `A` solves `T := A` and requires `A` to satisfy *)
(*     the bound: a basic bound (`integer`, `float`, `boolean`, `character`,  *)
(*     `string`) must equal `A`; a declared interface bound requires `A` to   *)
(*     be a record named `<Interface>Impl` that implements it; a bound that   *)
(*     names another type parameter is satisfied by the same rule; unknown    *)
(*     named bounds stay conservative;                                        *)
(*   - a call whose type argument cannot be inferred (no argument mentions    *)
(*     `T`) is rejected only when the constraint is concrete and unsolvable.  *)
(*                                                                           *)
(* The solver is conservative: any type that mentions a type parameter, an    *)
(* alias, `Self`, `any` or `_` is accepted, so generic bodies keep the        *)
(* dynamic fallback.                                                          *)
(* ------------------------------------------------------------------------- *)

let rec type_mentions_var vars = function
  | TInfer -> true
  | TBasic _ -> false
  | TNamed (name, args) ->
      List.mem name vars || List.exists (type_mentions_var vars) args
  | TList t | TArray (t, _) | TChannel (t, _) -> type_mentions_var vars t
  | TMap (k, v) -> type_mentions_var vars k || type_mentions_var vars v
  | TTuple ts | TUnion ts -> List.exists (type_mentions_var vars) ts
  | TFunc (args, ret) ->
      List.exists (type_mentions_var vars) args || type_mentions_var vars ret

let rec substitute_type_vars bindings ty =
  match ty with
  | TBasic _ | TInfer -> ty
  | TNamed (name, args) ->
      (match List.assoc_opt name bindings with
       | Some bound -> bound
       | None -> TNamed (name, List.map (substitute_type_vars bindings) args))
  | TList t -> TList (substitute_type_vars bindings t)
  | TArray (t, n) -> TArray (substitute_type_vars bindings t, n)
  | TMap (k, v) ->
      TMap (substitute_type_vars bindings k, substitute_type_vars bindings v)
  | TTuple ts -> TTuple (List.map (substitute_type_vars bindings) ts)
  | TUnion ts -> TUnion (List.map (substitute_type_vars bindings) ts)
  | TFunc (args, ret) ->
      TFunc (List.map (substitute_type_vars bindings) args,
             substitute_type_vars bindings ret)
  | TChannel (t, d) -> TChannel (substitute_type_vars bindings t, d)

(* Does concrete type `actual` satisfy `where param: bound`?  `interfaces`
   maps declared interface names to `true` for marker interfaces (no methods).
   `vars` are the in-scope type parameters (a bound naming one of them is
   satisfied by the same rule). *)
let rec satisfies_where_bound interfaces vars param bound actual =
  if type_mentions_var (param :: vars) actual then true
  else
    match bound with
    | TInfer -> true
    | TBasic b ->
        (match actual with
         | TBasic a -> String.equal a b
         | _ -> false)
    | TNamed (iname, []) when Hashtbl.mem interfaces iname ->
        (* `<Interface>Impl` naming convention from interface_check.ml.  A
           marker interface (no methods, e.g. `Ordered`) is also satisfied by
           the ordered basic types. *)
        let marker = Hashtbl.find interfaces iname in
        (match actual with
         | TNamed (aname, _) ->
             String.equal aname (iname ^ "Impl") || String.equal aname iname
         | TBasic b ->
             marker
             && (String.equal b "integer" || String.equal b "float"
                 || String.equal b "string" || String.equal b "character")
         | _ -> false)
    | TNamed (bname, []) when List.mem bname vars ->
        (* Bound names another type parameter: treat as a type variable. *)
        true
    | TNamed _ ->
        (* Unknown named bound: conservative. *)
        true
    | _ -> true

let where_bound_of params where_list name =
  if List.mem name params then
    List.find_opt (fun wc -> String.equal wc.wc_param name) where_list
  else None

let check_basic_types pos ~what ~expected ~actual =
  match expected, actual with
  | TBasic e, TBasic a when e <> a ->
      error pos
        (Printf.sprintf
           "%s expects `%s` but got `%s`; use `as %s` for an explicit conversion"
           what e a e)
  | _ -> ()

(* Resolve a type parameter to its `where` bound, if any.  A constrained
   parameter behaves as its bound inside the declaration body; an
   unconstrained parameter stays dynamic (`TInfer`). *)
let resolve_where_type ctx ty =
  match ty with
  | TNamed (name, []) ->
      (match List.assoc_opt name ctx.where_bounds with
       | Some bound -> bound
       | None -> ty)
  | _ -> ty

let check_slot_expected ctx pos ~what ~expected slot =
  let expected = resolve_where_type ctx expected in
  match expected, slot_type ctx slot with
  | TInfer, _ -> ()
  | _, None -> ()
  | expected, Some actual ->
      check_basic_types pos ~what ~expected ~actual:(resolve_where_type ctx actual)

(* Solve `where T: Bound` constraints at a call/construction site.  For each
   constraint on a type parameter `T`, the first parameter whose declared type
   is exactly `T` supplies the concrete type argument; when that argument is
   concrete (mentions no type parameter) it must satisfy the bound.  Arguments
   that mention a type parameter stay conservative. *)
let check_where_constraints ctx pos ~what ~type_params ~where_list ~params slots =
  if where_list = [] then ()
  else
    let param_arr = Array.of_list params in
    let slot_arr = Array.of_list slots in
    let vars = ctx.type_params @ type_params in
    List.iter
      (fun wc ->
         let rec find i =
           if i >= Array.length param_arr then None
           else
             let (_, ptype, _) = param_arr.(i) in
             match ptype with
             | TNamed (n, []) when String.equal n wc.wc_param ->
                 (if i < Array.length slot_arr then Some slot_arr.(i)
                  else find (i + 1))
             | _ -> find (i + 1)
         in
         match find 0 with
         | None -> ()
         | Some s ->
             (match slot_type ctx s with
              | Some actual when not (type_mentions_var (wc.wc_param :: vars) actual) ->
                  if not (satisfies_where_bound ctx.interfaces vars wc.wc_param wc.wc_bound actual) then
                    error pos
                      (Printf.sprintf
                         "%s: type argument `%s` = `%s` does not satisfy `where %s: %s`"
                         what wc.wc_param (string_of_type actual) wc.wc_param
                         (string_of_type wc.wc_bound))
              | _ -> ()))
      where_list

let infer_instr ctx i =
  let get s = Hashtbl.find_opt ctx.slot_types s in
  let set d ty = match ty with Some t when t <> TInfer -> set_slot_type ctx d t | _ -> () in
  let basic name = Some (TBasic name) in
  let both a b name =
    match get a, get b with
    | Some (TBasic x), Some (TBasic y) when x = name && y = name -> true
    | _ -> false
  in
  match i with
  | ConstInt (d, _) -> set d (basic "integer")
  | ConstFloatBits (d, _) -> set d (basic "float")
  | ConstBool (d, _) -> set d (basic "boolean")
  | ConstChar (d, _) -> set d (basic "character")
  | ConstString (d, _) -> set d (basic "string")
  | ConstUnit d -> set d (basic "unit")
  | ConstNone d -> set d (basic "none")
  | Move (d, s) ->
      (match get s with
       | Some t when t <> TInfer -> set_slot_type ctx d t
       | _ -> Hashtbl.remove ctx.slot_types d)
  | Unary (d, op, a) ->
      (match op with
       | "not" -> set d (basic "boolean")
       | "-" | "+" -> set d (get a)
       | "~" -> set d (basic "integer")
       | _ -> ())
  | Binary (d, op, a, b) ->
      let get_eff s =
        match get s with
        | Some (TNamed (n, []) as t) ->
            (match List.assoc_opt n ctx.where_bounds with
             | Some bound -> Some bound
             | None -> Some t)
        | other -> other
      in
      let both_eff a b name =
        match get_eff a, get_eff b with
        | Some (TBasic x), Some (TBasic y) when x = name && y = name -> true
        | _ -> false
      in
      (match op with
       | "==" | "!=" | "<" | "<=" | ">" | ">=" | "in" | "and" | "or" ->
           set d (basic "boolean")
       | "+" ->
           if both_eff a b "float" then set d (basic "float")
           else if both_eff a b "integer" then set d (basic "integer")
           else if both_eff a b "string" then set d (basic "string")
       | "-" | "*" | "/" | "%" ->
           if both_eff a b "float" then set d (basic "float")
           else if both_eff a b "integer" then set d (basic "integer")
       | "&" | "|" | "^" | "<<" | ">>" -> set d (basic "integer")
       | _ -> ())
  | MakeList (d, xs) ->
      let elem_types = List.map get xs in
      (match elem_types with
       | Some t :: rest when t <> TInfer && List.for_all (fun x -> x = Some t) rest ->
           set d (Some (TList t))
       | [] -> set d (Some (TList TInfer))
       | _ -> ())
  | MakeTuple (d, xs) ->
      let ts = List.map get xs in
      if List.for_all (function Some _ -> true | None -> false) ts then
        set d (Some (TTuple (List.map (function Some t -> t | None -> TInfer) ts)))
  | MakeMap (d, _) -> set d None
  | IndexGet (d, o, _) | TypedIndexGet (d, o, _) ->
      (match get o with
       | Some (TList t) when t <> TInfer -> set d (Some t)
       | Some (TArray (t, _)) when t <> TInfer -> set d (Some t)
       | Some (TMap (_, v)) when v <> TInfer -> set d (Some v)
       | Some (TBasic "string") -> set d (basic "character")
       | _ -> ())
  | TypedStringGet (d, _, _) -> set d (basic "character")
  | TypedListLength (d, _) -> set d (basic "integer")
  | TypedBuilderClear (d, _) | TypedBuilderAppendChar (d, _, _) -> set d (basic "unit")
  | TypedBuilderToString (d, _) -> set d (basic "string")
  | IndexSet (o, _, v) | TypedIndexSet (o, _, v) ->
      (match get o, get v with
       | Some (TList TInfer), Some vt when vt <> TInfer ->
           Hashtbl.replace ctx.slot_types o (TList vt)
       | _ -> ())
  | SliceGet (d, o, _, _) ->
      (match get o with
       | Some (TBasic "string") -> set d (basic "string")
       | Some (TList t) -> set d (Some (TList t))
       | _ -> ())
  | TypedFieldGet (d, _, _, tid, idx) ->
      set d (record_field_type_by_id ctx.info tid idx)
  | TupleGet (d, o, idx) ->
      (match get o with
       | Some (TTuple ts) ->
           (match List.nth_opt ts idx with Some t -> set d (Some t) | None -> ())
       | _ -> ())
  | RecordNew (d, tid, _) ->
      (match record_by_id ctx.info tid with
       | Some re -> set d (Some (TNamed (re.re_name, [])))
       | None -> ())
  | ChoiceNew (d, cid, _, _) ->
      (match choice_name_by_id ctx.info cid with
       | Some name -> set d (Some (TNamed (name, [])))
       | None -> ())
  | Call (d, name, _) ->
      (match Hashtbl.find_opt ctx.info.funcs name with
       | Some fd ->
           (match fd.fret with Some t when t <> TInfer -> set d (Some t) | _ -> ())
       | None -> ())
  | CallClosure (d, fn, _) ->
      (match get fn with
       | Some (TFunc (_, ret)) when ret <> TInfer -> set d (Some ret)
       | _ -> ())
  | InlineAsm (d, _, _, _, _) -> set d (basic "unit")
  | Builtin (d, name, slots) ->
      let arg i = List.nth_opt slots i in
      (match native_intrinsic_lookup name with
       | Some (_, _, "integer") -> set d (basic "integer")
       | Some (_, _, "boolean") -> set d (basic "boolean")
       | Some (_, _, "unit") -> set d (basic "unit")
       | Some (_, _, _) -> ()
       | None ->
      (match name with
       | "argument_integer" | "parse_integer" | "length" | "strings.length" ->
           set d (basic "integer")
       | "argument_string" | "format_fixed" | "strings.fixed" | "strings.pad_left"
       | "strings.join" | "read_stdin_all" | "_runtime_format_scientific"
       | "_runtime_format_fixed" -> set d (basic "string")
       | "sqrt" | "clock_seconds" | "_runtime_math_floor" | "_runtime_math_ceil"
       | "_runtime_math_round" | "_runtime_math_trunc" | "_runtime_math_pow"
       | "_runtime_math_exp" | "_runtime_math_log" | "_runtime_math_log10"
       | "_runtime_math_sin" | "_runtime_math_cos" | "_runtime_math_tan"
       | "_runtime_math_asin" | "_runtime_math_acos" | "_runtime_math_atan"
       | "_runtime_math_atan2" | "_runtime_math_hypot" -> set d (basic "float")
       | "_runtime_math_is_nan" | "_runtime_math_is_finite"
       | "_runtime_math_is_infinite" -> set d (basic "boolean")
       | "_runtime_math_wrapping_add" | "_runtime_math_wrapping_sub"
       | "_runtime_math_wrapping_mul" | "_runtime_math_wrapping_negate"
       | "_runtime_bytes_length" | "_runtime_bytes_get" | "_runtime_native_bytes_get" ->
           set d (basic "integer")
       | "_runtime_bytes_set" | "_runtime_bytes_clear"
       | "_runtime_bytes_append_byte" | "_runtime_bytes_append_bytes"
       | "_runtime_bytes_append_string" -> set d (basic "unit")
       | "_runtime_fail" -> set d (basic "unit")
       | "new_string_builder" -> set d (Some (TNamed ("$builder", [])))
       | "abs" ->
           (match arg 0 with Some s -> set d (get s) | None -> ())
       | _ -> ()))
  | MethodCall (d, o, name, xs) ->
      (if name = "push" then
         match xs with
         | [ v ] ->
             (match get o, get v with
              | Some (TList TInfer), Some vt when vt <> TInfer ->
                  Hashtbl.replace ctx.slot_types o (TList vt)
              | _ -> ())
         | _ -> ());
      (match name with
       | "length" -> set d (basic "integer")
       | "to_string" -> set d (basic "string")
       | "push" | "pop" | "clear" | "append" | "append_string"
       | "append_integer" | "append_char" | "append_byte" -> set d (basic "unit")
       | _ -> ())
  | IsType (d, _, _) | ChoiceTest (d, _, _, _) -> set d (basic "boolean")
  | AsType (d, _, tt) ->
      let t =
        match tt with
        | TTInteger -> Some (TBasic "integer")
        | TTFloat -> Some (TBasic "float")
        | TTBoolean -> Some (TBasic "boolean")
        | TTCharacter -> Some (TBasic "character")
        | TTString -> Some (TBasic "string")
        | TTUnit -> Some (TBasic "unit")
        | TTNone -> Some (TBasic "none")
        | TTList -> Some (TList TInfer)
        | TTMap -> None
        | TTRecord tid ->
            (match record_by_id ctx.info tid with
             | Some re -> Some (TNamed (re.re_name, []))
             | None -> None)
        | TTChoice cid ->
            (match choice_name_by_id ctx.info cid with
             | Some name -> Some (TNamed (name, []))
             | None -> None)
        | TTTuple | TTAny -> None
      in
      set d t
  | ToStringValue (d, _) | ConcatString (d, _, _) -> set d (basic "string")
  | ChannelNew _ | ChannelSend _ -> ()
  | ChannelReceive (d, ch) ->
      (match get ch with
       | Some (TChannel (t, _)) when t <> TInfer -> set d (Some t)
       | _ -> ())
  | GetGlobal (d, name) ->
      (match Hashtbl.find_opt ctx.info.constants name with
       | Some (Some t, _, _) when t <> TInfer -> set d (Some t)
       | _ -> ())
  | IterStep (c, _, _, _) -> set c (basic "boolean")
  | _ -> ()

let emit ctx i = infer_instr ctx i; ctx.code <- i :: ctx.code

let get_rethrow_label ctx =
  match ctx.rethrow_label with
  | Some l -> l
  | None ->
      let l = fresh_label ctx in
      ctx.rethrow_label <- Some l;
      l

let emit_check_throw ctx =
  let target =
    match ctx.handlers with
    | h :: _ -> h
    | [] -> get_rethrow_label ctx
  in
  emit ctx (JumpIfThrow target)

let emit_join_tasks_raw ctx =
  match ctx.task_group with
  | None -> ()
  | Some g ->
      let d = new_slot ctx in
      emit ctx (Builtin (d, "_runtime_task_join_all", [ g ]))

let is_integer_slot ctx s =
  match slot_type ctx s with Some (TBasic "integer") -> true | _ -> false

let is_list_slot ctx s =
  match slot_type ctx s with Some (TList _ | TArray _) -> true | _ -> false

let is_string_slot ctx s =
  match slot_type ctx s with Some (TBasic "string") -> true | _ -> false

let emit_index_get ctx d o i =
  if is_integer_slot ctx i then
    if is_list_slot ctx o then emit ctx (TypedIndexGet (d, o, i))
    else if is_string_slot ctx o then emit ctx (TypedStringGet (d, o, i))
    else emit ctx (IndexGet (d, o, i))
  else emit ctx (IndexGet (d, o, i))

let emit_index_set ctx o i v =
  if is_integer_slot ctx i && is_list_slot ctx o then
    emit ctx (TypedIndexSet (o, i, v))
  else emit ctx (IndexSet (o, i, v))

let emit_const_int ctx n =
  let s = new_slot ctx in
  emit ctx (ConstInt (s, n)); s

let push_scope ctx = ctx.env := ref [] :: !(ctx.env)

let pop_scope ctx =
  match !(ctx.env) with
  | _ :: rest -> ctx.env := rest
  | [] -> ()

let current_scope_ref ctx =
  match !(ctx.env) with
  | top :: _ -> top
  | [] -> failwith "internal: no scope"

let lookup ctx name =
  let rec search = function
    | [] -> None
    | frame :: rest ->
        (match List.assoc_opt name !frame with
         | Some b -> Some b
         | None -> search rest)
  in
  search !(ctx.env)

let declare_slot ctx pos name slot mutable_ ?(boxed = false) () =
  let top = current_scope_ref ctx in
  if List.mem_assoc name !top then
    error pos (Printf.sprintf "`%s` is already declared in this block; choose a new name or use an inner block to shadow it" name);
  top := (name, { b_slot = slot; b_mutable = mutable_; b_boxed = boxed }) :: !top

let declare_new ctx pos name mutable_ ?(boxed = false) () =
  let slot = new_slot ctx in
  declare_slot ctx pos name slot mutable_ ~boxed ();
  slot

let root_of_expr e =
  let rec go e =
    match e.edesc with
    | EVar n -> Some (`Var n)
    | ESelf -> Some `Self
    | EIndex (o, _) | EMember (o, _) -> go o
    | EMethodCall _ -> None
    | ECall _ -> None
    | _ -> None
  in
  go e

let check_mutable_root ctx pos target =
  match root_of_expr target with
  | None -> ()
  | Some root ->
      (match root with
       | `Var n ->
           (match lookup ctx n with
            | Some b ->
                if not b.b_mutable then
                  error pos
                    (Printf.sprintf "cannot change `%s` because it is not declared with `let mutable`" n)
            | None ->
                if Hashtbl.mem ctx.info.constants n then
                  error pos (Printf.sprintf "cannot assign to constant `%s`" n))
       | `Self ->
           (match lookup ctx "self" with
            | Some b when not b.b_mutable ->
                error pos "this method was not declared with `mutable self`, so it cannot change `self`"
            | _ -> ()))

let resolve_alias_type info name =
  let rec go visited ty =
    match ty with
    | TNamed (n, _) when List.mem n visited ->
        Result.Error (Printf.sprintf "cyclic type alias involving `%s`" n)
    | TNamed (n, _) when Hashtbl.mem info.aliases n ->
        go (n :: visited) (Hashtbl.find info.aliases n)
    | TNamed (n, _) when Hashtbl.mem info.newtypes n ->
        go (n :: visited) (Hashtbl.find info.newtypes n)
    | _ -> Ok ty
  in
  if Hashtbl.mem info.aliases name then go [ name ] (Hashtbl.find info.aliases name)
  else if Hashtbl.mem info.newtypes name then go [ name ] (Hashtbl.find info.newtypes name)
  else Result.Error (Printf.sprintf "unknown type `%s`" name)

let rec typetest_of_type ctx pos ty =
  let ty =
    normalize_qualified_type ctx.info ctx.imports ~self:ctx.module_name pos ty
  in
  match ty with
  | TBasic "integer" -> TTInteger
  | TBasic "float" -> TTFloat
  | TBasic "boolean" -> TTBoolean
  | TBasic "character" -> TTCharacter
  | TBasic "string" -> TTString
  | TBasic "unit" -> TTUnit
  | TBasic other -> error pos (Printf.sprintf "unknown basic type `%s`" other)
  | TList _ | TArray _ -> TTList
  | TMap _ -> TTMap
  | TTuple _ -> TTTuple
  | TFunc _ -> TTAny
  | TChannel _ -> TTAny
  | TUnion _ -> error pos "a union type cannot be used here directly"
  | TInfer -> TTAny
  | TNamed (name, _) ->
      if List.mem name ctx.type_params then TTAny
      else if Hashtbl.mem ctx.info.choices name then TTChoice (Hashtbl.find ctx.info.choices name).ce_id
      else if Hashtbl.mem ctx.info.records name then TTRecord (Hashtbl.find ctx.info.records name).re_id
      else begin
        match resolve_alias_type ctx.info name with
        | Ok resolved -> typetest_of_type ctx pos resolved
        | Result.Error msg -> error pos msg
      end

let rec emit_type_test ctx subject ty pos =
  match ty with
  | TUnion ts ->
      if ts = [] then error pos "a union type needs at least one member";
      let rec loop acc = function
        | [] -> acc
        | t :: rest ->
            let d = new_slot ctx in
            emit ctx (IsType (d, subject, typetest_of_type ctx pos t));
            let acc' =
              match acc with
              | None -> d
              | Some a ->
                  let d2 = new_slot ctx in
                  emit ctx (Binary (d2, "or", a, d));
                  d2
            in
            loop (Some acc') rest
      in
      (match loop None ts with Some d -> d | None -> error pos "empty union type")
  | _ ->
      let d = new_slot ctx in
      emit ctx (IsType (d, subject, typetest_of_type ctx pos ty));
      d

(* Free-variable collection for anonymous functions/closures.  Names bound
   inside the function (parameters, let bindings, loop/when/catch patterns and
   nested function parameters) are excluded; top-level functions and constants
   are filtered later against the enclosing lexical environment. *)
let fv_add found name = if not (List.mem name !found) then found := !found @ [ name ]

let rec binding_names = function
  | BName n -> [ n ]
  | BWild -> []
  | BTuple bs -> List.concat_map binding_names bs

let rec scan_expr_names found bound e =
  match e.edesc with
  | ELit (LString frags) ->
      List.iter (function SLit _ -> () | SInterp sub -> scan_expr_names found bound sub) frags
  | ELit _ | EUnit -> ()
  | EVar n -> if not (List.mem n bound) then fv_add found n
  | ESelf -> if not (List.mem "self" bound) then fv_add found "self"
  | EUnary (_, a) | EIs (a, _) | EAs (a, _) -> scan_expr_names found bound a
  | EBinary (_, a, b) | ERange (a, b, _) ->
      scan_expr_names found bound a; scan_expr_names found bound b
  | ECall (callee, args) ->
      scan_expr_names found bound callee;
      List.iter (fun a -> scan_expr_names found bound a.arg_value) args
  | EMethodCall (recv, _, args) ->
      scan_expr_names found bound recv;
      List.iter (fun a -> scan_expr_names found bound a.arg_value) args
  | EMember (recv, _) -> scan_expr_names found bound recv
  | EIndex (target, index) ->
      scan_expr_names found bound target; scan_expr_names found bound index
  | ESlice (target, start, stop) ->
      scan_expr_names found bound target;
      (match start with StartOmitted -> () | StartFrom x -> scan_expr_names found bound x);
      (match stop with StopOmitted -> () | StopUntil x | StopThrough x -> scan_expr_names found bound x)
  | EList xs | ETuple xs -> List.iter (scan_expr_names found bound) xs
  | EMap pairs ->
      List.iter (fun (k, v) -> scan_expr_names found bound k; scan_expr_names found bound v) pairs
  | EAnonFunc fd -> scan_func_names found bound fd
  | EChannelNew _ -> ()
  | EInlineAsm ia ->
      List.iter (fun op -> scan_expr_names found bound op.ao_expr)
        (ia.ia_outputs @ ia.ia_inputs)

and scan_func_names found bound fd =
  let params = List.map (fun p -> if p.pself then "self" else p.pname) fd.fparams in
  let bound' = params @ bound in
  List.iter
    (fun p -> match p.pdefault with Some e -> scan_expr_names found bound' e | None -> ())
    fd.fparams;
  scan_block_names found bound' fd.fbody

and scan_block_names found bound stmts =
  let mutable_b = ref bound in
  List.iter (fun s -> scan_stmt_names found mutable_b s) stmts

and scan_stmt_names found bound_ref s =
  let bound = !bound_ref in
  match s.sdesc with
  | SLet { binding; value; _ } ->
      scan_expr_names found bound value;
      bound_ref := binding_names binding @ bound
  | SAssign { target; value; _ } ->
      scan_expr_names found bound target; scan_expr_names found bound value
  | SIf { cond; then_block; else_block } ->
      scan_expr_names found bound cond;
      scan_block_names found bound then_block;
      (match else_block with Some b -> scan_block_names found bound b | None -> ())
  | SWhile { cond; body } ->
      scan_expr_names found bound cond; scan_block_names found bound body
  | SLoop body -> scan_block_names found bound body
  | SLabeled (_, inner) -> scan_stmt_names found bound_ref inner
  | SFor { bindings; iterable; body } ->
      scan_expr_names found bound iterable;
      scan_block_names found (bindings @ bound) body
  | SWhen { subject; arms } ->
      scan_expr_names found bound subject;
      List.iter
        (fun arm ->
           let names = List.concat_map pattern_names arm.arm_patterns in
           let b' = names @ bound in
           (match arm.arm_guard with Some g -> scan_expr_names found b' g | None -> ());
           scan_block_names found b' arm.arm_body)
        arms
  | SBreak _ | SContinue _ -> ()
  | SReturn None -> ()
  | SReturn (Some e) | SThrow e -> scan_expr_names found bound e
  | STry { body; catches; finally } ->
      scan_block_names found bound body;
      List.iter
        (fun c ->
           let b' = match c.catch_name with Some n -> n :: bound | None -> bound in
           scan_block_names found b' c.catch_body)
        catches;
      (match finally with Some b -> scan_block_names found bound b | None -> ())
  | SConcurrently body -> scan_block_names found bound body
  | SWaitAny clauses ->
      List.iter
        (fun c ->
           scan_expr_names found bound c.wait_expr;
           let names = match c.wait_binding with Some p -> pattern_names p | None -> [] in
           scan_block_names found (names @ bound) c.wait_body)
        clauses
  | SExpr e -> scan_expr_names found bound e

let free_vars_func fd =
  let found = ref [] in
  ignore (scan_func_names found [] fd);
  !found

let rec expr_has_anon e =
  match e.edesc with
  | EAnonFunc _ -> true
  | EChannelNew _ -> false
  | EInlineAsm ia ->
      List.exists (fun op -> expr_has_anon op.ao_expr)
        (ia.ia_outputs @ ia.ia_inputs)
  | ELit (LString frags) ->
      List.exists (function SLit _ -> false | SInterp sub -> expr_has_anon sub) frags
  | ELit _ | EUnit | EVar _ | ESelf -> false
  | EUnary (_, a) | EAs (a, _) | EIs (a, _) -> expr_has_anon a
  | EBinary (_, a, b) | ERange (a, b, _) -> expr_has_anon a || expr_has_anon b
  | ECall (callee, args) ->
      expr_has_anon callee || List.exists (fun a -> expr_has_anon a.arg_value) args
  | EMethodCall (recv, _, args) ->
      expr_has_anon recv || List.exists (fun a -> expr_has_anon a.arg_value) args
  | EMember (recv, _) -> expr_has_anon recv
  | EIndex (a, b) -> expr_has_anon a || expr_has_anon b
  | ESlice (target, start, stop) ->
      expr_has_anon target
      || (match start with StartOmitted -> false | StartFrom x -> expr_has_anon x)
      || (match stop with StopOmitted -> false | StopUntil x | StopThrough x -> expr_has_anon x)
  | EList xs | ETuple xs -> List.exists expr_has_anon xs
  | EMap pairs -> List.exists (fun (k, v) -> expr_has_anon k || expr_has_anon v) pairs

and stmt_has_anon s =
  match s.sdesc with
  | SLet { value; _ } -> expr_has_anon value
  | SAssign { target; value; _ } -> expr_has_anon target || expr_has_anon value
  | SExpr e -> expr_has_anon e
  | SIf { cond; then_block; else_block } ->
      expr_has_anon cond || block_has_anon then_block
      || (match else_block with Some b -> block_has_anon b | None -> false)
  | SWhile { cond; body } -> expr_has_anon cond || block_has_anon body
  | SLoop body -> block_has_anon body
  | SLabeled (_, inner) -> stmt_has_anon inner
  | SFor { iterable; body; _ } -> expr_has_anon iterable || block_has_anon body
  | SWhen { subject; arms } ->
      expr_has_anon subject
      || List.exists
           (fun arm ->
              (match arm.arm_guard with Some g -> expr_has_anon g | None -> false)
              || block_has_anon arm.arm_body)
           arms
  | SBreak _ | SContinue _ -> false
  | SReturn None -> false
  | SReturn (Some e) | SThrow e -> expr_has_anon e
  | STry { body; catches; finally } ->
      block_has_anon body
      || List.exists (fun c -> block_has_anon c.catch_body) catches
      || (match finally with Some b -> block_has_anon b | None -> false)
  | SConcurrently _ -> true
  | SWaitAny clauses ->
      List.exists
        (fun c -> expr_has_anon c.wait_expr || block_has_anon c.wait_body)
        clauses

and block_has_anon stmts = List.exists stmt_has_anon stmts

(* Whether a block directly introduces a `concurrently` statement.  Nested
   anonymous function bodies are lowered as separate functions with their own
   task group, so the scan does not descend into expressions. *)
let rec stmt_has_concurrently s =
  match s.sdesc with
  | SConcurrently _ -> true
  | SLet _ | SAssign _ | SExpr _ | SReturn _ | SThrow _ | SBreak _ | SContinue _ -> false
  | SIf { then_block; else_block; _ } ->
      block_has_concurrently then_block
      || (match else_block with Some b -> block_has_concurrently b | None -> false)
  | SWhile { body; _ } -> block_has_concurrently body
  | SLoop body -> block_has_concurrently body
  | SLabeled (_, inner) -> stmt_has_concurrently inner
  | SFor { body; _ } -> block_has_concurrently body
  | SWhen { arms; _ } ->
      List.exists (fun arm -> block_has_concurrently arm.arm_body) arms
  | STry { body; catches; finally } ->
      block_has_concurrently body
      || List.exists (fun c -> block_has_concurrently c.catch_body) catches
      || (match finally with Some b -> block_has_concurrently b | None -> false)
  | SWaitAny clauses ->
      List.exists (fun c -> block_has_concurrently c.wait_body) clauses

and block_has_concurrently stmts = List.exists stmt_has_concurrently stmts

let rec lower_args_builtin ctx pos name args =
  List.iter
    (fun a ->
       if a.arg_name <> None then
         error a.arg_value.epos (Printf.sprintf "built-in function `%s` takes positional arguments only" name))
    args;
  List.map (fun a -> lower_expr ctx a.arg_value) args

and arity_error pos name expected got =
  error pos
    (Printf.sprintf "`%s` expects %s argument%s, but %d %s given"
       name
       (if expected = 1 then "1" else string_of_int expected)
       (if expected = 1 then "" else "s")
       got (if got = 1 then "was" else "were"))

and lower_builtin ctx pos name args =
  let arity n =
    let got = List.length args in
    if got <> n then arity_error pos name n got
  in
  let lower_and_builtin builtin_name arity_n =
    arity arity_n;
    let slots = lower_args_builtin ctx pos name args in
    let d = new_slot ctx in
    emit ctx (Builtin (d, builtin_name, slots));
    (* Builtins such as `_runtime_thread_join` can propagate a pending
       exception; route it to the enclosing handler like any function call. *)
    emit_check_throw ctx;
    d
  in
  match name with
  | "string" ->
      arity 1;
      let a = lower_expr ctx (List.hd args).arg_value in
      let d = new_slot ctx in
      emit ctx (ToStringValue (d, a));
      d
  | "print" ->
      let slots = lower_args_builtin ctx pos name args in
      let d = new_slot ctx in
      emit ctx (Builtin (d, "print", slots));
      d
  | "write_string" -> lower_and_builtin "write_string" 1
  | "clock_seconds" -> lower_and_builtin "clock_seconds" 0
  | "format_fixed" -> lower_and_builtin "format_fixed" 2
  | "sqrt" -> lower_and_builtin "sqrt" 1
  | "new_string_builder" | "StringBuilder" -> lower_and_builtin "new_string_builder" 0
  | "argument_integer" -> lower_and_builtin "argument_integer" 2
  | "argument_string" -> lower_and_builtin "argument_string" 2
  | "read_stdin_all" -> lower_and_builtin "read_stdin_all" 0
  | "abs" -> lower_and_builtin "abs" 1
  | "parse_integer" -> lower_and_builtin "parse_integer" 1
  | "length" -> lower_and_builtin "length" 1
  | "exit_program" -> lower_and_builtin "exit_program" 1
  | (("_runtime_fail" | "_runtime_parse_float" | "_runtime_math_floor"
      | "_runtime_math_ceil" | "_runtime_math_round" | "_runtime_math_trunc"
      | "_runtime_math_exp" | "_runtime_math_log" | "_runtime_math_log10"
      | "_runtime_math_sin" | "_runtime_math_cos" | "_runtime_math_tan"
      | "_runtime_math_asin" | "_runtime_math_acos" | "_runtime_math_atan"
      | "_runtime_math_is_nan" | "_runtime_math_is_finite"
      | "_runtime_math_is_infinite" | "_runtime_math_wrapping_negate"
      | "_runtime_bytes_new" | "_runtime_bytes_from_string"
      | "_runtime_bytes_to_string" | "_runtime_bytes_length"
      | "_runtime_bytes_copy" | "_runtime_bytes_clear") as bname) ->
      lower_and_builtin bname 1
  | (("_runtime_math_pow" | "_runtime_math_atan2" | "_runtime_math_hypot"
      | "_runtime_math_wrapping_add" | "_runtime_math_wrapping_sub"
      | "_runtime_math_wrapping_mul" | "_runtime_format_scientific"
      | "_runtime_format_fixed" | "_runtime_bytes_get"
      | "_runtime_bytes_append_byte" | "_runtime_bytes_append_bytes"
      | "_runtime_bytes_append_string") as bname) ->
      lower_and_builtin bname 2
  | (("_runtime_bytes_set" | "_runtime_bytes_slice") as bname) ->
      lower_and_builtin bname 3
  | name when List.mem_assoc name runtime_builtin_arities ->
      lower_and_builtin name (List.assoc name runtime_builtin_arities)
  | name when native_intrinsic_lookup name <> None ->
      let (_, arity_n, _) = match native_intrinsic_lookup name with Some x -> x | None -> assert false in
      lower_and_builtin name arity_n
  | _ -> error pos (Printf.sprintf "unknown built-in function `%s`" name)

and resolve_call_args ctx pos what ?(scope_prefix = []) params args =
  (* params: (name, type, default expr option) list.  Arguments are evaluated
     in source order; defaults are evaluated in the callee's declaration scope
     with preceding parameters (and any supplied self) in scope. *)
  let param_arr = Array.of_list params in
  let n = Array.length param_arr in
  let slots = Array.make n None in
  let next_pos = ref 0 in
  let saw_named = ref false in
  let find_param name =
    let rec loop i =
      if i >= n then None
      else if (let (pname, _, _) = param_arr.(i) in pname) = name then Some i
      else loop (i + 1)
    in
    loop 0
  in
  let check_arg idx slot arg_pos =
    let (pname, ptype, _) = param_arr.(idx) in
    check_slot_expected ctx arg_pos
      ~what:(Printf.sprintf "argument `%s` of %s" pname what)
      ~expected:ptype slot
  in
  List.iter
    (fun arg ->
       let idx =
         match arg.arg_name with
         | None ->
             if !saw_named then
               error arg.arg_value.epos "positional arguments must come before named arguments";
             if !next_pos >= n then
               error arg.arg_value.epos (Printf.sprintf "too many arguments for %s" what);
             let i = !next_pos in incr next_pos; i
         | Some pname ->
             saw_named := true;
             (match find_param pname with
              | Some i -> i
              | None ->
                  error arg.arg_value.epos
                    (Printf.sprintf "%s has no parameter named `%s`" what pname))
       in
       if slots.(idx) <> None then
         error arg.arg_value.epos
           (Printf.sprintf "the argument for `%s` of %s is given more than once"
              (let (pname, _, _) = param_arr.(idx) in pname) what);
       let slot = lower_expr ctx arg.arg_value in
       check_arg idx slot arg.arg_value.epos;
       slots.(idx) <- Some slot)
    args;
  for i = 0 to n - 1 do
    match slots.(i) with
    | Some _ -> ()
    | None ->
        let (pname, ptype, default_opt) = param_arr.(i) in
        (match default_opt with
         | Some default_expr ->
             let preceding =
               List.init i (fun j ->
                   match slots.(j) with
                   | Some sj ->
                       let (pjname, _, _) = param_arr.(j) in
                       (pjname, sj)
                   | None -> assert false)
             in
             let saved_env = !(ctx.env) in
             ctx.env :=
               [ ref
                   (List.map
                      (fun (n, slot) ->
                         (n, { b_slot = slot; b_mutable = false; b_boxed = false }))
                      (scope_prefix @ preceding)) ];
             let slot =
               try lower_expr ctx default_expr
               with e -> ctx.env := saved_env; raise e
             in
             ctx.env := saved_env;
             check_slot_expected ctx default_expr.epos
               ~what:(Printf.sprintf "default for argument `%s` of %s" pname what)
               ~expected:ptype slot;
             slots.(i) <- Some slot
         | None ->
             error pos
               (Printf.sprintf "missing argument `%s` for %s" pname what))
  done;
  Array.to_list (Array.map (function Some s -> s | None -> assert false) slots)

and lower_string_frags ctx pos frags =
  let parts =
    List.map
      (fun f ->
         match f with
         | SLit s ->
             let d = new_slot ctx in
             emit ctx (ConstString (d, s));
             d
         | SInterp e ->
             let s = lower_expr ctx e in
             let d = new_slot ctx in
             emit ctx (ToStringValue (d, s));
             d)
      frags
  in
  match parts with
  | [] ->
      let d = new_slot ctx in
      emit ctx (ConstString (d, ""));
      d
  | first :: rest ->
      List.fold_left
        (fun acc p ->
           let d = new_slot ctx in
           emit ctx (ConcatString (d, acc, p));
           d)
        first rest

and lower_expr ctx e =
  match e.edesc with
  | ELit (LInt n) ->
      let d = new_slot ctx in emit ctx (ConstInt (d, n)); d
  | ELit (LFloat f) ->
      let d = new_slot ctx in emit ctx (ConstFloatBits (d, Int64.bits_of_float f)); d
  | ELit (LBool b) ->
      let d = new_slot ctx in emit ctx (ConstBool (d, b)); d
  | ELit (LChar c) ->
      let d = new_slot ctx in emit ctx (ConstChar (d, c)); d
  | ELit (LRawString s) ->
      let d = new_slot ctx in emit ctx (ConstString (d, s)); d
  | ELit (LString frags) -> lower_string_frags ctx e.epos frags
  | ELit LNone ->
      let d = new_slot ctx in emit ctx (ConstNone d); d
  | EUnit ->
      let d = new_slot ctx in emit ctx (ConstUnit d); d
  | EVar name ->
      (match lookup ctx name with
       | Some b ->
           if b.b_boxed then begin
             let d = new_slot ctx in
             emit ctx (BoxGet (d, b.b_slot));
             d
           end else b.b_slot
       | None ->
           if Hashtbl.mem ctx.info.constants name then begin
             let d = new_slot ctx in
             emit ctx (GetGlobal (d, name));
             d
           end else if Hashtbl.mem ctx.info.funcs name then
             lower_function_ref ctx e.epos name (Hashtbl.find ctx.info.funcs name)
           else
             error e.epos (Printf.sprintf "unknown name `%s`" name))
  | ESelf ->
      (match lookup ctx "self" with
       | Some b ->
           if b.b_boxed then begin
             let d = new_slot ctx in
             emit ctx (BoxGet (d, b.b_slot));
             d
           end else b.b_slot
       | None -> error e.epos "`self` can only be used inside a method")
  | EUnary (op, a) ->
      let sa = lower_expr ctx a in
      let d = new_slot ctx in
      emit ctx (Unary (d, op, sa));
      d
  | EBinary (("and" | "or") as op, a, b) ->
      let d = new_slot ctx in
      let end_lbl = fresh_label ctx in
      emit ctx (ConstBool (d, op = "or"));
      let sa = lower_expr ctx a in
      if op = "and" then emit ctx (JumpIfFalse (sa, end_lbl))
      else emit ctx (JumpIfTrue (sa, end_lbl));
      let sb = lower_expr ctx b in
      emit ctx (Move (d, sb));
      emit ctx (Label end_lbl);
      d
  | EBinary (op, a, b) ->
      let sa = lower_expr ctx a in
      let sb = lower_expr ctx b in
      let d = new_slot ctx in
      emit ctx (Binary (d, op, sa, sb));
      d
  | ERange (a, b, inclusive) ->
      let sa = lower_expr ctx a in
      let sb = lower_expr ctx b in
      let d = new_slot ctx in
      emit ctx (MakeRange (d, sa, sb, inclusive));
      d
  | EIs (a, ty) ->
      let sa = lower_expr ctx a in
      emit_type_test ctx sa ty e.epos
  | EAs (a, ty) ->
      let sa = lower_expr ctx a in
      let tt =
        match ty with
        | TUnion _ -> error e.epos "`as` needs a single target type, not a union"
        | _ -> typetest_of_type ctx e.epos ty
      in
      let d = new_slot ctx in
      emit ctx (AsType (d, sa, tt));
      d
  | ECall (callee, args) ->
      (match callee.edesc with
       | EVar name ->
           if Hashtbl.mem ctx.info.funcs name then begin
             let fd = Hashtbl.find ctx.info.funcs name in
             let params =
               List.map (fun p -> (p.pname, p.ptype, p.pdefault)) fd.fparams
             in
             let slots = resolve_call_args ctx e.epos ("function `" ^ name ^ "`") params args in
             check_where_constraints ctx e.epos ~what:("function `" ^ name ^ "`")
               ~type_params:fd.ftype_params ~where_list:fd.fwhere ~params slots;
             let d = new_slot ctx in
             emit ctx (Call (d, name, slots));
             emit_check_throw ctx;
             d
           end else if Hashtbl.mem ctx.info.records name then begin
             let re = Hashtbl.find ctx.info.records name in
             let params = List.map (fun f -> (f.fld_name, f.fld_type, None)) re.re_fields in
             let slots = resolve_call_args ctx e.epos ("record `" ^ name ^ "`") params args in
             check_where_constraints ctx e.epos ~what:("record `" ^ name ^ "`")
               ~type_params:re.re_type_params ~where_list:re.re_where ~params slots;
             let d = new_slot ctx in
             emit ctx (RecordNew (d, re.re_id, slots));
             d
           end else if name = "Channel" then begin
             if args <> [] then
               error e.epos "Channel creation takes no arguments; write `Channel<type>()` or `Channel()`";
             let d = new_slot ctx in
             emit ctx (ChannelNew d);
             set_slot_type ctx d (TChannel (TInfer, None));
             d
           end else if List.mem name builtin_names then
             lower_builtin ctx e.epos name args
           else if Hashtbl.mem ctx.info.choices name then
             error e.epos
               (Printf.sprintf "`%s` is a choice type; construct a variant with `%s.variant(...)`" name name)
           else if lookup ctx name <> None || Hashtbl.mem ctx.info.constants name then begin
             let fn_slot = lower_expr ctx callee in
             lower_closure_call ctx e.epos fn_slot args
           end else
             error e.epos (Printf.sprintf "unknown function or type `%s`" name)
       | _ ->
           let fn_slot = lower_expr ctx callee in
           lower_closure_call ctx e.epos fn_slot args)
  | EMethodCall (recv, name, args) ->
      let recv_var =
        match recv.edesc with EVar n -> Some n | _ -> None
      in
      let module_qualified_choice_recv =
        match recv.edesc with
        | EMember ({ edesc = EVar mn; _ }, cname)
          when Hashtbl.mem ctx.imports mn && lookup ctx mn = None ->
            let m = Hashtbl.find ctx.imports mn in
            let sym = resolve_module_type_symbol ctx.info m cname in
            (match Hashtbl.find_opt ctx.info.choices sym with
             | Some ce -> Some (m, ce)
             | None -> None)
        | _ -> None
      in
      (match module_qualified_choice_recv with
       | Some (m, ce) ->
           check_ctx_type_symbol_visible ctx m ce.ce_name e.epos;
           (match Hashtbl.find_opt ce.ce_variants name with
            | None ->
                error e.epos
                  (Printf.sprintf "choice `%s` has no variant named `%s`"
                     ce.ce_name name)
            | Some cv ->
                let params = List.map (fun f -> (f.fld_name, f.fld_type, None)) cv.cv_fields in
                let slots =
                  resolve_call_args ctx e.epos
                    (Printf.sprintf "variant `%s.%s`" ce.ce_name name) params args
                in
                check_where_constraints ctx e.epos
                  ~what:(Printf.sprintf "variant `%s.%s`" ce.ce_name name)
                  ~type_params:ce.ce_type_params ~where_list:ce.ce_where ~params slots;
                let d = new_slot ctx in
                emit ctx (ChoiceNew (d, ce.ce_id, cv.cv_id, slots));
                d)
       | None ->
           (match recv_var with
            | Some tname when Hashtbl.mem ctx.info.choices tname ->
           let ce = Hashtbl.find ctx.info.choices tname in
           (match Hashtbl.find_opt ce.ce_variants name with
            | None ->
                error e.epos
                  (Printf.sprintf "choice `%s` has no variant named `%s`" tname name)
            | Some cv ->
                let params = List.map (fun f -> (f.fld_name, f.fld_type, None)) cv.cv_fields in
                let slots =
                  resolve_call_args ctx e.epos
                    (Printf.sprintf "variant `%s.%s`" tname name) params args
                in
                check_where_constraints ctx e.epos
                  ~what:(Printf.sprintf "variant `%s.%s`" tname name)
                  ~type_params:ce.ce_type_params ~where_list:ce.ce_where ~params slots;
                let d = new_slot ctx in
                emit ctx (ChoiceNew (d, ce.ce_id, cv.cv_id, slots));
                d)
       | Some mname when Hashtbl.mem ctx.imports mname && lookup ctx mname = None ->
           let module_name = Hashtbl.find ctx.imports mname in
           (match find_module_function ctx.info module_name name with
            | Some fname ->
                check_ctx_symbol_visible ctx module_name fname e.epos;
                let fd = Hashtbl.find ctx.info.funcs fname in
                let params = List.map (fun p -> (p.pname, p.ptype, p.pdefault)) fd.fparams in
                let slots = resolve_call_args ctx e.epos ("function `" ^ fname ^ "`") params args in
                check_where_constraints ctx e.epos ~what:("function `" ^ fname ^ "`")
                  ~type_params:fd.ftype_params ~where_list:fd.fwhere ~params slots;
                let d = new_slot ctx in
                emit ctx (Call (d, fname, slots));
                emit_check_throw ctx;
                d
            | None ->
                (* Module-qualified record constructor `module.Record(...)`. *)
                let rec_sym = resolve_module_type_symbol ctx.info module_name name in
                (match Hashtbl.find_opt ctx.info.records rec_sym with
                 | Some re ->
                     check_ctx_type_symbol_visible ctx module_name rec_sym e.epos;
                     let params = List.map (fun f -> (f.fld_name, f.fld_type, None)) re.re_fields in
                     let slots = resolve_call_args ctx e.epos ("record `" ^ name ^ "`") params args in
                     check_where_constraints ctx e.epos ~what:("record `" ^ name ^ "`")
                       ~type_params:re.re_type_params ~where_list:re.re_where ~params slots;
                     let d = new_slot ctx in
                     emit ctx (RecordNew (d, re.re_id, slots));
                     d
                 | None ->
                     error e.epos
                       (Printf.sprintf "module `%s` has no function named `%s`"
                          module_name name)))
       | _ ->
           let recv_slot = lower_expr ctx recv in
           let channel_dispatch =
             match channel_type_of_slot ctx recv_slot, name, args with
             | Some (TChannel (elem, dir)), "send", [ arg ] ->
                 (match dir with
                  | Some "receive" ->
                      error e.epos "cannot send on a receive-only `Channel<receive: T>`"
                  | _ -> ());
                 if arg.arg_name <> None then
                   error arg.arg_value.epos "channel `.send(value)` takes a positional argument";
                 let v = lower_expr ctx arg.arg_value in
                 if elem <> TInfer then
                   (match slot_type ctx v with
                    | Some actual ->
                        check_basic_types e.epos ~what:"channel send" ~expected:elem ~actual
                    | None -> ());
                 emit ctx (ChannelSend (recv_slot, v));
                 let d = new_slot ctx in
                 emit ctx (ConstUnit d);
                 Some d
             | Some (TChannel _), "send", _ ->
                 error e.epos "channel `.send(value)` expects exactly one value argument"
             | Some (TChannel (elem, dir)), "receive", [] ->
                 (match dir with
                  | Some "send" ->
                      error e.epos "cannot receive from a send-only `Channel<send: T>`"
                  | _ -> ());
                 let d = new_slot ctx in
                 emit ctx (ChannelReceive (d, recv_slot));
                 if elem <> TInfer then set_slot_type ctx d elem;
                 Some d
             | Some (TChannel _), "receive", _ ->
                 error e.epos "channel `.receive()` takes no arguments"
             | _ -> None
           in
           (match channel_dispatch with
            | Some d -> d
            | None ->
           let check_recv_mutable () =
             match root_of_expr recv with
             | Some (`Var n) ->
                 (match lookup ctx n with
                  | Some b when not b.b_mutable ->
                      error e.epos
                        (Printf.sprintf "method `%s` changes its receiver, but `%s` is not declared with `let mutable`" name n)
                  | _ -> ())
             | Some `Self ->
                 (match lookup ctx "self" with
                  | Some b when not b.b_mutable ->
                      error e.epos "method changes `self`, but this method is not declared with `mutable self`"
                  | _ -> ())
             | None -> ()
           in
           if List.mem name mutating_methods then check_recv_mutable ();
           let record_recv =
             match slot_type ctx recv_slot with
             | Some ty -> resolve_record_ty ctx.info [] ty
             | None -> None
           in
           let method_dispatch =
             match record_recv with
             | Some re ->
                 (match Hashtbl.find_opt re.re_methods name with
                  | Some mfd ->
                      let has_self = List.exists (fun p -> p.pself) mfd.fparams in
                      let mutable_self =
                        List.exists (fun p -> p.pself && p.pmutable) mfd.fparams
                      in
                      if mutable_self then check_recv_mutable ();
                      let non_self_params =
                        List.filter (fun p -> not p.pself) mfd.fparams
                      in
                      let params =
                        List.map (fun p -> (p.pname, p.ptype, p.pdefault)) non_self_params
                      in
                      let scope_prefix = if has_self then [ ("self", recv_slot) ] else [] in
                      let resolved =
                        resolve_call_args ctx e.epos
                          (Printf.sprintf "method `%s` of record `%s`" name re.re_name)
                          ~scope_prefix params args
                      in
                      check_where_constraints ctx e.epos
                        ~what:(Printf.sprintf "method `%s` of record `%s`" name re.re_name)
                        ~type_params:(mfd.ftype_params @ re.re_type_params)
                        ~where_list:(mfd.fwhere @ re.re_where) ~params resolved;
                      let resolved_ref = ref resolved in
                      let full_slots =
                        List.map
                          (fun p ->
                             if p.pself then recv_slot
                             else
                               match !resolved_ref with
                               | s :: rest -> resolved_ref := rest; s
                               | [] -> error e.epos "internal: missing method argument slot")
                          mfd.fparams
                      in
                      let d = new_slot ctx in
                      emit ctx (Call (d, mfd.fname, full_slots));
                      emit_check_throw ctx;
                      Some d
                  | None -> None)
             | None -> None
           in
           (match method_dispatch with
            | Some d -> d
            | None ->
                let slots = lower_args_builtin ctx e.epos ("." ^ name) args in
                let d = new_slot ctx in
                (match slot_type ctx recv_slot, name, slots with
                 | Some (TList _ | TArray _), "length", [] ->
                     emit ctx (TypedListLength (d, recv_slot))
                 | Some (TNamed ("$builder", [])), "clear", [] ->
                     emit ctx (TypedBuilderClear (d, recv_slot))
                 | Some (TNamed ("$builder", [])), "append_char", [ v ] ->
                     emit ctx (TypedBuilderAppendChar (d, recv_slot, v))
                 | Some (TNamed ("$builder", [])), "to_string", [] ->
                     emit ctx (TypedBuilderToString (d, recv_slot))
                 | _ -> emit ctx (MethodCall (d, recv_slot, name, slots)));
                d))))
  | EMember (recv, name) ->
      let qualified_choice =
        match recv.edesc with
        | EMember ({ edesc = EVar mn; _ }, cname)
          when Hashtbl.mem ctx.imports mn && lookup ctx mn = None ->
            let m = Hashtbl.find ctx.imports mn in
            let sym = resolve_module_type_symbol ctx.info m cname in
            (match Hashtbl.find_opt ctx.info.choices sym with
             | Some ce -> Some (m, ce)
             | None -> None)
        | _ -> None
      in
      (match qualified_choice with
       | Some (m, ce) ->
           check_ctx_type_symbol_visible ctx m ce.ce_name e.epos;
           (match Hashtbl.find_opt ce.ce_variants name with
            | None ->
                error e.epos
                  (Printf.sprintf "choice `%s` has no variant named `%s`"
                     ce.ce_name name)
            | Some cv ->
                if cv.cv_fields <> [] then
                  error e.epos
                    (Printf.sprintf
                       "variant `%s.%s` needs %d field%s; construct it with `%s.%s(...)`"
                       ce.ce_name name (List.length cv.cv_fields)
                       (if List.length cv.cv_fields = 1 then "" else "s")
                       ce.ce_name name);
                let d = new_slot ctx in
                emit ctx (ChoiceNew (d, ce.ce_id, cv.cv_id, []));
                d)
       | None ->
      let recv_var =
        match recv.edesc with EVar n -> Some n | _ -> None
      in
      (match recv_var with
       | Some tname when Hashtbl.mem ctx.info.choices tname ->
           let ce = Hashtbl.find ctx.info.choices tname in
           (match Hashtbl.find_opt ce.ce_variants name with
            | None ->
                error e.epos
                  (Printf.sprintf "choice `%s` has no variant named `%s`" tname name)
            | Some cv ->
                if cv.cv_fields <> [] then
                  error e.epos
                    (Printf.sprintf "variant `%s.%s` needs %d field%s; construct it with `%s.%s(...)`"
                       tname name (List.length cv.cv_fields)
                       (if List.length cv.cv_fields = 1 then "" else "s") tname name);
                let d = new_slot ctx in
                emit ctx (ChoiceNew (d, ce.ce_id, cv.cv_id, []));
                d)
       | Some mname
         when (Hashtbl.mem ctx.imports mname
               && lookup ctx mname = None
               && Hashtbl.mem ctx.info.constants
                    (String.uppercase_ascii (Hashtbl.find ctx.imports mname) ^ "_" ^ name)) ->
           let module_name = Hashtbl.find ctx.imports mname in
           let cname = String.uppercase_ascii module_name ^ "_" ^ name in
           check_ctx_symbol_visible ctx module_name cname e.epos;
           let d = new_slot ctx in
           emit ctx (GetGlobal (d, cname));
           d
       | Some mname when Hashtbl.mem ctx.imports mname && lookup ctx mname = None ->
           let module_name = Hashtbl.find ctx.imports mname in
           (* Qualified choice unit variant `module.Choice.variant` is parsed
              as nested EMember nodes.  Other qualified accesses resolve
              module constants. *)
           (match recv.edesc with
            | EMember ({ edesc = EVar _; _ }, choice_name) ->
                let sym = resolve_module_type_symbol ctx.info module_name choice_name in
                (match Hashtbl.find_opt ctx.info.choices sym with
                 | Some ce ->
                     check_ctx_type_symbol_visible ctx module_name sym e.epos;
                     (match Hashtbl.find_opt ce.ce_variants name with
                      | Some cv when cv.cv_fields = [] ->
                          let d = new_slot ctx in
                          emit ctx (ChoiceNew (d, ce.ce_id, cv.cv_id, []));
                          d
                      | _ ->
                          error e.epos
                            (Printf.sprintf
                               "module `%s` has no symbol named `%s.%s`"
                               module_name choice_name name))
                 | None ->
                     (match find_module_constant ctx.info module_name name with
                      | Some cname ->
                          check_ctx_symbol_visible ctx module_name cname e.epos;
                          let d = new_slot ctx in
                          emit ctx (GetGlobal (d, cname));
                          d
                      | None ->
                          error e.epos
                            (Printf.sprintf
                               "module `%s` has no constant named `%s`"
                               module_name name)))
            | _ ->
                (match find_module_constant ctx.info module_name name with
                 | Some cname ->
                     check_ctx_symbol_visible ctx module_name cname e.epos;
                     let d = new_slot ctx in
                     emit ctx (GetGlobal (d, cname));
                     d
                 | None ->
                     error e.epos
                       (Printf.sprintf "module `%s` has no constant named `%s`"
                          module_name name)))
       | _ ->
           let s = lower_expr ctx recv in
           let d = new_slot ctx in
           (match slot_type ctx s with
            | Some ty ->
                (match record_field_info ctx.info ty name with
                 | Some (tid, idx, _) ->
                     emit ctx (TypedFieldGet (d, s, name, tid, idx))
                 | None -> emit ctx (MemberGet (d, s, name)))
            | None -> emit ctx (MemberGet (d, s, name)));
           d))
  | EIndex (target, index) ->
      let st = lower_expr ctx target in
      let si = lower_expr ctx index in
      let d = new_slot ctx in
      emit_index_get ctx d st si;
      d
  | ESlice (target, start, stop) ->
      let st = lower_expr ctx target in
      let sstart =
        match start with
        | StartOmitted -> StartNone
        | StartFrom e -> StartSlot (lower_expr ctx e)
      in
      let sstop =
        match stop with
        | StopOmitted -> StopNone
        | StopUntil e -> StopUntil (lower_expr ctx e)
        | StopThrough e -> StopThrough (lower_expr ctx e)
      in
      let d = new_slot ctx in
      emit ctx (SliceGet (d, st, sstart, sstop));
      d
  | EList elems ->
      let slots = List.map (fun x -> lower_expr ctx x) elems in
      let d = new_slot ctx in
      emit ctx (MakeList (d, slots));
      d
  | EMap entries ->
      let slots =
        List.map
          (fun (k, v) ->
             let ks = lower_expr ctx k in
             let vs = lower_expr ctx v in
             (ks, vs))
          entries
      in
      let d = new_slot ctx in
      emit ctx (MakeMap (d, slots));
      d
  | ETuple elems ->
      let slots = List.map (fun x -> lower_expr ctx x) elems in
      let d = new_slot ctx in
      emit ctx (MakeTuple (d, slots));
      d
  | EInlineAsm ia -> lower_inline_asm ctx e.epos ia
  | EAnonFunc fd ->
      lower_anon_func ctx e.epos fd
  | EChannelNew (elem, dir) ->
      let d = new_slot ctx in
      emit ctx (ChannelNew d);
      set_slot_type ctx d (TChannel (elem, dir));
      d

and lower_closure_call ctx pos fn_slot args =
  let saw_named = ref false in
  let arg_slots =
    List.map
      (fun a ->
         match a.arg_name with
         | None ->
             if !saw_named then
               error a.arg_value.epos "positional arguments must come before named arguments";
             (None, lower_expr ctx a.arg_value)
         | Some n ->
             saw_named := true;
             (Some n, lower_expr ctx a.arg_value))
      args
  in
  let d = new_slot ctx in
  emit ctx (CallClosure (d, fn_slot, arg_slots));
  emit_check_throw ctx;
  d

and lower_inline_asm ctx pos (ia : inline_asm) =
  if ia.ia_naked && not ctx.in_naked then
    error ia.ia_pos "`naked_asm` can only be used inside a `naked function`";
  if (ia.ia_outputs <> [] || ia.ia_inputs <> [] || ia.ia_clobbers <> []) && ctx.in_naked then
    error ia.ia_pos "asm in a naked function cannot have operands or clobbers";
  let outs =
    List.map
      (fun op ->
         let c = String.trim op.ao_constraint in
         if c = "" then error op.ao_pos "an asm output constraint cannot be empty";
         if c.[0] <> '=' && c.[0] <> '+' then
           error op.ao_pos "an asm output constraint must start with `=` or `+`";
         let name =
           match op.ao_expr.edesc with
           | EVar n -> n
           | _ -> error op.ao_pos "an inline asm output must be a mutable variable"
         in
         match lookup ctx name with
         | Some b ->
             if not b.b_mutable then
               error op.ao_pos
                 (Printf.sprintf "inline asm output `%s` must be declared with `let mutable`" name);
             if b.b_boxed then
               error op.ao_pos
                 "inline asm output cannot target a captured mutable variable";
             (c, b.b_slot)
         | None -> error op.ao_pos (Printf.sprintf "unknown inline asm output variable `%s`" name))
      ia.ia_outputs
  in
  let ins =
    List.map
      (fun op ->
         let c = String.trim op.ao_constraint in
         if c = "" then error op.ao_pos "an asm input constraint cannot be empty";
         let slot = lower_expr ctx op.ao_expr in
         (match slot_type ctx slot with
          | Some (TBasic ("integer" | "float" | "boolean" | "character")) | None -> ()
          | Some _ ->
              error op.ao_pos
                "an inline asm operand must be an integer, float, boolean, or character");
         (c, slot))
      ia.ia_inputs
  in
  let clobbers =
    List.map
      (fun c ->
         let t = String.trim c in
         if t = "" then error ia.ia_pos "an asm clobber cannot be empty";
         t)
      ia.ia_clobbers
  in
  let d = new_slot ctx in
  set_slot_type ctx d (TBasic "unit");
  emit ctx (InlineAsm (d, ia.ia_template, outs, ins, clobbers));
  d

and lower_anon_func ctx pos fd =
  if List.exists (fun p -> p.pself) fd.fparams then
    error pos "an anonymous function cannot declare `self`; declare it as a method on a record instead";
  if List.exists (fun p -> p.pdefault <> None) fd.fparams then
    error pos "anonymous functions with default parameter values are not supported yet; pass every argument explicitly";
  let free = free_vars_func fd in
  let captured =
    List.filter_map
      (fun name ->
         match lookup ctx name with
         | Some b -> Some (name, b)
         | None -> None)
      free
  in
  let hidden_params =
    List.map
      (fun (name, b) ->
         let ptype =
           if b.b_boxed then TInfer
           else match slot_type ctx b.b_slot with Some t -> t | None -> TInfer
         in
         { pname = name; ptype; pdefault = None; pmutable = b.b_mutable;
           pself = false; ppos = pos })
      captured
  in
  let capture_boxed = List.map (fun (_, b) -> b.b_boxed) captured in
  let capture_slots =
    List.map
      (fun (name, b) ->
         if b.b_boxed then b.b_slot
         else lower_expr ctx { edesc = EVar name; epos = pos })
      captured
  in
  let n = ctx.info.lambda_counter in
  ctx.info.lambda_counter <- n + 1;
  let lname = Printf.sprintf "$anon_%d" n in
  let lifted = { fd with fname = lname; fparams = hidden_params @ fd.fparams;
                        fmodule = ctx.module_name } in
  ctx.info.extra_functions <-
    ctx.info.extra_functions @ [ (lifted, List.length hidden_params, capture_boxed) ];
  let d = new_slot ctx in
  emit ctx (MakeClosure (d, lname, capture_slots));
  let ret = match fd.fret with Some t -> t | None -> TBasic "unit" in
  let ty = TFunc (List.map (fun p -> p.ptype) fd.fparams, ret) in
  set_slot_type ctx d ty;
  Hashtbl.replace ctx.slot_declared d ty;
  d

and lower_function_ref ctx pos name fd =
  if List.exists (fun p -> p.pdefault <> None) fd.fparams then
    error pos (Printf.sprintf "function `%s` has default parameters and cannot be used as a function value yet" name);
  if String.contains name '#' then
    error pos "record methods cannot be used as first-class function values yet";
  let d = new_slot ctx in
  emit ctx (MakeClosure (d, name, []));
  let ret = match fd.fret with Some t -> t | None -> TBasic "unit" in
  let ty = TFunc (List.map (fun p -> p.ptype) fd.fparams, ret) in
  set_slot_type ctx d ty;
  Hashtbl.replace ctx.slot_declared d ty;
  d

and bind_binding ctx pos mutable_ ?(ann = None) binding value_slot =
  match binding with
  | BName n ->
      let boxed = mutable_ && ctx.box_mutable_locals in
      let slot = declare_new ctx pos n mutable_ ~boxed () in
      (match ann with
       | Some t when t <> TInfer ->
           let t =
             normalize_qualified_type ctx.info ctx.imports ~self:ctx.module_name pos t
           in
           check_slot_expected ctx pos
             ~what:(Printf.sprintf "binding `%s`" n) ~expected:t value_slot;
           if boxed then emit ctx (BoxNew (slot, value_slot))
           else begin
             emit ctx (Move (slot, value_slot));
             Hashtbl.replace ctx.slot_types slot t;
             Hashtbl.replace ctx.slot_declared slot t
           end
       | _ ->
           if boxed then emit ctx (BoxNew (slot, value_slot))
           else emit ctx (Move (slot, value_slot)))
  | BWild -> ()
  | BTuple items ->
      List.iteri
        (fun i b ->
           let t = new_slot ctx in
           emit ctx (TupleGet (t, value_slot, i));
           bind_binding ctx pos mutable_ b t)
        items

and lower_block ctx stmts =
  push_scope ctx;
  List.iter (lower_stmt ctx) stmts;
  pop_scope ctx

and find_loop ctx pos label =
  match label with
  | None ->
      (match ctx.loops with
       | l :: _ -> l
       | [] -> error pos "`break`/`continue` can only be used inside a loop")
  | Some name ->
      (match List.find_opt (fun l -> l.l_label = Some name) ctx.loops with
       | Some l -> l
       | None -> error pos (Printf.sprintf "no enclosing loop is labeled `%s`" name))

and lower_while ctx ~label pos cond body =
  let cond_lbl = fresh_label ctx and end_lbl = fresh_label ctx in
  let lc = { l_label = label; l_break = end_lbl; l_continue = cond_lbl; l_id = end_lbl } in
  ctx.loops <- lc :: ctx.loops;
  emit ctx (Label cond_lbl);
  let cs = lower_expr ctx cond in
  emit ctx (JumpIfFalse (cs, end_lbl));
  lower_block ctx body;
  emit ctx (Jump cond_lbl);
  emit ctx (Label end_lbl);
  ctx.loops <- List.tl ctx.loops;
  ignore pos

and lower_loop_stmt ctx ~label body =
  let start_lbl = fresh_label ctx and end_lbl = fresh_label ctx in
  let lc = { l_label = label; l_break = end_lbl; l_continue = start_lbl; l_id = end_lbl } in
  ctx.loops <- lc :: ctx.loops;
  emit ctx (Label start_lbl);
  lower_block ctx body;
  emit ctx (Jump start_lbl);
  emit ctx (Label end_lbl);
  ctx.loops <- List.tl ctx.loops

and declare_loop_binding ctx pos name slot =
  if name <> "_" then declare_slot ctx pos name slot false ()

and lower_for ctx ~label pos bindings iterable body =
  match iterable.edesc with
  | ERange (start_e, stop_e, inclusive) ->
      let sstart = lower_expr ctx start_e in
      let sstop = lower_expr ctx stop_e in
      let value_slot = new_slot ctx in
      emit ctx (Move (value_slot, sstart));
      let count_slot_opt =
        match bindings with
        | [ _; _ ] ->
            let c = new_slot ctx in
            emit ctx (ConstInt (c, 0L));
            Some c
        | _ -> None
      in
      let cond_lbl = fresh_label ctx and incr_lbl = fresh_label ctx and end_lbl = fresh_label ctx in
      let lc = { l_label = label; l_break = end_lbl; l_continue = incr_lbl; l_id = end_lbl } in
      ctx.loops <- lc :: ctx.loops;
      emit ctx (Label cond_lbl);
      let cmp = new_slot ctx in
      emit ctx (Binary (cmp, (if inclusive then "<=" else "<"), value_slot, sstop));
      emit ctx (JumpIfFalse (cmp, end_lbl));
      push_scope ctx;
      (match bindings with
       | [ n ] -> declare_loop_binding ctx pos n value_slot
       | [ n1; n2 ] ->
           declare_loop_binding ctx pos n1 (Option.get count_slot_opt);
           declare_loop_binding ctx pos n2 value_slot
       | _ -> error pos "a `for` loop has one or two binding names");
      lower_block ctx body;
      pop_scope ctx;
      emit ctx (Label incr_lbl);
      if inclusive then begin
        let eq = new_slot ctx in
        emit ctx (Binary (eq, "==", value_slot, sstop));
        emit ctx (JumpIfTrue (eq, end_lbl))
      end;
      let one = emit_const_int ctx 1L in
      let t = new_slot ctx in
      emit ctx (Binary (t, "+", value_slot, one));
      emit ctx (Move (value_slot, t));
      (match count_slot_opt with
       | Some cs ->
           let one2 = emit_const_int ctx 1L in
           let t2 = new_slot ctx in
           emit ctx (Binary (t2, "+", cs, one2));
           emit ctx (Move (cs, t2))
       | None -> ());
      emit ctx (Jump cond_lbl);
      emit ctx (Label end_lbl);
      ctx.loops <- List.tl ctx.loops
  | _ ->
      let src = lower_expr ctx iterable in
      let it = new_slot ctx in
      emit ctx (IterNew (it, src));
      let cond = new_slot ctx and key = new_slot ctx and value = new_slot ctx in
      let next_lbl = fresh_label ctx and end_lbl = fresh_label ctx in
      let lc = { l_label = label; l_break = end_lbl; l_continue = next_lbl; l_id = end_lbl } in
      ctx.loops <- lc :: ctx.loops;
      emit ctx (Label next_lbl);
      emit ctx (IterStep (cond, it, key, value));
      emit ctx (JumpIfFalse (cond, end_lbl));
      push_scope ctx;
      (match bindings with
       | [ n ] -> declare_loop_binding ctx pos n value
       | [ n1; n2 ] ->
           declare_loop_binding ctx pos n1 key;
           declare_loop_binding ctx pos n2 value
       | _ -> error pos "a `for` loop has one or two binding names");
      lower_block ctx body;
      pop_scope ctx;
      emit ctx (Jump next_lbl);
      emit ctx (Label end_lbl);
      ctx.loops <- List.tl ctx.loops

and lower_pattern_literal ctx pos lit =
  match lit with
  | LInt n -> let d = new_slot ctx in emit ctx (ConstInt (d, n)); d
  | LFloat f -> let d = new_slot ctx in emit ctx (ConstFloatBits (d, Int64.bits_of_float f)); d
  | LBool b -> let d = new_slot ctx in emit ctx (ConstBool (d, b)); d
  | LChar c -> let d = new_slot ctx in emit ctx (ConstChar (d, c)); d
  | LRawString s -> let d = new_slot ctx in emit ctx (ConstString (d, s)); d
  | LNone -> let d = new_slot ctx in emit ctx (ConstNone d); d
  | LString frags ->
      let buf = Buffer.create 16 in
      List.iter
        (function
          | SLit s -> Buffer.add_string buf s
          | SInterp _ -> error pos "a string pattern cannot contain interpolation")
        frags;
      let d = new_slot ctx in
      emit ctx (ConstString (d, Buffer.contents buf));
      d

and compile_pattern ctx pos pat subject fail_lbl =
  match pat with
  | PWild -> ()
  | PLit lit ->
      let c = lower_pattern_literal ctx pos lit in
      let d = new_slot ctx in
      emit ctx (Binary (d, "==", subject, c));
      emit ctx (JumpIfFalse (d, fail_lbl))
  | PVar name ->
      (match lookup ctx name with
       | Some b -> emit ctx (Move (b.b_slot, subject))
       | None -> error pos (Printf.sprintf "internal: pattern variable `%s` has no slot" name))
  | PType (ty, bname) ->
      let d = emit_type_test ctx subject ty pos in
      emit ctx (JumpIfFalse (d, fail_lbl));
      (match bname with
       | Some n ->
           (match lookup ctx n with
            | Some b -> emit ctx (Move (b.b_slot, subject))
            | None -> error pos (Printf.sprintf "internal: pattern variable `%s` has no slot" n))
       | None -> ())
  | PTuple pats ->
      List.iteri
        (fun i p ->
           let t = new_slot ctx in
           emit ctx (TupleGet (t, subject, i));
           compile_pattern ctx pos p t fail_lbl)
        pats
  | PQual (segs, args_opt) ->
      let tname, vname =
        match segs with
        | [ m; t; v ] ->
            (match Hashtbl.find_opt ctx.imports m with
             | Some mname ->
                 let sym = resolve_module_type_symbol ctx.info mname t in
                 (match Hashtbl.find_opt ctx.info.choices sym with
                  | Some ce ->
                      (match ctx.module_name with
                       | Some self when self = mname -> ()
                       | _ ->
                           check_ctx_type_symbol_visible ctx mname sym pos);
                      ce.ce_name, v
                  | None ->
                      error pos
                        (Printf.sprintf
                           "module `%s` has no choice type named `%s`"
                           mname t))
             | None ->
                 error pos
                   (Printf.sprintf "unknown module `%s` in pattern" m))
        | [ t; v ] -> (t, v)
        | [ v ] -> (v, v)  (* resolved below if the single segment names a type? *)
        | _ -> error pos
                 (Printf.sprintf "constructor pattern `%s` must be a qualified type.variant name"
                    (String.concat "." segs))
      in
      if not (Hashtbl.mem ctx.info.choices tname) then begin
        if Hashtbl.mem ctx.info.choices vname then begin
          (* Keep the user-facing expectation clear. *)
          error pos
            (Printf.sprintf "write a constructor pattern as `%s.variant`; `%s` is a type, not a variant" vname vname)
        end else
          error pos (Printf.sprintf "unknown choice type `%s` in pattern" tname)
      end;
      let ce = Hashtbl.find ctx.info.choices tname in
      (match Hashtbl.find_opt ce.ce_variants vname with
       | None -> error pos (Printf.sprintf "choice `%s` has no variant named `%s`" tname vname)
       | Some cv ->
           let test = new_slot ctx in
           emit ctx (ChoiceTest (test, subject, ce.ce_id, cv.cv_id));
           emit ctx (JumpIfFalse (test, fail_lbl));
           (match args_opt with
            | None -> ()
            | Some pargs ->
                let fields = Array.of_list cv.cv_fields in
                let next_index = ref 0 in
                List.iter
                  (fun pa ->
                     let idx =
                       match pa.pat_name with
                       | Some fname ->
                           let found = ref None in
                           Array.iteri
                             (fun i f -> if f.fld_name = fname then found := Some i)
                             fields;
                           (match !found with
                            | Some i -> i
                            | None ->
                                error pos
                                  (Printf.sprintf "variant `%s.%s` has no field named `%s`" tname vname fname))
                       | None ->
                           if !next_index >= Array.length fields then
                             error pos (Printf.sprintf "too many positional fields for variant `%s.%s`" tname vname);
                           let i = !next_index in
                           incr next_index; i
                     in
                     let t = new_slot ctx in
                     emit ctx (FieldGet (t, subject, idx));
                     compile_pattern ctx pos pa.pat_value t fail_lbl)
                  pargs))

and lower_when ctx pos subject arms =
  let subj = lower_expr ctx subject in
  let done_lbl = fresh_label ctx in
  let no_match_lbl = fresh_label ctx in
  let arm_start_labels = List.map (fun _ -> fresh_label ctx) arms in
  let arm_arr = Array.of_list arms in
  let start_arr = Array.of_list arm_start_labels in
  let n_arms = Array.length arm_arr in
  for arm_index = 0 to n_arms - 1 do
    let arm = arm_arr.(arm_index) in
    let fail_target =
      if arm_index + 1 < n_arms then start_arr.(arm_index + 1) else no_match_lbl
    in
    push_scope ctx;
    (* Validate binding names across all alternative patterns and declare one
       slot per bound name for this arm. *)
    let pat_names_list = List.map pattern_names arm.arm_patterns in
    let all_names =
      match pat_names_list with
      | [] -> error arm.arm_pos "a `when` branch needs at least one pattern"
      | first :: _ -> first
    in
    let sorted_all = List.sort String.compare all_names in
    List.iter
      (fun ns ->
         if sorted_all <> List.sort String.compare ns then
           error arm.arm_pos
             "all patterns in one `when` branch must bind the same set of names")
      pat_names_list;
    let rec check_dups = function
      | [] | [ _ ] -> ()
      | a :: (b :: _ as rest) ->
          if a = b then error arm.arm_pos (Printf.sprintf "name `%s` is bound twice in a pattern" a);
          check_dups rest
    in
    check_dups sorted_all;
    List.iter
      (fun n ->
         let slot = new_slot ctx in
         declare_slot ctx arm.arm_pos n slot false ())
      all_names;
    let guard_lbl = fresh_label ctx in
    let n_pats = List.length arm.arm_patterns in
    let alt_labels = List.init (max 0 (n_pats - 1)) (fun _ -> fresh_label ctx) in
    List.iteri
      (fun pi pat ->
         if pi > 0 then emit ctx (Label (List.nth alt_labels (pi - 1)));
         let fail_lbl = if pi + 1 < n_pats then List.nth alt_labels pi else fail_target in
         compile_pattern ctx arm.arm_pos pat subj fail_lbl;
         if pi + 1 < n_pats then emit ctx (Jump guard_lbl))
      arm.arm_patterns;
    emit ctx (Label guard_lbl);
    (match arm.arm_guard with
     | None -> ()
     | Some g ->
         let gs = lower_expr ctx g in
         emit ctx (JumpIfFalse (gs, fail_target)));
    lower_block ctx arm.arm_body;
    emit ctx (Jump done_lbl);
    pop_scope ctx;
    (* Next arm starts here; emit its label so failed matches can jump to it. *)
    if arm_index + 1 < n_arms then emit ctx (Label start_arr.(arm_index + 1))
  done;
  emit ctx (Label no_match_lbl);
  emit ctx (Fail "no matching branch in `when`");
  emit ctx (Label done_lbl);
  ignore pos

and lower_assignment ctx pos target op value =
  let binop = if op = "=" then None else Some (String.sub op 0 (String.length op - 1)) in
  match target.edesc with
  | EVar name ->
      (match lookup ctx name with
       | Some b ->
           if not b.b_mutable then
             error pos
               (Printf.sprintf "cannot assign to `%s` because it is not declared with `let mutable`" name);
           let old_opt =
             match binop with
             | None -> None
             | Some _ ->
                 let old = new_slot ctx in
                 if b.b_boxed then emit ctx (BoxGet (old, b.b_slot))
                 else emit ctx (Move (old, b.b_slot));
                 Some old
           in
           let rhs = lower_expr ctx value in
           let result_slot =
             match binop, old_opt with
             | None, _ -> rhs
             | Some bop, Some old ->
                 let t = new_slot ctx in
                 emit ctx (Binary (t, bop, old, rhs));
                 t
             | _ -> assert false
           in
           (match Hashtbl.find_opt ctx.slot_declared b.b_slot with
            | Some expected ->
                check_slot_expected ctx pos
                  ~what:(Printf.sprintf "assignment to `%s`" name)
                  ~expected result_slot
            | None -> ());
           if b.b_boxed then emit ctx (BoxSet (b.b_slot, result_slot))
           else emit ctx (Move (b.b_slot, result_slot))
       | None ->
           if Hashtbl.mem ctx.info.constants name then
             error pos (Printf.sprintf "cannot assign to constant `%s`" name)
           else error pos (Printf.sprintf "unknown name `%s`" name))
  | EIndex (obj, idx) ->
      check_mutable_root ctx pos target;
      let so = lower_expr ctx obj in
      let si = lower_expr ctx idx in
      let old_opt =
        match binop with
        | None -> None
        | Some _ ->
            let old = new_slot ctx in
            emit_index_get ctx old so si;
            Some old
      in
      let rhs = lower_expr ctx value in
      let newv =
        match binop, old_opt with
        | None, _ -> rhs
        | Some bop, Some old ->
            let t = new_slot ctx in
            emit ctx (Binary (t, bop, old, rhs));
            t
        | _ -> assert false
      in
      emit_index_set ctx so si newv
  | EMember (obj, field) ->
      check_mutable_root ctx pos target;
      let so = lower_expr ctx obj in
      let finfo =
        match slot_type ctx so with
        | Some ty -> record_field_info ctx.info ty field
        | None -> None
      in
      let old_opt =
        match binop with
        | None -> None
        | Some _ ->
            let old = new_slot ctx in
            (match finfo with
             | Some (tid, idx, _) ->
                 emit ctx (TypedFieldGet (old, so, field, tid, idx))
             | None -> emit ctx (MemberGet (old, so, field)));
            Some old
      in
      let rhs = lower_expr ctx value in
      let newv =
        match binop, old_opt with
        | None, _ -> rhs
        | Some bop, Some old ->
            let t = new_slot ctx in
            emit ctx (Binary (t, bop, old, rhs));
            t
        | _ -> assert false
      in
      (match finfo with
       | Some (tid, idx, ftype) ->
           check_slot_expected ctx pos
             ~what:(Printf.sprintf "assignment to field `%s`" field)
             ~expected:ftype newv;
           emit ctx (TypedFieldSet (so, field, tid, idx, newv))
       | None -> emit ctx (MemberSet (so, field, newv)))
  | _ ->
      error pos "the left side of an assignment must be a variable, an indexed element, or a member"

and propagate_pending ctx outer_handlers =
  match outer_handlers with
  | h :: _ -> emit ctx (Jump h)
  | [] -> emit ctx (Rethrow)

and run_all_cleanups ctx frames =
  match frames with
  | [] -> ()
  | tc :: rest ->
      let saved_cleanups = ctx.try_cleanups in
      let saved_handlers = ctx.handlers in
      ctx.try_cleanups <- rest;
      ctx.handlers <- tc.tc_outer_handlers;
      lower_block ctx tc.tc_finally;
      ctx.try_cleanups <- saved_cleanups;
      ctx.handlers <- saved_handlers;
      run_all_cleanups ctx rest

and run_cleanup_prefix ctx target_loop_id frames =
  match frames with
  | tc :: rest when List.mem target_loop_id tc.tc_outer_loops ->
      let saved_cleanups = ctx.try_cleanups in
      let saved_handlers = ctx.handlers in
      ctx.try_cleanups <- rest;
      ctx.handlers <- tc.tc_outer_handlers;
      lower_block ctx tc.tc_finally;
      ctx.try_cleanups <- saved_cleanups;
      ctx.handlers <- saved_handlers;
      run_cleanup_prefix ctx target_loop_id rest
  | _ -> ()

and lower_try ctx pos body catches finally =
  let dispatch = fresh_label ctx in
  let norm_exit = fresh_label ctx in
  let done_lbl = fresh_label ctx in
  let outer_handlers = ctx.handlers in
  let outer_loops = List.map (fun l -> l.l_id) ctx.loops in
  let cleanup_opt =
    match finally with
    | None -> None
    | Some fb ->
        Some { tc_id = fresh_label ctx; tc_finally = fb;
               tc_outer_handlers = outer_handlers; tc_outer_loops = outer_loops }
  in
  let push_cleanup () =
    match cleanup_opt with
    | Some tc -> ctx.try_cleanups <- tc :: ctx.try_cleanups
    | None -> ()
  in
  let pop_cleanup () =
    match cleanup_opt with
    | Some _ ->
        (match ctx.try_cleanups with _ :: rest -> ctx.try_cleanups <- rest | [] -> ())
    | None -> ()
  in
  (* try body *)
  push_cleanup ();
  ctx.handlers <- dispatch :: outer_handlers;
  lower_block ctx body;
  ctx.handlers <- outer_handlers;
  pop_cleanup ();
  emit ctx (Jump norm_exit);
  (* catch dispatch *)
  emit ctx (Label dispatch);
  let thrown = new_slot ctx in
  emit ctx (GetThrown thrown);
  let exc_label_opt =
    match finally with
    | None -> None
    | Some _ -> Some (fresh_label ctx)
  in
  List.iter
    (fun c ->
       let next_catch =
         match c.catch_type with Some _ -> Some (fresh_label ctx) | None -> None
       in
       (match c.catch_type, next_catch with
        | Some ty, Some lbl ->
            let test = emit_type_test ctx thrown ty c.catch_pos in
            emit ctx (JumpIfFalse (test, lbl))
        | _ -> ());
       emit ctx ClearThrow;
       push_scope ctx;
       (match c.catch_name with
        | Some n ->
            let slot = declare_new ctx c.catch_pos n false () in
            emit ctx (Move (slot, thrown))
        | None -> ());
       push_cleanup ();
       (match exc_label_opt with
        | Some lbl -> ctx.handlers <- lbl :: outer_handlers
        | None -> ctx.handlers <- outer_handlers);
       lower_block ctx c.catch_body;
       ctx.handlers <- outer_handlers;
       pop_cleanup ();
       pop_scope ctx;
       emit ctx (Jump norm_exit);
       (match next_catch with Some lbl -> emit ctx (Label lbl) | None -> ()))
    catches;
  (match exc_label_opt with
   | Some lbl -> emit ctx (Jump lbl)
   | None -> propagate_pending ctx outer_handlers);
  emit ctx (Label norm_exit);
  (match finally with
   | None -> ()
   | Some fb ->
       ctx.handlers <- outer_handlers;
       lower_block ctx fb;
       emit ctx (Jump done_lbl);
       let lbl = Option.get exc_label_opt in
       emit ctx (Label lbl);
       let saved = new_slot ctx in
       emit ctx (GetThrown saved);
       emit ctx ClearThrow;
       ctx.handlers <- outer_handlers;
       lower_block ctx fb;
       emit ctx (SetThrow saved);
       propagate_pending ctx outer_handlers;
       emit ctx (Label done_lbl));
  ignore pos

and lower_stmt ctx s =
  let pos = s.spos in
  match s.sdesc with
  | SLet { mutable_; binding; ty = ann; value } ->
      let vs = lower_expr ctx value in
      bind_binding ctx pos mutable_ ~ann binding vs
  | SAssign { target; op; value } -> lower_assignment ctx pos target op value
  | SExpr e -> ignore (lower_expr ctx e)
  | SIf { cond; then_block; else_block } ->
      let cs = lower_expr ctx cond in
      let else_lbl = fresh_label ctx and end_lbl = fresh_label ctx in
      emit ctx (JumpIfFalse (cs, else_lbl));
      lower_block ctx then_block;
      (match else_block with
       | None -> emit ctx (Label else_lbl); ()
       | Some eb ->
           emit ctx (Jump end_lbl);
           emit ctx (Label else_lbl);
           lower_block ctx eb;
           emit ctx (Label end_lbl))
  | SWhile { cond; body } -> lower_while ctx ~label:None pos cond body
  | SLoop body -> lower_loop_stmt ctx ~label:None body
  | SLabeled (name, inner) ->
      (match inner.sdesc with
       | SWhile { cond; body } -> lower_while ctx ~label:(Some name) inner.spos cond body
       | SLoop body -> lower_loop_stmt ctx ~label:(Some name) body
       | SFor { bindings; iterable; body } ->
           lower_for ctx ~label:(Some name) inner.spos bindings iterable body
       | _ -> error pos "a label can only be attached to a `while`, `loop`, or `for` loop")
  | SFor { bindings; iterable; body } ->
      lower_for ctx ~label:None pos bindings iterable body
  | SWhen { subject; arms } -> lower_when ctx pos subject arms
  | SBreak label ->
      let lc = find_loop ctx pos label in
      run_cleanup_prefix ctx lc.l_id ctx.try_cleanups;
      emit ctx (Jump lc.l_break)
  | SContinue label ->
      let lc = find_loop ctx pos label in
      run_cleanup_prefix ctx lc.l_id ctx.try_cleanups;
      emit ctx (Jump lc.l_continue)
  | SReturn opt ->
      (match opt with
       | Some e ->
           let r = lower_expr ctx e in
           (match ctx.ret_type with
            | Some expected ->
                check_slot_expected ctx s.spos ~what:"return statement" ~expected r
            | None -> ());
           let saved = new_slot ctx in
           emit ctx (Move (saved, r));
           run_all_cleanups ctx ctx.try_cleanups;
           emit_join_tasks_raw ctx;
           (match ctx.task_group with
            | Some _ -> emit ctx (JumpIfThrow (get_rethrow_label ctx))
            | None -> ());
           emit ctx (Return (Some saved))
       | None ->
           run_all_cleanups ctx ctx.try_cleanups;
           emit_join_tasks_raw ctx;
           (match ctx.task_group with
            | Some _ -> emit ctx (JumpIfThrow (get_rethrow_label ctx))
            | None -> ());
           emit ctx (Return None))
  | SThrow e ->
      let v = lower_expr ctx e in
      emit_join_tasks_raw ctx;
      (match ctx.task_group with
       | Some _ -> emit ctx ClearThrow
       | None -> ());
      (match ctx.handlers with
       | h :: _ ->
           emit ctx (SetThrow v);
           emit ctx (Jump h)
       | [] -> emit ctx (Throw v))
  | STry { body; catches; finally } ->
      lower_try ctx pos body catches finally
  | SConcurrently body ->
      let group =
        match ctx.task_group with
        | Some g -> g
        | None -> error pos "`concurrently` can only appear inside a function body"
      in
      let fd =
        { fname = ""; ftype_params = []; fwhere = []; fparams = []; fret = Some (TBasic "unit");
          fbody = body; fmethod = false; fexport = false; fnaked = false; fpos = pos;
          fmodule = ctx.module_name }
      in
      let cl = lower_anon_func ctx pos fd in
      let d = new_slot ctx in
      emit ctx (Builtin (d, "_runtime_task_spawn", [ group; cl ]))
  | SWaitAny clauses ->
      lower_wait_any ctx pos clauses

and lower_wait_any ctx pos clauses =
  if clauses = [] then error pos "`wait for any` needs at least one clause";
  let prepared =
    List.map
      (fun c ->
         match c.wait_expr.edesc with
         | EMethodCall (recv, "receive", []) ->
             let ch = lower_expr ctx recv in
             (match channel_type_of_slot ctx ch with
              | Some (TChannel (_, Some "send")) ->
                  error c.wait_pos "cannot receive from a send-only `Channel<send: T>`"
              | _ -> ());
             (c, `Receive (ch, new_slot ctx))
         | EMethodCall (recv, "send", [ arg ]) ->
             (match c.wait_binding with
              | Some _ ->
                  error c.wait_pos
                    "`let` binding is only allowed with `receive()` in `wait for any`"
              | None -> ());
             if arg.arg_name <> None then
               error arg.arg_value.epos "channel `.send(value)` takes a positional argument";
             let ch = lower_expr ctx recv in
             let cty = channel_type_of_slot ctx ch in
             (match cty with
              | Some (TChannel (_, Some "receive")) ->
                  error c.wait_pos "cannot send on a receive-only `Channel<receive: T>`"
              | _ -> ());
             let av = lower_expr ctx arg.arg_value in
             (match cty with
              | Some (TChannel (elem, _)) when elem <> TInfer ->
                  (match slot_type ctx av with
                   | Some actual ->
                       check_basic_types c.wait_pos ~what:"channel send"
                         ~expected:elem ~actual
                   | None -> ())
              | _ -> ());
             (c, `Send (ch, av))
         | _ ->
             error c.wait_expr.epos
               "a `wait for any` clause must be a channel `.receive()` or `.send(value)` operation")
      clauses
  in
  let start_lbl = fresh_label ctx in
  let done_lbl = fresh_label ctx in
  let fail_lbl = fresh_label ctx in
  let body_labels = List.map (fun _ -> fresh_label ctx) prepared in
  let offer_channels =
    List.filter_map
      (function
        | _, `Receive (ch, _) -> Some ch
        | _, `Send _ -> None)
      prepared
  in
  List.iter
    (fun ch ->
       let tmp = new_slot ctx in
       emit ctx (Builtin (tmp, "_runtime_channel_add_receive_offer", [ ch ])))
    offer_channels;
  emit ctx (Label start_lbl);
  List.iter2
    (fun (_, kind) body_lbl ->
       let t = new_slot ctx in
       (match kind with
        | `Receive (ch, _) ->
            emit ctx (Builtin (t, "_runtime_channel_can_receive", [ ch ]))
        | `Send (ch, _) ->
            emit ctx (Builtin (t, "_runtime_channel_can_send", [ ch ])));
       emit ctx (JumpIfTrue (t, body_lbl)))
    prepared body_labels;
  let w = new_slot ctx in
  emit ctx (Builtin (w, "_runtime_wait_channel_change", []));
  emit ctx (Jump start_lbl);
  List.iter2
    (fun (c, kind) body_lbl ->
       emit ctx (Label body_lbl);
       List.iter
         (fun ch ->
            let tmp = new_slot ctx in
            emit ctx (Builtin (tmp, "_runtime_channel_remove_receive_offer", [ ch ])))
         offer_channels;
       push_scope ctx;
       (match kind with
        | `Receive (ch, v) ->
            emit ctx (ChannelReceive (v, ch));
            (match c.wait_binding with
             | None -> ()
             | Some pat ->
                 let names = pattern_names pat in
                 let seen = Hashtbl.create 7 in
                 List.iter
                   (fun n ->
                      if Hashtbl.mem seen n then
                        error c.wait_pos (Printf.sprintf "name `%s` is bound twice in a pattern" n);
                      Hashtbl.add seen n ();
                      let sl = new_slot ctx in
                      declare_slot ctx c.wait_pos n sl false ())
                   names;
                 compile_pattern ctx c.wait_pos pat v fail_lbl)
        | `Send (ch, av) ->
            emit ctx (ChannelSend (ch, av)));
       lower_block ctx c.wait_body;
       pop_scope ctx;
       emit ctx (Jump done_lbl))
    prepared body_labels;
  emit ctx (Label fail_lbl);
  emit ctx (Fail "wait for any pattern did not match");
  emit ctx (Label done_lbl)

let imports_for_module info module_name =
  match module_name with
  | Some name ->
      (match Hashtbl.find_opt info.module_imports name with
       | Some t -> t
       | None -> info.imports)
  | None -> info.imports

let make_ctx info ?module_name ?ret_type ?(box_mutable_locals = false) ?(in_naked = false) ?(where_bounds = []) ?(interfaces = Hashtbl.create 1) ~fname ~type_params () =
  let imports = Hashtbl.copy (imports_for_module info module_name) in
  (match module_name with
   | Some m when not (Hashtbl.mem imports m) -> Hashtbl.add imports m m
   | _ -> ());
  {
    info;
    nslots = 0;
    code = [];
    next_label = 0;
    loops = [];
    env = ref [ ref [] ];
    slot_types = Hashtbl.create 31;
    slot_declared = Hashtbl.create 31;
    imports;
    ret_type;
    fname;
    type_params;
    where_bounds;
    interfaces;
    module_name;
    handlers = [];
    try_cleanups = [];
    rethrow_label = None;
    box_mutable_locals;
    in_naked;
    task_group = None;
  }

let check_decl_name info pos name =
  match Hashtbl.find_opt info.decl_names name with
  | Some _ -> error pos (Printf.sprintf "`%s` is declared more than once in this module" name)
  | None -> Hashtbl.add info.decl_names name pos

let import_alias path =
  let len = String.length path in
  let rec last_slash i =
    if i < 0 then -1 else if path.[i] = '/' then i else last_slash (i - 1)
  in
  let idx = last_slash (len - 1) in
  if idx + 1 < len then String.sub path (idx + 1) (len - idx - 1)
  else if path = "" then "module" else path

let collect_info (prog : Ast.program) =
  let info =
    {
      funcs = Hashtbl.create 31;
      records = Hashtbl.create 17;
      choices = Hashtbl.create 17;
      aliases = Hashtbl.create 17;
      newtypes = Hashtbl.create 17;
      constants = Hashtbl.create 17;
      constant_order = [];
      imports = Hashtbl.create 17;
      module_imports = Hashtbl.create 7;
      constant_modules = Hashtbl.create 7;
      module_exports = Hashtbl.create 7;
      module_symbols = Hashtbl.create 7;
      type_ids = ref 0;
      decl_names = Hashtbl.create 63;
      records_meta = [];
      choices_meta = [];
      extra_functions = [];
      lambda_counter = 0;
      interfaces = Hashtbl.create 17;
    }
  in
  List.iter
    (fun (mname, pairs) ->
       let tbl = Hashtbl.create 7 in
       List.iter (fun (alias, path) -> Hashtbl.replace tbl alias path) pairs;
       Hashtbl.replace info.module_imports mname tbl)
    prog.module_imports;
  List.iter
    (fun (cname, mname) -> Hashtbl.replace info.constant_modules cname mname)
    prog.constant_modules;
  List.iter
    (fun (mname, exports) -> Hashtbl.replace info.module_exports mname exports)
    prog.module_exports;
  List.iter
    (fun (mname, symbols) -> Hashtbl.replace info.module_symbols mname symbols)
    prog.module_symbols;
  let record_order = ref [] in
  let constants_rev = ref [] in
  List.iter
    (function
      | DModule _ -> ()
      | DImport (path, alias, pos) ->
          let a = match alias with Some x -> x | None -> import_alias path in
          if Hashtbl.mem info.imports a then
            error pos (Printf.sprintf "the import name `%s` is already used by another import" a);
          Hashtbl.add info.imports a path
      | DFunction fd ->
          check_decl_name info fd.fpos fd.fname;
          if List.mem fd.fname builtin_names && fd.fmodule = None then
            error fd.fpos (Printf.sprintf "`%s` is a built-in name and cannot be redeclared" fd.fname);
          Hashtbl.add info.funcs fd.fname fd
      | DRecord rd ->
          check_decl_name info rd.rec_pos rd.rec_name;
          let id = !(info.type_ids) in incr info.type_ids;
          let seen = Hashtbl.create 7 in
          List.iter
            (fun f ->
               if Hashtbl.mem seen f.fld_name then
                 error f.fld_pos
                   (Printf.sprintf "field `%s` appears twice in record `%s`" f.fld_name rd.rec_name);
               Hashtbl.add seen f.fld_name ())
            rd.rec_fields;
          let methods = Hashtbl.create 7 in
          List.iter
            (fun (m : func_decl) ->
               if Hashtbl.mem methods m.fname then
                 error m.fpos
                   (Printf.sprintf "method `%s` appears twice in record `%s`"
                      m.fname rd.rec_name);
               let internal = rd.rec_name ^ "#" ^ m.fname in
               let mfd = { m with fname = internal } in
               Hashtbl.add methods m.fname mfd;
               Hashtbl.add info.funcs internal mfd)
            rd.rec_methods;
          let re = { re_name = rd.rec_name; re_id = id;
                     re_type_params = rd.rec_type_params; re_where = rd.rec_where;
                     re_fields = rd.rec_fields; re_methods = methods } in
          Hashtbl.add info.records rd.rec_name re;
          record_order := re :: !record_order
      | DChoice cd ->
          check_decl_name info cd.choice_pos cd.choice_name;
          let id = !(info.type_ids) in incr info.type_ids;
          let vt = Hashtbl.create 11 in
          let seen_v = Hashtbl.create 11 in
          let variants = ref [] in
          List.iteri
            (fun vid vd ->
               if Hashtbl.mem seen_v vd.var_name then
                 error vd.var_pos
                   (Printf.sprintf "variant `%s` appears twice in choice `%s`" vd.var_name cd.choice_name);
               Hashtbl.add seen_v vd.var_name ();
               let seenf = Hashtbl.create 7 in
               List.iter
                 (fun f ->
                    if Hashtbl.mem seenf f.fld_name then
                      error f.fld_pos
                        (Printf.sprintf "field `%s` appears twice in variant `%s.%s`"
                           f.fld_name cd.choice_name vd.var_name);
                    Hashtbl.add seenf f.fld_name ())
                 vd.var_fields;
               let cv = { cv_name = vd.var_name; cv_id = vid; cv_fields = vd.var_fields } in
               Hashtbl.add vt vd.var_name cv;
               variants := cv :: !variants)
            cd.choice_variants;
          let ce = { ce_name = cd.choice_name; ce_id = id;
                     ce_type_params = cd.choice_type_params; ce_where = cd.choice_where;
                     ce_variants = vt; ce_list = List.rev !variants } in
          Hashtbl.add info.choices cd.choice_name ce;
          let metas =
            List.map
              (fun cv ->
                 { vm_name = cv.cv_name; vm_id = cv.cv_id;
                   vm_fields = List.map (fun f -> f.fld_name) cv.cv_fields })
              ce.ce_list
          in
          info.choices_meta <- { cm_name = cd.choice_name; cm_id = id; cm_variants = metas } :: info.choices_meta
      | DInterface idf ->
          check_decl_name info idf.iface_pos idf.iface_name;
          (* true = marker interface (no methods), used by the where solver *)
          Hashtbl.replace info.interfaces idf.iface_name (idf.iface_methods = [])
      | DNewtype (name, _, ty, pos) ->
          check_decl_name info pos name;
          Hashtbl.add info.newtypes name ty
      | DAlias (name, _, ty, pos) ->
          check_decl_name info pos name;
          Hashtbl.add info.aliases name ty
      | DConstant (name, ty, expr, pos) ->
          check_decl_name info pos name;
          Hashtbl.add info.constants name (ty, expr, pos);
          constants_rev := (name, ty, expr, pos) :: !constants_rev
      | DGlobalAsm _ -> ())
    prog.declarations;
  (* Interface declarations are type names too; register them as opaque names
     without affecting the runtime type table. *)
  let info =
    {
      info with
      constant_order = List.rev !constants_rev;
      records_meta =
        List.rev_map
          (fun re -> { rm_name = re.re_name; rm_id = re.re_id;
                       rm_fields = List.map (fun f -> f.fld_name) re.re_fields })
          !record_order;
      choices_meta = List.rev info.choices_meta;
    }
  in
  info

let scalar_kind_of_typ = function
  | TBasic "integer" -> SKInt
  | TBasic "float" -> SKFloat
  | TBasic "boolean" -> SKBool
  | TBasic "character" -> SKChar
  | _ -> SKUnknown

type inferred_slot =
  | IBottom
  | IKnown of typ
  | ITop

let join_elem_type a b =
  if a = TInfer then b
  else if b = TInfer then a
  else if a = b then a
  else TInfer

let join_known_type a b =
  if a = b then Some a
  else
    match a, b with
    | TList x, TList y -> Some (TList (join_elem_type x y))
    | TArray (x, nx), TArray (y, ny) when nx = ny ->
        Some (TArray (join_elem_type x y, nx))
    | TMap (k1, v1), TMap (k2, v2) ->
        Some (TMap (join_elem_type k1 k2, join_elem_type v1 v2))
    | TTuple xs, TTuple ys when List.length xs = List.length ys ->
        Some (TTuple (List.map2 join_elem_type xs ys))
    | _ -> None

let join_inferred_lattice a b =
  match a, b with
  | IBottom, x | x, IBottom -> x
  | ITop, _ | _, ITop -> ITop
  | IKnown x, IKnown y ->
      (match join_known_type x y with
       | Some z -> IKnown z
       | None -> ITop)

(* Flow-insensitive fixed-point type inference over a lowered function body.
   A slot that is assigned values of conflicting kinds becomes ITop, so the C
   backend boxes it as an XVal instead of assuming a stale scalar type. *)
let infer_slot_kinds info declared nslots body =
  let n = max 1 nslots in
  let seed = Array.make n IBottom in
  Hashtbl.iter
    (fun slot ty ->
       if slot >= 0 && slot < n && ty <> TInfer then
         seed.(slot) <- join_inferred_lattice seed.(slot) (IKnown ty))
    declared;
  let types = Array.copy seed in
  let get arr slot = if slot >= 0 && slot < n then arr.(slot) else IBottom in
  let basic name = IKnown (TBasic name) in
  let binary_result op ta tb =
    match op with
    | "==" | "!=" | "<" | "<=" | ">" | ">=" | "in" | "and" | "or" ->
        basic "boolean"
    | "+" | "-" | "*" | "/" | "%" ->
        (match ta, tb with
         | IBottom, _ | _, IBottom -> IBottom
         | IKnown (TBasic x), IKnown (TBasic y)
           when x = y && (x = "integer" || x = "float" || (op = "+" && x = "string")) ->
             basic x
         | _ -> ITop)
    | "&" | "|" | "^" | "<<" | ">>" -> basic "integer"
    | _ -> ITop
  in
  let index_result obj =
    match obj with
    | IBottom -> IBottom
    | ITop -> ITop
    | IKnown (TList t) | IKnown (TArray (t, _)) ->
        if t = TInfer then ITop else IKnown t
    | IKnown (TMap (_, v)) -> if v = TInfer then ITop else IKnown v
    | IKnown (TBasic "string") -> basic "character"
    | IKnown _ -> ITop
  in
  let type_of_test = function
    | TTInteger -> basic "integer"
    | TTFloat -> basic "float"
    | TTBoolean -> basic "boolean"
    | TTCharacter -> basic "character"
    | TTString -> basic "string"
    | TTUnit -> basic "unit"
    | TTNone -> basic "none"
    | TTList -> IKnown (TList TInfer)
    | TTMap -> IKnown (TMap (TInfer, TInfer))
    | TTRecord tid ->
        (match record_by_id info tid with
         | Some re -> IKnown (TNamed (re.re_name, []))
         | None -> ITop)
    | TTChoice cid ->
        (match choice_name_by_id info cid with
         | Some name -> IKnown (TNamed (name, []))
         | None -> ITop)
    | TTTuple | TTAny -> ITop
  in
  let rec run iter =
    let next = Array.copy seed in
    let add slot inf =
      if slot >= 0 && slot < n then
        next.(slot) <- join_inferred_lattice next.(slot) inf
    in
    let list_constraint container value_type =
      match get types container with
      | IKnown (TList _) ->
          (match value_type with
           | IKnown vt -> add container (IKnown (TList vt))
           | ITop -> add container (IKnown (TList TInfer))
           | IBottom -> ())
      | _ -> ()
    in
    List.iter
      (fun instr ->
         match instr with
         | ConstInt (d, _) -> add d (basic "integer")
         | ConstChar (d, _) -> add d (basic "character")
         | ConstFloatBits (d, _) -> add d (basic "float")
         | ConstBool (d, _) -> add d (basic "boolean")
         | ConstString (d, _) -> add d (basic "string")
         | ConstUnit d -> add d (basic "unit")
         | ConstNone d -> add d (basic "none")
         | Move (d, s) -> add d (get types s)
         | Unary (d, op, a) ->
             (match op with
              | "not" -> add d (basic "boolean")
              | "-" | "+" -> add d (get types a)
              | "~" -> add d (basic "integer")
              | _ -> add d ITop)
         | Binary (d, op, a, b) ->
             add d (binary_result op (get types a) (get types b))
         | MakeRange (d, _, _, _) -> add d ITop
         | MakeList (d, xs) ->
             let elem =
               List.fold_left
                 (fun acc slot ->
                    match get types slot with
                    | IBottom -> acc
                    | IKnown t -> join_elem_type acc t
                    | ITop -> TInfer)
                 TInfer xs
             in
             add d (IKnown (TList elem))
         | MakeMap (d, _) -> add d (IKnown (TMap (TInfer, TInfer)))
         | MakeTuple (d, xs) ->
             let ts =
               List.map
                 (function
                   | IKnown t -> t
                   | IBottom | ITop -> TInfer)
                 (List.map (get types) xs)
             in
             add d (IKnown (TTuple ts))
         | IndexGet (d, o, _) | TypedIndexGet (d, o, _) ->
             add d (index_result (get types o))
         | IndexSet (o, _, v) | TypedIndexSet (o, _, v) ->
             list_constraint o (get types v)
         | TypedStringGet (d, o, _) ->
             add d
               (match get types o with
                | IBottom -> IBottom
                | IKnown (TBasic "string") -> basic "character"
                | _ -> ITop)
         | TypedListLength (d, _) -> add d (basic "integer")
         | TypedBuilderClear (d, _) | TypedBuilderAppendChar (d, _, _) ->
             add d (basic "unit")
         | TypedBuilderToString (d, _) -> add d (basic "string")
         | SliceGet (d, o, _, _) ->
             add d
               (match get types o with
                | IBottom -> IBottom
                | IKnown (TBasic "string") -> basic "string"
                | IKnown (TList t) -> IKnown (TList t)
                | IKnown (TArray (t, _)) -> IKnown (TList t)
                | _ -> ITop)
         | FieldGet (d, _, _) | MemberGet (d, _, _) -> add d ITop
         | FieldSet _ | MemberSet _ | TypedFieldSet _ -> ()
         | TypedFieldGet (d, _, _, tid, idx) ->
             (match record_field_type_by_id info tid idx with
              | Some t when t <> TInfer -> add d (IKnown t)
              | _ -> add d ITop)
         | RecordNew (d, tid, _) ->
             (match record_by_id info tid with
              | Some re -> add d (IKnown (TNamed (re.re_name, [])))
              | None -> add d ITop)
         | ChoiceNew (d, cid, _, _) ->
             (match choice_name_by_id info cid with
              | Some name -> add d (IKnown (TNamed (name, [])))
              | None -> add d ITop)
         | ChoiceTest (d, _, _, _) | IsType (d, _, _) ->
             add d (basic "boolean")
         | TupleGet (d, o, idx) ->
             (match get types o with
              | IBottom -> add d IBottom
              | IKnown (TTuple ts) ->
                  (match List.nth_opt ts idx with
                   | Some t when t <> TInfer -> add d (IKnown t)
                   | _ -> add d ITop)
              | _ -> add d ITop)
         | Call (d, name, _) ->
             (match Hashtbl.find_opt info.funcs name with
              | Some fd ->
                  (match fd.fret with
                   | Some t when t <> TInfer -> add d (IKnown t)
                   | _ -> add d (basic "unit"))
              | None -> add d ITop)
         | CallClosure (d, fn_slot, _) ->
             (match get types fn_slot with
              | IKnown (TFunc (_, ret)) when ret <> TInfer -> add d (IKnown ret)
              | _ -> add d ITop)
         | Builtin (d, name, slots) ->
             let arg i =
               match List.nth_opt slots i with
               | Some s -> get types s
               | None -> ITop
             in
             (match native_intrinsic_lookup name with
              | Some (_, _, "integer") -> add d (basic "integer")
              | Some (_, _, "boolean") -> add d (basic "boolean")
              | Some (_, _, "unit") -> add d (basic "unit")
              | Some (_, _, _) -> add d ITop
              | None ->
             (match name with
              | "argument_integer" | "parse_integer" | "length" | "strings.length" ->
                  add d (basic "integer")
              | "argument_string" | "format_fixed" | "strings.fixed" | "strings.pad_left"
              | "strings.join" | "read_stdin_all" | "_runtime_format_scientific"
              | "_runtime_format_fixed" -> add d (basic "string")
              | "sqrt" | "clock_seconds" | "_runtime_math_floor" | "_runtime_math_ceil"
              | "_runtime_math_round" | "_runtime_math_trunc" | "_runtime_math_pow"
              | "_runtime_math_exp" | "_runtime_math_log" | "_runtime_math_log10"
              | "_runtime_math_sin" | "_runtime_math_cos" | "_runtime_math_tan"
              | "_runtime_math_asin" | "_runtime_math_acos" | "_runtime_math_atan"
              | "_runtime_math_atan2" | "_runtime_math_hypot" -> add d (basic "float")
              | "_runtime_math_is_nan" | "_runtime_math_is_finite"
              | "_runtime_math_is_infinite" -> add d (basic "boolean")
              | "_runtime_math_wrapping_add" | "_runtime_math_wrapping_sub"
              | "_runtime_math_wrapping_mul" | "_runtime_math_wrapping_negate"
              | "_runtime_bytes_length" | "_runtime_bytes_get" | "_runtime_native_bytes_get" ->
                  add d (basic "integer")
              | "_runtime_bytes_set" | "_runtime_bytes_clear"
              | "_runtime_bytes_append_byte" | "_runtime_bytes_append_bytes"
              | "_runtime_bytes_append_string" -> add d (basic "unit")
              | "print" | "write_string" | "exit_program" | "_runtime_fail" -> add d (basic "unit")
              | "abs" -> add d (arg 0)
              | _ -> add d ITop))
         | InlineAsm _ -> ()
         | MethodCall (d, o, name, xs) ->
             (match name with
              | "length" -> add d (basic "integer")
              | "to_string" -> add d (basic "string")
              | "contains" -> add d (basic "boolean")
              | "push" ->
                  (match xs with
                   | [ v ] -> list_constraint o (get types v)
                   | _ -> ());
                  add d (basic "unit")
              | "clear" | "append" | "append_string" | "append_integer"
              | "append_char" | "append_byte" ->
                  add d (basic "unit")
              | "keys" | "values" -> add d (IKnown (TList TInfer))
              | _ -> add d ITop)
         | AsType (d, _, tt) -> add d (type_of_test tt)
         | ToStringValue (d, _) | ConcatString (d, _, _) -> add d (basic "string")
         | GetGlobal (d, name) ->
             (match Hashtbl.find_opt info.constants name with
              | Some (Some t, _, _) when t <> TInfer -> add d (IKnown t)
              | _ -> add d ITop)
         | BoxNew (d, _) | BoxGet (d, _) -> add d ITop
         | ChannelNew d -> add d ITop
         | ChannelSend (_, _) -> ()
         | ChannelReceive (d, _) -> add d ITop
         | BoxSet (_, _) | SetGlobal _ | Throw _ | SetThrow _ | Fail _ | Jump _ | JumpIfFalse _
         | JumpIfTrue _ | JumpIfThrow _ | ClearThrow | Rethrow | Return _
         | Label _ | Nop | MakeClosure _ -> ()
         | GetThrown d -> add d ITop
         | IterNew (d, _) -> add d ITop
         | IterStep (c, _, k, v) ->
             add c (basic "boolean");
             add k ITop;
             add v ITop)
      body;
    let same = ref true in
    for i = 0 to n - 1 do
      if next.(i) <> types.(i) then same := false
    done;
    if !same || iter >= 500 then next
    else begin
      Array.blit next 0 types 0 n;
      run (iter + 1)
    end
  in
  let result = run 0 in
  Array.map
    (function
      | IKnown t -> scalar_kind_of_typ t
      | IBottom | ITop -> SKUnknown)
    result

let lower_function (info : info) ?self_record ?(capture_count = 0) ?(capture_boxed = []) (fd : Ast.func_decl) =
  let imports = imports_for_module info fd.fmodule in
  let fd =
    let nty ty = normalize_qualified_type info imports ~self:fd.fmodule fd.fpos ty in
    { fd with
      fparams =
        List.map
          (fun p -> { p with ptype = nty p.ptype })
          fd.fparams;
      fret = Option.map nty fd.fret }
  in
  let box_mutable_locals = block_has_anon fd.fbody || block_has_concurrently fd.fbody in
  let where_bounds =
    List.filter_map
      (fun wc ->
         match wc.wc_bound with
         | TInfer -> None
         | bound -> Some (wc.wc_param, bound))
      fd.fwhere
  in
  let ctx =
    make_ctx info ?module_name:fd.fmodule ?ret_type:fd.fret
      ~box_mutable_locals ~in_naked:fd.fnaked ~where_bounds
      ~interfaces:info.interfaces ~fname:fd.fname ~type_params:fd.ftype_params ()
  in
  if fd.fnaked then begin
    if fd.fbody = [] then error fd.fpos "a naked function needs at least one asm statement";
    List.iter
      (fun st ->
         match st.sdesc with
         | SExpr { edesc = EInlineAsm ia; _ } ->
             if ia.ia_outputs <> [] || ia.ia_inputs <> [] || ia.ia_clobbers <> [] then
               error st.spos "asm in a naked function cannot have operands or clobbers"
         | _ ->
             error st.spos "a naked function body may contain only asm statements")
      fd.fbody
  end;
  let param_slots =
    List.mapi
      (fun index p ->
         let slot = new_slot ctx in
         let pname = if p.pself then "self" else p.pname in
         let is_boxed_capture =
           index < capture_count
           && (match List.nth_opt capture_boxed index with Some true -> true | _ -> false)
         in
         if is_boxed_capture then
           declare_slot ctx p.ppos pname slot p.pmutable ~boxed:true ()
         else if p.pmutable && box_mutable_locals then begin
           let box_slot = new_slot ctx in
           declare_slot ctx p.ppos pname box_slot p.pmutable ~boxed:true ();
           emit ctx (BoxNew (box_slot, slot))
         end else begin
           declare_slot ctx p.ppos pname slot p.pmutable ();
           let ptype =
             if p.pself then
               match self_record with
               | Some re -> TNamed (re.re_name, [])
               | None -> p.ptype
             else p.ptype
           in
           if ptype <> TInfer then begin
             Hashtbl.replace ctx.slot_types slot ptype;
             Hashtbl.replace ctx.slot_declared slot ptype
           end
         end;
         slot)
      fd.fparams
  in
  if block_has_concurrently fd.fbody then begin
    let g = new_slot ctx in
    emit ctx (Builtin (g, "_runtime_task_group_new", []));
    ctx.task_group <- Some g
  end;
  lower_block ctx fd.fbody;
  emit_join_tasks_raw ctx;
  (match ctx.task_group with
   | Some _ -> emit_check_throw ctx
   | None -> ());
  emit ctx (Return None);
  (match ctx.rethrow_label with
   | Some l ->
       emit ctx (Label l);
       emit_join_tasks_raw ctx;
       emit ctx (Rethrow)
   | None -> ());
  let xbody = List.rev ctx.code in
  let kinds = infer_slot_kinds info ctx.slot_declared (max 1 ctx.nslots) xbody in
  let ret_kind =
    match fd.fret with
    | Some ty -> scalar_kind_of_typ ty
    | None -> SKUnknown
  in
  let all_names =
    List.map (fun p -> if p.pself then "self" else p.pname) fd.fparams
  in
  let rec drop n xs =
    if n <= 0 then xs else match xs with [] -> [] | _ :: rest -> drop (n - 1) rest
  in
  {
    xname = fd.fname;
    xparams = param_slots;
    xnslots = max 1 ctx.nslots;
    xbody;
    xpos = fd.fpos;
    xslot_kinds = kinds;
    xret_kind = ret_kind;
    xcapture_count = capture_count;
    xparam_names = drop capture_count all_names;
    xnaked = fd.fnaked;
  }

let rec infer_const_expr_type info env e =
  match e.edesc with
  | ELit (LInt _) -> Some (TBasic "integer")
  | ELit (LFloat _) -> Some (TBasic "float")
  | ELit (LBool _) -> Some (TBasic "boolean")
  | ELit (LChar _) -> Some (TBasic "character")
  | ELit (LString _ | LRawString _) -> Some (TBasic "string")
  | EVar n ->
      (match Hashtbl.find_opt env n with
       | Some t -> t
       | None ->
           (match Hashtbl.find_opt info.constants n with
            | Some (Some t, _, _) -> Some t
            | _ -> None))
  | EAs (_, ty) -> Some ty
  | EChannelNew (elem, dir) -> Some (TChannel (elem, dir))
  | EInlineAsm _ -> Some (TBasic "unit")
  | EUnary (op, a) ->
      (match op with
       | "not" -> Some (TBasic "boolean")
       | "~" -> Some (TBasic "integer")
       | "-" | "+" -> infer_const_expr_type info env a
       | _ -> None)
  | EBinary (op, a, b) ->
      (match op with
       | "==" | "!=" | "<" | "<=" | ">" | ">=" | "and" | "or" | "in" ->
           Some (TBasic "boolean")
       | "+" | "-" | "*" | "/" | "%" ->
           let ta = infer_const_expr_type info env a in
           let tb = infer_const_expr_type info env b in
           (match ta, tb with
            | Some (TBasic "integer"), Some (TBasic "integer") -> Some (TBasic "integer")
            | Some (TBasic "float"), Some (TBasic "float") -> Some (TBasic "float")
            | Some (TBasic "string"), Some (TBasic "string") when op = "+" ->
                Some (TBasic "string")
            | _ -> None)
       | "&" | "|" | "^" | "<<" | ">>" -> Some (TBasic "integer")
       | _ -> None)
  | ECall ({ edesc = EVar n; _ }, _) ->
      (match Hashtbl.find_opt info.funcs n with
       | Some fd -> (match fd.fret with Some t when t <> TInfer -> Some t | _ -> None)
       | None -> None)
  | _ -> None

let infer_constant_types (info : info) =
  let env = Hashtbl.create 17 in
  let order =
    List.map
      (fun (name, declared, expr, pos) ->
         let ty =
           match declared with
           | Some _ -> declared
           | None -> infer_const_expr_type info env expr
         in
         Hashtbl.replace env name ty;
         Hashtbl.replace info.constants name (ty, expr, pos);
         (name, ty, expr, pos))
      info.constant_order
  in
  { info with constant_order = order }

let rec const_refs_expr info acc e =
  match e.edesc with
  | EVar n ->
      if Hashtbl.mem info.constants n then (n, e.epos) :: acc else acc
  | ELit (LString frags) ->
      List.fold_left
        (fun acc frag ->
           match frag with
           | SLit _ -> acc
           | SInterp sub -> const_refs_expr info acc sub)
        acc frags
  | ELit _ | EUnit | ESelf -> acc
  | EUnary (_, a) | EIs (a, _) | EAs (a, _) -> const_refs_expr info acc a
  | EBinary (_, a, b) | ERange (a, b, _) ->
      const_refs_expr info (const_refs_expr info acc a) b
  | ECall (callee, args) ->
      let acc =
        match callee.edesc with
        | EVar _ -> acc
        | _ -> const_refs_expr info acc callee
      in
      List.fold_left (fun acc a -> const_refs_expr info acc a.arg_value) acc args
  | EMethodCall (recv, _, args) ->
      let acc = const_refs_expr info acc recv in
      List.fold_left (fun acc a -> const_refs_expr info acc a.arg_value) acc args
  | EMember (recv, _) -> const_refs_expr info acc recv
  | EIndex (target, index) ->
      const_refs_expr info (const_refs_expr info acc target) index
  | ESlice (target, start, stop) ->
      let acc = const_refs_expr info acc target in
      let acc =
        match start with
        | StartOmitted -> acc
        | StartFrom e -> const_refs_expr info acc e
      in
      (match stop with
       | StopOmitted -> acc
       | StopUntil e | StopThrough e -> const_refs_expr info acc e)
  | EList xs | ETuple xs ->
      List.fold_left (fun acc x -> const_refs_expr info acc x) acc xs
  | EMap pairs ->
      List.fold_left
        (fun acc (k, v) ->
           const_refs_expr info (const_refs_expr info acc k) v)
        acc pairs
  | EAnonFunc _ | EChannelNew _ -> acc
  | EInlineAsm ia ->
      List.fold_left (fun acc op -> const_refs_expr info acc op.ao_expr) acc
        (ia.ia_outputs @ ia.ia_inputs)

let lower_constants (info : info) =
  let ctx = make_ctx info ~fname:"$init" ~type_params:[] () in
  let defined = Hashtbl.create 17 in
  List.iter
    (fun (name, _ty, expr, pos) ->
       (match Hashtbl.find_opt info.constant_modules name with
        | Some mname -> ctx.imports <- imports_for_module info (Some mname)
        | None -> ctx.imports <- info.imports);
       let refs = List.rev (const_refs_expr info [] expr) in
       List.iter
         (fun (rname, _rpos) ->
            if rname = name then
              error pos (Printf.sprintf "constant `%s` cannot refer to itself" name)
            else if not (Hashtbl.mem defined rname) then
              error pos
                (Printf.sprintf
                   "constant `%s` refers to `%s` before it is defined; move `%s` before `%s`"
                   name rname rname name))
         refs;
       let slot = lower_expr ctx expr in
       emit ctx (SetGlobal (name, slot));
       Hashtbl.replace defined name ())
    info.constant_order;
  (max 1 ctx.nslots, List.rev ctx.code)

let lower_program ?(require_main = true) (prog : Ast.program) : Xir.program =
  let info = infer_constant_types (collect_info prog) in
  let fd_list : Ast.func_decl list =
    List.filter_map
      (function DFunction fd -> Some fd | _ -> None)
      prog.declarations
  in
  let method_functions =
    List.concat_map
      (function
        | DRecord rd ->
            let re = Hashtbl.find info.records rd.rec_name in
            List.map
              (fun (m : func_decl) ->
                 lower_function info ~self_record:re
                   { m with fname = rd.rec_name ^ "#" ^ m.fname })
              rd.rec_methods
        | _ -> [])
      prog.declarations
  in
  let functions_rev = ref [] in
  List.iter
    (fun fd -> functions_rev := lower_function info fd :: !functions_rev)
    fd_list;
  List.iter
    (fun f -> functions_rev := f :: !functions_rev)
    method_functions;
  let rec drain_extras () =
    match info.extra_functions with
    | [] -> ()
    | (fd, ncap, cboxed) :: rest ->
        info.extra_functions <- rest;
        let f = lower_function info ~capture_count:ncap ~capture_boxed:cboxed fd in
        functions_rev := f :: !functions_rev;
        drain_extras ()
  in
  drain_extras ();
  let functions = List.rev !functions_rev in
  if require_main then begin
    if not (Hashtbl.mem info.funcs "main") then
      error { line = 1; col = 1 } "the program needs a `main` function";
    let main_fd = Hashtbl.find info.funcs "main" in
    if main_fd.fparams <> [] then
      error main_fd.fpos "`main` must not take parameters; use `argument_integer` to read command-line arguments"
  end;
  let init_slots, init_body = lower_constants info in
  let global_asm =
    List.filter_map
      (function DGlobalAsm (t, _) -> Some t | _ -> None)
      prog.declarations
  in
  {
    functions;
    globals = List.map (fun (n, _, _, _) -> n) info.constant_order;
    global_kinds =
      List.map
        (fun (_, ty, _, _) ->
           match ty with Some t -> scalar_kind_of_typ t | None -> SKUnknown)
        info.constant_order;
    init_slots;
    init_body;
    records = info.records_meta;
    choices = info.choices_meta;
    global_asm;
    main_name = if Hashtbl.mem info.funcs "main" then "main" else "";
  }
