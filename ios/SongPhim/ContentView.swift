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
                                  NavigationLink {
                                    DetailView(addon: store.addons.first ?? "",
                                               item: Item(id: p.baseID, type: p.kind.isEmpty ? "movie" : p.kind,
                                                          name: p.name, poster: p.poster))
                                  } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        AsyncImage(url: URL(string: p.poster ?? "")) { img in
                                            img.resizable().scaledToFill()
                                        } placeholder: { wave.opacity(0.35) }
                                        .frame(width: 160, height: 95).clipped().cornerRadius(12)
                                        ProgressView(value: p.fraction).tint(.purple)
                                        Text(p.name).font(.subheadline).lineLimit(1).frame(width: 160, alignment: .leading)
                                    }
                                  }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    ForEach(Array(store.catalogs.enumerated()), id: \.offset) { _, row in
                        CatalogRowView(addon: row.addon, manifestName: row.manifest.name,
                                       catalog: row.catalog, initialItems: row.items)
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
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130, maximum: 180))], spacing: 16) {
                        ForEach(store.favorites) { item in
                            NavigationLink {
                                DetailView(addon: store.addons.first ?? "", item: item)
                            } label: { PosterCard(item: item) }
                            .buttonStyle(.plain)
                        }
                    }
                    if !store.watched.isEmpty {
                        Text("Đã xem").font(.title3.bold())
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130, maximum: 180))], spacing: 16) {
                            ForEach(store.watched) { item in
                                NavigationLink {
                                    DetailView(addon: store.addons.first ?? "", item: item)
                                } label: { PosterCard(item: item) }
                                .buttonStyle(.plain)
                            }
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
                    Button {
                        store.applyLibrary(action: "toggle_watched",
                                           extra: ["item": store.jsonObject(item)])
                    } label: {
                        Label(store.isWatched(item.id) ? "Đã xem" : "Đánh dấu đã xem",
                              systemImage: store.isWatched(item.id) ? "checkmark.circle.fill" : "checkmark.circle")
                    }.buttonStyle(.bordered)
                    if let trailer = store.trailerURL(item), let url = URL(string: trailer) {
                        Link(destination: url) {
                            Label("Trailer", systemImage: "play.rectangle")
                        }.buttonStyle(.bordered)
                    }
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

// Model phát phim: MPV là trình phát chính (MKV/HEVC/DTS/ASS),
// AVPlayer dự phòng khi MPV báo lỗi. Phụ đề tiếng Việt giao MPV/libass
// render; phụ đề cần dịch API thì hiện overlay như trước.
@MainActor
final class PlayerModel: ObservableObject {
    @Published var useFallback = false
    @Published var avPlayer: AVPlayer? = nil
    @Published var currentText = ""
    @Published var errorText = ""
    @Published var paused = false
    @Published var position: Double = 0
    @Published var duration: Double = 0
    let mpv = MPVViewController()
    var cues: [Cue] = []
    var observer: Any? = nil
    var endObserver: NSObjectProtocol? = nil
    var lastSave: Double = 0
    var store: Store? = nil
    var addon = ""; var item: Item? = nil; var episode: Episode? = nil
    var streamURL = ""
    var playID: String { episode?.id ?? item?.id ?? "" }

    func start(store: Store, addon: String, item: Item, episode: Episode?, streamURL: String) async {
        self.store = store; self.addon = addon; self.item = item; self.episode = episode
        mpv.onTime = { [weak self] pos, dur in
            guard let self, !self.useFallback else { return }
            self.position = pos; if dur > 0 { self.duration = dur }
            self.currentText = self.cues.first { pos >= $0.start && pos <= $0.end }?.text ?? ""
            if pos - self.lastSave > 10 { self.lastSave = pos; self.saveProgress() }
        }
        mpv.onPause = { [weak self] p in self?.paused = p }
        mpv.onEnded = { [weak self] in Task { @MainActor in await self?.playNextIfEnabled() } }
        mpv.onError = { [weak self] in
            guard let self, !self.useFallback else { return }
            Task { @MainActor in await self.fallbackToAVPlayer() }
        }
        mpv.applyOptions(store.playerOptions())
        await play(urlString: streamURL)
        await loadSubtitles()
    }
    func resumePosition() -> Double {
        store?.continueWatching.first(where: { $0.item_id == playID })?.position_secs ?? 0
    }
    func play(urlString: String) async {
        streamURL = urlString; errorText = ""
        if useFallback { await playAV(urlString: urlString); return }
        mpv.load(urlString: urlString, start: resumePosition())
    }
    func fallbackToAVPlayer() async {
        useFallback = true
        errorText = "MPV không phát được nguồn này, đang thử trình phát iOS…"
        await playAV(urlString: streamURL)
    }
    func playAV(urlString: String) async {
        guard let url = URL(string: urlString) else { errorText = "Địa chỉ nguồn phát không hợp lệ."; return }
        let p = AVPlayer(url: url)
        avPlayer = p
        let resume = resumePosition()
        if resume > 5 { await p.seek(to: CMTime(seconds: resume, preferredTimescale: 600)) }
        p.play(); paused = false
        if let observer { p.removeTimeObserver(observer) }
        observer = p.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] t in
            guard let self else { return }
            let secs = t.seconds
            Task { @MainActor in
                self.position = secs
                if let d = self.avPlayer?.currentItem?.duration.seconds, d.isFinite, d > 0 { self.duration = d }
                self.currentText = self.cues.first { secs >= $0.start && secs <= $0.end }?.text ?? ""
                if secs - self.lastSave > 10 { self.lastSave = secs; self.saveProgress() }
                if let item = self.avPlayer?.currentItem, item.status == .failed {
                    self.errorText = "Nguồn này phát không được (định dạng hoặc liên kết hỏng). Quay lại chọn nguồn khác nhé."
                }
            }
        }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: p.currentItem, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.playNextIfEnabled() }
        }
    }
    func loadSubtitles() async {
        guard let store, let item else { return }
        let subs = await store.subtitles(addon: addon, type: item.type, id: playID)
        guard let sub = store.pickSubtitle(subs) else { return }
        let lang = sub.lang.lowercased()
        if lang.hasPrefix("vi") || lang.hasPrefix("vie") {
            // Tiếng Việt: MPV/libass render trực tiếp (đẹp cả ASS);
            // dự phòng AVPlayer thì dùng overlay cues.
            if useFallback { cues = await store.cues(for: sub) }
            else { cues = []; mpv.addSubtitle(urlString: sub.url) }
        } else {
            var loaded = await store.cues(for: sub)
            loaded = await store.translateCues(loaded)
            cues = loaded
        }
    }
    func tracks() -> [TrackItem] {
        guard let store else { return [] }
        _ = store
        return Core.callDecoded("parse_tracks", ["json": mpv.trackListJSON()], as: [TrackItem].self) ?? []
    }
    func applyPlayerSettings() {
        guard let store else { return }
        mpv.applyOptions(store.playerOptions())
    }
    func togglePause() {
        if useFallback {
            if paused { avPlayer?.play() } else { avPlayer?.pause() }
            paused.toggle()
        } else { mpv.togglePause() }
    }
    func seek(to seconds: Double) {
        position = seconds
        if useFallback {
            avPlayer?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
        } else { mpv.seek(to: seconds) }
    }
    func playNextIfEnabled() async {
        saveProgress()
        guard let store, let item,
              store.settings["autoplay_next"] as? Bool == true,
              let ep = episode,
              let idx = item.videos.firstIndex(where: { $0.id == ep.id }),
              idx + 1 < item.videos.count else { return }
        episode = item.videos[idx + 1]
        cues = []; currentText = ""; position = 0; duration = 0
        let streams = await store.streams(addon: addon, type: item.type, id: playID)
        guard let next = streams.first(where: { $0.playable }), let url = next.url else {
            errorText = "Tập tiếp theo chưa có nguồn phát trực tiếp."
            return
        }
        await play(urlString: url)
        await loadSubtitles()
    }
    func saveProgress() {
        guard let store, let item, duration > 0, position > 0 else { return }
        let progress: [String: Any] = [
            "item_id": playID, "kind": item.type,
            "name": episode.map { "\(item.name) — \($0.label)" } ?? item.name,
            "poster": item.poster ?? "",
            "position_secs": position, "duration_secs": duration,
            "updated_at": Int64(Date().timeIntervalSince1970)]
        store.applyLibrary(action: "save_progress", extra: ["progress": progress])
    }
    func stop() {
        saveProgress()
        if let observer, let avPlayer { avPlayer.removeTimeObserver(observer) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        avPlayer?.pause()
        mpv.shutdown()
    }
}

