# Resolves a derivation as Nix does before keying its build trace: each input
# derivation's outputs become plain sources. Only for inputs that are
# input-addressed (their output paths are known without building).
#
#   resolve.py SHOW_JSON DRV   (SHOW_JSON from `nix derivation show -r DRV`)
import json, sys

show, drv = json.load(open(sys.argv[1]))["derivations"], sys.argv[2]
d = show[drv]
srcs = set(d["inputs"]["srcs"])
for dep, want in d["inputs"]["drvs"].items():
    if want["dynamicOutputs"]:
        sys.exit(f"{dep}: dynamic outputs are not supported")
    for o in want["outputs"]:
        path = show[dep]["outputs"][o].get("path")
        if path is None:
            sys.exit(f"{dep}^{o} is content-addressed: its realisation is needed")
        srcs.add(path)
d["inputs"] = {"drvs": {}, "srcs": sorted(srcs)}
json.dump(d, sys.stdout)
