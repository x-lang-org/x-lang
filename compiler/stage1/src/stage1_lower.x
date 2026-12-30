// X stage1 self-hosting compiler: lowering from AST to XIR (module stage1_lower)
//
// A from-scratch X port of compiler/lib/lower.ml operating on the stage1 AST
// (stage1_ast) and producing XIR values from stage1_xir.  The port mirrors
// OCaml's slot allocation, label numbering, function/record/choice ordering
// and error diagnostics as closely as possible so that `x xir` dumps can be
// compared byte-for-byte between the OCaml compiler and this module.
//
// Public API:
//   stage1_lower_lower_program(program) -> Stage1XirProgram
//       throws Stage1LowerError (message, 1-based line, 1-based column) on
//       the first semantic error, like the OCaml lowerer's Ast.Error.
//   stage1_lower_lower_program_result(program)
//       -> Result<Stage1XirProgram, Stage1LowerError>
//
// Inline assembly (`asm`/`naked_asm`) and top-level `asm` declarations are
// lowered like OCaml lower.ml's EInlineAsm / DGlobalAsm.
//
// Native `__x_*` intrinsics: the module carries a pure-X table of the Stage 0
// `lower.ml` native intrinsics (68 entries plus `__x_linux_syscall`, total
// 69 `(name, arity, return_type)` triples) and lowers calls to them as
// internal `i_builtin` calls with the same name/arity, inferring integer /
// boolean / unit result slot kinds from the table (matching Stage 0
// `native_codegen.ml`'s intrinsic signatures).  The table is exposed through
// `stage1_lower_native_intrinsic_lookup(name)`.

module stage1_lower

import maps
import math
import stage1_ast
import stage1_xir

record Stage1LowerError {
    message: string,
    line: integer,
    column: integer,
}

record Stage1LowerRecordEntry {
    re_name: string,
    re_id: integer,
    re_type_params: [string],
    re_where: [Stage1AstWhereConstraint],
    re_fields: [Stage1AstFieldDecl],
    re_methods: {string: Stage1AstFuncDecl},
}

record Stage1LowerChoiceVariant {
    cv_name: string,
    cv_id: integer,
    cv_fields: [Stage1AstFieldDecl],
}

record Stage1LowerChoiceEntry {
    ce_name: string,
    ce_id: integer,
    ce_type_params: [string],
    ce_where: [Stage1AstWhereConstraint],
    ce_variants: {string: Stage1LowerChoiceVariant},
    ce_list: [Stage1LowerChoiceVariant],
}

record Stage1LowerConstEntry {
    co_name: string,
    co_type: Option<Stage1AstTyp>,
    co_expr: Stage1AstExpr,
    co_pos: Stage1AstPos,
}

record Stage1LowerExtraFunc {
    ex_fd: Stage1AstFuncDecl,
    ex_capture_count: integer,
    ex_capture_boxed: [boolean],
}

record Stage1LowerInfo {
    funcs: {string: Stage1AstFuncDecl},
    records: {string: Stage1LowerRecordEntry},
    choices: {string: Stage1LowerChoiceEntry},
    records_by_id: {integer: Stage1LowerRecordEntry},
    choices_by_id: {integer: Stage1LowerChoiceEntry},
    aliases: {string: Stage1AstTyp},
    newtypes: {string: Stage1AstTyp},
    constants: {string: Stage1LowerConstEntry},
    constant_order: [Stage1LowerConstEntry],
    imports: {string: string},
    module_imports: {string: {string: string}},
    constant_modules: {string: string},
    module_exports: {string: [string]},
    module_symbols: {string: [string]},
    type_ids: integer,
    decl_names: {string: Stage1AstPos},
    records_meta: [Stage1XirRecordMeta],
    choices_meta: [Stage1XirChoiceMeta],
    extra_functions: [Stage1LowerExtraFunc],
    lambda_counter: integer,
    interfaces: {string: boolean},
}

record Stage1LowerBinding {
    b_slot: integer,
    b_mutable: boolean,
    b_boxed: boolean,
}

record Stage1LowerLoopCtx {
    l_label: Option<string>,
    l_break: integer,
    l_continue: integer,
    l_id: integer,
}

record Stage1LowerTryCleanup {
    tc_id: integer,
    tc_finally: [Stage1AstStmt],
    tc_outer_handlers: [integer],
    tc_outer_loops: [integer],
}

record Stage1LowerScope {
    sc_items: [(string, Stage1LowerBinding)],
}

record Stage1LowerCtx {
    info: Stage1LowerInfo,
    nslots: integer,
    code: [Stage1XirInstr],
    next_label: integer,
    loops: [Stage1LowerLoopCtx],
    scopes: [Stage1LowerScope],
    slot_types: {integer: Stage1AstTyp},
    slot_declared: {integer: Stage1AstTyp},
    imports: {string: string},
    ret_type: Option<Stage1AstTyp>,
    fname: string,
    type_params: [string],
    where_bounds: [(string, Stage1AstTyp)],
    interfaces: {string: boolean},
    module_name: Option<string>,
    handlers: [integer],
    try_cleanups: [Stage1LowerTryCleanup],
    rethrow_label: Option<integer>,
    box_mutable_locals: boolean,
    in_naked: boolean,
    task_group: Option<integer>,
}

choice Stage1LowerRoot {
    root_var(name: string),
    root_self,
}

choice Stage1LowerInferred {
    ibottom,
    iknown(ty: Stage1AstTyp),
    itop,
}

record Stage1LowerParamSpec {
    ps_name: string,
    ps_type: Stage1AstTyp,
    ps_default: Option<Stage1AstExpr>,
}

record Stage1LowerFieldInfo {
    fi_record_id: integer,
    fi_index: integer,
    fi_type: Stage1AstTyp,
}

// ---------------------------------------------------------------- builtin tables

constant STAGE1_LOWER_FIXED_BUILTIN_NAMES: [string] = [
    "print",
    "write_string",
    "clock_seconds",
    "format_fixed",
    "sqrt",
    "string",
    "new_string_builder",
    "StringBuilder",
    "argument_integer",
    "argument_string",
    "read_stdin_all",
    "abs",
    "parse_integer",
    "length",
    "exit_program",
    "_runtime_fail",
    "_runtime_parse_float",
    "_runtime_format_scientific",
    "_runtime_format_fixed",
    "_runtime_math_floor",
    "_runtime_math_ceil",
    "_runtime_math_round",
    "_runtime_math_trunc",
    "_runtime_math_pow",
    "_runtime_math_exp",
    "_runtime_math_log",
    "_runtime_math_log10",
    "_runtime_math_sin",
    "_runtime_math_cos",
    "_runtime_math_tan",
    "_runtime_math_asin",
    "_runtime_math_acos",
    "_runtime_math_atan",
    "_runtime_math_atan2",
    "_runtime_math_hypot",
    "_runtime_math_is_nan",
    "_runtime_math_is_finite",
    "_runtime_math_is_infinite",
    "_runtime_math_wrapping_add",
    "_runtime_math_wrapping_sub",
    "_runtime_math_wrapping_mul",
    "_runtime_math_wrapping_negate",
    "_runtime_bytes_new",
    "_runtime_bytes_from_string",
    "_runtime_bytes_to_string",
    "_runtime_bytes_length",
    "_runtime_bytes_copy",
    "_runtime_bytes_clear",
    "_runtime_bytes_get",
    "_runtime_bytes_set",
    "_runtime_bytes_append_byte",
    "_runtime_bytes_append_bytes",
    "_runtime_bytes_append_string",
    "_runtime_bytes_slice",
]

constant STAGE1_LOWER_MUTATING_METHODS: [string] = [
    "push",
    "pop",
    "clear",
    "append",
    "append_string",
    "append_integer",
    "append_char",
    "append_byte",
    "send",
    "receive",
    "set",
]

constant STAGE1_LOWER_RUNTIME_BUILTIN_ARITIES: [(string, integer)] = [
    ("_runtime_unicode_category", 1),
    ("_runtime_unicode_is_whitespace", 1),
    ("_runtime_unicode_to_upper", 1),
    ("_runtime_unicode_to_lower", 1),
    ("_runtime_unicode_upper_text", 1),
    ("_runtime_unicode_lower_text", 1),
    ("_runtime_unicode_case_fold_text", 1),
    ("_runtime_binary_f32_bits_from_double", 1),
    ("_runtime_binary_f32_from_bits", 1),
    ("_runtime_binary_f64_bits_from_double", 1),
    ("_runtime_binary_f64_from_bits", 1),
    ("_runtime_io_stdin", 0),
    ("_runtime_io_stdout", 0),
    ("_runtime_io_stderr", 0),
    ("_runtime_io_read", 2),
    ("_runtime_io_write", 2),
    ("_runtime_io_flush", 1),
    ("_runtime_io_close", 1),
    ("_runtime_io_is_closed", 1),
    ("_runtime_io_read_line", 1),
    ("_runtime_io_seek", 3),
    ("_runtime_io_tell", 1),
    ("_runtime_io_eof", 1),
    ("_runtime_io_error", 1),
    ("_runtime_io_clear_error", 1),
    ("_runtime_io_ungetc", 2),
    ("_runtime_fs_open", 2),
    ("_runtime_fs_read_all", 1),
    ("_runtime_fs_write_all", 3),
    ("_runtime_fs_exists", 1),
    ("_runtime_fs_metadata", 1),
    ("_runtime_fs_list_directory", 1),
    ("_runtime_fs_create_directory", 1),
    ("_runtime_fs_create_directories", 1),
    ("_runtime_fs_remove_file", 1),
    ("_runtime_fs_remove_directory", 1),
    ("_runtime_fs_rename", 2),
    ("_runtime_fs_temp_directory", 0),
    ("_runtime_os_program_name", 0),
    ("_runtime_os_arguments", 0),
    ("_runtime_os_environment", 1),
    ("_runtime_os_set_environment", 2),
    ("_runtime_os_remove_environment", 1),
    ("_runtime_os_current_directory", 0),
    ("_runtime_os_change_directory", 1),
    ("_runtime_os_home_directory", 0),
    ("_runtime_os_executable_path", 0),
    ("_runtime_os_process_id", 0),
    ("_runtime_os_platform_info", 0),
    ("_runtime_os_exit", 1),
    ("_runtime_time_monotonic_ns", 0),
    ("_runtime_time_wall_ns", 0),
    ("_runtime_time_sleep_ns", 1),
    ("_runtime_time_utc_parts", 1),
    ("_runtime_time_local_parts", 1),
    ("_runtime_process_run", 4),
    ("_runtime_process_shell", 1),
    ("_runtime_thread_current_id", 0),
    ("_runtime_thread_yield", 0),
    ("_runtime_thread_available_parallelism", 0),
    ("_runtime_sync_new_mutex", 0),
    ("_runtime_sync_new_rwlock", 0),
    ("_runtime_sync_new_atomic_integer", 1),
    ("_runtime_sync_new_atomic_boolean", 1),
    ("_runtime_sync_new_wait_group", 0),
    ("_runtime_sync_new_once", 0),
    ("_runtime_sync_destroy", 1),
    ("_runtime_sync_mutex_lock", 1),
    ("_runtime_sync_mutex_try_lock", 1),
    ("_runtime_sync_mutex_unlock", 1),
    ("_runtime_sync_rwlock_read_lock", 1),
    ("_runtime_sync_rwlock_write_lock", 1),
    ("_runtime_sync_rwlock_try_read_lock", 1),
    ("_runtime_sync_rwlock_try_write_lock", 1),
    ("_runtime_sync_rwlock_read_unlock", 1),
    ("_runtime_sync_rwlock_write_unlock", 1),
    ("_runtime_sync_atomic_int_load", 2),
    ("_runtime_sync_atomic_int_store", 3),
    ("_runtime_sync_atomic_int_add", 3),
    ("_runtime_sync_atomic_int_swap", 3),
    ("_runtime_sync_atomic_int_compare_exchange", 4),
    ("_runtime_sync_atomic_bool_load", 2),
    ("_runtime_sync_atomic_bool_store", 3),
    ("_runtime_sync_atomic_bool_swap", 3),
    ("_runtime_sync_atomic_bool_compare_exchange", 4),
    ("_runtime_sync_wg_add", 2),
    ("_runtime_sync_wg_done", 1),
    ("_runtime_sync_wg_wait", 1),
    ("_runtime_sync_once_begin", 1),
    ("_runtime_sync_once_finish", 1),
    ("_runtime_signal_watch", 1),
    ("_runtime_signal_raise", 1),
    ("_runtime_signal_pending", 1),
    ("_runtime_signal_take", 1),
    ("_runtime_signal_ignore", 1),
    ("_runtime_signal_default", 1),
    ("_runtime_crypto_random_bytes", 1),
    ("_runtime_x509_system_roots", 0),
    ("_runtime_net_parse_ip", 1),
    ("_runtime_net_resolve", 2),
    ("_runtime_net_tcp_connect", 3),
    ("_runtime_net_tcp_listen", 4),
    ("_runtime_net_tcp_accept", 1),
    ("_runtime_net_tcp_read", 2),
    ("_runtime_net_tcp_write", 2),
    ("_runtime_net_close", 1),
    ("_runtime_net_shutdown_write", 1),
    ("_runtime_net_shutdown", 2),
    ("_runtime_net_set_timeout", 2),
    ("_runtime_net_udp_bind", 3),
    ("_runtime_net_udp_send_to", 5),
    ("_runtime_net_udp_receive_from", 2),
    ("_runtime_channel_can_receive", 1),
    ("_runtime_channel_can_send", 1),
    ("_runtime_channel_add_receive_offer", 1),
    ("_runtime_channel_remove_receive_offer", 1),
    ("_runtime_wait_channel_change", 0),
    ("_runtime_task_group_new", 0),
    ("_runtime_task_spawn", 2),
    ("_runtime_task_join_all", 1),
    ("_runtime_math_nan", 0),
    ("_runtime_math_acosh", 1),
    ("_runtime_math_asinh", 1),
    ("_runtime_math_atanh", 1),
    ("_runtime_math_cbrt", 1),
    ("_runtime_math_cosh", 1),
    ("_runtime_math_erf", 1),
    ("_runtime_math_erfc", 1),
    ("_runtime_math_exp2", 1),
    ("_runtime_math_expm1", 1),
    ("_runtime_math_lgamma", 1),
    ("_runtime_math_log1p", 1),
    ("_runtime_math_log2", 1),
    ("_runtime_math_logb", 1),
    ("_runtime_math_nearbyint", 1),
    ("_runtime_math_rint", 1),
    ("_runtime_math_sinh", 1),
    ("_runtime_math_tanh", 1),
    ("_runtime_math_tgamma", 1),
    ("_runtime_math_sinpi", 1),
    ("_runtime_math_cospi", 1),
    ("_runtime_math_tanpi", 1),
    ("_runtime_math_asinpi", 1),
    ("_runtime_math_acospi", 1),
    ("_runtime_math_atanpi", 1),
    ("_runtime_math_exp10", 1),
    ("_runtime_math_exp10m1", 1),
    ("_runtime_math_exp2m1", 1),
    ("_runtime_math_log10p1", 1),
    ("_runtime_math_log2p1", 1),
    ("_runtime_math_logp1", 1),
    ("_runtime_math_roundeven", 1),
    ("_runtime_math_rsqrt", 1),
    ("_runtime_math_canonicalize", 1),
    ("_runtime_math_nextup", 1),
    ("_runtime_math_nextdown", 1),
    ("_runtime_math_is_normal", 1),
    ("_runtime_fenv_test", 1),
    ("_runtime_fenv_clear", 1),
    ("_runtime_fenv_raise", 1),
    ("_runtime_fenv_getround", 0),
    ("_runtime_fenv_setround", 1),
    ("_runtime_fenv_hold", 0),
    ("_runtime_fenv_update", 1),
    ("_runtime_fenv_getenv", 0),
    ("_runtime_fenv_setenv", 1),
    ("_runtime_fenv_updateenv", 1),
    ("_runtime_fenv_fesetexcept", 1),
    ("_runtime_fenv_getexceptflag", 2),
    ("_runtime_fenv_setexceptflag", 2),
    ("_runtime_fenv_testexceptflag", 2),
    ("_runtime_fenv_getmode", 0),
    ("_runtime_fenv_setmode", 1),
    ("_runtime_fenv_dec_getround", 0),
    ("_runtime_fenv_dec_setround", 1),
    ("_runtime_bits_leading_zeros", 1),
    ("_runtime_bits_add_width", 3),
    ("_runtime_bits_sub_width", 3),
    ("_runtime_bits_mul_width", 3),
    ("_runtime_bits_div_width", 3),
    ("_runtime_bits_trailing_zeros", 1),
    ("_runtime_bits_count_ones", 1),
    ("_runtime_bits_bit_width", 1),
    ("_runtime_bits_has_single_bit", 1),
    ("_runtime_bits_bit_floor", 1),
    ("_runtime_bits_bit_ceil", 1),
    ("_runtime_bits_rotate_left", 2),
    ("_runtime_bits_rotate_right", 2),
    ("_runtime_bits_reverse_bits", 1),
    ("_runtime_bits_reverse_bytes", 1),
    ("_runtime_bits_first_leading_zero", 1),
    ("_runtime_bits_first_leading_one", 1),
    ("_runtime_bits_first_trailing_zero", 1),
    ("_runtime_bits_first_trailing_one", 1),
    ("_runtime_bits_leading_ones", 1),
    ("_runtime_bits_trailing_ones", 1),
    ("_runtime_bits_leading_zeros_width", 2),
    ("_runtime_bits_trailing_zeros_width", 2),
    ("_runtime_bits_count_ones_width", 2),
    ("_runtime_bits_bit_width_width", 2),
    ("_runtime_math_is_signaling", 1),
    ("_runtime_math_maximum", 2),
    ("_runtime_math_minimum", 2),
    ("_runtime_math_maximum_mag", 2),
    ("_runtime_math_minimum_mag", 2),
    ("_runtime_math_totalorder", 2),
    ("_runtime_math_totalordermag", 2),
    ("_runtime_math_round_mode", 2),
    ("_runtime_math_quantize", 2),
    ("_runtime_math_quantum", 1),
    ("_runtime_math_samequantum", 2),
    ("_runtime_math_llquantexp", 1),
    ("_runtime_math_add", 2),
    ("_runtime_math_sub", 2),
    ("_runtime_math_mul", 2),
    ("_runtime_math_div", 2),
    ("_runtime_math_ilogb", 1),
    ("_runtime_math_llogb", 1),
    ("_runtime_math_lrint", 1),
    ("_runtime_math_llrint", 1),
    ("_runtime_math_lround", 1),
    ("_runtime_math_llround", 1),
    ("_runtime_math_fpclassify", 1),
    ("_runtime_math_signbit", 1),
    ("_runtime_math_inf", 1),
    ("_runtime_math_frexp_frac", 1),
    ("_runtime_math_frexp_exp", 1),
    ("_runtime_math_modf_frac", 1),
    ("_runtime_math_modf_int", 1),
    ("_runtime_math_copysign", 2),
    ("_runtime_math_fmod", 2),
    ("_runtime_math_remainder", 2),
    ("_runtime_math_nextafter", 2),
    ("_runtime_math_nexttoward", 2),
    ("_runtime_math_fdim", 2),
    ("_runtime_math_powr", 2),
    ("_runtime_math_atan2pi", 2),
    ("_runtime_math_ldexp", 2),
    ("_runtime_math_rootn", 2),
    ("_runtime_math_pown", 2),
    ("_runtime_math_compoundn", 2),
    ("_runtime_math_remquo_rem", 2),
    ("_runtime_math_remquo_quo", 2),
    ("_runtime_math_fma", 3),
    ("_runtime_process_spawn", 3),
    ("_runtime_process_spawn_ex", 4),
    ("_runtime_process_id", 1),
    ("_runtime_process_read_stdout", 2),
    ("_runtime_process_read_stderr", 2),
    ("_runtime_process_write_stdin", 2),
    ("_runtime_process_close_stdin", 1),
    ("_runtime_process_wait", 1),
    ("_runtime_process_try_wait", 1),
    ("_runtime_process_kill", 1),
    ("_runtime_process_kill_tree", 1),
    ("_runtime_process_group_leader", 1),
    ("_runtime_process_signal_group", 2),
    ("_runtime_process_setpgid", 2),
    ("_runtime_process_destroy", 1),
    ("_runtime_thread_spawn", 1),
    ("_runtime_thread_spawn_with_stack", 2),
    ("_runtime_thread_join", 1),
    ("_runtime_thread_is_finished", 1),
    ("_runtime_thread_detach", 1),
    ("_runtime_sync_new_condvar", 0),
    ("_runtime_sync_condvar_wait", 2),
    ("_runtime_sync_condvar_wait_timeout", 3),
    ("_runtime_sync_condvar_notify_one", 1),
    ("_runtime_sync_condvar_notify_all", 1),
    ("_runtime_sync_fence", 1),
    ("_runtime_sync_atomic_int_sub", 3),
    ("_runtime_sync_atomic_int_and", 3),
    ("_runtime_sync_atomic_int_or", 3),
    ("_runtime_sync_atomic_int_xor", 3),
    ("_runtime_fs_symlink", 2),
    ("_runtime_fs_readlink", 1),
    ("_runtime_fs_hard_link", 2),
    ("_runtime_fs_lstat", 1),
    ("_runtime_fs_chmod", 2),
    ("_runtime_fs_utime", 3),
    ("_runtime_fs_truncate", 2),
    ("_runtime_fs_canonicalize", 1),
    ("_runtime_fs_absolute", 1),
    ("_runtime_os_hostname", 0),
    ("_runtime_os_parent_process_id", 0),
    ("_runtime_os_page_size", 0),
    ("_runtime_os_user_cache_directory", 0),
    ("_runtime_os_user_config_directory", 0),
    ("_runtime_os_environ", 0),
    ("_runtime_os_user_id", 0),
    ("_runtime_os_effective_user_id", 0),
    ("_runtime_os_group_id", 0),
    ("_runtime_os_effective_group_id", 0),
    ("_runtime_os_groups", 0),
    ("_runtime_gc_stats", 0),
    ("_runtime_gc_pause_durations", 0),
    ("_runtime_gc_pause_ends", 0),
    ("_runtime_gc_collect", 0),
    ("_runtime_gc_set_percent", 1),
    ("_runtime_gc_set_memory_limit", 1),
    ("_runtime_os_dlopen", 1),
    ("_runtime_os_dlsym", 2),
    ("_runtime_os_dlclose", 1),
    ("_runtime_raw_syscall", 7),
    ("_runtime_posix_errno", 0),
    ("_runtime_c_version_check", 2),
    ("_runtime_posix_mmap", 3),
    ("_runtime_posix_munmap", 1),
    ("_runtime_posix_mem_read", 3),
    ("_runtime_posix_mem_write", 3),
    ("_runtime_posix_msync", 4),
    ("_runtime_posix_madvise", 4),
    ("_runtime_posix_mprotect", 4),
    ("_runtime_posix_mremap", 2),
    ("_runtime_posix_mincore", 3),
    ("_runtime_posix_openat", 4),
    ("_runtime_posix_close", 1),
    ("_runtime_posix_read", 2),
    ("_runtime_posix_write", 2),
    ("_runtime_posix_pread", 3),
    ("_runtime_posix_pwrite", 3),
    ("_runtime_posix_fsync", 1),
    ("_runtime_posix_fdatasync", 1),
    ("_runtime_posix_sync", 0),
    ("_runtime_posix_syncfs", 1),
    ("_runtime_posix_kill", 2),
    ("_runtime_posix_memfd_create", 2),
    ("_runtime_posix_getrlimit", 1),
    ("_runtime_posix_setrlimit", 2),
    ("_runtime_posix_getrusage", 1),
    ("_runtime_posix_uname", 0),
    ("_runtime_posix_tcgetattr", 1),
    ("_runtime_posix_tcsetattr", 3),
    ("_runtime_posix_tcgetpgrp", 1),
    ("_runtime_posix_tcsetpgrp", 2),
    ("_runtime_posix_getpeername", 1),
    ("_runtime_posix_getsockopt", 4),
    ("_runtime_posix_setsockopt", 4),
    ("_runtime_posix_poll", 3),
    ("_runtime_posix_sigprocmask", 3),
    ("_runtime_posix_sigaction", 3),
    ("_runtime_posix_signalfd", 4),
    ("_runtime_posix_sigaltstack", 2),
    ("_runtime_posix_dl_iterate_phdr", 0),
    ("_runtime_posix_prctl", 5),
    ("_runtime_posix_ptrace", 4),
    ("_runtime_posix_perf_event_open", 5),
    ("_runtime_posix_sched_getaffinity", 2),
    ("_runtime_linux_iouring_setup", 1),
    ("_runtime_linux_iouring_enter", 4),
    ("_runtime_linux_iouring_register", 3),
    ("_runtime_linux_iouring_close", 1),
    ("_runtime_win_get_last_error", 0),
    ("_runtime_win_set_last_error", 1),
    ("_runtime_win_process_heap", 0),
    ("_runtime_win_close_handle", 1),
    ("_runtime_win_is_processor_feature_present", 1),
    ("_runtime_win_get_console_mode", 1),
    ("_runtime_win_set_console_mode", 2),
    ("_runtime_win_console_cp", 1),
    ("_runtime_win_set_console_cp", 2),
    ("_runtime_win_set_cursor_position", 3),
    ("_runtime_win_set_text_attribute", 2),
    ("_runtime_win_fill_console", 6),
    ("_runtime_win_write_console", 2),
    ("_runtime_win_read_console", 2),
    ("_runtime_win_volume_label", 1),
    ("_runtime_win_rename", 3),
    ("_runtime_win_file_info", 3),
    ("_runtime_win_pipe_wait", 2),
    ("_runtime_win_get_regs", 0),
    ("_runtime_win_peb", 0),
    ("_runtime_win_teb", 0),
    ("_runtime_win_system_directory", 0),
    ("_runtime_win_reg_query", 2),
    ("_runtime_cpu_feature_detected", 1),
    ("_runtime_ffi_load", 1),
    ("_runtime_ffi_lookup", 2),
    ("_runtime_ffi_lookup_ordinal", 2),
    ("_runtime_ffi_close", 1),
    ("_runtime_ffi_call0", 1),
    ("_runtime_ffi_call1", 2),
    ("_runtime_ffi_call2", 3),
    ("_runtime_ffi_call3", 4),
    ("_runtime_ffi_call4", 5),
    ("_runtime_ffi_call5", 6),
    ("_runtime_ffi_call6", 7),
    ("_runtime_ffi_call7", 8),
    ("_runtime_ffi_call8", 9),
    ("_runtime_backtrace_addresses", 2),
    ("_runtime_backtrace_symbolize", 1),
    ("_runtime_backtrace_capture", 1),
    ("_runtime_socket_open", 3),
    ("_runtime_socket_close", 1),
    ("_runtime_socket_bind", 3),
    ("_runtime_socket_connect", 3),
    ("_runtime_socket_listen", 2),
    ("_runtime_socket_accept", 1),
    ("_runtime_socket_send", 2),
    ("_runtime_socket_recv", 2),
    ("_runtime_socket_sendto", 4),
    ("_runtime_socket_recvfrom", 2),
    ("_runtime_socket_get_option", 4),
    ("_runtime_socket_set_option", 4),
    ("_runtime_socket_set_option_int", 4),
    ("_runtime_socket_get_option_int", 3),
    ("_runtime_socket_pair", 1),
    ("_runtime_net_unix_socket", 1),
    ("_runtime_net_unix_bind", 2),
    ("_runtime_net_unix_connect", 2),
    ("_runtime_net_unix_listen", 2),
    ("_runtime_net_unix_accept", 1),
    ("_runtime_net_unix_socketpair", 1),
    ("_runtime_net_unix_sendto", 3),
    ("_runtime_net_unix_recvfrom", 2),
    ("_runtime_net_dns_lookup", 2),
    ("_runtime_net_interfaces", 0),
    ("_runtime_profile_cpu_ns", 0),
    ("_runtime_profile_thread_ns", 0),
    ("_runtime_profile_reset", 0),
    ("_runtime_profile_record", 1),
    ("_runtime_profile_take", 0),
    ("_runtime_profile_take_raw", 0),
    ("_runtime_ffi_alloc", 1),
    ("_runtime_ffi_free", 1),
    ("_runtime_ffi_read", 2),
    ("_runtime_ffi_write", 2),
    ("_runtime_ffi_alloc_utf8", 1),
    ("_runtime_ffi_alloc_wide", 1),
    ("_runtime_ffi_read_utf8", 2),
    ("_runtime_ffi_read_wide", 2),
    ("_runtime_mem_alloc", 1),
    ("_runtime_mem_free", 1),
    ("_runtime_mem_read", 2),
    ("_runtime_mem_write", 2),
    ("_runtime_mem_read_cstr", 1),
    ("_runtime_mem_read_wstr", 1),
    ("_runtime_mem_write_cstr", 2),
    ("_runtime_mem_write_wstr", 2),
    ("_runtime_mem_alloc_wstr", 1),
    ("_runtime_mem_alloc_cstr", 1),
    ("_runtime_ffi_callback", 2),
    ("_runtime_ffi_callback_release", 1),
    ("_runtime_socket_getsockname", 1),
    ("_runtime_socket_getpeername", 1),
    ("_runtime_socket_address", 2),
    ("_runtime_socket_dup", 1),
    ("_runtime_io_from_fd", 1),
    ("_runtime_io_fd", 1),
    ("_runtime_filelock_open", 3),
    ("_runtime_filelock_unlock", 1),
    ("_runtime_filelock_is_open", 1),
    ("_runtime_pty_open", 0),
    ("_runtime_pty_spawn", 4),
    ("_runtime_pty_resize", 3),
    ("_runtime_pty_isatty", 1),
    ("_runtime_x86_cpuid", 2),
    ("_runtime_x86_rdtsc", 0),
    ("_runtime_x86_rdtscp", 0),
    ("_runtime_x86_rdrand", 1),
    ("_runtime_x86_rdseed", 1),
    ("_runtime_x86_get_mxcsr", 0),
    ("_runtime_x86_set_mxcsr", 1),
    ("_runtime_x86_xgetbv", 1),
    ("_runtime_x86_xsetbv", 2),
    ("_runtime_x86_clflush", 2),
    ("_runtime_x86_clflushopt", 2),
    ("_runtime_x86_clwb", 2),
    ("_runtime_x86_fxsave", 2),
    ("_runtime_x86_fxrstor", 2),
    ("_runtime_x86_xsave", 3),
    ("_runtime_x86_xsaveopt", 3),
    ("_runtime_x86_xsavec", 3),
    ("_runtime_x86_xsaves", 3),
    ("_runtime_x86_xrstor", 3),
    ("_runtime_x86_xrstors", 3),
    ("_runtime_x86_xbegin", 0),
    ("_runtime_x86_xend", 0),
    ("_runtime_x86_xtest", 0),
    ("_runtime_x86_xabort", 1),
    ("_runtime_x86_cmpxchg16b", 6),
    ("_runtime_x86_tile_loadconfig", 2),
    ("_runtime_x86_tile_storeconfig", 2),
    ("_runtime_x86_tile_release", 0),
    ("_runtime_x86_tile_zero", 1),
    ("_runtime_x86_tile_loadd", 4),
    ("_runtime_x86_tile_stored", 4),
    ("_runtime_x86_tile_dpbf16ps", 3),
    ("_runtime_x86_tile_dpfp16ps", 3),
    ("_runtime_x86_tile_dpbssd", 3),
    ("_runtime_x86_tile_dpbsud", 3),
    ("_runtime_x86_tile_dpbusd", 3),
    ("_runtime_x86_tile_dpbuud", 3),
    ("_runtime_builder_capacity", 1),
    ("_runtime_builder_reserve", 2),
    // Native-backend aliases and extra entries mirroring compiler/lib/lower.ml
    // (`_runtime_ffi_*` -> `_runtime_native_ffi_*`, `_runtime_mem_*` ->
    // `_runtime_native_mem_*`, plus the extended-arity FFI calls and
    // `_runtime_native_bytes_get` / `_runtime_native_mem_write_u32`).
    ("_runtime_native_ffi_load", 1),
    ("_runtime_native_ffi_lookup", 2),
    ("_runtime_native_ffi_lookup_ordinal", 2),
    ("_runtime_native_ffi_close", 1),
    ("_runtime_native_ffi_call0", 1),
    ("_runtime_native_ffi_call1", 2),
    ("_runtime_native_ffi_call2", 3),
    ("_runtime_native_ffi_call3", 4),
    ("_runtime_native_ffi_call4", 5),
    ("_runtime_native_ffi_call5", 6),
    ("_runtime_native_ffi_call6", 7),
    ("_runtime_native_ffi_call7", 8),
    ("_runtime_native_ffi_call8", 9),
    ("_runtime_native_ffi_alloc", 1),
    ("_runtime_native_ffi_free", 1),
    ("_runtime_native_ffi_read", 2),
    ("_runtime_native_ffi_write", 2),
    ("_runtime_native_ffi_alloc_utf8", 1),
    ("_runtime_native_ffi_alloc_wide", 1),
    ("_runtime_native_ffi_read_utf8", 2),
    ("_runtime_native_ffi_read_wide", 2),
    ("_runtime_native_mem_alloc", 1),
    ("_runtime_native_mem_free", 1),
    ("_runtime_native_mem_read", 2),
    ("_runtime_native_mem_write", 2),
    ("_runtime_native_mem_read_cstr", 1),
    ("_runtime_native_mem_read_wstr", 1),
    ("_runtime_native_mem_write_cstr", 2),
    ("_runtime_native_mem_write_wstr", 2),
    ("_runtime_native_mem_alloc_wstr", 1),
    ("_runtime_native_mem_alloc_cstr", 1),
    ("_runtime_native_ffi_callback", 2),
    ("_runtime_native_ffi_callback_release", 1),
    ("_runtime_native_bytes_get", 2),
    ("_runtime_native_ffi_call9", 10),
    ("_runtime_native_ffi_call10", 11),
    ("_runtime_native_ffi_call12", 13),
    ("_runtime_native_ffi_call15", 16),
    ("_runtime_native_ffi_call18", 19),
    ("_runtime_native_ffi_last_r2", 0),
    ("_runtime_native_mem_write_u32", 2),
]

