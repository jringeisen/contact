extends Node
## Checks updating and moving to Applications, with pretend apps in a scratch folder, a small web
## server and stand-ins for Apple's tools. The real tools only exist on a Mac.
## Run: godot --headless --path . res://tests/updates.tscn
## With `-- <folder>` and a screen, it takes pictures of the menus instead.


class Pretend extends "res://scripts/updates.gd":
	var genuine := true  ## what codesign says
	var open_now := false  ## what pgrep says
	var marked := false  ## whether apps have the mark of a fresh download
	var unmarked := []  ## the apps it was taken off
	var reopened := []

	func _run(program: String, args: Array) -> Array:
		match program.get_file():
			"rm":
				return super(program, args)
			"ditto":
				return super("/usr/bin/unzip", ["-q", args[2], "-d", args[3]]) if args[0] == "-x" else super("/bin/cp", ["-a"] + args)
			"codesign":
				return [0 if genuine else 3, ""]
			"PlistBuddy":
				var text := FileAccess.get_file_as_string(args[-1])
				return [0 if text else 1, text]
			"xattr":
				if args[0] == "-p":
					return [0 if marked else 1, ""]
				unmarked.append(args[-1])
			"pgrep":
				return [0 if open_now else 1, ""]
		return [0, ""]

	func _reopen(what: String, note: String) -> void:
		reopened = [what, note]


