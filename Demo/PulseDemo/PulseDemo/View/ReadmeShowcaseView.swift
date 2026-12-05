//
//  ReadmeShowcaseView.swift
//  PulseDemo
//

import SwiftUI
import Pulse

/// README 맨 위 예제 GIF용 화면이에요. 요소를 크게 두고 지금 무엇을 재생하는지 글자로 보여 줘요.

/// `.transition(.pulse(_:))`로 알림 배너, 사진 카드, 안내 배지를 넣고 빼요.
@MainActor
struct TransitionShowcaseView: View {
    @State private var isShown = true

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 18) {
                ShowcaseHeader(
                    title: "등장 · 퇴장",
                    code: ".transition(.pulse(_:))",
                    status: isShown ? "insertion" : "removal = reversed"
                )

                slot(".pulse(.slide)", height: 76) {
                    notification
                        .transition(.pulse(.slide))
                }

                slot(".pulse(.scale)", height: 200) {
                    photoCard
                        .transition(.pulse(.scale))
                }

                slot(".pulse(.fade)", height: 44) {
                    badge
                        .transition(.pulse(.fade))
                }

                Spacer(minLength: 0)

                ShowcaseButton(isShown ? "숨기기" : "보이기") {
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

    /// 코드 라벨은 늘 보이고, 그 아래 자리에서만 View를 넣고 빼요.
    private func slot(_ code: String, height: CGFloat, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(code)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(.yellow.opacity(0.85))

            ZStack(alignment: .topLeading) {
                if isShown {
                    content()
                }
            }
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        }
    }

    private var notification: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10)
                .fill(.green.gradient)
                .frame(width: 40, height: 40)
                .overlay {
                    Image(systemName: "message.fill")
                        .font(.system(size: 18, weight: .semibold))
                }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("메시지")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Text("지금")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.5))
                }
                Text("내일 회의는 10시로 옮겼어요")
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.17), in: .rect(cornerRadius: 20))
    }

    private var photoCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            LinearGradient(colors: [Color(red: 0.98, green: 0.62, blue: 0.36), Color(red: 0.55, green: 0.32, blue: 0.62)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay {
                    Image(systemName: "mountain.2.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .frame(height: 136)

            VStack(alignment: .leading, spacing: 3) {
                Text("한라산 일출")
                    .font(.system(size: 16, weight: .semibold))
                Text("사진 1장 · 방금 추가함")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .background(Color(white: 0.17))
        .clipShape(.rect(cornerRadius: 20))
    }

    private var badge: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
            Text("새 기능이 추가됐어요")
        }
        .font(.system(size: 15, weight: .semibold))
        .padding(.horizontal, 16)
        .frame(height: 40)
        .background(Color(white: 0.22), in: .capsule)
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
