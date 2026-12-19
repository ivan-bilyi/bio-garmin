# ptp.py — talk PTP to a Garmin watch that connects by MTP, over raw USB (libusb from Homebrew).
# Run it through tools/mtp/run.sh, which keeps macOS's ptpcamerad off the watch.
#   python3 -I tools/mtp/ptp.py list                 every object the watch will name, flat (GetObjectHandles
#                                                    with parent 0), with format, size, modification date and path;
#                                                    the dates are the watch clock when each file was written
#   python3 -I tools/mtp/ptp.py del <handle>         delete one object (DeleteObject)
#   python3 -I tools/mtp/ptp.py clock                the Date & Time property (0x5011) and whether it is writable
#   python3 -I tools/mtp/ptp.py clock-set <value>    write it, e.g. 20261219T201511.0 (the Instinct E answers OK
#                                                    but its clock does not move)
# The USB product id defaults to the Instinct E 45 mm's; MTP_PID=0x.... selects another Garmin watch.
import ctypes as C, os, struct, sys
u = C.CDLL('/opt/homebrew/lib/libusb-1.0.dylib')
class Ep(C.Structure):
    _fields_ = [('bLength', C.c_uint8), ('bDescriptorType', C.c_uint8), ('bEndpointAddress', C.c_uint8),
                ('bmAttributes', C.c_uint8), ('wMaxPacketSize', C.c_uint16), ('bInterval', C.c_uint8),
                ('bRefresh', C.c_uint8), ('bSynchAddress', C.c_uint8), ('extra', C.c_void_p), ('extra_length', C.c_int)]
class Alt(C.Structure):
    _fields_ = [('bLength', C.c_uint8), ('bDescriptorType', C.c_uint8), ('bInterfaceNumber', C.c_uint8),
                ('bAlternateSetting', C.c_uint8), ('bNumEndpoints', C.c_uint8), ('bInterfaceClass', C.c_uint8),
                ('bInterfaceSubClass', C.c_uint8), ('bInterfaceProtocol', C.c_uint8), ('iInterface', C.c_uint8),
                ('endpoint', C.POINTER(Ep)), ('extra', C.c_void_p), ('extra_length', C.c_int)]
class Itf(C.Structure):
    _fields_ = [('altsetting', C.POINTER(Alt)), ('num_altsetting', C.c_int)]
class Cfg(C.Structure):
    _fields_ = [('bLength', C.c_uint8), ('bDescriptorType', C.c_uint8), ('wTotalLength', C.c_uint16),
                ('bNumInterfaces', C.c_uint8), ('bConfigurationValue', C.c_uint8), ('iConfiguration', C.c_uint8),
                ('bmAttributes', C.c_uint8), ('MaxPower', C.c_uint8), ('interface', C.POINTER(Itf)),
                ('extra', C.c_void_p), ('extra_length', C.c_int)]
u.libusb_open_device_with_vid_pid.restype = C.c_void_p
u.libusb_open_device_with_vid_pid.argtypes = [C.c_void_p, C.c_uint16, C.c_uint16]
u.libusb_get_device.restype = C.c_void_p; u.libusb_get_device.argtypes = [C.c_void_p]
u.libusb_get_active_config_descriptor.argtypes = [C.c_void_p, C.POINTER(C.POINTER(Cfg))]
u.libusb_claim_interface.argtypes = [C.c_void_p, C.c_int]
u.libusb_release_interface.argtypes = [C.c_void_p, C.c_int]
u.libusb_close.argtypes = [C.c_void_p]
u.libusb_control_transfer.argtypes = [C.c_void_p, C.c_uint8, C.c_uint8, C.c_uint16, C.c_uint16, C.c_void_p, C.c_uint16, C.c_uint]
u.libusb_bulk_transfer.argtypes = [C.c_void_p, C.c_ubyte, C.c_void_p, C.c_int, C.POINTER(C.c_int), C.c_uint]

u.libusb_init(None)
if sys.argv[1:2] not in (['list'], ['del'], ['clock'], ['clock-set']):
    sys.exit('usage: ptp.py list | del <handle> | clock | clock-set <value>')
h = u.libusb_open_device_with_vid_pid(None, 0x091E, int(os.environ.get('MTP_PID', '0x51E8'), 16))
if not h:
    sys.exit('watch not found or not openable')
cfg = C.POINTER(Cfg)()
u.libusb_get_active_config_descriptor(u.libusb_get_device(h), C.byref(cfg))
alt = cfg.contents.interface[0].altsetting[0]
eps = [alt.endpoint[i] for i in range(alt.bNumEndpoints)]
ep_out = next(e.bEndpointAddress for e in eps if e.bmAttributes & 3 == 2 and not e.bEndpointAddress & 0x80)
ep_in = next(e.bEndpointAddress for e in eps if e.bmAttributes & 3 == 2 and e.bEndpointAddress & 0x80)
r = u.libusb_claim_interface(h, alt.bInterfaceNumber)
if r != 0:
    sys.exit('claim failed %d (another program holds the watch?)' % r)

def out(b):
    n = C.c_int(); buf = C.create_string_buffer(b, len(b))
    r = u.libusb_bulk_transfer(h, ep_out, buf, len(b), C.byref(n), 5000)
    if r != 0: raise SystemExit('bulk out error %d' % r)
