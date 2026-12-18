// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module counter

import bytes
import errors
import fmt
import math.rand
import os
import path
import path.filepath
import runtime
import runtime.debug
import sync
import sync.atomic
import time
import unsafe
import "golang.org/x/telemetry/internal/mmap"
import "golang.org/x/telemetry/internal/telemetry"

// A file is a counter file.
struct File_1 {
    counters: atomic::Pointer<Counter>,
    end: Counter,
    mu: sync::Mutex,
    build_info: &debug::BuildInfo,
    time_begin: time::Time,
    time_end: time::Time,
    err: Error,
    current: atomic::Pointer<MappedFile>,
}

let mutable default_file: File_1

// register ensures that the counter c is registered with the file.
function (f: &File_1).register(c: &Counter) {
    debug_printf("register %s %p\n", c.name(), c)
    let mutable wrote_next = false
    while wrote_next or (c.next.load() == nil) {
        let head = f.counters.load()
        let mutable next = head
        if next == nil {
            next = &f.end
        }
        debug_printf("register %s next %p\n", c.name(), next)
        if not wrote_next {
            if not c.next.compare_and_swap(nil, next) {
                debug_printf("register %s cas failed %p\n", c.name(), c.next.load())
                continue
            }
            wrote_next = true
        } else {
            c.next.store(next)
        }
        if f.counters.compare_and_swap(head, c) {
            debug_printf("registered %s %p\n", c.name(), f.counters.load())
            return
        }
        debug_printf("register %s cas2 failed %p %p\n", c.name(), f.counters.load(), head)
    }
}

// invalidateCounters marks as invalid all the pointers
// held by f's counters and then refreshes them.
//
// invalidateCounters cannot be called while holding f.mu,
// because a counter refresh may call f.lookup.
function (f: &File_1).invalidate_counters() {
    {
        let head = f.counters.load()
        if head != nil {
            {
                let mutable c = head
                while c != &f.end {
                    c.invalidate()
                    c = c.next.load()
                }
            }
            {
                let mutable c_1 = head
                while c_1 != &f.end {
                    c_1.refresh()
                    c_1 = c_1.next.load()
                }
            }
        }
    }
}

// lookup looks up the counter with the given name in the file,
// allocating it if needed, and returns a pointer to the atomic.Uint64
// containing the counter data.
// If the file has not been opened yet, lookup returns nil.
function (f: &File_1).lookup(name: string) -> CounterPtr {
    let current = f.current.load()
    if current == nil {
        debug_printf("lookup %s - no mapped file\n", name)
        return CounterPtr {}
    }
    let ptr = f.new_counter(name)
    if ptr == nil {
        return CounterPtr {}
    }
    return CounterPtr { m: current, count: ptr }
}

// ErrDisabled is the error returned when telemetry is disabled.
export let err_disabled = errors::new("counter: disabled as Go telemetry is off")

let err_no_build_info = errors::new("counter: missing build info")
let err_corrupt = errors::new("counter: corrupt counter file")

// weekEnd returns the day of the week on which uploads occur (and therefore
// counters expire).
//
// Reads the weekends file, creating one if none exists.
function week_end() -> (time::Weekday, Error) {
    let weekends = filepath::join(telemetry::default.local_dir(), "weekends")
    let day = fmt::sprintf("%d\n", rand::intn(7))
    {
        let (_, mutable err) = os::read_file(weekends)
        if err != nil {
            {
                let mutable err_1 = os::mkdir_all(telemetry::default.local_dir(), 0777)
                if err_1 != nil {
                    debug_printf("%v: could not create telemetry.LocalDir %s", err_1, telemetry::default.local_dir())
                    return (0, err_1)
                }
            }
            {
                err = os::write_file(weekends, (day as [byte]), 0666)
                if err != nil {
                    return (0, err)
                }
            }
        }
    }
    let (mutable buf, mutable err_2) = os::read_file(weekends)
    if err_2 != nil {
        return (0, err_2)
    }
    buf = bytes::trim_space(buf)
    if buf.length() == 0 {
        return (0, fmt::errorf("empty weekends file"))
    }
    let mutable weekend = ((buf[0] - '0') as time::Weekday)
    weekend %= 7
    if weekend < 0 {
        weekend += 7
    }
    return (weekend, nil)
}

