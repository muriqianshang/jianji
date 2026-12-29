# -*- coding: utf-8 -*-
"""Static self-check for the generated JianJi Xcode project and CI workflow.

This script is deliberately dependency-free (stdlib only).  It is *not* a
replacement for opening the project in Xcode, but it catches the mechanical
mistakes that make a hand-written .pbxproj / .xcscheme / workflow fail:

  * unbalanced braces / parens / quotes in the pbxproj, missing ``;``;
  * dangling object ids (fileRef / buildPhases / children / target ...);
  * every PBXBuildFile pointing at an existing PBXFileReference;
  * the 10 Swift sources referenced AND compiled by the Sources build phase;
  * Info.plist wired through INFOPLIST_FILE (not in Resources);
  * Assets.xcassets wired into the Resources build phase;
  * scheme BlueprintIdentifier == pbxproj target id;
  * Info.plist keys the project relies on (display name, versions, launch screen);
  * Assets.xcassets Contents.json + referenced icon files exist;
  * YAML sanity (built-in subset parser, tabs, on: block, push paths, steps,
    xcodebuild flags, packaging commands, artifact parameters);
  * the Xcode project actually on disk is in sync with make_project.py
    (run with --check; generator is re-rendered in memory and diffed).

Usage:
    python tools/validate_project.py             # full validation
    python tools/validate_project.py --check     # also prove generator output == checked-in files
Exit code 0 = all checks passed, 1 = at least one error.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJECT_DIR = os.path.join(ROOT, "JianJi", "JianJi.xcodeproj")
PBXPROJ = os.path.join(PROJECT_DIR, "project.pbxproj")
SCHEME = os.path.join(PROJECT_DIR, "xcshareddata", "xcschemes", "JianJi.xcscheme")
WORKFLOW = os.path.join(ROOT, ".github", "workflows", "build-ipa.yml")
SRC_DIR = os.path.join(ROOT, "JianJi", "JianJi")

SWIFT_SOURCES = [
    "JianJiApp.swift",
    "Models.swift",
    "LedgerStore.swift",
    "Theme.swift",
    "Components.swift",
    "RootView.swift",
    "HomeView.swift",
    "RecordView.swift",
    "StatsView.swift",
    "ProfileView.swift",
]

ERRORS: list[str] = []
WARNINGS: list[str] = []


def error(msg: str) -> None:
    ERRORS.append(msg)


def warn(msg: str) -> None:
    WARNINGS.append(msg)


def read_text(path: str) -> str:
    with open(path, "r", encoding="utf-8") as fh:
        return fh.read()


# --------------------------------------------------------------------------
# Minimal but strict .pbxproj tokenizer / parser (OpenStep plist subset)
# --------------------------------------------------------------------------
class PbxError(Exception):
    pass


_TOKEN_RE = re.compile(
    r"""
    (?P<ws>\s+)
  | (?P<linecomment>//[^\n]*)
  | (?P<blockcomment>/\*.*?\*/)
  | (?P<quoted>"(?:[^"\\]|\\.)*")
  | (?P<data><[0-9a-fA-F\s]+>)
  | (?P<brace>[{}()=;,:])
  | (?P<bare>[^\s{}()=;,:,"]+)
    """,
    re.VERBOSE | re.DOTALL,
)


def _unquote(raw: str) -> str:
    """Strip surrounding quotes and resolve the OpenStep escapes we emit."""
    if len(raw) >= 2 and raw[0] == '"' and raw[-1] == '"':
        body = raw[1:-1]
        out = []
        i = 0
        while i < len(body):
            c = body[i]
            if c == "\\" and i + 1 < len(body):
                nxt = body[i + 1]
                out.append({"n": "\n", "t": "\t", "r": "\r"}.get(nxt, nxt))
                i += 2
            else:
                out.append(c)
                i += 1
        return "".join(out)
    return raw


def tokenize(text: str):
    tokens = []
    pos = 0
    while pos < len(text):
        m = _TOKEN_RE.match(text, pos)
        if not m:
            raise PbxError("unexpected character %r at offset %d" % (text[pos], pos))
        pos = m.end()
        kind = m.lastgroup
        if kind in ("ws", "linecomment", "blockcomment"):
            continue
        raw = m.group(kind)
        if kind == "quoted":
            raw = _unquote(raw)
            kind = "bare"  # a quoted string is just a scalar value to us
        tokens.append((kind, raw))
    return tokens


class Parser:
    def __init__(self, tokens):
        self.toks = tokens
        self.i = 0

    def peek(self):
        return self.toks[self.i] if self.i < len(self.toks) else (None, None)

    def next(self):
        tok = self.peek()
        if tok[0] is None:
            raise PbxError("unexpected end of file")
        self.i += 1
        return tok

    def expect(self, kind, value=None):
        k, v = self.next()
        if k != kind or (value is not None and v != value):
            raise PbxError("expected %s %r, got %s %r (token %d)" % (kind, value, k, v, self.i))
        return v

    def parse_value(self):
        k, v = self.peek()
        if k == "brace" and v == "{":
            return self.parse_dict()
        if k == "brace" and v == "(":
            return self.parse_array()
        if k in ("quoted", "bare", "data"):
            self.next()
            return v
        raise PbxError("unexpected token %s %r at token %d" % (k, v, self.i))

    def parse_dict(self, terminator="}"):
        self.expect("brace", "{")
        out = {}
        while True:
            k, v = self.peek()
            if k is None:
                raise PbxError("unterminated dictionary")
            if k == "brace" and v == terminator:
                self.next()
                return out
            key_tok = self.next()
            if key_tok[0] not in ("quoted", "bare"):
                raise PbxError("dictionary key expected, got %s %r" % key_tok)
            self.expect("brace", "=")
            val = self.parse_value()
            self.expect("brace", ";")
            out[key_tok[1]] = val

    def parse_array(self):
        self.expect("brace", "(")
        out = []
        while True:
            k, v = self.peek()
            if k is None:
                raise PbxError("unterminated array")
            if k == "brace" and v == ")":
                self.next()
                return out
            out.append(self.parse_value())
            k, v = self.peek()
            if k == "brace" and v == ",":
                self.next()
                continue
            if k == "brace" and v == ")":
                continue
            raise PbxError("expected ',' or ')' in array, got %s %r" % (k, v))

    def parse_root(self):
        # Xcode's project.pbxproj is a full OpenStep plist: the top-level
        # dictionary IS wrapped in braces.  (A bare top-level key list is
        # accepted too, in case some tool strips them.)
        k, v = self.peek()
        if k == "brace" and v == "{":
            out = self.parse_dict()
            if self.peek()[0] is not None:
                raise PbxError("trailing tokens after root dictionary")
            return out
        out = {}
        while self.peek()[0] is not None:
            key_tok = self.next()
            if key_tok[0] not in ("quoted", "bare"):
                raise PbxError("root key expected, got %s %r" % key_tok)
            self.expect("brace", "=")
            out[key_tok[1]] = self.parse_value()
            self.expect("brace", ";")
        return out


def parse_pbxproj(text: str):
    return Parser(tokenize(text)).parse_root()


def brace_balance(text: str) -> str | None:
    """Return an error string if (), {}, "" are unbalanced in raw text."""
    stack = []
    i = 0
    n = len(text)
    while i < n:
        c = text[i]
        if c == "/" and i + 1 < n and text[i + 1] == "/":
            j = text.find("\n", i)
            i = n if j == -1 else j + 1
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "*":
            j = text.find("*/", i + 2)
            if j == -1:
                return "unterminated block comment"
            i = j + 2
            continue
        if c == '"':
            j = i + 1
            while j < n:
                if text[j] == "\\":
                    j += 2
                    continue
                if text[j] == '"':
                    break
                if text[j] == "\n":
                    return "unterminated string literal at line %d" % text.count("\n", 0, i)
                j += 1
            if j >= n:
                return "unterminated string literal at line %d" % text.count("\n", 0, i)
            i = j + 1
            continue
        if c in "({":
            stack.append(c)
        elif c in ")}":
            if not stack:
                return "unmatched %r at line %d" % (c, text.count("\n", 0, i) + 1)
            opener = stack.pop()
            if (opener, c) not in (("(", ")"), ("{", "}")):
                return "mismatched %r / %r at line %d" % (opener, c, text.count("\n", 0, i) + 1)
        i += 1
    if stack:
        return "unclosed %r at end of file" % (stack[-1],)
    return None


def objects_of(parsed):
    objs = parsed.get("objects")
    if not isinstance(objs, dict):
        raise PbxError("missing 'objects' dictionary")
    return objs


# --------------------------------------------------------------------------
# Individual checks
# --------------------------------------------------------------------------
def check_pbxproj() -> dict:
    if not os.path.exists(PBXPROJ):
        error("missing %s" % PBXPROJ)
        return {}
    text = read_text(PBXPROJ)

    # 1. raw syntax balance
    bal = brace_balance(text)
    if bal:
        error("pbxproj raw syntax: %s" % bal)
    else:
        print("  [ok] raw braces/parens/quotes balanced")

    try:
        parsed = parse_pbxproj(text)
    except PbxError as exc:
        error("pbxproj parse failed: %s" % exc)
        return {}

    # 2. root keys / headers
    for key in ("archiveVersion", "classes", "objectVersion", "objects", "rootObject"):
        if key not in parsed:
            error("pbxproj root missing key %r" % key)
    if parsed.get("archiveVersion") != "1":
        warn("archiveVersion is %r (expected '1')" % parsed.get("archiveVersion"))
    if parsed.get("objectVersion") != "56":
        error("objectVersion is %r (expected '56')" % parsed.get("objectVersion"))
    if parsed.get("classes") != {}:
        warn("root 'classes' should be an empty dict")
    print("  [ok] root keys present, objectVersion=%s" % parsed.get("objectVersion"))

    objs = objects_of(parsed)
    root_id = parsed.get("rootObject")
    if root_id not in objs:
        error("rootObject %r not found in objects" % root_id)
        return {"parsed": parsed, "objects": objs}
    if objs[root_id].get("isa") != "PBXProject":
        error("rootObject is %r, expected PBXProject" % objs[root_id].get("isa"))

    # 3. every referenced id resolves; classify isa
    isa_count = {}
    ref_fields = {
        "PBXBuildFile": ["fileRef"],
        "PBXFileReference": [],
        "PBXGroup": ["children"],
        "PBXVariantGroup": ["children"],
        "PBXSourcesBuildPhase": ["files"],
        "PBXFrameworksBuildPhase": ["files"],
        "PBXResourcesBuildPhase": ["files"],
        "PBXNativeTarget": ["buildPhases", "buildConfigurationList", "productReference"],
        "PBXProject": ["targets", "mainGroup", "productRefGroup", "buildConfigurationList"],
        "XCConfigurationList": ["buildConfigurations"],
        "XCBuildConfiguration": [],
    }
    dangling = []
    for oid, obj in objs.items():
        if not re.fullmatch(r"[0-9A-F]{24}", oid):
            error("object id %r is not a 24-char uppercase hex id" % oid)
        isa = obj.get("isa")
        isa_count[isa] = isa_count.get(isa, 0) + 1
        if isa not in ref_fields:
            warn("unknown isa %r (id %s)" % (isa, oid))
            continue
        for field in ref_fields[isa]:
            val = obj.get(field)
            if val is None:
                if isa != "PBXFileReference":
                    error("%s %s missing %r" % (isa, oid, field))
                continue
            ids = val if isinstance(val, list) else [val]
            for ref in ids:
                if ref not in objs:
                    dangling.append("%s.%s -> %s" % (isa, field, ref))
    if dangling:
        for d in dangling:
            error("dangling reference: %s" % d)
    else:
        print("  [ok] all object references resolve (%d objects, %d isas)" % (len(objs), len(isa_count)))

    # 4. build files -> file refs, and file refs exist on disk
    build_files = {oid: o for oid, o in objs.items() if o.get("isa") == "PBXBuildFile"}
    file_refs = {oid: o for oid, o in objs.items() if o.get("isa") == "PBXFileReference"}
    if not build_files:
        error("no PBXBuildFile objects")
    for oid, bf in build_files.items():
        fr = bf.get("fileRef")
        if fr not in file_refs:
            error("PBXBuildFile %s fileRef %r is not a PBXFileReference" % (oid, fr))
    print("  [ok] %d PBXBuildFile entries all reference existing PBXFileReference" % len(build_files))

    # 5. target and phases
    targets = [oid for oid, o in objs.items() if o.get("isa") == "PBXNativeTarget"]
    if len(targets) != 1:
        error("expected exactly 1 PBXNativeTarget, found %d" % len(targets))
        return {"parsed": parsed, "objects": objs}
    target_id = targets[0]
    target = objs[target_id]
    if target.get("name") != "JianJi":
        error("target name is %r, expected 'JianJi'" % target.get("name"))
    if target.get("productName") != "JianJi":
        error("target productName is %r, expected 'JianJi'" % target.get("productName"))
    if target.get("productType") != "com.apple.product-type.application":
        error("target productType is %r" % target.get("productType"))
    phases = target.get("buildPhases")
    if not isinstance(phases, list) or not phases:
        error("target buildPhases empty/missing")
        phases = []
    phase_isas = []
    for pid in phases:
        if pid not in objs:
            error("target buildPhases refers to missing object %s" % pid)
            continue
        phase = objs[pid]
        phase_isas.append(phase.get("isa"))
    for want in ("PBXSourcesBuildPhase", "PBXFrameworksBuildPhase", "PBXResourcesBuildPhase"):
        if phase_isas.count(want) != 1:
            error("target must have exactly one %s (found %d)" % (want, phase_isas.count(want)))
    print("  [ok] target %s has buildPhases: %s" % (target_id, ", ".join(phase_isas)))

    # 6. sources build phase contains all 10 swift files
    src_phase = next((objs[p] for p in phases if objs.get(p, {}).get("isa") == "PBXSourcesBuildPhase"), None)
    res_phase = next((objs[p] for p in phases if objs.get(p, {}).get("isa") == "PBXResourcesBuildPhase"), None)
    compiled = []
    for bfid in src_phase.get("files", []):
        bf = objs.get(bfid, {})
        fr = file_refs.get(bf.get("fileRef"), {})
        name = fr.get("path") or fr.get("name")
        compiled.append(name)
    for name in SWIFT_SOURCES:
        if name not in compiled:
            error("source %s not compiled by PBXSourcesBuildPhase" % name)
    for name in compiled:
        if name not in SWIFT_SOURCES:
            error("unexpected file compiled by PBXSourcesBuildPhase: %r" % name)
    if sorted(compiled) == sorted(SWIFT_SOURCES):
        print("  [ok] Sources phase compiles exactly the 10 expected Swift files")

    # 7. resources build phase: Assets.xcassets only, no Info.plist
    res_files = []
    for bfid in res_phase.get("files", []):
        bf = objs.get(bfid, {})
        fr = file_refs.get(bf.get("fileRef"), {})
        res_files.append(fr.get("path") or fr.get("name"))
    if "Assets.xcassets" not in res_files:
        error("Assets.xcassets not in PBXResourcesBuildPhase (found %r)" % res_files)
    if any("Info.plist" in (x or "") for x in res_files):
        error("Info.plist must NOT be in Resources build phase")
    if len(res_files) == 1:
        print("  [ok] Resources phase references only Assets.xcassets")
    else:
        warn("Resources phase has extra entries: %r" % res_files)

    # 8. file refs: paths relative to group (file name only), check on disk
    src_group = None
    for oid, g in objs.items():
        if g.get("isa") == "PBXGroup" and g.get("path") == "JianJi":
            src_group = g
    if src_group is None:
        error("no PBXGroup with path 'JianJi' (source group)")
    else:
        if src_group.get("sourceTree") != "<group>":
            error("source group sourceTree is %r" % src_group.get("sourceTree"))
        child_names = []
        for cid in src_group.get("children", []):
            c = objs.get(cid, {})
            child_names.append(c.get("path") or c.get("name"))
        for name in SWIFT_SOURCES + ["Info.plist", "Assets.xcassets"]:
            if name not in child_names:
                error("%s is not a child of the JianJi PBXGroup" % name)
        if sorted(child_names) == sorted(SWIFT_SOURCES + ["Info.plist", "Assets.xcassets"]):
            print("  [ok] source group 'JianJi' has 10 Swift + Info.plist + Assets.xcassets")

    for oid, fr in file_refs.items():
        path = fr.get("path")
        if path is None:
            error("PBXFileReference %s has no path" % oid)
            continue
        if "/" in path or "\\" in path:
            error("PBXFileReference %s path %r must be relative to its group (bare name)" % (oid, path))
        if fr.get("sourceTree") not in ("<group>", "BUILT_PRODUCTS_DIR"):
            error("PBXFileReference %s has unexpected sourceTree %r" % (oid, fr.get("sourceTree")))
    # check the actual files exist under JianJi/JianJi for non-product refs
    for oid, fr in file_refs.items():
        if fr.get("sourceTree") == "BUILT_PRODUCTS_DIR":
            continue
        p = os.path.join(SRC_DIR, fr.get("path", ""))
        if not os.path.exists(p):
            error("file referenced by project does not exist on disk: %s" % p)

    # 9. build settings sanity (Debug + Release)
    cfg_list_id = target.get("buildConfigurationList")
    cfg_list = objs.get(cfg_list_id, {})
    cfgs = [objs.get(c) for c in cfg_list.get("buildConfigurations", [])]
    names = [c.get("name") for c in cfgs if c]
    if sorted(filter(None, names)) != ["Debug", "Release"]:
        error("target configs are %r, expected Debug+Release" % names)

    expected = {
        "PRODUCT_NAME": "$(TARGET_NAME)",
        "PRODUCT_BUNDLE_IDENTIFIER": "com.jianji.ledger",
        "INFOPLIST_FILE": "JianJi/Info.plist",
        "GENERATE_INFOPLIST_FILE": "NO",
        "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
        "SWIFT_VERSION": "5.0",
        "IPHONEOS_DEPLOYMENT_TARGET": "16.0",
        "TARGETED_DEVICE_FAMILY": "1",
        "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
        "ENABLE_PREVIEWS": "YES",
        "SWIFT_EMIT_LOC_STRINGS": "NO",
        "CODE_SIGN_STYLE": "Automatic",
        "DEVELOPMENT_TEAM": "",
        "CURRENT_PROJECT_VERSION": "1",
        "MARKETING_VERSION": "1.0.0",
    }
    for cfg in cfgs:
        if not cfg:
            continue
        bs = cfg.get("buildSettings", {})
        for k, v in expected.items():
            got = bs.get(k)
            if got != v:
                error("target config %s: %s = %r, expected %r" % (cfg.get("name"), k, got, v))
        if "INFOPLIST_KEY_UILaunchScreen_Generation" in bs:
            # allowed, but then Info.plist must not define UILaunchScreen
            pass
    print("  [ok] target Debug/Release build settings match expected spec")

    # project-level config also sane
    proj = objs[root_id]
    pcl = objs.get(proj.get("buildConfigurationList"), {})
    pcfg_names = sorted(c.get("name") for c in (objs.get(c) for c in pcl.get("buildConfigurations", [])) if c)
    if pcfg_names != ["Debug", "Release"]:
        error("project-level configs are %r" % pcfg_names)
    else:
        print("  [ok] project-level Debug/Release configs present")

    # compatibilityVersion
    if proj.get("compatibilityVersion") != "Xcode 14.0":
        warn("compatibilityVersion is %r (expected 'Xcode 14.0')" % proj.get("compatibilityVersion"))
    if proj.get("attributes", {}).get("LastSwiftUpdateCheck") is None:
        warn("PBXProject attributes lacks LastSwiftUpdateCheck")

    # main group / products group
    main_group = objs.get(proj.get("mainGroup"), {})
    products_group = objs.get(proj.get("productRefGroup"), {})
    if products_group.get("name") != "Products":
        error("productRefGroup is not the Products group")
    main_names = [objs.get(c, {}).get("name") or objs.get(c, {}).get("path") for c in main_group.get("children", [])]
    if "JianJi" not in main_names:
        error("main group children %r do not include JianJi" % main_names)
    prod_children = [objs.get(c, {}).get("path") or objs.get(c, {}).get("name")
                     for c in products_group.get("children", [])]
    if "JianJi.app" not in prod_children:
        error("Products group children %r do not include JianJi.app" % prod_children)

    # project targets link
    if proj.get("targets") != [target_id]:
        error("PBXProject.targets is %r, expected [%s]" % (proj.get("targets"), target_id))

    return {
        "parsed": parsed,
        "objects": objs,
        "target_id": target_id,
        "project_id": root_id,
    }


def check_scheme(info: dict) -> None:
    if not os.path.exists(SCHEME):
        error("missing %s" % SCHEME)
        return
    text = read_text(SCHEME)
    try:
        import xml.etree.ElementTree as ET

        root = ET.fromstring(text)
    except Exception as exc:  # noqa: BLE001
        error("scheme XML invalid: %s" % exc)
        return

    target_id = info.get("target_id")
    bpids = [e.get("BlueprintIdentifier") for e in root.iter("BuildableReference")]
    if not bpids:
        error("scheme has no BuildableReference")
    for b in bpids:
        if b != target_id:
            error("scheme BlueprintIdentifier %r != pbxproj target id %r" % (b, target_id))
    if bpids:
        print("  [ok] scheme BlueprintIdentifier matches target id %s (%d references)" % (target_id, len(bpids)))

    for e in root.iter("BuildableReference"):
        if e.get("BuildableName") != "JianJi.app":
            error("scheme BuildableName %r != 'JianJi.app'" % e.get("BuildableName"))
        if e.get("BlueprintName") != "JianJi":
            error("scheme BlueprintName %r != 'JianJi'" % e.get("BlueprintName"))
        if e.get("ReferencedContainer") != "container:JianJi.xcodeproj":
            error("scheme ReferencedContainer %r != 'container:JianJi.xcodeproj'" % e.get("ReferencedContainer"))

    # actions
    actions = ["BuildAction", "TestAction", "LaunchAction", "ProfileAction", "AnalyzeAction", "ArchiveAction"]
    for a in actions:
        if root.find(a) is None:
            error("scheme missing <%s>" % a)
    launch = root.find("LaunchAction")
    if launch is not None and launch.get("buildConfiguration") != "Debug":
        error("LaunchAction buildConfiguration is %r, expected Debug" % launch.get("buildConfiguration"))
    archive = root.find("ArchiveAction")
    if archive is not None and archive.get("buildConfiguration") != "Release":
        error("ArchiveAction buildConfiguration is %r, expected Release" % archive.get("buildConfiguration"))
    build_action = root.find("BuildAction")
    if build_action is not None:
        entries = []
        for e in build_action.iter("BuildActionEntry"):
            entries.append(e.get("buildForRunning"))
        if not entries:
            error("BuildAction has no BuildActionEntry")
    print("  [ok] scheme has Build/Test/Launch/Profile/Analyze/Archive, Launch=Debug, Archive=Release")


def check_info_plist() -> None:
    plist = os.path.join(SRC_DIR, "Info.plist")
    if not os.path.exists(plist):
        error("missing %s (owned by main agent / writer)" % plist)
        return
    import plistlib

    try:
        with open(plist, "rb") as fh:
            data = plistlib.load(fh)
    except Exception as exc:  # noqa: BLE001
        error("Info.plist is not a valid plist: %s" % exc)
        return
    want = {
        "CFBundleDisplayName": "简记",
        "CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)",
        "CFBundleShortVersionString": "$(MARKETING_VERSION)",
        "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
        "CFBundlePackageType": "APPL",
        "CFBundleExecutable": "$(EXECUTABLE_NAME)",
        "LSRequiresIPhoneOS": True,
    }
    for k, v in want.items():
        if data.get(k) != v:
            error("Info.plist: %s = %r, expected %r" % (k, data.get(k), v))
    if "UILaunchScreen" not in data and "UILaunchStoryboardName" not in data:
        error("Info.plist has neither UILaunchScreen nor UILaunchStoryboardName (launch screen required)")
    if "UILaunchScreen" in data and not isinstance(data["UILaunchScreen"], dict):
        error("Info.plist UILaunchScreen must be a dict")
    if "CFBundleIconName" in data and data["CFBundleIconName"] != "AppIcon":
        error("Info.plist CFBundleIconName is %r" % data["CFBundleIconName"])
    print("  [ok] Info.plist valid (%d keys, UILaunchScreen=%s)" % (len(data), "UILaunchScreen" in data))


def check_assets() -> None:
    root = os.path.join(SRC_DIR, "Assets.xcassets")
    root_json = os.path.join(root, "Contents.json")
    if not os.path.isdir(root):
        error("missing Assets.xcassets")
        return
    if not os.path.isfile(root_json):
        error("Assets.xcassets/Contents.json missing")
    else:
        try:
            json.loads(read_text(root_json))
        except Exception as exc:  # noqa: BLE001
            error("Assets.xcassets/Contents.json invalid JSON: %s" % exc)

    for name in ("AppIcon.appiconset", "AccentColor.colorset"):
        d = os.path.join(root, name)
        c = os.path.join(d, "Contents.json")
        if not os.path.isdir(d):
            error("missing %s" % d)
            continue
        if not os.path.isfile(c):
            error("missing %s" % c)
            continue
        try:
            data = json.loads(read_text(c))
        except Exception as exc:  # noqa: BLE001
            error("%s invalid JSON: %s" % (c, exc))
            continue
        if name == "AppIcon.appiconset":
            imgs = data.get("images", [])
            if not imgs:
                error("AppIcon.appiconset/Contents.json has no images")
            for img in imgs:
                fn = img.get("filename")
                if fn and not os.path.isfile(os.path.join(d, fn)):
                    error("AppIcon image %r referenced but not on disk" % fn)
            # unreferenced image files warn
            refs = {i.get("filename") for i in imgs if i.get("filename")}
            for fn in os.listdir(d):
                if fn != "Contents.json" and fn not in refs:
                    warn("AppIcon.appiconset has unreferenced file: %s" % fn)
    print("  [ok] Assets.xcassets structure/Contents.json checked")


# --------------------------------------------------------------------------
# Built-in YAML subset parser
# --------------------------------------------------------------------------
# No PyYAML / js-yaml is available in the offline Windows runtime, so we ship
# a small parser that covers exactly the YAML features a GitHub Actions
# workflow uses: block mappings, block sequences (including "- key: value"
# items and nested blocks), plain/quoted scalars, flow sequences/mappings on
# one line, literal/folded block scalars (| and >), and comments.  Anything
# outside that subset raises ValueError instead of being silently misread.
_YAML_KEY_RE = re.compile(r"""^(?P<key>"(?:[^"\\]|\\.)*"|'(?:[^']|'')*'|[^:#\s][^:#]*?)\s*:(?:\s+(?P<rest>.*))?$""")


