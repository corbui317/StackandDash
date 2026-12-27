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
assert '.glassEffect(.clear, in: shape)' in s
s=s.replace('.glassEffect(.clear, in: shape)','.modifier(Variant(shape: shape))')
s+='''
struct Variant: ViewModifier {
    let shape: RoundedRectangle
    func body(content: Content) -> some View {
        switch ProcessInfo.processInfo.environment["GLASS"] ?? "clear" {
        case "regular": content.glassEffect(.regular, in: shape)
        case "white": content.glassEffect(.clear.tint(.white.opacity(0.35)), in: shape)
        case "plain": content.background(.white.opacity(0.22), in: shape).overlay(shape.strokeBorder(.white.opacity(0.6)))
        default: content.glassEffect(.clear, in: shape)
        }
    }
}
'''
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
shot home home 1200 NO false clear
shot regular home 1200 NO false regular
shot white home 1200 NO false white
shot plain home 1200 NO false plain
shot wide home 1500 YES false clear
shot detail detail 1200 NO false clear
