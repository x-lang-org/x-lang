// X 0.0.1 — test/fixedbugs/issue13777.dir/burnin.x
module burnin

type SendCmdFunc = (string) -> unit

function send_command(c: string) {
}

export function new_something() {
    let send_cmd = send_command
    _ = send_cmd
}
