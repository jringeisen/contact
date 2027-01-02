extends Node
## Keeps the game up to date from inside it, and helps it into the Applications
## folder, where it can replace itself. Only the downloaded Mac app does any of
## this; `app` is empty everywhere else. The App Store updates what it sold, and its
## sandbox would not let the game replace itself.

signal found  ## `newest` has changed
signal progressed(what: String, share: float)  ## share is below 0 when it is not known
signal failed(why: String)

const NEWEST := "https://api.github.com/repos/jringeisen/contact/releases/latest"
const PAGE := "https://github.com/jringeisen/contact/releases/latest"
const FILES := "https://github.com/jringeisen/contact/releases/download/"
const BUNDLE := "game.contact.prototype"
## What an update must be signed as: this game, by Jon's Apple developer account (Developer ID).
const SIGNED := "=identifier \"%s\" and anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = W74PSFSXZH" % BUNDLE
const WORK := ".contact-update"  ## folder beside the app: the download, the new app, then the old one until the next start
const MARK := "com.apple.quarantine"  ## what macOS puts on a fresh download
const PATIENCE := 45  ## seconds of almost nothing arriving before a download is given up
const LOOK_AGAIN := 600.0  ## seconds between looks
## Waits for this copy to close, then opens the app. $0 is the process, $1 the app, $2 what to tell the player.
const REOPEN := "i=0; while kill -0 \"$0\" 2>/dev/null && [ $i -lt 150 ]; do sleep .1; i=$((i+1)); done; open \"$1\" --args -- \"$2\""

var app := ""  ## the running app, such as /Applications/Contact.app
var homes: Array[String] = ["/Applications", OS.get_environment("HOME").path_join("Applications")]
var source := NEWEST
var newest := {}  ## {version, url, size} if a newer version is out
var busy := false
var news := ""  ## to tell the player once, after a restart

var _looked := -INF
var _stop := false
var _curl := 0  ## the process that downloads


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not (OS.has_feature("macos") and OS.has_feature("template")) or OS.has_feature("store"):
		return
	app = bundle_of(OS.get_executable_path())
	var told := OS.get_cmdline_user_args()
	if "updated" in told:
		news = "Updated to version %s." % Session.version()
	elif "moved" in told:
		news = "Contact is now in your Applications folder. You can delete the copy you downloaded."
	if app and not misplaced():
		_do("/bin/rm", ["-rf", app.get_base_dir().path_join(WORK)])
	look()


static func bundle_of(program: String) -> String:
	var at := program.find(".app/Contents/MacOS/")
	return program.left(at + 4) if at > 0 else ""


## Whether version a came out after version b.
static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var m := int(x[i]) if i < x.size() else 0
		var n := int(y[i]) if i < y.size() else 0
		if m != n:
			return m > n
	return false


static func is_version(text: Variant) -> bool:
	return text is String and RegEx.create_from_string("^\\d{1,4}(\\.\\d{1,4}){1,3}$").search(text) != null


## What to download, from GitHub's answer, or {} if there is nothing newer than `ours`.
static func read_release(answer: Variant, ours: String) -> Dictionary:
	if not answer is Dictionary or not answer.get("tag_name") is String or not answer.get("assets") is Array:
		return {}
	var version: String = answer.tag_name.trim_prefix("v")
	if not is_version(version) or not newer(version, ours):
		return {}
	for a: Variant in answer.assets:
		if a is Dictionary and a.get("name") == "Contact-%s.zip" % version and a.get("size") is float \
				and str(a.get("browser_download_url")).begins_with(FILES):
			return {"version": version, "url": a.browser_download_url, "size": int(a.size)}
	return {}


# --- Looking for a new version ------------------------------------------------

## Asks GitHub for the newest version, at most every ten minutes unless `now`.
## Without an answer nothing changes, and the next call asks again.
func look(now := false) -> void:
	var time := Time.get_ticks_msec() / 1000.0
	if app == "" or busy or (time - _looked < LOOK_AGAIN and not (now and time - _looked > 10.0)):
		return
	_looked = time
	var http := HTTPRequest.new()
	http.timeout = 15
	add_child(http)
	var ok := http.request(source, ["Accept: application/vnd.github+json", "User-Agent: Contact"])
	var answer: Array = await http.request_completed if ok == OK else [ERR_CANT_CONNECT, 0, [], PackedByteArray()]
	http.queue_free()
	if answer[0] != HTTPRequest.RESULT_SUCCESS or answer[1] != 200:
		_looked = -INF
		return
	if not busy:
		newest = read_release(JSON.parse_string(answer[3].get_string_from_utf8()), Session.version())
		found.emit()