## Answers every request with `body`, or stops half way.
class Server extends Node:
	var tcp := TCPServer.new()
	var body := PackedByteArray()
	var code := 200
	var share := 1.0  ## how much of it is sent
	var hang := false  ## then keep quiet, rather than close
	var _open: Array[StreamPeerTCP] = []

	func _ready() -> void:
		tcp.listen(24777, "127.0.0.1")

	func _process(_delta: float) -> void:
		if tcp.is_connection_available():
			_open.append(tcp.take_connection())
		for c: StreamPeerTCP in _open.duplicate():
			c.poll()
			if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				_open.erase(c)
			elif c.get_available_bytes() > 0:
				c.get_data(c.get_available_bytes())
				c.put_data(("HTTP/1.1 %d X\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [code, body.size()]).to_utf8_buffer())
				c.put_data(body.slice(0, int(body.size() * share)))
				if not hang:
					c.disconnect_from_host()
					_open.erase(c)


const AT := "http://127.0.0.1:24777/x"

var failures := 0
var root := OS.get_user_data_dir().path_join("test_updates")
var server := Server.new()
var why := ""


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


## A pretend app that only knows its name and version.
func put_app(at: String, version: String, bundle := "game.contact.prototype") -> void:
	DirAccess.make_dir_recursive_absolute(at.path_join("Contents"))
	var f := FileAccess.open(at.path_join("Contents/Info.plist"), FileAccess.WRITE)
	f.store_string("%s\n%s\n" % [bundle, version])


func version_at(at: String) -> String:
	return FileAccess.get_file_as_string(at.path_join("Contents/Info.plist")).get_slice("\n", 1)


func zip_of(version: String) -> PackedByteArray:
	var z := ZIPPacker.new()
	z.open(root.path_join("made.zip"))
	z.start_file("Contact.app/Contents/Info.plist")
	z.write_file(("game.contact.prototype\n%s\n" % version).to_utf8_buffer())
	z.close_file()
	z.start_file("Contact.app/Contents/filler")
	z.write_file(Crypto.new().generate_random_bytes(3000000))
	z.close_file()
	z.close()
	return FileAccess.get_file_as_bytes(root.path_join("made.zip"))


## A fresh scratch folder and an Updates that runs from `where` in it.
func fresh(where := "Applications", version := "0.1.0") -> Pretend:
	OS.execute("/bin/rm", ["-rf", root])
	DirAccess.make_dir_recursive_absolute(root.path_join("Applications"))
	var u := Pretend.new()
	add_child(u)
	u.homes = [root.path_join("Applications"), root.path_join("home/Applications")]
	u.app = root.path_join(where).path_join("Contact.app")
	put_app(u.app, version)
	server.body = zip_of("9.0.0")
	server.code = 200
	server.share = 1.0
	server.hang = false
	u.newest = {"version": "9.0.0", "url": AT, "size": server.body.size()}
	why = ""
	u.failed.connect(func(w: String) -> void: why = w)
	return u


func done(u: Pretend) -> void:
	await get_tree().process_frame
	u.free()


func untouched(u: Pretend) -> bool:
	return version_at(u.app) == "0.1.0" and u.reopened.is_empty() and not u.busy and not DirAccess.dir_exists_absolute(u.app.get_base_dir().path_join(u.WORK))


func _ready() -> void:
	add_child(server)
	if OS.get_cmdline_user_args():
		await pictures(OS.get_cmdline_user_args()[0])
		get_tree().quit()
		return
	check(Updates.app == "" and not Updates.misplaced(), "nothing of this runs outside the Mac app")
	check(Updates.bundle_of("/Applications/Contact.app/Contents/MacOS/Contact") == "/Applications/Contact.app", "finds the app around the program")
	check(Updates.newer("0.21.0", "0.9.1") and Updates.newer("1.0", "0.99.9") and Updates.newer("0.21.1", "0.21")
			and not Updates.newer("0.21.0", "0.21.0") and not Updates.newer("0.20.9", "0.21.0") and not Updates.newer("0.21", "0.21.0"), "puts versions in order")
	releases()
	await looking()
	await updating()
	await moving()
	check("Update your game" in Session._versions_differ("0.0.1") and "Ask them" in Session._versions_differ("99.0") and "another" in Session._versions_differ([1]), "says whose game is older when joining")
	OS.execute("/bin/rm", ["-rf", root])
	print("%d failed" % failures)
	get_tree().quit(1 if failures else 0)


func releases() -> void:
	var name_ := "Contact-0.22.0.zip"
	var asset := {"name": name_, "size": 5.0, "browser_download_url": Updates.FILES + "v0.22.0/" + name_}
	var good := {"tag_name": "v0.22.0", "assets": [{"name": "notes.txt"}, asset]}
	check(Updates.read_release(good, "0.21.0") == {"version": "0.22.0", "url": asset.browser_download_url, "size": 5}, "reads a newer release")
	check(Updates.read_release(good, "0.22.0").is_empty() and Updates.read_release(good, "0.23.0").is_empty(), "never offers the same or an older version")
	var bad := [null, [], {}, {"tag_name": 3, "assets": []}, {"tag_name": "nightly", "assets": [asset]}, {"tag_name": "v0.22.0", "assets": [7, null]},
			{"tag_name": "v0.22.0", "assets": [asset.merged({"browser_download_url": "https://example.com/" + name_}, true)]}]
	check(bad.all(func(b: Variant) -> bool: return Updates.read_release(b, "0.21.0").is_empty()), "ignores answers that make no sense, and other addresses")


func looking() -> void:
	var u := fresh()
	u.newest = {}
	u.source = AT
	var url: String = u.FILES + "v99.0.0/Contact-99.0.0.zip"
	server.body = JSON.stringify({"tag_name": "v99.0.0", "assets": [{"name": "Contact-99.0.0.zip", "size": 5, "browser_download_url": url}]}).to_utf8_buffer()
	server.code = 503
	await u.look()
	check(u.newest.is_empty(), "no answer, no button")
	server.code = 200
	await u.look()
	check(u.newest.get("version") == "99.0.0", "asks again after no answer, and finds the new version")
	server.body = PackedByteArray()
	await u.look()
	check(u.newest.get("version") == "99.0.0", "does not ask again right away")
	await done(u)


func updating() -> void:
	var u := fresh()
	var shares := []
	u.progressed.connect(func(_w: String, share: float) -> void: shares.append(share))
	await u.update()
	check(why == "" and version_at(u.app) == "9.0.0" and u.reopened == [u.app, "updated"], "downloads the new version, puts it in place and restarts %s" % why)
	check(version_at(u.app.get_base_dir().path_join(u.WORK + "/old.app")) == "0.1.0", "keeps the old one until the next start")
	check(shares.max() <= 1.0 and shares[-1] < 0, "reports how far it is")
	await done(u)
	u = fresh()
	server.share = .5
	await u.update()
	check("internet" in why and untouched(u), "a download that breaks off changes nothing")
	await done(u)
	u = fresh()
	server.code = 404
	await u.update()
	check(why != "" and untouched(u), "a missing download changes nothing")
	await done(u)
	u = fresh()
	u.genuine = false
	await u.update()
	check("not the real game" in why and untouched(u), "an app that Jon did not sign changes nothing")
	await done(u)
	u = fresh()
	u.newest.version = "9.1.0"
	await u.update()
	check("version" in why and untouched(u), "a wrong version changes nothing")
	await done(u)
	u = fresh()
	server.share = .5
	server.hang = true
	get_tree().create_timer(.5).timeout.connect(u.cancel)
	await u.update()
	check(why == "" and untouched(u), "cancelling changes nothing")
	server.share = 1.0
	await u.update()
	check(version_at(u.app) == "9.0.0", "it can be started again after that")
	await done(u)
	u = fresh()
	var place := u.app
	DirAccess.make_dir_absolute(place.get_base_dir().path_join(u.WORK))
	check(u._swap(root.path_join("nowhere.app"), place) != "" and version_at(place) == "0.1.0", "the old app is put back if the new one cannot take its place")
	await done(u)


func moving() -> void:
	var u := fresh("Downloads")
	var to := root.path_join("Applications/Contact.app")
	check(u.misplaced(), "notices that it is not in Applications")
	await u.move()
	check(why == "" and version_at(to) == "0.1.0" and u.reopened == [to, "moved"], "copies itself to Applications and restarts from there %s" % why)
	u.app = to
	check(not u.misplaced(), "and is content there")
	await done(u)
	u = fresh("Downloads")
	put_app(to, "0.0.9")
	check((await u.installed()).version == "0.0.9", "finds an older copy in Applications")
	u.open_now = true
	await u.move()
	check("Close it" in why and version_at(to) == "0.0.9", "leaves that one alone while it is open")
	u.open_now = false
	await u.move()
	check(version_at(to) == "0.1.0", "replaces it otherwise")
	await done(u)
	u = fresh("Downloads")
	put_app(to, "3.0", "com.someone.else")
	await u.move()
	check("another app" in why and version_at(to) == "3.0", "never replaces another app with the same name")
	await done(u)
	u = fresh("Downloads")
	put_app(to, "0.2.0")
	await u.open_installed()
	check(u.reopened == [to, ""] and u.unmarked.is_empty(), "opens the one that is already there, without touching it")
	u.marked = true
	await u.open_installed()
	check(u.unmarked == [to], "takes the mark of a fresh download off it if there is one")
	u.unmarked.clear()
	u.genuine = false
	await u.open_installed()
	check(u.unmarked.is_empty(), "but not if Jon did not sign it")
	await done(u)
	u = fresh("Downloads")
	u.homes[0] = "/proc/Applications"  # a folder this account may not change
	await u.move()
	check(u.reopened == [root.path_join("home/Applications/Contact.app"), "moved"], "uses the person's own Applications folder if the shared one is closed to them")
	await done(u)


func pictures(folder: String) -> void:
	Profile.path = "user://test_menus.json"
	Settings.quality = 0
	var game: Game = load("res://main.tscn").instantiate()
	add_child(game)
	while game.level == null:
		await get_tree().process_frame
	get_viewport().disable_3d = true
	var shot := func(named: String) -> void:
		for i in 4:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_jpg(folder.path_join(named + ".jpg"), .9)
	var menu := game.menu
	await shot.call("start_current")
	Updates.newest = {"version": "0.99.0", "url": AT, "size": 242000000}
	Updates.found.emit()
	await shot.call("start_update")
	menu.show_together("The host has version 0.99.0 and you have %s. Update your game, then join again." % Session.version())
	await shot.call("join_update")
	Updates.app = "/nowhere/Contact.app"
	Updates.homes = ["/none"] as Array[String]
	menu.show_move()
	for i in 10:
		await get_tree().process_frame
	await shot.call("move")
	Updates.homes = [root.path_join("Applications")] as Array[String]
	put_app(root.path_join("Applications/Contact.app"), Session.version())
	var real: Script = Updates.get_script()
	Updates.set_script(Pretend)  # the Mac's tools, for reading that app
	Updates.app = "/nowhere/Contact.app"
	Updates.homes = [root.path_join("Applications")] as Array[String]
	menu.show_move()
	for i in 10:
		await get_tree().process_frame
	await shot.call("move_same")
	Updates.set_script(real)
	menu._show_work("Updating", "To version 0.99.0. The game restarts by itself when it is done.")
	menu._button("Cancel", menu.show_start)
	Updates.progressed.emit("Downloading   87 of 242 MB", .36)
	await shot.call("updating")
	menu._try(func() -> void: Updates.failed.emit("The download stopped before it was done. Check the internet connection."), "Not updated", menu.show_start)
	await shot.call("failed")
