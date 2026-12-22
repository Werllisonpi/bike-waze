#!/usr/bin/env bash
# Gera a pasta android/ e aplica permissões, nome e Android mínimo (10 = API 29).
set -euo pipefail
cd "$(dirname "$0")/.."

flutter create --platforms=android --org br.com.bikewaze --project-name bike_waze .

M=android/app/src/main/AndroidManifest.xml
if ! grep -q ACCESS_FINE_LOCATION "$M"; then
  sed -i.bak 's|<application|<uses-permission android:name="android.permission.INTERNET"/>\
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>\
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>\
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>\
    <application|' "$M"
fi
# Permite que outros apps abram endereços no Bike Waze
if ! grep -q 'android:scheme="geo"' "$M"; then
  sed -i.bak 's|</activity>|\
            <meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>\
            <intent-filter>\
                <action android:name="android.intent.action.VIEW"/>\
                <category android:name="android.intent.category.DEFAULT"/>\
                <category android:name="android.intent.category.BROWSABLE"/>\
                <data android:scheme="geo"/>\
            </intent-filter>\
            <intent-filter>\
                <action android:name="android.intent.action.VIEW"/>\
                <category android:name="android.intent.category.DEFAULT"/>\
                <category android:name="android.intent.category.BROWSABLE"/>\
                <data android:scheme="google.navigation"/>\
            </intent-filter>\
        </activity>|' "$M"
fi
grep -q 'android:scheme="geo"' "$M" || { echo "Falha nos links de mapa"; exit 1; }
sed -i.bak 's|android:label="[^"]*"|android:label="Bike Waze"|' "$M"

G=android/app/build.gradle.kts
[ -f "$G" ] || G=android/app/build.gradle
sed -i.bak -E 's/(minSdk(Version)?[ =]+)flutter\.minSdkVersion/\129/' "$G"
rm -f "$M.bak" "$G.bak"

grep -q ACCESS_FINE_LOCATION "$M" || { echo "Falha no manifesto"; exit 1; }
grep -Eq 'minSdk(Version)?[ =]+29' "$G" || { echo "Falha ao definir minSdk 29"; exit 1; }
echo "Android preparado."
