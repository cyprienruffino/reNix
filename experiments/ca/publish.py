# Publishes a cross build as the output of a native content-addressed
# derivation: a binary cache with its NAR, its narinfo under the CA path, and
# a signed realisation for the native derivation (resolved).
#
#   publish.py CACHE SECRET_KEY CROSS_OUTPUT RESOLVED_DRV
import base64, hashlib, json, os, subprocess, sys
import nacl.signing
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from capath import ca_path, nix32

cache, key_file, path, resolved_drv = sys.argv[1:5]
base = os.path.basename(path)
nar = subprocess.run(["nix-store", "--dump", path], check=True, capture_output=True).stdout
if base.split("-")[0].encode() in nar:
    sys.exit(f"{path} refers to itself: not supported yet")
refs = subprocess.run(["nix-store", "-q", "--references", path], check=True, capture_output=True, text=True).stdout.split()
name = base.split("-", 1)[1]
nar_hash = hashlib.sha256(nar).digest()
out = ca_path(nar_hash, name, refs)
out_base = os.path.basename(out)

os.makedirs(f"{cache}/nar", exist_ok=True)
with open(f"{cache}/nix-cache-info", "w") as f:
    f.write("StoreDir: /nix/store\nWantMassQuery: 1\nPriority: 30\n")
nar_file = f"nar/{nix32(nar_hash)}.nar"
with open(f"{cache}/{nar_file}", "wb") as f:
    f.write(nar)
with open(f"{cache}/{out_base.split('-')[0]}.narinfo", "w") as f:
    f.write(f"StorePath: {out}\nURL: {nar_file}\nCompression: none\n"
            f"NarHash: sha256:{nix32(nar_hash)}\nNarSize: {len(nar)}\n"
            f"References: {' '.join(sorted(os.path.basename(r) for r in refs))}\n"
            f"CA: fixed:r:sha256:{nix32(nar_hash)}\n")

# The realisation: what's signed is its JSON without signatures (nlohmann's
# compact dump, keys sorted)
key_name, secret = open(key_file).read().strip().split(":", 1)
signer = nacl.signing.SigningKey(base64.b64decode(secret)[:32])
drv = os.path.basename(resolved_drv)
fingerprint = json.dumps({"key": {"drvPath": drv, "outputName": "out"}, "value": {"outPath": out_base}},
                         separators=(",", ":"), sort_keys=True)
sig = base64.b64encode(signer.sign(fingerprint.encode()).signature).decode()
os.makedirs(f"{cache}/build-trace-v2/{drv}", exist_ok=True)
with open(f"{cache}/build-trace-v2/{drv}/out.doi", "w") as f:
    json.dump({"outPath": out_base, "signatures": [f"{key_name}:{sig}"]}, f, separators=(",", ":"))
print(out)
