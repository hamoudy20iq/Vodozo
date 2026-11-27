#!/data/data/com.termux/files/usr/bin/bash
# تشغيل خادم Vodozo. اتركه شغال وارجع لتطبيق Vodozo.
cd "$(dirname "$0")"
termux-wake-lock 2>/dev/null
echo "للإيقاف اضغط Ctrl+C"
python vodozo_server.py
