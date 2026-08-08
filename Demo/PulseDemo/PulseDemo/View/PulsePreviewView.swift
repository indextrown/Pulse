//
//  PulsePreviewView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/8/26.
//

import SwiftUI
import Pulse

@MainActor
struct PulsePreviewView: View {
    @State private var values = MotionValues()
    @State private var replayID = 0

    private let targetID = TargetID("hero-card")
    private let pulse = Pulse(
        target: TargetID("hero-card"),
        motions: [
            Motion(
                properties: [
                    .opacity(from: 0, to: 1),
                    .scale(from: 0.92, to: 1.05),
                    .translateY(from: 28, to: 0)
                ],
                easing: .bezier(.out),
                duration: 0.35,
                delay: 0.1
            ),
            Motion(
                properties: [.scale(from: 1.05, to: 1)],
                easing: .spring(.basic)
            )
        ]
    )

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Pulse Schedule")
                        .font(.title2.bold())
                        .foregroundStyle(.white)

                    Text("hero-card의 두 Motion을 선언한 순서대로 재생합니다.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                }

                RoundedRectangle(cornerRadius: 28)
                    .fill(.blue.gradient)
                    .frame(width: 220, height: 144)
                    .overlay(alignment: .bottomLeading) {
                        Text("hero-card")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .padding(20)
                    }
                    .motionValues(values)
                    .frame(maxWidth: .infinity, minHeight: 220)
            }
            .padding(28)
        }
        .navigationTitle("Pulse Preview")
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
            await replay(on: PulsePreviewTarget(id: targetID, values: $values))
        }
    }

    private func replay(on target: PulsePreviewTarget) async {
        guard target.id == pulse.target,
              let schedule = try? pulse.makeSchedule(),
              let firstMotion = schedule.motions.first
        else {
            return
        }

        target.reset(using: firstMotion.motion)

        var previousEndTime: TimeInterval = 0

        for (index, resolvedMotion) in schedule.motions.enumerated() {
            let waitTime = resolvedMotion.startTime - previousEndTime

            guard await wait(for: waitTime), !Task.isCancelled else {
                return
            }

            if index > 0 {
                target.applyStartValues(of: resolvedMotion.motion)
            }

            withAnimation(resolvedMotion.motion.swiftUIAnimation) {
                target.applyEndValues(of: resolvedMotion.motion)
            }

            guard await wait(for: resolvedMotion.duration), !Task.isCancelled else {
                return
            }

            previousEndTime = resolvedMotion.endTime
        }
    }

    private func wait(for duration: TimeInterval) async -> Bool {
        guard duration > 0 else { return true }

        do {
            try await Task.sleep(for: .seconds(duration))
            return true
        } catch {
            return false
        }
    }
}

@MainActor
private struct PulsePreviewTarget {
    let id: TargetID
    private let values: Binding<MotionValues>

    init(id: TargetID, values: Binding<MotionValues>) {
        self.id = id
        self.values = values
    }

    func reset(using motion: Motion) {
        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            var newValues = MotionValues()
            newValues.applyStartValues(of: motion)
            values.wrappedValue = newValues
        }
    }

    func applyStartValues(of motion: Motion) {
        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            var newValues = values.wrappedValue
            newValues.applyStartValues(of: motion)
            values.wrappedValue = newValues
        }
    }

    func applyEndValues(of motion: Motion) {
        var newValues = values.wrappedValue
        newValues.applyEndValues(of: motion)
        values.wrappedValue = newValues
    }
}
