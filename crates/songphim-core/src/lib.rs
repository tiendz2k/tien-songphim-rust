//! Sóng Phim core (Rust): mọi logic không cần UI.
//! Cơ chế theo Nuvio (GPL-3.0): addon manifest/catalog/meta/stream/subtitles
//! kiểu Stremio, thư viện, yêu thích, xem tiếp, chọn nguồn/phụ đề,
//! dịch phụ đề qua API Claude/Gemini (key của người dùng, chỉ trên máy).
//! Không kèm nguồn/key nào. Swift chỉ UI + HTTP + AVPlayer + Keychain.
//! FFI: songphim_call(op, json) -> json.
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct MediaItem {
    pub id: String,
    #[serde(rename = "type", default)] pub kind: String,
    #[serde(default)] pub name: String,
    #[serde(default)] pub poster: Option<String>,
    #[serde(default)] pub background: Option<String>,
    #[serde(default, rename = "releaseInfo", deserialize_with = "de_opt_string")] pub release_info: Option<String>,
    #[serde(default, rename = "imdbRating", deserialize_with = "de_opt_string")] pub imdb_rating: Option<String>,
    #[serde(default)] pub description: Option<String>,
    #[serde(default)] pub genres: Vec<String>,
    #[serde(default)] pub runtime: Option<String>,
    #[serde(default)] pub videos: Vec<Episode>,
    #[serde(default)] pub trailers: Vec<Trailer>,
}
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct Trailer {
    #[serde(default)] pub source: String,
    #[serde(default, rename = "type")] pub kind: String,
}
impl MediaItem {
    pub fn trailer_url(&self) -> Option<String> {
        self.trailers.iter().find(|t| !t.source.is_empty()).map(|t| {
            if t.source.starts_with("http") { t.source.clone() }
            else { format!("https://www.youtube.com/watch?v={}", t.source) }
        })
    }
}
fn de_opt_string<'de, D>(d: D) -> Result<Option<String>, D::Error>
where D: serde::Deserializer<'de> {
    let v = Option::<serde_json::Value>::deserialize(d)?;
    Ok(match v {
        Some(serde_json::Value::String(s)) => Some(s),
        Some(serde_json::Value::Number(n)) => Some(n.to_string()),
        _ => None,
    })
}
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct Episode {
    pub id: String,
    #[serde(default)] pub title: String,
    #[serde(default)] pub season: Option<i64>,
    #[serde(default)] pub episode: Option<i64>,
    #[serde(default)] pub released: Option<String>,
    #[serde(default)] pub thumbnail: Option<String>,
}
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct CatalogDef {
    #[serde(rename = "type")] pub kind: String,
    pub id: String,
    #[serde(default)] pub name: Option<String>,
    #[serde(default)] pub extra: Vec<ExtraDef>,
}
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct ExtraDef { pub name: String, #[serde(default, rename = "isRequired")] pub is_required: bool,
    #[serde(default)] pub options: Vec<String> }
impl CatalogDef { pub fn supports_search(&self) -> bool { self.extra.iter().any(|e| e.name == "search") } }
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct Manifest {
    pub id: String, pub name: String,
    #[serde(default)] pub version: String,
    #[serde(default)] pub description: Option<String>,
    #[serde(default)] pub resources: Vec<serde_json::Value>,
    #[serde(default)] pub types: Vec<String>,
    #[serde(default)] pub catalogs: Vec<CatalogDef>,
}
impl Manifest {
    pub fn has_resource(&self, name: &str) -> bool {
        self.resources.iter().any(|r| match r {
            serde_json::Value::String(s) => s == name,
            serde_json::Value::Object(o) => o.get("name").and_then(|v| v.as_str()) == Some(name),
            _ => false,
        })
    }
}
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct StreamItem {
    #[serde(default)] pub name: Option<String>,
    #[serde(default)] pub title: Option<String>,
    #[serde(default)] pub description: Option<String>,
    #[serde(default)] pub url: Option<String>,
    #[serde(default, rename = "ytId")] pub yt_id: Option<String>,
    #[serde(default, rename = "infoHash")] pub info_hash: Option<String>,
    #[serde(default, rename = "fileIdx")] pub file_idx: Option<i64>,
}
impl StreamItem {
    pub fn label(&self) -> String {
        [self.name.clone(), self.title.clone(), self.description.clone()]
            .into_iter().flatten().collect::<Vec<_>>().join("\n")
    }
    pub fn playable(&self) -> bool {
        self.url.as_deref().map(|u| u.starts_with("https://") || u.starts_with("http://")).unwrap_or(false)
    }
    pub fn quality(&self) -> i64 {
        let t = self.label().to_lowercase();
        if t.contains("hdcam") || t.contains(" cam") || t.starts_with("cam") { return 360; }
        for (q, keys) in [(2160, &["2160", "4k", "uhd"][..]), (1440, &["1440"][..]),
            (1080, &["1080", "fhd"][..]), (720, &["720"][..]), (480, &["480"][..]), (360, &["360"][..])] {
            if keys.iter().any(|k| t.contains(k)) { return q; }
        }
        0
    }
}
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct Subtitle { #[serde(default)] pub id: String, pub url: String, #[serde(default)] pub lang: String }
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct Cue { pub start: f64, pub end: f64, pub text: String }

pub fn parse_manifest(json: &str) -> Result<Manifest, String> {
    let m: Manifest = serde_json::from_str(json).map_err(|e| e.to_string())?;
    if m.id.is_empty() || m.name.is_empty() { return Err("manifest thiếu id/name".into()); }
    Ok(m)
}
pub fn addon_base(manifest_url: &str) -> Result<String, String> {
    let u = manifest_url.trim();
    if !u.starts_with("https://") { return Err("chỉ chấp nhận manifest HTTPS".into()); }
    Ok(u.trim_end_matches('/').trim_end_matches("/manifest.json").trim_end_matches('/').to_string())
}
fn enc(s: &str) -> String {
    s.bytes().map(|b| match b {
        b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b':' | b'~' => (b as char).to_string(),
        _ => format!("%{:02X}", b),
    }).collect()
}
pub fn catalog_url(m: &str, kind: &str, id: &str, search: Option<&str>) -> Result<String, String> {
    let b = addon_base(m)?;
    Ok(match search.filter(|q| !q.trim().is_empty()) {
        Some(q) => format!("{}/catalog/{}/{}/search={}.json", b, enc(kind), enc(id), enc(q.trim())),
        None => format!("{}/catalog/{}/{}.json", b, enc(kind), enc(id)),
    })
}
/// Catalog với extra kiểu Stremio: genre=Action&skip=100 (phân trang/lọc thể loại).
pub fn catalog_url_extra(m: &str, kind: &str, id: &str, extra: &BTreeMap<String, String>) -> Result<String, String> {
    let b = addon_base(m)?;
    let parts: Vec<String> = extra.iter().filter(|(_, v)| !v.is_empty())
        .map(|(k, v)| format!("{}={}", enc(k), enc(v))).collect();
    Ok(if parts.is_empty() {
        format!("{}/catalog/{}/{}.json", b, enc(kind), enc(id))
    } else {
        format!("{}/catalog/{}/{}/{}.json", b, enc(kind), enc(id), parts.join("&"))
    })
}
pub fn filter_genre<'a>(items: &'a [MediaItem], genre: &str) -> Vec<&'a MediaItem> {
    if genre.is_empty() { return items.iter().collect(); }
    let g = fold(genre);
    items.iter().filter(|i| i.genres.iter().any(|x| fold(x) == g)).collect()
}
pub fn meta_url(m: &str, kind: &str, id: &str) -> Result<String, String> {
    Ok(format!("{}/meta/{}/{}.json", addon_base(m)?, enc(kind), enc(id)))
}
pub fn stream_url(m: &str, kind: &str, id: &str) -> Result<String, String> {
    Ok(format!("{}/stream/{}/{}.json", addon_base(m)?, enc(kind), enc(id)))
}
pub fn subtitles_url(m: &str, kind: &str, id: &str) -> Result<String, String> {
    Ok(format!("{}/subtitles/{}/{}.json", addon_base(m)?, enc(kind), enc(id)))
}

