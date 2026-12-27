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
mkdir -p preview/out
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


one(){ # label, launch method
  if [ $2 = open ]; then open --env SHOT=home --env W=1200 .build/xcode/Build/Products/Debug/StacknDash.app; else SHOT=home W=1200 $B -sidebarHidden NO >/dev/null 2>&1 & fi
  sleep 6; screencapture -x -t jpg /tmp/x.jpg; z=$(stat -f %z /tmp/x.jpg); [ $z -gt 110000 ] && r=WINDOW || r=NONE
  echo "PROBE $V $1 $2 $r $z"
  if [ $3 = quit ]; then osascript -e 'tell application "StacknDash" to quit'; else pkill -x StacknDash; fi; sleep 2; }
[ "$V" = nokomodo ] && export NOKOMODO=1
python3 preview/seed.py
one first direct kill; one afterkill direct kill; one afterkill open quit; one afterquit open quit; one afterquit open quit; one afterquit direct kill
