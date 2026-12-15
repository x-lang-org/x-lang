// X 0.0.1 — src/cmd/vendor/github.com/google/pprof/internal/driver/settings.x
module driver

import encoding.json
import fmt
import net.url
import os
import path.filepath

// Settings holds pprof settings.
struct Settings {
    export configs: [NamedConfig] `json:"configs"`,
}

// NamedConfig associates a name with a config.
struct NamedConfig {
    export name: string `json:"name"`,
    export config: Config,
}

function (self_recv: &NamedConfig).apply_url(params: url::Values) -> Error {
    return self_recv.config.apply_url(params)
}

function (self_recv: &NamedConfig).field_ptr(f: ConfigField) -> any {
    return self_recv.config.field_ptr(f)
}

function (self_recv: &NamedConfig).get(f: ConfigField) -> string {
    return self_recv.config.get(f)
}

function (self_recv: &NamedConfig).make_url(initial_url: url::URL) -> (url::URL, boolean) {
    return self_recv.config.make_url(initial_url)
}

function (self_recv: &NamedConfig).reset_transient() {
    self_recv.config.reset_transient()
}

function (self_recv: &NamedConfig).set(f: ConfigField, value: string) -> Error {
    return self_recv.config.set(f, value)
}

// settings_file_name returns the name of the file where settings should be saved.
function settings_file_name() -> (string, Error) {
    let (dir, err) = os::user_config_dir()
    if err != nil {
        return ("", err)
    }
    return (filepath::join(dir, "pprof", "settings.json"), nil)
}

// read_settings reads settings from fname.
function read_settings(fname: string) -> (&Settings, Error) {
    let (data, err) = os::read_file(fname)
    if err != nil {
        if os::is_not_exist(err) {
            return (&Settings {}, nil)
        }
        return (nil, fmt::errorf("could not read settings: %w", err))
    }
    let mutable settings = &Settings {}
    {
        let err = json::unmarshal(data, settings)
        if err != nil {
            return (nil, fmt::errorf("could not parse settings: %w", err))
        }
    }
    for i in 0..<settings.configs.length() {
        settings.configs[i].config.reset_transient()
    }
    return (settings, nil)
}

// write_settings saves settings to fname.
function write_settings(fname: string, settings: &Settings) -> Error {
    let (data, err) = json::marshal_indent(settings, "", "  ")
    if err != nil {
        return fmt::errorf("could not encode settings: %w", err)
    }
    {
        let err = os::mkdir_all(filepath::dir(fname), 0o700)
        if err != nil {
            return fmt::errorf("failed to create settings directory: %w", err)
        }
    }
    {
        let err = os::write_file(fname, data, 0o644)
        if err != nil {
            return fmt::errorf("failed to write settings: %w", err)
        }
    }
    return nil
}

// ConfigMenuEntry holds information for a single config menu entry.
struct ConfigMenuEntry {
    export name: string,
    export url: string,
    export current: boolean,
    export user_config: boolean,
}

// config_menu returns a list of items to add to a menu in the web UI.
function config_menu(fname: string, u: url::URL) -> [ConfigMenuEntry] {
    let mutable configs: [NamedConfig] = [NamedConfig { name: "Default", config: default_config() }]
    {
        let (settings, err) = read_settings(fname)
        if err == nil {
            configs = configs.extend(settings.configs)
        }
    }
    let mutable result = ([ConfigMenuEntry])::with_length(configs.length())
    let mutable last_match = -1
    for (i, cfg) in configs {
        let (dst, changed) = cfg.config.make_url(u)
        if not changed {
            last_match = i
        }
        let mutable rel = &url::URL { raw_query: dst.raw_query, force_query: true }
        result[i] = ConfigMenuEntry { name: cfg.name, url: rel.string(), user_config: i != 0 }
    }
    if last_match >= 0 {
        result[last_match].current = true
    }
    return result
}

// edit_settings edits settings by applying fn to them.
function edit_settings(fname: string, fn: (&Settings) -> Error) -> Error {
    let (settings, err) = read_settings(fname)
    if err != nil {
        return err
    }
    {
        let err = fn(settings)
        if err != nil {
            return err
        }
    }
    return write_settings(fname, settings)
}

// set_config saves the config specified in request to fname.
function set_config(fname: string, mutable request: url::URL) -> Error {
    let q = request.query()
    let name = q.get("config")
    if name == "" {
        return fmt::errorf("invalid config name")
    }
    let mutable cfg = current_config()
    {
        let err = cfg.apply_url(q)
        if err != nil {
            return err
        }
    }
    return edit_settings(fname, function(mutable s: &Settings) -> Error {
        for (i, c) in s.configs {
            if c.name == name {
                s.configs[i].config = cfg
                return nil
            }
        }
        s.configs = s.configs.appending(NamedConfig { name: name, config: cfg })
        return nil
    })
}

// remove_config removes config from fname.
function remove_config(fname: string, config: string) -> Error {
    return edit_settings(fname, function(mutable s: &Settings) -> Error {
        for (i, c) in s.configs {
            if c.name == config {
                s.configs = s.configs[..<i].extend(s.configs[i + 1..])
                return nil
            }
        }
        return fmt::errorf("config %s not found", config)
    })
}
