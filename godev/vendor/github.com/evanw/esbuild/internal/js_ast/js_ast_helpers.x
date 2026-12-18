module js_ast

import math
import strconv
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/logger"

// If this returns true, then calling this expression captures the target of
// the property access as "this" when calling the function in the property.
export function is_property_access(expr: Expr) -> boolean {
    when expr.data is {
        &EDot | &EIndex => {
            return true
        }
    }
    return false
}

export function is_optional_chain(value: Expr) -> boolean {
    when value.data is {
        &EDot as e => {
            return e.optional_chain != OPTIONAL_CHAIN_NONE
        }
        &EIndex as e => {
            return e.optional_chain != OPTIONAL_CHAIN_NONE
        }
        &ECall as e => {
            return e.optional_chain != OPTIONAL_CHAIN_NONE
        }
    }
    return false
}

export function assign(a: Expr, b: Expr) -> Expr {
    return Expr { loc: a.loc, data: &EBinary { op: BIN_OP_ASSIGN, left: a, right: b } }
}

export function assign_stmt(a: Expr, b: Expr) -> Stmt {
    return Stmt { loc: a.loc, data: &SExpr { value: assign(a, b) } }
}

// Wraps the provided expression in the "!" prefix operator. The expression
// will potentially be simplified to avoid generating unnecessary extra "!"
// operators. For example, calling this with "!!x" will return "!x" instead
// of returning "!!!x".
export function not_(expr: Expr) -> Expr {
    {
        let (result, ok) = maybe_simplify_not(expr)
        if ok {
            return result
        }
    }
    return Expr { loc: expr.loc, data: &EUnary { op: UN_OP_NOT, value: expr } }
}

// The given "expr" argument should be the operand of a "!" prefix operator
// (i.e. the "x" in "!x"). This returns a simplified expression for the
// whole operator (i.e. the "!x") if it can be simplified, or false if not.
// It's separate from "Not()" above to avoid allocation on failure in case
// that is undesired.
//
// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
export function maybe_simplify_not(expr: Expr) -> (Expr, boolean) {
    when expr.data is {
        &EInlinedEnum as e => {
            {
                let (value, ok) = maybe_simplify_not(e.value)
                if ok {
                    return (value, true)
                }
            }
        }
        &ENull | &EUndefined => {
            return (Expr { loc: expr.loc, data: &EBoolean { value: true } }, true)
        }
        &EBoolean as e => {
            return (Expr { loc: expr.loc, data: &EBoolean { value: not e.value } }, true)
        }
        &ENumber as e => {
            return (Expr { loc: expr.loc, data: &EBoolean { value: (e.value == 0) or math::is_nan(e.value) } }, true)
        }
        &EBigInt as e => {
            return (Expr { loc: expr.loc, data: &EBoolean { value: e.value == "0" } }, true)
        }
        &EString as e => {
            return (Expr { loc: expr.loc, data: &EBoolean { value: e.value.length() == 0 } }, true)
        }
        &EFunction | &EArrow | &ERegExp => {
            return (Expr { loc: expr.loc, data: &EBoolean { value: false } }, true)
        }
        &EUnary as e => {
            if (e.op == UN_OP_NOT) and (known_primitive_type(e.value.data) == PRIMITIVE_BOOLEAN) {
                return (e.value, true)
            }
        }
        &EBinary as e => {
            when e.op is {
                BIN_OP_LOOSE_EQ => {
                    return (Expr { loc: expr.loc, data: &EBinary { op: BIN_OP_LOOSE_NE, left: e.left, right: e.right } }, true)
                }
                BIN_OP_LOOSE_NE => {
                    return (Expr { loc: expr.loc, data: &EBinary { op: BIN_OP_LOOSE_EQ, left: e.left, right: e.right } }, true)
                }
                BIN_OP_STRICT_EQ => {
                    return (Expr { loc: expr.loc, data: &EBinary { op: BIN_OP_STRICT_NE, left: e.left, right: e.right } }, true)
                }
                BIN_OP_STRICT_NE => {
                    return (Expr { loc: expr.loc, data: &EBinary { op: BIN_OP_STRICT_EQ, left: e.left, right: e.right } }, true)
                }
                BIN_OP_COMMA => {
                    return (Expr { loc: expr.loc, data: &EBinary { op: BIN_OP_COMMA, left: e.left, right: not_(e.right) } }, true)
                }
            }
        }
    }
    return (Expr {}, false)
}

// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
export function maybe_simplify_equality_comparison(loc: logger::Loc, e: &EBinary, unsupported_features: compat::JSFeature) -> (Expr, boolean) {
    let (mutable value, mutable primitive) = (e.left, e.right)
    if is_primitive_literal(value.data) {
        (value, primitive) = (primitive, value)
    }
    {
        let (boolean_1, ok) = try_as<&EBoolean>(primitive.data)
        if ok and (known_primitive_type(value.data) == PRIMITIVE_BOOLEAN) {
            if boolean_1.value == ((e.op == BIN_OP_LOOSE_NE) or (e.op == BIN_OP_STRICT_NE)) {
                return (not_(value), true)
            } else {
                return (value, true)
            }
        }
    }
    if not unsupported_features.has(compat::TYPEOF_EXOTIC_OBJECT_IS_OBJECT) {
        {
            let (typeof, ok_1) = try_as<&EUnary>(value.data)
            if ok_1 and (typeof.op == UN_OP_TYPEOF) {
                {
                    let (str, ok_2) = try_as<&EString>(primitive.data)
                    if ok_2 and helpers::utf16_equals_string(str.value, "undefined") {
                        let flip = value == e.right
                        let mutable op = BIN_OP_LT
                        if ((e.op == BIN_OP_LOOSE_EQ) or (e.op == BIN_OP_STRICT_EQ)) != flip {
                            op = BIN_OP_GT
                        }
                        primitive.data = &EString { value: ([uint16]) { 'u' } }
                        if flip {
                            (value, primitive) = (primitive, value)
                        }
                        return (Expr { loc: loc, data: &EBinary { op: op, left: value, right: primitive } }, true)
                    }
                }
            }
        }
    }
    return (Expr {}, false)
}

export function is_primitive_literal(data: E) -> boolean {
    when data is {
        &EInlinedEnum as e => {
            return is_primitive_literal(e.value.data)
        }
        &ENull | &EUndefined | &EString | &EBoolean | &ENumber | &EBigInt => {
            return true
        }
    }
    return false
}

export type PrimitiveType = uint8

export const PRIMITIVE_UNKNOWN: PrimitiveType = 0
export const PRIMITIVE_MIXED: PrimitiveType = 1
export const PRIMITIVE_NULL: PrimitiveType = 2
export const PRIMITIVE_UNDEFINED: PrimitiveType = 3
export const PRIMITIVE_BOOLEAN: PrimitiveType = 4
export const PRIMITIVE_NUMBER: PrimitiveType = 5
export const PRIMITIVE_STRING: PrimitiveType = 6
export const PRIMITIVE_BIG_INT: PrimitiveType = 7

// This can be used when the returned type is either one or the other
export function merged_known_primitive_types(a: Expr, b: Expr) -> PrimitiveType {
    let x = known_primitive_type(a.data)
    if x == PRIMITIVE_UNKNOWN {
        return PRIMITIVE_UNKNOWN
    }
    let y = known_primitive_type(b.data)
    if y == PRIMITIVE_UNKNOWN {
        return PRIMITIVE_UNKNOWN
    }
    if x == y {
        return x
    }
    return PRIMITIVE_MIXED
}

// Note: This function does not say whether the expression is side-effect free
// or not. For example, the expression "++x" always returns a primitive.
export function known_primitive_type(expr: E) -> PrimitiveType {
    when expr is {
        &EInlinedEnum as e => {
            return known_primitive_type(e.value.data)
        }
        &ENull => {
            return PRIMITIVE_NULL
        }
        &EUndefined => {
            return PRIMITIVE_UNDEFINED
        }
        &EBoolean => {
            return PRIMITIVE_BOOLEAN
        }
        &ENumber => {
            return PRIMITIVE_NUMBER
        }
        &EString => {
            return PRIMITIVE_STRING
        }
        &EBigInt => {
            return PRIMITIVE_BIG_INT
        }
        &ETemplate as e => {
            if e.tag_or_nil.data == nil {
                return PRIMITIVE_STRING
            }
        }
        &EIf as e => {
            return merged_known_primitive_types(e.yes, e.no)
        }
        &EUnary as e => {
            when e.op is {
                UN_OP_VOID => {
                    return PRIMITIVE_UNDEFINED
                }
                UN_OP_TYPEOF => {
                    return PRIMITIVE_STRING
                }
                UN_OP_NOT | UN_OP_DELETE => {
                    return PRIMITIVE_BOOLEAN
                }
                UN_OP_POS => {
                    return PRIMITIVE_NUMBER
                }
                UN_OP_NEG | UN_OP_CPL => {
                    let value = known_primitive_type(e.value.data)
                    if value == PRIMITIVE_BIG_INT {
                        return PRIMITIVE_BIG_INT
                    }
                    if (value != PRIMITIVE_UNKNOWN) and (value != PRIMITIVE_MIXED) {
                        return PRIMITIVE_NUMBER
                    }
                    return PRIMITIVE_MIXED
                }
                UN_OP_PRE_DEC | UN_OP_PRE_INC | UN_OP_POST_DEC | UN_OP_POST_INC => {
                    return PRIMITIVE_MIXED
                }
            }
        }
        &EBinary as e => {
            when e.op is {
                BIN_OP_STRICT_EQ | BIN_OP_STRICT_NE | BIN_OP_LOOSE_EQ | BIN_OP_LOOSE_NE | BIN_OP_LT | BIN_OP_GT | BIN_OP_LE | BIN_OP_GE | BIN_OP_INSTANCEOF | BIN_OP_IN => {
                    return PRIMITIVE_BOOLEAN
                }
                BIN_OP_LOGICAL_OR | BIN_OP_LOGICAL_AND => {
                    return merged_known_primitive_types(e.left, e.right)
                }
                BIN_OP_NULLISH_COALESCING => {
                    let left = known_primitive_type(e.left.data)
                    let right = known_primitive_type(e.right.data)
                    if (left == PRIMITIVE_NULL) or (left == PRIMITIVE_UNDEFINED) {
                        return right
                    }
                    if left != PRIMITIVE_UNKNOWN {
                        if left != PRIMITIVE_MIXED {
                            return left
                        }
                        if right != PRIMITIVE_UNKNOWN {
                            return PRIMITIVE_MIXED
                        }
                    }
                }
                BIN_OP_ADD => {
                    let left_1 = known_primitive_type(e.left.data)
                    let right_1 = known_primitive_type(e.right.data)
                    if (left_1 == PRIMITIVE_STRING) or (right_1 == PRIMITIVE_STRING) {
                        return PRIMITIVE_STRING
                    }
                    if (left_1 == PRIMITIVE_BIG_INT) and (right_1 == PRIMITIVE_BIG_INT) {
                        return PRIMITIVE_BIG_INT
                    }
                    if (left_1 != PRIMITIVE_UNKNOWN) and (left_1 != PRIMITIVE_MIXED) and (left_1 != PRIMITIVE_BIG_INT) and (right_1 != PRIMITIVE_UNKNOWN) and (right_1 != PRIMITIVE_MIXED) and (right_1 != PRIMITIVE_BIG_INT) {
                        return PRIMITIVE_NUMBER
                    }
                    return PRIMITIVE_MIXED
                }
                BIN_OP_ADD_ASSIGN => {
                    let right_2 = known_primitive_type(e.right.data)
                    if right_2 == PRIMITIVE_STRING {
                        return PRIMITIVE_STRING
                    }
                    return PRIMITIVE_MIXED
                }
                BIN_OP_SUB | BIN_OP_SUB_ASSIGN | BIN_OP_MUL | BIN_OP_MUL_ASSIGN | BIN_OP_DIV | BIN_OP_DIV_ASSIGN | BIN_OP_REM | BIN_OP_REM_ASSIGN | BIN_OP_POW | BIN_OP_POW_ASSIGN | BIN_OP_BITWISE_AND | BIN_OP_BITWISE_AND_ASSIGN | BIN_OP_BITWISE_OR | BIN_OP_BITWISE_OR_ASSIGN | BIN_OP_BITWISE_XOR | BIN_OP_BITWISE_XOR_ASSIGN | BIN_OP_SHL | BIN_OP_SHL_ASSIGN | BIN_OP_SHR | BIN_OP_SHR_ASSIGN | BIN_OP_U_SHR | BIN_OP_U_SHR_ASSIGN => {
                    return PRIMITIVE_MIXED
                }
                BIN_OP_ASSIGN | BIN_OP_COMMA => {
                    return known_primitive_type(e.right.data)
                }
            }
        }
    }
    return PRIMITIVE_UNKNOWN
}