// rotate checks to see whether the file f needs to be rotated,
// meaning to start a new counter file with a different date in the name.
// rotate is also used to open the file initially, meaning f.current can be nil.
// In general rotate should be called just once for each file.
// rotate will arrange a timer to call itself again when necessary.
function (f: &File_1).rotate() {
    let expiry = f.rotate1()
    if not expiry.is_zero() {
        let mutable delay = time::until(expiry)
        const MIN_DELAY = 1 * time::MINUTE
        if delay < MIN_DELAY {
            delay = MIN_DELAY
        }
        time::after_func(delay, f.rotate)
    }
}

function nop() {
}

// CounterTime returns the current UTC time.
// Mutable for testing.
export let mutable counter_time = function() -> time::Time {
    return time::now().utc()
}

// counterSpan returns the current time span for a counter file, as determined
// by [CounterTime] and the [weekEnd].
function counter_span() -> (time::Time, time::Time, Error) {
    let mutable begin: time::Time = time::Time {}
    _ = begin
    let mutable end: time::Time = time::Time {}
    _ = end
    let (year, month, day) = counter_time().date()
    begin = time::date(year, month, day, 0, 0, 0, 0, time::utc)
    let (weekend, err) = week_end()
    if err != nil {
        return (time::Time {}, time::Time {}, err)
    }
    let mutable incr = ((weekend - begin.weekday()) as integer)
    if incr <= 0 {
        incr += 7
    }
    end = time::date(year, month, day + incr, 0, 0, 0, 0, time::utc)
    return (begin, end, nil)
}

// rotate1 rotates the current counter file, returning its expiry, or the zero
// time if rotation failed.
function (mutable f: &File_1).rotate1() -> time::Time {
    let mutable previous: &MappedFile = nil
    defer function() {
        {
            let next = f.current.load()
            if next != previous {
                f.invalidate_counters()
                if previous != nil {
                    previous.close()
                }
            }
        }
    }()
    f.mu.lock()
    defer f.mu.unlock()
    previous = f.current.load()
    if f.err != nil {
        return time::Time {}
    }
    let fail = function(err: Error) {
        debug_printf("rotate: %v", err)
        f.err = err
        f.current.store(nil)
    }
    {
        let (mode, _) = telemetry::default.mode()
        if mode == "off" {
            fail(err_disabled)
            return time::Time {}
        }
    }
    if f.build_info == nil {
        let (bi, ok) = debug::read_build_info()
        if not ok {
            fail(err_no_build_info)
            return time::Time {}
        }
        f.build_info = bi
    }
    let (begin, end, mutable err_1) = counter_span()
    if err_1 != nil {
        fail(err_1)
        return time::Time {}
    }
    if f.time_begin.equal(begin) and f.time_end.equal(end) {
        return f.time_end
    }
    (f.time_begin, f.time_end) = (begin, end)
    let (go_vers, prog_path, mutable prog_vers) = telemetry::program_info(f.build_info)
    let meta = fmt::sprintf("TimeBegin: %s\nTimeEnd: %s\nProgram: %s\nVersion: %s\nGoVersion: %s\nGOOS: %s\nGOARCH: %s\n\n", f.time_begin.format(time::RFC3339), f.time_end.format(time::RFC3339), prog_path, prog_vers, go_vers, runtime::GOOS, runtime::GOARCH)
    if meta.length() > MAX_META_LEN {
        fail(fmt::errorf("metadata too long"))
        return time::Time {}
    }
    if prog_vers != "" {
        prog_vers = "@" + prog_vers
    }
    let base_name = fmt::sprintf("%s%s-%s-%s-%s-%s.%s.count", path::base(prog_path), prog_vers, go_vers, runtime::GOOS, runtime::GOARCH, f.time_begin.format(telemetry::DATE_ONLY), FILE_VERSION)
    let dir = telemetry::default.local_dir()
    {
        let mutable err_2 = os::mkdir_all(dir, 0777)
        if err_2 != nil {
            fail(fmt::errorf("making local dir: %v", err_2))
            return time::Time {}
        }
    }
    let name = filepath::join(dir, base_name)
    let (m, _tmp) = open_mapped(name, meta)
    err_1 = _tmp
    if err_1 != nil {
        fail(fmt::errorf("openMapped: %v", err_1))
        return time::Time {}
    }
    debug_printf("using %v", m.f.name())
    f.current.store(m)
    return f.time_end
}

