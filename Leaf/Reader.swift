import SwiftUI
import Vision
import AppIntents
import UniformTypeIdentifiers
import ImageIO

struct ReadPageIntent: AppIntent {
    static var title: LocalizedStringResource = "用页间解读截图"
    static var description = IntentDescription("导入截图，在本机识别书页文字并确认阅读目标。")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "书页截图", supportedContentTypes: [.image])
    var screenshot: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult {
        Reader.shared.scan(screenshot.data)
        return .result()
    }
}

enum Capture {
    static func recognize(_ data: Data) throws -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 4096
              ] as CFDictionary) else { throw Failure("图片无法读取，请换一张截图。") }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let lines = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
        guard !lines.isEmpty else { throw Failure("没有识别到文字，请确认截图清晰，或直接粘贴原文。") }
        return lines.joined(separator: "\n")
    }
}

struct Reading: Identifiable, Codable {
    var id = UUID()
    var book = ""
    var page = ""
    var goal = ""
    var turns: [Turn] = []
}

struct Turn: Codable, Identifiable {
    var id = UUID()
    var question: String
    var answer: String
}

extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

enum Panel: String, Identifiable {
    case settings, history, guide
    var id: String { rawValue }
}

@MainActor
final class Reader: ObservableObject {
    static let shared = Reader()
    @Published var draft = Reading()
    @Published var panel: Panel?
    @Published var busy = ""
    @Published var message = ""
    @Published var question = ""
    @Published var editing = false
    @Published var history: [Reading] = []
    private var operation: Task<Void, Never>?
    private let file = URL.applicationSupportDirectory.appending(path: "readings.json")

    private init() {
        if FileManager.default.fileExists(atPath: file.path) {
            do { history = try JSONDecoder().decode([Reading].self, from: Data(contentsOf: file)) }
            catch { message = "无法读取本机记录。" }
        }
    }

    func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(history).write(to: file, options: [.atomic, .completeFileProtection])
            var url = file
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
        } catch { message = "本机记录保存失败，请检查存储空间。" }
    }

    func cancel() {
        operation?.cancel()
        busy = ""
    }

    func open(_ reading: Reading = Reading(), edit: Bool = true) {
        cancel()
        panel = nil
        draft = reading
        editing = edit
        question = ""
    }

    func scan(_ data: Data) {
        cancel()
        panel = nil
        busy = "正在本机识别文字…"
        operation = Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try Capture.recognize(data) }
            }.value
            guard !Task.isCancelled else { return }
            busy = ""
            switch result {
            case .success(let page):
                open(Reading(page: page))
            case .failure(let error):
                message = (error as? Failure)?.text ?? "识别失败，请重试或粘贴文字。"
            }
        }
    }

    func ask(_ prompt: String) {
        guard busy.isEmpty, !prompt.clean.isEmpty else { return }
        guard let config = Service.load() else { panel = .settings; return }
        let reading = draft
        guard reading.page.count <= 12000, reading.book.count <= 200,
              reading.goal.count <= 500, prompt.count <= 1500 else {
            message = "请将书名、原文、目标和问题分别控制在 200、12000、500 和 1500 字内。"
            return
        }
        busy = "正在整理思路…"
        operation = Task {
            defer { if !Task.isCancelled { busy = "" } }
            do {
                let answer = try await config.reply(reading, prompt)
                try Task.checkCancellation()
                draft.turns.append(Turn(question: prompt, answer: answer))
                question = ""
                history.removeAll { $0.id == draft.id }
                history.insert(draft, at: 0)
                history = Array(history.prefix(50))
                save()
            } catch {
                if !Task.isCancelled {
                    message = (error as? Failure)?.text ?? "请求失败，请检查网络和服务设置。"
                }
            }
        }
    }
}
