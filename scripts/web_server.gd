class_name WebServer
extends Node

# Tiny static file server so phones can load the web build straight from the host PC.
# It also passes WebSocket requests on /ws through to the game port, so one address (and one
# Cloudflare quick tunnel) carries both the page and the game.

const TYPES := {
	"html": "text/html; charset=utf-8", "js": "application/javascript", "wasm": "application/wasm",
	"pck": "application/octet-stream", "png": "image/png", "svg": "image/svg+xml", "json": "application/json",
	"ico": "image/x-icon", "css": "text/css",
}
const CHUNK := 1024 * 1024

var root_dir := ""
var _server := TCPServer.new()
var _clients: Array[Dictionary] = []
var _cache := {}
var ws_port := 8910


func start(port: int, bind_address := "*") -> void:
	root_dir = find_web_build()
	var err := _server.listen(port, bind_address)
	if err != OK:
		push_warning("Web server couldn't listen on port %d (error %d)" % [port, err])


func is_running() -> bool:
	return _server.is_listening()


static func find_web_build() -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--web-root")
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]
	var exe_dir := OS.get_executable_path().get_base_dir()
	var candidates := [
		ProjectSettings.globalize_path("res://build/web"),
		exe_dir.path_join("web"),
		exe_dir.path_join("build/web"),
		exe_dir.path_join("../web"),
	]
	for d in candidates:
		if FileAccess.file_exists(d.path_join("index.html")):
			return d
	return ""


func _process(_delta: float) -> void:
	while _server.is_connection_available():
		var conn := _server.take_connection()
		_clients.append({"conn": conn, "buf": PackedByteArray(), "out": PackedByteArray(), "sent": 0, "t": 0.0})
	for c in _clients.duplicate():
		_service(c, _delta)


func _service(c: Dictionary, delta: float) -> void:
	var conn: StreamPeerTCP = c.conn
	conn.poll()
	if c.has("up"):
		_pipe(c)
		return
	c.t += delta
	# 60 s to send a request; a slow link gets 10 minutes to download the page.
	if conn.get_status() != StreamPeerTCP.STATUS_CONNECTED or c.t > (60.0 if c.out.is_empty() else 600.0):
		_clients.erase(c)
		return
	if c.out.is_empty():
		var avail := conn.get_available_bytes()
		if avail > 0:
			var got := conn.get_partial_data(avail)
			if got[0] == OK:
				c.buf.append_array(got[1])
		var text: String = c.buf.get_string_from_ascii()
		if text.find("\r\n\r\n") >= 0:
			if _is_ws_upgrade(text):
				var up := StreamPeerTCP.new()
				up.connect_to_host("127.0.0.1", ws_port)
				c.up = up
				c.pending = c.buf.duplicate()
				return
			c.out = _respond(text.get_slice("\r\n", 0), text.to_lower().contains("gzip"))
			c.sent = 0
		return
	var end := mini(c.sent + CHUNK, c.out.size())
	var res := conn.put_partial_data(c.out.slice(c.sent, end))
	if res[0] == OK:
		c.sent += res[1]
	if c.sent >= c.out.size():
		conn.disconnect_from_host()
		_clients.erase(c)


func _is_ws_upgrade(head: String) -> bool:
	var first := head.get_slice("\r\n", 0)
	var path := first.get_slice(" ", 1)
	return path.begins_with("/ws") and head.to_lower().contains("upgrade: websocket")


# Shovel bytes both ways between the browser and the game's WebSocket port.
func _pipe(c: Dictionary) -> void:
	var conn: StreamPeerTCP = c.conn
	var up: StreamPeerTCP = c.up
	up.poll()
	var us := up.get_status()
	if conn.get_status() != StreamPeerTCP.STATUS_CONNECTED or us == StreamPeerTCP.STATUS_ERROR or us == StreamPeerTCP.STATUS_NONE:
		conn.disconnect_from_host()
		up.disconnect_from_host()
		_clients.erase(c)
		return
	if us != StreamPeerTCP.STATUS_CONNECTED:
		return
	if not c.pending.is_empty():
		up.put_data(c.pending)
		c.pending = PackedByteArray()
	var a := conn.get_available_bytes()
	if a > 0:
		var got := conn.get_partial_data(a)
		if got[0] == OK:
			up.put_data(got[1])
	var b := up.get_available_bytes()
	if b > 0:
		var got2 := up.get_partial_data(b)
		if got2[0] == OK:
			conn.put_data(got2[1])


func _respond(request_line: String, gzip_ok := false) -> PackedByteArray:
	var parts := request_line.split(" ")
	if parts.size() < 2 or parts[0] != "GET":
		return _status(405, "Method not allowed")
	var path := parts[1].get_slice("?", 0).uri_decode()
	if path == "/":
		path = "/index.html"
	if root_dir == "":
		root_dir = find_web_build()
	if root_dir == "":
		return _status(503, "The web build hasn't been exported yet. See the README (Phones).")
	if path.contains("..") or path.contains("\\"):
		return _status(404, "Not found")
	var file := root_dir.path_join(path.trim_prefix("/"))
	var body: PackedByteArray
	if not FileAccess.file_exists(file):
		return _status(404, "Not found")
	var mime: String = TYPES.get(file.get_extension(), "application/octet-stream")
	# A precompressed copy next to the file (the Fly.io image makes index.wasm.gz and friends)
	# goes to browsers that accept gzip: the .wasm drops from about 40 MB to about 10 MB.
	var encoding := ""
	if gzip_ok and FileAccess.file_exists(file + ".gz"):
		file += ".gz"
		encoding = "Content-Encoding: gzip\r\nVary: Accept-Encoding\r\n"
	# Re-read a file once it changes on disk, so a new export is served without restarting the game.
	var mtime := FileAccess.get_modified_time(file)
	var cached: Array = _cache.get(file, [])
	if not cached.is_empty() and cached[0] == mtime:
		body = cached[1]
	else:
		body = FileAccess.get_file_as_bytes(file)
		_cache[file] = [mtime, body]
	# Browsers must always ask again, so a reload picks up a fresh export.
	var head := "HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %d\r\n%sCache-Control: no-cache, no-store, must-revalidate\r\nPragma: no-cache\r\nExpires: 0\r\nConnection: close\r\n\r\n" % [mime, body.size(), encoding]
	var out := head.to_ascii_buffer()
	out.append_array(body)
	return out


func _status(code: int, msg: String) -> PackedByteArray:
	var body := ("<h2>%s</h2>" % msg).to_utf8_buffer()
	var head := "HTTP/1.1 %d %s\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [code, msg, body.size()]
	var out := head.to_ascii_buffer()
	out.append_array(body)
	return out
