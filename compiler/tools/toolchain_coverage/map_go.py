#!/usr/bin/env python3
"""Map the Go 1.27.5 toolchain inventory onto verified X CLI counterparts.

``MAPPING`` is keyed by ``<group>/<name>`` from ``data/go_inventory.json`` and
maps to ``(status, x_tokens, note)`` tuples.  Every inventory key not listed
explicitly defaults to ``("gap", "", "")``.  ``covered`` is used only for
genuine existing X counterparts registered in ``x_cli_catalog.CATALOG``;
``non_goal`` carries an explicit out-of-scope reason note.
"""

from __future__ import annotations

import pathlib
import sys

if __package__ in (None, ""):
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import common

DEFAULT: tuple[str, str, str] = ("gap", "", "")


def _ng(note: str) -> tuple[str, str, str]:
    return ("non_goal", "", note)


def _covered(x: str, note: str = "") -> tuple[str, str, str]:
    return ("covered", x, note)


_OVERRIDES: dict[str, tuple[str, str, str]] = {
    # -- top-level commands ------------------------------------------------
    "go/build": _covered(
        "x build",
        "X 先把 .x 源码 lower 为 C23 再调用 C 编译器链接可执行文件，对应 go build 的编译+链接",
    ),
    "go/run": _covered(
        "x run",
        "X 编译到临时文件并运行；程序参数经 `--` 透传，对应 go run <pkg> [args...]",
    ),
    "go/version": _covered("x version", "打印工具链版本；`x --version` 为别名"),
    "go/env": _covered(
        "x env",
        "打印环境配置；调整：X 的 x env 输出 X 自身解析的 XROOT/XVERSION/XSTDLIB/XCACHE/XCC/XCFLAGS/XOS/XARCH/XTARGET",
    ),
    "go/bug": _ng("打开浏览器进入 Go 官方 issue 跟踪器，属于 Go 上游反馈流程，不是 X 工具链目标"),
    "go/get": _ng("从模块代理/VCS 下载依赖并改写 go.mod，属网络包注册表生态；X 自包含、不做依赖下载"),
    "go/install": _ng("工具链版本与 GOBIN 安装管理；X 用 x build -o 产出二进制，不提供全局安装管理器"),
    "go/telemetry": _ng("Go 遥测数据收集与上传；X 不采集遥测"),
    "go/tool": _ng("运行/管理 Go 自带工具链子工具；X 不分发 Go tool 子工具链（工具链管理为非目标）"),
    "go/clean": _covered(
        "x clean",
        "调整：go clean 删除构建/测试缓存与产物；x clean 删除解析后的 XCACHE 目录（--dry-run 只打印）",
    ),
    "go/doc": _covered(
        "x doc",
        "调整：go doc 打印包/符号文档；x doc 从单个 .x 文件的声明与注释生成 Markdown（--all 含未导出）",
    ),
    "go/fmt": _covered(
        "x fmt",
        "调整：go fmt 经 gofmt 格式化包源文件；x fmt 以规范风格格式化 .x 源码（-l/-w/-d/--check）",
    ),
    "go/list": _covered(
        "x list",
        "调整：go list 列举包及其元数据；x list 列出标准库模块或路径下的 .x 文件（支持 --json）",
    ),
    "go/test": _covered(
        "x test",
        "调整：go test 编译运行包测试；x test 发现并编译运行 *_test.x，比较 .out 与退出码（-v/-run/-k/-skip/-shuffle/-short/-json/-timeout/-count/-list/-failfast/-c/-o/-outputdir/-args/-exec/-fullpath/-x/-vet/-parallel/-p/-I）",
    ),
    "go/vet": _covered(
        "x vet",
        "调整：go vet 报告报告包中的可疑构造；x vet 对 .x 源做保守 AST 静态检查（支持 --json 与 -C <dir> 先切换工作目录；后者stage0 与 stage1 均实现）",
    ),
    "go/mod": _covered(
        "x mod",
        "调整：go mod 管理 go.mod 编辑/下载等；x mod init 创建 x.mod、x mod tidy 校验清单与前端可解析性（不联网）",
    ),
    "go/work": _covered(
        "x work",
        "调整：go work 管理 go.work 工作区；x work init/use 维护 x.work 的 use <dir> 列表",
    ),
    # -- options -----------------------------------------------------------
    "go build/-o": _covered(
        "x build -o",
        "X 的 -o 指定输出文件/目录，对应 go build -o output（其余 build 选项多数为缺口）",
    ),
    "go build/-json": _covered(
        "x build --json",
        "调整：go build -json 输出构建事件 JSON 流；X 的 --json/--message-format=json 输出统一诊断 JSON {ok, diagnostics}",
    ),
    "go build/-v": _covered(
        "x build -v",
        "调整：go build -v 打印正在编译的包名；x build -v/--verbose 打印 compile <file>: <C 编译器命令行>",
    ),
    "go build/-a": _covered(
        "x build -a",
        "调整：go build -a 强制重建已是最新的包；X 没有构建缓存，每次 x build 都重新调用 C 编译器，-a 接受并保持全量重建语义",
    ),
    "go build/-C": _covered(
        "x build -C / x run -C",
        "调整：go build -C dir 在运行命令前切换工作目录（相对路径在切换后解析，必须是首个标志）；x build/run -C <dir> 同样必须是首个命令选项（全局 -v/-q/--color 之后）、校验存在且为目录后立即 chdir，再解析输入文件/包模式、输出与其余相对路径并执行；缺失/非目录/重复/非首位报错退出 2（stage0 与 stage1 均实现）",
    ),
    "go build/-n": _covered(
        "x build -n",
        "调整：go build -n 打印构建命令但不运行；x build -n/--dry-run 在前端/代码生成后打印 C 编译器命令行，不执行也不写产物",
    ),
    "go build/-x": _covered(
        "x build -x",
        "调整：go build -x 打印执行的命令；x build -x 在执行前打印 C 编译器命令行",
    ),
    "go test/-run": _covered("x test -run", "按模式过滤测试：go test -run regexp 对应 x test -run <pattern>"),
    "go test/-skip": _covered(
        "x test -skip",
        "调整：go test -skip regexp 排除匹配测试（与 -run 联合使用）；x test -skip <pattern> 以子串匹配文件名/词干/模块名并排除匹配测试（在 -run 之后过滤，被跳过文件不编译）",
    ),
    "go test/-shuffle": _covered(
        "x test -shuffle",
        "调整：go test -shuffle off|on|N 随机化测试顺序；x test -shuffle <off|on|seed> 用固定 Park-Miller 种子确定性洗牌（on 取随机种子；非 --json 运行时首行打印 -test.shuffle <seed>，--json 增加 shuffle_seed；-list 按打乱后顺序输出路径且不打印种子行）",
    ),
    "go test/-short": _covered(
        "x test -short",
        "调整：go test -short 通过 testing.Short 缩短测试；X 无 testing 框架，x test -short 在测试子进程环境设置 X_TEST_SHORT=1（可覆盖继承值，其余环境保留），测试程序用 os.environment 读取",
    ),
    "go test/-c": _covered(
        "x test -c",
        "调整：go test -c 编译测试为 pkg.test 不运行；x test -c 将每个选中测试经 C 编译器编译为 <stem>.test(.exe)（默认当前目录），不执行也不比对 .out；--json 条目增加 output 字段",
    ),
    "go test/-o": _covered(
        "x test -o",
        "调整：go test -o 指定测试二进制输出路径；x test -o <path> 仅可与 -c 及单个选中测试同用（必须为文件路径，Windows 自动补 .exe；缺 -c、多测试或目录路径报错退出 2；不可与 -outputdir 同用）",
    ),
    "go test/-outputdir": _covered(
        "x test -outputdir",
        "调整：go test -outputdir 指定测试产物/剖析文件目录（默认当前目录）；x test -outputdir <dir>（及 -outputdir=<dir>）校验并在缺失时创建目录（已有同名文件或创建失败退出 2）；-c 时默认测试二进制写到该目录，多测试同名时按清洗后的相对路径词干消歧（a/same_test.x -> a_same_test.test(.exe)），仍碰撞退出 2；-o 不可与 -outputdir 同用；无 -c 的运行模式仍校验/创建目录，但 X 的测试二进制为临时文件并删除、不保留输出；stage0 与 stage1 均实现",
    ),
    "go test/-args": _covered(
        "x test -args",
        "调整：go test -args 将余下命令行传给测试二进制；x test -args 停止选项解析，把余下参数原样作为 argv 传给每个测试程序（可含 - 开头参数）",
    ),
    "go test/-exec": _covered(
        "x test -exec",
        "调整：go test -exec xprog 经包装程序运行测试二进制；x test -exec \"<prog> [args...]\" 按空格拆分命令（同 --cc），以 <prog> [args...] <test-exe> [test-args...] 执行",
    ),
    "go test/-fullpath": _covered(
        "x test -fullpath",
        "调整：go test -fullpath 在错误信息中显示完整文件名；x test -fullpath 把输出行、-list、verbose/-x 命令与 JSON file 字段中的显示路径转为绝对 POSIX 路径（仅显示变化，源码解析与过滤不变；stage0 与 stage1 均实现）",
    ),
    "go test/-x": _covered(
        "x test -x",
        "调整：Go 1.27.5 帮助注明 -x 已移除（仅作用于 go 命令执行）；x test -x 在执行前打印每个测试的 compile <file>: <C 编译器命令> 与 run <file>: <命令> 行，--json 条目在 message/output 之后增加 commands 数组（-v 仍额外打印捕获输出；stage0 与 stage1 均实现）",
    ),
    "go test/-vet": _covered(
        "x test -vet",
        "调整：go test -vet list 默认在测试前运行精选 go vet 检查；x test -vet off|list|all 复用 x vet 的解析期保守规则（默认 off；X 无精选子集，list 与 all 同义运行全部规则，off 禁用；任何诊断使测试在编译前失败退出 1，--json exit_code=-1；-list 不运行 vet，-c 仍先 vet；stage0 与 stage1 均实现）",
    ),
    "go test/-parallel": _covered(
        "x test -parallel",
        "调整：go test -parallel 限制单个测试二进制内 t.Parallel 测试函数并发；X 无 testing 包/t.Parallel，x test -parallel <n>（正整数，默认 1）限制同时编译/运行的测试程序数（C 编译器与测试进程并发启动，结果行与 JSON 条目保持选择顺序，-failfast 在一个测试完成后失败则停止启动新测试并等待已运行测试完成，支持 -c；stage0 与 stage1 均实现）",
    ),
    "go test/-p": _covered(
        "x test -p",
        "调整：go test -p 限制并行构建/运行测试的包数；x test 以单个测试程序为单位，-p <n> 为 -parallel <n> 的别名（也接受 -p=n / -parallel=n；默认 1；stage0 与 stage1 均实现）",
    ),
    "go test/-count": _covered("x test -count", "每测试重复次数：go test -count n 对应 x test -count <n>"),
    "go test/-json": _covered("x test --json", "调整：go test -json 输出测试事件流；x test --json 输出 {ok,total,passed,failed,tests} 摘要"),
    "go test/-timeout": _covered("x test -timeout", "单测试超时：go test -timeout d 对应 x test -timeout <seconds>"),
    "go test/-list": _covered("x test -list", "调整：go test -list regexp 列出匹配测试；x test -list 只列出匹配的测试路径"),
    "go test/-failfast": _covered(
        "x test -failfast",
        "调整：go test -failfast 在首个测试失败后不再启动新测试；x test -failfast 在首个失败后停止运行剩余测试（摘要仅计已运行测试）",
    ),
    "go test/-v": _covered("x test -v", "详细输出：go test -v 对应 x test -v/--verbose"),
    "go test/-bench": _covered(
        "x bench",
        "调整：go test -bench 运行包内基准函数；x bench 编译一次 X 程序后重复运行并统计墙钟耗时（非基准函数框架）",
    ),
    "go test/-benchtime": _covered(
        "x bench -n",
        "调整：go test -benchtime 指定基准时长/次数；x bench -n 指定运行次数（不解析 Go 的时长语法）",
    ),
    "go vet/-json": _covered("x vet --json", "调整：JSON 诊断输出；x vet --json 输出 {ok,diagnostics}"),
    "go vet/-C": _covered(
        "x vet -C",
        "调整：go vet -C dir 在运行前切换工作目录（必须是首个标志，相对路径与包模式在切换后解析）；x vet -C <dir> 同样必须是首个命令选项（全局 -v/-q/--color 之后）、校验存在且为目录后立即 chdir，再解析输入文件/包模式；缺失/非目录/重复/非首位报错退出 2（stage0 与 stage1 均实现）",
    ),
    "go doc/-all": _covered("x doc --all", "包含非导出项：go doc -all 对应 x doc --all"),
    "go doc/-u": _covered(
        "x doc --all",
        "调整：go doc -u 额外显示未导出符号文档；x doc --all 输出未导出声明（模块含 export 列表时默认仅输出导出项）",
    ),
    "go list/-json": _covered("x list --json", "调整：go list -json 输出包对象数组；x list --json 输出字符串数组"),
    "go env/-json": _covered(
        "x env --json / x env -json",
        "调整：go env -json 输出环境对象；x env --json（也可写作 -json）输出键按名称排序的扁平 JSON 对象，可跟 NAME 过滤；X 不提供 go env 的 shell 脚本模式",
    ),
    "go clean/-n": _covered(
        "x clean --dry-run / x clean -n",
        "调整：go clean -n 打印将执行的删除命令；x clean --dry-run（-n 别名）打印将删除的 XCACHE 路径",
    ),
    "go clean/-cache": _covered(
        "x clean",
        "调整：go clean -cache 清理 Go 构建缓存；x clean 清理 X 的 XCACHE（Go 的 testcache/modcache 无对应）",
    ),
    "go list/-m": _covered(
        "x list -m",
        "调整：go list -m 输出模块路径（--json 结构复杂）；x list -m 输出最近 x.mod 的模块路径，--json 输出 {path,dir,version}",
    ),
    # -- go.mod / go.work manifest directives ------------------------------
    "go.mod/module": _covered(
        "manifest x.mod module / x mod init",
        "调整：go.mod 的 module <path> 对应 x.mod 的 module <path>；x mod init 生成该指令",
    ),
    "go.mod/go": _covered(
        "manifest x.mod x",
        "调整：go.mod 的 go <version> 声明语言/工具链版本；x.mod 的 x <version> 声明 X 兼容版本（x mod init 写入 0.1.0）",
    ),
    "go.mod/require": _covered(
        "manifest x.mod require",
        "调整：X 零第三方依赖且无网络注册表；x.mod 的 require 只能解析到 x.work 列出的工作区模块或唯一 stdlib 模块名",
    ),
    "go.mod/exclude": _ng("X 自包含且零第三方依赖，没有需要排除的依赖版本条目，非目标"),
    "go.mod/replace": _ng("X 无外部依赖/版本选择图，不做依赖替换，非目标"),
    "go.mod/retract": _ng("retract 撤回已发布模块版本，属包注册表生态，非目标"),
    "go.mod/godebug": _ng("Go 运行时 GODEBUG 开关配置，X 运行时无对应，非目标"),
    "go.mod/tool": _ng("跟踪 Go 工具依赖（go tool），属工具链管理生态，非目标"),
    "go.mod/toolchain": _ng("Go 工具链版本选择/下载，属工具链管理，非目标"),
    "go.work/use": _covered(
        "manifest x.work use / x work use",
        "调整：go.work 的 use <dir> 对应 x.work 的 use <dir>；x work init/use 维护该列表",
    ),
    "go.work/replace": _ng("X 无外部依赖/版本选择图，不做工作区级依赖替换，非目标"),
    "go.work/toolchain": _ng("Go 工具链版本选择/下载，属工具链管理，非目标"),
    "go.work/godebug": _ng("Go 运行时 GODEBUG 开关配置，X 运行时无对应，非目标"),
    "go get/-t": _ng("随 go get 模块依赖下载非目标"),
    "go get/-u": _ng("随 go get 模块依赖下载与升级非目标"),
    "go get/-tool": _ng("向 go.mod 添加 tool 行并解析模块制品，随 go get 非目标"),
    "go get/-x": _ng("随 go get 模块依赖下载非目标"),
    "go tool/-n": _ng("随 go tool Go 子工具链管理非目标"),
    "go tool/-modfile": _ng("随 go tool Go 子工具链管理非目标"),
    "go tool/-C": _ng("随 go tool Go 子工具链管理非目标"),
    "go tool/-overlay": _ng("随 go tool Go 子工具链管理非目标"),
    "go tool/-modcacherw": _ng("随 go tool Go 子工具链管理非目标"),
    # -- environment variables --------------------------------------------
    "go env/CC": _covered(
        "env X_CC",
        "Go CC 指定 cgo 的 C 编译器；X 用 X_CC 指定生成 C 代码的 C 编译器（调整：名称与用途改为 X_CC）",
    ),
    # -- help topics -------------------------------------------------------
    "go topics/c": _ng("Go 与 C 互操作（cgo）说明，不在 X 语言与工具链目标内"),
    "go topics/goauth": _ng("GOAUTH 模块认证说明；X 不做网络模块认证"),
    "go topics/gopath": _ng("GOPATH 遗留工作区机制说明；X 使用自包含模块布局"),
    "go topics/goproxy": _ng("模块代理协议说明；X 不做网络模块代理/下载"),
    "go topics/module-auth": _ng("go.sum 校验和数据库认证说明；X 不做网络模块校验"),
    "go topics/private": _ng("私有模块下载配置说明；X 不做网络模块下载"),
    "go topics/vcs": _ng("GOVCS 版本控制命令配置说明；X 不做 VCS 依赖下载"),
}