export function can_change_strict_to_loose(a: Expr, b: Expr) -> boolean {
    let x = known_primitive_type(a.data)
    let y = known_primitive_type(b.data)
    return (x == y) and (x != PRIMITIVE_UNKNOWN) and (x != PRIMITIVE_MIXED)
}

// Returns true if the result of the "typeof" operator on this expression is
// statically determined and this expression has no side effects (i.e. can be
// removed without consequence).
export function typeof_without_side_effects(data: E) -> (string, boolean) {
    when data is {
        &EInlinedEnum as e => {
            return typeof_without_side_effects(e.value.data)
        }
        &ENull => {
            return ("object", true)
        }
        &EUndefined => {
            return ("undefined", true)
        }
        &EBoolean => {
            return ("boolean", true)
        }
        &ENumber => {
            return ("number", true)
        }
        &EBigInt => {
            return ("bigint", true)
        }
        &EString => {
            return ("string", true)
        }
        &EFunction | &EArrow => {
            return ("function", true)
        }
    }
    return ("", false)
}

// The goal of this function is to "rotate" the AST if it's possible to use the
// left-associative property of the operator to avoid unnecessary parentheses.
//
// When using this, make absolutely sure that the operator is actually
// associative. For example, the "+" operator is not associative for
// floating-point numbers.
//
// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
export function join_with_left_associative_op(op: OpCode, mutable a: Expr, mutable b: Expr) -> Expr {
    {
        let (comma, ok) = try_as<&EBinary>(a.data)
        if ok and (comma.op == BIN_OP_COMMA) {
            let mutable clone = *comma
            clone.right = join_with_left_associative_op(op, clone.right, b)
            return Expr { loc: a.loc, data: &clone }
        }
    }
    loop {
        {
            let (binary, ok_1) = try_as<&EBinary>(b.data)
            if ok_1 and (binary.op == op) {
                a = join_with_left_associative_op(op, a, binary.left)
                b = binary.right
            } else {
                break
            }
        }
    }
    return Expr { loc: a.loc, data: &EBinary { op: op, left: a, right: b } }
}

export function join_with_comma(a: Expr, b: Expr) -> Expr {
    if a.data == nil {
        return b
    }
    if b.data == nil {
        return a
    }
    return Expr { loc: a.loc, data: &EBinary { op: BIN_OP_COMMA, left: a, right: b } }
}

export function join_all_with_comma(all: [Expr]) -> Expr {
    let mutable result: Expr = Expr {}
    _ = result
    for value in all {
        result = join_with_comma(result, value)
    }
    return result
}

export function convert_binding_to_expr(binding: Binding, wrap_identifier: (logger::Loc, Ref) -> Expr) -> Expr {
    let loc = binding.loc
    when binding.data is {
        &BMissing => {
            return Expr { loc: loc, data: &EMissing {} }
        }
        &BIdentifier as b => {
            if wrap_identifier != nil {
                return wrap_identifier(loc, b.ref)
            }
            return Expr { loc: loc, data: &EIdentifier { ref: b.ref } }
        }
        &BArray as b => {
            let mutable exprs = ([Expr])::with_length(b.items.length())
            for (i, item) in b.items {
                let mutable expr = convert_binding_to_expr(item.binding, wrap_identifier)
                if b.has_spread and ((i + 1) == b.items.length()) {
                    expr = Expr { loc: expr.loc, data: &ESpread { value: expr } }
                } else if item.default_value_or_nil.data != nil {
                    expr = assign(expr, item.default_value_or_nil)
                }
                exprs[i] = expr
            }
            return Expr { loc: loc, data: &EArray { items: exprs, is_single_line: b.is_single_line } }
        }
        &BObject as b => {
            let mutable properties = ([Property])::with_length(b.properties.length())
            for (i_1, property) in b.properties {
                let value = convert_binding_to_expr(property.value, wrap_identifier)
                let mutable kind = PROPERTY_NORMAL
                if property.is_spread {
                    kind = PROPERTY_SPREAD
                }
                let mutable flags: PropertyFlags = 0
                if property.is_computed {
                    flags |= PROPERTY_IS_COMPUTED
                }
                properties[i_1] = Property { kind: kind, flags: flags, key: property.key, value_or_nil: value, initializer_or_nil: property.default_value_or_nil }
            }
            return Expr { loc: loc, data: &EObject { properties: properties, is_single_line: b.is_single_line } }
        }
        _ => {
            panic("Internal error")
        }
    }
}

