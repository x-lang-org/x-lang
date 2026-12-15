// X 0.0.3 — src/cmd/vendor/github.com/google/pprof/internal/driver/config.x
module driver

import fmt
import net.url
import reflect
import slices
import strconv
import strings
import sync

// Config holds settings for a single named config.
// The JSON tag name for a field is used both for JSON encoding and as
// a named variable.
struct Config {
    export output: string `json:"-"`,
    export call_tree: boolean `json:"call_tree,omitempty"`,
    export relative_percentages: boolean `json:"relative_percentages,omitempty"`,
    export unit: string `json:"unit,omitempty"`,
    export compact_labels: boolean `json:"compact_labels,omitempty"`,
    export source_path: string `json:"-"`,
    export trim_path: string `json:"-"`,
    export intel_syntax: boolean `json:"intel_syntax,omitempty"`,
    export mean: boolean `json:"mean,omitempty"`,
    export sample_index: string `json:"-"`,
    export divide_by: float `json:"-"`,
    export normalize: boolean `json:"normalize,omitempty"`,
    export sort: string `json:"sort,omitempty"`,
    export tag_root: string `json:"tagroot,omitempty"`,
    export tag_leaf: string `json:"tagleaf,omitempty"`,
    export drop_negative: boolean `json:"drop_negative,omitempty"`,
    export node_count: integer `json:"nodecount,omitempty"`,
    export node_fraction: float `json:"nodefraction,omitempty"`,
    export edge_fraction: float `json:"edgefraction,omitempty"`,
    export trim: boolean `json:"trim,omitempty"`,
    export focus: string `json:"focus,omitempty"`,
    export ignore: string `json:"ignore,omitempty"`,
    export prune_from: string `json:"prune_from,omitempty"`,
    export hide: string `json:"hide,omitempty"`,
    export show: string `json:"show,omitempty"`,
    export show_from: string `json:"show_from,omitempty"`,
    export tag_focus: string `json:"tagfocus,omitempty"`,
    export tag_ignore: string `json:"tagignore,omitempty"`,
    export tag_show: string `json:"tagshow,omitempty"`,
    export tag_hide: string `json:"taghide,omitempty"`,
    export no_inlines: boolean `json:"noinlines,omitempty"`,
    export show_columns: boolean `json:"showcolumns,omitempty"`,
    export granularity: string `json:"granularity,omitempty"`,
}

// default_config returns the default configuration values; it is unaffected by
// flags and interactive assignments.
function default_config() -> Config {
    return Config {
        unit: "minimum",
        node_count: -1,
        node_fraction: 0.005,
        edge_fraction: 0.001,
        trim: true,
        divide_by: 1.0,
        sort: "flat",
        granularity: "",
    }
}

// currentConfig holds the current configuration values; it is affected by
// flags and interactive assignments.
let mutable current_cfg = default_config()

let mutable current_mu: sync::Mutex

function current_config() -> Config {
    current_mu.lock()
    defer current_mu.unlock()
    return current_cfg
}

function set_current_config(cfg: Config) {
    current_mu.lock()
    defer current_mu.unlock()
    current_cfg = cfg
}

// ConfigField contains metadata for a single configuration field.
struct ConfigField {
    name: string,
    urlparam: string,
    saved: boolean,
    field: reflect::StructField,
    choices: [string],
    default_value: string,
}

let mutable config_fields: [ConfigField]

// config_field_map holds an entry for every config field as well as an
// entry for every valid choice for a multi-choice field.
let mutable config_field_map: {string: ConfigField}

function init() {
    let not_saved: {string: string} = {
        "SampleIndex": "sample_index",
        "Output": "output",
        "SourcePath": "source_path",
        "TrimPath": "trim_path",
        "DivideBy": "divide_by",
    }
    let choices: {string: [string]} = { "sort": ["cum", "flat"], "granularity": ["functions", "filefunctions", "files", "lines", "addresses"] }
    let urlparam: {string: string} = {
        "drop_negative": "dropneg",
        "call_tree": "calltree",
        "relative_percentages": "rel",
        "unit": "unit",
        "compact_labels": "compact",
        "intel_syntax": "intel",
        "nodecount": "n",
        "nodefraction": "nf",
        "edgefraction": "ef",
        "trim": "trim",
        "focus": "f",
        "ignore": "i",
        "prune_from": "prunefrom",
        "hide": "h",
        "show": "s",
        "show_from": "sf",
        "tagfocus": "tf",
        "tagignore": "ti",
        "tagshow": "ts",
        "taghide": "th",
        "mean": "mean",
        "sample_index": "si",
        "normalize": "norm",
        "sort": "sort",
        "granularity": "g",
        "noinlines": "noinlines",
        "showcolumns": "showcolumns",
    }
    let mutable def = default_config()
    config_field_map = ({string: ConfigField})::new()
    let t = reflect::type_for<Config>()
    {
        let mutable i = 0
        let n = t.num_field()
        while i < n {
            let field = t.field(i)
            let js = strings::split(field.tag.get("json"), ",")
            if js.length() == 0 {
                i += 1
                continue
            }
            let mutable name = js[0]
            if name == "-" {
                name = not_saved[field.name]
                if name == "" {
                    i += 1
                    continue
                }
            }
            let mutable f = ConfigField { name: name, urlparam: urlparam[name], saved: name == js[0], field: field, choices: choices[name] }
            f.default_value = def.get(f)
            config_fields = config_fields.appending(f)
            config_field_map[f.name] = f
            for choice in f.choices {
                config_field_map[choice] = f
            }
            i += 1
        }
    }
}

