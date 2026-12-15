import SwiftUI

struct DeviceListView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        Card {
            SectionHeader(title: "Devices") {
                Button {
                    Task { await state.refreshDevices() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Refresh device list")
            }

            if state.devices.isEmpty {
                emptyState
            } else {
                VStack(spacing: 4) {
                    ForEach(state.devices) { device in
                        DeviceRow(
                            device: device,
                            name: state.displayName(for: device),
                            isSelected: device.serial == state.selectedSerial,
                            isMirroring: device.serial == state.mirroringSerial,
                            onRename: { state.requestRename(device) }
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            guard !state.isMirroring else { return }
                            state.selectedSerial = device.serial
                        }
                        .contextMenu { menu(for: device) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func menu(for device: AndroidDevice) -> some View {
        Button("Rename…") { state.requestRename(device) }
        Button("Copy Serial") { Clipboard.copy(device.serial) }
        if device.connectionType == .wifi {
            Divider()
            Button("Disconnect") { state.disconnect(device) }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "cable.connector.slash")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("No devices connected")
                .font(.callout.weight(.medium))
            Text("Plug in your phone with USB debugging enabled, or connect over Wi-Fi below.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }
}

private struct DeviceRow: View {
    let device: AndroidDevice
    let name: String
    let isSelected: Bool
    let isMirroring: Bool
    let onRename: () -> Void
    @ViewState private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "iphone")
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(device.isReady ? Color.accentColor : .secondary)
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(device.serial)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 4)

            if hovering || isSelected {
                Button(action: onRename) {
                    Image(systemName: "pencil")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .help("Rename")
            }

            if !device.isReady {
                Text(device.state.label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.orange)
            } else if isMirroring {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .foregroundStyle(.green)
            }

            Label(device.connectionType.label, systemImage: device.connectionType.symbol)
                .font(.system(size: 10.5, weight: .medium))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.primary.opacity(0.08)))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.16) : hovering ? Color.primary.opacity(0.05) : .clear)
        )
        .onHover { hovering = $0 }
    }
}
