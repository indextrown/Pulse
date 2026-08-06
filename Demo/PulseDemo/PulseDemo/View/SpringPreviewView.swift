//
//  SpringPreviewView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI
import Pulse

struct SpringPreviewView: View {
    @State private var replayID = 0
    @State private var isAtEnd = false

    private let springs: [Easing.Spring] = [
        .slow,
        .basic,
        .small,
        .medium,
        .large,
        .quick
    ]

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 28) {
                ForEach(springs, id: \.self) { spring in
                    EasingPreviewRow(
                        name: "spring.\(spring.rawValue)",
                        easing: .spring(spring),
                        duration: nil,
                        isAtEnd: isAtEnd,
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
                    replayID += 1
                }
            }
        }
        .onAppear {
            replayID += 1
        }
        .task(id: replayID) {
            resetAnimationState()

            try? await Task.sleep(for: .milliseconds(100))

            for _ in 0..<2 {
                guard !Task.isCancelled else { return }
                isAtEnd = true

                try? await Task.sleep(for: .seconds(1))

                guard !Task.isCancelled else { return }
                isAtEnd = false

                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func resetAnimationState() {
        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            isAtEnd = false
        }
    }
}