fn root(json: &str) -> Result<serde_json::Value, String> { serde_json::from_str(json).map_err(|e| e.to_string()) }
pub fn parse_catalog(json: &str) -> Result<Vec<MediaItem>, String> {
    let v = root(json)?;
    let arr = v.get("metas").and_then(|x| x.as_array()).cloned().unwrap_or_default();
    let mut items: Vec<MediaItem> = arr.into_iter()
        .filter_map(|x| serde_json::from_value(x).ok()).collect();
    items.retain(|i| !i.id.is_empty() && !i.name.is_empty());
    Ok(items)
}
pub fn parse_meta(json: &str) -> Result<MediaItem, String> {
    let v = root(json)?;
    serde_json::from_value(v.get("meta").cloned().ok_or("thiếu meta")?).map_err(|e| e.to_string())
}
pub fn parse_streams(json: &str) -> Result<Vec<StreamItem>, String> {
    let v = root(json)?;
    let arr = v.get("streams").and_then(|x| x.as_array()).cloned().unwrap_or_default();
    Ok(arr.into_iter().filter_map(|x| serde_json::from_value(x).ok()).collect())
}
pub fn parse_subtitles(json: &str) -> Result<Vec<Subtitle>, String> {
    let v = root(json)?;
    let arr = v.get("subtitles").and_then(|x| x.as_array()).cloned().unwrap_or_default();
    let mut s: Vec<Subtitle> = arr.into_iter()
        .filter_map(|x| serde_json::from_value(x).ok()).collect();
    s.retain(|x| x.url.starts_with("https://") || x.url.starts_with("http://"));
    Ok(s)
}

pub fn rank_streams(streams: &[StreamItem], preferred_quality: i64) -> Vec<StreamItem> {
    let mut v: Vec<StreamItem> = streams.to_vec();
    let score = |s: &StreamItem| -> i64 {
        let t = s.label().to_lowercase();
        let mut sc: i64 = 0;
        if s.playable() { sc += 10_000; }
        let q = s.quality();
        sc -= (q - preferred_quality).abs() / 10;
        if q > 0 { sc += 100; }
        if t.contains("cam") || t.contains("hdcam") { sc -= 5_000; }
        if t.contains("viet") || t.contains("thuyết minh") || t.contains("lồng tiếng") { sc += 300; }
        if t.contains("bluray") || t.contains("web-dl") || t.contains("webrip") { sc += 200; }
        sc
    };
    v.sort_by_key(|s| std::cmp::Reverse(score(s)));
    v
}
pub fn pick_subtitle<'a>(subs: &'a [Subtitle], preferred: &[&str]) -> Option<&'a Subtitle> {
    for p in preferred {
        let pl = p.to_lowercase();
        if let Some(s) = subs.iter().find(|s| {
            let l = s.lang.to_lowercase();
            l == pl || l.starts_with(&format!("{}-", pl))
                || (pl == "vi" && (l.starts_with("vie") || l.starts_with("viet")))
                || (pl == "en" && (l.starts_with("eng") || l.starts_with("english")))
        }) { return Some(s); }
    }
    subs.first()
}