// This will return a nil expression if the expression can be totally removed.
//
// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
export function simplify_unused_expr(expr: Expr, unsupported_features: compat::JSFeature, is_unbound: (Ref) -> boolean) -> Expr {
    when expr.data is {
        &EInlinedEnum as e => {
            return simplify_unused_expr(e.value, unsupported_features, is_unbound)
        }
        &ENull | &EUndefined | &EMissing | &EBoolean | &ENumber | &EBigInt | &EString | &EThis | &ERegExp | &EFunction | &EArrow | &EImportMeta => {
            return Expr {}
        }
        &EDot as e => {
            if e.can_be_removed_if_unused {
                return Expr {}
            }
        }
        &EIdentifier as e => {
            if e.must_keep_due_to_with_stmt {
                break
            }
            if e.can_be_removed_if_unused or not is_unbound(e.ref) {
                return Expr {}
            }
        }
        &ETemplate as e => {
            if e.tag_or_nil.data == nil {
                let mutable comma: Expr = Expr {}
                let mutable template_loc: logger::Loc = logger::Loc {}
                let mutable template: &ETemplate = nil
                for part in e.parts {
                    if known_primitive_type(part.value.data) != PRIMITIVE_UNKNOWN {
                        if template != nil {
                            comma = join_with_comma(comma, Expr { loc: template_loc, data: template })
                            template = nil
                        }
                        comma = join_with_comma(comma, simplify_unused_expr(part.value, unsupported_features, is_unbound))
                        continue
                    }
                    if template == nil {
                        template = &ETemplate {}
                        template_loc = part.value.loc
                    }
                    template.parts = template.parts.appending(TemplatePart { value: part.value })
                }
                if template != nil {
                    comma = join_with_comma(comma, Expr { loc: template_loc, data: template })
                }
                return comma
            }
        }
        &EArray as e => {
            for spread in e.items {
                {
                    let (_, ok) = try_as<&ESpread>(spread.data)
                    if ok {
                        let mutable items = ([Expr])::with_capacity(e.items.length())
                        for item in e.items {
                            item = simplify_unused_expr(item, unsupported_features, is_unbound)
                            if item.data != nil {
                                items = items.appending(item)
                            }
                        }
                        let mutable clone = *e
                        clone.items = items
                        return Expr { loc: expr.loc, data: &clone }
                    }
                }
            }
            let mutable result: Expr = Expr {}
            for item_1 in e.items {
                result = join_with_comma(result, simplify_unused_expr(item_1, unsupported_features, is_unbound))
            }
            return result
        }
        &EObject as e => {
            for spread_1 in e.properties {
                if spread_1.kind == PROPERTY_SPREAD {
                    let mutable properties = ([Property])::with_capacity(e.properties.length())
                    for property in e.properties {
                        if property.kind != PROPERTY_SPREAD {
                            let value = simplify_unused_expr(property.value_or_nil, unsupported_features, is_unbound)
                            if value.data != nil {
                                property.value_or_nil = value
                            } else if not property.flags.has(PROPERTY_IS_COMPUTED) {
                                continue
                            } else {
                                property.value_or_nil.data = &ENumber {}
                            }
                        }
                        properties = properties.appending(property)
                    }
                    let mutable clone_1 = *e
                    clone_1.properties = properties
                    return Expr { loc: expr.loc, data: &clone_1 }
                }
            }
            let mutable result_1: Expr = Expr {}
            for property_1 in e.properties {
                if property_1.flags.has(PROPERTY_IS_COMPUTED) {
                    result_1 = join_with_comma(result_1, Expr { loc: property_1.key.loc, data: &EBinary { op: BIN_OP_ADD, left: property_1.key, right: Expr { loc: property_1.key.loc, data: &EString {} } } })
                }
                result_1 = join_with_comma(result_1, simplify_unused_expr(property_1.value_or_nil, unsupported_features, is_unbound))
            }
            return result_1
        }
        &EIf as e => {
            let yes = simplify_unused_expr(e.yes, unsupported_features, is_unbound)
            let no = simplify_unused_expr(e.no, unsupported_features, is_unbound)
            if (yes.data == nil) and (no.data == nil) {
                return simplify_unused_expr(e.test, unsupported_features, is_unbound)
            }
            if yes.data == nil {
                return join_with_left_associative_op(BIN_OP_LOGICAL_OR, e.test, no)
            }
            if no.data == nil {
                return join_with_left_associative_op(BIN_OP_LOGICAL_AND, e.test, yes)
            }
            if (yes != e.yes) or (no != e.no) {
                return Expr { loc: expr.loc, data: &EIf { test: e.test, yes: yes, no: no } }
            }
        }
        &EUnary as e => {
            when e.op is {
                UN_OP_VOID | UN_OP_NOT => {
                    return simplify_unused_expr(e.value, unsupported_features, is_unbound)
                }
                UN_OP_TYPEOF => {
                    {
                        let (_, ok_1) = try_as<&EIdentifier>(e.value.data)
                        if ok_1 and e.was_originally_typeof_identifier {
                            return Expr {}
                        }
                    }
                    return simplify_unused_expr(e.value, unsupported_features, is_unbound)
                }
            }
        }
        &EBinary as e => {
            let mutable left = e.left
            let mutable right = e.right
            when e.op is {
                BIN_OP_STRICT_EQ | BIN_OP_STRICT_NE | BIN_OP_COMMA => {
                    return join_with_comma(simplify_unused_expr(left, unsupported_features, is_unbound), simplify_unused_expr(right, unsupported_features, is_unbound))
                }
                BIN_OP_LOOSE_EQ | BIN_OP_LOOSE_NE => {
                    if merged_known_primitive_types(left, right) != PRIMITIVE_UNKNOWN {
                        return join_with_comma(simplify_unused_expr(left, unsupported_features, is_unbound), simplify_unused_expr(right, unsupported_features, is_unbound))
                    }
                }
                BIN_OP_LOGICAL_AND | BIN_OP_LOGICAL_OR | BIN_OP_NULLISH_COALESCING => {
                    if e.op != BIN_OP_NULLISH_COALESCING {
                        left = simplify_boolean_expr(left)
                    }
                    right = simplify_unused_expr(right, unsupported_features, is_unbound)
                    if right.data == nil {
                        return simplify_unused_expr(left, unsupported_features, is_unbound)
                    }
                    if not unsupported_features.has(compat::OPTIONAL_CHAIN) {
                        {
                            let (binary, ok_2) = try_as<&EBinary>(left.data)
                            if ok_2 {
                                if ((binary.op == BIN_OP_LOOSE_NE) and (e.op == BIN_OP_LOGICAL_AND)) or ((binary.op == BIN_OP_LOOSE_EQ) and (e.op == BIN_OP_LOGICAL_OR)) {
                                    let mutable test: Expr = Expr {}
                                    {
                                        let (_, ok_3) = try_as<&ENull>(binary.right.data)
                                        if ok_3 {
                                            test = binary.left
                                        } else {
                                            {
                                                let (_, ok_4) = try_as<&ENull>(binary.left.data)
                                                if ok_4 {
                                                    test = binary.right
                                                }
                                            }
                                        }
                                    }
                                    {
                                        let (id, ok_5) = try_as<&EIdentifier>(test.data)
                                        if ok_5 and not id.must_keep_due_to_with_stmt and try_to_insert_optional_chain(test, right) {
                                            return right
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                BIN_OP_ADD => {
                    {
                        let (mutable result_2, is_string_addition) = simplify_unused_string_addition_chain(expr)
                        if is_string_addition {
                            return result_2
                        }
                    }
                }
            }
            if (left != e.left) or (right != e.right) {
                return Expr { loc: expr.loc, data: &EBinary { op: e.op, left: left, right: right } }
            }
        }
        &ECall as e => {
            if e.can_be_unwrapped_if_unused {
                let mutable result_3: Expr = Expr {}
                for arg in e.args {
                    {
                        let (_, ok_6) = try_as<&ESpread>(arg.data)
                        if ok_6 {
                            arg.data = &EArray { items: ([Expr]) { arg }, is_single_line: true }
                        }
                    }
                    result_3 = join_with_comma(result_3, simplify_unused_expr(arg, unsupported_features, is_unbound))
                }
                return result_3
            }
            if e.args.length() == 0 {
                when e.target.data is {
                    &EFunction as target => {
                        if target.fn.args.length() != 0 {
                            break
                        }
                        if target.fn.body.block.stmts.length() == 0 {
                            return Expr {}
                        }
                    }
                    &EArrow as target => {
                        if target.args.length() != 0 {
                            break
                        }
                        if target.body.block.stmts.length() == 0 {
                            return Expr {}
                        }
                        if target.body.block.stmts.length() == 1 {
                            when target.body.block.stmts[0].data is {
                                &SExpr as s => {
                                    if not target.is_async {
                                        return s.value
                                    } else {
                                        let mutable clone_2 = *target
                                        clone_2.body.block.stmts[0].data = &SReturn { value_or_nil: s.value }
                                        clone_2.prefer_expr = true
                                        return Expr { loc: expr.loc, data: &ECall { target: Expr { loc: e.target.loc, data: &clone_2 } } }
                                    }
                                }
                                &SReturn as s => {
                                    if not target.is_async {
                                        return s.value_or_nil
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        &ENew as e => {
            if e.can_be_unwrapped_if_unused {
                let mutable result_4: Expr = Expr {}
                for arg_1 in e.args {
                    {
                        let (_, ok_7) = try_as<&ESpread>(arg_1.data)
                        if ok_7 {
                            arg_1.data = &EArray { items: ([Expr]) { arg_1 }, is_single_line: true }
                        }
                    }
                    result_4 = join_with_comma(result_4, simplify_unused_expr(arg_1, unsupported_features, is_unbound))
                }
                return result_4
            }
        }
    }
    return expr
}

// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
function simplify_unused_string_addition_chain(mutable expr: Expr) -> (Expr, boolean) {
    when expr.data is {
        &EString => {
            return (Expr { loc: expr.loc, data: &EString {} }, true)
        }
        &EBinary as e => {
            if e.op == BIN_OP_ADD {
                let (left, left_is_string_addition) = simplify_unused_string_addition_chain(e.left)
                {
                    let (right, right_is_string) = try_as<&EString>(e.right.data)
                    if right_is_string {
                        if left_is_string_addition {
                            return (left, true)
                        }
                        if not left_is_string_addition and (right.value.length() > 0) {
                            return (Expr { loc: expr.loc, data: &EBinary { op: BIN_OP_ADD, left: left, right: Expr { loc: e.right.loc, data: &EString {} } } }, true)
                        }
                    }
                }
                if left != e.left {
                    expr.data = &EBinary { op: BIN_OP_ADD, left: left, right: e.right }
                }
                return (expr, left_is_string_addition)
            }
        }
    }
    return (expr, false)
}

export function to_int32(f: float) -> int32 {
    let mutable i = (f as int32)
    if (i as float) == f {
        return i
    }
    i = ((math::mod(math::abs(f), 4294967296) as uint32) as int32)
    if math::signbit(f) {
        return -i
    }
    return i
}

export function to_uint32(f: float) -> uint32 {
    return (to_int32(f) as uint32)
}

function is_int32_or_uint32(data: E) -> boolean {
    when data is {
        &EUnary as e => {
            return e.op == UN_OP_CPL
        }
        &EBinary as e => {
            when e.op is {
                BIN_OP_BITWISE_AND | BIN_OP_BITWISE_OR | BIN_OP_BITWISE_XOR | BIN_OP_SHL | BIN_OP_SHR | BIN_OP_U_SHR => {
                    return true
                }
                BIN_OP_LOGICAL_OR | BIN_OP_LOGICAL_AND => {
                    return is_int32_or_uint32(e.left.data) and is_int32_or_uint32(e.right.data)
                }
            }
        }
        &EIf as e => {
            return is_int32_or_uint32(e.yes.data) and is_int32_or_uint32(e.no.data)
        }
    }
    return false
}

export function to_number_without_side_effects(data: E) -> (float, boolean) {
    when data is {
        &EInlinedEnum as e => {
            return to_number_without_side_effects(e.value.data)
        }
        &ENull => {
            return (0, true)
        }
        &EUndefined => {
            return (math::nan(), true)
        }
        &EBoolean as e => {
            if e.value {
                return (1, true)
            } else {
                return (0, true)
            }
        }
        &ENumber as e => {
            return (e.value, true)
        }
    }
    return (0, false)
}

function extract_numeric_value(data: E) -> (float, boolean) {
    when data is {
        &EInlinedEnum as e => {
            return extract_numeric_value(e.value.data)
        }
        &ENumber as e => {
            return (e.value, true)
        }
    }
    return (0, false)
}

function extract_numeric_values(left: Expr, right: Expr) -> (float, float, boolean) {
    {
        let (a, ok) = extract_numeric_value(left.data)
        if ok {
            {
                let (b, ok_1) = extract_numeric_value(right.data)
                if ok_1 {
                    return (a, b, true)
                }
            }
        }
    }
    return (0, 0, false)
}

function approximate_printed_int_char_count(int_value: float) -> integer {
    let mutable count = 1 + (math::max(0, math::floor(math::log10(math::abs(int_value)))) as (integer))
    if int_value < 0 {
        count += 1
    }
    return count
}

export function should_fold_binary_arithmetic_when_minifying(binary: &EBinary) -> boolean {
    when binary.op is {
        BIN_OP_SHR | BIN_OP_BITWISE_AND | BIN_OP_BITWISE_OR | BIN_OP_BITWISE_XOR => {
            return true
        }
        BIN_OP_SHL => {
            {
                let (left, right, ok) = extract_numeric_values(binary.left, binary.right)
                if ok {
                    let left_len = approximate_printed_int_char_count(left)
                    let right_len = approximate_printed_int_char_count(right)
                    let result_len = approximate_printed_int_char_count(((to_int32(left) << (to_uint32(right) & 31)) as float))
                    return result_len <= (left_len + 2 + right_len)
                }
            }
        }
        BIN_OP_U_SHR => {
            {
                let (left_1, right_1, ok_1) = extract_numeric_values(binary.left, binary.right)
                if ok_1 {
                    let left_len_1 = approximate_printed_int_char_count(left_1)
                    let right_len_1 = approximate_printed_int_char_count(right_1)
                    let result_len_1 = approximate_printed_int_char_count(((to_uint32(left_1) >> (to_uint32(right_1) & 31)) as float))
                    return result_len_1 <= (left_len_1 + 3 + right_len_1)
                }
            }
        }
    }
    return false
}

// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
export function fold_binary_arithmetic(loc: logger::Loc, e: &EBinary) -> Expr {
    when e.op is {
        BIN_OP_ADD => {
            {
                let (left, right, ok) = extract_numeric_values(e.left, e.right)
                if ok {
                    return Expr { loc: loc, data: &ENumber { value: left + right } }
                }
            }
        }
        BIN_OP_SUB => {
            {
                let (left_1, right_1, ok_1) = extract_numeric_values(e.left, e.right)
                if ok_1 {
                    return Expr { loc: loc, data: &ENumber { value: left_1 - right_1 } }
                }
            }
        }
        BIN_OP_MUL => {
            {
                let (left_2, right_2, ok_2) = extract_numeric_values(e.left, e.right)
                if ok_2 {
                    return Expr { loc: loc, data: &ENumber { value: left_2 * right_2 } }
                }
            }
        }
        BIN_OP_DIV => {
            {
                let (left_3, right_3, ok_3) = extract_numeric_values(e.left, e.right)
                if ok_3 {
                    return Expr { loc: loc, data: &ENumber { value: left_3 / right_3 } }
                }
            }
        }
        BIN_OP_REM => {
            {
                let (left_4, right_4, ok_4) = extract_numeric_values(e.left, e.right)
                if ok_4 {
                    return Expr { loc: loc, data: &ENumber { value: math::mod(left_4, right_4) } }
                }
            }
        }
        BIN_OP_POW => {
            {
                let (left_5, right_5, ok_5) = extract_numeric_values(e.left, e.right)
                if ok_5 {
                    return Expr { loc: loc, data: &ENumber { value: math::pow(left_5, right_5) } }
                }
            }
        }
        BIN_OP_SHL => {
            {
                let (left_6, right_6, ok_6) = extract_numeric_values(e.left, e.right)
                if ok_6 {
                    return Expr { loc: loc, data: &ENumber { value: ((to_int32(left_6) << (to_uint32(right_6) & 31)) as float) } }
                }
            }
        }
        BIN_OP_SHR => {
            {
                let (left_7, right_7, ok_7) = extract_numeric_values(e.left, e.right)
                if ok_7 {
                    return Expr { loc: loc, data: &ENumber { value: ((to_int32(left_7) >> (to_uint32(right_7) & 31)) as float) } }
                }
            }
        }
        BIN_OP_U_SHR => {
            {
                let (left_8, right_8, ok_8) = extract_numeric_values(e.left, e.right)
                if ok_8 {
                    return Expr { loc: loc, data: &ENumber { value: ((to_uint32(left_8) >> (to_uint32(right_8) & 31)) as float) } }
                }
            }
        }
        BIN_OP_BITWISE_AND => {
            {
                let (left_9, right_9, ok_9) = extract_numeric_values(e.left, e.right)
                if ok_9 {
                    return Expr { loc: loc, data: &ENumber { value: ((to_int32(left_9) & to_int32(right_9)) as float) } }
                }
            }
        }
        BIN_OP_BITWISE_OR => {
            {
                let (left_10, right_10, ok_10) = extract_numeric_values(e.left, e.right)
                if ok_10 {
                    return Expr { loc: loc, data: &ENumber { value: ((to_int32(left_10) | to_int32(right_10)) as float) } }
                }
            }
        }
        BIN_OP_BITWISE_XOR => {
            {
                let (left_11, right_11, ok_11) = extract_numeric_values(e.left, e.right)
                if ok_11 {
                    return Expr { loc: loc, data: &ENumber { value: ((to_int32(left_11) ^ to_int32(right_11)) as float) } }
                }
            }
        }
    }
    return Expr {}
}

export function is_binary_null_and_undefined(left: Expr, right: Expr, op: OpCode) -> (Expr, Expr, boolean) {
    {
        let (a, ok) = try_as<&EBinary>(left.data)
        if ok and (a.op == op) {
            {
                let (b, ok_1) = try_as<&EBinary>(right.data)
                if ok_1 and (b.op == op) {
                    let (mutable id_a, mutable eq_a) = (a.left, a.right)
                    let (mutable id_b, mutable eq_b) = (b.left, b.right)
                    {
                        let (_, ok_2) = try_as<&EIdentifier>(eq_a.data)
                        if ok_2 {
                            (id_a, eq_a) = (eq_a, id_a)
                        }
                    }
                    {
                        let (_, ok_3) = try_as<&EIdentifier>(eq_b.data)
                        if ok_3 {
                            (id_b, eq_b) = (eq_b, id_b)
                        }
                    }
                    {
                        let (mutable id_a_1, ok_4) = try_as<&EIdentifier>(id_a.data)
                        if ok_4 {
                            {
                                let (mutable id_b_1, ok_5) = try_as<&EIdentifier>(id_b.data)
                                if ok_5 and (id_a_1.ref == id_b_1.ref) {
                                    {
                                        let (_, ok_6) = try_as<&ENull>(eq_a.data)
                                        if ok_6 {
                                            {
                                                let (_, ok_7) = try_as<&EUndefined>(eq_b.data)
                                                if ok_7 {
                                                    return (a.left, a.right, true)
                                                }
                                            }
                                        }
                                    }
                                    {
                                        let (_, ok_8) = try_as<&EUndefined>(eq_a.data)
                                        if ok_8 {
                                            {
                                                let (_, ok_9) = try_as<&ENull>(eq_b.data)
                                                if ok_9 {
                                                    return (b.left, b.right, true)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return (Expr {}, Expr {}, false)
}

export type EqualityKind = uint8

export const LOOSE_EQUALITY: EqualityKind = 0
export const STRICT_EQUALITY: EqualityKind = 1

// Returns "equal, ok". If "ok" is false, then nothing is known about the two
// values. If "ok" is true, the equality or inequality of the two values is
// stored in "equal".
export function check_equality_if_no_side_effects(left: E, right: E, kind: EqualityKind) -> (boolean, boolean) {
    {
        let (r, ok_1) = try_as<&EInlinedEnum>(right)
        if ok_1 {
            return check_equality_if_no_side_effects(left, r.value.data, kind)
        }
    }
    when left is {
        &EInlinedEnum as l => {
            return check_equality_if_no_side_effects(l.value.data, right, kind)
        }
        &ENull => {
            when right is {
                &ENull => {
                    return (true, true)
                }
                &EUndefined => {
                    return (kind == LOOSE_EQUALITY, true)
                }
                _ => {
                    if is_primitive_literal(right) {
                        return (false, true)
                    }
                }
            }
        }
        &EUndefined => {
            when right is {
                &EUndefined => {
                    return (true, true)
                }
                &ENull => {
                    return (kind == LOOSE_EQUALITY, true)
                }
                _ => {
                    if is_primitive_literal(right) {
                        return (false, true)
                    }
                }
            }
        }
        &EBoolean as l => {
            when right is {
                &EBoolean as r_1 => {
                    return (l.value == r_1.value, true)
                }
                &ENumber as r_1 => {
                    if kind == LOOSE_EQUALITY {
                        if l.value {
                            return (r_1.value == 1, true)
                        } else {
                            return (r_1.value == 0, true)
                        }
                    } else {
                        return (false, true)
                    }
                }
                &ENull | &EUndefined => {
                    return (false, true)
                }
            }
        }
        &ENumber as l => {
            when right is {
                &ENumber as r_2 => {
                    return (l.value == r_2.value, true)
                }
                &EBoolean as r_2 => {
                    if kind == LOOSE_EQUALITY {
                        if r_2.value {
                            return (l.value == 1, true)
                        } else {
                            return (l.value == 0, true)
                        }
                    } else {
                        return (false, true)
                    }
                }
                &ENull | &EUndefined => {
                    return (false, true)
                }
            }
        }
        &EBigInt as l => {
            when right is {
                &EBigInt as r_3 => {
                    return (l.value == r_3.value, true)
                }
                &ENull | &EUndefined => {
                    return (false, true)
                }
            }
        }
        &EString as l => {
            when right is {
                &EString as r_4 => {
                    return (helpers::utf16_equals_utf16(l.value, r_4.value), true)
                }
                &ENull | &EUndefined => {
                    return (false, true)
                }
            }
        }
    }
    return (false, false)
}

export function values_look_the_same(left: E, right: E) -> boolean {
    {
        let (b, ok) = try_as<&EInlinedEnum>(right)
        if ok {
            return values_look_the_same(left, b.value.data)
        }
    }
    when left is {
        &EInlinedEnum as a => {
            return values_look_the_same(a.value.data, right)
        }
        &EIdentifier as a => {
            {
                let (b_1, ok_1) = try_as<&EIdentifier>(right)
                if ok_1 and (a.ref == b_1.ref) {
                    return true
                }
            }
        }
        &EDot as a => {
            {
                let (b_2, ok_2) = try_as<&EDot>(right)
                if ok_2 and a.has_same_flags_as(b_2) and (a.name == b_2.name) and values_look_the_same(a.target.data, b_2.target.data) {
                    return true
                }
            }
        }
        &EIndex as a => {
            {
                let (b_3, ok_3) = try_as<&EIndex>(right)
                if ok_3 and a.has_same_flags_as(b_3) and values_look_the_same(a.target.data, b_3.target.data) and values_look_the_same(a.index.data, b_3.index.data) {
                    return true
                }
            }
        }
        &EIf as a => {
            {
                let (b_4, ok_4) = try_as<&EIf>(right)
                if ok_4 and values_look_the_same(a.test.data, b_4.test.data) and values_look_the_same(a.yes.data, b_4.yes.data) and values_look_the_same(a.no.data, b_4.no.data) {
                    return true
                }
            }
        }
        &EUnary as a => {
            {
                let (b_5, ok_5) = try_as<&EUnary>(right)
                if ok_5 and (a.op == b_5.op) and values_look_the_same(a.value.data, b_5.value.data) {
                    return true
                }
            }
        }
        &EBinary as a => {
            {
                let (b_6, ok_6) = try_as<&EBinary>(right)
                if ok_6 and (a.op == b_6.op) and values_look_the_same(a.left.data, b_6.left.data) and values_look_the_same(a.right.data, b_6.right.data) {
                    return true
                }
            }
        }
        &ECall as a => {
            {
                let (b_7, ok_7) = try_as<&ECall>(right)
                if ok_7 and a.has_same_flags_as(b_7) and (a.args.length() == b_7.args.length()) and values_look_the_same(a.target.data, b_7.target.data) {
                    for i in 0..<a.args.length() {
                        if not values_look_the_same(a.args[i].data, b_7.args[i].data) {
                            return false
                        }
                    }
                    return true
                }
            }
        }
        &ENumber as a => {
            let (b_8, ok_8) = try_as<&ENumber>(right)
            if ok_8 and (a.value == 0) and (b_8.value == 0) and (math::signbit(a.value) != math::signbit(b_8.value)) {
                return false
            }
        }
    }
    let (equal, ok_9) = check_equality_if_no_side_effects(left, right, STRICT_EQUALITY)
    return ok_9 and equal
}

export function try_to_insert_optional_chain(test: Expr, expr: Expr) -> boolean {
    when expr.data is {
        &EDot as e => {
            if values_look_the_same(test.data, e.target.data) {
                e.optional_chain = OPTIONAL_CHAIN_START
                return true
            }
            if try_to_insert_optional_chain(test, e.target) {
                if e.optional_chain == OPTIONAL_CHAIN_NONE {
                    e.optional_chain = OPTIONAL_CHAIN_CONTINUE
                }
                return true
            }
        }
        &EIndex as e => {
            if values_look_the_same(test.data, e.target.data) {
                e.optional_chain = OPTIONAL_CHAIN_START
                return true
            }
            if try_to_insert_optional_chain(test, e.target) {
                if e.optional_chain == OPTIONAL_CHAIN_NONE {
                    e.optional_chain = OPTIONAL_CHAIN_CONTINUE
                }
                return true
            }
        }
        &ECall as e => {
            if values_look_the_same(test.data, e.target.data) {
                e.optional_chain = OPTIONAL_CHAIN_START
                return true
            }
            if try_to_insert_optional_chain(test, e.target) {
                if e.optional_chain == OPTIONAL_CHAIN_NONE {
                    e.optional_chain = OPTIONAL_CHAIN_CONTINUE
                }
                return true
            }
        }
    }
    return false
}

function join_strings(a: [uint16], b: [uint16]) -> [uint16] {
    let data = ([uint16])::with_length(a.length() + b.length())
    data[..<a.length()].copy_from(a)
    data[a.length()..].copy_from(b)
    return data
}

// String concatenation with numbers is required by the TypeScript compiler for
// "constant expression" handling in enums. However, we don't want to introduce
// correctness bugs by accidentally stringifying a number differently than how
// a real JavaScript VM would do it. So we are conservative and we only do this
// when we know it'll be the same result.
function try_to_string_on_number_safely(n: float) -> (string, boolean) {
    {
        let i = (n as int32)
        if (i as float) == n {
            return (strconv::itoa((i as integer)), true)
        }
    }
    if math::is_nan(n) {
        return ("NaN", true)
    }
    if math::is_inf(n, 1) {
        return ("Infinity", true)
    }
    if math::is_inf(n, -1) {
        return ("-Infinity", true)
    }
    return ("", false)
}

export type StringAdditionKind = uint8

export const STRING_ADDITION_NORMAL: StringAdditionKind = 0
export const STRING_ADDITION_WITH_NESTED_LEFT: StringAdditionKind = 1

// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
export function fold_string_addition(mutable left: Expr, mutable right: Expr, kind: StringAdditionKind) -> Expr {
    {
        let (l, ok) = try_as<&EInlinedEnum>(left.data)
        if ok {
            left = l.value
        }
    }
    {
        let (r, ok_1) = try_as<&EInlinedEnum>(right.data)
        if ok_1 {
            right = r.value
        }
    }
    if kind != STRING_ADDITION_WITH_NESTED_LEFT {
        {
            let (l_1, ok_2) = try_as<&ENumber>(left.data)
            if ok_2 {
                when right.data is {
                    &EString | &ETemplate => {
                        {
                            let (str, ok_3) = try_to_string_on_number_safely(l_1.value)
                            if ok_3 {
                                left.data = &EString { value: helpers::string_to_utf16(str) }
                            }
                        }
                    }
                }
            }
        }
    }
    when left.data is {
        &EString as l_2 => {
            {
                let (r_1, ok_4) = try_as<&ENumber>(right.data)
                if ok_4 {
                    {
                        let (str_1, ok_5) = try_to_string_on_number_safely(r_1.value)
                        if ok_5 {
                            right.data = &EString { value: helpers::string_to_utf16(str_1) }
                        }
                    }
                }
            }
            when right.data is {
                &EString as r_2 => {
                    return Expr { loc: left.loc, data: &EString { value: join_strings(l_2.value, r_2.value), prefer_template: l_2.prefer_template or r_2.prefer_template } }
                }
                &ETemplate as r_2 => {
                    if r_2.tag_or_nil.data == nil {
                        return Expr { loc: left.loc, data: &ETemplate { head_loc: left.loc, head_cooked: join_strings(l_2.value, r_2.head_cooked), parts: r_2.parts } }
                    }
                }
            }
            if (l_2.value.length() == 0) and (known_primitive_type(right.data) == PRIMITIVE_STRING) {
                return right
            }
        }
        &ETemplate as l_2 => {
            if l_2.tag_or_nil.data == nil {
                {
                    let (r_3, ok_6) = try_as<&ENumber>(right.data)
                    if ok_6 {
                        {
                            let (str_2, ok_7) = try_to_string_on_number_safely(r_3.value)
                            if ok_7 {
                                right.data = &EString { value: helpers::string_to_utf16(str_2) }
                            }
                        }
                    }
                }
                when right.data is {
                    &EString as r_4 => {
                        let n = l_2.parts.length()
                        let mutable head = l_2.head_cooked
                        let mutable parts = ([TemplatePart])::with_length(n)
                        if n == 0 {
                            head = join_strings(head, r_4.value)
                        } else {
                            parts.copy_from(l_2.parts)
                            parts[n - 1].tail_cooked = join_strings(parts[n - 1].tail_cooked, r_4.value)
                        }
                        return Expr { loc: left.loc, data: &ETemplate { head_loc: l_2.head_loc, head_cooked: head, parts: parts } }
                    }
                    &ETemplate as r_4 => {
                        if r_4.tag_or_nil.data == nil {
                            let n_1 = l_2.parts.length()
                            let mutable head_1 = l_2.head_cooked
                            let mutable parts_1 = ([TemplatePart])::with_length(n_1 + r_4.parts.length())
                            parts_1[n_1..].copy_from(r_4.parts)
                            if n_1 == 0 {
                                head_1 = join_strings(head_1, r_4.head_cooked)
                            } else {
                                parts_1[..<n_1].copy_from(l_2.parts)
                                parts_1[n_1 - 1].tail_cooked = join_strings(parts_1[n_1 - 1].tail_cooked, r_4.head_cooked)
                            }
                            return Expr { loc: left.loc, data: &ETemplate { head_loc: l_2.head_loc, head_cooked: head_1, parts: parts_1 } }
                        }
                    }
                }
            }
        }
    }
    {
        let (r_5, ok_8) = try_as<&EString>(right.data)
        if ok_8 and (r_5.value.length() == 0) and (known_primitive_type(left.data) == PRIMITIVE_STRING) {
            return left
        }
    }
    return Expr {}
}

// "`a${'b'}c`" => "`abc`"
//
// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
export function inline_strings_and_numbers_into_template(loc: logger::Loc, e: &ETemplate) -> Expr {
    if e.tag_or_nil.data != nil {
        return Expr { loc: loc, data: e }
    }
    let mutable head_cooked = e.head_cooked
    let mutable parts = ([TemplatePart])::with_capacity(e.parts.length())
    for part in e.parts {
        {
            let (value, ok) = try_as<&EInlinedEnum>(part.value.data)
            if ok {
                part.value = value.value
            }
        }
        {
            let (value_1, ok_1) = try_as<&ENumber>(part.value.data)
            if ok_1 {
                {
                    let (str, ok_2) = try_to_string_on_number_safely(value_1.value)
                    if ok_2 {
                        part.value.data = &EString { value: helpers::string_to_utf16(str) }
                    }
                }
            }
        }
        {
            let (str_1, ok_3) = try_as<&EString>(part.value.data)
            if ok_3 {
                if parts.length() == 0 {
                    head_cooked = head_cooked.extend(str_1.value).extend(part.tail_cooked)
                } else {
                    let mutable prev_part = &parts[parts.length() - 1]
                    prev_part.tail_cooked = prev_part.tail_cooked.extend(str_1.value).extend(part.tail_cooked)
                }
            } else {
                parts = parts.appending(part)
            }
        }
    }
    if parts.length() == 0 {
        return Expr { loc: loc, data: &EString { value: head_cooked, prefer_template: true } }
    }
    return Expr { loc: loc, data: &ETemplate { head_loc: e.head_loc, head_cooked: head_cooked, parts: parts } }
}

export type SideEffects = uint8

export const COULD_HAVE_SIDE_EFFECTS: SideEffects = 0
export const NO_SIDE_EFFECTS: SideEffects = 1

export function to_null_or_undefined_with_side_effects(data: E) -> (boolean, SideEffects, boolean) {
    when data is {
        &EInlinedEnum as e => {
            return to_null_or_undefined_with_side_effects(e.value.data)
        }
        &EBoolean | &ENumber | &EString | &ERegExp | &EFunction | &EArrow | &EBigInt => {
            return (false, NO_SIDE_EFFECTS, true)
        }
        &EObject | &EArray | &EClass => {
            return (false, COULD_HAVE_SIDE_EFFECTS, true)
        }
        &ENull | &EUndefined => {
            return (true, NO_SIDE_EFFECTS, true)
        }
        &EUnary as e => {
            when e.op is {
                UN_OP_POS | UN_OP_NEG | UN_OP_CPL | UN_OP_PRE_DEC | UN_OP_PRE_INC | UN_OP_POST_DEC | UN_OP_POST_INC | UN_OP_NOT | UN_OP_DELETE => {
                    return (false, COULD_HAVE_SIDE_EFFECTS, true)
                }
                UN_OP_TYPEOF => {
                    if e.was_originally_typeof_identifier {
                        return (false, NO_SIDE_EFFECTS, true)
                    }
                    return (false, COULD_HAVE_SIDE_EFFECTS, true)
                }
                UN_OP_VOID => {
                    return (true, COULD_HAVE_SIDE_EFFECTS, true)
                }
            }
        }
        &EBinary as e => {
            when e.op is {
                BIN_OP_ADD | BIN_OP_ADD_ASSIGN | BIN_OP_SUB | BIN_OP_MUL | BIN_OP_DIV | BIN_OP_REM | BIN_OP_POW | BIN_OP_SUB_ASSIGN | BIN_OP_MUL_ASSIGN | BIN_OP_DIV_ASSIGN | BIN_OP_REM_ASSIGN | BIN_OP_POW_ASSIGN | BIN_OP_SHL | BIN_OP_SHR | BIN_OP_U_SHR | BIN_OP_SHL_ASSIGN | BIN_OP_SHR_ASSIGN | BIN_OP_U_SHR_ASSIGN | BIN_OP_BITWISE_OR | BIN_OP_BITWISE_AND | BIN_OP_BITWISE_XOR | BIN_OP_BITWISE_OR_ASSIGN | BIN_OP_BITWISE_AND_ASSIGN | BIN_OP_BITWISE_XOR_ASSIGN | BIN_OP_LT | BIN_OP_LE | BIN_OP_GT | BIN_OP_GE | BIN_OP_IN | BIN_OP_INSTANCEOF | BIN_OP_LOOSE_EQ | BIN_OP_LOOSE_NE | BIN_OP_STRICT_EQ | BIN_OP_STRICT_NE => {
                    return (false, COULD_HAVE_SIDE_EFFECTS, true)
                }
                BIN_OP_COMMA => {
                    {
                        let (is_null_or_undefined_1, _, ok_1) = to_null_or_undefined_with_side_effects(e.right.data)
                        if ok_1 {
                            return (is_null_or_undefined_1, COULD_HAVE_SIDE_EFFECTS, true)
                        }
                    }
                }
            }
        }
    }
    return (false, NO_SIDE_EFFECTS, false)
}

export function to_boolean_with_side_effects(data: E) -> (boolean, SideEffects, boolean) {
    when data is {
        &EInlinedEnum as e => {
            return to_boolean_with_side_effects(e.value.data)
        }
        &ENull | &EUndefined => {
            return (false, NO_SIDE_EFFECTS, true)
        }
        &EBoolean as e => {
            return (e.value, NO_SIDE_EFFECTS, true)
        }
        &ENumber as e => {
            return ((e.value != 0) and not math::is_nan(e.value), NO_SIDE_EFFECTS, true)
        }
        &EBigInt as e => {
            return (e.value != "0", NO_SIDE_EFFECTS, true)
        }
        &EString as e => {
            return (e.value.length() > 0, NO_SIDE_EFFECTS, true)
        }
        &EFunction | &EArrow | &ERegExp => {
            return (true, NO_SIDE_EFFECTS, true)
        }
        &EObject | &EArray | &EClass => {
            return (true, COULD_HAVE_SIDE_EFFECTS, true)
        }
        &EUnary as e => {
            when e.op is {
                UN_OP_VOID => {
                    return (false, COULD_HAVE_SIDE_EFFECTS, true)
                }
                UN_OP_TYPEOF => {
                    if e.was_originally_typeof_identifier {
                        return (true, NO_SIDE_EFFECTS, true)
                    }
                    return (true, COULD_HAVE_SIDE_EFFECTS, true)
                }
                UN_OP_NOT => {
                    {
                        let (boolean_2, side_effects_1, ok_1) = to_boolean_with_side_effects(e.value.data)
                        if ok_1 {
                            return (not boolean_2, side_effects_1, true)
                        }
                    }
                }
            }
        }
        &EBinary as e => {
            when e.op is {
                BIN_OP_LOGICAL_OR => {
                    {
                        let (boolean_3, _, ok_2) = to_boolean_with_side_effects(e.right.data)
                        if ok_2 and boolean_3 {
                            return (true, COULD_HAVE_SIDE_EFFECTS, true)
                        }
                    }
                }
                BIN_OP_LOGICAL_AND => {
                    {
                        let (boolean_4, _, ok_3) = to_boolean_with_side_effects(e.right.data)
                        if ok_3 and not boolean_4 {
                            return (false, COULD_HAVE_SIDE_EFFECTS, true)
                        }
                    }
                }
                BIN_OP_COMMA => {
                    {
                        let (boolean_5, _, ok_4) = to_boolean_with_side_effects(e.right.data)
                        if ok_4 {
                            return (boolean_5, COULD_HAVE_SIDE_EFFECTS, true)
                        }
                    }
                }
            }
        }
    }
    return (false, COULD_HAVE_SIDE_EFFECTS, false)
}

// Simplify syntax when we know it's used inside a boolean context
//
// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
export function simplify_boolean_expr(expr: Expr) -> Expr {
    when expr.data is {
        &EUnary as e => {
            if e.op == UN_OP_NOT {
                {
                    let (e2, ok2) = try_as<&EUnary>(e.value.data)
                    if ok2 and (e2.op == UN_OP_NOT) {
                        return simplify_boolean_expr(e2.value)
                    }
                }
                return Expr { loc: expr.loc, data: &EUnary { op: UN_OP_NOT, value: simplify_boolean_expr(e.value) } }
            }
        }
        &EBinary as e => {
            let mutable left = e.left
            let mutable right = e.right
            when e.op is {
                BIN_OP_STRICT_EQ | BIN_OP_STRICT_NE | BIN_OP_LOOSE_EQ | BIN_OP_LOOSE_NE => {
                    {
                        let (r, ok) = extract_numeric_value(right.data)
                        if ok and (r == 0) and is_int32_or_uint32(left.data) {
                            if (e.op == BIN_OP_STRICT_NE) or (e.op == BIN_OP_LOOSE_NE) {
                                return left
                            } else {
                                return not_(left)
                            }
                        }
                    }
                }
                BIN_OP_LOGICAL_AND => {
                    left = simplify_boolean_expr(left)
                    right = simplify_boolean_expr(right)
                    {
                        let (boolean_1, side_effects, ok_1) = to_boolean_with_side_effects(right.data)
                        if ok_1 and boolean_1 and (side_effects == NO_SIDE_EFFECTS) {
                            return left
                        }
                    }
                }
                BIN_OP_LOGICAL_OR => {
                    left = simplify_boolean_expr(left)
                    right = simplify_boolean_expr(right)
                    {
                        let (boolean_2, side_effects_1, ok_2) = to_boolean_with_side_effects(right.data)
                        if ok_2 and not boolean_2 and (side_effects_1 == NO_SIDE_EFFECTS) {
                            return left
                        }
                    }
                }
            }
            if (left != e.left) or (right != e.right) {
                return Expr { loc: expr.loc, data: &EBinary { op: e.op, left: left, right: right } }
            }
        }
        &EIf as e => {
            let yes = simplify_boolean_expr(e.yes)
            let no = simplify_boolean_expr(e.no)
            {
                let (boolean_3, side_effects_2, ok_3) = to_boolean_with_side_effects(yes.data)
                if ok_3 and (side_effects_2 == NO_SIDE_EFFECTS) {
                    if boolean_3 {
                        return join_with_left_associative_op(BIN_OP_LOGICAL_OR, e.test, no)
                    } else {
                        return join_with_left_associative_op(BIN_OP_LOGICAL_AND, not_(e.test), no)
                    }
                }
            }
            {
                let (boolean_4, side_effects_3, ok_4) = to_boolean_with_side_effects(no.data)
                if ok_4 and (side_effects_3 == NO_SIDE_EFFECTS) {
                    if boolean_4 {
                        return join_with_left_associative_op(BIN_OP_LOGICAL_OR, not_(e.test), yes)
                    } else {
                        return join_with_left_associative_op(BIN_OP_LOGICAL_AND, e.test, yes)
                    }
                }
            }
            if (yes != e.yes) or (no != e.no) {
                return Expr { loc: expr.loc, data: &EIf { test: e.test, yes: yes, no: no } }
            }
        }
    }
    return expr
}

export type StmtsCanBeRemovedIfUnusedFlags = uint8

export const KEEP_EXPORT_CLAUSES: StmtsCanBeRemovedIfUnusedFlags = 1 << 0

export function stmts_can_be_removed_if_unused(stmts: [Stmt], flags: StmtsCanBeRemovedIfUnusedFlags, is_unbound: (Ref) -> boolean) -> boolean {
    for stmt in stmts {
        when stmt.data is {
            &SFunction | &SEmpty => {
            }
            &SImport => {
            }
            &SClass as s => {
                if not class_can_be_removed_if_unused(s.class, is_unbound) {
                    return false
                }
            }
            &SExpr as s => {
                if s.does_not_affect_tree_shaking {
                    break
                }
                if not expr_can_be_removed_if_unused(s.value, is_unbound) {
                    return false
                }
            }
            &SLocal as s => {
                for decl in s.decls {
                    {
                        let (_, ok) = try_as<&BIdentifier>(decl.binding.data)
                        if not ok {
                            return false
                        }
                    }
                    if (decl.value_or_nil.data != nil) and not expr_can_be_removed_if_unused(decl.value_or_nil, is_unbound) {
                        return false
                    }
                }
            }
            &STry as s => {
                if not stmts_can_be_removed_if_unused(s.block.stmts, 0, is_unbound) or ((s.finally != nil) and not stmts_can_be_removed_if_unused(s.finally.block.stmts, 0, is_unbound)) {
                    return false
                }
            }
            &SExportFrom => {
            }
            &SExportClause => {
                if (flags & KEEP_EXPORT_CLAUSES) != 0 {
                    return false
                }
            }
            &SExportDefault as s => {
                when s.value.data is {
                    &SExpr as s2 => {
                        if not expr_can_be_removed_if_unused(s2.value, is_unbound) {
                            return false
                        }
                    }
                    &SFunction => {
                    }
                    &SClass as s2 => {
                        if not class_can_be_removed_if_unused(s2.class, is_unbound) {
                            return false
                        }
                    }
                    _ => {
                        panic("Internal error")
                    }
                }
            }
            _ => {
                return false
            }
        }
    }
    return true
}

function class_can_be_removed_if_unused(class: Class, is_unbound: (Ref) -> boolean) -> boolean {
    if (class.extends_or_nil.data != nil) and not expr_can_be_removed_if_unused(class.extends_or_nil, is_unbound) {
        return false
    }
    for property in class.properties {
        if property.kind == PROPERTY_CLASS_STATIC_BLOCK {
            if not stmts_can_be_removed_if_unused(property.class_static_block.block.stmts, 0, is_unbound) {
                return false
            }
            continue
        }
        if property.flags.has(PROPERTY_IS_COMPUTED) and not is_primitive_literal(property.key.data) {
            return false
        }
        if property.flags.has(PROPERTY_IS_STATIC) {
            if (property.value_or_nil.data != nil) and not expr_can_be_removed_if_unused(property.value_or_nil, is_unbound) {
                return false
            }
            if (property.initializer_or_nil.data != nil) and not expr_can_be_removed_if_unused(property.initializer_or_nil, is_unbound) {
                return false
            }
        }
    }
    return true
}

export function expr_can_be_removed_if_unused(expr: Expr, is_unbound: (Ref) -> boolean) -> boolean {
    when expr.data is {
        &EInlinedEnum as e => {
            return expr_can_be_removed_if_unused(e.value, is_unbound)
        }
        &ENull | &EUndefined | &EMissing | &EBoolean | &ENumber | &EBigInt | &EString | &EThis | &ERegExp | &EFunction | &EArrow | &EImportMeta => {
            return true
        }
        &EDot as e => {
            return e.can_be_removed_if_unused
        }
        &EClass as e => {
            return class_can_be_removed_if_unused(e.class, is_unbound)
        }
        &EIdentifier as e => {
            if e.must_keep_due_to_with_stmt {
                return false
            }
            if e.can_be_removed_if_unused or not is_unbound(e.ref) {
                return true
            }
        }
        &EImportIdentifier => {
            return true
        }
        &EIf as e => {
            return expr_can_be_removed_if_unused(e.test, is_unbound) and ((is_side_effect_free_unbound_identifier_ref(e.yes, e.test, true, is_unbound) or expr_can_be_removed_if_unused(e.yes, is_unbound)) and (is_side_effect_free_unbound_identifier_ref(e.no, e.test, false, is_unbound) or expr_can_be_removed_if_unused(e.no, is_unbound)))
        }
        &EArray as e => {
            for item in e.items {
                if not expr_can_be_removed_if_unused(item, is_unbound) {
                    return false
                }
            }
            return true
        }
        &EObject as e => {
            for property in e.properties {
                if (property.kind == PROPERTY_SPREAD) or (property.flags.has(PROPERTY_IS_COMPUTED) and not is_primitive_literal(property.key.data)) {
                    return false
                }
                if (property.value_or_nil.data != nil) and not expr_can_be_removed_if_unused(property.value_or_nil, is_unbound) {
                    return false
                }
            }
            return true
        }
        &ECall as e => {
            let mutable can_call_be_removed = e.can_be_unwrapped_if_unused
            if e.kind == INTERNAL_PUBLIC_FIELD_CALL {
                can_call_be_removed = true
            }
            if can_call_be_removed {
                for arg in e.args {
                    if not expr_can_be_removed_if_unused(arg, is_unbound) {
                        return false
                    }
                }
                return true
            }
        }
        &ENew as e => {
            if e.can_be_unwrapped_if_unused {
                for arg_1 in e.args {
                    if not expr_can_be_removed_if_unused(arg_1, is_unbound) {
                        return false
                    }
                }
                return true
            }
        }
        &EUnary as e => {
            when e.op is {
                UN_OP_VOID | UN_OP_NOT => {
                    return expr_can_be_removed_if_unused(e.value, is_unbound)
                }
                UN_OP_TYPEOF => {
                    {
                        let (_, ok) = try_as<&EIdentifier>(e.value.data)
                        if ok and e.was_originally_typeof_identifier {
                            return true
                        }
                    }
                    return expr_can_be_removed_if_unused(e.value, is_unbound)
                }
            }
        }
        &EBinary as e => {
            when e.op is {
                BIN_OP_STRICT_EQ | BIN_OP_STRICT_NE | BIN_OP_COMMA | BIN_OP_NULLISH_COALESCING => {
                    return expr_can_be_removed_if_unused(e.left, is_unbound) and expr_can_be_removed_if_unused(e.right, is_unbound)
                }
                BIN_OP_LOGICAL_OR => {
                    return expr_can_be_removed_if_unused(e.left, is_unbound) and (is_side_effect_free_unbound_identifier_ref(e.right, e.left, false, is_unbound) or expr_can_be_removed_if_unused(e.right, is_unbound))
                }
                BIN_OP_LOGICAL_AND => {
                    return expr_can_be_removed_if_unused(e.left, is_unbound) and (is_side_effect_free_unbound_identifier_ref(e.right, e.left, true, is_unbound) or expr_can_be_removed_if_unused(e.right, is_unbound))
                }
                BIN_OP_LOOSE_EQ | BIN_OP_LOOSE_NE => {
                    return can_change_strict_to_loose(e.left, e.right) and expr_can_be_removed_if_unused(e.left, is_unbound) and expr_can_be_removed_if_unused(e.right, is_unbound)
                }
                BIN_OP_LT | BIN_OP_GT | BIN_OP_LE | BIN_OP_GE => {
                    let left = known_primitive_type(e.left.data)
                    when left is {
                        PRIMITIVE_STRING | PRIMITIVE_NUMBER | PRIMITIVE_BIG_INT => {
                            return (known_primitive_type(e.right.data) == left) and expr_can_be_removed_if_unused(e.left, is_unbound) and expr_can_be_removed_if_unused(e.right, is_unbound)
                        }
                    }
                }
            }
        }
        &ETemplate as e => {
            if e.tag_or_nil.data == nil {
                for part in e.parts {
                    if not expr_can_be_removed_if_unused(part.value, is_unbound) or (known_primitive_type(part.value.data) == PRIMITIVE_UNKNOWN) {
                        return false
                    }
                }
                return true
            }
        }
    }
    return false
}

function is_side_effect_free_unbound_identifier_ref(value: Expr, guard_condition: Expr, mutable is_yes_branch: boolean, is_unbound: (Ref) -> boolean) -> boolean {
    {
        let (id, ok) = try_as<&EIdentifier>(value.data)
        if ok and is_unbound(id.ref) {
            {
                let (binary, ok_1) = try_as<&EBinary>(guard_condition.data)
                if ok_1 {
                    when binary.op is {
                        BIN_OP_STRICT_EQ | BIN_OP_STRICT_NE | BIN_OP_LOOSE_EQ | BIN_OP_LOOSE_NE => {
                            let (mutable typeof, mutable string_1) = (binary.left, binary.right)
                            {
                                let (_, ok_2) = try_as<&EString>(typeof.data)
                                if ok_2 {
                                    (typeof, string_1) = (string_1, typeof)
                                }
                            }
                            {
                                let (mutable typeof_1, ok_3) = try_as<&EUnary>(typeof.data)
                                if ok_3 and (typeof_1.op == UN_OP_TYPEOF) and typeof_1.was_originally_typeof_identifier {
                                    {
                                        let (text, ok_4) = try_as<&EString>(string_1.data)
                                        if ok_4 {
                                            if (helpers::utf16_equals_string(text.value, "undefined") == is_yes_branch) == ((binary.op == BIN_OP_STRICT_NE) or (binary.op == BIN_OP_LOOSE_NE)) {
                                                {
                                                    let (id2, ok_5) = try_as<&EIdentifier>(typeof_1.value.data)
                                                    if ok_5 and (id2.ref == id.ref) {
                                                        return true
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        BIN_OP_LT | BIN_OP_GT | BIN_OP_LE | BIN_OP_GE => {
                            let (mutable typeof_2, mutable string_2) = (binary.left, binary.right)
                            {
                                let (_, ok_6) = try_as<&EString>(typeof_2.data)
                                if ok_6 {
                                    (typeof_2, string_2) = (string_2, typeof_2)
                                    is_yes_branch = not is_yes_branch
                                }
                            }
                            {
                                let (mutable typeof_3, ok_7) = try_as<&EUnary>(typeof_2.data)
                                if ok_7 and (typeof_3.op == UN_OP_TYPEOF) and typeof_3.was_originally_typeof_identifier {
                                    {
                                        let (text_1, ok_8) = try_as<&EString>(string_2.data)
                                        if ok_8 and helpers::utf16_equals_string(text_1.value, "u") {
                                            if is_yes_branch == ((binary.op == BIN_OP_LT) or (binary.op == BIN_OP_LE)) {
                                                {
                                                    let (id2_1, ok_9) = try_as<&EIdentifier>(typeof_3.value.data)
                                                    if ok_9 and (id2_1.ref == id.ref) {
                                                        return true
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return false
}

export function string_to_equivalent_number_value(value: [uint16]) -> (float, boolean) {
    if value.length() > 0 {
        let mutable int_value: int32 = 0
        let mutable is_negative = false
        let mutable start = 0
        if (value[0] == '-') and (value.length() > 1) {
            is_negative = true
            start += 1
        }
        for c in value[start..] {
            if (c < '0') or (c > '9') {
                return (0, false)
            }
            int_value = ((int_value * 10) + (c as int32)) - '0'
        }
        if is_negative {
            int_value = -int_value
        }
        if helpers::utf16_equals_string(value, strconv::format_int((int_value as int64), 10)) {
            return ((int_value as float), true)
        }
    }
    return (0, false)
}

// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
export function inline_spreads_of_array_literals(values: [Expr]) -> [Expr] {
    let mutable results: [Expr] = nil
    _ = results
    for value in values {
        {
            let (spread, ok) = try_as<&ESpread>(value.data)
            if ok {
                {
                    let (array, ok_1) = try_as<&EArray>(spread.value.data)
                    if ok_1 {
                        for item in array.items {
                            {
                                let (_, ok_2) = try_as<&EMissing>(item.data)
                                if ok_2 {
                                    results = results.appending(Expr { loc: item.loc, data: e_undefined_shared })
                                } else {
                                    results = results.appending(item)
                                }
                            }
                        }
                        continue
                    }
                }
            }
        }
        results = results.appending(value)
    }
    return results
}

// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
export function mangle_object_spread(properties: [Property]) -> [Property] {
    let mutable result: [Property] = nil
    for property in properties {
        if property.kind == PROPERTY_SPREAD {
            when property.value_or_nil.data is {
                &EBoolean | &ENull | &EUndefined | &ENumber | &EBigInt | &ERegExp | &EFunction | &EArrow => {
                    continue
                }
                &EObject as v => {
                    for (i, p) in v.properties {
                        if (p.kind == PROPERTY_GET) or (p.kind == PROPERTY_SET) {
                            let mutable clone = *v
                            clone.properties = v.properties[i..]
                            property.value_or_nil.data = &clone
                            result = result.appending(property)
                            break
                        }
                        if (p.kind == PROPERTY_NORMAL) and not p.flags.has(PROPERTY_IS_COMPUTED) and not p.flags.has(PROPERTY_IS_METHOD) {
                            {
                                let (str, ok) = try_as<&EString>(p.key.data)
                                if ok and helpers::utf16_equals_string(str.value, "__proto__") {
                                    let mutable clone_1 = *v
                                    clone_1.properties = v.properties[i..]
                                    property.value_or_nil.data = &clone_1
                                    result = result.appending(property)
                                    break
                                }
                            }
                        }
                        result = result.appending(p)
                    }
                    continue
                }
            }
        }
        result = result.appending(property)
    }
    return result
}

// This function intentionally avoids mutating the input AST so it can be
// called after the AST has been frozen (i.e. after parsing ends).
export function mangle_if_expr(loc: logger::Loc, e: &EIf, unsupported_features: compat::JSFeature, is_unbound: (Ref) -> boolean) -> Expr {
    let mutable test = e.test
    let mutable yes = e.yes
    let mutable no = e.no
    {
        let (comma, ok) = try_as<&EBinary>(test.data)
        if ok and (comma.op == BIN_OP_COMMA) {
            return join_with_comma(comma.left, mangle_if_expr(comma.right.loc, &EIf { test: comma.right, yes: yes, no: no }, unsupported_features, is_unbound))
        }
    }
    {
        let (not__1, ok_1) = try_as<&EUnary>(test.data)
        if ok_1 and (not__1.op == UN_OP_NOT) {
            test = not__1.value
            (yes, no) = (no, yes)
        }
    }
    if values_look_the_same(yes.data, no.data) {
        if expr_can_be_removed_if_unused(test, is_unbound) {
            return yes
        }
        return join_with_comma(test, yes)
    }
    {
        let (y, ok_2) = try_as<&EBoolean>(yes.data)
        if ok_2 {
            {
                let (n, ok_3) = try_as<&EBoolean>(no.data)
                if ok_3 {
                    if y.value and not n.value {
                        return not_(not_(test))
                    }
                    if not y.value and n.value {
                        return not_(test)
                    }
                }
            }
        }
    }
    {
        let (id, ok_4) = try_as<&EIdentifier>(test.data)
        if ok_4 {
            {
                let (id2, ok_5) = try_as<&EIdentifier>(yes.data)
                if ok_5 and (id.ref == id2.ref) {
                    return join_with_left_associative_op(BIN_OP_LOGICAL_OR, test, no)
                }
            }
            {
                let (id2_1, ok_6) = try_as<&EIdentifier>(no.data)
                if ok_6 and (id.ref == id2_1.ref) {
                    return join_with_left_associative_op(BIN_OP_LOGICAL_AND, test, yes)
                }
            }
        }
    }
    {
        let (yes_if, ok_7) = try_as<&EIf>(yes.data)
        if ok_7 and values_look_the_same(yes_if.no.data, no.data) {
            return Expr { loc: loc, data: &EIf { test: join_with_left_associative_op(BIN_OP_LOGICAL_AND, test, yes_if.test), yes: yes_if.yes, no: no } }
        }
    }
    {
        let (no_if, ok_8) = try_as<&EIf>(no.data)
        if ok_8 and values_look_the_same(yes.data, no_if.yes.data) {
            return Expr { loc: loc, data: &EIf { test: join_with_left_associative_op(BIN_OP_LOGICAL_OR, test, no_if.test), yes: yes, no: no_if.no } }
        }
    }
    {
        let (comma_1, ok_9) = try_as<&EBinary>(no.data)
        if ok_9 and (comma_1.op == BIN_OP_COMMA) and values_look_the_same(yes.data, comma_1.right.data) {
            return join_with_comma(join_with_left_associative_op(BIN_OP_LOGICAL_OR, test, comma_1.left), comma_1.right)
        }
    }
    {
        let (comma_2, ok_10) = try_as<&EBinary>(yes.data)
        if ok_10 and (comma_2.op == BIN_OP_COMMA) and values_look_the_same(comma_2.right.data, no.data) {
            return join_with_comma(join_with_left_associative_op(BIN_OP_LOGICAL_AND, test, comma_2.left), comma_2.right)
        }
    }
    {
        let (binary, ok_11) = try_as<&EBinary>(yes.data)
        if ok_11 and (binary.op == BIN_OP_LOGICAL_OR) and values_look_the_same(binary.right.data, no.data) {
            return Expr { loc: loc, data: &EBinary { op: BIN_OP_LOGICAL_OR, left: join_with_left_associative_op(BIN_OP_LOGICAL_AND, test, binary.left), right: binary.right } }
        }
    }
    {
        let (binary_1, ok_12) = try_as<&EBinary>(no.data)
        if ok_12 and (binary_1.op == BIN_OP_LOGICAL_AND) and values_look_the_same(yes.data, binary_1.right.data) {
            return Expr { loc: loc, data: &EBinary { op: BIN_OP_LOGICAL_AND, left: join_with_left_associative_op(BIN_OP_LOGICAL_OR, test, binary_1.left), right: binary_1.right } }
        }
    }
    {
        let (y_1, ok_13) = try_as<&ECall>(yes.data)
        if ok_13 and (y_1.args.length() > 0) {
            {
                let (n_1, ok_14) = try_as<&ECall>(no.data)
                if ok_14 and (n_1.args.length() == y_1.args.length()) and y_1.has_same_flags_as(n_1) and values_look_the_same(y_1.target.data, n_1.target.data) {
                    if expr_can_be_removed_if_unused(test, is_unbound) and expr_can_be_removed_if_unused(y_1.target, is_unbound) {
                        let mutable same_tail_args = true
                        {
                            let (mutable i, count) = (1, y_1.args.length())
                            while i < count {
                                if not values_look_the_same(y_1.args[i].data, n_1.args[i].data) {
                                    same_tail_args = false
                                    break
                                }
                                i += 1
                            }
                        }
                        if same_tail_args {
                            let (yes_spread, yes_is_spread) = try_as<&ESpread>(y_1.args[0].data)
                            let (no_spread, no_is_spread) = try_as<&ESpread>(n_1.args[0].data)
                            if yes_is_spread and no_is_spread {
                                let temp = EIf { test: test, yes: yes_spread.value, no: no_spread.value }
                                let mutable clone = *y_1
                                clone.args = ([Expr])::with_length(0).extend(clone.args)
                                clone.args[0] = Expr { loc: loc, data: &ESpread { value: mangle_if_expr(loc, &temp, unsupported_features, is_unbound) } }
                                return Expr { loc: loc, data: &clone }
                            }
                            if not yes_is_spread and not no_is_spread {
                                let temp_1 = EIf { test: test, yes: y_1.args[0], no: n_1.args[0] }
                                let mutable clone_1 = *y_1
                                clone_1.args = ([Expr])::with_length(0).extend(clone_1.args)
                                clone_1.args[0] = mangle_if_expr(loc, &temp_1, unsupported_features, is_unbound)
                                return Expr { loc: loc, data: &clone_1 }
                            }
                        }
                    }
                }
            }
        }
    }
    {
        let (binary_2, ok_15) = try_as<&EBinary>(test.data)
        if ok_15 {
            let mutable check: Expr = Expr {}
            let mutable when_null: Expr = Expr {}
            let mutable when_non_null: Expr = Expr {}
            when binary_2.op is {
                BIN_OP_LOOSE_EQ => {
                    {
                        let (_, ok_16) = try_as<&ENull>(binary_2.right.data)
                        if ok_16 {
                            check = binary_2.left
                            when_null = yes
                            when_non_null = no
                        } else {
                            {
                                let (_, ok_17) = try_as<&ENull>(binary_2.left.data)
                                if ok_17 {
                                    check = binary_2.right
                                    when_null = yes
                                    when_non_null = no
                                }
                            }
                        }
                    }
                }
                BIN_OP_LOOSE_NE => {
                    {
                        let (_, ok_18) = try_as<&ENull>(binary_2.right.data)
                        if ok_18 {
                            check = binary_2.left
                            when_non_null = yes
                            when_null = no
                        } else {
                            {
                                let (_, ok_19) = try_as<&ENull>(binary_2.left.data)
                                if ok_19 {
                                    check = binary_2.right
                                    when_non_null = yes
                                    when_null = no
                                }
                            }
                        }
                    }
                }
            }
            if expr_can_be_removed_if_unused(check, is_unbound) {
                if not unsupported_features.has(compat::NULLISH_COALESCING) and values_look_the_same(check.data, when_non_null.data) {
                    return join_with_left_associative_op(BIN_OP_NULLISH_COALESCING, check, when_null)
                }
                if not unsupported_features.has(compat::OPTIONAL_CHAIN) {
                    {
                        let (_, ok_20) = try_as<&EUndefined>(when_null.data)
                        if ok_20 and try_to_insert_optional_chain(check, when_non_null) {
                            return when_non_null
                        }
                    }
                }
            }
        }
    }
    if (test != e.test) or (yes != e.yes) or (no != e.no) {
        return Expr { loc: loc, data: &EIf { test: test, yes: yes, no: no } }
    }
    return Expr { loc: loc, data: e }
}
