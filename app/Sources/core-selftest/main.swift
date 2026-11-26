import Foundation
import FloodlightCore

// Swift Testing / XCTest don't run under Command Line Tools 26.6, so checks live here.
nonisolated(unsafe) var failures = 0

func check(_ condition: Bool, _ name: String) {
    if condition {
        print("PASS \(name)")
    } else {
        failures += 1
        print("FAIL \(name)")
    }
}

func app(_ title: String, keywords: [String] = []) -> Item {
    Item(id: "/Applications/\(title).app", title: title, kind: .app,
         path: "/Applications/\(title).app", keywords: keywords)
}

func pane(_ title: String, keywords: [String] = []) -> Item {
    Item(id: "pane:\(title)", title: title, kind: .settingsPane, path: "x-apple.systempreferences:\(title)",
         keywords: keywords)
}

let apps = [
    "Activity Monitor", "AirPort Utility", "App Store", "Calculator", "Calendar", "FaceTime", "Grok Bot",
    "iTerm", "Terminal", "Time Machine", "Voice Memos", "VoiceOver Utility", "Phone", "Photo Booth",
    "Photos", "Safari", "Notes", "Mail", "Migration Assistant", "Image Playground", "Apps", "Books",
    "Contacts", "\u{200E}WhatsApp", "Preview", "Rectangle",
].map { app($0) } + [app("Phone Companion", keywords: ["voicemail"]), app("TV", keywords: ["apple tv", "video"])]
let panes = [pane("Wi\u{2011}Fi", keywords: ["wifi", "wireless"]), pane("Bluetooth"), pane("Displays")]
let index = IndexSnapshot(apps + panes)

func top(_ q: String, _ frecency: Frecency = [:]) -> String? { search(q, in: index, frecency: frecency).first?.title }

// Names
check(top("whatsapp") == "\u{200E}WhatsApp", "invisible marks in a title don't block a match")
check(top("grokbot") == "Grok Bot", "no-space form finds a two-word name")
check(top("voicememos") == "Voice Memos", "no-space form of Voice Memos")
check(top("am") == "Activity Monitor", "initials find Activity Monitor")
check(search("am", in: IndexSnapshot([app("Audio MIDI Setup"), app("Activity Monitor")]), frecency: [:]).first?.title == "Activity Monitor", "full initials beat partial initials")
check(top("calculator") == "Calculator", "exact name is first")
check(top("Calculator") == "Calculator", "case doesn't matter")
check(top("wifi") == "Wi\u{2011}Fi", "wifi finds the Wi-Fi pane")
check(top("image playground") == "Image Playground", "Image Playground is listed")
check(top("apps") == "Apps", "apps finds the Apps app before App Store")

// Typos
check(top("calcualtor") == "Calculator", "transposition typo finds Calculator")
check(top("safri") == "Safari", "deletion typo finds Safari")
check(top("termnal") == "Terminal", "typo finds Terminal")
check(top("calcl") == "Calculator", "typo while still typing a prefix")
check(search("xq", in: index, frecency: [:]).isEmpty, "two letters with no match give no fuzzy results")
check(search("zzzzzz", in: index, frecency: [:]).isEmpty, "nonsense finds nothing")

// An app's own other names (bundle names) match like its title; keywords stay weak.
let chromeIndex = IndexSnapshot([
    Item(id: "/Applications/Google Chrome.app", title: "Google Chrome", kind: .app, path: "/Applications/Google Chrome.app", aliases: ["Chrome"]),
    Item(id: "/u/a/chrome", title: "chrome", kind: .folder, path: "/u/a/chrome"),
    Item(id: "/u/i/chrome.dmg", title: "chrome.dmg", kind: .file, path: "/u/i/chrome.dmg"),
    Item(id: "/Applications/Chrome Apps", title: "Chrome Apps", kind: .folder, path: "/Applications/Chrome Apps"),
])
check(search("chrome", in: chromeIndex, frecency: [:]).first?.title == "Google Chrome", "exact other name ties with exact file names; app first")
check(search("chro", in: chromeIndex, frecency: [:]).first?.title == "Google Chrome", "other-name prefix ranks with title prefixes; app first")

