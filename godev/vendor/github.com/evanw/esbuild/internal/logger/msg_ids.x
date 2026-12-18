module logger

// Most non-error log messages are given a message ID that can be used to set
// the log level for that message. Errors do not get a message ID because you
// cannot turn errors into non-errors (otherwise the build would incorrectly
// succeed). Some internal log messages do not get a message ID because they
// are part of verbose and/or internal debugging output. These messages use
// "MsgID_None" instead.
export alias MsgID = uint8

export const MSG_ID_NONE: MsgID = 0
// JavaScript
export const MSG_ID_JS_ASSERT_TYPE_JSON: MsgID = 1
export const MSG_ID_JS_ASSIGN_TO_CONSTANT: MsgID = 2
export const MSG_ID_JS_ASSIGN_TO_DEFINE: MsgID = 3
export const MSG_ID_JS_ASSIGN_TO_IMPORT: MsgID = 4
export const MSG_ID_JS_CALL_IMPORT_NAMESPACE: MsgID = 5
export const MSG_ID_JS_COMMON_JS_VARIABLE_IN_ESM: MsgID = 6
export const MSG_ID_JS_DELETE_SUPER_PROPERTY: MsgID = 7
export const MSG_ID_JS_DIRECT_EVAL: MsgID = 8
export const MSG_ID_JS_DUPLICATE_CASE: MsgID = 9
export const MSG_ID_JS_DUPLICATE_OBJECT_KEY: MsgID = 10
export const MSG_ID_JS_EMPTY_IMPORT_META: MsgID = 11
export const MSG_ID_JS_EQUALS_NAN: MsgID = 12
export const MSG_ID_JS_EQUALS_NEGATIVE_ZERO: MsgID = 13
export const MSG_ID_JS_EQUALS_NEW_OBJECT: MsgID = 14
export const MSG_ID_JS_HTML_COMMENT_IN_JS: MsgID = 15
export const MSG_ID_JS_IMPOSSIBLE_TYPEOF: MsgID = 16
export const MSG_ID_JS_INDIRECT_REQUIRE: MsgID = 17
export const MSG_ID_JS_PRIVATE_NAME_WILL_THROW: MsgID = 18
export const MSG_ID_JS_SEMICOLON_AFTER_RETURN: MsgID = 19
export const MSG_ID_JS_SUSPICIOUS_BOOLEAN_NOT: MsgID = 20
export const MSG_ID_JS_SUSPICIOUS_DEFINE: MsgID = 21
export const MSG_ID_JS_THIS_IS_UNDEFINED_IN_ESM: MsgID = 22
export const MSG_ID_JS_UNSUPPORTED_DYNAMIC_IMPORT: MsgID = 23
export const MSG_ID_JS_UNSUPPORTED_JSX_COMMENT: MsgID = 24
export const MSG_ID_JS_UNSUPPORTED_REG_EXP: MsgID = 25
export const MSG_ID_JS_UNSUPPORTED_REQUIRE_CALL: MsgID = 26
// CSS
export const MSG_ID_CSS_CSS_SYNTAX_ERROR: MsgID = 27
export const MSG_ID_CSS_INVALID_AT_CHARSET: MsgID = 28
export const MSG_ID_CSS_INVALID_AT_IMPORT: MsgID = 29
export const MSG_ID_CSS_INVALID_AT_LAYER: MsgID = 30
export const MSG_ID_CSS_INVALID_CALC: MsgID = 31
export const MSG_ID_CSS_JS_COMMENT_IN_CSS: MsgID = 32
export const MSG_ID_CSS_UNSUPPORTED_AT_CHARSET: MsgID = 33
export const MSG_ID_CSS_UNSUPPORTED_AT_NAMESPACE: MsgID = 34
export const MSG_ID_CSS_UNSUPPORTED_CSS_PROPERTY: MsgID = 35
export const MSG_ID_CSS_UNSUPPORTED_CSS_NESTING: MsgID = 36
// Bundler
export const MSG_ID_BUNDLER_AMBIGUOUS_REEXPORT: MsgID = 37
export const MSG_ID_BUNDLER_DIFFERENT_PATH_CASE: MsgID = 38
export const MSG_ID_BUNDLER_IGNORED_BARE_IMPORT: MsgID = 39
export const MSG_ID_BUNDLER_IGNORED_DYNAMIC_IMPORT: MsgID = 40
export const MSG_ID_BUNDLER_IMPORT_IS_UNDEFINED: MsgID = 41
export const MSG_ID_BUNDLER_REQUIRE_RESOLVE_NOT_EXTERNAL: MsgID = 42
// Source maps
export const MSG_ID_SOURCE_MAP_INVALID_SOURCE_MAPPINGS: MsgID = 43
export const MSG_ID_SOURCE_MAP_SECTIONS_IN_SOURCE_MAP: MsgID = 44
export const MSG_ID_SOURCE_MAP_MISSING_SOURCE_MAP: MsgID = 45
export const MSG_ID_SOURCE_MAP_UNSUPPORTED_SOURCE_MAP_COMMENT: MsgID = 46
// package.json
export const MSG_ID_PACKAGE_JSON_FIRST: MsgID = 47
export const MSG_ID_PACKAGE_JSON_INVALID_BROWSER: MsgID = 48
export const MSG_ID_PACKAGE_JSON_INVALID_IMPORTS_OR_EXPORTS: MsgID = 49
export const MSG_ID_PACKAGE_JSON_INVALID_SIDE_EFFECTS: MsgID = 50
export const MSG_ID_PACKAGE_JSON_INVALID_TYPE: MsgID = 51
export const MSG_ID_PACKAGE_JSON_LAST: MsgID = 52
// tsconfig.json
export const MSG_ID_TSCONFIG_JSON_FIRST: MsgID = 53
export const MSG_ID_TSCONFIG_JSON_CYCLE: MsgID = 54
export const MSG_ID_TSCONFIG_JSON_INVALID_IMPORTS_NOT_USED_AS_VALUES: MsgID = 55
export const MSG_ID_TSCONFIG_JSON_INVALID_JSX: MsgID = 56
export const MSG_ID_TSCONFIG_JSON_INVALID_MODULE_SUFFIXES: MsgID = 57
export const MSG_ID_TSCONFIG_JSON_INVALID_PATHS: MsgID = 58
export const MSG_ID_TSCONFIG_JSON_INVALID_TARGET: MsgID = 59
export const MSG_ID_TSCONFIG_JSON_MISSING: MsgID = 60
export const MSG_ID_TSCONFIG_JSON_LAST: MsgID = 61
export const MSG_ID_END: MsgID = 62

