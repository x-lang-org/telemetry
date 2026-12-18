module helpers

import unicode.utf8

export struct TypoDetector {
    one_char_typos: {string: string},
}

export function make_typo_detector(valid: [string]) -> TypoDetector {
    let mutable detector = TypoDetector { one_char_typos: ({string: string})::new() }
    for correct in valid {
        if correct.length() > 3 {
            for (i, ch) in correct {
                detector.one_char_typos[correct[..<i] + correct[i + utf8::rune_len(ch)..]] = correct
            }
        }
    }
    return detector
}

export function (detector: TypoDetector).maybe_correct_typo(typo: string) -> (string, boolean) {
    {
        let (corrected, ok) = detector.one_char_typos[typo]
        if ok {
            return (corrected, true)
        }
    }
    for (i, ch) in typo {
        {
            let (corrected_1, ok_1) = detector.one_char_typos[typo[..<i] + typo[i + utf8::rune_len(ch)..]]
            if ok_1 {
                return (corrected_1, true)
            }
        }
    }
    return ("", false)
}