_ENV_NON_GOAL_GROUPS: list[tuple[str, tuple[str, ...]]] = [
    (
        "cgo/C++/Fortran/pkg-config/gccgo 配套变量，不在 X 语言与工具链目标内",
        (
            "AR",
            "CGO_CFLAGS",
            "CGO_CFLAGS_ALLOW",
            "CGO_CFLAGS_DISALLOW",
            "CGO_CPPFLAGS",
            "CGO_CPPFLAGS_ALLOW",
            "CGO_CPPFLAGS_DISALLOW",
            "CGO_CXXFLAGS",
            "CGO_CXXFLAGS_ALLOW",
            "CGO_CXXFLAGS_DISALLOW",
            "CGO_ENABLED",
            "CGO_FFLAGS",
            "CGO_FFLAGS_ALLOW",
            "CGO_FFLAGS_DISALLOW",
            "CGO_LDFLAGS",
            "CGO_LDFLAGS_ALLOW",
            "CGO_LDFLAGS_DISALLOW",
            "CXX",
            "FC",
            "GCCGO",
            "GCCGOTOOLDIR",
            "PKG_CONFIG",
        ),
    ),
    (
        "Go 模块代理/校验和数据库/私有仓库认证/VCS 下载配置；X 自包含且不做网络模块获取",
        (
            "GOAUTH",
            "GIT_ALLOW_PROTOCOL",
            "GOINSECURE",
            "GOMODCACHE",
            "GONOPROXY",
            "GONOSUMDB",
            "GOPRIVATE",
            "GOPROXY",
            "GOSUMDB",
            "GOVCS",
        ),
    ),
    (
        "Go 自研后端的架构微调/ISA 级别；X 通过 --target/--cflags 交由外部 C 编译器处理",
        (
            "GO386",
            "GOAMD64",
            "GOARM",
            "GOARM64",
            "GOMIPS",
            "GOMIPS64",
            "GOPPC64",
            "GORISCV64",
            "GOWASM",
        ),
    ),
    (
        "Go 运行时/工具链实现专属开关或实验特性，不属于 X 工具链设计",
        ("GODEBUG", "GOEXPERIMENT", "GOFIPS140", "GO_EXTLINK_ENABLED", "GOCACHEPROG"),
    ),
    ("Go 遥测数据；X 不收集遥测", ("GOTELEMETRY", "GOTELEMETRYDIR")),
    (
        "go env 只读派生信息（不从环境读取），不是可配置的 X 环境变量",
        ("GOEXE", "GOGCCFLAGS", "GOHOSTARCH", "GOHOSTOS", "GOMOD", "GOTOOLDIR", "GOVERSION"),
    ),
    (
        "Go 工具链管理/安装非目标；X 用 x build -o 产出二进制",
        ("GOBIN", "GOTOOLCHAIN"),
    ),
    (
        "Go 历史模式/工作区布局；X 使用自包含模块布局（XROOT/X_STDLIB）",
        ("GO111MODULE", "GOPATH"),
    ),
    ("Go 覆盖率二进制约定目录；X 不生成也不消费 Go 覆盖率格式", ("GOCOVERDIR",)),
]

for _note, _names in _ENV_NON_GOAL_GROUPS:
    for _name in _names:
        _key = f"go env/{_name}"
        if _key in _OVERRIDES:
            raise SystemExit(f"duplicate mapping override for {_key}")
        _OVERRIDES[_key] = _ng(_note)


def _build_mapping() -> dict[str, tuple[str, str, str]]:
    inv = common.load_inventory("go")
    items = inv["items"]
    keys = [common.item_key(item) for item in items]
    if len(set(keys)) != len(keys):
        raise SystemExit("go inventory has duplicate group/name keys")
    known = set(keys)
    unknown = sorted(set(_OVERRIDES) - known)
    if unknown:
        raise SystemExit(f"map_go overrides not in inventory: {unknown[:10]}")
    mapping: dict[str, tuple[str, str, str]] = {}
    for key in keys:
        entry = _OVERRIDES.get(key, DEFAULT)
        if not isinstance(entry, tuple) or len(entry) != 3:
            raise SystemExit(f"bad mapping entry for {key}: {entry!r}")
        mapping[key] = entry
    return mapping


MAPPING: dict[str, tuple[str, str, str]] = _build_mapping()