fn parse_ts(s: &str) -> Option<f64> {
    let s = s.trim().replace(',', ".");
    let p: Vec<&str> = s.split(':').collect();
    let (h, m, sec) = match p.len() {
        3 => (p[0].parse::<f64>().ok()?, p[1].parse::<f64>().ok()?, p[2].parse::<f64>().ok()?),
        2 => (0.0, p[0].parse::<f64>().ok()?, p[1].parse::<f64>().ok()?),
        _ => return None,
    };
    Some(h * 3600.0 + m * 60.0 + sec)
}
fn strip_tags(s: &str) -> String {
    let mut out = String::new(); let mut tag = false; let mut brace = false;
    for c in s.chars() {
        match c {
            '<' => tag = true, '>' => tag = false,
            '{' => brace = true, '}' => brace = false,
            _ if !tag && !brace => out.push(c), _ => {}
        }
    }
    out.trim().to_string()
}
pub fn parse_cues(text: &str) -> Vec<Cue> {
    let mut cues = Vec::new();
    for block in text.replace("\r\n", "\n").split("\n\n") {
        let lines: Vec<&str> = block.lines().collect();
        let Some(ti) = lines.iter().position(|l| l.contains("-->")) else { continue };
        let parts: Vec<&str> = lines[ti].split("-->").collect();
        if parts.len() != 2 { continue; }
        let end_raw = parts[1].split_whitespace().next().unwrap_or("");
        if let (Some(start), Some(end)) = (parse_ts(parts[0]), parse_ts(end_raw)) {
            let txt = strip_tags(&lines[ti + 1..].join("\n"));
            if !txt.is_empty() { cues.push(Cue { start, end, text: txt }); }
        }
    }
    cues.sort_by(|a, b| a.start.partial_cmp(&b.start).unwrap());
    cues
}
pub fn active_cue<'a>(cues: &'a [Cue], t: f64) -> Option<&'a Cue> {
    cues.iter().find(|c| t >= c.start && t <= c.end)
}

