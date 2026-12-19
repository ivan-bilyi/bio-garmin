# send.py — copy one file into a folder of a Garmin watch that connects by MTP, through libmtp
# (Homebrew libmtp). libmtp's own mtp-sendfile cannot resolve folder paths on the Instinct E, so the
# folder is given by its object id (from `ptp.py list` or `mtp-filetree`; Garmin/Apps for a face).
# Run it through tools/mtp/run.sh, then read the copy back with mtp-getfile and compare.
#   python3 -I tools/mtp/send.py <local file> <folder object id> <name on the watch>
import ctypes as C, os, sys, time
lib = C.CDLL('/opt/homebrew/lib/libmtp.dylib')
class FileT(C.Structure):
    pass
FileT._fields_ = [('item_id', C.c_uint32), ('parent_id', C.c_uint32), ('storage_id', C.c_uint32),
                  ('filename', C.c_char_p), ('filesize', C.c_uint64), ('modificationdate', C.c_long),
                  ('filetype', C.c_int), ('next', C.POINTER(FileT))]
lib.LIBMTP_Get_First_Device.restype = C.c_void_p
lib.LIBMTP_Send_File_From_File.argtypes = [C.c_void_p, C.c_char_p, C.POINTER(FileT), C.c_void_p, C.c_void_p]
lib.LIBMTP_Dump_Errorstack.argtypes = [C.c_void_p]
lib.LIBMTP_Release_Device.argtypes = [C.c_void_p]
lib.LIBMTP_Get_Storage.argtypes = [C.c_void_p, C.c_int]
local, parent, name = sys.argv[1], int(sys.argv[2]), sys.argv[3]
lib.LIBMTP_Init()
dev = lib.LIBMTP_Get_First_Device()
if not dev:
    sys.exit('no MTP device')
lib.LIBMTP_Get_Storage(dev, 0)
f = FileT(item_id=0, parent_id=parent, storage_id=0x00020001, filename=name.encode(),
          filesize=os.path.getsize(local), modificationdate=int(time.time()), filetype=44, next=None)
r = lib.LIBMTP_Send_File_From_File(dev, local.encode(), C.byref(f), None, None)
if r != 0:
    lib.LIBMTP_Dump_Errorstack(dev)
print('send', 'OK' if r == 0 else 'FAILED', 'new id', f.item_id, 'parent', f.parent_id)
lib.LIBMTP_Release_Device(dev)
sys.exit(r)
