//
//  SpikeEngine.swift
//  PulseDemo
//
//  Core v3 P0 스파이크용 버리는 코드입니다. 본 구현에 그대로 옮기지 않습니다.
//  검증 대상: 렌더 프레임 시각으로 원점을 정하는 규칙이 Liquid Glass 전환에서도 동작하는가.
//

import Pulse
import SwiftUI

// MARK: - Plan

/// 한 Target의 한 Motion을 절대 시작 시각에 배치한 값입니다.
struct SpikeSegment {
    let target: String
    let start: TimeInterval
    let motion: Motion

    var duration: TimeInterval {
        if let duration = motion.duration {
            return duration
        }

        if case .spring(let spring) = motion.easing {
            return spring.defaultDuration
        }

        preconditionFailure("Bezier Motion requires a duration.")
    }

    var end: TimeInterval { start + duration }
}

/// Compiler 대신 손으로 만든 절대 시간표입니다.
struct SpikePlan {
    let segments: [SpikeSegment]

    var targets: Set<String> { Set(segments.map(\.target)) }
    var duration: TimeInterval { segments.map(\.end).max() ?? 0 }

    /// t 시점의 Target 값입니다. `nil`이면 첫 Motion의 시작 상태를 돌려줍니다.
    func sample(_ target: String, at t: TimeInterval?) -> MotionValues {
        let targetSegments = segments
            .filter { $0.target == target }
            .sorted { $0.start < $1.start }

        var values = MotionValues()

        guard let first = targetSegments.first else {
            return values
        }

        values.applyStartValues(of: first.motion)

        guard let t else {
            return values
        }

        for segment in targetSegments where segment.start <= t {
            let progress = SpikeEasing.progress(
                easing: segment.motion.easing,
                duration: segment.duration,
                elapsed: t - segment.start
            )
            values = values.interpolating(segment.motion, progress: progress)
        }

        return values
    }
}

private extension MotionValues {
    func interpolating(_ motion: Motion, progress: Double) -> MotionValues {
        var opacity = self.opacity
        var scale = self.scale
        var translateX = self.translateX
        var translateY = self.translateY

        for property in motion.properties {
            switch property {
            case .opacity(let from, let to):
                opacity = from + (to - from) * progress
            case .scale(let from, let to):
                scale = from + (to - from) * progress
            case .translateX(let from, let to):
                translateX = from + (to - from) * progress
            case .translateY(let from, let to):
                translateY = from + (to - from) * progress
            }
        }

        return MotionValues(
            opacity: opacity,
            scale: scale,
            translateX: translateX,
            translateY: translateY
        )
    }
}

// MARK: - Easing

enum SpikeEasing {
    /// 경과 시간을 0...1(Spring과 back은 범위를 넘을 수 있음) 진행도로 바꿉니다.
    static func progress(
        easing: Easing,
        duration: TimeInterval,
        elapsed: TimeInterval
    ) -> Double {
        switch easing {
        case .bezier(let bezier):
            let x = min(max(elapsed / duration, 0), 1)
            let points = controlPoints(bezier)
            return CubicBezier(
                x1: points.0, y1: points.1, x2: points.2, y2: points.3
            ).y(atX: x)

        case .spring(let token):
            // 스파이크 정책: 할당 구간을 넘겨도 잔여 진동을 계속 샘플링합니다.
            let spring = SwiftUI.Spring(duration: duration, bounce: bounce(token))
            guard elapsed < spring.settlingDuration else {
                return 1
            }
            return spring.value(target: 1.0, initialVelocity: 0, time: max(elapsed, 0))
        }
    }

    static func settleTail(_ plan: SpikePlan) -> TimeInterval {
        plan.segments.map { segment -> TimeInterval in
            guard case .spring(let token) = segment.motion.easing else {
                return segment.end
            }
            let spring = SwiftUI.Spring(duration: segment.duration, bounce: bounce(token))
            return segment.start + spring.settlingDuration
        }.max() ?? 0
    }

    // Sources/Pulse/SwiftUI/Easing+SwiftUI.swift 와 같은 수치입니다.
    private static func controlPoints(_ bezier: Easing.Bezier) -> (Double, Double, Double, Double) {
        switch bezier {
        case .ease: (0.42, 0, 0.58, 1)
        case .out: (0, 0, 0.58, 1)
        case .expo: (0.16, 1, 0.3, 1)
        case .back: (0.34, 1.56, 0.64, 1)
        }
    }

    private static func bounce(_ spring: Easing.Spring) -> Double {
        switch spring {
        case .medium: 0.12
        case .large: 0.18
        default: 0
        }
    }
}

/// CSS cubic-bezier와 같은 방식으로 x에서 y를 구합니다.
struct CubicBezier {
    let x1: Double, y1: Double, x2: Double, y2: Double

