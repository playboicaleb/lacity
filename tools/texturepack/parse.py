import sys, struct, lz4.block, zstandard
data = open(sys.argv[1], 'rb').read()
if not data.startswith(b'<roblox!'):
    print('no es binario', data[:40]); sys.exit()
pos = 32
classes, names = {}, {}
props = []
def strings(buf, n):
    out, p = [], 0
    for _ in range(n):
        l = struct.unpack_from('<I', buf, p)[0]; p += 4
        out.append(buf[p:p+l]); p += l
    return out
def ints(buf, n):  # interleaved, zigzag
    raw = bytes(buf[(i % 4) * n + i // 4] for i in range(4 * n))
    vals = []
    for i in range(n):
        b = bytes(raw[i*4:(i+1)*4]); u = int.from_bytes(b, 'big')
        vals.append((u >> 1) ^ -(u & 1))
    return vals
while pos < len(data):
    name = data[pos:pos+4]; clen, ulen = struct.unpack_from('<II', data, pos+4); pos += 16
    if clen == 0:
        body = data[pos:pos+ulen]; pos += ulen
    else:
        c = data[pos:pos+clen]; pos += clen
        body = zstandard.ZstdDecompressor().decompress(c, max_output_size=ulen) if c[:4] == b'\x28\xb5\x2f\xfd' else lz4.block.decompress(c, uncompressed_size=ulen)
    if name == b'INST':
        cid, nl = struct.unpack_from('<iI', body, 0)
        cname = body[8:8+nl].decode(); classes[cid] = cname
        cnt = struct.unpack_from('<I', body, 8+nl+1)[0]
        ids = ints(body[8+nl+5:], cnt)
        acc, ref = 0, []
        for d in ids: acc += d; ref.append(acc)
        classes[cid] = (cname, ref)
    elif name == b'PROP':
        cid, nl = struct.unpack_from('<iI', body, 0)
        pname = body[8:8+nl].decode(); t = body[8+nl]
        props.append((cid, pname, t, body[9+nl:]))
    elif name == b'END\x00':
        break
for cid, (cname, ref) in classes.items():
    if cname != 'MaterialVariant': continue
    vals = {}
    for c2, pname, t, rest in props:
        if c2 != cid: continue
        if t == 0x01:
            vals[pname] = [s.decode(errors='replace') for s in strings(rest, len(ref))]
        else:
            vals.setdefault('_types', []).append(f'{pname}:{t}:{rest[:80].hex()}')
    for i in range(len(ref)):
        print('MV', {k: v[i] for k, v in vals.items() if k != '_types'})
    print('otros', vals.get('_types'))
