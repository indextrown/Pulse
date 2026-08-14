/// Runtime V2 재생 요청을 시작할 수 없는 내부 실패 이유입니다.
enum PlaybackRuntimeError: Error, Equatable {
    case compilation(PlaybackPlanCompilerError)
    case binding(TargetBindingResolutionError)
    case registration(PlaybackSessionRegistryError)
    case rendering(SwiftUIRendererError)
    case sessionTransition(PlaybackSessionTransitionError)
}

/// Compiler, Binding, Lease, Presentation, Scheduler와 Renderer를 하나의 재생으로 조립합니다.
///
/// Runtime은 Timeline 관계를 다시 계산하거나 Target 값을 직접 수정하지 않습니다. 각 단계의
/// 결과를 다음 구성 요소에 전달하고 Session 생명주기만 조정합니다.
@MainActor
final class PlaybackRuntime {
    static let shared = PlaybackRuntime()

    private let bindingResolver: TargetBindingResolver
    private let sessionRegistry: PlaybackSessionRegistry
    private let presentationGate: SwiftUIPresentationGate
    private let scheduler: PlaybackScheduler
    private let renderer: any PlaybackRenderer

    init(
        bindingResolver: TargetBindingResolver = TargetBindingResolver(),
        sessionRegistry: PlaybackSessionRegistry = PlaybackSessionRegistry(),
        presentationGate: SwiftUIPresentationGate = .shared,
        scheduler: PlaybackScheduler = PlaybackScheduler(),
        renderer: any PlaybackRenderer = SwiftUIRenderer()
    ) {
        self.bindingResolver = bindingResolver
        self.sessionRegistry = sessionRegistry
        self.presentationGate = presentationGate
        self.scheduler = scheduler
        self.renderer = renderer
    }

    /// 불변 선언과 Target 연결 Snapshot으로 Runtime V2 재생을 시작합니다.
    ///
    /// Motion이 없는 입력은 Legacy Runtime과 같이 아무 Session도 만들지 않습니다.
    @discardableResult
    func play(
        definition: PlaybackDefinitionSnapshot,
        bindings bindingSnapshot: TargetBindingSnapshot
    ) throws -> PlaybackSessionID? {
        let plan: CompiledPlaybackPlan

        do {
            plan = try PlaybackPlanCompiler.compile(definition)
        } catch let error as PlaybackPlanCompilerError {
            throw PlaybackRuntimeError.compilation(error)
        }

        guard !plan.targetIDs.isEmpty else {
            return nil
        }

        let bindings: ResolvedBindings

        do {
            bindings = try bindingResolver.resolve(
                plan: plan,
                snapshot: bindingSnapshot
            )
        } catch let error as TargetBindingResolutionError {
            throw PlaybackRuntimeError.binding(error)
        }

        let session: PlaybackSession

        do {
            session = try sessionRegistry.register(
                plan: plan,
                bindings: bindings
            )
        } catch let error as TargetBindingResolutionError {
            throw PlaybackRuntimeError.binding(error)
        } catch let error as PlaybackSessionRegistryError {
            throw PlaybackRuntimeError.registration(error)
        }

        do {
            try renderer.prime(
                plan: plan,
                session: session,
                registry: sessionRegistry
            )
        } catch let error as SwiftUIRendererError {
            sessionRegistry.fail(sessionID: session.id)
            throw PlaybackRuntimeError.rendering(error)
        } catch {
            sessionRegistry.fail(sessionID: session.id)
            throw error
        }

        let presentationKeys = presentationKeys(for: session)

        if presentationKeys.isEmpty {
            do {
                try schedule(session)
            } catch {
                sessionRegistry.fail(sessionID: session.id)
                throw error
            }
        } else {
            do {
                try session.transition(to: .waitingForPresentation)
            } catch let error as PlaybackSessionTransitionError {
                sessionRegistry.fail(sessionID: session.id)
                throw PlaybackRuntimeError.sessionTransition(error)
            }

            let sessionID = session.id
            let startupTask = Task { @MainActor [weak self] in
                guard let self else {
                    return
                }

                await self.waitForPresentation(
                    sessionID: sessionID,
                    keys: presentationKeys
                )
            }
            session.attachStartupTask(startupTask)
        }

        return session.id
    }

    /// Store의 현재 Lease가 가리키는 Target 재생만 취소합니다.
    func cancel(target store: SwiftUITargetStore) {
        sessionRegistry.cancelTarget(store)
    }

