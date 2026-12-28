// Hot text: resolving {{name}} tokens in captions to live values.

import Foundation

extension GeometryEval {

    // MARK: - hot text

    /// Resolves `{{name}}` tokens in a caption to the live value of the
    /// measurement, calculation, parameter or angle that carries that name.
    /// Unknown tokens stay as typed, so a half-written caption keeps its text.
    mutating func resolveHotText(_ text: String) -> String {
        guard text.contains("{{") else {
            return text
        }
        var result = ""
        var rest = Substring(text)
        while let open = rest.range(of: "{{") {
            result += rest[..<open.lowerBound]
            let after = rest[open.upperBound...]
            guard let close = after.range(of: "}}") else {
                result += "{{" + after
                return result
            }
            let name = after[..<close.lowerBound].trimmingCharacters(in: .whitespaces)
            if let value = hotTextValue(named: name) {
                result += value
            } else {
                result += "{{" + after[..<close.upperBound]
            }
            rest = after[close.upperBound...]
        }
        result += rest
        return result
    }

    /// The names a caption can embed, in draw order, derived from the printed
    /// card text of each measurement-like object and de-duplicated.
    mutating func hotTextNames() -> [String] {
        var names: [String] = []
        var seen: Set<String> = []
        for object in objects.values.sorted(by: { $0.order < $1.order }) {
            guard isHotTextSource(object.kind), let name = hotTextName(object) else {
                continue
            }
            if seen.insert(name).inserted {
                names.append(name)
            }
        }
        return names
    }

    /// The live value behind one `{{name}}` token: the value half of the
    /// referenced card, or the object's name when it has no text.
    private mutating func hotTextValue(named token: String) -> String? {
        guard let id = hotTextObject(named: token), let object = objects[id] else {
            return nil
        }
        let result = evaluate(id)
        guard let text = result.text, !text.isEmpty else {
            return result.point != nil ? name(of: id) : nil
        }
        return hotTextValue(of: text, kind: object.kind)
    }

    /// Finds the object a token names: an exact label first, then the printed
    /// name of an unlabelled card.
    private mutating func hotTextObject(named name: String) -> UUID? {
        let ordered = objects.values.sorted { $0.order < $1.order }
        for object in ordered where isHotTextSource(object.kind) && object.label == name {
            return object.id
        }
        for object in ordered where isHotTextSource(object.kind) && object.label.isEmpty {
            if hotTextName(object) == name {
                return object.id
            }
        }
        return nil
    }

    /// Whether a kind carries text a caption can embed.
    private func isHotTextSource(_ kind: ObjectKind) -> Bool {
        switch kind {
        case .measurement, .calculation, .parameter, .angle:
            return true
        default:
            return false
        }
    }

    /// The name shown for an embeddable object: its label, else the left half of
    /// its printed value. Unlabelled cards add a short id suffix, so several
    /// measurements with the same printed prefix stay separately addressable.
    private mutating func hotTextName(_ object: SketchObject) -> String? {
        if !object.label.isEmpty {
            return object.label
        }
        guard let text = evaluate(object.id).text, !text.isEmpty,
              let name = hotTextSplit(text, kind: object.kind)?.name,
              !name.isEmpty else {
            return nil
        }
        return "\(name) #\(object.id.uuidString.prefix(6))"
    }

    /// Splits a card's text into its printed name and value. Equations keep their
    /// "y = …" side by splitting on the colon instead. The first separator is used,
    /// so a two-part reading such as "Δx AB = 3 cm, Δy = 4 cm" keeps its whole value.
    private func hotTextSplit(_ text: String, kind: ObjectKind) -> (name: String, value: String)? {
        if case .measurement(.equation, _) = kind, let range = text.range(of: ": ") {
            return (String(text[..<range.lowerBound]), String(text[range.upperBound...]))
        }
        guard let range = text.range(of: " = ") else {
            return nil
        }
        return (String(text[..<range.lowerBound]), String(text[range.upperBound...]))
    }

    /// Returns the value half of a card's text, or the whole text when it has no
    /// printable name to split off.
    private func hotTextValue(of text: String, kind: ObjectKind) -> String {
        hotTextSplit(text, kind: kind)?.value ?? text
    }
}
