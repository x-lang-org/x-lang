# Third-party reference sources

The X standard library is designed from first principles, using the following
upstream standard libraries as read-only API blueprints. Their sources are
**not** vendored into this repository: `tools/fetch-stdlib-references.sh`
clones them (sparse, shallow) into `third_party/reference/`, and
`third_party/reference/SOURCES.toml` pins the exact commit used for each tree.

No upstream source code is copied into X modules. Each X module header names
the upstream file(s) consulted and the mapping/deviations (see
`library/stdlib/DESIGN.md`).

| Tree | Project | License | Copyright |
|------|---------|---------|-----------|
| `go` | [golang/go](https://github.com/golang/go) | BSD-3-Clause | Copyright (c) 2009 The Go Authors. All rights reserved. |
| `rust` | [rust-lang/rust](https://github.com/rust-lang/rust) | MIT OR Apache-2.0 | Copyright (c) The Rust Project Developers |
| `zig` | [ziglang/zig](https://github.com/ziglang/zig) | MIT | Copyright (c) Zig contributors |
| `swift` | [swiftlang/swift](https://github.com/swiftlang/swift) | Apache-2.0 WITH Swift-exception | Copyright (c) 2014-2025 Apple Inc. and the Swift project authors |
| `dotnet` | [dotnet/runtime](https://github.com/dotnet/runtime) | MIT | Copyright (c) .NET Foundation and Contributors |

## License texts

### BSD-3-Clause (`go`)

```
Copyright (c) 2009 The Go Authors. All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are
met:

   * Redistributions of source code must retain the above copyright
notice, this list of conditions and the following disclaimer.
   * Redistributions in binary form must reproduce the above
copyright notice, this list of conditions and the following disclaimer
in the documentation and/or other materials provided with the
distribution.
   * Neither the name of Google Inc. nor the names of its
contributors may be used to endorse or promote products derived from
this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

### MIT (`zig`, `dotnet`)

```
Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### MIT OR Apache-2.0 (`rust`)

Dual-licensed; either license may be used. MIT text above; Apache-2.0 text at
<https://www.apache.org/licenses/LICENSE-2.0>.

### Apache-2.0 WITH Swift-exception (`swift`)

Licensed under the Apache License, Version 2.0, with the Swift Runtime Library
Exception. See <https://www.apache.org/licenses/LICENSE-2.0> and
<https://github.com/swiftlang/swift/blob/main/LICENSE.txt>.

If any code were ever copied (it is not), the upstream license would apply to
that code and must be preserved.
