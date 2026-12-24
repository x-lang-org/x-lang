// X standard library: structured logging with typed attributes (module slog)
//
// A structured logger attaches key/value attributes to each message and
// forwards formatted logfmt or JSON records to an output handle.  Plain
// loggers wrap the logging module; TextHandler and JSONHandler render SlogRecord
// values directly so callers can plug in custom handlers.

module slog

import bytes
import context
import errors
import io
import logging
import strings
import time

choice SlogLevel {
    debug,
    info,
    warn,
    error,
}

constant SLOG_LEVEL_DEBUG = -4
constant SLOG_LEVEL_INFO = 0
constant SLOG_LEVEL_WARN = 4
constant SLOG_LEVEL_ERROR = 8
constant SLOG_LEVEL_KEY = "level"
constant SLOG_MESSAGE_KEY = "msg"
constant SLOG_TIME_KEY = "time"
constant SLOG_SOURCE_KEY = "source"

record SlogValue {
    kind: string,
    text: string,
    integer_value: integer,
    float_value: float,
    boolean_value: boolean,
    valuer: Option<function() -> SlogValue>,
}

record SlogAttr {
    key: string,
    value: SlogValue,
}

record SlogRecord {
    level: SlogLevel,
    message: string,
    attrs: [SlogAttr],
    pc: integer,
    timestamp: Option<DateTime>,
    source: Option<SlogSource>,
}

record SlogLogger {
    writer: integer,
    min_level: SlogLevel,
    attrs: [SlogAttr],
    group_prefix: string,
}

record SlogLevelVar {
    level: SlogLevel,
}

record SlogTextHandler {
    writer: integer,
    level: SlogLevel,
    attrs: [SlogAttr],
    group_prefix: string,
}

record SlogJSONHandler {
    writer: integer,
    level: SlogLevel,
    attrs: [SlogAttr],
    group_prefix: string,
}

record SlogSource {
    file: string,
    function_name: string,
    line: integer,
}

record SlogHandlerOptions {
    add_source: boolean,
    level: SlogLevel,
    replace_attr: Option<function([string], SlogAttr) -> Option<SlogAttr>>,
}

record SlogDiscardHandler {
    discarded: integer,
}

record SlogMultiHandler {
    text_handlers: [SlogTextHandler],
    json_handlers: [SlogJSONHandler],
}

function slog_level_rank(level: SlogLevel) -> integer {
    when level is {
        SlogLevel.debug => { return SLOG_LEVEL_DEBUG }
        SlogLevel.info => { return SLOG_LEVEL_INFO }
        SlogLevel.warn => { return SLOG_LEVEL_WARN }
        SlogLevel.error => { return SLOG_LEVEL_ERROR }
    }
}

function slog_level_name(level: SlogLevel) -> string {
    when level is {
        SlogLevel.debug => { return "DEBUG" }
        SlogLevel.info => { return "INFO" }
        SlogLevel.warn => { return "WARN" }
        SlogLevel.error => { return "ERROR" }
    }
}

function slog_level_parse(text: string) -> Result<SlogLevel, Error> {
    let upper = strings.to_upper(text)
    if upper == "DEBUG" then { return Result.ok(value: SlogLevel.debug) }
    if upper == "INFO" then { return Result.ok(value: SlogLevel.info) }
    if upper == "WARN" or upper == "WARNING" then { return Result.ok(value: SlogLevel.warn) }
    if upper == "ERROR" then { return Result.ok(value: SlogLevel.error) }
    return Result.error(problem: errors.new(
        kind: ErrorKind.invalid_input,
        message: "slog: unknown level " + text))
}

function slog_level_enabled(level: SlogLevel, min_level: SlogLevel) -> boolean {
    return slog_level_rank(level) >= slog_level_rank(min_level)
}

function slog_to_logging_level(level: SlogLevel) -> LogLevel {
    when level is {
        SlogLevel.debug => { return LogLevel.debug }
        SlogLevel.info => { return LogLevel.info }
        SlogLevel.warn => { return LogLevel.warning }
        SlogLevel.error => { return LogLevel.error }
    }
}

function slog_value_string(value: string) -> SlogValue {
    return SlogValue(kind: "string", text: value, integer_value: 0, float_value: 0.0, boolean_value: false, valuer: Option.none)
}

function slog_value_int64(value: integer) -> SlogValue {
    return SlogValue(kind: "int64", text: string(value), integer_value: value, float_value: 0.0, boolean_value: false, valuer: Option.none)
}

