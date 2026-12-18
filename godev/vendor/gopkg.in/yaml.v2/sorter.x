module yaml

import reflect
import unicode

type KeyList = [reflect::Value]

export function (l: KeyList).len() -> integer {
    return l.length()
}

export function (mutable l: KeyList).swap(i: integer, j: integer) {
    (l[i], l[j]) = (l[j], l[i])
}

export function (l: KeyList).less(mutable i: integer, mutable j: integer) -> boolean {
    let mutable a = l[i]
    let mutable b = l[j]
    let mutable ak = a.kind()
    let mutable bk = b.kind()
    while ((ak == reflect::INTERFACE) or (ak == reflect::PTR)) and not a.is_nil() {
        a = a.elem()
        ak = a.kind()
    }
    while ((bk == reflect::INTERFACE) or (bk == reflect::PTR)) and not b.is_nil() {
        b = b.elem()
        bk = b.kind()
    }
    let (af, aok) = key_float(a)
    let (bf, bok) = key_float(b)
    if aok and bok {
        if af != bf {
            return af < bf
        }
        if ak != bk {
            return ak < bk
        }
        return num_less(a, b)
    }
    if (ak != reflect::STRING) or (bk != reflect::STRING) {
        return ak < bk
    }
    let (ar, br) = ((a.string() as [character]), (b.string() as [character]))
    {
        let mutable i_1 = 0
        while (i_1 < ar.length()) and (i_1 < br.length()) {
            if ar[i_1] == br[i_1] {
                i_1 += 1
                continue
            }
            let al = unicode::is_letter(ar[i_1])
            let bl = unicode::is_letter(br[i_1])
            if al and bl {
                return ar[i_1] < br[i_1]
            }
            if al or bl {
                return bl
            }
            let mutable ai: integer = 0
            let mutable bi: integer = 0
            let mutable an: int64 = 0
            let mutable bn: int64 = 0
            if (ar[i_1] == '0') or (br[i_1] == '0') {
                {
                    let mutable j_1 = i_1 - 1
                    while (j_1 >= 0) and unicode::is_digit(ar[j_1]) {
                        if ar[j_1] != '0' {
                            an = 1
                            bn = 1
                            break
                        }
                        j_1 -= 1
                    }
                }
            }
            {
                ai = i_1
                while (ai < ar.length()) and unicode::is_digit(ar[ai]) {
                    an = (an * 10) + ((ar[ai] - '0') as int64)
                    ai += 1
                }
            }
            {
                bi = i_1
                while (bi < br.length()) and unicode::is_digit(br[bi]) {
                    bn = (bn * 10) + ((br[bi] - '0') as int64)
                    bi += 1
                }
            }
            if an != bn {
                return an < bn
            }
            if ai != bi {
                return ai < bi
            }
            return ar[i_1] < br[i_1]
            i_1 += 1
        }
    }
    return ar.length() < br.length()
}

// keyFloat returns a float value for v if it is a number/bool
// and whether it is a number/bool or not.
function key_float(v: reflect::Value) -> (float, boolean) {
    when v.kind() is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return ((v.int() as float), true)
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            return (v.float(), true)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return ((v.uint() as float), true)
        }
        reflect::BOOL => {
            if v.bool() {
                return (1, true)
            }
            return (0, true)
        }
    }
    return (0, false)
}

// numLess returns whether a < b.
// a and b must necessarily have the same kind.
function num_less(a: reflect::Value, b: reflect::Value) -> boolean {
    when a.kind() is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return a.int() < b.int()
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            return a.float() < b.float()
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return a.uint() < b.uint()
        }
        reflect::BOOL => {
            return not a.bool() and b.bool()
        }
    }
    panic("not a number")
}
