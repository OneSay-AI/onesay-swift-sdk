#if canImport(SwiftUI) && canImport(LiveKit) && canImport(LiveKitComponents)
import LiveKit
import LiveKitComponents
import OneSayControl
import OneSayRTC
import OneSayRTCCore
import SwiftUI

/// Resolves optional user-entered Control API base URL without silently falling back to `.production` on malformed input.
private func resolveStarterEnvironment(from rawText: String) -> Result<OneSayEnvironment, OneSayError> {
    let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
        return .success(.production)
    }
    guard let url = URL(string: trimmed),
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let scheme = components.scheme?.lowercased(),
          let host = components.host?.lowercased(),
          !host.isEmpty,
          components.user == nil, components.password == nil,
          components.query == nil, components.fragment == nil else {
        return .failure(OneSayError.invalidInput("Custom Control API URL is malformed. Enter a valid https:// origin or leave blank for Production."))
    }
    let isLoopback = host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]"
    guard scheme == "https" || (scheme == "http" && isLoopback) else {
        return .failure(OneSayError.invalidInput("Custom Control API URL must use https:// (or loopback http:// for local development)."))
    }
    return .success(.custom(url))
}

/// iOS 15+ / tvOS 15+ compatible navigation container using `NavigationStack` on newer OS releases.
private struct AdaptiveNavigationContainer<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, visionOS 1.0, *) {
            NavigationStack {
                content()
            }
        } else {
            NavigationView {
                content()
            }
        }
    }
}

/// SwiftUI starter modeled directly on `livekit-examples/agent-starter-swift` and `livekit/components-swift`.
/// Composes stock `LiveKit.Session(tokenSource:)` and `BarAudioVisualizer` with `OneSayTokenSource`,
/// visitor content consent observation, and RFC 8628 hardware companion QR pairing.
///
/// Audio routing is owned exclusively by stock `LiveKit.AudioManager.shared`.
@main
struct AgentStarterApp: App {
    /// Configurable OneSay Control API environment (default `.production`, or `.custom(url)` for regional nodes).
    @State private var customEndpointText: String = ""

    private var environmentResolution: Result<OneSayEnvironment, OneSayError> {
        resolveStarterEnvironment(from: customEndpointText)
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                VoiceAgentCallView(
                    environmentResolution: environmentResolution,
                    customEndpointText: $customEndpointText
                )
                .tabItem {
                    Label("Voice Agent", systemImage: "waveform")
                }

                HardwareCompanionPairingView(environmentResolution: environmentResolution)
                    .tabItem {
                        Label("Pair Device", systemImage: "qrcode.viewfinder")
                    }
            }
        }
    }
}

@MainActor
final class VoiceCallViewModel: ObservableObject {
    @Published var joinSecret: String = ""
    @Published var displayName: String = "Guest"
    @Published var allowContentDelivery: Bool = false
    @Published var isConnecting: Bool = false
    @Published var consentState: VisitorContentConsentState = .denied
    @Published var consentEpoch: Int64 = 0
    @Published var errorMessage: String?
    @Published var session: Session?

    private var tokenSource: OneSayTokenSource?
    private var consentObserver: OneSayConsentObserver?
    private var consentStreamTask: Task<Void, Never>?

    func startCall(environmentResolution: Result<OneSayEnvironment, OneSayError>) async {
        guard !isConnecting, session == nil else { return }
        errorMessage = nil

        let environment: OneSayEnvironment
        switch environmentResolution {
        case .success(let resolved):
            environment = resolved
        case .failure(let error):
            errorMessage = Self.formatError(error)
            return
        }

        isConnecting = true
        defer { isConnecting = false }

        // Always allocate a fresh OneSayTokenSource and stock LiveKit Session for each new call.
        let initialConsent = VisitorContentConsentDecisionInput(
            decision: allowContentDelivery ? "granted" : "denied"
        )
        let freshTokenSource = OneSayTokenSource(
            environment: environment,
            joinSecret: joinSecret.trimmingCharacters(in: .whitespacesAndNewlines),
            displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            visitorContentConsent: initialConsent
        )
        let freshSession = Session(tokenSource: freshTokenSource)
        let stateMachine = OneSayConsentStateMachine()
        let observer = OneSayConsentObserver(
            stateMachine: stateMachine,
            tokenSource: freshTokenSource
        )
        observer.attach(to: freshSession.room)

        self.tokenSource = freshTokenSource
        self.session = freshSession
        self.consentObserver = observer
        self.consentStreamTask?.cancel()
        self.consentStreamTask = Task { [weak self] in
            for await snapshot in await stateMachine.updates(emitCurrent: true) {
                self?.consentState = snapshot.state
                self?.consentEpoch = snapshot.epoch
            }
        }

        // Upstream LiveKit `Session.start()` is non-throwing and surfaces errors via `session.error`.
        await freshSession.start()
        if let sessionError = freshSession.error {
            await cleanupAfterCall()
            errorMessage = Self.formatError(sessionError)
            return
        }
        if !freshSession.isConnected {
            await cleanupAfterCall()
            errorMessage = "Realtime session failed to connect."
        }
    }