def _yaml_strip_comment(s: str) -> str:
    """Strip a trailing ' #...' comment that is outside quotes."""
    out = []
    quote = None
    i = 0
    while i < len(s):
        c = s[i]
        if quote:
            out.append(c)
            if c == quote:
                if quote == "'" and i + 1 < len(s) and s[i + 1] == "'":
                    out.append("'")
                    i += 2
                    continue
                quote = None
            elif c == "\\" and quote == '"' and i + 1 < len(s):
                out.append(s[i + 1])
                i += 2
                continue
        else:
            if c in "'\"":
                quote = c
                out.append(c)
            elif c == "#" and (i == 0 or s[i - 1] in " \t"):
                break
            else:
                out.append(c)
        i += 1
    return "".join(out).rstrip()


def _yaml_mapping_entry(rest: str):
    """Match 'key: value' only when the key part is really a mapping key.

    A quoted scalar such as ``'a: b'`` or ``"x: y"`` must NOT be mistaken for a
    mapping entry, so a leading quote has to close before the first colon.
    """
    m = _YAML_KEY_RE.match(rest)
    if not m:
        return None
    key_raw = m.group("key")
    if key_raw[:1] in ("'", '"'):
        # find the closing quote of the key
        quote = key_raw[0]
        i = 1
        closed = False
        while i < len(key_raw):
            if key_raw[i] == quote:
                if quote == "'" and i + 1 < len(key_raw) and key_raw[i + 1] == "'":
                    i += 2
                    continue
                closed = True
                break
            if quote == '"' and key_raw[i] == "\\":
                i += 2
                continue
            i += 1
        if not closed:
            return None
    return m


