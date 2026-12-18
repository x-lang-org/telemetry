// Copyright 2017, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cmp

import fmt
import reflect
import regexp
import strings
import "github.com/google/go-cmp/cmp/internal/function" as function_val

// Option configures for specific behavior of [Equal] and [Diff]. In particular,
// the fundamental Option functions ([Ignore], [Transformer], and [Comparer]),
// configure how equality is determined.
//
// The fundamental options may be composed with filters ([FilterPath] and
// [FilterValues]) to control the scope over which they are applied.
//
// The [github.com/google/go-cmp/cmp/cmpopts] package provides helper functions
// for creating options that may be used with [Equal] and [Diff].
export interface Option {
    private function filter(s: &State, t: reflect::Type, vx: reflect::Value, vy: reflect::Value) -> ApplicableOption
}

// applicableOption represents the following types:
//
//	Fundamental: ignore | validator | *comparer | *transformer
//	Grouping:    Options
interface ApplicableOption extends Option {
    private function apply(s: &State, vx: reflect::Value, vy: reflect::Value)
}

// coreOption represents the following types:
//
//	Fundamental: ignore | validator | *comparer | *transformer
//	Filters:     *pathFilter | *valuesFilter
interface CoreOption extends Option {
    private function is_core()
}

struct Core {
}

function (self_recv: Core).is_core() {
}

// Options is a list of [Option] values that also satisfies the [Option] interface.
// Helper comparison packages may return an Options value when packing multiple
// [Option] values into a single [Option]. When this package processes an Options,
// it will be implicitly expanded into a flat list.
//
// Applying a filter on an Options is equivalent to applying that same filter
// on all individual options held within.
export type Options = [Option]

function (opts: Options).filter(s: &State, t: reflect::Type, vx: reflect::Value, vy: reflect::Value) -> ApplicableOption {
    let mutable out: ApplicableOption = nil
    _ = out
    for opt in opts {
        {
            let opt_1 = opt.filter(s, t, vx, vy)
            when opt_1 is {
                Ignore => {
                    return Ignore {}
                }
                Validator => {
                    out = Validator {}
                }
                &Comparer | &Transformer | Options => {
                    when out is {
                        nil => {
                            out = opt_1
                        }
                        Validator => {
                        }
                        &Comparer | &Transformer | Options => {
                            out = Options { out, opt_1 }
                        }
                    }
                }
            }
        }
    }
    return out
}

function (opts: Options).apply(s: &State, _: reflect::Value, _: reflect::Value) {
    const WARNING = "ambiguous set of applicable options"
    const HELP = "consider using filters to ensure at most one Comparer or Transformer may apply"
    let mutable ss: [string] = nil
    for opt in flatten_options(nil, opts) {
        ss = ss.appending(fmt::sprint(opt))
    }
    let set = strings::join(ss, "\n\t")
    panic(fmt::sprintf("%s at %#v:\n\t%s\n%s", WARNING, s.cur_path, set, HELP))
}

export function (opts: Options).string() -> string {
    let mutable ss: [string] = nil
    for opt in opts {
        ss = ss.appending(fmt::sprint(opt))
    }
    return fmt::sprintf("Options{%s}", strings::join(ss, ", "))
}

// FilterPath returns a new [Option] where opt is only evaluated if filter f
// returns true for the current [Path] in the value tree.
//
// This filter is called even if a slice element or map entry is missing and
// provides an opportunity to ignore such cases. The filter function must be
// symmetric such that the filter result is identical regardless of whether the
// missing value is from x or y.
//
// The option passed in may be an [Ignore], [Transformer], [Comparer], [Options], or
// a previously filtered [Option].
export function filter_path(f: (Path) -> boolean, opt: Option) -> Option {
    if f == nil {
        panic("invalid path filter function")
    }
    {
        let opt_1 = normalize_option(opt)
        if opt_1 != nil {
            return &PathFilter { fnc: f, opt: opt_1 }
        }
    }
    return nil
}

struct PathFilter {
    private Core,
    fnc: (Path) -> boolean,
    opt: Option,
}