// Strength order
check(top("time") == "Time Machine", "word-start beats mid-word (Time Machine over FaceTime)")
check(top("term") == "Terminal", "word-start beats mid-word (Terminal over iTerm)")
check(top("voic") == "Voice Memos", "a name match beats a keyword match")
check(top("video") == "TV", "keywords still match when nothing else does")
check(search("time", in: index, frecency: [:]).contains { $0.title == "FaceTime" }, "mid-word matches are still listed")

// Invariant: a correct name never gets worse because of typo tolerance.
for item in apps {
    let q = item.title
    check(search(q, in: index, frecency: [:]).first == item, "exact name \(q) is #1")
}

// Invariant: exact full name is #1 regardless of frecency.
let notesID = apps.first { $0.title == "Notes" }!.id
let mailID = apps.first { $0.title == "Mail" }!.id
check(top("notes", [mailID: 1000]) == "Notes", "frecency can't beat an exact name")

// Frecency breaks ties within a class.
check(top("ca", [notesID: 0, apps.first { $0.title == "Calendar" }!.id: 5]) == "Calendar", "frecency orders equal matches")
check(top("ca") == "Calendar" || top("ca") == "Calculator", "ca gives Calendar or Calculator")

// App before settings pane only among equally strong matches.
let both = IndexSnapshot([app("Bluetooth File Exchange"), pane("Bluetooth")])
check(search("bluetooth", in: both, frecency: [:]).first?.kind == .settingsPane, "exact pane beats an app prefix")
let tied = IndexSnapshot([pane("Displays"), app("Displays")])
check(search("displays", in: tied, frecency: [:]).first?.kind == .app, "app first among equal matches")

// Determinism
check(search("c", in: index, frecency: [:]) == search("c", in: index, frecency: [:]), "same input, same output")
let shuffled = IndexSnapshot((apps + panes).reversed())
check(search("c", in: index, frecency: [:]) == search("c", in: shuffled, frecency: [:]), "input order doesn't change results")

// A limited search returns exactly the top of the full ranking.
for q in ["c", "ca", "a", "time", "voic", "s", "doc"] {
    for k in [1, 3, 20] {
        check(search(q, in: index, frecency: [:], limit: k) == Array(search(q, in: index, frecency: [:]).prefix(k)),
              "limit \(k) matches the full ranking for \(q)")
    }
}

let routes = [
    Item(id: "route:file", title: "Alpha Beta Project.txt", kind: .file, path: "/fixture/project.txt",
         keywords: ["reference archive"], aliases: ["Quick Atlas"]),
    Item(id: "route:folder", title: "Amber Harbor", kind: .folder, path: "/fixture/harbor",
         keywords: ["shared records"], aliases: ["Quiet Bay"]),
    Item(id: "route:unicode-a", title: "Cafe\u{301} Notes", kind: .folder, path: "/fixture/notes-a"),
    Item(id: "route:unicode-b", title: "Café Notes", kind: .folder, path: "/fixture/notes-b"),
    Item(id: "route:alphabetical-a", title: "Cáb", kind: .folder, path: "/fixture/cab"),
    Item(id: "route:alphabetical-b", title: "Cat", kind: .folder, path: "/fixture/cat"),
    Item(id: "route:characters", title: "東京 資料", kind: .file, path: "/fixture/characters.txt"),
]
let routeIndex = IndexSnapshot(routes)
func routeClass(_ query: String, _ id: String) -> MatchClass? {
    match(query, in: routeIndex).first { $0.item.id == id }?.matchClass
}
check(routeClass("abp", "route:file") == .initials, "file initials remain searchable")
check(routeClass("ah", "route:folder") == .initials, "folder initials remain searchable")
check(routeClass("al be", "route:file") == .titlePrefix, "multiword abbreviation starts at the title")
check(routeClass("be pr", "route:file") == .wordPrefix, "multiword abbreviation starts at a later word")
check(routeClass("alpha beta project.txt", "route:file") == .exactFull, "full filename extension is an exact match")
check(routeClass("alpha beta project.t", "route:file") == .titlePrefix, "partial filename extension stays a prefix")
check(routeClass("txt", "route:file") == .keyword, "file extension remains a keyword")
check(routeClass("quick atlas", "route:file") == .exactFull, "file alias remains an exact match")
check(routeClass("qui at", "route:file") == .titlePrefix, "file alias accepts multiword abbreviation")
check(routeClass("quiet bay", "route:folder") == .exactFull, "folder alias remains an exact match")
check(routeClass("atlas", "route:file") == nil, "a later alias word alone does not create a match")
check(routeClass("archive", "route:file") == .keyword, "later keyword words remain searchable")
check(routeClass("records", "route:folder") == .keyword, "folder keywords remain searchable")
check(routeClass("東資", "route:characters") == .initials, "initials preserve Unicode Characters")
check(Normalized("Cafe\u{301} Notes") == Normalized("CAFÉ NOTES"), "composed and decomposed accents normalize equally")
check(search("cafe notes", in: routeIndex, frecency: [:]).map(\.id) == ["route:unicode-a", "route:unicode-b"],
      "normalized names tie by item id")
