//
//  PerformanceMeasurementView.swift
//  PulseDemo
//

import os
import QuartzCore
import SwiftUI
import Pulse

/// Target N개를 stagger로 재생하며 프레임 간격과 원점까지 시간을 잽니다.
///
/// 측정 절차와 판정 기준은 `docs/03_performance-measurement/tech-spec.md`에 있습니다.
/// 지표는 재생이 끝날 때 한 번만 갱신해, 측정하는 동안 줄 N개가 다시 그려지지 않게 합니다.
@MainActor
struct PerformanceMeasurementView: View {
    enum EasingChoice: String, CaseIterable, Identifiable {
        case springBasic = "spring.basic"
        case springMedium = "spring.medium"
        case bezierOut = "bezier.out"

        var id: Self { self }

        var motion: Motion {
            switch self {
            case .springBasic:
                Motion(.opacity(from: 0, to: 1), .translateX(from: -40, to: 0), easing: .spring(.basic))
            case .springMedium:
                Motion(.opacity(from: 0, to: 1), .translateX(from: -40, to: 0), easing: .spring(.medium))
            case .bezierOut:
                Motion(.opacity(from: 0, to: 1), .translateX(from: -40, to: 0), easing: .bezier(.out), duration: 0.3)
            }
        }
    }

    @State private var rowCount = 50
    @State private var easing = EasingChoice.springBasic
    @State private var hint = FrameRateHint.Rate.none
    @State private var probe = FrameProbe()
    @State private var frameRateHint = FrameRateHint()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            controls
            Text(probe.summary)
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            FrameProbeView(probe: probe)
            VStack(spacing: 2) {
                ForEach(0..<rowCount, id: \.self) { index in
                    MeasurementRow(index: index)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .navigationTitle("성능 측정")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Replay") { play() }
            }
        }
        .onChange(of: hint) { _, rate in
            frameRateHint.set(rate)
        }
        .onDisappear {
            frameRateHint.set(.none)
        }
        .task {
            if Self.isAutorunRequested {
                await runMatrix()
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Picker("N", selection: $rowCount) {
                    Text("10").tag(10)
                    Text("50").tag(50)
                }
                .pickerStyle(.segmented)
                .frame(width: 110)

                Picker("이징", selection: $easing) {
                    ForEach(EasingChoice.allCases) { choice in
                        Text(choice.rawValue).tag(choice)
                    }
                }
                .pickerStyle(.segmented)
            }
            Picker("갱신률 힌트", selection: $hint) {
                ForEach(FrameRateHint.Rate.allCases) { rate in
                    Text(rate.title).tag(rate)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    /// 실행 인자 `-perf-autorun`이 있으면 N(10 · 50) × 이징 3종을 칸마다 정해진 횟수만큼 재생합니다.
    ///
    /// `-perf-30hz` · `-perf-120hz`는 갱신률 힌트를 켜고, `-perf-runs <횟수>`는 칸마다 재생 횟수(기본 5)를 정합니다.
    /// 결과는 재생마다 `PERF` 줄로 콘솔에 남깁니다.
    static var isAutorunRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-perf-autorun")
    }

    private func runMatrix() async {
        let arguments = ProcessInfo.processInfo.arguments
        let runs = arguments.firstIndex(of: "-perf-runs")
            .flatMap { arguments.indices.contains($0 + 1) ? Int(arguments[$0 + 1]) : nil } ?? 5
        hint = arguments.contains("-perf-30hz") ? .hz30 : arguments.contains("-perf-120hz") ? .hz120 : .none
        NSLog(
            "PERF START runs=%d 힌트=%@ 저전력=%@ 화면최대=%dHz",
            runs,
            hint.title,
            ProcessInfo.processInfo.isLowPowerModeEnabled ? "켬" : "끔",
            UIScreen.main.maximumFramesPerSecond
        )

        for count in [10, 50] {
            for choice in EasingChoice.allCases {
                rowCount = count
                easing = choice
                // 줄이 마운트되고 화면이 가라앉을 때까지 기다립니다.
                try? await Task.sleep(for: .milliseconds(600))
                for _ in 0..<runs {
                    await withCheckedContinuation { continuation in
                        play { continuation.resume() }
                    }
                    try? await Task.sleep(for: .milliseconds(300))
                }
            }
        }
        NSLog("PERF DONE 힌트 링크 평균=%@ms", frameRateHint.averageTickInterval.map { String(format: "%.2f", $0) } ?? "-")
    }

    private func play(onEnd: (() -> Void)? = nil) {
        let motion = easing.motion
        let count = rowCount
        let label = "N=\(rowCount) \(easing.rawValue)\(hint == .none ? "" : " " + hint.title)"
        probe.begin(label: label)
        let playback = Timeline {
            stagger(interval: 0.03) {
                for index in 0..<count {
                    Pulse(target: MeasurementRow.targetID(index)) { motion }
                }
            }
        }
        .play()
        .onCompletion { [probe] state in
            probe.end(state: state)
            onEnd?()
        }
        probe.attach(playback)
    }
}

/// 측정 대상 한 줄입니다. 이름 Target이라 부모가 `TargetID`로 재생합니다.
private struct MeasurementRow: View {
    let index: Int
    @PulseTarget private var target: PulseTarget

    init(index: Int) {
        self.index = index
        _target = PulseTarget(Self.targetID(index).rawValue, .hidden)
    }

    static func targetID(_ index: Int) -> TargetID {
        TargetID("perf-row-\(index)")
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(String(format: "%02d", index))
                .font(.system(size: 8).monospaced())
                .foregroundStyle(.secondary)
            Capsule()
                .fill(Color.blue.gradient)
                .frame(height: 9)
        }
        .frame(height: 10)
        .pulseTarget(target)
    }
}

/// 재생 중에만 돌아가는 별도 `TimelineView(.animation)`입니다. Pulse Target과 같은 `context.date`를 기록합니다.
private struct FrameProbeView: View {
    let probe: FrameProbe