function slog_value_uint64(value: integer) -> SlogValue {
    return SlogValue(kind: "uint64", text: string(value), integer_value: value, float_value: 0.0, boolean_value: false, valuer: Option.none)
}

function slog_value_float64(value: float) -> SlogValue {
    return SlogValue(kind: "float64", text: string(value), integer_value: 0, float_value: value, boolean_value: false, valuer: Option.none)
}

function slog_value_bool(value: boolean) -> SlogValue {
    let mutable rendered = "false"
    if value then { rendered = "true" }
    return SlogValue(kind: "bool", text: rendered, integer_value: 0, float_value: 0.0, boolean_value: value, valuer: Option.none)
}

function slog_value_duration(value: Duration) -> SlogValue {
    return SlogValue(kind: "duration", text: time.duration_string(value), integer_value: 0, float_value: 0.0, boolean_value: false, valuer: Option.none)
}

function slog_value_time(value: DateTime) -> SlogValue {
    return SlogValue(kind: "time", text: time.to_iso8601(value), integer_value: 0, float_value: 0.0, boolean_value: false, valuer: Option.none)
}

function slog_value_any(value: string) -> SlogValue {
    return SlogValue(kind: "any", text: value, integer_value: 0, float_value: 0.0, boolean_value: false, valuer: Option.none)
}

function slog_value_text(value: SlogValue) -> string {
    return value.text
}

function slog_value_int64_value(value: SlogValue) -> integer {
    return value.integer_value
}

function slog_value_float64_value(value: SlogValue) -> float {
    return value.float_value
}

function slog_value_bool_value(value: SlogValue) -> boolean {
    return value.boolean_value
}

function slog_value_kind(value: SlogValue) -> string {
    return value.kind
}

function slog_value_equal(a: SlogValue, b: SlogValue) -> boolean {
    return a.kind == b.kind and a.text == b.text
}

function slog_attr(key: string, value: SlogValue) -> SlogAttr {
    return SlogAttr(key: key, value: value)
}

function slog_string(key: string, value: string) -> SlogAttr {
    return SlogAttr(key: key, value: slog_value_string(value))
}

function slog_int(key: string, value: integer) -> SlogAttr {
    return SlogAttr(key: key, value: slog_value_int64(value))
}

function slog_int64(key: string, value: integer) -> SlogAttr {
    return SlogAttr(key: key, value: slog_value_int64(value))
}

function slog_uint64(key: string, value: integer) -> SlogAttr {
    return SlogAttr(key: key, value: slog_value_uint64(value))
}

function slog_float64(key: string, value: float) -> SlogAttr {
    return SlogAttr(key: key, value: slog_value_float64(value))
}

function slog_bool(key: string, value: boolean) -> SlogAttr {
    return SlogAttr(key: key, value: slog_value_bool(value))
}

function slog_duration(key: string, value: Duration) -> SlogAttr {
    return SlogAttr(key: key, value: slog_value_duration(value))
}

function slog_time(key: string, value: DateTime) -> SlogAttr {
    return SlogAttr(key: key, value: slog_value_time(value))
}

function slog_any(key: string, value: string) -> SlogAttr {
    return SlogAttr(key: key, value: slog_value_any(value))
}

function slog_attr_string(attr: SlogAttr) -> string {
    return attr.key + "=" + attr.value.text
}

function slog_attr_equal(a: SlogAttr, b: SlogAttr) -> boolean {
    return a.key == b.key and slog_value_equal(a.value, b.value)
}

function slog_group(key: string, attrs: [SlogAttr]) -> SlogAttr {
    let mutable rendered = ""
    let mutable index = 0
    while index < attrs.length() {
        if index > 0 then { rendered = rendered + " " }
        rendered = rendered + slog_attr_string(attrs[index])
        index += 1
    }
    return SlogAttr(
        key: key,
        value: SlogValue(kind: "group", text: rendered, integer_value: 0, float_value: 0.0, boolean_value: false, valuer: Option.none))
}

function slog_new_logger(writer: integer, min_level: SlogLevel = SlogLevel.info) -> SlogLogger {
    let mutable attrs: [SlogAttr] = []
    return SlogLogger(writer: writer, min_level: min_level, attrs: attrs, group_prefix: "")
}

