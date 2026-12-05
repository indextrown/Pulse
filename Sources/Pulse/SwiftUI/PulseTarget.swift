import Foundation
import SwiftUI

/// Pulse와 SwiftUI View를 연결하는 상태 핸들입니다.
///
/// `PulseTarget`은 View 자체를 보관하지 않습니다. Target의 식별자와 현재
/// `MotionValues`를 내부 저장소에 유지하고, `pulseTarget(_:)`이 이 값을 실제 View에
/// 적용합니다.
///
/// 프로퍼티 래퍼로 선언하고 `pulseTarget(_:)`으로 View에 연결한 뒤, Target에 재생을 요청합니다.
/// SwiftUI의 `@FocusState`와 `focused(_:)`처럼 선언과 연결이 나뉩니다.
///
/// ```swift
/// @PulseTarget private var card              // 처음부터 보입니다
/// @PulseTarget(.hidden) private var card     // 첫 재생 전까지 투명합니다
/// @PulseTarget("hero-card") private var card // 이름으로도 가리킵니다(TargetID, Pulse Spec)
///
/// CardView()
///     .pulseTarget(card)
///
/// Button("Like") { card.play(.bounce) }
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
        /// 첫 body부터 Opacity 0으로 그립니다. 재생을 요청하면 화면이 실제로 움직이기 시작한
        /// 프레임을 원점으로 잡을 때까지 첫 Motion의 시작값을 그립니다.
        case hidden

        var values: MotionValues {
            switch self {
            case .visible:
                MotionValues()
            case .hidden:
                MotionValues(opacity: 0)
            }
        }
    }

    @State private var storage: SwiftUITargetStore

    /// 재생 전 표시 상태를 사용하는 Target을 만듭니다.
    ///
    /// `.hidden`은 화면 진입 Motion이 `onAppear`에서 시작될 때 첫 렌더링의 깜빡임을
    /// 방지합니다. Scale과 위치 같은 실제 시작값은 재생을 요청한 뒤 첫 Motion에서 가져오며,
    /// View를 나타내려면 첫 Motion에서 Opacity를 `0`에서 표시 값으로 바꿔야 합니다.
    ///
    /// - Parameter initialVisibility: View가 Pulse 재생 전에 표시되는 방식입니다.
    public init(_ initialVisibility: InitialVisibility) {
        self.init(
            id: TargetID(UUID().uuidString),
            values: initialVisibility.values
        )
    }

    /// 이름으로도 가리킬 수 있는 Target을 만듭니다.
    ///
    /// 같은 이름의 `TargetID`로 만든 `Pulse`나 Pulse Spec의 `target`이 이 Target에 재생됩니다.
    ///
    /// ```swift
    /// @PulseTarget("hero-card") private var heroCard
    /// ```
    ///
    /// - Parameters:
    ///   - name: Target을 가리키는 이름입니다.
    ///   - initialVisibility: View가 Pulse 재생 전에 표시되는 방식입니다. 기본값은 `.visible`입니다.
    public init(_ name: String, _ initialVisibility: InitialVisibility = .visible) {
        self.init(id: TargetID(name), values: initialVisibility.values)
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
    @available(*, deprecated, message: "@PulseTarget(\"이름\")이나 PulseTarget(\"이름\")을 쓰세요. 초기 값이 필요하면 PulseTarget(id: TargetID(이름), values:)를 쓰세요.")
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
        _storage = State(initialValue: SwiftUITargetStore(id: id, values: values))
    }

    /// 프로퍼티 래퍼와 직접 생성 방식에서 동일한 Target 핸들을 반환합니다.
    public var wrappedValue: PulseTarget {
        self
    }

    /// Target의 안정적인 식별자입니다.
    public var id: TargetID {
        storage.id
    }

    /// View에 마지막으로 그린 Motion 값입니다. 재생 전에는 초기 값입니다.
    public var values: MotionValues {
        storage.values
    }

    /// 이 Target을 지금 재생에서 빼고 남은 Motion을 취소합니다.
    ///
    /// 이미 View에 그린 값은 유지합니다. 같은 재생의 다른 Target은 계속 재생합니다.
    public func cancel() {
        SwiftUITargetRegistry.shared.cancel(id)
    }

    /// Target이 지금 재생 중인지 반환합니다. 원점을 기다리는 동안에도 재생 중입니다.
    ///
    /// `body`에서 읽으면 마운트된 Target의 재생이 시작되거나 끝날 때 View를 다시 그립니다.
    /// 재생이 끝난 뒤의 갱신은 다음 런루프에 일어납니다.
    public var isPlaying: Bool {
        // 관찰 등록용입니다. 값은 슬롯 상태에서 읽어 마운트 전에도 맞게 답합니다.
        _ = storage.isFrameDriving
        return SwiftUITargetRegistry.shared.isPlaying(id)
    }

    var resolvedStorage: SwiftUITargetStore {
        storage
    }
}