    func y(atX x: Double) -> Double {
        sampleY(solveS(forX: x))
    }

    private func sampleX(_ s: Double) -> Double {
        ((1 - 3 * x2 + 3 * x1) * s + (3 * x2 - 6 * x1)) * s * s + 3 * x1 * s
    }

    private func sampleY(_ s: Double) -> Double {
        ((1 - 3 * y2 + 3 * y1) * s + (3 * y2 - 6 * y1)) * s * s + 3 * y1 * s
    }

    private func derivativeX(_ s: Double) -> Double {
        3 * (1 - 3 * x2 + 3 * x1) * s * s + 2 * (3 * x2 - 6 * x1) * s + 3 * x1
    }

    private func solveS(forX x: Double) -> Double {
        var s = x
        for _ in 0..<8 {
            let error = sampleX(s) - x
            if abs(error) < 1e-6 { return s }
            let slope = derivativeX(s)
            if abs(slope) < 1e-6 { break }
            s -= error / slope
        }

        var low = 0.0
        var high = 1.0
        s = x
        while high - low > 1e-6 {
            if sampleX(s) < x { low = s } else { high = s }
            s = (low + high) / 2
        }
        return s
    }
}

// MARK: - Playback

/// 원점 규칙 후보입니다. 스파이크 결과 비교를 위해 둘 다 남깁니다.
enum SpikeOriginRule: String, CaseIterable, Identifiable {
    /// A: 모든 Target이 한 번 그려진 다음 프레임을 원점으로 삼고 벽시계로 진행합니다.
    case nextFrame

    /// B: 모든 Target이 그려진 뒤 프레임 간격이 안정되면 원점을 잡고,
    /// 이후에는 프레임 간격을 상한으로 잘라 누적합니다.
    case steadyCadence

    var id: Self { self }

    var title: String {
        switch self {
        case .nextFrame: "A · 다음 프레임"
        case .steadyCadence: "B · 안정 프레임"
        }
    }
}

/// 원점 규칙을 구현한 재생 상태입니다. 화면 종류(Push, Sheet 등)는 판별하지 않습니다.
@Observable
final class SpikePlayback {
    /// 허브의 토글과 같은 키를 읽습니다. 앱을 다시 실행해도 선택이 유지돼 Cold 진입도 같은 규칙으로 잽니다.
    static let ruleStorageKey = "spike.originRule"

    static var rule: SpikeOriginRule {
        UserDefaults.standard.string(forKey: ruleStorageKey)
            .flatMap(SpikeOriginRule.init(rawValue:)) ?? .steadyCadence
    }

    /// 규칙 B에서 모든 Target이 그려진 뒤 프레임이 안정되기를 기다리는 최대 시간입니다.
    private static let maxPresentationWait: TimeInterval = 0.25

    /// 이 간격 이하의 프레임 두 번이 이어지면 렌더가 안정됐다고 봅니다. 60Hz 간격의 1.5배입니다.
    private static let steadyFrameInterval: TimeInterval = 0.025

    /// 원점 이후 프레임이 끊겨도 한 프레임에 진행하는 시간의 상한입니다. 30Hz 간격입니다.
    private static let maxFrameStep: TimeInterval = 1.0 / 30

    let name: String
    let plan: SpikePlan

    /// TimelineView의 프레임 공급 여부를 정합니다. 관찰 대상은 이 값뿐입니다.
    private(set) var isRunning = false
    private(set) var summary: String?

    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var presented: Set<String> = []
    @ObservationIgnored private var allPresentedFrame: Date?
    @ObservationIgnored private var origin: Date?
    @ObservationIgnored private var firstFrame: Date?
    @ObservationIgnored private var frameDates: [Date] = []
    @ObservationIgnored private var playDate: Date?
    @ObservationIgnored private var isFinishing = false
    @ObservationIgnored private var currentFrame: Date?
    @ObservationIgnored private var steadyFrames = 0
    @ObservationIgnored private var elapsed: TimeInterval = 0
    @ObservationIgnored private var playRule = SpikeOriginRule.steadyCadence
    @ObservationIgnored private var isOriginByWaitCap = false

    init(name: String, plan: SpikePlan) {
        self.name = name
        self.plan = plan
    }

    func play() {
        generation += 1
        presented = []
        allPresentedFrame = nil
        origin = nil
        firstFrame = nil
        frameDates = []
        isFinishing = false
        currentFrame = nil
        steadyFrames = 0
        elapsed = 0
        playRule = Self.rule
        isOriginByWaitCap = false
        playDate = .now
        summary = nil
        isRunning = true
        SpikeLog.event("play", playback: name)
        SpikeLog.message("\(name) rule \(playRule.rawValue)")
    }

