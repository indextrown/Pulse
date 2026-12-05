#if os(macOS)
import Foundation
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import Pulse
@testable import PulseCore

/// README의 이징 · 재생 GIF를 프레임 단위로 렌더링해요.
///
/// 시뮬레이터 녹화는 프레임을 잃어서 GIF가 끊겨 보여요. 여기서는 Pulse의 재생 계산(`MotionTrack`)으로
/// 1/50초마다 값을 구하고 같은 View를 `ImageRenderer`로 그려, 프레임 간격이 일정한 PNG를 만들어요.
/// 평소 테스트에서는 건너뛰고, `PULSE_README_FRAMES`에 출력 폴더를 넘길 때만 돌아요.
///
/// ```sh
/// sh Scripts/render-readme-gifs.sh
/// ```
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["PULSE_README_FRAMES"] != nil))
struct ReadmeGIFRenderer {
    static let fps = 50.0

    private var output: URL {
        URL(fileURLWithPath: ProcessInfo.processInfo.environment["PULSE_README_FRAMES"] ?? NSTemporaryDirectory())
    }

    @Test func easingFrames() throws {
        let bezier: [(String, Easing, String)] = [
            ("ease", .bezier(.ease), "균형 있게 가속하고 감속해요"),
            ("out", .bezier(.out), "빠르게 출발하고 부드럽게 멈춰요"),
            ("expo", .bezier(.expo), "초반에 거의 도착하고 길게 감속해요"),
            ("back", .bezier(.back), "끝을 살짝 지나쳤다가 돌아와요"),
        ]
        for (name, easing, caption) in bezier {
            try renderEasing(file: "easing-\(name)", token: ".bezier(.\(name))", caption: caption, easing: easing, duration: 0.8, window: 1.0, period: 1.8)
        }

        let spring: [(Easing.Spring, String)] = [
            (.quick, "0.25초 · 가장 빠르고 직접적이에요"),
            (.small, "0.38초 · 작은 변화에 빠르게 반응해요"),
            (.medium, "0.35초 · 약한 반동을 더해요"),
            (.basic, "0.50초 · 일반적인 상태 변화예요"),
            (.large, "0.55초 · 분명한 반동을 더해요"),
            (.slow, "1.10초 · 반동 없이 천천히 정착해요"),
        ]
        for (token, caption) in spring {
            try renderEasing(file: "spring-\(token.rawValue)", token: ".spring(.\(token.rawValue))", caption: caption, easing: .spring(token), duration: nil, window: 1.4, period: 2.2)
        }
    }

    @Test func playFrames() throws {
        let effects: [(String, AnimateEffect)] = [("pop", .pop), ("bounce", .bounce), ("wiggle", .wiggle), ("shiver", .shiver)]
        var segments: [(name: String, track: MotionTrack, start: Double)] = []
        var start = 0.3
        for (name, effect) in effects {
            let track = MotionTrack(motions: effect.motions)
            segments.append((name, track, start))
            start += max(track.settleDuration, 0.6) + 0.35
        }

        try render(file: "concept-play", duration: start) { time in
            let current = segments.last { $0.start <= time }
            let values = current.map { $0.track.values(at: time - $0.start) } ?? MotionValues()
            return PlayFrame(selected: current?.name, values: values)
        }
    }

    @Test func transitionFrames() throws {
        let presets: [AnimateTransition] = [.slide, .scale, .fade]
        let removal = presets.map { MotionTrack(motions: $0.reversed.motions) }
        let insertion = presets.map { MotionTrack(motions: $0.motions) }
        let removalLength = removal.map(\.settleDuration).max() ?? 0
        let insertionLength = insertion.map(\.settleDuration).max() ?? 0

        let removeAt = 0.6
        let insertAt = removeAt + removalLength + 0.45
        let end = insertAt + insertionLength + 0.8

        try render(file: "concept-transition", duration: end) { time in
            let values: [MotionValues?]
            let phase: String
            if time < removeAt {
                values = presets.map { _ in MotionValues() }
                phase = "insertion"
            } else if time < removeAt + removalLength {
                values = removal.map { $0.values(at: time - removeAt) }
                phase = "removal = reversed"
            } else if time < insertAt {
                values = presets.map { _ in nil }
                phase = "removal = reversed"
            } else {
                values = insertion.map { $0.values(at: time - insertAt) }
                phase = "insertion"
            }
            return TransitionFrame(phase: phase, isShown: time < removeAt || time >= insertAt, values: values)
        }
    }

