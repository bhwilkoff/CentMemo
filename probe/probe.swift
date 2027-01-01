import AppKit
import WebKit
func read(_ p: String) -> String { try! String(contentsOfFile: p, encoding: .utf8) }
let html = """
<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:">
<style>\(read("css/story-page.css"))
html, body { margin: 0; min-height: 100%; } body { display: flex; min-height: 100vh; } #page { flex: 1; min-width: 0; --sp-display: ui-serif, Georgia, serif; }</style></head>
<body><main id="page" class="sp"></main><script>\(read("js/money/story-page.js"))</script></body></html>
"""
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let parent = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 900, height: 650), styleMask: [.titled], backing: .buffered, defer: false)
let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 700, height: 500))
sheet.contentView!.addSubview(web)
func capture(_ a: [String]) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = a; try! p.run(); p.waitUntilExit() }
func report(_ tag: String, _ then: @escaping () -> Void) {
    web.evaluateJavaScript("typeof CentStory + ' html=' + document.getElementById('page').innerHTML.length + ' vis=' + document.visibilityState") { r, e in
        print(tag, r ?? "nil", e?.localizedDescription ?? "", "parentVisible", parent.occlusionState.contains(.visible), "sheetVisible", sheet.occlusionState.contains(.visible), "active", app.isActive)
        capture(["-x", "-o", "-l\(parent.windowNumber)", "out/\(tag)-parent.png"])
        capture(["-x", "out/\(tag)-screen.png"])
        web.takeSnapshot(with: nil) { img, err in
            if let t = img?.tiffRepresentation, let b = NSBitmapImageRep(data: t), let d = b.representation(using: .png, properties: [:]) { try! d.write(to: URL(fileURLWithPath: "out/\(tag)-snapshot.png")) } else { print(tag, "snapshot failed", err?.localizedDescription ?? "") }
            then()
        }
    }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
    parent.makeKeyAndOrderFront(nil)
    parent.beginSheet(sheet) { _ in }
    web.loadHTMLString(html, baseURL: nil)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 9) {
    web.evaluateJavaScript("CentStory.render(document.getElementById('page'), {kind:'memo', theme:{name:'Time with my kids'}, from:null, items:[{memo:'First cold day of the year.', place:'Denver Zoo', when:'2026-06-10', mark:null}], design:{color:'sky', paper:'bold', pencil:'underline', lead:'memory', place:true, when:true, theme:true, cover:true, lines:true, mems:true}, pictures:[], looks:[]}, {pictures: []}); null") { _, e in
        print("render", e?.localizedDescription ?? "ok")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            report("asis") {
                app.activate(); parent.orderFrontRegardless()
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) { report("front") { exit(0) } }
            }
        }
    }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 60) { print("timeout"); exit(1) }
app.run()
