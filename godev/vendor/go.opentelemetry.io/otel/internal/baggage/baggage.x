// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

/*
Package baggage provides base types and functionality to store and retrieve
baggage in Go context. This package exists because the OpenTracing bridge to
OpenTelemetry needs to synchronize state whenever baggage for a context is
modified and that context contains an OpenTracing span. If it were not for
this need this package would not need to exist and the
`go.opentelemetry.io/otel/baggage` package would be the singular place where
W3C baggage is handled.
*/

module baggage

// List is the collection of baggage members. The W3C allows for duplicates,
// but OpenTelemetry does not, therefore, this is represented as a map.
export type List = {string: Item}

// Item is the value and metadata properties part of a list-member.
export struct Item {
    export value: string `json:"Value" xml:"Value,xdefault"`,
    export properties: [Property] `json:"Properties" xml:"Properties,xdefault"`,
}

// Property is a metadata entry for a list-member.
export struct Property {
    export key: string `json:"Key" xml:"Key,xdefault"`,
    export value: string `json:"Value" xml:"Value,xdefault"`,
    export has_value: boolean `json:"HasValue" xml:"HasValue,xdefault"`,
}