function (f: &File_1).new_counter(name: string) -> &atomic::Uint64 {
    let (v, cleanup) = f.new_counter1(name)
    cleanup()
    return v
}

function (f: &File_1).new_counter1(name: string) -> (&atomic::Uint64, () -> unit) {
    let mutable v: &atomic::Uint64 = nil
    let mutable cleanup: () -> unit = nil
    function() {
        f.mu.lock()
        defer f.mu.unlock()
        let current = f.current.load()
        if current == nil {
            (v, cleanup) = (nil, nop)
            return
        }
        debug_printf("newCounter %s in %s\n", name, current.f.name())
        {
            let (mutable v_1, _, _, _) = current.lookup(name)
            if v_1 != nil {
                (v, cleanup) = (v_1, nop)
                return
            }
        }
        let (_tmp, new_m, err) = current.new_counter(name)
        v = _tmp
        if err != nil {
            debug_printf("newCounter %s: %v\n", name, err)
            (v, cleanup) = (nil, nop)
            return
        }
        cleanup = nop
        if new_m != nil {
            f.current.store(new_m)
            cleanup = function() {
                f.invalidate_counters()
                current.close()
            }
        }
        (v, cleanup) = (v, cleanup)
        return
    }()
    return (v, cleanup)
}

let mutable open_once: sync::Once
// rotating reports whether the call to Open had rotate = true.
//
// In golang/go#68497, we observed that file rotation can break runtime
// deadlock detection. To minimize the fix for 1.23, we are splitting the
// Open API into one version that rotates the counter file, and another that
// does not. The rotating variable guards against use of both APIs from the
// same process.
let mutable rotating: boolean

// Open associates counting with the defaultFile.
// The returned function is for testing only, and should
// be called after all Inc()s are finished, but before
// any reports are generated.
// (Otherwise expired count files will not be deleted on Windows.)
export function open(rotate: boolean) -> () -> unit {
    if telemetry::DISABLED_ON_PLATFORM {
        return function() {
        }
    }
    let mutable close_1 = function() {
    }
    open_once.do(function() {
        rotating = rotate
        {
            let (mode, _) = telemetry::default.mode()
            if mode == "off" {
                default_file.err = err_disabled
                return
            }
        }
        debug_printf("Open(%v)", rotate)
        if rotate {
            default_file.rotate()
        } else {
            default_file.rotate1()
        }
        close_1 = function() {
            let mf = default_file.current.load()
            if mf == nil {
                return
            }
            mf.close()
        }
    })
    if rotating != rotate {
        panic("BUG: Open called with inconsistent values for 'rotate'")
    }
    return close_1
}

export const FILE_VERSION = "v1"
const HDR_PREFIX = "# telemetry/counter file " + FILE_VERSION + "\n"
const RECORD_UNIT = 32
const MAX_META_LEN = 512
const NUM_HASH = 512
const MAX_NAME_LEN = 4 * 1024
const LIMIT_OFF = 0
const HASH_OFF = 4
const PAGE_SIZE = 16 * 1024
const MIN_FILE_LEN = 16 * 1024

// A mappedFile is a counter file mmapped into memory.
//
// The file layout for a mappedFile m is as follows:
//
//	offset, byte size:                 description
//	------------------                 -----------
//	0, hdrLen:                         header, containing metadata; see [mappedHeader]
//	hdrLen+limitOff, 4:                uint32 allocation limit (byte offset of the end of counter records)
//	hdrLen+hashOff, 4*numHash:         hash table, stores uint32 heads of a linked list of records, keyed by name hash
//	hdrLen+hashOff+4*numHash to limit: counter records: see record syntax below
//
// The record layout is as follows:
//
//	offset, byte size: description
//	------------------ -----------
//	0, 8:              uint64 counter value
//	8, 12:             uint32 name length
//	12, 16:            uint32 offset of next record in linked list
//	16, name length:   counter name
struct MappedFile {
    meta: string,
    hdr_len: uint32,
    zero: [byte; 4],
    close_once: sync::Once,
    f: &os::File,
    mapping: &mmap::Data,
}