    func endCall() async {
        await cleanupAfterCall()
    }

    func updateVisitorConsent(grant: Bool) async {
        guard let tokenSource, let observer = consentObserver else { return }
        errorMessage = nil
        do {
            let resource: VisitorContentConsentResource
            if grant {
                resource = try await tokenSource.grantVisitorContentConsent()
            } else {
                resource = try await tokenSource.withdrawVisitorContentConsent()
            }
            _ = await observer.stateMachine.apply(resource: resource)
        } catch {
            errorMessage = Self.formatError(error)
        }
    }

    private func cleanupAfterCall() async {
        consentStreamTask?.cancel()
        consentStreamTask = nil
        if let session, let observer = consentObserver {
            observer.detach(from: session.room)
        }
        if let session {
            await session.end()
        }
        if let tokenSource {
            // Zeroize in-memory seat secrets and discard the spent token source so the next call starts cleanly.
            await tokenSource.clearSecrets()
        }
        consentObserver = nil
        tokenSource = nil
        session = nil
        consentState = .denied
        consentEpoch = 0
    }

    static func formatError(_ error: Error) -> String {
        if let oneSayError = error as? OneSayError {
            if let requestId = oneSayError.requestId {
                return "\(oneSayError.message) [\(oneSayError.rawCode), request: \(requestId)]"
            }
            return "\(oneSayError.message) [\(oneSayError.rawCode)]"
        }
        return error.localizedDescription
    }
}

/// Child view observing the stock LiveKit `Session` directly so SwiftUI re-renders live changes to
/// `session.agent`, `session.isConnected`, and `session.error` immediately.
private struct LiveVoiceSessionSection: View {
    @ObservedObject var session: Session
    let consentState: VisitorContentConsentState
    let consentEpoch: Int64
    let onGrantConsent: () -> Void
    let onWithdrawConsent: () -> Void
    let onEndCall: () -> Void

    var body: some View {
        Section("Live Audio") {
            HStack {
                Text("Status")
                Spacer()
                Text(session.isConnected ? "Connected" : "Disconnected")
                    .foregroundStyle(session.isConnected ? .green : .secondary)
            }
            if session.isConnected {
                BarAudioVisualizer(audioTrack: session.agent.audioTrack)
                    .frame(height: 64)
            }
            if let liveError = session.error {
                Text(VoiceCallViewModel.formatError(liveError))
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            Text("Consent: \(consentState.rawValue) (epoch \(consentEpoch))")
                .font(.caption)
            if session.isConnected {
                HStack {
                    Button("Grant Consent", action: onGrantConsent)
                    Spacer()
                    Button("Withdraw Consent", role: .destructive, action: onWithdrawConsent)
                }
            }
            Button(session.isConnected ? "Hang Up" : "Close Session", role: .destructive, action: onEndCall)
        }
    }
}

struct VoiceAgentCallView: View {
    let environmentResolution: Result<OneSayEnvironment, OneSayError>
    @Binding var customEndpointText: String
    @StateObject private var viewModel = VoiceCallViewModel()

