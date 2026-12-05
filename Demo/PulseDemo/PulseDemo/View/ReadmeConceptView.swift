//
//  ReadmeConceptView.swift
//  PulseDemo
//

import SwiftUI
import Pulse

/// README의 개념 설명 GIF용 화면이에요. 칸 하나가 GIF 하나가 되도록 잘라서 녹화해요.
///
/// 모든 칸은 `period`마다 처음부터 다시 재생해서, 한 주기만 잘라도 끊김 없이 반복돼요.

// MARK: - 이징 토큰

/// 이징 토큰마다 진행 곡선과 움직임을 함께 보여 줘요.
@MainActor
struct EasingConceptView: View {
    enum Kind { case bezier, spring }

    let kind: Kind
    @State private var tick = 0

    private var period: Double { kind == .bezier ? 1.8 : 2.2 }
    /// 곡선을 그리는 시간 폭이에요. 가장 긴 토큰이 들어가도록 잡아요.
    private var window: Double { kind == .bezier ? 1.0 : 1.4 }

    private var rows: [(token: String, easing: Easing, duration: Double?, caption: String)] {
        switch kind {
        case .bezier:
            [
                (".bezier(.ease)", .bezier(.ease), 0.8, "균형 있게 가속하고 감속해요"),
                (".bezier(.out)", .bezier(.out), 0.8, "빠르게 출발하고 부드럽게 멈춰요"),
                (".bezier(.expo)", .bezier(.expo), 0.8, "초반에 거의 도착하고 길게 감속해요"),
                (".bezier(.back)", .bezier(.back), 0.8, "끝을 살짝 지나쳤다가 돌아와요"),
            ]
        case .spring:
            [
                (".spring(.quick)", .spring(.quick), nil, "0.25초 · 가장 빠르고 직접적이에요"),
                (".spring(.small)", .spring(.small), nil, "0.38초 · 작은 변화에 빠르게 반응해요"),
                (".spring(.medium)", .spring(.medium), nil, "0.35초 · 약한 반동을 더해요"),
                (".spring(.basic)", .spring(.basic), nil, "0.50초 · 일반적인 상태 변화예요"),
                (".spring(.large)", .spring(.large), nil, "0.55초 · 분명한 반동을 더해요"),
                (".spring(.slow)", .spring(.slow), nil, "1.10초 · 반동 없이 천천히 정착해요"),
            ]
        }
    }

    var body: some View {
        PreviewCanvas {
            VStack(spacing: kind == .bezier ? 18 : 10) {
                ForEach(rows, id: \.token) { row in
                    EasingConceptRow(
                        token: row.token,
                        caption: row.caption,
                        easing: row.easing,
                        duration: row.duration,
                        window: window,
                        tick: tick,
                        compact: kind == .spring
                    )
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .foregroundStyle(.white)
        }
        .navigationTitle(kind == .bezier ? "Bezier" : "Spring")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .loopTick($tick, period: period)
    }
}

private struct EasingConceptRow: View {
    let token: String
    let caption: String
    let easing: Easing
    let duration: Double?
    let window: Double
    let tick: Int
    let compact: Bool

    @PulseTarget private var target
    @State private var recorder = CurveRecorder()

    private let travel: CGFloat = 150

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(token)
                    .font(.system(size: 17, weight: .bold, design: .monospaced))
                Spacer()
                Text(caption)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }

            HStack(spacing: 16) {
                CurveGraph(target: target, recorder: recorder, travel: travel, window: window, tick: tick)
                    .frame(width: 150, height: compact ? 72 : 96)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.1))
                        .frame(height: 4)
                    Circle()
                        .fill(.white.opacity(0.25))
                        .frame(width: 10, height: 10)
                        .offset(x: travel + 11)
                    RoundedRectangle(cornerRadius: 8)
                        .fill(.cyan.gradient)
                        .frame(width: 32, height: 32)
                        .pulseTarget(target)
                }
                .frame(width: travel + 40, alignment: .leading)
            }
        }
        .padding(12)
        .background(.white.opacity(0.05), in: .rect(cornerRadius: 16))
        .onChange(of: tick) {
            target.play {
                Motion(properties: [.translateX(from: 0, to: travel)], easing: easing, duration: duration)
            }
        }
    }
}

