
//! Sóng Phim core: library, resume, subtitles, generic addon protocol.
//! No content sources are bundled; users supply their own manifest URLs.
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Debug,Clone,Serialize,Deserialize,PartialEq)]
pub struct MediaItem{pub id:String,pub kind:String,pub name:String,
 #[serde(default)]pub poster:Option<String>,#[serde(default)]pub background:Option<String>,
 #[serde(default)]pub release_info:Option<String>,#[serde(default)]pub imdb_rating:Option<String>,
 #[serde(default)]pub description:Option<String>,#[serde(default)]pub genres:Vec<String>}

#[derive(Debug,Clone,Serialize,Deserialize,PartialEq)]
pub struct Manifest{pub id:String,pub name:String,#[serde(default)]pub version:String,
 #[serde(default)]pub resources:Vec<serde_json::Value>,#[serde(default)]pub types:Vec<String>,
 #[serde(default)]pub catalogs:Vec<CatalogDef>}
#[derive(Debug,Clone,Serialize,Deserialize,PartialEq)]
pub struct CatalogDef{#[serde(rename="type")]pub kind:String,pub id:String,#[serde(default)]pub name:Option<String>}

pub fn parse_manifest(json:&str)->Result<Manifest,String>{
  let m:Manifest=serde_json::from_str(json).map_err(|e|e.to_string())?;
  if m.id.is_empty()||m.name.is_empty(){return Err("manifest thiếu id/name".into())} Ok(m)}
fn base(manifest_url:&str)->Result<String,String>{
  if !manifest_url.starts_with("https://"){return Err("chỉ chấp nhận manifest HTTPS".into())}
  Ok(manifest_url.trim_end_matches('/').trim_end_matches("/manifest.json").to_string())}
fn enc(s:&str)->String{s.bytes().map(|b|match b{b'A'..=b'Z'|b'a'..=b'z'|b'0'..=b'9'|b'-'|b'_'|b'.'|b':'|b'~'=>(b as char).to_string(),_=>format!("%{:02X}",b)}).collect()}
/// Generic Stremio-style addon endpoints (same protocol family Nuvio uses).
pub fn catalog_url(manifest_url:&str,kind:&str,id:&str,search:Option<&str>)->Result<String,String>{
  let mut u=format!("{}/catalog/{}/{}.json",base(manifest_url)?,enc(kind),enc(id));
  if let Some(q)=search.filter(|q|!q.is_empty()){u=format!("{}/catalog/{}/{}/search={}.json",base(manifest_url)?,enc(kind),enc(id),enc(q));}Ok(u)}
pub fn meta_url(manifest_url:&str,kind:&str,id:&str)->Result<String,String>{
  Ok(format!("{}/meta/{}/{}.json",base(manifest_url)?,enc(kind),enc(id)))}
pub fn stream_url(manifest_url:&str,kind:&str,id:&str)->Result<String,String>{
  Ok(format!("{}/stream/{}/{}.json",base(manifest_url)?,enc(kind),enc(id)))}
pub fn subtitles_url(manifest_url:&str,kind:&str,id:&str)->Result<String,String>{
  Ok(format!("{}/subtitles/{}/{}.json",base(manifest_url)?,enc(kind),enc(id)))}

#[derive(Debug,Clone,Serialize,Deserialize,PartialEq)]
pub struct Subtitle{pub id:String,pub url:String,pub lang:String}
pub fn pick_subtitle<'a>(subs:&'a[Subtitle],preferred:&[&str])->Option<&'a Subtitle>{
  for p in preferred{if let Some(s)=subs.iter().find(|s|s.lang.eq_ignore_ascii_case(p)){return Some(s)}}
  subs.first()}

#[derive(Debug,Clone,Serialize,Deserialize,PartialEq)]
pub struct Progress{pub item_id:String,pub position_secs:f64,pub duration_secs:f64,pub updated_at:i64}
impl Progress{pub fn fraction(&self)->f64{if self.duration_secs<=0.0{0.0}else{(self.position_secs/self.duration_secs).clamp(0.0,1.0)}}
 pub fn finished(&self)->bool{self.fraction()>=0.95}}

#[derive(Debug,Default,Clone,Serialize,Deserialize)]
pub struct Library{pub favorites:BTreeMap<String,MediaItem>,pub progress:BTreeMap<String,Progress>}
impl Library{
 pub fn toggle_favorite(&mut self,item:MediaItem)->bool{
   if self.favorites.remove(&item.id).is_some(){false}else{self.favorites.insert(item.id.clone(),item);true}}
 pub fn save_progress(&mut self,p:Progress){self.progress.insert(p.item_id.clone(),p);}
 /// Continue-watching: unfinished, most recent first.
 pub fn continue_watching(&self)->Vec<&Progress>{
   let mut v:Vec<_>=self.progress.values().filter(|p|!p.finished()&&p.position_secs>5.0).collect();
   v.sort_by_key(|p|std::cmp::Reverse(p.updated_at));v}
 pub fn search<'a>(&'a self,items:&'a[MediaItem],query:&str)->Vec<&'a MediaItem>{
   let q=query.to_lowercase();items.iter().filter(|i|q.is_empty()||i.name.to_lowercase().contains(&q)).collect()}
}

/// FFI: JSON in/out for the Swift shell. Returns malloc'd C string; free with songphim_free.
#[no_mangle] pub extern "C" fn songphim_pick_subtitle(json:*const std::ffi::c_char)->*mut std::ffi::c_char{
  let out=(||->Result<String,String>{
    let s=unsafe{std::ffi::CStr::from_ptr(json)}.to_str().map_err(|e|e.to_string())?;
    let subs:Vec<Subtitle>=serde_json::from_str(s).map_err(|e|e.to_string())?;
    Ok(serde_json::to_string(&pick_subtitle(&subs,&["vi","vie","en","eng"])).unwrap())})();
  let txt=out.unwrap_or_else(|e|format!("{{\"error\":{:?}}}",e));
  std::ffi::CString::new(txt).unwrap().into_raw()}
