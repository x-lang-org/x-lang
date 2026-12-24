// X standard library: constant-time helpers (module subtle)
//
// Provides WithDataIndependentTiming. X executes the callback immediately;
// constant-time comparison and selection helpers live in the crypto module.

module subtle

function subtle_with_data_independent_timing(f: function() -> unit) {
    f()
}