/// 재생 중인 Target의 이동 거리를 시간 순으로 모아 진행 곡선을 그려요.
@MainActor
private final class CurveRecorder {
    var tick = -1
    var start = Date()
    var points: [CGPoint] = []
}

private struct CurveGraph: View {
    let target: PulseTarget
    let recorder: CurveRecorder
    let travel: CGFloat
    let window: Double
    let tick: Int

    /// 반동을 담을 수 있게 위아래 여유를 둬요.
    private let range: ClosedRange<Double> = -0.15...1.25

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { canvas, size in
                if recorder.tick != tick {
                    recorder.tick = tick
                    recorder.start = context.date
                    recorder.points = []
                }
                let elapsed = context.date.timeIntervalSince(recorder.start)
                if elapsed <= window {
                    recorder.points.append(CGPoint(x: elapsed / window, y: target.values.translateX / travel))
                }

                func point(_ p: CGPoint) -> CGPoint {
                    CGPoint(
                        x: p.x * size.width,
                        y: size.height * (1 - (p.y - range.lowerBound) / (range.upperBound - range.lowerBound))
                    )
                }

                var guides = Path()
                for value in [0.0, 1.0] {
                    guides.move(to: point(CGPoint(x: 0, y: value)))
                    guides.addLine(to: point(CGPoint(x: 1, y: value)))
                }
                canvas.stroke(guides, with: .color(.white.opacity(0.18)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))

                guard let last = recorder.points.last else { return }
                var curve = Path()
                curve.addLines(recorder.points.map(point))
                canvas.stroke(curve, with: .color(.cyan), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                let head = point(last)
                canvas.fill(Path(ellipseIn: CGRect(x: head.x - 4, y: head.y - 4, width: 8, height: 8)), with: .color(.white))
            }
        }
        .background(.white.opacity(0.04), in: .rect(cornerRadius: 10))
    }
}

// MARK: - Motion과 재생 시점

/// Property, Motion 잇기, Haptic, 나타날 때 재생을 칸으로 나눠 보여 줘요.
@MainActor
struct MotionConceptView: View {
    @State private var tick = 0

    var body: some View {
        PreviewCanvas {
            VStack(spacing: 14) {
                PropertyConceptCell(tick: tick)
                SequenceConceptCell(tick: tick)
                AppearConceptCell(tick: tick)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .foregroundStyle(.white)
        }
        .navigationTitle("Motion")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .loopTick($tick, period: 2.0)
    }
}

/// Property 다섯 가지를 칸마다 하나씩 바꿔요.
private struct PropertyConceptCell: View {
    let tick: Int

    var body: some View {
        ConceptCell(title: "MotionProperty", caption: "바뀌는 값 하나") {
            HStack(spacing: 10) {
                tile("opacity", "0 → 1", .blue, .opacity(from: 0, to: 1))
                tile("scale", "0.4 → 1", .purple, .scale(from: 0.4, to: 1))
                tile("translateX", "-28 → 0", .cyan, .translateX(from: -28, to: 0))
                tile("translateY", "28 → 0", .teal, .translateY(from: 28, to: 0))
                tile("rotation", "-180 → 0", .orange, .rotation(from: -180, to: 0))
            }
        }
    }

    private func tile(_ name: String, _ range: String, _ color: Color, _ property: MotionProperty) -> some View {
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 12)
                .fill(color.gradient)
                .aspectRatio(1, contentMode: .fit)
                .pulse(trigger: tick) {
                    Motion(properties: [property], easing: .spring(.basic))
                }
            Text(name)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(range)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
    }
}

/// 블록의 Motion이 위에서 아래로 이어지고, 그 사이의 Haptic이 경계에서 울리는 모습이에요.
private struct SequenceConceptCell: View {
    let tick: Int

    @State private var startedAt = Date()

    private let first = 0.3
    private let second = 0.55

