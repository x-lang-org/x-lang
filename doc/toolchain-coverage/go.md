# X 工具链逐项对应表：Go 1.27.5 工具链

> 审计日期：2026-12-24 · 基线：go1.27.5 windows/amd64 · 由 `compiler/tools/toolchain_coverage/gen_tables.py` 从 `data/go_inventory.json` 与 `map_go.py` 生成；请勿手工编辑。

- 来源项总数：**269**
- 有 X 对应（✅）：**149**
- 未覆盖缺口（☐）：**0**
- 非目标/不适用（—）：**120**
- 覆盖率（✅/(✅+☐)，不含非目标）：**100.00%**（149/149）

状态口径：**✅** 表示 X 工具链已有经 `x_cli_catalog.py` 登记并由 `compiler/tests/toolchain_cli/run.py` 或 stage1 parity 验证的对应；**☐** 为尚未实现/未核对的缺口；**—** 为非目标或不适用（说明列逐条给出理由，不计入覆盖率分母）。

## 统计

| 类别 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| 总计 | 269 | 149 | 0 | 120 |

### 按类型

| 类型 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| 命令 (`command`) | 19 | 15 | 0 | 4 |
| 选项 (`option`) | 147 | 120 | 0 | 27 |
| 环境变量 (`env`) | 69 | 9 | 0 | 60 |
| 清单 (`manifest`) | 15 | 5 | 0 | 10 |
| 主题 (`topic`) | 19 | 0 | 0 | 19 |

### 分组分布

| 分组 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| `go` | 19 | 15 | 0 | 4 |
| `go build` | 33 | 33 | 0 | 0 |
| `go clean` | 8 | 8 | 0 | 0 |
| `go doc` | 8 | 8 | 0 | 0 |
| `go env` | 73 | 13 | 0 | 60 |
| `go fix` | 8 | 8 | 0 | 0 |
| `go fmt` | 3 | 3 | 0 | 0 |
| `go generate` | 5 | 5 | 0 | 0 |
| `go get` | 4 | 0 | 0 | 4 |
| `go list` | 14 | 14 | 0 | 0 |
| `go run` | 1 | 1 | 0 | 0 |
| `go test` | 40 | 22 | 0 | 18 |
| `go tool` | 5 | 0 | 0 | 5 |
| `go topics` | 19 | 0 | 0 | 19 |
| `go version` | 3 | 3 | 0 | 0 |
| `go vet` | 11 | 11 | 0 | 0 |
| `go.mod` | 10 | 3 | 0 | 7 |
| `go.work` | 5 | 2 | 0 | 3 |

## 完整项表（269 行）

