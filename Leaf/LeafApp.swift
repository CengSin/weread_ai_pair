import SwiftUI
import PhotosUI

@main
struct LeafApp: App {
    var body: some Scene {
        WindowGroup {
            Library()
                .environmentObject(Reader.shared)
                .preferredColorScheme(.light)
                .tint(pine)
        }
    }
}

let pine = Color(red: 0.10, green: 0.30, blue: 0.25)
let paper = Color(red: 0.974, green: 0.963, blue: 0.925)
let ink = Color(red: 0.13, green: 0.18, blue: 0.16)
let rust = Color(red: 0.66, green: 0.29, blue: 0.14)

struct Cover: View {
    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.93, green: 0.58, blue: 0.32))
                .frame(width: 68).offset(x: 42, y: -30)
            ForEach(0..<3) { layer in
                ForEach([false, true], id: \.self) { right in
                    Path { path in
                        let y = CGFloat(layer * 13)
                        path.move(to: CGPoint(x: 110, y: 127))
                        path.addQuadCurve(to: CGPoint(x: 9, y: 105 - y), control: CGPoint(x: 62, y: 100 - y))
                        path.addLine(to: CGPoint(x: 22, y: 55 - y))
                        path.addQuadCurve(to: CGPoint(x: 110, y: 78), control: CGPoint(x: 75, y: 48 - y))
                        path.closeSubpath()
                    }
                    .fill([pine, Color(red: 0.44, green: 0.60, blue: 0.49), Color(red: 0.83, green: 0.86, blue: 0.73)][layer])
                    .scaleEffect(x: right ? -1 : 1, y: 1)
                }
            }
            Image(systemName: "sparkle").font(.title).foregroundStyle(pine).offset(x: -26, y: -53)
            Image(systemName: "sparkle").font(.caption).foregroundStyle(rust).offset(x: -48, y: -62)
        }.frame(width: 220, height: 144).accessibilityHidden(true)
    }
}

extension View {
    func card() -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.86), in: RoundedRectangle(cornerRadius: 18))
    }
    func primary() -> some View {
        font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity)
            .padding(.vertical, 17).background(pine, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct Library: View {
    @EnvironmentObject var reader: Reader
    @State private var image: PhotosPickerItem?
    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 20) {
                        if !reader.editing { home }
                        else if reader.draft.turns.isEmpty { Editor() }
                        else { Discussion() }
                    }
                    .padding(20)
                    .id("start")
                    .disabled(!reader.busy.isEmpty)
                }
                .onChange(of: reader.draft.turns.count) { _, count in
                    if count > 1, let last = reader.draft.turns.last {
                        proxy.scrollTo(last.id, anchor: .top)
                    } else { proxy.scrollTo("start", anchor: .top) }
                }
                .id(reader.draft.id)
                .scrollDismissesKeyboard(.interactively)
                .background(paper.ignoresSafeArea())
                .foregroundStyle(ink)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        if reader.editing {
                            Button { reader.open(edit: false) } label: { Label("首页", systemImage: "chevron.left") }
                        } else {
                            Text("页间").font(.system(size: 24, weight: .bold, design: .serif)).foregroundStyle(pine)
                        }
                    }
                    ToolbarItem(placement: .principal) {
                        if reader.editing { Text(reader.draft.turns.isEmpty ? "开始导读" : "共读笔记").bold() }
                    }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button { reader.panel = .history } label: { Label("阅读记录", systemImage: "clock.arrow.circlepath") }
                        Button { reader.panel = .settings } label: { Label("设置", systemImage: "gearshape") }
                    }
                }
                .overlay {
                    if !reader.busy.isEmpty {
                        VStack(spacing: 16) {
                            ProgressView()
                            Text(reader.busy)
                            Button("取消") { reader.cancel() }
                        }.padding(30).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
                    }
                }
            }
            .sheet(item: $reader.panel) { panel in Panels(panel: panel) }
            .alert("页间", isPresented: Binding(get: { !reader.message.isEmpty }, set: { if !$0 { reader.message = "" } })) {
                Button("知道了") {}
            } message: { Text(reader.message) }
        }
        .task(id: image) {
            guard let item = image else { return }
            defer { if image == item { image = nil } }
            let data = try? await item.loadTransferable(type: Data.self)
            guard !Task.isCancelled, !reader.editing, reader.busy.isEmpty else { return }
            if let data { reader.scan(data) } else { reader.message = "截图加载失败，请检查图片是否已下载。" }
        }
    }

    @ViewBuilder var home: some View {
        Cover().padding(.top, 24)
        VStack(spacing: 12) {
            Text("从这一页，读懂一本书").font(.system(size: 26, weight: .bold, design: .serif))
            Text("带上书页和你的问题，一起找出阅读顺序，\n补上书里省略的背景和例子。")
                .font(.subheadline).foregroundStyle(.secondary).lineSpacing(5)
        }.multilineTextAlignment(.center)
        VStack(spacing: 10) {
            PhotosPicker(selection: $image, matching: .images) {
                Label("导入书页截图", systemImage: "photo.on.rectangle").primary()
            }
            Button { reader.open() } label: {
                Label("输入或粘贴文字", systemImage: "doc.on.clipboard")
                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(pine.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
            }
        }.padding(.top, 10)
        Button { reader.panel = .guide } label: {
            Label("在微信读书里用小白点启动", systemImage: "hand.tap")
                .font(.subheadline)
        }
        if let last = reader.history.first {
            Divider()
            Text("继续阅读").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
            Button { reader.open(last) } label: { Entry(item: last).card() }
        }
    }
}