// ---------- Dịch phụ đề qua API (Claude / Gemini) ----------
// Rust dựng request + parse response + cache; Swift gửi HTTP với key
// lấy từ Keychain (key không bao giờ vào Rust state/IPA/repo).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum TranslateProvider { Muse, Gemini }
impl TranslateProvider {
    pub fn endpoint(&self, model: &str) -> String {
        match self {
            TranslateProvider::Muse => "https://api.anthropic.com/v1/messages".into(),
            TranslateProvider::Gemini => format!(
                "https://generativelanguage.googleapis.com/v1beta/models/{}:generateContent", model),
        }
    }
    pub fn default_model(&self) -> &'static str {
        match self {
            TranslateProvider::Muse => "claude-sonnet-4-5",
            TranslateProvider::Gemini => "gemini-2.5-flash",
        }
    }
}
pub fn translate_prompt(lines: &[String]) -> String {
    let numbered: Vec<String> = lines.iter().enumerate().map(|(i, l)| format!("{}. {}", i + 1, l.replace('\n', " "))).collect();
    format!("Dịch các dòng phụ đề phim sau sang tiếng Việt tự nhiên, ngắn gọn, giữ đúng số thứ tự, mỗi dòng một dòng dịch, chỉ trả về các dòng đã dịch kèm số thứ tự, không giải thích:\n{}", numbered.join("\n"))
}
/// Body JSON gửi API (không chứa key; Swift gắn header key).
pub fn translate_request_body(provider: TranslateProvider, model: &str, lines: &[String]) -> serde_json::Value {
    let prompt = translate_prompt(lines);
    match provider {
        TranslateProvider::Muse => serde_json::json!({
            "model": model, "max_tokens": 4096,
            "messages": [{"role": "user", "content": prompt}]}),
        TranslateProvider::Gemini => serde_json::json!({
            "contents": [{"parts": [{"text": prompt}]}],
            "generationConfig": {"temperature": 0.2}}),
    }
}
/// Lấy text dịch từ response, tách theo số thứ tự; thiếu dòng thì giữ gốc.
pub fn parse_translation(provider: TranslateProvider, json: &str, originals: &[String]) -> Result<Vec<String>, String> {
    let v = root(json)?;
    if let Some(err) = v.get("error") {
        return Err(err.get("message").and_then(|m| m.as_str()).unwrap_or("API lỗi").to_string());
    }
    let text = match provider {
        TranslateProvider::Muse => v.get("content").and_then(|c| c.as_array())
            .map(|a| a.iter().filter_map(|b| b.get("text").and_then(|t| t.as_str())).collect::<Vec<_>>().join("\n"))
            .ok_or("response Claude thiếu content")?,
        TranslateProvider::Gemini => v.pointer("/candidates/0/content/parts").and_then(|p| p.as_array())
            .map(|a| a.iter().filter_map(|b| b.get("text").and_then(|t| t.as_str())).collect::<Vec<_>>().join("\n"))
            .ok_or("response Gemini thiếu candidates")?,
    };
    let mut out: Vec<String> = originals.to_vec();
    for line in text.lines() {
        let line = line.trim();
        if let Some(dot) = line.find('.') {
            if let Ok(n) = line[..dot].trim().parse::<usize>() {
                if n >= 1 && n <= out.len() {
                    let t = line[dot + 1..].trim();
                    if !t.is_empty() { out[n - 1] = t.to_string(); }
                }
            }
        }
    }
    Ok(out)
}
/// Khoá cache dịch: hash đơn giản ổn định (FNV-1a) của provider+dòng gốc.
pub fn translation_cache_key(provider: TranslateProvider, line: &str) -> String {
    let mut h: u64 = 0xcbf29ce484222325;
    for b in format!("{:?}:{}", provider, line).bytes() { h ^= b as u64; h = h.wrapping_mul(0x100000001b3); }
    format!("{:016x}", h)
}
#[derive(Debug, Default, Clone, Serialize, Deserialize)]
pub struct TranslationCache { #[serde(default)] pub map: BTreeMap<String, String> }
impl TranslationCache {
    /// Trả (dòng đã dịch sẵn theo vị trí, chỉ số dòng cần gọi API).
    pub fn lookup(&self, provider: TranslateProvider, lines: &[String]) -> (Vec<Option<String>>, Vec<usize>) {
        let mut got = Vec::new(); let mut missing = Vec::new();
        for (i, l) in lines.iter().enumerate() {
            match self.map.get(&translation_cache_key(provider, l)) {
                Some(t) => got.push(Some(t.clone())),
                None => { got.push(None); missing.push(i); }
            }
        }
        (got, missing)
    }
    pub fn store(&mut self, provider: TranslateProvider, lines: &[String], translated: &[String]) {
        for (l, t) in lines.iter().zip(translated) {
            self.map.insert(translation_cache_key(provider, l), t.clone());
        }
        // Giới hạn cache tránh phình vô hạn.
        while self.map.len() > 20000 {
            let k = self.map.keys().next().unwrap().clone();
            self.map.remove(&k);
        }
    }
}

// ---------- Trạng thái ----------
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct Progress {
    pub item_id: String,
    #[serde(default)] pub kind: String,
    #[serde(default)] pub name: String,
    #[serde(default)] pub poster: Option<String>,
    pub position_secs: f64, pub duration_secs: f64, pub updated_at: i64,
}
impl Progress {
    pub fn fraction(&self) -> f64 {
        if self.duration_secs <= 0.0 { 0.0 } else { (self.position_secs / self.duration_secs).clamp(0.0, 1.0) }
    }
    pub fn finished(&self) -> bool { self.fraction() >= 0.95 }
}
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct Settings {
    #[serde(default)] pub addons: Vec<String>,
    #[serde(default = "default_sub_langs")] pub subtitle_langs: Vec<String>,
    #[serde(default = "default_quality")] pub preferred_quality: i64,
    #[serde(default = "default_true")] pub autoplay_next: bool,
    #[serde(default)] pub translate_enabled: bool,
    #[serde(default = "default_provider")] pub translate_provider: TranslateProvider,
    #[serde(default)] pub translate_model: String,
    // Trình phát MPV (theo bảng Video của Nuvio)
    #[serde(default = "default_video_mode")] pub video_mode: String, // native_edr|sdr|compat|custom
    #[serde(default = "default_tone")] pub tone_mapping: String, // auto|bt.2390|mobius|reinhard|hable|gamma|clip
    #[serde(default = "default_true")] pub hdr_auto: bool,
    #[serde(default)] pub subtitle_delay: f64,
    #[serde(default = "default_sub_scale")] pub subtitle_scale: f64,
    #[serde(default = "default_speed")] pub playback_speed: f64,
}
fn default_video_mode() -> String { "native_edr".into() }
fn default_tone() -> String { "auto".into() }
fn default_sub_scale() -> f64 { 1.0 }
fn default_speed() -> f64 { 1.0 }
fn default_sub_langs() -> Vec<String> { vec!["vi".into(), "vie".into(), "en".into(), "eng".into()] }
fn default_quality() -> i64 { 1080 }
fn default_true() -> bool { true }
fn default_provider() -> TranslateProvider { TranslateProvider::Gemini }
impl Default for Settings {
    fn default() -> Self {
        Settings { addons: vec![], subtitle_langs: default_sub_langs(), preferred_quality: 1080,
            autoplay_next: true, translate_enabled: false, translate_provider: default_provider(),
            translate_model: String::new(), video_mode: default_video_mode(),
            tone_mapping: default_tone(), hdr_auto: true, subtitle_delay: 0.0,
            subtitle_scale: 1.0, playback_speed: 1.0 }
    }
}
impl Settings {
    pub fn model(&self) -> String {
        if self.translate_model.trim().is_empty() { self.translate_provider.default_model().into() }
        else { self.translate_model.trim().into() }
    }
}
/// Map cài đặt Video -> option MPV (gpu-next/MoltenVK như Nuvio).
pub fn player_options(s: &Settings) -> BTreeMap<String, String> {
    let mut o = BTreeMap::new();
    let tone = if s.tone_mapping.is_empty() { "auto" } else { s.tone_mapping.as_str() };
    match s.video_mode.as_str() {
        "sdr" => {
            o.insert("target-colorspace-hint".into(), "no".into());
            o.insert("target-prim".into(), "bt.709".into());
            o.insert("target-trc".into(), "srgb".into());
            o.insert("tone-mapping".into(), if tone == "auto" { "bt.2390".into() } else { tone.into() });
        }
        "compat" => {
            o.insert("target-colorspace-hint".into(), "no".into());
            o.insert("tone-mapping".into(), "clip".into());
        }
        "custom" => {
            o.insert("target-colorspace-hint".into(), if s.hdr_auto { "yes" } else { "no" }.into());
            o.insert("tone-mapping".into(), tone.into());
        }
        _ => { // native_edr
            o.insert("target-colorspace-hint".into(), "yes".into());
            o.insert("tone-mapping".into(), tone.into());
        }
    }
    o.insert("hdr-compute-peak".into(), if s.hdr_auto { "yes" } else { "no" }.into());
    o.insert("sub-delay".into(), format!("{:.2}", s.subtitle_delay));
    o.insert("sub-scale".into(), format!("{:.2}", s.subtitle_scale.clamp(0.5, 2.0)));
    o.insert("speed".into(), format!("{:.2}", s.playback_speed.clamp(0.25, 3.0)));
    o
}
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct Track {
    pub id: i64,
    #[serde(rename = "type", default)] pub kind: String,
    #[serde(default)] pub title: Option<String>,
    #[serde(default)] pub lang: Option<String>,
    #[serde(default)] pub selected: bool,
    #[serde(default)] pub external: bool,
}
impl Track {
    pub fn label(&self) -> String {
        let mut parts = vec![];
        if let Some(t) = &self.title { if !t.is_empty() { parts.push(t.clone()); } }
        if let Some(l) = &self.lang { if !l.is_empty() { parts.push(l.clone()); } }
        if parts.is_empty() { parts.push(format!("Track {}", self.id)); }
        if self.external { parts.push("(ngoài)".into()); }
        parts.join(" · ")
    }
}
pub fn parse_tracks(json: &str) -> Vec<Track> {
    serde_json::from_str::<Vec<Track>>(json).unwrap_or_default()
}
#[derive(Debug, Default, Clone, Serialize, Deserialize)]
pub struct Library {
    #[serde(default)] pub favorites: BTreeMap<String, MediaItem>,
    #[serde(default)] pub progress: BTreeMap<String, Progress>,
    #[serde(default)] pub settings: Settings,
    #[serde(default)] pub translation_cache: TranslationCache,
    #[serde(default)] pub watched: BTreeMap<String, MediaItem>,
}
pub fn fold(s: &str) -> String {
    s.to_lowercase().chars().map(|c| match c {
        'à'|'á'|'ả'|'ã'|'ạ'|'ă'|'ằ'|'ắ'|'ẳ'|'ẵ'|'ặ'|'â'|'ầ'|'ấ'|'ẩ'|'ẫ'|'ậ' => 'a',
        'è'|'é'|'ẻ'|'ẽ'|'ẹ'|'ê'|'ề'|'ế'|'ể'|'ễ'|'ệ' => 'e',
        'ì'|'í'|'ỉ'|'ĩ'|'ị' => 'i',
        'ò'|'ó'|'ỏ'|'õ'|'ọ'|'ô'|'ồ'|'ố'|'ổ'|'ỗ'|'ộ'|'ơ'|'ờ'|'ớ'|'ở'|'ỡ'|'ợ' => 'o',
        'ù'|'ú'|'ủ'|'ũ'|'ụ'|'ư'|'ừ'|'ứ'|'ử'|'ữ'|'ự' => 'u',
        'ỳ'|'ý'|'ỷ'|'ỹ'|'ỵ' => 'y',
        'đ' => 'd',
        other => other,
    }).collect()
}
impl Library {
    pub fn toggle_favorite(&mut self, item: MediaItem) -> bool {
        if self.favorites.remove(&item.id).is_some() { false }
        else { self.favorites.insert(item.id.clone(), item); true }
    }
    pub fn save_progress(&mut self, p: Progress) {
        if p.finished() { self.progress.remove(&p.item_id); }
        else { self.progress.insert(p.item_id.clone(), p); }
    }
    pub fn continue_watching(&self) -> Vec<Progress> {
        let mut v: Vec<Progress> = self.progress.values()
            .filter(|p| !p.finished() && p.position_secs > 5.0).cloned().collect();
        v.sort_by_key(|p| std::cmp::Reverse(p.updated_at));
        v
    }
    pub fn add_addon(&mut self, url: &str) -> Result<(), String> {
        let full = format!("{}/manifest.json", addon_base(url)?);
        if !self.settings.addons.contains(&full) { self.settings.addons.push(full); }
        Ok(())
    }
    pub fn toggle_watched(&mut self, item: MediaItem) -> bool {
        if self.watched.remove(&item.id).is_some() { false }
        else { self.progress.remove(&item.id); self.watched.insert(item.id.clone(), item); true }
    }
    pub fn remove_addon(&mut self, url: &str) { self.settings.addons.retain(|a| a != url); }
}
pub fn search_items<'a>(items: &'a [MediaItem], query: &str) -> Vec<&'a MediaItem> {
    let q = fold(query.trim());
    items.iter().filter(|i| q.is_empty() || fold(&i.name).contains(&q)).collect()
}
pub fn next_episode<'a>(videos: &'a [Episode], current_id: &str) -> Option<&'a Episode> {
    let i = videos.iter().position(|v| v.id == current_id)?;
    videos.get(i + 1)
}

