import Foundation

public enum YAMLParseError: Error, Equatable, LocalizedError, Sendable {
    case invalidSyntax(line: Int, message: String)

    public var errorDescription: String? {
        switch self {
        case .invalidSyntax(let line, let message):
            return "YAML 解析失败（第 \(line) 行）：\(message)"
        }
    }
}

/// 零依赖纯 Swift YAML 子集解析器。
/// 支持：注释、缩进映射、块序列（含 `- key: value`）、行内数组 `[a, b]`、
/// 空对象 `{}`、引号字符串、布尔、null、十进制与十六进制整数、浮点数。
public enum SimpleYAMLParser {
    private struct Line {
        let number: Int
        let indent: Int
        let content: String
    }

    public static func parseToObject(_ yaml: String) throws -> Any {
        let lines = try preprocess(yaml)
        guard !lines.isEmpty else {
            return [String: Any]()
        }
        var index = 0
        let root = try parseNode(lines: lines, index: &index, minIndent: lines[0].indent)
        if index < lines.count {
            throw YAMLParseError.invalidSyntax(
                line: lines[index].number,
                message: "存在无法归属的额外缩进或顶层内容：\(lines[index].content)"
            )
        }
        return root
    }

    public static func parseToJSONData(_ yaml: String) throws -> Data {
        let object = try parseToObject(yaml)
        guard JSONSerialization.isValidJSONObject(object) else {
            throw YAMLParseError.invalidSyntax(line: 1, message: "YAML 根节点必须是对象或数组")
        }
        do {
            return try JSONSerialization.data(withJSONObject: object, options: [])
        } catch {
            throw YAMLParseError.invalidSyntax(line: 1, message: error.localizedDescription)
        }
    }

    private static func preprocess(_ yaml: String) throws -> [Line] {
        var result: [Line] = []
        let normalized = yaml.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let rawLines = normalized.components(separatedBy: "\n")

        for (offset, raw) in rawLines.enumerated() {
            let lineNum = offset + 1
            let strippedComment = stripInlineComment(from: raw)
            let trimmed = strippedComment.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed == "---" || trimmed == "..." {
                continue
            }
            let leading = strippedComment.prefix { $0 == " " || $0 == "\t" }
            if leading.contains("\t") {
                throw YAMLParseError.invalidSyntax(line: lineNum, message: "请使用空格缩进，不要使用 Tab")
            }
            result.append(Line(number: lineNum, indent: leading.count, content: trimmed))
        }
        return result
    }

    private static func stripInlineComment(from line: String) -> String {
        var inSingleQuote = false
        var inDoubleQuote = false
        var escaped = false
        var out = ""
        out.reserveCapacity(line.count)

        for (i, ch) in line.enumerated() {
            if escaped {
                out.append(ch)
                escaped = false
                continue
            }
            if ch == "\\" && inDoubleQuote {
                out.append(ch)
                escaped = true
                continue
            }
            if ch == "'" && !inDoubleQuote {
                inSingleQuote.toggle()
                out.append(ch)
                continue
            }
            if ch == "\"" && !inSingleQuote {
                inDoubleQuote.toggle()
                out.append(ch)
                continue
            }
            if ch == "#" && !inSingleQuote && !inDoubleQuote {
                // 仅当 # 在行首或前面为空白时视作注释
                if i == 0 || out.last?.isWhitespace == true {
                    break
                }
            }
            out.append(ch)
        }
        return out
    }

    private static func parseNode(lines: [Line], index: inout Int, minIndent: Int) throws -> Any {
        guard index < lines.count else {
            return NSNull()
        }
        let line = lines[index]
        if line.content == "-" || line.content.hasPrefix("- ") {
            return try parseSequence(lines: lines, index: &index, sequenceIndent: line.indent)
        }
        return try parseMapping(lines: lines, index: &index, mappingIndent: line.indent)
    }

