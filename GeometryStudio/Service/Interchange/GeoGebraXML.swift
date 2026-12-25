// A small XML tree and its parser, enough to read a GeoGebra construction file.
//
// The interchange XML is a plain element tree with attributes, so a general node
// plus Foundation's parser keeps the importer free of a schema.

import Foundation

/// One XML element: its name, attributes and children in document order.
struct GeoGebraNode {
    var name: String
    var attributes: [String: String]
    var children: [GeoGebraNode]

    /// Creates a node with no attributes or children.
    init(name: String, attributes: [String: String] = [:], children: [GeoGebraNode] = []) {
        self.name = name
        self.attributes = attributes
        self.children = children
    }

    /// The attribute named `key`, or nil when the element omits it.
    func attribute(_ key: String) -> String? {
        attributes[key]
    }

    /// The attribute named `key` parsed as a number, or nil when it is missing or
    /// not numeric.
    func number(_ key: String) -> Double? {
        guard let raw = attributes[key] else {
            return nil
        }
        return Double(raw)
    }

    /// The first child element named `name`.
    func firstChild(_ name: String) -> GeoGebraNode? {
        children.first { $0.name == name }
    }

    /// Every child element named `name`, in document order.
    func childElements(_ name: String) -> [GeoGebraNode] {
        children.filter { $0.name == name }
    }

    /// The first descendant named `name`, searching breadth first so a shallow
    /// match wins over a nested one.
    func firstDescendant(_ name: String) -> GeoGebraNode? {
        if let direct = firstChild(name) {
            return direct
        }
        for child in children {
            if let found = child.firstDescendant(name) {
                return found
            }
        }
        return nil
    }
}

enum GeoGebraXML {
    enum Failure: LocalizedError, Equatable {
        case unreadable

        var errorDescription: String? {
            String(localized: "The file does not contain readable XML.")
        }
    }

    /// Parses XML bytes into a node tree, throwing when the bytes are not well formed.
    static func parse(_ data: Data) throws -> GeoGebraNode {
        let builder = TreeBuilder()
        let parser = XMLParser(data: data)
        parser.delegate = builder
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), builder.failure == nil, let root = builder.root else {
            throw Failure.unreadable
        }
        return root
    }

    /// Builds the tree as the parser reports start and end tags.
    private final class TreeBuilder: NSObject, XMLParserDelegate {
        var stack: [GeoGebraNode] = []
        var root: GeoGebraNode?
        var failure: Swift.Error?

        /// Opens an element and pushes it onto the stack.
        func parser(_ parser: XMLParser, didStartElement elementName: String,
                    namespaceURI: String?, qualifiedName qName: String?,
                    attributes attributeDict: [String: String] = [:]) {
            stack.append(GeoGebraNode(name: elementName, attributes: attributeDict))
        }

        /// Closes an element, attaching it to its parent or keeping it as the root.
        func parser(_ parser: XMLParser, didEndElement elementName: String,
                    namespaceURI: String?, qualifiedName qName: String?) {
            guard let finished = stack.popLast() else {
                return
            }
            if stack.isEmpty {
                root = finished
            } else {
                stack[stack.count - 1].children.append(finished)
            }
        }

        /// Keeps the first parser error so `parse` can throw instead of returning a
        /// partial tree.
        func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
            if failure == nil {
                failure = parseError
            }
        }
    }
}
