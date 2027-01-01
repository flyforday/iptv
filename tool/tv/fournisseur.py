"""Faux fournisseur Xtream pour les essais : catalogue inventé, aucun vrai code.

    python3 tool/tv/fournisseur.py <dossier des vidéos> [port]

Identifiant et mot de passe : demo / demo.
"""
import base64
import http.server
import json
import os
import re
import sys
import time
import urllib.parse

VIDEOS = sys.argv[1]
PORT = int(sys.argv[2]) if len(sys.argv) > 2 else 8080
HERE = os.path.dirname(os.path.abspath(__file__))
IMAGES = os.path.join(HERE, "..", "..", "test", "screenshots", "images")
BASE = f"http://10.0.2.2:{PORT}"

TITLES = [
    "Marée Haute", "Les Ombres du Nord", "Néon", "La Dernière Course", "Horizon",
    "Le Jardin Secret", "Sous la Glace", "Brûlant", "Altitude", "Minuit à Lisbonne",
    "Les Gardiens", "Cœur Sauvage", "Orbite", "La Promesse", "Vertige", "Écho",
]
CHANNELS = ["Info 24", "Sport+", "Ciné Max", "Kids", "Doc", "Musique", "Nature", "Cuisine"]
ARCHIVE = [7, 7, 0, 1, 7, 0, 3, 0]
PROGRAMS = ["Le Journal", "Grand Format", "Midi Cuisine", "Marée Haute", "La Dernière Course",
            "Les Chemins du Sud"]


def b64(text):
    return base64.b64encode(text.encode()).decode()


def cats(names):
    return [{"category_id": str(i + 1), "category_name": n, "parent_id": 0}
            for i, n in enumerate(names)]


def poster(i):
    return f"{BASE}/images/p{i % 16:02d}.jpg"


def movies():
    return [{"num": i, "name": TITLES[i % 16] + ("" if i < 16 else f" {i // 16 + 1}"),
             "stream_id": 100 + i, "stream_icon": poster(i), "rating": str(9 - i % 5),
             "rating_5based": 4, "category_id": str(i % 4 + 1), "container_extension": "mkv",
             "genre": "Aventure, Drame", "added": "1700000000"} for i in range(48)]


def series():
    return [{"num": i, "name": TITLES[(i + 5) % 16], "series_id": 500 + i, "cover": poster(i + 5),
             "plot": "Une enquêtrice revient dans son village.", "genre": "Policier",
             "releaseDate": "2025-03-01", "rating": "8", "rating_5based": 4,
             "backdrop_path": [f"{BASE}/images/backdrop.jpg"], "category_id": str(i % 2 + 1),
             "last_modified": "1700000000"} for i in range(16)]