#[no_mangle] pub extern "C" fn songphim_free(p:*mut std::ffi::c_char){
  if !p.is_null(){unsafe{drop(std::ffi::CString::from_raw(p));}}}

#[cfg(test)] mod tests{use super::*;
 #[test] fn manifest_and_urls(){
  let m=parse_manifest(r#"{"id":"a.b","name":"X","version":"1","resources":["catalog"],"types":["movie"],"catalogs":[{"type":"movie","id":"top"}]}"#).unwrap();
  assert_eq!(m.catalogs[0].id,"top");
  assert_eq!(catalog_url("https://x.example/manifest.json","movie","top",None).unwrap(),"https://x.example/catalog/movie/top.json");
  assert!(catalog_url("http://x.example/manifest.json","movie","top",None).is_err());
  assert_eq!(stream_url("https://x.example/","series","tt1:1:2").unwrap(),"https://x.example/stream/series/tt1:1:2.json");}
 #[test] fn subtitle_prefers_vietnamese(){
  let subs=vec![Subtitle{id:"1".into(),url:"u1".into(),lang:"en".into()},Subtitle{id:"2".into(),url:"u2".into(),lang:"vi".into()}];
  assert_eq!(pick_subtitle(&subs,&["vi","en"]).unwrap().id,"2");}
 #[test] fn resume_and_continue(){
  let mut lib=Library::default();
  lib.save_progress(Progress{item_id:"a".into(),position_secs:600.0,duration_secs:3600.0,updated_at:10});
  lib.save_progress(Progress{item_id:"b".into(),position_secs:3590.0,duration_secs:3600.0,updated_at:20});
  let cw=lib.continue_watching();assert_eq!(cw.len(),1);assert_eq!(cw[0].item_id,"a");}}
