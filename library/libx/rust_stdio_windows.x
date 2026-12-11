external "c" function __acrt_iob_func(index: c_int) -> *()

export function xrt_stdin() -> *() { return __acrt_iob_func(0 as c_int) }
export function xrt_stdout() -> *() { return __acrt_iob_func(1 as c_int) }
export function xrt_stderr() -> *() { return __acrt_iob_func(2 as c_int) }
