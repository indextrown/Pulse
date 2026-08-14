import Foundation

#if os(iOS)
    import UIKit
#endif

/// 활성 Container Transition에서 재생을 시작할 수 있었는지 나타냅니다.
enum SwiftUIContainerTransitionStartResult: Equatable {
    /// 현재 View 계층에 활성화된 전환이 없습니다.
    case unavailable

    /// 전환과 함께 실행할 시작 지점에 도달했습니다.
    case started

    /// 활성 전환은 있었지만 전환 컨텍스트가 시작 작업 등록을 거절했습니다.
    case rejected
}

/// SwiftUI가 포함된 UIKit Container Transition의 시작 지점을 제공합니다.
@MainActor
protocol SwiftUIContainerTransitionProvider: AnyObject {
    func awaitActiveTransitionStart() async
        -> SwiftUIContainerTransitionStartResult
}

/// Container Transition을 사용하지 않는 환경과 결정론적 테스트의 기본 Provider입니다.
@MainActor
final class UnavailableSwiftUIContainerTransitionProvider:
    SwiftUIContainerTransitionProvider
{
    func awaitActiveTransitionStart() async
        -> SwiftUIContainerTransitionStartResult
    {
        .unavailable
    }
}

/// 현재 iOS ViewController 계층에서 활성 전환을 찾아 재생 시작을 조정합니다.
@MainActor
final class SystemSwiftUIContainerTransitionProvider:
    SwiftUIContainerTransitionProvider
{
    func awaitActiveTransitionStart() async
        -> SwiftUIContainerTransitionStartResult
    {
        #if os(iOS)
            if let transitionCoordinator = activeTransitionCoordinator() {
                return await start(alongside: transitionCoordinator)
            }

            // SwiftUI의 onAppear가 NavigationStack의 UIKit 전환 생성보다 먼저 호출될 수
            // 있으므로 다음 Main RunLoop 기회에서 한 번 더 확인합니다.
            await waitForNextMainRunLoopTurn()

            guard let transitionCoordinator = activeTransitionCoordinator() else {
                return .unavailable
            }

            return await start(alongside: transitionCoordinator)
        #else
            return .unavailable
        #endif
    }

    #if os(iOS)
        private func start(
            alongside transitionCoordinator: any UIViewControllerTransitionCoordinator
        ) async -> SwiftUIContainerTransitionStartResult {
            await withCheckedContinuation { continuation in
                let waiter = TransitionStartWaiter(continuation: continuation)
                let didRegister = transitionCoordinator.animate(
                    alongsideTransition: { _ in
                        waiter.resume(returning: .started)
                    }
                )

                guard !didRegister else {
                    return
                }

                waiter.resume(returning: .rejected)
            }
        }

        private func waitForNextMainRunLoopTurn() async {
            await withCheckedContinuation { continuation in
                RunLoop.main.perform(inModes: [.common]) {
                    continuation.resume()
                }
            }
        }

        private func activeTransitionCoordinator()
            -> (any UIViewControllerTransitionCoordinator)?
        {
            guard let rootViewController = keyWindow?.rootViewController else {
                return nil
            }

            var pendingViewControllers = [rootViewController]
            var currentIndex = 0

            while currentIndex < pendingViewControllers.count {
                let viewController = pendingViewControllers[currentIndex]
                currentIndex += 1

                if let transitionCoordinator = viewController.transitionCoordinator,
                    transitionCoordinator.isAnimated
                {
                    return transitionCoordinator
                }

                pendingViewControllers.append(contentsOf: viewController.children)

                if let presentedViewController =
                    viewController.presentedViewController
                {
                    pendingViewControllers.append(presentedViewController)
                }
            }

            return nil
        }

        private var keyWindow: UIWindow? {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow)
        }
    #endif
}

#if os(iOS)
    @MainActor
    private final class TransitionStartWaiter {
        private var continuation:
            CheckedContinuation<
                SwiftUIContainerTransitionStartResult,
                Never
            >?

        init(
            continuation: CheckedContinuation<
                SwiftUIContainerTransitionStartResult,
                Never
            >
        ) {
            self.continuation = continuation
        }

        func resume(returning result: SwiftUIContainerTransitionStartResult) {
            let continuation = continuation
            self.continuation = nil
            continuation?.resume(returning: result)
        }
    }
#endif
