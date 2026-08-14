import QuartzCore

#if os(macOS)
    import AppKit
#endif

/// SwiftUI 상태 변경과 실제 화면 갱신 사이의 다음 표시 경계를 제공합니다.
@MainActor
protocol SwiftUIFrameBoundaryProvider: AnyObject {
    func nextFrame() async
}

/// 시스템 DisplayLink를 이용해 다음 표시 경계를 한 번 전달합니다.
///
/// 인스턴스는 Presentation Gate가 공유하며 Target마다 DisplayLink를 만들지 않습니다.
@MainActor
final class SystemSwiftUIFrameBoundaryProvider: NSObject,
    SwiftUIFrameBoundaryProvider
{
    private var continuation: CheckedContinuation<Void, Never>?
    private var displayLink: CADisplayLink?

    func nextFrame() async {
        precondition(continuation == nil, "FrameBoundaryProvider only supports one waiter.")

        await withCheckedContinuation { continuation in
            guard let displayLink = makeDisplayLink() else {
                continuation.resume()
                return
            }

            self.continuation = continuation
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
        displayLink?.invalidate()
        displayLink = nil

        let continuation = continuation
        self.continuation = nil
        continuation?.resume()
    }
}
