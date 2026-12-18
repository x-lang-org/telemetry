module js_ast

import sort
import strconv
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/logger"

export type L = uint8

// https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Operators/Operator_Precedence
export const L_LOWEST: L = 0
export const L_COMMA: L = 1
export const L_SPREAD: L = 2
export const L_YIELD: L = 3
export const L_ASSIGN: L = 4
export const L_CONDITIONAL: L = 5
export const L_NULLISH_COALESCING: L = 6
export const L_LOGICAL_OR: L = 7
export const L_LOGICAL_AND: L = 8
export const L_BITWISE_OR: L = 9
export const L_BITWISE_XOR: L = 10
export const L_BITWISE_AND: L = 11
export const L_EQUALS: L = 12
export const L_COMPARE: L = 13
export const L_SHIFT: L = 14
export const L_ADD: L = 15
export const L_MULTIPLY: L = 16
export const L_EXPONENTIATION: L = 17
export const L_PREFIX: L = 18
export const L_POSTFIX: L = 19
export const L_NEW: L = 20
export const L_CALL: L = 21
export const L_MEMBER: L = 22

export type OpCode = uint8

export function (op: OpCode).is_prefix() -> boolean {
    return op < UN_OP_POST_DEC
}

export function (op: OpCode).unary_assign_target() -> AssignTarget {
    if (op >= UN_OP_PRE_DEC) and (op <= UN_OP_POST_INC) {
        return ASSIGN_TARGET_UPDATE
    }
    return ASSIGN_TARGET_NONE
}

export function (op: OpCode).is_left_associative() -> boolean {
    return (op >= BIN_OP_ADD) and (op < BIN_OP_COMMA) and (op != BIN_OP_POW)
}

export function (op: OpCode).is_right_associative() -> boolean {
    return (op >= BIN_OP_ASSIGN) or (op == BIN_OP_POW)
}

export function (op: OpCode).binary_assign_target() -> AssignTarget {
    if op == BIN_OP_ASSIGN {
        return ASSIGN_TARGET_REPLACE
    }
    if op > BIN_OP_ASSIGN {
        return ASSIGN_TARGET_UPDATE
    }
    return ASSIGN_TARGET_NONE
}

export function (op: OpCode).is_short_circuit() -> boolean {
    when op is {
        BIN_OP_LOGICAL_OR | BIN_OP_LOGICAL_OR_ASSIGN | BIN_OP_LOGICAL_AND | BIN_OP_LOGICAL_AND_ASSIGN | BIN_OP_NULLISH_COALESCING | BIN_OP_NULLISH_COALESCING_ASSIGN => {
            return true
        }
    }
    return false
}

export type AssignTarget = uint8

export const ASSIGN_TARGET_NONE: AssignTarget = 0
export const ASSIGN_TARGET_REPLACE: AssignTarget = 1
export const ASSIGN_TARGET_UPDATE: AssignTarget = 2

// If you add a new token, remember to add it to "OpTable" too
// Prefix
export const UN_OP_POS: OpCode = 0
export const UN_OP_NEG: OpCode = 1
export const UN_OP_CPL: OpCode = 2
export const UN_OP_NOT: OpCode = 3
export const UN_OP_VOID: OpCode = 4
export const UN_OP_TYPEOF: OpCode = 5
export const UN_OP_DELETE: OpCode = 6
// Prefix update
export const UN_OP_PRE_DEC: OpCode = 7
export const UN_OP_PRE_INC: OpCode = 8
// Postfix update
export const UN_OP_POST_DEC: OpCode = 9
export const UN_OP_POST_INC: OpCode = 10
// Left-associative
export const BIN_OP_ADD: OpCode = 11
export const BIN_OP_SUB: OpCode = 12
export const BIN_OP_MUL: OpCode = 13
export const BIN_OP_DIV: OpCode = 14
export const BIN_OP_REM: OpCode = 15
export const BIN_OP_POW: OpCode = 16
export const BIN_OP_LT: OpCode = 17
export const BIN_OP_LE: OpCode = 18
export const BIN_OP_GT: OpCode = 19
export const BIN_OP_GE: OpCode = 20
export const BIN_OP_IN: OpCode = 21
export const BIN_OP_INSTANCEOF: OpCode = 22
export const BIN_OP_SHL: OpCode = 23
export const BIN_OP_SHR: OpCode = 24
export const BIN_OP_U_SHR: OpCode = 25
export const BIN_OP_LOOSE_EQ: OpCode = 26
export const BIN_OP_LOOSE_NE: OpCode = 27
export const BIN_OP_STRICT_EQ: OpCode = 28
export const BIN_OP_STRICT_NE: OpCode = 29
export const BIN_OP_NULLISH_COALESCING: OpCode = 30
export const BIN_OP_LOGICAL_OR: OpCode = 31
export const BIN_OP_LOGICAL_AND: OpCode = 32
export const BIN_OP_BITWISE_OR: OpCode = 33
export const BIN_OP_BITWISE_AND: OpCode = 34
export const BIN_OP_BITWISE_XOR: OpCode = 35
// Non-associative
export const BIN_OP_COMMA: OpCode = 36
// Right-associative
export const BIN_OP_ASSIGN: OpCode = 37
export const BIN_OP_ADD_ASSIGN: OpCode = 38
export const BIN_OP_SUB_ASSIGN: OpCode = 39
export const BIN_OP_MUL_ASSIGN: OpCode = 40
export const BIN_OP_DIV_ASSIGN: OpCode = 41
export const BIN_OP_REM_ASSIGN: OpCode = 42
export const BIN_OP_POW_ASSIGN: OpCode = 43
export const BIN_OP_SHL_ASSIGN: OpCode = 44
export const BIN_OP_SHR_ASSIGN: OpCode = 45
export const BIN_OP_U_SHR_ASSIGN: OpCode = 46
export const BIN_OP_BITWISE_OR_ASSIGN: OpCode = 47
export const BIN_OP_BITWISE_AND_ASSIGN: OpCode = 48
export const BIN_OP_BITWISE_XOR_ASSIGN: OpCode = 49
export const BIN_OP_NULLISH_COALESCING_ASSIGN: OpCode = 50
export const BIN_OP_LOGICAL_OR_ASSIGN: OpCode = 51
export const BIN_OP_LOGICAL_AND_ASSIGN: OpCode = 52

export struct OpTableEntry {
    export text: string `json:"Text" xml:"Text,xdefault"`,
    export level: L `json:"Level" xml:"Level,xdefault"`,
    export is_keyword: boolean `json:"IsKeyword" xml:"IsKeyword,xdefault"`,
}

export let op_table = ([OpTableEntry]) { OpTableEntry { text: "+", level: L_PREFIX, is_keyword: false }, OpTableEntry { text: "-", level: L_PREFIX, is_keyword: false }, OpTableEntry { text: "~", level: L_PREFIX, is_keyword: false }, OpTableEntry { text: "!", level: L_PREFIX, is_keyword: false }, OpTableEntry { text: "void", level: L_PREFIX, is_keyword: true }, OpTableEntry { text: "typeof", level: L_PREFIX, is_keyword: true }, OpTableEntry { text: "delete", level: L_PREFIX, is_keyword: true }, OpTableEntry { text: "--", level: L_PREFIX, is_keyword: false }, OpTableEntry { text: "++", level: L_PREFIX, is_keyword: false }, OpTableEntry { text: "--", level: L_POSTFIX, is_keyword: false }, OpTableEntry { text: "++", level: L_POSTFIX, is_keyword: false }, OpTableEntry { text: "+", level: L_ADD, is_keyword: false }, OpTableEntry { text: "-", level: L_ADD, is_keyword: false }, OpTableEntry { text: "*", level: L_MULTIPLY, is_keyword: false }, OpTableEntry { text: "/", level: L_MULTIPLY, is_keyword: false }, OpTableEntry { text: "%", level: L_MULTIPLY, is_keyword: false }, OpTableEntry { text: "**", level: L_EXPONENTIATION, is_keyword: false }, OpTableEntry { text: "<", level: L_COMPARE, is_keyword: false }, OpTableEntry { text: "<=", level: L_COMPARE, is_keyword: false }, OpTableEntry { text: ">", level: L_COMPARE, is_keyword: false }, OpTableEntry { text: ">=", level: L_COMPARE, is_keyword: false }, OpTableEntry { text: "in", level: L_COMPARE, is_keyword: true }, OpTableEntry { text: "instanceof", level: L_COMPARE, is_keyword: true }, OpTableEntry { text: "<<", level: L_SHIFT, is_keyword: false }, OpTableEntry { text: ">>", level: L_SHIFT, is_keyword: false }, OpTableEntry { text: ">>>", level: L_SHIFT, is_keyword: false }, OpTableEntry { text: "==", level: L_EQUALS, is_keyword: false }, OpTableEntry { text: "!=", level: L_EQUALS, is_keyword: false }, OpTableEntry { text: "===", level: L_EQUALS, is_keyword: false }, OpTableEntry { text: "!==", level: L_EQUALS, is_keyword: false }, OpTableEntry { text: "??", level: L_NULLISH_COALESCING, is_keyword: false }, OpTableEntry { text: "||", level: L_LOGICAL_OR, is_keyword: false }, OpTableEntry { text: "&&", level: L_LOGICAL_AND, is_keyword: false }, OpTableEntry { text: "|", level: L_BITWISE_OR, is_keyword: false }, OpTableEntry { text: "&", level: L_BITWISE_AND, is_keyword: false }, OpTableEntry { text: "^", level: L_BITWISE_XOR, is_keyword: false }, OpTableEntry { text: ",", level: L_COMMA, is_keyword: false }, OpTableEntry { text: "=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "+=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "-=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "*=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "/=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "%=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "**=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "<<=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: ">>=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: ">>>=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "|=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "&=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "^=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "??=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "||=", level: L_ASSIGN, is_keyword: false }, OpTableEntry { text: "&&=", level: L_ASSIGN, is_keyword: false } }

export struct LocRef {
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
    export ref: Ref `json:"Ref" xml:"Ref,xdefault"`,
}

export type PropertyKind = uint8

export const PROPERTY_NORMAL: PropertyKind = 0
export const PROPERTY_GET: PropertyKind = 1
export const PROPERTY_SET: PropertyKind = 2
export const PROPERTY_SPREAD: PropertyKind = 3
export const PROPERTY_DECLARE: PropertyKind = 4
export const PROPERTY_CLASS_STATIC_BLOCK: PropertyKind = 5

