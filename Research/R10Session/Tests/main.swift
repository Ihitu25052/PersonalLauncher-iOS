import Foundation
var s = PLSessionState()
precondition(s.selected == nil && s.mounted.isEmpty)
s.select(.translate); precondition(s.selected == .translate && s.mounted == [.translate])
s.select(.tethercam); precondition(s.selected == .tethercam && s.mounted == [.translate,.tethercam])
s.showMenu(); precondition(s.selected == nil && s.mounted.count == 2)
for _ in 0..<100 { s.select(.translate); s.select(.tethercam); precondition(s.mounted.count == 2) }
for (url,expected) in [("pllauncher-session://open/translate",PLSession.translate),("pllauncher-session://open/tethercam",PLSession.tethercam)] { precondition(PLSessionState.route(URL(string:url)!) == expected) }
for url in ["pllauncher-r9://open/translate","pllauncher-session://open/unknown","pllauncher-session://open/translate?q=x","pllauncher-session://other/translate"] { precondition(PLSessionState.route(URL(string:url)!) == nil) }
print("PASS session routing and retained mount model (100 cycles)")
