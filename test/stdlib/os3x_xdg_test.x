import os
import os3x
import testing

function with_env(name: string, value: string, action: function() -> unit) {
    let saved = os.environment(name)
    when os.set_environment(name, value) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    action()
    when saved is {
        Option.some(value: old_value) => {
            when os.set_environment(name, old_value) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Option.none => { os.remove_environment(name) }
    }
}

function main() {
    let saved_config = os.environment("XDG_CONFIG_DIRS")
    let saved_data = os.environment("XDG_DATA_DIRS")
    with_env("XDG_CONFIG_DIRS", "/first:/second::/third:", function () -> unit {
        let dirs = os3x.config_dirs()
        testing.equal(dirs.length(), 3)
        testing.equal(dirs[0], "/first")
        testing.equal(dirs[1], "/second")
        testing.equal(dirs[2], "/third")
        let iter = os3x.xdg_dirs_iter(dirs)
        when os3x.xdg_dirs_iter_next(iter) is {
            Option.some(value: item) => { testing.equal(item, "/first") }
            Option.none => { testing.fail("expected first config dir") }
        }
        testing.equal(os3x.xdg_dirs_iter_remaining(iter).length(), 2)
        let mutable second = ""
        when os3x.xdg_dirs_iter_next(iter) is {
            Option.some(value: item) => { second = item }
            Option.none => { testing.fail("expected second config dir") }
        }
        testing.equal(second, "/second")
        when os3x.xdg_dirs_iter_next(iter) is {
            Option.some(value: _) => { }
            Option.none => { testing.fail("expected third config dir") }
        }
        testing.is_none(os3x.xdg_dirs_iter_next(iter))
    })
    with_env("XDG_CONFIG_DIRS", "", function () -> unit {
        let dirs = os3x.config_dirs()
        testing.equal(dirs.length(), 1)
        testing.equal(dirs[0], "/etc/xdg")
    })
    os.remove_environment("XDG_CONFIG_DIRS")
    with_env("XDG_DATA_DIRS", "/opt/share:/usr/share", function () -> unit {
        let dirs = os3x.data_dirs()
        testing.equal(dirs.length(), 2)
        testing.equal(dirs[0], "/opt/share")
        testing.equal(dirs[1], "/usr/share")
    })
    os.remove_environment("XDG_DATA_DIRS")
    let defaults = os3x.data_dirs()
    testing.equal(defaults.length(), 2)
    testing.equal(defaults[0], "/usr/local/share")
    testing.equal(defaults[1], "/usr/share")
    testing.is_true(pathx_sep_string().length() > 0)
    testing.is_true(osx2_sep_placeholder().length() > 0)
    when saved_config is {
        Option.some(value: old_value) => {
            when os.set_environment("XDG_CONFIG_DIRS", old_value) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Option.none => { }
    }
    when saved_data is {
        Option.some(value: old_value) => {
            when os.set_environment("XDG_DATA_DIRS", old_value) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Option.none => { }
    }
    print("os3x xdg ok")
}
