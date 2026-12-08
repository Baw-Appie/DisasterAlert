import Foundation

/// 재난문자 본문에서 감지된 URL 또는 전화번호 링크 항목.
public struct DetectedMessageLink: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case url
        case phoneNumber
    }

    public let kind: Kind
    public let matchedText: String
    public let destinationURL: URL
    public let range: Range<String.Index>
}

/// 재난문자 본문 내 대피소·안내 URL과 신고·문의 전화번호를 감지해 탭 가능한 `AttributedString`으로 변환한다.
public enum AlertMessageLinkFormatter {
    private static let dataDetector: NSDataDetector? = {
        let types: NSTextCheckingResult.CheckingType = [.link, .phoneNumber]
        return try? NSDataDetector(types: types.rawValue)
    }()

    public static func makeAttributedString(from message: String) -> AttributedString {
        var attributed = AttributedString(message)
        let links = detectedLinks(in: message)
        guard !links.isEmpty else {
            return attributed
        }

        for link in links {
            guard let lower = AttributedString.Index(link.range.lowerBound, within: attributed),
                  let upper = AttributedString.Index(link.range.upperBound, within: attributed),
                  lower < upper else {
                continue
            }
            attributed[lower..<upper].link = link.destinationURL
        }
        return attributed
    }

    public static func detectedLinks(in message: String) -> [DetectedMessageLink] {
        guard !message.isEmpty else {
            return []
        }

        var collected = detectPrimaryLinks(in: message)
        collected.append(contentsOf: KoreanPhoneLinkDetector.detectPhones(in: message, existing: collected))
        collected.append(contentsOf: KoreanPhoneLinkDetector.detectShortCodes(in: message, existing: collected))
        return collected.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func detectPrimaryLinks(in message: String) -> [DetectedMessageLink] {
        guard let dataDetector else {
            return []
        }
        let fullRange = NSRange(message.startIndex..<message.endIndex, in: message)
        let matches = dataDetector.matches(in: message, options: [], range: fullRange)
        var results: [DetectedMessageLink] = []

        for match in matches {
            guard let rawRange = Range(match.range, in: message) else {
                continue
            }
            let candidate: DetectedMessageLink?
            switch match.resultType {
            case .link:
                candidate = resolveURLLink(from: match, rawRange: rawRange, in: message)
            case .phoneNumber:
                candidate = KoreanPhoneLinkDetector.makePhoneLink(in: message, range: rawRange)
            default:
                candidate = nil
            }
            if let candidate, !KoreanPhoneLinkDetector.overlaps(candidate.range, in: results) {
                results.append(candidate)
            }
        }
        return results
    }

    private static func resolveURLLink(
        from match: NSTextCheckingResult,
        rawRange: Range<String.Index>,
        in message: String
    ) -> DetectedMessageLink? {
        if match.url?.scheme?.lowercased() == "tel" {
            return KoreanPhoneLinkDetector.makePhoneLink(in: message, range: rawRange)
        }

        let trimmedRange = trimTrailingKoreanAndPunctuation(from: rawRange, in: message)
        guard !trimmedRange.isEmpty else {
            return nil
        }

        let matchedSubstring = String(message[trimmedRange])
        let resolvedURL: URL?
        if trimmedRange == rawRange, let detectorURL = match.url {
            resolvedURL = detectorURL
        } else {
            resolvedURL = buildTrimmedWebURL(from: matchedSubstring, fallbackScheme: match.url?.scheme)
        }

        guard let destinationURL = resolvedURL,
              let scheme = destinationURL.scheme?.lowercased(),
              ["http", "https", "mailto"].contains(scheme) else {
            return nil
        }

        return DetectedMessageLink(
            kind: .url,
            matchedText: matchedSubstring,
            destinationURL: destinationURL,
            range: trimmedRange
        )
    }

    private static func trimTrailingKoreanAndPunctuation(
        from range: Range<String.Index>,
        in message: String
    ) -> Range<String.Index> {
        var upper = range.upperBound
        let lower = range.lowerBound
        let trailingPunctuation: Set<Character> = [
            ".", ",", ";", ":", "!", "?", "'", "\"", "”", "’", "」", "』", "〉", "》", "·"
        ]

        while upper > lower {
            let previousIndex = message.index(before: upper)
            let character = message[previousIndex]
            let slice = message[lower..<upper]

            if isHangulCharacter(character) || trailingPunctuation.contains(character) {
                upper = previousIndex
            } else if character == ")" && count(")", in: slice) > count("(", in: slice) {
                upper = previousIndex
            } else if character == "]" && count("]", in: slice) > count("[", in: slice) {
                upper = previousIndex
            } else if character == ">" && count(">", in: slice) > count("<", in: slice) {
                upper = previousIndex
            } else {
                break
            }
        }
        return lower..<upper
    }

    private static func buildTrimmedWebURL(from rawText: String, fallbackScheme: String?) -> URL? {
        if rawText.contains("://") || rawText.lowercased().hasPrefix("mailto:") {
            return URL(string: rawText)
        }
        let prefix = (fallbackScheme?.lowercased() == "mailto") ? "mailto:" : "https://"
        return URL(string: "\(prefix)\(rawText)")
    }

    private static func isHangulCharacter(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            (0xAC00...0xD7A3).contains(scalar.value) ||
                (0x1100...0x11FF).contains(scalar.value) ||
                (0x3130...0x318F).contains(scalar.value)
        }
    }

