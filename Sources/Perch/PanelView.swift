import PerchCore
import SwiftUI

struct PanelView: View {
    let model: PanelModel
    let resized: (CGSize) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch model.page {
            case .hello: Hello(model: model)
            case .nest: NestPage(model: model)
            case .ask(let item): AskPage(model: model, item: item)
            case .rename(let item): RenamePage(model: model, item: item)
            case .working(let item): WorkingPage(item: item)
            }
        }
        .font(.system(size: 12.5, design: .rounded))
        .foregroundStyle(Color.ink)
        .tint(.leaf)
        .frame(width: 220, alignment: .leading)
        .padding(16)
        .spoken(model.tail)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self, of: \.size, action: resized)
    }
}

private struct Title: View {
    let words: String
    init(_ words: String) { self.words = words }

    var body: some View {
        Text(words).font(.system(size: 14.5, weight: .bold, design: .rounded)).lineLimit(3).truncationMode(.middle).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct Hello: View {
    let model: PanelModel

    var body: some View {
        Title("Peep! I'm \(model.birdName).")
        Group {
            Text("Drop a file or some words on me. I'll keep them warm for a day, or do a little chore with them.")
            Text("When Claude, Codex or a long download is done, I'll fetch you.")
            Text("Pick me up to put me anywhere.")
        }
        .fixedSize(horizontal: false, vertical: true)
        HStack {
            Button("Maybe later") { model.shut() }.buttonStyle(Maybe()).mouseOnly()
            Spacer()
            Button("Yes, fetch me") { model.setUpAlerts() }.buttonStyle(Yes()).mouseOnly().keyboardShortcut(.defaultAction)
        }
        GoHome()
    }
}

/// The kill switch. One click on her, one click here.
private struct GoHome: View {
    var body: some View {
        Button { NSApp.terminate(nil) } label: {
            HStack {
                Label("Send me home", systemImage: "moon.zzz.fill")
                Spacer()
                Text(KillSwitch.keys)
            }
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .contentShape(.rect)
        }
        .buttonStyle(Maybe())
        .mouseOnly()
        .frame(height: 16)
        .help("Quits Perch. Open the app to call me back.")
        .accessibilityLabel("Send me home. Quits Perch.")
    }
}

private struct NestPage: View {
    let model: PanelModel

    var body: some View {
        if model.items.isEmpty {
            Title(model.message ?? "My nest is empty.")
            Text("Drop a file or some words on me. I'll keep them warm for a day.").fixedSize(horizontal: false, vertical: true)
        } else {
            Title(model.message ?? "In my nest")
            Group {
                if model.items.count <= 6 { rows } else { ScrollView { rows }.frame(height: 226) }
            }
            .padding(.horizontal, -6)
        }
        GoHome()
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
                if isGone { Text("Flew away. I can't find it.").font(.system(size: 11, design: .rounded)).foregroundStyle(Color.quiet) }
            }
            Spacer(minLength: 0)
            Button("Let go", systemImage: "xmark") { model.letGo(item) }
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 10, weight: .bold)).foregroundStyle(Color.quiet)
                .mouseOnly().help("Let go")
                .opacity(isOver || isGone ? 1 : 0)
        }
        .padding(.horizontal, 6)
        .frame(height: 36)
        .background(isOver ? Color.tile : .clear, in: .rect(cornerRadius: 9, style: .continuous))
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
            Image(nsImage: NSWorkspace.shared.icon(forFile: file.path)).resizable().frame(width: 24, height: 24)
        } else {
            Image(systemName: { if case .text = item.kind { "text.quote" } else { "questionmark" } }())
                .fontWeight(.semibold).foregroundStyle(Color.leaf).frame(width: 24, height: 24)
        }
    }
}

private struct AskPage: View {
    let model: PanelModel
    let item: HeldItem

    var body: some View {
        Title(greeting(for: item.kind, at: model.file(of: item)))
        HStack(spacing: 8) {
            Thing(model: model, item: item)
            Text(item.title).lineLimit(2).truncationMode(.middle)
        }
        Text("What shall I do with it?").foregroundStyle(Color.quiet)
        LazyVGrid(columns: [GridItem(spacing: 6), GridItem()], spacing: 6) {
            ForEach(model.jobs(for: item), id: \.self) { job in
                Button { model.start(job, on: item) } label: {
                    VStack(spacing: 5) {
                        Image(systemName: icon(of: job)).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.leaf).frame(height: 17)
                        Text(title(of: job, for: model.file(of: item))).fontWeight(.medium).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity).frame(height: 54)
                }
                .buttonStyle(Chore()).mouseOnly()
            }
        }
    }

    private func icon(of job: Job) -> String {
        switch job {
        case .makeSmaller: "arrow.down.right.and.arrow.up.left"
        case .convert: "photo.on.rectangle.angled"
        case .copyText: "text.viewfinder"
        case .renameOrMove: "pencil"
        case .clean: "eraser.fill"
        case .saveAsFile: "square.and.arrow.down"
        case .zip: "shippingbox.fill"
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
        Title("What's its new name?")
        TextField("Name", text: $name).textFieldStyle(.plain).focused($isTyping).onSubmit(finish)
            .padding(.horizontal, 10).frame(height: 32)
            .background(Color.tile, in: .rect(cornerRadius: 9, style: .continuous))
        Button { folder = model.chooseFolder(startingAt: folder) ?? folder } label: {
            Label { Text("It lives in \(folder.lastPathComponent)").lineLimit(1).truncationMode(.middle) } icon: { Image(systemName: "folder.fill").foregroundStyle(Color.leaf) }
                .padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading).frame(height: 32)
        }
        .buttonStyle(Chore()).mouseOnly()
        .help("Choose another folder")
        HStack {
            Button("Never mind") { model.show(.ask(item)) }.buttonStyle(Maybe()).mouseOnly()
            Spacer()
            Button("Done", action: finish).buttonStyle(Yes()).mouseOnly().keyboardShortcut(.defaultAction)
        }
        .onAppear {
            guard let file = model.file(of: item) else { return }
            name = file.lastPathComponent
            folder = file.deletingLastPathComponent()
            isTyping = true
        }
    }

    private func finish() { model.rename(item, to: name, in: folder) }
}

/// Three seeds, eaten one by one until the work is done.
private struct WorkingPage: View {
    let item: HeldItem
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack {
            Title("Pecking away")
            TimelineView(.periodic(from: .now, by: reduceMotion ? 60 : 0.35)) { time in
                let eaten = reduceMotion ? 0 : Int(time.date.timeIntervalSinceReferenceDate / 0.35) % 4
                HStack(spacing: 6) {
                    ForEach(0..<3) { Rectangle().fill(Color.seed).frame(width: 6, height: 6).opacity($0 < eaten ? 0 : 1) }
                }
            }
            .accessibilityHidden(true)
        }
        Text(item.title).foregroundStyle(Color.quiet).lineLimit(1).truncationMode(.middle)
    }
}
