//
//  LiquidGlassIsolationView.swift
//  PulseDemo
//
//  Created by Codex on 8/15/26.
//

import SwiftUI
import Pulse

@MainActor
struct LiquidGlassIsolationView: View {
    var body: some View {
        List {
            Section("Current Build") {
                LabeledContent(
                    "UI compatibility",
                    value: compatibilityModeEnabled ? "Legacy (true)" : "Liquid Glass (false)"
                )

                Text("Info.plist의 UIDesignRequiresCompatibility는 앱 실행 중에 바꿀 수 없습니다. 값을 바꾼 뒤 다시 빌드해 같은 항목을 비교하세요.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Isolation Cases") {
                ForEach(LiquidGlassIsolationCase.allCases) { testCase in
                    NavigationLink(value: testCase) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(testCase.title)
                                .font(.headline)

                            Text(testCase.caption)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Liquid Glass Isolation")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: LiquidGlassIsolationCase.self) { testCase in
            LiquidGlassIsolationCaseView(testCase: testCase)
        }
    }

    private var compatibilityModeEnabled: Bool {
        Bundle.main.object(forInfoDictionaryKey: "UIDesignRequiresCompatibility") as? Bool == true
    }
}

private enum LiquidGlassIsolationCase: String, CaseIterable, Identifiable, Hashable {
    case staticHeading
    case opacityOnly
    case translationOnly
    case opacityAndTranslation

    var id: Self { self }

    var title: String {
        switch self {
        case .staticHeading:
            "1. Static"
        case .opacityOnly:
            "2. Opacity"
        case .translationOnly:
            "3. TranslateY"
        case .opacityAndTranslation:
            "4. Opacity + TranslateY"
        }
    }

    var caption: String {
        switch self {
        case .staticHeading:
            "Pulse를 연결하지 않은 기준 화면입니다."
        case .opacityOnly:
            "제목의 투명도만 0에서 1로 바꿉니다."
        case .translationOnly:
            "제목을 표시한 채로 세로 위치만 바꿉니다."
        case .opacityAndTranslation:
            "Timeline Playback과 같이 투명도와 세로 위치를 함께 바꿉니다."
        }
    }
}

@MainActor
private struct LiquidGlassIsolationCaseView: View {
    let testCase: LiquidGlassIsolationCase

    @PulseTarget(.hidden) private var opacityTarget
    @PulseTarget(values: MotionValues(translateY: 8)) private var translationTarget
    @PulseTarget(.hidden) private var combinedTarget

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 28) {
                animatedHeading

                Text(testCase.caption)
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.7))

                Spacer()
            }
            .foregroundStyle(.white)
            .padding(24)
        }
        .navigationTitle(testCase.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Replay") {
                    play()
                }
                .disabled(testCase == .staticHeading)
            }
        }
        .onAppear {
            play()
        }
    }

    @ViewBuilder
    private var animatedHeading: some View {
        switch testCase {
        case .staticHeading:
            heading
        case .opacityOnly:
            heading.pulseTarget(opacityTarget)
        case .translationOnly:
            heading.pulseTarget(translationTarget)
        case .opacityAndTranslation:
            heading.pulseTarget(combinedTarget)
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Timeline Playback")
                .font(.title2.bold())

            Text("Liquid Glass 내비게이션 Push의 첫 프레임을 확인합니다.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
        }
    }

    private func play() {
        switch testCase {
        case .staticHeading:
            break

        case .opacityOnly:
            Pulse(target: opacityTarget) {
                Motion(
                    properties: [.opacity(from: 0, to: 1)],
                    easing: .bezier(.out),
                    duration: 0.60
                )
            }
            .play()

        case .translationOnly:
            Pulse(target: translationTarget) {
                Motion(
                    properties: [.translateY(from: 8, to: 0)],
                    easing: .bezier(.out),
                    duration: 0.60
                )
            }
            .play()

        case .opacityAndTranslation:
            Pulse(target: combinedTarget) {
                Motion(
                    properties: [
                        .opacity(from: 0, to: 1),
                        .translateY(from: 8, to: 0)
                    ],
                    easing: .bezier(.out),
                    duration: 0.60
                )
            }
            .play()
        }
    }
}

#Preview {
    NavigationStack {
        LiquidGlassIsolationView()
    }
}
