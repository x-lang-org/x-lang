// X standard library: runtime/coverage counterparts (module rcover)
//
// X programs are not built with Go coverage counters.  All coverage write and
// clear operations report the same "program not built with -cover" error as an
// uninstrumented Go binary.

module rcover

import errors

function rcover_no_data_error() -> Error {
    return errors.new(
        kind: ErrorKind.unsupported,
        message: "runtime/coverage: program not built with -cover (no coverage data available)")
}

function rcover_clear_counters() -> Result<unit, Error> {
    return Result.error(problem: rcover_no_data_error())
}

function rcover_write_counters(handle: integer) -> Result<unit, Error> {
    return Result.error(problem: rcover_no_data_error())
}

function rcover_write_counters_dir(directory: string) -> Result<unit, Error> {
    return Result.error(problem: rcover_no_data_error())
}

function rcover_write_meta(handle: integer) -> Result<unit, Error> {
    return Result.error(problem: rcover_no_data_error())
}

function rcover_write_meta_dir(directory: string) -> Result<unit, Error> {
    return Result.error(problem: rcover_no_data_error())
}
