set -x
printf '<?xml version="1.0"?><plist version="1.0"><dict/></plist>' > preview/none.entitlements
python3 - <<'P'
p='App/AppModel.swift'; s=open(p).read()
s=s.replace("    func startPolling() {\n","    func startPolling() {\n        if ProcessInfo.processInfo.environment[\"SHOT\"] != nil { return }\n",1)
s=s.replace("        startPolling()\n    }\n","        startPolling()\n        if ProcessInfo.processInfo.environment[\"SHOT\"] == \"detail\", let i = instances.first { navigation.open(.downloads, instance: i.id) }\n    }\n",1)
open(p,'w').write(s)
p='App/StacknDashApp.swift'; s=open(p).read()
s=s.replace("        .defaultLaunchBehavior(model.launchesIntoSetup ? .suppressed : .automatic)","        .defaultLaunchBehavior(.presented)\n        .restorationBehavior(.disabled)\n        .defaultSize(width: Double(ProcessInfo.processInfo.environment[\"W\"] ?? \"1200\")!, height: 720)",1)
open(p,'w').write(s)
p='App/InstancesView.swift'; s=open(p).read()
s=s.replace("        content.background {\n            if reduceTransparency","        if ProcessInfo.processInfo.environment[\"GLASS\"] == \"native\" { content.glassEffect(.clear, in: shape) } else { content.background {\n            if reduceTransparency",1)
s=s.replace("lineWidth: 1)\n            }\n        }\n    }","lineWidth: 1)\n            }\n        }\n        }\n    }",1)
s=s.replace("    func body(content: Content) -> some View {\n        if Proc","    @ViewBuilder func body(content: Content) -> some View {\n        if Proc",1)
open(p,'w').write(s)
P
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
shot native home 1200 NO false native
shot nativedark home 1200 NO true native
shot hand home 1200 NO false hand
shot handdark home 1200 NO true hand
