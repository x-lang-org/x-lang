"""Stand-in C compiler for CLI option tests.

Usage: python -I cc_probe.py <log.json> <cc arguments...>

Records its arguments as JSON to <log.json>, creates the file named after
`-o` (when present) so output-path checks can inspect it, and exits 0.
"""

import json
import pathlib
import sys


def main() -> int:
    log_path = pathlib.Path(sys.argv[1])
    args = sys.argv[2:]
    log_path.write_text(json.dumps(args), encoding="utf-8", newline="\n")
    if "-o" in args:
        index = args.index("-o")
        if index + 1 < len(args):
            try:
                pathlib.Path(args[index + 1]).write_bytes(b"")
            except OSError:
                pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
