external "c" variable __stdinp: *()
external "c" variable __stdoutp: *()
external "c" variable __stderrp: *()

export function xrt_stdin() -> *() { return __stdinp }
export function xrt_stdout() -> *() { return __stdoutp }
export function xrt_stderr() -> *() { return __stderrp }