def channels():
    return [{"num": i, "name": CHANNELS[i % 8] + ("" if i < 8 else f" {i // 8 + 1}"),
             "stream_id": 900 + i, "stream_icon": f"{BASE}/images/c{i % 8:02d}.png",
             "epg_channel_id": "", "category_id": str(i // 8 + 1),
             "tv_archive": 1 if ARCHIVE[i % 8] else 0,
             "tv_archive_duration": ARCHIVE[i % 8]} for i in range(24)]


def guide():
    hour = int(time.time()) // 3600 * 3600
    return {"epg_listings": [
        {"title": b64(PROGRAMS[h % 6]), "description": b64("Programme fictif."),
         "start_timestamp": str(hour + h * 3600), "stop_timestamp": str(hour + (h + 1) * 3600)}
        for h in range(-24 * 7, 24)]}


def answer(q):
    action = q.get("action")
    if action is None:
        return {"user_info": {"username": "demo", "password": "demo", "auth": 1,
                              "status": "Active", "exp_date": "1900000000", "is_trial": "0",
                              "active_cons": "0", "max_connections": "1", "message": "",
                              "created_at": "1700000000", "allowed_output_formats": ["ts"]},
                "server_info": {"url": "10.0.2.2", "port": str(PORT), "https_port": "",
                                "server_protocol": "http", "rtmp_port": "", "timezone": "UTC",
                                "timestamp_now": int(time.time()),
                                "time_now": time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime())}}
    if action == "get_live_categories":
        return cats(["Généralistes", "Sport", "Découverte"])
    if action == "get_vod_categories":
        return cats(["Nouveautés", "Comédie", "Action", "Famille"])
    if action == "get_series_categories":
        return cats(["Séries policières", "Séries drôles"])
    if action == "get_live_streams":
        return channels()
    if action == "get_vod_streams":
        return movies()
    if action == "get_series":
        return series()
    if action == "get_simple_data_table":
        return guide()
    if action == "get_vod_info":
        return {"info": {"plot": "Une pianiste rate son dernier train et traverse la ville avec "
                                 "un inconnu, jusqu’à l’aube.",
                         "director": "Inès Moreau", "cast": "Clara Diaz, Tomás Neves",
                         "releasedate": "2025-06-01", "genre": "Aventure, Drame",
                         "rating": "7.4", "backdrop_path": [f"{BASE}/images/backdrop.jpg"]},
                "movie_data": {}}
    if action == "get_series_info":
        sid = int(q.get("series_id", "500"))
        info = next((s for s in series() if s["series_id"] == sid), series()[0])
        return {"info": info,
                "seasons": [{"id": 1, "season_number": 1, "name": "Saison 1", "episode_count": 5,
                             "air_date": "2025-03-01", "overview": "", "cover": info["cover"],
                             "cover_big": info["cover"], "vote_average": 8}],
                "episodes": {"1": [
                    {"id": str(sid * 10 + e), "episode_num": e, "season": 1,
                     "title": f"Épisode {e}", "container_extension": "mkv", "added": "1700000000",
                     "custom_sid": "", "direct_source": "",
                     "info": {"duration": "00:10:00", "duration_secs": 600,
                              "plot": "Clara retrouve une piste.",
                              "movie_image": poster(e)}} for e in range(1, 6)]}}
    return []


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        print(fmt % args, flush=True)

    def do_GET(self):
        url = urllib.parse.urlparse(self.path)
        parts = url.path.strip("/").split("/")
        try:
            if parts[-1] == "player_api.php":
                q = dict(urllib.parse.parse_qsl(url.query))
                if (q.get("username"), q.get("password")) != ("demo", "demo"):
                    return self.reply(401, b"")
                return self.reply(200, json.dumps(answer(q)).encode(), "application/json")
            if parts[0] == "images" and re.fullmatch(r"[a-z0-9]+\.(jpg|png)", parts[1]):
                with open(os.path.join(IMAGES, parts[1]), "rb") as f:
                    return self.reply(200, f.read(), "image/jpeg")
            if parts[0] in ("movie", "series"):
                return self.file("film.mkv")
            if parts[0] == "timeshift":
                return self.file("replay.ts")
            if len(parts) == 3 and parts[2].isdigit():
                return self.live(int(parts[2]))
            self.reply(404, b"")
        except (BrokenPipeError, ConnectionResetError):
            self.close_connection = True

    def reply(self, code, body, kind="text/plain"):
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def file(self, name):
        path = os.path.join(VIDEOS, name)
        size = os.path.getsize(path)
        start, end = 0, size - 1
        m = re.match(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        if m:
            start = min(int(m[1]), size - 1)
            end = min(int(m[2]), size - 1) if m[2] else size - 1
        self.send_response(206 if m else 200)
        self.send_header("Content-Type", "video/mp2t" if name.endswith("ts") else "video/x-matroska")
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(end - start + 1))
        if m:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.end_headers()
        with open(path, "rb") as f:
            f.seek(start)
            left = end - start + 1
            while left > 0:
                chunk = f.read(min(65536, left))
                if not chunk:
                    break
                self.wfile.write(chunk)
                left -= len(chunk)

    def live(self, stream):
        """Direct : la vidéo arrive au rythme normal, sans longueur annoncée."""
        path = os.path.join(VIDEOS, f"direct{stream % 2}.ts")
        rate = os.path.getsize(path) / 600
        self.send_response(200)
        self.send_header("Content-Type", "video/mp2t")
        self.send_header("Connection", "close")
        self.end_headers()
        self.close_connection = True
        with open(path, "rb") as f:
            # Trois secondes d'avance, comme un vrai serveur.
            self.wfile.write(f.read(int(rate * 3)))
            while chunk := f.read(int(rate / 4)):
                self.wfile.write(chunk)
                time.sleep(0.24)


http.server.ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