// Native-backend intrinsics used by the pure-X native runtime
// (`compiler/lib/native_runtime.x`).  Mirrors `native_intrinsics` in
// `compiler/lib/lower.ml`: (name, arity, result type).  Result types are
// "integer", "boolean", "unit", "float" or "any"; the type inference below
// mirrors lower.ml (integer/boolean/unit set a static slot type, float/any
// stay unknown).  `__x_win_*` names are Win32 ANSI APIs lowered by the native
// backend to direct kernel32 imports; `__x_linux_syscall` takes
// (nr, a1..a6) and returns the raw syscall result.
constant STAGE1_LOWER_NATIVE_INTRINSICS: [(string, integer, string)] = [
    ("__x_addr_of", 1, "integer"),
    ("__x_ptr_of", 1, "any"),
    ("__x_tag", 1, "integer"),
    ("__x_payload", 1, "integer"),
    ("__x_unbox_int", 1, "integer"),
    ("__x_hi32", 1, "integer"),
    ("__x_lo32", 1, "integer"),
    ("__x_bits_to_float", 1, "float"),
    ("__x_sqrt_raw", 1, "float"),
    ("__x_float_abs", 1, "float"),
    ("__x_i64_to_float", 1, "float"),
    ("__x_i64_neg", 1, "integer"),
    ("__x_i64_not", 1, "integer"),
    ("__x_alloc", 1, "integer"),
    ("__x_load_s64", 2, "integer"),
    ("__x_store_s64", 3, "unit"),
    ("__x_load_u64v", 2, "any"),
    ("__x_store_u64v", 3, "unit"),
    ("__x_load_u8", 2, "integer"),
    ("__x_store_u8", 3, "unit"),
    ("__x_load_u32", 2, "integer"),
    ("__x_store_u32", 3, "unit"),
    ("__x_write_stdout", 2, "unit"),
    ("__x_write_stderr", 1, "unit"),
    ("__x_exit", 1, "unit"),
    ("__x_ctx_switch", 2, "unit"),
    ("__x_trampoline_addr", 0, "integer"),
    ("__x_invoke_closure_raw", 3, "any"),
    ("__x_state_addr", 1, "integer"),
    ("__x_bits_eq", 2, "boolean"),
    ("__x_char_of_int", 1, "any"),
    ("__x_i64_cmp", 2, "integer"),
    ("__x_ft_hi", 1, "integer"),
    ("__x_ft_lo", 1, "integer"),
    ("__x_rt_none", 0, "any"),
    ("__x_ft_to_ns", 1, "any"),
    ("__x_win_GetStdHandle", 1, "integer"),
    ("__x_win_WriteFile", 5, "integer"),
    ("__x_win_ReadFile", 5, "integer"),
    ("__x_win_CloseHandle", 1, "integer"),
    ("__x_win_SetHandleInformation", 3, "integer"),
    ("__x_win_GetLastError", 0, "integer"),
    ("__x_win_CreateFileA", 7, "integer"),
    ("__x_win_GetFileSize", 2, "integer"),
    ("__x_win_SetFilePointer", 4, "integer"),
    ("__x_win_SetEndOfFile", 1, "integer"),
    ("__x_win_DeleteFileA", 1, "integer"),
    ("__x_win_CreateDirectoryA", 2, "integer"),
    ("__x_win_RemoveDirectoryA", 1, "integer"),
    ("__x_win_GetFileAttributesA", 1, "integer"),
    ("__x_win_GetFileAttributesExA", 3, "integer"),
    ("__x_win_SetFileAttributesA", 2, "integer"),
    ("__x_win_SetFileTime", 4, "integer"),
    ("__x_win_GetFullPathNameA", 4, "integer"),
    ("__x_win_GetTempPathA", 2, "integer"),
    ("__x_win_CreateHardLinkA", 3, "integer"),
    ("__x_win_GetCurrentProcessId", 0, "integer"),
    ("__x_win_GetCommandLineA", 0, "integer"),
    ("__x_win_QueryPerformanceFrequency", 1, "integer"),
    ("__x_win_QueryPerformanceCounter", 1, "integer"),
    ("__x_win_GetSystemTimeAsFileTime", 1, "integer"),
    ("__x_win_SetCurrentDirectoryA", 1, "integer"),
    ("__x_win_GetModuleFileNameA", 3, "integer"),
    ("__x_win_FindFirstFileA", 2, "integer"),
    ("__x_win_FindNextFileA", 2, "integer"),
    ("__x_win_FindClose", 1, "integer"),
    ("__x_win_GetComputerNameA", 2, "integer"),
    ("__x_win_GetSystemInfo", 1, "integer"),
    ("__x_win_GetEnvironmentVariableA", 3, "integer"),
    ("__x_win_SetEnvironmentVariableA", 2, "integer"),
    ("__x_win_GetEnvironmentStringsA", 0, "integer"),
    ("__x_win_FreeEnvironmentStringsA", 1, "integer"),
    ("__x_win_CreateProcessA", 10, "integer"),
    ("__x_win_CreatePipe", 4, "integer"),
    ("__x_win_WaitForSingleObject", 2, "integer"),
    ("__x_win_GetExitCodeProcess", 2, "integer"),
    ("__x_win_TerminateProcess", 2, "integer"),
    ("__x_linux_syscall", 7, "integer"),
]

// ---------------------------------------------------------------- error helpers

function stage1_lower_fail(pos: Stage1AstPos, message: string) {
    throw Stage1LowerError(message: message, line: pos.line, column: pos.column)
}

function stage1_lower_fail_at(line: integer, column: integer, message: string) {
    throw Stage1LowerError(message: message, line: line, column: column)
}

// ---------------------------------------------------------------- small helpers

function stage1_lower_list_contains_string(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lower_is_asm_trim_char(ch: character) -> boolean {
    let code = ch as integer
    return code == 32 or code == 9 or code == 10 or code == 12 or code == 13
}

// Mirrors OCaml String.trim (space, tab, LF, form feed, CR).
function stage1_lower_trim_asm_string(text: string) -> string {
    let length = text.length()
    let mutable start = 0
    while start < length and stage1_lower_is_asm_trim_char(text[start]) {
        start += 1
    }
    let mutable stop = length
    while stop > start and stage1_lower_is_asm_trim_char(text[stop - 1]) {
        stop -= 1
    }
    if start >= stop then {
        return ""
    }
    return text[from start until stop]
}

function stage1_lower_list_contains_int(items: [integer], value: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lower_cons_string(head: string, tail: [string]) -> [string] {
    let mutable out: [string] = [head]
    let mutable i = 0
    while i < tail.length() {
        out.push(tail[i])
        i += 1
    }
    return out
}

function stage1_lower_cons_int(head: integer, tail: [integer]) -> [integer] {
    let mutable out: [integer] = [head]
    let mutable i = 0
    while i < tail.length() {
        out.push(tail[i])
        i += 1
    }
    return out
}

function stage1_lower_tail_int(items: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 1
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_lower_cons_loop(head: Stage1LowerLoopCtx, tail: [Stage1LowerLoopCtx]) -> [Stage1LowerLoopCtx] {
    let mutable out: [Stage1LowerLoopCtx] = [head]
    let mutable i = 0
    while i < tail.length() {
        out.push(tail[i])
        i += 1
    }
    return out
}

function stage1_lower_tail_loop(items: [Stage1LowerLoopCtx]) -> [Stage1LowerLoopCtx] {
    let mutable out: [Stage1LowerLoopCtx] = []
    let mutable i = 1
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_lower_cons_cleanup(head: Stage1LowerTryCleanup, tail: [Stage1LowerTryCleanup]) -> [Stage1LowerTryCleanup] {
    let mutable out: [Stage1LowerTryCleanup] = [head]
    let mutable i = 0
    while i < tail.length() {
        out.push(tail[i])
        i += 1
    }
    return out
}

function stage1_lower_tail_cleanup(items: [Stage1LowerTryCleanup]) -> [Stage1LowerTryCleanup] {
    let mutable out: [Stage1LowerTryCleanup] = []
    let mutable i = 1
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_lower_join_strings(items: [string], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(items[i])
        i += 1
    }
    return out.to_string()
}

function stage1_lower_string_compare(a: string, b: string) -> integer {
    let a_length = a.length()
    let b_length = b.length()
    let mutable limit = a_length
    if b_length < limit then {
        limit = b_length
    }
    let mutable i = 0
    while i < limit {
        let a_code = a[i] as integer
        let b_code = b[i] as integer
        if a_code < b_code then {
            return -1
        }
        if a_code > b_code then {
            return 1
        }
        i += 1
    }
    if a_length < b_length then {
        return -1
    }
    if a_length > b_length then {
        return 1
    }
    return 0
}

function stage1_lower_sort_strings(items: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    let mutable j = 1
    while j < out.length() {
        let key = out[j]
        let mutable k = j - 1
        while k >= 0 and stage1_lower_string_compare(out[k], key) > 0 {
            out[k + 1] = out[k]
            k -= 1
        }
        out[k + 1] = key
        j += 1
    }
    return out
}

function stage1_lower_string_lists_equal(xs: [string], ys: [string]) -> boolean {
    if xs.length() != ys.length() then {
        return false
    }
    let mutable i = 0
    while i < xs.length() {
        if xs[i] != ys[i] then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_lower_ascii_uppercase(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if code >= 97 and code <= 122 then {
            out.append_char((code - 32) as character)
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function stage1_lower_string_contains_char(text: string, ch: character) -> boolean {
    let mutable i = 0
    while i < text.length() {
        if text[i] == ch then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lower_first_dot(text: string) -> integer {
    let mutable i = 0
    while i < text.length() {
        if text[i] == '.' then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_lower_option_string_equal(a: Option<string>, b: Option<string>) -> boolean {
    when a is {
        Option.some(value: x) => {
            when b is {
                Option.some(value: y) => { return x == y }
                Option.none => { return false }
            }
        }
        Option.none => {
            when b is {
                Option.some(value: _y) => { return false }
                Option.none => { return true }
            }
        }
    }
    return false
}

function stage1_lower_option_typ_equal(a: Option<Stage1AstTyp>, b: Option<Stage1AstTyp>) -> boolean {
    when a is {
        Option.some(value: x) => {
            when b is {
                Option.some(value: y) => { return stage1_lower_typ_equal(x, y) }
                Option.none => { return false }
            }
        }
        Option.none => {
            when b is {
                Option.some(value: _y) => { return false }
                Option.none => { return true }
            }
        }
    }
    return false
}

// ---------------------------------------------------------------- type helpers

function stage1_lower_typ_basic(name: string) -> Stage1AstTyp {
    return Stage1AstTyp.basic(name: name)
}

function stage1_lower_typ_named(name: string) -> Stage1AstTyp {
    let mutable items: [Stage1AstTyp] = []
    return Stage1AstTyp.named(name: name, args: items)
}

function stage1_lower_typ_list(elem: Stage1AstTyp) -> Stage1AstTyp {
    return Stage1AstTyp.list_of(elem: elem)
}

function stage1_lower_typ_channel(elem: Stage1AstTyp, direction: Option<string>) -> Stage1AstTyp {
    return Stage1AstTyp.channel_of(elem: elem, direction: direction)
}

function stage1_lower_typ_func(args: [Stage1AstTyp], ret: Stage1AstTyp) -> Stage1AstTyp {
    return Stage1AstTyp.func_of(args: args, ret: ret)
}

function stage1_lower_typ_equal(a: Stage1AstTyp, b: Stage1AstTyp) -> boolean {
    when a is {
        Stage1AstTyp.basic(name: an) => {
            when b is {
                Stage1AstTyp.basic(name: bn) => { return an == bn }
                _ => { return false }
            }
        }
        Stage1AstTyp.named(name: an, args: aa) => {
            when b is {
                Stage1AstTyp.named(name: bn, args: ba) => {
                    if an != bn then {
                        return false
                    }
                    return stage1_lower_typ_list_equal(aa, ba)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.list_of(elem: ae) => {
            when b is {
                Stage1AstTyp.list_of(elem: be) => { return stage1_lower_typ_equal(ae, be) }
                _ => { return false }
            }
        }
        Stage1AstTyp.array_of(elem: ae, length: al) => {
            when b is {
                Stage1AstTyp.array_of(elem: be, length: bl) => {
                    if al != bl then {
                        return false
                    }
                    return stage1_lower_typ_equal(ae, be)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.map_of(key: ak, value: av) => {
            when b is {
                Stage1AstTyp.map_of(key: bk, value: bv) => {
                    if not stage1_lower_typ_equal(ak, bk) then {
                        return false
                    }
                    return stage1_lower_typ_equal(av, bv)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.tuple_of(items: ai) => {
            when b is {
                Stage1AstTyp.tuple_of(items: bi) => { return stage1_lower_typ_list_equal(ai, bi) }
                _ => { return false }
            }
        }
        Stage1AstTyp.union_of(items: ai) => {
            when b is {
                Stage1AstTyp.union_of(items: bi) => { return stage1_lower_typ_list_equal(ai, bi) }
                _ => { return false }
            }
        }
        Stage1AstTyp.func_of(args: aa, ret: ar) => {
            when b is {
                Stage1AstTyp.func_of(args: ba, ret: br) => {
                    if not stage1_lower_typ_list_equal(aa, ba) then {
                        return false
                    }
                    return stage1_lower_typ_equal(ar, br)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.channel_of(elem: ae, direction: ad) => {
            when b is {
                Stage1AstTyp.channel_of(elem: be, direction: bd) => {
                    if not stage1_lower_option_string_equal(ad, bd) then {
                        return false
                    }
                    return stage1_lower_typ_equal(ae, be)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.infer => {
            when b is {
                Stage1AstTyp.infer => { return true }
                _ => { return false }
            }
        }
    }
    return false
}

function stage1_lower_typ_list_equal(xs: [Stage1AstTyp], ys: [Stage1AstTyp]) -> boolean {
    if xs.length() != ys.length() then {
        return false
    }
    let mutable i = 0
    while i < xs.length() {
        if not stage1_lower_typ_equal(xs[i], ys[i]) then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_lower_typ_is_infer(ty: Stage1AstTyp) -> boolean {
    when ty is {
        Stage1AstTyp.infer => { return true }
        _ => { return false }
    }
    return false
}

function stage1_lower_typ_is_basic(ty: Stage1AstTyp, name: string) -> boolean {
    when ty is {
        Stage1AstTyp.basic(name: n) => { return n == name }
        _ => { return false }
    }
    return false
}

function stage1_lower_typ_is_list_or_array(ty: Stage1AstTyp) -> boolean {
    when ty is {
        Stage1AstTyp.list_of(elem: _e) => { return true }
        Stage1AstTyp.array_of(elem: _e, length: _n) => { return true }
        _ => { return false }
    }
    return false
}

function stage1_lower_typ_is_builder(ty: Stage1AstTyp) -> boolean {
    when ty is {
        Stage1AstTyp.named(name: n, args: args) => {
            if n != "$builder" then {
                return false
            }
            return args.length() == 0
        }
        _ => { return false }
    }
    return false
}

function stage1_lower_scalar_kind_of_typ(ty: Stage1AstTyp) -> Stage1XirScalarKind {
    when ty is {
        Stage1AstTyp.basic(name: n) => {
            if n == "integer" then {
                return Stage1XirScalarKind.sk_int
            }
            if n == "float" then {
                return Stage1XirScalarKind.sk_float
            }
            if n == "boolean" then {
                return Stage1XirScalarKind.sk_bool
            }
            if n == "character" then {
                return Stage1XirScalarKind.sk_char
            }
            return Stage1XirScalarKind.sk_unknown
        }
        _ => { return Stage1XirScalarKind.sk_unknown }
    }
    return Stage1XirScalarKind.sk_unknown
}

// ---------------------------------------------------------------- builtin name tables

function stage1_lower_runtime_builtin_arity(name: string) -> Option<integer> {
    let mutable i = 0
    while i < STAGE1_LOWER_RUNTIME_BUILTIN_ARITIES.length() {
        let (bname, arity) = STAGE1_LOWER_RUNTIME_BUILTIN_ARITIES[i]
        if bname == name then {
            return Option.some(value: arity)
        }
        i += 1
    }
    return Option.none
}

function stage1_lower_native_intrinsic_lookup(name: string) -> Option<(integer, string)> {
    let mutable i = 0
    while i < STAGE1_LOWER_NATIVE_INTRINSICS.length() {
        let (bname, arity, ret) = STAGE1_LOWER_NATIVE_INTRINSICS[i]
        if bname == name then {
            return Option.some(value: (arity, ret))
        }
        i += 1
    }
    return Option.none
}

function stage1_lower_is_builtin_name(name: string) -> boolean {
    if stage1_lower_list_contains_string(STAGE1_LOWER_FIXED_BUILTIN_NAMES, name) then {
        return true
    }
    when stage1_lower_runtime_builtin_arity(name) is {
        Option.some(value: _arity) => { return true }
        Option.none => { }
    }
    when stage1_lower_native_intrinsic_lookup(name) is {
        Option.some(value: _info) => { return true }
        Option.none => { return false }
    }
    return false
}

function stage1_lower_is_mutating_method(name: string) -> boolean {
    return stage1_lower_list_contains_string(STAGE1_LOWER_MUTATING_METHODS, name)
}

// ---------------------------------------------------------------- module visibility

function stage1_lower_option_string_is(a: Option<string>, value: string) -> boolean {
    when a is {
        Option.some(value: x) => { return x == value }
        Option.none => { return false }
    }
    return false
}

function stage1_lower_module_has_symbol(info: Stage1LowerInfo, mname: string, sym: string) -> boolean {
    when maps.get(info.module_symbols, mname) is {
        Option.some(value: syms) => { return stage1_lower_list_contains_string(syms, sym) }
        Option.none => { return true }
    }
    return true
}

function stage1_lower_module_symbol_exported(info: Stage1LowerInfo, mname: string, sym: string) -> boolean {
    when maps.get(info.module_exports, mname) is {
        Option.some(value: exports) => { return stage1_lower_list_contains_string(exports, sym) }
        Option.none => { return true }
    }
    return true
}

function stage1_lower_check_module_visible(info: Stage1LowerInfo, mname: string, sym: string, pos: Stage1AstPos) {
    if not stage1_lower_module_symbol_exported(info, mname, sym) then {
        stage1_lower_fail(pos, "module `" + mname + "` symbol `" + sym + "` is private (not exported)")
    }
}

function stage1_lower_check_module_symbol_visible(info: Stage1LowerInfo, mname: string, sym: string, pos: Stage1AstPos) {
    if stage1_lower_module_has_symbol(info, mname, sym) then {
        stage1_lower_check_module_visible(info, mname, sym, pos)
    }
}

function stage1_lower_find_module_constant(info: Stage1LowerInfo, mname: string, name: string) -> Option<string> {
    let prefixed = stage1_lower_ascii_uppercase(mname) + "_" + name
    if maps.contains_key(info.constants, prefixed) then {
        return Option.some(value: prefixed)
    }
    if maps.contains_key(info.constants, name) then {
        return Option.some(value: name)
    }
    let upper = stage1_lower_ascii_uppercase(name)
    if maps.contains_key(info.constants, upper) then {
        return Option.some(value: upper)
    }
    return Option.none
}

function stage1_lower_find_module_function(info: Stage1LowerInfo, mname: string, name: string) -> Option<string> {
    let prefixed = mname + "_" + name
    if maps.contains_key(info.funcs, prefixed) then {
        return Option.some(value: prefixed)
    }
    when maps.get(info.module_symbols, mname) is {
        Option.some(value: syms) => {
            if stage1_lower_list_contains_string(syms, name) and maps.contains_key(info.funcs, name) then {
                return Option.some(value: name)
            }
        }
        Option.none => { }
    }
    return Option.none
}

function stage1_lower_type_symbol_exists(info: Stage1LowerInfo, sym: string) -> boolean {
    if maps.contains_key(info.records, sym) then {
        return true
    }
    if maps.contains_key(info.choices, sym) then {
        return true
    }
    if maps.contains_key(info.aliases, sym) then {
        return true
    }
    if maps.contains_key(info.newtypes, sym) then {
        return true
    }
    return false
}

function stage1_lower_resolve_module_type_symbol(info: Stage1LowerInfo, mname: string, name: string) -> string {
    let prefixed = mname + "_" + name
    when maps.get(info.module_symbols, mname) is {
        Option.some(value: syms) => {
            if stage1_lower_list_contains_string(syms, name) then {
                return name
            }
            if stage1_lower_list_contains_string(syms, prefixed) then {
                return prefixed
            }
            return name
        }
        Option.none => {
            if stage1_lower_type_symbol_exists(info, name) then {
                return name
            }
            return prefixed
        }
    }
    return name
}

function stage1_lower_check_private_type(info: Stage1LowerInfo, mname: string, name: string, pos: Stage1AstPos) {
    if stage1_lower_type_symbol_exists(info, name) then {
        stage1_lower_check_module_visible(info, mname, name, pos)
    }
    let prefixed = mname + "_" + name
    if stage1_lower_type_symbol_exists(info, prefixed) then {
        stage1_lower_check_module_visible(info, mname, prefixed, pos)
    }
}

function stage1_lower_check_module_type_symbol_visible(info: Stage1LowerInfo, mname: string, sym: string, pos: Stage1AstPos) {
    if stage1_lower_module_has_symbol(info, mname, sym) then {
        stage1_lower_check_module_visible(info, mname, sym, pos)
    } else {
        stage1_lower_check_private_type(info, mname, sym, pos)
    }
}

function stage1_lower_check_ctx_symbol_visible(ctx: Stage1LowerCtx, mname: string, sym: string, pos: Stage1AstPos) {
    if not stage1_lower_option_string_is(ctx.module_name, mname) then {
        stage1_lower_check_module_symbol_visible(ctx.info, mname, sym, pos)
    }
}

function stage1_lower_check_ctx_type_symbol_visible(ctx: Stage1LowerCtx, mname: string, sym: string, pos: Stage1AstPos) {
    if not stage1_lower_option_string_is(ctx.module_name, mname) then {
        stage1_lower_check_module_type_symbol_visible(ctx.info, mname, sym, pos)
    }
}

// ---------------------------------------------------------------- qualified type normalization

function stage1_lower_normalize_typ_list(
    info: Stage1LowerInfo,
    imports: {string: string},
    self_opt: Option<string>,
    pos: Stage1AstPos,
    items: [Stage1AstTyp]) -> [Stage1AstTyp] {
    let mutable out: [Stage1AstTyp] = []
    let mutable i = 0
    while i < items.length() {
        out.push(stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, items[i]))
        i += 1
    }
    return out
}

function stage1_lower_normalize_qualified_type(
    info: Stage1LowerInfo,
    imports: {string: string},
    self_opt: Option<string>,
    pos: Stage1AstPos,
    ty: Stage1AstTyp) -> Stage1AstTyp {
    when ty is {
        Stage1AstTyp.basic(name: _n) => { return ty }
        Stage1AstTyp.infer => { return ty }
        Stage1AstTyp.named(name: name, args: args) => {
            let new_args = stage1_lower_normalize_typ_list(info, imports, self_opt, pos, args)
            let dot = stage1_lower_first_dot(name)
            if dot < 0 then {
                return Stage1AstTyp.named(name: name, args: new_args)
            }
            let prefix = name[from 0 until dot]
            let rest = name[from dot + 1 until name.length()]
            let mutable resolved = ""
            let mutable found = false
            when maps.get(imports, prefix) is {
                Option.some(value: mname) => {
                    resolved = mname
                    found = true
                }
                Option.none => {
                    when self_opt is {
                        Option.some(value: self_m) => {
                            if self_m == prefix then {
                                resolved = self_m
                                found = true
                            }
                        }
                        Option.none => { }
                    }
                }
            }
            if not found then {
                stage1_lower_fail(pos, "unknown module `" + prefix + "` in type `" + name + "`")
            }
            let sym = stage1_lower_resolve_module_type_symbol(info, resolved, rest)
            if not stage1_lower_module_has_symbol(info, resolved, sym) then {
                stage1_lower_fail(pos, "module `" + resolved + "` has no type named `" + rest + "`")
            }
            if not stage1_lower_option_string_is(self_opt, resolved) then {
                stage1_lower_check_module_visible(info, resolved, sym, pos)
            }
            return Stage1AstTyp.named(name: sym, args: new_args)
        }
        Stage1AstTyp.list_of(elem: elem) => {
            return Stage1AstTyp.list_of(elem: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, elem))
        }
        Stage1AstTyp.array_of(elem: elem, length: length) => {
            return Stage1AstTyp.array_of(
                elem: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, elem),
                length: length)
        }
        Stage1AstTyp.map_of(key: key, value: value) => {
            return Stage1AstTyp.map_of(
                key: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, key),
                value: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, value))
        }
        Stage1AstTyp.tuple_of(items: items) => {
            return Stage1AstTyp.tuple_of(
                items: stage1_lower_normalize_typ_list(info, imports, self_opt, pos, items))
        }
        Stage1AstTyp.union_of(items: items) => {
            return Stage1AstTyp.union_of(
                items: stage1_lower_normalize_typ_list(info, imports, self_opt, pos, items))
        }
        Stage1AstTyp.func_of(args: args, ret: ret) => {
            return Stage1AstTyp.func_of(
                args: stage1_lower_normalize_typ_list(info, imports, self_opt, pos, args),
                ret: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, ret))
        }
        Stage1AstTyp.channel_of(elem: elem, direction: direction) => {
            return Stage1AstTyp.channel_of(
                elem: stage1_lower_normalize_qualified_type(info, imports, self_opt, pos, elem),
                direction: direction)
        }
    }
    return ty
}

// ---------------------------------------------------------------- info lookups

function stage1_lower_resolve_record_ty(info: Stage1LowerInfo, visited: [string], ty: Stage1AstTyp) -> Option<Stage1LowerRecordEntry> {
    when ty is {
        Stage1AstTyp.named(name: n, args: _args) => {
            if stage1_lower_list_contains_string(visited, n) then {
                return Option.none
            }
            when maps.get(info.records, n) is {
                Option.some(value: re) => { return Option.some(value: re) }
                Option.none => {
                    let next_visited = stage1_lower_cons_string(n, visited)
                    when maps.get(info.aliases, n) is {
                        Option.some(value: t2) => { return stage1_lower_resolve_record_ty(info, next_visited, t2) }
                        Option.none => {
                            when maps.get(info.newtypes, n) is {
                                Option.some(value: t2) => { return stage1_lower_resolve_record_ty(info, next_visited, t2) }
                                Option.none => { return Option.none }
                            }
                        }
                    }
                }
            }
        }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_lower_record_field_info(info: Stage1LowerInfo, ty: Stage1AstTyp, name: string) -> Option<Stage1LowerFieldInfo> {
    when stage1_lower_resolve_record_ty(info, [], ty) is {
        Option.none => { return Option.none }
        Option.some(value: re) => {
            let fields = re.re_fields
            let mutable i = 0
            while i < fields.length() {
                if fields[i].fld_name == name then {
                    return Option.some(value: Stage1LowerFieldInfo(
                        fi_record_id: re.re_id,
                        fi_index: i,
                        fi_type: fields[i].fld_type))
                }
                i += 1
            }
            return Option.none
        }
    }
    return Option.none
}

function stage1_lower_record_by_id(info: Stage1LowerInfo, tid: integer) -> Option<Stage1LowerRecordEntry> {
    return maps.get(info.records_by_id, tid)
}

function stage1_lower_choice_name_by_id(info: Stage1LowerInfo, cid: integer) -> Option<string> {
    when maps.get(info.choices_by_id, cid) is {
        Option.some(value: ce) => { return Option.some(value: ce.ce_name) }
        Option.none => { return Option.none }
    }
    return Option.none
}

function stage1_lower_record_field_type_by_id(info: Stage1LowerInfo, tid: integer, idx: integer) -> Option<Stage1AstTyp> {
    when stage1_lower_record_by_id(info, tid) is {
        Option.none => { return Option.none }
        Option.some(value: re) => {
            if idx < 0 or idx >= re.re_fields.length() then {
                return Option.none
            }
            return Option.some(value: re.re_fields[idx].fld_type)
        }
    }
    return Option.none
}

// ---------------------------------------------------------------- slot types

function stage1_lower_slot_type(ctx: Stage1LowerCtx, s: integer) -> Option<Stage1AstTyp> {
    return maps.get(ctx.slot_types, s)
}

function stage1_lower_channel_type_go(info: Stage1LowerInfo, seen: [string], ty: Stage1AstTyp) -> Option<Stage1AstTyp> {
    when ty is {
        Stage1AstTyp.channel_of(elem: _e, direction: _d) => { return Option.some(value: ty) }
        Stage1AstTyp.named(name: n, args: _args) => {
            if stage1_lower_list_contains_string(seen, n) then {
                return Option.none
            }
            when maps.get(info.aliases, n) is {
                Option.some(value: t) => {
                    return stage1_lower_channel_type_go(info, stage1_lower_cons_string(n, seen), t)
                }
                Option.none => { return Option.none }
            }
        }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_lower_channel_type_of_slot(ctx: Stage1LowerCtx, s: integer) -> Option<Stage1AstTyp> {
    when stage1_lower_slot_type(ctx, s) is {
        Option.some(value: t) => { return stage1_lower_channel_type_go(ctx.info, [], t) }
        Option.none => { return Option.none }
    }
    return Option.none
}

function stage1_lower_set_slot_type(mutable ctx: Stage1LowerCtx, s: integer, ty: Stage1AstTyp) {
    when ty is {
        Stage1AstTyp.infer => {
            maps.remove(ctx.slot_types, s)
        }
        _ => {
            when maps.get(ctx.slot_types, s) is {
                Option.none => { maps.set(ctx.slot_types, s, ty) }
                Option.some(value: old) => {
                    if not stage1_lower_typ_equal(old, ty) then {
                        maps.remove(ctx.slot_types, s)
                    }
                }
            }
        }
    }
}

function stage1_lower_check_basic_types(pos: Stage1AstPos, what: string, expected: Stage1AstTyp, actual: Stage1AstTyp) {
    when expected is {
        Stage1AstTyp.basic(name: e) => {
            when actual is {
                Stage1AstTyp.basic(name: a) => {
                    if e != a then {
                        stage1_lower_fail(pos,
                            what + " expects `" + e + "` but got `" + a
                            + "`; use `as " + e + "` for an explicit conversion")
                    }
                }
                _ => { }
            }
        }
        _ => { }
    }
}

// ---------------------------------------------------------------- `where` generic constraint solving
//
// X generics are erased at runtime, so a `where T: Bound` constraint is
// checked statically wherever the source gives concrete evidence (mirrors
// compiler/lib/lower.ml):
//   - inside a declaration body a type parameter with `where T: Bound` is
//     bound to that bound: a value of type `T` is checked and inferred as the
//     bound type (so `a >= b` on `T where T: integer` infers a boolean
//     comparison and `return a` matches the bound); an unconstrained `T` keeps
//     the dynamic fallback;
//   - a call/construction of a generic function, record, choice variant or
//     method with a concrete argument type `A` solves `T := A` and requires
//     `A` to satisfy the bound: a basic bound must equal `A`; a declared
//     interface bound requires `A` to be `<Interface>Impl` (or, for a marker
//     interface with no methods such as `Ordered`, an ordered basic type);
//     unknown named bounds stay conservative.

function stage1_lower_typ_mentions_var(vars: [string], ty: Stage1AstTyp) -> boolean {
    when ty is {
        Stage1AstTyp.infer => { return true }
        Stage1AstTyp.basic(name: _n) => { return false }
        Stage1AstTyp.named(name: n, args: args) => {
            if stage1_lower_list_contains_string(vars, n) then {
                return true
            }
            let mutable i = 0
            while i < args.length() {
                if stage1_lower_typ_mentions_var(vars, args[i]) then {
                    return true
                }
                i += 1
            }
            return false
        }
        Stage1AstTyp.list_of(elem: e) => { return stage1_lower_typ_mentions_var(vars, e) }
        Stage1AstTyp.array_of(elem: e, length: _n) => { return stage1_lower_typ_mentions_var(vars, e) }
        Stage1AstTyp.map_of(key: k, value: v) => {
            return stage1_lower_typ_mentions_var(vars, k) or stage1_lower_typ_mentions_var(vars, v)
        }
        Stage1AstTyp.tuple_of(items: items) => {
            let mutable i = 0
            while i < items.length() {
                if stage1_lower_typ_mentions_var(vars, items[i]) then {
                    return true
                }
                i += 1
            }
            return false
        }
        Stage1AstTyp.union_of(items: items) => {
            let mutable i = 0
            while i < items.length() {
                if stage1_lower_typ_mentions_var(vars, items[i]) then {
                    return true
                }
                i += 1
            }
            return false
        }
        Stage1AstTyp.func_of(args: args, ret: ret) => {
            let mutable i = 0
            while i < args.length() {
                if stage1_lower_typ_mentions_var(vars, args[i]) then {
                    return true
                }
                i += 1
            }
            return stage1_lower_typ_mentions_var(vars, ret)
        }
        Stage1AstTyp.channel_of(elem: e, direction: _d) => { return stage1_lower_typ_mentions_var(vars, e) }
    }
    return false
}

function stage1_lower_where_bound_of(where_list: [Stage1AstWhereConstraint], param: string) -> Option<Stage1AstTyp> {
    let mutable i = 0
    while i < where_list.length() {
        if where_list[i].wc_param == param then {
            return Option.some(value: where_list[i].wc_bound)
        }
        i += 1
    }
    return Option.none
}

// Resolve a type parameter to its `where` bound, if any.
function stage1_lower_resolve_where_type(ctx: Stage1LowerCtx, ty: Stage1AstTyp) -> Stage1AstTyp {
    when ty is {
        Stage1AstTyp.named(name: n, args: args) => {
            if args.length() == 0 then {
                let mutable i = 0
                while i < ctx.where_bounds.length() {
                    let (wname, wbound) = ctx.where_bounds[i]
                    if wname == n then {
                        return wbound
                    }
                    i += 1
                }
            }
        }
        _ => { }
    }
    return ty
}

function stage1_lower_satisfies_where_bound(
    interfaces: {string: boolean},
    vars: [string],
    param: string,
    bound: Stage1AstTyp,
    actual: Stage1AstTyp) -> boolean {
    let mutable all_vars: [string] = [param]
    let mutable vi = 0
    while vi < vars.length() {
        all_vars.push(vars[vi])
        vi += 1
    }
    if stage1_lower_typ_mentions_var(all_vars, actual) then {
        return true
    }
    when bound is {
        Stage1AstTyp.infer => { return true }
        Stage1AstTyp.basic(name: b) => {
            when actual is {
                Stage1AstTyp.basic(name: a) => { return a == b }
                _ => { return false }
            }
        }
        Stage1AstTyp.named(name: iname, args: iargs) => {
            if iargs.length() != 0 then {
                return true
            }
            if maps.contains_key(interfaces, iname) then {
                let marker = maps.get(interfaces, iname)
                when actual is {
                    Stage1AstTyp.named(name: aname, args: _aargs) => {
                        return aname == iname + "Impl" or aname == iname
                    }
                    Stage1AstTyp.basic(name: b) => {
                        when marker is {
                            Option.some(value: is_marker) => {
                                if is_marker and (b == "integer" or b == "float" or b == "string" or b == "character") then {
                                    return true
                                }
                            }
                            Option.none => { }
                        }
                        return false
                    }
                    _ => { return false }
                }
            }
            if stage1_lower_list_contains_string(vars, iname) then {
                return true
            }
            return true
        }
        _ => { return true }
    }
    return true
}

// Solve `where T: Bound` constraints at a call/construction site.
function stage1_lower_check_where_constraints(
    ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    what: string,
    type_params: [string],
    where_list: [Stage1AstWhereConstraint],
    params: [Stage1LowerParamSpec],
    slots: [integer]) {
    if where_list.length() == 0 then {
        return
    }
    let mutable vars: [string] = []
    let mutable ti = 0
    while ti < ctx.type_params.length() {
        vars.push(ctx.type_params[ti])
        ti += 1
    }
    ti = 0
    while ti < type_params.length() {
        vars.push(type_params[ti])
        ti += 1
    }
    let mutable wi = 0
    while wi < where_list.length() {
        let wc = where_list[wi]
        let mutable found = false
        let mutable actual_opt: Option<Stage1AstTyp> = Option.none
        let mutable pi = 0
        while pi < params.length() and not found {
            let ptype = params[pi].ps_type
            let mutable matches = false
            when ptype is {
                Stage1AstTyp.named(name: pn, args: pargs) => {
                    if pn == wc.wc_param and pargs.length() == 0 then {
                        matches = true
                    }
                }
                _ => { }
            }
            if matches and pi < slots.length() then {
                when stage1_lower_slot_type(ctx, slots[pi]) is {
                    Option.some(value: at) => {
                        actual_opt = Option.some(value: at)
                        found = true
                    }
                    Option.none => { }
                }
            }
            pi += 1
        }
        when actual_opt is {
            Option.some(value: actual) => {
                let mutable check_vars: [string] = [wc.wc_param]
                let mutable ci = 0
                while ci < vars.length() {
                    check_vars.push(vars[ci])
                    ci += 1
                }
                if not stage1_lower_typ_mentions_var(check_vars, actual) then {
                    if not stage1_lower_satisfies_where_bound(ctx.interfaces, vars, wc.wc_param, wc.wc_bound, actual) then {
                        stage1_lower_fail(pos,
                            what + ": type argument `" + wc.wc_param + "` = `"
                            + stage1_ast.type_text(actual) + "` does not satisfy `where "
                            + wc.wc_param + ": " + stage1_ast.type_text(wc.wc_bound) + "`")
                    }
                }
            }
            Option.none => { }
        }
        wi += 1
    }
}

function stage1_lower_check_slot_expected(ctx: Stage1LowerCtx, pos: Stage1AstPos, what: string, expected: Stage1AstTyp, slot: integer) {
    when expected is {
        Stage1AstTyp.infer => { return }
        _ => { }
    }
    let resolved_expected = stage1_lower_resolve_where_type(ctx, expected)
    when stage1_lower_slot_type(ctx, slot) is {
        Option.none => { return }
        Option.some(value: actual) => {
            let resolved_actual = stage1_lower_resolve_where_type(ctx, actual)
            stage1_lower_check_basic_types(pos, what, resolved_expected, resolved_actual)
        }
    }
}

// ---------------------------------------------------------------- slot-kind inference per instruction

function stage1_lower_infer_set(mutable ctx: Stage1LowerCtx, dst: integer, ty: Option<Stage1AstTyp>) {
    when ty is {
        Option.some(value: t) => {
            when t is {
                Stage1AstTyp.infer => { }
                _ => { stage1_lower_set_slot_type(ctx, dst, t) }
            }
        }
        Option.none => { }
    }
}

function stage1_lower_infer_index_result(mutable ctx: Stage1LowerCtx, dst: integer, obj: integer) {
    when stage1_lower_slot_type(ctx, obj) is {
        Option.some(value: ot) => {
            when ot is {
                Stage1AstTyp.list_of(elem: t) => {
                    if not stage1_lower_typ_is_infer(t) then {
                        stage1_lower_set_slot_type(ctx, dst, t)
                    }
                }
                Stage1AstTyp.array_of(elem: t, length: _n) => {
                    if not stage1_lower_typ_is_infer(t) then {
                        stage1_lower_set_slot_type(ctx, dst, t)
                    }
                }
                Stage1AstTyp.map_of(key: _k, value: v) => {
                    if not stage1_lower_typ_is_infer(v) then {
                        stage1_lower_set_slot_type(ctx, dst, v)
                    }
                }
                Stage1AstTyp.basic(name: bn) => {
                    if bn == "string" then {
                        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("character"))
                    }
                }
                _ => { }
            }
        }
        Option.none => { }
    }
}

function stage1_lower_infer_index_set(mutable ctx: Stage1LowerCtx, obj: integer, value_slot: integer) {
    when stage1_lower_slot_type(ctx, obj) is {
        Option.some(value: ot) => {
            when ot is {
                Stage1AstTyp.list_of(elem: et) => {
                    if stage1_lower_typ_is_infer(et) then {
                        when stage1_lower_slot_type(ctx, value_slot) is {
                            Option.some(value: vt) => {
                                if not stage1_lower_typ_is_infer(vt) then {
                                    maps.set(ctx.slot_types, obj, Stage1AstTyp.list_of(elem: vt))
                                }
                            }
                            Option.none => { }
                        }
                    }
                }
                _ => { }
            }
        }
        Option.none => { }
    }
}

function stage1_lower_infer_builtin(mutable ctx: Stage1LowerCtx, dst: integer, name: string, slots: [integer]) {
    when stage1_lower_native_intrinsic_lookup(name) is {
        Option.some(value: info) => {
            let (_arity, ret) = info
            if ret == "integer" then {
                stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("integer"))
            } else if ret == "boolean" then {
                stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("boolean"))
            } else if ret == "unit" then {
                stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("unit"))
            }
            return
        }
        Option.none => { }
    }
    if name == "argument_integer" or name == "parse_integer" or name == "length" or name == "strings.length" then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("integer"))
    } else if (name == "argument_string" or name == "format_fixed" or name == "strings.fixed"
        or name == "strings.pad_left" or name == "strings.join" or name == "read_stdin_all"
        or name == "_runtime_format_scientific" or name == "_runtime_format_fixed") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("string"))
    } else if (name == "sqrt" or name == "clock_seconds" or name == "_runtime_math_floor"
        or name == "_runtime_math_ceil" or name == "_runtime_math_round"
        or name == "_runtime_math_trunc" or name == "_runtime_math_pow"
        or name == "_runtime_math_exp" or name == "_runtime_math_log"
        or name == "_runtime_math_log10" or name == "_runtime_math_sin"
        or name == "_runtime_math_cos" or name == "_runtime_math_tan"
        or name == "_runtime_math_asin" or name == "_runtime_math_acos"
        or name == "_runtime_math_atan" or name == "_runtime_math_atan2"
        or name == "_runtime_math_hypot") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("float"))
    } else if (name == "_runtime_math_is_nan" or name == "_runtime_math_is_finite"
        or name == "_runtime_math_is_infinite") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("boolean"))
    } else if (name == "_runtime_math_wrapping_add" or name == "_runtime_math_wrapping_sub"
        or name == "_runtime_math_wrapping_mul" or name == "_runtime_math_wrapping_negate"
        or name == "_runtime_bytes_length" or name == "_runtime_bytes_get") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("integer"))
    } else if (name == "_runtime_bytes_set" or name == "_runtime_bytes_clear"
        or name == "_runtime_bytes_append_byte" or name == "_runtime_bytes_append_bytes"
        or name == "_runtime_bytes_append_string") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("unit"))
    } else if name == "_runtime_fail" then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("unit"))
    } else if name == "new_string_builder" then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_named("$builder"))
    } else if name == "abs" then {
        if slots.length() > 0 then {
            when stage1_lower_slot_type(ctx, slots[0]) is {
                Option.some(value: t) => { stage1_lower_set_slot_type(ctx, dst, t) }
                Option.none => { }
            }
        }
    }
}

function stage1_lower_infer_method_call(mutable ctx: Stage1LowerCtx, dst: integer, obj: integer, name: string, xs: [integer]) {
    if name == "push" and xs.length() == 1 then {
        when stage1_lower_slot_type(ctx, obj) is {
            Option.some(value: ot) => {
                when ot is {
                    Stage1AstTyp.list_of(elem: et) => {
                        if stage1_lower_typ_is_infer(et) then {
                            when stage1_lower_slot_type(ctx, xs[0]) is {
                                Option.some(value: vt) => {
                                    if not stage1_lower_typ_is_infer(vt) then {
                                        maps.set(ctx.slot_types, obj, Stage1AstTyp.list_of(elem: vt))
                                    }
                                }
                                Option.none => { }
                            }
                        }
                    }
                    _ => { }
                }
            }
            Option.none => { }
        }
    }
    if name == "length" then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("integer"))
    } else if name == "to_string" then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("string"))
    } else if (name == "push" or name == "pop" or name == "clear" or name == "append"
        or name == "append_string" or name == "append_integer" or name == "append_char"
        or name == "append_byte") then {
        stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("unit"))
    }
}

function stage1_lower_infer_as_type(mutable ctx: Stage1LowerCtx, dst: integer, tt: Stage1XirTypetest) {
    when tt is {
        Stage1XirTypetest.tt_integer => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("integer")) }
        Stage1XirTypetest.tt_float => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("float")) }
        Stage1XirTypetest.tt_boolean => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("boolean")) }
        Stage1XirTypetest.tt_character => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("character")) }
        Stage1XirTypetest.tt_string => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("string")) }
        Stage1XirTypetest.tt_unit => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("unit")) }
        Stage1XirTypetest.tt_none => { stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("none")) }
        Stage1XirTypetest.tt_list => {
            stage1_lower_set_slot_type(ctx, dst, Stage1AstTyp.list_of(elem: Stage1AstTyp.infer))
        }
        Stage1XirTypetest.tt_map => { }
        Stage1XirTypetest.tt_record(id: tid) => {
            when stage1_lower_record_by_id(ctx.info, tid) is {
                Option.some(value: re) => {
                    stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_named(re.re_name))
                }
                Option.none => { }
            }
        }
        Stage1XirTypetest.tt_choice(id: cid) => {
            when stage1_lower_choice_name_by_id(ctx.info, cid) is {
                Option.some(value: cname) => {
                    stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_named(cname))
                }
                Option.none => { }
            }
        }
        Stage1XirTypetest.tt_tuple => { }
        Stage1XirTypetest.tt_any => { }
    }
}

