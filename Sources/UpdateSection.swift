import SwiftUI

enum UpdateStep: Equatable {
    case checking
    case upToDate
    case available
    case downloading(Double)
    case installing
    case failed
}

final class UpdateState: ObservableObject {
    /// A new step unfolds the section, no step folds it.
    @Published var step: UpdateStep? {
        didSet { if (step == nil) != (oldValue == nil) { isOpen = step != nil } }
    }
    @Published var isOpen = false
    /// The button's action: update, cancel or try again, depending on the step.
    var act: () -> Void = {}
}

/// Below the disks: the app's version and the whole update, from the notice to the
/// installation. Folded unless there is something to say.
struct UpdateSection: View {
    @ObservedObject var state: UpdateState
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        VStack(spacing: 0) {
            Button { state.isOpen.toggle() } label: {
                Image(systemName: state.isOpen ? "chevron.compact.up" : "chevron.compact.down")
                    .font(.system(size: 13))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Version and updates"))
            if state.isOpen { details }
        }
    }

    private var details: some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Text(verbatim: "v\(version)").monospacedDigit().foregroundStyle(.secondary)
                Spacer(minLength: 0)
                status
            }
            .lineLimit(1)
            .frame(height: 20)
            if case .downloading(let done) = state.step { bar(done) }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.top, 3)
        .padding(.bottom, 4)
    }

    @ViewBuilder private var status: some View {
        switch state.step {
        case nil:
            EmptyView()
        case .checking:
            Text("Checking…").foregroundStyle(.secondary)
        case .upToDate:
            Text("Up to date").foregroundStyle(.secondary)
        case .available:
            Button { state.act() } label: {
                Text("Update")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .frame(height: 18)
                    .background(Capsule().fill(Color.accentColor))
            }
            .buttonStyle(.plain)
        case .downloading(let done):
            Text(done, format: .percent.precision(.fractionLength(0))).monospacedDigit()
            Button { state.act() } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Cancel"))
        case .installing:
            Text("Installing…")
        case .failed:
            Text("Update failed").foregroundStyle(.red)
            Button("Try Again") { state.act() }.buttonStyle(.link).fixedSize()
        }
    }

    private func bar(_ done: Double) -> some View {
        Capsule().fill(.quaternary).frame(height: 4).overlay(alignment: .leading) {
            GeometryReader { Capsule().fill(Color.accentColor).frame(width: max(4, $0.size.width * min(done, 1))) }
        }
    }
}