def _yaml_scalar(raw: str):
    raw = raw.strip()
    if raw == "":
        return None
    if raw.startswith('"') and raw.endswith('"') and len(raw) >= 2:
        try:
            return json.loads(raw)
        except Exception:  # noqa: BLE001
            return raw[1:-1]
    if raw.startswith("'") and raw.endswith("'") and len(raw) >= 2:
        return raw[1:-1].replace("''", "'")
    low = raw.lower()
    if low in ("true", "false"):
        return low == "true"
    if low in ("null", "~"):
        return None
    if re.fullmatch(r"-?\d+", raw):
        return int(raw)
    if raw in ("{}", "[]"):
        return {} if raw == "{}" else []
    return raw


def _yaml_flow(raw: str, lineno: int):
    """Parse a single-line flow sequence/mapping ([a, b] / {k: v})."""
    if raw.startswith("[") and raw.endswith("]"):
        inner = raw[1:-1].strip()
        if not inner:
            return []
        items, buf, quote, depth = [], [], None, 0
        for c in inner:
            if quote:
                buf.append(c)
                if c == quote:
                    quote = None
                continue
            if c in "'\"":
                quote = c
                buf.append(c)
            elif c in "[{":
                depth += 1
                buf.append(c)
            elif c in "]}":
                depth -= 1
                buf.append(c)
            elif c == "," and depth == 0:
                items.append(_yaml_scalar("".join(buf)))
                buf = []
            else:
                buf.append(c)
        if buf:
            items.append(_yaml_scalar("".join(buf)))
        return items
    if raw.startswith("{") and raw.endswith("}"):
        inner = raw[1:-1].strip()
        if not inner:
            return {}
        out, buf, quote, depth = {}, [], None, 0
        parts = []
        for c in inner:
            if quote:
                buf.append(c)
                if c == quote:
                    quote = None
                continue
            if c in "'\"":
                quote = c
                buf.append(c)
            elif c in "[{":
                depth += 1
                buf.append(c)
            elif c in "]}":
                depth -= 1
                buf.append(c)
            elif c == "," and depth == 0:
                parts.append("".join(buf).strip())
                buf = []
            else:
                buf.append(c)
        if buf:
            parts.append("".join(buf).strip())
        for part in parts:
            m = _YAML_KEY_RE.match(part)
            if not m:
                raise ValueError("line %d: bad flow mapping entry %r" % (lineno, part))
            out[_yaml_scalar(m.group("key"))] = _yaml_scalar(m.group("rest") or "")
        return out
    raise ValueError("line %d: bad flow value %r" % (lineno, raw))