export struct ClassStaticBlock {
    export block: SBlock `json:"Block" xml:"Block,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

export type PropertyFlags = uint8

export const PROPERTY_IS_COMPUTED: PropertyFlags = 1 << 0
export const PROPERTY_IS_METHOD: PropertyFlags = 1 << 1
export const PROPERTY_IS_STATIC: PropertyFlags = 1 << 2
export const PROPERTY_WAS_SHORTHAND: PropertyFlags = 1 << 3
export const PROPERTY_PREFER_QUOTED_KEY: PropertyFlags = 1 << 4

export function (flags: PropertyFlags).has(flag: PropertyFlags) -> boolean {
    return (flags & flag) != 0
}

export struct Property {
    export class_static_block: &ClassStaticBlock `json:"ClassStaticBlock" xml:"ClassStaticBlock,xdefault"`,
    export key: Expr `json:"Key" xml:"Key,xdefault"`,
    export value_or_nil: Expr `json:"ValueOrNil" xml:"ValueOrNil,xdefault"`,
    export initializer_or_nil: Expr `json:"InitializerOrNil" xml:"InitializerOrNil,xdefault"`,
    export decorators: [Expr] `json:"Decorators" xml:"Decorators,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
    export close_bracket_loc: logger::Loc `json:"CloseBracketLoc" xml:"CloseBracketLoc,xdefault"`,
    export kind: PropertyKind `json:"Kind" xml:"Kind,xdefault"`,
    export flags: PropertyFlags `json:"Flags" xml:"Flags,xdefault"`,
}

