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

struct EasingPreviewRow: View {
    let name: String
    let easing: Easing
    let duration: TimeInterval?
    let isAtEnd: Bool
    let labelColor: Color
    let travelDistance: CGFloat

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
                    .scaleEffect(isAtEnd ? 1.4 : 1)
                    .rotationEffect(.degrees(isAtEnd ? 8 : 0))
                    .offset(x: isAtEnd ? travelDistance : 0)
                    .animation(
                        easing.swiftUIAnimation(duration: duration),
                        value: isAtEnd
                    )
            }
            .frame(width: travelDistance + 56, height: 56, alignment: .leading)
        }
    }
}