    private static func count(_ target: Character, in substring: Substring) -> Int {
        substring.reduce(into: 0) { acc, current in
            if current == target {
                acc += 1
            }
        }
    }
}

/// 기기 로케일에 무관한 국내 지역번호·대표번호(`02-120`, `044-300-4949`, `1588-3650`) 및
/// 신고 맥락의 긴급 번호(`119`, `112`, `110`, `1339` 등) 보조 감지기.
private enum KoreanPhoneLinkDetector {
    private static let koreanPhoneRegex: NSRegularExpression? = {
        let patterns = [
            #"(?:\+82[-\s.]?\d{1,2}|0\d{1,2})(?:[-.\s]|\)\s*)\d{3,4}[-.\s]\d{4}"#,
            #"0\d{1,2}-(?:120|119|112|110|1339)"#,
            #"1[34568]\d{2}-\d{4}"#
        ]
        return try? NSRegularExpression(pattern: patterns.joined(separator: "|"))
    }()

    private static let shortEmergencyCodeRegex: NSRegularExpression? = {
        try? NSRegularExpression(pattern: #"(?:1339|119|112|110|120|182)"#)
    }()

    private static let dateLikePattern: NSRegularExpression? = {
        try? NSRegularExpression(
            pattern: #"^(?:19|20)\d{2}(?:[-./]\d{1,2}[-./]\d{1,2}|-\d{4,})$"#
        )
    }()

    private static let precedingCallCues = [
        "신고", "문의", "상담", "콜센터", "전화", "연락", "국번없이", "국번 없이", "구조", "안내번호", "대표번호"
    ]

    private static let trailingCallCues = ["신고", "문의", "상담", "전화", "연락", "접수"]

    private static let excludedShortCodeSuffixes = [
        "명", "건", "곳", "호", "동", "층", "번길", "번지", "번 국도", "번 도로", "번 출구", "번 노선",
        "세대", "가구", "대", "원", "세", "시", "분", "초", "일", "월", "년",
        "mm", "km", "cm", "m", "℃", "%"
    ]

    static func overlaps(_ candidate: Range<String.Index>, in existing: [DetectedMessageLink]) -> Bool {
        existing.contains { $0.range.overlaps(candidate) }
    }

    static func detectPhones(
        in message: String,
        existing: [DetectedMessageLink]
    ) -> [DetectedMessageLink] {
        guard let koreanPhoneRegex else { return [] }
        let fullRange = NSRange(message.startIndex..<message.endIndex, in: message)
        var added: [DetectedMessageLink] = []

        for match in koreanPhoneRegex.matches(in: message, options: [], range: fullRange) {
            guard let range = Range(match.range, in: message),
                  !overlaps(range, in: existing),
                  !overlaps(range, in: added),
                  let link = makePhoneLink(in: message, range: range) else {
                continue
            }
            added.append(link)
        }
        return added
    }

    static func detectShortCodes(
        in message: String,
        existing: [DetectedMessageLink]
    ) -> [DetectedMessageLink] {
        guard let shortEmergencyCodeRegex else { return [] }
        let fullRange = NSRange(message.startIndex..<message.endIndex, in: message)
        var added: [DetectedMessageLink] = []

        for match in shortEmergencyCodeRegex.matches(in: message, options: [], range: fullRange) {
            guard let range = Range(match.range, in: message),
                  !overlaps(range, in: existing),
                  !overlaps(range, in: added),
                  isEmergencyShortCodeInCallContext(in: message, range: range),
                  let link = makePhoneLink(in: message, range: range) else {
                continue
            }
            added.append(link)
        }
        return added
    }

    static func makePhoneLink(in message: String, range: Range<String.Index>) -> DetectedMessageLink? {
        guard isValidPhoneBoundary(in: message, range: range) else {
            return nil
        }
        let matchedText = String(message[range])
        guard !isDateOrIdentifierFalsePositive(matchedText),
              let telURL = makeTelephoneURL(from: matchedText) else {
            return nil
        }
        return DetectedMessageLink(
            kind: .phoneNumber,
            matchedText: matchedText,
            destinationURL: telURL,
            range: range
        )
    }

    private static func isEmergencyShortCodeInCallContext(
        in message: String,
        range: Range<String.Index>
    ) -> Bool {
        let rawTrailing = String(message[range.upperBound...].prefix(16))
        if excludedShortCodeSuffixes.contains(where: { rawTrailing.lowercased().hasPrefix($0) }) {
            return false
        }

        let sentenceBreaks: Set<Character> = [".", "!", "?", "\n"]
        let leadingDistance = message.distance(from: message.startIndex, to: range.lowerBound)
        let windowStart = message.index(range.lowerBound, offsetBy: -min(leadingDistance, 18))
        let rawLeading = message[windowStart..<range.lowerBound]
        let sameClauseLeading: String
        if let lastBreak = rawLeading.lastIndex(where: { sentenceBreaks.contains($0) }) {
            sameClauseLeading = String(rawLeading[rawLeading.index(after: lastBreak)...])
        } else {
            sameClauseLeading = String(rawLeading)
        }

        if precedingCallCues.contains(where: { sameClauseLeading.contains($0) }) {
            return true
        }

        let sameClauseTrailing: String
        if let firstBreak = rawTrailing.firstIndex(where: { sentenceBreaks.contains($0) }) {
            sameClauseTrailing = String(rawTrailing[..<firstBreak])
        } else {
            sameClauseTrailing = rawTrailing
        }
        return trailingCallCues.contains(where: { sameClauseTrailing.contains($0) })
    }

    private static func isValidPhoneBoundary(in message: String, range: Range<String.Index>) -> Bool {
        if range.lowerBound > message.startIndex,
           isASCIIAlphanumericOrConnector(message[message.index(before: range.lowerBound)]) {
            return false
        }
        if range.upperBound < message.endIndex,
           isASCIIAlphanumericOrConnector(message[range.upperBound]) {
            return false
        }
        return true
    }

    private static func isASCIIAlphanumericOrConnector(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1 else {
            return false
        }
        let isDigit = (0x30...0x39).contains(scalar.value)
        let isAlpha = (0x41...0x5A).contains(scalar.value) || (0x61...0x7A).contains(scalar.value)
        let isConnector = character == "-" || character == "_" || character == ":" || character == "/"
        return isDigit || isAlpha || isConnector
    }

    private static func isDateOrIdentifierFalsePositive(_ text: String) -> Bool {
        guard let dateLikePattern else { return false }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return dateLikePattern.firstMatch(in: text, options: [], range: nsRange) != nil
    }

    private static func makeTelephoneURL(from rawPhone: String) -> URL? {
        var sanitized = ""
        var digitCount = 0
        for character in rawPhone {
            if character == "+" && sanitized.isEmpty {
                sanitized.append(character)
            } else if character.isASCII && character.isNumber {
                sanitized.append(character)
                digitCount += 1
            }
        }
        guard digitCount >= 3 else { return nil }
        return URL(string: "tel:\(sanitized)")
    }
}
