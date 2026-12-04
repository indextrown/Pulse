//
//  BezierPreviewView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI
import Pulse

struct BezierPreviewView: View {
    @State private var replayCount = 0

    private let duration: TimeInterval = 0.6

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 36) {
                ForEach(Easing.Bezier.allCases, id: \.self) { bezier in
                    EasingPreviewRow(
                        name: "bezier.\(bezier.rawValue)",
                        easing: .bezier(bezier),
                        duration: duration,
                        replayCount: replayCount,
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
                    replayCount += 1
                }
            }
        }
    }
}