// ---------- FFI JSON ----------
fn dispatch(op: &str, v: &serde_json::Value) -> Result<serde_json::Value, String> {
    let s = |k: &str| v.get(k).and_then(|x| x.as_str()).unwrap_or("").to_string();
    Ok(match op {
        "parse_manifest" => serde_json::to_value(parse_manifest(&s("json"))?).unwrap(),
        "catalog_url" => serde_json::json!({"url": catalog_url(&s("manifest"), &s("type"), &s("id"), v.get("search").and_then(|x| x.as_str()))?}),
        "meta_url" => serde_json::json!({"url": meta_url(&s("manifest"), &s("type"), &s("id"))?}),
        "stream_url" => serde_json::json!({"url": stream_url(&s("manifest"), &s("type"), &s("id"))?}),
        "subtitles_url" => serde_json::json!({"url": subtitles_url(&s("manifest"), &s("type"), &s("id"))?}),
        "parse_catalog" => serde_json::to_value(parse_catalog(&s("json"))?).unwrap(),
        "parse_meta" => serde_json::to_value(parse_meta(&s("json"))?).unwrap(),
        "parse_streams" => {
            let streams = parse_streams(&s("json"))?;
            serde_json::to_value(rank_streams(&streams, v.get("quality").and_then(|x| x.as_i64()).unwrap_or(1080))).unwrap()
        }
        "parse_subtitles" => serde_json::to_value(parse_subtitles(&s("json"))?).unwrap(),
        "pick_subtitle" => {
            let subs: Vec<Subtitle> = serde_json::from_value(v.get("subtitles").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
            let langs: Vec<String> = serde_json::from_value(v.get("langs").cloned().unwrap_or_default()).unwrap_or_else(|_| default_sub_langs());
            let refs: Vec<&str> = langs.iter().map(|x| x.as_str()).collect();
            serde_json::to_value(pick_subtitle(&subs, &refs)).unwrap()
        }
        "parse_cues" => serde_json::to_value(parse_cues(&s("text"))).unwrap(),
        "translate_plan" => {
            // {provider, model, lines, cache} -> {endpoint, body, cached, missing_idx, missing_lines}
            let provider: TranslateProvider = serde_json::from_value(v.get("provider").cloned().unwrap_or_default()).unwrap_or(TranslateProvider::Gemini);
            let model = if s("model").is_empty() { provider.default_model().to_string() } else { s("model") };
            let lines: Vec<String> = serde_json::from_value(v.get("lines").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
            let cache: TranslationCache = serde_json::from_value(v.get("cache").cloned().unwrap_or_default()).unwrap_or_default();
            let (cached, missing) = cache.lookup(provider, &lines);
            let missing_lines: Vec<String> = missing.iter().map(|&i| lines[i].clone()).collect();
            serde_json::json!({
                "endpoint": provider.endpoint(&model),
                "body": translate_request_body(provider, &model, &missing_lines),
                "cached": cached, "missing_idx": missing, "missing_lines": missing_lines})
        }
        "translate_apply" => {
            // {provider, json, lines, missing_idx, cached, cache} -> {lines, cache}
            let provider: TranslateProvider = serde_json::from_value(v.get("provider").cloned().unwrap_or_default()).unwrap_or(TranslateProvider::Gemini);
            let lines: Vec<String> = serde_json::from_value(v.get("lines").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
            let missing: Vec<usize> = serde_json::from_value(v.get("missing_idx").cloned().unwrap_or_default()).unwrap_or_default();
            let cached: Vec<Option<String>> = serde_json::from_value(v.get("cached").cloned().unwrap_or_default()).unwrap_or_default();
            let mut cache: TranslationCache = serde_json::from_value(v.get("cache").cloned().unwrap_or_default()).unwrap_or_default();
            let missing_lines: Vec<String> = missing.iter().map(|&i| lines[i].clone()).collect();
            let translated = if missing_lines.is_empty() { vec![] }
                else { parse_translation(provider, &s("json"), &missing_lines)? };
            cache.store(provider, &missing_lines, &translated);
            let mut out: Vec<String> = lines.clone();
            for (i, c) in cached.iter().enumerate() { if let Some(t) = c { out[i] = t.clone(); } }
            for (k, &i) in missing.iter().enumerate() { out[i] = translated[k].clone(); }
            serde_json::json!({"lines": out, "cache": cache})
        }
        "library" => {
            let mut lib: Library = serde_json::from_value(v.get("state").cloned().unwrap_or_default()).unwrap_or_default();
            let mut extra = serde_json::json!({});
            match s("action").as_str() {
                "toggle_favorite" => {
                    let item: MediaItem = serde_json::from_value(v.get("item").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
                    extra = serde_json::json!({"favorite": lib.toggle_favorite(item)});
                }
                "save_progress" => {
                    let p: Progress = serde_json::from_value(v.get("progress").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
                    lib.save_progress(p);
                }
                "add_addon" => lib.add_addon(&s("url"))?,
                "remove_addon" => lib.remove_addon(&s("url")),
                "toggle_watched" => {
                    let item: MediaItem = serde_json::from_value(v.get("item").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
                    extra = serde_json::json!({"watched": lib.toggle_watched(item)});
                }
                "set_settings" => {
                    lib.settings = serde_json::from_value(v.get("settings").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
                }
                "set_cache" => {
                    lib.translation_cache = serde_json::from_value(v.get("cache").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
                }
                "get" => {}
                other => return Err(format!("action lạ: {}", other)),
            }
            serde_json::json!({"state": lib, "continue": lib.continue_watching(), "extra": extra})
        }
        "catalog_url_extra" => {
            let extra: BTreeMap<String, String> = serde_json::from_value(v.get("extra").cloned().unwrap_or_default()).unwrap_or_default();
            serde_json::json!({"url": catalog_url_extra(&s("manifest"), &s("type"), &s("id"), &extra)?})
        }
        "filter_genre" => {
            let items: Vec<MediaItem> = serde_json::from_value(v.get("items").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
            serde_json::to_value(filter_genre(&items, &s("genre"))).unwrap()
        }
        "trailer_url" => {
            let item: MediaItem = serde_json::from_value(v.get("item").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
            serde_json::json!({"url": item.trailer_url()})
        }
        "player_options" => {
            let st: Settings = serde_json::from_value(v.get("settings").cloned().unwrap_or_default()).unwrap_or_default();
            serde_json::to_value(player_options(&st)).unwrap()
        }
        "parse_tracks" => {
            let tracks = parse_tracks(&s("json"));
            let out: Vec<serde_json::Value> = tracks.iter().map(|t| {
                let mut v = serde_json::to_value(t).unwrap();
                v["label"] = serde_json::json!(t.label());
                v
            }).collect();
            serde_json::to_value(out).unwrap()
        }
        "search" => {
            let items: Vec<MediaItem> = serde_json::from_value(v.get("items").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
            serde_json::to_value(search_items(&items, &s("query"))).unwrap()
        }
        "next_episode" => {
            let videos: Vec<Episode> = serde_json::from_value(v.get("videos").cloned().unwrap_or_default()).map_err(|e| e.to_string())?;
            serde_json::to_value(next_episode(&videos, &s("current"))).unwrap()
        }
        other => return Err(format!("op lạ: {}", other)),
    })
}
#[no_mangle]
pub extern "C" fn songphim_call(op: *const std::ffi::c_char, json: *const std::ffi::c_char) -> *mut std::ffi::c_char {
    let out = (|| -> Result<String, String> {
        let op = unsafe { std::ffi::CStr::from_ptr(op) }.to_str().map_err(|e| e.to_string())?;
        let txt = unsafe { std::ffi::CStr::from_ptr(json) }.to_str().map_err(|e| e.to_string())?;
        let v: serde_json::Value = serde_json::from_str(txt).map_err(|e| e.to_string())?;
        Ok(serde_json::json!({"ok": dispatch(op, &v)?}).to_string())
    })();
    let txt = out.unwrap_or_else(|e| serde_json::json!({"error": e}).to_string());
    std::ffi::CString::new(txt).unwrap().into_raw()
}
#[no_mangle]
pub extern "C" fn songphim_free(p: *mut std::ffi::c_char) {
    if !p.is_null() { unsafe { drop(std::ffi::CString::from_raw(p)) }; }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn manifest_urls_resources() {
        let m = parse_manifest(r#"{"id":"a.b","name":"X","resources":["catalog",{"name":"stream"}],"types":["movie"],"catalogs":[{"type":"movie","id":"top","extra":[{"name":"search"}]}]}"#).unwrap();
        assert!(m.has_resource("stream") && m.catalogs[0].supports_search());
        assert_eq!(catalog_url("https://x.example/manifest.json", "movie", "top", Some("mắt biếc")).unwrap(),
            "https://x.example/catalog/movie/top/search=m%E1%BA%AFt%20bi%E1%BA%BFc.json");
        assert!(catalog_url("http://x.example/manifest.json", "movie", "top", None).is_err());
        assert_eq!(stream_url("https://x.example/", "series", "tt1:1:2").unwrap(),
            "https://x.example/stream/series/tt1:1:2.json");
    }
    #[test]
    fn parse_responses_and_next_episode() {
        let items = parse_catalog(r#"{"metas":[{"id":"tt1","type":"movie","name":"A","imdbRating":"8.1"},{"id":"","name":""}]}"#).unwrap();
        assert_eq!(items.len(), 1);
        let meta = parse_meta(r#"{"meta":{"id":"tt2","type":"series","name":"B","videos":[{"id":"tt2:1:1","season":1,"episode":1},{"id":"tt2:1:2","season":1,"episode":2}]}}"#).unwrap();
        assert_eq!(next_episode(&meta.videos, "tt2:1:1").unwrap().episode, Some(2));
        assert!(next_episode(&meta.videos, "tt2:1:2").is_none());
    }
    #[test]
    fn rank_streams_prefers_playable_quality() {
        let streams = parse_streams(r#"{"streams":[
          {"name":"CAM 1080","infoHash":"abc"},
          {"name":"WEB-DL 720","url":"https://cdn.example/a.mp4"},
          {"name":"Bluray 1080 Viet","url":"https://cdn.example/b.mkv"},
          {"name":"2160","url":"https://cdn.example/c.mp4"}]}"#).unwrap();
        let ranked = rank_streams(&streams, 1080);
        assert_eq!(ranked[0].url.as_deref(), Some("https://cdn.example/b.mkv"));
        assert!(!ranked.last().unwrap().playable());
    }
    #[test]
    fn subtitles_pick_and_cues() {
        let subs = parse_subtitles(r#"{"subtitles":[{"id":"1","url":"https://x/en.srt","lang":"en"},{"id":"2","url":"https://x/vi.srt","lang":"vi"}]}"#).unwrap();
        assert_eq!(pick_subtitle(&subs, &["vi", "en"]).unwrap().id, "2");
        let cues = parse_cues("1\n00:00:01,000 --> 00:00:03,500\n<i>Chào</i> Tiến\n\n2\n00:00:04.000 --> 00:00:06.000 align:start\nDòng hai\n");
        assert_eq!(cues.len(), 2);
        assert_eq!(active_cue(&cues, 2.0).unwrap().text, "Chào Tiến");
        assert!(active_cue(&cues, 10.0).is_none());
    }
    #[test]
    fn library_state_roundtrip() {
        let mut lib = Library::default();
        lib.add_addon("https://x.example/manifest.json").unwrap();
        lib.add_addon("https://x.example/").unwrap();
        assert_eq!(lib.settings.addons.len(), 1);
        assert!(lib.add_addon("http://x.example/manifest.json").is_err());
        let item = MediaItem { id: "tt1".into(), kind: "movie".into(), name: "Mắt Biếc".into(), ..Default::default() };
        assert!(lib.toggle_favorite(item.clone()));
        assert!(!lib.toggle_favorite(item));
        lib.save_progress(Progress { item_id: "a".into(), position_secs: 600.0, duration_secs: 3600.0, updated_at: 10, ..Default::default() });
        lib.save_progress(Progress { item_id: "b".into(), position_secs: 3590.0, duration_secs: 3600.0, updated_at: 20, ..Default::default() });
        let cw = lib.continue_watching();
        assert_eq!(cw.len(), 1);
        assert_eq!(cw[0].item_id, "a");
        let back: Library = serde_json::from_str(&serde_json::to_string(&lib).unwrap()).unwrap();
        assert_eq!(back.settings.preferred_quality, 1080);
        assert!(!back.settings.translate_enabled);
    }
    #[test]
    fn search_without_diacritics() {
        let items = vec![MediaItem { id: "1".into(), name: "Mắt Biếc".into(), ..Default::default() }];
        assert_eq!(search_items(&items, "mat biec").len(), 1);
        assert_eq!(search_items(&items, "khac").len(), 0);
    }
    #[test]
    fn translate_claude_and_gemini() {
        let lines = vec!["Hello".to_string(), "Goodbye".to_string()];
        let body = translate_request_body(TranslateProvider::Muse, "m", &lines);
        assert!(body["messages"][0]["content"].as_str().unwrap().contains("1. Hello"));
        let out = parse_translation(TranslateProvider::Muse,
            r#"{"content":[{"type":"text","text":"1. Xin chào\n2. Tạm biệt"}]}"#, &lines).unwrap();
        assert_eq!(out, vec!["Xin chào", "Tạm biệt"]);
        let out2 = parse_translation(TranslateProvider::Gemini,
            r#"{"candidates":[{"content":{"parts":[{"text":"2. Tạm biệt"}]}}]}"#, &lines).unwrap();
        assert_eq!(out2, vec!["Hello", "Tạm biệt"]); // thiếu dòng giữ gốc
        assert!(parse_translation(TranslateProvider::Gemini,
            r#"{"error":{"message":"API key not valid"}}"#, &lines).is_err());
        assert!(TranslateProvider::Gemini.endpoint("gemini-2.5-flash").contains("gemini-2.5-flash:generateContent"));
    }
    #[test]
    fn translation_cache_flow() {
        let mut cache = TranslationCache::default();
        let lines = vec!["Hello".to_string(), "World".to_string()];
        let (got, missing) = cache.lookup(TranslateProvider::Gemini, &lines);
        assert_eq!(missing, vec![0, 1]);
        assert!(got.iter().all(|g| g.is_none()));
        cache.store(TranslateProvider::Gemini, &lines, &vec!["Xin chào".into(), "Thế giới".into()]);
        let (got, missing) = cache.lookup(TranslateProvider::Gemini, &lines);
        assert!(missing.is_empty());
        assert_eq!(got[0].as_deref(), Some("Xin chào"));
        // Khác provider không dùng chung cache.
        assert_eq!(cache.lookup(TranslateProvider::Muse, &lines).1.len(), 2);
    }
    #[test]
    fn audit_fixes_lenient_parse() {
        // rating dạng số + 1 item hỏng không giết cả catalog
        let items = parse_catalog(r#"{"metas":[
          {"id":"tt1","type":"movie","name":"A","imdbRating":8.1,"releaseInfo":2024},
          {"id":123}, {"id":"tt2","type":"movie","name":"B"}]}"#).unwrap();
        assert_eq!(items.len(), 2);
        assert_eq!(items[0].imdb_rating.as_deref(), Some("8.1"));
        // HDCAM không phải 720p
        let st = parse_streams(r#"{"streams":[{"name":"HDCAM 1080","url":"https://x/a.mp4"}]}"#).unwrap();
        assert_eq!(st[0].quality(), 360);
        // phụ đề lang vie/vietnamese được chọn cho vi
        let subs = parse_subtitles(r#"{"subtitles":[
          {"id":"1","url":"https://x/en.srt","lang":"eng"},
          {"id":"2","url":"https://x/vi.srt","lang":"vie"}]}"#).unwrap();
        assert_eq!(pick_subtitle(&subs, &["vi", "en"]).unwrap().id, "2");
        // cue có tag ASS override
        let cues = parse_cues("1\n00:00:01,000 --> 00:00:02,000\n{\\an8}Chào\n");
        assert_eq!(cues[0].text, "Chào");
    }
    #[test]
    fn ffi_dispatch_translate_plan() {
        let v = dispatch("translate_plan", &serde_json::json!({
            "provider": "gemini", "model": "", "lines": ["Hello"], "cache": {"map": {}}})).unwrap();
        assert_eq!(v["missing_idx"], serde_json::json!([0]));
        assert!(v["endpoint"].as_str().unwrap().starts_with("https://generativelanguage.googleapis.com/"));
        assert!(dispatch("nope", &serde_json::json!({})).is_err());
    }
    #[test]
    fn parity_catalog_genre_trailer_watched_player_tracks() {
        let mut extra = BTreeMap::new();
        extra.insert("genre".into(), "Action".into());
        extra.insert("skip".into(), "100".into());
        assert_eq!(catalog_url_extra("https://x.example/manifest.json", "movie", "top", &extra).unwrap(),
            "https://x.example/catalog/movie/top/genre=Action&skip=100.json");
        let items = vec![
            MediaItem { id: "1".into(), name: "A".into(), genres: vec!["Action".into()], ..Default::default() },
            MediaItem { id: "2".into(), name: "B".into(), genres: vec!["Drama".into()], ..Default::default() }];
        assert_eq!(filter_genre(&items, "action").len(), 1);
        assert_eq!(filter_genre(&items, "").len(), 2);
        let meta = parse_meta(r#"{"meta":{"id":"tt1","type":"movie","name":"A","trailers":[{"source":"abc123","type":"Trailer"}]}}"#).unwrap();
        assert_eq!(meta.trailer_url().as_deref(), Some("https://www.youtube.com/watch?v=abc123"));
        let mut lib = Library::default();
        assert!(lib.toggle_watched(items[0].clone()));
        assert!(!lib.toggle_watched(items[0].clone()));
        let mut st = Settings::default();
        assert_eq!(player_options(&st)["target-colorspace-hint"], "yes");
        st.video_mode = "sdr".into(); st.tone_mapping = "mobius".into();
        st.subtitle_delay = 0.5; st.subtitle_scale = 9.0;
        let o = player_options(&st);
        assert_eq!(o["target-prim"], "bt.709");
        assert_eq!(o["tone-mapping"], "mobius");
        assert_eq!(o["sub-delay"], "0.50");
        assert_eq!(o["sub-scale"], "2.00"); // clamp
        let tracks = parse_tracks(r#"[{"id":1,"type":"audio","lang":"vie","selected":true},{"id":2,"type":"sub","title":"English","external":true}]"#);
        assert_eq!(tracks.len(), 2);
        assert_eq!(tracks[0].label(), "vie");
        assert!(tracks[1].label().contains("ngoài"));
        assert!(parse_tracks("junk").is_empty());
    }
}