def parse_yaml_subset(text: str):
    """Parse the YAML subset used by GitHub Actions workflows."""
    raw_lines = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
    # (lineno, indent, content) for meaningful lines; comments dropped.
    lines: list[tuple[int, int, str]] = []
    for idx, raw in enumerate(raw_lines, 1):
        if "\t" in raw:
            raise ValueError("line %d: tab character in indentation" % idx)
        stripped = raw.strip()
        if not stripped or stripped.startswith("#"):
            continue
        indent = len(raw) - len(raw.lstrip(" "))
        content = _yaml_strip_comment(raw[indent:])
        if content == "":
            continue
        lines.append((idx, indent, content))

    if not lines:
        raise ValueError("empty document")
    pos = [0]

    def parse_block(min_indent: int):
        """Parse a block whose items are at >= min_indent; returns value."""
        if pos[0] >= len(lines):
            return None
        _, base_indent, content = lines[pos[0]]
        if content.startswith("- ") or content == "-":
            return parse_seq(base_indent)
        return parse_map(base_indent)

    def parse_seq(base_indent: int):
        out = []
        while pos[0] < len(lines):
            lineno, indent, content = lines[pos[0]]
            if indent < base_indent:
                break
            if indent > base_indent or not (content.startswith("- ") or content == "-"):
                break
            rest = content[2:].strip() if content.startswith("- ") else ""
            pos[0] += 1
            if rest == "":
                # nested block on following lines
                out.append(parse_block(base_indent + 1) if pos[0] < len(lines) and lines[pos[0]][1] > base_indent else None)
                continue
            m = _yaml_mapping_entry(rest)
            if m is not None:
                # "- key: value" -> a mapping item; the remaining keys of the
                # mapping are on following lines indented deeper than the dash.
                key = _yaml_scalar(m.group("key"))
                val_raw = m.group("rest")
                item = {}
                item_indent = base_indent + 2
                if val_raw is None or val_raw.strip() == "":
                    if pos[0] < len(lines) and lines[pos[0]][1] > item_indent:
                        item[key] = parse_block(item_indent + 1)
                    else:
                        item[key] = None
                else:
                    item[key] = parse_inline_value(val_raw, indent)
                # continue reading sibling keys of this mapping item
                while pos[0] < len(lines):
                    ln2, ind2, c2 = lines[pos[0]]
                    if ind2 != item_indent or c2.startswith("- "):
                        break
                    m2 = _yaml_mapping_entry(c2)
                    if m2 is None:
                        break
                    k2 = _yaml_scalar(m2.group("key"))
                    r2 = m2.group("rest")
                    pos[0] += 1
                    if r2 is None or r2.strip() == "":
                        if pos[0] < len(lines) and lines[pos[0]][1] > item_indent:
                            item[k2] = parse_block(item_indent + 1)
                        else:
                            item[k2] = None
                    else:
                        item[k2] = parse_inline_value(r2, ind2)
                out.append(item)
                continue
            out.append(parse_inline_value(rest, indent))
        return out

    def parse_inline_value(raw: str, indent: int):
        raw = raw.strip()
        if raw in ("|", "|-", ">", ">-"):
            chomp = "-" in raw
            block = []
            block_indent = None
            while pos[0] < len(lines):
                ln2, ind2, c2 = lines[pos[0]]
                if ind2 <= indent:
                    break
                if block_indent is None:
                    block_indent = ind2
                block.append(" " * (ind2 - block_indent) + c2)
                pos[0] += 1
            text_out = "\n".join(block)
            if not chomp:
                text_out += "\n"
            return text_out
        if raw.startswith("[") or raw.startswith("{"):
            return _yaml_flow(raw, 0)
        return _yaml_scalar(raw)

    def parse_map(base_indent: int):
        out = {}
        while pos[0] < len(lines):
            lineno, indent, content = lines[pos[0]]
            if indent < base_indent:
                break
            if indent > base_indent:
                raise ValueError("line %d: unexpected indentation %d (expected %d)" % (lineno, indent, base_indent))
            if content.startswith("- ") or content == "-":
                break
            m = _YAML_KEY_RE.match(content)
            if not m:
                raise ValueError("line %d: expected 'key: value', got %r" % (lineno, content))
            key = _yaml_scalar(m.group("key"))
            rest = m.group("rest")
            pos[0] += 1
            if rest is None or rest.strip() == "":
                if pos[0] < len(lines) and lines[pos[0]][1] > base_indent:
                    out[key] = parse_block(base_indent + 1)
                elif pos[0] < len(lines) and lines[pos[0]][1] == base_indent and (
                        lines[pos[0]][2].startswith("- ") or lines[pos[0]][2] == "-"):
                    # a sequence at the same indentation as its parent key
                    out[key] = parse_seq(base_indent)
                else:
                    out[key] = None
            else:
                out[key] = parse_inline_value(rest, indent)
        return out

    start_indent = lines[0][1]
    doc = parse_block(start_indent)
    if pos[0] < len(lines):
        raise ValueError("unparsed content at line %d: %r" % (lines[pos[0]][0], lines[pos[0]][2]))
    return doc


