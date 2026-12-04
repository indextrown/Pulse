//
//  EasingCatalogView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI
import Pulse

struct EasingCatalogView: View {
    private struct EasingOption: Identifiable {
        let name: String
        let subtitle: String
        let easing: Easing
        let duration: TimeInterval?

        init(
            name: String,
            subtitle: String,
            easing: Easing,
            duration: TimeInterval? = nil
        ) {
            self.name = name
            self.subtitle = subtitle
            self.easing = easing
            self.duration = duration
        }

        var id: String { name }
    }

    @State private var replayCount = 0

    private let options: [EasingOption] = [
        .init(name: "Bezier.ease", subtitle: "0.6초 동안 균형 있게 가속하고 감속합니다.", easing: .bezier(.ease), duration: 0.6),
        .init(name: "Bezier.out", subtitle: "0.6초 동안 빠르게 시작해 부드럽게 멈춥니다.", easing: .bezier(.out), duration: 0.6),
        .init(name: "Bezier.expo", subtitle: "0.6초 동안 빠르게 도달하고 길게 여운을 남깁니다.", easing: .bezier(.expo), duration: 0.6),
        .init(name: "Bezier.back", subtitle: "0.6초 동안 목적지를 살짝 지나친 뒤 되돌아옵니다.", easing: .bezier(.back), duration: 0.6),
        .init(name: "Spring.quick", subtitle: "Token 기본 시간으로 짧고 경쾌하게 반응합니다.", easing: .spring(.quick)),
        .init(name: "Spring.basic", subtitle: "Token 기본 시간으로 자연스럽게 반응합니다.", easing: .spring(.basic)),
        .init(name: "Spring.small", subtitle: "Token 기본 시간으로 작은 변화에 반응합니다.", easing: .spring(.small)),
        .init(name: "Spring.medium", subtitle: "Token 기본 시간으로 여유 있고 탄성 있게 반응합니다.", easing: .spring(.medium)),
        .init(name: "Spring.large", subtitle: "Token 기본 시간으로 크고 분명하게 반응합니다.", easing: .spring(.large)),
        .init(name: "Spring.slow", subtitle: "Token 기본 시간으로 느리고 부드럽게 반응합니다.", easing: .spring(.slow))
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(options) { option in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(option.name)
                            .font(.headline)

                        Text(option.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color.accentColor.gradient)
                            .frame(width: 120, height: 48)
                            .pulse(trigger: replayCount) {
                                Motion(
                                    properties: [.translateX(from: 0, to: 140)],
                                    easing: option.easing,
                                    duration: option.duration
                                )
                                Motion(
                                    properties: [.translateX(from: 140, to: 0)],
                                    easing: option.easing,
                                    duration: option.duration,
                                    delay: 0.3
                                )
                            }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle("Easing Catalog")
        .scrollIndicators(.hidden)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Replay") {
                    replayCount += 1
                }
            }
        }
    }
}
