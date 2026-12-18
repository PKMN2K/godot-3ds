extends RefCounted
## All editor and ARM playback uses signed 24 kHz mono. Decode Nintendo
## DSP-ADPCM at the original rate before resampling. Never trust file offsets.
const RATE := 24000
const MAX_SECONDS := 600

# Mono IMA ADPCM, one independent predictor per 512-byte block. The final
# block is short. The original sample count disambiguates a half-full byte.
const IMA_SAMPLES := 1017
const IMA_BYTES := 512
const STEPS := [7,8,9,10,11,12,13,14,16,17,19,21,23,25,28,31,
	34,37,41,45,50,55,60,66,73,80,88,97,107,118,130,143,
	157,173,190,209,230,253,279,307,337,371,408,449,494,544,598,658,
	724,796,876,963,1060,1166,1282,1411,1552,1707,1878,2066,2272,2499,
	2749,3024,3327,3660,4026,4428,4871,5358,5894,6484,7132,7845,8630,
	9493,10442,11487,12635,13899,15289,16818,18500,20350,22385,24623,27086,29794,32767]
const ADJUST := [-1,-1,-1,-1,2,4,6,8]

var error := ""
var loop_start := 0.0
var loop_end := 0.0

func fail(message: String) -> PackedByteArray:
	error = message
	return PackedByteArray()

func decode(b: PackedByteArray, ext: String) -> PackedByteArray:
	error = ""
	loop_start = 0
	loop_end = 0
	if b.size()<32 or b.size()>67108864:
		return fail("Choose a complete audio file under 64 MiB.")
	var stream: AudioStream
	match ext.to_lower():
		"bcwav","bcstm": stream = _dsp(b)
		"wav": stream = AudioStreamWAV.load_from_buffer(b)
		"mp3": stream = AudioStreamMP3.load_from_buffer(b)
		"ogg": stream = AudioStreamOggVorbis.load_from_buffer(b)
	if not stream or stream.get_length()<=0 or stream.get_length()>MAX_SECONDS:
		return fail("Use WAV, MP3, Ogg Vorbis or little-endian DSP BCWAV / BCSTM up to 10 minutes.")
	if stream is AudioStreamWAV:
		if stream.loop_mode and stream.loop_end>stream.loop_begin:
			loop_start = float(stream.loop_begin)/stream.mix_rate
			loop_end = float(stream.loop_end)/stream.mix_rate
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
		if stream.format==AudioStreamWAV.FORMAT_16_BITS and stream.mix_rate==RATE and not stream.stereo:
			return stream.data
	var player := stream.instantiate_playback()
	if not player:
		return fail("This recording could not be decoded.")
	player.start()
	var n := roundi(stream.get_length()*RATE)
	var pcm := PackedByteArray()
	pcm.resize(n*2)
	var pos := 0
	while pos<n:
		var frames := player.mix_audio(float(AudioServer.get_mix_rate())/RATE,mini(16384,n-pos))
		if frames.is_empty():
			break
		for sample in frames:
			pcm.encode_s16(2*pos,clampi(roundi((sample.x+sample.y)*16384),-32768,32767))
			pos += 1
	player.stop()
	pcm.resize(2*pos)
	return pcm if pos else fail("No audio samples were found.")

static func wave(pcm: PackedByteArray, hz := RATE) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = hz
	w.data = pcm
	return w

