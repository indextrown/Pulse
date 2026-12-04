//
//  SpikeScenarioViews.swift
//  PulseDemo
//
//  Core v3 원점 규칙의 시각 회귀 화면입니다. Push, Zoom, Sheet, Tab, 조건부 삽입에서
//  Pulse의 `Timeline.play()`로 같은 시간표를 재생합니다(docs/01_core-v3-rebuild/tech-spec.md Q7).
//

import Pulse
import SwiftUI

enum SpikeScenario: String, CaseIterable, Identifiable, Hashable {
    case push
    case zoom
    case sheet
    case tab
    case conditional

    var id: Self { self }

    var title: String {
        switch self {
        case .push: "Push"
        case .zoom: "Zoom 전환"
        case .sheet: "Sheet"
        case .tab: "Tab 전환"
        case .conditional: "조건부 삽입"
        }
    }

    var caption: String {
        switch self {
        case .push: "NavigationStack Push 중에 재생합니다."
        case .zoom: ".navigationTransition(.zoom)으로 진입합니다."
        case .sheet: "Sheet가 올라오는 동안 재생합니다."
        case .tab: "두 번째 탭으로 전환할 때 재생합니다."
        case .conditional: "같은 화면 안에서 if로 콘텐츠를 삽입합니다."
        }
    }
}

/// 화면 전환을 일으킨 탭 시각입니다. 노란 계측 문자열의 기준점이에요.
@MainActor
enum SpikeTapClock {
    private(set) static var lastTap: Date?

    static func tap() {
        lastTap = .now
    }
}

@available(iOS 18.0, *)
struct SpikeHubView: View {
    @Namespace private var zoomNamespace
    @State private var isSheetPresented = false
    @State private var selectedScenario: SpikeScenario?

    var body: some View {
        List {
            Section {
                Text("화면 위쪽 노란 문자열은 탭 이후 시간(tap+ms)과 재생 시각(t, 원점 전이면 armed)입니다. 녹화 분석은 Demo/PulseDemo/SpikeTools를 씁니다.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Scenarios") {
                ForEach(SpikeScenario.allCases) { scenario in
                    row(for: scenario)
                }
            }
        }
        .navigationTitle("Core v3 Spike")
        .navigationDestination(item: $selectedScenario) { scenario in
            switch scenario {
            case .push:
                SpikeTimelineScreen(name: "push")
            case .zoom:
                SpikeTimelineScreen(name: "zoom")
                    .navigationTransition(.zoom(sourceID: SpikeScenario.zoom, in: zoomNamespace))
            case .sheet, .conditional:
                EmptyView()
            case .tab:
                SpikeTabScreen()
            }
        }
        .sheet(isPresented: $isSheetPresented) {
            NavigationStack {
                SpikeTimelineScreen(name: "sheet")
            }
        }
    }

    @ViewBuilder
    private func row(for scenario: SpikeScenario) -> some View {
        switch scenario {
        case .sheet:
            Button {
                SpikeTapClock.tap()
                isSheetPresented = true
            } label: {
                label(for: scenario)
            }

        case .conditional:
            NavigationLink {
                SpikeConditionalScreen()
            } label: {
                label(for: scenario)
            }

        default:
            // NavigationLink에 simultaneousGesture를 붙이면 iOS 26에서 Push가 막혀 Button으로 탭 시각을 기록합니다.
            Button {
                SpikeTapClock.tap()
                selectedScenario = scenario
            } label: {
                label(for: scenario)
            }
            .foregroundStyle(.primary)
            .matchedTransitionSource(id: scenario, in: zoomNamespace)
        }
    }

    private func label(for scenario: SpikeScenario) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(scenario.title)
                .font(.headline)
            Text(scenario.caption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Timeline content

struct SpikeTimelineScreen: View {
    let name: String
    @State private var replayCount = 0

    var body: some View {
        SpikeTimelineContent(replayCount: replayCount)
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.black, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Replay") {
                        SpikeTapClock.tap()
                        replayCount += 1
                    }
                }
            }
    }
}

/// TimelinePreviewView와 같은 Serial 시간표를 Pulse로 재생합니다. 나타날 때와 `replayCount`가 바뀔 때 재생해요.
struct SpikeTimelineContent: View {
    var replayCount = 0

    @PulseTarget(.hidden) private var titleTarget
    @PulseTarget(.hidden) private var cardTarget
    @PulseTarget(.hidden) private var actionTarget
    @PulseTarget(.hidden) private var firstItemTarget
    @PulseTarget(.hidden) private var secondItemTarget
    @PulseTarget(.hidden) private var thirdItemTarget

