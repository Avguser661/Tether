import SwiftUI

struct MirrorControlCard: View {
    @EnvironmentObject private var state: AppState

    private var deviceName: String {
        if let device = state.selectedDevice { return state.displayName(for: device) }
        return "No device selected"
    }

    private var canStart: Bool { state.selectedDevice?.isReady == true && !state.isTransitioning }

    var body: some View {
        Card(padding: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.35), lineWidth: 1.5)
                        .frame(width: 30, height: 52)
                    if state.status == .active {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(LinearGradient(colors: [.accentColor, .accentColor.opacity(0.4)], startPoint: .top, endPoint: .bottom))
                            .frame(width: 24, height: 46)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(deviceName)
                            .font(.system(size: 15, weight: .semibold))
                            .lineLimit(1)
                        if let device = state.selectedDevice {
                            Button {
                                state.requestRename(device)
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(.borderless)
                            .help("Rename this device")
                        }
                    }
                    if let device = state.selectedDevice {
                        Label(device.connectionType == .usb ? "Connected by USB" : "Connected over Wi-Fi",
                              systemImage: device.connectionType.symbol)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            Button(action: state.toggleMirroring) {
                HStack {
                    if state.status == .connecting || state.isTransitioning {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: state.isMirroring ? "stop.fill" : "play.fill")
                    }
                    Text(state.isMirroring ? "Stop Mirroring" : "Start Mirroring")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(state.isMirroring ? .red : .accentColor)
            .disabled(state.isMirroring ? state.isTransitioning : !canStart)

            Divider().padding(.vertical, 2)

            VStack(spacing: 6) {
                optionToggle("Keep portrait", "rectangle.portrait", \.keepPortrait)
                optionToggle("Turn off phone screen", "iphone.slash", \.turnScreenOff)
                optionToggle("Stay awake", "cup.and.saucer", \.stayAwake)
                optionToggle("Always on top", "macwindow.on.rectangle", \.alwaysOnTop)
                optionToggle("Forward audio", "speaker.wave.2", \.forwardAudio)
                optionToggle("Borderless window", "rectangle.dashed", \.borderless)
            }

            VStack(alignment: .leading, spacing: 8) {
                LabeledPicker(title: "Resolution") {
                    Picker("Resolution", selection: $state.options.resolution) {
                        ForEach(MirrorResolution.allCases) { Text($0.label).tag($0) }
                    }
                }
                LabeledPicker(title: "Bitrate") {
                    Picker("Bitrate", selection: $state.options.bitrate) {
                        ForEach(MirrorBitrate.allCases) { Text($0.label).tag($0) }
                    }
                }
            }
            .padding(.top, 4)

            if state.isMirroring {
                Text("Settings apply the next time you start mirroring.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func optionToggle(_ title: String, _ symbol: String, _ keyPath: WritableKeyPath<MirrorOptions, Bool>) -> some View {
        Toggle(isOn: Binding(
            get: { state.options[keyPath: keyPath] },
            set: { state.options[keyPath: keyPath] = $0 }
        )) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12.5))
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(state.isMirroring)
    }
}

private struct LabeledPicker<P: View>: View {
    let title: String
    @ViewBuilder var picker: P
    @EnvironmentObject private var state: AppState

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 12.5))
                .frame(width: 76, alignment: .leading)
            picker
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(state.isMirroring)
        }
    }
}
