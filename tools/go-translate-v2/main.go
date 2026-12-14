package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"sort"
	"strings"
	"sync"
	"time"
)

func main() {
	goSrc := flag.String("go-src", "../../third_party/reference/go-src/go/src", "path to Go src/")
	outDir := flag.String("out", "../../library", "output directory (sole stdlib root)")
	pkgFlag := flag.String("pkg", "", "comma-separated list of Go packages to translate")
	allFlag := flag.Bool("all", false, "translate all discovered Go stdlib packages")
	workers := flag.Int("workers", runtime.NumCPU(), "parallel worker goroutines")
	coverage := flag.Bool("coverage", true, "write COVERAGE.md summary")
	flag.Parse()

	if !*allFlag && *pkgFlag == "" {
		fmt.Fprintln(os.Stderr, "must specify --all or --pkg <pkg1,pkg2>")
		os.Exit(2)
	}

	start := time.Now()
	var pkgs []string
	if *allFlag {
		var err error
		pkgs, err = DiscoverPackages(*goSrc)
		if err != nil {
			fmt.Fprintf(os.Stderr, "discover packages failed: %v\n", err)
			os.Exit(1)
		}
	} else {
		for _, p := range strings.Split(*pkgFlag, ",") {
			p = strings.TrimSpace(p)
			if p != "" {
				pkgs = append(pkgs, p)
			}
		}
	}

	loaders := make([]*PlatformLoader, len(TargetMatrix))
	for i, tgt := range TargetMatrix {
		loaders[i] = NewPlatformLoader(*goSrc, tgt)
	}

	type pkgResult struct {
		pkg      string
		decls    int
		platCnt  int
		asmCnt   int
		err      error
		outPath  string
	}

	results := make([]pkgResult, len(pkgs))
	jobs := make(chan int, len(pkgs))
	for i := range pkgs {
		jobs <- i
	}
	close(jobs)

	nWorkers := *workers
	if nWorkers < 1 {
		nWorkers = 1
	}
	var wg sync.WaitGroup
	for w := 0; w < nWorkers; w++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for idx := range jobs {
				pkg := pkgs[idx]
				allLoaded := &LoadedPackageAll{
					GoPkg:     pkg,
					Platforms: make([]*LoadedPlatformPkg, 0, len(loaders)),
				}
				for _, ldr := range loaders {
					lp, err := ldr.LoadPackage(pkg, nil)
					if err == nil && lp != nil {
						allLoaded.Platforms = append(allLoaded.Platforms, lp)
					}
				}
				if len(allLoaded.Platforms) == 0 {
					results[idx] = pkgResult{pkg: pkg, err: fmt.Errorf("failed on all platforms")}
					continue
				}
				mod := LowerPackage(allLoaded)
				RunPasses(mod)
				src := PrintModule(mod)
				outPath := OutputPath(*outDir, pkg)
				if err := os.MkdirAll(filepath.Dir(outPath), 0o755); err != nil {
					results[idx] = pkgResult{pkg: pkg, err: err}
					continue
				}
				if err := os.WriteFile(outPath, []byte(src), 0o644); err != nil {
					results[idx] = pkgResult{pkg: pkg, err: err}
					continue
				}
				results[idx] = pkgResult{
					pkg:     pkg,
					decls:   mod.DeclCount,
					platCnt: mod.PlatformCnt,
					asmCnt:  mod.AsmCount,
					outPath: outPath,
				}
			}
		}()
	}
	wg.Wait()

	okCount := 0
	errCount := 0
	totalDecls := 0
	totalPlats := 0
	totalAsm := 0
	for _, r := range results {
		if r.err != nil {
			errCount++
			fmt.Fprintf(os.Stderr, "ERR %s: %v\n", r.pkg, r.err)
		} else {
			okCount++
			totalDecls += r.decls
			totalPlats += r.platCnt
			totalAsm += r.asmCnt
		}
	}

	if *coverage && *allFlag {
		sort.Slice(results, func(i, j int) bool { return results[i].pkg < results[j].pkg })
		var cb strings.Builder
		cb.WriteString("# X 标准库翻译统计（Go Typed AST）\n\n")
		cb.WriteString("源：`third_party/reference/go-src/go/src` (go1.27.5)，由 `tools/go-translate-v2` 生成至 `library/`。\n\n")
		cb.WriteString("| 指标 | 数值 |\n|---|---|\n")
		cb.WriteString(fmt.Sprintf("| 翻译包总数 | %d |\n", okCount))
		cb.WriteString(fmt.Sprintf("| 失败包数 | %d |\n", errCount))
		cb.WriteString(fmt.Sprintf("| 声明总数 | %d |\n", totalDecls))
		cb.WriteString(fmt.Sprintf("| 平台变体块 | %d |\n", totalPlats))
		cb.WriteString(fmt.Sprintf("| 关联汇编文件 | %d |\n", totalAsm))
		cb.WriteString("\n## 按包\n\n| 包 | 声明 | 平台块 | 汇编 |\n|---|---|---|---|\n")
		for _, r := range results {
			if r.err == nil {
				cb.WriteString(fmt.Sprintf("| `%s` | %d | %d | %d |\n", r.pkg, r.decls, r.platCnt, r.asmCnt))
			}
		}
		_ = os.WriteFile(filepath.Join(*outDir, "COVERAGE.md"), []byte(cb.String()), 0o644)
	}

	fmt.Printf("Done in %s: %d packages ok, %d errors, %d declarations\n",
		time.Since(start).Round(time.Millisecond), okCount, errCount, totalDecls)
	if errCount > 0 {
		os.Exit(1)
	}
}