function stage1_lower_infer_instr(mutable ctx: Stage1LowerCtx, instr: Stage1XirInstr) {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("integer"))
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("float"))
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("character"))
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("string"))
        }
        Stage1XirInstr.i_const_unit(dst: dst) => {
            stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("unit"))
        }
        Stage1XirInstr.i_const_none(dst: dst) => {
            stage1_lower_set_slot_type(ctx, dst, stage1_lower_typ_basic("none"))
        }
        Stage1XirInstr.i_move(payload: p) => {
            when stage1_lower_slot_type(ctx, p.src) is {
                Option.some(value: t) => {
                    if not stage1_lower_typ_is_infer(t) then {
                        stage1_lower_set_slot_type(ctx, p.dst, t)
                    } else {
                        maps.remove(ctx.slot_types, p.dst)
                    }
                }
                Option.none => { maps.remove(ctx.slot_types, p.dst) }
            }
        }
        Stage1XirInstr.i_unary(payload: p) => {
            if p.op == "not" then {
                stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
            } else if p.op == "-" or p.op == "+" then {
                when stage1_lower_slot_type(ctx, p.src) is {
                    Option.some(value: t) => { stage1_lower_set_slot_type(ctx, p.dst, t) }
                    Option.none => { }
                }
            } else if p.op == "~" then {
                stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("integer"))
            }
        }
        Stage1XirInstr.i_binary(payload: p) => {
            if (p.op == "==" or p.op == "!=" or p.op == "<" or p.op == "<=" or p.op == ">"
                or p.op == ">=" or p.op == "in" or p.op == "and" or p.op == "or") then {
                stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
            } else if p.op == "+" then {
                when stage1_lower_slot_type(ctx, p.left) is {
                    Option.some(value: lt_raw) => {
                        let lt = stage1_lower_resolve_where_type(ctx, lt_raw)
                        when lt is {
                            Stage1AstTyp.basic(name: ln) => {
                                when stage1_lower_slot_type(ctx, p.right) is {
                                    Option.some(value: rt_raw) => {
                                        let rt = stage1_lower_resolve_where_type(ctx, rt_raw)
                                        when rt is {
                                            Stage1AstTyp.basic(name: rn) => {
                                                if ln == rn and (ln == "float" or ln == "integer" or ln == "string") then {
                                                    stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic(ln))
                                                }
                                            }
                                            _ => { }
                                        }
                                    }
                                    Option.none => { }
                                }
                            }
                            _ => { }
                        }
                    }
                    Option.none => { }
                }
            } else if (p.op == "-" or p.op == "*" or p.op == "/" or p.op == "%") then {
                when stage1_lower_slot_type(ctx, p.left) is {
                    Option.some(value: lt_raw) => {
                        let lt = stage1_lower_resolve_where_type(ctx, lt_raw)
                        when lt is {
                            Stage1AstTyp.basic(name: ln) => {
                                when stage1_lower_slot_type(ctx, p.right) is {
                                    Option.some(value: rt_raw) => {
                                        let rt = stage1_lower_resolve_where_type(ctx, rt_raw)
                                        when rt is {
                                            Stage1AstTyp.basic(name: rn) => {
                                                if ln == rn and (ln == "float" or ln == "integer") then {
                                                    stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic(ln))
                                                }
                                            }
                                            _ => { }
                                        }
                                    }
                                    Option.none => { }
                                }
                            }
                            _ => { }
                        }
                    }
                    Option.none => { }
                }
            } else if (p.op == "&" or p.op == "|" or p.op == "^" or p.op == "<<" or p.op == ">>") then {
                stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("integer"))
            }
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            let xs = p.items
            if xs.length() == 0 then {
                stage1_lower_set_slot_type(ctx, p.dst, Stage1AstTyp.list_of(elem: Stage1AstTyp.infer))
            } else {
                when stage1_lower_slot_type(ctx, xs[0]) is {
                    Option.some(value: t) => {
                        when t is {
                            Stage1AstTyp.infer => { }
                            _ => {
                                let mutable all_same = true
                                let mutable i = 1
                                while i < xs.length() and all_same {
                                    when stage1_lower_slot_type(ctx, xs[i]) is {
                                        Option.some(value: ti) => {
                                            if not stage1_lower_typ_equal(ti, t) then {
                                                all_same = false
                                            }
                                        }
                                        Option.none => { all_same = false }
                                    }
                                    i += 1
                                }
                                if all_same then {
                                    stage1_lower_set_slot_type(ctx, p.dst, Stage1AstTyp.list_of(elem: t))
                                }
                            }
                        }
                    }
                    Option.none => { }
                }
            }
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            let xs = p.items
            let mutable ts: [Stage1AstTyp] = []
            let mutable all_known = true
            let mutable i = 0
            while i < xs.length() {
                when stage1_lower_slot_type(ctx, xs[i]) is {
                    Option.some(value: t) => { ts.push(t) }
                    Option.none => { all_known = false }
                }
                i += 1
            }
            if all_known then {
                stage1_lower_set_slot_type(ctx, p.dst, Stage1AstTyp.tuple_of(items: ts))
            }
        }
        Stage1XirInstr.i_make_map(payload: p) => {
            maps.remove(ctx.slot_types, p.dst)
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            stage1_lower_infer_index_result(ctx, p.dst, p.obj)
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            stage1_lower_infer_index_result(ctx, p.dst, p.obj)
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("character"))
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("integer"))
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("unit"))
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("unit"))
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("string"))
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            stage1_lower_infer_index_set(ctx, p.obj, p.value)
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            stage1_lower_infer_index_set(ctx, p.obj, p.value)
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            when stage1_lower_slot_type(ctx, p.obj) is {
                Option.some(value: ot) => {
                    when ot is {
                        Stage1AstTyp.basic(name: bn) => {
                            if bn == "string" then {
                                stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("string"))
                            }
                        }
                        Stage1AstTyp.list_of(elem: t) => {
                            stage1_lower_set_slot_type(ctx, p.dst, Stage1AstTyp.list_of(elem: t))
                        }
                        _ => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            stage1_lower_infer_set(ctx, p.dst,
                stage1_lower_record_field_type_by_id(ctx.info, p.record_id, p.index))
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            when stage1_lower_slot_type(ctx, p.obj) is {
                Option.some(value: ot) => {
                    when ot is {
                        Stage1AstTyp.tuple_of(items: ts) => {
                            if p.index >= 0 and p.index < ts.length() then {
                                stage1_lower_infer_set(ctx, p.dst, Option.some(value: ts[p.index]))
                            }
                        }
                        _ => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            when stage1_lower_record_by_id(ctx.info, p.record_id) is {
                Option.some(value: re) => {
                    stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_named(re.re_name))
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            when stage1_lower_choice_name_by_id(ctx.info, p.choice_id) is {
                Option.some(value: cname) => {
                    stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_named(cname))
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_call(payload: p) => {
            when maps.get(ctx.info.funcs, p.name) is {
                Option.some(value: fd) => {
                    when fd.fret is {
                        Option.some(value: t) => {
                            if not stage1_lower_typ_is_infer(t) then {
                                stage1_lower_set_slot_type(ctx, p.dst, t)
                            }
                        }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            when stage1_lower_slot_type(ctx, p.fn) is {
                Option.some(value: ft) => {
                    when ft is {
                        Stage1AstTyp.func_of(args: _args, ret: ret) => {
                            if not stage1_lower_typ_is_infer(ret) then {
                                stage1_lower_set_slot_type(ctx, p.dst, ret)
                            }
                        }
                        _ => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            stage1_lower_infer_builtin(ctx, p.dst, p.name, p.args)
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            stage1_lower_infer_method_call(ctx, p.dst, p.receiver, p.name, p.args)
        }
        Stage1XirInstr.i_is_type(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            stage1_lower_infer_as_type(ctx, p.dst, p.ty)
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("string"))
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("string"))
        }
        Stage1XirInstr.i_channel_receive(payload: p) => {
            when stage1_lower_slot_type(ctx, p.channel) is {
                Option.some(value: ct) => {
                    when ct is {
                        Stage1AstTyp.channel_of(elem: elem, direction: _dir) => {
                            if not stage1_lower_typ_is_infer(elem) then {
                                stage1_lower_set_slot_type(ctx, p.dst, elem)
                            }
                        }
                        _ => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            when maps.get(ctx.info.constants, p.name) is {
                Option.some(value: entry) => {
                    when entry.co_type is {
                        Option.some(value: t) => {
                            if not stage1_lower_typ_is_infer(t) then {
                                stage1_lower_set_slot_type(ctx, p.dst, t)
                            }
                        }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_iter_step(payload: p) => {
            stage1_lower_set_slot_type(ctx, p.dst, stage1_lower_typ_basic("boolean"))
        }
        _ => { }
    }
}

// ---------------------------------------------------------------- emission helpers

function stage1_lower_new_slot(mutable ctx: Stage1LowerCtx) -> integer {
    let s = ctx.nslots
    ctx.nslots = s + 1
    return s
}

function stage1_lower_fresh_label(mutable ctx: Stage1LowerCtx) -> integer {
    let l = ctx.next_label
    ctx.next_label = l + 1
    return l
}

function stage1_lower_emit(mutable ctx: Stage1LowerCtx, instr: Stage1XirInstr) {
    stage1_lower_infer_instr(ctx, instr)
    ctx.code.push(instr)
}

function stage1_lower_get_rethrow_label(mutable ctx: Stage1LowerCtx) -> integer {
    when ctx.rethrow_label is {
        Option.some(value: l) => { return l }
        Option.none => { }
    }
    let l = stage1_lower_fresh_label(ctx)
    ctx.rethrow_label = Option.some(value: l)
    return l
}

function stage1_lower_emit_check_throw(mutable ctx: Stage1LowerCtx) {
    let mutable target = 0
    if ctx.handlers.length() > 0 then {
        target = ctx.handlers[0]
    } else {
        target = stage1_lower_get_rethrow_label(ctx)
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_throw(label: target))
}

function stage1_lower_emit_join_tasks_raw(mutable ctx: Stage1LowerCtx) {
    when ctx.task_group is {
        Option.none => { }
        Option.some(value: g) => {
            let d = stage1_lower_new_slot(ctx)
            let mutable args: [integer] = [g]
            stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
                dst: d, name: "_runtime_task_join_all", args: args)))
        }
    }
}

function stage1_lower_is_integer_slot(ctx: Stage1LowerCtx, s: integer) -> boolean {
    when stage1_lower_slot_type(ctx, s) is {
        Option.some(value: t) => { return stage1_lower_typ_is_basic(t, "integer") }
        Option.none => { return false }
    }
    return false
}

function stage1_lower_is_list_slot(ctx: Stage1LowerCtx, s: integer) -> boolean {
    when stage1_lower_slot_type(ctx, s) is {
        Option.some(value: t) => { return stage1_lower_typ_is_list_or_array(t) }
        Option.none => { return false }
    }
    return false
}

function stage1_lower_is_string_slot(ctx: Stage1LowerCtx, s: integer) -> boolean {
    when stage1_lower_slot_type(ctx, s) is {
        Option.some(value: t) => { return stage1_lower_typ_is_basic(t, "string") }
        Option.none => { return false }
    }
    return false
}

function stage1_lower_emit_index_get(mutable ctx: Stage1LowerCtx, dst: integer, obj: integer, index: integer) {
    if stage1_lower_is_integer_slot(ctx, index) then {
        if stage1_lower_is_list_slot(ctx, obj) then {
            stage1_lower_emit(ctx, Stage1XirInstr.i_typed_index_get(payload: Stage1XirTypedIndexGet(
                dst: dst, obj: obj, index: index)))
        } else if stage1_lower_is_string_slot(ctx, obj) then {
            stage1_lower_emit(ctx, Stage1XirInstr.i_typed_string_get(payload: Stage1XirTypedStringGet(
                dst: dst, obj: obj, index: index)))
        } else {
            stage1_lower_emit(ctx, Stage1XirInstr.i_index_get(payload: Stage1XirIndexGet(
                dst: dst, obj: obj, index: index)))
        }
    } else {
        stage1_lower_emit(ctx, Stage1XirInstr.i_index_get(payload: Stage1XirIndexGet(
            dst: dst, obj: obj, index: index)))
    }
}

function stage1_lower_emit_index_set(mutable ctx: Stage1LowerCtx, obj: integer, index: integer, value_slot: integer) {
    if stage1_lower_is_integer_slot(ctx, index) and stage1_lower_is_list_slot(ctx, obj) then {
        stage1_lower_emit(ctx, Stage1XirInstr.i_typed_index_set(payload: Stage1XirTypedIndexSet(
            obj: obj, index: index, value: value_slot)))
    } else {
        stage1_lower_emit(ctx, Stage1XirInstr.i_index_set(payload: Stage1XirIndexSet(
            obj: obj, index: index, value: value_slot)))
    }
}

function stage1_lower_emit_const_int(mutable ctx: Stage1LowerCtx, n: integer) -> integer {
    let s = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: s, value: n)))
    return s
}

// ---------------------------------------------------------------- scopes and bindings

function stage1_lower_push_scope(mutable ctx: Stage1LowerCtx) {
    let mutable items: [(string, Stage1LowerBinding)] = []
    ctx.scopes.push(Stage1LowerScope(sc_items: items))
}

function stage1_lower_pop_scope(mutable ctx: Stage1LowerCtx) {
    if ctx.scopes.length() > 1 then {
        ctx.scopes.pop()
    }
}

function stage1_lower_lookup(ctx: Stage1LowerCtx, name: string) -> Option<Stage1LowerBinding> {
    let mutable si = ctx.scopes.length() - 1
    while si >= 0 {
        let scope = ctx.scopes[si]
        let mutable ii = scope.sc_items.length() - 1
        while ii >= 0 {
            let (item_name, binding) = scope.sc_items[ii]
            if item_name == name then {
                return Option.some(value: binding)
            }
            ii -= 1
        }
        si -= 1
    }
    return Option.none
}

function stage1_lower_declare_slot(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    slot: integer,
    is_mutable: boolean,
    boxed: boolean) {
    let scope = ctx.scopes[ctx.scopes.length() - 1]
    let mutable i = 0
    while i < scope.sc_items.length() {
        let (item_name, _binding) = scope.sc_items[i]
        if item_name == name then {
            stage1_lower_fail(pos,
                "`" + name + "` is already declared in this block; choose a new name or use an inner block to shadow it")
        }
        i += 1
    }
    let mutable top = ctx.scopes[ctx.scopes.length() - 1]
    top.sc_items.push((name, Stage1LowerBinding(b_slot: slot, b_mutable: is_mutable, b_boxed: boxed)))
}

function stage1_lower_declare_new(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    is_mutable: boolean,
    boxed: boolean) -> integer {
    let slot = stage1_lower_new_slot(ctx)
    stage1_lower_declare_slot(ctx, pos, name, slot, is_mutable, boxed)
    return slot
}

function stage1_lower_root_of_expr(e: Stage1AstExpr) -> Option<Stage1LowerRoot> {
    when e.desc is {
        Stage1AstExprDesc.e_var(name: n) => {
            return Option.some(value: Stage1LowerRoot.root_var(name: n))
        }
        Stage1AstExprDesc.e_self => {
            return Option.some(value: Stage1LowerRoot.root_self)
        }
        Stage1AstExprDesc.e_index(target: o, index: _idx) => {
            return stage1_lower_root_of_expr(o)
        }
        Stage1AstExprDesc.e_member(receiver: o, name: _n) => {
            return stage1_lower_root_of_expr(o)
        }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_lower_check_mutable_root(mutable ctx: Stage1LowerCtx, pos: Stage1AstPos, target: Stage1AstExpr) {
    when stage1_lower_root_of_expr(target) is {
        Option.none => { }
        Option.some(value: root) => {
            when root is {
                Stage1LowerRoot.root_var(name: n) => {
                    when stage1_lower_lookup(ctx, n) is {
                        Option.some(value: b) => {
                            if not b.b_mutable then {
                                stage1_lower_fail(pos,
                                    "cannot change `" + n + "` because it is not declared with `let mutable`")
                            }
                        }
                        Option.none => {
                            if maps.contains_key(ctx.info.constants, n) then {
                                stage1_lower_fail(pos, "cannot assign to constant `" + n + "`")
                            }
                        }
                    }
                }
                Stage1LowerRoot.root_self => {
                    when stage1_lower_lookup(ctx, "self") is {
                        Option.some(value: b) => {
                            if not b.b_mutable then {
                                stage1_lower_fail(pos,
                                    "this method was not declared with `mutable self`, so it cannot change `self`")
                            }
                        }
                        Option.none => { }
                    }
                }
            }
        }
    }
}

// ---------------------------------------------------------------- type tests

function stage1_lower_resolve_alias_go(
    info: Stage1LowerInfo,
    visited: [string],
    ty: Stage1AstTyp) -> Result<Stage1AstTyp, string> {
    when ty is {
        Stage1AstTyp.named(name: n, args: _args) => {
            if stage1_lower_list_contains_string(visited, n) then {
                return Result.error(problem: "cyclic type alias involving `" + n + "`")
            }
            when maps.get(info.aliases, n) is {
                Option.some(value: t2) => {
                    return stage1_lower_resolve_alias_go(info, stage1_lower_cons_string(n, visited), t2)
                }
                Option.none => {
                    when maps.get(info.newtypes, n) is {
                        Option.some(value: t2) => {
                            return stage1_lower_resolve_alias_go(info, stage1_lower_cons_string(n, visited), t2)
                        }
                        Option.none => { return Result.ok(value: ty) }
                    }
                }
            }
        }
        _ => { return Result.ok(value: ty) }
    }
    return Result.ok(value: ty)
}

function stage1_lower_resolve_alias_type(info: Stage1LowerInfo, name: string) -> Result<Stage1AstTyp, string> {
    when maps.get(info.aliases, name) is {
        Option.some(value: t) => {
            let mutable start: [string] = [name]
            return stage1_lower_resolve_alias_go(info, start, t)
        }
        Option.none => {
            when maps.get(info.newtypes, name) is {
                Option.some(value: t) => {
                    let mutable start: [string] = [name]
                    return stage1_lower_resolve_alias_go(info, start, t)
                }
                Option.none => { return Result.error(problem: "unknown type `" + name + "`") }
            }
        }
    }
    return Result.error(problem: "unknown type `" + name + "`")
}

function stage1_lower_typetest_of_type(
    ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    ty: Stage1AstTyp) -> Stage1XirTypetest {
    let norm = stage1_lower_normalize_qualified_type(ctx.info, ctx.imports, ctx.module_name, pos, ty)
    when norm is {
        Stage1AstTyp.basic(name: n) => {
            if n == "integer" then { return Stage1XirTypetest.tt_integer }
            if n == "float" then { return Stage1XirTypetest.tt_float }
            if n == "boolean" then { return Stage1XirTypetest.tt_boolean }
            if n == "character" then { return Stage1XirTypetest.tt_character }
            if n == "string" then { return Stage1XirTypetest.tt_string }
            if n == "unit" then { return Stage1XirTypetest.tt_unit }
            stage1_lower_fail(pos, "unknown basic type `" + n + "`")
        }
        Stage1AstTyp.list_of(elem: _e) => { return Stage1XirTypetest.tt_list }
        Stage1AstTyp.array_of(elem: _e, length: _n) => { return Stage1XirTypetest.tt_list }
        Stage1AstTyp.map_of(key: _k, value: _v) => { return Stage1XirTypetest.tt_map }
        Stage1AstTyp.tuple_of(items: _items) => { return Stage1XirTypetest.tt_tuple }
        Stage1AstTyp.func_of(args: _args, ret: _ret) => { return Stage1XirTypetest.tt_any }
        Stage1AstTyp.channel_of(elem: _e, direction: _d) => { return Stage1XirTypetest.tt_any }
        Stage1AstTyp.union_of(items: _items) => {
            stage1_lower_fail(pos, "a union type cannot be used here directly")
        }
        Stage1AstTyp.infer => { return Stage1XirTypetest.tt_any }
        Stage1AstTyp.named(name: n, args: _args) => {
            if stage1_lower_list_contains_string(ctx.type_params, n) then {
                return Stage1XirTypetest.tt_any
            }
            when maps.get(ctx.info.choices, n) is {
                Option.some(value: ce) => { return Stage1XirTypetest.tt_choice(id: ce.ce_id) }
                Option.none => { }
            }
            when maps.get(ctx.info.records, n) is {
                Option.some(value: re) => { return Stage1XirTypetest.tt_record(id: re.re_id) }
                Option.none => { }
            }
            when stage1_lower_resolve_alias_type(ctx.info, n) is {
                Result.ok(value: resolved) => {
                    return stage1_lower_typetest_of_type(ctx, pos, resolved)
                }
                Result.error(problem: msg) => {
                    stage1_lower_fail(pos, msg)
                }
            }
        }
    }
    return Stage1XirTypetest.tt_any
}

function stage1_lower_emit_type_test(
    mutable ctx: Stage1LowerCtx,
    subject: integer,
    ty: Stage1AstTyp,
    pos: Stage1AstPos) -> integer {
    when ty is {
        Stage1AstTyp.union_of(items: ts) => {
            if ts.length() == 0 then {
                stage1_lower_fail(pos, "a union type needs at least one member")
            }
            let mutable acc_opt: Option<integer> = Option.none
            let mutable i = 0
            while i < ts.length() {
                let t = ts[i]
                let d = stage1_lower_new_slot(ctx)
                let tt = stage1_lower_typetest_of_type(ctx, pos, t)
                stage1_lower_emit(ctx, Stage1XirInstr.i_is_type(payload: Stage1XirIsType(
                    dst: d, src: subject, ty: tt)))
                when acc_opt is {
                    Option.none => { acc_opt = Option.some(value: d) }
                    Option.some(value: a) => {
                        let d2 = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                            dst: d2, op: "or", left: a, right: d)))
                        acc_opt = Option.some(value: d2)
                    }
                }
                i += 1
            }
            when acc_opt is {
                Option.some(value: d) => { return d }
                Option.none => { stage1_lower_fail(pos, "empty union type") }
            }
        }
        _ => {
            let d = stage1_lower_new_slot(ctx)
            let tt = stage1_lower_typetest_of_type(ctx, pos, ty)
            stage1_lower_emit(ctx, Stage1XirInstr.i_is_type(payload: Stage1XirIsType(
                dst: d, src: subject, ty: tt)))
            return d
        }
    }
    return 0
}

// ---------------------------------------------------------------- free-variable scanning

function stage1_lower_concat_strings(a: [string], b: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i])
        i += 1
    }
    i = 0
    while i < b.length() {
        out.push(b[i])
        i += 1
    }
    return out
}

function stage1_lower_fv_add(mutable found: [string], name: string) {
    if not stage1_lower_list_contains_string(found, name) then {
        found.push(name)
    }
}

function stage1_lower_pattern_names(pat: Stage1AstPattern) -> [string] {
    let mutable out: [string] = []
    when pat is {
        Stage1AstPattern.p_wild => { }
        Stage1AstPattern.p_lit(lit: _lit) => { }
        Stage1AstPattern.p_qual(segments: _segs, args: args_opt) => {
            when args_opt is {
                Option.some(value: args) => {
                    let mutable i = 0
                    while i < args.length() {
                        let names = stage1_lower_pattern_names(args[i].pat_value)
                        let mutable j = 0
                        while j < names.length() {
                            out.push(names[j])
                            j += 1
                        }
                        i += 1
                    }
                }
                Option.none => { }
            }
        }
        Stage1AstPattern.p_var(name: n) => { out.push(n) }
        Stage1AstPattern.p_type(ty: _ty, name: nm) => {
            when nm is {
                Option.some(value: n) => { out.push(n) }
                Option.none => { }
            }
        }
        Stage1AstPattern.p_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                let names = stage1_lower_pattern_names(items[i])
                let mutable j = 0
                while j < names.length() {
                    out.push(names[j])
                    j += 1
                }
                i += 1
            }
        }
    }
    return out
}

function stage1_lower_binding_names(binding: Stage1AstBinding) -> [string] {
    let mutable out: [string] = []
    when binding is {
        Stage1AstBinding.b_name(name: n) => { out.push(n) }
        Stage1AstBinding.b_wild => { }
        Stage1AstBinding.b_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                let names = stage1_lower_binding_names(items[i])
                let mutable j = 0
                while j < names.length() {
                    out.push(names[j])
                    j += 1
                }
                i += 1
            }
        }
    }
    return out
}

function stage1_lower_scan_func_names(mutable found: [string], bound: [string], fd: Stage1AstFuncDecl) {
    let mutable params: [string] = []
    let mutable i = 0
    while i < fd.fparams.length() {
        let p = fd.fparams[i]
        if p.pself then {
            params.push("self")
        } else {
            params.push(p.pname)
        }
        i += 1
    }
    let bound_prime = stage1_lower_concat_strings(params, bound)
    i = 0
    while i < fd.fparams.length() {
        when fd.fparams[i].pdefault is {
            Option.some(value: e) => { stage1_lower_scan_expr_names(found, bound_prime, e) }
            Option.none => { }
        }
        i += 1
    }
    stage1_lower_scan_block_names(found, bound_prime, fd.fbody)
}

function stage1_lower_scan_block_names(mutable found: [string], bound: [string], stmts: [Stage1AstStmt]) {
    let mutable current = bound
    let mutable i = 0
    while i < stmts.length() {
        current = stage1_lower_scan_stmt_names(found, current, stmts[i])
        i += 1
    }
}

function stage1_lower_scan_expr_names(mutable found: [string], bound: [string], e: Stage1AstExpr) {
    when e.desc is {
        Stage1AstExprDesc.e_lit(lit: lit) => {
            when lit is {
                Stage1AstLiteral.string_lit(fragments: frags) => {
                    let mutable i = 0
                    while i < frags.length() {
                        when frags[i] is {
                            Stage1AstStrFrag.str_lit(text: _t) => { }
                            Stage1AstStrFrag.str_interp(expr: sub) => {
                                stage1_lower_scan_expr_names(found, bound, sub)
                            }
                        }
                        i += 1
                    }
                }
                _ => { }
            }
        }
        Stage1AstExprDesc.e_unit => { }
        Stage1AstExprDesc.e_var(name: n) => {
            if not stage1_lower_list_contains_string(bound, n) then {
                stage1_lower_fv_add(found, n)
            }
        }
        Stage1AstExprDesc.e_self => {
            if not stage1_lower_list_contains_string(bound, "self") then {
                stage1_lower_fv_add(found, "self")
            }
        }
        Stage1AstExprDesc.e_unary(op: _op, operand: a) => {
            stage1_lower_scan_expr_names(found, bound, a)
        }
        Stage1AstExprDesc.e_is(value: a, ty: _ty) => {
            stage1_lower_scan_expr_names(found, bound, a)
        }
        Stage1AstExprDesc.e_as(value: a, ty: _ty) => {
            stage1_lower_scan_expr_names(found, bound, a)
        }
        Stage1AstExprDesc.e_binary(op: _op, left: a, right: b) => {
            stage1_lower_scan_expr_names(found, bound, a)
            stage1_lower_scan_expr_names(found, bound, b)
        }
        Stage1AstExprDesc.e_range(start: a, stop: b, inclusive: _inc) => {
            stage1_lower_scan_expr_names(found, bound, a)
            stage1_lower_scan_expr_names(found, bound, b)
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            stage1_lower_scan_expr_names(found, bound, callee)
            let mutable i = 0
            while i < args.length() {
                stage1_lower_scan_expr_names(found, bound, args[i].arg_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: _n, args: args) => {
            stage1_lower_scan_expr_names(found, bound, recv)
            let mutable i = 0
            while i < args.length() {
                stage1_lower_scan_expr_names(found, bound, args[i].arg_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: _n) => {
            stage1_lower_scan_expr_names(found, bound, recv)
        }
        Stage1AstExprDesc.e_index(target: target, index: index) => {
            stage1_lower_scan_expr_names(found, bound, target)
            stage1_lower_scan_expr_names(found, bound, index)
        }
        Stage1AstExprDesc.e_slice(target: target, start_kind: start_kind, stop_kind: stop_kind) => {
            stage1_lower_scan_expr_names(found, bound, target)
            when start_kind is {
                Stage1AstSliceStart.slice_start_omitted => { }
                Stage1AstSliceStart.slice_start_from(value: x) => {
                    stage1_lower_scan_expr_names(found, bound, x)
                }
            }
            when stop_kind is {
                Stage1AstSliceStop.slice_stop_omitted => { }
                Stage1AstSliceStop.slice_stop_until(value: x) => {
                    stage1_lower_scan_expr_names(found, bound, x)
                }
                Stage1AstSliceStop.slice_stop_through(value: x) => {
                    stage1_lower_scan_expr_names(found, bound, x)
                }
            }
        }
        Stage1AstExprDesc.e_list(items: items) => {
            let mutable i = 0
            while i < items.length() {
                stage1_lower_scan_expr_names(found, bound, items[i])
                i += 1
            }
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                stage1_lower_scan_expr_names(found, bound, items[i])
                i += 1
            }
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable i = 0
            while i < entries.length() {
                stage1_lower_scan_expr_names(found, bound, entries[i].map_key)
                stage1_lower_scan_expr_names(found, bound, entries[i].map_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_anon_func(value: fd) => {
            stage1_lower_scan_func_names(found, bound, fd)
        }
        Stage1AstExprDesc.e_channel_new(elem: _ty, direction: _dir) => { }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            let mutable i = 0
            while i < ia.ia_outputs.length() {
                stage1_lower_scan_expr_names(found, bound, ia.ia_outputs[i].ao_expr)
                i += 1
            }
            i = 0
            while i < ia.ia_inputs.length() {
                stage1_lower_scan_expr_names(found, bound, ia.ia_inputs[i].ao_expr)
                i += 1
            }
        }
    }
}

function stage1_lower_scan_stmt_names(mutable found: [string], bound: [string], s: Stage1AstStmt) -> [string] {
    when s.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: _m, binding: binding, ty: _ty, value: value) => {
            stage1_lower_scan_expr_names(found, bound, value)
            return stage1_lower_concat_strings(stage1_lower_binding_names(binding), bound)
        }
        Stage1AstStmtDesc.s_assign(target: target, op: _op, value: value) => {
            stage1_lower_scan_expr_names(found, bound, target)
            stage1_lower_scan_expr_names(found, bound, value)
        }
        Stage1AstStmtDesc.s_expr(value: value) => {
            stage1_lower_scan_expr_names(found, bound, value)
        }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            stage1_lower_scan_expr_names(found, bound, cond)
            stage1_lower_scan_block_names(found, bound, then_block)
            when else_block is {
                Option.some(value: b) => { stage1_lower_scan_block_names(found, bound, b) }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            stage1_lower_scan_expr_names(found, bound, cond)
            stage1_lower_scan_block_names(found, bound, body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            stage1_lower_scan_block_names(found, bound, body)
        }
        Stage1AstStmtDesc.s_labeled(label: _label, inner: inner) => {
            return stage1_lower_scan_stmt_names(found, bound, inner)
        }
        Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
            stage1_lower_scan_expr_names(found, bound, iterable)
            stage1_lower_scan_block_names(found, stage1_lower_concat_strings(bindings, bound), body)
        }
        Stage1AstStmtDesc.s_when(subject: subject, arms: arms) => {
            stage1_lower_scan_expr_names(found, bound, subject)
            let mutable i = 0
            while i < arms.length() {
                let arm = arms[i]
                let mutable names: [string] = []
                let mutable pi = 0
                while pi < arm.arm_patterns.length() {
                    let pnames = stage1_lower_pattern_names(arm.arm_patterns[pi])
                    let mutable j = 0
                    while j < pnames.length() {
                        names.push(pnames[j])
                        j += 1
                    }
                    pi += 1
                }
                let b_prime = stage1_lower_concat_strings(names, bound)
                when arm.arm_guard is {
                    Option.some(value: g) => { stage1_lower_scan_expr_names(found, b_prime, g) }
                    Option.none => { }
                }
                stage1_lower_scan_block_names(found, b_prime, arm.arm_body)
                i += 1
            }
        }
        Stage1AstStmtDesc.s_break(label: _label) => { }
        Stage1AstStmtDesc.s_continue(label: _label) => { }
        Stage1AstStmtDesc.s_return(value: value) => {
            when value is {
                Option.some(value: e) => { stage1_lower_scan_expr_names(found, bound, e) }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_throw(value: value) => {
            stage1_lower_scan_expr_names(found, bound, value)
        }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            stage1_lower_scan_block_names(found, bound, body)
            let mutable i = 0
            while i < catches.length() {
                let c = catches[i]
                let b_prime = stage1_lower_scan_catch_bound(c, bound)
                stage1_lower_scan_block_names(found, b_prime, c.catch_body)
                i += 1
            }
            when finally_block is {
                Option.some(value: b) => { stage1_lower_scan_block_names(found, bound, b) }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_concurrently(body: body) => {
            stage1_lower_scan_block_names(found, bound, body)
        }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            let mutable i = 0
            while i < clauses.length() {
                let c = clauses[i]
                stage1_lower_scan_expr_names(found, bound, c.wait_expr)
                let mutable names: [string] = []
                when c.wait_binding is {
                    Option.some(value: p) => { names = stage1_lower_pattern_names(p) }
                    Option.none => { }
                }
                stage1_lower_scan_block_names(found, stage1_lower_concat_strings(names, bound), c.wait_body)
                i += 1
            }
        }
    }
    return bound
}

function stage1_lower_scan_catch_bound(c: Stage1AstCatchClause, bound: [string]) -> [string] {
    when c.catch_name is {
        Option.some(value: n) => { return stage1_lower_cons_string(n, bound) }
        Option.none => { return bound }
    }
    return bound
}

function stage1_lower_free_vars_func(fd: Stage1AstFuncDecl) -> [string] {
    let mutable found: [string] = []
    let mutable empty: [string] = []
    stage1_lower_scan_func_names(found, empty, fd)
    return found
}

// ---------------------------------------------------------------- anon / concurrently scans

function stage1_lower_expr_has_anon(e: Stage1AstExpr) -> boolean {
    when e.desc is {
        Stage1AstExprDesc.e_anon_func(value: _fd) => { return true }
        Stage1AstExprDesc.e_channel_new(elem: _ty, direction: _dir) => { return false }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            let mutable i = 0
            while i < ia.ia_outputs.length() {
                if stage1_lower_expr_has_anon(ia.ia_outputs[i].ao_expr) then {
                    return true
                }
                i += 1
            }
            i = 0
            while i < ia.ia_inputs.length() {
                if stage1_lower_expr_has_anon(ia.ia_inputs[i].ao_expr) then {
                    return true
                }
                i += 1
            }
            return false
        }
        Stage1AstExprDesc.e_lit(lit: lit) => {
            when lit is {
                Stage1AstLiteral.string_lit(fragments: frags) => {
                    let mutable i = 0
                    while i < frags.length() {
                        when frags[i] is {
                            Stage1AstStrFrag.str_lit(text: _t) => { }
                            Stage1AstStrFrag.str_interp(expr: sub) => {
                                if stage1_lower_expr_has_anon(sub) then {
                                    return true
                                }
                            }
                        }
                        i += 1
                    }
                    return false
                }
                _ => { return false }
            }
        }
        Stage1AstExprDesc.e_unit => { return false }
        Stage1AstExprDesc.e_var(name: _n) => { return false }
        Stage1AstExprDesc.e_self => { return false }
        Stage1AstExprDesc.e_unary(op: _op, operand: a) => { return stage1_lower_expr_has_anon(a) }
        Stage1AstExprDesc.e_as(value: a, ty: _ty) => { return stage1_lower_expr_has_anon(a) }
        Stage1AstExprDesc.e_is(value: a, ty: _ty) => { return stage1_lower_expr_has_anon(a) }
        Stage1AstExprDesc.e_binary(op: _op, left: a, right: b) => {
            if stage1_lower_expr_has_anon(a) then { return true }
            return stage1_lower_expr_has_anon(b)
        }
        Stage1AstExprDesc.e_range(start: a, stop: b, inclusive: _inc) => {
            if stage1_lower_expr_has_anon(a) then { return true }
            return stage1_lower_expr_has_anon(b)
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            if stage1_lower_expr_has_anon(callee) then { return true }
            let mutable i = 0
            while i < args.length() {
                if stage1_lower_expr_has_anon(args[i].arg_value) then { return true }
                i += 1
            }
            return false
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: _n, args: args) => {
            if stage1_lower_expr_has_anon(recv) then { return true }
            let mutable i = 0
            while i < args.length() {
                if stage1_lower_expr_has_anon(args[i].arg_value) then { return true }
                i += 1
            }
            return false
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: _n) => {
            return stage1_lower_expr_has_anon(recv)
        }
        Stage1AstExprDesc.e_index(target: a, index: b) => {
            if stage1_lower_expr_has_anon(a) then { return true }
            return stage1_lower_expr_has_anon(b)
        }
        Stage1AstExprDesc.e_slice(target: target, start_kind: start_kind, stop_kind: stop_kind) => {
            if stage1_lower_expr_has_anon(target) then { return true }
            when start_kind is {
                Stage1AstSliceStart.slice_start_omitted => { }
                Stage1AstSliceStart.slice_start_from(value: x) => {
                    if stage1_lower_expr_has_anon(x) then { return true }
                }
            }
            when stop_kind is {
                Stage1AstSliceStop.slice_stop_omitted => { }
                Stage1AstSliceStop.slice_stop_until(value: x) => {
                    if stage1_lower_expr_has_anon(x) then { return true }
                }
                Stage1AstSliceStop.slice_stop_through(value: x) => {
                    if stage1_lower_expr_has_anon(x) then { return true }
                }
            }
            return false
        }
        Stage1AstExprDesc.e_list(items: items) => {
            let mutable i = 0
            while i < items.length() {
                if stage1_lower_expr_has_anon(items[i]) then { return true }
                i += 1
            }
            return false
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                if stage1_lower_expr_has_anon(items[i]) then { return true }
                i += 1
            }
            return false
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable i = 0
            while i < entries.length() {
                if stage1_lower_expr_has_anon(entries[i].map_key) then { return true }
                if stage1_lower_expr_has_anon(entries[i].map_value) then { return true }
                i += 1
            }
            return false
        }
    }
    return false
}

function stage1_lower_block_has_anon(stmts: [Stage1AstStmt]) -> boolean {
    let mutable i = 0
    while i < stmts.length() {
        if stage1_lower_stmt_has_anon(stmts[i]) then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lower_stmt_has_anon(s: Stage1AstStmt) -> boolean {
    when s.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: _m, binding: _b, ty: _ty, value: value) => {
            return stage1_lower_expr_has_anon(value)
        }
        Stage1AstStmtDesc.s_assign(target: target, op: _op, value: value) => {
            if stage1_lower_expr_has_anon(target) then { return true }
            return stage1_lower_expr_has_anon(value)
        }
        Stage1AstStmtDesc.s_expr(value: e) => { return stage1_lower_expr_has_anon(e) }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            if stage1_lower_expr_has_anon(cond) then { return true }
            if stage1_lower_block_has_anon(then_block) then { return true }
            when else_block is {
                Option.some(value: b) => { return stage1_lower_block_has_anon(b) }
                Option.none => { return false }
            }
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            if stage1_lower_expr_has_anon(cond) then { return true }
            return stage1_lower_block_has_anon(body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => { return stage1_lower_block_has_anon(body) }
        Stage1AstStmtDesc.s_labeled(label: _label, inner: inner) => {
            return stage1_lower_stmt_has_anon(inner)
        }
        Stage1AstStmtDesc.s_for(bindings: _b, iterable: iterable, body: body) => {
            if stage1_lower_expr_has_anon(iterable) then { return true }
            return stage1_lower_block_has_anon(body)
        }
        Stage1AstStmtDesc.s_when(subject: subject, arms: arms) => {
            if stage1_lower_expr_has_anon(subject) then { return true }
            let mutable i = 0
            while i < arms.length() {
                let arm = arms[i]
                when arm.arm_guard is {
                    Option.some(value: g) => {
                        if stage1_lower_expr_has_anon(g) then { return true }
                    }
                    Option.none => { }
                }
                if stage1_lower_block_has_anon(arm.arm_body) then { return true }
                i += 1
            }
            return false
        }
        Stage1AstStmtDesc.s_break(label: _label) => { return false }
        Stage1AstStmtDesc.s_continue(label: _label) => { return false }
        Stage1AstStmtDesc.s_return(value: value) => {
            when value is {
                Option.some(value: e) => { return stage1_lower_expr_has_anon(e) }
                Option.none => { return false }
            }
        }
        Stage1AstStmtDesc.s_throw(value: e) => { return stage1_lower_expr_has_anon(e) }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            if stage1_lower_block_has_anon(body) then { return true }
            let mutable i = 0
            while i < catches.length() {
                if stage1_lower_block_has_anon(catches[i].catch_body) then { return true }
                i += 1
            }
            when finally_block is {
                Option.some(value: b) => { return stage1_lower_block_has_anon(b) }
                Option.none => { return false }
            }
        }
        Stage1AstStmtDesc.s_concurrently(body: _body) => { return true }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            let mutable i = 0
            while i < clauses.length() {
                let c = clauses[i]
                if stage1_lower_expr_has_anon(c.wait_expr) then { return true }
                if stage1_lower_block_has_anon(c.wait_body) then { return true }
                i += 1
            }
            return false
        }
    }
    return false
}

function stage1_lower_block_has_concurrently(stmts: [Stage1AstStmt]) -> boolean {
    let mutable i = 0
    while i < stmts.length() {
        if stage1_lower_stmt_has_concurrently(stmts[i]) then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lower_stmt_has_concurrently(s: Stage1AstStmt) -> boolean {
    when s.desc is {
        Stage1AstStmtDesc.s_concurrently(body: _body) => { return true }
        Stage1AstStmtDesc.s_let(is_mutable: _m, binding: _b, ty: _ty, value: _v) => { return false }
        Stage1AstStmtDesc.s_assign(target: _t, op: _op, value: _v) => { return false }
        Stage1AstStmtDesc.s_expr(value: _v) => { return false }
        Stage1AstStmtDesc.s_return(value: _v) => { return false }
        Stage1AstStmtDesc.s_throw(value: _v) => { return false }
        Stage1AstStmtDesc.s_break(label: _l) => { return false }
        Stage1AstStmtDesc.s_continue(label: _l) => { return false }
        Stage1AstStmtDesc.s_if(cond: _c, then_block: then_block, else_block: else_block) => {
            if stage1_lower_block_has_concurrently(then_block) then { return true }
            when else_block is {
                Option.some(value: b) => { return stage1_lower_block_has_concurrently(b) }
                Option.none => { return false }
            }
        }
        Stage1AstStmtDesc.s_while(cond: _c, body: body) => {
            return stage1_lower_block_has_concurrently(body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            return stage1_lower_block_has_concurrently(body)
        }
        Stage1AstStmtDesc.s_labeled(label: _l, inner: inner) => {
            return stage1_lower_stmt_has_concurrently(inner)
        }
        Stage1AstStmtDesc.s_for(bindings: _b, iterable: _i, body: body) => {
            return stage1_lower_block_has_concurrently(body)
        }
        Stage1AstStmtDesc.s_when(subject: _s, arms: arms) => {
            let mutable i = 0
            while i < arms.length() {
                if stage1_lower_block_has_concurrently(arms[i].arm_body) then {
                    return true
                }
                i += 1
            }
            return false
        }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            if stage1_lower_block_has_concurrently(body) then { return true }
            let mutable i = 0
            while i < catches.length() {
                if stage1_lower_block_has_concurrently(catches[i].catch_body) then {
                    return true
                }
                i += 1
            }
            when finally_block is {
                Option.some(value: b) => { return stage1_lower_block_has_concurrently(b) }
                Option.none => { return false }
            }
        }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            let mutable i = 0
            while i < clauses.length() {
                if stage1_lower_block_has_concurrently(clauses[i].wait_body) then {
                    return true
                }
                i += 1
            }
            return false
        }
    }
    return false
}

// ---------------------------------------------------------------- call helpers

record Stage1LowerModChoice {
    mc_module: string,
    mc_choice: Stage1LowerChoiceEntry,
}

function stage1_lower_lookup_none(ctx: Stage1LowerCtx, name: string) -> boolean {
    when stage1_lower_lookup(ctx, name) is {
        Option.none => { return true }
        Option.some(value: _b) => { return false }
    }
    return true
}

function stage1_lower_map_get_string_or(map: {string: string}, key: string, fallback: string) -> string {
    when maps.get(map, key) is {
        Option.some(value: v) => { return v }
        Option.none => { return fallback }
    }
    return fallback
}

function stage1_lower_field_params(fields: [Stage1AstFieldDecl]) -> [Stage1LowerParamSpec] {
    let mutable out: [Stage1LowerParamSpec] = []
    let mutable i = 0
    while i < fields.length() {
        let f = fields[i]
        out.push(Stage1LowerParamSpec(
            ps_name: f.fld_name,
            ps_type: f.fld_type,
            ps_default: Option.none))
        i += 1
    }
    return out
}

function stage1_lower_params_of_ast(params: [Stage1AstParam]) -> [Stage1LowerParamSpec] {
    let mutable out: [Stage1LowerParamSpec] = []
    let mutable i = 0
    while i < params.length() {
        let p = params[i]
        out.push(Stage1LowerParamSpec(
            ps_name: p.pname,
            ps_type: p.ptype,
            ps_default: p.pdefault))
        i += 1
    }
    return out
}

function stage1_lower_arity_error(pos: Stage1AstPos, name: string, expected: integer, got: integer) {
    let mutable expected_text = string(expected)
    let mutable expected_plural = "s"
    if expected == 1 then {
        expected_text = "1"
        expected_plural = ""
    }
    let mutable got_word = "were"
    if got == 1 then {
        got_word = "was"
    }
    stage1_lower_fail(pos,
        "`" + name + "` expects " + expected_text + " argument" + expected_plural
        + ", but " + string(got) + " " + got_word + " given")
}

function stage1_lower_lower_args_builtin(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    args: [Stage1AstCallArg]) -> [integer] {
    let mutable i = 0
    while i < args.length() {
        let arg = args[i]
        when arg.arg_name is {
            Option.some(value: _n) => {
                stage1_lower_fail(arg.arg_value.pos,
                    "built-in function `" + name + "` takes positional arguments only")
            }
            Option.none => { }
        }
        i += 1
    }
    let mutable slots: [integer] = []
    i = 0
    while i < args.length() {
        slots.push(stage1_lower_lower_expr(ctx, args[i].arg_value))
        i += 1
    }
    return slots
}

function stage1_lower_lower_and_builtin(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    builtin_name: string,
    arity_n: integer,
    args: [Stage1AstCallArg]) -> integer {
    let got = args.length()
    if got != arity_n then {
        stage1_lower_arity_error(pos, name, arity_n, got)
    }
    let slots = stage1_lower_lower_args_builtin(ctx, pos, name, args)
    let d = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
        dst: d, name: builtin_name, args: slots)))
    stage1_lower_emit_check_throw(ctx)
    return d
}

function stage1_lower_lower_builtin(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    args: [Stage1AstCallArg]) -> integer {
    if name == "string" then {
        let got = args.length()
        if got != 1 then {
            stage1_lower_arity_error(pos, name, 1, got)
        }
        let a = stage1_lower_lower_expr(ctx, args[0].arg_value)
        let d = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_to_string_value(payload: Stage1XirToStringValue(
            dst: d, src: a)))
        return d
    }
    if name == "print" then {
        let slots = stage1_lower_lower_args_builtin(ctx, pos, name, args)
        let d = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
            dst: d, name: "print", args: slots)))
        return d
    }
    if name == "write_string" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "write_string", 1, args)
    }
    if name == "clock_seconds" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "clock_seconds", 0, args)
    }
    if name == "format_fixed" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "format_fixed", 2, args)
    }
    if name == "sqrt" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "sqrt", 1, args)
    }
    if name == "new_string_builder" or name == "StringBuilder" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "new_string_builder", 0, args)
    }
    if name == "argument_integer" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "argument_integer", 2, args)
    }
    if name == "argument_string" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "argument_string", 2, args)
    }
    if name == "read_stdin_all" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "read_stdin_all", 0, args)
    }
    if name == "abs" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "abs", 1, args)
    }
    if name == "parse_integer" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "parse_integer", 1, args)
    }
    if name == "length" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "length", 1, args)
    }
    if name == "exit_program" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, "exit_program", 1, args)
    }
    if (name == "_runtime_fail" or name == "_runtime_parse_float" or name == "_runtime_math_floor"
        or name == "_runtime_math_ceil" or name == "_runtime_math_round"
        or name == "_runtime_math_trunc" or name == "_runtime_math_exp"
        or name == "_runtime_math_log" or name == "_runtime_math_log10"
        or name == "_runtime_math_sin" or name == "_runtime_math_cos"
        or name == "_runtime_math_tan" or name == "_runtime_math_asin"
        or name == "_runtime_math_acos" or name == "_runtime_math_atan"
        or name == "_runtime_math_is_nan" or name == "_runtime_math_is_finite"
        or name == "_runtime_math_is_infinite" or name == "_runtime_math_wrapping_negate"
        or name == "_runtime_bytes_new" or name == "_runtime_bytes_from_string"
        or name == "_runtime_bytes_to_string" or name == "_runtime_bytes_length"
        or name == "_runtime_bytes_copy" or name == "_runtime_bytes_clear") then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, name, 1, args)
    }
    if (name == "_runtime_math_pow" or name == "_runtime_math_atan2" or name == "_runtime_math_hypot"
        or name == "_runtime_math_wrapping_add" or name == "_runtime_math_wrapping_sub"
        or name == "_runtime_math_wrapping_mul" or name == "_runtime_format_scientific"
        or name == "_runtime_format_fixed" or name == "_runtime_bytes_get"
        or name == "_runtime_bytes_append_byte" or name == "_runtime_bytes_append_bytes"
        or name == "_runtime_bytes_append_string") then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, name, 2, args)
    }
    if name == "_runtime_bytes_set" or name == "_runtime_bytes_slice" then {
        return stage1_lower_lower_and_builtin(ctx, pos, name, name, 3, args)
    }
    when stage1_lower_runtime_builtin_arity(name) is {
        Option.some(value: arity) => {
            return stage1_lower_lower_and_builtin(ctx, pos, name, name, arity, args)
        }
        Option.none => { }
    }
    when stage1_lower_native_intrinsic_lookup(name) is {
        Option.some(value: info) => {
            let (arity, _ret) = info
            return stage1_lower_lower_and_builtin(ctx, pos, name, name, arity, args)
        }
        Option.none => {
            stage1_lower_fail(pos, "unknown built-in function `" + name + "`")
        }
    }
    return 0
}

