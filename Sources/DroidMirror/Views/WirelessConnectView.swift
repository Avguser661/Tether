import SwiftUI

struct WirelessConnectView: View {
    @EnvironmentObject private var state: AppState
    @AppStorage("wirelessExpanded") private var expanded = false
    @ViewState private var address = ""
    @ViewState private var pairAddress = ""
    @ViewState private var pairCode = ""
    @FocusState private var codeFocused: Bool

    private var canSwitchToWiFi: Bool {
        guard let device = state.selectedDevice else { return false }
        return device.isReady && device.connectionType == .usb && state.wirelessActivity == nil
    }

    var body: some View {
        Card {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 14) {
                    if let activity = state.wirelessActivity {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(activity).font(.caption).foregroundStyle(.secondary)
                        }
                    }

                    nearbySection

                    // One-click USB → Wi-Fi
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            state.switchSelectedDeviceToWiFi()
                        } label: {
                            Label("Switch USB Device to Wi-Fi", systemImage: "wifi")
                                .frame(maxWidth: .infinity)
                        }
                        .controlSize(.large)
                        .disabled(!canSwitchToWiFi)
                        Text("Finds the phone's IP, runs adb tcpip 5555, then connects. Phone and Mac must share a network.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    // Manual connect
                    VStack(alignment: .leading, spacing: 6) {
                        SectionHeader(title: "Connect to IP")
                        HStack {
                            TextField("192.168.1.20:5555", text: $address)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                                .onSubmit { state.connect(to: address) }
                            Button("Connect") { state.connect(to: address) }
                                .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty || state.wirelessActivity != nil)
                        }
                    }

                    // Android 11+ pairing
                    VStack(alignment: .leading, spacing: 6) {
                        SectionHeader(title: "Pair (Android 11+ Wireless Debugging)")
                        HStack {
                            TextField("IP:pairing port", text: $pairAddress)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                            TextField("Code", text: $pairCode)
                                .focused($codeFocused)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                                .frame(width: 80)
                            Button("Pair") { state.pair(address: pairAddress, code: pairCode) }
                                .disabled(pairAddress.isEmpty || pairCode.isEmpty || state.wirelessActivity != nil)
                        }
                        Text("On the phone: Developer options → Wireless debugging → Pair device with pairing code.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !state.savedEndpoints.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            SectionHeader(title: "Recent")
                            ForEach(state.savedEndpoints) { endpoint in
                                savedRow(endpoint)
                            }
                        }
                    }
                }
                .padding(.top, 10)
            } label: {
                Label("Connect via Wi-Fi", systemImage: "wifi")
                    .font(.system(size: 13, weight: .semibold))
            }
        }
    }

    /// Phones announcing Wireless debugging on this network: no typing IPs or ports.
    private var nearbySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "On This Network") {
                if state.discoveredServices.isEmpty {
                    ProgressView().controlSize(.mini)
                }
            }
            if state.discoveredServices.isEmpty {
                Text("Looking for phones… Open Developer options → Wireless debugging on the phone and keep it unlocked.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(state.discoveredServices) { service in
                    nearbyRow(service)
                }
            }
            Toggle("Reconnect to known phones automatically", isOn: $state.autoReconnect)
                .toggleStyle(.checkbox)
                .font(.caption)
        }
    }

    private func nearbyRow(_ service: DiscoveredService) -> some View {
        HStack(spacing: 8) {
            Image(systemName: service.kind == .pairing ? "link.badge.plus" : "iphone.radiowaves.left.and.right")
                .foregroundStyle(Color.accentColor)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(state.displayName(for: service))
                    .font(.system(size: 12, weight: .medium))
                Text(service.kind == .pairing ? "\(service.address) · ready to pair" : service.address)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            switch service.kind {
            case .connect:
                if state.isConnected(service) {
                    Label("Connected", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else {
                    Button("Connect") { state.connect(to: service) }
                        .controlSize(.small)
                        .disabled(state.wirelessActivity != nil)
                }
            case .pairing:
                Button("Pair…") {
                    pairAddress = service.address
                    codeFocused = true
                }
                .controlSize(.small)
                .help("Fills in the pairing address; type the 6-digit code from the phone")
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.05)))
    }

    private func savedRow(_ endpoint: SavedEndpoint) -> some View {
        let name: String? = state.displayName(for: endpoint)
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name ?? endpoint.host)
                    .font(.system(size: 12, weight: .medium))
                Text(endpoint.address ?? "\(endpoint.host) · paired")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let addr = endpoint.address {
                Button("Connect") { state.connect(to: addr) }
                    .controlSize(.small)
                    .disabled(state.wirelessActivity != nil || state.devices.contains { $0.serial == addr })
            } else {
                Button("Use") { address = "\(endpoint.host):" }
                    .controlSize(.small)
                    .help("Fill in the IP; add the port shown under Wireless debugging")
            }
            if endpoint.address != nil {
                Button {
                    state.requestRename(endpoint)
                } label: {
                    Image(systemName: "pencil")
                }
                .buttonStyle(.borderless)
                .help("Rename")
            }
            Button {
                state.forgetEndpoint(endpoint)
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .help("Forget")
        }
    }
}