    private static func parseSequence(lines: [Line], index: inout Int, sequenceIndent: Int) throws -> [Any] {
        var array: [Any] = []

        while index < lines.count {
            let line = lines[index]
            if line.indent < sequenceIndent {
                break
            }
            if line.indent > sequenceIndent {
                throw YAMLParseError.invalidSyntax(line: line.number, message: "数组项缩进不一致")
            }
            guard line.content == "-" || line.content.hasPrefix("- ") else {
                break
            }

            let remainder = line.content == "-" ? "" : String(line.content.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            index += 1

            if remainder.isEmpty {
                if index < lines.count && lines[index].indent > sequenceIndent {
                    let value = try parseNode(lines: lines, index: &index, minIndent: lines[index].indent)
                    array.append(value)
                } else {
                    array.append(NSNull())
                }
            } else if let (key, inlineVal) = splitKeyValue(remainder) {
                var dict: [String: Any] = [:]
                if let inlineVal, !inlineVal.isEmpty {
                    dict[key] = try parseScalarOrFlow(inlineVal, line: line.number)
                } else if index < lines.count && lines[index].indent > sequenceIndent {
                    dict[key] = try parseNode(lines: lines, index: &index, minIndent: lines[index].indent)
                } else {
                    dict[key] = NSNull()
                }

                // 合并紧随其后的同级映射字段（缩进大于 '-' 位置）
                if index < lines.count && lines[index].indent > sequenceIndent {
                    let childIndent = lines[index].indent
                    if !(lines[index].content == "-" || lines[index].content.hasPrefix("- ")) {
                        let extra = try parseMapping(lines: lines, index: &index, mappingIndent: childIndent)
                        for (k, v) in extra {
                            dict[k] = v
                        }
                    }
                }
                array.append(dict)
            } else {
                array.append(try parseScalarOrFlow(remainder, line: line.number))
            }
        }
        return array
    }

    private static func parseMapping(lines: [Line], index: inout Int, mappingIndent: Int) throws -> [String: Any] {
        var dict: [String: Any] = [:]

        while index < lines.count {
            let line = lines[index]
            if line.indent < mappingIndent {
                break
            }
            if line.indent > mappingIndent {
                throw YAMLParseError.invalidSyntax(line: line.number, message: "映射字段缩进不一致")
            }
            if line.content == "-" || line.content.hasPrefix("- ") {
                break
            }
            guard let (key, inlineVal) = splitKeyValue(line.content) else {
                throw YAMLParseError.invalidSyntax(line: line.number, message: "期望 key: value 格式，实际为：\(line.content)")
            }
            index += 1

            if let inlineVal, !inlineVal.isEmpty {
                dict[key] = try parseScalarOrFlow(inlineVal, line: line.number)
            } else if index < lines.count && lines[index].indent > mappingIndent {
                dict[key] = try parseNode(lines: lines, index: &index, minIndent: lines[index].indent)
            } else if index < lines.count && lines[index].indent == mappingIndent &&
                        (lines[index].content == "-" || lines[index].content.hasPrefix("- ")) {
                // 允许与 key 同缩进的无缩进块序列
                dict[key] = try parseSequence(lines: lines, index: &index, sequenceIndent: mappingIndent)
            } else {
                dict[key] = NSNull()
            }
        }
        return dict
    }

    /// 将 `key: value` 拆分为 `(key, value?)`，忽略引号内的冒号。
    private static func splitKeyValue(_ text: String) -> (String, String?)? {
        var inSingle = false
        var inDouble = false
        var escaped = false

        var idx = text.startIndex
        while idx < text.endIndex {
            let ch = text[idx]
            if escaped {
                escaped = false
                idx = text.index(after: idx)
                continue
            }
            if ch == "\\" && inDouble {
                escaped = true
                idx = text.index(after: idx)
                continue
            }
            if ch == "'" && !inDouble {
                inSingle.toggle()
            } else if ch == "\"" && !inSingle {
                inDouble.toggle()
            } else if ch == ":" && !inSingle && !inDouble {
                let nextIdx = text.index(after: idx)
                if nextIdx == text.endIndex || text[nextIdx].isWhitespace {
                    let rawKey = String(text[..<idx]).trimmingCharacters(in: .whitespaces)
                    guard !rawKey.isEmpty else { return nil }
                    let key = unquoteIfNeeded(rawKey)
                    let value = nextIdx == text.endIndex ? "" : String(text[nextIdx...]).trimmingCharacters(in: .whitespaces)
                    return (key, value.isEmpty ? nil : value)
                }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    private static func parseScalarOrFlow(_ raw: String, line: Int) throws -> Any {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed == "[]" { return [Any]() }
        if trimmed == "{}" { return [String: Any]() }

        if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
            let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
            if inner.isEmpty { return [Any]() }
            let parts = splitFlowElements(inner)
            return try parts.map { try parseScalarOrFlow($0, line: line) }
        }

        if (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"") && trimmed.count >= 2) ||
           (trimmed.hasPrefix("'") && trimmed.hasSuffix("'") && trimmed.count >= 2) {
            return unquoteIfNeeded(trimmed)
        }

        let lower = trimmed.lowercased()
        if lower == "true" { return true }
        if lower == "false" { return false }
        if lower == "null" || lower == "~" { return NSNull() }

        if lower.hasPrefix("0x"), let hexVal = Int(trimmed.dropFirst(2), radix: 16) {
            return hexVal
        }
        if let intVal = Int(trimmed) {
            return intVal
        }
        if let dblVal = Double(trimmed) {
            return dblVal
        }
        return trimmed
    }

    private static func splitFlowElements(_ text: String) -> [String] {
        var elements: [String] = []
        var current = ""
        var inSingle = false
        var inDouble = false
        var escaped = false

        for ch in text {
            if escaped {
                current.append(ch)
                escaped = false
                continue
            }
            if ch == "\\" && inDouble {
                current.append(ch)
                escaped = true
                continue
            }
            if ch == "'" && !inDouble {
                inSingle.toggle()
            } else if ch == "\"" && !inSingle {
                inDouble.toggle()
            }
            if ch == "," && !inSingle && !inDouble {
                elements.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(ch)
            }
        }
        let tail = current.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty {
            elements.append(tail)
        }
        return elements
    }

    private static func unquoteIfNeeded(_ raw: String) -> String {
        guard raw.count >= 2 else { return raw }
        if raw.hasPrefix("\"") && raw.hasSuffix("\"") {
            let inner = String(raw.dropFirst().dropLast())
            return inner
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\n", with: "\n")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }
        if raw.hasPrefix("'") && raw.hasSuffix("'") {
            return String(raw.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        return raw
    }
}
