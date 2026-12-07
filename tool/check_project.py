#!/usr/bin/env python3
"""Static consistency checks that do not need the Flutter SDK:
 1. every l10n key used in code exists in BOTH ARB files, and ARB files have identical keys/placeholders
 2. relative imports point at existing files (generated files are skipped)
 3. brackets are balanced in every Dart file
 4. the workflow file is valid YAML (when PyYAML is available)
"""
import json, os, re, sys

root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
lib = os.path.join(root, "lib")
errors = []

# --- 1. localization keys
def load(p):
    with open(os.path.join(lib, "l10n", p), encoding="utf-8") as f:
        return json.load(f)
en, ar = load("app_en.arb"), load("app_ar.arb")
en_keys = {k for k in en if not k.startswith("@")}
ar_keys = {k for k in ar if not k.startswith("@")}
for k in sorted(en_keys ^ ar_keys):
    errors.append(f"ARB key only in one language: {k}")
ph = re.compile(r"\{(\w+)\}")
for k in en_keys & ar_keys:
    if set(ph.findall(en[k])) != set(ph.findall(ar[k])):
        errors.append(f"placeholder mismatch in {k}")
    if ph.search(en[k]) and ("@" + k) not in en:
        errors.append(f"missing @{k} placeholder metadata")

used = set()
dart_files = []
for dp, _, fs in os.walk(lib):
    for fn in fs:
        if fn.endswith(".dart"):
            dart_files.append(os.path.join(dp, fn))
for p in dart_files:
    rel = os.path.relpath(p, lib)
    if rel.startswith("l10n") or p.endswith(".g.dart"):
        continue
    src = open(p, encoding="utf-8").read()
    for m in re.finditer(r"\bl\.([A-Za-z0-9_]+)", src):
        used.add((m.group(1), rel))
reserved = {"addAll"}
for key, rel in sorted(used):
    if key not in en_keys:
        errors.append(f"{rel}: l10n key '{key}' missing from ARB files")

# --- 2. imports
for p in dart_files:
    if p.endswith(".g.dart") or "app_localizations" in p:
        continue
    src = open(p, encoding="utf-8").read()
    for m in re.finditer(r"^(?:import|export|part)\s+'([^']+)'", src, re.M):
        target = m.group(1)
        if target.startswith("package:") or target.startswith("dart:"):
            if target.startswith("package:personal_budget_manager/"):
                t = os.path.join(lib, target.split("/", 1)[1])
            else:
                continue
        else:
            t = os.path.normpath(os.path.join(os.path.dirname(p), target))
        if t.endswith(".g.dart") or "app_localizations" in t:
            continue
        if not os.path.exists(t):
            errors.append(f"{os.path.relpath(p, root)}: import not found: {target}")

# --- 3. bracket balance (strings and comments removed)
def strip(src):
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if src.startswith("//", i):
            while i < n and src[i] != "\n": i += 1
        elif src.startswith("/*", i):
            j = src.find("*/", i + 2); i = n if j < 0 else j + 2
        elif c in "'\"":
            q = c
            triple = src.startswith(q * 3, i)
            raw = i > 0 and src[i - 1] == "r"
            if triple:
                j = src.find(q * 3, i + 3); i = n if j < 0 else j + 3
            else:
                i += 1
                while i < n and src[i] != q:
                    if src[i] == "\\" and not raw: i += 1
                    if src[i] == "\n": break
                    i += 1
                i += 1
        else:
            out.append(c); i += 1
    return "".join(out)

pairs = {")": "(", "]": "[", "}": "{"}
for p in dart_files:
    if p.endswith(".g.dart") or "app_localizations" in p:
        continue
    s = strip(open(p, encoding="utf-8").read())
    stack = []
    for ch in s:
        if ch in "([{": stack.append(ch)
        elif ch in ")]}":
            if not stack or stack.pop() != pairs[ch]:
                errors.append(f"{os.path.relpath(p, root)}: unbalanced '{ch}'"); break
    else:
        if stack:
            errors.append(f"{os.path.relpath(p, root)}: unclosed '{stack[-1]}'")

# --- 4. workflow YAML
wf = os.path.join(root, ".github", "workflows", "build-apk.yml")
try:
    import yaml
    yaml.safe_load(open(wf, encoding="utf-8"))
except ImportError:
    print("note: PyYAML not installed, workflow YAML not parsed")
except Exception as e:
    errors.append(f"workflow YAML invalid: {e}")

if errors:
    print("FAILED:")
    for e in errors: print(" -", e)
    sys.exit(1)
print(f"OK: {len(en_keys)} l10n keys, {len(dart_files)} dart files checked")
