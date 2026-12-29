import SwiftUI

struct Panels: View {
    let panel: Panel
    @EnvironmentObject var reader: Reader
    @Environment(\.dismiss) var dismiss
    @State private var config = Service.load() ?? Service()
    @State private var error = ""

    var body: some View {
        NavigationStack {
            List {
                switch panel {
                case .guide:
                    Section("先在「快捷指令」中新建指令") {
                        Text("1   添加系统的「截屏」操作。")
                        Text("2   接着添加「用页间解读截图」，将输入设为上一步的截屏结果。不要先打开页间。")
                        Text("3   命名为「读这一页」，保存并运行一次，按系统提示授权。")
                    }
                    Section("绑定小白点") {
                        Text("打开设置 → 辅助功能 → 触控 → 辅助触控，开启后在自定操作中将「轻点两下」设为「读这一页」。")
                        Text("也可以在触控 → 轻点背面中绑定同一个快捷指令。")
                    }
                    Section("在微信读书中") {
                        Text("打开目录或正文，隐藏菜单后触发指令。页间打开后，核对文字，填写书名和阅读目标。")
                        Text("若书页限制截屏，可在允许复制时粘贴文字，或手动输入问题和书名。")
                    }
                case .history:
                    if reader.history.isEmpty {
                        Text("暂无记录。生成导读后，会在本机保留最近 50 条。")
                    } else {
                        Section("最近 50 条 · 左滑删除") {
                            ForEach(reader.history) { item in
                                Button { reader.open(item) } label: { Entry(item: item) }
                            }.onDelete { indexes in
                                if indexes.contains(where: { reader.history[$0].id == reader.draft.id }) {
                                    reader.open(edit: false)
                                }
                                reader.history.remove(atOffsets: indexes)
                                reader.save()
                            }
                        }
                    }
                case .settings:
                    Section("AI 服务") {
                        Picker("服务商", selection: $config.deepSeek) {
                            Text("OpenAI").tag(false)
                            Text("DeepSeek").tag(true)
                        }.onChange(of: config.deepSeek) { _, selected in
                            config.key = ""
                            config.model = selected ? "deepseek-v4-flash" : "gpt-4o-mini"
                        }
                        TextField("模型名称", text: $config.model).textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField("API Key", text: $config.key).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Text("请使用自己的 API 密钥和可用模型。请求发往 " + config.host + "，服务商可能按用量收费。密钥保存在本机钥匙串。")
                            .font(.footnote).foregroundStyle(.secondary)
                        if !error.isEmpty { Text(error).foregroundStyle(.red) }
                        Button("保存设置") {
                            config.model = config.model.clean
                            config.key = config.key.clean
                            do { try config.store(); dismiss() }
                            catch { self.error = "保存失败，请重试。" }
                        }.disabled(config.model.clean.isEmpty || config.key.clean.isEmpty)
                        Button("移除本机密钥", role: .destructive) {
                            if Service.remove() { dismiss() } else { error = "移除失败，请重试。" }
                        }
                    }
                    Section("隐私") {
                        Text("原图仅供本机识别。书页文字和问答记录保存在本机，可在阅读记录中左滑删除。发送前请核对内容和服务商的数据政策。")
                    }
                }
            }
            .navigationTitle(panel == .settings ? "设置" : panel == .guide ? "快捷启动" : "阅读记录")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("关闭") { dismiss() } } }
        }
    }
}