function slog_default_logger() -> SlogLogger {
    if SLOG_DEFAULT_STATE.configured then {
        return SLOG_DEFAULT_STATE.logger
    }
    return slog_new_logger(io.stderr(), SlogLevel.info)
}

function slog_enabled(logger: SlogLogger, level: SlogLevel) -> boolean {
    return slog_level_enabled(level, logger.min_level)
}

function slog_with(logger: SlogLogger, attrs: [SlogAttr]) -> SlogLogger {
    let mutable combined: [SlogAttr] = []
    let mutable index = 0
    while index < logger.attrs.length() {
        combined.push(logger.attrs[index])
        index += 1
    }
    index = 0
    while index < attrs.length() {
        combined.push(attrs[index])
        index += 1
    }
    return SlogLogger(
        writer: logger.writer,
        min_level: logger.min_level,
        attrs: combined,
        group_prefix: logger.group_prefix)
}

function slog_with_group(logger: SlogLogger, name: string) -> SlogLogger {
    if name.length() == 0 then {
        return logger
    }
    let mutable prefix = name
    if logger.group_prefix.length() > 0 then {
        prefix = logger.group_prefix + "." + name
    }
    return SlogLogger(
        writer: logger.writer,
        min_level: logger.min_level,
        attrs: logger.attrs,
        group_prefix: prefix)
}

function slog_log(logger: SlogLogger, level: SlogLevel, message: string, attrs: [SlogAttr] = []) -> Result<unit, Error> {
    if not slog_enabled(logger, level) then {
        return Result.ok(value: ())
    }
    let mutable fields: [LogField] = []
    let mutable index = 0
    while index < logger.attrs.length() {
        fields.push(LogField(name: logger.attrs[index].key, value: logger.attrs[index].value.text))
        index += 1
    }
    index = 0
    while index < attrs.length() {
        let attr = attrs[index]
        let mutable key = attr.key
        if logger.group_prefix.length() > 0 then {
            key = logger.group_prefix + "." + key
        }
        fields.push(LogField(name: key, value: attr.value.text))
        index += 1
    }
    let target = logging.new_logger(writer: logger.writer, level: slog_to_logging_level(level))
    return logging.log(target, slog_to_logging_level(level), message, fields)
}

function slog_debug(logger: SlogLogger, message: string, attrs: [SlogAttr] = []) -> Result<unit, Error> {
    return slog_log(logger, SlogLevel.debug, message, attrs)
}

function slog_info(logger: SlogLogger, message: string, attrs: [SlogAttr] = []) -> Result<unit, Error> {
    return slog_log(logger, SlogLevel.info, message, attrs)
}

function slog_warn(logger: SlogLogger, message: string, attrs: [SlogAttr] = []) -> Result<unit, Error> {
    return slog_log(logger, SlogLevel.warn, message, attrs)
}

function slog_error(logger: SlogLogger, message: string, attrs: [SlogAttr] = []) -> Result<unit, Error> {
    return slog_log(logger, SlogLevel.error, message, attrs)
}

function slog_new_record(level: SlogLevel, message: string) -> SlogRecord {
    let mutable attrs: [SlogAttr] = []
    return SlogRecord(level: level, message: message, attrs: attrs, pc: 0, timestamp: Option.none, source: Option.none)
}

function slog_record_add(mutable rec: SlogRecord, attrs: [SlogAttr]) {
    let mutable index = 0
    while index < attrs.length() {
        rec.attrs.push(attrs[index])
        index += 1
    }
}

function slog_record_num_attrs(rec: SlogRecord) -> integer {
    return rec.attrs.length()
}

function slog_new_level_var(level: SlogLevel = SlogLevel.info) -> SlogLevelVar {
    return SlogLevelVar(level: level)
}

function slog_level_var_set(mutable variable: SlogLevelVar, level: SlogLevel) {
    variable.level = level
}

function slog_level_var_level(variable: SlogLevelVar) -> SlogLevel {
    return variable.level
}

function slog_level_var_string(variable: SlogLevelVar) -> string {
    return slog_level_name(variable.level)
}

function slog_new_text_handler(writer: integer, level: SlogLevel = SlogLevel.info) -> SlogTextHandler {
    let mutable attrs: [SlogAttr] = []
    return SlogTextHandler(writer: writer, level: level, attrs: attrs, group_prefix: "")
}

