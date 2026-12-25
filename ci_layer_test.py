"""Uses the layer the way the game does: through the real Vulkan loader, on a software driver."""
import ctypes as C, os, sys, json, threading
folder = os.path.abspath(sys.argv[1]); dll = os.path.join(folder, "nsmb_vk_layer.dll")
json.dump({"file_format_version": "1.2.0", "layer": {"name": "VK_LAYER_TEST_nsmb", "type": "GLOBAL", "library_path": dll,
  "api_version": "1.3.0", "implementation_version": "1", "description": "test",
  "functions": {"vkNegotiateLoaderLayerInterfaceVersion": "vkNegotiateLoaderLayerInterfaceVersion"}}}, open(os.path.join(folder, "l.json"), "w"))
os.environ["VK_ADD_LAYER_PATH"] = folder; os.environ["VK_INSTANCE_LAYERS"] = "VK_LAYER_TEST_nsmb"
C.CDLL("msvcrt")._putenv(b"x=y"); vk = C.WinDLL("vulkan-1")
P, U, Q = C.c_void_p, C.c_uint32, C.c_uint64
class App(C.Structure): _fields_ = [("s", U), ("n", P), ("a", C.c_char_p), ("av", U), ("e", C.c_char_p), ("ev", U), ("api", U)]
class Inst(C.Structure): _fields_ = [("s", U), ("n", P), ("f", U), ("app", P), ("lc", U), ("l", P), ("ec", U), ("e", P)]
class Que(C.Structure): _fields_ = [("s", U), ("n", P), ("f", U), ("fam", U), ("c", U), ("p", P)]
class Dev(C.Structure): _fields_ = [("s", U), ("n", P), ("f", U), ("qc", U), ("q", P), ("lc", U), ("l", P), ("ec", U), ("e", P), ("feat", P)]
app = App(0, None, b"t", 1, b"t", 1, (1 << 22) | (3 << 12)); inst = P()
r = vk.vkCreateInstance(C.byref(Inst(1, None, 0, C.addressof(app), 0, None, 0, None)), None, C.byref(inst)); print("instance", r); assert r == 0
n = U(1); g = (P * 1)(); r = vk.vkEnumeratePhysicalDevices(inst, C.byref(n), g); print("devices", n.value, r); assert n.value
one = C.c_float(1); q = Que(2, None, 0, 0, 1, C.addressof(one)); dev = P()
r = vk.vkCreateDevice(P(g[0]), C.byref(Dev(3, None, 0, 1, C.addressof(q), 0, None, 0, None, None)), None, C.byref(dev)); print("device", r); assert r == 0
vk.vkGetDeviceProcAddr.restype = P; vk.vkGetDeviceProcAddr.argtypes = [P, C.c_char_p]
fn = lambda name, *a, res=None: C.WINFUNCTYPE(res, *a)(vk.vkGetDeviceProcAddr(dev, name))
queue = P(); fn(b"vkGetDeviceQueue", P, U, U, P)(dev, 0, 0, C.addressof(queue)); assert queue.value
class Table(C.Structure): _fields_ = [("version", U), ("device", P), ("slot", P), ("has", P), ("swapchain", P), ("present", P)]
k = C.WinDLL("kernel32"); k.GetModuleHandleW.restype = P; k.GetModuleHandleW.argtypes = [C.c_wchar_p]
h = k.GetModuleHandleW("nsmb_vk_layer.dll"); print("layer loaded by the loader:", bool(h)); assert h
lib = C.CDLL(dll, handle=h); lib.nsmb_vk_hook_table.restype = C.POINTER(Table); t = lib.nsmb_vk_hook_table().contents
d = C.CFUNCTYPE(P)(t.device)(); print("table", t.version, bool(d)); assert d
# the part with thread_local: a placeholder's constants, then its dispatch, on two threads
src = open("core/ext/nv/vk_hook.h", encoding="utf-8").read(); import re
magic = int(re.search(r"VK_HOOK_MAGIC\D*?(0x[0-9A-Fa-f]+|\d+)", src)[1], 0); print("magic", hex(magic))
class Pool(C.Structure): _fields_ = [("s", U), ("n", P), ("f", U), ("fam", U)]
class All(C.Structure): _fields_ = [("s", U), ("n", P), ("pool", Q), ("level", U), ("c", U)]
class Beg(C.Structure): _fields_ = [("s", U), ("n", P), ("f", U), ("i", P)]
class Ran(C.Structure): _fields_ = [("st", U), ("o", U), ("z", U)]
class Lay(C.Structure): _fields_ = [("s", U), ("n", P), ("f", U), ("sc", U), ("sl", P), ("rc", U), ("r", P)]
ran = Ran(0x20, 0, 16); lay = Q(); assert fn(b"vkCreatePipelineLayout", P, P, P, P, res=C.c_int)(dev, C.addressof(Lay(30, None, 0, 0, None, 1, C.addressof(ran))), None, C.addressof(lay)) == 0
calls = []; CALL = C.CFUNCTYPE(None, Q, C.c_int32, P); cb = CALL(lambda c, v, u: calls.append((c, v))); C.CFUNCTYPE(None, U, CALL, P)(t.slot)(1, cb, None)
def work(value):
    pool = Q(); assert fn(b"vkCreateCommandPool", P, P, P, P, res=C.c_int)(dev, C.addressof(Pool(39, None, 0, 0)), None, C.addressof(pool)) == 0
    cmd = P(); assert fn(b"vkAllocateCommandBuffers", P, P, P, res=C.c_int)(dev, C.addressof(All(40, None, pool.value, 0, 1)), C.addressof(cmd)) == 0
    assert fn(b"vkBeginCommandBuffer", P, P, res=C.c_int)(cmd, C.addressof(Beg(42, None, 1, None))) == 0
    for i in range(200):
        fn(b"vkCmdPushConstants", P, Q, U, U, U, P)(cmd, lay, 0x20, 0, 16, C.addressof((U * 4)(magic, 1, value, 0)))
        fn(b"vkCmdDispatch", P, U, U, U)(cmd, 1, 1, 1)
ts = [threading.Thread(target=work, args=(v,)) for v in (11, 22)]; [x.start() for x in ts]; [x.join() for x in ts]
print("calls", len(calls), sorted({v for _, v in calls})); assert len(calls) == 400 and {v for _, v in calls} == {11, 22}
fn(b"vkDestroyDevice", P, P)(dev, None); print("LAYER TEST OK")
