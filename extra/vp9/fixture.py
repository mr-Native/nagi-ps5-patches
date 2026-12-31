"""Generate the private test header from one fixed FFmpeg testsrc2 frame."""
import hashlib
from pathlib import Path
import subprocess
import sys

ivf = Path(__file__).with_name("first.ivf")
packet = ivf.read_bytes()
if hashlib.sha256(packet).hexdigest() != "71ebd694742dc2b9aee5aa489bd710f7019fc148adda6d692b49dd454c4fb51e":
    sys.exit("Unexpected VP9 fixture")

raw = subprocess.check_output([
    "ffmpeg", "-nostdin", "-v", "error", "-xerror", "-hwaccel", "none",
    "-c:v", "vp9", "-i", str(ivf), "-frames:v", "1", "-pix_fmt", "nv12",
    "-f", "rawvideo", "pipe:1",
])
if hashlib.sha256(raw).hexdigest() != "7a6ba904cb350b44f0fbaf6553321df91d15e5bdd6a0f9aed071e5306ff6e1d9":
    sys.exit("Unexpected CPU reference")

with Path(sys.argv[1]).open("w", encoding="ascii", newline="\n") as header:
    for name, data in [("TrialFrame", packet[44:]), ("TrialExpected", raw)]:
        print("static const unsigned char " + name + "[] = {", file=header)
        for i in range(0, len(data), 32):
            print(",".join(map(str, data[i:i+32])) + ",", file=header)
        print("};", file=header)
