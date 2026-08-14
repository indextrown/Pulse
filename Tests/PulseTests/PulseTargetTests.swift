import SwiftUI
import Observation
import Testing
@testable import Pulse

#if os(macOS)
import AppKit
#endif

struct PulseTargetTests {
    @Test("PulseTarget은 직접 생성 방식과 프로퍼티 래퍼 방식을 모두 지원한다")
    @MainActor
    func targetSupportsBothDeclarationStyles() {
        let explicitView = ExplicitTargetFixture()
        let managedView = ManagedTargetFixture()

        #expect(!explicitView.targetID.rawValue.isEmpty)
        #expect(!managedView.targetID.rawValue.isEmpty)
        #expect(explicitView.targetID != managedView.targetID)
    }

    @Test("PulseTarget은 문자열 식별자를 TargetID로 보관한다")
    @MainActor
    func targetWrapsStringID() {
        let explicitTarget = PulseTarget(id: "explicit-target")
        let managedView = NamedTargetFixture()

        #expect(explicitTarget.id == TargetID("explicit-target"))
        #expect(managedView.targetID == TargetID("managed-target"))
    }

    @Test("자동으로 생성한 PulseTarget은 서로 다른 식별자를 가진다")
    @MainActor
    func generatedTargetsHaveDistinctIDs() {
        let first = PulseTarget()
        let second = PulseTarget()

        #expect(first.id != second.id)
    }

    @Test("PulseTarget은 재생 전 표시 상태를 선택한다")
    @MainActor
    func targetSupportsInitialVisibility() {
        let visibleTarget = PulseTarget(.visible)
        let hiddenTarget = PulseTarget(.hidden)

        #expect(visibleTarget.values == MotionValues())
        #expect(hiddenTarget.values == MotionValues(opacity: 0))
    }

    @Test("Legacy 숨김 Target은 최초 표시 준비 신호 뒤 재생한다")
    @MainActor
    func hiddenTargetWaitsForInitialPresentation() async throws {
        let target = PulseTarget(.hidden)
        let pulse = Pulse(target: target) {
            Motion(
                properties: [.opacity(from: 0, to: 1)],
                easing: .bezier(.out),
                duration: 0.01
            )
        }

        PlaybackRuntimeSelector.withMode(.legacy) {
            pulse.play()
        }
        try await Task.sleep(for: .milliseconds(20))

        #expect(target.values.opacity == 0)
        #expect(target.isPlaying)

        target.resolvedStorage.markReadyForPlayback()
        try await waitUntilPlaybackFinishes(target)

        #expect(target.values.opacity == 1)
        #expect(!target.isPlaying)
    }

    @Test("Legacy 숨김 Target의 대기 중인 재생을 취소한다")
    @MainActor
    func hiddenTargetCancelsPendingPlayback() async throws {
        let target = PulseTarget(.hidden)
        let pulse = Pulse(target: target) {
            Motion(
                properties: [.opacity(from: 0, to: 1)],
                easing: .bezier(.out),
                duration: 0.01
            )
        }

        PlaybackRuntimeSelector.withMode(.legacy) {
            pulse.play()
        }
        target.cancel()
        target.resolvedStorage.markReadyForPlayback()
        try await Task.sleep(for: .milliseconds(20))

        #expect(target.values.opacity == 0)
        #expect(!target.isPlaying)
    }

#if os(macOS)
    @Test("View에 연결한 숨겨진 Target은 최초 표시 후 재생한다")
    @MainActor
    func attachedHiddenTargetPlaysAfterInitialPresentation() async throws {
        let recorder = InitialPlaybackRecorder()
        let host = NSHostingView(
            rootView: HiddenTargetPlaybackFixture(recorder: recorder)
        )
        host.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        host.layoutSubtreeIfNeeded()

        try await Task.sleep(for: .milliseconds(100))
        host.layoutSubtreeIfNeeded()

        #expect(recorder.opacities.first == 0)
        #expect(recorder.opacities.last == 1)
    }

    @Test("두 선언 방식은 View를 다시 그려도 Target 식별자를 유지한다")
    @MainActor
    func targetIdentitySurvivesViewUpdates() async throws {
        let explicitRecorder = TargetIdentityRecorder()
        let explicitHost = NSHostingView(
            rootView: ExplicitTargetLifecycleFixture(recorder: explicitRecorder)
        )
        explicitHost.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        explicitHost.layoutSubtreeIfNeeded()

        explicitRecorder.revision += 1
        try await Task.sleep(for: .milliseconds(20))
        explicitHost.layoutSubtreeIfNeeded()

        let managedRecorder = TargetIdentityRecorder()
        let managedHost = NSHostingView(
            rootView: ManagedTargetLifecycleFixture(recorder: managedRecorder)
        )
        managedHost.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        managedHost.layoutSubtreeIfNeeded()

        managedRecorder.revision += 1
        try await Task.sleep(for: .milliseconds(20))
        managedHost.layoutSubtreeIfNeeded()

        #expect(explicitRecorder.ids.count >= 2)
        #expect(Set(explicitRecorder.ids).count == 1)
        #expect(managedRecorder.ids.count >= 2)
        #expect(Set(managedRecorder.ids).count == 1)
    }
#endif