export function string_to_msg_i_ds(str: string, log_level: LogLevel, mutable overrides: {MsgID: LogLevel}) {
    when str is {
        "assert-type-json" => {
            overrides[MSG_ID_JS_ASSERT_TYPE_JSON] = log_level
        }
        "assign-to-constant" => {
            overrides[MSG_ID_JS_ASSIGN_TO_CONSTANT] = log_level
        }
        "assign-to-define" => {
            overrides[MSG_ID_JS_ASSIGN_TO_DEFINE] = log_level
        }
        "assign-to-import" => {
            overrides[MSG_ID_JS_ASSIGN_TO_IMPORT] = log_level
        }
        "call-import-namespace" => {
            overrides[MSG_ID_JS_CALL_IMPORT_NAMESPACE] = log_level
        }
        "commonjs-variable-in-esm" => {
            overrides[MSG_ID_JS_COMMON_JS_VARIABLE_IN_ESM] = log_level
        }
        "delete-super-property" => {
            overrides[MSG_ID_JS_DELETE_SUPER_PROPERTY] = log_level
        }
        "direct-eval" => {
            overrides[MSG_ID_JS_DIRECT_EVAL] = log_level
        }
        "duplicate-case" => {
            overrides[MSG_ID_JS_DUPLICATE_CASE] = log_level
        }
        "duplicate-object-key" => {
            overrides[MSG_ID_JS_DUPLICATE_OBJECT_KEY] = log_level
        }
        "empty-import-meta" => {
            overrides[MSG_ID_JS_EMPTY_IMPORT_META] = log_level
        }
        "equals-nan" => {
            overrides[MSG_ID_JS_EQUALS_NAN] = log_level
        }
        "equals-negative-zero" => {
            overrides[MSG_ID_JS_EQUALS_NEGATIVE_ZERO] = log_level
        }
        "equals-new-object" => {
            overrides[MSG_ID_JS_EQUALS_NEW_OBJECT] = log_level
        }
        "html-comment-in-js" => {
            overrides[MSG_ID_JS_HTML_COMMENT_IN_JS] = log_level
        }
        "impossible-typeof" => {
            overrides[MSG_ID_JS_IMPOSSIBLE_TYPEOF] = log_level
        }
        "indirect-require" => {
            overrides[MSG_ID_JS_INDIRECT_REQUIRE] = log_level
        }
        "private-name-will-throw" => {
            overrides[MSG_ID_JS_PRIVATE_NAME_WILL_THROW] = log_level
        }
        "semicolon-after-return" => {
            overrides[MSG_ID_JS_SEMICOLON_AFTER_RETURN] = log_level
        }
        "suspicious-boolean-not" => {
            overrides[MSG_ID_JS_SUSPICIOUS_BOOLEAN_NOT] = log_level
        }
        "suspicious-define" => {
            overrides[MSG_ID_JS_SUSPICIOUS_DEFINE] = log_level
        }
        "this-is-undefined-in-esm" => {
            overrides[MSG_ID_JS_THIS_IS_UNDEFINED_IN_ESM] = log_level
        }
        "unsupported-dynamic-import" => {
            overrides[MSG_ID_JS_UNSUPPORTED_DYNAMIC_IMPORT] = log_level
        }
        "unsupported-jsx-comment" => {
            overrides[MSG_ID_JS_UNSUPPORTED_JSX_COMMENT] = log_level
        }
        "unsupported-regexp" => {
            overrides[MSG_ID_JS_UNSUPPORTED_REG_EXP] = log_level
        }
        "unsupported-require-call" => {
            overrides[MSG_ID_JS_UNSUPPORTED_REQUIRE_CALL] = log_level
        }
        "css-syntax-error" => {
            overrides[MSG_ID_CSS_CSS_SYNTAX_ERROR] = log_level
        }
        "invalid-@charset" => {
            overrides[MSG_ID_CSS_INVALID_AT_CHARSET] = log_level
        }
        "invalid-@import" => {
            overrides[MSG_ID_CSS_INVALID_AT_IMPORT] = log_level
        }
        "invalid-@layer" => {
            overrides[MSG_ID_CSS_INVALID_AT_LAYER] = log_level
        }
        "invalid-calc" => {
            overrides[MSG_ID_CSS_INVALID_CALC] = log_level
        }
        "js-comment-in-css" => {
            overrides[MSG_ID_CSS_JS_COMMENT_IN_CSS] = log_level
        }
        "unsupported-@charset" => {
            overrides[MSG_ID_CSS_UNSUPPORTED_AT_CHARSET] = log_level
        }
        "unsupported-@namespace" => {
            overrides[MSG_ID_CSS_UNSUPPORTED_AT_NAMESPACE] = log_level
        }
        "unsupported-css-property" => {
            overrides[MSG_ID_CSS_UNSUPPORTED_CSS_PROPERTY] = log_level
        }
        "unsupported-css-nesting" => {
            overrides[MSG_ID_CSS_UNSUPPORTED_CSS_NESTING] = log_level
        }
        "ambiguous-reexport" => {
            overrides[MSG_ID_BUNDLER_AMBIGUOUS_REEXPORT] = log_level
        }
        "different-path-case" => {
            overrides[MSG_ID_BUNDLER_DIFFERENT_PATH_CASE] = log_level
        }
        "ignored-bare-import" => {
            overrides[MSG_ID_BUNDLER_IGNORED_BARE_IMPORT] = log_level
        }
        "ignored-dynamic-import" => {
            overrides[MSG_ID_BUNDLER_IGNORED_DYNAMIC_IMPORT] = log_level
        }
        "import-is-undefined" => {
            overrides[MSG_ID_BUNDLER_IMPORT_IS_UNDEFINED] = log_level
        }
        "require-resolve-not-external" => {
            overrides[MSG_ID_BUNDLER_REQUIRE_RESOLVE_NOT_EXTERNAL] = log_level
        }
        "invalid-source-mappings" => {
            overrides[MSG_ID_SOURCE_MAP_INVALID_SOURCE_MAPPINGS] = log_level
        }
        "sections-in-source-map" => {
            overrides[MSG_ID_SOURCE_MAP_SECTIONS_IN_SOURCE_MAP] = log_level
        }
        "missing-source-map" => {
            overrides[MSG_ID_SOURCE_MAP_MISSING_SOURCE_MAP] = log_level
        }
        "unsupported-source-map-comment" => {
            overrides[MSG_ID_SOURCE_MAP_UNSUPPORTED_SOURCE_MAP_COMMENT] = log_level
        }
        "package.json" => {
            {
                let mutable i = MSG_ID_PACKAGE_JSON_FIRST
                while i <= MSG_ID_PACKAGE_JSON_LAST {
                    overrides[i] = log_level
                    i += 1
                }
            }
        }
        "tsconfig.json" => {
            {
                let mutable i_1 = MSG_ID_TSCONFIG_JSON_FIRST
                while i_1 <= MSG_ID_TSCONFIG_JSON_LAST {
                    overrides[i_1] = log_level
                    i_1 += 1
                }
            }
        }
        _ => {
        }
    }
}