def check_workflow_structure(doc) -> None:
    if not isinstance(doc, dict):
        error("workflow: top level must be a mapping")
        return
    # YAML 1.1 parses the bare key "on" as boolean True; our subset keeps "on".
    on = doc.get("on", doc.get(True))
    if not isinstance(on, dict) or "workflow_dispatch" not in on:
        error("workflow: top-level 'on' must be a mapping containing workflow_dispatch")
    else:
        push = on.get("push")
        if not isinstance(push, dict):
            error("workflow: 'on.push' must be configured")
        else:
            paths = push.get("paths")
            if not isinstance(paths, list) or not paths:
                error("workflow: 'on.push.paths' must be a non-empty list")
            else:
                for want in ("JianJi/**", "tools/**", ".github/workflows/**"):
                    if want not in paths:
                        error("workflow: on.push.paths missing %r (got %r)" % (want, paths))
            if "branches" in push:
                warn("workflow: on.push.branches is set; triggers are restricted to those branches")
    if doc.get("name") != "Build unsigned IPA":
        error("workflow: name is %r, expected 'Build unsigned IPA'" % doc.get("name"))
    jobs = doc.get("jobs")
    if not isinstance(jobs, dict) or not jobs:
        error("workflow: no jobs defined")
        return
    for job_name, job in jobs.items():
        if not isinstance(job, dict):
            error("workflow: job %r is not a mapping" % job_name)
            continue
        if job.get("runs-on") != "macos-15":
            error("workflow: job %r runs-on=%r, expected 'macos-15'" % (job_name, job.get("runs-on")))
        steps = job.get("steps")
        if not isinstance(steps, list) or not steps:
            error("workflow: job %r has no steps" % job_name)
            continue
        uses = [s.get("uses") for s in steps if isinstance(s, dict) and s.get("uses")]
        runs = [s for s in steps if isinstance(s, dict) and "run" in s]
        if "actions/checkout@v4" not in uses:
            error("workflow: job %r missing actions/checkout@v4" % job_name)
        if "actions/upload-artifact@v4" not in uses:
            error("workflow: job %r missing actions/upload-artifact@v4" % job_name)
        for s in steps:
            if not isinstance(s, dict):
                error("workflow: job %r has a non-mapping step" % job_name)
            elif "uses" not in s and "run" not in s:
                error("workflow: step %r has neither uses nor run" % (s.get("name"),))
            elif "run" in s and not isinstance(s["run"], str):
                error("workflow: step %r run is not a string" % (s.get("name"),))
        # build step must carry the full unsigned xcodebuild command
        build_runs = [
            s["run"] for s in runs
            if "xcodebuild" in s["run"] and "-project" in s["run"]
            and "CODE_SIGNING_ALLOWED=NO" in s["run"]
        ]
        if not build_runs:
            error("workflow: no step runs the xcodebuild build command")
        else:
            cmd = re.sub(r"[ \t]+", " ", build_runs[0].replace("\\\n", " ").replace("\\\r\n", " "))
            for needle in ("-project JianJi/JianJi.xcodeproj", "-scheme JianJi",
                           "-configuration Release", "-sdk iphoneos",
                           "-destination 'generic/platform=iOS'", "-derivedDataPath build",
                           "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO",
                           'CODE_SIGN_IDENTITY=""', 'CODE_SIGN_ENTITLEMENTS=""', "build"):
                if needle not in cmd:
                    error("workflow: build step command missing %r" % needle)
        # packaging step must create Payload, copy the app, zip the ipa
        pack = [s["run"] for s in runs if "Payload" in s["run"] and "zip" in s["run"]]
        if not pack:
            error("workflow: no step packages Payload/JianJi.app into the IPA")
        else:
            for needle in ("build/Build/Products/Release-iphoneos/JianJi.app", "Payload",
                           "zip -r -y JianJi-unsigned.ipa Payload"):
                if needle not in pack[0]:
                    error("workflow: packaging step missing %r" % needle)
        # upload-artifact step parameters
        upload = next((s for s in steps if isinstance(s, dict)
                       and s.get("uses") == "actions/upload-artifact@v4"), None)
        if upload is not None:
            with_ = upload.get("with", {})
            if not isinstance(with_, dict):
                error("workflow: upload-artifact 'with' is not a mapping")
            else:
                if with_.get("name") != "JianJi-unsigned-ipa":
                    error("workflow: upload-artifact name=%r" % with_.get("name"))
                if with_.get("path") != "JianJi-unsigned.ipa":
                    error("workflow: upload-artifact path=%r" % with_.get("path"))
                if with_.get("if-no-files-found") != "error":
                    error("workflow: upload-artifact if-no-files-found=%r" % with_.get("if-no-files-found"))
                if with_.get("retention-days") != 30:
                    warn("workflow: retention-days=%r (expected 30)" % with_.get("retention-days"))