struct PlayerView: View {
    @EnvironmentObject var store: Store
    let addon: String
    let item: Item
    let episode: Episode?
    let streamURL: String
    @StateObject var model = PlayerModel()
    @State var panel: String? = nil
    @State var scrubbing = false
    @State var scrubValue: Double = 0
    func timeText(_ s: Double) -> String {
        guard s.isFinite, s >= 0 else { return "0:00" }
        let t = Int(s); return String(format: "%d:%02d", t / 60, t % 60)
    }
    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()
            if model.useFallback, let player = model.avPlayer {
                VideoPlayer(player: player).ignoresSafeArea(edges: .horizontal)
            } else {
                MPVPlayerView(controller: model.mpv).ignoresSafeArea(edges: .horizontal)
            }
            if !model.errorText.isEmpty {
                Text(model.errorText)
                    .font(.subheadline).foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(12).background(.red.opacity(0.8)).cornerRadius(10)
                    .padding(.bottom, 150).padding(.horizontal)
            }
            if !model.currentText.isEmpty {
                Text(model.currentText)
                    .font(.headline).foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.black.opacity(0.65)).cornerRadius(8)
                    .padding(.bottom, 96).padding(.horizontal)
            }
            if let panel {
                PlayerPanel(kind: panel, model: model)
                    .padding(.bottom, 110).padding(.horizontal)
            }
            VStack(spacing: 6) {
                HStack(spacing: 16) {
                    Button { model.seek(to: max(0, model.position - 10)) } label: {
                        Image(systemName: "gobackward.10").font(.title2)
                    }
                    Button { model.togglePause() } label: {
                        Image(systemName: model.paused ? "play.fill" : "pause.fill").font(.title)
                    }
                    Button { model.seek(to: model.position + 10) } label: {
                        Image(systemName: "goforward.10").font(.title2)
                    }
                    Text("\(timeText(scrubbing ? scrubValue : model.position)) / \(timeText(model.duration))")
                        .font(.caption.monospacedDigit())
                    Spacer()
                    Button { panel = panel == "video" ? nil : "video" } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    Button { panel = panel == "sub" ? nil : "sub" } label: {
                        Image(systemName: "captions.bubble")
                    }
                    Button { panel = panel == "audio" ? nil : "audio" } label: {
                        Image(systemName: "speaker.wave.2")
                    }
                    Text(model.useFallback ? "iOS" : "MPV").font(.caption.bold())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.purple.opacity(0.7)).cornerRadius(6)
                }.foregroundStyle(.white)
                Slider(value: Binding(
                    get: { scrubbing ? scrubValue : model.position },
                    set: { scrubValue = $0 }),
                    in: 0...max(model.duration, 1),
                    onEditingChanged: { editing in
                        scrubbing = editing
                        if !editing { model.seek(to: scrubValue) }
                    }).tint(.purple)
            }
            .padding(.horizontal).padding(.vertical, 10)
            .background(.black.opacity(0.55))
        }
        .navigationTitle(model.episode?.label ?? episode?.label ?? item.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.start(store: store, addon: addon, item: item,
                                  episode: episode, streamURL: streamURL) }
        .onDisappear { model.stop() }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State var newAddon = ""
    @State var apiKey = ""
    @State var addonError = ""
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
                        let before = store.addons.count
                        store.applyLibrary(action: "add_addon", extra: ["url": newAddon])
                        if store.addons.count == before && !newAddon.trimmingCharacters(in: .whitespaces).isEmpty {
                            addonError = "Không thêm được: địa chỉ phải là HTTPS dạng https://…/manifest.json"
                        } else { addonError = "" }
                        newAddon = ""
                        Task { await store.loadCatalogs() }
                    }
                    if !addonError.isEmpty {
                        Text(addonError).font(.footnote).foregroundStyle(.red)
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
                    TextField("Model (để trống dùng mặc định)", text: modelBinding)
                        .autocapitalization(.none).autocorrectionDisabled()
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
    var modelBinding: Binding<String> {
        Binding(get: { settings["translate_model"] as? String ?? "" },
                set: { v in updateSettings { $0["translate_model"] = v } })
    }
    var providerBinding: Binding<String> {
        Binding(get: { provider },
                set: { v in updateSettings { $0["translate_provider"] = v } })
    }
}