// Config.field_ptr returns a pointer to the field identified by f in *cfg.
function (cfg: &Config).field_ptr(f: ConfigField) -> any {
    return reflect::value_of(cfg).elem().field_by_index(f.field.index).addr().interface()
}

// Config.get returns the value of field f in cfg.
function (mutable cfg: &Config).get(f: ConfigField) -> string {
    when cfg.field_ptr(f) is {
        &string as ptr => {
            return *ptr
        }
        &integer as ptr => {
            return fmt::sprint(*ptr)
        }
        &float as ptr => {
            return fmt::sprint(*ptr)
        }
        &boolean as ptr => {
            return fmt::sprint(*ptr)
        }
    }
    panic(fmt::sprintf("unsupported config field type %v", f.field.type))
}

// Config.set sets the value of field f in cfg to value.
function (mutable cfg: &Config).set(f: ConfigField, value: string) -> Error {
    when cfg.field_ptr(f) is {
        &string as ptr => {
            if f.choices.length() > 0 {
                if slices::contains(f.choices, value) {
                    *ptr = value
                    return nil
                }
                return fmt::errorf("invalid %q value %q", f.name, value)
            }
            *ptr = value
        }
        &integer as ptr => {
            let (v, err) = strconv::atoi(value)
            if err != nil {
                return err
            }
            *ptr = v
        }
        &float as ptr => {
            let (v, err) = strconv::parse_float(value, 64)
            if err != nil {
                return err
            }
            *ptr = v
        }
        &boolean as ptr => {
            let (v, err) = string_to_bool(value)
            if err != nil {
                return err
            }
            *ptr = v
        }
        _ => {
            panic(fmt::sprintf("unsupported config field type %v", f.field.type))
        }
    }
    return nil
}

// is_configurable returns true if name is either the name of a config field, or
// a valid value for a multi-choice config field.
function is_configurable(name: string) -> boolean {
    let (_, ok) = config_field_map[name]
    return ok
}

// is_bool_config returns true if name is either name of a boolean config field,
// or a valid value for a multi-choice config field.
function is_bool_config(name: string) -> boolean {
    let (f, mutable ok) = config_field_map[name]
    if not ok {
        return false
    }
    if name != f.name {
        return true
    }
    let mutable cfg = Config {}
    (_, ok) = try_as<&boolean>(cfg.field_ptr(f))
    return ok
}

// complete_config returns the list of configurable names starting with prefix.
function complete_config(prefix: string) -> [string] {
    let mutable result: [string] = nil
    for v in config_field_map.keys() {
        if strings::has_prefix(v, prefix) {
            result = result.appending(v)
        }
    }
    return result
}

// configure stores the name=value mapping into the current config, correctly
// handling the case when name identifies a particular choice in a field.
function configure(name: string, value: string) -> Error {
    current_mu.lock()
    defer current_mu.unlock()
    let (f, ok) = config_field_map[name]
    if not ok {
        return fmt::errorf("unknown config field %q", name)
    }
    if f.name == name {
        return current_cfg.set(f, value)
    }
    {
        let (v, err) = strconv::parse_bool(value)
        if v and err == nil {
            return current_cfg.set(f, name)
        }
    }
    return fmt::errorf("unknown config field %q", name)
}

// Config.reset_transient sets all transient fields in *cfg to their currently
// configured values.
function (mutable cfg: &Config).reset_transient() {
    let current = current_config()
    cfg.output = current.output
    cfg.source_path = current.source_path
    cfg.trim_path = current.trim_path
    cfg.divide_by = current.divide_by
    cfg.sample_index = current.sample_index
}

// Config.apply_url updates *cfg based on params.
function (mutable cfg: &Config).apply_url(params: url::Values) -> Error {
    for f in config_fields {
        let mutable value: string = ""
        if f.urlparam != "" {
            value = params.get(f.urlparam)
        }
        if value == "" {
            continue
        }
        {
            let err = cfg.set(f, value)
            if err != nil {
                return fmt::errorf("error setting config field %s: %v", f.name, err)
            }
        }
    }
    return nil
}

// Config.make_url returns a URL based on initialURL that contains the config contents
// as parameters.  The second result is true iff a parameter value was changed.
function (mutable cfg: &Config).make_url(mutable initial_url: url::URL) -> (url::URL, boolean) {
    let q = initial_url.query()
    let mutable changed = false
    for f in config_fields {
        if f.urlparam == "" or not f.saved {
            continue
        }
        let mutable v = cfg.get(f)
        if v == f.default_value {
            v = ""
        } else if f.field.type.kind() == reflect::BOOL {
            v = v[..<1]
        }
        if q.get(f.urlparam) == v {
            continue
        }
        changed = true
        if v == "" {
            q.del(f.urlparam)
        } else {
            q.set(f.urlparam, v)
        }
    }
    if changed {
        initial_url.raw_query = q.encode()
    }
    return (initial_url, changed)
}
