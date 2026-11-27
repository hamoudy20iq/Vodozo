#!/data/data/com.termux/files/usr/bin/bash
# تثبيت المتطلبات مرة وحدة فقط
set -e
pkg update -y
pkg install -y python ffmpeg
pip install -U yt-dlp
echo ""
echo "تم التثبيت. شغّل الخادم بالأمر:  bash start.sh"
