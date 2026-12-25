import FreefallClient
import FreefallCore
import SwiftUI

/// Where a pasted key is: not checked yet, being checked, or the answer.
enum KeyCheckPhase: Equatable {
    case idle, checking(UUID), saveFailed
    case done(KeyCheck.Verdict)
}

/// Editing invalidates the old verdict immediately. Give each submission its
/// own identity because a user can edit a key and then paste the same text again.
struct OnboardingKeyForm {
    private(set) var draft = KeychainDraft()
    private(set) var phase: KeyCheckPhase

    init(phase: KeyCheckPhase = .idle) { self.phase = phase }

    var value: String {
        get { draft.value }
        set {
            guard newValue != draft.value else { return }
            draft.value = newValue
            phase = .idle
        }
    }

    var checking: Bool {
        if case .checking = phase { return true }
        return false
    }

    mutating func beginReplacement() {
        draft.beginReplacement()
        phase = .idle
    }

    mutating func beginCheck() -> UUID? {
        guard draft.canSave, !checking else { return nil }
        let id = UUID()
        phase = .checking(id)
        return id
    }

    /// Returns true only when this draft was written to the Keychain.
    mutating func finish(_ id: UUID, verdict: KeyCheck.Verdict, using persist: (String) -> Bool) -> Bool {
        guard phase == .checking(id) else { return false }
        guard verdict.saves else { phase = .done(verdict); return false }
        return save(verdict, using: persist)
    }

    mutating func saveUnchecked(using persist: (String) -> Bool) -> Bool {
        save(.notVerified, using: persist)
    }

    private mutating func save(_ verdict: KeyCheck.Verdict, using persist: (String) -> Bool) -> Bool {
        let saved = draft.save(using: persist)
        phase = saved ? .done(verdict) : .saveFailed
        return saved
    }
}

/// Step 1, Agent: accounts already signed in on this Mac first ("Use
/// ChatGPT"), then Configure manually (a key into the login Keychain,
/// checked before it is saved, or Ollama on this Mac), then the Demo model.
extension OnboardingView {
    static let manualProviders: [(value: String, title: String)] = [
        ("OpenAI", "OpenAI"), ("Anthropic", "Anthropic"), ("Gemini", "Gemini"),
        ("OpenRouter", "OpenRouter"), ("DeepSeek", "DeepSeek"), ("Local", "Ollama"),
    ]

    var chosen: BrainLaunch.Provider { BrainLaunch.provider(named: state.provider) }
    var hasKey: Bool { chosen.keyAccount.map { state.keyIsSaved($0) } ?? true }

    var checkingAccounts: Bool { state.agentAccounts.isEmpty || state.agentAccounts.values.contains(.checking) }
    var signedInCLIs: [AgentCLI] { AgentAccounts.signedIn(state.agentAccounts) }

    /// Open when nothing is signed in, or when a manual provider is already
    /// set up (its key saved, or Ollama). A first run on the default provider
    /// with no key and a signed-in account keeps it folded: the account comes first.
    var showManual: Bool {
        let manual = Self.manualProviders.contains { $0.value == state.provider }
        return manualOpen ?? (signedInCLIs.isEmpty && !checkingAccounts || manual && hasKey)
    }

    /// Who receives data with this provider, from the same rule as the
    /// disclosure (Live off, as it is during setup).
    func dataLine(_ provider: String) -> String {
        let model = provider == state.provider ? state.model : ModelChoice.preselectedModel(provider: provider)
        let r = Disclosure.recipients(provider: provider, model: model, liveProvider: nil,
                                      openAIKey: state.keyIsSaved("OPENAI_API_KEY"),
                                      localBaseURL: state.localBaseURL, voiceLocal: state.voiceStaysLocal)
        return r.isEmpty ? "数据完全留在本机" : "数据将发送至 \(Disclosure.list(r))"
    }

    func pick(_ name: String) {
        let before = state.provider
        state.chooseModel(name)  // restarts a running brain (Run onboarding again)
        if state.provider != before {
            keyForm = OnboardingKeyForm()
        }
    }