export function msg_id_to_string(id: MsgID) -> string {
    when id is {
        MSG_ID_JS_ASSERT_TYPE_JSON => {
            return "assert-type-json"
        }
        MSG_ID_JS_ASSIGN_TO_CONSTANT => {
            return "assign-to-constant"
        }
        MSG_ID_JS_ASSIGN_TO_DEFINE => {
            return "assign-to-define"
        }
        MSG_ID_JS_ASSIGN_TO_IMPORT => {
            return "assign-to-import"
        }
        MSG_ID_JS_CALL_IMPORT_NAMESPACE => {
            return "call-import-namespace"
        }
        MSG_ID_JS_COMMON_JS_VARIABLE_IN_ESM => {
            return "commonjs-variable-in-esm"
        }
        MSG_ID_JS_DELETE_SUPER_PROPERTY => {
            return "delete-super-property"
        }
        MSG_ID_JS_DIRECT_EVAL => {
            return "direct-eval"
        }
        MSG_ID_JS_DUPLICATE_CASE => {
            return "duplicate-case"
        }
        MSG_ID_JS_DUPLICATE_OBJECT_KEY => {
            return "duplicate-object-key"
        }
        MSG_ID_JS_EMPTY_IMPORT_META => {
            return "empty-import-meta"
        }
        MSG_ID_JS_EQUALS_NAN => {
            return "equals-nan"
        }
        MSG_ID_JS_EQUALS_NEGATIVE_ZERO => {
            return "equals-negative-zero"
        }
        MSG_ID_JS_EQUALS_NEW_OBJECT => {
            return "equals-new-object"
        }
        MSG_ID_JS_HTML_COMMENT_IN_JS => {
            return "html-comment-in-js"
        }
        MSG_ID_JS_IMPOSSIBLE_TYPEOF => {
            return "impossible-typeof"
        }
        MSG_ID_JS_INDIRECT_REQUIRE => {
            return "indirect-require"
        }
        MSG_ID_JS_PRIVATE_NAME_WILL_THROW => {
            return "private-name-will-throw"
        }
        MSG_ID_JS_SEMICOLON_AFTER_RETURN => {
            return "semicolon-after-return"
        }
        MSG_ID_JS_SUSPICIOUS_BOOLEAN_NOT => {
            return "suspicious-boolean-not"
        }
        MSG_ID_JS_SUSPICIOUS_DEFINE => {
            return "suspicious-define"
        }
        MSG_ID_JS_THIS_IS_UNDEFINED_IN_ESM => {
            return "this-is-undefined-in-esm"
        }
        MSG_ID_JS_UNSUPPORTED_DYNAMIC_IMPORT => {
            return "unsupported-dynamic-import"
        }
        MSG_ID_JS_UNSUPPORTED_JSX_COMMENT => {
            return "unsupported-jsx-comment"
        }
        MSG_ID_JS_UNSUPPORTED_REG_EXP => {
            return "unsupported-regexp"
        }
        MSG_ID_JS_UNSUPPORTED_REQUIRE_CALL => {
            return "unsupported-require-call"
        }
        MSG_ID_CSS_CSS_SYNTAX_ERROR => {
            return "css-syntax-error"
        }
        MSG_ID_CSS_INVALID_AT_CHARSET => {
            return "invalid-@charset"
        }
        MSG_ID_CSS_INVALID_AT_IMPORT => {
            return "invalid-@import"
        }
        MSG_ID_CSS_INVALID_AT_LAYER => {
            return "invalid-@layer"
        }
        MSG_ID_CSS_INVALID_CALC => {
            return "invalid-calc"
        }
        MSG_ID_CSS_JS_COMMENT_IN_CSS => {
            return "js-comment-in-css"
        }
        MSG_ID_CSS_UNSUPPORTED_AT_CHARSET => {
            return "unsupported-@charset"
        }
        MSG_ID_CSS_UNSUPPORTED_AT_NAMESPACE => {
            return "unsupported-@namespace"
        }
        MSG_ID_CSS_UNSUPPORTED_CSS_PROPERTY => {
            return "unsupported-css-property"
        }
        MSG_ID_CSS_UNSUPPORTED_CSS_NESTING => {
            return "unsupported-css-nesting"
        }
        MSG_ID_BUNDLER_AMBIGUOUS_REEXPORT => {
            return "ambiguous-reexport"
        }
        MSG_ID_BUNDLER_DIFFERENT_PATH_CASE => {
            return "different-path-case"
        }
        MSG_ID_BUNDLER_IGNORED_BARE_IMPORT => {
            return "ignored-bare-import"
        }
        MSG_ID_BUNDLER_IGNORED_DYNAMIC_IMPORT => {
            return "ignored-dynamic-import"
        }
        MSG_ID_BUNDLER_IMPORT_IS_UNDEFINED => {
            return "import-is-undefined"
        }
        MSG_ID_BUNDLER_REQUIRE_RESOLVE_NOT_EXTERNAL => {
            return "require-resolve-not-external"
        }
        MSG_ID_SOURCE_MAP_INVALID_SOURCE_MAPPINGS => {
            return "invalid-source-mappings"
        }
        MSG_ID_SOURCE_MAP_SECTIONS_IN_SOURCE_MAP => {
            return "sections-in-source-map"
        }
        MSG_ID_SOURCE_MAP_MISSING_SOURCE_MAP => {
            return "missing-source-map"
        }
        MSG_ID_SOURCE_MAP_UNSUPPORTED_SOURCE_MAP_COMMENT => {
            return "unsupported-source-map-comment"
        }
        _ => {
            if (id >= MSG_ID_PACKAGE_JSON_FIRST) and (id <= MSG_ID_PACKAGE_JSON_LAST) {
                return "package.json"
            }
            if (id >= MSG_ID_TSCONFIG_JSON_FIRST) and (id <= MSG_ID_TSCONFIG_JSON_LAST) {
                return "tsconfig.json"
            }
        }
    }
    return ""
}

// Some message IDs are more diverse internally than externally (in case we
// want to expand the set of them later on). So just map these to the largest
// one arbitrarily since you can't tell the difference externally anyway.
export function string_to_maximum_msg_id(id: string) -> MsgID {
    let overrides = ({MsgID: LogLevel})::new()
    let mutable max_id = MSG_ID_NONE
    string_to_msg_i_ds(id, LEVEL_INFO, overrides)
    for (id_1, _) in overrides {
        if id_1 > max_id {
            max_id = id_1
        }
    }
    return max_id
}