function (f: PathFilter).filter(s: &State, t: reflect::Type, vx: reflect::Value, vy: reflect::Value) -> ApplicableOption {
    if f.fnc(s.cur_path) {
        return f.opt.filter(s, t, vx, vy)
    }
    return nil
}

export function (f: PathFilter).string() -> string {
    return fmt::sprintf("FilterPath(%s, %v)", function_val::name_of(reflect::value_of(f.fnc)), f.opt)
}

// FilterValues returns a new [Option] where opt is only evaluated if filter f,
// which is a function of the form "func(T, T) bool", returns true for the
// current pair of values being compared. If either value is invalid or
// the type of the values is not assignable to T, then this filter implicitly
// returns false.
//
// The filter function must be
// symmetric (i.e., agnostic to the order of the inputs) and
// deterministic (i.e., produces the same result when given the same inputs).
// If T is an interface, it is possible that f is called with two values with
// different concrete types that both implement T.
//
// The option passed in may be an [Ignore], [Transformer], [Comparer], [Options], or
// a previously filtered [Option].
export function filter_values(f: any, opt: Option) -> Option {
    let v = reflect::value_of(f)
    if not function_val::is_type(v.type(), function_val::VALUE_FILTER) or v.is_nil() {
        panic(fmt::sprintf("invalid values filter function: %T", f))
    }
    {
        let opt_1 = normalize_option(opt)
        if opt_1 != nil {
            let mutable vf = &ValuesFilter { fnc: v, opt: opt_1 }
            {
                let ti = v.type().in(0)
                if (ti.kind() != reflect::INTERFACE) or (ti.num_method() > 0) {
                    vf.typ = ti
                }
            }
            return vf
        }
    }
    return nil
}

struct ValuesFilter {
    private Core,
    typ: reflect::Type,
    fnc: reflect::Value,
    opt: Option,
}

function (f: ValuesFilter).filter(s: &State, t: reflect::Type, vx: reflect::Value, vy: reflect::Value) -> ApplicableOption {
    if not vx.is_valid() or not vx.can_interface() or not vy.is_valid() or not vy.can_interface() {
        return nil
    }
    if ((f.typ == nil) or t.assignable_to(f.typ)) and s.call_ttb_func(f.fnc, vx, vy) {
        return f.opt.filter(s, t, vx, vy)
    }
    return nil
}

export function (f: ValuesFilter).string() -> string {
    return fmt::sprintf("FilterValues(%s, %v)", function_val::name_of(f.fnc), f.opt)
}

// Ignore is an [Option] that causes all comparisons to be ignored.
// This value is intended to be combined with [FilterPath] or [FilterValues].
// It is an error to pass an unfiltered Ignore option to [Equal].
export function ignore() -> Option {
    return Ignore {}
}

struct Ignore {
    private Core,
}

function (self_recv: Ignore).is_filtered() -> boolean {
    return false
}

function (self_recv: Ignore).filter(_: &State, _: reflect::Type, _: reflect::Value, _: reflect::Value) -> ApplicableOption {
    return Ignore {}
}

function (self_recv: Ignore).apply(s: &State, _: reflect::Value, _: reflect::Value) {
    s.report_1(true, REPORT_BY_IGNORE)
}

export function (self_recv: Ignore).string() -> string {
    return "Ignore()"
}

// validator is a sentinel Option type to indicate that some options could not
// be evaluated due to unexported fields, missing slice elements, or
// missing map entries. Both values are validator only for unexported fields.
struct Validator {
    private Core,
}

function (self_recv: Validator).filter(_: &State, _: reflect::Type, vx: reflect::Value, vy: reflect::Value) -> ApplicableOption {
    if not vx.is_valid() or not vy.is_valid() {
        return Validator {}
    }
    if not vx.can_interface() or not vy.can_interface() {
        return Validator {}
    }
    return nil
}

