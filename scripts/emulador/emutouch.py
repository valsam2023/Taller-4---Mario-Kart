"""Toques reales multitáctiles en el emulador de Android vía su API gRPC local (127.0.0.1:8554).
Equivale a poner varios dedos en la pantalla: el sistema los recibe como un teclado táctil real."""
import glob, os, re, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "gen"))
import grpc
import emulator_controller_pb2 as pb, emulator_controller_pb2_grpc as rpc

def _ini():
    for f in glob.glob(os.path.expandvars(r"%LOCALAPPDATA%\Temp\avd\running\pid_*.ini")):
        t = open(f, encoding="utf-8").read()
        port = re.search(r"grpc.port=(\d+)", t); tok = re.search(r"grpc.token=(.+)", t)
        if port: return int(port.group(1)), (tok.group(1).strip() if tok else None)
    raise RuntimeError("emulador no encontrado")

NW, NH = 1080, 2424    # panel natural (vertical)

class Screen:
    """Convierte píxeles de pantalla horizontal (sw x sh) a coordenadas naturales del panel."""
    def __init__(self, sw, sh, rotation=1):
        self.sw, self.sh, self.rot = sw, sh, rotation
    def nat(self, x, y):
        if self.rot == 1:   # 90° (cabeza hacia la izquierda): x_nat = y ; y_nat = NH - x   (se confirma calibrando)
            return int(y * NW / self.sh), int((self.sw - x) * NH / self.sw)
        if self.rot == 3:   # 270°
            return int((self.sh - y) * NW / self.sh), int(x * NH / self.sw)
        return int(x), int(y)

class Fingers:
    def __init__(self, screen):
        port, token = _ini()
        ch = grpc.insecure_channel(f"127.0.0.1:{port}")
        self.stub = rpc.EmulatorControllerStub(ch)
        self.meta = (("authorization", f"Bearer {token}"),) if token else ()
        self.screen = screen; self.pos = {}
    def _send(self):
        touches = [pb.Touch(x=x, y=y, identifier=i, pressure=512 if p else 0, touch_major=0) for i, (x, y, p) in self.pos.items()]
        self.stub.sendTouch(pb.TouchEvent(touches=touches), metadata=self.meta, timeout=3)
    def move(self, ident, sx, sy):
        x, y = self.screen.nat(sx, sy); self.pos[ident] = (x, y, True); self._send()
    def up(self, ident):
        if ident in self.pos:
            x, y, _ = self.pos[ident]; self.pos[ident] = (x, y, False); self._send(); del self.pos[ident]
    def release_all(self):
        for i in list(self.pos): self.up(i)
