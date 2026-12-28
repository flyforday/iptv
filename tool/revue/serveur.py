"""Faux GitHub local pour les essais : sert une « dernière Release » fictive."""
import hashlib, http.server, json, ssl, sys, time

cert, key, zip_path, tag, mode, seconds = sys.argv[1:7]
data = open(zip_path, "rb").read()
digest = hashlib.sha256(data).hexdigest()
if mode == "abime":
    m = len(data) // 2
    data = data[:m] + bytes(b ^ 255 for b in data[m : m + 4096]) + data[m + 4096 :]


class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        print(time.strftime("%H:%M:%S"), self.path, flush=True)
        if self.path.endswith("/releases/latest"):
            body = json.dumps({"tag_name": tag, "name": tag, "html_url": "https://api.github.com/x", "assets": [
                {"name": "LemaireTV-Windows.zip", "digest": "sha256:" + digest,
                 "browser_download_url": "https://api.github.com/essai.zip"}]}).encode()
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path != "/essai.zip":
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        end = len(data) // 2 if mode == "coupe" else len(data)
        step = len(data) // 40 + 1
        for i in range(0, end, step):
            self.wfile.write(data[i : min(i + step, end)])
            time.sleep(float(seconds) / 40)
        self.close_connection = True

    def log_message(self, *a):
        pass


s = http.server.ThreadingHTTPServer(("127.0.0.1", 443), H)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
c.load_cert_chain(cert, key)
s.socket = c.wrap_socket(s.socket, server_side=True)
s.serve_forever()
