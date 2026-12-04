import Foundation

/// Pulse나 Timeline을 플랫폼에 의존하지 않는 데이터(JSON)로 표현한 값입니다.
///
/// Swift DSL로 만든 `Pulse` · `Timeline`을 JSON으로 내보내거나, 디자인 도구나 서버가 만든 JSON을
/// 읽어 같은 Motion을 재생할 때 씁니다.
///
/// ```json
/// {
///   "schemaVersion": 1,
///   "type": "pulse",
///   "target": "popup-card",
///   "playCount": 1,
///   "direction": "normal",
///   "interruption": "replace",
///   "motions": [
///     {
///       "easing": "spring.quick",
///       "properties": {
///         "opacity": { "from": 0, "to": 1 },
///         "translateY": { "from": 20, "to": 0 }
///       }
///     }
///   ]
/// }
/// ```
///
/// - Property는 종류 이름(`opacity`, `scale`, `translateX`, `translateY`, `rotation`)을 키로 씁니다.
///   읽을 때는 이 순서로 정렬합니다.
/// - 값은 숫자이거나 `{ "variable": "이름" }`입니다.
/// - Easing은 `"bezier.out"`, `"spring.quick"`처럼 `종류.토큰`입니다.
/// - `duration`, `delay`, `playCount`, `direction`, `interruption`, `haptics`는 생략하면 기본값입니다.
public enum PulseSpec: Sendable, Hashable, Codable {
    /// Target 하나에 재생할 Pulse입니다.
    case pulse(Pulse)

    /// 여러 Pulse의 시간 관계를 담은 Timeline입니다.
    case timeline(Timeline)

    /// 이 버전이 읽고 쓰는 Pulse Spec 형식 버전입니다.
    public static let schemaVersion = 1

    /// JSON 데이터에서 Pulse Spec을 읽습니다.
    ///
    /// - Throws: 형식이 맞지 않거나 `schemaVersion`이 다르면 `DecodingError`를 던집니다.
    public init(json data: Data) throws {
        self = try JSONDecoder().decode(PulseSpec.self, from: data)
    }

    /// Pulse Spec을 JSON 데이터로 씁니다. 키는 알파벳 순서입니다.
    ///
    /// - Throws: 한 Motion에 같은 종류의 Property가 두 번 있으면 `EncodingError`를 던집니다.
    public func jsonData(prettyPrinted: Bool = true) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = prettyPrinted ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        return try encoder.encode(self)
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case type
    }

    private enum Kind: String, Codable {
        case pulse
        case timeline
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decode(Int.self, forKey: .schemaVersion)
        guard version == Self.schemaVersion else {
            throw DecodingError.dataCorruptedError(
                forKey: .schemaVersion,
                in: container,
                debugDescription: "schemaVersion \(version)은 읽을 수 없어요. 이 버전은 \(Self.schemaVersion)만 읽어요."
            )
        }
        switch try container.decode(Kind.self, forKey: .type) {
        case .pulse:
            self = .pulse(try Pulse(from: decoder))
        case .timeline:
            self = .timeline(try Timeline(from: decoder))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.schemaVersion, forKey: .schemaVersion)
        switch self {
        case .pulse(let pulse):
            try container.encode(Kind.pulse, forKey: .type)
            try pulse.encode(to: encoder)
        case .timeline(let timeline):
            try container.encode(Kind.timeline, forKey: .type)
            try timeline.encode(to: encoder)
        }
    }
}

// MARK: - Easing

extension Easing: Codable {
    /// `"bezier.out"`, `"spring.quick"`처럼 `종류.토큰` 형식의 이름입니다.
    public var specName: String {
        switch self {
        case .bezier(let token):
            "bezier.\(token.rawValue)"
        case .spring(let token):
            "spring.\(token.rawValue)"
        }
    }

