import SwiftUI

/// Collapsible log drawer pinned to the bottom of the window.
struct ConsoleDrawer: View {
    @EnvironmentObject private var state: AppState

    private var errorCount: Int { state.logs.filter { $0.level == .error }.count }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { state.consoleExpanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.right")
                            .rotationEffect(.degrees(state.consoleExpanded ? 90 : 0))
                            .font(.system(size: 10, weight: .bold))
                        Image(systemName: "terminal")
                        Text("Console Logs")
                            .font(.system(size: 12, weight: .semibold))
                        if errorCount > 0 {
                            Text("\(errorCount)")
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.red.opacity(0.85)))
                                .foregroundStyle(.white)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                if state.consoleExpanded {
                    Button { state.copyLogs() } label: { Image(systemName: "doc.on.doc") }
                        .buttonStyle(.borderless)
                        .help("Copy all logs")
                    Button { state.clearLogs() } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .help("Clear logs")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)

            if state.consoleExpanded {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(state.logs) { entry in
                                LogLine(entry: entry).id(entry.id)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 190)
                    .background(Color.black.opacity(0.25))
                    .onAppear { if let last = state.logs.last { proxy.scrollTo(last.id, anchor: .bottom) } }
                    .onChange(of: state.logs.count) { _ in
                        if let last = state.logs.last { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

private struct LogLine: View {
    let entry: LogEntry

    private var color: Color {
        switch entry.level {
        case .info: return .primary.opacity(0.85)
        case .warning: return .orange
        case .error: return .red
        case .hint: return .accentColor
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(entry.timestamp).foregroundStyle(.secondary)
            Text(entry.source.rawValue)
                .foregroundStyle(.secondary)
                .frame(width: 42, alignment: .leading)
            if entry.level == .hint { Image(systemName: "lightbulb.fill").foregroundStyle(color) }
            Text(entry.message)
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 10.5, design: .monospaced))
        .textSelection(.enabled)
    }
}
