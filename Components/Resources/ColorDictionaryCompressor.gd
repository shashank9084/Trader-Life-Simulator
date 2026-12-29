

class_name ColorDictionaryCompressor
extends RefCounted

const COMPRESSION_MODE := FileAccess.COMPRESSION_ZSTD
const HEADER_SIZE := 8
const ENTRY_SIZE := 20
const MAX_ENTRIES := 1 << 20  # ~20 MB uncompressed; raise if you need more


static func compress(data: Dictionary[int, Color]) -> PackedByteArray:
	var count := data.size()
	var raw := PackedByteArray()
	raw.resize(4 + count * ENTRY_SIZE)
	raw.encode_u32(0, count)

	var offset := 4
	for index: int in data:
		var color: Color = data[index]
		raw.encode_s32(offset, index)
		raw.encode_float(offset + 4, color.r)
		raw.encode_float(offset + 8, color.g)
		raw.encode_float(offset + 12, color.b)
		raw.encode_float(offset + 16, color.a)
		offset += ENTRY_SIZE

	var compressed := raw.compress(COMPRESSION_MODE)

	var result := PackedByteArray()
	result.resize(HEADER_SIZE)
	result.encode_u32(0, raw.size())
	result.encode_u32(4, count)
	result.append_array(compressed)
	return result


static func decompress(data: PackedByteArray) -> Dictionary[int, Color]:
	var result: Dictionary[int, Color] = {}

	if data.size() < HEADER_SIZE:
		return result

	var raw_size := data.decode_u32(0)
	var expected_count := data.decode_u32(4)

	if expected_count > MAX_ENTRIES or raw_size != 4 + expected_count * ENTRY_SIZE:
		return result

	var raw := data.slice(HEADER_SIZE).decompress(raw_size, COMPRESSION_MODE)
	if raw.size() != raw_size or raw.decode_u32(0) != expected_count:
		return result

	for offset in range(4, raw_size, ENTRY_SIZE):
		result[raw.decode_s32(offset)] = Color(
			raw.decode_float(offset + 4),
			raw.decode_float(offset + 8),
			raw.decode_float(offset + 12),
			raw.decode_float(offset + 16)
		)

	return result
