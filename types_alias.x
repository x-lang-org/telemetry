// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module telemetry

import "golang.org/x/telemetry/internal/telemetry"

// An UploadConfig controls what data is uploaded.
export alias UploadConfig = telemetry::UploadConfig

export alias ProgramConfig = telemetry::ProgramConfig

export alias CounterConfig = telemetry::CounterConfig

// A Report is what's uploaded (or saved locally)
export alias Report = telemetry::Report

export alias ProgramReport = telemetry::ProgramReport
