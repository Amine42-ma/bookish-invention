extends Node

# أونلاين عبر خادم MQTT عام للتجربة
signal got(d: Array)
var ws := WebSocketPeer.new()
var buf := PackedByteArray()
var topic := ""
var active := false
var sent := false
var ping := 0.0
var status := ""

func join(room: String) -> void:
	topic = "tankgame-k7q/" + room.strip_edges()
	ws.supported_protocols = PackedStringArray(["mqtt"])
	active = ws.connect_to_url("wss://broker.emqx.io:8084/mqtt") == OK
	status = "..." if active else "OFFLINE"

func text(s: String) -> PackedByteArray:
	var b := s.to_utf8_buffer()
	return PackedByteArray([b.size() >> 8, b.size() & 255]) + b

func packet(head: int, body: PackedByteArray) -> void:
	var out := PackedByteArray([head])
	var n := body.size()
	while true:
		var x := n & 127
		n >>= 7
		out.append(x | (128 if n > 0 else 0))
		if n == 0:
			break
	ws.put_packet(out + body)

func send(d: Array) -> void:
	if status == "ONLINE":
		packet(0x30, text(topic) + var_to_bytes(d))

func _process(delta: float) -> void:
	if not active:
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_CLOSED:
		active = false
		status = "OFFLINE"
		return
	if st != WebSocketPeer.STATE_OPEN:
		return
	if not sent:
		sent = true
		packet(0x10, text("MQTT") + PackedByteArray([4, 2, 0, 60]) + text("t%d" % randi()))
	ping += delta
	if ping > 20.0:
		ping = 0.0
		packet(0xC0, PackedByteArray())
	while ws.get_available_packet_count() > 0:
		buf.append_array(ws.get_packet())
	while buf.size() >= 2:
		var n := 0
		var shift := 0
		var i := 1
		while i < buf.size():
			n |= (buf[i] & 127) << shift
			shift += 7
			i += 1
			if (buf[i - 1] & 128) == 0:
				break
		if (buf[i - 1] & 128) != 0 or buf.size() < i + n:
			return
		var kind := buf[0] >> 4
		var body := buf.slice(i, i + n)
		buf = buf.slice(i + n)
		if kind == 2:
			packet(0x82, PackedByteArray([0, 1]) + text(topic) + PackedByteArray([0]))
			status = "ONLINE"
		elif kind == 3:
			var d = bytes_to_var(body.slice(2 + ((body[0] << 8) | body[1])))
			if d is Array:
				got.emit(d)
