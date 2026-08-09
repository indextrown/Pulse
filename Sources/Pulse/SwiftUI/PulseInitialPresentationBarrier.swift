import Foundation
import QuartzCore

#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

/// 숨겨진 Target이 화면 전환과 실제 화면 갱신을 마친 뒤 재생되도록 동기화합니다.
@MainActor
enum PulseInitialPresentationBarrier {
    /// 활성 화면 전환이 끝나고 초기 숨김 상태가 화면에 반영될 때까지 기다립니다.
    static func wait() async {
#if os(iOS)
        await waitForActiveViewControllerTransition()
#endif

        let waiter = DisplayRefreshWaiter(refreshCount: 0)
        await waiter.wait()
    }

#if os(iOS)
    private static func waitForActiveViewControllerTransition() async {
        guard let transitionCoordinator = activeTransitionCoordinator() else {
            return
        }

        await withCheckedContinuation { continuation in
            let didRegister = transitionCoordinator.animate(
                alongsideTransition: nil
            ) { _ in
                continuation.resume()
            }

            guard !didRegister else {
                return
            }

            continuation.resume()
        }
    }

    private static func activeTransitionCoordinator()
        -> (any UIViewControllerTransitionCoordinator)? {
        guard let rootViewController = keyWindow?.rootViewController else {
            return nil
        }

        var pendingViewControllers = [rootViewController]
        var currentIndex = 0

        while currentIndex < pendingViewControllers.count {
            let viewController = pendingViewControllers[currentIndex]
            currentIndex += 1

            if let transitionCoordinator = viewController.transitionCoordinator,
               transitionCoordinator.isAnimated {
                return transitionCoordinator
            }

            pendingViewControllers.append(contentsOf: viewController.children)

            if let presentedViewController = viewController.presentedViewController {
                pendingViewControllers.append(presentedViewController)
            }
        }

        return nil
    }

    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
    }
#endif
}

@MainActor
private final class DisplayRefreshWaiter: NSObject {
    private var remainingRefreshCount: Int
    private var continuation: CheckedContinuation<Void, Never>?
    private var displayLink: CADisplayLink?

    init(refreshCount: Int) {
        remainingRefreshCount = refreshCount
    }

    func wait() async {
        guard remainingRefreshCount > 0 else {
            return
        }
        await withCheckedContinuation { continuation in
            self.continuation = continuation

            guard let displayLink = makeDisplayLink() else {
                self.continuation = nil
                continuation.resume()
                return
            }

            self.displayLink = displayLink
            displayLink.add(to: .main, forMode: .common)
        }
    }

    private func makeDisplayLink() -> CADisplayLink? {
#if os(macOS)
        (NSScreen.main ?? NSScreen.screens.first)?.displayLink(
            target: self,
            selector: #selector(displayDidRefresh)
        )
#else
        CADisplayLink(
            target: self,
            selector: #selector(displayDidRefresh)
        )
#endif
    }

    @objc
    private func displayDidRefresh() {
        remainingRefreshCount -= 1

        guard remainingRefreshCount == 0 else {
            return
        }

        displayLink?.invalidate()
        displayLink = nil

        let continuation = continuation
        self.continuation = nil
        continuation?.resume()
    }
}
