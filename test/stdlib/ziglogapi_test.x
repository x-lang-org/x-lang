import testing
import ziglogapi
function main() {
    testing.is_true(ziglogapi.log_enabled(2, 1))
    testing.is_false(ziglogapi.log_enabled(0, 1))
    testing.equal(ziglogapi.scoped("app"), "(app): ")
    let mode = ziglogapi.default_terminal_mode()
    testing.is_true(mode == 0 or mode == 1)
    testing.is_true(ziglogapi.default_log_file_terminal() == (mode != 0))
    print("ziglogapi probe ok")
}