check(Array(search("ca", in: routeIndex, frecency: [:]).prefix(2)).map(\.id) == ["route:alphabetical-a", "route:alphabetical-b"],
      "equal-length normalized names sort alphabetically")
let routeScores: Frecency = ["route:unicode-b": 42, "route:alphabetical-b": 100]
check(search("cafe notes", in: routeIndex, frecency: routeScores, limit: 1).first?.id == "route:unicode-b",
      "limited search uses nonempty frecency to break normalized-name ties")
for q in ["abp", "ah", "al be", "be pr", "alpha beta project.txt", "alpha beta project.t", "txt",
          "quick atlas", "qui at", "quiet bay", "atlas", "archive", "records", "東資", "cafe notes", "ca", "", "   "] {
    for scores in [Frecency(), routeScores] {
        let reference = search(q, in: routeIndex, frecency: scores)
        for limit in [-2, 0, 1, 3, 20] {
            check(search(q, in: routeIndex, frecency: scores, limit: limit) == Array(reference.prefix(max(0, limit))),
                  "route reference equality for \(q), limit \(limit), scored \(!scores.isEmpty)")
        }
    }
}

// The fast search equals the reference (full scan + full ranking) on a large synthetic index.
struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state &+= 0x9E3779B97F4A7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
}
var seeded = Seeded(state: 2026)
let syllables = ["ca", "lc", "ul", "at", "or", "te", "rm", "in", "al", "do", "cu", "me", "nt", "vo", "ic", "ma", "ps", "re", "ad", "x"]
let exts = ["txt", "md", "png", "js", "css", "pdf", ""]
var synthetic: [Item] = apps + panes + routes
for i in 0..<20_000 {
    let words = (0..<Int.random(in: 1...3, using: &seeded)).map { _ in
        (0..<Int.random(in: 1...3, using: &seeded)).map { _ in syllables.randomElement(using: &seeded)! }.joined()
    }
    let ext = exts.randomElement(using: &seeded)!
    let name = words.joined(separator: [" ", "-", "_"].randomElement(using: &seeded)!) + (ext.isEmpty ? "" : ".\(ext)")
    let isFolder = ext.isEmpty
    synthetic.append(Item(id: "/s/\(i)/\(name)", title: name, kind: isFolder ? .folder : .file, path: "/s/\(i)/\(name)"))
}
let big = IndexSnapshot(synthetic)
var probes = ["a", "c", "x", "ca", "ma", "te", "cal", "calc", "doc", "am", "voic", "term", "calcualtor", "safri", "termnal",
              "readme", "png", "calc.js", "do cu", "ca-lc", "image playground", "wifi", "zz", "Calculator", "TV"]
for item in (apps + panes).prefix(12) { let t = item.title.lowercased(); for n in 1...min(5, t.count) { probes.append(String(t.prefix(n))) } }
var fastMismatches = 0
for q in probes {
    for f in [Frecency(), [apps[3].id: 2.0, synthetic[500].id: 5.0]] {
        if search(q, in: big, frecency: f, limit: 20) != Array(search(q, in: big, frecency: f).prefix(20)) { fastMismatches += 1; print("  mismatch: \(q)") }
    }
}
check(fastMismatches == 0, "fast top-20 equals the reference on a 20k synthetic index (\(probes.count * 2) cases)")

