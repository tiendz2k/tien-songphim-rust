
import SwiftUI
import AVKit

struct Item: Identifiable, Codable { let id: String; let type: String; let name: String
  var poster: String?; var imdbRating: String?
  enum CodingKeys: String, CodingKey { case id, type, name, poster; case imdbRating = "imdb_rating" } }

struct ContentView: View {
  @AppStorage("manifestURL") var manifestURL = ""
  @AppStorage("resume") var resumeJSON = "{}"
  @State var items: [Item] = []
  @State var query = ""
  @State var status = "Thêm URL manifest addon của cậu trong Cài đặt để bắt đầu."
  var body: some View {
    NavigationStack {
      ZStack {
        LinearGradient(colors: [.indigo, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing)
          .opacity(0.25).ignoresSafeArea()
        VStack(alignment: .leading) {
          Text("Chào Tiến 🌊").font(.largeTitle.bold())
          Text("Sóng Phim — thư viện của riêng cậu").foregroundStyle(.secondary)
          TextField("Tìm phim…", text: $query).textFieldStyle(.roundedBorder)
          if items.isEmpty { Text(status).padding(.vertical) }
          ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], spacing: 16) {
              ForEach(items.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { item in
                VStack(alignment: .leading) {
                  AsyncImage(url: URL(string: item.poster ?? "")) { img in img.resizable().scaledToFill() }
                    placeholder: { Color.gray.opacity(0.3) }
                    .frame(height: 170).clipped().cornerRadius(12)
                  Text(item.name).lineLimit(2)
                  if let r = item.imdbRating { Text("★ \(r)").foregroundStyle(.orange) }
                }
              }
            }.padding(.vertical)
          }
        }.padding()
      }
      .navigationTitle("Sóng Phim")
      .toolbar { NavigationLink("Cài đặt") { SettingsView(manifestURL: $manifestURL, load: load) } }
      .task { await load() }
    }
  }
  func load() async {
    guard manifestURL.hasPrefix("https://") else { return }
    let base = manifestURL.replacingOccurrences(of: "/manifest.json", with: "")
    guard let url = URL(string: base + "/catalog/movie/top.json"),
          let (data, _) = try? await URLSession.shared.data(from: url),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let metas = obj["metas"] as? [[String: Any]],
          let metasData = try? JSONSerialization.data(withJSONObject: metas),
          let decoded = try? JSONDecoder().decode([Item].self, from: metasData)
    else { status = "Không đọc được catalog từ manifest này."; return }
    items = decoded; status = ""
  }
}
struct SettingsView: View {
  @Binding var manifestURL: String; var load: () async -> Void
  var body: some View {
    Form {
      Section("Addon của cậu") {
        TextField("https://…/manifest.json", text: $manifestURL)
          .autocapitalization(.none).keyboardType(.URL)
        Button("Lưu và tải thư viện") { Task { await load() } }
        Text("App không kèm nguồn nào; cậu tự thêm manifest của mình.").font(.footnote)
      }
      Section("Giới thiệu") { Text("Sóng Phim, lõi Rust, GPL-3.0. Xem NOTICE trong mã nguồn.") }
    }.navigationTitle("Cài đặt")
  }
}