function stage1_lower_find_param(params: [Stage1LowerParamSpec], name: string) -> Option<integer> {
    let mutable i = 0
    while i < params.length() {
        if params[i].ps_name == name then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function stage1_lower_resolve_call_args(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    what: string,
    scope_prefix: [(string, integer)],
    params: [Stage1LowerParamSpec],
    args: [Stage1AstCallArg]) -> [integer] {
    let n = params.length()
    let mutable slots: [Option<integer>] = []
    let mutable i = 0
    while i < n {
        slots.push(Option.none)
        i += 1
    }
    let mutable next_pos = 0
    let mutable saw_named = false
    let mutable ai = 0
    while ai < args.length() {
        let arg = args[ai]
        let mutable idx = 0
        when arg.arg_name is {
            Option.none => {
                if saw_named then {
                    stage1_lower_fail(arg.arg_value.pos, "positional arguments must come before named arguments")
                }
                if next_pos >= n then {
                    stage1_lower_fail(arg.arg_value.pos, "too many arguments for " + what)
                }
                idx = next_pos
                next_pos = next_pos + 1
            }
            Option.some(value: pname) => {
                saw_named = true
                when stage1_lower_find_param(params, pname) is {
                    Option.some(value: found_idx) => { idx = found_idx }
                    Option.none => {
                        stage1_lower_fail(arg.arg_value.pos,
                            what + " has no parameter named `" + pname + "`")
                    }
                }
            }
        }
        when slots[idx] is {
            Option.some(value: _prev) => {
                stage1_lower_fail(arg.arg_value.pos,
                    "the argument for `" + params[idx].ps_name + "` of " + what
                    + " is given more than once")
            }
            Option.none => { }
        }
        let slot = stage1_lower_lower_expr(ctx, arg.arg_value)
        stage1_lower_check_slot_expected(ctx, arg.arg_value.pos,
            "argument `" + params[idx].ps_name + "` of " + what,
            params[idx].ps_type, slot)
        slots[idx] = Option.some(value: slot)
        ai += 1
    }
    let mutable pi = 0
    while pi < n {
        when slots[pi] is {
            Option.some(value: _s) => { }
            Option.none => {
                let ps = params[pi]
                when ps.ps_default is {
                    Option.some(value: default_expr) => {
                        let mutable env_items: [(string, Stage1LowerBinding)] = []
                        let mutable k = 0
                        while k < scope_prefix.length() {
                            let (pn, pslot) = scope_prefix[k]
                            env_items.push((pn, Stage1LowerBinding(
                                b_slot: pslot, b_mutable: false, b_boxed: false)))
                            k += 1
                        }
                        k = 0
                        while k < pi {
                            let psj = params[k]
                            when slots[k] is {
                                Option.some(value: sj) => {
                                    env_items.push((psj.ps_name, Stage1LowerBinding(
                                        b_slot: sj, b_mutable: false, b_boxed: false)))
                                }
                                Option.none => { }
                            }
                            k += 1
                        }
                        let saved_scopes = ctx.scopes
                        let mutable new_scopes: [Stage1LowerScope] = [Stage1LowerScope(sc_items: env_items)]
                        ctx.scopes = new_scopes
                        let slot = stage1_lower_lower_expr(ctx, default_expr)
                        ctx.scopes = saved_scopes
                        stage1_lower_check_slot_expected(ctx, default_expr.pos,
                            "default for argument `" + ps.ps_name + "` of " + what,
                            ps.ps_type, slot)
                        slots[pi] = Option.some(value: slot)
                    }
                    Option.none => {
                        stage1_lower_fail(pos, "missing argument `" + ps.ps_name + "` for " + what)
                    }
                }
            }
        }
        pi += 1
    }
    let mutable out: [integer] = []
    i = 0
    while i < n {
        when slots[i] is {
            Option.some(value: s) => { out.push(s) }
            Option.none => { }
        }
        i += 1
    }
    return out
}

function stage1_lower_lower_string_frags(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    frags: [Stage1AstStrFrag]) -> integer {
    let mutable parts: [integer] = []
    let mutable i = 0
    while i < frags.length() {
        when frags[i] is {
            Stage1AstStrFrag.str_lit(text: s) => {
                let d = stage1_lower_new_slot(ctx)
                stage1_lower_emit(ctx, Stage1XirInstr.i_const_string(payload: Stage1XirConstString(
                    dst: d, text: s)))
                parts.push(d)
            }
            Stage1AstStrFrag.str_interp(expr: e) => {
                let s = stage1_lower_lower_expr(ctx, e)
                let d = stage1_lower_new_slot(ctx)
                stage1_lower_emit(ctx, Stage1XirInstr.i_to_string_value(payload: Stage1XirToStringValue(
                    dst: d, src: s)))
                parts.push(d)
            }
        }
        i += 1
    }
    if parts.length() == 0 then {
        let d = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_const_string(payload: Stage1XirConstString(
            dst: d, text: "")))
        return d
    }
    let mutable acc = parts[0]
    i = 1
    while i < parts.length() {
        let d = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_concat_string(payload: Stage1XirConcatString(
            dst: d, left: acc, right: parts[i])))
        acc = d
        i += 1
    }
    return acc
}

// ---------------------------------------------------------------- expression helpers

function stage1_lower_expr_var_name(e: Stage1AstExpr) -> Option<string> {
    when e.desc is {
        Stage1AstExprDesc.e_var(name: n) => { return Option.some(value: n) }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_lower_module_qualified_choice(ctx: Stage1LowerCtx, recv: Stage1AstExpr) -> Option<Stage1LowerModChoice> {
    when recv.desc is {
        Stage1AstExprDesc.e_member(receiver: inner, name: cname) => {
            when inner.desc is {
                Stage1AstExprDesc.e_var(name: mn) => {
                    if maps.contains_key(ctx.imports, mn) and stage1_lower_lookup_none(ctx, mn) then {
                        let m = stage1_lower_map_get_string_or(ctx.imports, mn, "")
                        let sym = stage1_lower_resolve_module_type_symbol(ctx.info, m, cname)
                        when maps.get(ctx.info.choices, sym) is {
                            Option.some(value: ce) => {
                                return Option.some(value: Stage1LowerModChoice(mc_module: m, mc_choice: ce))
                            }
                            Option.none => { }
                        }
                    }
                }
                _ => { }
            }
        }
        _ => { }
    }
    return Option.none
}

function stage1_lower_check_recv_mutable(ctx: Stage1LowerCtx, pos: Stage1AstPos, recv: Stage1AstExpr, name: string) {
    when stage1_lower_root_of_expr(recv) is {
        Option.some(value: root) => {
            when root is {
                Stage1LowerRoot.root_var(name: n) => {
                    when stage1_lower_lookup(ctx, n) is {
                        Option.some(value: b) => {
                            if not b.b_mutable then {
                                stage1_lower_fail(pos,
                                    "method `" + name + "` changes its receiver, but `" + n
                                    + "` is not declared with `let mutable`")
                            }
                        }
                        Option.none => { }
                    }
                }
                Stage1LowerRoot.root_self => {
                    when stage1_lower_lookup(ctx, "self") is {
                        Option.some(value: b) => {
                            if not b.b_mutable then {
                                stage1_lower_fail(pos,
                                    "method changes `self`, but this method is not declared with `mutable self`")
                            }
                        }
                        Option.none => { }
                    }
                }
            }
        }
        Option.none => { }
    }
}

function stage1_lower_variant_field_count_text(n: integer) -> string {
    let mutable plural = "s"
    if n == 1 then {
        plural = ""
    }
    return string(n) + " field" + plural
}

function stage1_lower_lower_closure_call(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    fn_slot: integer,
    args: [Stage1AstCallArg]) -> integer {
    let mutable saw_named = false
    let mutable arg_slots: [Stage1XirClosureArg] = []
    let mutable i = 0
    while i < args.length() {
        let a = args[i]
        when a.arg_name is {
            Option.none => {
                if saw_named then {
                    stage1_lower_fail(a.arg_value.pos, "positional arguments must come before named arguments")
                }
                let slot = stage1_lower_lower_expr(ctx, a.arg_value)
                arg_slots.push(Stage1XirClosureArg(arg_name: Option.none, slot: slot))
            }
            Option.some(value: n) => {
                saw_named = true
                let slot = stage1_lower_lower_expr(ctx, a.arg_value)
                arg_slots.push(Stage1XirClosureArg(
                    arg_name: Option.some(value: n), slot: slot))
            }
        }
        i += 1
    }
    let d = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_call_closure(payload: Stage1XirCallClosure(
        dst: d, fn: fn_slot, args: arg_slots)))
    stage1_lower_emit_check_throw(ctx)
    return d
}

function stage1_lower_bind_binding(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    is_mutable: boolean,
    ann: Option<Stage1AstTyp>,
    binding: Stage1AstBinding,
    value_slot: integer) {
    when binding is {
        Stage1AstBinding.b_name(name: n) => {
            let boxed = is_mutable and ctx.box_mutable_locals
            let slot = stage1_lower_declare_new(ctx, pos, n, is_mutable, boxed)
            let mutable handled_ann = false
            when ann is {
                Option.some(value: t) => {
                    if not stage1_lower_typ_is_infer(t) then {
                        handled_ann = true
                        let norm = stage1_lower_normalize_qualified_type(
                            ctx.info, ctx.imports, ctx.module_name, pos, t)
                        stage1_lower_check_slot_expected(ctx, pos,
                            "binding `" + n + "`", norm, value_slot)
                        if boxed then {
                            stage1_lower_emit(ctx, Stage1XirInstr.i_box_new(payload: Stage1XirBoxNew(
                                dst: slot, init: value_slot)))
                        } else {
                            stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                                dst: slot, src: value_slot)))
                            maps.set(ctx.slot_types, slot, norm)
                            maps.set(ctx.slot_declared, slot, norm)
                        }
                    }
                }
                Option.none => { }
            }
            if not handled_ann then {
                if boxed then {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_box_new(payload: Stage1XirBoxNew(
                        dst: slot, init: value_slot)))
                } else {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                        dst: slot, src: value_slot)))
                }
            }
        }
        Stage1AstBinding.b_wild => { }
        Stage1AstBinding.b_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                let t = stage1_lower_new_slot(ctx)
                stage1_lower_emit(ctx, Stage1XirInstr.i_tuple_get(payload: Stage1XirTupleGet(
                    dst: t, obj: value_slot, index: i)))
                stage1_lower_bind_binding(ctx, pos, is_mutable, Option.none, items[i], t)
                i += 1
            }
        }
    }
}

function stage1_lower_lower_function_ref(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    name: string,
    fd: Stage1AstFuncDecl) -> integer {
    let mutable i = 0
    while i < fd.fparams.length() {
        when fd.fparams[i].pdefault is {
            Option.some(value: _d) => {
                stage1_lower_fail(pos,
                    "function `" + name + "` has default parameters and cannot be used as a function value yet")
            }
            Option.none => { }
        }
        i += 1
    }
    if stage1_lower_string_contains_char(name, '#') then {
        stage1_lower_fail(pos, "record methods cannot be used as first-class function values yet")
    }
    let d = stage1_lower_new_slot(ctx)
    let mutable captures: [integer] = []
    stage1_lower_emit(ctx, Stage1XirInstr.i_make_closure(payload: Stage1XirMakeClosure(
        dst: d, name: name, captures: captures)))
    let mutable ret: Stage1AstTyp = Stage1AstTyp.basic(name: "unit")
    when fd.fret is {
        Option.some(value: t) => { ret = t }
        Option.none => { }
    }
    let arg_types = stage1_lower_param_types(fd.fparams)
    let ty = Stage1AstTyp.func_of(args: arg_types, ret: ret)
    stage1_lower_set_slot_type(ctx, d, ty)
    maps.set(ctx.slot_declared, d, ty)
    return d
}

function stage1_lower_param_types(params: [Stage1AstParam]) -> [Stage1AstTyp] {
    let mutable out: [Stage1AstTyp] = []
    let mutable i = 0
    while i < params.length() {
        out.push(params[i].ptype)
        i += 1
    }
    return out
}

function stage1_lower_concat_params(a: [Stage1AstParam], b: [Stage1AstParam]) -> [Stage1AstParam] {
    let mutable out: [Stage1AstParam] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i])
        i += 1
    }
    i = 0
    while i < b.length() {
        out.push(b[i])
        i += 1
    }
    return out
}

function stage1_lower_lower_anon_func(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    fd: Stage1AstFuncDecl) -> integer {
    let mutable i = 0
    while i < fd.fparams.length() {
        if fd.fparams[i].pself then {
            stage1_lower_fail(pos,
                "an anonymous function cannot declare `self`; declare it as a method on a record instead")
        }
        i += 1
    }
    i = 0
    while i < fd.fparams.length() {
        when fd.fparams[i].pdefault is {
            Option.some(value: _d) => {
                stage1_lower_fail(pos,
                    "anonymous functions with default parameter values are not supported yet; pass every argument explicitly")
            }
            Option.none => { }
        }
        i += 1
    }
    let free = stage1_lower_free_vars_func(fd)
    let mutable captured_names: [string] = []
    let mutable captured_bindings: [Stage1LowerBinding] = []
    i = 0
    while i < free.length() {
        when stage1_lower_lookup(ctx, free[i]) is {
            Option.some(value: b) => {
                captured_names.push(free[i])
                captured_bindings.push(b)
            }
            Option.none => { }
        }
        i += 1
    }
    let mutable hidden_params: [Stage1AstParam] = []
    let mutable capture_boxed: [boolean] = []
    i = 0
    while i < captured_names.length() {
        let b = captured_bindings[i]
        let mutable ptype = Stage1AstTyp.infer
        if not b.b_boxed then {
            when stage1_lower_slot_type(ctx, b.b_slot) is {
                Option.some(value: t) => { ptype = t }
                Option.none => { }
            }
        }
        hidden_params.push(Stage1AstParam(
            pname: captured_names[i],
            ptype: ptype,
            pdefault: Option.none,
            pmutable: b.b_mutable,
            pself: false,
            ppos: pos))
        capture_boxed.push(b.b_boxed)
        i += 1
    }
    let mutable capture_slots: [integer] = []
    i = 0
    while i < captured_names.length() {
        let b = captured_bindings[i]
        if b.b_boxed then {
            capture_slots.push(b.b_slot)
        } else {
            let var_expr = Stage1AstExpr(
                desc: Stage1AstExprDesc.e_var(name: captured_names[i]),
                pos: pos)
            capture_slots.push(stage1_lower_lower_expr(ctx, var_expr))
        }
        i += 1
    }
    let n = ctx.info.lambda_counter
    ctx.info.lambda_counter = n + 1
    let lname = "$anon_" + string(n)
    let lifted = Stage1AstFuncDecl(
        fname: lname,
        ftype_params: fd.ftype_params,
        fwhere: fd.fwhere,
        fparams: stage1_lower_concat_params(hidden_params, fd.fparams),
        fret: fd.fret,
        fbody: fd.fbody,
        fmethod: fd.fmethod,
        fexport: fd.fexport,
        fnaked: fd.fnaked,
        fpos: fd.fpos,
        fmodule: ctx.module_name)
    ctx.info.extra_functions.push(Stage1LowerExtraFunc(
        ex_fd: lifted,
        ex_capture_count: hidden_params.length(),
        ex_capture_boxed: capture_boxed))
    let d = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_make_closure(payload: Stage1XirMakeClosure(
        dst: d, name: lname, captures: capture_slots)))
    let mutable ret: Stage1AstTyp = Stage1AstTyp.basic(name: "unit")
    when fd.fret is {
        Option.some(value: t) => { ret = t }
        Option.none => { }
    }
    let ty = Stage1AstTyp.func_of(args: stage1_lower_param_types(fd.fparams), ret: ret)
    stage1_lower_set_slot_type(ctx, d, ty)
    maps.set(ctx.slot_declared, d, ty)
    return d
}

// ---------------------------------------------------------------- expression lowering

