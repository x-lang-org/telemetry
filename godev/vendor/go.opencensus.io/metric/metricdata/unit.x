// Copyright 2018, OpenCensus Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

module metricdata

// Unit is a string encoded according to the case-sensitive abbreviations from the
// Unified Code for Units of Measure: http://unitsofmeasure.org/ucum.html
export type UnitType = string

// Predefined units. To record against a unit not represented here, create your
// own Unit type constant from a string.
export const UNIT_DIMENSIONLESS: UnitType = "1"
export const UNIT_BYTES: UnitType = "By"
export const UNIT_MILLISECONDS: UnitType = "ms"
