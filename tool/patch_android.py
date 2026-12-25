"""Passt das von `flutter create` erzeugte Android-Projekt für Krümelzeit an.

- App-Name, Icons, Status-Icon
- Berechtigungen und Empfänger für Erinnerungen (flutter_local_notifications)
- Desugaring, feste Signatur (damit Updates über die alte App installiert werden können)
"""
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP = os.path.join(ROOT, "android", "app")
MANIFEST = os.path.join(APP, "src", "main", "AndroidManifest.xml")
RES = os.path.join(APP, "src", "main", "res")
GRADLE = os.path.join(APP, "build.gradle.kts")
ICONS = os.path.join(ROOT, "tool", "icons")


def fail(msg):
    print("FEHLER:", msg)
    sys.exit(1)


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def write(p, s):
    with open(p, "w", encoding="utf-8") as f:
        f.write(s)


def patch_manifest():
    m = read(MANIFEST)
    if "ScheduledNotificationReceiver" in m:
        print("Manifest schon angepasst")
        return
    m = re.sub(r'android:label="[^"]*"', 'android:label="Krümelzeit"', m, count=1)
    perms = "\n".join(
        f'    <uses-permission android:name="android.permission.{p}"/>'
        for p in [
            "INTERNET",
            "POST_NOTIFICATIONS",
            "SCHEDULE_EXACT_ALARM",
            "USE_EXACT_ALARM",
            "RECEIVE_BOOT_COMPLETED",
            "VIBRATE",
            "REQUEST_INSTALL_PACKAGES",
            "USE_FULL_SCREEN_INTENT",
            "WAKE_LOCK",
        ]
    )
    if "<application" not in m:
        fail("<application> nicht gefunden")
    # Kalender-App öffnen dürfen (Android 11+)
    cal = ('<intent>\n'
           '            <action android:name="android.intent.action.INSERT" />\n'
           '            <data android:mimeType="vnd.android.cursor.item/event" />\n'
           '        </intent>')
    if "<queries>" in m:
        m = m.replace("<queries>", "<queries>\n        " + cal, 1)
    else:
        m = m.replace("<application", "<queries>\n        " + cal + "\n    </queries>\n    <application", 1)
    m = m.replace("<application", perms + "\n    <application", 1)
    if 'android:name=".MainActivity"' not in m:
        fail("MainActivity nicht gefunden")
    m = m.replace(
        'android:name=".MainActivity"',
        'android:name=".MainActivity"\n            android:showWhenLocked="true"\n            android:turnScreenOn="true"',
        1,
    )
    receivers = """
        <provider
            android:name="sk.fourq.otaupdate.OtaUpdateFileProvider"
            android:authorities="${applicationId}.ota_update_provider"
            android:exported="false"
            android:grantUriPermissions="true">
            <meta-data
                android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/filepaths" />
        </provider>
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
    </application>"""
    if "</application>" not in m:
        fail("</application> nicht gefunden")
    m = m.replace("</application>", receivers.lstrip("\n"), 1)
    write(MANIFEST, m)
    print("Manifest angepasst")


def patch_gradle():
    if not os.path.exists(GRADLE):
        fail("android/app/build.gradle.kts nicht gefunden (ältere Flutter-Vorlage?)")
    g = read(GRADLE)
    if "isCoreLibraryDesugaringEnabled" not in g:
        if "compileOptions {" not in g:
            fail("compileOptions nicht gefunden")
        g = g.replace(
            "compileOptions {",
            "compileOptions {\n        isCoreLibraryDesugaringEnabled = true",
            1,
        )
        g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    if 'create("fgs")' not in g:
        if "buildTypes {" not in g:
            fail("buildTypes nicht gefunden")
        signing = """signingConfigs {
        create("fgs") {
            storeFile = file("../../tool/kruemelzeit.jks")
            storePassword = "kruemelzeit"
            keyAlias = "kruemelzeit"
            keyPassword = "kruemelzeit"
        }
    }

    buildTypes {"""
        g = g.replace("buildTypes {", signing, 1)
        old = 'signingConfig = signingConfigs.getByName("debug")'
        if old not in g:
            fail("Signatur-Zeile nicht gefunden")
        g = g.replace(
            old,
            'signingConfig = signingConfigs.getByName("fgs")\n'
            "            isMinifyEnabled = false\n"
            "            isShrinkResources = false",
            1,
        )
    write(GRADLE, g)
    print("build.gradle.kts angepasst")


def copy_icons():
    n = 0
    for d in os.listdir(ICONS):
        src = os.path.join(ICONS, d)
        if not os.path.isdir(src):
            continue
        dst = os.path.join(RES, d)
        os.makedirs(dst, exist_ok=True)
        for f in os.listdir(src):
            shutil.copy(os.path.join(src, f), os.path.join(dst, f))
            n += 1
    xml = os.path.join(RES, "xml")
    os.makedirs(xml, exist_ok=True)
    write(
        os.path.join(xml, "filepaths.xml"),
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<paths>\n'
        '    <files-path name="internal_apk_storage" path="ota_update/" />\n'
        '    <external-files-path name="external_apk_storage" path="." />\n'
        '    <cache-path name="cache_apk_storage" path="." />\n'
        '</paths>\n',
    )
    raw = os.path.join(RES, "raw")
    os.makedirs(raw, exist_ok=True)
    write(
        os.path.join(raw, "keep.xml"),
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<resources xmlns:tools="http://schemas.android.com/tools" '
        'tools:keep="@drawable/ic_stat_baby" />\n',
    )
    print(f"{n} Icons kopiert")


if __name__ == "__main__":
    if not os.path.exists(MANIFEST):
        fail("Erst `flutter create --platforms=android .` ausführen")
    patch_manifest()
    patch_gradle()
    copy_icons()
    print("Fertig ✓")
