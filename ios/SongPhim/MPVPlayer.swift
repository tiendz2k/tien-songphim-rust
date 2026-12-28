import Foundation
import UIKit
import SwiftUI
import Libmpv

// Trình phát MPV (MPVKit/libmpv, mã nguồn mở) — ăn MKV/HEVC/DTS/ASS
// mà AVPlayer kén. Cơ chế render Metal qua MoltenVK theo demo MPVKit.
// AVPlayer vẫn giữ làm dự phòng khi MPV báo lỗi nguồn.

final class SongPhimMetalLayer: CAMetalLayer {
    // MoltenVK có thể đặt drawableSize 1x1 gây nhấp nháy; bỏ qua cỡ đó.
    override var drawableSize: CGSize {
        get { super.drawableSize }
        set { if newValue.width > 1 && newValue.height > 1 { super.drawableSize = newValue } }
    }
    override var wantsExtendedDynamicRangeContent: Bool {
        get { super.wantsExtendedDynamicRangeContent }
        set {
            if Thread.isMainThread { super.wantsExtendedDynamicRangeContent = newValue }
            else { DispatchQueue.main.sync { super.wantsExtendedDynamicRangeContent = newValue } }
        }
    }
}

final class MPVViewController: UIViewController {
    var mpv: OpaquePointer?
    var metalLayer = SongPhimMetalLayer()
    let queue = DispatchQueue(label: "songphim.mpv", qos: .userInitiated)
    var onTime: ((Double, Double) -> Void)?   // (vị trí, thời lượng)
    var onPause: ((Bool) -> Void)?
    var onEnded: (() -> Void)?
    var onError: (() -> Void)?
    private var pendingURL: String?
    private var pendingStart: Double = 0
    private var pendingSubtitle: String?
    private var pendingOptions: [String: String]?
    private var destroyed = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        metalLayer.frame = view.bounds
        metalLayer.contentsScale = UIScreen.main.nativeScale
        metalLayer.framebufferOnly = true
        metalLayer.backgroundColor = UIColor.black.cgColor
        view.layer.addSublayer(metalLayer)
        setupMPV()
        if let pendingURL { load(urlString: pendingURL, start: pendingStart) }
        if let pendingSubtitle { addSubtitle(urlString: pendingSubtitle) }
        if let pendingOptions { applyOptions(pendingOptions); pendingOptions = nil }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        metalLayer.frame = view.bounds
    }

    private func setupMPV() {
        mpv = mpv_create()
        guard let mpv else { onError?(); return }
        mpv_request_log_messages(mpv, "no")
        mpv_set_option(mpv, "wid", MPV_FORMAT_INT64, &metalLayer)
        let opts: [(String, String)] = [
            ("vo", "gpu-next"), ("gpu-api", "vulkan"), ("gpu-context", "moltenvk"),
            ("hwdec", "videotoolbox"), ("video-rotate", "no"),
            ("subs-match-os-language", "yes"), ("subs-fallback", "yes"),
            ("slang", "vi,vie,en,eng"), ("alang", "vi,vie,en,eng"),
            ("cache", "yes"), ("demuxer-max-bytes", "64MiB"),
            ("keep-open", "no"), ("osc", "no"), ("input-default-bindings", "no"),
        ]
        for (k, v) in opts { mpv_set_option_string(mpv, k, v) }
        guard mpv_initialize(mpv) >= 0 else { onError?(); return }
        mpv_observe_property(mpv, 0, "time-pos", MPV_FORMAT_DOUBLE)
        mpv_observe_property(mpv, 0, "duration", MPV_FORMAT_DOUBLE)
        mpv_observe_property(mpv, 0, "pause", MPV_FORMAT_FLAG)
        mpv_set_wakeup_callback(mpv, { ctx in
            guard let ctx else { return }
            Unmanaged<MPVViewController>.fromOpaque(ctx).takeUnretainedValue().readEvents()
        }, Unmanaged.passUnretained(self).toOpaque())
        NotificationCenter.default.addObserver(self, selector: #selector(enterBackground),
            name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(enterForeground),
            name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    @objc func enterBackground() { setPause(true); if let mpv { mpv_set_option_string(mpv, "vid", "no") } }
    @objc func enterForeground() { if let mpv { mpv_set_option_string(mpv, "vid", "auto") } }

    func load(urlString: String, start: Double) {
        guard mpv != nil else { pendingURL = urlString; pendingStart = start; return }
        pendingURL = nil
        var args = [urlString, "replace"]
        if start > 5 { args.append("start=\(Int(start))") }
        command("loadfile", args)
    }
    func addSubtitle(urlString: String) {
        guard mpv != nil else { pendingSubtitle = urlString; return }
        pendingSubtitle = nil
        // sub-add <url> select — MPV/libass tự render SRT/ASS.
        command("sub-add", [urlString, "select"])
    }
    func setPause(_ paused: Bool) {
        guard let mpv else { return }
        var v: Int64 = paused ? 1 : 0
        mpv_set_property(mpv, "pause", MPV_FORMAT_FLAG, &v)
    }
    func togglePause() { setPause(!isPaused()) }
    func isPaused() -> Bool {
        guard let mpv else { return true }
        var v: Int64 = 0
        mpv_get_property(mpv, "pause", MPV_FORMAT_FLAG, &v)
        return v > 0
    }
    func seek(to seconds: Double) { command("seek", [String(seconds), "absolute"]) }
    func applyOptions(_ opts: [String: String]) {
        guard let mpv else { pendingOptions = opts; return }
        for (k, v) in opts { mpv_set_option_string(mpv, k, v) }
    }
    func trackListJSON() -> String {
        guard let mpv, let c = mpv_get_property_string(mpv, "track-list") else { return "[]" }
        defer { mpv_free(c) }
        return String(cString: c)
    }
    func selectTrack(kind: String, id: Int?) {
        guard let mpv else { return }
        // aid/sid: số id, "no" tắt phụ đề, "auto" tự chọn
        mpv_set_option_string(mpv, kind == "audio" ? "aid" : "sid",
                              id.map(String.init) ?? "no")
    }
    func shutdown() {
        guard !destroyed, let mpv else { return }
        destroyed = true
        mpv_set_wakeup_callback(mpv, nil, nil)
        command("stop", [])
        mpv_terminate_destroy(mpv)
        self.mpv = nil
    }

    private func command(_ name: String, _ args: [String]) {
        guard let mpv else { return }
        var cargs: [UnsafePointer<CChar>?] = ([name] + args).map { UnsafePointer(strdup($0)) }
        cargs.append(nil)
        defer { for p in cargs where p != nil { free(UnsafeMutablePointer(mutating: p!)) } }
        mpv_command(mpv, &cargs)
    }

    private func readEvents() {
        queue.async { [weak self] in
            guard let self, let mpv = self.mpv else { return }
            while true {
                guard let event = mpv_wait_event(mpv, 0) else { break }
                let id = event.pointee.event_id
                if id == MPV_EVENT_NONE { break }
                switch id {
                case MPV_EVENT_PROPERTY_CHANGE:
                    guard let data = event.pointee.data else { continue }
                    let prop = UnsafePointer<mpv_event_property>(OpaquePointer(data)).pointee
                    let name = String(cString: prop.name)
                    DispatchQueue.main.async { [weak self] in
                        guard let self, let mpv = self.mpv else { return }
                        if name == "time-pos" || name == "duration" {
                            var pos = 0.0, dur = 0.0
                            mpv_get_property(mpv, "time-pos", MPV_FORMAT_DOUBLE, &pos)
                            mpv_get_property(mpv, "duration", MPV_FORMAT_DOUBLE, &dur)
                            self.onTime?(pos, dur)
                        } else if name == "pause" {
                            self.onPause?(self.isPaused())
                        }
                    }
                case MPV_EVENT_END_FILE:
                    var reason: UInt32 = 999
                    if let data = event.pointee.data {
                        reason = UnsafePointer<mpv_event_end_file>(OpaquePointer(data)).pointee.reason.rawValue
                    }
                    DispatchQueue.main.async { [weak self] in
                        // 0 = EOF (hết phim), 4 = ERROR (nguồn hỏng/không phát được)
                        if reason == 0 { self?.onEnded?() }
                        else if reason == 4 { self?.onError?() }
                    }
                case MPV_EVENT_SHUTDOWN:
                    return
                default:
                    break
                }
            }
        }
    }
}

struct MPVPlayerView: UIViewControllerRepresentable {
    let controller: MPVViewController
    func makeUIViewController(context: Context) -> MPVViewController { controller }
    func updateUIViewController(_ uiViewController: MPVViewController, context: Context) {}
}