function (self_recv: Validator).apply(s: &State, vx: reflect::Value, vy: reflect::Value) {
    if not vx.is_valid() or not vy.is_valid() {
        s.report_1(vx.is_valid() == vy.is_valid(), 0)
        return
    }
    if not vx.can_interface() or not vy.can_interface() {
        let mutable help = "consider using a custom Comparer; if you control the implementation of type, you can also consider using an Exporter, AllowUnexported, or cmpopts.IgnoreUnexported"
        let mutable name: string = ""
        {
            let t = s.cur_path.index(-2).type()
            if t.name() != "" {
                name = fmt::sprintf("%q.%v", t.pkg_path(), t.name())
                let is_proto_message = function(t_1: reflect::Type) -> boolean {
                    let (m, ok) = reflect::pointer_to(t_1).method_by_name("proto_reflect")
                    return ok and (m.type.num_in() == 1) and (m.type.num_out() == 1) and (m.type.out(0).pkg_path() == "google.golang.org/protobuf/reflect/protoreflect") and (m.type.out(0).name() == "Message")
                }
                if is_proto_message(t) {
                    help = "consider using \"google.golang.org/protobuf/testing/protocmp\".Transform to compare proto.Message types"
                } else {
                    {
                        let (_, ok_1) = try_as<Error>(reflect::new(t).interface())
                        if ok_1 {
                            help = "consider using cmpopts.EquateErrors to compare error values"
                        } else if t.comparable() {
                            help = "consider using cmpopts.EquateComparable to compare comparable Go types"
                        }
                    }
                }
            } else {
                let mutable pkg_path: string = ""
                {
                    let mutable i = 0
                    while (i < t.num_field()) and (pkg_path == "") {
                        pkg_path = t.field(i).pkg_path
                        i += 1
                    }
                }
                name = fmt::sprintf("%q.(%v)", pkg_path, t.string())
            }
        }
        panic(fmt::sprintf("cannot handle unexported field at %#v:\n\t%v\n%s", s.cur_path, name, help))
    }
    panic("not reachable")
}

// identRx represents a valid identifier according to the Go specification.
const IDENT_RX = "[_\\p{L}][_\\p{L}\\p{N}]*"

let idents_rx = regexp::must_compile("^" + IDENT_RX + "(\\." + IDENT_RX + ")*$")

// Transformer returns an [Option] that applies a transformation function that
// converts values of a certain type into that of another.
//
// The transformer f must be a function "func(T) R" that converts values of
// type T to those of type R and is implicitly filtered to input values
// assignable to T. The transformer must not mutate T in any way.
//
// To help prevent some cases of infinite recursive cycles applying the
// same transform to the output of itself (e.g., in the case where the
// input and output types are the same), an implicit filter is added such that
// a transformer is applicable only if that exact transformer is not already
// in the tail of the [Path] since the last non-[Transform] step.
// For situations where the implicit filter is still insufficient,
// consider using [github.com/google/go-cmp/cmp/cmpopts.AcyclicTransformer],
// which adds a filter to prevent the transformer from
// being recursively applied upon itself.
//
// The name is a user provided label that is used as the [Transform.Name] in the
// transformation [PathStep] (and eventually shown in the [Diff] output).
// The name must be a valid identifier or qualified identifier in Go syntax.
// If empty, an arbitrary name is used.
export function transformer(mutable name: string, f: any) -> Option {
    let v = reflect::value_of(f)
    if not function_val::is_type(v.type(), function_val::TRANSFORMER) or v.is_nil() {
        panic(fmt::sprintf("invalid transformer function: %T", f))
    }
    if name == "" {
        name = function_val::name_of(v)
        if not idents_rx.match_string(name) {
            name = "λ"
        }
    } else if not idents_rx.match_string(name) {
        panic(fmt::sprintf("invalid name: %q", name))
    }
    let mutable tr = &Transformer { name: name, fnc: reflect::value_of(f) }
    {
        let ti = v.type().in(0)
        if (ti.kind() != reflect::INTERFACE) or (ti.num_method() > 0) {
            tr.typ = ti
        }
    }
    return tr
}

struct Transformer {
    private Core,
    name: string,
    typ: reflect::Type,
    fnc: reflect::Value,
}

function (tr: &Transformer).is_filtered() -> boolean {
    return tr.typ != nil
}

function (tr: &Transformer).filter(s: &State, t: reflect::Type, _: reflect::Value, _: reflect::Value) -> ApplicableOption {
    {
        let mutable i = s.cur_path.length() - 1
        while i >= 0 {
            {
                let (t_1, ok) = try_as<Transform>(s.cur_path[i])
                if not ok {
                    break
                } else if tr == t_1.trans {
                    return nil
                }
            }
            i -= 1
        }
    }
    if (tr.typ == nil) or t.assignable_to(tr.typ) {
        return tr
    }
    return nil
}

