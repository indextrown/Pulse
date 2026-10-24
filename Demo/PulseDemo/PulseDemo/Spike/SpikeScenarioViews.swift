//
//  SpikeScenarioViews.swift
//  PulseDemo
//
//  Core v3 P0 스파이크 시나리오입니다. docs/core-v3-tech-spec.html 08절의 표와 대응합니다.
//

import Pulse
import SwiftUI

enum SpikeScenario: String, CaseIterable, Identifiable, Hashable {
    case push
    case pushCurrentRuntime
    case zoom
    case sheet
    case tab
    case conditional

    var id: Self { self }

    var title: String {
        switch self {
        case .push: "Push · v3"
        case .pushCurrentRuntime: "Push · 현재 런타임"
        case .zoom: "Zoom 전환 · v3"
        case .sheet: "Sheet · v3"
        case .tab: "Tab 전환 · v3"
        case .conditional: "조건부 삽입 · v3"
        }
    }

    var caption: String {
        switch self {
        case .push: "NavigationStack Push 중 원점 규칙으로 재생합니다."
        case .pushCurrentRuntime: "같은 화면을 기존 Timeline Preview로 비교합니다."
        case .zoom: ".navigationTransition(.zoom)으로 진입합니다."
        case .sheet: "Sheet가 올라오는 동안 재생합니다."
        case .tab: "두 번째 탭으로 전환할 때 재생합니다."
        case .conditional: "같은 화면 안에서 if로 콘텐츠를 삽입합니다."
        }
    }
}

@available(iOS 18.0, *)
struct SpikeHubView: View {
    @Namespace private var zoomNamespace
    @State private var isSheetPresented = false
    @State private var selectedScenario: SpikeScenario?
    @AppStorage(SpikePlayback.ruleStorageKey) private var originRule = SpikeOriginRule.steadyCadence

    var body: some View {
        List {
            Section {
                Text("탭 시각을 기준으로 첫 프레임, 원점, 프레임 간격을 Console(Pulse.Spike)과 화면 하단에 기록합니다.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Origin Rule") {
                Picker("원점 규칙", selection: $originRule) {
                    ForEach(SpikeOriginRule.allCases) { rule in
                        Text(rule.title).tag(rule)
                    }
                }
                .pickerStyle(.segmented)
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
            case .pushCurrentRuntime:
                TimelinePreviewView()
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
                SpikeLog.tap(scenario.rawValue)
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
                SpikeLog.tap(scenario.rawValue)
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

/// TimelinePreviewView의 Serial 시간표를 손으로 옮긴 Plan입니다.
private func makeTimelinePlan() -> SpikePlan {
    let title = Motion(
        properties: [.opacity(from: 0, to: 1), .translateY(from: 8, to: 0)],
        easing: .bezier(.out),
        duration: 0.20
    )
    let card = Motion(
        properties: [.opacity(from: 0, to: 1), .scale(from: 0.9, to: 1)],
        easing: .spring(.basic)
    )
    let action = Motion(
        properties: [.opacity(from: 0, to: 1), .translateX(from: 24, to: 0)],
        easing: .spring(.small)
    )
    let item = Motion(
        properties: [.opacity(from: 0, to: 1), .translateY(from: 14, to: 0)],
        easing: .bezier(.out),
        duration: 0.22
    )

    // serial { title(0.20) → parallel { card(0.50), action(0.38) } → stagger(0.1) { items } }
    return SpikePlan(segments: [
        SpikeSegment(target: "title", start: 0, motion: title),
        SpikeSegment(target: "card", start: 0.20, motion: card),
        SpikeSegment(target: "action", start: 0.20, motion: action),
        SpikeSegment(target: "item1", start: 0.70, motion: item),
        SpikeSegment(target: "item2", start: 0.80, motion: item),
        SpikeSegment(target: "item3", start: 0.90, motion: item),
    ])
}

struct SpikeTimelineScreen: View {
    let name: String
    @State private var playback: SpikePlayback

    init(name: String) {
        self.name = name
        _playback = State(initialValue: SpikePlayback(name: name, plan: makeTimelinePlan()))
    }

    var body: some View {
        SpikeTimelineContent(playback: playback)
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.black, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Replay") {
                        SpikeLog.tap("\(name)-replay")
                        playback.play()
                    }
                }
            }
            .onAppear {
                playback.play()
            }
    }
}

struct SpikeTimelineContent: View {
    let playback: SpikePlayback

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 28) {
                // 계측용: 대상이 아닌 별도 TimelineView. 녹화 프레임마다 탭 이후 시간과 t를 읽습니다.
                TimelineView(.animation(paused: !playback.isRunning)) { context in
                    Text(playback.debugLabel(at: context.date))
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
                .spikeTarget("title", in: playback)

                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color.blue.gradient)
                        .frame(height: 150)
                        .overlay(alignment: .bottomLeading) {
                            Text("Parallel").font(.headline).padding(18)
                        }
                        .spikeTarget("card", in: playback)

                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color.purple.gradient)
                        .frame(width: 110, height: 150)
                        .overlay { Image(systemName: "sparkles").font(.largeTitle) }
                        .spikeTarget("action", in: playback)
                }

                VStack(spacing: 12) {
                    itemRow("First", .cyan).spikeTarget("item1", in: playback)
                    itemRow("Second", .blue).spikeTarget("item2", in: playback)
                    itemRow("Third", .purple).spikeTarget("item3", in: playback)
                }

                Spacer(minLength: 0)

                if let summary = playback.summary {
                    Text(summary)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .foregroundStyle(.white)
            .padding(24)
        }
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
    @State private var playback = SpikePlayback(name: "tab", plan: makeTimelinePlan())

    var body: some View {
        TabView(selection: $selection) {
            Tab("First", systemImage: "1.circle", value: 0) {
                PreviewCanvas {
                    Text("두 번째 탭을 누르세요.")
                        .foregroundStyle(.white)
                }
            }

            Tab("Second", systemImage: "2.circle", value: 1) {
                SpikeTimelineContent(playback: playback)
                    .onAppear {
                        playback.play()
                    }
            }
        }
        .onChange(of: selection) { _, newValue in
            if newValue == 1 { SpikeLog.tap("tab") }
        }
        .navigationTitle("tab")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SpikeConditionalScreen: View {
    @State private var isInserted = false
    @State private var playback = SpikePlayback(name: "conditional", plan: makeTimelinePlan())

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isInserted {
                SpikeTimelineContent(playback: playback)
                    .onAppear {
                        playback.play()
                    }
            }
        }
        .navigationTitle("conditional")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(isInserted ? "Remove" : "Insert") {
                    if !isInserted { SpikeLog.tap("conditional") }
                    isInserted.toggle()
                }
            }
        }
    }
}