function slog_new_json_handler(writer: integer, level: SlogLevel = SlogLevel.info) -> SlogJSONHandler {
    let mutable attrs: [SlogAttr] = []
    return SlogJSONHandler(writer: writer, level: level, attrs: attrs, group_prefix: "")
}

function slog_text_handler_enabled(handler: SlogTextHandler, level: SlogLevel) -> boolean {
    return slog_level_enabled(level, handler.level)
}

function slog_json_handler_enabled(handler: SlogJSONHandler, level: SlogLevel) -> boolean {
    return slog_level_enabled(level, handler.level)
}

function slog_prefixed_attr(attr: SlogAttr, prefix: string) -> SlogAttr {
    if prefix.length() == 0 then {
        return attr
    }
    return SlogAttr(key: prefix + "." + attr.key, value: attr.value)
}

function slog_apply_attr_context(rec: SlogRecord, extra: [SlogAttr], prefix: string) -> SlogRecord {
    let mutable combined: [SlogAttr] = []
    let mutable index = 0
    while index < extra.length() {
        combined.push(slog_prefixed_attr(extra[index], prefix))
        index += 1
    }
    index = 0
    while index < rec.attrs.length() {
        combined.push(slog_prefixed_attr(rec.attrs[index], prefix))
        index += 1
    }
    return SlogRecord(level: rec.level, message: rec.message, attrs: combined, pc: rec.pc, timestamp: rec.timestamp, source: rec.source)
}

function slog_text_handler_handle(handler: SlogTextHandler, rec: SlogRecord) -> Result<unit, Error> {
    let full = slog_apply_attr_context(rec, handler.attrs, handler.group_prefix)
    let mutable line = "level=" + slog_level_name(full.level) + " msg=" + full.message
    let mutable index = 0
    while index < full.attrs.length() {
        let rendered = slog_attr_string(full.attrs[index])
        line = line + " " + rendered
        index += 1
    }
    line = line + "\n"
    return io.write_all(handler.writer, bytes.from_string(line))
}

function slog_json_escape(text: string) -> string {
    let mutable out = new_string_builder()
    let digits = "0123456789abcdef"
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        let code = ch as integer
        if ch == '\\' then {
            out.append("\\\\")
        } else if ch == '"' then {
            out.append("\\\"")
        } else if ch == '\n' then {
            out.append("\\n")
        } else if ch == '\r' then {
            out.append("\\r")
        } else if ch == '\t' then {
            out.append("\\t")
        } else if code == 8 then {
            out.append("\\b")
        } else if code == 12 then {
            out.append("\\f")
        } else if code < 32 then {
            out.append("\\u00")
            let high = (code / 16) & 15
            let low = code & 15
            out.append_char(digits[high])
            out.append_char(digits[low])
        } else if code == 127 then {
            out.append("\\u007f")
        } else {
            out.append_char(ch)
        }
        index += 1
    }
    return out.to_string()
}

function slog_record_json(rec: SlogRecord) -> string {
    let mutable out = "{{\"level\":\"" + slog_level_name(rec.level) + "\",\"msg\":\"" + slog_json_escape(rec.message) + "\""
    let mutable index = 0
    while index < rec.attrs.length() {
        let attr = rec.attrs[index]
        out = out + ",\"" + slog_json_escape(attr.key) + "\":"
        if attr.value.kind == "int64" or attr.value.kind == "uint64" or attr.value.kind == "float64" or attr.value.kind == "bool" then {
            out = out + attr.value.text
        } else {
            out = out + "\"" + slog_json_escape(attr.value.text) + "\""
        }
        index += 1
    }
    return out + "}}"
}

function slog_json_handler_handle(handler: SlogJSONHandler, rec: SlogRecord) -> Result<unit, Error> {
    let full = slog_apply_attr_context(rec, handler.attrs, handler.group_prefix)
    let line = slog_record_json(full) + "\n"
    return io.write_all(handler.writer, bytes.from_string(line))
}

constant SLOG_KINDANY = 0
constant SLOG_KINDBOOL = 1
constant SLOG_KINDDURATION = 2
constant SLOG_KINDFLOAT64 = 3
constant SLOG_KINDINT64 = 4
constant SLOG_KINDSTRING = 5
constant SLOG_KINDTIME = 6
constant SLOG_KINDUINT64 = 7
constant SLOG_KINDGROUP = 8
constant SLOG_KINDLOGVALUER = 9

