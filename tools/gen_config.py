#!/usr/bin/env python3
"""يولّد lib/firebase_options.dart و lib/config.dart من ملفات config/ أثناء البناء."""
import json
import os

ROOT = os.environ.get("VODOZO_ROOT") or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACKAGE = "com.vodozo.vodozo"


def load(rel):
    try:
        with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
            return json.load(f)
    except Exception as e:  # noqa: BLE001
        print(f"[gen_config] تخطي {rel}: {e}")
        return None


def q(s):
    s = str(s).replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$")
    return "'" + s + "'"


opts = {"apiKey": "", "appId": "", "messagingSenderId": "", "projectId": "", "storageBucket": ""}
fb_ok = False
gs = load("config/google-services.json")
if gs:
    try:
        info = gs["project_info"]
        clients = gs["client"]
        client = next(
            (c for c in clients
             if c.get("client_info", {}).get("android_client_info", {}).get("package_name") == PACKAGE),
            clients[0],
        )
        opts = {
            "apiKey": client["api_key"][0]["current_key"],
            "appId": client["client_info"]["mobilesdk_app_id"],
            "messagingSenderId": info["project_number"],
            "projectId": info["project_id"],
            "storageBucket": info.get("storage_bucket", ""),
        }
        fb_ok = bool(opts["apiKey"] and opts["appId"] and opts["projectId"])
    except Exception as e:  # noqa: BLE001
        print(f"[gen_config] google-services.json غير صالح: {e}")

cloud = load("config/cloudinary.json") or {}
cloud_name = str(cloud.get("cloud_name", "")).strip()
preset = str(cloud.get("upload_preset", "")).strip()
cl_ok = bool(cloud_name and preset and "YOUR" not in cloud_name.upper() and "YOUR" not in preset.upper())

lines = [
    "// مولَّد تلقائياً من config/google-services.json (لا تعدله يدوياً)",
    "import 'package:firebase_core/firebase_core.dart';",
    "",
    "class DefaultFirebaseOptions {",
    "  static const FirebaseOptions currentPlatform = FirebaseOptions(",
    f"    apiKey: {q(opts['apiKey'])},",
    f"    appId: {q(opts['appId'])},",
    f"    messagingSenderId: {q(opts['messagingSenderId'])},",
    f"    projectId: {q(opts['projectId'])},",
]
if opts["storageBucket"]:
    lines.append(f"    storageBucket: {q(opts['storageBucket'])},")
lines += ["  );", "}", ""]
with open(os.path.join(ROOT, "lib/firebase_options.dart"), "w", encoding="utf-8") as f:
    f.write("\n".join(lines))

with open(os.path.join(ROOT, "lib/config.dart"), "w", encoding="utf-8") as f:
    f.write(
        "// مولَّد تلقائياً من config/ (لا تعدله يدوياً)\n"
        f"const bool kFirebaseOk = {'true' if fb_ok else 'false'};\n"
        f"const bool kCloudinaryOk = {'true' if cl_ok else 'false'};\n"
        f"const String kCloudName = {q(cloud_name if cl_ok else '')};\n"
        f"const String kUploadPreset = {q(preset if cl_ok else '')};\n"
    )

print(f"[gen_config] Firebase: {'OK' if fb_ok else 'غير موجود'} | Cloudinary: {'OK' if cl_ok else 'غير مضبوط'}")
