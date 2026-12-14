// Copyright 2026 The X Language Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package syntax

import (
	"io/fs"
	"path/filepath"
	"strings"
	"testing"
)

func TestParseAllXStdlibFiles(t *testing.T) {
	// Walk ../../../../library relative to compiler-go/src/cmd/compile/internal/syntax
	libDir := filepath.Clean(filepath.Join("..", "..", "..", "..", "..", "..", "library"))
	var files []string
	err := filepath.WalkDir(libDir, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if !d.IsDir() && strings.HasSuffix(d.Name(), ".x") {
			files = append(files, path)
		}
		return nil
	})
	if err != nil {
		t.Fatalf("failed to walk library dir %s: %v", libDir, err)
	}
	if len(files) < 400 {
		t.Fatalf("expected >=400 .x files in %s, found %d", libDir, len(files))
	}

	failCount := 0
	for _, fn := range files {
		var fileErrs []string
		f, err := ParseFile(fn, func(e error) {
			fileErrs = append(fileErrs, e.Error())
		}, nil, 0)
		if err != nil || len(fileErrs) > 0 || f == nil || !f.IsXFile {
			failCount++
			if failCount <= 25 {
				t.Errorf("parse failed for %s: err=%v first=%v errs=%v", fn, err, err, fileErrs[:min(len(fileErrs), 3)])
			}
		}
	}
	t.Logf("Parsed %d .x files (%d failed)", len(files), failCount)
}