    @Test("Motion Builder는 선언한 Motion 순서를 보존한다")
    @MainActor
    func motionBuilderPreservesDeclarationOrder() {
        let target = PulseTarget(id: TargetID("hero-card"))
        let appear = Motion(
            properties: [.opacity(from: 0, to: 1)],
            easing: .bezier(.ease),
            duration: 0.25
        )
        let settle = Motion(
            properties: [.scale(from: 1.05, to: 1)],
            easing: .spring(.basic)
        )

        let pulse = Pulse(target: target) {
            appear
            settle
        }

        #expect(pulse.target == target.id)
        #expect(pulse.motions == [appear, settle])
    }

    @Test("Target과 연결한 Pulse는 별도 Player 없이 재생된다")
    @MainActor
    func boundPulsePlaysWithoutPublicPlayer() async throws {
        let target = PulseTarget(id: TargetID("hero-card"))
        let pulse = Pulse(target: target) {
            Motion(
                properties: [.opacity(from: 0.2, to: 0.8)],
                easing: .bezier(.ease),
                duration: 0.01,
                delay: 0.01
            )
        }

        pulse.play()

        #expect(target.values.opacity == 0.2)
        #expect(target.isPlaying)

        try await waitUntilPlaybackFinishes(target)

        #expect(target.values.opacity == 0.8)
        #expect(!target.isPlaying)
    }

    @Test("PulseTarget은 연결된 재생을 직접 취소한다")
    @MainActor
    func targetCancelsBoundPlayback() async throws {
        let target = PulseTarget(id: TargetID("hero-card"))
        let pulse = Pulse(target: target) {
            Motion(
                properties: [.scale(from: 0.8, to: 1)],
                easing: .bezier(.ease),
                duration: 0.01,
                delay: 0.1
            )
        }

        pulse.play()
        target.cancel()

        try await Task.sleep(for: .milliseconds(130))

        #expect(target.values.scale == 0.8)
        #expect(!target.isPlaying)
    }

    @Test("생명주기가 끝난 Target에 연결된 Pulse는 재생하지 않는다")
    @MainActor
    func pulseIgnoresReleasedTarget() {
        var target: PulseTarget? = PulseTarget(id: TargetID("hero-card"))
        let pulse = Pulse(target: target!) {
            Motion(
                properties: [.opacity(from: 0, to: 1)],
                easing: .spring(.quick)
            )
        }

        target = nil

        pulse.play()
    }

    @Test("TargetID만 가진 Pulse에는 직접 재생할 Target이 연결되지 않는다")
    @MainActor
    func unboundPulseHasNoPlaybackTarget() {
        let pulse = Pulse(
            target: TargetID("hero-card"),
            motions: [
                Motion(
                    properties: [.opacity(from: 0, to: 1)],
                    easing: .spring(.quick)
                )
            ]
        )

        #expect(!pulse.hasPlaybackTarget)
    }

    @MainActor
    private func waitUntilPlaybackFinishes(_ target: PulseTarget) async throws {
        for _ in 0..<20 {
            guard target.isPlaying else {
                return
            }

            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

@MainActor
private struct ExplicitTargetFixture: View {
    @State private var heroCardTarget = PulseTarget()

    var targetID: TargetID {
        heroCardTarget.id
    }

    var body: some View {
        Color.clear
            .pulseTarget(heroCardTarget)
    }
}

@MainActor
private struct ManagedTargetFixture: View {
    @PulseTarget private var heroCardTarget

    var targetID: TargetID {
        heroCardTarget.id
    }

    var body: some View {
        Color.clear
            .pulseTarget(heroCardTarget)
    }
}

@MainActor
private struct NamedTargetFixture: View {
    @PulseTarget(id: "managed-target")
    private var heroCardTarget

    var targetID: TargetID {
        heroCardTarget.id
    }

    var body: some View {
        Color.clear
            .pulseTarget(heroCardTarget)
    }
}

#if os(macOS)
@MainActor
@Observable
private final class TargetIdentityRecorder {
    var revision = 0

    @ObservationIgnored
    private(set) var ids: [TargetID] = []

    func record(_ id: TargetID) {
        ids.append(id)
    }
}

@MainActor
@Observable
private final class InitialPlaybackRecorder {
    @ObservationIgnored
    private(set) var opacities: [Double] = []

    func record(_ opacity: Double) {
        opacities.append(opacity)
    }
}

@MainActor
private struct HiddenTargetPlaybackFixture: View {
    let recorder: InitialPlaybackRecorder
    @PulseTarget(.hidden) private var target

    var body: some View {
        Color.clear
            .pulseTarget(target)
            .onAppear {
                recorder.record(target.values.opacity)
                Pulse(target: target) {
                    Motion(
                        properties: [.opacity(from: 0, to: 1)],
                        easing: .bezier(.out),
                        duration: 0.01
                    )
                }
                .play()
            }
            .onChange(of: target.values.opacity) { _, opacity in
                recorder.record(opacity)
            }
    }
}

@MainActor
private struct ExplicitTargetLifecycleFixture: View {
    let recorder: TargetIdentityRecorder
    @State private var target = PulseTarget()

    var body: some View {
        recorder.record(target.id)

        return Text(String(recorder.revision))
            .pulseTarget(target)
    }
}

@MainActor
private struct ManagedTargetLifecycleFixture: View {
    let recorder: TargetIdentityRecorder
    @PulseTarget private var target

    var body: some View {
        recorder.record(target.id)

        return Text(String(recorder.revision))
            .pulseTarget(target)
    }
}
#endif