def inp(timeout=20000, quiet=False):
    buf = C.create_string_buffer(65536); n = C.c_int()
    r = u.libusb_bulk_transfer(h, ep_in, buf, 65536, C.byref(n), timeout)
    if r != 0:
        if quiet: return None
        raise SystemExit('bulk in error %d' % r)
    return buf.raw[:n.value]
while True:     # drop replies left over from an earlier, interrupted run
    stale = inp(300, True)
    if stale is None: break
    print('dropped stale packet: len,type,code,tid =', struct.unpack('<IHHI', stale[:12]))
tid = [0]
def command(code, params=(), data=None):
    tid[0] += 1
    out(struct.pack('<IHHI', 12 + 4 * len(params), 1, code, tid[0]) + b''.join(struct.pack('<I', p) for p in params))
    if data is not None:    # header and payload as two transfers
        out(struct.pack('<IHHI', 12 + len(data), 2, code, tid[0]))
        out(data)
    got = None
    while True:
        pkt = inp()
        length, typ, rcode, rtid = struct.unpack('<IHHI', pkt[:12])
        while len(pkt) < length:
            pkt += inp()
        if rtid != tid[0]:
            print('  (reply type', typ, 'code', hex(rcode), 'for transaction', rtid, 'ignored)'); continue
        if typ == 2:
            got = pkt[12:length]
        elif typ == 3:
            return rcode, got
def ptpstr(b):
    n = b[0]
    return b[1:1 + 2 * n].decode('utf-16-le').rstrip('\x00')
def mkstr(s):
    s += '\x00'
    return bytes([len(s)]) + s.encode('utf-16-le')


def u32s(b):
    n = struct.unpack('<I', b[:4])[0]
    return list(struct.unpack('<%dI' % n, b[4:4 + 4 * n]))
def info(handle):
    rc, d = command(0x1008, (handle,))
    if rc != 0x2001 or not d: return None
    storage, fmt, prot, size = struct.unpack('<IHHI', d[:12])
    parent, assoc = struct.unpack('<IH', d[38:44])
    off = 52
    vals = []
    for _ in range(3):      # Filename, DateCreated, DateModified
        n = d[off]; vals.append(d[off + 1:off + 1 + 2 * n].decode('utf-16-le', 'replace').rstrip('\x00')); off += 1 + 2 * n
    return dict(h=handle, parent=parent, fmt=fmt, size=size, assoc=assoc, name=vals[0], created=vals[1], modified=vals[2], prot=prot)
try:
    print('open session', hex(command(0x1002, (1,))[0]))
    if sys.argv[1] == 'del':
        hnd = int(sys.argv[2]); i = info(hnd)
        print('deleting', i)
        rc, _ = command(0x100B, (hnd, 0))
        print('delete response', hex(rc), '(0x2001 = OK)')
    elif sys.argv[1] == 'list':
        rc, d = command(0x1004)
        print('storages', [hex(x) for x in u32s(d)] if d else hex(rc))
        rc, d = command(0x1007, (0xFFFFFFFF, 0, 0))
        hs = u32s(d) if rc == 0x2001 and d else []
        print('all objects (parent 0):', len(hs), 'response', hex(rc))
        rc2, d2 = command(0x1007, (0xFFFFFFFF, 0, 0xFFFFFFFF))
        print('root objects:', len(u32s(d2)) if d2 else 0, 'response', hex(rc2))
        rows = [info(x) for x in hs]
        names = {r['h']: r['name'] for r in rows if r}
        def path(r):
            p, parts, seen = r['parent'], [r['name']], 0
            while p and p != 0xFFFFFFFF and seen < 20:
                parts.append(names.get(p, '?%d' % p)); p = next((x['parent'] for x in rows if x and x['h'] == p), 0); seen += 1
            return '/'.join(reversed(parts))
        for r in rows:
            if r: print('%9d fmt=%04x prot=%d size=%8d mod=%-20s %s' % (r['h'], r['fmt'], r['prot'], r['size'], r['modified'], path(r)))
    if sys.argv[1] in ('clock', 'clock-set'):
        rc, data = command(0x1015, (0x5011,))
        print('watch clock (0x5011):', ptpstr(data) if rc == 0x2001 and data else '-', 'response', hex(rc))
        rc, d = command(0x1014, (0x5011,))
        if rc == 0x2001 and d:
            code, dtype, getset = struct.unpack('<HHB', d[:5])
            print('property', hex(code), 'datatype', hex(dtype), 'getset', getset, '(1 = writable)')
        else:
            print('property description: response', hex(rc))
        if sys.argv[1] == 'clock-set':
            rc, _ = command(0x1016, (0x5011,), mkstr(sys.argv[2]))
            print('set', sys.argv[2], 'response', hex(rc), '(0x2001 = OK)')
            rc, data = command(0x1015, (0x5011,))
            print('watch clock now:', ptpstr(data) if rc == 0x2001 and data else '-', 'response', hex(rc))
    print('close session', hex(command(0x1003)[0]))
finally:
    u.libusb_release_interface(h, alt.bInterfaceNumber)
    u.libusb_close(h)
