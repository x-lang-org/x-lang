external "c" variable stdin: *()
external "c" variable stdout: *()
external "c" variable stderr: *()

export function xrt_stdin() -> *() { return stdin }
export function xrt_stdout() -> *() { return stdout }
export function xrt_stderr() -> *() { return stderr }