    /// `종류.토큰` 형식의 이름으로 Easing을 만듭니다. 모르는 이름이면 `nil`입니다.
    public init?(specName: String) {
        let parts = specName.split(separator: ".", maxSplits: 1).map(String.init)
        guard parts.count == 2 else {
            return nil
        }
        switch parts[0] {
        case "bezier":
            guard let token = Bezier(rawValue: parts[1]) else { return nil }
            self = .bezier(token)
        case "spring":
            guard let token = Spring(rawValue: parts[1]) else { return nil }
            self = .spring(token)
        default:
            return nil
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let name = try container.decode(String.self)
        guard let easing = Easing(specName: name) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "모르는 Easing \"\(name)\"이에요. \"bezier.out\"이나 \"spring.quick\"처럼 써요."
            )
        }
        self = easing
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(specName)
    }
}

// MARK: - Motion

extension MotionValue: Codable {
    private enum CodingKeys: String, CodingKey {
        case variable
    }

    public init(from decoder: any Decoder) throws {
        if let container = try? decoder.singleValueContainer(), let value = try? container.decode(Double.self) {
            self = .constant(value)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self = .variable(try container.decode(String.self, forKey: .variable))
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .constant(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .variable(let name):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(name, forKey: .variable)
        }
    }
}

extension Motion: Codable {
    private enum CodingKeys: String, CodingKey {
        case easing
        case duration
        case delay
        case properties
    }

    private struct Range: Codable {
        let from: MotionValue
        let to: MotionValue
    }

    private struct KindKey: CodingKey {
        let kind: MotionProperty.Kind

        init(_ kind: MotionProperty.Kind) {
            self.kind = kind
        }

        init?(stringValue: String) {
            guard let kind = MotionProperty.Kind(rawValue: stringValue) else {
                return nil
            }
            self.kind = kind
        }

        init?(intValue: Int) {
            nil
        }

        var stringValue: String {
            kind.rawValue
        }

        var intValue: Int? {
            nil
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let propertiesContainer = try container.nestedContainer(keyedBy: KindKey.self, forKey: .properties)
        let properties = try MotionProperty.Kind.allCases.compactMap { kind -> MotionProperty? in
            guard let range = try propertiesContainer.decodeIfPresent(Range.self, forKey: KindKey(kind)) else {
                return nil
            }
            return MotionProperty(kind, from: range.from, to: range.to)
        }
        self.init(
            properties: properties,
            easing: try container.decode(Easing.self, forKey: .easing),
            duration: try container.decodeIfPresent(TimeInterval.self, forKey: .duration),
            delay: try container.decodeIfPresent(TimeInterval.self, forKey: .delay) ?? 0
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(easing, forKey: .easing)
        try container.encodeIfPresent(duration, forKey: .duration)
        if delay != 0 {
            try container.encode(delay, forKey: .delay)
        }
        var propertiesContainer = container.nestedContainer(keyedBy: KindKey.self, forKey: .properties)
        var written = Set<MotionProperty.Kind>()
        for property in properties {
            guard written.insert(property.kind).inserted else {
                throw EncodingError.invalidValue(
                    property,
                    EncodingError.Context(
                        codingPath: propertiesContainer.codingPath,
                        debugDescription: "한 Motion에 \(property.kind.rawValue) Property가 두 번 있어 Pulse Spec으로 쓸 수 없어요."
                    )
                )
            }
            try propertiesContainer.encode(Range(from: property.from, to: property.to), forKey: KindKey(property.kind))
        }
    }
}

// MARK: - Haptic

extension Haptic: Codable {
    /// `"selection"`, `"impact.light"`처럼 Pulse Spec에 쓰는 이름입니다.
    public var specName: String {
        switch self {
        case .selection:
            "selection"
        case .success:
            "success"
        case .warning:
            "warning"
        case .error:
            "error"
        case .impact(.light):
            "impact.light"
        case .impact(.medium):
            "impact.medium"
        case .impact(.heavy):
            "impact.heavy"
        }
    }