// openMapped opens and memory maps a file.
//
// name is the path to the file.
//
// meta is the file metadata, which must match the metadata of the file on disk
// exactly.
//
// existing should be nil the first time this is called for a file,
// and when remapping, should be the previous mappedFile.
function open_mapped(name: string, meta: string) -> (&MappedFile, Error) {
    let mutable result_0: &MappedFile = nil
    let mutable err: Error = nil
    function() {
        let (hdr, _tmp) = mapped_header(meta)
        err = _tmp
        if err != nil {
            (result_0, err) = (nil, err)
            return
        }
        let (f, _tmp_1) = os::open_file(name, os::O_RDWR | os::O_CREATE, 0666)
        err = _tmp_1
        if err != nil {
            (result_0, err) = (nil, err)
            return
        }
        let mutable m = &MappedFile { f: f, meta: meta }
        defer function() {
            if err != nil {
                m.close()
            }
        }()
        let (mutable info, _tmp_2) = f.stat()
        err = _tmp_2
        if err != nil {
            (result_0, err) = (nil, err)
            return
        }
        if info.size() < MIN_FILE_LEN {
            {
                let (_, mutable err_1) = f.write_at(hdr, 0)
                if err_1 != nil {
                    (result_0, err) = (nil, err_1)
                    return
                }
            }
            {
                let (_, mutable err_2) = f.write_at(m.zero[..], ((MIN_FILE_LEN - m.zero.length()) as int64))
                if err_2 != nil {
                    (result_0, err) = (nil, err_2)
                    return
                }
            }
            (info, err) = f.stat()
            if err != nil {
                (result_0, err) = (nil, err)
                return
            }
            if info.size() < MIN_FILE_LEN {
                (result_0, err) = (nil, fmt::errorf("counter: writing file did not extend it"))
                return
            }
        }
        let (mapping, _tmp_3) = memmap(f)
        err = _tmp_3
        if err != nil {
            (result_0, err) = (nil, err)
            return
        }
        m.mapping = mapping
        if not bytes::has_prefix(m.mapping.data, hdr) {
            (result_0, err) = (nil, fmt::errorf("counter: header mismatch"))
            return
        }
        m.hdr_len = (hdr.length() as uint32)
        (result_0, err) = (m, nil)
        return
    }()
    return (result_0, err)
}

function mapped_header(meta: string) -> ([byte], Error) {
    if meta.length() > MAX_META_LEN {
        return (nil, fmt::errorf("counter: metadata too large"))
    }
    let np = round(HDR_PREFIX.length(), 4)
    let n = round(np + 4 + meta.length(), 32)
    let hdr = ([byte])::with_length(n)
    hdr.copy_from(HDR_PREFIX)
    *(((&hdr[np]) as unsafe::Pointer) as (&uint32)) = (n as uint32)
    hdr[np + 4..].copy_from(meta)
    return (hdr, nil)
}

function (m: &MappedFile).place(mutable limit: uint32, name: string) -> (uint32, uint32) {
    let mutable start: uint32 = 0
    _ = start
    if limit == 0 {
        limit = m.hdr_len + HASH_OFF + (4 * NUM_HASH)
    }
    let n = round(((16 + name.length()) as uint32), RECORD_UNIT)
    start = round(limit, RECORD_UNIT)
    if (start / PAGE_SIZE) != ((start + n) / PAGE_SIZE) {
        start = round(limit, PAGE_SIZE)
    }
    return (start, start + n)
}

let mutable memmap = mmap::mmap

let munmap = mmap::munmap

function (mutable m: &MappedFile).close() {
    m.close_once.do(function() {
        if m.mapping != nil {
            munmap(m.mapping)
            m.mapping = nil
        }
        if m.f != nil {
            m.f.close()
            m.f = nil
        }
    })
}

// hash returns the hash code for name.
// The implementation is FNV-1a.
// This hash function is a fixed detail of the file format.
// It cannot be changed without also changing the file format version.
function hash(name: string) -> uint32 {
    const OFFSET32 = 2166136261
    const PRIME32 = 16777619
    let mutable h = (OFFSET32 as uint32)
    {
        let mutable i = 0
        while i < name.length() {
            let c = name[i]
            h = (h ^ (c as uint32)) * PRIME32
            i += 1
        }
    }
    return (h ^ (h >> 16)) % NUM_HASH
}