struct CatalogRowView: View {
    @EnvironmentObject var store: Store
    let addon: String
    let manifestName: String
    let catalog: CatalogDef
    let initialItems: [Item]
    @State var items: [Item] = []
    @State var genre = ""
    @State var loadingMore = false
    @State var exhausted = false
    var genres: [String] {
        let fromExtra = catalog.extra.first(where: { $0.name == "genre" })?.options ?? []
        if !fromExtra.isEmpty { return fromExtra }
        return Array(Set(items.flatMap { $0.genres })).sorted()
    }
    var shown: [Item] { store.filterGenre(items, genre: genre) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(catalog.displayName) · \(manifestName)").font(.title3.bold())
                Spacer()
                if loadingMore { ProgressView() }
                else if !exhausted {
                    Button("Xem thêm") {
                        Task {
                            loadingMore = true
                            let more = await store.catalogPage(addon: addon, catalog: catalog,
                                                               skip: items.count, genre: genre)
                            let known = Set(items.map { $0.id })
                            let fresh = more.filter { !known.contains($0.id) }
                            items.append(contentsOf: fresh)
                            if fresh.isEmpty { exhausted = true }
                            loadingMore = false
                        }
                    }.font(.subheadline)
                }
            }
            if !genres.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach([""] + genres, id: \.self) { g in
                            Button(g.isEmpty ? "Tất cả" : g) { genre = g }
                                .font(.caption.bold())
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(genre == g ? Color.purple : Color.secondary.opacity(0.2))
                                .foregroundStyle(genre == g ? .white : .primary)
                                .cornerRadius(12)
                        }
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(shown) { item in
                        NavigationLink {
                            DetailView(addon: addon, item: item)
                        } label: { PosterCard(item: item) }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .onAppear { if items.isEmpty { items = initialItems } }
    }
}