    @Test func timelineFrames() throws {
        let ids = ["icon", "title", "row1", "row2", "row3"].map(TargetID.init)
        let timeline = Timeline {
            serial {
                Pulse(target: ids[0]) { AnimateTransition.scale }
                Pulse(target: ids[1]) { AnimateTransition.slide }
                stagger(interval: 0.08) {
                    Pulse(target: ids[2]) { AnimateTransition.slide }
                    Pulse(target: ids[3]) { AnimateTransition.slide }
                    Pulse(target: ids[4]) { AnimateTransition.slide }
                }
            }
        }
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(timeline: timeline))
        let lead = 0.4
        let settle = plan.settleDuration.timeInterval

        func span(_ id: TargetID) -> ClosedRange<Double> {
            let segments = plan.tracks[id] ?? []
            return (segments.first?.start.timeInterval ?? 0)...(segments.last?.end.timeInterval ?? 0)
        }
        let steps: [(String, ClosedRange<Double>)] = [
            ("icon · .scale", span(ids[0])),
            ("title · .slide", span(ids[1])),
            ("stagger(0.08) · rows", span(ids[2]).lowerBound...span(ids[4]).upperBound),
        ]

        try render(file: "concept-timeline", duration: lead + settle + 1.0) { time in
            let t = time - lead
            let values = ids.map { plan.sample($0, at: t < 0 ? nil : .seconds(t)) }
            let active = steps.firstIndex { $0.1.contains(t) }
            return TimelineFrame(values: values, steps: steps.map(\.0), active: active, done: t > settle)
        }
    }

    @Test func parallelFrames() throws {
        let ids = ["photo", "title", "badge"].map(TargetID.init)
        let timeline = Timeline {
            parallel {
                Pulse(target: ids[0]) { AnimateTransition.scale }
                Pulse(target: ids[1]) { AnimateTransition.slide }
                Pulse(target: ids[2]) { AnimateTransition.fade }
            }
        }
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(timeline: timeline))
        let lead = 0.4
        let settle = plan.settleDuration.timeInterval

        func span(_ id: TargetID) -> ClosedRange<Double> {
            let segments = plan.tracks[id] ?? []
            return (segments.first?.start.timeInterval ?? 0)...(segments.last?.end.timeInterval ?? 0)
        }
        let names = ["photo · .scale", "title · .slide", "badge · .fade"]
        let spans = ids.map(span)

        try render(file: "concept-parallel", duration: lead + settle + 1.0) { time in
            let t = time - lead
            let values = ids.map { plan.sample($0, at: t < 0 ? nil : .seconds(t)) }
            let rows = zip(names, spans).map { name, span in
                ParallelFrame.Row(
                    name: name,
                    duration: span.upperBound - span.lowerBound,
                    progress: min(max((t - span.lowerBound) / (span.upperBound - span.lowerBound), 0), 1)
                )
            }
            return ParallelFrame(values: values, rows: rows, time: max(t, 0), done: t > settle)
        }
    }

    // MARK: - Rendering

    private func renderEasing(file: String, token: String, caption: String, easing: Easing, duration: Double?, window: Double, period: Double) throws {
        let travel = 150.0
        let track = MotionTrack(motions: [Motion(properties: [.translateX(from: 0, to: travel)], easing: easing, duration: duration)])
        // 곡선은 프레임보다 촘촘히 표본을 떠서 매끈하게 그려요.
        let curveStep = 1.0 / 240
        try render(file: file, duration: period) { time in
            var points: [CGPoint] = []
            var t = 0.0
            while t <= min(time, window) + 0.0001 {
                points.append(CGPoint(x: t / window, y: track.values(at: t).translateX / travel))
                t += curveStep
            }
            if time > 0, time <= window {
                points.append(CGPoint(x: time / window, y: track.values(at: time).translateX / travel))
            }
            return EasingFrame(
                token: token,
                caption: caption,
                points: time == 0 ? [] : points,
                offset: track.values(at: time).translateX,
                travel: travel,
                compact: duration == nil
            )
        }
    }

    private func render(file: String, duration: Double, frame: (Double) -> some View) throws {
        let folder = output.appendingPathComponent(file, isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let count = Int((duration * Self.fps).rounded())
        for index in 0..<count {
            let renderer = ImageRenderer(content: frame(Double(index) / Self.fps).environment(\.colorScheme, .dark))
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            let url = folder.appendingPathComponent(String(format: "f%04d.png", index))
            let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, nil)
            #expect(CGImageDestinationFinalize(destination))
        }
    }
}

// MARK: - Frames

private let canvasWidth: CGFloat = 440