function stage1_lower_lower_inline_asm(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    ia: Stage1AstInlineAsm) -> integer {
    if ia.ia_naked and not ctx.in_naked then {
        stage1_lower_fail(ia.ia_pos, "`naked_asm` can only be used inside a `naked function`")
    }
    if (ia.ia_outputs.length() != 0 or ia.ia_inputs.length() != 0 or ia.ia_clobbers.length() != 0) and ctx.in_naked then {
        stage1_lower_fail(ia.ia_pos, "asm in a naked function cannot have operands or clobbers")
    }
    let mutable outs: [Stage1XirAsmOperand] = []
    let mutable i = 0
    while i < ia.ia_outputs.length() {
        let op = ia.ia_outputs[i]
        let c = stage1_lower_trim_asm_string(op.ao_constraint)
        if c == "" then {
            stage1_lower_fail(op.ao_pos, "an asm output constraint cannot be empty")
        }
        if c[0] != '=' and c[0] != '+' then {
            stage1_lower_fail(op.ao_pos, "an asm output constraint must start with `=` or `+`")
        }
        when stage1_lower_expr_var_name(op.ao_expr) is {
            Option.none => {
                stage1_lower_fail(op.ao_pos, "an inline asm output must be a mutable variable")
            }
            Option.some(value: name) => {
                when stage1_lower_lookup(ctx, name) is {
                    Option.some(value: b) => {
                        if not b.b_mutable then {
                            stage1_lower_fail(op.ao_pos,
                                "inline asm output `" + name + "` must be declared with `let mutable`")
                        }
                        if b.b_boxed then {
                            stage1_lower_fail(op.ao_pos,
                                "inline asm output cannot target a captured mutable variable")
                        }
                        outs.push(Stage1XirAsmOperand(operand: c, slot: b.b_slot))
                    }
                    Option.none => {
                        stage1_lower_fail(op.ao_pos,
                            "unknown inline asm output variable `" + name + "`")
                    }
                }
            }
        }
        i += 1
    }
    let mutable ins: [Stage1XirAsmOperand] = []
    i = 0
    while i < ia.ia_inputs.length() {
        let op = ia.ia_inputs[i]
        let c = stage1_lower_trim_asm_string(op.ao_constraint)
        if c == "" then {
            stage1_lower_fail(op.ao_pos, "an asm input constraint cannot be empty")
        }
        let slot = stage1_lower_lower_expr(ctx, op.ao_expr)
        let mutable bad_type = false
        when stage1_lower_slot_type(ctx, slot) is {
            Option.some(value: st) => {
                when st is {
                    Stage1AstTyp.basic(name: bn) => {
                        if bn != "integer" and bn != "float" and bn != "boolean" and bn != "character" then {
                            bad_type = true
                        }
                    }
                    _ => { bad_type = true }
                }
            }
            Option.none => { }
        }
        if bad_type then {
            stage1_lower_fail(op.ao_pos,
                "an inline asm operand must be an integer, float, boolean, or character")
        }
        ins.push(Stage1XirAsmOperand(operand: c, slot: slot))
        i += 1
    }
    let mutable clobbers: [string] = []
    i = 0
    while i < ia.ia_clobbers.length() {
        let t = stage1_lower_trim_asm_string(ia.ia_clobbers[i])
        if t == "" then {
            stage1_lower_fail(ia.ia_pos, "an asm clobber cannot be empty")
        }
        clobbers.push(t)
        i += 1
    }
    let d = stage1_lower_new_slot(ctx)
    stage1_lower_set_slot_type(ctx, d, stage1_lower_typ_basic("unit"))
    stage1_lower_emit(ctx, Stage1XirInstr.i_inline_asm(payload: Stage1XirInlineAsm(
        dst: d,
        template: ia.ia_template,
        outputs: outs,
        inputs: ins,
        clobbers: clobbers)))
    return d
}

function stage1_lower_lower_expr(mutable ctx: Stage1LowerCtx, e: Stage1AstExpr) -> integer {
    when e.desc is {
        Stage1AstExprDesc.e_lit(lit: lit) => {
            when lit is {
                Stage1AstLiteral.int_lit(value: n) => {
                    let d = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                        dst: d, value: n)))
                    return d
                }
                Stage1AstLiteral.float_lit(value: f) => {
                    let d = stage1_lower_new_slot(ctx)
                    let bits = math.to_bits(f)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(
                        dst: d, bits: bits)))
                    return d
                }
                Stage1AstLiteral.bool_lit(value: b) => {
                    let d = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(
                        dst: d, value: b)))
                    return d
                }
                Stage1AstLiteral.char_lit(value: c) => {
                    let d = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_char(payload: Stage1XirConstChar(
                        dst: d, value: c)))
                    return d
                }
                Stage1AstLiteral.string_lit(fragments: frags) => {
                    return stage1_lower_lower_string_frags(ctx, e.pos, frags)
                }
                Stage1AstLiteral.raw_string_lit(value: s) => {
                    let d = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_string(payload: Stage1XirConstString(
                        dst: d, text: s)))
                    return d
                }
                Stage1AstLiteral.none_lit => {
                    let d = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_const_none(dst: d))
                    return d
                }
            }
        }
        Stage1AstExprDesc.e_unit => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_unit(dst: d))
            return d
        }
        Stage1AstExprDesc.e_var(name: name) => {
            when stage1_lower_lookup(ctx, name) is {
                Option.some(value: b) => {
                    if b.b_boxed then {
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_box_get(payload: Stage1XirBoxGet(
                            dst: d, box: b.b_slot)))
                        return d
                    }
                    return b.b_slot
                }
                Option.none => {
                    if maps.contains_key(ctx.info.constants, name) then {
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_get_global(payload: Stage1XirGetGlobal(
                            dst: d, name: name)))
                        return d
                    }
                    when maps.get(ctx.info.funcs, name) is {
                        Option.some(value: fd) => {
                            return stage1_lower_lower_function_ref(ctx, e.pos, name, fd)
                        }
                        Option.none => {
                            stage1_lower_fail(e.pos, "unknown name `" + name + "`")
                        }
                    }
                }
            }
        }
        Stage1AstExprDesc.e_self => {
            when stage1_lower_lookup(ctx, "self") is {
                Option.some(value: b) => {
                    if b.b_boxed then {
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_box_get(payload: Stage1XirBoxGet(
                            dst: d, box: b.b_slot)))
                        return d
                    }
                    return b.b_slot
                }
                Option.none => {
                    stage1_lower_fail(e.pos, "`self` can only be used inside a method")
                }
            }
        }
        Stage1AstExprDesc.e_unary(op: op, operand: a) => {
            let sa = stage1_lower_lower_expr(ctx, a)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_unary(payload: Stage1XirUnary(
                dst: d, op: op, src: sa)))
            return d
        }
        Stage1AstExprDesc.e_binary(op: op, left: a, right: b) => {
            if op == "and" or op == "or" then {
                let d = stage1_lower_new_slot(ctx)
                let end_lbl = stage1_lower_fresh_label(ctx)
                let mutable init_bool = false
                if op == "or" then {
                    init_bool = true
                }
                stage1_lower_emit(ctx, Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(
                    dst: d, value: init_bool)))
                let sa = stage1_lower_lower_expr(ctx, a)
                if op == "and" then {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                        src: sa, label: end_lbl)))
                } else {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(
                        src: sa, label: end_lbl)))
                }
                let sb = stage1_lower_lower_expr(ctx, b)
                stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                    dst: d, src: sb)))
                stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
                return d
            }
            let sa = stage1_lower_lower_expr(ctx, a)
            let sb = stage1_lower_lower_expr(ctx, b)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                dst: d, op: op, left: sa, right: sb)))
            return d
        }
        Stage1AstExprDesc.e_range(start: a, stop: b, inclusive: inclusive) => {
            let sa = stage1_lower_lower_expr(ctx, a)
            let sb = stage1_lower_lower_expr(ctx, b)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_make_range(payload: Stage1XirMakeRange(
                dst: d, start: sa, stop: sb, inclusive: inclusive)))
            return d
        }
        Stage1AstExprDesc.e_is(value: a, ty: ty) => {
            let sa = stage1_lower_lower_expr(ctx, a)
            return stage1_lower_emit_type_test(ctx, sa, ty, e.pos)
        }
        Stage1AstExprDesc.e_as(value: a, ty: ty) => {
            let sa = stage1_lower_lower_expr(ctx, a)
            when ty is {
                Stage1AstTyp.union_of(items: _items) => {
                    stage1_lower_fail(e.pos, "`as` needs a single target type, not a union")
                }
                _ => { }
            }
            let tt = stage1_lower_typetest_of_type(ctx, e.pos, ty)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_as_type(payload: Stage1XirAsType(
                dst: d, src: sa, ty: tt)))
            return d
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            let callee_var = stage1_lower_expr_var_name(callee)
            when callee_var is {
                Option.some(value: name) => {
                    if maps.contains_key(ctx.info.funcs, name) then {
                        let mutable fd_opt: Option<Stage1AstFuncDecl> = Option.none
                        when maps.get(ctx.info.funcs, name) is {
                            Option.some(value: fd) => { fd_opt = Option.some(value: fd) }
                            Option.none => { }
                        }
                        let mutable fd = Stage1AstFuncDecl(
                            fname: "", ftype_params: [], fwhere: [], fparams: [],
                            fret: Option.none, fbody: [], fmethod: false,
                            fexport: false, fnaked: false,
                            fpos: e.pos, fmodule: Option.none)
                        when fd_opt is {
                            Option.some(value: fdv) => { fd = fdv }
                            Option.none => { }
                        }
                        let params = stage1_lower_params_of_ast(fd.fparams)
                        let mutable empty_prefix: [(string, integer)] = []
                        let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                            "function `" + name + "`", empty_prefix, params, args)
                        stage1_lower_check_where_constraints(ctx, e.pos,
                            "function `" + name + "`", fd.ftype_params, fd.fwhere, params, slots)
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_call(payload: Stage1XirCall(
                            dst: d, name: name, args: slots)))
                        stage1_lower_emit_check_throw(ctx)
                        return d
                    }
                    if maps.contains_key(ctx.info.records, name) then {
                        let mutable re_opt: Option<Stage1LowerRecordEntry> = Option.none
                        when maps.get(ctx.info.records, name) is {
                            Option.some(value: re) => { re_opt = Option.some(value: re) }
                            Option.none => { }
                        }
                        let mutable re = Stage1LowerRecordEntry(
                            re_name: name, re_id: 0, re_type_params: [], re_where: [],
                            re_fields: [], re_methods: {})
                        when re_opt is {
                            Option.some(value: rev) => { re = rev }
                            Option.none => { }
                        }
                        let params = stage1_lower_field_params(re.re_fields)
                        let mutable empty_prefix: [(string, integer)] = []
                        let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                            "record `" + name + "`", empty_prefix, params, args)
                        stage1_lower_check_where_constraints(ctx, e.pos,
                            "record `" + name + "`", re.re_type_params, re.re_where, params, slots)
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_record_new(payload: Stage1XirRecordNew(
                            dst: d, record_id: re.re_id, fields: slots)))
                        return d
                    }
                    if name == "Channel" then {
                        if args.length() != 0 then {
                            stage1_lower_fail(e.pos,
                                "Channel creation takes no arguments; write `Channel<type>()` or `Channel()`")
                        }
                        let d = stage1_lower_new_slot(ctx)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_channel_new(dst: d))
                        stage1_lower_set_slot_type(ctx, d, Stage1AstTyp.channel_of(
                            elem: Stage1AstTyp.infer, direction: Option.none))
                        return d
                    }
                    if stage1_lower_is_builtin_name(name) then {
                        return stage1_lower_lower_builtin(ctx, e.pos, name, args)
                    }
                    if maps.contains_key(ctx.info.choices, name) then {
                        stage1_lower_fail(e.pos,
                            "`" + name + "` is a choice type; construct a variant with `" + name + ".variant(...)`")
                    }
                    if (not stage1_lower_lookup_none(ctx, name)) or maps.contains_key(ctx.info.constants, name) then {
                        let fn_slot = stage1_lower_lower_expr(ctx, callee)
                        return stage1_lower_lower_closure_call(ctx, e.pos, fn_slot, args)
                    }
                    stage1_lower_fail(e.pos, "unknown function or type `" + name + "`")
                }
                Option.none => { }
            }
            let fn_slot = stage1_lower_lower_expr(ctx, callee)
            return stage1_lower_lower_closure_call(ctx, e.pos, fn_slot, args)
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: name, args: args) => {
            let mq = stage1_lower_module_qualified_choice(ctx, recv)
            when mq is {
                Option.some(value: mc) => {
                    let ce = mc.mc_choice
                    stage1_lower_check_ctx_type_symbol_visible(ctx, mc.mc_module, ce.ce_name, e.pos)
                    when maps.get(ce.ce_variants, name) is {
                        Option.none => {
                            stage1_lower_fail(e.pos,
                                "choice `" + ce.ce_name + "` has no variant named `" + name + "`")
                        }
                        Option.some(value: cv) => {
                            let params = stage1_lower_field_params(cv.cv_fields)
                            let mutable empty_prefix: [(string, integer)] = []
                            let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                                "variant `" + ce.ce_name + "." + name + "`", empty_prefix, params, args)
                            stage1_lower_check_where_constraints(ctx, e.pos,
                                "variant `" + ce.ce_name + "." + name + "`",
                                ce.ce_type_params, ce.ce_where, params, slots)
                            let d = stage1_lower_new_slot(ctx)
                            stage1_lower_emit(ctx, Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
                                dst: d, choice_id: ce.ce_id, variant_id: cv.cv_id, fields: slots)))
                            return d
                        }
                    }
                }
                Option.none => { }
            }
            let recv_var = stage1_lower_expr_var_name(recv)
            when recv_var is {
                Option.some(value: tname) => {
                    if maps.contains_key(ctx.info.choices, tname) then {
                        let mutable ce_opt: Option<Stage1LowerChoiceEntry> = Option.none
                        when maps.get(ctx.info.choices, tname) is {
                            Option.some(value: ce) => { ce_opt = Option.some(value: ce) }
                            Option.none => { }
                        }
                        let mutable ce = Stage1LowerChoiceEntry(
                            ce_name: tname, ce_id: 0, ce_type_params: [], ce_where: [],
                            ce_variants: {}, ce_list: [])
                        when ce_opt is {
                            Option.some(value: cev) => { ce = cev }
                            Option.none => { }
                        }
                        when maps.get(ce.ce_variants, name) is {
                            Option.none => {
                                stage1_lower_fail(e.pos,
                                    "choice `" + tname + "` has no variant named `" + name + "`")
                            }
                            Option.some(value: cv) => {
                                let params = stage1_lower_field_params(cv.cv_fields)
                                let mutable empty_prefix: [(string, integer)] = []
                                let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                                    "variant `" + tname + "." + name + "`", empty_prefix, params, args)
                                stage1_lower_check_where_constraints(ctx, e.pos,
                                    "variant `" + tname + "." + name + "`",
                                    ce.ce_type_params, ce.ce_where, params, slots)
                                let d = stage1_lower_new_slot(ctx)
                                stage1_lower_emit(ctx, Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
                                    dst: d, choice_id: ce.ce_id, variant_id: cv.cv_id, fields: slots)))
                                return d
                            }
                        }
                    }
                    if maps.contains_key(ctx.imports, tname) and stage1_lower_lookup_none(ctx, tname) then {
                        let module_name = stage1_lower_map_get_string_or(ctx.imports, tname, "")
                        when stage1_lower_find_module_function(ctx.info, module_name, name) is {
                            Option.some(value: fname) => {
                                stage1_lower_check_ctx_symbol_visible(ctx, module_name, fname, e.pos)
                                let mutable fd_opt: Option<Stage1AstFuncDecl> = Option.none
                                when maps.get(ctx.info.funcs, fname) is {
                                    Option.some(value: fd) => { fd_opt = Option.some(value: fd) }
                                    Option.none => { }
                                }
                                let mutable fd = Stage1AstFuncDecl(
                                    fname: "", ftype_params: [], fwhere: [], fparams: [],
                                    fret: Option.none, fbody: [], fmethod: false,
                                    fexport: false, fnaked: false,
                                    fpos: e.pos, fmodule: Option.none)
                                when fd_opt is {
                                    Option.some(value: fdv) => { fd = fdv }
                                    Option.none => { }
                                }
                                let params = stage1_lower_params_of_ast(fd.fparams)
                                let mutable empty_prefix: [(string, integer)] = []
                                let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                                    "function `" + fname + "`", empty_prefix, params, args)
                                stage1_lower_check_where_constraints(ctx, e.pos,
                                    "function `" + fname + "`", fd.ftype_params, fd.fwhere, params, slots)
                                let d = stage1_lower_new_slot(ctx)
                                stage1_lower_emit(ctx, Stage1XirInstr.i_call(payload: Stage1XirCall(
                                    dst: d, name: fname, args: slots)))
                                stage1_lower_emit_check_throw(ctx)
                                return d
                            }
                            Option.none => {
                                let rec_sym = stage1_lower_resolve_module_type_symbol(ctx.info, module_name, name)
                                when maps.get(ctx.info.records, rec_sym) is {
                                    Option.some(value: re) => {
                                        stage1_lower_check_ctx_type_symbol_visible(ctx, module_name, rec_sym, e.pos)
                                        let params = stage1_lower_field_params(re.re_fields)
                                        let mutable empty_prefix: [(string, integer)] = []
                                        let slots = stage1_lower_resolve_call_args(ctx, e.pos,
                                            "record `" + name + "`", empty_prefix, params, args)
                                        stage1_lower_check_where_constraints(ctx, e.pos,
                                            "record `" + name + "`", re.re_type_params, re.re_where, params, slots)
                                        let d = stage1_lower_new_slot(ctx)
                                        stage1_lower_emit(ctx, Stage1XirInstr.i_record_new(payload: Stage1XirRecordNew(
                                            dst: d, record_id: re.re_id, fields: slots)))
                                        return d
                                    }
                                    Option.none => {
                                        stage1_lower_fail(e.pos,
                                            "module `" + module_name + "` has no function named `" + name + "`")
                                    }
                                }
                            }
                        }
                    }
                }
                Option.none => { }
            }
            let recv_slot = stage1_lower_lower_expr(ctx, recv)
            let mutable channel_result: Option<integer> = Option.none
            if name == "send" then {
                when stage1_lower_channel_type_of_slot(ctx, recv_slot) is {
                    Option.some(value: cty) => {
                        if args.length() != 1 then {
                            stage1_lower_fail(e.pos,
                                "channel `.send(value)` expects exactly one value argument")
                        }
                        when cty is {
                            Stage1AstTyp.channel_of(elem: elem, direction: dir) => {
                                when dir is {
                                    Option.some(value: d) => {
                                        if d == "receive" then {
                                            stage1_lower_fail(e.pos,
                                                "cannot send on a receive-only `Channel<receive: T>`")
                                        }
                                    }
                                    Option.none => { }
                                }
                                let arg = args[0]
                                when arg.arg_name is {
                                    Option.some(value: _n) => {
                                        stage1_lower_fail(arg.arg_value.pos,
                                            "channel `.send(value)` takes a positional argument")
                                    }
                                    Option.none => { }
                                }
                                let v = stage1_lower_lower_expr(ctx, arg.arg_value)
                                if not stage1_lower_typ_is_infer(elem) then {
                                    when stage1_lower_slot_type(ctx, v) is {
                                        Option.some(value: actual) => {
                                            stage1_lower_check_basic_types(e.pos, "channel send", elem, actual)
                                        }
                                        Option.none => { }
                                    }
                                }
                                stage1_lower_emit(ctx, Stage1XirInstr.i_channel_send(payload: Stage1XirChannelSend(
                                    channel: recv_slot, value: v)))
                                let d = stage1_lower_new_slot(ctx)
                                stage1_lower_emit(ctx, Stage1XirInstr.i_const_unit(dst: d))
                                channel_result = Option.some(value: d)
                            }
                            _ => { }
                        }
                    }
                    Option.none => { }
                }
            } else if name == "receive" then {
                when stage1_lower_channel_type_of_slot(ctx, recv_slot) is {
                    Option.some(value: cty) => {
                        if args.length() != 0 then {
                            stage1_lower_fail(e.pos, "channel `.receive()` takes no arguments")
                        }
                        when cty is {
                            Stage1AstTyp.channel_of(elem: elem, direction: dir) => {
                                when dir is {
                                    Option.some(value: d) => {
                                        if d == "send" then {
                                            stage1_lower_fail(e.pos,
                                                "cannot receive from a send-only `Channel<send: T>`")
                                        }
                                    }
                                    Option.none => { }
                                }
                                let d = stage1_lower_new_slot(ctx)
                                stage1_lower_emit(ctx, Stage1XirInstr.i_channel_receive(payload: Stage1XirChannelReceive(
                                    dst: d, channel: recv_slot)))
                                if not stage1_lower_typ_is_infer(elem) then {
                                    stage1_lower_set_slot_type(ctx, d, elem)
                                }
                                channel_result = Option.some(value: d)
                            }
                            _ => { }
                        }
                    }
                    Option.none => { }
                }
            }
            when channel_result is {
                Option.some(value: d) => { return d }
                Option.none => { }
            }
            if stage1_lower_is_mutating_method(name) then {
                stage1_lower_check_recv_mutable(ctx, e.pos, recv, name)
            }
            let mutable record_recv: Option<Stage1LowerRecordEntry> = Option.none
            when stage1_lower_slot_type(ctx, recv_slot) is {
                Option.some(value: ty) => {
                    record_recv = stage1_lower_resolve_record_ty(ctx.info, [], ty)
                }
                Option.none => { }
            }
            let mutable method_result: Option<integer> = Option.none
            when record_recv is {
                Option.some(value: re) => {
                    when maps.get(re.re_methods, name) is {
                        Option.some(value: mfd) => {
                            let mutable has_self = false
                            let mutable mutable_self = false
                            let mutable pi = 0
                            while pi < mfd.fparams.length() {
                                let p = mfd.fparams[pi]
                                if p.pself then {
                                    has_self = true
                                    if p.pmutable then {
                                        mutable_self = true
                                    }
                                }
                                pi += 1
                            }
                            if mutable_self then {
                                stage1_lower_check_recv_mutable(ctx, e.pos, recv, name)
                            }
                            let mutable non_self: [Stage1AstParam] = []
                            pi = 0
                            while pi < mfd.fparams.length() {
                                if not mfd.fparams[pi].pself then {
                                    non_self.push(mfd.fparams[pi])
                                }
                                pi += 1
                            }
                            let params = stage1_lower_params_of_ast(non_self)
                            let mutable scope_prefix: [(string, integer)] = []
                            if has_self then {
                                scope_prefix.push(("self", recv_slot))
                            }
                            let resolved = stage1_lower_resolve_call_args(ctx, e.pos,
                                "method `" + name + "` of record `" + re.re_name + "`",
                                scope_prefix, params, args)
                            let mutable method_type_params: [string] = []
                            let mutable method_where: [Stage1AstWhereConstraint] = []
                            let mutable mti = 0
                            while mti < mfd.ftype_params.length() {
                                method_type_params.push(mfd.ftype_params[mti])
                                mti += 1
                            }
                            mti = 0
                            while mti < re.re_type_params.length() {
                                method_type_params.push(re.re_type_params[mti])
                                mti += 1
                            }
                            mti = 0
                            while mti < mfd.fwhere.length() {
                                method_where.push(mfd.fwhere[mti])
                                mti += 1
                            }
                            mti = 0
                            while mti < re.re_where.length() {
                                method_where.push(re.re_where[mti])
                                mti += 1
                            }
                            stage1_lower_check_where_constraints(ctx, e.pos,
                                "method `" + name + "` of record `" + re.re_name + "`",
                                method_type_params, method_where, params, resolved)
                            let mutable full_slots: [integer] = []
                            let mutable ri = 0
                            pi = 0
                            while pi < mfd.fparams.length() {
                                let p = mfd.fparams[pi]
                                if p.pself then {
                                    full_slots.push(recv_slot)
                                } else {
                                    if ri >= resolved.length() then {
                                        stage1_lower_fail(e.pos, "internal: missing method argument slot")
                                    }
                                    full_slots.push(resolved[ri])
                                    ri += 1
                                }
                                pi += 1
                            }
                            let d = stage1_lower_new_slot(ctx)
                            stage1_lower_emit(ctx, Stage1XirInstr.i_call(payload: Stage1XirCall(
                                dst: d, name: mfd.fname, args: full_slots)))
                            stage1_lower_emit_check_throw(ctx)
                            method_result = Option.some(value: d)
                        }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
            when method_result is {
                Option.some(value: d) => { return d }
                Option.none => { }
            }
            let slots = stage1_lower_lower_args_builtin(ctx, e.pos, "." + name, args)
            let d = stage1_lower_new_slot(ctx)
            let mutable handled_built = false
            when stage1_lower_slot_type(ctx, recv_slot) is {
                Option.some(value: rt) => {
                    if stage1_lower_typ_is_list_or_array(rt) and name == "length" and slots.length() == 0 then {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_typed_list_length(payload: Stage1XirTypedListLength(
                            dst: d, obj: recv_slot)))
                        handled_built = true
                    } else if stage1_lower_typ_is_builder(rt) and name == "clear" and slots.length() == 0 then {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_typed_builder_clear(payload: Stage1XirTypedBuilderClear(
                            dst: d, obj: recv_slot)))
                        handled_built = true
                    } else if stage1_lower_typ_is_builder(rt) and name == "append_char" and slots.length() == 1 then {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_typed_builder_append_char(payload: Stage1XirTypedBuilderAppendChar(
                            dst: d, obj: recv_slot, value: slots[0])))
                        handled_built = true
                    } else if stage1_lower_typ_is_builder(rt) and name == "to_string" and slots.length() == 0 then {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_typed_builder_to_string(payload: Stage1XirTypedBuilderToString(
                            dst: d, obj: recv_slot)))
                        handled_built = true
                    }
                }
                Option.none => { }
            }
            if not handled_built then {
                stage1_lower_emit(ctx, Stage1XirInstr.i_method_call(payload: Stage1XirMethodCall(
                    dst: d, receiver: recv_slot, name: name, args: slots)))
            }
            return d
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: name) => {
            let mq = stage1_lower_module_qualified_choice(ctx, recv)
            when mq is {
                Option.some(value: mc) => {
                    let ce = mc.mc_choice
                    stage1_lower_check_ctx_type_symbol_visible(ctx, mc.mc_module, ce.ce_name, e.pos)
                    when maps.get(ce.ce_variants, name) is {
                        Option.none => {
                            stage1_lower_fail(e.pos,
                                "choice `" + ce.ce_name + "` has no variant named `" + name + "`")
                        }
                        Option.some(value: cv) => {
                            if cv.cv_fields.length() != 0 then {
                                stage1_lower_fail(e.pos,
                                    "variant `" + ce.ce_name + "." + name + "` needs "
                                    + stage1_lower_variant_field_count_text(cv.cv_fields.length())
                                    + "; construct it with `" + ce.ce_name + "." + name + "(...)`")
                            }
                            let d = stage1_lower_new_slot(ctx)
                            let mutable empty_fields: [integer] = []
                            stage1_lower_emit(ctx, Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
                                dst: d, choice_id: ce.ce_id, variant_id: cv.cv_id, fields: empty_fields)))
                            return d
                        }
                    }
                }
                Option.none => { }
            }
            let recv_var = stage1_lower_expr_var_name(recv)
            when recv_var is {
                Option.some(value: tname) => {
                    if maps.contains_key(ctx.info.choices, tname) then {
                        let mutable ce_opt: Option<Stage1LowerChoiceEntry> = Option.none
                        when maps.get(ctx.info.choices, tname) is {
                            Option.some(value: ce) => { ce_opt = Option.some(value: ce) }
                            Option.none => { }
                        }
                        let mutable ce = Stage1LowerChoiceEntry(
                            ce_name: tname, ce_id: 0, ce_type_params: [], ce_where: [],
                            ce_variants: {}, ce_list: [])
                        when ce_opt is {
                            Option.some(value: cev) => { ce = cev }
                            Option.none => { }
                        }
                        when maps.get(ce.ce_variants, name) is {
                            Option.none => {
                                stage1_lower_fail(e.pos,
                                    "choice `" + tname + "` has no variant named `" + name + "`")
                            }
                            Option.some(value: cv) => {
                                if cv.cv_fields.length() != 0 then {
                                    stage1_lower_fail(e.pos,
                                        "variant `" + tname + "." + name + "` needs "
                                        + stage1_lower_variant_field_count_text(cv.cv_fields.length())
                                        + "; construct it with `" + tname + "." + name + "(...)`")
                                }
                                let d = stage1_lower_new_slot(ctx)
                                let mutable empty_fields: [integer] = []
                                stage1_lower_emit(ctx, Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
                                    dst: d, choice_id: ce.ce_id, variant_id: cv.cv_id, fields: empty_fields)))
                                return d
                            }
                        }
                    }
                    if maps.contains_key(ctx.imports, tname) and stage1_lower_lookup_none(ctx, tname) then {
                        let module_name = stage1_lower_map_get_string_or(ctx.imports, tname, "")
                        let upper_const = stage1_lower_ascii_uppercase(module_name) + "_" + name
                        if maps.contains_key(ctx.info.constants, upper_const) then {
                            stage1_lower_check_ctx_symbol_visible(ctx, module_name, upper_const, e.pos)
                            let d = stage1_lower_new_slot(ctx)
                            stage1_lower_emit(ctx, Stage1XirInstr.i_get_global(payload: Stage1XirGetGlobal(
                                dst: d, name: upper_const)))
                            return d
                        }
                        let mutable handled_nested = false
                        when recv.desc is {
                            Stage1AstExprDesc.e_member(receiver: inner2, name: choice_name) => {
                                handled_nested = true
                                let sym = stage1_lower_resolve_module_type_symbol(ctx.info, module_name, choice_name)
                                when maps.get(ctx.info.choices, sym) is {
                                    Option.some(value: ce) => {
                                        stage1_lower_check_ctx_type_symbol_visible(ctx, module_name, sym, e.pos)
                                        let mutable variant_ok = false
                                        let mutable cv_opt: Option<Stage1LowerChoiceVariant> = Option.none
                                        when maps.get(ce.ce_variants, name) is {
                                            Option.some(value: cv) => {
                                                if cv.cv_fields.length() == 0 then {
                                                    cv_opt = Option.some(value: cv)
                                                }
                                            }
                                            Option.none => { }
                                        }
                                        when cv_opt is {
                                            Option.some(value: cv) => {
                                                let d = stage1_lower_new_slot(ctx)
                                                let mutable empty_fields: [integer] = []
                                                stage1_lower_emit(ctx, Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
                                                    dst: d, choice_id: ce.ce_id, variant_id: cv.cv_id, fields: empty_fields)))
                                                return d
                                            }
                                            Option.none => {
                                                stage1_lower_fail(e.pos,
                                                    "module `" + module_name + "` has no symbol named `"
                                                    + choice_name + "." + name + "`")
                                            }
                                        }
                                    }
                                    Option.none => {
                                        when stage1_lower_find_module_constant(ctx.info, module_name, name) is {
                                            Option.some(value: cname) => {
                                                stage1_lower_check_ctx_symbol_visible(ctx, module_name, cname, e.pos)
                                                let d = stage1_lower_new_slot(ctx)
                                                stage1_lower_emit(ctx, Stage1XirInstr.i_get_global(payload: Stage1XirGetGlobal(
                                                    dst: d, name: cname)))
                                                return d
                                            }
                                            Option.none => {
                                                stage1_lower_fail(e.pos,
                                                    "module `" + module_name + "` has no constant named `" + name + "`")
                                            }
                                        }
                                    }
                                }
                            }
                            _ => { }
                        }
                        if not handled_nested then {
                            when stage1_lower_find_module_constant(ctx.info, module_name, name) is {
                                Option.some(value: cname) => {
                                    stage1_lower_check_ctx_symbol_visible(ctx, module_name, cname, e.pos)
                                    let d = stage1_lower_new_slot(ctx)
                                    stage1_lower_emit(ctx, Stage1XirInstr.i_get_global(payload: Stage1XirGetGlobal(
                                        dst: d, name: cname)))
                                    return d
                                }
                                Option.none => {
                                    stage1_lower_fail(e.pos,
                                        "module `" + module_name + "` has no constant named `" + name + "`")
                                }
                            }
                        }
                    }
                }
                Option.none => { }
            }
            let s = stage1_lower_lower_expr(ctx, recv)
            let d = stage1_lower_new_slot(ctx)
            let mutable is_typed_field = false
            let mutable fi = Stage1LowerFieldInfo(
                fi_record_id: 0, fi_index: 0, fi_type: Stage1AstTyp.infer)
            when stage1_lower_slot_type(ctx, s) is {
                Option.some(value: ty) => {
                    when stage1_lower_record_field_info(ctx.info, ty, name) is {
                        Option.some(value: info) => {
                            fi = info
                            is_typed_field = true
                        }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
            if is_typed_field then {
                stage1_lower_emit(ctx, Stage1XirInstr.i_typed_field_get(payload: Stage1XirTypedFieldGet(
                    dst: d, obj: s, name: name, record_id: fi.fi_record_id, index: fi.fi_index)))
            } else {
                stage1_lower_emit(ctx, Stage1XirInstr.i_member_get(payload: Stage1XirMemberGet(
                    dst: d, obj: s, name: name)))
            }
            return d
        }
        Stage1AstExprDesc.e_index(target: target, index: index) => {
            let st = stage1_lower_lower_expr(ctx, target)
            let si = stage1_lower_lower_expr(ctx, index)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit_index_get(ctx, d, st, si)
            return d
        }
        Stage1AstExprDesc.e_slice(target: target, start_kind: start_kind, stop_kind: stop_kind) => {
            let st = stage1_lower_lower_expr(ctx, target)
            let mutable sstart = Stage1XirSliceStart.start_none
            when start_kind is {
                Stage1AstSliceStart.slice_start_omitted => { }
                Stage1AstSliceStart.slice_start_from(value: e2) => {
                    let s2 = stage1_lower_lower_expr(ctx, e2)
                    sstart = Stage1XirSliceStart.start_slot(slot: s2)
                }
            }
            let mutable sstop = Stage1XirSliceStop.stop_none
            when stop_kind is {
                Stage1AstSliceStop.slice_stop_omitted => { }
                Stage1AstSliceStop.slice_stop_until(value: e2) => {
                    let s2 = stage1_lower_lower_expr(ctx, e2)
                    sstop = Stage1XirSliceStop.stop_until(slot: s2)
                }
                Stage1AstSliceStop.slice_stop_through(value: e2) => {
                    let s2 = stage1_lower_lower_expr(ctx, e2)
                    sstop = Stage1XirSliceStop.stop_through(slot: s2)
                }
            }
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
                dst: d, obj: st, start: sstart, stop: sstop)))
            return d
        }
        Stage1AstExprDesc.e_list(items: items) => {
            let mutable slots: [integer] = []
            let mutable i = 0
            while i < items.length() {
                slots.push(stage1_lower_lower_expr(ctx, items[i]))
                i += 1
            }
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_make_list(payload: Stage1XirMakeList(
                dst: d, items: slots)))
            return d
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable pairs: [Stage1XirMapEntry] = []
            let mutable i = 0
            while i < entries.length() {
                let ks = stage1_lower_lower_expr(ctx, entries[i].map_key)
                let vs = stage1_lower_lower_expr(ctx, entries[i].map_value)
                pairs.push(Stage1XirMapEntry(key: ks, value: vs))
                i += 1
            }
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_make_map(payload: Stage1XirMakeMap(
                dst: d, entries: pairs)))
            return d
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            let mutable slots: [integer] = []
            let mutable i = 0
            while i < items.length() {
                slots.push(stage1_lower_lower_expr(ctx, items[i]))
                i += 1
            }
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_make_tuple(payload: Stage1XirMakeTuple(
                dst: d, items: slots)))
            return d
        }
        Stage1AstExprDesc.e_anon_func(value: fd) => {
            return stage1_lower_lower_anon_func(ctx, e.pos, fd)
        }
        Stage1AstExprDesc.e_channel_new(elem: elem, direction: dir) => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_channel_new(dst: d))
            stage1_lower_set_slot_type(ctx, d, Stage1AstTyp.channel_of(elem: elem, direction: dir))
            return d
        }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            return stage1_lower_lower_inline_asm(ctx, e.pos, ia)
        }
    }
    return 0
}

// ---------------------------------------------------------------- statements and patterns

record Stage1LowerWaitPrep {
    wp_clause: Stage1AstWaitClause,
    wp_kind: Stage1LowerWaitKind,
}

choice Stage1LowerWaitKind {
    wait_receive(channel: integer, slot: integer),
    wait_send(channel: integer, value: integer),
}

function stage1_lower_declare_loop_binding(mutable ctx: Stage1LowerCtx, pos: Stage1AstPos, name: string, slot: integer) {
    if name != "_" then {
        stage1_lower_declare_slot(ctx, pos, name, slot, false, false)
    }
}

function stage1_lower_find_loop(ctx: Stage1LowerCtx, pos: Stage1AstPos, label: Option<string>) -> Stage1LowerLoopCtx {
    when label is {
        Option.none => {
            if ctx.loops.length() == 0 then {
                stage1_lower_fail(pos, "`break`/`continue` can only be used inside a loop")
            }
            return ctx.loops[0]
        }
        Option.some(value: target) => {
            let mutable i = 0
            while i < ctx.loops.length() {
                let lc = ctx.loops[i]
                when lc.l_label is {
                    Option.some(value: lname) => {
                        if lname == target then {
                            return lc
                        }
                    }
                    Option.none => { }
                }
                i += 1
            }
            stage1_lower_fail(pos, "no enclosing loop is labeled `" + target + "`")
        }
    }
    return Stage1LowerLoopCtx(l_label: Option.none, l_break: 0, l_continue: 0, l_id: 0)
}