    /// Pulse Spec 이름으로 Haptic을 만듭니다. 모르는 이름이면 `nil`입니다.
    public init?(specName: String) {
        let all: [Haptic] = [.selection, .success, .warning, .error, .impact(.light), .impact(.medium), .impact(.heavy)]
        guard let haptic = all.first(where: { $0.specName == specName }) else {
            return nil
        }
        self = haptic
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let name = try container.decode(String.self)
        guard let haptic = Haptic(specName: name) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "모르는 Haptic \"\(name)\"이에요.")
        }
        self = haptic
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(specName)
    }
}

extension PulseHaptic: Codable {
    private enum CodingKeys: String, CodingKey {
        case haptic
        case afterMotionCount
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            try container.decode(Haptic.self, forKey: .haptic),
            afterMotionCount: try container.decode(Int.self, forKey: .afterMotionCount)
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(haptic, forKey: .haptic)
        try container.encode(afterMotionCount, forKey: .afterMotionCount)
    }
}

// MARK: - Pulse

extension PlayCount: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let count = try? container.decode(Int.self) {
            self = .times(count)
            return
        }
        let name = try container.decode(String.self)
        guard name == "infinite" else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "playCount는 정수나 \"infinite\"예요.")
        }
        self = .infinite
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .times(let count):
            try container.encode(count)
        case .infinite:
            try container.encode("infinite")
        }
    }
}

extension PlayDirection: Codable {
    private static let names: [(PlayDirection, String)] = [(.normal, "normal"), (.reverse, "reverse"), (.alternate, "alternate")]

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let name = try container.decode(String.self)
        guard let direction = Self.names.first(where: { $0.1 == name })?.0 else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "direction은 \"normal\", \"reverse\", \"alternate\" 중 하나예요.")
        }
        self = direction
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Self.names.first { $0.0 == self }!.1)
    }
}

extension InterruptionPolicy: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        switch try container.decode(String.self) {
        case "replace":
            self = .replace
        case "ignore":
            self = .ignore
        default:
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "interruption은 \"replace\"나 \"ignore\"예요.")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(self == .replace ? "replace" : "ignore")
    }
}

extension Pulse: Codable {
    private enum CodingKeys: String, CodingKey {
        case target
        case playCount
        case direction
        case interruption
        case motions
        case haptics
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            target: TargetID(try container.decode(String.self, forKey: .target)),
            playCount: try container.decodeIfPresent(PlayCount.self, forKey: .playCount) ?? 1,
            direction: try container.decodeIfPresent(PlayDirection.self, forKey: .direction) ?? .normal,
            interruption: try container.decodeIfPresent(InterruptionPolicy.self, forKey: .interruption) ?? .replace,
            motions: try container.decode([Motion].self, forKey: .motions),
            haptics: try container.decodeIfPresent([PulseHaptic].self, forKey: .haptics) ?? []
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(target.rawValue, forKey: .target)
        try container.encode(playCount, forKey: .playCount)
        try container.encode(direction, forKey: .direction)
        try container.encode(interruption, forKey: .interruption)
        try container.encode(motions, forKey: .motions)
        if !haptics.isEmpty {
            try container.encode(haptics, forKey: .haptics)
        }
    }
}

// MARK: - Timeline

extension TimelineNode: Codable {
    private enum CodingKeys: String, CodingKey {
        case type
        case interval
        case nodes
    }

    private enum Kind: String, Codable {
        case pulse
        case serial
        case parallel
        case stagger
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .type) {
        case .pulse:
            self = .pulse(try Pulse(from: decoder))
        case .serial:
            self = .serial(try container.decode([TimelineNode].self, forKey: .nodes))
        case .parallel:
            self = .parallel(try container.decode([TimelineNode].self, forKey: .nodes))
        case .stagger:
            self = .stagger(
                interval: try container.decode(TimeInterval.self, forKey: .interval),
                try container.decode([TimelineNode].self, forKey: .nodes)
            )
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .pulse(let pulse):
            try container.encode(Kind.pulse, forKey: .type)
            try pulse.encode(to: encoder)
        case .serial(let nodes):
            try container.encode(Kind.serial, forKey: .type)
            try container.encode(nodes, forKey: .nodes)
        case .parallel(let nodes):
            try container.encode(Kind.parallel, forKey: .type)
            try container.encode(nodes, forKey: .nodes)
        case .stagger(let interval, let nodes):
            try container.encode(Kind.stagger, forKey: .type)
            try container.encode(interval, forKey: .interval)
            try container.encode(nodes, forKey: .nodes)
        }
    }
}

extension Timeline: Codable {
    private enum CodingKeys: String, CodingKey {
        case nodes
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(nodes: try container.decode([TimelineNode].self, forKey: .nodes))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(nodes, forKey: .nodes)
    }
}
