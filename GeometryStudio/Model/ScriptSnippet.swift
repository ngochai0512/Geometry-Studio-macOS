// Script completion: helpers for the `<#…#>` placeholders templates insert.

import Foundation

/// Helpers for the `<#…#>` argument placeholders template completion inserts.
enum ScriptSnippet {

    /// Returns every placeholder range in `text`, in order.
    static func placeholderRanges(in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var search = text.startIndex
        while let open = text.range(of: "<#", range: search..<text.endIndex),
              let close = text.range(of: "#>", range: open.upperBound..<text.endIndex) {
            ranges.append(open.lowerBound..<close.upperBound)
            search = close.upperBound
        }
        return ranges
    }

    /// Reports whether `text` holds a placeholder waiting to be filled.
    static func hasPlaceholder(_ text: String) -> Bool {
        !placeholderRanges(in: text).isEmpty
    }

    /// Returns the range of the line containing `index`, without its newline.
    static func lineRange(in text: String,
                          containing index: String.Index) -> Range<String.Index> {
        let start = text[..<index].lastIndex(of: "\n")
            .map { text.index(after: $0) } ?? text.startIndex
        let end = text[index...].firstIndex(of: "\n") ?? text.endIndex
        return start..<end
    }

    /// Returns the UTF-16 offset just after the leading `#` comment lines,
    /// where a new command can be typed when the editor first opens.
    static func offsetAfterLeadingComments(in text: String) -> Int {
        var offset = 0
        var index = text.startIndex
        while index < text.endIndex {
            let lineEnd = text[index...].firstIndex(of: "\n") ?? text.endIndex
            let line = text[index..<lineEnd]
                .trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("#") else {
                break
            }
            if lineEnd < text.endIndex {
                index = text.index(after: lineEnd)
                offset = text.utf16.distance(from: text.startIndex, to: index)
            } else {
                return text.utf16.count
            }
        }
        return offset
    }

    /// Returns the selection for Tab (forward) or Shift-Tab (backward) through
    /// the placeholders on the selection's line, or nil when there is no next
    /// placeholder or the caret already sits at the end of the line.
    static func nextPlaceholderSelection(in text: String, selection: NSRange,
                                         forward: Bool) -> NSRange? {
        guard let line = linePlaceholders(in: text, selection: selection) else {
            return nil
        }
        if forward {
            let end = selection.location + selection.length
            if let next = line.placeholders.first(where: { $0.ns.location >= end }) {
                return next.ns
            }
            if selection.location == line.lineEnd, selection.length == 0 {
                return nil
            }
            return NSRange(location: line.lineEnd, length: 0)
        }
        return line.placeholders.last(where: { $0.ns.location < selection.location })?.ns
    }

    /// Returns the caret position that finishes an active snippet on the
    /// selection's line, or nil when no placeholder remains there or the caret
    /// already sits at the end of the line.
    static func snippetEndSelection(in text: String, selection: NSRange) -> NSRange? {
        guard let line = linePlaceholders(in: text, selection: selection) else {
            return nil
        }
        if selection.length == 0, selection.location == line.lineEnd {
            return nil
        }
        return NSRange(location: line.lineEnd, length: 0)
    }

    /// A placeholder and its UTF-16 range in the string.
    private typealias PositionedPlaceholder = (range: Range<String.Index>, ns: NSRange)

    /// Returns the placeholders on the selection's line and that line's UTF-16
    /// end offset, or nil when the selection is invalid or has none.
    private static func linePlaceholders(
        in text: String,
        selection: NSRange
    ) -> (placeholders: [PositionedPlaceholder], lineEnd: Int)? {
        guard selection.location >= 0,
              selection.location + selection.length <= text.utf16.count else {
            return nil
        }
        let caret = String.Index(utf16Offset: selection.location, in: text)
        let line = lineRange(in: text, containing: caret)
        let placeholders = placeholderRanges(in: text)
            .filter { $0.lowerBound >= line.lowerBound && $0.upperBound <= line.upperBound }
        guard !placeholders.isEmpty else {
            return nil
        }
        let lineEnd = text.utf16.distance(from: text.startIndex, to: line.upperBound)
        return (placeholders.map { ($0, NSRange($0, in: text)) }, lineEnd)
    }
}