def check_workflow() -> None:
    if not os.path.exists(WORKFLOW):
        error("missing %s" % WORKFLOW)
        return
    text = read_text(WORKFLOW)
    lines = text.split("\n")
    for i, ln in enumerate(lines, 1):
        if "\t" in ln:
            error("workflow line %d contains a tab (YAML forbids tabs in indentation)" % i)
        if len(ln) > 200:
            warn("workflow line %d is %d chars long" % (i, len(ln)))
    for needle in ("Build unsigned IPA", "workflow_dispatch", "runs-on:", "macos-15",
                   "actions/checkout@v4", "xcodebuild", "CODE_SIGNING_ALLOWED=NO",
                   "CODE_SIGNING_REQUIRED=NO", "Payload", "JianJi-unsigned.ipa",
                   "actions/upload-artifact@v4", "JianJi-unsigned-ipa",
                   "if-no-files-found: error"):
        if needle not in text:
            error("workflow missing expected token: %r" % needle)
    # structural checks for key semantics
    m = re.search(r"^on:\s*$", text, re.M)
    if not m:
        error("workflow: expected top-level 'on:' block")
    if re.search(r"^\s+runs-on:\s*macos-15\s*$", text, re.M) is None:
        error("workflow: job must run on macos-15")
    # The build command is written with backslash line continuations; glue
    # them back before checking the full command.
    folded = text.replace("\\\r\n", " ").replace("\\\n", " ")
    folded = re.sub(r"[ \t]+", " ", folded)
    if "xcodebuild -project JianJi/JianJi.xcodeproj" not in folded:
        error("workflow: xcodebuild must target JianJi/JianJi.xcodeproj")
    if "-scheme JianJi" not in text:
        error("workflow: xcodebuild must use -scheme JianJi")
    if "-configuration Release" not in text:
        error("workflow: xcodebuild must build Release")
    if "-destination 'generic/platform=iOS'" not in text and '-destination "generic/platform=iOS"' not in text:
        error("workflow: xcodebuild must use generic/platform=iOS destination")
    for needle in ("xcodebuild -project JianJi/JianJi.xcodeproj -scheme JianJi",
                   "-configuration Release", "-sdk iphoneos",
                   "-destination 'generic/platform=iOS'", "-derivedDataPath build",
                   "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO",
                   'CODE_SIGN_IDENTITY=""', 'CODE_SIGN_ENTITLEMENTS=""'):
        if needle not in folded:
            error("workflow: folded build command missing %r" % needle)

    # Strict-ish YAML subset parse (the workflow only uses maps, sequences,
    # plain/quoted scalars and literal block scalars).
    try:
        doc = parse_yaml_subset(text)
    except ValueError as exc:
        error("workflow: YAML subset parse failed: %s" % exc)
        return
    check_workflow_structure(doc)
    print("  [ok] workflow parsed by built-in YAML subset parser + structure checked")

    # If PyYAML happens to be importable, cross-check for real.
    try:
        import yaml  # type: ignore

        try:
            real = yaml.safe_load(text)
        except Exception as exc:  # noqa: BLE001
            error("workflow PyYAML parse error: %s" % exc)
            real = None
        if isinstance(real, dict):
            on = real.get("on", real.get(True))
            if not isinstance(on, dict) or "workflow_dispatch" not in on:
                error("PyYAML: workflow 'on' must map workflow_dispatch")
            jobs = real.get("jobs", {})
            if not isinstance(jobs, dict) or not jobs:
                error("PyYAML: workflow has no jobs")
            print("  [ok] workflow also parsed cleanly with PyYAML")
    except ImportError:
        print("  [info] PyYAML not installed; built-in YAML subset parser used")