    /// Target의 TimelineView가 프레임마다 호출합니다. body 안에서 불리므로 관찰 상태를 바꾸지 않습니다.
    func time(for target: String, frame date: Date) -> TimeInterval? {
        guard isRunning else {
            return origin.map { _ in .infinity }
        }

        record(frame: date)

        // 같은 프레임의 Target들은 수백 마이크로초 차이의 date를 받으므로 2ms 안쪽은 한 프레임으로 묶습니다.
        let delta = currentFrame.map { date.timeIntervalSince($0) }
        let isNewFrame = delta.map { $0 > 0.002 } ?? true
        if isNewFrame { currentFrame = date }

        if origin != nil {
            if isNewFrame, let delta {
                switch playRule {
                case .nextFrame: elapsed += delta
                case .steadyCadence: elapsed += min(delta, Self.maxFrameStep)
                }
            }
            finishIfNeeded(t: elapsed)
            return elapsed
        }

        presented.insert(target)

        guard presented.isSuperset(of: plan.targets) else {
            return nil
        }

        guard let allPresentedFrame else {
            allPresentedFrame = date
            SpikeLog.event("all-presented", playback: name, at: date)
            return nil
        }

        guard isNewFrame, date > allPresentedFrame else {
            return nil
        }

        switch playRule {
        case .nextFrame:
            break
        case .steadyCadence:
            steadyFrames = (delta ?? .infinity) <= Self.steadyFrameInterval ? steadyFrames + 1 : 0
            isOriginByWaitCap = steadyFrames < 2
                && date.timeIntervalSince(allPresentedFrame) >= Self.maxPresentationWait
            guard steadyFrames >= 2 || isOriginByWaitCap else { return nil }
        }

        origin = date
        elapsed = 0
        if isOriginByWaitCap {
            SpikeLog.event("origin-wait-cap", playback: name, at: date)
        } else {
            SpikeLog.event("origin", playback: name, at: date)
        }
        return 0
    }

    /// 녹화 영상의 각 프레임과 로그를 맞추기 위한 화면 표시용 문자열입니다.
    func debugLabel(at date: Date) -> String {
        let tap = SpikeLog.lastTap.map { String(format: "tap+%4.0f", date.timeIntervalSince($0) * 1000) } ?? "tap+-"
        guard origin != nil else { return "\(tap)  t=armed" }
        return "\(tap)  t=\(String(format: "%4.0f", elapsed * 1000))"
    }

    private func record(frame date: Date) {
        if firstFrame == nil {
            firstFrame = date
            SpikeLog.event("first-frame", playback: name, at: date)
        }

        if frameDates.last.map({ date.timeIntervalSince($0) > 0.002 }) ?? true, frameDates.count < 240 {
            frameDates.append(date)
        }
    }

    private func finishIfNeeded(t: TimeInterval) {
        guard !isFinishing, t > SpikeEasing.settleTail(plan) + 0.05 else {
            return
        }

        isFinishing = true
        let finishedGeneration = generation

        DispatchQueue.main.async { [self] in
            guard generation == finishedGeneration else { return }
            isRunning = false
            summary = makeSummary()
            SpikeLog.event("finish", playback: name)
            SpikeLog.frames(frameDates, playback: name)
        }
    }

    private func makeSummary() -> String {
        func ms(_ date: Date?, from base: Date?) -> String {
            guard let date, let base else { return "-" }
            return String(format: "%.1fms", date.timeIntervalSince(base) * 1000)
        }

        let base = SpikeLog.lastTap ?? playDate
        let intervals = zip(frameDates.dropFirst(), frameDates).map { $0.timeIntervalSince($1) * 1000 }
        let maxGap = intervals.max() ?? 0

        return """
        tap→play \(ms(playDate, from: base))  tap→firstFrame \(ms(firstFrame, from: base))
        tap→allPresented \(ms(allPresentedFrame, from: base))  tap→origin \(ms(origin, from: base))
        frames \(frameDates.count)  maxGap \(String(format: "%.1fms", maxGap))
        rule \(playRule.rawValue)\(isOriginByWaitCap ? "  origin by wait cap" : "")
        """
    }
}

// MARK: - Adapter

/// `.pulseTarget(_:)`의 v3 후보 A: TimelineView가 준 프레임 시각으로 매 프레임 샘플링합니다.
struct SpikeTargetModifier: ViewModifier {
    let playback: SpikePlayback
    let target: String

    func body(content: Content) -> some View {
        TimelineView(.animation(paused: !playback.isRunning)) { context in
            let t = playback.time(for: target, frame: context.date)
            let values = playback.plan.sample(target, at: t)

            content
                .opacity(values.opacity)
                .scaleEffect(values.scale)
                .offset(x: values.translateX, y: values.translateY)
        }
    }
}

extension View {
    func spikeTarget(_ target: String, in playback: SpikePlayback) -> some View {
        modifier(SpikeTargetModifier(playback: playback, target: target))
    }
}