    /// Under the Demo model. Not "nothing leaves this Mac": with a saved key,
    /// speech to text and the safety check still go to that company.
    static let demoLine = "演示模型完全在本机运行，只展示规划步骤与目标位置，不会执行真实点击。要真正干活请选择真实模型。"

    static let firstLookHint = "无需模型、无需密钥也无需任何权限的预演：Freefall 会直接把指令解析为滚动操作并演示，不截屏、不外发任何数据。"

    /// What the first look did, in one line; nil before it ran.
    var firstLookLine: String? {
        switch state.firstLookState {
        case .idle: return nil
        case .running: return state.brainNote ?? "正在本机启动 Freefall"
        case .done:
            let time = state.firstLookMS.map { "（耗时 \($0) ms）" } ?? ""
            return "完成\(time)：无需模型即将「\(AppState.instantDemoText)」解析为滚动操作（预演模式，未实际移动）。"
        case .failed(let why): return why
        }
    }

    /// "See it work first", before any choice: the instant dry run (OnboardingFlow.firstLookAllowed).
    @ViewBuilder var firstLookSection: some View {
        if state.firstLookAvailable || state.firstLookState != .idle {
            HStack(spacing: 10) {
                Button(state.firstLookState == .idle ? "先看效果：试一下「\(AppState.instantDemoText)」"
                                                     : "再试一次「\(AppState.instantDemoText)」") {
                    state.runFirstLook()
                }
                .buttonStyle(OBTextButton(accent: true))
                .disabled(state.firstLook || !state.firstLookAvailable)
                .obControl("先看效果：尝试 \(AppState.instantDemoText)", hint: Self.firstLookHint)
                if let line = firstLookLine {
                    Text(line).font(.callout).foregroundStyle(OB.ink2).lineLimit(2)
                        .obLabel(line)
                }
            }
        }
    }

