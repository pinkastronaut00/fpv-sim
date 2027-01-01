extends RefCounted
# Exercised only by the explicit synthetic check launch.
var host
var rx
var tx := PacketPeerUDP.new()
var failures := 0
const TOP := 33151
const LOW := 2063

func expect(ok: bool, label: String):
	if not ok:
		failures += 1
		printerr("RADIO_SCENE_FAIL ",label)

func frame(raw: int, arm: bool, roll := 16576) -> PackedByteArray:
	var packet := PackedByteArray([1,16])
	packet.resize(34)
	for i in 16:
		packet.encode_u16(2+i*2,16576)
	packet.encode_u16(2,roll)
	packet.encode_u16(6,raw)
	packet.encode_u16(10,TOP if arm else 0)
	return packet

func step(ms := 20, frame_ms := 20):
	host.radio_clock += ms
	host.last = Time.get_ticks_usec()-frame_ms*1000
	host._process(frame_ms*.001)

func send(raw: int, arm: bool, count := 1, roll := 16576):
	for i in count:
		expect(tx.put_packet(frame(raw,arm,roll)) == OK,"send")
		var until := Time.get_ticks_msec()+200
		while rx._peer.get_available_packet_count() == 0 and Time.get_ticks_msec() < until:
			OS.delay_msec(1)
		step()

func handshake():
	var server := TCPServer.new()
	if server.listen(0,"127.0.0.1") != OK:
		expect(false,"synthetic server")
		return
	rx.activation_port = server.get_local_port()
	rx.request_stream(host.radio_clock)
	var socket: StreamPeerTCP
	var request := ""
	var until := Time.get_ticks_msec()+1800
	while Time.get_ticks_msec() < until:
		rx.poll(host.radio_clock)
		if not socket and server.is_connection_available():
			socket = server.take_connection()
		if socket:
			socket.poll()
			if socket.get_available_bytes():
				request += socket.get_utf8_string(socket.get_available_bytes())
			if request.contains("channels=16"):
				socket.put_data("HTTP/1.1 200 OK\r\nContent-Length: 0\r\n\r\n".to_utf8_buffer())
				break
		OS.delay_msec(1)
	expect(request.begins_with("POST /udpcontrol ") and request.contains("action=joystick_begin"),"unicast activation")
	server.stop()

func run(scene) -> bool:
	host = scene
	rx = host.rx
	host.menu.test_only = true
	host.open_radio()
	host.radio_clock = 10000
	expect(not rx.local_target("example.invalid",[]) and not rx.local_target("127.0.0.1",[]),"reject non-LAN")
	if not rx.start_test_listener("auto",0,"127.0.0.1"):
		return false
	rx.target = "127.0.0.1"
	handshake()
	rx.auto_activate = false
	tx.set_dest_address(rx.target,rx.bound_port)
	rx._ingest(rx.parse_packet(frame(0,true),"auto"),"127.0.0.2",host.radio_clock)
	rx._on_beacon("tbs","127.0.0.2",host.radio_clock)
	expect(not rx.is_active() and rx.discovered_ip == rx.target,"foreign sender")
	if OS.get_name() == "Windows":
		var other := PacketPeerUDP.new()
		expect(other.bind(0,"127.0.0.2") == OK,"secondary loopback")
		other.set_dest_address(rx.target,rx.bound_port)
		var previous: int = rx.other_packets
		other.put_packet(frame(0,true))
		OS.delay_msec(10)
		step()
		expect(rx.other_packets > previous and not rx.is_active(),"foreign datagram")
		other.close()
	send(0,false,25)
	host.begin_radio()
	send(0,false,36)
	expect(rx.radio_ready,"ready")
	send(994,true,10)
	expect(host.status.begins_with("ARMED"),"below three percent")
	send(0,false)
	send(0,false,36)
	send(995,true,4)
	expect(not rx.radio_ready and not rx.radio_armed,"above three percent")
	send(0,false,20)
	send(1326,true,4)
	expect(not rx.radio_ready and not rx.radio_armed,"four percent")
	send(0,false,20)
	send(2063,true,5)
	expect(not rx.radio_armed,"over five percent")
	host.open_radio()
	for item in [[LOW,"low"],[31087,"high"],[LOW,"confirm"]]:
		send(item[0],false,22)
		expect(rx.capture_tango(item[1],host.radio_clock),item[1])
	host.begin_radio()
	send(LOW,false,36)
	send(LOW,true,10)
	expect(host.status.begins_with("ARMED"),"calibrated firmware arm")
	send(15124,true,20)
	expect(host.pose.y > .2,"Tango lift")
	send(9900,true,5,21000)
	expect(host.sticks.axes.x > .1,"steer")
	host.record("radio_flight")
	step(300)
	expect(not host.sticks.armed and not rx.radio_armed,"signal loss")
	send(LOW,true,40)
	expect(not host.sticks.armed and not rx.radio_ready,"held reconnect")
	send(LOW,false,22)
	send(LOW,true,12)
	expect(host.status.begins_with("ARMED"),"deliberate rearm")
	# A long frame can expire the radio and trip the flight overrun together.
	step(300,300)
	expect(host.menu.visible and host.sticks.paused and not host.sticks.armed and host.elapsed == 0,"expired radio stall returns to paused menu")
	send(LOW,false,32)
	send(LOW,true)
	expect(host.menu.visible and not host.sticks.armed,"radio stall requires FLY before a fresh arm edge")
	send(LOW,false,22)
	host.begin_radio()
	send(LOW,false,36)
	send(LOW,true,10)
	expect(host.status.begins_with("ARMED"),"explicit FLY and fresh switch edge after stall")
	send(LOW,false)
	expect(not host.sticks.armed,"switch disarm")
	tx.close()
	rx.disconnect_radio()
	rx.activation_port = rx.ACTIVATION_HTTP_PORT
	rx.auto_activate = true
	host.menu.test_only = false
	host.radio_clock = -1
	host.open_radio()
	print("RADIO_SCENE failures=",failures)
	host = null
	return failures == 0