    /// Store가 Runtime V2의 유효한 Lease를 소유하는지 반환합니다.
    func isPlaying(target store: SwiftUITargetStore) -> Bool {
        guard let lease = store.activeLease else {
            return false
        }

        return sessionRegistry.canWrite(using: lease)
    }

    var activeSessionCount: Int {
        sessionRegistry.activeSessionCount
    }

    var activeLeaseCount: Int {
        sessionRegistry.activeLeaseCount
    }

    var activeStartupTaskCount: Int {
        sessionRegistry.activeStartupTaskCount
    }

    var activeSchedulerTaskCount: Int {
        sessionRegistry.activeSchedulerTaskCount
    }

    /// 테스트에서 Session 해제를 weak 참조로 확인할 수 있게 현재 Session을 반환합니다.
    func session(for id: PlaybackSessionID) -> PlaybackSession? {
        sessionRegistry.session(for: id)
    }

    private func presentationKeys(
        for session: PlaybackSession
    ) -> Set<PresentationTargetKey> {
        var keys: Set<PresentationTargetKey> = []

        for targetID in session.activeTargetIDs {
            guard let store = session.bindings.store(for: targetID)
                    as? SwiftUITargetStore,
                  store.requiresInitialPresentationBarrier else {
                continue
            }

            keys.insert(presentationGate.presentationKey(for: store))
        }

        return keys
    }

    private func waitForPresentation(
        sessionID: PlaybackSessionID,
        keys: Set<PresentationTargetKey>
    ) async {
        defer {
            sessionRegistry.session(for: sessionID)?.startupDidFinish()
        }

        do {
            try await presentationGate.awaitReady(for: keys)
        } catch is CancellationError {
            return
        } catch {
            sessionRegistry.fail(sessionID: sessionID)
            return
        }

        guard let session = validSession(for: sessionID) else {
            return
        }

        do {
            try schedule(session)
        } catch {
            sessionRegistry.fail(sessionID: sessionID)
        }
    }

    private func schedule(_ session: PlaybackSession) throws {
        do {
            try session.transition(to: .scheduled)
        } catch let error as PlaybackSessionTransitionError {
            throw PlaybackRuntimeError.sessionTransition(error)
        }

        let sessionID = session.id
        let generation = session.generation
        let handle = scheduler.start(
            plan: session.plan,
            isSessionValid: { [weak self] in
                self?.isSessionValid(
                    sessionID: sessionID,
                    generation: generation
                ) ?? false
            },
            onStarted: { [weak self] _ in
                self?.schedulerDidStart(sessionID: sessionID)
            },
            onBatch: { [weak self] batch in
                self?.render(batch, sessionID: sessionID)
            },
            onCompletion: { [weak self] termination in
                self?.schedulerDidComplete(
                    sessionID: sessionID,
                    termination: termination
                )
            }
        )
        session.attachSchedulerHandle(handle)
    }

    private func validSession(
        for sessionID: PlaybackSessionID
    ) -> PlaybackSession? {
        sessionRegistry.removeReleasedTargets(sessionID: sessionID)
        return sessionRegistry.session(for: sessionID)
    }

    private func isSessionValid(
        sessionID: PlaybackSessionID,
        generation: UInt64
    ) -> Bool {
        sessionRegistry.removeReleasedTargets(sessionID: sessionID)
        return sessionRegistry.isValid(
            sessionID: sessionID,
            generation: generation
        )
    }

    private func schedulerDidStart(sessionID: PlaybackSessionID) {
        guard let session = validSession(for: sessionID) else {
            return
        }

        do {
            try session.transition(to: .running)
        } catch {
            sessionRegistry.fail(sessionID: sessionID)
        }
    }

    private func render(
        _ batch: PlaybackStartBatch,
        sessionID: PlaybackSessionID
    ) {
        guard let session = validSession(for: sessionID) else {
            return
        }

        renderer.render(
            batch,
            session: session,
            registry: sessionRegistry
        )
    }

    private func schedulerDidComplete(
        sessionID: PlaybackSessionID,
        termination: PlaybackSchedulerTermination
    ) {
        switch termination {
        case .finished:
            try? sessionRegistry.finish(sessionID: sessionID)
        case .cancelled:
            sessionRegistry.cancel(sessionID: sessionID)
        case .failed:
            sessionRegistry.fail(sessionID: sessionID)
        }
    }
}
