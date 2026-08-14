import Foundation

/// 하나의 SwiftUI Target adapter 생명주기를 구분하는 내부 식별자입니다.
///
/// 같은 Target Store가 여러 View에 연결되거나 조건부 View가 교체될 수 있으므로
/// `TargetID`와 별개로 각 modifier의 Mount와 Unmount를 짝지을 때 사용합니다.
struct TargetMountToken: Hashable, Sendable {
    private let rawValue: UUID

    init() {
        rawValue = UUID()
    }
}

/// Presentation Gate에서 동일한 TargetID의 서로 다른 Store를 구분합니다.
struct PresentationTargetKey: Hashable {
    let targetID: TargetID
    let storeID: ObjectIdentifier

    @MainActor
    init(store: SwiftUITargetStore) {
        targetID = store.id
        storeID = ObjectIdentifier(store)
    }
}