export struct PropertyBinding {
    export key: Expr `json:"Key" xml:"Key,xdefault"`,
    export value: Binding `json:"Value" xml:"Value,xdefault"`,
    export default_value_or_nil: Expr `json:"DefaultValueOrNil" xml:"DefaultValueOrNil,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
    export close_bracket_loc: logger::Loc `json:"CloseBracketLoc" xml:"CloseBracketLoc,xdefault"`,
    export is_computed: boolean `json:"IsComputed" xml:"IsComputed,xdefault"`,
    export is_spread: boolean `json:"IsSpread" xml:"IsSpread,xdefault"`,
    export prefer_quoted_key: boolean `json:"PreferQuotedKey" xml:"PreferQuotedKey,xdefault"`,
}

export struct Arg {
    export binding: Binding `json:"Binding" xml:"Binding,xdefault"`,
    export default_or_nil: Expr `json:"DefaultOrNil" xml:"DefaultOrNil,xdefault"`,
    export decorators: [Expr] `json:"Decorators" xml:"Decorators,xdefault"`,
    export is_type_script_ctor_field: boolean `json:"IsTypeScriptCtorField" xml:"IsTypeScriptCtorField,xdefault"`,
}

export struct Fn {
    export name: &LocRef `json:"Name" xml:"Name,xdefault"`,
    export args: [Arg] `json:"Args" xml:"Args,xdefault"`,
    export body: FnBody `json:"Body" xml:"Body,xdefault"`,
    export arguments_ref: Ref `json:"ArgumentsRef" xml:"ArgumentsRef,xdefault"`,
    export open_paren_loc: logger::Loc `json:"OpenParenLoc" xml:"OpenParenLoc,xdefault"`,
    export is_async: boolean `json:"IsAsync" xml:"IsAsync,xdefault"`,
    export is_generator: boolean `json:"IsGenerator" xml:"IsGenerator,xdefault"`,
    export has_rest_arg: boolean `json:"HasRestArg" xml:"HasRestArg,xdefault"`,
    export has_if_scope: boolean `json:"HasIfScope" xml:"HasIfScope,xdefault"`,
    export is_unique_formal_parameters: boolean `json:"IsUniqueFormalParameters" xml:"IsUniqueFormalParameters,xdefault"`,
}

export struct FnBody {
    export block: SBlock `json:"Block" xml:"Block,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

export struct Class {
    export decorators: [Expr] `json:"Decorators" xml:"Decorators,xdefault"`,
    export name: &LocRef `json:"Name" xml:"Name,xdefault"`,
    export extends_or_nil: Expr `json:"ExtendsOrNil" xml:"ExtendsOrNil,xdefault"`,
    export properties: [Property] `json:"Properties" xml:"Properties,xdefault"`,
    export class_keyword: logger::Range `json:"ClassKeyword" xml:"ClassKeyword,xdefault"`,
    export body_loc: logger::Loc `json:"BodyLoc" xml:"BodyLoc,xdefault"`,
    export close_brace_loc: logger::Loc `json:"CloseBraceLoc" xml:"CloseBraceLoc,xdefault"`,
}

export struct ArrayBinding {
    export binding: Binding `json:"Binding" xml:"Binding,xdefault"`,
    export default_value_or_nil: Expr `json:"DefaultValueOrNil" xml:"DefaultValueOrNil,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

export struct Binding {
    export data: B `json:"Data" xml:"Data,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

// This interface is never called. Its purpose is to encode a variant type in
// Go's type system.
export interface B {
    private function is_binding()
}

function (self_recv: &BMissing).is_binding() {
}

function (self_recv: &BIdentifier).is_binding() {
}

function (self_recv: &BArray).is_binding() {
}

function (self_recv: &BObject).is_binding() {
}

export struct BMissing {
}

export struct BIdentifier {
    export ref: Ref `json:"Ref" xml:"Ref,xdefault"`,
}

export struct BArray {
    export items: [ArrayBinding] `json:"Items" xml:"Items,xdefault"`,
    export close_bracket_loc: logger::Loc `json:"CloseBracketLoc" xml:"CloseBracketLoc,xdefault"`,
    export has_spread: boolean `json:"HasSpread" xml:"HasSpread,xdefault"`,
    export is_single_line: boolean `json:"IsSingleLine" xml:"IsSingleLine,xdefault"`,
}

export struct BObject {
    export properties: [PropertyBinding] `json:"Properties" xml:"Properties,xdefault"`,
    export close_brace_loc: logger::Loc `json:"CloseBraceLoc" xml:"CloseBraceLoc,xdefault"`,
    export is_single_line: boolean `json:"IsSingleLine" xml:"IsSingleLine,xdefault"`,
}

export struct Expr {
    export data: E `json:"Data" xml:"Data,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

// This interface is never called. Its purpose is to encode a variant type in
// Go's type system.
export interface E {
    private function is_expr()
}

function (self_recv: &EArray).is_expr() {
}

function (self_recv: &EUnary).is_expr() {
}

function (self_recv: &EBinary).is_expr() {
}

function (self_recv: &EBoolean).is_expr() {
}

function (self_recv: &ESuper).is_expr() {
}

function (self_recv: &ENull).is_expr() {
}

function (self_recv: &EUndefined).is_expr() {
}

function (self_recv: &EThis).is_expr() {
}

function (self_recv: &ENew).is_expr() {
}

function (self_recv: &ENewTarget).is_expr() {
}

function (self_recv: &EImportMeta).is_expr() {
}

function (self_recv: &ECall).is_expr() {
}

function (self_recv: &EDot).is_expr() {
}

function (self_recv: &EIndex).is_expr() {
}

function (self_recv: &EArrow).is_expr() {
}

function (self_recv: &EFunction).is_expr() {
}

function (self_recv: &EClass).is_expr() {
}

function (self_recv: &EIdentifier).is_expr() {
}

function (self_recv: &EImportIdentifier).is_expr() {
}

function (self_recv: &EPrivateIdentifier).is_expr() {
}

function (self_recv: &EMangledProp).is_expr() {
}

function (self_recv: &EJSXElement).is_expr() {
}

function (self_recv: &EMissing).is_expr() {
}

function (self_recv: &ENumber).is_expr() {
}

function (self_recv: &EBigInt).is_expr() {
}

function (self_recv: &EObject).is_expr() {
}

function (self_recv: &ESpread).is_expr() {
}

function (self_recv: &EString).is_expr() {
}

function (self_recv: &ETemplate).is_expr() {
}

function (self_recv: &ERegExp).is_expr() {
}

function (self_recv: &EInlinedEnum).is_expr() {
}

function (self_recv: &EAwait).is_expr() {
}

function (self_recv: &EYield).is_expr() {
}

function (self_recv: &EIf).is_expr() {
}

function (self_recv: &ERequireString).is_expr() {
}

function (self_recv: &ERequireResolveString).is_expr() {
}

function (self_recv: &EImportString).is_expr() {
}

function (self_recv: &EImportCall).is_expr() {
}

export struct EArray {
    export items: [Expr] `json:"Items" xml:"Items,xdefault"`,
    export comma_after_spread: logger::Loc `json:"CommaAfterSpread" xml:"CommaAfterSpread,xdefault"`,
    export close_bracket_loc: logger::Loc `json:"CloseBracketLoc" xml:"CloseBracketLoc,xdefault"`,
    export is_single_line: boolean `json:"IsSingleLine" xml:"IsSingleLine,xdefault"`,
    export is_parenthesized: boolean `json:"IsParenthesized" xml:"IsParenthesized,xdefault"`,
}

export struct EUnary {
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
    export op: OpCode `json:"Op" xml:"Op,xdefault"`,
    export was_originally_typeof_identifier: boolean `json:"WasOriginallyTypeofIdentifier" xml:"WasOriginallyTypeofIdentifier,xdefault"`,
    export was_originally_delete_of_identifier_or_property_access: boolean `json:"WasOriginallyDeleteOfIdentifierOrPropertyAccess" xml:"WasOriginallyDeleteOfIdentifierOrPropertyAccess,xdefault"`,
}

export struct EBinary {
    export left: Expr `json:"Left" xml:"Left,xdefault"`,
    export right: Expr `json:"Right" xml:"Right,xdefault"`,
    export op: OpCode `json:"Op" xml:"Op,xdefault"`,
}

export struct EBoolean {
    export value: boolean `json:"Value" xml:"Value,xdefault"`,
}

export struct EMissing {
}

export struct ESuper {
}

export struct ENull {
}

export struct EUndefined {
}

export struct EThis {
}

export struct ENewTarget {
    export range: logger::Range `json:"Range" xml:"Range,xdefault"`,
}

export struct EImportMeta {
    export range_len: int32 `json:"RangeLen" xml:"RangeLen,xdefault"`,
}

// These help reduce unnecessary memory allocations
export let b_missing_shared = &BMissing {}

export let e_missing_shared = &EMissing {}

export let e_super_shared = &ESuper {}

export let e_null_shared = &ENull {}

export let e_undefined_shared = &EUndefined {}

export let e_this_shared = &EThis {}

export let s_empty_shared = &SEmpty {}

export let s_debugger_shared = &SDebugger {}

export struct ENew {
    export target: Expr `json:"Target" xml:"Target,xdefault"`,
    export args: [Expr] `json:"Args" xml:"Args,xdefault"`,
    export close_paren_loc: logger::Loc `json:"CloseParenLoc" xml:"CloseParenLoc,xdefault"`,
    export is_multi_line: boolean `json:"IsMultiLine" xml:"IsMultiLine,xdefault"`,
    export can_be_unwrapped_if_unused: boolean `json:"CanBeUnwrappedIfUnused" xml:"CanBeUnwrappedIfUnused,xdefault"`,
}

export type CallKind = uint8

export const NORMAL_CALL: CallKind = 0
export const DIRECT_EVAL: CallKind = 1
export const TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS: CallKind = 2
export const INTERNAL_PUBLIC_FIELD_CALL: CallKind = 3

export type OptionalChain = uint8

// "a.b"
export const OPTIONAL_CHAIN_NONE: OptionalChain = 0
// "a?.b"
export const OPTIONAL_CHAIN_START: OptionalChain = 1
// "a?.b.c" => ".c" is OptionalChainContinue
// "(a?.b).c" => ".c" is OptionalChainNone
export const OPTIONAL_CHAIN_CONTINUE: OptionalChain = 2

export struct ECall {
    export target: Expr `json:"Target" xml:"Target,xdefault"`,
    export args: [Expr] `json:"Args" xml:"Args,xdefault"`,
    export close_paren_loc: logger::Loc `json:"CloseParenLoc" xml:"CloseParenLoc,xdefault"`,
    export optional_chain: OptionalChain `json:"OptionalChain" xml:"OptionalChain,xdefault"`,
    export kind: CallKind `json:"Kind" xml:"Kind,xdefault"`,
    export is_multi_line: boolean `json:"IsMultiLine" xml:"IsMultiLine,xdefault"`,
    export can_be_unwrapped_if_unused: boolean `json:"CanBeUnwrappedIfUnused" xml:"CanBeUnwrappedIfUnused,xdefault"`,
}

export function (a: &ECall).has_same_flags_as(b: &ECall) -> boolean {
    return (a.optional_chain == b.optional_chain) and (a.kind == b.kind) and (a.can_be_unwrapped_if_unused == b.can_be_unwrapped_if_unused)
}

export struct EDot {
    export target: Expr `json:"Target" xml:"Target,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export name_loc: logger::Loc `json:"NameLoc" xml:"NameLoc,xdefault"`,
    export optional_chain: OptionalChain `json:"OptionalChain" xml:"OptionalChain,xdefault"`,
    export can_be_removed_if_unused: boolean `json:"CanBeRemovedIfUnused" xml:"CanBeRemovedIfUnused,xdefault"`,
    export call_can_be_unwrapped_if_unused: boolean `json:"CallCanBeUnwrappedIfUnused" xml:"CallCanBeUnwrappedIfUnused,xdefault"`,
}

export function (a: &EDot).has_same_flags_as(b: &EDot) -> boolean {
    return (a.optional_chain == b.optional_chain) and (a.can_be_removed_if_unused == b.can_be_removed_if_unused) and (a.call_can_be_unwrapped_if_unused == b.call_can_be_unwrapped_if_unused)
}

export struct EIndex {
    export target: Expr `json:"Target" xml:"Target,xdefault"`,
    export index: Expr `json:"Index" xml:"Index,xdefault"`,
    export close_bracket_loc: logger::Loc `json:"CloseBracketLoc" xml:"CloseBracketLoc,xdefault"`,
    export optional_chain: OptionalChain `json:"OptionalChain" xml:"OptionalChain,xdefault"`,
    export can_be_removed_if_unused: boolean `json:"CanBeRemovedIfUnused" xml:"CanBeRemovedIfUnused,xdefault"`,
    export call_can_be_unwrapped_if_unused: boolean `json:"CallCanBeUnwrappedIfUnused" xml:"CallCanBeUnwrappedIfUnused,xdefault"`,
}

export function (a: &EIndex).has_same_flags_as(b: &EIndex) -> boolean {
    return (a.optional_chain == b.optional_chain) and (a.can_be_removed_if_unused == b.can_be_removed_if_unused) and (a.call_can_be_unwrapped_if_unused == b.call_can_be_unwrapped_if_unused)
}

export struct EArrow {
    export args: [Arg] `json:"Args" xml:"Args,xdefault"`,
    export body: FnBody `json:"Body" xml:"Body,xdefault"`,
    export is_async: boolean `json:"IsAsync" xml:"IsAsync,xdefault"`,
    export has_rest_arg: boolean `json:"HasRestArg" xml:"HasRestArg,xdefault"`,
    export prefer_expr: boolean `json:"PreferExpr" xml:"PreferExpr,xdefault"`,
}

export struct EFunction {
    export fn: Fn `json:"Fn" xml:"Fn,xdefault"`,
}

export struct EClass {
    export class: Class `json:"Class" xml:"Class,xdefault"`,
}

export struct EIdentifier {
    export ref: Ref `json:"Ref" xml:"Ref,xdefault"`,
    export must_keep_due_to_with_stmt: boolean `json:"MustKeepDueToWithStmt" xml:"MustKeepDueToWithStmt,xdefault"`,
    export can_be_removed_if_unused: boolean `json:"CanBeRemovedIfUnused" xml:"CanBeRemovedIfUnused,xdefault"`,
    export call_can_be_unwrapped_if_unused: boolean `json:"CallCanBeUnwrappedIfUnused" xml:"CallCanBeUnwrappedIfUnused,xdefault"`,
}

// This is similar to an EIdentifier but it represents a reference to an ES6
// import item.
//
// Depending on how the code is linked, the file containing this EImportIdentifier
// may or may not be in the same module group as the file it was imported from.
//
// If it's the same module group than we can just merge the import item symbol
// with the corresponding symbol that was imported, effectively renaming them
// to be the same thing and statically binding them together.
//
// But if it's a different module group, then the import must be dynamically
// evaluated using a property access off the corresponding namespace symbol,
// which represents the result of a require() call.
//
// It's stored as a separate type so it's not easy to confuse with a plain
// identifier. For example, it'd be bad if code trying to convert "{x: x}" into
// "{x}" shorthand syntax wasn't aware that the "x" in this case is actually
// "{x: importedNamespace.x}". This separate type forces code to opt-in to
// doing this instead of opt-out.
export struct EImportIdentifier {
    export ref: Ref `json:"Ref" xml:"Ref,xdefault"`,
    export prefer_quoted_key: boolean `json:"PreferQuotedKey" xml:"PreferQuotedKey,xdefault"`,
    export was_originally_identifier: boolean `json:"WasOriginallyIdentifier" xml:"WasOriginallyIdentifier,xdefault"`,
}

// This is similar to EIdentifier but it represents class-private fields and
// methods. It can be used where computed properties can be used, such as
// EIndex and Property.
export struct EPrivateIdentifier {
    export ref: Ref `json:"Ref" xml:"Ref,xdefault"`,
}

// This represents an internal property name that can be mangled. The symbol
// referenced by this expression should be a "SymbolMangledProp" symbol.
export struct EMangledProp {
    export ref: Ref `json:"Ref" xml:"Ref,xdefault"`,
}

export struct EJSXElement {
    export tag_or_nil: Expr `json:"TagOrNil" xml:"TagOrNil,xdefault"`,
    export properties: [Property] `json:"Properties" xml:"Properties,xdefault"`,
    export nullable_children: [Expr] `json:"NullableChildren" xml:"NullableChildren,xdefault"`,
    export close_loc: logger::Loc `json:"CloseLoc" xml:"CloseLoc,xdefault"`,
    export is_tag_single_line: boolean `json:"IsTagSingleLine" xml:"IsTagSingleLine,xdefault"`,
}

export struct ENumber {
    export value: float `json:"Value" xml:"Value,xdefault"`,
}

export struct EBigInt {
    export value: string `json:"Value" xml:"Value,xdefault"`,
}

export struct EObject {
    export properties: [Property] `json:"Properties" xml:"Properties,xdefault"`,
    export comma_after_spread: logger::Loc `json:"CommaAfterSpread" xml:"CommaAfterSpread,xdefault"`,
    export close_brace_loc: logger::Loc `json:"CloseBraceLoc" xml:"CloseBraceLoc,xdefault"`,
    export is_single_line: boolean `json:"IsSingleLine" xml:"IsSingleLine,xdefault"`,
    export is_parenthesized: boolean `json:"IsParenthesized" xml:"IsParenthesized,xdefault"`,
}

export struct ESpread {
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
}

// This is used for both strings and no-substitution template literals to reduce
// the number of cases that need to be checked for string optimization code
export struct EString {
    export value: [uint16] `json:"Value" xml:"Value,xdefault"`,
    export legacy_octal_loc: logger::Loc `json:"LegacyOctalLoc" xml:"LegacyOctalLoc,xdefault"`,
    export prefer_template: boolean `json:"PreferTemplate" xml:"PreferTemplate,xdefault"`,
}

export struct TemplatePart {
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
    export tail_raw: string `json:"TailRaw" xml:"TailRaw,xdefault"`,
    export tail_cooked: [uint16] `json:"TailCooked" xml:"TailCooked,xdefault"`,
    export tail_loc: logger::Loc `json:"TailLoc" xml:"TailLoc,xdefault"`,
}

export struct ETemplate {
    export tag_or_nil: Expr `json:"TagOrNil" xml:"TagOrNil,xdefault"`,
    export head_raw: string `json:"HeadRaw" xml:"HeadRaw,xdefault"`,
    export head_cooked: [uint16] `json:"HeadCooked" xml:"HeadCooked,xdefault"`,
    export parts: [TemplatePart] `json:"Parts" xml:"Parts,xdefault"`,
    export head_loc: logger::Loc `json:"HeadLoc" xml:"HeadLoc,xdefault"`,
    export legacy_octal_loc: logger::Loc `json:"LegacyOctalLoc" xml:"LegacyOctalLoc,xdefault"`,
    export tag_was_originally_property_access: boolean `json:"TagWasOriginallyPropertyAccess" xml:"TagWasOriginallyPropertyAccess,xdefault"`,
}

export struct ERegExp {
    export value: string `json:"Value" xml:"Value,xdefault"`,
}

export struct EInlinedEnum {
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
    export comment: string `json:"Comment" xml:"Comment,xdefault"`,
}

export struct EAwait {
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
}

export struct EYield {
    export value_or_nil: Expr `json:"ValueOrNil" xml:"ValueOrNil,xdefault"`,
    export is_star: boolean `json:"IsStar" xml:"IsStar,xdefault"`,
}

export struct EIf {
    export test: Expr `json:"Test" xml:"Test,xdefault"`,
    export yes: Expr `json:"Yes" xml:"Yes,xdefault"`,
    export no: Expr `json:"No" xml:"No,xdefault"`,
}

export struct ERequireString {
    export import_record_index: uint32 `json:"ImportRecordIndex" xml:"ImportRecordIndex,xdefault"`,
    export close_paren_loc: logger::Loc `json:"CloseParenLoc" xml:"CloseParenLoc,xdefault"`,
}

export struct ERequireResolveString {
    export import_record_index: uint32 `json:"ImportRecordIndex" xml:"ImportRecordIndex,xdefault"`,
    export close_paren_loc: logger::Loc `json:"CloseParenLoc" xml:"CloseParenLoc,xdefault"`,
}

export struct EImportString {
    export import_record_index: uint32 `json:"ImportRecordIndex" xml:"ImportRecordIndex,xdefault"`,
    export close_paren_loc: logger::Loc `json:"CloseParenLoc" xml:"CloseParenLoc,xdefault"`,
}

export struct EImportCall {
    export expr: Expr `json:"Expr" xml:"Expr,xdefault"`,
    export options_or_nil: Expr `json:"OptionsOrNil" xml:"OptionsOrNil,xdefault"`,
    export close_paren_loc: logger::Loc `json:"CloseParenLoc" xml:"CloseParenLoc,xdefault"`,
}

export struct Stmt {
    export data: S `json:"Data" xml:"Data,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

// This interface is never called. Its purpose is to encode a variant type in
// Go's type system.
export interface S {
    private function is_stmt()
}

function (self_recv: &SBlock).is_stmt() {
}

function (self_recv: &SComment).is_stmt() {
}

function (self_recv: &SDebugger).is_stmt() {
}

function (self_recv: &SDirective).is_stmt() {
}

function (self_recv: &SEmpty).is_stmt() {
}

function (self_recv: &STypeScript).is_stmt() {
}

function (self_recv: &SExportClause).is_stmt() {
}

function (self_recv: &SExportFrom).is_stmt() {
}

function (self_recv: &SExportDefault).is_stmt() {
}

function (self_recv: &SExportStar).is_stmt() {
}

function (self_recv: &SExportEquals).is_stmt() {
}

function (self_recv: &SLazyExport).is_stmt() {
}

function (self_recv: &SExpr).is_stmt() {
}

function (self_recv: &SEnum).is_stmt() {
}

function (self_recv: &SNamespace).is_stmt() {
}

function (self_recv: &SFunction).is_stmt() {
}

function (self_recv: &SClass).is_stmt() {
}

function (self_recv: &SLabel).is_stmt() {
}

function (self_recv: &SIf).is_stmt() {
}

function (self_recv: &SFor).is_stmt() {
}

function (self_recv: &SForIn).is_stmt() {
}

function (self_recv: &SForOf).is_stmt() {
}

function (self_recv: &SDoWhile).is_stmt() {
}

function (self_recv: &SWhile).is_stmt() {
}

function (self_recv: &SWith).is_stmt() {
}

function (self_recv: &STry).is_stmt() {
}

function (self_recv: &SSwitch).is_stmt() {
}

function (self_recv: &SImport).is_stmt() {
}

function (self_recv: &SReturn).is_stmt() {
}

function (self_recv: &SThrow).is_stmt() {
}

function (self_recv: &SLocal).is_stmt() {
}

function (self_recv: &SBreak).is_stmt() {
}

function (self_recv: &SContinue).is_stmt() {
}

export struct SBlock {
    export stmts: [Stmt] `json:"Stmts" xml:"Stmts,xdefault"`,
    export close_brace_loc: logger::Loc `json:"CloseBraceLoc" xml:"CloseBraceLoc,xdefault"`,
}

export struct SEmpty {
}

// This is a stand-in for a TypeScript type declaration
export struct STypeScript {
}

export struct SComment {
    export text: string `json:"Text" xml:"Text,xdefault"`,
    export is_legal_comment: boolean `json:"IsLegalComment" xml:"IsLegalComment,xdefault"`,
}

export struct SDebugger {
}

export struct SDirective {
    export value: [uint16] `json:"Value" xml:"Value,xdefault"`,
    export legacy_octal_loc: logger::Loc `json:"LegacyOctalLoc" xml:"LegacyOctalLoc,xdefault"`,
}

export struct SExportClause {
    export items: [ClauseItem] `json:"Items" xml:"Items,xdefault"`,
    export is_single_line: boolean `json:"IsSingleLine" xml:"IsSingleLine,xdefault"`,
}

export struct SExportFrom {
    export items: [ClauseItem] `json:"Items" xml:"Items,xdefault"`,
    export namespace_ref: Ref `json:"NamespaceRef" xml:"NamespaceRef,xdefault"`,
    export import_record_index: uint32 `json:"ImportRecordIndex" xml:"ImportRecordIndex,xdefault"`,
    export is_single_line: boolean `json:"IsSingleLine" xml:"IsSingleLine,xdefault"`,
}

export struct SExportDefault {
    export value: Stmt `json:"Value" xml:"Value,xdefault"`,
    export default_name: LocRef `json:"DefaultName" xml:"DefaultName,xdefault"`,
}

export struct ExportStarAlias {
    export original_name: string `json:"OriginalName" xml:"OriginalName,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

export struct SExportStar {
    export alias: &ExportStarAlias `json:"Alias" xml:"Alias,xdefault"`,
    export namespace_ref: Ref `json:"NamespaceRef" xml:"NamespaceRef,xdefault"`,
    export import_record_index: uint32 `json:"ImportRecordIndex" xml:"ImportRecordIndex,xdefault"`,
}

// This is an "export = value;" statement in TypeScript
export struct SExportEquals {
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
}

// The decision of whether to export an expression using "module.exports" or
// "export default" is deferred until linking using this statement kind
export struct SLazyExport {
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
}

export struct SExpr {
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
    export does_not_affect_tree_shaking: boolean `json:"DoesNotAffectTreeShaking" xml:"DoesNotAffectTreeShaking,xdefault"`,
}

export struct EnumValue {
    export value_or_nil: Expr `json:"ValueOrNil" xml:"ValueOrNil,xdefault"`,
    export name: [uint16] `json:"Name" xml:"Name,xdefault"`,
    export ref: Ref `json:"Ref" xml:"Ref,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

export struct SEnum {
    export values: [EnumValue] `json:"Values" xml:"Values,xdefault"`,
    export name: LocRef `json:"Name" xml:"Name,xdefault"`,
    export arg: Ref `json:"Arg" xml:"Arg,xdefault"`,
    export is_export: boolean `json:"IsExport" xml:"IsExport,xdefault"`,
}

export struct SNamespace {
    export stmts: [Stmt] `json:"Stmts" xml:"Stmts,xdefault"`,
    export name: LocRef `json:"Name" xml:"Name,xdefault"`,
    export arg: Ref `json:"Arg" xml:"Arg,xdefault"`,
    export is_export: boolean `json:"IsExport" xml:"IsExport,xdefault"`,
}

export struct SFunction {
    export fn: Fn `json:"Fn" xml:"Fn,xdefault"`,
    export is_export: boolean `json:"IsExport" xml:"IsExport,xdefault"`,
}

export struct SClass {
    export class: Class `json:"Class" xml:"Class,xdefault"`,
    export is_export: boolean `json:"IsExport" xml:"IsExport,xdefault"`,
}

export struct SLabel {
    export stmt: Stmt `json:"Stmt" xml:"Stmt,xdefault"`,
    export name: LocRef `json:"Name" xml:"Name,xdefault"`,
}

export struct SIf {
    export test: Expr `json:"Test" xml:"Test,xdefault"`,
    export yes: Stmt `json:"Yes" xml:"Yes,xdefault"`,
    export no_or_nil: Stmt `json:"NoOrNil" xml:"NoOrNil,xdefault"`,
}

export struct SFor {
    export init_or_nil: Stmt `json:"InitOrNil" xml:"InitOrNil,xdefault"`,
    export test_or_nil: Expr `json:"TestOrNil" xml:"TestOrNil,xdefault"`,
    export update_or_nil: Expr `json:"UpdateOrNil" xml:"UpdateOrNil,xdefault"`,
    export body: Stmt `json:"Body" xml:"Body,xdefault"`,
}

export struct SForIn {
    export init: Stmt `json:"Init" xml:"Init,xdefault"`,
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
    export body: Stmt `json:"Body" xml:"Body,xdefault"`,
}

export struct SForOf {
    export init: Stmt `json:"Init" xml:"Init,xdefault"`,
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
    export body: Stmt `json:"Body" xml:"Body,xdefault"`,
    export await: logger::Range `json:"Await" xml:"Await,xdefault"`,
}

export struct SDoWhile {
    export body: Stmt `json:"Body" xml:"Body,xdefault"`,
    export test: Expr `json:"Test" xml:"Test,xdefault"`,
}

export struct SWhile {
    export test: Expr `json:"Test" xml:"Test,xdefault"`,
    export body: Stmt `json:"Body" xml:"Body,xdefault"`,
}

export struct SWith {
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
    export body: Stmt `json:"Body" xml:"Body,xdefault"`,
    export body_loc: logger::Loc `json:"BodyLoc" xml:"BodyLoc,xdefault"`,
}

export struct Catch {
    export binding_or_nil: Binding `json:"BindingOrNil" xml:"BindingOrNil,xdefault"`,
    export block: SBlock `json:"Block" xml:"Block,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
    export block_loc: logger::Loc `json:"BlockLoc" xml:"BlockLoc,xdefault"`,
}

export struct Finally {
    export block: SBlock `json:"Block" xml:"Block,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

export struct STry {
    export catch: &Catch `json:"Catch" xml:"Catch,xdefault"`,
    export finally: &Finally `json:"Finally" xml:"Finally,xdefault"`,
    export block: SBlock `json:"Block" xml:"Block,xdefault"`,
    export block_loc: logger::Loc `json:"BlockLoc" xml:"BlockLoc,xdefault"`,
}

export struct Case {
    export value_or_nil: Expr `json:"ValueOrNil" xml:"ValueOrNil,xdefault"`,
    export body: [Stmt] `json:"Body" xml:"Body,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

export struct SSwitch {
    export test: Expr `json:"Test" xml:"Test,xdefault"`,
    export cases: [Case] `json:"Cases" xml:"Cases,xdefault"`,
    export body_loc: logger::Loc `json:"BodyLoc" xml:"BodyLoc,xdefault"`,
    export close_brace_loc: logger::Loc `json:"CloseBraceLoc" xml:"CloseBraceLoc,xdefault"`,
}

// This object represents all of these types of import statements:
//
//	import 'path'
//	import {item1, item2} from 'path'
//	import * as ns from 'path'
//	import defaultItem, {item1, item2} from 'path'
//	import defaultItem, * as ns from 'path'
//
// Many parts are optional and can be combined in different ways. The only
// restriction is that you cannot have both a clause and a star namespace.
export struct SImport {
    export default_name: &LocRef `json:"DefaultName" xml:"DefaultName,xdefault"`,
    export items: &[ClauseItem] `json:"Items" xml:"Items,xdefault"`,
    export star_name_loc: &logger::Loc `json:"StarNameLoc" xml:"StarNameLoc,xdefault"`,
    export namespace_ref: Ref `json:"NamespaceRef" xml:"NamespaceRef,xdefault"`,
    export import_record_index: uint32 `json:"ImportRecordIndex" xml:"ImportRecordIndex,xdefault"`,
    export is_single_line: boolean `json:"IsSingleLine" xml:"IsSingleLine,xdefault"`,
}

export struct SReturn {
    export value_or_nil: Expr `json:"ValueOrNil" xml:"ValueOrNil,xdefault"`,
}

export struct SThrow {
    export value: Expr `json:"Value" xml:"Value,xdefault"`,
}

export type LocalKind = uint8

export const LOCAL_VAR: LocalKind = 0
export const LOCAL_LET: LocalKind = 1
export const LOCAL_CONST: LocalKind = 2

export struct SLocal {
    export decls: [Decl] `json:"Decls" xml:"Decls,xdefault"`,
    export kind: LocalKind `json:"Kind" xml:"Kind,xdefault"`,
    export is_export: boolean `json:"IsExport" xml:"IsExport,xdefault"`,
    export was_ts_import_equals: boolean `json:"WasTSImportEquals" xml:"WasTSImportEquals,xdefault"`,
}

export struct SBreak {
    export label: &LocRef `json:"Label" xml:"Label,xdefault"`,
}

export struct SContinue {
    export label: &LocRef `json:"Label" xml:"Label,xdefault"`,
}

export struct ClauseItem {
    export alias: string `json:"Alias" xml:"Alias,xdefault"`,
    export original_name: string `json:"OriginalName" xml:"OriginalName,xdefault"`,
    export alias_loc: logger::Loc `json:"AliasLoc" xml:"AliasLoc,xdefault"`,
    export name: LocRef `json:"Name" xml:"Name,xdefault"`,
}

export struct Decl {
    export binding: Binding `json:"Binding" xml:"Binding,xdefault"`,
    export value_or_nil: Expr `json:"ValueOrNil" xml:"ValueOrNil,xdefault"`,
}

export type SymbolKind = uint8

// An unbound symbol is one that isn't declared in the file it's referenced
// in. For example, using "window" without declaring it will be unbound.
export const SYMBOL_UNBOUND: SymbolKind = 0
// This has special merging behavior. You're allowed to re-declare these
// symbols more than once in the same scope. These symbols are also hoisted
// out of the scope they are declared in to the closest containing function
// or module scope. These are the symbols with this kind:
//
// - Function arguments
// - Function statements
// - Variables declared using "var"
//
export const SYMBOL_HOISTED: SymbolKind = 1
export const SYMBOL_HOISTED_FUNCTION: SymbolKind = 2
// There's a weird special case where catch variables declared using a simple
// identifier (i.e. not a binding pattern) block hoisted variables instead of
// becoming an error:
//
//   var e = 0;
//   try { throw 1 } catch (e) {
//     print(e) // 1
//     var e = 2
//     print(e) // 2
//   }
//   print(e) // 0 (since the hoisting stops at the catch block boundary)
//
// However, other forms are still a syntax error:
//
//   try {} catch (e) { let e }
//   try {} catch ({e}) { var e }
//
// This symbol is for handling this weird special case.
export const SYMBOL_CATCH_IDENTIFIER: SymbolKind = 3
// Generator and async functions are not hoisted, but still have special
// properties such as being able to overwrite previous functions with the
// same name
export const SYMBOL_GENERATOR_OR_ASYNC_FUNCTION: SymbolKind = 4
// This is the special "arguments" variable inside functions
export const SYMBOL_ARGUMENTS: SymbolKind = 5
// Classes can merge with TypeScript namespaces.
export const SYMBOL_CLASS: SymbolKind = 6
// A class-private identifier (i.e. "#foo").
export const SYMBOL_PRIVATE_FIELD: SymbolKind = 7
export const SYMBOL_PRIVATE_METHOD: SymbolKind = 8
export const SYMBOL_PRIVATE_GET: SymbolKind = 9
export const SYMBOL_PRIVATE_SET: SymbolKind = 10
export const SYMBOL_PRIVATE_GET_SET_PAIR: SymbolKind = 11
export const SYMBOL_PRIVATE_STATIC_FIELD: SymbolKind = 12
export const SYMBOL_PRIVATE_STATIC_METHOD: SymbolKind = 13
export const SYMBOL_PRIVATE_STATIC_GET: SymbolKind = 14
export const SYMBOL_PRIVATE_STATIC_SET: SymbolKind = 15
export const SYMBOL_PRIVATE_STATIC_GET_SET_PAIR: SymbolKind = 16
// Labels are in their own namespace
export const SYMBOL_LABEL: SymbolKind = 17
// TypeScript enums can merge with TypeScript namespaces and other TypeScript
// enums.
export const SYMBOL_TS_ENUM: SymbolKind = 18
// TypeScript namespaces can merge with classes, functions, TypeScript enums,
// and other TypeScript namespaces.
export const SYMBOL_TS_NAMESPACE: SymbolKind = 19
// In TypeScript, imports are allowed to silently collide with symbols within
// the module. Presumably this is because the imports may be type-only.
export const SYMBOL_IMPORT: SymbolKind = 20
// Assigning to a "const" symbol will throw a TypeError at runtime
export const SYMBOL_CONST: SymbolKind = 21
// Injected symbols can be overridden by provided defines
export const SYMBOL_INJECTED: SymbolKind = 22
// Properties can optionally be renamed to shorter names
export const SYMBOL_MANGLED_PROP: SymbolKind = 23
// This annotates all other symbols that don't have special behavior.
export const SYMBOL_OTHER: SymbolKind = 24

export function (kind: SymbolKind).is_private() -> boolean {
    return (kind >= SYMBOL_PRIVATE_FIELD) and (kind <= SYMBOL_PRIVATE_STATIC_GET_SET_PAIR)
}

export function (kind: SymbolKind).feature() -> compat::JSFeature {
    when kind is {
        SYMBOL_PRIVATE_FIELD => {
            return compat::CLASS_PRIVATE_FIELD
        }
        SYMBOL_PRIVATE_METHOD => {
            return compat::CLASS_PRIVATE_METHOD
        }
        SYMBOL_PRIVATE_GET | SYMBOL_PRIVATE_SET | SYMBOL_PRIVATE_GET_SET_PAIR => {
            return compat::CLASS_PRIVATE_ACCESSOR
        }
        SYMBOL_PRIVATE_STATIC_FIELD => {
            return compat::CLASS_PRIVATE_STATIC_FIELD
        }
        SYMBOL_PRIVATE_STATIC_METHOD => {
            return compat::CLASS_PRIVATE_STATIC_METHOD
        }
        SYMBOL_PRIVATE_STATIC_GET | SYMBOL_PRIVATE_STATIC_SET | SYMBOL_PRIVATE_STATIC_GET_SET_PAIR => {
            return compat::CLASS_PRIVATE_STATIC_ACCESSOR
        }
        _ => {
            return 0
        }
    }
}

export function (kind: SymbolKind).is_hoisted() -> boolean {
    return (kind == SYMBOL_HOISTED) or (kind == SYMBOL_HOISTED_FUNCTION)
}

export function (kind: SymbolKind).is_hoisted_or_function() -> boolean {
    return kind.is_hoisted() or (kind == SYMBOL_GENERATOR_OR_ASYNC_FUNCTION)
}

export function (kind: SymbolKind).is_function() -> boolean {
    return (kind == SYMBOL_HOISTED_FUNCTION) or (kind == SYMBOL_GENERATOR_OR_ASYNC_FUNCTION)
}

export function (kind: SymbolKind).is_unbound_or_injected() -> boolean {
    return (kind == SYMBOL_UNBOUND) or (kind == SYMBOL_INJECTED)
}

export let invalid_ref: Ref = Ref { source_index: ~(0 as uint32), inner_index: ~(0 as uint32) }

// Files are parsed in parallel for speed. We want to allow each parser to
// generate symbol IDs that won't conflict with each other. We also want to be
// able to quickly merge symbol tables from all files into one giant symbol
// table.
//
// We can accomplish both goals by giving each symbol ID two parts: a source
// index that is unique to the parser goroutine, and an inner index that
// increments as the parser generates new symbol IDs. Then a symbol map can
// be an array of arrays indexed first by source index, then by inner index.
// The maps can be merged quickly by creating a single outer array containing
// all inner arrays from all parsed files.
export struct Ref {
    export source_index: uint32 `json:"SourceIndex" xml:"SourceIndex,xdefault"`,
    export inner_index: uint32 `json:"InnerIndex" xml:"InnerIndex,xdefault"`,
}

export type ImportItemStatus = uint8

export const IMPORT_ITEM_NONE: ImportItemStatus = 0
// The linker doesn't report import/export mismatch errors
export const IMPORT_ITEM_GENERATED: ImportItemStatus = 1
// The printer will replace this import with "undefined"
export const IMPORT_ITEM_MISSING: ImportItemStatus = 2

export type SymbolFlags = uint16

// Certain symbols must not be renamed or minified. For example, the
// "arguments" variable is declared by the runtime for every function.
// Renaming can also break any identifier used inside a "with" statement.
export const MUST_NOT_BE_RENAMED: SymbolFlags = 1 << 0
// In React's version of JSX, lower-case names are strings while upper-case
// names are identifiers. If we are preserving JSX syntax (i.e. not
// transforming it), then we need to be careful to name the identifiers
// something with a capital letter so further JSX processing doesn't treat
// them as strings instead.
export const MUST_START_WITH_CAPITAL_LETTER_FOR_JSX: SymbolFlags = 1 << 1
// If true, this symbol is the target of a "__name" helper function call.
// This call is special because it deliberately doesn't count as a use
// of the symbol (otherwise keeping names would disable tree shaking)
// so "UseCountEstimate" is not incremented. This flag helps us know to
// avoid optimizing this symbol when "UseCountEstimate" is 1 in this case.
export const DID_KEEP_NAME: SymbolFlags = 1 << 2
// Sometimes we lower private symbols even if they are supported. For example,
// consider the following TypeScript code:
//
//   class Foo {
//     #foo = 123
//     bar = this.#foo
//   }
//
// If "useDefineForClassFields: false" is set in "tsconfig.json", then "bar"
// must use assignment semantics instead of define semantics. We can compile
// that to this code:
//
//   class Foo {
//     constructor() {
//       this.#foo = 123;
//       this.bar = this.#foo;
//     }
//     #foo;
//   }
//
// However, we can't do the same for static fields:
//
//   class Foo {
//     static #foo = 123
//     static bar = this.#foo
//   }
//
// Compiling these static fields to something like this would be invalid:
//
//   class Foo {
//     static #foo;
//   }
//   Foo.#foo = 123;
//   Foo.bar = Foo.#foo;
//
// Thus "#foo" must be lowered even though it's supported. Another case is
// when we're converting top-level class declarations to class expressions
// to avoid the TDZ and the class shadowing symbol is referenced within the
// class body:
//
//   class Foo {
//     static #foo = Foo
//   }
//
// This cannot be converted into something like this:
//
//   var Foo = class {
//     static #foo;
//   };
//   Foo.#foo = Foo;
//
export const PRIVATE_SYMBOL_MUST_BE_LOWERED: SymbolFlags = 1 << 3
// This is used to remove the all but the last function re-declaration if a
// function is re-declared multiple times like this:
//
//   function foo() { console.log(1) }
//   function foo() { console.log(2) }
//
export const REMOVE_OVERWRITTEN_FUNCTION_DECLARATION: SymbolFlags = 1 << 4
// This flag is to avoid warning about this symbol more than once. It only
// applies to the "module" and "exports" unbound symbols.
export const DID_WARN_ABOUT_COMMON_JS_IN_ESM: SymbolFlags = 1 << 5
// If this is present, the symbol could potentially be overwritten. This means
// it's not safe to make assumptions about this symbol from the initializer.
export const COULD_POTENTIALLY_BE_MUTATED: SymbolFlags = 1 << 6
// This flags all symbols that were exported from the module using the ES6
// "export" keyword, either directly on the declaration or using "export {}".
export const WAS_EXPORTED: SymbolFlags = 1 << 7
// This means the symbol is a normal function that has no body statements.
export const IS_EMPTY_FUNCTION: SymbolFlags = 1 << 8
// This means the symbol is a normal function that takes a single argument
// and returns that argument.
export const IS_IDENTITY_FUNCTION: SymbolFlags = 1 << 9

export function (flags: SymbolFlags).has(flag: SymbolFlags) -> boolean {
    return (flags & flag) != 0
}

// Note: the order of values in this struct matters to reduce struct size.
export struct Symbol {
    export namespace_alias: &NamespaceAlias `json:"NamespaceAlias" xml:"NamespaceAlias,xdefault"`,
    export original_name: string `json:"OriginalName" xml:"OriginalName,xdefault"`,
    export link: Ref `json:"Link" xml:"Link,xdefault"`,
    export use_count_estimate: uint32 `json:"UseCountEstimate" xml:"UseCountEstimate,xdefault"`,
    export chunk_index: ast::Index32 `json:"ChunkIndex" xml:"ChunkIndex,xdefault"`,
    export nested_scope_slot: ast::Index32 `json:"NestedScopeSlot" xml:"NestedScopeSlot,xdefault"`,
    export flags: SymbolFlags `json:"Flags" xml:"Flags,xdefault"`,
    export kind: SymbolKind `json:"Kind" xml:"Kind,xdefault"`,
    export import_item_status: ImportItemStatus `json:"ImportItemStatus" xml:"ImportItemStatus,xdefault"`,
}

// You should call "MergeSymbols" instead of calling this directly
export function (mutable new_symbol: &Symbol).merge_contents_with(old_symbol: &Symbol) {
    new_symbol.use_count_estimate += old_symbol.use_count_estimate
    if old_symbol.flags.has(MUST_NOT_BE_RENAMED) {
        new_symbol.original_name = old_symbol.original_name
        new_symbol.flags |= MUST_NOT_BE_RENAMED
    }
    if old_symbol.flags.has(MUST_START_WITH_CAPITAL_LETTER_FOR_JSX) {
        new_symbol.flags |= MUST_START_WITH_CAPITAL_LETTER_FOR_JSX
    }
}

export type SlotNamespace = uint8

export const SLOT_DEFAULT: SlotNamespace = 0
export const SLOT_LABEL: SlotNamespace = 1
export const SLOT_PRIVATE_NAME: SlotNamespace = 2
export const SLOT_MANGLED_PROP: SlotNamespace = 3
export const SLOT_MUST_NOT_BE_RENAMED: SlotNamespace = 4

export function (s: &Symbol).slot_namespace() -> SlotNamespace {
    if (s.kind == SYMBOL_UNBOUND) or s.flags.has(MUST_NOT_BE_RENAMED) {
        return SLOT_MUST_NOT_BE_RENAMED
    }
    if s.kind.is_private() {
        return SLOT_PRIVATE_NAME
    }
    if s.kind == SYMBOL_LABEL {
        return SLOT_LABEL
    }
    if s.kind == SYMBOL_MANGLED_PROP {
        return SLOT_MANGLED_PROP
    }
    return SLOT_DEFAULT
}

export type SlotCounts = [uint32; 4]

export function (a: &SlotCounts).union_max(b: SlotCounts) {
    for i in 0..<(*a).length() {
        let ai = &(*a)[i]
        let bi = b[i]
        if *ai < bi {
            *ai = bi
        }
    }
}

export struct NamespaceAlias {
    export alias: string `json:"Alias" xml:"Alias,xdefault"`,
    export namespace_ref: Ref `json:"NamespaceRef" xml:"NamespaceRef,xdefault"`,
}

export type ScopeKind = uint8

export const SCOPE_BLOCK: ScopeKind = 0
export const SCOPE_WITH: ScopeKind = 1
export const SCOPE_LABEL: ScopeKind = 2
export const SCOPE_CLASS_NAME: ScopeKind = 3
export const SCOPE_CLASS_BODY: ScopeKind = 4
export const SCOPE_CATCH_BINDING: ScopeKind = 5
// The scopes below stop hoisted variables from extending into parent scopes
export const SCOPE_ENTRY: ScopeKind = 6
export const SCOPE_FUNCTION_ARGS: ScopeKind = 7
export const SCOPE_FUNCTION_BODY: ScopeKind = 8
export const SCOPE_CLASS_STATIC_INIT: ScopeKind = 9

export function (kind: ScopeKind).stops_hoisting() -> boolean {
    return kind >= SCOPE_ENTRY
}

export struct ScopeMember {
    export ref: Ref `json:"Ref" xml:"Ref,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

export struct Scope {
    export ts_namespace: &TSNamespaceScope `json:"TSNamespace" xml:"TSNamespace,xdefault"`,
    export parent: &Scope `json:"Parent" xml:"Parent,xdefault"`,
    export children: [&Scope] `json:"Children" xml:"Children,xdefault"`,
    export members: {string: ScopeMember} `json:"Members" xml:"Members,xdefault"`,
    export replaced: [ScopeMember] `json:"Replaced" xml:"Replaced,xdefault"`,
    export generated: [Ref] `json:"Generated" xml:"Generated,xdefault"`,
    export use_strict_loc: logger::Loc `json:"UseStrictLoc" xml:"UseStrictLoc,xdefault"`,
    export label: LocRef `json:"Label" xml:"Label,xdefault"`,
    export label_stmt_is_loop: boolean `json:"LabelStmtIsLoop" xml:"LabelStmtIsLoop,xdefault"`,
    export contains_direct_eval: boolean `json:"ContainsDirectEval" xml:"ContainsDirectEval,xdefault"`,
    export forbid_arguments: boolean `json:"ForbidArguments" xml:"ForbidArguments,xdefault"`,
    export is_after_const_local_prefix: boolean `json:"IsAfterConstLocalPrefix" xml:"IsAfterConstLocalPrefix,xdefault"`,
    export strict_mode: StrictModeKind `json:"StrictMode" xml:"StrictMode,xdefault"`,
    export kind: ScopeKind `json:"Kind" xml:"Kind,xdefault"`,
}

export type StrictModeKind = uint8

export const SLOPPY_MODE: StrictModeKind = 0
export const EXPLICIT_STRICT_MODE: StrictModeKind = 1
export const IMPLICIT_STRICT_MODE_CLASS: StrictModeKind = 2
export const IMPLICIT_STRICT_MODE_ESM: StrictModeKind = 3
export const IMPLICIT_STRICT_MODE_TS_ALWAYS_STRICT: StrictModeKind = 4
export const IMPLICIT_STRICT_MODE_JSX_AUTOMATIC_RUNTIME: StrictModeKind = 5

export function (mutable s: &Scope).recursive_set_strict_mode(kind: StrictModeKind) {
    if s.strict_mode == SLOPPY_MODE {
        s.strict_mode = kind
        for child in s.children {
            child.recursive_set_strict_mode(kind)
        }
    }
}

// This is for TypeScript "enum" and "namespace" blocks. Each block can
// potentially be instantiated multiple times. The exported members of each
// block are merged into a single namespace while the non-exported code is
// still scoped to just within that block:
//
//	let x = 1;
//	namespace Foo {
//	  let x = 2;
//	  export let y = 3;
//	}
//	namespace Foo {
//	  console.log(x); // 1
//	  console.log(y); // 3
//	}
//
// Doing this also works inside an enum:
//
//	enum Foo {
//	  A = 3,
//	  B = A + 1,
//	}
//	enum Foo {
//	  C = A + 2,
//	}
//	console.log(Foo.B) // 4
//	console.log(Foo.C) // 5
//
// This is a form of identifier lookup that works differently than the
// hierarchical scope-based identifier lookup in JavaScript. Lookup now needs
// to search sibling scopes in addition to parent scopes. This is accomplished
// by sharing the map of exported members between all matching sibling scopes.
export struct TSNamespaceScope {
    export exported_members: TSNamespaceMembers `json:"ExportedMembers" xml:"ExportedMembers,xdefault"`,
    export lazily_generated_propery_accesses: {string: Ref} `json:"LazilyGeneratedProperyAccesses" xml:"LazilyGeneratedProperyAccesses,xdefault"`,
    export arg_ref: Ref `json:"ArgRef" xml:"ArgRef,xdefault"`,
    export is_enum_scope: boolean `json:"IsEnumScope" xml:"IsEnumScope,xdefault"`,
}

export type TSNamespaceMembers = {string: TSNamespaceMember}

export struct TSNamespaceMember {
    export data: TSNamespaceMemberData `json:"Data" xml:"Data,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
    export is_enum_value: boolean `json:"IsEnumValue" xml:"IsEnumValue,xdefault"`,
}

export interface TSNamespaceMemberData {
    private function is_ts_namespace_member()
}

function (self_recv: TSNamespaceMemberProperty).is_ts_namespace_member() {
}

function (self_recv: TSNamespaceMemberNamespace).is_ts_namespace_member() {
}

function (self_recv: TSNamespaceMemberEnumNumber).is_ts_namespace_member() {
}

function (self_recv: TSNamespaceMemberEnumString).is_ts_namespace_member() {
}

// "namespace ns { export let it }"
export struct TSNamespaceMemberProperty {
}

// "namespace ns { export namespace it {} }"
export struct TSNamespaceMemberNamespace {
    export exported_members: TSNamespaceMembers `json:"ExportedMembers" xml:"ExportedMembers,xdefault"`,
}

// "enum ns { it }"
export struct TSNamespaceMemberEnumNumber {
    export value: float `json:"Value" xml:"Value,xdefault"`,
}

// "enum ns { it = 'it' }"
export struct TSNamespaceMemberEnumString {
    export value: [uint16] `json:"Value" xml:"Value,xdefault"`,
}

export struct SymbolMap {
    export symbols_for_source: [[Symbol]] `json:"SymbolsForSource" xml:"SymbolsForSource,xdefault"`,
}

export function new_symbol_map(source_count: integer) -> SymbolMap {
    return SymbolMap { symbols_for_source: ([[Symbol]])::with_length(source_count) }
}

export function (sm: SymbolMap).get(ref: Ref) -> &Symbol {
    return &sm.symbols_for_source[ref.source_index][ref.inner_index]
}

export type ExportsKind = uint8

// This file doesn't have any kind of export, so it's impossible to say what
// kind of file this is. An empty file is in this category, for example.
export const EXPORTS_NONE: ExportsKind = 0
// The exports are stored on "module" and/or "exports". Calling "require()"
// on this module returns "module.exports". All imports to this module are
// allowed but may return undefined.
export const EXPORTS_COMMON_JS: ExportsKind = 1
// All export names are known explicitly. Calling "require()" on this module
// generates an exports object (stored in "exports") with getters for the
// export names. Named imports to this module are only allowed if they are
// in the set of export names.
export const EXPORTS_ESM: ExportsKind = 2
// Some export names are known explicitly, but others fall back to a dynamic
// run-time object. This is necessary when using the "export * from" syntax
// with either a CommonJS module or an external module (i.e. a module whose
// export names are not known at compile-time).
//
// Calling "require()" on this module generates an exports object (stored in
// "exports") with getters for the export names. All named imports to this
// module are allowed. Direct named imports reference the corresponding export
// directly. Other imports go through property accesses on "exports".
export const EXPORTS_ESM_WITH_DYNAMIC_FALLBACK: ExportsKind = 3

export function (kind: ExportsKind).is_dynamic() -> boolean {
    return (kind == EXPORTS_COMMON_JS) or (kind == EXPORTS_ESM_WITH_DYNAMIC_FALLBACK)
}

export type ModuleType = uint8

export const MODULE_UNKNOWN: ModuleType = 0
// ".cjs" or ".cts" or "type: commonjs" in package.json
export const MODULE_COMMON_JS_CJS: ModuleType = 1
export const MODULE_COMMON_JS_CTS: ModuleType = 2
export const MODULE_COMMON_JS_PACKAGE_JSON: ModuleType = 3
// ".mjs" or ".mts" or "type: module" in package.json
export const MODULE_ESM_MJS: ModuleType = 4
export const MODULE_ESM_MTS: ModuleType = 5
export const MODULE_ESM_PACKAGE_JSON: ModuleType = 6

export function (mt: ModuleType).is_common_js() -> boolean {
    return (mt >= MODULE_COMMON_JS_CJS) and (mt <= MODULE_COMMON_JS_PACKAGE_JSON)
}

export function (mt: ModuleType).is_esm() -> boolean {
    return (mt >= MODULE_ESM_MJS) and (mt <= MODULE_ESM_PACKAGE_JSON)
}

export struct ModuleTypeData {
    export source: &logger::Source `json:"Source" xml:"Source,xdefault"`,
    export range: logger::Range `json:"Range" xml:"Range,xdefault"`,
    export type: ModuleType `json:"Type" xml:"Type,xdefault"`,
}

// This is the index to the automatically-generated part containing code that
// calls "__export(exports, { ... getters ... })". This is used to generate
// getters on an exports object for ES6 export statements, and is both for
// ES6 star imports and CommonJS-style modules. All files have one of these,
// although it may contain no statements if there is nothing to export.
export const NS_EXPORT_PART_INDEX = (0 as uint32)

export struct AST {
    export module_type_data: ModuleTypeData `json:"ModuleTypeData" xml:"ModuleTypeData,xdefault"`,
    export parts: [Part] `json:"Parts" xml:"Parts,xdefault"`,
    export symbols: [Symbol] `json:"Symbols" xml:"Symbols,xdefault"`,
    export expr_comments: {logger::Loc: [string]} `json:"ExprComments" xml:"ExprComments,xdefault"`,
    export module_scope: &Scope `json:"ModuleScope" xml:"ModuleScope,xdefault"`,
    export char_freq: &CharFreq `json:"CharFreq" xml:"CharFreq,xdefault"`,
    export manifest_for_yarn_pn_p: Expr `json:"ManifestForYarnPnP" xml:"ManifestForYarnPnP,xdefault"`,
    export hashbang: string `json:"Hashbang" xml:"Hashbang,xdefault"`,
    export directives: [string] `json:"Directives" xml:"Directives,xdefault"`,
    export url_for_css: string `json:"URLForCSS" xml:"URLForCSS,xdefault"`,
    export top_level_symbol_to_parts_from_parser: {Ref: [uint32]} `json:"TopLevelSymbolToPartsFromParser" xml:"TopLevelSymbolToPartsFromParser,xdefault"`,
    export ts_enums: {Ref: {string: TSEnumValue}} `json:"TSEnums" xml:"TSEnums,xdefault"`,
    export const_values: {Ref: ConstValue} `json:"ConstValues" xml:"ConstValues,xdefault"`,
    export mangled_props: {string: Ref} `json:"MangledProps" xml:"MangledProps,xdefault"`,
    export reserved_props: {string: boolean} `json:"ReservedProps" xml:"ReservedProps,xdefault"`,
    export import_records: [ast::ImportRecord] `json:"ImportRecords" xml:"ImportRecords,xdefault"`,
    export named_imports: {Ref: NamedImport} `json:"NamedImports" xml:"NamedImports,xdefault"`,
    export named_exports: {string: NamedExport} `json:"NamedExports" xml:"NamedExports,xdefault"`,
    export export_star_import_records: [uint32] `json:"ExportStarImportRecords" xml:"ExportStarImportRecords,xdefault"`,
    export source_map_comment: logger::Span `json:"SourceMapComment" xml:"SourceMapComment,xdefault"`,
    export export_keyword: logger::Range `json:"ExportKeyword" xml:"ExportKeyword,xdefault"`,
    export top_level_await_keyword: logger::Range `json:"TopLevelAwaitKeyword" xml:"TopLevelAwaitKeyword,xdefault"`,
    export live_top_level_await_keyword: logger::Range `json:"LiveTopLevelAwaitKeyword" xml:"LiveTopLevelAwaitKeyword,xdefault"`,
    export exports_ref: Ref `json:"ExportsRef" xml:"ExportsRef,xdefault"`,
    export module_ref: Ref `json:"ModuleRef" xml:"ModuleRef,xdefault"`,
    export wrapper_ref: Ref `json:"WrapperRef" xml:"WrapperRef,xdefault"`,
    export approximate_line_count: int32 `json:"ApproximateLineCount" xml:"ApproximateLineCount,xdefault"`,
    export nested_scope_slot_counts: SlotCounts `json:"NestedScopeSlotCounts" xml:"NestedScopeSlotCounts,xdefault"`,
    export has_lazy_export: boolean `json:"HasLazyExport" xml:"HasLazyExport,xdefault"`,
    export uses_exports_ref: boolean `json:"UsesExportsRef" xml:"UsesExportsRef,xdefault"`,
    export uses_module_ref: boolean `json:"UsesModuleRef" xml:"UsesModuleRef,xdefault"`,
    export exports_kind: ExportsKind `json:"ExportsKind" xml:"ExportsKind,xdefault"`,
}

export struct TSEnumValue {
    export string: [uint16] `json:"String" xml:"String,xdefault"`,
    export number: float `json:"Number" xml:"Number,xdefault"`,
}

export type ConstValueKind = uint8

export const CONST_VALUE_NONE: ConstValueKind = 0
export const CONST_VALUE_NULL: ConstValueKind = 1
export const CONST_VALUE_UNDEFINED: ConstValueKind = 2
export const CONST_VALUE_TRUE: ConstValueKind = 3
export const CONST_VALUE_FALSE: ConstValueKind = 4
export const CONST_VALUE_NUMBER: ConstValueKind = 5

export struct ConstValue {
    export number: float `json:"Number" xml:"Number,xdefault"`,
    export kind: ConstValueKind `json:"Kind" xml:"Kind,xdefault"`,
}

export function expr_to_const_value(expr: Expr) -> ConstValue {
    when expr.data is {
        &ENull => {
            return ConstValue { kind: CONST_VALUE_NULL }
        }
        &EUndefined => {
            return ConstValue { kind: CONST_VALUE_UNDEFINED }
        }
        &EBoolean as v => {
            if v.value {
                return ConstValue { kind: CONST_VALUE_TRUE }
            } else {
                return ConstValue { kind: CONST_VALUE_FALSE }
            }
        }
        &ENumber as v => {
            {
                let as_int = (v.value as int64)
                if (v.value == (as_int as float)) or (strconv::format_float(v.value, 'g', -1, 64).length() <= 8) {
                    return ConstValue { kind: CONST_VALUE_NUMBER, number: v.value }
                }
            }
        }
        &EString => {
        }
        &EBigInt => {
        }
    }
    return ConstValue {}
}

export function const_value_to_expr(loc: logger::Loc, value: ConstValue) -> Expr {
    when value.kind is {
        CONST_VALUE_NULL => {
            return Expr { loc: loc, data: e_null_shared }
        }
        CONST_VALUE_UNDEFINED => {
            return Expr { loc: loc, data: e_undefined_shared }
        }
        CONST_VALUE_TRUE => {
            return Expr { loc: loc, data: &EBoolean { value: true } }
        }
        CONST_VALUE_FALSE => {
            return Expr { loc: loc, data: &EBoolean { value: false } }
        }
        CONST_VALUE_NUMBER => {
            return Expr { loc: loc, data: &ENumber { value: value.number } }
        }
    }
    panic("Internal error: invalid constant value")
}

// This is a histogram of character frequencies for minification
export type CharFreq = [int32; 64]

export function (freq: &CharFreq).scan(text: string, delta: int32) {
    if delta == 0 {
        return
    }
    {
        let (mutable i, n) = (0, text.length())
        while i < n {
            let c = text[i]
            when {
                ((c >= 'a') and (c <= 'z')) => {
                    (*freq)[c - 'a'] += delta
                }
                ((c >= 'A') and (c <= 'Z')) => {
                    (*freq)[c - ('A' - 26)] += delta
                }
                ((c >= '0') and (c <= '9')) => {
                    (*freq)[c + (52 - '0')] += delta
                }
                (c == '_') => {
                    (*freq)[62] += delta
                }
                (c == '$') => {
                    (*freq)[63] += delta
                }
            }
            i += 1
        }
    }
}

export function (freq: &CharFreq).include(other: &CharFreq) {
    {
        let mutable i = 0
        while i < 64 {
            (*freq)[i] += (*other)[i]
            i += 1
        }
    }
}

export struct NameMinifier {
    head: string,
    tail: string,
}

export let default_name_minifier = NameMinifier { head: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_$", tail: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$" }

struct CharAndCount {
    char: string,
    count: int32,
    index: byte,
}

// This type is just so we can use Go's native sort function
type CharAndCountArray = [CharAndCount]

export function (a: CharAndCountArray).len() -> integer {
    return a.length()
}

export function (mutable a: CharAndCountArray).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: CharAndCountArray).less(i: integer, j: integer) -> boolean {
    let ai = a[i]
    let aj = a[j]
    return (ai.count > aj.count) or ((ai.count == aj.count) and (ai.index < aj.index))
}

export function (freq: &CharFreq).compile() -> NameMinifier {
    let mutable array = make(CharAndCountArray, 64)
    {
        let mutable i = 0
        while i < default_name_minifier.tail.length() {
            array[i] = CharAndCount { char: default_name_minifier.tail[i..<i + 1], index: (i as byte), count: freq[i] }
            i += 1
        }
    }
    sort::sort(array)
    let mutable minifier = NameMinifier {}
    for item in array {
        if (item.char < "0") or (item.char > "9") {
            minifier.head += item.char
        }
        minifier.tail += item.char
    }
    return minifier
}

export function (minifier: &NameMinifier).number_to_minified_name(mutable i: integer) -> string {
    let j = i % 54
    let mutable name = minifier.head[j..<j + 1]
    i = i / 54
    while i > 0 {
        i -= 1
        let j_1 = i % 64
        name += minifier.tail[j_1..<j_1 + 1]
        i = i / 64
    }
    return name
}

export struct NamedImport {
    export alias: string `json:"Alias" xml:"Alias,xdefault"`,
    export local_parts_with_uses: [uint32] `json:"LocalPartsWithUses" xml:"LocalPartsWithUses,xdefault"`,
    export alias_loc: logger::Loc `json:"AliasLoc" xml:"AliasLoc,xdefault"`,
    export namespace_ref: Ref `json:"NamespaceRef" xml:"NamespaceRef,xdefault"`,
    export import_record_index: uint32 `json:"ImportRecordIndex" xml:"ImportRecordIndex,xdefault"`,
    export alias_is_star: boolean `json:"AliasIsStar" xml:"AliasIsStar,xdefault"`,
    export is_exported: boolean `json:"IsExported" xml:"IsExported,xdefault"`,
}

export struct NamedExport {
    export ref: Ref `json:"Ref" xml:"Ref,xdefault"`,
    export alias_loc: logger::Loc `json:"AliasLoc" xml:"AliasLoc,xdefault"`,
}

// Each file is made up of multiple parts, and each part consists of one or
// more top-level statements. Parts are used for tree shaking and code
// splitting analysis. Individual parts of a file can be discarded by tree
// shaking and can be assigned to separate chunks (i.e. output files) by code
// splitting.
export struct Part {
    export stmts: [Stmt] `json:"Stmts" xml:"Stmts,xdefault"`,
    export scopes: [&Scope] `json:"Scopes" xml:"Scopes,xdefault"`,
    export import_record_indices: [uint32] `json:"ImportRecordIndices" xml:"ImportRecordIndices,xdefault"`,
    export declared_symbols: [DeclaredSymbol] `json:"DeclaredSymbols" xml:"DeclaredSymbols,xdefault"`,
    export symbol_uses: {Ref: SymbolUse} `json:"SymbolUses" xml:"SymbolUses,xdefault"`,
    export symbol_call_uses: {Ref: SymbolCallUse} `json:"SymbolCallUses" xml:"SymbolCallUses,xdefault"`,
    export import_symbol_property_uses: {Ref: {string: SymbolUse}} `json:"ImportSymbolPropertyUses" xml:"ImportSymbolPropertyUses,xdefault"`,
    export dependencies: [Dependency] `json:"Dependencies" xml:"Dependencies,xdefault"`,
    export can_be_removed_if_unused: boolean `json:"CanBeRemovedIfUnused" xml:"CanBeRemovedIfUnused,xdefault"`,
    export force_tree_shaking: boolean `json:"ForceTreeShaking" xml:"ForceTreeShaking,xdefault"`,
    export is_live: boolean `json:"IsLive" xml:"IsLive,xdefault"`,
}

export struct Dependency {
    export source_index: uint32 `json:"SourceIndex" xml:"SourceIndex,xdefault"`,
    export part_index: uint32 `json:"PartIndex" xml:"PartIndex,xdefault"`,
}

export struct DeclaredSymbol {
    export ref: Ref `json:"Ref" xml:"Ref,xdefault"`,
    export is_top_level: boolean `json:"IsTopLevel" xml:"IsTopLevel,xdefault"`,
}

export struct SymbolUse {
    export count_estimate: uint32 `json:"CountEstimate" xml:"CountEstimate,xdefault"`,
}

export struct SymbolCallUse {
    export call_count_estimate: uint32 `json:"CallCountEstimate" xml:"CallCountEstimate,xdefault"`,
    export single_arg_non_spread_call_count_estimate: uint32 `json:"SingleArgNonSpreadCallCountEstimate" xml:"SingleArgNonSpreadCallCountEstimate,xdefault"`,
}

// Returns the canonical ref that represents the ref for the provided symbol.
// This may not be the provided ref if the symbol has been merged with another
// symbol.
export function follow_symbols(symbols: SymbolMap, ref: Ref) -> Ref {
    let mutable symbol = symbols.get(ref)
    if symbol.link == invalid_ref {
        return ref
    }
    let link = follow_symbols(symbols, symbol.link)
    if symbol.link != link {
        symbol.link = link
    }
    return link
}

// Use this before calling "FollowSymbols" from separate threads to avoid
// concurrent map update hazards. In Go, mutating a map is not threadsafe
// but reading from a map is. Calling "FollowAllSymbols" first ensures that
// all mutation is done up front.
export function follow_all_symbols(symbols: SymbolMap) {
    for (source_index, inner) in symbols.symbols_for_source {
        for symbol_index in 0..<inner.length() {
            follow_symbols(symbols, Ref { source_index: (source_index as uint32), inner_index: (symbol_index as uint32) })
        }
    }
}

// Makes "old" point to "new" by joining the linked lists for the two symbols
// together. That way "FollowSymbols" on both "old" and "new" will result in
// the same ref.
export function merge_symbols(symbols: SymbolMap, old: Ref, new_1: Ref) -> Ref {
    if old == new_1 {
        return new_1
    }
    let mutable old_symbol = symbols.get(old)
    if old_symbol.link != invalid_ref {
        old_symbol.link = merge_symbols(symbols, old_symbol.link, new_1)
        return old_symbol.link
    }
    let mutable new_symbol = symbols.get(new_1)
    if new_symbol.link != invalid_ref {
        new_symbol.link = merge_symbols(symbols, old, new_symbol.link)
        return new_symbol.link
    }
    old_symbol.link = new_1
    new_symbol.merge_contents_with(old_symbol)
    return new_1
}

// For readability, the names of certain automatically-generated symbols are
// derived from the file name. For example, instead of the CommonJS wrapper for
// a file being called something like "require273" it can be called something
// like "require_react" instead. This function generates the part of these
// identifiers that's specific to the file path. It can take both an absolute
// path (OS-specific) and a path in the source code (OS-independent).
//
// Note that these generated names do not at all relate to the correctness of
// the code as far as avoiding symbol name collisions. These names still go
// through the renaming logic that all other symbols go through to avoid name
// collisions.
export function generate_non_unique_name_from_path(path: string) -> string {
    let (dir, mutable base, _) = logger::platform_independent_path_dir_base_ext(path)
    if base == "index" {
        let (_, dir_base, _) = logger::platform_independent_path_dir_base_ext(dir)
        if dir_base != "" {
            base = dir_base
        }
    }
    return ensure_valid_identifier(base)
}

export function ensure_valid_identifier(base: string) -> string {
    let mutable bytes = ([byte])::with_length(0)
    let mutable needs_gap = false
    for c in base {
        if ((c >= 'a') and (c <= 'z')) or ((c >= 'A') and (c <= 'Z')) or ((bytes.length() > 0) and (c >= '0') and (c <= '9')) {
            if needs_gap {
                bytes = bytes.appending('_')
                needs_gap = false
            }
            bytes = bytes.appending((c as byte))
        } else if bytes.length() > 0 {
            needs_gap = true
        }
    }
    if bytes.length() == 0 {
        return "_"
    }
    return (bytes as string)
}