function (m: &MappedFile).load32(off: uint32) -> uint32 {
    if (off as int64) >= (m.mapping.data.length() as int64) {
        return 0
    }
    return (((&m.mapping.data[off]) as unsafe::Pointer) as (&atomic::Uint32)).load()
}

function (m: &MappedFile).cas32(off: uint32, old: uint32, new_1: uint32) -> boolean {
    if (off as int64) >= (m.mapping.data.length() as int64) {
        panic("bad cas32")
    }
    return (((&m.mapping.data[off]) as unsafe::Pointer) as (&atomic::Uint32)).compare_and_swap(old, new_1)
}

// entryAt reads a counter record at the given byte offset.
//
// See the documentation for [mappedFile] for a description of the counter record layout.
function (m: &MappedFile).entry_at(off: uint32) -> ([byte], uint32, &atomic::Uint64, boolean) {
    let mutable name: [byte] = nil
    _ = name
    let mutable next: uint32 = 0
    _ = next
    let mutable v: &atomic::Uint64 = nil
    _ = v
    if (off < (m.hdr_len + HASH_OFF)) or (((off as int64) + 16) > (m.mapping.data.length() as int64)) {
        return (nil, 0, nil, false)
    }
    let name_len = m.load32(off + 8) & 0x00ffffff
    if (name_len == 0) or (((off as int64) + 16 + (name_len as int64)) > (m.mapping.data.length() as int64)) {
        return (nil, 0, nil, false)
    }
    name = m.mapping.data[off + 16..<off + 16 + name_len]
    next = m.load32(off + 12)
    v = (((&m.mapping.data[off]) as unsafe::Pointer) as (&atomic::Uint64))
    return (name, next, v, true)
}

// writeEntryAt writes a new counter record at the given offset.
//
// See the documentation for [mappedFile] for a description of the counter record layout.
//
// writeEntryAt only returns false in the presence of some form of corruption:
// an offset outside the bounds of the record region in the mapped file.
function (m: &MappedFile).write_entry_at(off: uint32, name: string) -> (&atomic::Uint32, &atomic::Uint64, boolean) {
    let mutable next: &atomic::Uint32 = nil
    _ = next
    let mutable v: &atomic::Uint64 = nil
    _ = v
    if (off < (m.hdr_len + HASH_OFF)) or (((off as int64) + 16 + (name.length() as int64)) > (m.mapping.data.length() as int64)) {
        return (nil, nil, false)
    }
    m.mapping.data[off + 16..].copy_from(name)
    atomic::store_uint32((((&m.mapping.data[off + 8]) as unsafe::Pointer) as (&uint32)), (name.length() as uint32) | 0xff000000)
    next = (((&m.mapping.data[off + 12]) as unsafe::Pointer) as (&atomic::Uint32))
    v = (((&m.mapping.data[off]) as unsafe::Pointer) as (&atomic::Uint64))
    return (next, v, true)
}

// lookup searches the mapped file for a counter record with the given name, returning:
//   - v: the mapped counter value
//   - headOff: the offset of the head pointer (see [mappedFile])
//   - head: the value of the head pointer
//   - ok: whether lookup succeeded
function (m: &MappedFile).lookup(name: string) -> (&atomic::Uint64, uint32, uint32, boolean) {
    let mutable head_off: uint32 = 0
    _ = head_off
    let mutable head: uint32 = 0
    _ = head
    let h = hash(name)
    head_off = m.hdr_len + HASH_OFF + (h * 4)
    head = m.load32(head_off)
    let mutable off = head
    while off != 0 {
        let (ename, next, v_1, ok_1) = m.entry_at(off)
        if not ok_1 {
            return (nil, 0, 0, false)
        }
        if (ename as string) == name {
            return (v_1, head_off, head, true)
        }
        off = next
    }
    return (nil, head_off, head, true)
}