    var body: some View {
        ConceptCell(title: "Motion → Haptic → Motion", caption: "차례로 재생해요") {
            HStack(spacing: 18) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(.pink.gradient)
                    .frame(width: 84, height: 84)
                    .pulse(trigger: tick) {
                        Motion(properties: [.scale(from: 1, to: 1.4)], easing: .bezier(.out), duration: 0.3)
                        Haptic.impact(.light)
                        Motion(properties: [.scale(from: 1.4, to: 1)], easing: .spring(.large))
                    }

                TimelineView(.animation) { context in
                    let elapsed = context.date.timeIntervalSince(startedAt)
                    let total = first + second
                    let progress = min(max(elapsed / total, 0), 1)
                    let isBuzzing = elapsed >= first && elapsed < first + 0.25

                    VStack(alignment: .leading, spacing: 8) {
                        GeometryReader { proxy in
                            let width = proxy.size.width
                            ZStack(alignment: .leading) {
                                HStack(spacing: 3) {
                                    segment("Motion 1", "bezier(.out) 0.3초", width * first / total - 1.5, .pink, active: elapsed < first)
                                    segment("Motion 2", "spring(.large)", width * second / total - 1.5, .purple, active: elapsed >= first && elapsed < total)
                                }
                                Rectangle()
                                    .fill(.white)
                                    .frame(width: 2, height: 52)
                                    .offset(x: width * progress - 1)
                            }
                        }
                        .frame(height: 52)

                        HStack(spacing: 6) {
                            Image(systemName: "iphone.radiowaves.left.and.right")
                            Text("Haptic.impact(.light)")
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        }
                        .foregroundStyle(isBuzzing ? .yellow : .white.opacity(0.35))
                        .scaleEffect(isBuzzing ? 1.08 : 1, anchor: .leading)
                    }
                }
            }
        }
        .onChange(of: tick) { startedAt = Date() }
    }

    private func segment(_ title: String, _ detail: String, _ width: CGFloat, _ color: Color, active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
            Text(detail)
                .font(.system(size: 9, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 6)
        .frame(width: max(width, 0), height: 52, alignment: .leading)
        .background(color.opacity(active ? 0.75 : 0.3), in: .rect(cornerRadius: 8))
    }
}

/// 주기마다 카드를 새로 넣어 `pulseOnAppear`가 나타날 때 한 번 재생하는 모습이에요.
private struct AppearConceptCell: View {
    let tick: Int

    var body: some View {
        ConceptCell(title: ".pulseOnAppear", caption: "나타날 때 한 번 재생해요") {
            HStack(spacing: 10) {
                ForEach(0..<3) { index in
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color(white: 0.2))
                        .overlay(alignment: .leading) {
                            VStack(alignment: .leading, spacing: 5) {
                                Capsule().fill(.white.opacity(0.7)).frame(width: 46, height: 8)
                                Capsule().fill(.white.opacity(0.35)).frame(width: 64, height: 6)
                            }
                            .padding(12)
                        }
                        .frame(height: 64)
                        .pulseOnAppear {
                            Motion(
                                properties: [.opacity(from: 0, to: 1), .translateY(from: 16, to: 0)],
                                easing: .spring(.basic),
                                delay: Double(index) * 0.08
                            )
                        }
                }
            }
            // tick이 바뀔 때마다 새 View로 다시 나타나요.
            .id(tick)
        }
    }
}

private struct ConceptCell<Content: View>: View {
    let title: String
    let caption: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                Spacer()
                Text(caption)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }
            content
        }
        .padding(14)
        .background(.white.opacity(0.05), in: .rect(cornerRadius: 18))
    }
}

// MARK: - 반복 주기

private struct LoopTick: ViewModifier {
    @Binding var tick: Int
    let period: Double

    func body(content: Content) -> some View {
        content.task {
            try? await Task.sleep(for: .seconds(0.6))
            while !Task.isCancelled {
                tick += 1
                try? await Task.sleep(for: .seconds(period))
            }
        }
    }
}

private extension View {
    /// 화면이 보이는 동안 `period`마다 `tick`을 1씩 올려요.
    func loopTick(_ tick: Binding<Int>, period: Double) -> some View {
        modifier(LoopTick(tick: tick, period: period))
    }
}

#Preview("Bezier") { NavigationStack { EasingConceptView(kind: .bezier) } }
#Preview("Spring") { NavigationStack { EasingConceptView(kind: .spring) } }
#Preview("Motion") { NavigationStack { MotionConceptView() } }
