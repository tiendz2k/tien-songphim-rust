import SwiftUI
import AVKit

// Giao diện Sóng Phim: bố cục thư viện quen thuộc kiểu Nuvio,
// cá nhân hoá nhẹ — sóng gradient tím-xanh, tiếng Việt, lời chào Tiến.
let wave = LinearGradient(colors: [.indigo, .purple, .cyan],
                          startPoint: .topLeading, endPoint: .bottomTrailing)

struct ContentView: View {
    @StateObject var store = Store()
    var body: some View {
        TabView {
            HomeView().tabItem { Label("Trang chủ", systemImage: "house.fill") }
            SearchView().tabItem { Label("Tìm kiếm", systemImage: "magnifyingglass") }
            LibraryView().tabItem { Label("Thư viện", systemImage: "heart.fill") }
            SettingsView().tabItem { Label("Cài đặt", systemImage: "gearshape.fill") }
        }
        .environmentObject(store)
        .tint(.purple)
        .task { await store.loadCatalogs() }
    }
}

struct PosterCard: View {
    let item: Item
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AsyncImage(url: URL(string: item.poster ?? "")) { img in
                img.resizable().scaledToFill()
            } placeholder: { wave.opacity(0.35) }
            .frame(width: 120, height: 170).clipped().cornerRadius(12)
            Text(item.name).font(.subheadline).lineLimit(2).frame(width: 120, alignment: .leading)
            HStack(spacing: 6) {
                if let r = item.imdbRating, !r.isEmpty { Text("★ \(r)").foregroundStyle(.orange) }
                if let y = item.releaseInfo, !y.isEmpty { Text(y).foregroundStyle(.secondary) }
            }.font(.caption)
        }
    }
}

struct HomeView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Chào Tiến 🌊").font(.largeTitle.bold())
                        Text("Sóng Phim — thư viện của riêng cậu").foregroundStyle(.secondary)
                    }
                    if store.loading { ProgressView("Đang tải thư viện…") }
                    if !store.status.isEmpty { Text(store.status).foregroundStyle(.secondary) }
                    if !store.continueWatching.isEmpty {
                        Text("Xem tiếp").font(.title3.bold())
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(store.continueWatching) { p in
                                    VStack(alignment: .leading, spacing: 6) {
                                        AsyncImage(url: URL(string: p.poster ?? "")) { img in
                                            img.resizable().scaledToFill()
                                        } placeholder: { wave.opacity(0.35) }
                                        .frame(width: 160, height: 95).clipped().cornerRadius(12)
                                        ProgressView(value: p.fraction).tint(.purple)
                                        Text(p.name).font(.subheadline).lineLimit(1).frame(width: 160, alignment: .leading)
                                    }
                                }
                            }
                        }
                    }
                    ForEach(Array(store.catalogs.enumerated()), id: \.offset) { _, row in
                        VStack(alignment: .leading, spacing: 10) {
                            Text("\(row.catalog.displayName) · \(row.manifest.name)").font(.title3.bold())
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(alignment: .top, spacing: 14) {
                                    ForEach(row.items) { item in
                                        NavigationLink {
                                            DetailView(addon: row.addon, item: item)
                                        } label: { PosterCard(item: item) }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }.padding()
            }
            .background(wave.opacity(0.12).ignoresSafeArea())
            .navigationTitle("Sóng Phim")
            .refreshable { await store.loadCatalogs() }
        }
    }
}

struct SearchView: View {
    @EnvironmentObject var store: Store
    @State var query = ""
    @State var results: [Item] = []
    @State var searching = false
    var body: some View {
        NavigationStack {
            List {
                if searching { ProgressView("Đang tìm…") }
                ForEach(results) { item in
                    NavigationLink {
                        DetailView(addon: store.addons.first ?? "", item: item)
                    } label: {
                        HStack(spacing: 12) {
                            AsyncImage(url: URL(string: item.poster ?? "")) { img in
                                img.resizable().scaledToFill()
                            } placeholder: { wave.opacity(0.35) }
                            .frame(width: 48, height: 70).clipped().cornerRadius(8)
                            VStack(alignment: .leading) {
                                Text(item.name)
                                Text([item.releaseInfo, item.imdbRating.map { "★ \($0)" }]
                                    .compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Tìm kiếm")
            .searchable(text: $query, prompt: "Tìm phim, series…")
            .onSubmit(of: .search) {
                Task { searching = true; results = await store.search(query); searching = false }
            }
        }
    }
}

struct LibraryView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Yêu thích").font(.title3.bold())
                    if store.favorites.isEmpty {
                        Text("Chưa có phim yêu thích. Mở chi tiết phim và bấm trái tim để lưu.")
                            .foregroundStyle(.secondary)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], spacing: 16) {
                        ForEach(store.favorites) { item in
                            NavigationLink {
                                DetailView(addon: store.addons.first ?? "", item: item)
                            } label: { PosterCard(item: item) }
                            .buttonStyle(.plain)
                        }
                    }
                }.padding()
            }
            .navigationTitle("Thư viện")
        }
    }
}