function (tr: &Transformer).apply(s: &State, vx: reflect::Value, vy: reflect::Value) {
    let mutable step = Transform { Transform_1: &Transform_1 { PathStep_1: PathStep_1 { typ: tr.fnc.type().out(0) }, trans: tr } }
    let vvx = s.call_tr_func(tr.fnc, vx, step)
    let vvy = s.call_tr_func(tr.fnc, vy, step)
    (step.vx, step.vy) = (vvx, vvy)
    s.compare_any(step)
}

export function (tr: Transformer).string() -> string {
    return fmt::sprintf("Transformer(%s, %s)", tr.name, function_val::name_of(tr.fnc))
}

// Comparer returns an [Option] that determines whether two values are equal
// to each other.
//
// The comparer f must be a function "func(T, T) bool" and is implicitly
// filtered to input values assignable to T. If T is an interface, it is
// possible that f is called with two values of different concrete types that
// both implement T.
//
// The equality function must be:
//   - Symmetric: equal(x, y) == equal(y, x)
//   - Deterministic: equal(x, y) == equal(x, y)
//   - Pure: equal(x, y) does not modify x or y
export function comparer(f: any) -> Option {
    let v = reflect::value_of(f)
    if not function_val::is_type(v.type(), function_val::EQUAL) or v.is_nil() {
        panic(fmt::sprintf("invalid comparer function: %T", f))
    }
    let mutable cm = &Comparer { fnc: v }
    {
        let ti = v.type().in(0)
        if (ti.kind() != reflect::INTERFACE) or (ti.num_method() > 0) {
            cm.typ = ti
        }
    }
    return cm
}

struct Comparer {
    private Core,
    typ: reflect::Type,
    fnc: reflect::Value,
}

function (cm: &Comparer).is_filtered() -> boolean {
    return cm.typ != nil
}

function (cm: &Comparer).filter(_: &State, t: reflect::Type, _: reflect::Value, _: reflect::Value) -> ApplicableOption {
    if (cm.typ == nil) or t.assignable_to(cm.typ) {
        return cm
    }
    return nil
}

function (cm: &Comparer).apply(s: &State, vx: reflect::Value, vy: reflect::Value) {
    let eq = s.call_ttb_func(cm.fnc, vx, vy)
    s.report_1(eq, REPORT_BY_FUNC)
}

export function (cm: Comparer).string() -> string {
    return fmt::sprintf("Comparer(%s)", function_val::name_of(cm.fnc))
}

// Exporter returns an [Option] that specifies whether [Equal] is allowed to
// introspect into the unexported fields of certain struct types.
//
// Users of this option must understand that comparing on unexported fields
// from external packages is not safe since changes in the internal
// implementation of some external package may cause the result of [Equal]
// to unexpectedly change. However, it may be valid to use this option on types
// defined in an internal package where the semantic meaning of an unexported
// field is in the control of the user.
//
// In many cases, a custom [Comparer] should be used instead that defines
// equality as a function of the public API of a type rather than the underlying
// unexported implementation.
//
// For example, the [reflect.Type] documentation defines equality to be determined
// by the == operator on the interface (essentially performing a shallow pointer
// comparison) and most attempts to compare *[regexp.Regexp] types are interested
// in only checking that the regular expression strings are equal.
// Both of these are accomplished using [Comparer] options:
//
//	Comparer(func(x, y reflect.Type) bool { return x == y })
//	Comparer(func(x, y *regexp.Regexp) bool { return x.String() == y.String() })
//
// In other cases, the [github.com/google/go-cmp/cmp/cmpopts.IgnoreUnexported]
// option can be used to ignore all unexported fields on specified struct types.
export function exporter(f: (reflect::Type) -> boolean) -> Option {
    return (f as Exporter)
}

type Exporter = (reflect::Type) -> boolean

function (self_recv: Exporter).filter(_: &State, _: reflect::Type, _: reflect::Value, _: reflect::Value) -> ApplicableOption {
    panic("not implemented")
}

