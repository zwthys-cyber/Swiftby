import hmac
import json
import os
import re
import subprocess
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlsplit
from xml.etree import ElementTree

STATE = Path("/state")
INCOMING = Path("/media/downloads/ed2k/incoming").resolve()
MOVIES = Path("/media/movies").resolve()
TOKEN = os.environ["ED2K_TOKEN"]
PASSWORD = os.environ["AMULE_PASSWORD"]
RADARR = os.environ["RADARR_URL"].rstrip("/")
RADARR_KEY = ElementTree.parse("/radarr/config.xml").findtext("ApiKey")
HASH = re.compile(r"[0-9a-f]{32}")
VIDEO = {".mkv", ".mp4", ".avi", ".mov", ".m4v", ".ts", ".webm", ".wmv", ".mpg", ".mpeg"}
LOCK = threading.Lock()


def radarr(path, body=None):
    request = urllib.request.Request(
        RADARR + "/api/v3/" + path,
        data=None if body is None else json.dumps(body).encode(),
        headers={"X-Api-Key": RADARR_KEY, "Content-Type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=10) as response:
        return json.load(response)


def mule(command):
    result = subprocess.run(
        ["amulecmd", "-h", "127.0.0.1", "-P", PASSWORD, "-c", command],
        capture_output=True, text=True, timeout=15, check=True,
        env={**os.environ, "LC_ALL": "C.UTF-8", "LANGUAGE": "en"},
    )
    if "connection failed" in result.stdout.lower():
        raise RuntimeError("aMule connection failed")
    return result.stdout


def save(job):
    path = STATE / (job["id"] + ".json")
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(job))
    temporary.replace(path)


def jobs():
    return [json.loads(path.read_text()) for path in sorted(STATE.glob("*.json"))]


def parse_link(link):
    if not isinstance(link, str) or len(link) > 4096 or any(ord(c) < 32 for c in link):
        raise ValueError("ED2K 链接无效")
    parts = link.split("|")
    if len(parts) < 6 or parts[0].lower() != "ed2k://" or parts[1].lower() != "file":
        raise ValueError("需要 ED2K 文件链接")
    _, _, raw_name, size, identifier, *_ = parts
    name = unquote(raw_name)
    identifier = identifier.lower()
    if (not HASH.fullmatch(identifier) or not re.fullmatch(r"[1-9][0-9]{0,14}", size)
            or "/" in name or "\\" in name or any(ord(c) < 32 for c in name)
            or Path(name).suffix.lower() not in VIDEO):
        raise ValueError("需要有效的 ED2K 视频链接")
    return identifier, name, int(size)


def destination_directory(movie_id, tmdb_id):
    record = radarr(f"movie/{movie_id}")
    if record["tmdbId"] != tmdb_id:
        raise ValueError("下载服务与 Swiftby 的电影记录不匹配")
    directory = Path(record["path"]).resolve()
    if directory == MOVIES or not directory.is_relative_to(MOVIES):
        raise ValueError("电影目录不在受支持的媒体库下")
    return directory


def standalone_path(job):
    name = job["name"]
    library = MOVIES / "ED2K"
    folder = library / job["id"]
    if (not HASH.fullmatch(job["id"]) or Path(name).name != name
            or folder.resolve() != folder):
        raise ValueError("下载目录或文件名无效")
    return folder / name


def import_file(job, marker):
    raw_path = marker.read_text().rstrip("\n")
    source = Path(raw_path).resolve()
    if source.parent != INCOMING or source.suffix.lower() not in VIDEO:
        raise ValueError("下载完成路径无效")
    movie_id = job.get("movieId")
    if movie_id is None:
        destination = standalone_path(job)
    else:
        destination = destination_directory(movie_id, job["tmdbId"]) / (job["id"] + source.suffix.lower())
    destination.parent.mkdir(parents=True, exist_ok=True)
    if not job.get("linked"):
        if not source.is_file() or source.stat().st_size != job["size"]:
            raise ValueError("完成文件大小不匹配")
        try:
            os.link(source, destination)
        except FileExistsError:
            if not destination.samefile(source):
                raise ValueError("入库目标已存在")
        job["linked"] = True
        save(job)
    listed = radarr(f"moviefile?movieId={movie_id}") if movie_id is not None else []
    if movie_id is None or any(item["relativePath"] == destination.name for item in listed):
        source.unlink(missing_ok=True)
        job["status"] = "下载完成，可在媒体库播放" if movie_id is None else "已入库"
        job["progress"] = 100
        save(job)
        marker.unlink(missing_ok=True)
        return
    if time.time() - job.get("scanRequested", 0) >= 60:
        radarr("command", {"name": "RescanMovie", "movieId": job["movieId"]})
        job["scanRequested"] = time.time()
    job["status"] = "已下载，正在入库"
    job["progress"] = 100


def download_metrics(lines):
    metrics = {}
    current = None
    for line in lines:
        header = re.match(r"\s*>\s*([0-9a-fA-F]{32})\s", line)
        if header:
            current = header.group(1).lower()
            continue
        completion = re.match(r"\s*>\s*\[([0-9]+(?:\.[0-9]+)?)%\]", line)
        if not current or not completion:
            continue
        rate = re.search(r" - ([0-9]+(?:\.[0-9]+)?) (bytes?/sec|kB/s|MB/s)\s*$", line)
        speed = 0
        if rate:
            factor = {"byte/sec": 1, "bytes/sec": 1, "kB/s": 1024, "MB/s": 1048576}
            speed = round(float(rate.group(1)) * factor[rate.group(2)])
        metrics[current] = (min(100, float(completion.group(1))), speed)
        current = None
    return metrics


def update():
    while True:
        try:
            try:
                downloads = mule("show dl").splitlines()
            except (OSError, RuntimeError, subprocess.SubprocessError) as error:
                print(f"aMule status: {error}", flush=True)
                downloads = []
            progress = download_metrics(downloads)
            with LOCK:
                for job in jobs():
                    if job["status"] in ("已入库", "下载完成，可在媒体库播放"):
                        continue
                    marker = STATE / (job["id"] + ".done")
                    try:
                        job["speedBytesPerSecond"] = None
                        job["etaSeconds"] = None
                        if marker.exists():
                            import_file(job, marker)
                        elif job["id"] in progress:
                            completed, speed = progress[job["id"]]
                            job["progress"] = completed
                            job["speedBytesPerSecond"] = speed
                            job["status"] = "下载中" if speed else "等待来源"
                            if speed and completed < 100:
                                remaining = job["size"] * (1 - completed / 100)
                                job["etaSeconds"] = max(1, round(remaining / speed))
                        save(job)
                    except (OSError, ValueError, KeyError) as error:
                        print(f"Import {job['id']}: {error}", flush=True)
                        job["status"] = "入库失败，等待重试"
                        save(job)
        except (OSError, RuntimeError, subprocess.SubprocessError) as error:
            print(f"aMule status: {error}", flush=True)
        time.sleep(10)


class Handler(BaseHTTPRequestHandler):
    def reply(self, code, value):
        body = value.encode() if isinstance(value, str) else json.dumps(value).encode()
        self.send_response(code)
        self.send_header("Content-Type", "text/plain; charset=utf-8" if isinstance(value, str) else "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def dispatch(self, method):
        if not hmac.compare_digest(self.headers.get("Authorization", "").encode(), ("Bearer " + TOKEN).encode()):
            self.reply(401, "访问令牌无效")
            return
        target = urlsplit(self.path)
        if target.path != "/jobs":
            self.reply(404, "接口不存在")
            return
        try:
            values = parse_qs(target.query)
            movie_id = int(values["movieId"][0]) if "movieId" in values else None
            with LOCK:
                if method == "GET":
                    entries = []
                    for job in jobs():
                        if movie_id is not None and job.get("movieId") != movie_id:
                            continue
                        entry = {key: job.get(key) for key in (
                            "id", "name", "status", "progress", "speedBytesPerSecond", "etaSeconds"
                        )}
                        entry["canDelete"] = job.get("movieId") is None and job["status"] == "下载完成，可在媒体库播放"
                        entries.append(entry)
                    self.reply(200, entries)
                    return
                if method == "DELETE":
                    identifier = values.get("id", [""])[0]
                    if not HASH.fullmatch(identifier):
                        raise ValueError("下载 ID 无效")
                    record = STATE / (identifier + ".json")
                    if not record.exists():
                        self.reply(404, "下载记录不存在")
                        return
                    job = json.loads(record.read_text())
                    if job.get("movieId") is not None or job["status"] != "下载完成，可在媒体库播放":
                        self.reply(409, "该任务没有可删除的独立下载文件")
                        return
                    destination = standalone_path(job)
                    destination.unlink(missing_ok=True)
                    record.unlink()
                    self.reply(200, {})
                    return
                length = int(self.headers.get("Content-Length", 0))
                if not 0 < length <= 8192 or (movie_id is not None and movie_id < 1):
                    raise ValueError("请提供 ED2K 视频链接")
                submission = json.loads(self.rfile.read(length))
                link = submission["link"]
                tmdb_id = submission.get("tmdbId")
                if movie_id is not None and (type(tmdb_id) is not int or tmdb_id < 1):
                    raise ValueError("电影 ID 无效")
                identifier, name, size = parse_link(link)
                path = STATE / (identifier + ".json")
                if path.exists():
                    self.reply(200, {})
                    return
                if movie_id is not None:
                    destination_directory(movie_id, tmdb_id)
                result = mule("add " + link)
                if not re.search(r"operation was successful|already in", result, re.IGNORECASE):
                    raise RuntimeError("aMule did not accept link")
                save(dict(id=identifier, name=name, movieId=movie_id, tmdbId=tmdb_id, size=size, status="等待来源", progress=None))
                self.reply(201, {})
        except (ValueError, KeyError, TypeError) as error:
            self.reply(400, str(error))
        except urllib.error.HTTPError as error:
            self.reply(502, f"Radarr 请求失败（{error.code}）")
        except (OSError, RuntimeError, subprocess.SubprocessError):
            self.reply(503, "下载服务暂不可用")

    def do_GET(self):
        self.dispatch("GET")

    def do_POST(self):
        self.dispatch("POST")

    def do_DELETE(self):
        self.dispatch("DELETE")


if __name__ == "__main__":
    threading.Thread(target=update, daemon=True).start()
    ThreadingHTTPServer(("0.0.0.0", 8788), Handler).serve_forever()
