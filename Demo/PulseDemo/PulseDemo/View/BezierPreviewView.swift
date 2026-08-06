//
//  BezierPreviewView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI
import Pulse

struct BezierPreviewView: View {
    @State private var replayID = 0
    @State private var isAtEnd = false

    private let duration: TimeInterval = 0.6

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 36) {
                ForEach(Easing.Bezier.allCases, id: \.self) { bezier in
                    EasingPreviewRow(
                        name: "bezier.\(bezier.rawValue)",
                        easing: .bezier(bezier),
                        duration: duration,
                        isAtEnd: isAtEnd,
                        labelColor: .yellow,
                        travelDistance: 170
                    )
                }
            }
        }
        .navigationTitle("Bezier Preview")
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

            for cycle in 0..<2 {
                guard !Task.isCancelled else { return }
                isAtEnd = true

                try? await Task.sleep(for: .seconds(duration))

                guard !Task.isCancelled else { return }
                isAtEnd = false

                try? await Task.sleep(for: .seconds(duration))

                if cycle == 0 {
                    try? await Task.sleep(for: .milliseconds(300))
                }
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