// Index publication: only the newest build may replace the index.
var publisher = LatestOnly()
let older = publisher.begin(), newer = publisher.begin()
check(publisher.mayPublish(newer), "the newest build publishes")
check(!publisher.mayPublish(older), "an older build finishing last is dropped")

// Component boundaries
let candidates = match("ca", in: index)
let ranked = rank(candidates, frecency: [:])
check(Set(ranked) == Set(candidates.map(\.item)) && ranked.count == candidates.count, "ranking keeps exactly the matched items")
check(match("cal", in: index).map(\.item) == match("cal", in: index).map(\.item), "matching is stable")

// Diagnostics
let calc = apps.first { $0.title == "Calculator" }!
check(explain("calculator", target: calc.id, in: index, frecency: [:]).firstFailure == nil, "explain: found at #1")
check(explain("zzzz", target: calc.id, in: index, frecency: [:]).firstFailure == .notMatched, "explain: not matched")
check(explain("x", target: "missing", in: index, frecency: [:]).firstFailure == .notIndexed, "explain: not indexed")
check(explain("ca", target: calc.id, in: index, frecency: [:]).firstFailure == .rankedLow
      || top("ca") == "Calculator", "explain: ranked low")

// Discovery: apps
let root = FileManager.default.temporaryDirectory.appendingPathComponent("floodlight-selftest-\(ProcessInfo.processInfo.processIdentifier)")
func makeApp(_ rel: String, bundleName: String? = nil) {
    let contents = root.appendingPathComponent(rel).appendingPathComponent("Contents")
    try? FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
    var info: [String: Any] = ["CFBundleIdentifier": "test.\(rel.count)"]
    if let bundleName { info["CFBundleName"] = bundleName }
    (info as NSDictionary).write(to: contents.appendingPathComponent("Info.plist"), atomically: true)
}
makeApp("Foo.app", bundleName: "FooAlias")
makeApp("Vendor/Bar.app")
makeApp("Foo.app/Contents/Helpers/Inner.app")
makeApp("../elsewhere/Linked.app")
try? FileManager.default.createSymbolicLink(atPath: root.appendingPathComponent("Linked.app").path,
                                           withDestinationPath: "../elsewhere/Linked.app")
_ = lchflags(root.appendingPathComponent("Linked.app").path, UInt32(UF_HIDDEN))
makeApp(".Dot.app")
let found = AppSource(roots: [root]).items()
check(Set(found.map(\.title)) == ["Foo", "Bar", "Linked"], "apps found in nested folders and hidden-flagged symlinks (like Safari), not inside apps or dot-files")
check(found.allSatisfy { $0.kind == .app }, "discovered apps are apps")
check(search("fooalias", in: IndexSnapshot(found), frecency: [:]).first?.title == "Foo", "bundle name works as an alias")
check(AppSource(roots: [root.appendingPathComponent("missing")]).items().isEmpty, "missing root finds nothing")
try? FileManager.default.removeItem(at: root)

// Discovery: folders and files
let home = FileManager.default.temporaryDirectory.appendingPathComponent("floodlight-home-\(ProcessInfo.processInfo.processIdentifier)")
for dir in ["Code/web/node_modules/calcpkg", "Code/py/venv/lib", "Code/py/__pycache__", "Movies/Media.localized", "Documents/Vocals", "Documents/abc-101/inner", "Documents/jms-166", ".hidden/secretdir", "Library/Caches/cachedir"] {
    try? FileManager.default.createDirectory(at: home.appendingPathComponent(dir), withIntermediateDirectories: true)
}
FileManager.default.createFile(atPath: home.appendingPathComponent("Documents/jms-166/digit.txt").path, contents: Data())
let fsItems = FileSource(root: home).items()
let fsTitles = Set(fsItems.map(\.title))
check(fsTitles.isSuperset(of: ["abc-101", "inner", "jms-166", "digit.txt", "Documents"]), "folders and files under home are found")
check(fsTitles.isDisjoint(with: ["secretdir", "cachedir", ".hidden", "Library"]), "dot-folders and Library are skipped")
check(fsTitles.isDisjoint(with: ["node_modules", "calcpkg", "venv", "lib", "__pycache__"]) && fsTitles.contains("web"),
      "dependency and cache folders are skipped, their parents kept")