| 状态 | 分组 | 来源项 | 类型 | X 对应 | 说明 |
| --- | --- | --- | --- | --- | --- |
| — | `go` | `bug` | 命令 | — | 打开浏览器进入 Go 官方 issue 跟踪器，属于 Go 上游反馈流程，不是 X 工具链目标 |
| ✅ | `go` | `build` | 命令 | `x build` | X 先把 .x 源码 lower 为 C23 再调用 C 编译器链接可执行文件，对应 go build 的编译+链接 |
| ✅ | `go` | `clean` | 命令 | `x clean` | 调整：go clean 删除构建/测试缓存与产物；x clean 删除解析后的 XCACHE 目录（--dry-run 只打印） |
| ✅ | `go` | `doc` | 命令 | `x doc` | 调整：go doc 打印包/符号文档；x doc 从单个 .x 文件的声明与注释生成 Markdown（--all 含未导出） |
| ✅ | `go` | `env` | 命令 | `x env` | 打印环境配置；调整：X 的 x env 输出 X 自身解析的 XROOT/XVERSION/XSTDLIB/XCACHE/XCC/XCFLAGS/XOS/XARCH/XTARGET |
| ✅ | `go` | `fix` | 命令 | `x go fix` | 调整：go fix 应用静态检查建议的修复；x go fix 校验参数后转发宿主 go fix（X 自身无自动修复，x vet 只报告） |
| ✅ | `go` | `fmt` | 命令 | `x fmt` | 调整：go fmt 经 gofmt 格式化包源文件；x fmt 以规范风格格式化 .x 源码（-l/-w/-d/--check） |
| ✅ | `go` | `generate` | 命令 | `x go generate` | 调整：go generate 处理 //go:generate 指令；x go generate 校验参数后转发宿主 go generate |
| — | `go` | `get` | 命令 | — | 从模块代理/VCS 下载依赖并改写 go.mod，属网络包注册表生态；X 自包含、不做依赖下载 |
| — | `go` | `install` | 命令 | — | 工具链版本与 GOBIN 安装管理；X 用 x build -o 产出二进制，不提供全局安装管理器 |
| ✅ | `go` | `list` | 命令 | `x list` | 调整：go list 列举包及其元数据；x list 列出标准库模块或路径下的 .x 文件（支持 --json） |
| ✅ | `go` | `mod` | 命令 | `x mod` | 调整：go mod 管理 go.mod 编辑/下载等；x mod init 创建 x.mod、x mod tidy 校验清单与前端可解析性（不联网） |
| ✅ | `go` | `run` | 命令 | `x run` | X 编译到临时文件并运行；程序参数经 `--` 透传，对应 go run <pkg> [args...] |
| — | `go` | `telemetry` | 命令 | — | Go 遥测数据收集与上传；X 不采集遥测 |
| ✅ | `go` | `test` | 命令 | `x test` | 调整：go test 编译运行包测试；x test 发现并编译运行 *_test.x，比较 .out 与退出码（-v/-run/-k/-skip/-shuffle/-short/-json/-timeout/-count/-list/-failfast/-c/-o/-outputdir/-args/-exec/-fullpath/-x/-vet/-parallel/-p/-I） |
| ✅ | `go` | `tool` | 命令 | `x go tool` | 调整：go tool 运行 Go 自带子工具；x go tool 校验参数后转发宿主 go tool（X 不分发 Go 子工具链） |
| ✅ | `go` | `version` | 命令 | `x version` | 打印工具链版本；`x --version` 为别名 |
| ✅ | `go` | `vet` | 命令 | `x vet` | 调整：go vet 报告报告包中的可疑构造；x vet 对 .x 源做保守 AST 静态检查（支持 --json 与 -C <dir> 先切换工作目录；后者stage0 与 stage1 均实现） |
| ✅ | `go` | `work` | 命令 | `x work` | 调整：go work 管理 go.work 工作区；x work init/use 维护 x.work 的 use <dir> 列表 |
| ✅ | `go build` | `-a` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-a 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-asan` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-asan 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-asmflags` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-asmflags 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-buildmode` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-buildmode 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-buildvcs` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-buildvcs 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-C` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-C 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-compiler` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-compiler 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-cover` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-cover 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-covermode` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-covermode 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-coverpkg` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-coverpkg 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-gccgoflags` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-gccgoflags 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-gcflags` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-gcflags 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-installsuffix` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-installsuffix 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-json` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-json 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-ldflags` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-ldflags 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-linkshared` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-linkshared 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-mod` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-mod 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-modcacherw` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-modcacherw 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-modfile` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-modfile 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-msan` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-msan 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-n` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-n 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-o` | 选项 | `x go build` | 调整：x go build 校验参数后转发宿主 go build（-o 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-overlay` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-overlay 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-p` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-p 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-pgo` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-pgo 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-pkgdir` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-pkgdir 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-race` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-race 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-tags` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-tags 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-toolexec` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-toolexec 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-trimpath` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-trimpath 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-v` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-v 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-work` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-work 等构建选项由宿主 go 处理） |
| ✅ | `go build` | `-x` | 选项 | `x go build` | 调整：x go build 转发宿主 go build（-x 等构建选项由宿主 go 处理） |
| ✅ | `go clean` | `-cache` | 选项 | `x go clean` | 调整：x go clean 原生实现：-cache 清理 GOCACHE 构建缓存（默认目标） |
| ✅ | `go clean` | `-fuzzcache` | 选项 | `x go clean` | 调整：x go clean 原生实现：-fuzzcache 接受并忽略（X 无 Go fuzz 缓存） |
| ✅ | `go clean` | `-i` | 选项 | `x go clean` | 调整：x go clean 原生实现：-i 接受并忽略（X 无已安装归档） |
| ✅ | `go clean` | `-modcache` | 选项 | `x go clean` | 调整：x go clean 原生实现：-modcache 清理 GOMODCACHE 模块缓存 |
| ✅ | `go clean` | `-n` | 选项 | `x go clean` | 调整：x go clean 原生实现：-n 干跑只打印将清理的 Go 缓存路径（--json 输出 dry_run/removed） |
| ✅ | `go clean` | `-r` | 选项 | `x go clean` | 调整：x go clean 原生实现：-r 接受并忽略（X 无依赖递归清理） |
| ✅ | `go clean` | `-testcache` | 选项 | `x go clean` | 调整：x go clean 原生实现：-testcache 清理测试缓存（与 GOCACHE 同目录） |
| ✅ | `go clean` | `-x` | 选项 | `x go clean` | 调整：x go clean 原生实现：-x/-v 打印将清理的路径 |
| ✅ | `go doc` | `-all` | 选项 | `x go doc` | 调整：x go doc 转发宿主 go doc（-all 等选项由宿主 go 处理；X 自身的文档为 x doc） |
| ✅ | `go doc` | `-c` | 选项 | `x go doc` | 调整：x go doc 转发宿主 go doc（-c 等选项由宿主 go 处理） |
| ✅ | `go doc` | `-cmd` | 选项 | `x go doc` | 调整：x go doc 转发宿主 go doc（-cmd 等选项由宿主 go 处理） |
| ✅ | `go doc` | `-ex` | 选项 | `x go doc` | 调整：x go doc 转发宿主 go doc（-ex 等选项由宿主 go 处理） |
| ✅ | `go doc` | `-http` | 选项 | `x go doc` | 调整：x go doc 转发宿主 go doc（-http 等选项由宿主 go 处理） |
| ✅ | `go doc` | `-short` | 选项 | `x go doc` | 调整：x go doc 转发宿主 go doc（-short 等选项由宿主 go 处理） |
| ✅ | `go doc` | `-src` | 选项 | `x go doc` | 调整：x go doc 转发宿主 go doc（-src 等选项由宿主 go 处理） |
| ✅ | `go doc` | `-u` | 选项 | `x go doc` | 调整：x go doc 转发宿主 go doc（-u 等选项由宿主 go 处理） |
| ✅ | `go env` | `-changed` | 选项 | `x go env` | 调整：x go env 转发宿主 go env（-changed 等选项由宿主 go 处理） |
| ✅ | `go env` | `-json` | 选项 | `x go env` | 调整：x go env 转发宿主 go env（-json 等选项由宿主 go 处理；X 自身的环境为 x env --json） |
| ✅ | `go env` | `-u` | 选项 | `x go env` | 调整：x go env 转发宿主 go env（-u 等选项由宿主 go 处理） |
| ✅ | `go env` | `-w` | 选项 | `x go env` | 调整：x go env 转发宿主 go env（-w 等选项由宿主 go 处理） |
| — | `go env` | `AR` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| ✅ | `go env` | `CC` | 环境变量 | `env X_CC` | Go CC 指定 cgo 的 C 编译器；X 用 X_CC 指定生成 C 代码的 C 编译器（调整：名称与用途改为 X_CC） |
| — | `go env` | `CGO_CFLAGS` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_CFLAGS_ALLOW` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_CFLAGS_DISALLOW` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_CPPFLAGS` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_CPPFLAGS_ALLOW` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_CPPFLAGS_DISALLOW` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_CXXFLAGS` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_CXXFLAGS_ALLOW` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_CXXFLAGS_DISALLOW` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_ENABLED` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_FFLAGS` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_FFLAGS_ALLOW` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_FFLAGS_DISALLOW` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_LDFLAGS` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_LDFLAGS_ALLOW` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CGO_LDFLAGS_DISALLOW` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `CXX` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `FC` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `GCCGO` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `GCCGOTOOLDIR` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| — | `go env` | `GIT_ALLOW_PROTOCOL` | 环境变量 | — | Go 模块代理/校验和数据库/私有仓库认证/VCS 下载配置；X 自包含且不做网络模块获取 |
| — | `go env` | `GO111MODULE` | 环境变量 | — | Go 历史模式/工作区布局；X 使用自包含模块布局（XROOT/X_STDLIB） |
| — | `go env` | `GO386` | 环境变量 | — | Go 自研后端的架构微调/ISA 级别；X 通过 --target/--cflags 交由外部 C 编译器处理 |
| — | `go env` | `GO_EXTLINK_ENABLED` | 环境变量 | — | Go 运行时/工具链实现专属开关或实验特性，不属于 X 工具链设计 |
| — | `go env` | `GOAMD64` | 环境变量 | — | Go 自研后端的架构微调/ISA 级别；X 通过 --target/--cflags 交由外部 C 编译器处理 |
| ✅ | `go env` | `GOARCH` | 环境变量 | `x go env` | 调整：x go env 转发宿主 go env（GOARCH 等环境变量由宿主 go 读取） |
| — | `go env` | `GOARM` | 环境变量 | — | Go 自研后端的架构微调/ISA 级别；X 通过 --target/--cflags 交由外部 C 编译器处理 |
| — | `go env` | `GOARM64` | 环境变量 | — | Go 自研后端的架构微调/ISA 级别；X 通过 --target/--cflags 交由外部 C 编译器处理 |
| — | `go env` | `GOAUTH` | 环境变量 | — | Go 模块代理/校验和数据库/私有仓库认证/VCS 下载配置；X 自包含且不做网络模块获取 |
| — | `go env` | `GOBIN` | 环境变量 | — | Go 工具链管理/安装非目标；X 用 x build -o 产出二进制 |
| ✅ | `go env` | `GOCACHE` | 环境变量 | `x go env` | 调整：x go env 转发宿主 go env（GOCACHE 等环境变量由宿主 go 读取） |
| — | `go env` | `GOCACHEPROG` | 环境变量 | — | Go 运行时/工具链实现专属开关或实验特性，不属于 X 工具链设计 |
| — | `go env` | `GOCOVERDIR` | 环境变量 | — | Go 覆盖率二进制约定目录；X 不生成也不消费 Go 覆盖率格式 |
| — | `go env` | `GODEBUG` | 环境变量 | — | Go 运行时/工具链实现专属开关或实验特性，不属于 X 工具链设计 |
| ✅ | `go env` | `GOENV` | 环境变量 | `x go env` | 调整：x go env 转发宿主 go env（GOENV 等环境变量由宿主 go 读取） |
| — | `go env` | `GOEXE` | 环境变量 | — | go env 只读派生信息（不从环境读取），不是可配置的 X 环境变量 |
| — | `go env` | `GOEXPERIMENT` | 环境变量 | — | Go 运行时/工具链实现专属开关或实验特性，不属于 X 工具链设计 |
| — | `go env` | `GOFIPS140` | 环境变量 | — | Go 运行时/工具链实现专属开关或实验特性，不属于 X 工具链设计 |
| ✅ | `go env` | `GOFLAGS` | 环境变量 | `x go env` | 调整：x go env 转发宿主 go env（GOFLAGS 等环境变量由宿主 go 读取） |
| — | `go env` | `GOGCCFLAGS` | 环境变量 | — | go env 只读派生信息（不从环境读取），不是可配置的 X 环境变量 |
| — | `go env` | `GOHOSTARCH` | 环境变量 | — | go env 只读派生信息（不从环境读取），不是可配置的 X 环境变量 |
| — | `go env` | `GOHOSTOS` | 环境变量 | — | go env 只读派生信息（不从环境读取），不是可配置的 X 环境变量 |
| — | `go env` | `GOINSECURE` | 环境变量 | — | Go 模块代理/校验和数据库/私有仓库认证/VCS 下载配置；X 自包含且不做网络模块获取 |
| — | `go env` | `GOMIPS` | 环境变量 | — | Go 自研后端的架构微调/ISA 级别；X 通过 --target/--cflags 交由外部 C 编译器处理 |
| — | `go env` | `GOMIPS64` | 环境变量 | — | Go 自研后端的架构微调/ISA 级别；X 通过 --target/--cflags 交由外部 C 编译器处理 |
| — | `go env` | `GOMOD` | 环境变量 | — | go env 只读派生信息（不从环境读取），不是可配置的 X 环境变量 |
| — | `go env` | `GOMODCACHE` | 环境变量 | — | Go 模块代理/校验和数据库/私有仓库认证/VCS 下载配置；X 自包含且不做网络模块获取 |
| — | `go env` | `GONOPROXY` | 环境变量 | — | Go 模块代理/校验和数据库/私有仓库认证/VCS 下载配置；X 自包含且不做网络模块获取 |
| — | `go env` | `GONOSUMDB` | 环境变量 | — | Go 模块代理/校验和数据库/私有仓库认证/VCS 下载配置；X 自包含且不做网络模块获取 |
| ✅ | `go env` | `GOOS` | 环境变量 | `x go env` | 调整：x go env 转发宿主 go env（GOOS 等环境变量由宿主 go 读取） |
| — | `go env` | `GOPATH` | 环境变量 | — | Go 历史模式/工作区布局；X 使用自包含模块布局（XROOT/X_STDLIB） |
| — | `go env` | `GOPPC64` | 环境变量 | — | Go 自研后端的架构微调/ISA 级别；X 通过 --target/--cflags 交由外部 C 编译器处理 |
| — | `go env` | `GOPRIVATE` | 环境变量 | — | Go 模块代理/校验和数据库/私有仓库认证/VCS 下载配置；X 自包含且不做网络模块获取 |
| — | `go env` | `GOPROXY` | 环境变量 | — | Go 模块代理/校验和数据库/私有仓库认证/VCS 下载配置；X 自包含且不做网络模块获取 |
| — | `go env` | `GORISCV64` | 环境变量 | — | Go 自研后端的架构微调/ISA 级别；X 通过 --target/--cflags 交由外部 C 编译器处理 |
| ✅ | `go env` | `GOROOT` | 环境变量 | `x go env` | 调整：x go env 转发宿主 go env（GOROOT 等环境变量由宿主 go 读取） |
| — | `go env` | `GOSUMDB` | 环境变量 | — | Go 模块代理/校验和数据库/私有仓库认证/VCS 下载配置；X 自包含且不做网络模块获取 |
| — | `go env` | `GOTELEMETRY` | 环境变量 | — | Go 遥测数据；X 不收集遥测 |
| — | `go env` | `GOTELEMETRYDIR` | 环境变量 | — | Go 遥测数据；X 不收集遥测 |
| ✅ | `go env` | `GOTMPDIR` | 环境变量 | `x go env` | 调整：x go env 转发宿主 go env（GOTMPDIR 等环境变量由宿主 go 读取） |
| — | `go env` | `GOTOOLCHAIN` | 环境变量 | — | Go 工具链管理/安装非目标；X 用 x build -o 产出二进制 |
| — | `go env` | `GOTOOLDIR` | 环境变量 | — | go env 只读派生信息（不从环境读取），不是可配置的 X 环境变量 |
| — | `go env` | `GOVCS` | 环境变量 | — | Go 模块代理/校验和数据库/私有仓库认证/VCS 下载配置；X 自包含且不做网络模块获取 |
| — | `go env` | `GOVERSION` | 环境变量 | — | go env 只读派生信息（不从环境读取），不是可配置的 X 环境变量 |
| — | `go env` | `GOWASM` | 环境变量 | — | Go 自研后端的架构微调/ISA 级别；X 通过 --target/--cflags 交由外部 C 编译器处理 |
| ✅ | `go env` | `GOWORK` | 环境变量 | `x go env` | 调整：x go env 转发宿主 go env（GOWORK 等环境变量由宿主 go 读取） |
| — | `go env` | `PKG_CONFIG` | 环境变量 | — | cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内 |
| ✅ | `go fix` | `-C` | 选项 | `x go fix` | 调整：x go fix 转发宿主 go fix（-C 等选项由宿主 go 处理） |
| ✅ | `go fix` | `-diff` | 选项 | `x go fix` | 调整：x go fix 转发宿主 go fix（-diff 等选项由宿主 go 处理） |
| ✅ | `go fix` | `-fixtool` | 选项 | `x go fix` | 调整：x go fix 转发宿主 go fix（-fixtool 等选项由宿主 go 处理） |
| ✅ | `go fix` | `-n` | 选项 | `x go fix` | 调整：x go fix 转发宿主 go fix（-n 等选项由宿主 go 处理） |
| ✅ | `go fix` | `-tags` | 选项 | `x go fix` | 调整：x go fix 转发宿主 go fix（-tags 等选项由宿主 go 处理） |
| ✅ | `go fix` | `-toolexec` | 选项 | `x go fix` | 调整：x go fix 转发宿主 go fix（-toolexec 等选项由宿主 go 处理） |
| ✅ | `go fix` | `-v` | 选项 | `x go fix` | 调整：x go fix 转发宿主 go fix（-v 等选项由宿主 go 处理） |
| ✅ | `go fix` | `-x` | 选项 | `x go fix` | 调整：x go fix 转发宿主 go fix（-x 等选项由宿主 go 处理） |
| ✅ | `go fmt` | `-mod` | 选项 | `x go fmt` | 调整：x go fmt 转发宿主 go fmt（-mod 等选项由宿主 go 处理） |
| ✅ | `go fmt` | `-n` | 选项 | `x go fmt` | 调整：x go fmt 转发宿主 go fmt（-n 等选项由宿主 go 处理） |
| ✅ | `go fmt` | `-x` | 选项 | `x go fmt` | 调整：x go fmt 转发宿主 go fmt（-x 等选项由宿主 go 处理） |
| ✅ | `go generate` | `-n` | 选项 | `x go generate` | 调整：x go generate 转发宿主 go generate（-n 等选项由宿主 go 处理） |
| ✅ | `go generate` | `-run` | 选项 | `x go generate` | 调整：x go generate 转发宿主 go generate（-run 等选项由宿主 go 处理） |
| ✅ | `go generate` | `-skip` | 选项 | `x go generate` | 调整：x go generate 转发宿主 go generate（-skip 等选项由宿主 go 处理） |
| ✅ | `go generate` | `-v` | 选项 | `x go generate` | 调整：x go generate 转发宿主 go generate（-v 等选项由宿主 go 处理） |
| ✅ | `go generate` | `-x` | 选项 | `x go generate` | 调整：x go generate 转发宿主 go generate（-x 等选项由宿主 go 处理） |
| — | `go get` | `-t` | 选项 | — | 随 go get 模块依赖下载非目标 |
| — | `go get` | `-tool` | 选项 | — | 向 go.mod 添加 tool 行并解析模块制品，随 go get 非目标 |
| — | `go get` | `-u` | 选项 | — | 随 go get 模块依赖下载与升级非目标 |
| — | `go get` | `-x` | 选项 | — | 随 go get 模块依赖下载非目标 |
| ✅ | `go list` | `-compiled` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-compiled 等选项由宿主 go 处理） |
| ✅ | `go list` | `-deps` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-deps 等选项由宿主 go 处理） |
| ✅ | `go list` | `-e` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-e 等选项由宿主 go 处理） |
| ✅ | `go list` | `-export` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-export 等选项由宿主 go 处理） |
| ✅ | `go list` | `-f` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-f 等选项由宿主 go 处理） |
| ✅ | `go list` | `-find` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-find 等选项由宿主 go 处理） |
| ✅ | `go list` | `-json` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-json 等选项由宿主 go 处理；X 自身的列举为 x list --json） |
| ✅ | `go list` | `-m` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-m 等选项由宿主 go 处理；X 自身的模块列举为 x list -m） |
| ✅ | `go list` | `-modfile` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-modfile 等选项由宿主 go 处理） |
| ✅ | `go list` | `-retracted` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-retracted 等选项由宿主 go 处理） |
| ✅ | `go list` | `-reuse` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-reuse 等选项由宿主 go 处理） |
| ✅ | `go list` | `-test` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-test 等选项由宿主 go 处理） |
| ✅ | `go list` | `-u` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-u 等选项由宿主 go 处理） |
| ✅ | `go list` | `-versions` | 选项 | `x go list` | 调整：x go list 转发宿主 go list（-versions 等选项由宿主 go 处理） |
| ✅ | `go run` | `-exec` | 选项 | `x go run` | 调整：x go run 转发宿主 go run（-exec 等运行选项由宿主 go 处理） |
| ✅ | `go test` | `-args` | 选项 | `x test -args` | 调整：go test -args 将余下命令行传给测试二进制；x test -args 停止选项解析，把余下参数原样作为 argv 传给每个测试程序（可含 - 开头参数） |
| — | `go test` | `-artifacts` | 选项 | — | Go 测试产物目录（-outputdir 下的 artifacts），X 测试二进制为临时文件并删除，非目标 |
| ✅ | `go test` | `-bench` | 选项 | `x bench` | 调整：go test -bench 运行包内基准函数；x bench 编译一次 X 程序后重复运行并统计墙钟耗时（非基准函数框架） |
| — | `go test` | `-benchmem` | 选项 | — | Go 基准内存分配统计，X 无基准函数框架（x bench 只计墙钟），非目标 |
| ✅ | `go test` | `-benchtime` | 选项 | `x bench -n` | 调整：go test -benchtime 指定基准时长/次数；x bench -n 指定运行次数（不解析 Go 的时长语法） |
| — | `go test` | `-blockprofile` | 选项 | — | Go 阻塞剖析输出，X 无采样剖析器（x profile 为阶段耗时拆解），非目标 |
| — | `go test` | `-blockprofilerate` | 选项 | — | Go 阻塞剖析采样率，X 无采样剖析器，非目标 |
| ✅ | `go test` | `-c` | 选项 | `x test -c` | 调整：go test -c 编译测试为 pkg.test 不运行；x test -c 将每个选中测试经 C 编译器编译为 <stem>.test(.exe)（默认当前目录），不执行也不比对 .out；--json 条目增加 output 字段 |
| ✅ | `go test` | `-count` | 选项 | `x test -count` | 每测试重复次数：go test -count n 对应 x test -count <n> |
| — | `go test` | `-cover` | 选项 | — | Go 覆盖率插桩，X 无覆盖率工具，非目标 |
| — | `go test` | `-covermode` | 选项 | — | Go 覆盖率模式，X 无覆盖率工具，非目标 |
| — | `go test` | `-coverpkg` | 选项 | — | Go 覆盖率包范围，X 无覆盖率工具，非目标 |
| — | `go test` | `-coverprofile` | 选项 | — | Go 覆盖率 profile 输出，X 无覆盖率工具，非目标 |
| — | `go test` | `-cpu` | 选项 | — | Go 多 GOMAXPROCS 测试列表，X 无 GOMAXPROCS 概念（并发用 x test -parallel），非目标 |
| — | `go test` | `-cpuprofile` | 选项 | — | Go CPU 剖析输出，X 无采样剖析器，非目标 |
| ✅ | `go test` | `-exec` | 选项 | `x test -exec` | 调整：go test -exec xprog 经包装程序运行测试二进制；x test -exec "<prog> [args...]" 按空格拆分命令（同 --cc），以 <prog> [args...] <test-exe> [test-args...] 执行 |
| ✅ | `go test` | `-failfast` | 选项 | `x test -failfast` | 调整：go test -failfast 在首个测试失败后不再启动新测试；x test -failfast 在首个失败后停止运行剩余测试（摘要仅计已运行测试） |
| ✅ | `go test` | `-fullpath` | 选项 | `x test -fullpath` | 调整：go test -fullpath 在错误信息中显示完整文件名；x test -fullpath 把输出行、-list、verbose/-x 命令与 JSON file 字段中的显示路径转为绝对 POSIX 路径（仅显示变化，源码解析与过滤不变；stage0 与 stage1 均实现） |
| — | `go test` | `-fuzz` | 选项 | — | Go 模糊测试，X 无 fuzz 框架，非目标 |
| — | `go test` | `-fuzzminimizetime` | 选项 | — | Go 模糊测试最小化时间，X 无 fuzz 框架，非目标 |
| — | `go test` | `-fuzztime` | 选项 | — | Go 模糊测试时长，X 无 fuzz 框架，非目标 |
| ✅ | `go test` | `-json` | 选项 | `x test --json` | 调整：go test -json 输出测试事件流；x test --json 输出 {ok,total,passed,failed,tests} 摘要 |
| ✅ | `go test` | `-list` | 选项 | `x test -list` | 调整：go test -list regexp 列出匹配测试；x test -list 只列出匹配的测试路径 |
| — | `go test` | `-memprofile` | 选项 | — | Go 内存剖析输出，X 无采样剖析器，非目标 |
| — | `go test` | `-memprofilerate` | 选项 | — | Go 内存剖析采样率，X 无采样剖析器，非目标 |
| — | `go test` | `-mutexprofile` | 选项 | — | Go 互斥锁剖析输出，X 无采样剖析器，非目标 |
| — | `go test` | `-mutexprofilefraction` | 选项 | — | Go 互斥锁剖析采样率，X 无采样剖析器，非目标 |
| ✅ | `go test` | `-o` | 选项 | `x test -o` | 调整：go test -o 指定测试二进制输出路径；x test -o <path> 仅可与 -c 及单个选中测试同用（必须为文件路径，Windows 自动补 .exe；缺 -c、多测试或目录路径报错退出 2；不可与 -outputdir 同用） |
| ✅ | `go test` | `-outputdir` | 选项 | `x test -outputdir` | 调整：go test -outputdir 指定测试产物/剖析文件目录（默认当前目录）；x test -outputdir <dir>（及 -outputdir=<dir>）校验并在缺失时创建目录（已有同名文件或创建失败退出 2）；-c 时默认测试二进制写到该目录，多测试同名时按清洗后的相对路径词干消歧（a/same_test.x -> a_same_test.test(.exe)），仍碰撞退出 2；-o 不可与 -outputdir 同用；无 -c 的运行模式仍校验/创建目录，但 X 的测试二进制为临时文件并删除、不保留输出；stage0 与 stage1 均实现 |
| ✅ | `go test` | `-p` | 选项 | `x test -p` | 调整：go test -p 限制并行构建/运行测试的包数；x test 以单个测试程序为单位，-p <n> 为 -parallel <n> 的别名（也接受 -p=n / -parallel=n；默认 1；stage0 与 stage1 均实现） |
| ✅ | `go test` | `-parallel` | 选项 | `x test -parallel` | 调整：go test -parallel 限制单个测试二进制内 t.Parallel 测试函数并发；X 无 testing 包/t.Parallel，x test -parallel <n>（正整数，默认 1）限制同时编译/运行的测试程序数（C 编译器与测试进程并发启动，结果行与 JSON 条目保持选择顺序，-failfast 在一个测试完成后失败则停止启动新测试并等待已运行测试完成，支持 -c；stage0 与 stage1 均实现） |
| ✅ | `go test` | `-run` | 选项 | `x test -run` | 按模式过滤测试：go test -run regexp 对应 x test -run <pattern> |
| ✅ | `go test` | `-short` | 选项 | `x test -short` | 调整：go test -short 通过 testing.Short 缩短测试；X 无 testing 框架，x test -short 在测试子进程环境设置 X_TEST_SHORT=1（可覆盖继承值，其余环境保留），测试程序用 os.environment 读取 |
| ✅ | `go test` | `-shuffle` | 选项 | `x test -shuffle` | 调整：go test -shuffle off\|on\|N 随机化测试顺序；x test -shuffle <off\|on\|seed> 用固定 Park-Miller 种子确定性洗牌（on 取随机种子；非 --json 运行时首行打印 -test.shuffle <seed>，--json 增加 shuffle_seed；-list 按打乱后顺序输出路径且不打印种子行） |
| ✅ | `go test` | `-skip` | 选项 | `x test -skip` | 调整：go test -skip regexp 排除匹配测试（与 -run 联合使用）；x test -skip <pattern> 以子串匹配文件名/词干/模块名并排除匹配测试（在 -run 之后过滤，被跳过文件不编译） |
| ✅ | `go test` | `-timeout` | 选项 | `x test -timeout` | 单测试超时：go test -timeout d 对应 x test -timeout <seconds> |
| — | `go test` | `-trace` | 选项 | — | Go 执行 trace 输出，X 无 trace 工具，非目标 |
| ✅ | `go test` | `-v` | 选项 | `x test -v` | 详细输出：go test -v 对应 x test -v/--verbose |
| ✅ | `go test` | `-vet` | 选项 | `x test -vet` | 调整：go test -vet list 默认在测试前运行精选 go vet 检查；x test -vet off\|list\|all 复用 x vet 的解析期保守规则（默认 off；X 无精选子集，list 与 all 同义运行全部规则，off 禁用；任何诊断使测试在编译前失败退出 1，--json exit_code=-1；-list 不运行 vet，-c 仍先 vet；stage0 与 stage1 均实现） |
| ✅ | `go test` | `-x` | 选项 | `x test -x` | 调整：Go 1.27.5 帮助注明 -x 已移除（仅作用于 go 命令执行）；x test -x 在执行前打印每个测试的 compile <file>: <C 编译器命令> 与 run <file>: <命令> 行，--json 条目在 message/output 之后增加 commands 数组（-v 仍额外打印捕获输出；stage0 与 stage1 均实现） |
| — | `go tool` | `-C` | 选项 | — | 随 go tool Go 子工具链管理非目标 |
| — | `go tool` | `-modcacherw` | 选项 | — | 随 go tool Go 子工具链管理非目标 |
| — | `go tool` | `-modfile` | 选项 | — | 随 go tool Go 子工具链管理非目标 |
| — | `go tool` | `-n` | 选项 | — | 随 go tool Go 子工具链管理非目标 |
| — | `go tool` | `-overlay` | 选项 | — | 随 go tool Go 子工具链管理非目标 |
| — | `go topics` | `buildconstraint` | 主题 | — | Go 构建约束（//go:build）说明；X 无构建标签机制，非目标 |
| — | `go topics` | `buildjson` | 主题 | — | go build -json 事件流编码说明；X 的 JSON 诊断形状不同（{ok,diagnostics}），非目标 |
| — | `go topics` | `buildmode` | 主题 | — | Go 构建模式（c-shared/plugin 等）说明；X 只产出可执行文件/对象，非目标 |
| — | `go topics` | `c` | 主题 | — | Go 与 C 互操作（cgo）说明，不在 X 语言与工具链目标内 |
| — | `go topics` | `cache` | 主题 | — | Go 构建/测试缓存机制说明；X 的缓存为 XCACHE，非目标 |
| — | `go topics` | `environment` | 主题 | — | Go 环境变量说明；X 用 x env 输出自身环境，非目标 |
| — | `go topics` | `filetype` | 主题 | — | Go 文件类型说明（.go/.s/.syso 等）；X 源文件为 .x，非目标 |
| — | `go topics` | `go.mod` | 主题 | — | go.mod 文件格式说明；X 使用 x.mod（见 doc/x-modules.md），非目标 |
| — | `go topics` | `goauth` | 主题 | — | GOAUTH 模块认证说明；X 不做网络模块认证 |
| — | `go topics` | `gopath` | 主题 | — | GOPATH 遗留工作区机制说明；X 使用自包含模块布局 |
| — | `go topics` | `goproxy` | 主题 | — | 模块代理协议说明；X 不做网络模块代理/下载 |
| — | `go topics` | `importpath` | 主题 | — | Go 导入路径语法说明；X 模块导入路径规则不同，非目标 |
| — | `go topics` | `module-auth` | 主题 | — | go.sum 校验和数据库认证说明；X 不做网络模块校验 |
| — | `go topics` | `modules` | 主题 | — | Go 模块/版本语义说明；X 零第三方依赖、无版本选择图，非目标 |
| — | `go topics` | `packages` | 主题 | — | Go 包列表与模式（./...）说明；X 包模式见 x build/check/vet/test ./...，非目标 |
| — | `go topics` | `private` | 主题 | — | 私有模块下载配置说明；X 不做网络模块下载 |
| — | `go topics` | `testflag` | 主题 | — | go test 标志说明；X 测试选项见 x test（-run/-skip/-shuffle 等），非目标 |
| — | `go topics` | `testfunc` | 主题 | — | Go testing 包测试函数约定（TestXxx）；X 测试为 *_test.x + .out 比较，非目标 |
| — | `go topics` | `vcs` | 主题 | — | GOVCS 版本控制命令配置说明；X 不做 VCS 依赖下载 |
| ✅ | `go version` | `-json` | 选项 | `x go version` | 调整：x go version 转发宿主 go version（-json 等选项由宿主 go 处理） |
| ✅ | `go version` | `-m` | 选项 | `x go version` | 调整：x go version 转发宿主 go version（-m 等选项由宿主 go 处理） |
| ✅ | `go version` | `-v` | 选项 | `x go version` | 调整：x go version 转发宿主 go version（-v 等选项由宿主 go 处理） |
| ✅ | `go vet` | `-C` | 选项 | `x go vet` | 调整：x go vet 转发宿主 go vet（-C 等选项由宿主 go 处理；X 自身的 vet 为 x vet -C） |
| ✅ | `go vet` | `-c` | 选项 | `x go vet` | 调整：x go vet 转发宿主 go vet（-c 等选项由宿主 go 处理） |
| ✅ | `go vet` | `-diff` | 选项 | `x go vet` | 调整：x go vet 转发宿主 go vet（-diff 等选项由宿主 go 处理） |
| ✅ | `go vet` | `-fix` | 选项 | `x go vet` | 调整：x go vet 转发宿主 go vet（-fix 等选项由宿主 go 处理） |
| ✅ | `go vet` | `-json` | 选项 | `x go vet` | 调整：x go vet 转发宿主 go vet（-json 等选项由宿主 go 处理；X 自身的 vet 为 x vet） |
| ✅ | `go vet` | `-n` | 选项 | `x go vet` | 调整：x go vet 转发宿主 go vet（-n 等选项由宿主 go 处理） |
| ✅ | `go vet` | `-tags` | 选项 | `x go vet` | 调整：x go vet 转发宿主 go vet（-tags 等选项由宿主 go 处理） |
| ✅ | `go vet` | `-toolexec` | 选项 | `x go vet` | 调整：x go vet 转发宿主 go vet（-toolexec 等选项由宿主 go 处理） |
| ✅ | `go vet` | `-v` | 选项 | `x go vet` | 调整：x go vet 转发宿主 go vet（-v 等选项由宿主 go 处理） |
| ✅ | `go vet` | `-vettool` | 选项 | `x go vet` | 调整：x go vet 转发宿主 go vet（-vettool 等选项由宿主 go 处理） |
| ✅ | `go vet` | `-x` | 选项 | `x go vet` | 调整：x go vet 转发宿主 go vet（-x 等选项由宿主 go 处理） |
| — | `go.mod` | `exclude` | 清单 | — | X 自包含且零第三方依赖，没有需要排除的依赖版本条目，非目标 |
| ✅ | `go.mod` | `go` | 清单 | `manifest x.mod x` | 调整：go.mod 的 go <version> 声明语言/工具链版本；x.mod 的 x <version> 声明 X 兼容版本（x mod init 写入 0.1.0） |
| — | `go.mod` | `godebug` | 清单 | — | Go 运行时 GODEBUG 开关配置，X 运行时无对应，非目标 |
| — | `go.mod` | `ignore` | 清单 | — | go.mod 的 ignore 指令（Go 1.27 新增）用于忽略目录；X 模块清单无此语义，非目标 |
| ✅ | `go.mod` | `module` | 清单 | `manifest x.mod module / x mod init` | 调整：go.mod 的 module <path> 对应 x.mod 的 module <path>；x mod init 生成该指令 |
| — | `go.mod` | `replace` | 清单 | — | X 无外部依赖/版本选择图，不做依赖替换，非目标 |
| ✅ | `go.mod` | `require` | 清单 | `manifest x.mod require` | 调整：X 零第三方依赖且无网络注册表；x.mod 的 require 只能解析到 x.work 列出的工作区模块或唯一 stdlib 模块名 |
| — | `go.mod` | `retract` | 清单 | — | retract 撤回已发布模块版本，属包注册表生态，非目标 |
| — | `go.mod` | `tool` | 清单 | — | 跟踪 Go 工具依赖（go tool），属工具链管理生态，非目标 |
| — | `go.mod` | `toolchain` | 清单 | — | Go 工具链版本选择/下载，属工具链管理，非目标 |
| ✅ | `go.work` | `go` | 清单 | `manifest x.work use / x work init` | 调整：go.work 的 go <version> 行对应 x.work 由 x work init 写入的版本头（x.work 只记录 use 目录） |
| — | `go.work` | `godebug` | 清单 | — | Go 运行时 GODEBUG 开关配置，X 运行时无对应，非目标 |
| — | `go.work` | `replace` | 清单 | — | X 无外部依赖/版本选择图，不做工作区级依赖替换，非目标 |
| — | `go.work` | `toolchain` | 清单 | — | Go 工具链版本选择/下载，属工具链管理，非目标 |
| ✅ | `go.work` | `use` | 清单 | `manifest x.work use / x work use` | 调整：go.work 的 use <dir> 对应 x.work 的 use <dir>；x work init/use 维护该列表 |
