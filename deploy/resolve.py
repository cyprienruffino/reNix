# Resolves a derivation as Nix does before keying its build trace: each input
# derivation's outputs become plain sources, and where the derivation refers
# to a content-addressed input's output by its placeholder, the placeholder
# becomes that output's path.
#
#   resolve.py SHOW_JSON DRV [CA_INPUTS_JSON]
#   resolve.py --ca-inputs SHOW_JSON DRV
#
# SHOW_JSON is `nix derivation show -r DRV`'s. CA_INPUTS_JSON gives each
# content-addressed input's outputs, {drv: {output: {placeholder, path}}}:
# the placeholder from Nix (builtins.outputOf), the path as published.
# --ca-inputs lists those inputs, "drv output" per line.
import json, os, sys

ca_mode = sys.argv[1] == "--ca-inputs"
args = sys.argv[2:] if ca_mode else sys.argv[1:]
show, drv = json.load(open(args[0]))["derivations"], args[1]
d = show[drv]

def ca_outputs():
    for dep, want in d["inputs"]["drvs"].items():
        if want["dynamicOutputs"]:
            sys.exit(f"{dep}: dynamic outputs are not supported")
        for o in want["outputs"]:
            if show[dep]["outputs"][o].get("path") is None:
                yield dep, o

if ca_mode:
    for dep, o in ca_outputs():
        print(dep, o)
    sys.exit()

ca = json.load(open(args[2])) if len(args) > 2 else {}
srcs, rewrites = set(d["inputs"]["srcs"]), {}
for dep, want in d["inputs"]["drvs"].items():
    for o in want["outputs"]:
        path = show[dep]["outputs"][o].get("path")
        if path is None:
            try:
                path = ca[dep][o]["path"]
            except KeyError:
                sys.exit(f"{dep}^{o} is content-addressed and unpublished")
            rewrites[ca[dep][o]["placeholder"]] = path
        srcs.add(os.path.basename(path))

def rewrite(s):
    for placeholder, path in rewrites.items():
        s = s.replace(placeholder, path)
    return s

d["inputs"] = {"drvs": {}, "srcs": sorted(srcs)}
d["builder"] = rewrite(d["builder"])
d["args"] = [rewrite(a) for a in d["args"]]
d["env"] = {k: rewrite(v) for k, v in d["env"].items()}
json.dump(d, sys.stdout)
