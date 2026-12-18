/*
 *
 * Copyright 2014 gRPC authors.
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

module grpc

import compress.gzip
import context
import encoding.binary
import fmt
import io
import math
import strings
import sync
import time
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/encoding"
import "google.golang.org/grpc/encoding/proto"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/grpcutil"
import "google.golang.org/grpc/internal/transport"
import "google.golang.org/grpc/mem"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/peer" as peer_pkg
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"

function init() {
    internal::accept_compressors = accept_compressors
}

// Compressor defines the interface gRPC uses to compress a message.
//
// Deprecated: use package encoding.
export interface Compressor {
    function do(w: io::Writer, p: [byte]) -> Error
    function type() -> string
}

struct GzipCompressor {
    pool: sync::Pool,
}

// NewGZIPCompressor creates a Compressor based on GZIP.
//
// Deprecated: use package encoding/gzip.
export function new_gzip_compressor() -> Compressor {
    let (c, _) = new_gzip_compressor_with_level(gzip::DEFAULT_COMPRESSION)
    return c
}

// NewGZIPCompressorWithLevel is like NewGZIPCompressor but specifies the gzip compression level instead
// of assuming DefaultCompression.
//
// The error returned will be nil if the level is valid.
//
// Deprecated: use package encoding/gzip.
export function new_gzip_compressor_with_level(level: integer) -> (Compressor, Error) {
    if (level < gzip::DEFAULT_COMPRESSION) or (level > gzip::BEST_COMPRESSION) {
        return (nil, fmt::errorf("grpc: invalid compression level: %d", level))
    }
    return (&GzipCompressor { pool: sync::Pool { new: function() -> any {
        let (w, err) = gzip::new_writer_level(io::discard, level)
        if err != nil {
            panic(err)
        }
        return w
    } } }, nil)
}

export function (c: &GzipCompressor).do(w: io::Writer, p: [byte]) -> Error {
    let z = assert_as<&gzip::Writer>(c.pool.get())
    defer c.pool.put(z)
    z.reset(w)
    {
        let (_, err) = z.write(p)
        if err != nil {
            return err
        }
    }
    return z.close()
}

export function (c: &GzipCompressor).type() -> string {
    return "gzip"
}

// Decompressor defines the interface gRPC uses to decompress a message.
//
// Deprecated: use package encoding.
export interface Decompressor {
    function do(r: io::Reader) -> ([byte], Error)
    function type() -> string
}

struct GzipDecompressor {
    pool: sync::Pool,
}

// NewGZIPDecompressor creates a Decompressor based on GZIP.
//
// Deprecated: use package encoding/gzip.
export function new_gzip_decompressor() -> Decompressor {
    return &GzipDecompressor {}
}

export function (d: &GzipDecompressor).do(r: io::Reader) -> ([byte], Error) {
    return d.do_with_max_size(r, math::MAX_INT64)
}

// doWithMaxSize behaves like Do but caps the size of the decompressed
// payload at maxMessageSize+1 bytes. The Decompressor interface does not
// allow extra parameters, so callers inside the package type-assert to
// *gzipDecompressor to invoke this method directly. The +1 byte makes it
// possible for the caller to detect that the limit was exceeded and
// return ResourceExhausted instead of materializing an unbounded payload.
function (d: &GzipDecompressor).do_with_max_size(r: io::Reader, max_message_size: int64) -> ([byte], Error) {
    let mutable z: &gzip::Reader = nil
    when d.pool.get() is {
        nil => {
            let (new_z, err) = gzip::new_reader(r)
            if err != nil {
                return (nil, err)
            }
            z = new_z
        }
        &gzip::Reader as maybe_z => {
            z = maybe_z
            {
                let err_1 = z.reset(r)
                if err_1 != nil {
                    d.pool.put(z)
                    return (nil, err_1)
                }
            }
        }
    }
    defer function() {
        z.close()
        d.pool.put(z)
    }()
    let mutable src: io::Reader = z
    if max_message_size < math::MAX_INT64 {
        src = io::limit_reader(z, max_message_size + 1)
    }
    return io::read_all(src)
}

export function (d: &GzipDecompressor).type() -> string {
    return "gzip"
}

// callInfo contains all related configuration and information about an RPC.
struct CallInfo {
    compressor_name: string,
    fail_fast: boolean,
    max_receive_message_size: &integer,
    max_send_message_size: &integer,
    creds: credentials::PerRPCCredentials,
    content_subtype: string,
    codec: BaseCodec,
    max_retry_rpc_buffer_size: integer,
    authority: string,
    accepted_response_compressors: [string],
}

function accepted_compressor_allows(allowed: [string], name: string) -> boolean {
    if allowed == nil {
        return true
    }
    if (name == "") or (name == encoding::IDENTITY) {
        return true
    }
    for a in allowed {
        if a == name {
            return true
        }
    }
    return false
}

function default_call_info() -> &CallInfo {
    return &CallInfo { fail_fast: true, max_retry_rpc_buffer_size: 256 * 1024 }
}

function new_accepted_compression_config(names: [string]) -> ([string], Error) {
    if names.length() == 0 {
        return (nil, nil)
    }
    let mutable allowed: [string] = nil
    let mutable seen = ({string: struct {}})::with_capacity(names.length())
    for name in names {
        name = strings::trim_space(name)
        if (name == "") or (name == encoding::IDENTITY) {
            continue
        }
        if not grpcutil::is_compressor_name_registered(name) {
            return (nil, status::errorf(codes::INVALID_ARGUMENT, "grpc: compressor %q is not registered", name))
        }
        {
            let (_, dup) = seen[name]
            if dup {
                continue
            }
        }
        seen[name] = struct {} {}
        allowed = allowed.appending(name)
    }
    return (allowed, nil)
}

// CallOption configures a Call before it starts or extracts information from
// a Call after it completes.
export interface CallOption {
    private function before(&CallInfo) -> Error
    private function after(&CallInfo, &CsAttempt)
}

// EmptyCallOption does not alter the Call configuration.
// It can be embedded in another structure to carry satellite data for use
// by interceptors.
export struct EmptyCallOption {
}

function (self_recv: EmptyCallOption).before(_: &CallInfo) -> Error {
    return nil
}

function (self_recv: EmptyCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// StaticMethod returns a CallOption which specifies that a call is being made
// to a method that is static, which means the method is known at compile time
// and doesn't change at runtime. This can be used as a signal to stats plugins
// that this method is safe to include as a key to a measurement.
export function static_method() -> CallOption {
    return StaticMethodCallOption {}
}

// StaticMethodCallOption is a CallOption that specifies that a call comes
// from a static method.
export struct StaticMethodCallOption {
    export EmptyCallOption,
}

// Header returns a CallOptions that retrieves the header metadata
// for a unary RPC.
export function header(md: &metadata::MD) -> CallOption {
    return HeaderCallOption { header_addr: md }
}

// HeaderCallOption is a CallOption for collecting response header metadata.
// The metadata field will be populated *after* the RPC completes.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct HeaderCallOption {
    export header_addr: &metadata::MD `json:"HeaderAddr" xml:"HeaderAddr,xdefault"`,
}

function (o: HeaderCallOption).before(_: &CallInfo) -> Error {
    return nil
}

function (o: HeaderCallOption).after(_: &CallInfo, attempt: &CsAttempt) {
    (*o.header_addr, _) = attempt.transport_stream.header()
}

// Trailer returns a CallOptions that retrieves the trailer metadata
// for a unary RPC.
export function trailer(md: &metadata::MD) -> CallOption {
    return TrailerCallOption { trailer_addr: md }
}

// TrailerCallOption is a CallOption for collecting response trailer metadata.
// The metadata field will be populated *after* the RPC completes.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct TrailerCallOption {
    export trailer_addr: &metadata::MD `json:"TrailerAddr" xml:"TrailerAddr,xdefault"`,
}

function (o: TrailerCallOption).before(_: &CallInfo) -> Error {
    return nil
}

function (o: TrailerCallOption).after(_: &CallInfo, attempt: &CsAttempt) {
    *o.trailer_addr = attempt.transport_stream.trailer()
}

// Peer returns a CallOption that retrieves peer information for a unary RPC.
// The peer field will be populated *after* the RPC completes.
export function peer(p: &peer_pkg::Peer) -> CallOption {
    return PeerCallOption { peer_addr: p }
}

// PeerCallOption is a CallOption for collecting the identity of the remote
// peer. The peer field will be populated *after* the RPC completes.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct PeerCallOption {
    export peer_addr: &peer_pkg::Peer `json:"PeerAddr" xml:"PeerAddr,xdefault"`,
}

function (o: PeerCallOption).before(_: &CallInfo) -> Error {
    return nil
}

function (o: PeerCallOption).after(_: &CallInfo, attempt: &CsAttempt) {
    {
        let (x, ok) = peer_pkg::from_context(attempt.transport_stream.context())
        if ok {
            *o.peer_addr = *x
        }
    }
}

// WaitForReady configures the RPC's behavior when the client is in
// TRANSIENT_FAILURE, which occurs when all addresses fail to connect.  If
// waitForReady is false, the RPC will fail immediately.  Otherwise, the client
// will wait until a connection becomes available or the RPC's deadline is
// reached.
//
// By default, RPCs do not "wait for ready".
export function wait_for_ready(wait_for_ready_1: boolean) -> CallOption {
    return FailFastCallOption { fail_fast: not wait_for_ready_1 }
}

// FailFast is the opposite of WaitForReady.
//
// Deprecated: use WaitForReady.
export function fail_fast(fail_fast_1: boolean) -> CallOption {
    return FailFastCallOption { fail_fast: fail_fast_1 }
}

// FailFastCallOption is a CallOption for indicating whether an RPC should fail
// fast or not.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct FailFastCallOption {
    export fail_fast: boolean `json:"FailFast" xml:"FailFast,xdefault"`,
}

function (o: FailFastCallOption).before(mutable c: &CallInfo) -> Error {
    c.fail_fast = o.fail_fast
    return nil
}

function (o: FailFastCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// OnFinish returns a CallOption that configures a callback to be called when
// the call completes. The error passed to the callback is the status of the
// RPC, and may be nil. The onFinish callback provided will only be called once
// by gRPC. This is mainly used to be used by streaming interceptors, to be
// notified when the RPC completes along with information about the status of
// the RPC.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function on_finish(on_finish_1: (err: Error) -> unit) -> CallOption {
    return OnFinishCallOption { on_finish: on_finish_1 }
}

// OnFinishCallOption is CallOption that indicates a callback to be called when
// the call completes.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct OnFinishCallOption {
    export on_finish: (Error) -> unit `json:"OnFinish" xml:"OnFinish,xdefault"`,
}

function (o: OnFinishCallOption).before(_: &CallInfo) -> Error {
    return nil
}

function (o: OnFinishCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// MaxCallRecvMsgSize returns a CallOption which sets the maximum message size
// in bytes the client can receive. If this is not set, gRPC uses the default
// 4MB.
export function max_call_recv_msg_size(bytes: integer) -> CallOption {
    return MaxRecvMsgSizeCallOption { max_recv_msg_size: bytes }
}

// MaxRecvMsgSizeCallOption is a CallOption that indicates the maximum message
// size in bytes the client can receive.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct MaxRecvMsgSizeCallOption {
    export max_recv_msg_size: integer `json:"MaxRecvMsgSize" xml:"MaxRecvMsgSize,xdefault"`,
}

function (o: MaxRecvMsgSizeCallOption).before(mutable c: &CallInfo) -> Error {
    c.max_receive_message_size = &o.max_recv_msg_size
    return nil
}

function (o: MaxRecvMsgSizeCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// CallAuthority returns a CallOption that sets the HTTP/2 :authority header of
// an RPC to the specified value. When using CallAuthority, the credentials in
// use must implement the AuthorityValidator interface.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a later
// release.
export function call_authority(authority: string) -> CallOption {
    return AuthorityOverrideCallOption { authority: authority }
}

// AuthorityOverrideCallOption is a CallOption that indicates the HTTP/2
// :authority header value to use for the call.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a later
// release.
export struct AuthorityOverrideCallOption {
    export authority: string `json:"Authority" xml:"Authority,xdefault"`,
}

function (o: AuthorityOverrideCallOption).before(mutable c: &CallInfo) -> Error {
    c.authority = o.authority
    return nil
}

function (o: AuthorityOverrideCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// MaxCallSendMsgSize returns a CallOption which sets the maximum message size
// in bytes the client can send. If this is not set, gRPC uses the default
// `math.MaxInt32`.
export function max_call_send_msg_size(bytes: integer) -> CallOption {
    return MaxSendMsgSizeCallOption { max_send_msg_size: bytes }
}

// MaxSendMsgSizeCallOption is a CallOption that indicates the maximum message
// size in bytes the client can send.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct MaxSendMsgSizeCallOption {
    export max_send_msg_size: integer `json:"MaxSendMsgSize" xml:"MaxSendMsgSize,xdefault"`,
}

function (o: MaxSendMsgSizeCallOption).before(mutable c: &CallInfo) -> Error {
    c.max_send_message_size = &o.max_send_msg_size
    return nil
}

function (o: MaxSendMsgSizeCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// PerRPCCredentials returns a CallOption that sets credentials.PerRPCCredentials
// for a call.
export function per_rpc_credentials(creds_1: credentials::PerRPCCredentials) -> CallOption {
    return PerRPCCredsCallOption { creds: creds_1 }
}

// PerRPCCredsCallOption is a CallOption that indicates the per-RPC
// credentials to use for the call.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct PerRPCCredsCallOption {
    export creds: credentials::PerRPCCredentials `json:"Creds" xml:"Creds,xdefault"`,
}

function (o: PerRPCCredsCallOption).before(mutable c: &CallInfo) -> Error {
    c.creds = o.creds
    return nil
}

function (o: PerRPCCredsCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// UseCompressor returns a CallOption which sets the compressor used when
// sending the request.  If WithCompressor is also set, UseCompressor has
// higher priority.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function use_compressor(name: string) -> CallOption {
    return CompressorCallOption { compressor_type: name }
}

// CompressorCallOption is a CallOption that indicates the compressor to use.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct CompressorCallOption {
    export compressor_type: string `json:"CompressorType" xml:"CompressorType,xdefault"`,
}

function (o: CompressorCallOption).before(mutable c: &CallInfo) -> Error {
    c.compressor_name = o.compressor_type
    return nil
}

function (o: CompressorCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// acceptCompressors returns a CallOption that limits the compression algorithms
// advertised in the grpc-accept-encoding header for response messages.
// Compression algorithms not in the provided list will not be advertised, and
// responses compressed with non-listed algorithms will be rejected.
function accept_compressors(names: [string]...) -> CallOption {
    let cp = (nil as [string]).extend(names)
    return AcceptCompressorsCallOption { names: cp }
}

// acceptCompressorsCallOption is a CallOption that limits response compression.
struct AcceptCompressorsCallOption {
    names: [string],
}

function (o: AcceptCompressorsCallOption).before(mutable c: &CallInfo) -> Error {
    let (allowed, err) = new_accepted_compression_config(o.names)
    if err != nil {
        return err
    }
    c.accepted_response_compressors = allowed
    return nil
}

function (self_recv: AcceptCompressorsCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// CallContentSubtype returns a CallOption that will set the content-subtype
// for a call. For example, if content-subtype is "json", the Content-Type over
// the wire will be "application/grpc+json". The content-subtype is converted
// to lowercase before being included in Content-Type. See Content-Type on
// https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-HTTP2.md#requests for
// more details.
//
// If ForceCodec is not also used, the content-subtype will be used to look up
// the Codec to use in the registry controlled by RegisterCodec. See the
// documentation on RegisterCodec for details on registration. The lookup of
// content-subtype is case-insensitive. If no such Codec is found, the call
// will result in an error with code codes.Internal.
//
// If ForceCodec is also used, that Codec will be used for all request and
// response messages, with the content-subtype set to the given contentSubtype
// here for requests.
export function call_content_subtype(content_subtype: string) -> CallOption {
    return ContentSubtypeCallOption { content_subtype: strings::to_lower(content_subtype) }
}

// ContentSubtypeCallOption is a CallOption that indicates the content-subtype
// used for marshaling messages.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct ContentSubtypeCallOption {
    export content_subtype: string `json:"ContentSubtype" xml:"ContentSubtype,xdefault"`,
}

function (o: ContentSubtypeCallOption).before(mutable c: &CallInfo) -> Error {
    c.content_subtype = o.content_subtype
    return nil
}

function (o: ContentSubtypeCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// ForceCodec returns a CallOption that will set codec to be used for all
// request and response messages for a call. The result of calling Name() will
// be used as the content-subtype after converting to lowercase, unless
// CallContentSubtype is also used.
//
// See Content-Type on
// https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-HTTP2.md#requests for
// more details. Also see the documentation on RegisterCodec and
// CallContentSubtype for more details on the interaction between Codec and
// content-subtype.
//
// This function is provided for advanced users; prefer to use only
// CallContentSubtype to select a registered codec instead.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function force_codec(codec: encoding::Codec) -> CallOption {
    return ForceCodecCallOption { codec: codec }
}

// ForceCodecCallOption is a CallOption that indicates the codec used for
// marshaling messages.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct ForceCodecCallOption {
    export codec: encoding::Codec `json:"Codec" xml:"Codec,xdefault"`,
}

function (o: ForceCodecCallOption).before(mutable c: &CallInfo) -> Error {
    c.codec = new_codec_v1_bridge(o.codec)
    return nil
}

function (o: ForceCodecCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// ForceCodecV2 returns a CallOption that will set codec to be used for all
// request and response messages for a call. The result of calling Name() will
// be used as the content-subtype after converting to lowercase, unless
// CallContentSubtype is also used.
//
// See Content-Type on
// https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-HTTP2.md#requests for
// more details. Also see the documentation on RegisterCodec and
// CallContentSubtype for more details on the interaction between Codec and
// content-subtype.
//
// This function is provided for advanced users; prefer to use only
// CallContentSubtype to select a registered codec instead.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function force_codec_v2(codec: encoding::CodecV2) -> CallOption {
    return ForceCodecV2CallOption { codec_v2: codec }
}

// ForceCodecV2CallOption is a CallOption that indicates the codec used for
// marshaling messages.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct ForceCodecV2CallOption {
    export codec_v2: encoding::CodecV2 `json:"CodecV2" xml:"CodecV2,xdefault"`,
}

function (o: ForceCodecV2CallOption).before(mutable c: &CallInfo) -> Error {
    c.codec = o.codec_v2
    return nil
}

function (o: ForceCodecV2CallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// CallCustomCodec behaves like ForceCodec, but accepts a grpc.Codec instead of
// an encoding.Codec.
//
// Deprecated: use ForceCodec instead.
export function call_custom_codec(codec: Codec) -> CallOption {
    return CustomCodecCallOption { codec: codec }
}

// CustomCodecCallOption is a CallOption that indicates the codec used for
// marshaling messages.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct CustomCodecCallOption {
    export codec: Codec `json:"Codec" xml:"Codec,xdefault"`,
}

function (o: CustomCodecCallOption).before(mutable c: &CallInfo) -> Error {
    c.codec = new_codec_v0_bridge(o.codec)
    return nil
}

function (o: CustomCodecCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// MaxRetryRPCBufferSize returns a CallOption that limits the amount of memory
// used for buffering this RPC's requests for retry purposes.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function max_retry_rpc_buffer_size(bytes: integer) -> CallOption {
    return MaxRetryRPCBufferSizeCallOption { max_retry_rpc_buffer_size: bytes }
}

// MaxRetryRPCBufferSizeCallOption is a CallOption indicating the amount of
// memory to be used for caching this RPC for retry purposes.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct MaxRetryRPCBufferSizeCallOption {
    export max_retry_rpc_buffer_size: integer `json:"MaxRetryRPCBufferSize" xml:"MaxRetryRPCBufferSize,xdefault"`,
}

function (o: MaxRetryRPCBufferSizeCallOption).before(mutable c: &CallInfo) -> Error {
    c.max_retry_rpc_buffer_size = o.max_retry_rpc_buffer_size
    return nil
}

function (o: MaxRetryRPCBufferSizeCallOption).after(_: &CallInfo, _: &CsAttempt) {
}

// The format of the payload: compressed or not?
type PayloadFormat = uint8

const COMPRESSION_NONE: PayloadFormat = 0
const COMPRESSION_MADE: PayloadFormat = 1

function (pf: PayloadFormat).is_compressed() -> boolean {
    return pf == COMPRESSION_MADE
}

interface StreamReader {
    function read_message_header(header: [byte]) -> Error
    function read(n: integer) -> (mem::BufferSlice, Error)
}

// noCopy may be embedded into structs which must not be copied
// after the first use.
//
// See https://golang.org/issues/8005#issuecomment-190753527
// for details.
struct NoCopy {
}

export function (self_recv: &NoCopy).lock() {
}

export function (self_recv: &NoCopy).unlock() {
}

// parser reads complete gRPC messages from the underlying reader.
struct Parser {
    _: NoCopy,
    r: StreamReader,
    header: [byte; 5],
    buffer_pool: mem::BufferPool,
}

// recvMsg reads a complete gRPC message from the stream.
//
// It returns the message and its payload (compression/encoding)
// format. The caller owns the returned msg memory.
//
// If there is an error, possible values are:
//   - io.EOF, when no messages remain
//   - io.ErrUnexpectedEOF
//   - of type transport.ConnectionError
//   - an error from the status package
//
// No other error values or types must be returned, which also means
// that the underlying streamReader must not return an incompatible
// error.
function (p: &Parser).recv_msg_1(max_receive_message_size: integer) -> (PayloadFormat, mem::BufferSlice, Error) {
    let mutable err = p.r.read_message_header(p.header[..])
    if err != nil {
        return (0, nil, err)
    }
    let pf = (p.header[0] as PayloadFormat)
    let length = binary::big_endian.uint32(p.header[1..])
    if (length as int64) > (MAX_INT as int64) {
        return (0, nil, status::errorf(codes::RESOURCE_EXHAUSTED, "grpc: received message larger than max length allowed on current machine (%d vs. %d)", length, MAX_INT))
    }
    if (length as integer) > max_receive_message_size {
        return (0, nil, status::errorf(codes::RESOURCE_EXHAUSTED, "grpc: received message larger than max (%d vs. %d)", length, max_receive_message_size))
    }
    let (data, _tmp) = p.r.read((length as integer))
    err = _tmp
    if err != nil {
        if err == io::eof {
            err = io::err_unexpected_eof
        }
        return (0, nil, err)
    }
    return (pf, data, nil)
}

// encode serializes msg and returns a buffer containing the message, or an
// error if it is too large to be transmitted by grpc.  If msg is nil, it
// generates an empty message.
function encode(c: BaseCodec, msg: any) -> (mem::BufferSlice, Error) {
    if msg == nil {
        return (nil, nil)
    }
    let (b, err) = c.marshal(msg)
    if err != nil {
        return (nil, status::errorf(codes::INTERNAL, "grpc: error while marshaling: %v", err.error()))
    }
    {
        let buf_size = (b.len() as uint)
        if buf_size > math::MAX_UINT32 {
            b.free()
            return (nil, status::errorf(codes::RESOURCE_EXHAUSTED, "grpc: message too large (%d bytes)", buf_size))
        }
    }
    return (b, nil)
}

// compress returns the input bytes compressed by compressor or cp.
// If both compressors are nil, or if the message has zero length, returns nil,
// indicating no compression was done.
//
// TODO(dfawley): eliminate cp parameter by wrapping Compressor in an encoding.Compressor.
function compress(in: mem::BufferSlice, cp: Compressor, compressor: encoding::Compressor, pool: mem::BufferPool) -> (mem::BufferSlice, PayloadFormat, Error) {
    if ((compressor == nil) and (cp == nil)) or (in.len() == 0) {
        return (nil, COMPRESSION_NONE, nil)
    }
    let out: mem::BufferSlice = nil
    let w = mem::new_writer(&out, pool)
    let wrap_err = function(err: Error) -> Error {
        out.free()
        return status::errorf(codes::INTERNAL, "grpc: error while compressing: %v", err.error())
    }
    if compressor != nil {
        let (z, err_1) = compressor.compress(w)
        if err_1 != nil {
            return (nil, COMPRESSION_NONE, wrap_err(err_1))
        }
        for b in in {
            {
                let (_, err_2) = z.write(b.read_only_data())
                if err_2 != nil {
                    return (nil, COMPRESSION_NONE, wrap_err(err_2))
                }
            }
        }
        {
            let err_3 = z.close()
            if err_3 != nil {
                return (nil, COMPRESSION_NONE, wrap_err(err_3))
            }
        }
    } else {
        let buf = in.materialize_to_buffer(pool)
        defer buf.free()
        {
            let err_4 = cp.do(w, buf.read_only_data())
            if err_4 != nil {
                return (nil, COMPRESSION_NONE, wrap_err(err_4))
            }
        }
    }
    return (out, COMPRESSION_MADE, nil)
}

const PAYLOAD_LEN = 1
const SIZE_LEN = 4
const HEADER_LEN = PAYLOAD_LEN + SIZE_LEN

// msgHeader returns a 5-byte header for the message being transmitted and the
// payload, which is compData if non-nil or data otherwise.
function msg_header(data: mem::BufferSlice, comp_data: mem::BufferSlice, pf: PayloadFormat) -> ([byte], mem::BufferSlice) {
    let mutable hdr: [byte] = nil
    _ = hdr
    let mutable payload: mem::BufferSlice = nil
    _ = payload
    hdr = ([byte])::with_length(HEADER_LEN)
    hdr[0] = (pf as byte)
    let mutable length: uint32 = 0
    if pf.is_compressed() {
        length = (comp_data.len() as uint32)
        payload = comp_data
    } else {
        length = (data.len() as uint32)
        payload = data
    }
    binary::big_endian.put_uint32(hdr[PAYLOAD_LEN..], length)
    return (hdr, payload)
}

function out_payload(client: boolean, msg: any, data_length: integer, payload_length: integer, t: time::Time) -> &stats::OutPayload {
    return &stats::OutPayload { client: client, payload: msg, length: data_length, wire_length: payload_length + HEADER_LEN, compressed_length: payload_length, sent_time: t }
}

function check_recv_payload(pf: PayloadFormat, recv_compress: string, have_compressor: boolean, is_server: boolean) -> &status::Status {
    when pf is {
        COMPRESSION_NONE => {
        }
        COMPRESSION_MADE => {
            if (recv_compress == "") or (recv_compress == encoding::IDENTITY) {
                return status::new(codes::INTERNAL, "grpc: compressed flag set with identity or empty encoding")
            }
            if not have_compressor {
                if is_server {
                    return status::newf(codes::UNIMPLEMENTED, "grpc: Decompressor is not installed for grpc-encoding %q", recv_compress)
                }
                return status::newf(codes::INTERNAL, "grpc: Decompressor is not installed for grpc-encoding %q", recv_compress)
            }
        }
        _ => {
            return status::newf(codes::INTERNAL, "grpc: received unexpected payload format %d", pf)
        }
    }
    return nil
}

struct PayloadInfo {
    compressed_length: integer,
    uncompressed_bytes: mem::BufferSlice,
}

function (p: &PayloadInfo).free() {
    if (p != nil) and (p.uncompressed_bytes != nil) {
        p.uncompressed_bytes.free()
    }
}

// recvAndDecompress reads a message from the stream, decompressing it if necessary.
//
// Cancelling the returned cancel function releases the buffer back to the pool. So the caller should cancel as soon as
// the buffer is no longer needed.
// TODO: Refactor this function to reduce the number of arguments.
// See: https://google.github.io/styleguide/go/best-practices.html#function-argument-lists
function recv_and_decompress(p: &Parser, s: RecvCompressor, dc: Decompressor, max_receive_message_size: integer, mutable pay_info: &PayloadInfo, compressor: encoding::Compressor, is_server: boolean) -> (mem::BufferSlice, Error) {
    let mutable out: mem::BufferSlice = nil
    let mutable err: Error = nil
    function() {
        let (pf, compressed, _tmp) = p.recv_msg_1(max_receive_message_size)
        err = _tmp
        if err != nil {
            (out, err) = (nil, err)
            return
        }
        let compressed_length = compressed.len()
        {
            let st = check_recv_payload(pf, s.recv_compress(), (compressor != nil) or (dc != nil), is_server)
            if st != nil {
                compressed.free()
                (out, err) = (nil, st.err())
                return
            }
        }
        if pf.is_compressed() {
            defer compressed.free()
            (out, err) = decompress(compressor, compressed, dc, max_receive_message_size, p.buffer_pool)
            if err != nil {
                (out, err) = (nil, err)
                return
            }
        } else {
            out = compressed
        }
        if pay_info != nil {
            pay_info.compressed_length = compressed_length
            out.ref()
            pay_info.uncompressed_bytes = out
        }
        (out, err) = (out, nil)
        return
    }()
    return (out, err)
}

// decompress processes the given data by decompressing it using either
// a custom decompressor or a standard compressor. If a custom decompressor
// is provided, it takes precedence. The function validates that
// the decompressed data does not exceed the specified maximum size and returns
// an error if this limit is exceeded. On success, it returns the decompressed
// data. Otherwise, it returns an error if decompression fails or the data
// exceeds the size limit.
function decompress(compressor: encoding::Compressor, d: mem::BufferSlice, dc: Decompressor, max_receive_message_size: integer, pool: mem::BufferPool) -> (mem::BufferSlice, Error) {
    if dc != nil {
        let r = d.reader()
        let mutable uncompressed: [byte] = nil
        let mutable err: Error = nil
        {
            let (gd, ok) = try_as<&GzipDecompressor>(dc)
            if ok {
                (uncompressed, err) = gd.do_with_max_size(r, (max_receive_message_size as int64))
            } else {
                (uncompressed, err) = dc.do(r)
            }
        }
        if err != nil {
            r.close()
            return (nil, status::errorf(codes::INTERNAL, "grpc: failed to decompress the received message: %v", err))
        }
        if uncompressed.length() > max_receive_message_size {
            r.close()
            return (nil, status::errorf(codes::RESOURCE_EXHAUSTED, "grpc: message after decompression larger than max (%d vs. %d)", uncompressed.length(), max_receive_message_size))
        }
        return (mem::BufferSlice { (uncompressed as mem::SliceBuffer) }, nil)
    }
    if compressor != nil {
        let r_1 = d.reader()
        let (mutable dc_reader, mutable err_1) = compressor.decompress(r_1)
        if err_1 != nil {
            r_1.close()
            return (nil, status::errorf(codes::INTERNAL, "grpc: failed to decompress the message: %v", err_1))
        }
        {
            let (closer, ok_1) = try_as<io::Closer>(dc_reader)
            if ok_1 {
                defer closer.close()
            }
        }
        {
            let limit = (max_receive_message_size as int64)
            if limit < math::MAX_INT64 {
                dc_reader = io::limit_reader(dc_reader, limit + 1)
            }
        }
        let (out, _tmp) = mem::read_all(dc_reader, pool)
        err_1 = _tmp
        if err_1 != nil {
            r_1.close()
            out.free()
            return (nil, status::errorf(codes::INTERNAL, "grpc: failed to read decompressed data: %v", err_1))
        }
        if out.len() > max_receive_message_size {
            r_1.close()
            out.free()
            return (nil, status::errorf(codes::RESOURCE_EXHAUSTED, "grpc: received message after decompression larger than max %d", max_receive_message_size))
        }
        return (out, nil)
    }
    return (nil, status::errorf(codes::INTERNAL, "grpc: no decompressor available for compressed payload"))
}

interface RecvCompressor {
    function recv_compress() -> string
}

// For the two compressor parameters, both should not be set, but if they are,
// dc takes precedence over compressor.
// TODO(dfawley): wrap the old compressor/decompressor using the new API?
function recv(p: &Parser, c: BaseCodec, s: RecvCompressor, dc: Decompressor, m: any, max_receive_message_size: integer, pay_info: &PayloadInfo, compressor: encoding::Compressor, is_server: boolean) -> Error {
    let (data, err) = recv_and_decompress(p, s, dc, max_receive_message_size, pay_info, compressor, is_server)
    if err != nil {
        return err
    }
    defer data.free()
    {
        let err_1 = c.unmarshal(data, m)
        if err_1 != nil {
            return status::errorf(codes::INTERNAL, "grpc: failed to unmarshal the received message: %v", err_1)
        }
    }
    return nil
}

// Information about RPC
struct RpcInfo {
    failfast: boolean,
    preloader_info: CompressorInfo,
}

// Information about Preloader
// Responsible for storing codec, and compressors
// If stream (s) has  context s.Context which stores rpcInfo that has non nil
// pointers to codec, and compressors, then we can use preparedMsg for Async message prep
// and reuse marshalled bytes
struct CompressorInfo {
    codec: BaseCodec,
    cp: Compressor,
    comp: encoding::Compressor,
}

struct RpcInfoContextKey {
}

function new_context_with_rpc_info(ctx: context::Context, failfast: boolean, codec: BaseCodec, cp: Compressor, comp: encoding::Compressor) -> context::Context {
    return context::with_value(ctx, RpcInfoContextKey {}, &RpcInfo { failfast: failfast, preloader_info: CompressorInfo { codec: codec, cp: cp, comp: comp } })
}

function rpc_info_from_context(ctx: context::Context) -> (&RpcInfo, boolean) {
    let mutable s: &RpcInfo = nil
    _ = s
    let mutable ok: boolean = false
    _ = ok
    (s, ok) = assert_as<&RpcInfo>(ctx.value(RpcInfoContextKey {}))
    return (s, ok)
}

// Code returns the error code for err if it was produced by the rpc system.
// Otherwise, it returns codes.Unknown.
//
// Deprecated: use status.Code instead.
export function code(err: Error) -> codes::Code {
    return status::code(err)
}

// ErrorDesc returns the error description of err if it was produced by the rpc system.
// Otherwise, it returns err.Error() or empty string when err is nil.
//
// Deprecated: use status.Convert and Message method instead.
export function error_desc(err: Error) -> string {
    return status::convert(err).message()
}

// Errorf returns an error containing an error code and a description;
// Errorf returns nil if c is OK.
//
// Deprecated: use status.Errorf instead.
export function errorf(c: codes::Code, format: string, a: [any]...) -> Error {
    return status::errorf(c, format, a...)
}

let err_context_canceled = status::error_val(codes::CANCELED, context::canceled.error())

let err_context_deadline = status::error_val(codes::DEADLINE_EXCEEDED, context::deadline_exceeded.error())

// toRPCErr converts an error into an error from the status package.
function to_rpc_err(err: Error) -> Error {
    when err is {
        nil | io::eof => {
            return err
        }
        context::deadline_exceeded => {
            return err_context_deadline
        }
        context::canceled => {
            return err_context_canceled
        }
        io::err_unexpected_eof => {
            return status::error_val(codes::INTERNAL, err.error())
        }
    }
    when err is {
        transport::ConnectionError as e => {
            return status::error_val(codes::UNAVAILABLE, e.desc)
        }
        &transport::NewStreamError as e => {
            return to_rpc_err(e.err)
        }
    }
    {
        let (_, ok) = status::from_error(err)
        if ok {
            return err
        }
    }
    return status::error_val(codes::UNKNOWN, err.error())
}

// setCallInfoCodec should only be called after CallOptions have been applied.
function set_call_info_codec(mutable c: &CallInfo) -> Error {
    if c.codec != nil {
        if c.content_subtype == "" {
            {
                let (ec, ok) = try_as<encoding::CodecV2>(c.codec)
                if ok {
                    c.content_subtype = strings::to_lower(ec.name())
                }
            }
        }
        return nil
    }
    if c.content_subtype == "" {
        c.codec = get_codec(proto::NAME)
        return nil
    }
    c.codec = get_codec(c.content_subtype)
    if c.codec == nil {
        return status::errorf(codes::INTERNAL, "no codec registered for content-subtype %s", c.content_subtype)
    }
    return nil
}

// The SupportPackageIsVersion variables are referenced from generated protocol
// buffer files to ensure compatibility with the gRPC version used.  The latest
// support package version is 9.
//
// Older versions are kept for compatibility.
//
// These constants should not be referenced from any other code.
export const SUPPORT_PACKAGE_IS_VERSION3 = true
export const SUPPORT_PACKAGE_IS_VERSION4 = true
export const SUPPORT_PACKAGE_IS_VERSION5 = true
export const SUPPORT_PACKAGE_IS_VERSION6 = true
export const SUPPORT_PACKAGE_IS_VERSION7 = true
export const SUPPORT_PACKAGE_IS_VERSION8 = true
export const SUPPORT_PACKAGE_IS_VERSION9 = true

const GRPC_UA = "grpc-go/" + VERSION