def check_regeneration() -> None:
    """Re-render the generator in-memory and diff against committed files.

    Importing make_project and calling its builders avoids spawning a second
    interpreter and avoids writing into temp dirs (which can be ACL-restricted
    on this Windows machine).  It proves the generator is deterministic and
    that the checked-in project is exactly what the script produces.
    """
    gen = os.path.join(ROOT, "tools", "make_project.py")
    if not os.path.exists(gen):
        error("missing tools/make_project.py")
        return
    import importlib.util

    spec = importlib.util.spec_from_file_location("jianji_make_project", gen)
    if spec is None or spec.loader is None:
        error("cannot load tools/make_project.py")
        return
    mod = importlib.util.module_from_spec(spec)
    try:
        spec.loader.exec_module(mod)
    except Exception as exc:  # noqa: BLE001
        error("importing make_project.py failed: %s" % exc)
        return
    try:
        pbx1, ids1 = mod.build_pbxproj()
        pbx2, ids2 = mod.build_pbxproj()
        scheme1 = mod.build_scheme(ids1["target"])
        scheme2 = mod.build_scheme(ids2["target"])
    except Exception as exc:  # noqa: BLE001
        error("make_project.py builders raised: %s" % exc)
        return
    if ids1 != ids2 or pbx1 != pbx2 or scheme1 != scheme2:
        error("make_project.py is not deterministic between two calls")
    targets = [
        (os.path.join(PROJECT_DIR, "project.pbxproj"), pbx1),
        (SCHEME, scheme1),
        (os.path.join(PROJECT_DIR, "project.xcworkspace", "contents.xcworkspacedata"),
         mod.WORKSPACE_DATA),
    ]
    unchanged = True
    for path, expected in targets:
        if not os.path.exists(path):
            error("committed file missing: %s" % path)
            unchanged = False
        elif read_text(path) != expected:
            error("committed %s differs from make_project.py output (re-run the script)" % path)
            unchanged = False
    if unchanged:
        print("  [ok] make_project.py deterministic; committed files match its output byte-for-byte")


