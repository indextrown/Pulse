//
//  ContentView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI
import Pulse

struct ContentView: View {
    private struct EasingOption: Identifiable {
        let name: String
        let subtitle: String
        let easing: Easing

        var id: String { name }
    }

    @State private var isExpanded = false

    private let options: [EasingOption] = [
        .init(name: "Bezier.ease", subtitle: "균형 있게 가속하고 감속합니다.", easing: .bezier(.ease)),
        .init(name: "Bezier.out", subtitle: "빠르게 시작해 부드럽게 멈춥니다.", easing: .bezier(.out)),
        .init(name: "Bezier.expo", subtitle: "빠르게 도달하고 길게 여운을 남깁니다.", easing: .bezier(.expo)),
        .init(name: "Bezier.back", subtitle: "목적지를 살짝 지나친 뒤 되돌아옵니다.", easing: .bezier(.back)),
        .init(name: "Spring.quick", subtitle: "짧고 경쾌하게 반응합니다.", easing: .spring(.quick)),
        .init(name: "Spring.basic", subtitle: "일반적인 인터랙션에 어울리는 기본 반응입니다.", easing: .spring(.basic)),
        .init(name: "Spring.medium", subtitle: "조금 더 여유 있고 탄성 있게 반응합니다.", easing: .spring(.medium)),
        .init(name: "Spring.large", subtitle: "크고 분명한 변화에 어울리는 탄성입니다.", easing: .spring(.large)),
        .init(name: "Spring.slow", subtitle: "느리고 부드럽게 여운을 남깁니다.", easing: .spring(.slow))
    ]

    var body: some View {
        NavigationStack {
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
                                .frame(
                                    width: isExpanded ? 260 : 120,
                                    height: 48
                                )
                                .animation(
                                    option.easing.swiftUIAnimation,
                                    value: isExpanded
                                )
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("Pulse Easing")
            .scrollIndicators(.hidden)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Replay") {
                        isExpanded.toggle()
                    }
                }
            }
        }
    }
}

#Preview {
    ContentView()
}
