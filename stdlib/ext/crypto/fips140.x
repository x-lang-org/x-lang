// X standard library: FIPS 140-3 mode status (module fips140)
//
// Mirrors crypto/fips140 for builds that do not enable the FIPS 140-3
// module: mode is disabled ("latest" module identity) and enforcement
// scope callbacks execute normally.

module fips140

function fips140_enabled() -> boolean {
    return false
}

function fips140_enforced() -> boolean {
    return false
}

function fips140_version() -> string {
    return "latest"
}

function fips140_without_enforcement(f: function() -> unit) {
    f()
}
