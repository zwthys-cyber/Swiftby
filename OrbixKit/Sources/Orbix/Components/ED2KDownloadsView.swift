import SwiftUI

struct ED2KDownloadsView: View {
    let movieID: Int?
    var tmdbID: Int? = nil
    @State private var title = ""
    @State private var matches: [RadarrMovie] = []
    @State private var selectedMovie: RadarrMovie?
    @State private var searching = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage("orbix.ed2k.endpoint") private var endpoint = ""
    @State private var token = KeychainService.loadString(forKey: "ed2k.token") ?? ""
    @State private var link = ""
    @State private var jobs: [Job] = []
    @State private var errorMessage: String?
    @State private var submitting = false

    private struct Submission: Encodable {
        let link: String
        let tmdbId: Int
    }

    private struct Job: Decodable, Identifiable {
        let id: String
        let name: String
        let status: String
        let progress: Double?
        let speedBytesPerSecond: Int64?
        let etaSeconds: Int?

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
                if movieID == nil {
                    Section("入库电影") {
                        TextField("搜索片名", text: $title)
                        Button("搜索") { Task { await search() } }
                            .disabled(searching || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        ForEach(matches) { movie in
                            Button {
                                selectedMovie = movie
                            } label: {
                                HStack {
                                    Text("\(movie.title) (\(String(movie.year)))")
                                    Spacer()
                                    if selectedMovie?.tmdbId == movie.tmdbId { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    }
                }
                Section("ED2K 下载") {
                    TextField("粘贴 ed2k:// 链接", text: $link, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("开始下载") { Task { await submit() } }
                        .disabled(submitting || (movieID == nil && selectedMovie == nil) || !link.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("ed2k://|file|"))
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
                        if job.status != "已入库" {
                            HStack {
                                Text("速度 \(job.speedDescription)")
                                Spacer()
                                Text("预计剩余 \(job.etaDescription)")
                            }
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("ED2K 下载")
            .toolbar { Button("完成") { dismiss() } }
            .task {
                while !Task.isCancelled {
                    if !endpoint.isEmpty && !token.isEmpty && !submitting { await refresh() }
                    try? await Task.sleep(for: .seconds(5))
                }
            }
        }
    }

    private func request(movieID: Int?, body: Data? = nil) async throws -> Data {
        guard let base = URLComponents(string: endpoint.trimmingCharacters(in: .whitespacesAndNewlines)),
              base.scheme == "https", base.host != nil, base.user == nil, base.password == nil,
              base.query == nil, base.fragment == nil, let url = base.url, !token.isEmpty else {
            throw URLError(.badURL)
        }
        var components = URLComponents(url: url.appendingPathComponent("jobs"), resolvingAgainstBaseURL: false)
        components?.queryItems = movieID.map { [URLQueryItem(name: "movieId", value: String($0))] }
        guard let requestURL = components?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: requestURL)
        request.httpMethod = body == nil ? "GET" : "POST"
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
            let data = try await request(movieID: movieID)
            jobs = try JSONDecoder().decode([Job].self, from: data)
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func search() async {
        searching = true
        selectedMovie = nil
        errorMessage = nil
        defer { searching = false }
        do {
            matches = try await RadarrApi.shared.lookup(title.trimmingCharacters(in: .whitespacesAndNewlines))
        } catch {
            matches = []
            errorMessage = error.localizedDescription
        }
    }

    private func resolveMovie(_ movie: RadarrMovie) async throws -> Int {
        let api = RadarrApi.shared
        if let id = try await api.existingMovieID(tmdbId: movie.tmdbId) { return id }
        async let profilesRequest = api.qualityProfiles()
        async let foldersRequest = api.rootFolders()
        let (profiles, folders) = try await (profilesRequest, foldersRequest)
        let profile = profiles.first { $0.id == UserDefaults.standard.integer(forKey: "radarr_quality_profile") } ?? profiles.first
        let folder = folders.first { $0.path == UserDefaults.standard.string(forKey: "radarr_root_folder") } ?? folders.first
        guard let profile, let folder else { throw RadarrApi.RadarrError.noDefaults }
        return try await api.ensureInLibrary(movie, qualityProfileId: profile.id, rootFolderPath: folder.path, monitored: false)
    }

    private func submit() async {
        submitting = true
        errorMessage = nil
        defer { submitting = false }
        do {
            guard let tmdbID = tmdbID ?? selectedMovie?.tmdbId else { return }
            let body = try JSONEncoder().encode(Submission(
                link: link.trimmingCharacters(in: .whitespacesAndNewlines),
                tmdbId: tmdbID
            ))
            let targetID: Int
            if let movieID {
                targetID = movieID
            } else if let selectedMovie {
                targetID = try await resolveMovie(selectedMovie)
            } else {
                return
            }
            _ = try await request(movieID: targetID, body: body)
            link = ""
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
