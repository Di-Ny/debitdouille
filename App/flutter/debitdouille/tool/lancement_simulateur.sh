#!/bin/bash
# Lance l'app construite pour le simulateur (build/ios/iphonesimulator/Runner.app)
# dans le simulateur iPhone du runtime iOS le plus récent, puis vérifie qu'elle
# tourne encore 30 s plus tard.
# Usage : tool/lancement_simulateur.sh <dossier_de_sortie>
# Sortie : capture d'écran, journal système de l'app, rapports de plantage.
# Code retour : 0 si l'app tourne encore, 1 si elle a planté.
SORTIE=${1:-lancement}
mkdir -p "$SORTIE"
APP=build/ios/iphonesimulator/Runner.app
BID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist")
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
d = json.load(sys.stdin)["devices"]
ios = [(tuple(int(x) for x in re.findall(r"iOS-(\d+)-(\d+)", k)[0]), k) for k in d if "iOS" in k and d[k]]
k = max(ios)[1]
print("Runtime :", k, file=sys.stderr)
print([x for x in d[k] if x["name"].startswith("iPhone")][0]["udid"])')
echo "Simulateur $UDID, app $BID"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl terminate "$UDID" "$BID" 2>/dev/null || true
xcrun simctl uninstall "$UDID" "$BID" 2>/dev/null || true
rm -f ~/Library/Logs/DiagnosticReports/Runner*.ips
xcrun simctl install "$UDID" "$APP"
LANCE=$(xcrun simctl launch "$UDID" "$BID"); echo "$LANCE"
PID=${LANCE##*: }
sleep 30
# Le simulateur iOS 27 expose deux écrans : sans --display, la capture échoue.
xcrun simctl io "$UDID" screenshot --display=1 "$SORTIE/ecran.png" 2>/dev/null \
  || xcrun simctl io "$UDID" screenshot "$SORTIE/ecran.png" || true
xcrun simctl spawn "$UDID" log show --last 2m --style compact --predicate 'process == "Runner"' > "$SORTIE/journal.txt" 2>&1 || true
cp ~/Library/Logs/DiagnosticReports/Runner*.ips "$SORTIE/" 2>/dev/null || true
if [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null; then
  echo "RÉSULTAT : l'app tourne toujours après 30 s"
  exit 0
fi
echo "RÉSULTAT : PLANTAGE au lancement"
grep -iE "scene|terminat|assert|exception" "$SORTIE/journal.txt" | tail -30
exit 1
