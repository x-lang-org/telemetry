module compat

export type CSSFeature = uint8

export const HEX_RGBA: CSSFeature = 1 << 0
export const INLINE_STYLE: CSSFeature = 1 << 1
export const REBECCA_PURPLE: CSSFeature = 1 << 2
// This feature includes all of the following:
// - Allow floats in rgb() and rgba()
// - hsl() can accept alpha values
// - rgb() can accept alpha values
// - Space-separated functional color notations
export const MODERN_RGB_HSL: CSSFeature = 1 << 3
export const INSET_PROPERTY: CSSFeature = 1 << 4
export const NESTING: CSSFeature = 1 << 5
export const IS_PSEUDO_CLASS: CSSFeature = 1 << 6

export let string_to_css_feature = ({string: CSSFeature}) { "hex-rgba": HEX_RGBA, "inline-style": INLINE_STYLE, "rebecca-purple": REBECCA_PURPLE, "modern-rgb-hsl": MODERN_RGB_HSL, "inset-property": INSET_PROPERTY, "nesting": NESTING, "is-pseudo-class": IS_PSEUDO_CLASS }

export function (features: CSSFeature).has(feature: CSSFeature) -> boolean {
    return (features & feature) != 0
}

export function (features: CSSFeature).apply_overrides(overrides: CSSFeature, mask: CSSFeature) -> CSSFeature {
    return (features & ~mask) | (overrides & mask)
}

let css_table = ({CSSFeature: {Engine: [VersionRange]}}) { HEX_RGBA: ({Engine: [VersionRange]}) { CHROME: ([VersionRange]) { VersionRange { start: V { major: 62, minor: 0, patch: 0 } } }, EDGE: ([VersionRange]) { VersionRange { start: V { major: 79, minor: 0, patch: 0 } } }, FIREFOX: ([VersionRange]) { VersionRange { start: V { major: 49, minor: 0, patch: 0 } } }, IOS: ([VersionRange]) { VersionRange { start: V { major: 9, minor: 3, patch: 0 } } }, OPERA: ([VersionRange]) { VersionRange { start: V { major: 49, minor: 0, patch: 0 } } }, SAFARI: ([VersionRange]) { VersionRange { start: V { major: 9, minor: 1, patch: 0 } } } }, REBECCA_PURPLE: ({Engine: [VersionRange]}) { CHROME: ([VersionRange]) { VersionRange { start: V { major: 38, minor: 0, patch: 0 } } }, EDGE: ([VersionRange]) { VersionRange { start: V { major: 12, minor: 0, patch: 0 } } }, FIREFOX: ([VersionRange]) { VersionRange { start: V { major: 33, minor: 0, patch: 0 } } }, IE: ([VersionRange]) { VersionRange { start: V { major: 11, minor: 0, patch: 0 } } }, IOS: ([VersionRange]) { VersionRange { start: V { major: 8, minor: 0, patch: 0 } } }, OPERA: ([VersionRange]) { VersionRange { start: V { major: 25, minor: 0, patch: 0 } } }, SAFARI: ([VersionRange]) { VersionRange { start: V { major: 9, minor: 0, patch: 0 } } } }, MODERN_RGB_HSL: ({Engine: [VersionRange]}) { CHROME: ([VersionRange]) { VersionRange { start: V { major: 66, minor: 0, patch: 0 } } }, EDGE: ([VersionRange]) { VersionRange { start: V { major: 79, minor: 0, patch: 0 } } }, FIREFOX: ([VersionRange]) { VersionRange { start: V { major: 52, minor: 0, patch: 0 } } }, IOS: ([VersionRange]) { VersionRange { start: V { major: 12, minor: 2, patch: 0 } } }, OPERA: ([VersionRange]) { VersionRange { start: V { major: 53, minor: 0, patch: 0 } } }, SAFARI: ([VersionRange]) { VersionRange { start: V { major: 12, minor: 1, patch: 0 } } } }, INSET_PROPERTY: ({Engine: [VersionRange]}) { CHROME: ([VersionRange]) { VersionRange { start: V { major: 87, minor: 0, patch: 0 } } }, EDGE: ([VersionRange]) { VersionRange { start: V { major: 87, minor: 0, patch: 0 } } }, FIREFOX: ([VersionRange]) { VersionRange { start: V { major: 66, minor: 0, patch: 0 } } }, IOS: ([VersionRange]) { VersionRange { start: V { major: 14, minor: 5, patch: 0 } } }, OPERA: ([VersionRange]) { VersionRange { start: V { major: 73, minor: 0, patch: 0 } } }, SAFARI: ([VersionRange]) { VersionRange { start: V { major: 14, minor: 1, patch: 0 } } } }, NESTING: ({Engine: [VersionRange]}) { CHROME: ([VersionRange]) { VersionRange { start: V { major: 112, minor: 0, patch: 0 } } } }, IS_PSEUDO_CLASS: ({Engine: [VersionRange]}) { CHROME: ([VersionRange]) { VersionRange { start: V { major: 88, minor: 0, patch: 0 } } }, EDGE: ([VersionRange]) { VersionRange { start: V { major: 88, minor: 0, patch: 0 } } }, FIREFOX: ([VersionRange]) { VersionRange { start: V { major: 78, minor: 0, patch: 0 } } }, IOS: ([VersionRange]) { VersionRange { start: V { major: 14, minor: 0, patch: 0 } } }, OPERA: ([VersionRange]) { VersionRange { start: V { major: 75, minor: 0, patch: 0 } } }, SAFARI: ([VersionRange]) { VersionRange { start: V { major: 14, minor: 0, patch: 0 } } } } }

// Return all features that are not available in at least one environment
export function unsupported_css_features(constraints: {Engine: [integer]}) -> CSSFeature {
    let mutable unsupported: CSSFeature = 0
    _ = unsupported
    for (feature, engines) in css_table {
        if feature == INLINE_STYLE {
            continue
        }
        for (engine, version) in constraints {
            if (engine == ES) or (engine == NODE) {
                continue
            }
            {
                let (version_ranges, ok) = engines[engine]
                if not ok or not is_version_supported(version_ranges, version) {
                    unsupported |= feature
                }
            }
        }
    }
    return unsupported
}
