// X standard library: Error/Source/Request/Report helpers (module error3x)
//
// errors.Error already carries kind/message/code; this module provides the
// std::error::Error behaviour (source chain, description, downcasting by
// matching a requested type name, Request provider slots) and the Report
// wrapper with pretty/backtrace display flags.

module error3x

import errors

record ErrorRequest {
    requested: string,
    provided: [Option<string>],
}

record ErrorReport {
    message: string,
    pretty_mode: boolean,
    backtrace_visible: boolean,
}

record ErrorSourceChain {
    messages: [string],
}

function error3x_description(error: Error) -> string {
    return error.message
}

function error3x_cause(error: Error) -> Option<Error> {
    return Option.none
}

function error3x_source(error: Error) -> Option<Error> {
    return Option.none
}

function error3x_sources(error: Error) -> [Error] {
    let mutable out: [Error] = []
    out.push(error)
    return out
}

// X Error values are flat records without runtime type metadata.  This module
// uses the error message as the error's dynamic type name for provide/is/
// downcast: all three operations match the same requested string against
// error.message, keeping their contracts consistent.
function error3x_matches_type(error: Error, type_name: string) -> boolean {
    return error.message == type_name
}

function error3x_provide(error: Error, request: ErrorRequest) -> unit {
    if error3x_matches_type(error, request.requested)  then {
        let mutable slots = request.provided
        if slots.length() == 0 then {
            slots.push(Option.some(value: error.message))
        } else {
            slots[0] = Option.some(value: error.message)
        }
    }
}

function error3x_is<T>(error: Error, type_name: string) -> boolean {
    return error3x_matches_type(error, type_name)
}

function error3x_downcast_ref<T>(error: Error, type_name: string) -> Option<Error> {
    if error3x_matches_type(error, type_name) then { return Option.some(value: error) }
    return Option.none
}

function error3x_downcast_mut<T>(error: Error, type_name: string) -> Option<Error> {
    return error3x_downcast_ref(error, type_name)
}

function error3x_downcast<T>(error: Error, type_name: string) -> Option<Error> {
    return error3x_downcast_ref(error, type_name)
}

function error3x_request_new(requested: string) -> ErrorRequest {
    let mutable provided: [Option<string>] = [Option.none]
    return ErrorRequest(requested: requested, provided: provided)
}

function error3x_request_provide_ref(request: ErrorRequest, value: string) {
    let mutable slots = request.provided
    slots[0] = Option.some(value: value)
}

function error3x_request_provide_ref_with(request: ErrorRequest, make: function() -> string) {
    error3x_request_provide_ref(request, make())
}

function error3x_request_provide_value(request: ErrorRequest, value: string) {
    error3x_request_provide_ref(request, value)
}

function error3x_request_provide_value_with(request: ErrorRequest, make: function() -> string) {
    error3x_request_provide_ref(request, make())
}

function error3x_request_would_be_satisfied_by_ref_of(request: ErrorRequest, type_name: string) -> boolean {
    return request.requested == type_name
}

function error3x_request_would_be_satisfied_by_value_of(request: ErrorRequest, type_name: string) -> boolean {
    return request.requested == type_name
}

function error3x_request_ref(request: ErrorRequest, type_name: string) -> Option<string> {
    if request.requested != type_name then { return Option.none }
    return request.provided[0]
}

function error3x_request_value(request: ErrorRequest, type_name: string) -> Option<string> {
    return error3x_request_ref(request, type_name)
}

function error3x_report_new(error: Error) -> ErrorReport {
    return ErrorReport(message: error.message, pretty_mode: false, backtrace_visible: false)
}

function error3x_report_pretty(report: ErrorReport) -> ErrorReport {
    return ErrorReport(message: report.message, pretty_mode: true, backtrace_visible: report.backtrace_visible)
}

function error3x_report_show_backtrace(report: ErrorReport, show: boolean) -> ErrorReport {
    return ErrorReport(message: report.message, pretty_mode: report.pretty_mode, backtrace_visible: show)
}
