import PerchCore
import SwiftUI

struct PanelView: View {
    let model: PanelModel
    let resized: (CGSize) -> Void

    var body: some View {
        Group {
            switch model.page {
            case .hello: Hello(model: model)
            case .nest: NestPage(model: model)
            case .ask(let item): AskPage(model: model, item: item)
            case .rename(let item): RenamePage(model: model, item: item)
            case .working(let title): WorkingPage(title: title)
            }
        }
        .frame(width: 228, alignment: .leading)
        .padding(12)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self, of: \.size, action: resized)
    }
}

private struct Hello: View {
    let model: PanelModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Hi, I'm \(model.birdName).").font(.headline)
            Text("Drop a file or text on me. I hold it for a day, or do a small job with it.")
            Text("When Claude, Codex or a long download finishes, I come and get you.")
            HStack {
                Button("Later") { model.shut() }
                Spacer()
                Button("Set Up Alerts") { model.setUpAlerts() }.keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct NestPage: View {
    let model: PanelModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let message = model.message {
                Text(message).font(.callout.weight(.medium)).lineLimit(3).truncationMode(.middle).padding(.horizontal, 6)
            }
            if model.items.isEmpty {
                Text("Nothing here. Drop a file or text on me.")
                    .font(.callout).foregroundStyle(.secondary).padding(.horizontal, 6).padding(.vertical, 4)
            } else if model.items.count <= 6 {
                rows
            } else {
                ScrollView { rows }.frame(height: 226)
            }
        }
    }

    private var rows: some View {
        VStack(spacing: 2) {
            ForEach(model.items) { Row(model: model, item: $0) }
        }
    }
}

private struct Row: View {
    let model: PanelModel
    let item: HeldItem
    @State private var isOver = false

    var body: some View {
        let isGone = model.isGone(item)
        HStack(spacing: 8) {
            Thing(model: model, item: item)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title).lineLimit(1).truncationMode(.middle)
                if isGone { Text("This file is gone").font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            Button("Let go", systemImage: "xmark") { model.letGo(item) }
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                .opacity(isOver || isGone ? 1 : 0)
        }
        .font(.callout)
        .padding(.horizontal, 6)
        .frame(height: 36)
        .background(.primary.opacity(isOver ? 0.08 : 0), in: .rect(cornerRadius: 7))
        .contentShape(.rect)
        .onHover { isOver = $0 }
        .onTapGesture { if !isGone { model.show(.ask(item)) } }
        .onDrag { dragged }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.show(.ask(item)) }
        .accessibilityAction(named: "Let go") { model.letGo(item) }
    }

    private var dragged: NSItemProvider {
        if case .text(let text) = item.kind { return NSItemProvider(object: text as NSString) }
        return model.file(of: item).map { NSItemProvider(object: $0 as NSURL) } ?? NSItemProvider()
    }
}

private struct Thing: View {
    let model: PanelModel
    let item: HeldItem

    var body: some View {
        if let file = model.file(of: item) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: file.path)).resizable().frame(width: 26, height: 26)
        } else {
            Image(systemName: { if case .text = item.kind { "text.alignleft" } else { "questionmark.folder" } }())
                .foregroundStyle(.secondary).frame(width: 26, height: 26)
        }
    }
}

private struct AskPage: View {
    let model: PanelModel
    let item: HeldItem

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Thing(model: model, item: item)
                Text(item.title).font(.callout.weight(.medium)).lineLimit(2).truncationMode(.middle)
            }
            Text("What should I do with this?").font(.callout).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(spacing: 6), GridItem()], spacing: 6) {
                ForEach(model.jobs(for: item), id: \.self) { job in
                    Button { model.start(job, on: item) } label: {
                        Text(title(of: job, for: model.file(of: item))).font(.callout).lineLimit(1).minimumScaleFactor(0.85).frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                }
            }
        }
    }
}

private struct RenamePage: View {
    let model: PanelModel
    let item: HeldItem
    @State private var name = ""
    @State private var folder = URL.homeDirectory
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Name", text: $name).textFieldStyle(.roundedBorder).focused($isTyping).onSubmit(finish)
            Button { folder = model.chooseFolder(startingAt: folder) ?? folder } label: {
                Label(folder.lastPathComponent, systemImage: "folder").lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button("Back") { model.show(.ask(item)) }
                Spacer()
                Button("Done", action: finish).keyboardShortcut(.defaultAction)
            }
        }
        .font(.callout)
        .onAppear {
            guard let file = model.file(of: item) else { return }
            name = file.lastPathComponent
            folder = file.deletingLastPathComponent()
            isTyping = true
        }
    }

    private func finish() { model.rename(item, to: name, in: folder) }
}

private struct WorkingPage: View {
    let title: String

    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(title).font(.callout)
            Spacer()
        }
        .padding(.vertical, 4)
    }
}
