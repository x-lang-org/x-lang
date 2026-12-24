import bufio
import bytes
import errors
import filesystem
import slog
import strings
import testing
import time

function read_all_text(path: string) -> string {
    when filesystem.read_text(path) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return ""
}

function main() {
    testing.equal(slog.level_name(SlogLevel.debug), "DEBUG")
    testing.equal(slog.level_name(SlogLevel.warn), "WARN")
    when slog.level_parse("info") is {
        Result.ok(value: level) => {
            when level is {
                SlogLevel.info => { }
                SlogLevel.debug => { testing.fail("expected info level") }
                SlogLevel.warn => { testing.fail("expected info level") }
                SlogLevel.error => { testing.fail("expected info level") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(slog.level_enabled(SlogLevel.error, SlogLevel.info))
    testing.is_false(slog.level_enabled(SlogLevel.debug, SlogLevel.info))
    testing.equal(slog.value_text(slog.value_string("hi")), "hi")
    testing.equal(slog.value_int64_value(slog.value_int64(42)), 42)
    testing.is_true(slog.value_bool_value(slog.value_bool(true)))
    testing.is_true(slog.attr_equal(slog.string("k", "v"), slog.string("k", "v")))
    testing.is_false(slog.attr_equal(slog.string("k", "v"), slog.string("k", "w")))

    let created = filesystem.temporary_file()
    let mutable path = ""
    when created is {
        Result.ok(value: file_path) => { path = file_path }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(path, read: true, write: true, truncate: true) is {
        Result.ok(value: file) => {
            let logger = slog.new_logger(file.handle, SlogLevel.info)
            let child = slog.with(logger, [slog.string("service", "demo")])
            let grouped = slog.with_group(child, "db")
            when slog.info(grouped, "connected", [slog.int("rows", 3), slog.bool("ok", true)]) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let json_handler = slog.new_json_handler(file.handle, SlogLevel.info)
            let rec = slog.new_record(SlogLevel.warn, "slow")
            slog.record_add(rec, [slog.string("op", "query"), slog.int("ms", 25)])
            testing.equal(slog.record_num_attrs(rec), 2)
            when slog.json_handler_handle(json_handler, rec) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let text = read_all_text(path)
    testing.is_true(strings.contains(text, "service=demo"))
    testing.is_true(strings.contains(text, "db.rows=3"))
    testing.is_true(strings.contains(text, "\"level\":\"WARN\""))
    testing.is_true(strings.contains(text, "\"ms\":25"))
    when filesystem.remove_file(path) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(slog.kind_name(0), "Any")
    testing.equal(slog.kind_name(5), "String")
    testing.equal(slog.kind_name(9), "LogValuer")
    let grouped_value = slog.group_value([slog.string("a", "1"), slog.int("b", 2)])
    testing.equal(slog.value_kind(grouped_value), "group")
    let base_record = slog.new_record(SlogLevel.info, "hello")
    slog.record_add(base_record, [slog.string("k", "v")])
    let cloned = slog.record_clone(base_record)
    testing.equal(slog.record_num_attrs(cloned), 1)
    testing.equal(slog.record_attrs(cloned).length(), 1)
    testing.is_true(slog.record_num_attrs(base_record) == 1)
    let discard = slog.discard_handler()
    testing.is_false(slog.discard_handler_enabled(discard, SlogLevel.error))
    when slog.discard_handler_handle(discard, base_record) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // MultiHandler writes the same record to every enabled handler.
    let multi_path = path + ".multi"
    when filesystem.open(multi_path, read: true, write: true, create: true, truncate: true) is {
        Result.ok(value: multi_file) => {
            let text_h = slog.new_text_handler(multi_file.handle, SlogLevel.info)
            let json_h = slog.new_json_handler(multi_file.handle, SlogLevel.info)
            let multi = slog.new_multi_handler([text_h], [json_h])
            testing.is_true(slog.multi_handler_enabled(multi, SlogLevel.info))
            let rec2 = slog.new_record(SlogLevel.info, "fanout")
            slog.record_add(rec2, [slog.string("x", "y")])
            when slog.multi_handler_handle(multi, rec2) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(multi_file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let multi_text = read_all_text(multi_path)
    testing.is_true(strings.contains(multi_text, "fanout"))
    testing.is_true(strings.contains(multi_text, "\"level\":\"INFO\""))
    when filesystem.remove_file(multi_path) is {
        Result.ok(value: _) => { }
        Result.error(problem: ignored) => { }
    }
    let lvl = SlogLevel.warn
    testing.equal(slog.level_name(slog.level_level(lvl)), "WARN")
    when slog.level_marshal_text(lvl) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, "WARN") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when slog.level_unmarshal_text(data) is {
                Result.ok(value: parsed) => {
                    when parsed is {
                        SlogLevel.warn => { }
                        SlogLevel.debug => { testing.fail("expected warn") }
                        SlogLevel.info => { testing.fail("expected warn") }
                        SlogLevel.error => { testing.fail("expected warn") }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when slog.level_marshal_json(SlogLevel.error) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, "\"ERROR\"") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when slog.level_unmarshal_json(data) is {
                Result.ok(value: parsed) => {
                    when parsed is {
                        SlogLevel.error => { }
                        SlogLevel.debug => { testing.fail("expected error") }
                        SlogLevel.info => { testing.fail("expected error") }
                        SlogLevel.warn => { testing.fail("expected error") }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable lv = slog.new_level_var(SlogLevel.info)
    testing.is_true(errors.is_ok(slog.level_var_unmarshal_text(lv, bytes.from_string("DEBUG"))))
    testing.equal(slog.level_var_string(lv), "DEBUG")
    let mutable logger = slog.new_logger(1, SlogLevel.debug)
    let handler = slog.logger_handler(logger)
    testing.equal(slog.level_name(handler.level), "DEBUG")
    let mutable source_rec = slog.new_record(SlogLevel.info, "msg")
    source_rec = slog.record_with_source(source_rec, SlogSource(file: "a.x", function_name: "main", line: 3))
    when slog.record_source(source_rec) is {
        Option.some(value: source) => { testing.equal(source.file, "a.x") }
        Option.none => { testing.fail("expected source") }
    }
    let resolver = function () -> SlogValue { return slog.value_string("resolved") }
    let valuer = slog.logvaluer_new(resolver)
    testing.equal(slog.value_text(slog.logvaluer_log_value(valuer)), "resolved")
    let wrapped = slog.value_log_valuers(resolver)
    when slog.value_log_valuer(wrapped) is {
        Option.some(value: found) => { testing.equal(slog.value_text(slog.logvaluer_log_value(found)), "resolved") }
        Option.none => { testing.fail("expected log valuer") }
    }
    testing.equal(slog.value_text(slog.value_resolve(wrapped)), "resolved")
    testing.equal(slog.value_text(slog.value_resolve(slog.value_string("plain"))), "plain")
    let options = SlogHandlerOptions(add_source: false, level: SlogLevel.info, replace_attr: Option.none)
    testing.equal(slog.level_name(options.level), "INFO")
    let custom = slog.new_logger(1, SlogLevel.warn)
    slog.set_default(custom)
    let current = slog.default_logger()
    testing.equal(slog.level_name(current.min_level), "WARN")
    let previous_level = slog.set_log_logger_level(SlogLevel.error)
    when previous_level is {
        SlogLevel.info => { }
        SlogLevel.debug => { testing.fail("expected info previous level") }
        SlogLevel.warn => { testing.fail("expected info previous level") }
        SlogLevel.error => { testing.fail("expected info previous level") }
    }
    let with_attrs = slog.with_default([])
    testing.equal(slog.level_name(with_attrs.min_level), "WARN")
    let bridged = slog.new_log_logger(slog.logger_handler(custom), SlogLevel.error)
    testing.equal(slog.level_name(bridged.min_level), "ERROR")
    let default_lvl = SlogLevel.info
    testing.equal(slog.level_name(slog.level_level(default_lvl)), "INFO")
    let mutable level_var = slog.new_level_var(SlogLevel.debug)
    testing.equal(slog.level_name(slog.level_var_level(level_var)), "DEBUG")
    print("slog ok")
}