private struct EasingFrame: View {
    let token: String
    let caption: String
    let points: [CGPoint]
    let offset: Double
    let travel: Double
    let compact: Bool

    private let range: ClosedRange<Double> = -0.15...1.25

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(token)
                    .font(.system(size: 17, weight: .bold, design: .monospaced))
                Spacer()
                Text(caption)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }

            HStack(spacing: 16) {
                Canvas { context, size in
                    func point(_ p: CGPoint) -> CGPoint {
                        CGPoint(x: p.x * size.width, y: size.height * (1 - (p.y - range.lowerBound) / (range.upperBound - range.lowerBound)))
                    }
                    var guides = Path()
                    for value in [0.0, 1.0] {
                        guides.move(to: point(CGPoint(x: 0, y: value)))
                        guides.addLine(to: point(CGPoint(x: 1, y: value)))
                    }
                    context.stroke(guides, with: .color(.white.opacity(0.18)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    guard let last = points.last else { return }
                    var curve = Path()
                    curve.addLines(points.map(point))
                    context.stroke(curve, with: .color(.cyan), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    let head = point(last)
                    context.fill(Path(ellipseIn: CGRect(x: head.x - 4, y: head.y - 4, width: 8, height: 8)), with: .color(.white))
                }
                .frame(width: 150, height: compact ? 72 : 96)
                .background(.white.opacity(0.04), in: .rect(cornerRadius: 10))

                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.1)).frame(height: 4)
                    Circle().fill(.white.opacity(0.25)).frame(width: 10, height: 10).offset(x: travel + 11)
                    RoundedRectangle(cornerRadius: 8)
                        .fill(.cyan.gradient)
                        .frame(width: 32, height: 32)
                        .offset(x: offset)
                }
                .frame(width: travel + 40, alignment: .leading)
            }
        }
        .padding(12)
        .background(Color(white: 0.06), in: .rect(cornerRadius: 16))
        .padding(8)
        .frame(width: canvasWidth)
        .background(.black)
        .foregroundStyle(.white)
    }
}

/// 왼쪽에 종, 오른쪽에 버튼 네 개를 두는 가로형 화면이에요.
private struct PlayFrame: View {
    let selected: String?
    let values: MotionValues

    var body: some View {
        HStack(spacing: 18) {
            RoundedRectangle(cornerRadius: 26)
                .fill(.orange.gradient)
                .frame(width: 112, height: 112)
                .overlay {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 50))
                }
                .motionValues(values)
                .frame(width: 150, height: 170)

            VStack(alignment: .leading, spacing: 10) {
                Text("bell.play(.\(selected ?? "pop"))")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    GridRow { button("pop"); button("bounce") }
                    GridRow { button("wiggle"); button("shiver") }
                }
            }
        }
        .padding(16)
        .frame(width: canvasWidth)
        .background(Color(white: 0.06), in: .rect(cornerRadius: 16))
        .padding(8)
        .background(.black)
        .foregroundStyle(.white)
    }

    private func button(_ name: String) -> some View {
        Text(name)
            .font(.system(size: 15, weight: .bold, design: .monospaced))
            .frame(width: 106, height: 40)
            .background(selected == name ? Color.yellow.opacity(0.9) : Color.white.opacity(0.14), in: .rect(cornerRadius: 12))
            .foregroundStyle(selected == name ? .black : .white)
    }
}

/// 왼쪽에 성공 화면, 오른쪽에 지금 재생 중인 단계를 두는 가로형 화면이에요.
private struct TimelineFrame: View {
    let values: [MotionValues]
    let steps: [String]
    let active: Int?
    let done: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 8) {
                Circle()
                    .fill(.green.gradient)
                    .frame(width: 44, height: 44)
                    .overlay { Image(systemName: "checkmark").font(.system(size: 20, weight: .bold)) }
                    .motionValues(values[0])
                Text("송금했어요")
                    .font(.system(size: 16, weight: .bold))
                    .motionValues(values[1])
                ForEach(0..<3) { index in
                    HStack {
                        Text(["받는 분", "보낸 금액", "출금 계좌"][index])
                            .foregroundStyle(.white.opacity(0.6))
                        Spacer()
                        Text(["김펄스", "48,000원", "Pulse 1234"][index])
                    }
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(Color(white: 0.16), in: .rect(cornerRadius: 8))
                    .motionValues(values[2 + index])
                }
            }
            .frame(width: 190)

            VStack(alignment: .leading, spacing: 8) {
                Text("Timeline · serial")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(spacing: 8) {
                        Text("\(index + 1)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .frame(width: 20, height: 20)
                            .background(active == index ? Color.yellow : Color.white.opacity(0.14), in: .circle)
                            .foregroundStyle(active == index ? .black : .white)
                        Text(step)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(active == index ? .yellow : .white.opacity(0.7))
                    }
                }
                Text(done ? "끝" : (active == nil ? "대기" : "재생 중"))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: canvasWidth)
        .background(Color(white: 0.06), in: .rect(cornerRadius: 16))
        .padding(8)
        .background(.black)
        .foregroundStyle(.white)
    }
}

