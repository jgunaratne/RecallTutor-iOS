import RecallTutorCore
import SwiftUI

/// The voice tutor's speaker, and the button to ask something while it's connected.
/// Sits in a `NavigationCapsule`, so the buttons have no glass of their own.
struct VoiceControlBar: View {
    let tutor: VoiceTutor

    var body: some View {
        HStack(spacing: 6) {
            // Instead of a slashed speaker, which looks muted rather than disconnected.
            if tutor.status == .error {
                reconnectPill
            } else {
                speakerButton

                if tutor.status == .connected {
                    micPill
                }
            }
        }
    }

    private var reconnectPill: some View {
        Button {
            tutor.connect()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                Text("Reconnect")
                    .font(.appBody(size: 15, weight: .medium))
            }
            .fixedSize()
            .foregroundStyle(Theme.danger)
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(Theme.danger.opacity(0.12), in: .capsule)
            .overlay {
                Capsule().stroke(Theme.danger.opacity(0.35), lineWidth: 1)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Voice connection lost. Reconnect voice tutor")
    }

    private var isConnecting: Bool {
        tutor.status == .connecting || tutor.status == .reconnecting
    }

    private var speakerButton: some View {
        Button {
            if tutor.status == .connected {
                tutor.isMuted.toggle()
            } else if tutor.status == .idle || tutor.status == .error {
                tutor.connect()
            }
        } label: {
            Group {
                if isConnecting {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(Theme.accent)
                } else {
                    Image(systemName: speakerIcon)
                        .font(.system(size: 17, weight: .medium))
                }
            }
            .foregroundStyle(speakerTint)
            .frame(width: 44, height: 40)
            .background(speakerFill, in: .capsule)
            .background {
                if tutor.isSpeaking && !tutor.isMuted {
                    Capsule()
                        .fill(Theme.accent.opacity(0.3))
                        .modifier(PulseEffect())
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isConnecting)
        .accessibilityLabel(speakerAccessibilityLabel)
    }

    private var speakerAccessibilityLabel: String {
        switch tutor.status {
        case .connected: tutor.isMuted ? "Unmute voice tutor" : "Mute voice tutor"
        case .connecting, .reconnecting: "Connecting voice tutor"
        default: "Start voice tutor"
        }
    }

    private var speakerIcon: String {
        // Mute slash only means something while connected; a disconnected
        // tutor shows the plain speaker as its "start" affordance.
        tutor.status == .connected && tutor.isMuted
            ? "speaker.slash.fill" : "speaker.wave.2.fill"
    }

    private var speakerFill: Color {
        switch tutor.status {
        case .connecting, .reconnecting: Theme.accent.opacity(0.2)
        case .connected: tutor.isMuted ? Theme.stateHover : Theme.accent.opacity(0.15)
        default: .clear  // disconnected — no active fill
        }
    }

    private var speakerTint: Color {
        guard tutor.status == .connected else { return Theme.textSecondary }
        return tutor.isMuted ? Theme.textTertiary : Theme.accent
    }

    private var micPill: some View {
        Button {
            tutor.toggleMic()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: tutor.isMicOpen ? "mic.fill" : "mic")
                    .font(.system(size: 17, weight: .medium))
                Text(tutor.isMicOpen ? "Stop" : "Ask")
                    .font(.appBody(size: 15, weight: .medium))
            }
            .fixedSize()
            .foregroundStyle(tutor.isMicOpen ? Theme.danger : Theme.textSecondary)
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(tutor.isMicOpen ? Theme.danger.opacity(0.12) : .clear, in: .capsule)
            .overlay {
                if tutor.isMicOpen {
                    Capsule()
                        .stroke(Theme.danger.opacity(0.4), lineWidth: 1.5)
                        .modifier(PulseEffect())
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tutor.isMicOpen ? "Stop asking" : "Ask a question")
    }
}

/// What went wrong with the voice tutor, above the bar with its buttons.
struct VoiceNotice: View {
    let tutor: VoiceTutor

    var body: some View {
        if let message = tutor.errorMessage {
            Text(message)
                .font(.appBody(size: 15))
                .foregroundStyle(Theme.danger)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.top, 6)
                .readableWidth()
        }
    }
}

/// Continuous soft pulse used for the speaking ring and live mic border.
private struct PulseEffect: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var pulsing = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(pulsing ? 1.35 : 1)
            .opacity(pulsing ? 0 : 0.9)
            .animation(.easeOut(duration: 1.5).repeatForever(autoreverses: false), value: pulsing)
            .onAppear { pulsing = !reducesMotion }
    }
}
