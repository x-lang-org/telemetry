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

module trace

// Status codes for use with Span.SetStatus. These correspond to the status
// codes used by gRPC defined here: https://github.com/googleapis/googleapis/blob/master/google/rpc/code.proto
export const STATUS_CODE_OK = 0
export const STATUS_CODE_CANCELLED = 1
export const STATUS_CODE_UNKNOWN = 2
export const STATUS_CODE_INVALID_ARGUMENT = 3
export const STATUS_CODE_DEADLINE_EXCEEDED = 4
export const STATUS_CODE_NOT_FOUND = 5
export const STATUS_CODE_ALREADY_EXISTS = 6
export const STATUS_CODE_PERMISSION_DENIED = 7
export const STATUS_CODE_RESOURCE_EXHAUSTED = 8
export const STATUS_CODE_FAILED_PRECONDITION = 9
export const STATUS_CODE_ABORTED = 10
export const STATUS_CODE_OUT_OF_RANGE = 11
export const STATUS_CODE_UNIMPLEMENTED = 12
export const STATUS_CODE_INTERNAL = 13
export const STATUS_CODE_UNAVAILABLE = 14
export const STATUS_CODE_DATA_LOSS = 15
export const STATUS_CODE_UNAUTHENTICATED = 16
