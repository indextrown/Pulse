//
//  ReadmeShowcaseView.swift
//  PulseDemo
//

import SwiftUI
import Pulse

/// README 맨 위 예제 GIF용 화면이에요. 요소를 크게 두고 지금 무엇을 재생하는지 글자로 보여 줘요.

/// `.transition(.pulse(_:))`로 카드 세 장을 넣고 빼요.
@MainActor
struct TransitionShowcaseView: View {
    @State private var isShown = true

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 20) {
                ShowcaseHeader(
                    title: "등장 · 퇴장",
                    code: ".transition(.pulse(_:))",
                    status: isShown ? "insertion" : "removal = reversed"
                )

                card(".fade", color: .blue, transition: .fade)
                card(".scale", color: .purple, transition: .scale)
                card(".slide", color: .teal, transition: .slide)

                Spacer(minLength: 0)

                ShowcaseButton(isShown ? "빼기" : "넣기") {
                    isShown.toggle()
                }
            }
            .padding(24)
            .foregroundStyle(.white)
        }
        .navigationTitle("Transition")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private func card(_ name: String, color: Color, transition: AnimateTransition) -> some View {
        ZStack {
            if isShown {
                RoundedRectangle(cornerRadius: 24)
                    .fill(color.gradient)
                    .overlay {
                        Text(name)
                            .font(.system(size: 30, weight: .bold, design: .monospaced))
                    }
                    .transition(.pulse(transition))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 112)
    }
}

/// 종 아이콘 하나에 Effect Preset을 차례로 재생해요.
@MainActor
struct EffectShowcaseView: View {
    @PulseTarget private var bell
    @State private var current: String?

    private let effects: [(String, AnimateEffect)] = [
        ("pop", .pop), ("bounce", .bounce), ("wiggle", .wiggle), ("shiver", .shiver)
    ]

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 20) {
                ShowcaseHeader(
                    title: "Effect Preset",
                    code: "bell.play(.\(current ?? "pop"))",
                    status: current.map { "AnimateEffect.\($0)" } ?? "버튼을 눌러요"
                )

                Spacer(minLength: 0)

                RoundedRectangle(cornerRadius: 36)
                    .fill(.orange.gradient)
                    .frame(width: 168, height: 168)
                    .overlay {
                        Image(systemName: "bell.fill")
                            .font(.system(size: 76))
                    }
                    .pulseTarget(bell)
                    .frame(maxWidth: .infinity)

                Spacer(minLength: 0)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(effects, id: \.0) { name, effect in
                        ShowcaseButton(name, isSelected: current == name) {
                            current = name
                            bell.play(effect)
                        }
                    }
                }
            }
            .padding(24)
            .foregroundStyle(.white)
        }
        .navigationTitle("Effect")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

private struct ShowcaseHeader: View {
    let title: String
    let code: String
    let status: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 30, weight: .bold))
            Text(code)
                .font(.system(size: 17, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.75))
            Text(status)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundStyle(.yellow)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ShowcaseButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    init(_ title: String, isSelected: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 20, weight: .bold, design: .monospaced))
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(isSelected ? Color.yellow.opacity(0.9) : Color.white.opacity(0.14), in: .rect(cornerRadius: 16))
                .foregroundStyle(isSelected ? .black : .white)
        }
        .buttonStyle(.plain)
    }
}

#Preview("Transition") {
    NavigationStack { TransitionShowcaseView() }
}

#Preview("Effect") {
    NavigationStack { EffectShowcaseView() }
}