function stage1_lower_lower_while(
    mutable ctx: Stage1LowerCtx,
    label: Option<string>,
    pos: Stage1AstPos,
    cond: Stage1AstExpr,
    body: [Stage1AstStmt]) {
    let cond_lbl = stage1_lower_fresh_label(ctx)
    let end_lbl = stage1_lower_fresh_label(ctx)
    let lc = Stage1LowerLoopCtx(
        l_label: label, l_break: end_lbl, l_continue: cond_lbl, l_id: end_lbl)
    ctx.loops = stage1_lower_cons_loop(lc, ctx.loops)
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: cond_lbl))
    let cs = stage1_lower_lower_expr(ctx, cond)
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
        src: cs, label: end_lbl)))
    stage1_lower_lower_block(ctx, body)
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: cond_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
    ctx.loops = stage1_lower_tail_loop(ctx.loops)
}

function stage1_lower_lower_loop_stmt(
    mutable ctx: Stage1LowerCtx,
    label: Option<string>,
    body: [Stage1AstStmt]) {
    let start_lbl = stage1_lower_fresh_label(ctx)
    let end_lbl = stage1_lower_fresh_label(ctx)
    let lc = Stage1LowerLoopCtx(
        l_label: label, l_break: end_lbl, l_continue: start_lbl, l_id: end_lbl)
    ctx.loops = stage1_lower_cons_loop(lc, ctx.loops)
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: start_lbl))
    stage1_lower_lower_block(ctx, body)
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: start_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
    ctx.loops = stage1_lower_tail_loop(ctx.loops)
}

function stage1_lower_lower_for(
    mutable ctx: Stage1LowerCtx,
    label: Option<string>,
    pos: Stage1AstPos,
    bindings: [string],
    iterable: Stage1AstExpr,
    body: [Stage1AstStmt]) {
    let mutable is_range = false
    let mutable start_expr = iterable
    let mutable stop_expr = iterable
    let mutable inclusive = false
    when iterable.desc is {
        Stage1AstExprDesc.e_range(start: se, stop: te, inclusive: inc) => {
            is_range = true
            start_expr = se
            stop_expr = te
            inclusive = inc
        }
        _ => { }
    }
    if is_range then {
        let sstart = stage1_lower_lower_expr(ctx, start_expr)
        let sstop = stage1_lower_lower_expr(ctx, stop_expr)
        let value_slot = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
            dst: value_slot, src: sstart)))
        let mutable count_slot_opt: Option<integer> = Option.none
        if bindings.length() == 2 then {
            let c = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                dst: c, value: 0)))
            count_slot_opt = Option.some(value: c)
        }
        let cond_lbl = stage1_lower_fresh_label(ctx)
        let incr_lbl = stage1_lower_fresh_label(ctx)
        let end_lbl = stage1_lower_fresh_label(ctx)
        let lc = Stage1LowerLoopCtx(
            l_label: label, l_break: end_lbl, l_continue: incr_lbl, l_id: end_lbl)
        ctx.loops = stage1_lower_cons_loop(lc, ctx.loops)
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: cond_lbl))
        let cmp = stage1_lower_new_slot(ctx)
        let mutable cmp_op = "<"
        if inclusive then {
            cmp_op = "<="
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
            dst: cmp, op: cmp_op, left: value_slot, right: sstop)))
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
            src: cmp, label: end_lbl)))
        stage1_lower_push_scope(ctx)
        if bindings.length() == 1 then {
            stage1_lower_declare_loop_binding(ctx, pos, bindings[0], value_slot)
        } else if bindings.length() == 2 then {
            let mutable cslot = 0
            when count_slot_opt is {
                Option.some(value: c) => { cslot = c }
                Option.none => { }
            }
            stage1_lower_declare_loop_binding(ctx, pos, bindings[0], cslot)
            stage1_lower_declare_loop_binding(ctx, pos, bindings[1], value_slot)
        } else {
            stage1_lower_fail(pos, "a `for` loop has one or two binding names")
        }
        stage1_lower_lower_block(ctx, body)
        stage1_lower_pop_scope(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: incr_lbl))
        if inclusive then {
            let eq = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                dst: eq, op: "==", left: value_slot, right: sstop)))
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(
                src: eq, label: end_lbl)))
        }
        let one = stage1_lower_emit_const_int(ctx, 1)
        let t = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
            dst: t, op: "+", left: value_slot, right: one)))
        stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
            dst: value_slot, src: t)))
        when count_slot_opt is {
            Option.some(value: cs) => {
                let one2 = stage1_lower_emit_const_int(ctx, 1)
                let t2 = stage1_lower_new_slot(ctx)
                stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                    dst: t2, op: "+", left: cs, right: one2)))
                stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                    dst: cs, src: t2)))
            }
            Option.none => { }
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: cond_lbl))
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
        ctx.loops = stage1_lower_tail_loop(ctx.loops)
        return
    }
    let src = stage1_lower_lower_expr(ctx, iterable)
    let it = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_iter_new(payload: Stage1XirIterNew(dst: it, src: src)))
    let cond = stage1_lower_new_slot(ctx)
    let key = stage1_lower_new_slot(ctx)
    let value = stage1_lower_new_slot(ctx)
    let next_lbl = stage1_lower_fresh_label(ctx)
    let end_lbl = stage1_lower_fresh_label(ctx)
    let lc = Stage1LowerLoopCtx(
        l_label: label, l_break: end_lbl, l_continue: next_lbl, l_id: end_lbl)
    ctx.loops = stage1_lower_cons_loop(lc, ctx.loops)
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: next_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_iter_step(payload: Stage1XirIterStep(
        dst: cond, iter: it, key: key, value: value)))
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
        src: cond, label: end_lbl)))
    stage1_lower_push_scope(ctx)
    if bindings.length() == 1 then {
        stage1_lower_declare_loop_binding(ctx, pos, bindings[0], value)
    } else if bindings.length() == 2 then {
        stage1_lower_declare_loop_binding(ctx, pos, bindings[0], key)
        stage1_lower_declare_loop_binding(ctx, pos, bindings[1], value)
    } else {
        stage1_lower_fail(pos, "a `for` loop has one or two binding names")
    }
    stage1_lower_lower_block(ctx, body)
    stage1_lower_pop_scope(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: next_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
    ctx.loops = stage1_lower_tail_loop(ctx.loops)
}

function stage1_lower_lower_pattern_literal(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    lit: Stage1AstLiteral) -> integer {
    when lit is {
        Stage1AstLiteral.int_lit(value: n) => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                dst: d, value: n)))
            return d
        }
        Stage1AstLiteral.float_lit(value: f) => {
            let d = stage1_lower_new_slot(ctx)
            let bits = math.to_bits(f)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(
                dst: d, bits: bits)))
            return d
        }
        Stage1AstLiteral.bool_lit(value: b) => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(
                dst: d, value: b)))
            return d
        }
        Stage1AstLiteral.char_lit(value: c) => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_char(payload: Stage1XirConstChar(
                dst: d, value: c)))
            return d
        }
        Stage1AstLiteral.raw_string_lit(value: s) => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_string(payload: Stage1XirConstString(
                dst: d, text: s)))
            return d
        }
        Stage1AstLiteral.none_lit => {
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_none(dst: d))
            return d
        }
        Stage1AstLiteral.string_lit(fragments: frags) => {
            let mutable buf = new_string_builder()
            let mutable i = 0
            while i < frags.length() {
                when frags[i] is {
                    Stage1AstStrFrag.str_lit(text: s) => { buf.append(s) }
                    Stage1AstStrFrag.str_interp(expr: _e) => {
                        stage1_lower_fail(pos, "a string pattern cannot contain interpolation")
                    }
                }
                i += 1
            }
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_const_string(payload: Stage1XirConstString(
                dst: d, text: buf.to_string())))
            return d
        }
    }
    return 0
}

function stage1_lower_compile_pattern(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    pat: Stage1AstPattern,
    subject: integer,
    fail_lbl: integer) {
    when pat is {
        Stage1AstPattern.p_wild => { }
        Stage1AstPattern.p_lit(lit: lit) => {
            let c = stage1_lower_lower_pattern_literal(ctx, pos, lit)
            let d = stage1_lower_new_slot(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                dst: d, op: "==", left: subject, right: c)))
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                src: d, label: fail_lbl)))
        }
        Stage1AstPattern.p_var(name: n) => {
            when stage1_lower_lookup(ctx, n) is {
                Option.some(value: b) => {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                        dst: b.b_slot, src: subject)))
                }
                Option.none => {
                    stage1_lower_fail(pos, "internal: pattern variable `" + n + "` has no slot")
                }
            }
        }
        Stage1AstPattern.p_type(ty: ty, name: bname) => {
            let d = stage1_lower_emit_type_test(ctx, subject, ty, pos)
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                src: d, label: fail_lbl)))
            when bname is {
                Option.some(value: n) => {
                    when stage1_lower_lookup(ctx, n) is {
                        Option.some(value: b) => {
                            stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                                dst: b.b_slot, src: subject)))
                        }
                        Option.none => {
                            stage1_lower_fail(pos, "internal: pattern variable `" + n + "` has no slot")
                        }
                    }
                }
                Option.none => { }
            }
        }
        Stage1AstPattern.p_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                let t = stage1_lower_new_slot(ctx)
                stage1_lower_emit(ctx, Stage1XirInstr.i_tuple_get(payload: Stage1XirTupleGet(
                    dst: t, obj: subject, index: i)))
                stage1_lower_compile_pattern(ctx, pos, items[i], t, fail_lbl)
                i += 1
            }
        }
        Stage1AstPattern.p_qual(segments: segs, args: args_opt) => {
            let mutable tname = ""
            let mutable vname = ""
            if segs.length() == 3 then {
                let m = segs[0]
                let t = segs[1]
                let v = segs[2]
                when maps.get(ctx.imports, m) is {
                    Option.some(value: mname) => {
                        let sym = stage1_lower_resolve_module_type_symbol(ctx.info, mname, t)
                        when maps.get(ctx.info.choices, sym) is {
                            Option.some(value: ce) => {
                                if not stage1_lower_option_string_is(ctx.module_name, mname) then {
                                    stage1_lower_check_ctx_type_symbol_visible(ctx, mname, sym, pos)
                                }
                                tname = ce.ce_name
                                vname = v
                            }
                            Option.none => {
                                stage1_lower_fail(pos,
                                    "module `" + mname + "` has no choice type named `" + t + "`")
                            }
                        }
                    }
                    Option.none => {
                        stage1_lower_fail(pos, "unknown module `" + m + "` in pattern")
                    }
                }
            } else if segs.length() == 2 then {
                tname = segs[0]
                vname = segs[1]
            } else if segs.length() == 1 then {
                tname = segs[0]
                vname = segs[0]
            } else {
                stage1_lower_fail(pos,
                    "constructor pattern `" + stage1_lower_join_strings(segs, ".")
                    + "` must be a qualified type.variant name")
            }
            if not maps.contains_key(ctx.info.choices, tname) then {
                if maps.contains_key(ctx.info.choices, vname) then {
                    stage1_lower_fail(pos,
                        "write a constructor pattern as `" + vname + ".variant`; `" + vname
                        + "` is a type, not a variant")
                }
                stage1_lower_fail(pos, "unknown choice type `" + tname + "` in pattern")
            }
            let mutable ce_opt: Option<Stage1LowerChoiceEntry> = Option.none
            when maps.get(ctx.info.choices, tname) is {
                Option.some(value: ce) => { ce_opt = Option.some(value: ce) }
                Option.none => { }
            }
            let mutable ce = Stage1LowerChoiceEntry(
                ce_name: tname, ce_id: 0, ce_type_params: [], ce_where: [],
                ce_variants: {}, ce_list: [])
            when ce_opt is {
                Option.some(value: cev) => { ce = cev }
                Option.none => { }
            }
            when maps.get(ce.ce_variants, vname) is {
                Option.none => {
                    stage1_lower_fail(pos,
                        "choice `" + tname + "` has no variant named `" + vname + "`")
                }
                Option.some(value: cv) => {
                    let test = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_choice_test(payload: Stage1XirChoiceTest(
                        dst: test, src: subject, choice_id: ce.ce_id, variant_id: cv.cv_id)))
                    stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                        src: test, label: fail_lbl)))
                    when args_opt is {
                        Option.none => { }
                        Option.some(value: pargs) => {
                            let fields = cv.cv_fields
                            let mutable next_index = 0
                            let mutable ai = 0
                            while ai < pargs.length() {
                                let pa = pargs[ai]
                                let mutable idx = 0
                                let mutable found_idx = false
                                when pa.pat_name is {
                                    Option.some(value: fname) => {
                                        let mutable fi = 0
                                        while fi < fields.length() {
                                            if fields[fi].fld_name == fname then {
                                                idx = fi
                                                found_idx = true
                                            }
                                            fi += 1
                                        }
                                        if not found_idx then {
                                            stage1_lower_fail(pos,
                                                "variant `" + tname + "." + vname
                                                + "` has no field named `" + fname + "`")
                                        }
                                    }
                                    Option.none => {
                                        if next_index >= fields.length() then {
                                            stage1_lower_fail(pos,
                                                "too many positional fields for variant `"
                                                + tname + "." + vname + "`")
                                        }
                                        idx = next_index
                                        next_index += 1
                                    }
                                }
                                let t = stage1_lower_new_slot(ctx)
                                stage1_lower_emit(ctx, Stage1XirInstr.i_field_get(payload: Stage1XirFieldGet(
                                    dst: t, obj: subject, index: idx)))
                                stage1_lower_compile_pattern(ctx, pos, pa.pat_value, t, fail_lbl)
                                ai += 1
                            }
                        }
                    }
                }
            }
        }
    }
}

function stage1_lower_lower_when(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    subject: Stage1AstExpr,
    arms: [Stage1AstWhenArm]) {
    let subj = stage1_lower_lower_expr(ctx, subject)
    let done_lbl = stage1_lower_fresh_label(ctx)
    let no_match_lbl = stage1_lower_fresh_label(ctx)
    let mutable arm_start_labels: [integer] = []
    let mutable i = 0
    while i < arms.length() {
        arm_start_labels.push(stage1_lower_fresh_label(ctx))
        i += 1
    }
    let n_arms = arms.length()
    let mutable arm_index = 0
    while arm_index < n_arms {
        let arm = arms[arm_index]
        let mutable fail_target = no_match_lbl
        if arm_index + 1 < n_arms then {
            fail_target = arm_start_labels[arm_index + 1]
        }
        stage1_lower_push_scope(ctx)
        let mutable pat_names_list: [[string]] = []
        let mutable pi = 0
        while pi < arm.arm_patterns.length() {
            pat_names_list.push(stage1_lower_pattern_names(arm.arm_patterns[pi]))
            pi += 1
        }
        if pat_names_list.length() == 0 then {
            stage1_lower_fail(arm.arm_pos, "a `when` branch needs at least one pattern")
        }
        let all_names = pat_names_list[0]
        let sorted_all = stage1_lower_sort_strings(all_names)
        let mutable ni = 0
        while ni < pat_names_list.length() {
            let sorted_ns = stage1_lower_sort_strings(pat_names_list[ni])
            if not stage1_lower_string_lists_equal(sorted_all, sorted_ns) then {
                stage1_lower_fail(arm.arm_pos,
                    "all patterns in one `when` branch must bind the same set of names")
            }
            ni += 1
        }
        let mutable di = 1
        while di < sorted_all.length() {
            if sorted_all[di] == sorted_all[di - 1] then {
                stage1_lower_fail(arm.arm_pos,
                    "name `" + sorted_all[di] + "` is bound twice in a pattern")
            }
            di += 1
        }
        ni = 0
        while ni < all_names.length() {
            let slot = stage1_lower_new_slot(ctx)
            stage1_lower_declare_slot(ctx, arm.arm_pos, all_names[ni], slot, false, false)
            ni += 1
        }
        let guard_lbl = stage1_lower_fresh_label(ctx)
        let n_pats = arm.arm_patterns.length()
        let mutable alt_labels: [integer] = []
        let mutable alt_i = 0
        while alt_i < n_pats - 1 {
            alt_labels.push(stage1_lower_fresh_label(ctx))
            alt_i += 1
        }
        pi = 0
        while pi < n_pats {
            if pi > 0 then {
                stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: alt_labels[pi - 1]))
            }
            let mutable fail_lbl = fail_target
            if pi + 1 < n_pats then {
                fail_lbl = alt_labels[pi]
            }
            stage1_lower_compile_pattern(ctx, arm.arm_pos, arm.arm_patterns[pi], subj, fail_lbl)
            if pi + 1 < n_pats then {
                stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: guard_lbl))
            }
            pi += 1
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: guard_lbl))
        when arm.arm_guard is {
            Option.none => { }
            Option.some(value: g) => {
                let gs = stage1_lower_lower_expr(ctx, g)
                stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                    src: gs, label: fail_target)))
            }
        }
        stage1_lower_lower_block(ctx, arm.arm_body)
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: done_lbl))
        stage1_lower_pop_scope(ctx)
        if arm_index + 1 < n_arms then {
            stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: arm_start_labels[arm_index + 1]))
        }
        arm_index += 1
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: no_match_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_fail(message: "no matching branch in `when`"))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: done_lbl))
}

function stage1_lower_combine_assignment(
    mutable ctx: Stage1LowerCtx,
    binop: Option<string>,
    old_opt: Option<integer>,
    rhs: integer) -> integer {
    when binop is {
        Option.none => { return rhs }
        Option.some(value: bop) => {
            when old_opt is {
                Option.some(value: old) => {
                    let t = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_binary(payload: Stage1XirBinary(
                        dst: t, op: bop, left: old, right: rhs)))
                    return t
                }
                Option.none => { return rhs }
            }
        }
    }
    return rhs
}

function stage1_lower_lower_assignment(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    target: Stage1AstExpr,
    op: string,
    value: Stage1AstExpr) {
    let mutable binop: Option<string> = Option.none
    if op != "=" then {
        let bop = op[from 0 until op.length() - 1]
        binop = Option.some(value: bop)
    }
    when target.desc is {
        Stage1AstExprDesc.e_var(name: name) => {
            when stage1_lower_lookup(ctx, name) is {
                Option.some(value: b) => {
                    if not b.b_mutable then {
                        stage1_lower_fail(pos,
                            "cannot assign to `" + name
                            + "` because it is not declared with `let mutable`")
                    }
                    let mutable old_opt: Option<integer> = Option.none
                    when binop is {
                        Option.some(value: _bop) => {
                            let old = stage1_lower_new_slot(ctx)
                            if b.b_boxed then {
                                stage1_lower_emit(ctx, Stage1XirInstr.i_box_get(payload: Stage1XirBoxGet(
                                    dst: old, box: b.b_slot)))
                            } else {
                                stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                                    dst: old, src: b.b_slot)))
                            }
                            old_opt = Option.some(value: old)
                        }
                        Option.none => { }
                    }
                    let rhs = stage1_lower_lower_expr(ctx, value)
                    let result_slot = stage1_lower_combine_assignment(ctx, binop, old_opt, rhs)
                    when maps.get(ctx.slot_declared, b.b_slot) is {
                        Option.some(value: expected) => {
                            stage1_lower_check_slot_expected(ctx, pos,
                                "assignment to `" + name + "`", expected, result_slot)
                        }
                        Option.none => { }
                    }
                    if b.b_boxed then {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_box_set(payload: Stage1XirBoxSet(
                            box: b.b_slot, value: result_slot)))
                    } else {
                        stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                            dst: b.b_slot, src: result_slot)))
                    }
                }
                Option.none => {
                    if maps.contains_key(ctx.info.constants, name) then {
                        stage1_lower_fail(pos, "cannot assign to constant `" + name + "`")
                    }
                    stage1_lower_fail(pos, "unknown name `" + name + "`")
                }
            }
        }
        Stage1AstExprDesc.e_index(target: obj, index: idx) => {
            stage1_lower_check_mutable_root(ctx, pos, target)
            let so = stage1_lower_lower_expr(ctx, obj)
            let si = stage1_lower_lower_expr(ctx, idx)
            let mutable old_opt: Option<integer> = Option.none
            when binop is {
                Option.some(value: _bop) => {
                    let old = stage1_lower_new_slot(ctx)
                    stage1_lower_emit_index_get(ctx, old, so, si)
                    old_opt = Option.some(value: old)
                }
                Option.none => { }
            }
            let rhs = stage1_lower_lower_expr(ctx, value)
            let newv = stage1_lower_combine_assignment(ctx, binop, old_opt, rhs)
            stage1_lower_emit_index_set(ctx, so, si, newv)
        }
        Stage1AstExprDesc.e_member(receiver: obj, name: field) => {
            stage1_lower_check_mutable_root(ctx, pos, target)
            let so = stage1_lower_lower_expr(ctx, obj)
            let mutable finfo_opt: Option<Stage1LowerFieldInfo> = Option.none
            when stage1_lower_slot_type(ctx, so) is {
                Option.some(value: ty) => {
                    finfo_opt = stage1_lower_record_field_info(ctx.info, ty, field)
                }
                Option.none => { }
            }
            let mutable old_opt: Option<integer> = Option.none
            when binop is {
                Option.some(value: _bop) => {
                    let old = stage1_lower_new_slot(ctx)
                    when finfo_opt is {
                        Option.some(value: fi) => {
                            stage1_lower_emit(ctx, Stage1XirInstr.i_typed_field_get(payload: Stage1XirTypedFieldGet(
                                dst: old, obj: so, name: field,
                                record_id: fi.fi_record_id, index: fi.fi_index)))
                        }
                        Option.none => {
                            stage1_lower_emit(ctx, Stage1XirInstr.i_member_get(payload: Stage1XirMemberGet(
                                dst: old, obj: so, name: field)))
                        }
                    }
                    old_opt = Option.some(value: old)
                }
                Option.none => { }
            }
            let rhs = stage1_lower_lower_expr(ctx, value)
            let newv = stage1_lower_combine_assignment(ctx, binop, old_opt, rhs)
            when finfo_opt is {
                Option.some(value: fi) => {
                    stage1_lower_check_slot_expected(ctx, pos,
                        "assignment to field `" + field + "`", fi.fi_type, newv)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_typed_field_set(payload: Stage1XirTypedFieldSet(
                        obj: so, name: field, record_id: fi.fi_record_id,
                        index: fi.fi_index, value: newv)))
                }
                Option.none => {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_member_set(payload: Stage1XirMemberSet(
                        obj: so, name: field, value: newv)))
                }
            }
        }
        _ => {
            stage1_lower_fail(pos,
                "the left side of an assignment must be a variable, an indexed element, or a member")
        }
    }
}

function stage1_lower_propagate_pending(mutable ctx: Stage1LowerCtx, outer_handlers: [integer]) {
    if outer_handlers.length() > 0 then {
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: outer_handlers[0]))
    } else {
        stage1_lower_emit(ctx, Stage1XirInstr.i_rethrow)
    }
}

function stage1_lower_run_all_cleanups(mutable ctx: Stage1LowerCtx, frames: [Stage1LowerTryCleanup]) {
    if frames.length() == 0 then {
        return
    }
    let tc = frames[0]
    let rest = stage1_lower_tail_cleanup(frames)
    let saved_cleanups = ctx.try_cleanups
    let saved_handlers = ctx.handlers
    ctx.try_cleanups = rest
    ctx.handlers = tc.tc_outer_handlers
    stage1_lower_lower_block(ctx, tc.tc_finally)
    ctx.try_cleanups = saved_cleanups
    ctx.handlers = saved_handlers
    stage1_lower_run_all_cleanups(ctx, rest)
}

function stage1_lower_run_cleanup_prefix(mutable ctx: Stage1LowerCtx, target_loop_id: integer, frames: [Stage1LowerTryCleanup]) {
    let mutable current = frames
    let mutable running = true
    while running and current.length() > 0 {
        let tc = current[0]
        if stage1_lower_list_contains_int(tc.tc_outer_loops, target_loop_id) then {
            let rest = stage1_lower_tail_cleanup(current)
            let saved_cleanups = ctx.try_cleanups
            let saved_handlers = ctx.handlers
            ctx.try_cleanups = rest
            ctx.handlers = tc.tc_outer_handlers
            stage1_lower_lower_block(ctx, tc.tc_finally)
            ctx.try_cleanups = saved_cleanups
            ctx.handlers = saved_handlers
            current = rest
        } else {
            running = false
        }
    }
}

function stage1_lower_lower_try(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    body: [Stage1AstStmt],
    catches: [Stage1AstCatchClause],
    finally_block: Option<[Stage1AstStmt]>) {
    let dispatch = stage1_lower_fresh_label(ctx)
    let norm_exit = stage1_lower_fresh_label(ctx)
    let done_lbl = stage1_lower_fresh_label(ctx)
    let outer_handlers = ctx.handlers
    let mutable outer_loops: [integer] = []
    let mutable li = 0
    while li < ctx.loops.length() {
        outer_loops.push(ctx.loops[li].l_id)
        li += 1
    }
    let mutable has_cleanup = false
    let mutable cleanup_tc = Stage1LowerTryCleanup(
        tc_id: 0, tc_finally: [], tc_outer_handlers: [], tc_outer_loops: [])
    when finally_block is {
        Option.some(value: fb) => {
            has_cleanup = true
            let tc_id = stage1_lower_fresh_label(ctx)
            cleanup_tc = Stage1LowerTryCleanup(
                tc_id: tc_id,
                tc_finally: fb,
                tc_outer_handlers: outer_handlers,
                tc_outer_loops: outer_loops)
        }
        Option.none => { }
    }
    if has_cleanup then {
        ctx.try_cleanups = stage1_lower_cons_cleanup(cleanup_tc, ctx.try_cleanups)
    }
    ctx.handlers = stage1_lower_cons_int(dispatch, outer_handlers)
    stage1_lower_lower_block(ctx, body)
    ctx.handlers = outer_handlers
    if has_cleanup then {
        ctx.try_cleanups = stage1_lower_tail_cleanup(ctx.try_cleanups)
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: norm_exit))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: dispatch))
    let thrown = stage1_lower_new_slot(ctx)
    stage1_lower_emit(ctx, Stage1XirInstr.i_get_thrown(dst: thrown))
    let mutable exc_label_opt: Option<integer> = Option.none
    if has_cleanup then {
        exc_label_opt = Option.some(value: stage1_lower_fresh_label(ctx))
    }
    let mutable ci = 0
    while ci < catches.length() {
        let c = catches[ci]
        let mutable next_catch: Option<integer> = Option.none
        when c.catch_type is {
            Option.some(value: _ty) => {
                next_catch = Option.some(value: stage1_lower_fresh_label(ctx))
            }
            Option.none => { }
        }
        when c.catch_type is {
            Option.some(value: ty) => {
                when next_catch is {
                    Option.some(value: lbl) => {
                        let test = stage1_lower_emit_type_test(ctx, thrown, ty, c.catch_pos)
                        stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                            src: test, label: lbl)))
                    }
                    Option.none => { }
                }
            }
            Option.none => { }
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_clear_throw)
        stage1_lower_push_scope(ctx)
        when c.catch_name is {
            Option.some(value: n) => {
                let slot = stage1_lower_declare_new(ctx, c.catch_pos, n, false, false)
                stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                    dst: slot, src: thrown)))
            }
            Option.none => { }
        }
        if has_cleanup then {
            ctx.try_cleanups = stage1_lower_cons_cleanup(cleanup_tc, ctx.try_cleanups)
        }
        when exc_label_opt is {
            Option.some(value: lbl) => {
                ctx.handlers = stage1_lower_cons_int(lbl, outer_handlers)
            }
            Option.none => { ctx.handlers = outer_handlers }
        }
        stage1_lower_lower_block(ctx, c.catch_body)
        ctx.handlers = outer_handlers
        if has_cleanup then {
            ctx.try_cleanups = stage1_lower_tail_cleanup(ctx.try_cleanups)
        }
        stage1_lower_pop_scope(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: norm_exit))
        when next_catch is {
            Option.some(value: lbl) => {
                stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: lbl))
            }
            Option.none => { }
        }
        ci += 1
    }
    when exc_label_opt is {
        Option.some(value: lbl) => {
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: lbl))
        }
        Option.none => {
            stage1_lower_propagate_pending(ctx, outer_handlers)
        }
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: norm_exit))
    if has_cleanup then {
        let fb = cleanup_tc.tc_finally
        ctx.handlers = outer_handlers
        stage1_lower_lower_block(ctx, fb)
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: done_lbl))
        let mutable lbl = 0
        when exc_label_opt is {
            Option.some(value: l2) => { lbl = l2 }
            Option.none => { }
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: lbl))
        let saved = stage1_lower_new_slot(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_get_thrown(dst: saved))
        stage1_lower_emit(ctx, Stage1XirInstr.i_clear_throw)
        ctx.handlers = outer_handlers
        stage1_lower_lower_block(ctx, fb)
        stage1_lower_emit(ctx, Stage1XirInstr.i_set_throw(src: saved))
        stage1_lower_propagate_pending(ctx, outer_handlers)
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: done_lbl))
    }
}

function stage1_lower_lower_wait_any(
    mutable ctx: Stage1LowerCtx,
    pos: Stage1AstPos,
    clauses: [Stage1AstWaitClause]) {
    if clauses.length() == 0 then {
        stage1_lower_fail(pos, "`wait for any` needs at least one clause")
    }
    let mutable prepared: [Stage1LowerWaitPrep] = []
    let mutable i = 0
    while i < clauses.length() {
        let c = clauses[i]
        let mutable matched_kind = false
        when c.wait_expr.desc is {
            Stage1AstExprDesc.e_method_call(receiver: recv, name: mname, args: aargs) => {
                if mname == "receive" and aargs.length() == 0 then {
                    matched_kind = true
                    let ch = stage1_lower_lower_expr(ctx, recv)
                    when stage1_lower_channel_type_of_slot(ctx, ch) is {
                        Option.some(value: cty) => {
                            when cty is {
                                Stage1AstTyp.channel_of(elem: _e, direction: dir) => {
                                    when dir is {
                                        Option.some(value: d) => {
                                            if d == "send" then {
                                                stage1_lower_fail(c.wait_pos,
                                                    "cannot receive from a send-only `Channel<send: T>`")
                                            }
                                        }
                                        Option.none => { }
                                    }
                                }
                                _ => { }
                            }
                        }
                        Option.none => { }
                    }
                    let slot = stage1_lower_new_slot(ctx)
                    prepared.push(Stage1LowerWaitPrep(
                        wp_clause: c,
                        wp_kind: Stage1LowerWaitKind.wait_receive(channel: ch, slot: slot)))
                } else if mname == "send" and aargs.length() == 1 then {
                    matched_kind = true
                    when c.wait_binding is {
                        Option.some(value: _pat) => {
                            stage1_lower_fail(c.wait_pos,
                                "`let` binding is only allowed with `receive()` in `wait for any`")
                        }
                        Option.none => { }
                    }
                    let arg = aargs[0]
                    when arg.arg_name is {
                        Option.some(value: _n) => {
                            stage1_lower_fail(arg.arg_value.pos,
                                "channel `.send(value)` takes a positional argument")
                        }
                        Option.none => { }
                    }
                    let ch = stage1_lower_lower_expr(ctx, recv)
                    let cty = stage1_lower_channel_type_of_slot(ctx, ch)
                    when cty is {
                        Option.some(value: tv) => {
                            when tv is {
                                Stage1AstTyp.channel_of(elem: _e, direction: dir) => {
                                    when dir is {
                                        Option.some(value: d) => {
                                            if d == "receive" then {
                                                stage1_lower_fail(c.wait_pos,
                                                    "cannot send on a receive-only `Channel<receive: T>`")
                                            }
                                        }
                                        Option.none => { }
                                    }
                                }
                                _ => { }
                            }
                        }
                        Option.none => { }
                    }
                    let av = stage1_lower_lower_expr(ctx, arg.arg_value)
                    when cty is {
                        Option.some(value: tv) => {
                            when tv is {
                                Stage1AstTyp.channel_of(elem: elem, direction: _dir) => {
                                    if not stage1_lower_typ_is_infer(elem) then {
                                        when stage1_lower_slot_type(ctx, av) is {
                                            Option.some(value: actual) => {
                                                stage1_lower_check_basic_types(c.wait_pos,
                                                    "channel send", elem, actual)
                                            }
                                            Option.none => { }
                                        }
                                    }
                                }
                                _ => { }
                            }
                        }
                        Option.none => { }
                    }
                    prepared.push(Stage1LowerWaitPrep(
                        wp_clause: c,
                        wp_kind: Stage1LowerWaitKind.wait_send(channel: ch, value: av)))
                }
            }
            _ => { }
        }
        if not matched_kind then {
            stage1_lower_fail(c.wait_expr.pos,
                "a `wait for any` clause must be a channel `.receive()` or `.send(value)` operation")
        }
        i += 1
    }
    let start_lbl = stage1_lower_fresh_label(ctx)
    let done_lbl = stage1_lower_fresh_label(ctx)
    let fail_lbl = stage1_lower_fresh_label(ctx)
    let mutable body_labels: [integer] = []
    i = 0
    while i < prepared.length() {
        body_labels.push(stage1_lower_fresh_label(ctx))
        i += 1
    }
    let mutable offer_channels: [integer] = []
    i = 0
    while i < prepared.length() {
        when prepared[i].wp_kind is {
            Stage1LowerWaitKind.wait_receive(channel: ch, slot: _v) => {
                offer_channels.push(ch)
            }
            Stage1LowerWaitKind.wait_send(channel: _ch, value: _v) => { }
        }
        i += 1
    }
    i = 0
    while i < offer_channels.length() {
        let tmp = stage1_lower_new_slot(ctx)
        let mutable args: [integer] = [offer_channels[i]]
        stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
            dst: tmp, name: "_runtime_channel_add_receive_offer", args: args)))
        i += 1
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: start_lbl))
    i = 0
    while i < prepared.length() {
        let t = stage1_lower_new_slot(ctx)
        when prepared[i].wp_kind is {
            Stage1LowerWaitKind.wait_receive(channel: ch, slot: _v) => {
                let mutable args: [integer] = [ch]
                stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
                    dst: t, name: "_runtime_channel_can_receive", args: args)))
            }
            Stage1LowerWaitKind.wait_send(channel: ch, value: _v) => {
                let mutable args: [integer] = [ch]
                stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
                    dst: t, name: "_runtime_channel_can_send", args: args)))
            }
        }
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(
            src: t, label: body_labels[i])))
        i += 1
    }
    let w = stage1_lower_new_slot(ctx)
    let mutable empty_args: [integer] = []
    stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
        dst: w, name: "_runtime_wait_channel_change", args: empty_args)))
    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: start_lbl))
    i = 0
    while i < prepared.length() {
        let c = prepared[i].wp_clause
        stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: body_labels[i]))
        let mutable oi = 0
        while oi < offer_channels.length() {
            let tmp = stage1_lower_new_slot(ctx)
            let mutable args: [integer] = [offer_channels[oi]]
            stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
                dst: tmp, name: "_runtime_channel_remove_receive_offer", args: args)))
            oi += 1
        }
        stage1_lower_push_scope(ctx)
        when prepared[i].wp_kind is {
            Stage1LowerWaitKind.wait_receive(channel: ch, slot: v) => {
                stage1_lower_emit(ctx, Stage1XirInstr.i_channel_receive(payload: Stage1XirChannelReceive(
                    dst: v, channel: ch)))
                when c.wait_binding is {
                    Option.none => { }
                    Option.some(value: pat) => {
                        let names = stage1_lower_pattern_names(pat)
                        let mutable seen: {string: boolean} = {}
                        let mutable ni = 0
                        while ni < names.length() {
                            let n = names[ni]
                            if maps.contains_key(seen, n) then {
                                stage1_lower_fail(c.wait_pos,
                                    "name `" + n + "` is bound twice in a pattern")
                            }
                            maps.set(seen, n, true)
                            let sl = stage1_lower_new_slot(ctx)
                            stage1_lower_declare_slot(ctx, c.wait_pos, n, sl, false, false)
                            ni += 1
                        }
                        stage1_lower_compile_pattern(ctx, c.wait_pos, pat, v, fail_lbl)
                    }
                }
            }
            Stage1LowerWaitKind.wait_send(channel: ch, value: av) => {
                stage1_lower_emit(ctx, Stage1XirInstr.i_channel_send(payload: Stage1XirChannelSend(
                    channel: ch, value: av)))
            }
        }
        stage1_lower_lower_block(ctx, c.wait_body)
        stage1_lower_pop_scope(ctx)
        stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: done_lbl))
        i += 1
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: fail_lbl))
    stage1_lower_emit(ctx, Stage1XirInstr.i_fail(message: "wait for any pattern did not match"))
    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: done_lbl))
}