function slog_kind_name(kind: integer) -> string {
    if kind == 0 then { return "Any" }
    if kind == 1 then { return "Bool" }
    if kind == 2 then { return "Duration" }
    if kind == 3 then { return "Float64" }
    if kind == 4 then { return "Int64" }
    if kind == 5 then { return "String" }
    if kind == 6 then { return "Time" }
    if kind == 7 then { return "Uint64" }
    if kind == 8 then { return "Group" }
    if kind == 9 then { return "LogValuer" }
    return "Kind(" + string(kind) + ")"
}

function slog_group_value(attrs: [SlogAttr]) -> SlogValue {
    let mutable rendered = ""
    let mutable index = 0
    while index < attrs.length() {
        if index > 0 then { rendered = rendered + " " }
        rendered = rendered + slog_attr_string(attrs[index])
        index += 1
    }
    return SlogValue(kind: "group", text: rendered, integer_value: 0, float_value: 0.0, boolean_value: false, valuer: Option.none)
}

function slog_record_clone(rec: SlogRecord) -> SlogRecord {
    let mutable copied: [SlogAttr] = []
    let mutable index = 0
    while index < rec.attrs.length() {
        copied.push(rec.attrs[index])
        index += 1
    }
    return SlogRecord(level: rec.level, message: rec.message, attrs: copied, pc: rec.pc, timestamp: rec.timestamp, source: rec.source)
}

function slog_record_attrs(rec: SlogRecord) -> [SlogAttr] {
    let mutable copied: [SlogAttr] = []
    let mutable index = 0
    while index < rec.attrs.length() {
        copied.push(rec.attrs[index])
        index += 1
    }
    return copied
}

function slog_text_handler_with_attrs(handler: SlogTextHandler, attrs: [SlogAttr]) -> SlogTextHandler {
    let mutable combined: [SlogAttr] = []
    let mutable index = 0
    while index < handler.attrs.length() {
        combined.push(handler.attrs[index])
        index += 1
    }
    index = 0
    while index < attrs.length() {
        combined.push(attrs[index])
        index += 1
    }
    return SlogTextHandler(writer: handler.writer, level: handler.level, attrs: combined, group_prefix: handler.group_prefix)
}

function slog_text_handler_with_group(handler: SlogTextHandler, name: string) -> SlogTextHandler {
    if name.length() == 0 then {
        return handler
    }
    let mutable prefix = name
    if handler.group_prefix.length() > 0 then {
        prefix = handler.group_prefix + "." + name
    }
    return SlogTextHandler(writer: handler.writer, level: handler.level, attrs: handler.attrs, group_prefix: prefix)
}

function slog_json_handler_with_attrs(handler: SlogJSONHandler, attrs: [SlogAttr]) -> SlogJSONHandler {
    let mutable combined: [SlogAttr] = []
    let mutable index = 0
    while index < handler.attrs.length() {
        combined.push(handler.attrs[index])
        index += 1
    }
    index = 0
    while index < attrs.length() {
        combined.push(attrs[index])
        index += 1
    }
    return SlogJSONHandler(writer: handler.writer, level: handler.level, attrs: combined, group_prefix: handler.group_prefix)
}

function slog_json_handler_with_group(handler: SlogJSONHandler, name: string) -> SlogJSONHandler {
    if name.length() == 0 then {
        return handler
    }
    let mutable prefix = name
    if handler.group_prefix.length() > 0 then {
        prefix = handler.group_prefix + "." + name
    }
    return SlogJSONHandler(writer: handler.writer, level: handler.level, attrs: handler.attrs, group_prefix: prefix)
}

function slog_discard_handler() -> SlogDiscardHandler {
    return SlogDiscardHandler(discarded: 0)
}

function slog_discard_handler_enabled(handler: SlogDiscardHandler, level: SlogLevel) -> boolean {
    return false
}

function slog_discard_handler_handle(handler: SlogDiscardHandler, rec: SlogRecord) -> Result<unit, Error> {
    return Result.ok(value: ())
}

function slog_new_multi_handler(text_handlers: [SlogTextHandler], json_handlers: [SlogJSONHandler]) -> SlogMultiHandler {
    let mutable texts: [SlogTextHandler] = []
    let mutable jsons: [SlogJSONHandler] = []
    let mutable index = 0
    while index < text_handlers.length() {
        texts.push(text_handlers[index])
        index += 1
    }
    index = 0
    while index < json_handlers.length() {
        jsons.push(json_handlers[index])
        index += 1
    }
    return SlogMultiHandler(text_handlers: texts, json_handlers: jsons)
}