// AllowUnexported returns an [Option] that allows [Equal] to forcibly introspect
// unexported fields of the specified struct types.
//
// See [Exporter] for the proper use of this option.
export function allow_unexported(types: [any]...) -> Option {
    let mutable m = ({reflect::Type: boolean})::new()
    for typ in types {
        let t = reflect::type_of(typ)
        if t.kind() != reflect::STRUCT {
            panic(fmt::sprintf("invalid struct type: %T", typ))
        }
        m[t] = true
    }
    return (function(t_1: reflect::Type) -> boolean {
        return m[t_1]
    } as Exporter)
}

// Result represents the comparison result for a single node and
// is provided by cmp when calling Report (see [Reporter]).
export struct Result {
    _: [() -> unit; 0],
    flags: ResultFlags,
}

// Equal reports whether the node was determined to be equal or not.
// As a special case, ignored nodes are considered equal.
export function (r: Result).equal() -> boolean {
    return (r.flags & (REPORT_EQUAL | REPORT_BY_IGNORE)) != 0
}

// ByIgnore reports whether the node is equal because it was ignored.
// This never reports true if [Result.Equal] reports false.
export function (r: Result).by_ignore() -> boolean {
    return (r.flags & REPORT_BY_IGNORE) != 0
}

// ByMethod reports whether the Equal method determined equality.
export function (r: Result).by_method() -> boolean {
    return (r.flags & REPORT_BY_METHOD) != 0
}

// ByFunc reports whether a [Comparer] function determined equality.
export function (r: Result).by_func() -> boolean {
    return (r.flags & REPORT_BY_FUNC) != 0
}

// ByCycle reports whether a reference cycle was detected.
export function (r: Result).by_cycle() -> boolean {
    return (r.flags & REPORT_BY_CYCLE) != 0
}

type ResultFlags = uint

const _: ResultFlags = (1 << 0) / 2
const REPORT_EQUAL: ResultFlags = (1 << 1) / 2
const REPORT_UNEQUAL: ResultFlags = (1 << 2) / 2
const REPORT_BY_IGNORE: ResultFlags = (1 << 3) / 2
const REPORT_BY_METHOD: ResultFlags = (1 << 4) / 2
const REPORT_BY_FUNC: ResultFlags = (1 << 5) / 2
const REPORT_BY_CYCLE: ResultFlags = (1 << 6) / 2

// Reporter is an [Option] that can be passed to [Equal]. When [Equal] traverses
// the value trees, it calls PushStep as it descends into each node in the
// tree and PopStep as it ascend out of the node. The leaves of the tree are
// either compared (determined to be equal or not equal) or ignored and reported
// as such by calling the Report method.
export function reporter(r: interface { function push_step(PathStep); function report(Result); function pop_step() }) -> Option {
    return Reporter { ReporterIface: r }
}

struct Reporter {
    private ReporterIface,
}

interface ReporterIface {
    function push_step(PathStep)
    function report(Result)
    function pop_step()
}

function (self_recv: Reporter).filter(_: &State, _: reflect::Type, _: reflect::Value, _: reflect::Value) -> ApplicableOption {
    panic("not implemented")
}

// normalizeOption normalizes the input options such that all Options groups
// are flattened and groups with a single element are reduced to that element.
// Only coreOptions and Options containing coreOptions are allowed.
function normalize_option(src: Option) -> Option {
    {
        let opts = flatten_options(nil, Options { src })
        when opts.length() is {
            0 => {
                return nil
            }
            1 => {
                return opts[0]
            }
            _ => {
                return opts
            }
        }
    }
}

// flattenOptions copies all options in src to dst as a flat list.
// Only coreOptions and Options containing coreOptions are allowed.
function flatten_options(mutable dst: Options, src: Options) -> Options {
    for opt in src {
        when opt is {
            nil => {
                continue
            }
            Options as opt_1 => {
                dst = flatten_options(dst, opt_1)
            }
            CoreOption as opt_1 => {
                dst = dst.appending(opt_1)
            }
            _ => {
                let opt_1 = opt
                panic(fmt::sprintf("invalid option type: %T", opt_1))
            }
        }
    }
    return dst
}
