import command_line
import flagmore
import testing

function main() {
    let parsed = ParsedCommandLine(
        options: [
            ParsedOption(name: "verbose", value: "true", provided: true),
            ParsedOption(name: "count", value: "3", provided: false)
        ],
        positionals: ["alpha", "beta"])
    let args = flagmore.args(parsed)
    testing.equal(args.length(), 2, "args length")
    testing.equal(args[0], "alpha", "args[0]")
    testing.equal(args[1], "beta", "args[1]")
    testing.equal(flagmore.nflag(parsed), 1, "nflag")
    flagmore.set_parsed(parsed)
    let gargs = flagmore.global_args()
    testing.equal(gargs.length(), 2, "global args length")
    testing.equal(gargs[1], "beta", "global args[1]")
    testing.equal(flagmore.global_nflag(), 1, "global nflag")
    flagmore.set_args(["x"], 4)
    testing.equal(flagmore.global_args().length(), 1, "set args length")
    testing.equal(flagmore.global_nflag(), 4, "set nflag")

    let (name, usage) = flagmore.unquote_usage_text("write `file` output", false)
    testing.equal(name, "file", "unquote name")
    testing.equal(usage, "write  output", "unquote usage")
    let (plain_name, plain_usage) = flagmore.unquote_usage("enable verbosity")
    testing.equal(plain_name, "value", "plain unquote name")
    testing.equal(plain_usage, "enable verbosity", "plain unquote usage")
    let (bool_name, bool_usage) = flagmore.unquote_bool_usage("enable verbosity")
    testing.equal(bool_name, "", "bool unquote name")
    testing.equal(bool_usage, "enable verbosity", "bool unquote usage")
    print("flagmore ok")
}
