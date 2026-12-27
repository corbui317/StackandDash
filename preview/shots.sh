set -x
printf '<?xml version="1.0"?><plist version="1.0"><dict/></plist>' > preview/none.entitlements
python3 - <<'P'
p='App/AppModel.swift'; s=open(p).read()
s=s.replace("    func startPolling() {\n","    func startPolling() {\n        if ProcessInfo.processInfo.environment[\"SHOT\"] != nil { return }\n",1)
s=s.replace("        startPolling()\n    }\n","        startPolling()\n        if ProcessInfo.processInfo.environment[\"SHOT\"] == \"detail\", let i = instances.first { navigation.open(.downloads, instance: i.id) }\n        if let v = ProcessInfo.processInfo.environment[\"SHOT\"] { if v == \"board\" { navigation.select(.board) } else if let p = SidebarItem(rawValue: v) { navigation.select(.page(p)) } }\n    }\n",1)
open(p,'w').write(s)
p='App/StacknDashApp.swift'; s=open(p).read()
s=s.replace("        .defaultLaunchBehavior(model.launchesIntoSetup ? .suppressed : .automatic)","        .defaultLaunchBehavior(.presented)\n        .restorationBehavior(.disabled)\n        .defaultSize(width: Double(ProcessInfo.processInfo.environment[\"W\"] ?? \"1200\")!, height: 720)",1)
open(p,'w').write(s)
p='App/Health.swift'; s=open(p).read()
k='        .labeledContentStyle(SpreadLabeledContentStyle())'
assert k in s
s=s.replace(k,k+'\n        .defaultScrollAnchor(ProcessInfo.processInfo.environment["GLASS"] == "bottom" ? .bottom : .top)',1); open(p,'w').write(s)
p='App/RootView.swift'; s=open(p).read()
assert 'var adding: AddStep?' in s
s=s.replace('var adding: AddStep?','var adding: AddStep? = ProcessInfo.processInfo.environment["SHOT"] == "add" ? .panel : nil')
open(p,'w').write(s)
P
if [ "$V" = nodark ]; then sed -i '' 's/^        .preferredColorScheme(.dark)$//' App/RootView.swift; fi
if [ "$V" = old ]; then git checkout -q origin/pre -- App 2>/dev/null || true; fi
git diff --stat
xcodebuild -quiet -project StacknDash.xcodeproj -scheme StacknDash -configuration Debug -derivedDataPath .build/xcode CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual CODE_SIGN_ENTITLEMENTS="$PWD/preview/none.entitlements" build || exit 1
B=.build/xcode/Build/Products/Debug/StacknDash.app/Contents/MacOS/StacknDash
shot(){ # name mode width sidebarHidden dark
  rm -rf ~/Library/Preferences/com.corbui317.stackanddash.plist; killall cfprefsd
  python3 preview/seed.py
  defaults write com.corbui317.stackanddash sidebarHidden -bool $4
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $5"
  SHOT=$2 W=$3 GLASS=$6 $B -sidebarHidden $4 > preview/out/$1.log 2>&1 & P=$!
  sleep 7; osascript -e 'tell application "StacknDash" to activate'; sleep 2
  screencapture -x -t jpg preview/out/$1.jpg; kill $P; sleep 2; }

osascript -e 'tell application "System Events" to tell every desktop to set picture to "/System/Library/Desktop Pictures/Solid Colors/Silver.png"'
defaults read com.apple.universalaccess
sudo defaults write com.apple.universalaccess reduceTransparency -bool false
defaults write com.apple.universalaccess reduceTransparency -bool false
sudo defaults write /Users/runner/Library/Preferences/com.apple.universalaccess.plist reduceTransparency -bool false; sudo chown runner /Users/runner/Library/Preferences/com.apple.universalaccess.plist
killall cfprefsd; sleep 1; defaults read com.apple.universalaccess; killall Dock SystemUIServer ControlCenter universalaccessd; sleep 3
swift -e 'import AppKit; print("REDUCE", NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency)'




mkdir -p preview/out
A=.build/xcode/Build/Products/Debug/StacknDash.app
mac(){ osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $1"; sleep 1; }
start(){ open --env SHOT=$1 --env W=1200 --env GLASS=x $A; sleep 6; }
snap(){ screencapture -x -t jpg preview/out/$1.jpg; echo "PROBE $1 $(stat -f %z preview/out/$1.jpg)"; }
stop(){ osascript -e 'tell application "StacknDash" to quit'; sleep 1; pkill -x StacknDash; sleep 2; }
SE='tell application "System Events" to tell process "StacknDash"'
export N=5

cat > /tmp/c.swift <<'O'
import CoreGraphics; import Foundation
let p = CGPoint(x: Double(CommandLine.arguments[1])!, y: Double(CommandLine.arguments[2])!)
for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)!.post(tap: .cghidEventTap); usleep(150000) }
O
swiftc -o /tmp/c /tmp/c.swift
saved(){ echo "PROBE saved $(python3 -c "import json,os;print(json.load(open(os.path.expanduser('~/Library/Application Support/board.json'))).get('theme'))")"; }
mac false; THEME=dark python3 preview/seed.py; start home
/tmp/c 1496 176; sleep 2; snap live-light; saved
/tmp/c 1496 176; sleep 2; snap live-dark; saved
/tmp/c 1496 176; sleep 1; stop; start home; snap relaunch-light; saved
/tmp/c 800 420; sleep 2; snap opened-by-click; stop
