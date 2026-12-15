# Handoff (stage0 compiler patches)
These files were patched in a scratch stage0 tree (src/cmd/<path>, path separators replaced by __) and are NOT yet synced into src/cmd/*.x:
- x_parser.go: embedded struct fields (export T / private T / export &T)
- inl.go: byteorder/encoding-binary cheap-call names for X snake_case
- rewritegeneric.go + generic.rules: unique.make[go.shape.string]
- cover.go/cover_x.go: .x coverage instrumentation
- exec.go: output .cover.x
Remaining test work: reflect(iter_test just edited), net/netip(-a after compile rebuild), internal/reflectlite, encoding/gob, net/rpc(+jsonrpc), fmt, net/http, then A2/B/C batches (see earlier plan), then full 'x test all'.
Env: XROOT=<worktree> XTOOLCHAIN=local CGO_ENABLED=0, unset GOROOT/GOCACHE/GOTOOLCHAIN/GOENV.

## Toolchain
handoff/toolchain-windows-amd64.zip contains bin/ and pkg/ (x.exe, compile/link/asm/cover etc., already includes the patched compile.exe). On the new machine: unzip at repo root (creates bin/ and pkg/, both gitignored), then set XROOT=<repo root>.