func _dsp(b: PackedByteArray) -> AudioStreamWAV:
	if b.size()<128 or b.decode_u16(4)!=0xfeff:
		return null
	var stream := b.slice(0,4).get_string_from_ascii()=="CSTM"
	if not stream and b.slice(0,4).get_string_from_ascii()!="CWAV":
		return null
	var info := b.decode_u32(24)+8
	var data := b.decode_u32(48 if stream else 36)+8
	if info+24>b.size() or data>b.size():
		return null
	var h := info+b.decode_u32(info+4) if stream else info
	var table := info+b.decode_u32(info+20) if stream else info+20
	if h+(56 if stream else 20)>b.size() or table+4>b.size() or b[h]!=2:
		return null
	var rate := b.decode_u32(h+4)
	var n := b.decode_u32(h+12)
	var channels := b.decode_u32(table)
	if rate<4000 or rate>96000 or n<1 or n>mini(rate*MAX_SECONDS,32000000) or channels<1 or channels>2 or table+4+8*channels>b.size():
		return null
	var size := b.decode_u32(h+20) if stream else b.size()
	var samples := b.decode_u32(h+24) if stream else n
	var last := b.decode_u32(h+36) if stream else size
	if samples<1 or (stream and (samples%14 or samples/14*8>size or size>b.size())):
		return null
	if stream:
		data += b.decode_u32(h+52)
	var pcm := PackedByteArray()
	pcm.resize(n*2)
	for channel in channels:
		var ref := table+b.decode_u32(table+8+8*channel)
		if ref+(8 if stream else 16)>b.size():
			return null
		var coeff := ref+b.decode_u32(ref+(4 if stream else 12))
		if coeff+46>b.size():
			return null
		var a := b.decode_s16(coeff+34)
		var d := b.decode_s16(coeff+36)
		var base := data if stream else data+b.decode_u32(ref+4)
		for block in range(0,n,samples):
			var length := mini(samples,n-block)
			var p := base+(block/samples)*channels*size+channel*(last if block+length==n else size)
			if p+(length+13)/14*8>b.size():
				return null
			for frame in range(0,length,14):
				var pair := coeff+(b[p]>>4)*4
				if pair>=coeff+32:
					return null
				var scale := 1<<(b[p]&15)
				var x := b.decode_s16(pair)
				var y := b.decode_s16(pair+2)
				for k in mini(14,length-frame):
					var nibble := (b[p+1+(k>>1)]>>(4 if k%2==0 else 0))&15
					var v := clampi(((((nibble^8)-8)*scale)<<11)+1024+x*a+y*d>>11,-32768,32767)
					d = a
					a = v
					var offset := 2*(block+frame+k)
					pcm.encode_s16(offset,pcm.decode_s16(offset)+v/channels)
				p += 8
	if b[h+1] and b.decode_u32(h+8)<n:
		loop_start = float(b.decode_u32(h+8))/rate
		loop_end = float(n)/rate
	return wave(pcm,rate)

# Two overlapping Hann-like triangular grains keep pitch independent of duration.
static func render(pcm: PackedByteArray, row: Dictionary) -> PackedByteArray:
	var speed := float(row.speed)
	var pitch := pow(2.0,float(row.pitch)/12.0)
	var gain := float(row.volume)/100.0
	if speed==1 and pitch==1 and gain==1:
		return pcm
	var n := pcm.size()/2
	var result := PackedByteArray()
	result.resize(2*roundi(n/speed))
	var hop := 600
	for i in result.size()/2:
		var t := i%hop
		var a := clampi(roundi(i*speed+t*(pitch-speed)),0,n-1)
		var b := clampi(roundi(i*speed+(t-hop)*(pitch-speed)),0,n-1)
		var v := lerpf(pcm.decode_s16(2*a),pcm.decode_s16(2*b),float(t)/hop)
		result.encode_s16(2*i,clampi(roundi(v*gain),-32768,32767))
	return result

static func compressed_size(n: int) -> int:
	var tail := n%IMA_SAMPLES
	return n/IMA_SAMPLES*IMA_BYTES+(4+tail/2 if tail else 0)

static func compress_ima(pcm: PackedByteArray) -> PackedByteArray:
	var data := PackedByteArray()
	var n := pcm.size()/2
	if n<1 or pcm.size()%2 or data.resize(compressed_size(n))!=OK:
		return PackedByteArray()
	var index := 0
	if n>1:
		var first := absi(pcm.decode_s16(2)-pcm.decode_s16(0))
		while index<88 and STEPS[index]<first:
			index += 1
	var pos := 0
	for start in range(0,n,IMA_SAMPLES):
		var value := pcm.decode_s16(2*start)
		data.encode_s16(pos,value)
		data[pos+2] = index
		data[pos+3] = 0
		pos += 4
		var count := mini(IMA_SAMPLES,n-start)
		for i in range(1,count):
			var delta := pcm.decode_s16(2*(start+i))-value
			var step: int = STEPS[index]
			var code := mini(7,(absi(delta)<<2)/step)
			var diff := step>>3
			if code&4:
				diff += step
			if code&2:
				diff += step>>1
			if code&1:
				diff += step>>2
			index = clampi(index+ADJUST[code],0,88)
			if delta<0:
				diff = -diff
				code |= 8
			value = clampi(value+diff,-32768,32767)
			if i&1:
				data[pos] = code
			else:
				data[pos] |= code<<4
				pos += 1
	return data
