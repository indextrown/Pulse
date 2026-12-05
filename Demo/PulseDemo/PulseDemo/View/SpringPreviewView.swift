//
//  SpringPreviewView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI
import Pulse

struct SpringPreviewView: View {
    @State private var replayCount = 0

    /// 기본 재생 시간이 짧은 순서예요. 위에서부터 차례로 멈춰요.
    private let springs: [Easing.Spring] = [
        .quick,
        .medium,
        .small,
        .basic,
        .large,
        .slow
    ]

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 28) {
                ForEach(springs, id: \.self) { spring in
                    EasingPreviewRow(
                        name: "spring.\(spring.rawValue)",
                        easing: .spring(spring),
                        duration: nil,
                        replayCount: replayCount,
                        labelColor: .cyan,
                        travelDistance: 160
                    )
                }
            }
        }
        .navigationTitle("Spring Preview")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Replay") {
                    replayCount += 1
                }
            }
        }
    }
}