function slog_multi_handler_enabled(handler: SlogMultiHandler, level: SlogLevel) -> boolean {
    let mutable index = 0
    while index < handler.text_handlers.length() {
        if slog_text_handler_enabled(handler.text_handlers[index], level) then {
            return true
        }
        index += 1
    }
    index = 0
    while index < handler.json_handlers.length() {
        if slog_json_handler_enabled(handler.json_handlers[index], level) then {
            return true
        }
        index += 1
    }
    return false
}

function slog_multi_handler_handle(handler: SlogMultiHandler, rec: SlogRecord) -> Result<unit, Error> {
    let mutable index = 0
    while index < handler.text_handlers.length() {
        let current = handler.text_handlers[index]
        if slog_text_handler_enabled(current, rec.level) then {
            let handled = slog_text_handler_handle(current, rec)
            when handled is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        }
        index += 1
    }
    index = 0
    while index < handler.json_handlers.length() {
        let current = handler.json_handlers[index]
        if slog_json_handler_enabled(current, rec.level) then {
            let handled = slog_json_handler_handle(current, rec)
            when handled is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        }
        index += 1
    }
    return Result.ok(value: ())
}

function slog_multi_handler_with_attrs(handler: SlogMultiHandler, attrs: [SlogAttr]) -> SlogMultiHandler {
    let mutable texts: [SlogTextHandler] = []
    let mutable jsons: [SlogJSONHandler] = []
    let mutable index = 0
    while index < handler.text_handlers.length() {
        texts.push(slog_text_handler_with_attrs(handler.text_handlers[index], attrs))
        index += 1
    }
    index = 0
    while index < handler.json_handlers.length() {
        jsons.push(slog_json_handler_with_attrs(handler.json_handlers[index], attrs))
        index += 1
    }
    return SlogMultiHandler(text_handlers: texts, json_handlers: jsons)
}

function slog_multi_handler_with_group(handler: SlogMultiHandler, name: string) -> SlogMultiHandler {
    let mutable texts: [SlogTextHandler] = []
    let mutable jsons: [SlogJSONHandler] = []
    let mutable index = 0
    while index < handler.text_handlers.length() {
        texts.push(slog_text_handler_with_group(handler.text_handlers[index], name))
        index += 1
    }
    index = 0
    while index < handler.json_handlers.length() {
        jsons.push(slog_json_handler_with_group(handler.json_handlers[index], name))
        index += 1
    }
    return SlogMultiHandler(text_handlers: texts, json_handlers: jsons)
}

function slog_level_level(level: SlogLevel) -> SlogLevel {
    return level
}

function slog_level_append_text(level: SlogLevel, data: Bytes) -> Result<Bytes, Error> {
    bytes.append_string(data, slog_level_name(level))
    return Result.ok(value: data)
}

function slog_level_marshal_text(level: SlogLevel) -> Result<Bytes, Error> {
    let out = bytes.new()
    bytes.append_string(out, slog_level_name(level))
    return Result.ok(value: out)
}

function slog_level_unmarshal_text(data: Bytes) -> Result<SlogLevel, Error> {
    let converted = bytes.to_string(data)
    when converted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => { return slog_level_parse(text) }
    }
}

function slog_level_from_rank(rank: integer) -> Result<SlogLevel, Error> {
    if rank == SLOG_LEVEL_DEBUG then { return Result.ok(value: SlogLevel.debug) }
    if rank == SLOG_LEVEL_INFO then { return Result.ok(value: SlogLevel.info) }
    if rank == SLOG_LEVEL_WARN then { return Result.ok(value: SlogLevel.warn) }
    if rank == SLOG_LEVEL_ERROR then { return Result.ok(value: SlogLevel.error) }
    return Result.error(problem: errors.new(
        kind: ErrorKind.out_of_range,
        message: "slog: unsupported level offset"))
}

function slog_level_marshal_json(level: SlogLevel) -> Result<Bytes, Error> {
    let out = bytes.new()
    bytes.append_string(out, "\"" + slog_level_name(level) + "\"")
    return Result.ok(value: out)
}