struct DetailView: View {
    @EnvironmentObject var store: Store
    let addon: String
    @State var item: Item
    @State var streams: [StreamItem] = []
    @State var loadingStreams = false
    @State var selectedEpisode: Episode? = nil
    var playID: String { selectedEpisode?.id ?? item.id }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ZStack(alignment: .bottomLeading) {
                    AsyncImage(url: URL(string: item.background ?? item.poster ?? "")) { img in
                        img.resizable().scaledToFill()
                    } placeholder: { wave.opacity(0.4) }
                    .frame(height: 240).clipped()
                    LinearGradient(colors: [.clear, .black.opacity(0.75)],
                                   startPoint: .top, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name).font(.title.bold()).foregroundStyle(.white)
                        Text([item.releaseInfo, item.runtime, item.imdbRating.map { "★ \($0)" },
                              item.genres.joined(separator: ", ")]
                            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                    }.padding()
                }.cornerRadius(16)
                HStack {
                    Button {
                        store.applyLibrary(action: "toggle_favorite",
                                           extra: ["item": store.jsonObject(item)])
                    } label: {
                        Label(store.isFavorite(item.id) ? "Đã yêu thích" : "Yêu thích",
                              systemImage: store.isFavorite(item.id) ? "heart.fill" : "heart")
                    }.buttonStyle(.bordered)
                    if loadingStreams { ProgressView() }
                }
                if let d = item.description, !d.isEmpty { Text(d) }
                if !item.videos.isEmpty {
                    Text("Tập phim").font(.title3.bold())
                    ForEach(item.videos) { ep in
                        Button {
                            selectedEpisode = ep
                            Task { await loadStreams() }
                        } label: {
                            HStack {
                                Text(ep.label)
                                Spacer()
                                if selectedEpisode?.id == ep.id {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.purple)
                                }
                            }
                        }.buttonStyle(.plain).padding(.vertical, 4)
                    }
                }
                Text("Nguồn phát").font(.title3.bold())
                if streams.isEmpty && !loadingStreams {
                    Text(item.videos.isEmpty ? "Chưa có nguồn phát từ addon này."
                                             : "Chọn một tập để tải nguồn phát.")
                        .foregroundStyle(.secondary)
                }
                ForEach(streams) { stream in
                    if stream.playable, let url = stream.url {
                        NavigationLink {
                            PlayerView(addon: addon, item: item, episode: selectedEpisode,
                                       streamURL: url)
                        } label: {
                            HStack {
                                Image(systemName: "play.circle.fill").foregroundStyle(.purple)
                                Text(stream.label.isEmpty ? "Phát" : stream.label)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                            }.padding(.vertical, 4)
                        }
                    } else {
                        HStack {
                            Image(systemName: "lock.fill").foregroundStyle(.secondary)
                            Text(stream.label + "\n(Nguồn này cần torrent/YouTube, chưa phát trực tiếp được)")
                                .font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 4)
                    }
                }
            }.padding()
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            item = await store.detail(addon: addon, item: item)
            if item.videos.isEmpty { await loadStreams() }
        }
    }
    func loadStreams() async {
        loadingStreams = true
        streams = await store.streams(addon: addon, type: item.type, id: playID)
        loadingStreams = false
    }
}