    @ViewBuilder var agentStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            firstLookSection
            signedInSection
            manualSection
            if state.provider == "Demo" {
                HStack(spacing: 10) {
                    OBStatusTag(on: true, onText: "演示模型")
                    Text(Self.demoLine).font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Button("先逛逛？使用离线演示模型") { pick("Demo") }
                    .buttonStyle(OBTextButton(accent: true))
                    .obControl("先逛逛？使用离线演示模型", hint: "无需密钥与网络的脚本演示模型，适合初次体验")
            }
        }
        // Ask each agent CLI whether it is signed in, once, when this page shows.
        .onAppear { if state.agentAccounts.isEmpty && !isStatic { state.checkAgentAccounts() } }
    }

    // MARK: Signed in on this Mac

    @ViewBuilder var signedInSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("本机已登录的智能体账号").font(.system(.headline)).foregroundStyle(OB.ink)
                    .obLabel("本机已登录的智能体账号").accessibilityAddTraits(.isHeader)
                Spacer()
                Button("重新检测") { state.checkAgentAccounts() }
                    .buttonStyle(OBTextButton(accent: true))
                    .disabled(checkingAccounts && !state.agentAccounts.isEmpty)
                    .obControl("重新检测", hint: "再次询问本机 Codex、Claude 与 Antigravity 命令行工具的登录状态")
            }
            if checkingAccounts {
                HStack(spacing: 8) {
                    if isStatic { Image(systemName: "hourglass").foregroundStyle(OB.ink2) } else { ProgressView().controlSize(.small) }
                    Text("正在检测本机已登录的命令行工具…").font(.callout).foregroundStyle(OB.ink2)
                }
                .obLabel("正在检测本机已登录的命令行工具")
            } else if signedInCLIs.isEmpty {
                Text("未检测到已登录的本地智能体账号，请在下方手动配置 API Key 或本地模型。")
                    .font(.callout).foregroundStyle(OB.ink2)
                    .obLabel("未检测到已登录的本地智能体账号，请在下方手动配置。")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(signedInCLIs.enumerated()), id: \.element) { i, cli in
                        if i > 0 { Rectangle().fill(OB.line).frame(height: 1).padding(.leading, 58) }
                        accountRow(cli)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 14).fill(OB.card))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(OB.line, lineWidth: 1))
            }
            if !checkingAccounts, [.signedOut, .apiKeyOnly].contains(state.agentAccounts[.codex]) || state.chatgptSigningIn != .idle {
                VStack(alignment: .leading, spacing: 6) {
                    Text("检测到本机已安装 Codex，但尚未登录 ChatGPT 账号。登录后即可直接使用你的 ChatGPT 订阅，无需 API Key。")
                        .font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
                    ChatGPTSignInControls(state: state)
                }
            }
            Text("Freefall 仅调用各工具自带的状态查询命令，绝不会读取或打开它们的凭证文件。")
                .font(.caption).foregroundStyle(OB.ink2)
        }
    }

    func accountIcon(_ cli: AgentCLI) -> String {
        switch cli {
        case .codex: return "bubble.left.and.text.bubble.right.fill"
        case .claude: return "asterisk"
        case .antigravity: return "triangle.fill"
        }
    }

    func accountRow(_ cli: AgentCLI) -> some View {
        let selected: Bool = {
            switch cli.route {
            case .provider(let name): return state.provider == name
            case .manual: return false
            }
        }()
        return HStack(spacing: 12) {
            Image(systemName: accountIcon(cli)).font(.system(size: 16, weight: .semibold))
                .foregroundStyle(selected ? OB.actionText : OB.ink)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 9).fill(selected ? OB.action : OB.surface))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(cli.accountName).font(.system(.body, weight: .semibold)).foregroundStyle(OB.ink)
                    Text("已在本机登录").font(.callout).foregroundStyle(OB.ink2)
                }
                Text(cli.cardLine).font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
                if case .provider(let name) = cli.route {
                    Text(dataLine(name)).font(.system(.callout, weight: .semibold)).foregroundStyle(OB.ink)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if selected {
                Label("已选择", systemImage: "checkmark.circle.fill")
                    .font(.system(.callout, weight: .semibold)).foregroundStyle(OB.accentText).labelStyle(.titleAndIcon)
                    .obLabel("\(cli.accountName)：已选择")
            } else {
                Button(cli.buttonTitle) { use(cli) }
                    .buttonStyle(OBSecondaryButton())
                    .obControl(cli.buttonTitle, hint: cli.cardLine)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    func use(_ cli: AgentCLI) {
        switch cli.route {
        case .provider(let name): pick(name)
        case .manual(let name):
            pick(name)
            withAnimation(pageAnimation) { manualOpen = true }
        }
    }

    // MARK: Configure manually

    @ViewBuilder var manualSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(pageAnimation) { manualOpen = !showManual } } label: {
                Label("手动配置 API Key 或本地模型", systemImage: showManual ? "chevron.down" : "chevron.right")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(OBTextButton())
            .obControl("手动配置", hint: "填写保存在钥匙串中的 API Key，或使用本机 Ollama 模型",
                       value: showManual ? "已展开" : "已收起")
            if showManual {
                VStack(alignment: .leading, spacing: 10) {
                    OBSegments(label: "服务商", options: Self.manualProviders,
                               selection: Binding(get: { state.provider }, set: { pick($0) }))
                    if Self.manualProviders.contains(where: { $0.value == state.provider }) {
                        if state.provider == "Local" {
                            Text(BrainLaunch.localPullHint(model: state.model))
                                .font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
                        } else {
                            keyRow
                        }
                        modelRow
                        ModelPicksNote(provider: state.provider, model: state.model)
                        Text(dataLine(state.provider)).font(.system(.callout, weight: .semibold)).foregroundStyle(OB.ink)
                    }
                    if !state.chatgptSignIn.usable, state.chatgptSignIn != .unchecked, state.chatgptSignIn != .missing {
                        Label("ChatGPT 订阅：\(state.chatgptSignIn.summary)", systemImage: "info.circle")
                            .font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(OB.card))
            }
        }
    }

    @ViewBuilder var keyRow: some View {
        if let account = chosen.keyAccount {
            HStack(spacing: 10) {
                if hasKey && !keyForm.draft.replacing {
                    OBStatusTag(on: true, onText: keyForm.phase == .done(.notVerified) ? "密钥已保存（未验证）" : "密钥已保存在钥匙串")
                    Button("替换") { keyForm.beginReplacement() }.buttonStyle(OBTextButton(accent: true))
                        .obControl("替换密钥", hint: "粘贴新的 \(chosen.name) 密钥")
                } else {
                    Group {
                        if isStatic {
                            OBFieldLook(text: "粘贴你的 \(chosen.name) API Key", placeholder: true)
                        } else {
                            SecureField("粘贴你的 \(chosen.name) API Key", text: $keyForm.value)
                                .textFieldStyle(.roundedBorder).font(.body)
                                .onSubmit(checkAndSaveKey)
                        }
                    }
                    .obControl("\(chosen.name) API Key", hint: "会先向 \(chosen.name) 免费验证有效性，再保存到登录钥匙串，不会写入文件。按回车即可提交。")
                    Button(keyForm.checking ? "验证中…" : "验证并保存", action: checkAndSaveKey)
                        .buttonStyle(OBSecondaryButton())
                        .disabled(!keyForm.draft.canSave || keyForm.checking)
                        .obControl("验证并保存密钥", hint: "向 \(chosen.name) 发起一次免费验证请求（不含截图），通过后保存到登录钥匙串")
                }
            }
            if case .done(let verdict) = keyForm.phase {
                HStack(spacing: 10) {
                    Label(verdict.message, systemImage: verdict.saves ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(verdict.saves ? OB.ok : OB.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .obLabel(verdict.message)
                    if (verdict == .unreachable || verdict == .refused) && keyForm.draft.canSave {
                        Button("跳过验证直接保存") {
                            if keyForm.saveUnchecked(using: { KeychainStore.save($0, account: account) }) {
                                state.keySaved(account: account)
                            }
                        }
                        .buttonStyle(OBTextButton(accent: true))
                            .obControl("跳过验证直接保存", hint: "不联网询问 \(chosen.name)，直接将密钥写入登录钥匙串")
                    }
                }
            }
            if keyForm.phase == .saveFailed {
                Label("无法写入钥匙串，请重试。", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(OB.ink)
            }
            Text("获取地址：\(chosen.keyHint)。将以 \(account) 存入你的登录钥匙串。")
                .font(.callout).foregroundStyle(OB.ink2)
        }
    }

    var modelRow: some View {
        HStack(spacing: 10) {
            Text("模型名称").font(.system(.callout, weight: .semibold)).foregroundStyle(OB.ink2)
            Group {
                if isStatic {
                    OBFieldLook(text: state.model, mono: true).frame(width: 220)
                } else {
                    TextField("模型名称", text: $state.model).font(.system(.body, design: .monospaced))
                        .textFieldStyle(.roundedBorder).frame(width: 220)
                        .onSubmit { state.applyBrainSettings() }  // as in Settings: a running brain picks it up
                }
            }
            .obControl("模型名称", hint: "\(chosen.name) 的模型 ID，保持默认即可。")
        }
    }

    /// Asks the provider whether the key works (one free request, no
    /// screenshot), then saves it. A refused key is not saved; with no answer
    /// the user may save it anyway.
    func checkAndSaveKey() {
        guard let account = chosen.keyAccount, let id = keyForm.beginCheck() else { return }
        let provider = chosen.name, key = keyForm.value
        Task { @MainActor in
            // Where the brain will send this key: a custom base URL (a gateway) when one is set.
            let base = KeyCheck.vendor(provider: provider).flatMap { state.brainBaseURL(vendor: $0) }
            let cleartext = ProcessInfo.processInfo.environment["FREEFALL_ALLOW_CLEARTEXT_BASE_URL"] == "1"
            let verdict = await KeyCheck.check(provider: provider, key: key, baseURL: base, allowCleartext: cleartext,
                                               send: Self.send)
            guard state.provider == provider, keyForm.value == key else { return }
            if keyForm.finish(id, verdict: verdict, using: { KeychainStore.save($0, account: account) }) {
                state.keySaved(account: account)
            }
        }
    }

    /// The key check's network: an ephemeral session (no cookies, no cache).
    static func send(_ request: URLRequest) async -> Int? {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (_, response) = try? await session.data(for: request) else { return nil }
        return (response as? HTTPURLResponse)?.statusCode
    }
}