    var body: some View {
        AdaptiveNavigationContainer {
            Form {
                Section("OneSay Environment") {
                    TextField("Custom Control API URL (optional, defaults to Production)", text: $customEndpointText)
                        .autocorrectionDisabled()
                    switch environmentResolution {
                    case .success(let environment):
                        Text("Active base URL: \(environment.baseURL.absoluteString)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .failure(let error):
                        Text(error.message)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                Section("Guest Agent Call") {
                    SecureField("Join Secret", text: $viewModel.joinSecret)
                    TextField("Display Name", text: $viewModel.displayName)
                    Toggle("Allow conversation content delivery", isOn: $viewModel.allowContentDelivery)
                        .disabled(viewModel.session != nil)
                }

                if let session = viewModel.session {
                    LiveVoiceSessionSection(
                        session: session,
                        consentState: viewModel.consentState,
                        consentEpoch: viewModel.consentEpoch,
                        onGrantConsent: {
                            Task { await viewModel.updateVisitorConsent(grant: true) }
                        },
                        onWithdrawConsent: {
                            Task { await viewModel.updateVisitorConsent(grant: false) }
                        },
                        onEndCall: {
                            Task { await viewModel.endCall() }
                        }
                    )
                } else {
                    Section {
                        Button(viewModel.isConnecting ? "Connecting..." : "Start Call") {
                            Task { await viewModel.startCall(environmentResolution: environmentResolution) }
                        }
                        .disabled(
                            viewModel.isConnecting
                                || viewModel.joinSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || (try? environmentResolution.get()) == nil
                        )
                    }
                }

                if let errorMessage = viewModel.errorMessage {
                    Section("Error") {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("OneSay Voice Agent")
        }
    }
}

struct HardwareCompanionPairingView: View {
    let environmentResolution: Result<OneSayEnvironment, OneSayError>

    @State private var bearerToken: String = ""
    @State private var scannedQRURL: String = ""
    @State private var manualCode: String = ""
    @State private var lookupResult: DevicePairingLookupResource?
    @State private var claimResult: DevicePairingClaimResource?
    @State private var devices: [MyDeviceSummary] = []
    @State private var errorMessage: String?
    @State private var isBusy: Bool = false

    var body: some View {
        AdaptiveNavigationContainer {
            Form {
                Section("Account Session") {
                    SecureField("Short-lived user bearer token", text: $bearerToken)
                    switch environmentResolution {
                    case .success(let environment):
                        Text("Target API: \(environment.baseURL.absoluteString)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .failure(let error):
                        Text(error.message)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                Section("Hardware QR or 6-Char Code") {
                    TextField("Scanned QR URL (/pair?code=...)", text: $scannedQRURL)
                        .autocorrectionDisabled()
                    Button("Extract Code from QR URL") {
                        errorMessage = nil
                        do {
                            let parsed = try OneSayHardwarePairing.parsePairingQRCode(scannedQRURL)
                            manualCode = parsed.formattedUserCode
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                    TextField("6-character pairing code (XXX-XXX)", text: $manualCode)
                        .autocorrectionDisabled()
                    Button("Look Up Hardware") {
                        Task { await lookupDevice() }
                    }
                    .disabled(isBusy)
                }

                if let lookupResult {
                    Section("Pending Hardware") {
                        Text("Model: \(lookupResult.model) (\(lookupResult.boardFamily))")
                        Text("Hardware ID: \(lookupResult.hardwareShortId)")
                        Text("Ownership: \(lookupResult.ownershipState)")
                        Button("Claim Into Personal Workspace") {
                            Task { await claimDevice() }
                        }
                        .disabled(isBusy || lookupResult.status != "pending")
                    }
                }

                if let claimResult {
                    Section("Paired Device") {
                        Text("Device ID: \(claimResult.device.id)")
                        Text("Status: \(claimResult.status)")
                    }
                }

                Section("My Devices") {
                    Button("Refresh My Devices") {
                        Task { await refreshDevices() }
                    }
                    .disabled(isBusy)
                    ForEach(devices, id: \.device.id) { summary in
                        VStack(alignment: .leading) {
                            Text(summary.device.name).font(.headline)
                            Text("\(summary.device.model) • \(summary.device.id)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if let errorMessage {
                    Section("Error") {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Hardware Pairing")
        }
    }

    private func makeClient() throws -> OneSayControlClient {
        let environment = try environmentResolution.get()
        return try OneSayControlClient(
            environment: environment,
            bearerToken: bearerToken
        )
    }

    private func lookupDevice() async {
        errorMessage = nil
        isBusy = true
        defer { isBusy = false }
        do {
            let client = try makeClient()
            let response = try await client.lookupDevicePairing(userCode: manualCode)
            lookupResult = response.value
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func claimDevice() async {
        errorMessage = nil
        isBusy = true
        defer { isBusy = false }
        do {
            let client = try makeClient()
            let request = DevicePairingConfirmRequest(
                userCode: manualCode,
                workspaceMode: "personal_default"
            )
            let response = try await client.claimDevicePairing(request)
            claimResult = response.value
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func refreshDevices() async {
        errorMessage = nil
        isBusy = true
        defer { isBusy = false }
        do {
            let client = try makeClient()
            let response = try await client.listMyDevices()
            devices = response.value
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
#endif
