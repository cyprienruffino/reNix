# Adds a signed build trace entry to a file binary cache: "the output `out` of
# RESOLVED_DRV is OUT_PATH". Nix has no command for an entry it didn't build
# itself; it checks this one when it substitutes it.
#
#   sign-trace.py CACHE SECRET_KEY_FILE RESOLVED_DRV OUT_PATH
import base64, json, os, sys
import nacl.signing

cache, key_file, drv, out = sys.argv[1:5]
drv, out = os.path.basename(drv), os.path.basename(out)
name, secret = open(key_file).read().strip().split(":", 1)
signer = nacl.signing.SigningKey(base64.b64decode(secret)[:32])
# What's signed: the entry without its signatures, as compact sorted JSON
fingerprint = json.dumps({"key": {"drvPath": drv, "outputName": "out"},
                          "value": {"outPath": out}},
                         separators=(",", ":"), sort_keys=True)
sig = base64.b64encode(signer.sign(fingerprint.encode()).signature).decode()
os.makedirs(f"{cache}/build-trace-v2/{drv}", exist_ok=True)
with open(f"{cache}/build-trace-v2/{drv}/out.doi", "w") as f:
    json.dump({"outPath": out, "signatures": [f"{name}:{sig}"]}, f, separators=(",", ":"))