check(fsItems.first { $0.title == "abc-101" }?.kind == .folder && fsItems.first { $0.title == "digit.txt" }?.kind == .file, "kinds are folder and file")
let branches = FileSource(root: home).branches()
check(Set(branches.map(\.lastPathComponent)) == ["Documents", "Movies", "Code"], "branches are the top-level folders, without Library or dot-folders")
let docsOnly = FileSource(root: home).items(in: home.appendingPathComponent("Documents"))
check(docsOnly.contains { $0.title == "Documents" } && docsOnly.contains { $0.title == "abc-101" }
      && !docsOnly.contains { $0.title == "Media" }, "one branch is scanned on its own, including itself")
check(Set(branches.flatMap { FileSource(root: home).items(in: $0) }.map(\.id)) == Set(fsItems.map(\.id)),
      "the branches together find exactly what the whole scan finds")
let fsIndex = IndexSnapshot(fsItems + [app("Digital Color Meter")])
check(fsTitles.contains("Media") && !fsTitles.contains("Media.localized"), "folders show their display name")
check(search("cal", in: IndexSnapshot(fsItems), frecency: [:]).isEmpty, "no mid-word matches for folders and files")
check(search("abc101", in: fsIndex, frecency: [:]).first?.title == "abc-101", "folder found without its punctuation")
check(search("digit", in: fsIndex, frecency: [:]).first?.title == "digit.txt", "exact file name beats an app prefix")
check(search("digit.txt", in: fsIndex, frecency: [:]).first?.title == "digit.txt", "full file name with extension finds the file")
check(search("digit.t", in: fsIndex, frecency: [:]).first?.title == "digit.txt", "typing into the extension keeps the file")
check(search("digi", in: fsIndex, frecency: [:]).first?.title == "Digital Color Meter", "app first among equal prefixes")
check(parentFolder(of: fsItems.first { $0.title == "abc-101" }!) == home.appendingPathComponent("Documents").path, "rows know the parent folder")
try? FileManager.default.removeItem(at: home)

// Discovery: settings
let settings = SettingsSource.items()
check(settings.count >= 25 && settings.allSatisfy { $0.kind == .settingsPane && $0.path.hasPrefix("x-apple.systempreferences:") }, "settings panes have open URLs")
check(search("wifi", in: IndexSnapshot(settings), frecency: [:]).first?.title == "Wi\u{2011}Fi", "real pane list: wifi")
check(search("battery", in: IndexSnapshot(settings), frecency: [:]).first?.title == "Energy", "battery finds the Energy pane")

// Launch targets
check(launchTarget(for: app("Calculator")) == .application(URL(fileURLWithPath: "/Applications/Calculator.app")), "apps open as applications")
check(launchTarget(for: settings[0]) == .url(URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension")!), "panes open by URL")
check(launchTarget(for: Item(id: "bad", title: "Bad", kind: .settingsPane, path: "")) == nil, "a pane with no URL can't be opened")

// Launch results come from macOS, not from starting the request.
var launchResult: Bool?
Launcher.open(app("No Such App \(ProcessInfo.processInfo.processIdentifier)")) { launchResult = $0 }
let launchDeadline = Date().addingTimeInterval(10)
while launchResult == nil, Date() < launchDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
check(launchResult == false, "a missing app reports a failed launch")
var fileResult: Bool?
Launcher.open(Item(id: "gone", title: "gone.txt", kind: .file, path: "/tmp/floodlight-gone-\(ProcessInfo.processInfo.processIdentifier).txt")) { fileResult = $0 }
check(fileResult == false, "a file that no longer exists reports failure without asking Finder")

if failures > 0 {
    print("\(failures) FAILED")
    exit(1)
}
print("ALL PASSED")
