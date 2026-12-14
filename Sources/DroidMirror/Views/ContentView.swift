import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var updates: UpdateService

    var body: some View {
        Group {
            if !state.hasCheckedBinaries {
                ProgressView("Looking for adb and scrcpy…")
                    .frame(width: 420, height: 320)
            } else if !state.binariesReady {
                OnboardingView()
            } else {
                MainView()
            }
        }
        .background(GlassBackdrop())
        .sheet(isPresented: $state.showSetupTour) {
            SetupTourView()
        }
    }
}

struct MainView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var updates: UpdateService

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 12) {
                    header
                    if updates.showsBanner {
                        UpdateBanner(updates: updates)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    DeviceListView()
                    MirrorControlCard()
                    if state.isMirroring {
                        QuickActionsBar()
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    WirelessConnectView()
                }
                .padding(16)
                .padding(.top, 14) // room for the hidden title bar's traffic lights
                .glassGroup(spacing: 12)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: state.isMirroring)
            }
            Divider()
            ConsoleDrawer()
        }
        .frame(width: 420)
        .modifier(RenameDialog(state: state))
        .frame(minHeight: 560, idealHeight: 720, maxHeight: .infinity)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("DroidMirror")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text("Android screen mirroring")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            StatusPill(status: state.status, recording: state.isRecording)
        }
    }
}
