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

#if os(macOS)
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


    @Test("Target과 연결한 Pulse는 별도 Player 없이 재생을 시작한다")
    @MainActor
    func boundPulseStartsPlayback() {
        let target = PulseTarget()
        let pulse = Pulse(target: target) {
            Motion(
                properties: [.opacity(from: 0.2, to: 0.8)],
                easing: .bezier(.ease),
                duration: 0.01
            )
        }

        let playback = pulse.play()

        #expect(playback.state == .armed)
        #expect(target.isPlaying)
    }

    @Test("PulseTarget은 연결된 재생을 직접 취소하고 그린 값을 유지한다")
    @MainActor
    func targetCancelsBoundPlayback() {
        let target = PulseTarget(values: MotionValues(scale: 0.8))
        let playback = Pulse(target: target) {
            Motion(
                properties: [.scale(from: 0.8, to: 1)],
                easing: .bezier(.ease),
                duration: 0.01
            )
        }
        .play()

        target.cancel()

        #expect(playback.state == .cancelled)
        #expect(target.values.scale == 0.8)
        #expect(!target.isPlaying)
    }

    @Test("TargetID만 가진 Pulse도 같은 ID의 Target 슬롯을 가져간다")
    @MainActor
    func targetIDPulseTakesSlot() {
        let target = PulseTarget(id: TargetID(UUID().uuidString))
        let pulse = Pulse(
            target: target.id,
            motions: [
                Motion(
                    properties: [.opacity(from: 0, to: 1)],
                    easing: .spring(.quick)
                )
            ]
        )

        let playback = pulse.play()

        #expect(SwiftUITargetRegistry.shared.coordinator.owner(of: target.id) === playback)
        #expect(target.isPlaying)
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
