# Resolves a derivation as Nix does before keying its build trace: each input
# derivation's outputs become plain sources, and where the derivation refers
# to a content-addressed input's output by its placeholder, the placeholder
# becomes that output's path.
#
#   resolve.py SHOW_JSON DRV [INPUTS_JSON]
#   resolve.py --ca-inputs SHOW_JSON DRV
#   resolve.py --fixed-inputs SHOW_JSON DRV
#
# SHOW_JSON is `nix derivation show -r DRV`'s, which leaves out the paths
# of content-addressed outputs, fixed (downloads) or floating. INPUTS_JSON
# gives them for DRV's inputs, {drv: {output: {path, placeholder?}}}: a
# fixed output's from Nix (nix-store -q --outputs), a floating one's as
# published, with the placeholder Nix refers to it by (builtins.outputOf).
# --ca-inputs and --fixed-inputs list those inputs, "drv output" per line.
import json, os, sys

mode = sys.argv[1] if sys.argv[1].startswith("--") else None
args = sys.argv[2:] if mode else sys.argv[1:]
show, drv = json.load(open(args[0]))["derivations"], args[1]
d = show[drv]

def ca_outputs(fixed):
    for dep, want in d["inputs"]["drvs"].items():
        if want["dynamicOutputs"]:
            sys.exit(f"{dep}: dynamic outputs are not supported")
        for o in want["outputs"]:
            out = show[dep]["outputs"][o]
            if out.get("path") is None and ("hash" in out) == fixed:
                yield dep, o

if mode in ("--ca-inputs", "--fixed-inputs"):
    for dep, o in ca_outputs(mode == "--fixed-inputs"):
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
                sys.exit(f"{dep}^{o}: its path is missing (unpublished?)")
            if "placeholder" in ca[dep][o]:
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