def main() -> int:
    # Windows consoles default to GBK; force UTF-8 (with replacement) so the
    # report never dies on a non-ASCII character.
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")
        except Exception:  # noqa: BLE001
            pass
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="also regenerate into temp dir and diff")
    ap.add_argument("--root", default=ROOT, help=argparse.SUPPRESS)
    args = ap.parse_args()

    if not os.path.abspath(args.root) == os.path.abspath(ROOT):
        error("--root is reserved for make_project.py; validate the real tree")
        return 1

    print("== validate_project: %s ==" % ROOT)
    print("[1] project.pbxproj")
    info = check_pbxproj()
    print("[2] xcscheme")
    if info:
        check_scheme(info)
    print("[3] Info.plist")
    check_info_plist()
    print("[4] Assets.xcassets")
    check_assets()
    print("[5] workflow")
    check_workflow()
    if args.check:
        print("[6] regeneration consistency")
        check_regeneration()

    print("")
    for w in WARNINGS:
        print("WARN: " + w)
    if ERRORS:
        for e in ERRORS:
            print("ERROR: " + e)
        print("\nRESULT: FAILED (%d error(s), %d warning(s))" % (len(ERRORS), len(WARNINGS)))
        return 1
    print("RESULT: OK (0 errors, %d warning(s))" % len(WARNINGS))
    return 0


if __name__ == "__main__":
    sys.exit(main())
