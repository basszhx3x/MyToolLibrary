#if canImport(UIKit)
import Foundation

// MARK: - 对标 QMUI 的 NSString 扩展（计数与安全截断）
// 用于 ChimpionTextField / ChimpionTextView 的 maximumTextLength 实现。

public extension String {
    /// 等价于 QMUI 的 qmui_lengthWhenCountingNonASCIICharacterAsTwo：
    /// ASCII 字符计 1，其余（中文、emoji 等）按 UTF-16 code unit 计 2。
    var chimpion_lengthWhenCountingNonASCIICharacterAsTwo: Int {
        var length = 0
        for unit in utf16 {
            length += unit < 128 ? 1 : 2
        }
        return length
    }

    /// 等价于 QMUI 的 qmui_substringAvoidBreakingUpCharacterSequencesFromIndex:lessValue:countingNonASCIICharacterAsTwo:
    func chimpion_substringAvoidBreakingUpCharacterSequences(fromIndex index: Int,
                                                            lessValue: Bool,
                                                            countingNonASCIICharacterAsTwo: Bool) -> String {
        let length = countingNonASCIICharacterAsTwo ? chimpion_lengthWhenCountingNonASCIICharacterAsTwo : utf16.count
        if index >= length { return "" }
        var idx = countingNonASCIICharacterAsTwo ? chimpion_transformIndexToDefaultMode(index) : index
        let ns = self as NSString
        let range = ns.rangeOfComposedCharacterSequence(at: idx)
        idx = range.length == 1 ? idx : (lessValue ? NSMaxRange(range) : range.location)
        return ns.substring(from: idx)
    }

    /// 等价于 QMUI 的 qmui_substringAvoidBreakingUpCharacterSequencesToIndex:lessValue:countingNonASCIICharacterAsTwo:
    func chimpion_substringAvoidBreakingUpCharacterSequences(toIndex index: Int,
                                                          lessValue: Bool,
                                                          countingNonASCIICharacterAsTwo: Bool) -> String {
        let length = countingNonASCIICharacterAsTwo ? chimpion_lengthWhenCountingNonASCIICharacterAsTwo : utf16.count
        if index <= 0 || index > length { return "" }
        if index == length { return self }
        var idx = countingNonASCIICharacterAsTwo ? chimpion_transformIndexToDefaultMode(index) : index
        let ns = self as NSString
        let range = ns.rangeOfComposedCharacterSequence(at: idx)
        idx = range.length == 1 ? idx : (lessValue ? range.location : NSMaxRange(range))
        return ns.substring(to: idx)
    }

    /// 等价于 QMUI 的 qmui_substringAvoidBreakingUpCharacterSequencesWithRange:lessValue:countingNonASCIICharacterAsTwo:
    func chimpion_substringAvoidBreakingUpCharacterSequences(withRange range: NSRange,
                                                           lessValue: Bool,
                                                           countingNonASCIICharacterAsTwo: Bool) -> String {
        let length = countingNonASCIICharacterAsTwo ? chimpion_lengthWhenCountingNonASCIICharacterAsTwo : utf16.count
        if NSMaxRange(range) > length { return "" }
        let workRange = countingNonASCIICharacterAsTwo
            ? chimpion_transformRangeToDefaultMode(range, lessValue: lessValue)
            : range
        if workRange.location == NSNotFound { return "" }
        let ns = self as NSString
        let sequenceRange = lessValue
            ? chimpion_downRoundRangeOfComposedCharacterSequences(workRange)
            : ns.rangeOfComposedCharacterSequences(for: workRange)
        return ns.substring(with: sequenceRange)
    }

    // MARK: Private

    private func chimpion_transformIndexToDefaultMode(_ index: Int) -> Int {
        var strlength = 0
        let ns = self as NSString
        for i in 0 ..< ns.length {
            let character = ns.character(at: i)
            strlength += character < 128 ? 1 : 2
            if strlength >= index + 1 { return i }
        }
        return 0
    }

    private func chimpion_transformRangeToDefaultMode(_ range: NSRange, lessValue: Bool) -> NSRange {
        var strlength = 0
        var resultRange = NSRange(location: NSNotFound, length: 0)
        let ns = self as NSString
        for i in 0 ..< ns.length {
            let character = ns.character(at: i)
            let ascii = character < 128
            strlength += ascii ? 1 : 2
            if (lessValue && ascii && strlength >= range.location + 1)
                || (lessValue && !ascii && strlength > range.location + 1)
                || (!lessValue && strlength >= range.location + 1) {
                if resultRange.location == NSNotFound {
                    resultRange.location = i
                }
                if range.length > 0 && strlength >= NSMaxRange(range) {
                    resultRange.length = i - resultRange.location
                    if lessValue && strlength == NSMaxRange(range) {
                        resultRange.length += 1
                    } else if !lessValue {
                        resultRange.length += 1
                    }
                    return resultRange
                }
            }
        }
        return resultRange
    }

    private func chimpion_downRoundRangeOfComposedCharacterSequences(_ range: NSRange) -> NSRange {
        guard range.length > 0 else { return range }
        let ns = self as NSString
        let systemRange = ns.rangeOfComposedCharacterSequences(for: range)
        if NSEqualRanges(range, systemRange) { return range }
        var result = systemRange
        if range.location > systemRange.location {
            let beginRange = ns.rangeOfComposedCharacterSequence(at: range.location)
            result.location = NSMaxRange(beginRange)
            result.length -= beginRange.length
        }
        if NSMaxRange(range) < NSMaxRange(systemRange) {
            let endRange = ns.rangeOfComposedCharacterSequence(at: NSMaxRange(range) - 1)
            if result.length >= endRange.length {
                result.length -= endRange.length
            } else {
                result.length = 0
            }
        }
        return result
    }
}
#endif