function stage1_lower_lower_block(mutable ctx: Stage1LowerCtx, stmts: [Stage1AstStmt]) {
    stage1_lower_push_scope(ctx)
    let mutable i = 0
    while i < stmts.length() {
        stage1_lower_lower_stmt(ctx, stmts[i])
        i += 1
    }
    stage1_lower_pop_scope(ctx)
}

function stage1_lower_lower_stmt(mutable ctx: Stage1LowerCtx, s: Stage1AstStmt) {
    let pos = s.pos
    when s.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: is_mut, binding: binding, ty: ann, value: value) => {
            let vs = stage1_lower_lower_expr(ctx, value)
            stage1_lower_bind_binding(ctx, pos, is_mut, ann, binding, vs)
        }
        Stage1AstStmtDesc.s_assign(target: target, op: op, value: value) => {
            stage1_lower_lower_assignment(ctx, pos, target, op, value)
        }
        Stage1AstStmtDesc.s_expr(value: e) => {
            let _ignored = stage1_lower_lower_expr(ctx, e)
        }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            let cs = stage1_lower_lower_expr(ctx, cond)
            let else_lbl = stage1_lower_fresh_label(ctx)
            let end_lbl = stage1_lower_fresh_label(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                src: cs, label: else_lbl)))
            stage1_lower_lower_block(ctx, then_block)
            when else_block is {
                Option.none => {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: else_lbl))
                }
                Option.some(value: eb) => {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: end_lbl))
                    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: else_lbl))
                    stage1_lower_lower_block(ctx, eb)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: end_lbl))
                }
            }
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            stage1_lower_lower_while(ctx, Option.none, pos, cond, body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            stage1_lower_lower_loop_stmt(ctx, Option.none, body)
        }
        Stage1AstStmtDesc.s_labeled(label: name, inner: inner) => {
            let mutable handled = false
            when inner.desc is {
                Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
                    handled = true
                    stage1_lower_lower_while(ctx, Option.some(value: name), inner.pos, cond, body)
                }
                Stage1AstStmtDesc.s_loop(body: body) => {
                    handled = true
                    stage1_lower_lower_loop_stmt(ctx, Option.some(value: name), body)
                }
                Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
                    handled = true
                    stage1_lower_lower_for(ctx, Option.some(value: name), inner.pos, bindings, iterable, body)
                }
                _ => { }
            }
            if not handled then {
                stage1_lower_fail(pos, "a label can only be attached to a `while`, `loop`, or `for` loop")
            }
        }
        Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
            stage1_lower_lower_for(ctx, Option.none, pos, bindings, iterable, body)
        }
        Stage1AstStmtDesc.s_when(subject: subject, arms: arms) => {
            stage1_lower_lower_when(ctx, pos, subject, arms)
        }
        Stage1AstStmtDesc.s_break(label: label) => {
            let lc = stage1_lower_find_loop(ctx, pos, label)
            stage1_lower_run_cleanup_prefix(ctx, lc.l_id, ctx.try_cleanups)
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: lc.l_break))
        }
        Stage1AstStmtDesc.s_continue(label: label) => {
            let lc = stage1_lower_find_loop(ctx, pos, label)
            stage1_lower_run_cleanup_prefix(ctx, lc.l_id, ctx.try_cleanups)
            stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: lc.l_continue))
        }
        Stage1AstStmtDesc.s_return(value: value) => {
            when value is {
                Option.some(value: e) => {
                    let r = stage1_lower_lower_expr(ctx, e)
                    when ctx.ret_type is {
                        Option.some(value: expected) => {
                            stage1_lower_check_slot_expected(ctx, s.pos,
                                "return statement", expected, r)
                        }
                        Option.none => { }
                    }
                    let saved = stage1_lower_new_slot(ctx)
                    stage1_lower_emit(ctx, Stage1XirInstr.i_move(payload: Stage1XirMove(
                        dst: saved, src: r)))
                    stage1_lower_run_all_cleanups(ctx, ctx.try_cleanups)
                    stage1_lower_emit_join_tasks_raw(ctx)
                    when ctx.task_group is {
                        Option.some(value: _g) => {
                            let lbl = stage1_lower_get_rethrow_label(ctx)
                            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_throw(label: lbl))
                        }
                        Option.none => { }
                    }
                    stage1_lower_emit(ctx, Stage1XirInstr.i_return(value: Option.some(value: saved)))
                }
                Option.none => {
                    stage1_lower_run_all_cleanups(ctx, ctx.try_cleanups)
                    stage1_lower_emit_join_tasks_raw(ctx)
                    when ctx.task_group is {
                        Option.some(value: _g) => {
                            let lbl = stage1_lower_get_rethrow_label(ctx)
                            stage1_lower_emit(ctx, Stage1XirInstr.i_jump_if_throw(label: lbl))
                        }
                        Option.none => { }
                    }
                    stage1_lower_emit(ctx, Stage1XirInstr.i_return(value: Option.none))
                }
            }
        }
        Stage1AstStmtDesc.s_throw(value: e) => {
            let v = stage1_lower_lower_expr(ctx, e)
            stage1_lower_emit_join_tasks_raw(ctx)
            when ctx.task_group is {
                Option.some(value: _g) => {
                    stage1_lower_emit(ctx, Stage1XirInstr.i_clear_throw)
                }
                Option.none => { }
            }
            if ctx.handlers.length() > 0 then {
                let h = ctx.handlers[0]
                stage1_lower_emit(ctx, Stage1XirInstr.i_set_throw(src: v))
                stage1_lower_emit(ctx, Stage1XirInstr.i_jump(label: h))
            } else {
                stage1_lower_emit(ctx, Stage1XirInstr.i_throw(src: v))
            }
        }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            stage1_lower_lower_try(ctx, pos, body, catches, finally_block)
        }
        Stage1AstStmtDesc.s_concurrently(body: body) => {
            let mutable group = 0
            when ctx.task_group is {
                Option.some(value: g) => { group = g }
                Option.none => {
                    stage1_lower_fail(pos, "`concurrently` can only appear inside a function body")
                }
            }
            let fd = Stage1AstFuncDecl(
                fname: "",
                ftype_params: [],
                fwhere: [],
                fparams: [],
                fret: Option.some(value: Stage1AstTyp.basic(name: "unit")),
                fbody: body,
                fmethod: false,
                fexport: false,
                fnaked: false,
                fpos: pos,
                fmodule: ctx.module_name)
            let cl = stage1_lower_lower_anon_func(ctx, pos, fd)
            let d = stage1_lower_new_slot(ctx)
            let mutable args: [integer] = [group, cl]
            stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
                dst: d, name: "_runtime_task_spawn", args: args)))
        }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            stage1_lower_lower_wait_any(ctx, pos, clauses)
        }
    }
}

// ---------------------------------------------------------------- context construction and collection

function stage1_lower_imports_for_module(info: Stage1LowerInfo, module_name: Option<string>) -> {string: string} {
    when module_name is {
        Option.some(value: name) => {
            when maps.get(info.module_imports, name) is {
                Option.some(value: t) => { return t }
                Option.none => { return info.imports }
            }
        }
        Option.none => { return info.imports }
    }
    return info.imports
}

function stage1_lower_make_ctx(
    info: Stage1LowerInfo,
    module_name: Option<string>,
    ret_type: Option<Stage1AstTyp>,
    box_mutable_locals: boolean,
    in_naked: boolean,
    fname: string,
    type_params: [string],
    where_bounds: [(string, Stage1AstTyp)]) -> Stage1LowerCtx {
    let mutable imports = maps.copy(stage1_lower_imports_for_module(info, module_name))
    when module_name is {
        Option.some(value: m) => {
            if not maps.contains_key(imports, m) then {
                maps.set(imports, m, m)
            }
        }
        Option.none => { }
    }
    let mutable empty_items: [(string, Stage1LowerBinding)] = []
    let mutable scopes: [Stage1LowerScope] = [Stage1LowerScope(sc_items: empty_items)]
    let mutable slot_types: {integer: Stage1AstTyp} = {}
    let mutable slot_declared: {integer: Stage1AstTyp} = {}
    let mutable loops: [Stage1LowerLoopCtx] = []
    let mutable code: [Stage1XirInstr] = []
    let mutable handlers: [integer] = []
    let mutable try_cleanups: [Stage1LowerTryCleanup] = []
    return Stage1LowerCtx(
        info: info,
        nslots: 0,
        code: code,
        next_label: 0,
        loops: loops,
        scopes: scopes,
        slot_types: slot_types,
        slot_declared: slot_declared,
        imports: imports,
        ret_type: ret_type,
        fname: fname,
        type_params: type_params,
        where_bounds: where_bounds,
        interfaces: info.interfaces,
        module_name: module_name,
        handlers: handlers,
        try_cleanups: try_cleanups,
        rethrow_label: Option.none,
        box_mutable_locals: box_mutable_locals,
        in_naked: in_naked,
        task_group: Option.none)
}

function stage1_lower_check_decl_name(mutable info: Stage1LowerInfo, pos: Stage1AstPos, name: string) {
    if maps.contains_key(info.decl_names, name) then {
        stage1_lower_fail(pos, "`" + name + "` is declared more than once in this module")
    }
    maps.set(info.decl_names, name, pos)
}

function stage1_lower_import_alias(path: string) -> string {
    let len = path.length()
    let mutable idx = -1
    let mutable i = len - 1
    let mutable running = true
    while running and i >= 0 {
        if path[i] == '/' then {
            idx = i
            running = false
        }
        i -= 1
    }
    if idx + 1 < len then {
        return path[from idx + 1 until len]
    }
    if len == 0 then {
        return "module"
    }
    return path
}

function stage1_lower_func_with_name(fd: Stage1AstFuncDecl, new_name: string) -> Stage1AstFuncDecl {
    return Stage1AstFuncDecl(
        fname: new_name,
        ftype_params: fd.ftype_params,
        fwhere: fd.fwhere,
        fparams: fd.fparams,
        fret: fd.fret,
        fbody: fd.fbody,
        fmethod: fd.fmethod,
        fexport: fd.fexport,
        fnaked: fd.fnaked,
        fpos: fd.fpos,
        fmodule: fd.fmodule)
}

function stage1_lower_collect_info(program: Stage1AstProgram) -> Stage1LowerInfo {
    let mutable funcs: {string: Stage1AstFuncDecl} = {}
    let mutable records: {string: Stage1LowerRecordEntry} = {}
    let mutable choices: {string: Stage1LowerChoiceEntry} = {}
    let mutable records_by_id: {integer: Stage1LowerRecordEntry} = {}
    let mutable choices_by_id: {integer: Stage1LowerChoiceEntry} = {}
    let mutable aliases: {string: Stage1AstTyp} = {}
    let mutable newtypes: {string: Stage1AstTyp} = {}
    let mutable constants: {string: Stage1LowerConstEntry} = {}
    let mutable imports: {string: string} = {}
    let mutable module_imports: {string: {string: string}} = {}
    let mutable constant_modules: {string: string} = {}
    let mutable module_exports: {string: [string]} = {}
    let mutable module_symbols: {string: [string]} = {}
    let mutable decl_names: {string: Stage1AstPos} = {}
    let mutable constant_order: [Stage1LowerConstEntry] = []
    let mutable records_meta: [Stage1XirRecordMeta] = []
    let mutable choices_meta: [Stage1XirChoiceMeta] = []
    let mutable extra_functions: [Stage1LowerExtraFunc] = []
    let mutable interfaces: {string: boolean} = {}
    let mutable info = Stage1LowerInfo(
        funcs: funcs,
        records: records,
        choices: choices,
        records_by_id: records_by_id,
        choices_by_id: choices_by_id,
        aliases: aliases,
        newtypes: newtypes,
        constants: constants,
        constant_order: constant_order,
        imports: imports,
        module_imports: module_imports,
        constant_modules: constant_modules,
        module_exports: module_exports,
        module_symbols: module_symbols,
        type_ids: 0,
        decl_names: decl_names,
        records_meta: records_meta,
        choices_meta: choices_meta,
        extra_functions: extra_functions,
        lambda_counter: 0,
        interfaces: interfaces)
    let mutable i = 0
    while i < program.module_imports.length() {
        let (mname, pairs) = program.module_imports[i]
        let mutable tbl: {string: string} = {}
        let mutable j = 0
        while j < pairs.length() {
            let (a, p) = pairs[j]
            maps.set(tbl, a, p)
            j += 1
        }
        maps.set(info.module_imports, mname, tbl)
        i += 1
    }
    i = 0
    while i < program.constant_modules.length() {
        let (cname, mname) = program.constant_modules[i]
        maps.set(info.constant_modules, cname, mname)
        i += 1
    }
    i = 0
    while i < program.module_exports.length() {
        let (mname, exports) = program.module_exports[i]
        maps.set(info.module_exports, mname, exports)
        i += 1
    }
    i = 0
    while i < program.module_symbols.length() {
        let (mname, symbols) = program.module_symbols[i]
        maps.set(info.module_symbols, mname, symbols)
        i += 1
    }
    i = 0
    while i < program.declarations.length() {
        let decl = program.declarations[i]
        when decl is {
            Stage1AstDecl.d_module(name: _n, pos: _p) => { }
            Stage1AstDecl.d_import(path: path, alias_name: alias_opt, pos: pos) => {
                let mutable alias_name_value = stage1_lower_import_alias(path)
                when alias_opt is {
                    Option.some(value: explicit) => { alias_name_value = explicit }
                    Option.none => { }
                }
                if maps.contains_key(info.imports, alias_name_value) then {
                    stage1_lower_fail(pos,
                        "the import name `" + alias_name_value + "` is already used by another import")
                }
                maps.set(info.imports, alias_name_value, path)
            }
            Stage1AstDecl.d_function(value: fd) => {
                stage1_lower_check_decl_name(info, fd.fpos, fd.fname)
                if stage1_lower_is_builtin_name(fd.fname) then {
                    when fd.fmodule is {
                        Option.none => {
                            stage1_lower_fail(fd.fpos,
                                "`" + fd.fname + "` is a built-in name and cannot be redeclared")
                        }
                        Option.some(value: _m) => { }
                    }
                }
                maps.set(info.funcs, fd.fname, fd)
            }
            Stage1AstDecl.d_record(value: rd) => {
                stage1_lower_check_decl_name(info, rd.rec_pos, rd.rec_name)
                let id = info.type_ids
                info.type_ids = id + 1
                let mutable seen: {string: boolean} = {}
                let mutable fi = 0
                while fi < rd.rec_fields.length() {
                    let f = rd.rec_fields[fi]
                    if maps.contains_key(seen, f.fld_name) then {
                        stage1_lower_fail(f.fld_pos,
                            "field `" + f.fld_name + "` appears twice in record `" + rd.rec_name + "`")
                    }
                    maps.set(seen, f.fld_name, true)
                    fi += 1
                }
                let mutable methods: {string: Stage1AstFuncDecl} = {}
                let mutable mi = 0
                while mi < rd.rec_methods.length() {
                    let m = rd.rec_methods[mi]
                    if maps.contains_key(methods, m.fname) then {
                        stage1_lower_fail(m.fpos,
                            "method `" + m.fname + "` appears twice in record `" + rd.rec_name + "`")
                    }
                    let internal = rd.rec_name + "#" + m.fname
                    let mfd = stage1_lower_func_with_name(m, internal)
                    maps.set(methods, m.fname, mfd)
                    maps.set(info.funcs, internal, mfd)
                    mi += 1
                }
                let re = Stage1LowerRecordEntry(
                    re_name: rd.rec_name,
                    re_id: id,
                    re_type_params: rd.rec_type_params,
                    re_where: rd.rec_where,
                    re_fields: rd.rec_fields,
                    re_methods: methods)
                maps.set(info.records, rd.rec_name, re)
                maps.set(records_by_id, id, re)
                let mutable field_names: [string] = []
                fi = 0
                while fi < rd.rec_fields.length() {
                    field_names.push(rd.rec_fields[fi].fld_name)
                    fi += 1
                }
                info.records_meta.push(Stage1XirRecordMeta(
                    rm_name: rd.rec_name, rm_id: id, rm_fields: field_names))
            }
            Stage1AstDecl.d_choice(value: cd) => {
                stage1_lower_check_decl_name(info, cd.choice_pos, cd.choice_name)
                let id = info.type_ids
                info.type_ids = id + 1
                let mutable vt: {string: Stage1LowerChoiceVariant} = {}
                let mutable seen_v: {string: boolean} = {}
                let mutable variants: [Stage1LowerChoiceVariant] = []
                let mutable vi = 0
                while vi < cd.choice_variants.length() {
                    let vd = cd.choice_variants[vi]
                    if maps.contains_key(seen_v, vd.var_name) then {
                        stage1_lower_fail(vd.var_pos,
                            "variant `" + vd.var_name + "` appears twice in choice `" + cd.choice_name + "`")
                    }
                    maps.set(seen_v, vd.var_name, true)
                    let mutable seenf: {string: boolean} = {}
                    let mutable fldi = 0
                    while fldi < vd.var_fields.length() {
                        let f = vd.var_fields[fldi]
                        if maps.contains_key(seenf, f.fld_name) then {
                            stage1_lower_fail(f.fld_pos,
                                "field `" + f.fld_name + "` appears twice in variant `"
                                + cd.choice_name + "." + vd.var_name + "`")
                        }
                        maps.set(seenf, f.fld_name, true)
                        fldi += 1
                    }
                    let cv = Stage1LowerChoiceVariant(
                        cv_name: vd.var_name, cv_id: vi, cv_fields: vd.var_fields)
                    maps.set(vt, vd.var_name, cv)
                    variants.push(cv)
                    vi += 1
                }
                let ce = Stage1LowerChoiceEntry(
                    ce_name: cd.choice_name,
                    ce_id: id,
                    ce_type_params: cd.choice_type_params,
                    ce_where: cd.choice_where,
                    ce_variants: vt,
                    ce_list: variants)
                maps.set(info.choices, cd.choice_name, ce)
                maps.set(choices_by_id, id, ce)
                let mutable metas: [Stage1XirVariantMeta] = []
                vi = 0
                while vi < variants.length() {
                    let cv = variants[vi]
                    let mutable fnames: [string] = []
                    let mutable fi2 = 0
                    while fi2 < cv.cv_fields.length() {
                        fnames.push(cv.cv_fields[fi2].fld_name)
                        fi2 += 1
                    }
                    metas.push(Stage1XirVariantMeta(
                        vm_name: cv.cv_name, vm_id: cv.cv_id, vm_fields: fnames))
                    vi += 1
                }
                info.choices_meta.push(Stage1XirChoiceMeta(
                    cm_name: cd.choice_name, cm_id: id, cm_variants: metas))
            }
            Stage1AstDecl.d_interface(value: idf) => {
                stage1_lower_check_decl_name(info, idf.iface_pos, idf.iface_name)
                maps.set(info.interfaces, idf.iface_name, idf.iface_methods.length() == 0)
            }
            Stage1AstDecl.d_newtype(name: name, type_params: _tps, ty: ty, pos: pos) => {
                stage1_lower_check_decl_name(info, pos, name)
                maps.set(info.newtypes, name, ty)
            }
            Stage1AstDecl.d_alias(name: name, type_params: _tps, ty: ty, pos: pos) => {
                stage1_lower_check_decl_name(info, pos, name)
                maps.set(info.aliases, name, ty)
            }
            Stage1AstDecl.d_constant(name: name, ty: ty, value: value, pos: pos) => {
                stage1_lower_check_decl_name(info, pos, name)
                let entry = Stage1LowerConstEntry(
                    co_name: name, co_type: ty, co_expr: value, co_pos: pos)
                maps.set(info.constants, name, entry)
                info.constant_order.push(entry)
            }
            Stage1AstDecl.d_global_asm(template: _template, pos: _pos) => { }
        }
        i += 1
    }
    return info
}

// ---------------------------------------------------------------- constant type inference

