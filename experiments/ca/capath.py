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

def ca_path(nar_sha256: bytes, name: str, references: list, self_ref: bool = False) -> str:
    kind = ":".join(["source"] + sorted(references) + (["self"] if self_ref else []))
    return store_path(kind, nar_sha256.hex(), name)

def masked_hash(nar: bytes, hash_part: bytes):
    """Nix's MaskedHashSink: SHA-256 of the NAR with every occurrence of its
    own hash zeroed, followed by "|<position>" for each. Returns the hash and
    the positions."""
    positions, i = [], nar.find(hash_part)
    while i != -1:
        positions.append(i)
        i = nar.find(hash_part, i + len(hash_part))
    h = hashlib.sha256(nar.replace(hash_part, b"\0" * len(hash_part)))
    for pos in positions:
        h.update(f"|{pos}".encode())
    return h.digest(), positions

def make_ca(path: str):
    """The CA path of an input-addressed store path, keeping its references,
    its NAR rewritten for that path, its references, and its content hash
    (the masked one, as the CA field gives it)."""
    base = path.split("/")[-1]
    hash_part, name = base.split("-", 1)
    nar = subprocess.run(["nix-store", "--dump", path], check=True, capture_output=True).stdout
    refs = subprocess.run(["nix-store", "-q", "--references", path], check=True, capture_output=True, text=True).stdout.split()
    self_ref = path in refs
    others = [r for r in refs if r != path]
    if self_ref:
        h, _ = masked_hash(nar, hash_part.encode())
    else:
        h = hashlib.sha256(nar).digest()
    out = ca_path(h, name, others, self_ref)
    new_nar = nar.replace(hash_part.encode(), out.split("/")[-1].split("-")[0].encode()) if self_ref else nar
    return out, new_nar, others + ([out] if self_ref else []), h

if __name__ == "__main__":
    print(make_ca(sys.argv[1])[0])