function slog_level_unmarshal_json(data: Bytes) -> Result<SlogLevel, Error> {
    let converted = bytes.to_string(data)
    when converted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => {
            let mutable trimmed = strings.trim(text)
            if trimmed.length() >= 2 and strings.starts_with(trimmed, "\"") and strings.ends_with(trimmed, "\"") then {
                trimmed = strings.trim_suffix(strings.trim_prefix(trimmed, "\""), "\"")
                return slog_level_parse(trimmed)
            }
            if trimmed == "-4" then { return Result.ok(value: SlogLevel.debug) }
            if trimmed == "0" then { return Result.ok(value: SlogLevel.info) }
            if trimmed == "4" then { return Result.ok(value: SlogLevel.warn) }
            if trimmed == "8" then { return Result.ok(value: SlogLevel.error) }
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "slog: invalid level JSON"))
        }
    }
}

function slog_level_var_append_text(variable: SlogLevelVar, data: Bytes) -> Result<Bytes, Error> {
    return slog_level_append_text(variable.level, data)
}

function slog_level_var_marshal_text(variable: SlogLevelVar) -> Result<Bytes, Error> {
    return slog_level_marshal_text(variable.level)
}

function slog_level_var_unmarshal_text(mutable variable: SlogLevelVar, data: Bytes) -> Result<unit, Error> {
    let parsed = slog_level_unmarshal_text(data)
    when parsed is {
        Result.ok(value: level) => {
            variable.level = level
            return Result.ok(value: ())
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function slog_logger_debug_context(logger: SlogLogger, ctx: Context, message: string, attrs: [SlogAttr] = []) -> Result<unit, Error> {
    return slog_debug(logger, message, attrs)
}

function slog_logger_info_context(logger: SlogLogger, ctx: Context, message: string, attrs: [SlogAttr] = []) -> Result<unit, Error> {
    return slog_info(logger, message, attrs)
}

function slog_logger_warn_context(logger: SlogLogger, ctx: Context, message: string, attrs: [SlogAttr] = []) -> Result<unit, Error> {
    return slog_warn(logger, message, attrs)
}

function slog_logger_error_context(logger: SlogLogger, ctx: Context, message: string, attrs: [SlogAttr] = []) -> Result<unit, Error> {
    return slog_error(logger, message, attrs)
}

function slog_logger_handler(logger: SlogLogger) -> SlogTextHandler {
    return SlogTextHandler(
        writer: logger.writer,
        level: logger.min_level,
        attrs: logger.attrs,
        group_prefix: logger.group_prefix)
}

function slog_record_source(rec: SlogRecord) -> Option<SlogSource> {
    return rec.source
}

function slog_record_with_source(rec: SlogRecord, source: SlogSource) -> SlogRecord {
    return SlogRecord(
        level: rec.level,
        message: rec.message,
        attrs: rec.attrs,
        pc: rec.pc,
        timestamp: rec.timestamp,
        source: Option.some(value: source))
}

record SlogLogValuer {
    resolve: function() -> SlogValue,
}

function slog_logvaluer_new(resolve: function() -> SlogValue) -> SlogLogValuer {
    return SlogLogValuer(resolve: resolve)
}

function slog_logvaluer_log_value(valuers: SlogLogValuer) -> SlogValue {
    let resolve = valuers.resolve
    return resolve()
}

function slog_value_log_valuers(resolve: function() -> SlogValue) -> SlogValue {
    return SlogValue(
        kind: "logvaluer",
        text: "",
        integer_value: 0,
        float_value: 0.0,
        boolean_value: false,
        valuer: Option.some(value: resolve))
}

function slog_value_log_valuer(value: SlogValue) -> Option<SlogLogValuer> {
    when value.valuer is {
        Option.some(value: resolve) => {
            return Option.some(value: SlogLogValuer(resolve: resolve))
        }
        Option.none => {
            return Option.none
        }
    }
}

function slog_value_resolve(value: SlogValue) -> SlogValue {
    let mutable current = value
    let mutable depth = 0
    while depth < 10 {
        when current.valuer is {
            Option.some(value: resolve) => {
                let resolver = resolve
                current = resolver()
                depth += 1
            }
            Option.none => {
                return current
            }
        }
    }
    return current
}

record SlogDefaultState {
    logger: SlogLogger,
    configured: boolean,
    log_logger_level: SlogLevel,
}

constant SLOG_DEFAULT_STATE = SlogDefaultState(
    logger: SlogLogger(writer: 2, min_level: SlogLevel.info, attrs: [], group_prefix: ""),
    configured: false,
    log_logger_level: SlogLevel.info)

function slog_state_set_logger(mutable state: SlogDefaultState, logger: SlogLogger) {
    state.logger = logger
    state.configured = true
}

function slog_state_set_log_level(mutable state: SlogDefaultState, level: SlogLevel) {
    state.log_logger_level = level
}

function slog_set_default(logger: SlogLogger) {
    slog_state_set_logger(SLOG_DEFAULT_STATE, logger)
}

function slog_log_default(ctx: Context, level: SlogLevel, message: string, attrs: [SlogAttr] = []) -> Result<unit, Error> {
    return slog_log(slog_default_logger(), level, message, attrs)
}

function slog_log_attrs_default(ctx: Context, level: SlogLevel, message: string, attrs: [SlogAttr] = []) -> Result<unit, Error> {
    return slog_log(slog_default_logger(), level, message, attrs)
}

function slog_with_default(attrs: [SlogAttr]) -> SlogLogger {
    return slog_with(slog_default_logger(), attrs)
}

function slog_set_log_logger_level(level: SlogLevel) -> SlogLevel {
    let previous = SLOG_DEFAULT_STATE.log_logger_level
    slog_state_set_log_level(SLOG_DEFAULT_STATE, level)
    return previous
}

function slog_new_log_logger(handler: SlogTextHandler, level: SlogLevel) -> SlogLogger {
    return SlogLogger(
        writer: handler.writer,
        min_level: level,
        attrs: handler.attrs,
        group_prefix: handler.group_prefix)
}

function slog_attr_key(attr: SlogAttr) -> string {
    return attr.key
}

function slog_attr_value(attr: SlogAttr) -> SlogValue {
    return attr.value
}

function slog_value_uint64_value(value: SlogValue) -> integer {
    return value.integer_value
}

function slog_record_timestamp(rec: SlogRecord) -> Option<DateTime> {
    return rec.timestamp
}

function slog_record_with_timestamp(rec: SlogRecord, timestamp: DateTime) -> SlogRecord {
    return SlogRecord(
        level: rec.level,
        message: rec.message,
        attrs: rec.attrs,
        pc: rec.pc,
        timestamp: Option.some(value: timestamp),
        source: rec.source)
}

function slog_record_pc(rec: SlogRecord) -> integer {
    return rec.pc
}

function slog_record_with_pc(rec: SlogRecord, pc: integer) -> SlogRecord {
    return SlogRecord(
        level: rec.level,
        message: rec.message,
        attrs: rec.attrs,
        pc: pc,
        timestamp: rec.timestamp,
        source: rec.source)
}

function slog_level_var_marshal_json(variable: SlogLevelVar) -> Result<Bytes, Error> {
    return slog_level_marshal_json(variable.level)
}

function slog_level_var_unmarshal_json(mutable variable: SlogLevelVar, data: Bytes) -> Result<unit, Error> {
    let parsed = slog_level_unmarshal_json(data)
    when parsed is {
        Result.ok(value: level) => {
            variable.level = level
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function slog_handler_options_default() -> SlogHandlerOptions {
    return SlogHandlerOptions(add_source: false, level: SlogLevel.info, replace_attr: Option.none)
}

function slog_apply_replace_attr(rec: SlogRecord, options: SlogHandlerOptions) -> SlogRecord {
    let mutable kept: [SlogAttr] = []
    let mutable index = 0
    while index < rec.attrs.length() {
        let attr = rec.attrs[index]
        when options.replace_attr is {
            Option.some(value: replacer) => {
                let replace = replacer
                let replaced = replace([], attr)
                when replaced is {
                    Option.some(value: replacement) => { kept.push(replacement) }
                    Option.none => { }
                }
            }
            Option.none => { kept.push(attr) }
        }
        index += 1
    }
    return SlogRecord(
        level: rec.level,
        message: rec.message,
        attrs: kept,
        pc: rec.pc,
        timestamp: rec.timestamp,
        source: rec.source)
}

function slog_text_handler_with_level(handler: SlogTextHandler, level: SlogLevel) -> SlogTextHandler {
    return SlogTextHandler(writer: handler.writer, level: level, attrs: handler.attrs, group_prefix: handler.group_prefix)
}

function slog_json_handler_with_level(handler: SlogJSONHandler, level: SlogLevel) -> SlogJSONHandler {
    return SlogJSONHandler(writer: handler.writer, level: level, attrs: handler.attrs, group_prefix: handler.group_prefix)
}
