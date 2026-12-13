## A campaign save as a block of text, to carry between browsers or machines: the
## save's JSON, gzipped, in base64, behind a short tag. Browser saves live in the
## site's storage, so clearing it (or switching device) would otherwise lose them.
class_name SaveCode
extends RefCounted

const TAG := "BSAVE1:"


static func encode(json_text: String) -> String:
	var raw := json_text.to_utf8_buffer()
	return TAG + Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))


## The save inside a code, or {} if the code isn't a campaign save.
static func decode(code: String) -> Dictionary:
	var c := code.strip_edges()
	if not c.begins_with(TAG):
		return {}
	var body := c.substr(TAG.length()).replace(" ", "").replace("\n", "").replace("\r", "")
	# Check it's base64 first: the decoder complains loudly about anything else.
	var re := RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$")
	if body.length() % 4 != 0 or re.search(body) == null:
		return {}
	var packed := Marshalls.base64_to_raw(body)
	if packed.is_empty():
		return {}
	var raw := packed.decompress_dynamic(4 * 1024 * 1024, FileAccess.COMPRESSION_GZIP)
	if raw.is_empty():
		return {}
	var data = JSON.parse_string(raw.get_string_from_utf8())
	if not (data is Dictionary) or not data.has("bank") or not data.has("seed"):
		return {}
	return data
