//
//  EasingPreviewComponents.swift
//  PulseDemo
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI
import Pulse

struct PreviewCanvas<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// 이징 토큰 하나로 사각형을 왕복시키는 행입니다. `replayCount`가 바뀌면 처음부터 다시 재생합니다.
struct EasingPreviewRow: View {
    let name: String
    let easing: Easing
    let duration: TimeInterval?
    let replayCount: Int
    let labelColor: Color
    let travelDistance: CGFloat

    @PulseTarget private var target

    private var namePrefix: String {
        guard let separatorIndex = name.firstIndex(of: ".") else { return name }
        return String(name[...separatorIndex])
    }

    private var nameToken: String {
        guard let separatorIndex = name.firstIndex(of: ".") else { return "" }
        return String(name[name.index(after: separatorIndex)...])
    }

    var body: some View {
        HStack(spacing: 40) {
            HStack(spacing: 0) {
                Text(namePrefix)
                    .foregroundStyle(labelColor)

                Text(nameToken)
                    .foregroundStyle(.white)
            }
            .font(.system(size: 13, weight: .semibold))
            .frame(width: 104, alignment: .leading)
            .lineLimit(1)

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.white.opacity(0.28))
                    .frame(width: 36, height: 36)

                RoundedRectangle(cornerRadius: 10)
                    .fill(.white)
                    .frame(width: 36, height: 36)
                    .pulseTarget(target)
            }
            .frame(width: travelDistance + 56, height: 56, alignment: .leading)
        }
        .onAppear(perform: play)
        .onChange(of: replayCount, play)
    }

    /// 갔다가 돌아오기를 두 번 합니다. `.alternate`가 홀수 번째를 거꾸로 재생합니다.
    private func play() {
        Pulse(target: target, playCount: 4, direction: .alternate) {
            Motion(
                properties: [
                    .translateX(from: 0, to: travelDistance),
                    .scale(from: 1, to: 1.4),
                    .rotation(from: 0, to: 8)
                ],
                easing: easing,
                duration: duration
            )
        }
        .play()
    }
}