struct PlayerView: View {
    @EnvironmentObject var store: Store
    let addon: String
    let item: Item
    let episode: Episode?
    let streamURL: String
    @State var player: AVPlayer? = nil
    @State var cues: [Cue] = []
    @State var currentText = ""
    @State var timeObserver: Any? = nil
    var playID: String { episode?.id ?? item.id }
    var body: some View {
        ZStack(alignment: .bottom) {
            if let player {
                VideoPlayer(player: player).ignoresSafeArea(edges: .horizontal)
            } else {
                ProgressView("Đang chuẩn bị phát…")
            }
            if !currentText.isEmpty {
                Text(currentText)
                    .font(.headline).foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.black.opacity(0.65)).cornerRadius(8)
                    .padding(.bottom, 64).padding(.horizontal)
            }
        }
        .navigationTitle(episode?.label ?? item.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await start() }
        .onDisappear {
            saveProgress()
            if let timeObserver, let player { player.removeTimeObserver(timeObserver) }
            player?.pause()
        }
    }
    func start() async {
        guard let url = URL(string: streamURL) else { return }
        let p = AVPlayer(url: url)
        player = p
        // Xem tiếp đúng chỗ
        if let prog = store.continueWatching.first(where: { $0.item_id == playID }),
           prog.position_secs > 5 {
            await p.seek(to: CMTime(seconds: prog.position_secs, preferredTimescale: 600))
        }
        p.play()
        timeObserver = p.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { t in
            let secs = t.seconds
            currentText = cues.first { secs >= $0.start && secs <= $0.end }?.text ?? ""
        }
        // Phụ đề: chọn theo ưu tiên (Việt trước), dịch nếu bật
        let subs = await store.subtitles(addon: addon, type: item.type, id: playID)
        if let sub = store.pickSubtitle(subs) {
            var loaded = await store.cues(for: sub)
            let isVietnamese = sub.lang.lowercased().hasPrefix("vi")
            if !isVietnamese {
                loaded = await store.translateCues(loaded)
            }
            cues = loaded
        }
    }
    func saveProgress() {
        guard let player, let dur = player.currentItem?.duration.seconds,
              dur.isFinite, dur > 0 else { return }
        let pos = player.currentTime().seconds
        let progress: [String: Any] = [
            "item_id": playID, "kind": item.type,
            "name": episode.map { "\(item.name) — \($0.label)" } ?? item.name,
            "poster": item.poster ?? "",
            "position_secs": pos, "duration_secs": dur,
            "updated_at": Int64(Date().timeIntervalSince1970)]
        store.applyLibrary(action: "save_progress", extra: ["progress": progress])
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State var newAddon = ""
    @State var apiKey = ""
    var settings: [String: Any] { store.settings }
    var translateEnabled: Bool { settings["translate_enabled"] as? Bool ?? false }
    var provider: String { settings["translate_provider"] as? String ?? "gemini" }
    var body: some View {
        NavigationStack {
            Form {
                Section("Addon của cậu") {
                    ForEach(store.addons, id: \.self) { addon in
                        HStack {
                            Text(addon).font(.caption).lineLimit(1)
                            Spacer()
                            Button(role: .destructive) {
                                store.applyLibrary(action: "remove_addon", extra: ["url": addon])
                                Task { await store.loadCatalogs() }
                            } label: { Image(systemName: "trash") }
                        }
                    }
                    TextField("https://…/manifest.json", text: $newAddon)
                        .autocapitalization(.none).keyboardType(.URL).autocorrectionDisabled()
                    Button("Thêm addon và tải thư viện") {
                        store.applyLibrary(action: "add_addon", extra: ["url": newAddon])
                        newAddon = ""
                        Task { await store.loadCatalogs() }
                    }
                    Text("App không kèm nguồn nào; cậu tự thêm manifest của mình, chỉ HTTPS.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Phát phim") {
                    Picker("Chất lượng ưu tiên", selection: qualityBinding) {
                        Text("720p").tag(720); Text("1080p").tag(1080)
                        Text("1440p").tag(1440); Text("4K").tag(2160)
                    }
                    Toggle("Tự phát tập tiếp theo", isOn: autoplayBinding)
                }
                Section("Dịch phụ đề sang tiếng Việt") {
                    Toggle("Bật dịch phụ đề bằng API", isOn: translateBinding)
                    Picker("Nhà cung cấp", selection: providerBinding) {
                        Text("Gemini").tag("gemini")
                        Text("Muse").tag("Muse")
                    }
                    SecureField(provider == "Muse" ? "API key Muse của cậu" : "API key Gemini của cậu",
                                text: $apiKey)
                        .autocapitalization(.none).autocorrectionDisabled()
                    Button("Lưu API key vào máy") {
                        Keychain.set(apiKey.trimmingCharacters(in: .whitespaces),
                                     for: "apiKey-\(provider)")
                        apiKey = ""
                    }
                    Text("Key chỉ lưu trong Keychain trên máy cậu, không gửi đi đâu ngoài API cậu chọn, không nằm trong app. Dịch chạy từng đoạn phụ đề và có bộ nhớ đệm để đỡ tốn lượt gọi.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Giới thiệu") {
                    Text("Sóng Phim — lõi Rust, giao diện tiếng Việt. Cơ chế theo Nuvio (GPL-3.0), xem NOTICE trong mã nguồn.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Cài đặt")
        }
    }
    func updateSettings(_ mutate: (inout [String: Any]) -> Void) {
        var s = store.settings
        mutate(&s)
        store.applyLibrary(action: "set_settings", extra: ["settings": s])
    }
    var qualityBinding: Binding<Int> {
        Binding(get: { settings["preferred_quality"] as? Int ?? 1080 },
                set: { v in updateSettings { $0["preferred_quality"] = v } })
    }
    var autoplayBinding: Binding<Bool> {
        Binding(get: { settings["autoplay_next"] as? Bool ?? true },
                set: { v in updateSettings { $0["autoplay_next"] = v } })
    }
    var translateBinding: Binding<Bool> {
        Binding(get: { translateEnabled },
                set: { v in updateSettings { $0["translate_enabled"] = v } })
    }
    var providerBinding: Binding<String> {
        Binding(get: { provider },
                set: { v in updateSettings { $0["translate_provider"] = v } })
    }
}
