// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module chartconfig_test

import reflect
import testing
import "golang.org/x/telemetry/internal/chartconfig"

export function test_load(t: &testing::T) {
    {
        let (_, err) = chartconfig::load()
        if err != nil {
            t.errorf("Load() failed: %v", err)
        }
    }
}

export function test_parse(t: &testing::T) {
    let tests = ([struct { name: string, input: string, want: [chartconfig::ChartConfig] }]) { struct { name: string, input: string, want: [chartconfig::ChartConfig] } { name: "empty", input: "", want: nil }, struct { name: string, input: string, want: [chartconfig::ChartConfig] } { name: "single field", input: "title: A", want: ([chartconfig::ChartConfig]) { chartconfig::ChartConfig { title: "A" } } }, struct { name: string, input: string, want: [chartconfig::ChartConfig] } { name: "basic", input: "\ntitle: A\ndescription: B\ntype: C\nprogram: D\ncounter: E\nissue: F1\nissue: F2\ndepth: 2\nerror: 0.1\nversion: v2.0.0\n", want: ([chartconfig::ChartConfig]) { chartconfig::ChartConfig { title: "A", description: "B", type: "C", program: "D", counter: "E", issue: ([string]) { "F1", "F2" }, depth: 2, error: 0.1, version: "v2.0.0" } } }, struct { name: string, input: string, want: [chartconfig::ChartConfig] } { name: "partial", input: "\ntitle: A\ndescription: B\n", want: ([chartconfig::ChartConfig]) { chartconfig::ChartConfig { title: "A", description: "B" } } }, struct { name: string, input: string, want: [chartconfig::ChartConfig] } { name: "comments and whitespace", input: "\n# A comment\ntitle: A # a line comment\n\n# Another comment\n\ndescription: B\n\n\n", want: ([chartconfig::ChartConfig]) { chartconfig::ChartConfig { title: "A", description: "B" } } }, struct { name: string, input: string, want: [chartconfig::ChartConfig] } { name: "multi-record", input: "\n# Empty records are skipped\n---\ntitle: A\ndescription: B\n\n---\n\ntitle: C\ndescription: D\n", want: ([chartconfig::ChartConfig]) { chartconfig::ChartConfig { title: "A", description: "B" }, chartconfig::ChartConfig { title: "C", description: "D" } } }, struct { name: string, input: string, want: [chartconfig::ChartConfig] } { name: "example", input: "\ntitle: Editor Distribution\ncounter: gopls/editor:{emacs,vim,vscode,other}\ndescription: measure editor distribution for gopls users.\ntype: partition\nissue: TBD\nprogram: golang.org/x/tools/gopls\n", want: ([chartconfig::ChartConfig]) { chartconfig::ChartConfig { title: "Editor Distribution", description: "measure editor distribution for gopls users.", counter: "gopls/editor:{emacs,vim,vscode,other}", type: "partition", issue: ([string]) { "TBD" }, program: "golang.org/x/tools/gopls" } } }, struct { name: string, input: string, want: [chartconfig::ChartConfig] } { name: "multiline counter field", input: "\ncounter: foo:{\n\tbar,\n    baz\n}\n", want: ([chartconfig::ChartConfig]) { chartconfig::ChartConfig { counter: "foo:{bar,baz}" } } }, struct { name: string, input: string, want: [chartconfig::ChartConfig] } { name: "multiline counter field with braces immediately next to text", input: "\ncounter: foo:{bar,\n baz}\n", want: ([chartconfig::ChartConfig]) { chartconfig::ChartConfig { counter: "foo:{bar,baz}" } } } }
    for test in tests {
        t.run(test.name, function(t_1: &testing::T) {
            let (got, err) = chartconfig::parse((test.input as [byte]))
            if err != nil {
                t_1.fatalf("Parse(...) failed: %v", err)
            }
            if got.length() != test.want.length() {
                t_1.fatalf("Parse(...) returned %d records, want %d", got.length(), test.want.length())
            }
            for (i, got_1) in got {
                let want = test.want[i]
                if not reflect::deep_equal(got_1, want) {
                    t_1.errorf("Parse(...): record %d = %#v, want %#v", i, got_1, want)
                }
            }
        })
    }
}

export function test_parse_errors(t: &testing::T) {
    let tests = ([struct { name: string, input: string }]) { struct { name: string, input: string } { name: "leading space", input: "\n title: foo\n" }, struct { name: string, input: string } { name: "unknown key", input: "\nfoo: bar\n" }, struct { name: string, input: string } { name: "bad separator", input: "\ntitle: foo\n--- # comments aren't allowed after separators\ntitle: bar\n" }, struct { name: string, input: string } { name: "invalid depth", input: "\ndepth: notanint\n" }, struct { name: string, input: string } { name: "open curly brace not in counter field", input: "\ntitle: {\n" }, struct { name: string, input: string } { name: "close curly brace not in counter field", input: "\ntitle: }\n" }, struct { name: string, input: string } { name: "end of record within multiline counter field", input: "\ncounter: foo{\n  bar\n---\ntitle: baz\n" }, struct { name: string, input: string } { name: "end of file within multiline counter field", input: "\ncounter: foo{\n  bar\n" }, struct { name: string, input: string } { name: "close curly before open curly", input: "\ncounter: }foo{\n  bar\n}" }, struct { name: string, input: string } { name: "open curly after close curly", input: "\ncounter: foo{\n  bar\n} {" }, struct { name: string, input: string } { name: "open curly after open curly same line", input: "\ncounter: foo{{\n  bar\n}" }, struct { name: string, input: string } { name: "open curly after open curly different line", input: "\ncounter: foo{\n  {bar\n}" }, struct { name: string, input: string } { name: "close curly after close curly", input: "\ncounter: foo{\n  bar\n} }" }, struct { name: string, input: string } { name: "comma right before close curly", input: "\ncounter: foo{\n  bar,\n  baz,\n} }" } }
    for test in tests {
        t.run(test.name, function(t_1: &testing::T) {
            let (_, err) = chartconfig::parse((test.input as [byte]))
            if err == nil {
                t_1.fatalf("Parse(...) succeeded unexpectedly")
            }
        })
    }
}