    var body: some View {
        TimelineView(.animation(paused: !probe.isRecording)) { context in
            Color.clear
                .frame(height: 1)
                .onChange(of: context.date) { _, date in
                    probe.record(date)
                }
        }
    }
}

/// 프레임 간격과 원점까지 시간을 모읍니다.
///
/// 프레임마다 바뀌는 값은 관찰하지 않고, `isRecording`과 `summary`만 재생 시작과 끝에 바뀝니다.
@MainActor
@Observable
final class FrameProbe {
    private(set) var isRecording = false
    private(set) var summary = "Replay를 누르면 재생이 끝날 때 지표가 나와요."

    @ObservationIgnored private var label = ""
    @ObservationIgnored private var startedAt = Date()
    @ObservationIgnored private var lastFrame: Date?
    @ObservationIgnored private var intervals: [TimeInterval] = []
    @ObservationIgnored private var originDelay: TimeInterval?
    @ObservationIgnored private var playback: PulsePlayback?
    @ObservationIgnored private var signpostID: OSSignpostID?

    private static let log = OSLog(subsystem: "PulseDemo.PerformanceMeasurement", category: .pointsOfInterest)
    private static let signpostName: StaticString = "PulseReplay"
    private static let slowInterval: TimeInterval = 0.025

    func begin(label: String) {
        finishSignpost()
        self.label = label
        startedAt = Date()
        lastFrame = nil
        intervals = []
        originDelay = nil
        playback = nil
        let id = OSSignpostID(log: Self.log)
        signpostID = id
        os_signpost(.animationBegin, log: Self.log, name: Self.signpostName, signpostID: id, "%{public}s", label)
        isRecording = true
    }

    func attach(_ playback: PulsePlayback) {
        self.playback = playback
        if playback.state != .armed {
            originDelay = Date().timeIntervalSince(startedAt)
        }
    }

    func record(_ date: Date) {
        guard isRecording else { return }
        if let lastFrame {
            intervals.append(date.timeIntervalSince(lastFrame))
        }
        lastFrame = date
        if originDelay == nil, let playback, playback.state != .armed {
            originDelay = date.timeIntervalSince(startedAt)
        }
    }

    func end(state: PulsePlayback.State) {
        guard isRecording else { return }
        finishSignpost()
        isRecording = false
        summary = Self.format(label: label, state: state, intervals: intervals, originDelay: originDelay)
        NSLog("PERF %@", summary.replacingOccurrences(of: "\n", with: " | "))
    }

    private func finishSignpost() {
        guard let signpostID else { return }
        os_signpost(.end, log: Self.log, name: Self.signpostName, signpostID: signpostID)
        self.signpostID = nil
    }

    private static func format(
        label: String,
        state: PulsePlayback.State,
        intervals: [TimeInterval],
        originDelay: TimeInterval?
    ) -> String {
        let ms = { (value: TimeInterval) in String(format: "%.1f", value * 1000) }
        let average = intervals.isEmpty ? 0 : intervals.reduce(0, +) / Double(intervals.count)
        let maximum = intervals.max() ?? 0
        let slow = intervals.filter { $0 > slowInterval }.count
        let origin = originDelay.map(ms) ?? "-"
        return """
        \(label) · \(state)
        프레임 \(intervals.count + 1) · 평균 \(ms(average))ms · 최대 \(ms(maximum))ms · 25ms 초과 \(slow) · 원점까지 \(origin)ms
        """
    }
}

/// 화면 갱신률을 요청하는 빈 CADisplayLink입니다. 강제가 아니라 힌트라 실제 간격은 지표로 확인합니다.
///
/// 30Hz는 낮은 갱신률에서의 원점 지연을, 120Hz는 다른 곳의 요청에 Pulse의 TimelineView가 따라가는지를 봅니다.
@MainActor
final class FrameRateHint: NSObject {
    enum Rate: String, CaseIterable, Identifiable {
        case none
        case hz30
        case hz120

        var id: Self { self }

        var title: String {
            switch self {
            case .none: "힌트 없음"
            case .hz30: "30Hz 힌트"
            case .hz120: "120Hz 힌트"
            }
        }

        var range: CAFrameRateRange? {
            switch self {
            case .none: nil
            case .hz30: CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
            case .hz120: CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
            }
        }
    }

    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval?
    private var tickIntervals: [CFTimeInterval] = []

    /// 힌트 CADisplayLink가 실제로 받은 평균 간격(ms)입니다. 힌트가 없으면 nil입니다.
    var averageTickInterval: Double? {
        guard link != nil, !tickIntervals.isEmpty else { return nil }
        return tickIntervals.reduce(0, +) / Double(tickIntervals.count) * 1000
    }

    func set(_ rate: Rate) {
        link?.invalidate()
        link = nil
        lastTick = nil
        tickIntervals = []
        guard let range = rate.range else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = range
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        if let lastTick {
            tickIntervals.append(link.timestamp - lastTick)
        }
        lastTick = link.timestamp
    }
}

#Preview {
    NavigationStack {
        PerformanceMeasurementView()
    }
}
