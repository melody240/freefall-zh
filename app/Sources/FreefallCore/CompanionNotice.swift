import Foundation

/// What the companion says when something goes wrong, in two sizes: a plain
/// line that fits the 40-character overlay label, and the full reason for the
/// answer card. Pure, so every message is testable without a window.
public struct CompanionNotice: Equatable, Sendable {
    /// The overlay label's limit, in characters.
    public static let limit = 40

    /// At most `limit` characters, plain words, never cut mid-word.
    public let short: String
    /// Everything we know, for the answer card.
    public let full: String

    public init(short: String, full: String) {
        self.short = Self.fit(short)
        self.full = full
    }

    /// `text` on one line within `limit` characters: whole words, then "…".
    public static func fit(_ text: String, limit: Int = limit) -> String {
        let one = text.split(whereSeparator: \.isNewline).joined(separator: " ")
            .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        guard one.count > limit else { return one }
        var out = ""
        for word in one.split(separator: " ") {
            let next = out.isEmpty ? String(word) : out + " " + word
            if next.count > limit - 1 { break }
            out = next
        }
        if out.isEmpty { out = String(one.prefix(limit - 1)) }  // one long word
        while let last = out.last, ",;:-".contains(last) { out.removeLast() }
        return out + "…"
    }

    // MARK: - Errors from the brain (`error` events)

    /// A plain line for an `error` event. Short messages pass as they are;
    /// long ones get a plain summary by code, and the card keeps the message.
    public static func error(code: String, message: String) -> CompanionNotice {
        let msg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if msg.count <= limit, !msg.isEmpty { return CompanionNotice(short: msg, full: withNextStep(msg, code: code)) }
        let lower = msg.lowercased()
        let short: String
        switch code {
        case "timeout":
            short = "耗时过长，已自动停止"
        case "stuck":
            // The brain's stuck_reason for the same text typed again (public #1313).
            short = lower.contains("same text was typed") ? "检测到重复输入相同内容，已停止" : "卡在同一操作步骤，已停止"
        case "max_turns":
            short = "已达最大步数上限，尚未完成"
        case "unverified":
            short = "操作已执行，但未能确认结果"
        case "instant":
            short = "该快捷指令未能执行"
        case "insert":
            short = "未能填入输入框"
        case "agent_acting":
            short = "另一个智能体正在操作"
        case "acting_lock":
            short = "无法创建操作互斥锁"
        case "audio", "audio_busy", "audio_empty":
            short = "没能听清刚才的语音"
        case "capture_start":
            short = "屏幕录制已停止"
        default:
            short = modelProblem(lower)?.short ?? "操作未能成功执行"
        }
        return CompanionNotice(short: short, full: withNextStep(msg.isEmpty ? short : msg, code: code))
    }

    /// The next step for each model failure, in the words the brain uses
    /// (providers/base.py `next_step`).
    static let keyStep = "请在「设置 > 模型与密钥」中重新填写 API Key。"
    static let quotaStep = "请稍候一分钟再试，或切换其他模型。"
    static let slowStep = "请重试，或换用响应更快的模型。"
    static let networkStep = "请检查网络连接或代理设置后重试。"

    static func modelProblem(_ lower: String) -> (short: String, step: String)? {
        if lower.contains("401") || lower.contains("403") || lower.contains("api key") || lower.contains("unauthorized") {
            return ("模型拒绝了当前 API Key", keyStep)
        } else if lower.contains("429") || lower.contains("quota") || lower.contains("rate limit") {
            return ("模型繁忙或额度已用尽", quotaStep)
        } else if lower.contains("timed out") || lower.contains("took longer") || lower.contains("timeout") {
            return ("模型响应超时", slowStep)
        } else if lower.contains("connect") || lower.contains("network") || lower.contains("offline") {
            return ("无法连接到模型服务", networkStep)
        }
        return nil
    }

    /// The card says what to do next for a model failure, unless the brain
    /// already did (it leads its message with the step).
    static func withNextStep(_ full: String, code: String) -> String {
        let named = ["timeout", "stuck", "max_turns", "unverified", "instant", "insert", "agent_acting", "acting_lock",
                     "audio", "audio_busy", "audio_empty", "capture_start"]
        guard !named.contains(code), let step = modelProblem(full.lowercased())?.step else { return full }
        let known = [keyStep, quotaStep, slowStep, networkStep, "Re-enter the key", "Wait a minute",
                     "Try again in a minute", "Check your connection"]
        if known.contains(where: { full.contains($0) }) { return full }
        return full + (full.hasSuffix(".") ? " " : ". ") + step
    }

    // MARK: - The connection to the brain

    /// Lost the connection; Freefall is trying again by itself.
    public static func reconnecting(reason: String, attempt: Int, of total: Int) -> CompanionNotice {
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return CompanionNotice(
            short: "引擎连接中断，正在重连",
            full: "Freefall 与后台引擎的连接已断开" + (why.isEmpty ? "" : "（\(why)）")
                + "，正在自动重连（第 \(attempt)/\(total) 次）。恢复前不会执行任何操作。")
    }

    /// Back after a lost connection.
    public static let reconnected = CompanionNotice(
        short: "已恢复连接",
        full: "Freefall 已重新连上后台引擎。断线时正在运行的任务已被安全中止，如需继续请重新下达指令。")

    /// Every try failed: the user decides what next.
    public static func gaveUp(reason: String, tries: Int) -> CompanionNotice {
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return CompanionNotice(
            short: "无法连接后台引擎",
            full: "连续尝试 \(tries) 次仍无法连接后台引擎" + (why.isEmpty ? "" : "（\(why)）")
                + "。请检查「设置 > 模型与密钥」中的引擎配置，或再次发指令重试。")
    }

    // MARK: - Live

    public static func liveRefused(model: LocalSpeechModel?, whisperServer: Bool) -> CompanionNotice {
        let why = "（Live 实时模式需要将语音流式发送给实时模型。）"
        if let model {
            return CompanionNotice(
                short: "已启用本地 \(model.name)，Live 已关闭",
                full: (whisperServer
                    ? "若要开启 Live 实时模式，请在「设置 > 语音」中将语音识别切回「云端服务」，并关闭「语音仅留在本机」。"
                    : "若要开启 Live 实时模式，请在「设置 > 语音 > 语音识别引擎」中从 \(model.name) 切换回「云端服务」。") + why)
        }
        if whisperServer {
            return CompanionNotice(
                short: "已开启语音留在本机，Live 已关闭",
                full: "若要开启 Live 实时模式，请先在「设置 > 语音」中关闭「语音仅留在本机」。" + why)
        }
        return CompanionNotice(
            short: "后台引擎设为本地语音，Live 已关闭",
            full: "若要开启 Live 实时模式，请使用云端 --stt 启动引擎，或修改 ~/.config/freefall/config.toml 中的 stt 配置；若刚在设置中修改过，请稍候片刻再试。")
    }
}

/// When to try the brain again after the connection drops: a few quick tries
/// that back off, then stop and say so. Pure, so the schedule is testable.
public struct ReconnectPolicy: Equatable, Sendable {
    public let delays: [Double]

    public init(delays: [Double] = [0.5, 1, 2, 4, 8]) { self.delays = delays }

    public var tries: Int { delays.count }

    /// Seconds before try `attempt` (1-based), or nil when every try is used.
    public func delay(before attempt: Int) -> Double? {
        attempt >= 1 && attempt <= delays.count ? delays[attempt - 1] : nil
    }
}
