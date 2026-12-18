// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module telemetry

// An UploadConfig controls what data is uploaded.
export struct UploadConfig {
    export goos: [string] `json:"GOOS" xml:"GOOS,xdefault"`,
    export goarch: [string] `json:"GOARCH" xml:"GOARCH,xdefault"`,
    export go_version: [string] `json:"GoVersion" xml:"GoVersion,xdefault"`,
    export sample_rate: float `json:"SampleRate" xml:"SampleRate,xdefault"`,
    export programs: [&ProgramConfig] `json:"Programs" xml:"Programs,xdefault"`,
}

export struct ProgramConfig {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export versions: [string] `json:"Versions" xml:"Versions,xdefault"`,
    export counters: [CounterConfig] `json:"Counters,omitempty" xml:"Counters,xdefault"`,
    export stacks: [CounterConfig] `json:"Stacks,omitempty" xml:"Stacks,xdefault"`,
}

export struct CounterConfig {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export rate: float `json:"Rate" xml:"Rate,xdefault"`,
    export depth: integer `json:"Depth,omitempty" xml:"Depth,xdefault"`,
}

// A Report is the weekly aggregate of counters.
export struct Report {
    export week: string `json:"Week" xml:"Week,xdefault"`,
    export last_week: string `json:"LastWeek" xml:"LastWeek,xdefault"`,
    export x: float `json:"X" xml:"X,xdefault"`,
    export programs: [&ProgramReport] `json:"Programs" xml:"Programs,xdefault"`,
    export config: string `json:"Config" xml:"Config,xdefault"`,
}

export struct ProgramReport {
    export program: string `json:"Program" xml:"Program,xdefault"`,
    export version: string `json:"Version" xml:"Version,xdefault"`,
    export go_version: string `json:"GoVersion" xml:"GoVersion,xdefault"`,
    export goos: string `json:"GOOS" xml:"GOOS,xdefault"`,
    export goarch: string `json:"GOARCH" xml:"GOARCH,xdefault"`,
    export counters: {string: int64} `json:"Counters" xml:"Counters,xdefault"`,
    export stacks: {string: int64} `json:"Stacks" xml:"Stacks,xdefault"`,
}
