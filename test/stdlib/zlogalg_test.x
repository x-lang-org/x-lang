import testing
import zlogalg

function main() {
    let line = zlogalg.default_log_file_terminal("info", "app", "hello")
    testing.is_true(line.length() > 10)
    let mode = zlogalg.default_terminal_mode()
    testing.is_true(mode == "windows" or mode == "ansi")
    let sc = zlogalg.scoped("net")
    let formatted = zlogalg.scoped_log(sc, "warn", "slow")
    testing.is_true(formatted.length() > 0)
    print("zlogalg ok")
}