// Bảng Video/Phụ đề/Âm thanh kiểu Nuvio; giá trị lưu qua lõi Rust settings.
struct PlayerPanel: View {
    @EnvironmentObject var store: Store
    let kind: String
    let model: PlayerModel
    @State var tracks: [TrackItem] = []
    var settings: [String: Any] { store.settings }
    func set(_ key: String, _ value: Any) {
        store.updateSettings { $0[key] = value }
        model.applyPlayerSettings()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(kind == "video" ? "Video" : kind == "sub" ? "Phụ đề" : "Âm thanh")
                    .font(.headline)
                Spacer()
                Button("Đặt lại") {
                    store.updateSettings {
                        $0["video_mode"] = "native_edr"; $0["tone_mapping"] = "auto"
                        $0["hdr_auto"] = true; $0["subtitle_delay"] = 0.0
                        $0["subtitle_scale"] = 1.0; $0["playback_speed"] = 1.0
                    }
                    model.applyPlayerSettings()
                }.font(.caption)
            }
            if kind == "video" {
                ForEach([("native_edr", "Native EDR", "Tối ưu cho iPhone và iPad có hỗ trợ HDR"),
                         ("sdr", "SDR Tone Mapped", "Cân bằng vùng sáng và tối trên màn hình SDR"),
                         ("compat", "Chế độ tương thích", "Giống với MPV trên iOS phiên bản cũ"),
                         ("custom", "Tùy chỉnh", "Sử dụng các thiết lập nâng cao bên dưới")], id: \.0) { mode, title, sub in
                    Button { set("video_mode", mode) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(title).foregroundStyle(.white)
                                Text(sub).font(.caption).foregroundStyle(.white.opacity(0.6))
                            }
                            Spacer()
                            if (settings["video_mode"] as? String ?? "native_edr") == mode {
                                Image(systemName: "checkmark").foregroundStyle(.white)
                            }
                        }
                    }
                }
                Toggle("Tự động nhận diện HDR", isOn: Binding(
                    get: { settings["hdr_auto"] as? Bool ?? true },
                    set: { set("hdr_auto", $0) })).foregroundStyle(.white)
                Text("Tone Mapping").font(.subheadline.bold()).foregroundStyle(.white)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["auto", "bt.2390", "mobius", "reinhard", "hable", "gamma", "clip"], id: \.self) { t in
                            Button(t == "auto" ? "Auto" : t.capitalized) { set("tone_mapping", t) }
                                .font(.caption.bold())
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background((settings["tone_mapping"] as? String ?? "auto") == t
                                            ? Color.purple : Color.white.opacity(0.15))
                                .foregroundStyle(.white).cornerRadius(12)
                        }
                    }
                }
                HStack {
                    Text("Tốc độ").foregroundStyle(.white)
                    ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { v in
                        Button("\(v, specifier: "%.2g")x") { set("playback_speed", v) }
                            .font(.caption.bold()).foregroundStyle(.white)
                    }
                }
            } else {
                let wanted = kind == "sub" ? "sub" : "audio"
                let list = tracks.filter { $0.type == wanted }
                if list.isEmpty {
                    Text(model.useFallback ? "Trình phát iOS dự phòng không liệt kê track."
                                           : "Chưa có track nào (phim chưa tải xong hoặc không có).")
                        .font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                ForEach(list) { track in
                    Button { model.mpv.selectTrack(kind: wanted, id: track.id); tracks = model.tracks() } label: {
                        HStack {
                            Text(track.label).foregroundStyle(.white)
                            Spacer()
                            if track.selected { Image(systemName: "checkmark").foregroundStyle(.white) }
                        }
                    }
                }
                if kind == "sub" {
                    Button { model.mpv.selectTrack(kind: "sub", id: nil); tracks = model.tracks() } label: {
                        Text("Tắt phụ đề").foregroundStyle(.white)
                    }
                    HStack {
                        Text("Độ trễ \(settings["subtitle_delay"] as? Double ?? 0, specifier: "%.1f")s")
                            .foregroundStyle(.white)
                        Button("-0.5") { set("subtitle_delay", (settings["subtitle_delay"] as? Double ?? 0) - 0.5) }
                        Button("+0.5") { set("subtitle_delay", (settings["subtitle_delay"] as? Double ?? 0) + 0.5) }
                    }.font(.caption.bold())
                    HStack {
                        Text("Cỡ chữ").foregroundStyle(.white)
                        ForEach([0.75, 1.0, 1.25, 1.5], id: \.self) { v in
                            Button("\(Int(v * 100))%") { set("subtitle_scale", v) }
                                .font(.caption.bold()).foregroundStyle(.white)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(.black.opacity(0.85)).cornerRadius(16)
        .onAppear { tracks = model.tracks() }
    }
}
