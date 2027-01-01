import SwiftUI

struct ED2KDownloadsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("orbix.ed2k.endpoint") private var endpoint = ""
    @State private var token = KeychainService.loadString(forKey: "ed2k.token") ?? ""
    @State private var link = ""
    @State private var jobs: [Job] = []
    @State private var errorMessage: String?
    @State private var submitting = false
    @State private var pendingDeletion: Job?
    @State private var confirmingDeletion = false

    private struct Submission: Encodable {
        let link: String
    }

    private struct Job: Decodable, Identifiable {
        let id: String
        let name: String
        let status: String
        let progress: Double?
        let speedBytesPerSecond: Int64?
        let etaSeconds: Int?
        let canDelete: Bool?

        var speedDescription: String {
            guard let speedBytesPerSecond else { return "—" }
            return ByteCountFormatter.string(fromByteCount: speedBytesPerSecond, countStyle: .binary) + "/s"
        }

        var etaDescription: String {
            guard let etaSeconds, etaSeconds > 0 else { return "—" }
            let formatter = DateComponentsFormatter()
            formatter.allowedUnits = [.day, .hour, .minute, .second]
            formatter.unitsStyle = .abbreviated
            formatter.maximumUnitCount = 2
            return formatter.string(from: TimeInterval(etaSeconds)) ?? "—"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("下载服务") {
                    TextField("HTTPS 服务地址", text: $endpoint)
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("访问令牌", text: $token)
                }
                Section("ED2K 下载") {
                    TextField("粘贴 ed2k:// 链接", text: $link, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("开始下载") { Task { await submit() } }
                        .disabled(submitting || !link.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("ed2k://|file|"))
                    Button("刷新状态") { Task { await refresh() } }
                }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
                ForEach(jobs) { job in
                    VStack(alignment: .leading) {
                        Text(job.name)
                        Text(job.status).font(.caption).foregroundStyle(.secondary)
                        if let progress = job.progress {
                            ProgressView(value: progress, total: 100)
                        }
                        if job.progress != 100 {
                            HStack {
                                Text("速度 \(job.speedDescription)")
                                Spacer()
                                Text("预计剩余 \(job.etaDescription)")
                            }
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        }
                        if job.canDelete == true {
                            Button("删除服务器视频", role: .destructive) {
                                pendingDeletion = job
                                confirmingDeletion = true
                            }
                        }
                    }
                }
            }
            .navigationTitle("ED2K 下载")
            .toolbar { Button("完成") { dismiss() } }
            .alert("删除服务器视频？", isPresented: $confirmingDeletion, presenting: pendingDeletion) { job in
                Button("取消", role: .cancel) {}
                Button("删除", role: .destructive) { Task { await delete(job) } }
            } message: { job in
                Text(job.name)
            }
            .task {
                while !Task.isCancelled {
                    if !endpoint.isEmpty && !token.isEmpty && !submitting { await refresh() }
                    try? await Task.sleep(for: .seconds(5))
                }
            }
        }
    }

    private func request(body: Data? = nil, deleting jobID: String? = nil) async throws -> Data {
        guard let base = URLComponents(string: endpoint.trimmingCharacters(in: .whitespacesAndNewlines)),
              base.scheme == "https", base.host != nil, base.user == nil, base.password == nil,
              base.query == nil, base.fragment == nil, let url = base.url, !token.isEmpty else {
            throw URLError(.badURL)
        }
        var components = URLComponents(url: url.appendingPathComponent("jobs"), resolvingAgainstBaseURL: false)
        components?.queryItems = jobID.map { [URLQueryItem(name: "id", value: $0)] }
        guard let requestURL = components?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: requestURL)
        request.httpMethod = jobID != nil ? "DELETE" : (body == nil ? "GET" : "POST")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(response.statusCode) else {
            throw NSError(domain: "Swiftby ED2K", code: response.statusCode, userInfo: [
                NSLocalizedDescriptionKey: String(data: data, encoding: .utf8) ?? "下载服务请求失败"
            ])
        }
        if KeychainService.loadString(forKey: "ed2k.token") != token {
            KeychainService.saveString(token, forKey: "ed2k.token")
        }
        return data
    }

    private func refresh() async {
        do {
            let data = try await request()
            jobs = try JSONDecoder().decode([Job].self, from: data)
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ job: Job) async {
        errorMessage = nil
        do {
            _ = try await request(deleting: job.id)
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func submit() async {
        submitting = true
        errorMessage = nil
        defer { submitting = false }
        do {
            let body = try JSONEncoder().encode(Submission(
                link: link.trimmingCharacters(in: .whitespacesAndNewlines)
            ))
            _ = try await request(body: body)
            link = ""
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
