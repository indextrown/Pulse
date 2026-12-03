/// Pulse의 재생 대상 연결 토큰을 SwiftUI Target Store로 되돌립니다.
///
/// `Pulse`는 값 타입이라 Store를 직접 들고 있지 않습니다. Store가 만들어질 때 자신의
/// 토큰을 등록하고, 재생 요청은 토큰으로 Store를 찾습니다. Store는 약하게 참조하므로
/// 등록이 Target 생명주기를 늘리지 않습니다.
@MainActor
final class SwiftUITargetRegistry {
    static let shared = SwiftUITargetRegistry()

    private var stores: [PulseTargetBinding: WeakSwiftUITargetStore] = [:]

    func register(_ store: SwiftUITargetStore) {
        pruneReleasedStores()
        stores[store.binding] = WeakSwiftUITargetStore(store: store)
    }

    /// 토큰에 연결된 Store가 아직 살아 있으면 반환합니다.
    func store(for binding: PulseTargetBinding) -> SwiftUITargetStore? {
        guard let store = stores[binding]?.store else {
            stores.removeValue(forKey: binding)
            return nil
        }

        return store
    }

    var registeredStoreCount: Int {
        stores.count
    }

    private func pruneReleasedStores() {
        stores = stores.filter { $0.value.store != nil }
    }
}

@MainActor
private final class WeakSwiftUITargetStore {
    weak var store: SwiftUITargetStore?

    init(store: SwiftUITargetStore) {
        self.store = store
    }
}