# --- Updating -----------------------------------------------------------------

## Downloads the newest version, checks it, puts it in this one's place and restarts.
## Until the very last step this copy is untouched.
func update() -> void:
	while busy:  # one that was cancelled is still stopping
		await get_tree().process_frame
	if newest.is_empty():
		return
	busy = true
	_stop = false
	var why := await _update()
	if why or _stop:
		await _do("/bin/rm", ["-rf", app.get_base_dir().path_join(WORK)])
	busy = false
	if why and not _stop:
		failed.emit(why)


func cancel() -> void:
	_stop = true


func _update() -> String:
	var work := await _work_in(app.get_base_dir())
	if work == "":
		return "This Mac account is not allowed to change %s. Ask someone who can to update the game." % app.get_base_dir()
	var zip := work.path_join("new.zip")
	var why := await _download(newest.url, zip, newest.size)
	if why or _stop:
		return why
	progressed.emit("Checking the download…", -1)
	var fresh := work.path_join("new/Contact.app")
	if (await _do("/usr/bin/ditto", ["-x", "-k", zip, work.path_join("new")]))[0] != 0:
		return "The download could not be unpacked. The disk may be full."
	if (await _do("/usr/bin/codesign", ["--verify", "--deep", "--strict", "-R", SIGNED, fresh]))[0] != 0:
		return "The download is damaged or not the real game, so it was not used."
	if (await _facts(fresh)).get("version") != newest.version:
		return "The download is not the version it should be, so it was not used."
	if _stop:
		return ""
	why = _swap(fresh, app)
	if why == "":
		_reopen(app, "updated")
	return why


## curl comes with macOS. Unlike HTTPRequest it keeps its speed while the menu draws few
## frames, and a connection that has gone quiet can be dropped without freezing the game.
func _download(url: String, to: String, size: int) -> String:
	_curl = OS.create_process("/usr/bin/curl", ["-fsSL", "--proto-redir", "=https", "--connect-timeout", "20",
			"--speed-limit", "1000", "--speed-time", str(PATIENCE), "-A", "Contact", "-o", to, url])
	while _curl > 0 and OS.is_process_running(_curl):
		if _stop:
			OS.kill(_curl)
			_curl = 0
			return ""
		progressed.emit("Downloading   %d of %d MB" % [_length(to) / 1000000, ceili(size / 1e6)], _length(to) / float(size))
		await get_tree().process_frame
	var code := OS.get_process_exit_code(_curl) if _curl > 0 else -1
	_curl = 0
	if code == 23:  # curl could not write
		return "The download could not be saved. The disk may be full."
	if code != 0 or _length(to) != size:
		return "The download stopped before it was done. Check the internet connection."
	return ""