    @State private var playback: PulsePlayback?
    @State private var totalDuration: TimeInterval = 0

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 28) {
                // 계측용: Target이 아닌 별도 TimelineView. 녹화 프레임마다 탭 이후 시간과 t를 읽습니다.
                TimelineView(.animation) { context in
                    Text(debugLabel(at: context.date))
                        .font(.system(size: 22, weight: .bold, design: .monospaced))
                        .foregroundStyle(.yellow)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Timeline Playback")
                        .font(.title2.bold())
                    Text("Core v3 원점 규칙으로 재생합니다.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                }
                .pulseTarget(titleTarget)

                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color.blue.gradient)
                        .frame(height: 150)
                        .overlay(alignment: .bottomLeading) {
                            Text("Parallel").font(.headline).padding(18)
                        }
                        .pulseTarget(cardTarget)

                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color.purple.gradient)
                        .frame(width: 110, height: 150)
                        .overlay { Image(systemName: "sparkles").font(.largeTitle) }
                        .pulseTarget(actionTarget)
                }

                VStack(spacing: 12) {
                    itemRow("First", .cyan).pulseTarget(firstItemTarget)
                    itemRow("Second", .blue).pulseTarget(secondItemTarget)
                    itemRow("Third", .purple).pulseTarget(thirdItemTarget)
                }

                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(24)
        }
        .onAppear {
            play()
        }
        .onChange(of: replayCount) {
            play()
        }
    }

    private var timeline: Timeline {
        Timeline {
            serial {
                Pulse(target: titleTarget) {
                    Motion(
                        properties: [.opacity(from: 0, to: 1), .translateY(from: 16, to: 0)],
                        easing: .bezier(.out),
                        duration: 0.20
                    )
                }

                parallel {
                    Pulse(target: cardTarget) {
                        Motion(
                            properties: [.opacity(from: 0, to: 1), .scale(from: 0.9, to: 1)],
                            easing: .spring(.basic)
                        )
                    }

                    Pulse(target: actionTarget) {
                        Motion(
                            properties: [.opacity(from: 0, to: 1), .translateX(from: 24, to: 0)],
                            easing: .spring(.small)
                        )
                    }
                }

                stagger(interval: 0.1) {
                    Pulse(target: firstItemTarget) { itemEntrance }
                    Pulse(target: secondItemTarget) { itemEntrance }
                    Pulse(target: thirdItemTarget) { itemEntrance }
                }
            }
        }
    }

    private var itemEntrance: Motion {
        Motion(
            properties: [.opacity(from: 0, to: 1), .translateY(from: 14, to: 0)],
            easing: .bezier(.out),
            duration: 0.22
        )
    }

    private func play() {
        let timeline = timeline
        totalDuration = (try? timeline.makeSchedule().totalDuration) ?? 0
        playback = timeline.play()
    }

    /// `tap+NNNN  t=NNNN` 형식입니다. t는 `progress × 시간표 길이`(ms)이고 원점 전이면 `armed`예요.
    private func debugLabel(at date: Date) -> String {
        let tap = SpikeTapClock.lastTap.map {
            String(format: "tap+%4.0f", date.timeIntervalSince($0) * 1000)
        } ?? "tap+-"

        guard let playback, playback.state != .armed else {
            return "\(tap)  t=armed"
        }

        return "\(tap)  t=\(String(format: "%4.0f", playback.progress * totalDuration * 1000))"
    }

    private func itemRow(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 12)
                .fill(color.gradient)
                .frame(width: 44, height: 44)
            Text(title).font(.headline)
            Spacer()
            Text("Stagger")
                .font(.caption.monospaced())
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(14)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
    }
}

// MARK: - Tab / Conditional

@available(iOS 18.0, *)
private struct SpikeTabScreen: View {
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            Tab("First", systemImage: "1.circle", value: 0) {
                PreviewCanvas {
                    Text("두 번째 탭을 누르세요.")
                        .foregroundStyle(.white)
                }
            }

            Tab("Second", systemImage: "2.circle", value: 1) {
                SpikeTimelineContent()
            }
        }
        .onChange(of: selection) { _, newValue in
            if newValue == 1 { SpikeTapClock.tap() }
        }
        .navigationTitle("tab")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SpikeConditionalScreen: View {
    @State private var isInserted = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isInserted {
                SpikeTimelineContent()
            }
        }
        .navigationTitle("conditional")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(isInserted ? "Remove" : "Insert") {
                    if !isInserted { SpikeTapClock.tap() }
                    isInserted.toggle()
                }
            }
        }
    }
}
