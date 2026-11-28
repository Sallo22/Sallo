"""Local web page with delayed JavaScript for automated WebKit verification."""

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


class Fixture(BaseHTTPRequestHandler):
    def do_GET(self):
        html = """<!doctype html><meta charset=utf-8><h1>Оптика</h1>
        <main><p hidden>Скрытый текст о призме.</p></main>
        <script>setTimeout(() => {
          const node = document.createElement('p');
          node.textContent = 'Призма разлагает белый свет на спектр.';
          document.querySelector('main').append(node);
        }, 2650);</script>"""
        if self.path == "/login":
            html = "<!doctype html><meta charset=utf-8><h1>Вход</h1><input type=password>"
        data = html.encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    with ThreadingHTTPServer(("127.0.0.1", 18787), Fixture) as server:
        server.serve_forever()
