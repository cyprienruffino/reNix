# The content-addressed store path a CA derivation's output gets: Nix's
# makeFixedOutputPath for NAR + SHA-256 ("source" type, with references)
import hashlib, subprocess, sys

ALPHABET = "0123456789abcdfghijklmnpqrsvwxyz"

def nix32(data: bytes) -> str:
    n = (len(data) * 8 - 1) // 5 + 1
    out = []
    for i in range(n - 1, -1, -1):
        b = i * 5
        c = b // 8
        j = b % 8
        v = data[c] >> j
        if c + 1 < len(data):
            v |= data[c + 1] << (8 - j)
        out.append(ALPHABET[v & 0x1f])
    return "".join(out)

def compress(h: bytes, size: int = 20) -> bytes:
    out = bytearray(size)
    for i, b in enumerate(h):
        out[i % size] ^= b
    return bytes(out)

def store_path(kind: str, inner_hex: str, name: str, store="/nix/store") -> str:
    s = f"{kind}:sha256:{inner_hex}:{store}:{name}"
    return f"{store}/{nix32(compress(hashlib.sha256(s.encode()).digest()))}-{name}"

def ca_path(nar_sha256: bytes, name: str, references: list) -> str:
    kind = ":".join(["source"] + sorted(references))
    return store_path(kind, nar_sha256.hex(), name)

if __name__ == "__main__":
    path = sys.argv[1]
    nar = subprocess.run(["nix-store", "--dump", path], check=True, capture_output=True).stdout
    refs = subprocess.run(["nix-store", "-q", "--references", path], check=True, capture_output=True, text=True).stdout.split()
    name = path.split("/")[-1].split("-", 1)[1]
    print(ca_path(hashlib.sha256(nar).digest(), name, refs))
