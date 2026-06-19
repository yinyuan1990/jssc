class_name ByteBuf
extends RefCounted

# 小端字节缓冲, 语义对齐后端 dezhouRacing 的 ByteWriter / ByteReader:
#  - 整数小端
#  - 字符串 UTF16LE 定长(每字符 2 字节, 末尾补 0)
#  - 金币/分数为 8 字节 IEEE754 double 小端

var _sp := StreamPeerBuffer.new()

func _init(bytes: PackedByteArray = PackedByteArray()) -> void:
	_sp.big_endian = false
	if bytes.size() > 0:
		_sp.data_array = bytes
		_sp.seek(0)

# ---------------- 写 ----------------
func u8(v: int) -> ByteBuf:
	_sp.put_u8(v & 0xFF)
	return self

func u16(v: int) -> ByteBuf:
	_sp.put_u16(v & 0xFFFF)
	return self

func u32(v: int) -> ByteBuf:
	_sp.put_u32(v & 0xFFFFFFFF)
	return self

func f64(v: float) -> ByteBuf:
	_sp.put_double(v)
	return self

# 定长 UTF16LE 字符串(char_len 个字符, 占 char_len*2 字节)
func utf16(s: String, char_len: int) -> ByteBuf:
	var str := s if s != null else ""
	for i in range(char_len):
		var c := 0
		if i < str.length():
			c = str.unicode_at(i)
		_sp.put_u16(c & 0xFFFF)
	return self

func bytes() -> PackedByteArray:
	return _sp.data_array

# ---------------- 读 ----------------
func r_u8() -> int:
	return _sp.get_u8()

func r_u16() -> int:
	return _sp.get_u16()

func r_u32() -> int:
	return _sp.get_u32()

func r_f64() -> float:
	return _sp.get_double()

func r_utf16(char_len: int) -> String:
	var out := ""
	for i in range(char_len):
		var c := _sp.get_u16()
		if c != 0:
			out += char(c)
	return out

func skip(n: int) -> void:
	_sp.seek(_sp.get_position() + n)

func remaining() -> int:
	return _sp.get_size() - _sp.get_position()

func size() -> int:
	return _sp.get_size()