/// 사진 · 제목 · 배지가 같은 순간에 시작하고, 오른쪽 막대로 각자 언제 끝나는지 보여 주는 화면이에요.
private struct ParallelFrame: View {
    struct Row {
        let name: String
        let duration: Double
        let progress: Double
    }

    let values: [MotionValues]
    let rows: [Row]
    let time: Double
    let done: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: [.orange, .pink], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 150, height: 92)
                    .overlay { Image(systemName: "mountain.2.fill").font(.system(size: 30)) }
                    .motionValues(values[0])
                Text("한라산 일출")
                    .font(.system(size: 15, weight: .bold))
                    .motionValues(values[1])
                Text("NEW")
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.green, in: .capsule)
                    .foregroundStyle(.black)
                    .motionValues(values[2])
            }
            .frame(width: 150, alignment: .leading)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Timeline · parallel")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                    Spacer()
                    Text(String(format: "t = %.2fs", time))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                }
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    let running = row.progress > 0 && row.progress < 1
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(row.name)
                            Spacer()
                            Text(String(format: "%.2fs", row.duration))
                                .foregroundStyle(.white.opacity(0.5))
                        }
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(running ? .yellow : .white.opacity(0.75))
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.12))
                                Capsule()
                                    .fill(running ? Color.yellow : Color.white.opacity(0.55))
                                    .frame(width: proxy.size.width * row.progress)
                            }
                        }
                        .frame(height: 6)
                    }
                }
                Text(done ? "끝 · 모두 같은 순간에 시작했어요" : (time == 0 ? "대기" : "재생 중 · 함께 시작, 각자 끝나요"))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .padding(16)
        .frame(width: canvasWidth)
        .background(Color(white: 0.06), in: .rect(cornerRadius: 16))
        .padding(8)
        .background(.black)
        .foregroundStyle(.white)
    }
}

/// 사진 카드(.scale) 옆에 알림 배너(.slide)와 안내 배지(.fade)를 두는 가로형 화면이에요.
private struct TransitionFrame: View {
    let phase: String
    let isShown: Bool
    let values: [MotionValues?]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(".transition(.pulse(_:))")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                Spacer()
                Text(phase)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.yellow)
            }

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    slot(".slide", height: 60, values: values[0]) { notification }
                    slot(".fade", height: 34, values: values[2]) { badge }
                }
                slot(".scale", height: 126, values: values[1]) { photo }
                    .frame(width: 150)
            }
        }
        .padding(16)
        .frame(width: canvasWidth)
        .background(Color(white: 0.06), in: .rect(cornerRadius: 16))
        .padding(8)
        .background(.black)
        .foregroundStyle(.white)
    }

    private func slot(_ label: String, height: CGFloat, values: MotionValues?, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(".pulse(\(label))")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.yellow.opacity(0.85))
            ZStack(alignment: .topLeading) {
                if let values {
                    content().motionValues(values)
                }
            }
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        }
    }

    private var notification: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 8)
                .fill(.green.gradient)
                .frame(width: 32, height: 32)
                .overlay { Image(systemName: "message.fill").font(.system(size: 14, weight: .semibold)) }
            VStack(alignment: .leading, spacing: 2) {
                Text("메시지").font(.system(size: 13, weight: .semibold))
                Text("내일 회의는 10시로 옮겼어요").font(.system(size: 12)).foregroundStyle(.white.opacity(0.8))
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.17), in: .rect(cornerRadius: 14))
    }

    private var photo: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Color(red: 0.98, green: 0.62, blue: 0.36), Color(red: 0.55, green: 0.32, blue: 0.62)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay { Image(systemName: "mountain.2.fill").font(.system(size: 30)).foregroundStyle(.white.opacity(0.85)) }
                .frame(height: 84)
            Text("한라산 일출")
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
        }
        .frame(height: 126)
        .background(Color(white: 0.17))
        .clipShape(.rect(cornerRadius: 14))
    }

    private var badge: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
            Text("새 기능이 추가됐어요")
        }
        .font(.system(size: 12, weight: .semibold))
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Color(white: 0.22), in: .capsule)
    }
}
#endif
