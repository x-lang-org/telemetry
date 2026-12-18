/*
 *
 * Copyright 2018 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// This file contains exported variables/functions that are exported for testing
// only.
//
// An ideal way for this would be to put those in a *_test.go but in binarylog
// package. But this doesn't work with staticcheck with go module. Error was:
// "MdToMetadataProto not declared by package binarylog". This could be caused
// by the way staticcheck looks for files for a certain package, which doesn't
// support *_test.go files.
//
// Move those to binary_test.go when staticcheck is fixed.

module binarylog

// AllLogger is a logger that logs all headers/messages for all RPCs. It's
// for testing only.
export let all_logger = new_logger_from_config_string("*")
// MdToMetadataProto converts metadata to a binary logging proto message.
// It's for testing only.
export let md_to_metadata_proto_1 = md_to_metadata_proto
// AddrToProto converts an address to a binary logging proto message. It's
// for testing only.
export let addr_to_proto_1 = addr_to_proto