struct Entry: View {
    let item: Reading
    var body: some View {
        HStack {
            Image(systemName: "book.closed.fill").font(.title2).foregroundStyle(pine)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.book.clean.isEmpty ? item.page : item.book).font(.headline).foregroundStyle(ink).lineLimit(1)
                Text(item.goal).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption)
        }
    }
}

struct Editor: View {
    @EnvironmentObject var reader: Reader
    @State private var host = Service.load()?.host
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("正在读什么？").font(.title2.bold())
            TextField("书名或作者（建议填写）", text: $reader.draft.book).card()
            VStack(alignment: .leading) {
                Text("书页文字 · 可修改").font(.caption.bold()).foregroundStyle(rust)
                TextEditor(text: $reader.draft.page).scrollContentBackground(.hidden).frame(height: 155)
                if reader.draft.page.isEmpty {
                    PasteButton(payloadType: String.self) { values in reader.draft.page = values.joined(separator: "\n") }
                }
            }.card()
            Text("这次想读出什么？").font(.title2.bold()).padding(.top, 6)
            ForEach(["快速掌握全书框架", "理解这段话的背景和概念", "把书里的方法用到生活中"], id: \.self) { goal in
                Button { reader.draft.goal = goal } label: {
                    HStack {
                        Text(goal)
                        Spacer()
                        Image(systemName: reader.draft.goal == goal ? "checkmark.circle.fill" : "circle")
                    }.foregroundStyle(pine).card()
                }
            }
            TextField("也可以写下具体目标或问题", text: $reader.draft.goal, axis: .vertical).card()
            Text("请删去无关隐私。确认后将把书名、文字和目标发送至 " + (host ?? "你配置的 AI 服务") + "，不上传图片。")
                .font(.footnote).foregroundStyle(.secondary)
            let ready = !reader.draft.page.clean.isEmpty && !reader.draft.goal.clean.isEmpty
            Button {
                reader.ask("请按我的阅读目标生成导读。")
            } label: { Text(host == nil ? "配置 AI 服务" : "确认并生成导读").primary() }
                .disabled(!ready).opacity(ready ? 1 : 0.45)
        }.onChange(of: reader.panel) { _, _ in host = Service.load()?.host }
    }
}

struct Discussion: View {
    @EnvironmentObject var reader: Reader
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(reader.draft.book.clean.isEmpty ? "书页解读" : reader.draft.book).font(.title.bold())
            Text(reader.draft.goal).foregroundStyle(rust)
            DisclosureGroup("查看原文") { Text(reader.draft.page).textSelection(.enabled) }.card()
            Button("换个目标重新读") { reader.open(Reading(book: reader.draft.book, page: reader.draft.page)) }
            ForEach(reader.draft.turns) { turn in
                Text(turn.question).font(.headline).foregroundStyle(pine).id(turn.id)
                Text(turn.answer).lineSpacing(7).textSelection(.enabled).card()
            }
            Text("AI 解读可能有误，请对照原书核实。").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("举个反例") { reader.question = "请给一个反例，说明这个观点的适用边界。" }
                Button("补充背景") { reader.question = "理解这段话还需要哪些书外背景？" }
            }.buttonStyle(.bordered)
            TextField("继续追问…", text: $reader.question, axis: .vertical).card()
            Text("追问会连同原文、目标和最近四轮对话发送给当前 AI 服务。").font(.caption).foregroundStyle(.secondary)
            Button { reader.ask(reader.question) } label: { Text("发送追问").primary() }
                .disabled(reader.question.clean.isEmpty)
                .opacity(reader.question.clean.isEmpty ? 0.45 : 1)
        }
    }
}
