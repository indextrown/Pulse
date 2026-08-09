import Foundation
import Observation
import SwiftUI

/// Pulse와 SwiftUI View를 연결하는 상태 핸들입니다.
///
/// `PulseTarget`은 View 자체를 보관하지 않습니다. Target의 식별자와 현재
/// `MotionValues`를 내부 저장소에 유지하고, `pulseTarget(_:)`이 이 값을 실제 View에
/// 적용합니다.
///
/// SwiftUI가 생명주기를 관리하게 하려면 프로퍼티 래퍼로 선언합니다.
///
/// ```swift
/// @PulseTarget private var heroCardTarget
/// ```
///
/// 생명주기를 직접 드러내려면 `@State`와 함께 같은 핸들을 만들 수 있습니다.
///
/// ```swift
/// @State private var heroCardTarget = PulseTarget()
/// ```
@MainActor
@propertyWrapper
public struct PulseTarget: DynamicProperty {
    /// View가 Pulse 재생 전에 표시되는 방식을 정합니다.
    public enum InitialVisibility {
        /// Identity 값으로 시작해 View가 처음부터 보입니다.
        case visible

        /// 첫 Pulse가 재생되기 전까지 View를 투명하게 유지합니다.
        ///
        /// 최초 표시가 준비되기 전에 재생을 요청하면 요청을 대기시켰다가
        /// View가 숨겨진 상태를 반영한 뒤 재생합니다.
        case hidden

        fileprivate var values: MotionValues {
            switch self {
            case .visible:
                MotionValues()
            case .hidden:
                MotionValues(opacity: 0)
            }
        }

        fileprivate var waitsForInitialPresentation: Bool {
            switch self {
            case .visible:
                false
            case .hidden:
                true
            }
        }
    }

    @State private var storage: PulseTargetStorage
    private let waitsForInitialPresentation: Bool

    /// 재생 전 표시 상태를 사용하는 Target을 만듭니다.
    ///
    /// `.hidden`은 화면 진입 Motion이 `onAppear`에서 시작될 때 첫 렌더링의 깜빡임을
    /// 방지합니다. 최초 표시가 준비되기 전의 재생 요청은 내부에서 대기합니다.
    /// Scale과 위치 같은 실제 시작값은 첫 Motion이 재생될 때 적용하며, View를
    /// 나타내려면 첫 Motion에서 Opacity를 `0`에서 표시 값으로 바꿔야 합니다.
    ///
    /// - Parameter initialVisibility: View가 Pulse 재생 전에 표시되는 방식입니다.
    public init(_ initialVisibility: InitialVisibility) {
        self.init(
            id: TargetID(UUID().uuidString),
            values: initialVisibility.values,
            waitsForInitialPresentation: initialVisibility.waitsForInitialPresentation
        )
    }

    /// 자동으로 생성한 식별자를 사용하는 Target을 만듭니다.
    ///
    /// - Parameter values: 재생 전 View에 적용할 초기 값입니다. 기본값은 Identity 값입니다.
    public init(values: MotionValues = MotionValues()) {
        self.init(
            id: TargetID(UUID().uuidString),
            values: values
        )
    }

    /// 문자열 식별자를 사용하는 Target을 만듭니다.
    ///
    /// - Parameters:
    ///   - id: 시간표와 재생기가 Target을 구분할 문자열입니다.
    ///   - values: 재생 전 View에 적용할 초기 값입니다. 기본값은 Identity 값입니다.
    public init(
        id: String,
        values: MotionValues = MotionValues()
    ) {
        self.init(
            id: TargetID(id),
            values: values
        )
    }

    /// 명시적인 식별자를 사용하는 Target을 만듭니다.
    ///
    /// - Parameters:
    ///   - id: 시간표와 재생기가 Target을 구분할 식별자입니다.
    ///   - values: 재생 전 View에 적용할 초기 값입니다. 기본값은 Identity 값입니다.
    public init(
        id: TargetID,
        values: MotionValues = MotionValues()
    ) {
        self.init(
            id: id,
            values: values,
            waitsForInitialPresentation: false
        )
    }

    private init(
        id: TargetID,
        values: MotionValues,
        waitsForInitialPresentation: Bool
    ) {
        self.waitsForInitialPresentation = waitsForInitialPresentation
        _storage = State(
            initialValue: PulseTargetStorage(
                id: id,
                values: values,
                waitsForInitialPresentation: waitsForInitialPresentation
            )
        )
    }

    /// 프로퍼티 래퍼와 직접 생성 방식에서 동일한 Target 핸들을 반환합니다.
    public var wrappedValue: PulseTarget {
        self
    }

    /// Target의 안정적인 식별자입니다.
    public var id: TargetID {
        storage.id
    }

    /// 현재 View에 적용할 Motion 값입니다.
    public var values: MotionValues {
        storage.values
    }

    /// 아직 적용하지 않은 Motion을 취소합니다.
    ///
    /// 이미 View에 적용한 값은 유지합니다.
    public func cancel() {
        storage.cancel()
    }

    /// Target이 현재 재생 중인지 반환합니다.
    public var isPlaying: Bool {
        storage.isPlaying
    }

    var resolvedStorage: PulseTargetStorage {
        storage
    }

    var requiresInitialPresentationBarrier: Bool {
        waitsForInitialPresentation
    }
}

@MainActor
@Observable
final class PulseTargetStorage: PulsePlaybackTarget {
    let id: TargetID
    private(set) var values: MotionValues
    let player = PulsePlayer()

    @ObservationIgnored
    private weak var activeSession: (any PulsePlaybackSession)?

    @ObservationIgnored
    private var isReadyForPlayback: Bool

    @ObservationIgnored
    private var readyForPlaybackAction: (@MainActor () -> Void)?

    init(
        id: TargetID,
        values: MotionValues,
        waitsForInitialPresentation: Bool = false
    ) {
        self.id = id
        self.values = values
        isReadyForPlayback = !waitsForInitialPresentation
    }

    func performWhenReadyForPlayback(
        _ action: @escaping @MainActor () -> Void
    ) {
        guard !isReadyForPlayback else {
            action()
            return
        }

        readyForPlaybackAction = action
    }

    func markReadyForPlayback() {
        guard !isReadyForPlayback else {
            return
        }

        isReadyForPlayback = true

        let action = readyForPlaybackAction
        readyForPlaybackAction = nil
        action?()
    }

    func reset(using motion: Motion) {
        applyWithoutAnimation { values in
            values = MotionValues()
            values.applyStartValues(of: motion)
        }
    }

    func applyStartValues(of motion: Motion) {
        applyWithoutAnimation { values in
            values.applyStartValues(of: motion)
        }
    }

    func applyEndValues(of motion: Motion) {
        values.applyEndValues(of: motion)
    }

    func activate(_ session: any PulsePlaybackSession) {
        guard activeSession !== session else {
            return
        }

        activeSession?.cancel(target: id)
        readyForPlaybackAction = nil
        activeSession = session
    }

    func cancel() {
        activeSession?.cancel(target: id)
        readyForPlaybackAction = nil
    }

    var isPlaying: Bool {
        activeSession?.isPlaying(target: id) ?? false
    }

    private func applyWithoutAnimation(_ update: (inout MotionValues) -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            update(&values)
        }
    }
}