// newCounter allocates and writes a new counter record with the given name.
//
// If name is already recorded in the file, newCounter returns the existing counter.
function (mutable m: &MappedFile).new_counter(name: string) -> (&atomic::Uint64, &MappedFile, Error) {
    let mutable v: &atomic::Uint64 = nil
    let mutable m1: &MappedFile = nil
    let mutable err: Error = nil
    function() {
        if name.length() > MAX_NAME_LEN {
            (v, m1, err) = (nil, nil, fmt::errorf("counter name too long"))
            return
        }
        let orig = m
        defer function() {
            if m != orig {
                if err != nil {
                    m.close()
                } else {
                    m1 = m
                }
            }
        }()
        let (_tmp, mutable head_off, mutable head, mutable ok) = m.lookup(name)
        v = _tmp
        {
            let mutable tries = 0
            while not ok {
                if tries >= 10 {
                    debug_fatalf("corrupt: failed to remap after 10 tries")
                    (v, m1, err) = (nil, nil, err_corrupt)
                    return
                }
                let limit = m.load32(m.hdr_len + LIMIT_OFF)
                {
                    let (limit_1, datalen) = ((limit as int64), (m.mapping.data.length() as int64))
                    if limit_1 <= datalen {
                        debug_fatalf("corrupt: limit %d is within mapping length %d", limit_1, datalen)
                        (v, m1, err) = (nil, nil, err_corrupt)
                        return
                    }
                }
                let (new_m, err_1) = open_mapped(m.f.name(), m.meta)
                if err_1 != nil {
                    (v, m1, err) = (nil, nil, err_1)
                    return
                }
                {
                    let (limit_2, datalen_1) = ((limit as int64), (new_m.mapping.data.length() as int64))
                    if limit_2 > datalen_1 {
                        debug_fatalf("corrupt: limit %d exceeds file size %d", limit_2, datalen_1)
                        (v, m1, err) = (nil, nil, err_corrupt)
                        return
                    }
                }
                if m != orig {
                    m.close()
                }
                m = new_m
                (v, head_off, head, ok) = m.lookup(name)
                tries += 1
            }
        }
        if v != nil {
            (v, m1, err) = (v, nil, nil)
            return
        }
        let mutable start: uint32 = 0
        let mutable end: uint32 = 0
        loop {
            let limit_3 = m.load32(m.hdr_len + LIMIT_OFF)
            (start, end) = m.place(limit_3, name)
            debug_printf("place %s at %#x-%#x\n", name, start, end)
            if (end as int64) > (m.mapping.data.length() as int64) {
                let (new_m_1, err_2) = m.extend(end)
                if err_2 != nil {
                    (v, m1, err) = (nil, nil, err_2)
                    return
                }
                if m != orig {
                    m.close()
                }
                m = new_m_1
                continue
            }
            if m.cas32(m.hdr_len + LIMIT_OFF, limit_3, end) {
                break
            }
        }
        let (next, _tmp_1, _tmp_2) = m.write_entry_at(start, name)
        v = _tmp_1
        ok = _tmp_2
        if not ok {
            debug_fatalf("corrupt: failed to write entry: %#x+%d vs %#x\n", start, name.length(), m.mapping.data.length())
            (v, m1, err) = (nil, nil, err_corrupt)
            return
        }
        loop {
            next.store(head)
            if m.cas32(head_off, head, start) {
                (v, m1, err) = (v, nil, nil)
                return
            }
            let old = head
            head = m.load32(head_off)
            {
                let mutable off = head
                while off != old {
                    let (ename, enext, mutable v_1, mutable ok_1) = m.entry_at(off)
                    if not ok_1 {
                        (v, m1, err) = (nil, nil, err_corrupt)
                        return
                    }
                    if (ename as string) == name {
                        next.store(~(0 as uint32))
                        (v, m1, err) = (v_1, nil, nil)
                        return
                    }
                    off = enext
                }
            }
        }
    }()
    return (v, m1, err)
}

function (m: &MappedFile).extend(mutable end: uint32) -> (&MappedFile, Error) {
    end = round(end, PAGE_SIZE)
    let (info, mutable err) = m.f.stat()
    if err != nil {
        return (nil, err)
    }
    if info.size() < (end as int64) {
        {
            let (_, mutable err_1) = m.f.write_at(m.zero[..], (end as int64) - (m.zero.length() as int64))
            if err_1 != nil {
                return (nil, err_1)
            }
        }
    }
    let (new_m, _tmp) = open_mapped(m.f.name(), m.meta)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    if (new_m.mapping.data.length() as int64) < (end as int64) {
        new_m.close()
        return (nil, err_corrupt)
    }
    return (new_m, err)
}

// round returns x rounded up to the next multiple of unit,
// which must be a power of two.
function round<T: integer | uint32>(x: T, unit: T) -> T {
    return ((x + unit) - 1) & ~(unit - 1)
}
