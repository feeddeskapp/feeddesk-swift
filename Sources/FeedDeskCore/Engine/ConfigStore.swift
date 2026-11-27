package final class ConfigStore: Sendable {
    private struct State {
        var loaded = false
        var value: RemoteConfig?
        var observers: [@Sendable (RemoteConfig) -> Void] = []
    }

    private let state = Locked(State())
    private let identity: IdentityStore

    package init(identity: IdentityStore) {
        self.identity = identity
    }

    package var current: RemoteConfig? {
        state.withLock { state in
            if !state.loaded {
                state.value = identity.loadConfig()
                state.loaded = true
            }
            return state.value
        }
    }

    package func update(_ config: RemoteConfig) {
        let observers = state.withLock { state -> [@Sendable (RemoteConfig) -> Void] in
            state.value = config
            state.loaded = true
            return state.observers
        }
        identity.saveConfig(config)
        observers.forEach { $0(config) }
    }

    package func observe(_ observer: @escaping @Sendable (RemoteConfig) -> Void) {
        state.withLock { $0.observers.append(observer) }
    }
}
