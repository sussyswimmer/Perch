import Foundation
setvbuf(stdout, nil, _IONBF, 0)
var bad = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "ok  " : "FAIL", what); if !ok { bad += 1 } }
check(Globe.cities.count == 1211, "cities \(Globe.cities.count)")
check(Globe.cities.allSatisfy { TimeZone(identifier: $0.zone) != nil }, "zones known: missing \(Set(Globe.cities.filter { TimeZone(identifier: $0.zone) == nil }.map(\.zone)))")
print("dots", Globe.coarseDots.count, Globe.fineDots.count)
check(Globe.isLand(latitude: 48, longitude: 2) && !Globe.isLand(latitude: 0, longitude: -30), "land")
// every city: click exactly on it
var miss: [String] = []
for c in Globe.cities.prefix(300) { let p = Globe.place(latitude: c.latitude, longitude: c.longitude, reach: 1); if p.name != c.name { miss.append(c.name + ">" + p.name) } }
print("dense misses", miss.count, miss.prefix(8))
for c in Globe.cities { for cam in [GlobeCamera(latitude: c.latitude - 20, longitude: c.longitude + 35), GlobeCamera(latitude: 60, longitude: c.longitude - 10)] {
  let g = GlobePoint(latitude: c.latitude, longitude: c.longitude)
  if let q = cam.project(g), q.x*q.x+q.y*q.y < 0.9, let r = cam.place(x: q.x, y: q.y) {
    if Globe.distance(g, GlobePoint(latitude: r.latitude, longitude: r.longitude)) > 0.01 { bad += 1; print("FAIL roundtrip", c.name, r) } } } }
let agree = Globe.cities.filter { c in let z = Globe.zone(latitude: c.latitude, longitude: c.longitude); return (TimeZone(identifier: z.id)?.secondsFromGMT() ?? -2) == (TimeZone(identifier: c.zone)?.secondsFromGMT() ?? -1) }.count
print("grid agrees with exact zone:", agree, "/", Globe.cities.count)
for (la, lo) in [(16.0, 108.0), (46.0, 90.0), (0.0, -30.0), (-80.0, 10.0), (89.9, 0.0), (72.0, -40.0), (10.0, 179.9), (-10, -179.9)] { print(la, lo, Globe.place(latitude: la, longitude: lo, reach: 3).coded) }
for (la, lo) in [(0.0, 180.0), (0, -180), (-90, 0), (90, 0)] { check(TimeZone(identifier: Globe.zone(latitude: la, longitude: lo).id) != nil, "edge \(la) \(lo)") }
let old = WorldPlace.list("Asia/Tokyo,Europe/Paris,Nope/Nope,Asia/Kolkata,America/Sao_Paulo,Asia/Ho_Chi_Minh,Pacific/Honolulu,Asia/Dubai,Asia/Bangkok")
print(old.map(\.name)); check(old.count == 8, "old labels read")
check(WorldPlace.list(WorldPlace.label(old)) == old, "labels round trip")
let sea = Globe.place(latitude: 0, longitude: -30, reach: 3); check(WorldPlace.list(sea.coded) == [sea] && sea.timeZone.secondsFromGMT() == -7200, "sea \(sea.coded)")
print(Globe.search("sao", limit: 4).map(\.name), Globe.search("viet", limit: 4).map(\.name), Globe.search("york", limit: 4).map(\.name), Globe.search("ha", limit: 4).map(\.name))
let noon = ISO8601DateFormatter().date(from: "2026-12-24T12:00:00Z")!
check(Globe.isDay(old[1], at: noon) && !Globe.isDay(old[0], at: noon), "Paris day, Tokyo night at 12 UTC in December")
print(bad == 0 ? "ALL PASS" : "\(bad) FAILED")