func _length(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f else 0


func _exit_tree() -> void:
	if _curl > 0:
		OS.kill(_curl)


# --- Into the Applications folder ---------------------------------------------

## Whether this is the downloaded app, but not in an Applications folder. macOS runs an app
## that was opened where it was downloaded from a hidden read-only place, which counts too.
func misplaced() -> bool:
	return app != "" and not homes.any(func(home: String) -> bool: return app.begins_with(home + "/"))


## The copy that is already in an Applications folder: {app, version}, or {}.
func installed() -> Dictionary:
	for home in homes:
		var there := home.path_join("Contact.app")
		if DirAccess.dir_exists_absolute(there):
			var facts := await _facts(there)
			if facts.get("bundle") == BUNDLE:
				return {"app": there, "version": facts.version}
	return {}


## Copies this app to the Applications folder, over an older one, and restarts from there.
## The download itself is left alone: deleting it would make macOS ask for access to Downloads.
func move() -> void:
	if busy:
		return
	busy = true
	progressed.emit("Moving…", -1)
	var why := await _move()
	busy = false
	if why:
		failed.emit(why)


func _move() -> String:
	var old := await installed()
	var folders: Array[String] = homes
	if old:
		folders = [old.app.get_base_dir()]
		if (await _do("/usr/bin/pgrep", ["-f", "^%s/" % old.app]))[0] == 0:
			return "The older Contact in your Applications folder is open. Close it and try again."
	var work := ""
	for home in folders:
		if home != homes[0]:
			DirAccess.make_dir_recursive_absolute(home)
		work = await _work_in(home)
		if work:
			break
	if work == "":
		return "This Mac account is not allowed to change the Applications folder."
	var place := work.get_base_dir().path_join("Contact.app")
	if not old and DirAccess.dir_exists_absolute(place):
		return "There is another app called Contact in %s." % place.get_base_dir()
	var fresh := work.path_join("Contact.app")
	if (await _do("/usr/bin/ditto", [app, fresh]))[0] != 0 or (await _do("/usr/bin/codesign", ["--verify", "--strict", fresh]))[0] != 0:
		return "Contact could not be copied. The disk may be full."
	await _open_normally(fresh)
	var why := _swap(fresh, place)
	if why == "":
		_reopen(place, "moved")
	return why


## Closes this copy and opens the one in the Applications folder.
func open_installed() -> void:
	var there := await installed()
	if there.is_empty():
		failed.emit("Contact is no longer in the Applications folder.")
		return
	# Only touch the installed app if it has the mark. From an unsigned test build, macOS refuses
	# that and warns the player that Contact was prevented from modifying apps.
	if (await _do("/usr/bin/xattr", ["-p", MARK, there.app]))[0] == 0 \
			and (await _do("/usr/bin/codesign", ["--verify", "--deep", "--strict", "-R", SIGNED, there.app]))[0] == 0:
		await _open_normally(there.app)
	_reopen(there.app, "")


## Takes off the mark of a fresh download, for which macOS would run it from a hidden place
## again. The player has already told macOS to open this app, or its signature was checked.
func _open_normally(what: String) -> void:
	await _do("/usr/bin/xattr", ["-dr", MARK, what])


# --- Tools --------------------------------------------------------------------

## Makes an empty folder to work in, on the same disk as the app. "" if that is not allowed.
func _work_in(folder: String) -> String:
	var work := folder.path_join(WORK)
	await _do("/bin/rm", ["-rf", work])
	return work if DirAccess.make_dir_absolute(work) == OK else ""


## Puts an app in its place. If that fails, whatever was there is put back.
func _swap(fresh: String, place: String) -> String:
	var old := place.get_base_dir().path_join(WORK).path_join("old.app")
	var had := DirAccess.dir_exists_absolute(place)
	if had and DirAccess.rename_absolute(place, old) != OK:
		return "macOS did not let Contact be replaced."
	if DirAccess.rename_absolute(fresh, place) != OK:
		if had:
			DirAccess.rename_absolute(old, place)
		return "macOS did not let Contact be replaced."
	return ""


## Nothing may be loaded after a swap, because this copy's files are no longer where they were.
func _reopen(what: String, note: String) -> void:
	OS.create_process("/bin/sh", ["-c", REOPEN, str(OS.get_process_id()), what, note])
	get_tree().quit()


## {bundle, version} of an app.
func _facts(what: String) -> Dictionary:
	var said: Array = await _do("/usr/libexec/PlistBuddy", ["-c", "Print :CFBundleIdentifier", "-c", "Print :CFBundleShortVersionString", what.path_join("Contents/Info.plist")])
	var lines: PackedStringArray = said[1].strip_edges().split("\n")
	return {"bundle": lines[0], "version": lines[1]} if said[0] == 0 and lines.size() == 2 else {}


## Runs a program while the menu goes on: [exit code, what it printed].
func _do(program: String, args: Array) -> Array:
	var t := Thread.new()
	t.start(_run.bind(program, args))
	while t.is_alive():
		await get_tree().process_frame
	return t.wait_to_finish()


func _run(program: String, args: Array) -> Array:
	var out := []
	var code := OS.execute(program, args, out)
	return [code, "".join(out)]