function stage1_lower_infer_const_expr_type(
    info: Stage1LowerInfo,
    env: {string: Stage1AstTyp},
    e: Stage1AstExpr) -> Option<Stage1AstTyp> {
    when e.desc is {
        Stage1AstExprDesc.e_lit(lit: lit) => {
            when lit is {
                Stage1AstLiteral.int_lit(value: _n) => { return Option.some(value: Stage1AstTyp.basic(name: "integer")) }
                Stage1AstLiteral.float_lit(value: _f) => { return Option.some(value: Stage1AstTyp.basic(name: "float")) }
                Stage1AstLiteral.bool_lit(value: _b) => { return Option.some(value: Stage1AstTyp.basic(name: "boolean")) }
                Stage1AstLiteral.char_lit(value: _c) => { return Option.some(value: Stage1AstTyp.basic(name: "character")) }
                Stage1AstLiteral.string_lit(fragments: _fr) => { return Option.some(value: Stage1AstTyp.basic(name: "string")) }
                Stage1AstLiteral.raw_string_lit(value: _s) => { return Option.some(value: Stage1AstTyp.basic(name: "string")) }
                Stage1AstLiteral.none_lit => { return Option.none }
            }
        }
        Stage1AstExprDesc.e_unit => { return Option.none }
        Stage1AstExprDesc.e_var(name: n) => {
            when maps.get(env, n) is {
                Option.some(value: t) => { return Option.some(value: t) }
                Option.none => {
                    when maps.get(info.constants, n) is {
                        Option.some(value: entry) => { return entry.co_type }
                        Option.none => { return Option.none }
                    }
                }
            }
        }
        Stage1AstExprDesc.e_as(value: _a, ty: ty) => { return Option.some(value: ty) }
        Stage1AstExprDesc.e_channel_new(elem: elem, direction: dir) => {
            return Option.some(value: Stage1AstTyp.channel_of(elem: elem, direction: dir))
        }
        Stage1AstExprDesc.e_inline_asm(value: _ia) => {
            return Option.some(value: stage1_lower_typ_basic("unit"))
        }
        Stage1AstExprDesc.e_unary(op: op, operand: a) => {
            if op == "not" then { return Option.some(value: Stage1AstTyp.basic(name: "boolean")) }
            if op == "~" then { return Option.some(value: Stage1AstTyp.basic(name: "integer")) }
            if op == "-" or op == "+" then {
                return stage1_lower_infer_const_expr_type(info, env, a)
            }
            return Option.none
        }
        Stage1AstExprDesc.e_binary(op: op, left: a, right: b) => {
            if (op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">"
                or op == ">=" or op == "and" or op == "or" or op == "in") then {
                return Option.some(value: Stage1AstTyp.basic(name: "boolean"))
            }
            if op == "+" or op == "-" or op == "*" or op == "/" or op == "%" then {
                let ta = stage1_lower_infer_const_expr_type(info, env, a)
                let tb = stage1_lower_infer_const_expr_type(info, env, b)
                let mutable both_int = false
                let mutable both_float = false
                let mutable both_string = false
                when ta is {
                    Option.some(value: tv) => {
                        when tv is {
                            Stage1AstTyp.basic(name: an) => {
                                when tb is {
                                    Option.some(value: tv2) => {
                                        when tv2 is {
                                            Stage1AstTyp.basic(name: bn) => {
                                                if an == "integer" and bn == "integer" then { both_int = true }
                                                if an == "float" and bn == "float" then { both_float = true }
                                                if op == "+" and an == "string" and bn == "string" then { both_string = true }
                                            }
                                            _ => { }
                                        }
                                    }
                                    Option.none => { }
                                }
                            }
                            _ => { }
                        }
                    }
                    Option.none => { }
                }
                if both_int then { return Option.some(value: Stage1AstTyp.basic(name: "integer")) }
                if both_float then { return Option.some(value: Stage1AstTyp.basic(name: "float")) }
                if both_string then { return Option.some(value: Stage1AstTyp.basic(name: "string")) }
                return Option.none
            }
            if op == "&" or op == "|" or op == "^" or op == "<<" or op == ">>" then {
                return Option.some(value: Stage1AstTyp.basic(name: "integer"))
            }
            return Option.none
        }
        Stage1AstExprDesc.e_call(callee: callee, args: _args) => {
            when callee.desc is {
                Stage1AstExprDesc.e_var(name: n) => {
                    when maps.get(info.funcs, n) is {
                        Option.some(value: fd) => {
                            when fd.fret is {
                                Option.some(value: t) => {
                                    if not stage1_lower_typ_is_infer(t) then {
                                        return Option.some(value: t)
                                    }
                                }
                                Option.none => { }
                            }
                        }
                        Option.none => { }
                    }
                }
                _ => { }
            }
            return Option.none
        }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_lower_infer_constant_types(mutable info: Stage1LowerInfo) {
    let mutable env: {string: Stage1AstTyp} = {}
    let mutable order: [Stage1LowerConstEntry] = []
    let mutable i = 0
    while i < info.constant_order.length() {
        let entry = info.constant_order[i]
        let mutable ty = entry.co_type
        when entry.co_type is {
            Option.some(value: _t) => { }
            Option.none => {
                ty = stage1_lower_infer_const_expr_type(info, env, entry.co_expr)
            }
        }
        when ty is {
            Option.some(value: t) => { maps.set(env, entry.co_name, t) }
            Option.none => { }
        }
        let updated = Stage1LowerConstEntry(
            co_name: entry.co_name,
            co_type: ty,
            co_expr: entry.co_expr,
            co_pos: entry.co_pos)
        maps.set(info.constants, entry.co_name, updated)
        order.push(updated)
        i += 1
    }
    info.constant_order = order
}

function stage1_lower_const_refs_expr(
    info: Stage1LowerInfo,
    mutable acc: [(string, Stage1AstPos)],
    e: Stage1AstExpr) {
    when e.desc is {
        Stage1AstExprDesc.e_var(name: n) => {
            if maps.contains_key(info.constants, n) then {
                acc.push((n, e.pos))
            }
        }
        Stage1AstExprDesc.e_lit(lit: lit) => {
            when lit is {
                Stage1AstLiteral.string_lit(fragments: frags) => {
                    let mutable i = 0
                    while i < frags.length() {
                        when frags[i] is {
                            Stage1AstStrFrag.str_lit(text: _t) => { }
                            Stage1AstStrFrag.str_interp(expr: sub) => {
                                stage1_lower_const_refs_expr(info, acc, sub)
                            }
                        }
                        i += 1
                    }
                }
                _ => { }
            }
        }
        Stage1AstExprDesc.e_unit => { }
        Stage1AstExprDesc.e_self => { }
        Stage1AstExprDesc.e_unary(op: _op, operand: a) => {
            stage1_lower_const_refs_expr(info, acc, a)
        }
        Stage1AstExprDesc.e_is(value: a, ty: _ty) => {
            stage1_lower_const_refs_expr(info, acc, a)
        }
        Stage1AstExprDesc.e_as(value: a, ty: _ty) => {
            stage1_lower_const_refs_expr(info, acc, a)
        }
        Stage1AstExprDesc.e_binary(op: _op, left: a, right: b) => {
            stage1_lower_const_refs_expr(info, acc, a)
            stage1_lower_const_refs_expr(info, acc, b)
        }
        Stage1AstExprDesc.e_range(start: a, stop: b, inclusive: _inc) => {
            stage1_lower_const_refs_expr(info, acc, a)
            stage1_lower_const_refs_expr(info, acc, b)
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            let mutable skip_callee = false
            when callee.desc is {
                Stage1AstExprDesc.e_var(name: _n) => { skip_callee = true }
                _ => { }
            }
            if not skip_callee then {
                stage1_lower_const_refs_expr(info, acc, callee)
            }
            let mutable i = 0
            while i < args.length() {
                stage1_lower_const_refs_expr(info, acc, args[i].arg_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: _n, args: args) => {
            stage1_lower_const_refs_expr(info, acc, recv)
            let mutable i = 0
            while i < args.length() {
                stage1_lower_const_refs_expr(info, acc, args[i].arg_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: _n) => {
            stage1_lower_const_refs_expr(info, acc, recv)
        }
        Stage1AstExprDesc.e_index(target: target, index: index) => {
            stage1_lower_const_refs_expr(info, acc, target)
            stage1_lower_const_refs_expr(info, acc, index)
        }
        Stage1AstExprDesc.e_slice(target: target, start_kind: start_kind, stop_kind: stop_kind) => {
            stage1_lower_const_refs_expr(info, acc, target)
            when start_kind is {
                Stage1AstSliceStart.slice_start_omitted => { }
                Stage1AstSliceStart.slice_start_from(value: x) => {
                    stage1_lower_const_refs_expr(info, acc, x)
                }
            }
            when stop_kind is {
                Stage1AstSliceStop.slice_stop_omitted => { }
                Stage1AstSliceStop.slice_stop_until(value: x) => {
                    stage1_lower_const_refs_expr(info, acc, x)
                }
                Stage1AstSliceStop.slice_stop_through(value: x) => {
                    stage1_lower_const_refs_expr(info, acc, x)
                }
            }
        }
        Stage1AstExprDesc.e_list(items: items) => {
            let mutable i = 0
            while i < items.length() {
                stage1_lower_const_refs_expr(info, acc, items[i])
                i += 1
            }
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                stage1_lower_const_refs_expr(info, acc, items[i])
                i += 1
            }
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable i = 0
            while i < entries.length() {
                stage1_lower_const_refs_expr(info, acc, entries[i].map_key)
                stage1_lower_const_refs_expr(info, acc, entries[i].map_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_anon_func(value: _fd) => { }
        Stage1AstExprDesc.e_channel_new(elem: _ty, direction: _dir) => { }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            let mutable i = 0
            while i < ia.ia_outputs.length() {
                stage1_lower_const_refs_expr(info, acc, ia.ia_outputs[i].ao_expr)
                i += 1
            }
            i = 0
            while i < ia.ia_inputs.length() {
                stage1_lower_const_refs_expr(info, acc, ia.ia_inputs[i].ao_expr)
                i += 1
            }
        }
    }
}

function stage1_lower_lower_constants(info: Stage1LowerInfo) -> (integer, [Stage1XirInstr]) {
    let mutable empty_params: [string] = []
    let mutable empty_bounds: [(string, Stage1AstTyp)] = []
    let mutable ctx = stage1_lower_make_ctx(
        info, Option.none, Option.none, false, false, "$init", empty_params, empty_bounds)
    let mutable defined: {string: boolean} = {}
    let mutable i = 0
    while i < info.constant_order.length() {
        let entry = info.constant_order[i]
        when maps.get(info.constant_modules, entry.co_name) is {
            Option.some(value: mname) => {
                ctx.imports = stage1_lower_imports_for_module(info, Option.some(value: mname))
            }
            Option.none => { ctx.imports = info.imports }
        }
        let mutable refs: [(string, Stage1AstPos)] = []
        stage1_lower_const_refs_expr(info, refs, entry.co_expr)
        let mutable ri = 0
        while ri < refs.length() {
            let (rname, _rpos) = refs[ri]
            if rname == entry.co_name then {
                stage1_lower_fail(entry.co_pos,
                    "constant `" + entry.co_name + "` cannot refer to itself")
            } else if not maps.contains_key(defined, rname) then {
                stage1_lower_fail(entry.co_pos,
                    "constant `" + entry.co_name + "` refers to `" + rname
                    + "` before it is defined; move `" + rname + "` before `" + entry.co_name + "`")
            }
            ri += 1
        }
        let slot = stage1_lower_lower_expr(ctx, entry.co_expr)
        stage1_lower_emit(ctx, Stage1XirInstr.i_set_global(payload: Stage1XirSetGlobal(
            name: entry.co_name, src: slot)))
        maps.set(defined, entry.co_name, true)
        i += 1
    }
    let mutable init_slots = ctx.nslots
    if init_slots < 1 then {
        init_slots = 1
    }
    return (init_slots, ctx.code)
}

// ---------------------------------------------------------------- slot kind inference

function stage1_lower_inferred_basic(name: string) -> Stage1LowerInferred {
    return Stage1LowerInferred.iknown(ty: Stage1AstTyp.basic(name: name))
}

function stage1_lower_inferred_equal(a: Stage1LowerInferred, b: Stage1LowerInferred) -> boolean {
    when a is {
        Stage1LowerInferred.ibottom => {
            when b is {
                Stage1LowerInferred.ibottom => { return true }
                _ => { return false }
            }
        }
        Stage1LowerInferred.itop => {
            when b is {
                Stage1LowerInferred.itop => { return true }
                _ => { return false }
            }
        }
        Stage1LowerInferred.iknown(ty: x) => {
            when b is {
                Stage1LowerInferred.iknown(ty: y) => { return stage1_lower_typ_equal(x, y) }
                _ => { return false }
            }
        }
    }
    return false
}

function stage1_lower_inferred_is_bottom(v: Stage1LowerInferred) -> boolean {
    when v is {
        Stage1LowerInferred.ibottom => { return true }
        _ => { return false }
    }
    return false
}

function stage1_lower_copy_inferred(items: [Stage1LowerInferred]) -> [Stage1LowerInferred] {
    let mutable out: [Stage1LowerInferred] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_lower_join_elem_type(a: Stage1AstTyp, b: Stage1AstTyp) -> Stage1AstTyp {
    if stage1_lower_typ_is_infer(a) then {
        return b
    }
    if stage1_lower_typ_is_infer(b) then {
        return a
    }
    if stage1_lower_typ_equal(a, b) then {
        return a
    }
    return Stage1AstTyp.infer
}

function stage1_lower_join_known_type(a: Stage1AstTyp, b: Stage1AstTyp) -> Option<Stage1AstTyp> {
    if stage1_lower_typ_equal(a, b) then {
        return Option.some(value: a)
    }
    when a is {
        Stage1AstTyp.list_of(elem: x) => {
            when b is {
                Stage1AstTyp.list_of(elem: y) => {
                    return Option.some(value: Stage1AstTyp.list_of(
                        elem: stage1_lower_join_elem_type(x, y)))
                }
                _ => { }
            }
        }
        Stage1AstTyp.array_of(elem: x, length: nx) => {
            when b is {
                Stage1AstTyp.array_of(elem: y, length: ny) => {
                    if nx == ny then {
                        return Option.some(value: Stage1AstTyp.array_of(
                            elem: stage1_lower_join_elem_type(x, y), length: nx))
                    }
                }
                _ => { }
            }
        }
        Stage1AstTyp.map_of(key: k1, value: v1) => {
            when b is {
                Stage1AstTyp.map_of(key: k2, value: v2) => {
                    return Option.some(value: Stage1AstTyp.map_of(
                        key: stage1_lower_join_elem_type(k1, k2),
                        value: stage1_lower_join_elem_type(v1, v2)))
                }
                _ => { }
            }
        }
        Stage1AstTyp.tuple_of(items: xs) => {
            when b is {
                Stage1AstTyp.tuple_of(items: ys) => {
                    if xs.length() == ys.length() then {
                        let mutable ts: [Stage1AstTyp] = []
                        let mutable i = 0
                        while i < xs.length() {
                            ts.push(stage1_lower_join_elem_type(xs[i], ys[i]))
                            i += 1
                        }
                        return Option.some(value: Stage1AstTyp.tuple_of(items: ts))
                    }
                }
                _ => { }
            }
        }
        _ => { }
    }
    return Option.none
}

function stage1_lower_join_inferred(a: Stage1LowerInferred, b: Stage1LowerInferred) -> Stage1LowerInferred {
    when a is {
        Stage1LowerInferred.ibottom => { return b }
        Stage1LowerInferred.itop => { return Stage1LowerInferred.itop }
        Stage1LowerInferred.iknown(ty: x) => {
            when b is {
                Stage1LowerInferred.ibottom => { return a }
                Stage1LowerInferred.itop => { return Stage1LowerInferred.itop }
                Stage1LowerInferred.iknown(ty: y) => {
                    when stage1_lower_join_known_type(x, y) is {
                        Option.some(value: z) => { return Stage1LowerInferred.iknown(ty: z) }
                        Option.none => { return Stage1LowerInferred.itop }
                    }
                }
            }
        }
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_inferred_get(types: [Stage1LowerInferred], n: integer, slot: integer) -> Stage1LowerInferred {
    if slot >= 0 and slot < n then {
        return types[slot]
    }
    return Stage1LowerInferred.ibottom
}

function stage1_lower_inferred_add(mutable next: [Stage1LowerInferred], n: integer, slot: integer, inf: Stage1LowerInferred) {
    if slot >= 0 and slot < n then {
        next[slot] = stage1_lower_join_inferred(next[slot], inf)
    }
}

function stage1_lower_binary_result(op: string, ta: Stage1LowerInferred, tb: Stage1LowerInferred) -> Stage1LowerInferred {
    if (op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">"
        or op == ">=" or op == "in" or op == "and" or op == "or") then {
        return stage1_lower_inferred_basic("boolean")
    }
    if op == "+" or op == "-" or op == "*" or op == "/" or op == "%" then {
        if stage1_lower_inferred_is_bottom(ta) or stage1_lower_inferred_is_bottom(tb) then {
            return Stage1LowerInferred.ibottom
        }
        let mutable x = ""
        let mutable y = ""
        let mutable both_basic = true
        when ta is {
            Stage1LowerInferred.iknown(ty: t1) => {
                when t1 is {
                    Stage1AstTyp.basic(name: n1) => { x = n1 }
                    _ => { both_basic = false }
                }
            }
            _ => { both_basic = false }
        }
        when tb is {
            Stage1LowerInferred.iknown(ty: t2) => {
                when t2 is {
                    Stage1AstTyp.basic(name: n2) => { y = n2 }
                    _ => { both_basic = false }
                }
            }
            _ => { both_basic = false }
        }
        if both_basic and x == y and (x == "integer" or x == "float" or (op == "+" and x == "string")) then {
            return Stage1LowerInferred.iknown(ty: Stage1AstTyp.basic(name: x))
        }
        return Stage1LowerInferred.itop
    }
    if op == "&" or op == "|" or op == "^" or op == "<<" or op == ">>" then {
        return stage1_lower_inferred_basic("integer")
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_index_result(obj: Stage1LowerInferred) -> Stage1LowerInferred {
    when obj is {
        Stage1LowerInferred.ibottom => { return Stage1LowerInferred.ibottom }
        Stage1LowerInferred.itop => { return Stage1LowerInferred.itop }
        Stage1LowerInferred.iknown(ty: t) => {
            when t is {
                Stage1AstTyp.list_of(elem: e) => {
                    if stage1_lower_typ_is_infer(e) then {
                        return Stage1LowerInferred.itop
                    }
                    return Stage1LowerInferred.iknown(ty: e)
                }
                Stage1AstTyp.array_of(elem: e, length: _l) => {
                    if stage1_lower_typ_is_infer(e) then {
                        return Stage1LowerInferred.itop
                    }
                    return Stage1LowerInferred.iknown(ty: e)
                }
                Stage1AstTyp.map_of(key: _k, value: v) => {
                    if stage1_lower_typ_is_infer(v) then {
                        return Stage1LowerInferred.itop
                    }
                    return Stage1LowerInferred.iknown(ty: v)
                }
                Stage1AstTyp.basic(name: bn) => {
                    if bn == "string" then {
                        return stage1_lower_inferred_basic("character")
                    }
                    return Stage1LowerInferred.itop
                }
                _ => { return Stage1LowerInferred.itop }
            }
        }
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_inferred_type_of_test(info: Stage1LowerInfo, tt: Stage1XirTypetest) -> Stage1LowerInferred {
    when tt is {
        Stage1XirTypetest.tt_integer => { return stage1_lower_inferred_basic("integer") }
        Stage1XirTypetest.tt_float => { return stage1_lower_inferred_basic("float") }
        Stage1XirTypetest.tt_boolean => { return stage1_lower_inferred_basic("boolean") }
        Stage1XirTypetest.tt_character => { return stage1_lower_inferred_basic("character") }
        Stage1XirTypetest.tt_string => { return stage1_lower_inferred_basic("string") }
        Stage1XirTypetest.tt_unit => { return stage1_lower_inferred_basic("unit") }
        Stage1XirTypetest.tt_none => { return stage1_lower_inferred_basic("none") }
        Stage1XirTypetest.tt_list => {
            return Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: Stage1AstTyp.infer))
        }
        Stage1XirTypetest.tt_map => {
            return Stage1LowerInferred.iknown(ty: Stage1AstTyp.map_of(
                key: Stage1AstTyp.infer, value: Stage1AstTyp.infer))
        }
        Stage1XirTypetest.tt_record(id: tid) => {
            when stage1_lower_record_by_id(info, tid) is {
                Option.some(value: re) => {
                    return Stage1LowerInferred.iknown(ty: Stage1AstTyp.named(name: re.re_name, args: []))
                }
                Option.none => { return Stage1LowerInferred.itop }
            }
        }
        Stage1XirTypetest.tt_choice(id: cid) => {
            when stage1_lower_choice_name_by_id(info, cid) is {
                Option.some(value: cname) => {
                    return Stage1LowerInferred.iknown(ty: Stage1AstTyp.named(name: cname, args: []))
                }
                Option.none => { return Stage1LowerInferred.itop }
            }
        }
        Stage1XirTypetest.tt_tuple => { return Stage1LowerInferred.itop }
        Stage1XirTypetest.tt_any => { return Stage1LowerInferred.itop }
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_list_constraint(
    mutable next: [Stage1LowerInferred],
    n: integer,
    types: [Stage1LowerInferred],
    container: integer,
    value_type: Stage1LowerInferred) {
    let cv = stage1_lower_inferred_get(types, n, container)
    let mutable is_list = false
    when cv is {
        Stage1LowerInferred.iknown(ty: ct) => {
            when ct is {
                Stage1AstTyp.list_of(elem: _e) => { is_list = true }
                _ => { }
            }
        }
        _ => { }
    }
    if is_list then {
        when value_type is {
            Stage1LowerInferred.iknown(ty: vt) => {
                stage1_lower_inferred_add(next, n, container,
                    Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: vt)))
            }
            Stage1LowerInferred.itop => {
                stage1_lower_inferred_add(next, n, container,
                    Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: Stage1AstTyp.infer)))
            }
            Stage1LowerInferred.ibottom => { }
        }
    }
}

function stage1_lower_inferred_builtin_result(
    name: string,
    types: [Stage1LowerInferred],
    n: integer,
    slots: [integer]) -> Stage1LowerInferred {
    when stage1_lower_native_intrinsic_lookup(name) is {
        Option.some(value: info) => {
            let (_arity, ret) = info
            if ret == "integer" then {
                return stage1_lower_inferred_basic("integer")
            }
            if ret == "boolean" then {
                return stage1_lower_inferred_basic("boolean")
            }
            if ret == "unit" then {
                return stage1_lower_inferred_basic("unit")
            }
            return Stage1LowerInferred.itop
        }
        Option.none => { }
    }
    if name == "argument_integer" or name == "parse_integer" or name == "length" or name == "strings.length" then {
        return stage1_lower_inferred_basic("integer")
    }
    if (name == "argument_string" or name == "format_fixed" or name == "strings.fixed"
        or name == "strings.pad_left" or name == "strings.join" or name == "read_stdin_all"
        or name == "_runtime_format_scientific" or name == "_runtime_format_fixed") then {
        return stage1_lower_inferred_basic("string")
    }
    if (name == "sqrt" or name == "clock_seconds" or name == "_runtime_math_floor"
        or name == "_runtime_math_ceil" or name == "_runtime_math_round"
        or name == "_runtime_math_trunc" or name == "_runtime_math_pow"
        or name == "_runtime_math_exp" or name == "_runtime_math_log"
        or name == "_runtime_math_log10" or name == "_runtime_math_sin"
        or name == "_runtime_math_cos" or name == "_runtime_math_tan"
        or name == "_runtime_math_asin" or name == "_runtime_math_acos"
        or name == "_runtime_math_atan" or name == "_runtime_math_atan2"
        or name == "_runtime_math_hypot") then {
        return stage1_lower_inferred_basic("float")
    }
    if (name == "_runtime_math_is_nan" or name == "_runtime_math_is_finite"
        or name == "_runtime_math_is_infinite") then {
        return stage1_lower_inferred_basic("boolean")
    }
    if (name == "_runtime_math_wrapping_add" or name == "_runtime_math_wrapping_sub"
        or name == "_runtime_math_wrapping_mul" or name == "_runtime_math_wrapping_negate"
        or name == "_runtime_bytes_length" or name == "_runtime_bytes_get") then {
        return stage1_lower_inferred_basic("integer")
    }
    if (name == "_runtime_bytes_set" or name == "_runtime_bytes_clear"
        or name == "_runtime_bytes_append_byte" or name == "_runtime_bytes_append_bytes"
        or name == "_runtime_bytes_append_string") then {
        return stage1_lower_inferred_basic("unit")
    }
    if name == "print" or name == "write_string" or name == "exit_program" or name == "_runtime_fail" then {
        return stage1_lower_inferred_basic("unit")
    }
    if name == "abs" then {
        if slots.length() > 0 then {
            return stage1_lower_inferred_get(types, n, slots[0])
        }
        return Stage1LowerInferred.itop
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_inferred_method_result(name: string) -> Stage1LowerInferred {
    if name == "length" then {
        return stage1_lower_inferred_basic("integer")
    }
    if name == "to_string" then {
        return stage1_lower_inferred_basic("string")
    }
    if name == "contains" then {
        return stage1_lower_inferred_basic("boolean")
    }
    if (name == "push" or name == "clear" or name == "append" or name == "append_string"
        or name == "append_integer" or name == "append_char" or name == "append_byte") then {
        return stage1_lower_inferred_basic("unit")
    }
    if name == "keys" or name == "values" then {
        return Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: Stage1AstTyp.infer))
    }
    return Stage1LowerInferred.itop
}

function stage1_lower_typ_subst_params(ty: Stage1AstTyp, params: [string], args: [Stage1AstTyp]) -> Stage1AstTyp {
    when ty is {
        Stage1AstTyp.basic(name: _n) => { return ty }
        Stage1AstTyp.named(name: n, args: targs) => {
            if targs.length() == 0 then {
                let mutable i = 0
                while i < params.length() {
                    if params[i] == n then {
                        if i < args.length() then {
                            return args[i]
                        }
                        return ty
                    }
                    i += 1
                }
            }
            let mutable na: [Stage1AstTyp] = []
            let mutable j = 0
            while j < targs.length() {
                na.push(stage1_lower_typ_subst_params(targs[j], params, args))
                j += 1
            }
            return Stage1AstTyp.named(name: n, args: na)
        }
        Stage1AstTyp.list_of(elem: e) => {
            return Stage1AstTyp.list_of(elem: stage1_lower_typ_subst_params(e, params, args))
        }
        Stage1AstTyp.array_of(elem: e, length: length) => {
            return Stage1AstTyp.array_of(
                elem: stage1_lower_typ_subst_params(e, params, args), length: length)
        }
        Stage1AstTyp.map_of(key: key, value: value) => {
            return Stage1AstTyp.map_of(
                key: stage1_lower_typ_subst_params(key, params, args),
                value: stage1_lower_typ_subst_params(value, params, args))
        }
        Stage1AstTyp.tuple_of(items: items) => {
            let mutable out: [Stage1AstTyp] = []
            let mutable j = 0
            while j < items.length() {
                out.push(stage1_lower_typ_subst_params(items[j], params, args))
                j += 1
            }
            return Stage1AstTyp.tuple_of(items: out)
        }
        Stage1AstTyp.union_of(items: items) => {
            let mutable out: [Stage1AstTyp] = []
            let mutable j = 0
            while j < items.length() {
                out.push(stage1_lower_typ_subst_params(items[j], params, args))
                j += 1
            }
            return Stage1AstTyp.union_of(items: out)
        }
        Stage1AstTyp.func_of(args: fargs, ret: ret) => {
            let mutable out: [Stage1AstTyp] = []
            let mutable j = 0
            while j < fargs.length() {
                out.push(stage1_lower_typ_subst_params(fargs[j], params, args))
                j += 1
            }
            return Stage1AstTyp.func_of(args: out,
                ret: stage1_lower_typ_subst_params(ret, params, args))
        }
        Stage1AstTyp.channel_of(elem: e, direction: direction) => {
            return Stage1AstTyp.channel_of(
                elem: stage1_lower_typ_subst_params(e, params, args), direction: direction)
        }
        Stage1AstTyp.infer => { return ty }
    }
    return ty
}

function stage1_lower_choice_field_type_by_type(
    info: Stage1LowerInfo,
    ty: Stage1AstTyp,
    index: integer) -> Option<Stage1AstTyp> {
    when ty is {
        Stage1AstTyp.named(name: n, args: targs) => {
            when maps.get(info.choices, n) is {
                Option.some(value: ce) => {
                    let mutable found = false
                    let mutable ft: Stage1AstTyp = Stage1AstTyp.infer
                    let mutable agree = true
                    let mutable vi = 0
                    while vi < ce.ce_list.length() {
                        let cv = ce.ce_list[vi]
                        if index >= 0 and index < cv.cv_fields.length() then {
                            let raw = cv.cv_fields[index].fld_type
                            let sub = stage1_lower_typ_subst_params(raw, ce.ce_type_params, targs)
                            if not stage1_lower_typ_is_infer(sub) then {
                                if not found then {
                                    found = true
                                    ft = sub
                                } else if not stage1_lower_typ_equal(ft, sub) then {
                                    agree = false
                                }
                            }
                        }
                        vi += 1
                    }
                    if found and agree then {
                        return Option.some(value: ft)
                    }
                    return Option.none
                }
                Option.none => { return Option.none }
            }
        }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_lower_infer_slot_kinds(
    info: Stage1LowerInfo,
    declared: {integer: Stage1AstTyp},
    nslots: integer,
    body: [Stage1XirInstr]) -> [Stage1XirScalarKind] {
    let mutable n = nslots
    if n < 1 then {
        n = 1
    }
    let mutable seed: [Stage1LowerInferred] = []
    let mutable si = 0
    while si < n {
        seed.push(Stage1LowerInferred.ibottom)
        si += 1
    }
    let keys = maps.keys(declared)
    let mutable ki = 0
    while ki < keys.length() {
        let slot = keys[ki]
        when maps.get(declared, slot) is {
            Option.some(value: ty) => {
                if slot >= 0 and slot < n and not stage1_lower_typ_is_infer(ty) then {
                    seed[slot] = stage1_lower_join_inferred(seed[slot],
                        Stage1LowerInferred.iknown(ty: ty))
                }
            }
            Option.none => { }
        }
        ki += 1
    }
    let mutable types = stage1_lower_copy_inferred(seed)
    let mutable result = stage1_lower_copy_inferred(seed)
    let mutable iter = 0
    let mutable keep_running = true
    while keep_running {
        let mutable next = stage1_lower_copy_inferred(seed)
        let mutable bi = 0
        while bi < body.length() {
            let instr = body[bi]
            when instr is {
                Stage1XirInstr.i_const_int(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("integer"))
                }
                Stage1XirInstr.i_const_char(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("character"))
                }
                Stage1XirInstr.i_const_float_bits(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("float"))
                }
                Stage1XirInstr.i_const_bool(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("boolean"))
                }
                Stage1XirInstr.i_const_string(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("string"))
                }
                Stage1XirInstr.i_const_unit(dst: d) => {
                    stage1_lower_inferred_add(next, n, d, stage1_lower_inferred_basic("unit"))
                }
                Stage1XirInstr.i_const_none(dst: d) => {
                    stage1_lower_inferred_add(next, n, d, stage1_lower_inferred_basic("none"))
                }
                Stage1XirInstr.i_move(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_inferred_get(types, n, p.src))
                }
                Stage1XirInstr.i_unary(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    if p.op == "not" then {
                        res = stage1_lower_inferred_basic("boolean")
                    } else if p.op == "-" or p.op == "+" then {
                        res = stage1_lower_inferred_get(types, n, p.src)
                    } else if p.op == "~" then {
                        res = stage1_lower_inferred_basic("integer")
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_binary(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_binary_result(p.op,
                            stage1_lower_inferred_get(types, n, p.left),
                            stage1_lower_inferred_get(types, n, p.right)))
                }
                Stage1XirInstr.i_make_range(payload: _p) => {
                    stage1_lower_inferred_add(next, n, _p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_make_list(payload: p) => {
                    let mutable elem = Stage1AstTyp.infer
                    let mutable xi = 0
                    while xi < p.items.length() {
                        when stage1_lower_inferred_get(types, n, p.items[xi]) is {
                            Stage1LowerInferred.ibottom => { }
                            Stage1LowerInferred.iknown(ty: t) => {
                                elem = stage1_lower_join_elem_type(elem, t)
                            }
                            Stage1LowerInferred.itop => { elem = Stage1AstTyp.infer }
                        }
                        xi += 1
                    }
                    stage1_lower_inferred_add(next, n, p.dst,
                        Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: elem)))
                }
                Stage1XirInstr.i_make_map(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        Stage1LowerInferred.iknown(ty: Stage1AstTyp.map_of(
                            key: Stage1AstTyp.infer, value: Stage1AstTyp.infer)))
                }
                Stage1XirInstr.i_make_tuple(payload: p) => {
                    let mutable ts: [Stage1AstTyp] = []
                    let mutable xi = 0
                    while xi < p.items.length() {
                        when stage1_lower_inferred_get(types, n, p.items[xi]) is {
                            Stage1LowerInferred.iknown(ty: t) => { ts.push(t) }
                            Stage1LowerInferred.ibottom => { ts.push(Stage1AstTyp.infer) }
                            Stage1LowerInferred.itop => { ts.push(Stage1AstTyp.infer) }
                        }
                        xi += 1
                    }
                    stage1_lower_inferred_add(next, n, p.dst,
                        Stage1LowerInferred.iknown(ty: Stage1AstTyp.tuple_of(items: ts)))
                }
                Stage1XirInstr.i_index_get(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_index_result(stage1_lower_inferred_get(types, n, p.obj)))
                }
                Stage1XirInstr.i_typed_index_get(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_index_result(stage1_lower_inferred_get(types, n, p.obj)))
                }
                Stage1XirInstr.i_index_set(payload: p) => {
                    stage1_lower_list_constraint(next, n, types, p.obj,
                        stage1_lower_inferred_get(types, n, p.value))
                }
                Stage1XirInstr.i_typed_index_set(payload: p) => {
                    stage1_lower_list_constraint(next, n, types, p.obj,
                        stage1_lower_inferred_get(types, n, p.value))
                }
                Stage1XirInstr.i_typed_string_get(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_inferred_get(types, n, p.obj) is {
                        Stage1LowerInferred.ibottom => { res = Stage1LowerInferred.ibottom }
                        Stage1LowerInferred.iknown(ty: t) => {
                            if stage1_lower_typ_is_basic(t, "string") then {
                                res = stage1_lower_inferred_basic("character")
                            } else {
                                res = Stage1LowerInferred.itop
                            }
                        }
                        Stage1LowerInferred.itop => { res = Stage1LowerInferred.itop }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_typed_list_length(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("integer"))
                }
                Stage1XirInstr.i_typed_builder_clear(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("unit"))
                }
                Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("unit"))
                }
                Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("string"))
                }
                Stage1XirInstr.i_slice_get(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_inferred_get(types, n, p.obj) is {
                        Stage1LowerInferred.ibottom => { res = Stage1LowerInferred.ibottom }
                        Stage1LowerInferred.iknown(ty: t) => {
                            when t is {
                                Stage1AstTyp.basic(name: bn) => {
                                    if bn == "string" then {
                                        res = stage1_lower_inferred_basic("string")
                                    } else {
                                        res = Stage1LowerInferred.itop
                                    }
                                }
                                Stage1AstTyp.list_of(elem: e) => {
                                    res = Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: e))
                                }
                                Stage1AstTyp.array_of(elem: e, length: _l) => {
                                    res = Stage1LowerInferred.iknown(ty: Stage1AstTyp.list_of(elem: e))
                                }
                                _ => { res = Stage1LowerInferred.itop }
                            }
                        }
                        Stage1LowerInferred.itop => { res = Stage1LowerInferred.itop }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_field_get(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_inferred_get(types, n, p.obj) is {
                        Stage1LowerInferred.iknown(ty: t) => {
                            when stage1_lower_choice_field_type_by_type(info, t, p.index) is {
                                Option.some(value: ft) => {
                                    if not stage1_lower_typ_is_infer(ft) then {
                                        res = Stage1LowerInferred.iknown(ty: ft)
                                    }
                                }
                                Option.none => { }
                            }
                        }
                        _ => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_member_get(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_field_set(payload: _p) => { }
                Stage1XirInstr.i_member_set(payload: _p) => { }
                Stage1XirInstr.i_typed_field_set(payload: _p) => { }
                Stage1XirInstr.i_typed_field_get(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_record_field_type_by_id(info, p.record_id, p.index) is {
                        Option.some(value: t) => {
                            if not stage1_lower_typ_is_infer(t) then {
                                res = Stage1LowerInferred.iknown(ty: t)
                            }
                        }
                        Option.none => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_record_new(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_record_by_id(info, p.record_id) is {
                        Option.some(value: re) => {
                            res = Stage1LowerInferred.iknown(ty: Stage1AstTyp.named(name: re.re_name, args: []))
                        }
                        Option.none => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_choice_new(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_choice_name_by_id(info, p.choice_id) is {
                        Option.some(value: cname) => {
                            res = Stage1LowerInferred.iknown(ty: Stage1AstTyp.named(name: cname, args: []))
                        }
                        Option.none => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_choice_test(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("boolean"))
                }
                Stage1XirInstr.i_is_type(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("boolean"))
                }
                Stage1XirInstr.i_tuple_get(payload: p) => {
                    let objv = stage1_lower_inferred_get(types, n, p.obj)
                    let mutable res = Stage1LowerInferred.itop
                    when objv is {
                        Stage1LowerInferred.ibottom => { res = Stage1LowerInferred.ibottom }
                        Stage1LowerInferred.itop => { res = Stage1LowerInferred.itop }
                        Stage1LowerInferred.iknown(ty: t) => {
                            when t is {
                                Stage1AstTyp.tuple_of(items: ts) => {
                                    if p.index >= 0 and p.index < ts.length() then {
                                        let et = ts[p.index]
                                        if not stage1_lower_typ_is_infer(et) then {
                                            res = Stage1LowerInferred.iknown(ty: et)
                                        } else {
                                            res = Stage1LowerInferred.itop
                                        }
                                    } else {
                                        res = Stage1LowerInferred.itop
                                    }
                                }
                                _ => { res = Stage1LowerInferred.itop }
                            }
                        }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_call(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when maps.get(info.funcs, p.name) is {
                        Option.some(value: fd) => {
                            res = stage1_lower_inferred_basic("unit")
                            when fd.fret is {
                                Option.some(value: t) => {
                                    if not stage1_lower_typ_is_infer(t) then {
                                        res = Stage1LowerInferred.iknown(ty: t)
                                    }
                                }
                                Option.none => { }
                            }
                        }
                        Option.none => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_call_closure(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when stage1_lower_inferred_get(types, n, p.fn) is {
                        Stage1LowerInferred.iknown(ty: t) => {
                            when t is {
                                Stage1AstTyp.func_of(args: _a, ret: r) => {
                                    if not stage1_lower_typ_is_infer(r) then {
                                        res = Stage1LowerInferred.iknown(ty: r)
                                    }
                                }
                                _ => { }
                            }
                        }
                        _ => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_builtin(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_inferred_builtin_result(p.name, types, n, p.args))
                }
                Stage1XirInstr.i_inline_asm(payload: _p) => { }
                Stage1XirInstr.i_method_call(payload: p) => {
                    if p.name == "push" and p.args.length() == 1 then {
                        stage1_lower_list_constraint(next, n, types, p.receiver,
                            stage1_lower_inferred_get(types, n, p.args[0]))
                    }
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_inferred_method_result(p.name))
                }
                Stage1XirInstr.i_as_type(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst,
                        stage1_lower_inferred_type_of_test(info, p.ty))
                }
                Stage1XirInstr.i_to_string_value(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("string"))
                }
                Stage1XirInstr.i_concat_string(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("string"))
                }
                Stage1XirInstr.i_get_global(payload: p) => {
                    let mutable res = Stage1LowerInferred.itop
                    when maps.get(info.constants, p.name) is {
                        Option.some(value: entry) => {
                            when entry.co_type is {
                                Option.some(value: t) => {
                                    if not stage1_lower_typ_is_infer(t) then {
                                        res = Stage1LowerInferred.iknown(ty: t)
                                    }
                                }
                                Option.none => { }
                            }
                        }
                        Option.none => { }
                    }
                    stage1_lower_inferred_add(next, n, p.dst, res)
                }
                Stage1XirInstr.i_box_new(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_box_get(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_channel_new(dst: d) => {
                    stage1_lower_inferred_add(next, n, d, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_channel_send(payload: _p) => { }
                Stage1XirInstr.i_channel_receive(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_get_thrown(dst: d) => {
                    stage1_lower_inferred_add(next, n, d, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_iter_new(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, Stage1LowerInferred.itop)
                }
                Stage1XirInstr.i_iter_step(payload: p) => {
                    stage1_lower_inferred_add(next, n, p.dst, stage1_lower_inferred_basic("boolean"))
                    stage1_lower_inferred_add(next, n, p.key, Stage1LowerInferred.itop)
                    stage1_lower_inferred_add(next, n, p.value, Stage1LowerInferred.itop)
                }
                _ => { }
            }
            bi += 1
        }
        let mutable same = true
        let mutable ci = 0
        while ci < n {
            if not stage1_lower_inferred_equal(next[ci], types[ci]) then {
                same = false
            }
            ci += 1
        }
        if same or iter >= 500 then {
            result = next
            keep_running = false
        } else {
            types = stage1_lower_copy_inferred(next)
            iter += 1
        }
    }
    let mutable kinds: [Stage1XirScalarKind] = []
    let mutable oi = 0
    while oi < result.length() {
        when result[oi] is {
            Stage1LowerInferred.iknown(ty: t) => {
                kinds.push(stage1_lower_scalar_kind_of_typ(t))
            }
            Stage1LowerInferred.ibottom => { kinds.push(Stage1XirScalarKind.sk_unknown) }
            Stage1LowerInferred.itop => { kinds.push(Stage1XirScalarKind.sk_unknown) }
        }
        oi += 1
    }
    return kinds
}

// ---------------------------------------------------------------- function and program lowering

function stage1_lower_drop_strings(items: [string], count: integer) -> [string] {
    let mutable out: [string] = []
    let mutable start = 0
    if count > 0 then {
        start = count
    }
    let mutable i = start
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_lower_lower_function(
    info: Stage1LowerInfo,
    self_record: Option<Stage1LowerRecordEntry>,
    capture_count: integer,
    capture_boxed: [boolean],
    fd: Stage1AstFuncDecl) -> Stage1XirFunc {
    let imports = stage1_lower_imports_for_module(info, fd.fmodule)
    let mutable nparams: [Stage1AstParam] = []
    let mutable ni = 0
    while ni < fd.fparams.length() {
        let p = fd.fparams[ni]
        let nty = stage1_lower_normalize_qualified_type(
            info, imports, fd.fmodule, fd.fpos, p.ptype)
        nparams.push(Stage1AstParam(
            pname: p.pname,
            ptype: nty,
            pdefault: p.pdefault,
            pmutable: p.pmutable,
            pself: p.pself,
            ppos: p.ppos))
        ni += 1
    }
    let mutable nret: Option<Stage1AstTyp> = Option.none
    when fd.fret is {
        Option.some(value: t) => {
            nret = Option.some(value: stage1_lower_normalize_qualified_type(
                info, imports, fd.fmodule, fd.fpos, t))
        }
        Option.none => { }
    }
    let nfd = Stage1AstFuncDecl(
        fname: fd.fname,
        ftype_params: fd.ftype_params,
        fwhere: fd.fwhere,
        fparams: nparams,
        fret: nret,
        fbody: fd.fbody,
        fmethod: fd.fmethod,
        fexport: fd.fexport,
        fnaked: fd.fnaked,
        fpos: fd.fpos,
        fmodule: fd.fmodule)
    let box_mutable_locals =
        stage1_lower_block_has_anon(nfd.fbody) or stage1_lower_block_has_concurrently(nfd.fbody)
    let mutable where_bounds: [(string, Stage1AstTyp)] = []
    let mutable wbi = 0
    while wbi < nfd.fwhere.length() {
        let wc = nfd.fwhere[wbi]
        when wc.wc_bound is {
            Stage1AstTyp.infer => { }
            _ => { where_bounds.push((wc.wc_param, wc.wc_bound)) }
        }
        wbi += 1
    }
    let mutable ctx = stage1_lower_make_ctx(
        info, nfd.fmodule, nret, box_mutable_locals, nfd.fnaked,
        nfd.fname, nfd.ftype_params, where_bounds)
    if nfd.fnaked then {
        if nfd.fbody.length() == 0 then {
            stage1_lower_fail(nfd.fpos, "a naked function needs at least one asm statement")
        }
        let mutable si = 0
        while si < nfd.fbody.length() {
            let st = nfd.fbody[si]
            let mutable is_asm = false
            when st.desc is {
                Stage1AstStmtDesc.s_expr(value: e) => {
                    when e.desc is {
                        Stage1AstExprDesc.e_inline_asm(value: ia) => {
                            is_asm = true
                            if ia.ia_outputs.length() != 0 or ia.ia_inputs.length() != 0 or ia.ia_clobbers.length() != 0 then {
                                stage1_lower_fail(st.pos,
                                    "asm in a naked function cannot have operands or clobbers")
                            }
                        }
                        _ => { }
                    }
                }
                _ => { }
            }
            if not is_asm then {
                stage1_lower_fail(st.pos,
                    "a naked function body may contain only asm statements")
            }
            si += 1
        }
    }
    let mutable param_slots: [integer] = []
    let mutable index = 0
    while index < nfd.fparams.length() {
        let p = nfd.fparams[index]
        let slot = stage1_lower_new_slot(ctx)
        let mutable pname = p.pname
        if p.pself then {
            pname = "self"
        }
        let mutable is_boxed_capture = false
        if index < capture_count and index < capture_boxed.length() then {
            if capture_boxed[index] then {
                is_boxed_capture = true
            }
        }
        if is_boxed_capture then {
            stage1_lower_declare_slot(ctx, p.ppos, pname, slot, p.pmutable, true)
        } else if p.pmutable and box_mutable_locals then {
            let box_slot = stage1_lower_new_slot(ctx)
            stage1_lower_declare_slot(ctx, p.ppos, pname, box_slot, p.pmutable, true)
            stage1_lower_emit(ctx, Stage1XirInstr.i_box_new(payload: Stage1XirBoxNew(
                dst: box_slot, init: slot)))
        } else {
            stage1_lower_declare_slot(ctx, p.ppos, pname, slot, p.pmutable, false)
            let mutable ptype = p.ptype
            if p.pself then {
                when self_record is {
                    Option.some(value: re) => {
                        ptype = Stage1AstTyp.named(name: re.re_name, args: [])
                    }
                    Option.none => { }
                }
            }
            if not stage1_lower_typ_is_infer(ptype) then {
                maps.set(ctx.slot_types, slot, ptype)
                maps.set(ctx.slot_declared, slot, ptype)
            }
        }
        param_slots.push(slot)
        index += 1
    }
    if stage1_lower_block_has_concurrently(nfd.fbody) then {
        let g = stage1_lower_new_slot(ctx)
        let mutable empty_args: [integer] = []
        stage1_lower_emit(ctx, Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(
            dst: g, name: "_runtime_task_group_new", args: empty_args)))
        ctx.task_group = Option.some(value: g)
    }
    stage1_lower_lower_block(ctx, nfd.fbody)
    stage1_lower_emit_join_tasks_raw(ctx)
    when ctx.task_group is {
        Option.some(value: _g) => { stage1_lower_emit_check_throw(ctx) }
        Option.none => { }
    }
    stage1_lower_emit(ctx, Stage1XirInstr.i_return(value: Option.none))
    when ctx.rethrow_label is {
        Option.some(value: l) => {
            stage1_lower_emit(ctx, Stage1XirInstr.i_label(label: l))
            stage1_lower_emit_join_tasks_raw(ctx)
            stage1_lower_emit(ctx, Stage1XirInstr.i_rethrow)
        }
        Option.none => { }
    }
    let xbody = ctx.code
    let mutable slot_count = ctx.nslots
    if slot_count < 1 then {
        slot_count = 1
    }
    let kinds = stage1_lower_infer_slot_kinds(info, ctx.slot_declared, slot_count, xbody)
    let mutable ret_kind = Stage1XirScalarKind.sk_unknown
    when nret is {
        Option.some(value: ty) => { ret_kind = stage1_lower_scalar_kind_of_typ(ty) }
        Option.none => { }
    }
    let mutable all_names: [string] = []
    let mutable pi = 0
    while pi < nfd.fparams.length() {
        let p = nfd.fparams[pi]
        if p.pself then {
            all_names.push("self")
        } else {
            all_names.push(p.pname)
        }
        pi += 1
    }
    let xparam_names = stage1_lower_drop_strings(all_names, capture_count)
    return Stage1XirFunc(
        xname: nfd.fname,
        xparams: param_slots,
        xnslots: slot_count,
        xbody: xbody,
        xpos: nfd.fpos,
        xslot_kinds: kinds,
        xret_kind: ret_kind,
        xcapture_count: capture_count,
        xparam_names: xparam_names,
        xnaked: nfd.fnaked)
}

function stage1_lower_lower_program(program: Stage1AstProgram) -> Stage1XirProgram {
    let mutable info = stage1_lower_collect_info(program)
    stage1_lower_infer_constant_types(info)
    let mutable fd_list: [Stage1AstFuncDecl] = []
    let mutable di = 0
    while di < program.declarations.length() {
        when program.declarations[di] is {
            Stage1AstDecl.d_function(value: fd) => { fd_list.push(fd) }
            _ => { }
        }
        di += 1
    }
    let mutable no_boxed: [boolean] = []
    let mutable method_functions: [Stage1XirFunc] = []
    di = 0
    while di < program.declarations.length() {
        when program.declarations[di] is {
            Stage1AstDecl.d_record(value: rd) => {
                let mutable re_opt: Option<Stage1LowerRecordEntry> = Option.none
                when maps.get(info.records, rd.rec_name) is {
                    Option.some(value: re) => { re_opt = Option.some(value: re) }
                    Option.none => { }
                }
                let mutable mi = 0
                while mi < rd.rec_methods.length() {
                    let m = rd.rec_methods[mi]
                    let m2 = stage1_lower_func_with_name(m, rd.rec_name + "#" + m.fname)
                    let f = stage1_lower_lower_function(info, re_opt, 0, no_boxed, m2)
                    method_functions.push(f)
                    mi += 1
                }
            }
            _ => { }
        }
        di += 1
    }
    let mutable top_functions: [Stage1XirFunc] = []
    let mutable fi = 0
    while fi < fd_list.length() {
        let f = stage1_lower_lower_function(info, Option.none, 0, no_boxed, fd_list[fi])
        top_functions.push(f)
        fi += 1
    }
    let mutable functions: [Stage1XirFunc] = []
    fi = 0
    while fi < top_functions.length() {
        functions.push(top_functions[fi])
        fi += 1
    }
    fi = 0
    while fi < method_functions.length() {
        functions.push(method_functions[fi])
        fi += 1
    }
    let mutable extra_idx = 0
    while extra_idx < info.extra_functions.length() {
        let ex = info.extra_functions[extra_idx]
        extra_idx += 1
        let f = stage1_lower_lower_function(
            info, Option.none, ex.ex_capture_count, ex.ex_capture_boxed, ex.ex_fd)
        functions.push(f)
    }
    if not maps.contains_key(info.funcs, "main") then {
        stage1_lower_fail_at(1, 1, "the program needs a `main` function")
    }
    when maps.get(info.funcs, "main") is {
        Option.some(value: main_fd) => {
            if main_fd.fparams.length() != 0 then {
                stage1_lower_fail(main_fd.fpos,
                    "`main` must not take parameters; use `argument_integer` to read command-line arguments")
            }
        }
        Option.none => { }
    }
    let (init_slots, init_body) = stage1_lower_lower_constants(info)
    let mutable globals: [string] = []
    let mutable global_kinds: [Stage1XirScalarKind] = []
    let mutable gi = 0
    while gi < info.constant_order.length() {
        let entry = info.constant_order[gi]
        globals.push(entry.co_name)
        let mutable kind = Stage1XirScalarKind.sk_unknown
        when entry.co_type is {
            Option.some(value: t) => { kind = stage1_lower_scalar_kind_of_typ(t) }
            Option.none => { }
        }
        global_kinds.push(kind)
        gi += 1
    }
    let mutable global_asm: [string] = []
    let mutable gai = 0
    while gai < program.declarations.length() {
        when program.declarations[gai] is {
            Stage1AstDecl.d_global_asm(template: template, pos: _pos) => {
                global_asm.push(template)
            }
            _ => { }
        }
        gai += 1
    }
    return Stage1XirProgram(
        functions: functions,
        globals: globals,
        global_kinds: global_kinds,
        init_slots: init_slots,
        init_body: init_body,
        records: info.records_meta,
        choices: info.choices_meta,
        global_asm: global_asm,
        main_name: "main")
}

function stage1_lower_lower_program_result(program: Stage1AstProgram) -> Result<Stage1XirProgram, Stage1LowerError> {
    try {
        let result = stage1_lower_lower_program(program)
        return Result.ok(value: result)
    } catch err: Stage1LowerError {
        return Result.error(problem: err)
    }
    return Result.error(problem: Stage1LowerError(message: "unreachable", line: 0, column: 0))
}

